"""Turns the grain of wood and the brushing of metal along the length of every part, gives each board its own piece of the texture and marks sawn ends.
Works on the finished models, only on their texture coordinates: no bake is needed. make_tower.py and make_floors.py call it after they export;
run it by hand after taking models from somewhere else:   python3 tools/make_grain.py [file.glb ...]      (a file that is already done is left alone)

Rules: u runs along the longest side of a face; a face at the end of a long solid part gets v >= 8, tower/surf_wood.gdshader shows the sawn end there;
coordinates that are not in metres (shells made from a grid) are brought to metres for every material with a texture."""
import json, os, struct, sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
WOOD = {"oak", "oak_mid", "oak_dark", "walnut"}
METAL = {"alu", "steel", "metal_light", "brass"}
LEAVE = {"print", "print_cab", "engraved", "engraved_floor", "print2", "print3", "print_gloss", "print_glow", "mug_print", "leaf", "leaf2", "glass", "clear_glass", "water", "case_glass", "sky_ceiling", "star", "frosted", "bark"}
FILES = ["tower/tower.glb"] + [f"floors/{k}.glb" for k in ("l7", "l8", "l9", "l10", "lb", "land11", "lift", "move")]

def groups(n, a, b): return connected_components(coo_matrix((np.ones(len(a), np.int8), (a, b)), shape=(n, n)), directed=False)[1]

def spans(value, group, count):
    lo = np.full(count, np.inf); hi = np.full(count, -np.inf); np.minimum.at(lo, group, value); np.maximum.at(hi, group, value); return hi - lo

def turn(P, UV, tri, mat):
    """New coordinates for one mesh, and how many islands were turned, ends, rescaled."""
    n = len(P); e = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]]]); isl = groups(n, e[:, 0], e[:, 1]); ni = isl.max() + 1
    _, weld = np.unique(np.round(P / 1e-4).astype(np.int64), axis=0, return_inverse=True); weld = weld.ravel(); part = groups(weld.max() + 1, weld[e[:, 0]], weld[e[:, 1]])[weld]; np_ = part.max() + 1
    a, b, c = (P[tri[:, i]] for i in range(3)); d1, d2 = b - a, c - a; w1, w2 = UV[tri[:, 1]] - UV[tri[:, 0]], UV[tri[:, 2]] - UV[tri[:, 0]]
    det = w1[:, 0] * w2[:, 1] - w1[:, 1] * w2[:, 0]; ok = np.abs(det) > 1e-12; det = np.where(ok, det, 1); du = (d1 * w2[:, 1:] - d2 * w1[:, 1:]) / det[:, None]; dv = (d2 * w1[:, :1] - d1 * w2[:, :1]) / det[:, None]     # metres of surface per unit of u, v
    nor = np.cross(d1, d2); area = np.linalg.norm(nor, axis=1) * .5; it = isl[tri[:, 0]]; wt = area * ok
    def mean(v): o = np.zeros((ni, 3)); np.add.at(o, it, v * wt[:, None]); return o
    def size(v): o = np.zeros(ni); np.add.at(o, it, np.linalg.norm(v, axis=1) * wt); return o / np.maximum(tot, 1e-12)
    tot = np.zeros(ni); np.add.at(tot, it, wt); su, sv = size(du), size(dv); U, V, N = mean(du), mean(dv), np.zeros((ni, 3)); np.add.at(N, it, nor)
    unit = lambda q: q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-12); straight = np.linalg.norm(U, axis=1) > .6 * su * tot; U, V, N = unit(U), unit(V), unit(N)
    out = UV.astype(np.float64).copy(); odd = (tot > 0) & ((su < .55) | (su > 1.7) | (sv < .55) | (sv > 1.7)); f = odd[isl]; out[f, 0] *= su[isl][f]; out[f, 1] *= sv[isl][f]
    if mat not in WOOD | METAL: return out, 0, 0, int(odd.sum())
    eu, ev = spans((P * U[isl]).sum(1), isl, ni), spans((P * V[isl]).sum(1), isl, ni); po = np.zeros(ni, int); po[isl] = part
    swap = (tot > 0) & (ev > 1.25 * eu) & (straight | odd)
    # how long is the whole part across this face, and is it solid?
    vol = np.zeros(np_); np.add.at(vol, part[tri[:, 0]], np.einsum("ij,ij->i", a, np.cross(b, c)) / 6); order = np.argsort(part, kind="stable"); cut = np.searchsorted(part[order], np.arange(np_ + 1)); end = np.zeros(ni, bool)
    if mat in WOOD:
        for i in np.nonzero(tot > 0)[0]:
            q = P[order[cut[po[i]]:cut[po[i] + 1]]]; en, cu, cv = (np.ptp(q @ x[i]) for x in (N, U, V)); end[i] = en > 1.6 * max(eu[i], ev[i]) and eu[i] > .6 * cu and ev[i] > .6 * cv and abs(vol[po[i]]) > .35 * en * cu * cv and en > .04
    s = swap[isl] & ~end[isl]; out[s] = np.stack([out[s, 1], -out[s, 0]], 1)      # a quarter turn, not a mirror
    # every part starts somewhere else in the texture
    mid = np.zeros((np_, 3)); np.add.at(mid, part, P); mid /= np.bincount(part, minlength=np_)[:, None]; r = np.sin(np.round(mid, 3) @ np.array([[127.1, 269.5], [311.7, 183.3], [74.7, 246.1]])) * 43758.5453; r -= np.floor(r)
    per = np.array([2.0, .5]) if mat in WOOD else np.array([.25, .25]); c0 = np.zeros((ni, 2)); np.add.at(c0, isl, out); c0 /= np.bincount(isl, minlength=ni)[:, None]
    out += (r * per)[part] - (np.floor(c0 / per) * per)[isl]; k = end[isl]; out[k] = out[k] - (c0 - np.floor(c0 / per) * per)[isl][k] - (r * per)[part][k] + (r * .8)[part][k] + [0, 8.6]
    if mat in WOOD: out[~k, 1] = np.minimum(out[~k, 1], 7.5)
    return out, int((swap & ~end).sum()), int(end.sum()), int(odd.sum())

def fix(path):
    d = bytearray(open(path, "rb").read()); nj = struct.unpack("<I", d[12:16])[0]; j = json.loads(d[20:20 + nj]); extra = j["asset"].setdefault("extras", {})
    if extra.get("grain"): print("already done", os.path.basename(path)); return
    body = bytearray(d[20 + nj + 8:]); kinds = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; many = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    def view(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; assert "byteStride" not in v or v["byteStride"] == 4 * many[a["type"]]; return np.frombuffer(body, kinds[a["componentType"]], a["count"] * many[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(a["count"], -1)
    total = np.zeros(3, int)
    for m in j["meshes"]:
        mat = (m["name"].split("__") + [""])[1]
        if mat in LEAVE or mat.startswith(("glass", "veil", "ph_")) or m["name"].startswith(("ext", "glass")): continue
        for p in m["primitives"]:
            A = p["attributes"]
            if "TEXCOORD_0" not in A: continue
            uv = view(A["TEXCOORD_0"]); new, *did = turn(view(A["POSITION"]).astype(np.float64), uv, view(p["indices"]).reshape(-1, 3).astype(np.int64), mat); uv[:] = new.astype(np.float32); total += did
            a = j["accessors"][A["TEXCOORD_0"]]
            if "min" in a: a["min"], a["max"] = uv.min(0).tolist(), uv.max(0).tolist()
    extra["grain"] = 1; t = json.dumps(j, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(body)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(body), b"BIN\0") + bytes(body)); print(f"{os.path.basename(path)}: {total[0]} faces turned, {total[1]} sawn ends, {total[2]} brought to metres")

if __name__ == "__main__":
    for f in sys.argv[1:] or [os.path.join(ROOT, "assets", k) for k in FILES]: fix(f)
