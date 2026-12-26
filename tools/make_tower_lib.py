"""Small modelling kit used by tools/make_tower.py (Blender as a module).

Everything is modelled in GODOT coordinates (x east, y up, z south, metres). Each primitive gets box-projected UVs in
metres in its own local frame, bevels, area-weighted normals, and enough tessellation to carry light baked per vertex.
"""
import math, random
from collections import defaultdict
import bpy, bmesh, numpy as np
from mathutils import Matrix, Vector, Quaternion

T225 = math.tan(math.radians(22.5))
TESS = [0.22]          # current maximum edge length for baking


def T(x=0, y=0, z=0): return Matrix.Translation((x, y, z))
def RX(d): return Matrix.Rotation(math.radians(d), 4, 'X')
def RY(d): return Matrix.Rotation(math.radians(d), 4, 'Y')
def RZ(d): return Matrix.Rotation(math.radians(d), 4, 'Z')
def S(x, y=None, z=None):
    y = x if y is None else y; z = x if z is None else z
    return Matrix.Diagonal((x, y, z, 1))


def face(h):
    """Frame of an octagon face: x = right when looking out, y = up, -z = outwards (so z=-d)."""
    return RY(-h)


class Scene:
    def __init__(s):
        s.groups = defaultdict(lambda: {"v": [], "f": [], "uv": [], "n": [], "nv": 0})
        s.stack = [Matrix.Identity(4)]
        s.group = "cab"

    # ---- transform stack
    def push(s, m): s.stack.append(s.stack[-1] @ m); return s
    def pop(s): s.stack.pop()
    def at(s, m): return _At(s, m)
    def M(s): return s.stack[-1]

    # ---- emit a bmesh
    def emit(s, bm, mat, m=None, uv="box", smooth=42.0, tess=None, group=None, uvs=None):
        t = TESS[0] if tess is None else tess
        if t > 0: tessellate(bm, t)
        bm.normal_update()
        g = s.groups[(group or s.group, mat)]
        M = s.M() @ (m or Matrix.Identity(4))
        N = M.to_3x3().inverted().transposed()
        base = g["nv"]
        bm.verts.index_update()
        for v in bm.verts: g["v"].append(tuple(M @ v.co))
        g["nv"] += len(bm.verts)
        cs = math.cos(math.radians(smooth))
        flip = M.to_3x3().determinant() < 0
        lay = bm.loops.layers.uv.active
        area = {f: f.calc_area() for f in bm.faces}
        for f in bm.faces:
            fn = f.normal
            idx, uvl, nl = [], [], []
            ax = max(range(3), key=lambda i: abs(fn[i]))
            for l in f.loops:
                co = l.vert.co
                if uv == "keep" and lay: u = tuple(l[lay].uv)
                elif ax == 0: u = (co.z, co.y)
                elif ax == 1: u = (co.x, co.z)
                else: u = (co.x, co.y)
                n = Vector((0, 0, 0))
                for lf in l.vert.link_faces:
                    if lf is f or lf.normal.dot(fn) > cs: n += lf.normal * area[lf]
                n = (N @ n)
                n = n.normalized() if n.length > 1e-9 else (N @ fn).normalized()
                idx.append(base + l.vert.index); uvl.append(u); nl.append(tuple(n))
            if flip: idx.reverse(); uvl.reverse(); nl.reverse()
            g["f"].append(idx); g["uv"].extend(uvl); g["n"].extend(nl)
        bm.free()

    # ---- primitives (all centred on their local origin unless said otherwise)
    def box(s, size, mat, m=None, bevel=0.004, seg=2, **k):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        b = min(bevel, min(size) * 0.45)
        if b > 0.0002: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
        s.emit(bm, mat, m, **k)

    def boxa(s, a, b, mat, bevel=0.004, **k):
        """Box from corner a to corner b."""
        c = [(a[i] + b[i]) / 2 for i in range(3)]; d = [abs(b[i] - a[i]) for i in range(3)]
        s.box(d, mat, T(*c), bevel, **k)

    def prism(s, poly, h, mat, m=None, bevel=0.0, seg=2, **k):
        """Polygon in the XY plane (counter-clockwise), extruded along Z from -h/2 to h/2."""
        bm = bmesh.new()
        vs = [bm.verts.new((p[0], p[1], -h / 2)) for p in poly]
        f = bm.faces.new(vs)
        r = bmesh.ops.extrude_face_region(bm, geom=[f])
        for e in r["geom"]:
            if isinstance(e, bmesh.types.BMVert): e.co.z = h / 2
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel > 0:
            es = [e for e in bm.edges if e.calc_face_angle(0) > 0.6]
            bmesh.ops.bevel(bm, geom=es, offset=bevel, segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
        s.emit(bm, mat, m, **k)

    def rbox(s, size, r, mat, m=None, bevel=0.004, seg=2, rs=5, **k):
        """Box whose four Z-parallel edges are rounded with radius r."""
        s.prism(rrect(size[0], size[1], r, rs), size[2], mat, m, bevel, seg, **k)

    def cyl(s, r, h, mat, m=None, seg=24, bevel=0.0, r2=None, caps=True, **k):
        """Cylinder along Y."""
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
        if bevel > 0:
            es = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.9]
            bmesh.ops.bevel(bm, geom=es, offset=bevel, segments=2, profile=0.5, affect='EDGES', clamp_overlap=True)
        bmesh.ops.rotate(bm, matrix=Matrix.Rotation(-math.pi / 2, 3, 'X'), verts=bm.verts[:])
        s.emit(bm, mat, m, **k)

    def rod(s, a, b, r, mat, seg=12, bevel=0.0, r2=None, **k):
        a, b = Vector(a), Vector(b); d = b - a
        q = Vector((0, 1, 0)).rotation_difference(d.normalized())
        s.cyl(r, d.length, mat, Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4(), seg, bevel, r2, **k)

    def lathe(s, prof, mat, m=None, seg=28, **k):
        """Profile [(r, y)...] listed from bottom to top on the outside, spun round Y."""
        bm = bmesh.new(); rings = []
        for r, y in prof:
            if r < 1e-5: rings.append([bm.verts.new((0, y, 0))])
            else: rings.append([bm.verts.new((r * math.cos(a), y, r * math.sin(a))) for a in [2 * math.pi * i / seg for i in range(seg)]])
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                q = [a[i % len(a)], b[i % len(b)], b[j % len(b)], a[j % len(a)]]
                q = [v for n, v in enumerate(q) if v not in q[:n]]
                if len(q) > 2: bm.faces.new(q)
        s.emit(bm, mat, m, **k)

    def tube(s, pts, r, mat, m=None, seg=10, closed=False, **k):
        """Round tube along a polyline; r may be a list."""
        P = [Vector(p) for p in pts]; n = len(P)
        bm = bmesh.new(); rings = []; up = None
        for i in range(n):
            a = P[i - 1] if (i > 0 or closed) else P[i]; b = P[(i + 1) % n] if (i < n - 1 or closed) else P[i]
            t = (b - a).normalized()
            if up is None:
                up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            side = t.cross(up).normalized(); up = side.cross(t).normalized()
            rr = r[i] if isinstance(r, (list, tuple)) else r
            rings.append([bm.verts.new(P[i] + (side * math.cos(x) + up * math.sin(x)) * rr) for x in [2 * math.pi * j / seg for j in range(seg)]])
        for i in range(n if closed else n - 1):
            a, b = rings[i], rings[(i + 1) % n]
            for j in range(seg):
                q = (j + 1) % seg
                bm.faces.new([a[j], a[q], b[q], b[j]])
        if not closed: bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        s.emit(bm, mat, m, **k)

    def surf(s, fn, nu, nv, mat, m=None, thick=0.0, closed_u=False, flip=False, **k):
        """Grid surface fn(u,v)->(x,y,z), u,v in 0..1, optional thickness."""
        bm = bmesh.new(); g = []; lay = bm.loops.layers.uv.new("UVMap")
        for i in range(nu + (0 if closed_u else 1)):
            g.append([bm.verts.new(fn(i / nu, j / nv)) for j in range(nv + 1)])
        for i in range(nu):
            i2 = (i + 1) % len(g)
            for j in range(nv):
                q = [(g[i][j], i, j), (g[i2][j], i + 1, j), (g[i2][j + 1], i + 1, j + 1), (g[i][j + 1], i, j + 1)]
                if flip: q.reverse()
                fc = bm.faces.new([a[0] for a in q])
                for l, a in zip(fc.loops, q): l[lay].uv = (a[1] / nu, a[2] / nv)
        if closed_u and not thick:      # a closed body must face outwards, whichever way round it was described
            c = sum((v.co for v in bm.verts), Vector()) / len(bm.verts); bm.normal_update()
            if sum(f.calc_area() * f.normal.dot(f.calc_center_median() - c) for f in bm.faces) < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        if thick:
            bm.normal_update()
            bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        s.emit(bm, mat, m, **k)

    def quads(s, polys, mat, m=None, **k):
        """Loose polygons, wound so that the front is counter-clockwise."""
        bm = bmesh.new()
        for p in polys: bm.faces.new([bm.verts.new(v) for v in p])
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        s.emit(bm, mat, m, **k)

    def decal(s, w, h, uvrect, mat, m=None, curl=0.0, tess=0.15):
        """Rectangle facing +Z with atlas coordinates (u0,v0,u1,v1), v downwards as in the image."""
        bm = bmesh.new(); nx, ny = max(1, int(w / 0.12)), max(1, int(h / 0.12))
        if curl: ny = max(ny, 6)
        lay = bm.loops.layers.uv.new("UVMap"); g = []
        for i in range(nx + 1):
            g.append([bm.verts.new((w * (i / nx - 0.5), h * (j / ny - 0.5), curl * (1 - j / ny) ** 2)) for j in range(ny + 1)])
        u0, v0, u1, v1 = uvrect
        for i in range(nx):
            for j in range(ny):
                f = bm.faces.new([g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]])
                for l, (a, b) in zip(f.loops, [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]):
                    l[lay].uv = (u0 + (u1 - u0) * a / nx, v1 + (v0 - v1) * b / ny)
        s.emit(bm, mat, m, uv="keep", tess=0)

    def ring(s, prof, faces, mat, t0=None, t1=None, closed=False, caps=False, **k):
        """Extrude a profile [(d, y)...] along octagon faces; mitred at the corners because half length = d*tan(22.5).
        Seen from the centre looking out, the front of the surface is on the left of the profile direction (d outwards, y up)."""
        for h in faces:
            bm = bmesh.new(); L = []; R = []
            for d, y in prof:
                hl = d * T225
                a = -hl if t0 is None else max(-hl, t0); b = hl if t1 is None else min(hl, t1)
                L.append(bm.verts.new((a, y, -d))); R.append(bm.verts.new((b, y, -d)))
            n = len(prof)
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                bm.faces.new([L[i], R[i], R[j], L[j]])
            if caps:
                bm.faces.new(L); bm.faces.new(list(reversed(R)))
            s.emit(bm, mat, face(h), smooth=30.0, **k)


class _At:
    def __init__(a, s, m): a.s, a.m = s, m
    def __enter__(a): a.s.push(a.m); return a.s
    def __exit__(a, *x): a.s.pop()


def octa(sc, d, y, mat, up=True, hole=None, group=None, tess=None):
    """Horizontal octagon with inner radius d, optionally with a rectangular hole (x0, z0, x1, z1). UVs are global metres."""
    bm = bmesh.new(); R = d / math.cos(math.radians(22.5)); vs = []
    for i in range(8):
        a = math.radians(22.5 + 45 * i); vs.append(bm.verts.new((R * math.cos(a), y, R * math.sin(a))))
    bm.faces.new(vs[::-1] if up else vs)
    if hole:
        x0, z0, x1, z1 = hole
        for co, no in (((x0, 0, 0), (1, 0, 0)), ((x1, 0, 0), (1, 0, 0)), ((0, 0, z0), (0, 0, 1)), ((0, 0, z1), (0, 0, 1))):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=co, plane_no=no)
        bm.faces.ensure_lookup_table(); kill = [f for f in bm.faces if x0 < f.calc_center_median().x < x1 and z0 < f.calc_center_median().z < z1]
        bmesh.ops.delete(bm, geom=kill, context='FACES')
    sc.emit(bm, mat, tess=tess, group=group)


def frame(sc, w, h, border, depth, mat, m=None, r=0.012, lip=0.004, bevel=0.0025, back=True, **k):
    """Picture-frame ring round a w x h opening: the front lies at z = lip, the back at z = lip - depth."""
    n = 4; O = lambda g, rr: rrect(w + 2 * g, h + 2 * g, max(rr, 0.0005), n)
    loops = [(O(border, r), lip - depth), (O(border, r), lip - bevel), (O(border - bevel * 0.3, r), lip - bevel * 0.3), (O(border - bevel, r), lip), (O(bevel, 0.001), lip), (O(0, 0.001), lip - bevel), (O(-0.001, 0.0006), lip - min(depth, lip + 0.004))]
    bm = bmesh.new(); L = [[bm.verts.new((p[0], p[1], z)) for p in P] for P, z in loops]; N = len(L[0])
    for a, b in zip(L, L[1:]):
        for i in range(N): j = (i + 1) % N; bm.faces.new([a[i], a[j], b[j], b[i]])
    if back: bm.faces.new(L[0][::-1])
    sc.emit(bm, mat, m, smooth=50, **k)


def beam(sc, a, b, w, d, mat, up=(0, 1, 0), bevel=0.004, **k):
    """Box section w (sideways) x d (along 'up') between two points."""
    a, b = Vector(a), Vector(b); z = (b - a).normalized(); x = Vector(up).cross(z).normalized(); y = z.cross(x)
    m = Matrix((x, y, z)).transposed().to_4x4(); m.translation = (a + b) / 2
    sc.box((w, d, (b - a).length), mat, m, bevel, **k)


def rrect(w, h, r, n=5):
    r = min(r, w / 2 - 1e-4, h / 2 - 1e-4); out = []
    for cx, cy, a0 in [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)]:
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n); out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out


def smooth(pts, n=6, closed=False):
    """Catmull-Rom through the points."""
    P = [Vector(p) for p in pts]; out = []; N = len(P)
    for i in range(N if closed else N - 1):
        g = (lambda j: P[j % N]) if closed else (lambda j: P[min(max(j, 0), N - 1)])
        a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2)
        for k in range(n):
            t = k / n
            out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    if not closed: out.append(P[-1])
    return [tuple(p) for p in out]


def tessellate(bm, step):
    """Slices the mesh on a regular grid so that no edge is much longer than step."""
    if not bm.verts: return
    for ax in range(3):
        lo = min(v.co[ax] for v in bm.verts); hi = max(v.co[ax] for v in bm.verts); n = int(math.ceil((hi - lo) / step - 0.35))
        if n < 2: continue
        no = Vector((0, 0, 0)); no[ax] = 1.0
        for i in range(1, n):
            co = Vector((0, 0, 0)); co[ax] = lo + (hi - lo) * i / n
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=co, plane_no=no)


# ------------------------------------------------------------------ to Blender, bake, export
def build_objects(sc, skip=()):
    obs = {}
    for (grp, mat), g in sc.groups.items():
        if grp in skip: continue
        name = grp + "__" + mat
        me = bpy.data.meshes.new(name)
        v = [(p[0], -p[2], p[1]) for p in g["v"]]
        me.from_pydata(v, [], g["f"])
        uv = me.uv_layers.new(name="UVMap")
        a = np.array(g["uv"], dtype=np.float32); a[:, 1] = 1.0 - a[:, 1]   # glTF flips v back
        uv.data.foreach_set("uv", a.ravel())
        me.shade_smooth()
        me.normals_split_custom_set([(n[0], -n[2], n[1]) for n in g["n"]])
        m = bpy.data.materials.get(mat) or bpy.data.materials.new(mat)
        me.materials.append(m)
        ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); obs[name] = ob
    return obs


def tri_count(obs):
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs.values())
