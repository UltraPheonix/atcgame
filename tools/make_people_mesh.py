"""Skeleton, skinning, face shapes and the GLB writer for tools/make_people.py.

From here on everything is in game axes: y up, a person faces -z, their left hand is at -x, metres, floor at y = 0.
Bones rest without any rotation, so a pose is simply one turn per bone around the world axes.
"""
import json, struct
import numpy as np
from scipy.spatial import cKDTree

SIDES = ("L", "R")
FINGERS = [f"f{i}{j}" for i in range(1, 6) for j in range(1, 4)]
# name: (parent, source joint, source bones whose skin weights it takes over)
_FACE = ["head", "jaw"] + [x + s for x in ("levator02", "levator03", "levator04", "levator05", "levator06", "oculi01", "oculi02", "orbicularis03", "orbicularis04", "oris03", "oris04", "oris06", "oris07", "risorius02", "risorius03", "special05", "special06", "temporalis01", "temporalis02", "tongue05", "tongue06", "tongue07") for s in (".L", ".R")] + ["oris01", "oris02", "oris05", "oris06", "special01", "special03", "special04", "tongue00", "tongue01", "tongue02", "tongue03", "tongue04"]
BONES = {"hips": (None, "root____head", ["root", "pelvis.L", "pelvis.R", "spine05"]), "spine1": ("hips", "spine04____head", ["spine04"]), "spine2": ("spine1", "spine03____head", ["spine03"]), "spine3": ("spine2", "spine01____head", ["spine02", "spine01", "breast.L", "breast.R"]),
         "neck1": ("spine3", "neck01____head", ["neck01", "neck02"]), "neck2": ("neck1", "neck03____head", ["neck03"]), "head": ("neck2", "head____head", _FACE)}
for _s in SIDES: BONES["eye" + _s] = ("head", f"eye.{_s}____head", [f"eye.{_s}"])
for _s in SIDES:
    q = "." + _s
    BONES["clav" + _s] = ("spine3", f"clavicle{q}____head", ["clavicle" + q, "shoulder01" + q])
    BONES["uarm" + _s] = ("clav" + _s, f"upperarm01{q}____head", ["upperarm01" + q]); BONES["uarmt" + _s] = ("uarm" + _s, f"upperarm02{q}____head", ["upperarm02" + q])
    BONES["farm" + _s] = ("uarmt" + _s, f"lowerarm01{q}____head", ["lowerarm01" + q]); BONES["farmt" + _s] = ("farm" + _s, f"lowerarm02{q}____head", ["lowerarm02" + q])
    BONES["hand" + _s] = ("farmt" + _s, f"wrist{q}____head", ["wrist" + q] + [f"metacarpal{i}{q}" for i in range(1, 5)])
    for i in range(1, 6):
        for j in range(1, 4): BONES[f"f{i}{j}{_s}"] = (f"f{i}{j - 1}{_s}" if j > 1 else "hand" + _s, f"finger{i}-{j}{q}____head", [f"finger{i}-{j}{q}"])
for _s in SIDES:
    q = "." + _s; BONES["thigh" + _s] = ("hips", f"upperleg01{q}____head", ["upperleg01" + q, "upperleg02" + q]); BONES["shin" + _s] = ("thigh" + _s, f"lowerleg01{q}____head", ["lowerleg01" + q, "lowerleg02" + q])
    BONES["foot" + _s] = ("shin" + _s, f"foot{q}____head", ["foot" + q]); BONES["toes" + _s] = ("foot" + _s, f"toe3-1{q}____head", [f"toe{i}-{j}{q}" for i in range(1, 6) for j in range(1, 4)])
NAMES = list(BONES); IDX = {n: i for i, n in enumerate(NAMES)}; PAR = [IDX[BONES[n][0]] if BONES[n][0] else -1 for n in NAMES]
FLIP = np.array([-1, 1, -1], np.float64)


def rot(axis, deg):
    a = np.asarray(axis, float); a = a / np.linalg.norm(a); t = np.radians(deg); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(t) * K + (1 - np.cos(t)) * K @ K
def rx(d): return rot((1, 0, 0), d)
def ry(d): return rot((0, 1, 0), d)
def rz(d): return rot((0, 0, 1), d)
def align(a, b):
    """Smallest turn that takes direction a to direction b."""
    a = np.asarray(a, float) / np.linalg.norm(a); b = np.asarray(b, float) / np.linalg.norm(b); c = np.cross(a, b); d = a @ b
    if np.linalg.norm(c) < 1e-8: return np.eye(3)
    return rot(c, np.degrees(np.arctan2(np.linalg.norm(c), d)))


class Body:
    """One person's bare shape: vertices, joints, weights."""
    def __init__(s, src, v):
        s.src = src; s.v = v * FLIP; J = {k: s.v[np.array(i)].mean(0) for k, i in src.meta["joints"].items()}; s.J = J
        s.pos = np.array([J[BONES[n][1]] for n in NAMES])
        s.W = np.zeros((len(v), len(NAMES)), np.float32)
        for n in NAMES:
            for b in BONES[n][2]:
                if b in src.w: i, w = src.w[b]; np.add.at(s.W[:, IDX[n]], i, w)
        t = s.W.sum(1); miss = t < 1e-4
        if miss.any(): d, k = cKDTree(s.v[~miss]).query(s.v[miss]); s.W[miss] = s.W[~miss][k]; t = s.W.sum(1)
        s.W /= t[:, None]
        s.body = s.fsel("body")

    def fsel(s, *names): return np.isin(s.src.fg, [s.src.groups.index(n) for n in names])

    def pose(s, q, move=(0, 0, 0)):
        """q: bone -> 3x3 turn relative to its parent. Gives 4x4 skin matrices."""
        G = np.zeros((len(NAMES), 4, 4))
        for i, n in enumerate(NAMES):
            L = np.eye(4); L[:3, :3] = q.get(n, np.eye(3)); p = PAR[i]; L[:3, 3] = s.pos[i] - (s.pos[p] if p >= 0 else 0) + (np.asarray(move) if p < 0 else 0); G[i] = L if p < 0 else G[p] @ L
        s.G = G.copy(); M = G.copy(); M[:, :3, 3] -= np.einsum("nij,nj->ni", G[:, :3, :3], s.pos); return M


def lbs(v, W, M):
    A = np.einsum("vb,bij->vij", W, M[:, :3, :]); return np.einsum("vij,vj->vi", A[:, :, :3], v) + A[:, :, 3]
def unlbs(v, W, M):
    A = np.einsum("vb,bij->vij", W, M[:, :3, :]); return np.linalg.solve(A[:, :, :3], (v - A[:, :, 3])[:, :, None])[:, :, 0]


# ------------------------------------------------------------------ faces: shapes from bone poses
SHAPES = {   # name: {pose unit: amount}
    "blinkL": {"LeftUpperLidClosed": 1.0, "LeftLowerLidUp": .45}, "blinkR": {"RightUpperLidClosed": 1.0, "RightLowerLidUp": .45},
    "wide": {"LeftUpperLidOpen": .8, "RightUpperLidOpen": .8}, "squint": {"LeftLowerLidUp": .8, "RightLowerLidUp": .8, "LeftCheekUp": .5, "RightCheekUp": .5, "LeftUpperLidClosed": .12, "RightUpperLidClosed": .12},
    "jaw": {"JawDrop": .55, "ChinDown": .15}, "ee": {"MouthLeftPullSide": .55, "MouthRightPullSide": .55, "UpperLipUp": .25, "lowerLipDown": .3}, "oo": {"LipsKiss": .7, "lowerLipForward": .15}, "press": {"lowerLipUp": .35, "lowerLipBackward": .35, "UpperLipBackward": .3},
    "teeth": {"UpperLipUp": .5, "lowerLipDown": .5}, "smile": {"MouthLeftPullUp": .5, "MouthRightPullUp": .5, "LeftCheekUp": .4, "RightCheekUp": .4, "MouthLeftPullSide": .25, "MouthRightPullSide": .25, "NasolabialDeepener": .2},
    "sad": {"MouthLeftPullDown": .5, "MouthRightPullDown": .5, "ChinDown": .0}, "browUp": {"LeftOuterBrowUp": .7, "RightOuterBrowUp": .7, "LeftInnerBrowUp": .7, "RightInnerBrowUp": .7}, "browDown": {"LeftBrowDown": .7, "RightBrowDown": .7, "NoseWrinkler": .15}, "worry": {"LeftInnerBrowUp": .9, "RightInnerBrowUp": .9, "LeftBrowDown": .25, "RightBrowDown": .25},
}


class FaceRig:
    """The source's 163 bone face, used once per person to work out the shapes."""
    def __init__(s, body):
        src = body.src; s.b = body; B = src.meta["bones"]; s.names = []
        def add(n):
            if n in s.names: return
            p = B[n][2]
            if p: add(p)
            s.names.append(n)
        for n in B: add(n)
        s.par = [s.names.index(B[n][2]) if B[n][2] else -1 for n in s.names]; s.pos = np.array([body.J[B[n][0]] * FLIP for n in s.names])     # source axes here
        s.units = src.meta["face"]; s.rot = {n: v for n, v in src.facepose.items() if n in s.names}
        s.wi = [(s.names.index(k), i, w) for k, (i, w) in src.w.items()]

    def deltas(s, mix, v):
        """v: vertices in game axes. Several units are added up as separate movements, which is what the source does too."""
        out = np.zeros_like(v); vs = v * FLIP; tot = np.zeros(len(v)); 
        for _, i, w in s.wi: np.add.at(tot, i, w)
        for u, amt in mix.items():
            f = s.units.index(u); G = []
            for k, n in enumerate(s.names):
                L = np.eye(4)
                if n in s.rot:
                    r, order = s.rot[n]; R = np.eye(3)
                    for a, ax in zip(r[min(f, len(r) - 1)], order): R = R @ rot({"X": (1, 0, 0), "Y": (0, 1, 0), "Z": (0, 0, 1)}[ax], a * amt)
                    L[:3, :3] = R
                p = s.par[k]; L[:3, 3] = s.pos[k] - (s.pos[p] if p >= 0 else 0); G.append(L if p < 0 else G[p] @ L)
            d = np.zeros_like(vs)
            for k, i, w in s.wi:
                M = G[k]
                if np.allclose(M[:3, :3], np.eye(3), atol=1e-7) and np.allclose(M[:3, 3], s.pos[k], atol=1e-7): continue
                x = vs[i]; d[i] += ((x - s.pos[k]) @ M[:3, :3].T + M[:3, 3] - x) * (w / np.maximum(tot[i], 1e-6))[:, None]
            out += d * FLIP
        return out


# ------------------------------------------------------------------ mesh helpers
def tris(quads):
    q = np.asarray(quads); t = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); return t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
def normals(v, t, weld=None):
    """Smooth normals; weld maps split vertices (uv seams) back to one."""
    n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]); w = weld if weld is not None else np.arange(len(v)); o = np.zeros((w.max() + 1, 3))
    for k in range(3): np.add.at(o, w[t[:, k]], n)
    o = o[w]; return o / np.maximum(np.linalg.norm(o, axis=1), 1e-12)[:, None]
def neighbours(quads, n):
    import scipy.sparse as sp
    q = np.asarray(quads); r = np.concatenate([q[:, i] for i in range(q.shape[1])]); c = np.concatenate([q[:, (i + 1) % q.shape[1]] for i in range(q.shape[1])]); ok = r != c; r, c = r[ok], c[ok]
    m = sp.coo_matrix((np.ones(2 * len(r)), (np.r_[r, c], np.r_[c, r])), (n, n)).tocsr(); m.data[:] = 1; d = np.asarray(m.sum(1)).ravel(); return sp.diags(1 / np.maximum(d, 1)) @ m
def smooth(x, A, n=1, k=.5, mask=None):
    m = 1 if mask is None else mask[:, None] if x.ndim > 1 else mask
    for _ in range(n): x = x + (A @ x - x) * k * m
    return x


class Mesh:
    """What gets written: one surface. Arrays per corner-vertex."""
    def __init__(s, name, v, t, n=None, uv=None, uv2=None, col=None, W=None, bone=None, shapes=None, weld=None):
        s.name = name; s.v = np.asarray(v, np.float64); s.t = np.asarray(t, np.int64); s.weld = weld; s.n = normals(s.v, s.t, weld) if n is None else np.asarray(n); k = len(s.v)
        s.uv = np.zeros((k, 2)) if uv is None else np.asarray(uv); s.uv2 = uv2; s.col = np.ones((k, 4)) if col is None else np.asarray(col); s.shapes = shapes or {}
        if W is None: W = np.zeros((k, len(NAMES)), np.float32); W[:, IDX[bone]] = 1
        s.W = W

    def used_only(s):
        u = np.unique(s.t); m = np.full(len(s.v), -1); m[u] = np.arange(len(u)); s.t = m[s.t]
        for a in ("v", "n", "uv", "uv2", "col", "W"):
            if getattr(s, a) is not None: setattr(s, a, getattr(s, a)[u])
        s.weld = None if s.weld is None else np.unique(s.weld[u], return_inverse=True)[1]; s.shapes = {k: x[u] for k, x in s.shapes.items()}; return s


def join(name, ms, tag=None):
    """Several surfaces as one draw call. tag: list of numbers put into uv2.x so the shader can tell them apart."""
    off = np.cumsum([0] + [len(m.v) for m in ms[:-1]]); keys = set().union(*[m.shapes.keys() for m in ms]) if any(m.shapes for m in ms) else set()
    r = Mesh(name, np.concatenate([m.v for m in ms]), np.concatenate([m.t + o for m, o in zip(ms, off)]), np.concatenate([m.n for m in ms]), np.concatenate([m.uv for m in ms]), None, np.concatenate([m.col for m in ms]), np.concatenate([m.W for m in ms]))
    if tag is not None or any(m.uv2 is not None for m in ms): r.uv2 = np.concatenate([m.uv2 if m.uv2 is not None else np.tile([tag[i] if tag else 0, 0.], (len(m.v), 1)) for i, m in enumerate(ms)])
    r.shapes = {k: np.concatenate([m.shapes.get(k, np.zeros_like(m.v)) for m in ms]) for k in keys}; return r


def write_glb(path, body, meshes):
    """meshes: list of (node name, [Mesh, ...]) where the list becomes the surfaces of one node."""
    blob = bytearray(); views, acc = [], []
    def put(a, ctype, typ, target=None, mm=False):
        while len(blob) % 4: blob.append(0)
        b = a.tobytes(); v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(b)}
        if target: v["target"] = target
        views.append(v); blob.extend(b); d = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(a), "type": typ}
        if mm: d["min"] = a.min(0).tolist(); d["max"] = a.max(0).tolist()
        acc.append(d); return len(acc) - 1
    f32 = lambda a: np.ascontiguousarray(a, np.float32)
    nodes = []
    for i, n in enumerate(NAMES):
        p = PAR[i]; d = {"name": n, "translation": (body.pos[i] - (body.pos[p] if p >= 0 else 0)).astype(float).round(6).tolist()}; ch = [j for j, q in enumerate(PAR) if q == i]
        if ch: d["children"] = ch
        nodes.append(d)
    ibm = np.tile(np.eye(4, dtype=np.float32), (len(NAMES), 1, 1)); ibm[:, 3, :3] = -body.pos; skin = {"joints": list(range(len(NAMES))), "inverseBindMatrices": put(ibm.reshape(-1, 16), 5126, "MAT4"), "skeleton": 0}
    gm, mats = [], []; root = [0]
    for node, surf in meshes:
        prims, names = [], []
        for m in surf:
            m.used_only(); names = names or list(m.shapes); w = np.argsort(-m.W, 1)[:, :4]; ww = np.take_along_axis(m.W, w, 1).astype(np.float64); ww[ww < .004] = 0; ww /= ww.sum(1)[:, None]; w = np.where(ww > 0, w, 0)
            if m.name not in mats: mats.append(m.name)
            at = {"POSITION": put(f32(m.v), 5126, "VEC3", 34962, True), "NORMAL": put(f32(m.n), 5126, "VEC3", 34962), "TEXCOORD_0": put(f32(m.uv), 5126, "VEC2", 34962), "COLOR_0": put(np.ascontiguousarray(np.clip(m.col * 255 + .5, 0, 255).astype(np.uint8)), 5121, "VEC4", 34962), "JOINTS_0": put(np.ascontiguousarray(w.astype(np.uint8)), 5121, "VEC4", 34962), "WEIGHTS_0": put(f32(ww), 5126, "VEC4", 34962)}
            acc[at["COLOR_0"]]["normalized"] = True
            if m.uv2 is not None: at["TEXCOORD_1"] = put(f32(m.uv2), 5126, "VEC2", 34962)
            pr = {"attributes": at, "indices": put(np.ascontiguousarray(m.t.astype(np.uint32).ravel()), 5125, "SCALAR", 34963), "material": mats.index(m.name)}
            if m.shapes:
                pr["targets"] = []
                for k in names:
                    d = m.shapes[k]; nn = normals(m.v + d, m.t, m.weld) - normals(m.v, m.t, m.weld); nn[np.abs(nn) < 1e-4] = 0; nn[np.linalg.norm(d, axis=1) < 1e-7] = 0; pr["targets"].append({"POSITION": put(f32(d), 5126, "VEC3", 34962, True), "NORMAL": put(f32(nn), 5126, "VEC3", 34962)})
            prims.append(pr)
        g = {"name": node, "primitives": prims}
        if names and surf[0].shapes: g["extras"] = {"targetNames": names}; g["weights"] = [0.0] * len(names)
        gm.append(g); nodes.append({"name": node, "mesh": len(gm) - 1, "skin": 0}); root.append(len(nodes) - 1)
    js = {"asset": {"version": "2.0", "generator": "tools/make_people.py"}, "scene": 0, "scenes": [{"nodes": root}], "nodes": nodes, "meshes": gm, "skins": [skin], "materials": [{"name": n, "doubleSided": n in ("hair", "fuzz")} for n in mats], "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    j = json.dumps(js, separators=(",", ":")).encode(); j += b" " * (-len(j) % 4)
    while len(blob) % 4: blob.append(0)
    with open(path, "wb") as f: f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob))); f.write(struct.pack("<II", len(j), 0x4E4F534A)); f.write(j); f.write(struct.pack("<II", len(blob), 0x004E4942)); f.write(blob)
