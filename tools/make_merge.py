#!/usr/bin/env python3
"""Fewer things to draw, the same picture. Last step for the models of the rooms (tools/make_tower.py and tools/make_floors.py call it):

  families  surfaces that show the same pictures and differ only in tint, shine and size are one mesh, "cab__fam_abs" instead of plastic_black, plastic_grey, red ... The place in the list
            of tower/tower_materials.gd FAMILY goes into the alpha of the vertex colour (n / 255), tower/surf.gdshaderinc looks tint and shine up there.
  stair     (tower.glb) the steps and the walls of the stair hole leave the group "radar": they are what one sees of the radar room from most of the cab, see seen_from() in tower/tower.gd
  shade     one mesh per room that nobody sees and that throws the shadows of everything solid in it: flat faces without the cuts the light bake needs, nothing smaller than 20 mm.

  python3 tools/make_merge.py [FILE.glb ...]        a file that is done already is left alone
"""
import json, os, re, struct, sys, time
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = ("tower/tower.glb", "floors/l10.glb", "floors/l9.glb", "floors/l8.glb", "floors/l7.glb", "floors/lb.glb", "floors/land11.glb")
NO_GROUP = ("ext", "glass", "veil", "dyn")
# throws no shadow: the same list as in tower/tower.gd _load_model and floors/floors.gd _dress
NO_SHADE = {"clear_glass", "case_glass", "sky_ceiling", "star", "water", "print", "print2", "print3", "print_gloss", "print_glow", "print_cab", "engraved", "engraved_floor", "downlight", "downlight_cove", "cove", "lamp_glow", "mug_print"}
LEAVES = {"ph_anthurium_botany_01", "ph_calathea_orbifolia_01", "ph_fern_02", "ph_potted_plant_02_leaves"}       # cut out of their picture: they go on throwing their own shadow
STAIR = np.array([[-1.65, 47.0, 2.80], [2.95, 50.05, 4.10]])
SLAB = np.array([[-3.20, 47.0, 2.80], [3.00, 50.05, 4.20]])      # the boards round the hole reach further west, as far as the soffit over the flight
KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; MANY = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

def families():
    s = open(ROOT + "/tower/tower_materials.gd").read(); s = s[s.index("const FAMILY := {"):]; s = s[:s.index("\n}")]
    return {k: re.findall(r'"(\w+)"', v) for k, v in re.findall(r'"(\w+)": \[(.*?)\]', s)}

def read(path):
    d = open(path, "rb").read(); n = struct.unpack("<I", d[12:16])[0]; return json.loads(d[20:20 + n]), d[28 + n:]

def view(j, body, i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; t, w = KIND[a["componentType"]], MANY[a["type"]]; at = v.get("byteOffset", 0) + a.get("byteOffset", 0); step = v.get("byteStride", 0)
    if step and step != w * t().nbytes: q = np.frombuffer(body, np.uint8, step * (a["count"] - 1) + w * t().nbytes, at); return np.stack([np.frombuffer(q[k * step:k * step + w * t().nbytes].tobytes(), t) for k in range(a["count"])])
    return np.frombuffer(body, t, a["count"] * w, at).reshape(-1, w)

def islands(p, i):
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
    u, inv = np.unique(np.round(p, 5), axis=0, return_inverse=True); f = inv.reshape(-1)[i].reshape(-1, 3); r = np.concatenate([f[:, 0], f[:, 1]]); c = np.concatenate([f[:, 1], f[:, 2]])
    n, lab = connected_components(coo_matrix((np.ones(len(r)), (r, c)), shape=(len(u), len(u))), directed=False); return u, f, n, lab

def shade(parts, small=.02, weld=.006, flat=12.0, thin=.011):
    """One light mesh of [positions, indices] for the shadow maps, where a dot is 7 mm at best: islands smaller than that are left out, rounded edges become sharp ones, faces that lie in one plane
    are joined. Sheets thinner than `thin` keep both their sides."""
    import bpy, math
    lots = ([], []); k = [0, 0]; was = 0
    for p, i in parts:
        u, f, n, lab = islands(p, i); lo = np.full((n, 3), 9e9); hi = -lo; was += len(f)
        for a in range(3): np.minimum.at(lo[:, a], lab, u[:, a]); np.maximum.at(hi[:, a], lab, u[:, a])
        f = f[(hi - lo).max(1)[lab[f[:, 0]]] >= small]; f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]; l = lab[f[:, 0]]; a, b, c = (u[f[:, q]] - lo[l] for q in range(3)); x = np.cross(b - a, c - a)
        vol = np.zeros(n); ar = np.zeros(n); np.add.at(vol, l, np.einsum("ij,ij->i", a, np.cross(b, c)) / 6); np.add.at(ar, l, np.linalg.norm(x, axis=1) / 2); fine = (2 * np.abs(vol) < thin * ar)[l]
        for q, w in ((0, ~fine), (1, fine)): lots[q].append((u, f[w] + k[q])); k[q] += len(u)
    V, I, at = [], [], 0
    for q, lot in enumerate(lots):
        F = np.concatenate([f for _, f in lot])
        if not len(F): continue
        P = np.concatenate([u for u, _ in lot]); used, inv = np.unique(F, return_inverse=True); P, F = P[used], inv.reshape(-1, 3)
        bpy.ops.wm.read_factory_settings(use_empty=True); me = bpy.data.meshes.new("shade"); me.from_pydata(P.tolist(), [], F.tolist()); me.update(); o = bpy.data.objects.new("shade", me); bpy.context.collection.objects.link(o)
        if q == 0: w = o.modifiers.new("weld", "WELD"); w.merge_threshold = weld; w.mode = "CONNECTED"
        m = o.modifiers.new("flat", "DECIMATE"); m.decimate_type = "DISSOLVE"; m.angle_limit = math.radians(flat); t = o.modifiers.new("tri", "TRIANGULATE"); t.quad_method = "BEAUTY"
        e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); v = np.empty(len(e.vertices) * 3, np.float32); e.vertices.foreach_get("co", v); g = np.empty(len(e.polygons) * 3, np.int32); e.polygons.foreach_get("vertices", g)
        V.append(v.reshape(-1, 3)); I.append(g.astype(np.uint32) + at); at += len(V[-1])
    return np.concatenate(V), np.concatenate(I), was

def split(nodes):
    """radar, cab -> radar, cab, stair, triangle by triangle. Of the cab only the walls of the hole below its floor: one sees them from below everywhere"""
    for n in [n for n in nodes if n.startswith(("radar__", "cab__"))]:
        p = nodes[n][0]; t = p["i"].reshape(-1, 3); q = p["POSITION"][t]; k = ((q.max(1) > STAIR[0]) & (q.min(1) < STAIR[1])).all(1); room, m = n.split("__", 1)
        c = q.mean(1)
        if room == "radar": k |= (c > SLAB[0]).all(1) & (c < SLAB[1]).all(1) & (c[:, 1] > 48.57)
        else: k &= (q[:, :, 1].max(1) < 50.012) & (q[:, :, 1].min(1) < 49.97) & (c > SLAB[0]).all(1) & (c < SLAB[1]).all(1)
        if not k.any(): continue
        del nodes[n]
        for g, f in ((room, ~k), ("stair", k)):
            if f.any(): u, i = np.unique(t[f], return_inverse=True); nodes.setdefault(g + "__" + m, []).append({**{a: v[u] for a, v in p.items() if a != "i"}, "i": i.reshape(-1).astype(np.uint32)})

def merge(path):
    j, body = read(path); extra = j["asset"].setdefault("extras", {}); name = os.path.basename(path); t0 = time.time()
    if extra.get("merged"): print("already merged", name); return
    fam = families(); where = {m: (f, n) for f, l in fam.items() for n, m in enumerate(l)}; nodes = {}; had = 0
    for nd in j["nodes"]:
        if "mesh" in nd: assert not any(k in nd for k in ("translation", "rotation", "scale", "matrix")), nd["name"] + " is moved"; nodes[nd["name"]] = [{**{k: view(j, body, v) for k, v in p["attributes"].items()}, "i": view(j, body, p["indices"]).reshape(-1).astype(np.uint32)} for p in j["meshes"][nd["mesh"]]["primitives"]]
    out = {}; casters = {}; had = len(nodes)
    if name == "tower.glb": split(nodes)
    for n, p in [(n, p) for n, l in nodes.items() for p in l]:
        g, _, m = n.partition("__")
        if g.startswith(NO_GROUP) or not m: out.setdefault(n, []).append(p); continue
        if m not in NO_SHADE and not m.startswith("led_") and m not in LEAVES: casters.setdefault(g, []).append((p["POSITION"], p["i"]))
        if m not in where: out.setdefault(n, []).append(p); continue
        f, k = where[m]; c = p["COLOR_0"].copy(); top = {np.uint8: 255, np.uint16: 65535}.get(c.dtype.type, 1.0); c = c if c.shape[1] == 4 else np.hstack([c, np.zeros((len(c), 1), c.dtype)]); c[:, 3] = round(top * k / 255) if top > 1 else k / 255
        out.setdefault(g + "__fam_" + f, []).append({**p, "COLOR_0": c})
    for g, l in casters.items(): q, i, was = shade(l); out[g + "__shade"] = [{"POSITION": q, "i": i}]; print(f"  {g}: {len(l)} meshes throw their shadow as one, {was} triangles -> {len(i) // 3}")
    for n, l in out.items():
        off = np.cumsum([0] + [len(p["POSITION"]) for p in l]); out[n] = {**{k: np.concatenate([p[k] for p in l]) for k in l[0] if k != "i"}, "i": np.concatenate([p["i"] + o for p, o in zip(l, off)])}
    extra["merged"] = 1; extra["grain"] = 1; size = save(path, j, out); print(f"{name}: {had} meshes -> {len(out)}, {len(body) // 1024} -> {size // 1024} KB, {time.time() - t0:.0f} s")

def load(path):
    """The file and its meshes as {name: {POSITION, NORMAL, ..., i}}; only for models that stand where they are made."""
    j, body = read(path); out = {}
    for nd in j["nodes"]:
        if "mesh" not in nd: continue
        assert not any(k in nd for k in ("translation", "rotation", "scale", "matrix")) and len(j["meshes"][nd["mesh"]]["primitives"]) == 1, nd["name"]; p = j["meshes"][nd["mesh"]]["primitives"][0]
        out[nd["name"]] = {**{k: view(j, body, v) for k, v in p["attributes"].items()}, "i": view(j, body, p["indices"]).reshape(-1).astype(np.uint32)}
    return j, out

def save(path, j, out):
    js = {"asset": j["asset"], "scene": 0, "scenes": [{"nodes": list(range(len(out)))}], "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "buffers": [], "materials": []}; blob = bytearray(); mats = {}
    if j.get("extensionsUsed"): js["extensionsUsed"] = j["extensionsUsed"]
    def put(a, kind, target, norm=False):
        while len(blob) % 4: blob.append(0)
        js["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target}); blob.extend(a.tobytes()); d = {"bufferView": len(js["bufferViews"]) - 1, "componentType": {v: k for k, v in KIND.items()}[a.dtype.type], "count": len(a), "type": kind}
        if norm: d["normalized"] = True
        if kind == "VEC3" and target == 34962: d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        js["accessors"].append(d); return len(js["accessors"]) - 1
    for n, p in out.items():
        i = p["i"].reshape(-1, 1).astype(np.uint16 if len(p["POSITION"]) < 65535 else np.uint32); m = n.split("__")[1]; mats.setdefault(m, len(mats)); at = {k: put(np.ascontiguousarray(v), "VEC%d" % v.shape[1], 34962, k.startswith("COLOR") and v.dtype != np.float32) for k, v in p.items() if k != "i"}
        js["meshes"].append({"name": n, "primitives": [{"attributes": at, "indices": put(i, "SCALAR", 34963), **({"material": mats[m]} if "materials" in j else {})}]}); js["nodes"].append({"name": n, "mesh": len(js["meshes"]) - 1})
    if "materials" in j: js["materials"] = [{"name": m, "doubleSided": True} for m in mats]
    else: del js["materials"]
    js["buffers"] = [{"byteLength": len(blob)}]; t = json.dumps(js, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4); blob += b"\0" * (-len(blob) % 4)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(blob)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(blob), b"BIN\0") + bytes(blob)); return len(blob)

if __name__ == "__main__":
    for f in sys.argv[1:] or [os.path.join(ROOT, "assets", k) for k in FILES]: merge(f)
