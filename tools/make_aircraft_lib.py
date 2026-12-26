"""Mesh toolkit for the aircraft and vehicle generators: lofted surfaces, revolved shapes, GLB writer.
Working space is Godot's: X right, Y up, Z aft (nose towards -Z), metres.
Vertex data: UV = (z, y) rest position on the aircraft, UV2 = (x, surface arc coordinate), COLOR = (material id, ao, extra, extra2)/255.
The paint shader rebuilds the rest position from UV/UV2, so moving parts keep their livery."""
import json, struct
import numpy as np

def V(*a): return np.array(a, float)
def norm(v):
    v = np.asarray(v, float); l = np.linalg.norm(v, axis=-1, keepdims=True); return v / np.maximum(l, 1e-12)

class Mesh:
    def __init__(s): s.p = []; s.n = []; s.arc = []; s.c = []; s.t = []; s.count = 0; s.rest = []
    def raw(s, P, N, T, mat, arc=None, ao=255, ex=0, ex2=0, rest=None):
        P = np.asarray(P, float).reshape(-1, 3); N = np.asarray(N, float).reshape(-1, 3); T = np.asarray(T, int).reshape(-1, 3)
        if len(T) == 0: return
        used, inv = np.unique(T, return_inverse=True); T = inv.reshape(-1, 3)
        k = len(used)
        s.p.append(P[used]); s.n.append(norm(N[used])); s.t.append(T + s.count); s.count += k
        s.rest.append(P[used] if rest is None else np.asarray(rest, float).reshape(-1, 3)[used])
        s.arc.append(np.zeros(k) if arc is None else np.asarray(arc, float).reshape(-1)[used])
        c = np.zeros((k, 4), np.uint8); c[:, 0] = mat
        for i, v in ((1, ao), (2, ex), (3, ex2)):
            c[:, i] = np.clip(np.asarray(v, float).reshape(-1)[used] if np.ndim(v) else v, 0, 255)
        s.c.append(c)
    def grid(s, P, mat, inside=False, normals=None, arc=None, orient='vol', mask=None, **kw):
        """Smooth surface through P[i, j]; shared positions (seams, poles) share normals."""
        P = np.asarray(P, float); a, b = P.shape[:2]
        i, j = np.meshgrid(np.arange(a - 1), np.arange(b - 1), indexing='ij')
        if mask is not None: i = i[mask]; j = j[mask]
        v0 = i * b + j; v1 = v0 + 1; v2 = v0 + b; v3 = v2 + 1
        Q = P.reshape(-1, 3)
        T = np.concatenate([np.stack([v0, v2, v1], -1).reshape(-1, 3), np.stack([v1, v2, v3], -1).reshape(-1, 3)])
        # split quads along the shorter diagonal would be nicer; not visible at these densities
        fn = np.cross(Q[T[:, 1]] - Q[T[:, 0]], Q[T[:, 2]] - Q[T[:, 0]])
        keep = np.linalg.norm(fn, axis=1) > 1e-10; T = T[keep]; fn = fn[keep]
        if len(T) == 0: return
        if isinstance(orient, str):
            cc = Q[np.unique(T)].mean(0); sg = np.sum(np.einsum('ij,ij->i', fn, (Q[T].mean(1) - cc)))
        else:
            sg = np.sum(fn @ np.asarray(orient, float))
        if (sg < 0) != inside: T = T[:, ::-1]; fn = -fn
        if normals is None: normals = weld_normals(Q, T, fn)
        else: normals = np.asarray(normals, float).reshape(-1, 3)
        s.raw(Q, normals, T, mat, arc, **kw)
    def tris(s, pts, faces, mat, **kw):
        """Flat shaded polygons; faces wound counter-clockwise seen from outside."""
        P = []; N = []; T = []
        pts = np.asarray(pts, float)
        for f in faces:
            q = pts[list(f)]; n = np.zeros(3)
            for k in range(1, len(q) - 1): n = n + np.cross(q[k] - q[0], q[k + 1] - q[0])
            b = len(P)
            for v in q: P.append(v); N.append(n)
            for k in range(1, len(q) - 1): T.append((b, b + k, b + k + 1))
        s.raw(P, N, T, mat, **kw)
    def cap(s, ring, mat, direction, **kw):
        """Flat fan closing a ring of points."""
        R = np.asarray(ring, float); c = R.mean(0); P = np.vstack([R, c]); n = len(R)
        T = np.array([(i, (i + 1) % n, n) for i in range(n)])
        fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]).sum(0)
        if fn @ np.asarray(direction, float) < 0: T = T[:, ::-1]
        s.raw(P, np.tile(np.asarray(direction, float), (n + 1, 1)), T, mat, **kw)
    def merge(s, o, M=None):
        for k in range(len(o.p)):
            p = o.p[k]; n = o.n[k]; t = o.t[k]
            if M is not None:
                p = p @ M[:3, :3].T + M[:3, 3]; n = n @ np.linalg.inv(M[:3, :3])
                if np.linalg.det(M[:3, :3]) < 0: t = t[:, ::-1]
            base = min(int(t.min()), int(t.min()))
            s.p.append(p); s.n.append(norm(n)); s.arc.append(o.arc[k]); s.c.append(o.c[k]); s.rest.append(p)
            s.t.append(t - base + s.count); s.count += len(p)
    def ntri(s): return sum(len(t) for t in s.t)
    def arrays(s):
        return [np.concatenate(x) for x in (s.p, s.n, s.rest, s.arc, s.c, s.t)]

def weld_normals(Q, T, fn):
    key = np.round(Q * 2000).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.reshape(-1)
    acc = np.zeros((inv.max() + 1, 3))
    for k in range(3): np.add.at(acc, inv[T[:, k]], fn)
    return norm(acc[inv])

def mirror(m):
    M = np.eye(4); M[0, 0] = -1; o = Mesh(); o.merge(m, M); return o

# ---------------------------------------------------------------- primitives
def circle(n, r=1.0, a0=0.0): t = np.linspace(0, 2 * np.pi, n + 1) + a0; return np.cos(t) * r, np.sin(t) * r

def frame(d):
    d = norm(d); u = np.cross(d, V(0, 1, 0) if abs(d[1]) < .9 else V(1, 0, 0)); u = norm(u); return u, np.cross(d, u), d

def tube(m, a, b, r0, r1, mat, n=12, caps=True, **kw):
    a = np.asarray(a, float); b = np.asarray(b, float); u, v, d = frame(b - a); c, s = circle(n)
    P = np.stack([a + np.outer(c * r0, u) + np.outer(s * r0, v), b + np.outer(c * r1, u) + np.outer(s * r1, v)])
    m.grid(P, mat, **kw)
    if caps:
        if r0 > 0: m.cap(P[0][:-1], mat, -d, **kw)
        if r1 > 0: m.cap(P[1][:-1], mat, d, **kw)

def revolve(m, center, axis, prof, mat, n=32, inside=False, flat=False, warp=None, up=None, **kw):
    """prof: list of (distance along axis, radius)."""
    c = np.asarray(center, float); d = norm(axis)
    if up is None: u, v, d = frame(d)
    else: u = norm(np.cross(d, up)); v = np.cross(u, d)
    ca, sa = circle(n)
    P = np.stack([c + d * t + np.outer(ca * r, u) + np.outer(sa * r, v) for t, r in prof])
    if warp is not None: P = warp(P)
    if flat:
        for i in range(len(prof) - 1): m.grid(P[i:i + 2], mat, inside, **kw)
    else: m.grid(P, mat, inside, **kw)
    return P

def box(m, c, size, mat, ch=0.0, R=None, taper=None, shear=None, **kw):
    """Box with chamfered edges. taper=(sx, sz) scales the top face; shear=(dx, dz) moves the top face."""
    h = np.asarray(size, float) / 2; ch = min(ch, h.min() * .98)
    faces = []; pts = []
    if ch <= 0:
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1): pts.append((sx * h[0], sy * h[1], sz * h[2]))
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        P = np.array(pts, float)
    else:
        from scipy.spatial import ConvexHull
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    for k in range(3):
                        q = h.copy() - ch; q[k] = h[k]; pts.append(q * (sx, sy, sz))
        P = np.array(pts); hull = ConvexHull(P); groups = {}
        for simp, eq in zip(hull.simplices, hull.equations): groups.setdefault(tuple(np.round(eq[:3], 3) + 0.0), set()).update(simp)
        for nn, idx in groups.items():
            idx = list(idx); u, v, d = frame(np.array(nn)); cc = P[idx].mean(0)
            ang = [np.arctan2((P[i] - cc) @ v, (P[i] - cc) @ u) for i in idx]; o = [idx[i] for i in np.argsort(ang)]
            faces.append(o)
    if taper is not None or shear is not None:
        t = (P[:, 1] + h[1]) / (2 * h[1])
        if taper is not None: P[:, 0] *= 1 + (taper[0] - 1) * t; P[:, 2] *= 1 + (taper[1] - 1) * t
        if shear is not None: P[:, 0] += shear[0] * t; P[:, 2] += shear[1] * t
    if R is not None: P = P @ np.asarray(R, float).T
    P = P + np.asarray(c, float)
    cc = P.mean(0); ff = []
    for f in faces:
        q = P[list(f)]; n = np.cross(q[1] - q[0], q[2] - q[0]); ff.append(f if n @ (q.mean(0) - cc) > 0 else f[::-1])
    m.tris(P, ff, mat, **kw)

def plate(m, outline, thick, mat, **kw):
    """Thin prism from a planar outline (N,3); thickness along its normal, centred."""
    O = np.asarray(outline, float); n = np.zeros(3)
    for k in range(1, len(O) - 1): n = n + np.cross(O[k] - O[0], O[k + 1] - O[0])
    n = norm(n); A = O + n * thick / 2; B = O - n * thick / 2; k = len(O); P = np.vstack([A, B])
    faces = [tuple(range(k)), tuple(range(2 * k - 1, k - 1, -1))] + [(i + k, (i + 1) % k + k, (i + 1) % k, i) for i in range(k)]
    m.tris(P, faces, mat, **kw)

def ellipsoid(m, c, r, mat, n=12, k=8, half=None, **kw):
    th = np.linspace(0, np.pi, k + 1); ca, sa = circle(n)
    P = np.stack([np.stack([np.sin(t) * ca * r[0] + c[0], np.sin(t) * sa * r[1] + c[1], np.full(n + 1, -np.cos(t) * r[2] + c[2])], -1) for t in th])
    m.grid(P, mat, **kw)

def rot(axis, deg):
    a = np.radians(deg); x, y, z = norm(axis); c, s = np.cos(a), np.sin(a); C = 1 - c
    return np.array([[c + x * x * C, x * y * C - z * s, x * z * C + y * s], [y * x * C + z * s, c + y * y * C, y * z * C - x * s], [z * x * C - y * s, z * y * C + x * s, c + z * z * C]])

# ---------------------------------------------------------------- GLB
class Node:
    def __init__(s, name, M=None, mesh=None): s.name = name; s.M = np.eye(4) if M is None else M; s.mesh = mesh if mesh is not None else Mesh(); s.kids = []
    def add(s, n): s.kids.append(n); return n

def write_glb(path, roots, rootname):
    """Meshes are given in aircraft space; each node's world matrix M (rigid) becomes a local transform and vertices are re-expressed in it."""
    buf = bytearray(); views = []; acc = []; meshes = []; nodes = []
    def view(a, target):
        while len(buf) % 4: buf.append(0)
        o = len(buf); b = a.tobytes(); buf.extend(b); views.append({"buffer": 0, "byteOffset": o, "byteLength": len(b), "target": target}); return len(views) - 1
    def accessor(a, ct, ty, norm_=False, mm=False, target=34962):
        d = {"bufferView": view(a, target), "componentType": ct, "count": len(a) if ty != "SCALAR" else a.size, "type": ty}
        if norm_: d["normalized"] = True
        if mm: d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
        acc.append(d); return len(acc) - 1
    def emit(nd, parentM):
        L = np.linalg.inv(parentM) @ nd.M; d = {"name": nd.name}
        if not np.allclose(L, np.eye(4)): d["matrix"] = [float(x) for x in L.T.reshape(-1)]
        if nd.mesh.count:
            p, n, rest, arc, c, t = nd.mesh.arrays(); inv = np.linalg.inv(nd.M)
            lp = (p @ inv[:3, :3].T + inv[:3, 3]).astype('<f4'); ln = (n @ inv[:3, :3].T).astype('<f4')
            uv = np.stack([rest[:, 2], rest[:, 1]], -1).astype('<f4'); uv2 = np.stack([rest[:, 0], arc], -1).astype('<f4')
            pr = {"attributes": {"POSITION": accessor(lp, 5126, "VEC3", mm=True), "NORMAL": accessor(ln, 5126, "VEC3"), "TEXCOORD_0": accessor(uv, 5126, "VEC2"), "TEXCOORD_1": accessor(uv2, 5126, "VEC2"), "COLOR_0": accessor(c.astype('u1'), 5121, "VEC4", True)},
                  "indices": accessor(t.astype('<u4').reshape(-1), 5125, "SCALAR", target=34963), "material": 0}
            meshes.append({"name": nd.name, "primitives": [pr]}); d["mesh"] = len(meshes) - 1
        i = len(nodes); nodes.append(d); kids = [emit(k, nd.M) for k in nd.kids]
        if kids: d["children"] = kids
        return i
    top = Node(rootname); top.kids = roots; r = emit(top, np.eye(4))
    while len(buf) % 4: buf.append(0)
    g = {"asset": {"version": "2.0", "generator": "Halden Tower make_aircraft"}, "scene": 0, "scenes": [{"nodes": [r]}], "nodes": nodes, "meshes": meshes, "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(buf)}], "materials": [{"name": "paint", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1]}}]}
    j = json.dumps(g, separators=(',', ':')).encode()
    while len(j) % 4: j += b' '
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(buf))); f.write(struct.pack('<II', len(j), 0x4E4F534A)); f.write(j); f.write(struct.pack('<II', len(buf), 0x004E4942)); f.write(buf)
