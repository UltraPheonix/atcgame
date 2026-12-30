"""Turns scanned plants (Poly Haven, CC0) into light ones for the airport: assets/plants/*.glb, their pictures, and cards for far away.
   python3 -I tools/make_plants.py FOLDER_WITH_THE_SCANS        (fir_tree_01: only the third tree of the file, bytes 445212268..478462203 as tail.bin)
A crown keeps one leaf in N, each one larger so that it covers the same; trunks are decimated. COLOR.r = how much sky a leaf sees, COLOR.g = chance.
cards.webp: every tree seen from three sides (columns) in one row per tree; COLOR and light are not in it."""
import json, math, os, sys
import numpy as np, bpy
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from PIL import Image, ImageDraw, ImageFilter
SRC = os.path.abspath(sys.argv[1]); OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "plants"); os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(3)

def read(n, node, file=None, off=0):
    g = json.load(open(f"{SRC}/{n}/{n}.gltf")); f = open(f"{SRC}/{n}/{file or n + '.bin'}", "rb").read(); nd = [x for x in g["nodes"] if x.get("name", "").startswith(node)][0]; out = {}
    def arr(a):
        ac = g["accessors"][a]; v = g["bufferViews"][ac["bufferView"]]; w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[ac["type"]]
        return np.frombuffer(f, {5123: np.uint16, 5125: np.uint32, 5126: np.float32}[ac["componentType"]], ac["count"] * w, v.get("byteOffset", 0) + ac.get("byteOffset", 0) - off).reshape(-1, w)
    for p in g["meshes"][nd["mesh"]]["primitives"]: a = p["attributes"]; out[p["material"]] = [arr(a["POSITION"]).astype(np.float64), arr(a["NORMAL"]).astype(np.float64), arr(a["TEXCOORD_0"]).astype(np.float64) if "TEXCOORD_0" in a else None, arr(p["indices"]).reshape(-1, 3).astype(np.int64)]
    return out

def parts(I, nv):
    m = coo_matrix((np.ones(len(I) * 2), (np.r_[I[:, 0], I[:, 1]], np.r_[I[:, 1], I[:, 2]])), shape=(nv, nv)); return connected_components(m, False)

def thin(P, keep, grow, flat=False):
    """Keeps a share of the loose parts and enlarges each about its middle. flat = replace every part by one quad that carries the same piece of the picture."""
    V, N, U, I = P; k, l = parts(I, len(V)); used = np.zeros(k, bool); used[l[I[:, 0]]] = True; ids = np.nonzero(used)[0]; pick = rng.choice(ids, min(keep, len(ids)), False); order = np.argsort(l, kind="stable"); start = np.searchsorted(l[order], np.arange(k + 1))
    if flat:
        v, n, u, i = [], [], [], []
        for q in pick:
            w = order[start[q]:start[q + 1]]; p, t = V[w], U[w]; c = p.mean(0); A = np.c_[t, np.ones(len(t))]; M, *_ = np.linalg.lstsq(A, p, rcond=None); lo, hi = t.min(0), t.max(0)
            co = np.array([[lo[0], lo[1], 1], [hi[0], lo[1], 1], [hi[0], hi[1], 1], [lo[0], hi[1], 1]]); pp = (co @ M - c) * grow + c; b = len(v) * 4
            nn = np.cross(pp[1] - pp[0], pp[3] - pp[0]); nn /= np.linalg.norm(nn) + 1e-9; v.append(pp); n.append(np.repeat([nn], 4, 0)); u.append(co[:, :2]); i.append([[b, b + 1, b + 2], [b, b + 2, b + 3]])
        return [np.concatenate(v), np.concatenate(n), np.concatenate(u), np.concatenate(i)]
    mask = np.zeros(k, bool); mask[pick] = True; I = I[mask[l[I[:, 0]]]]; W = np.unique(I); mp = np.zeros(len(V), np.int64); mp[W] = np.arange(len(W)); cen = np.zeros((k, 3)); cnt = np.bincount(l[W], minlength=k)
    for a in range(3): cen[:, a] = np.bincount(l[W], V[W, a], k) / np.maximum(cnt, 1)
    c = cen[l[W]]; return [(V[W] - c) * grow + c, N[W], U[W], mp[I]]

def small(P, most):
    """Only the loose parts with at most so many triangles: needles, no stalks."""
    V, N, U, I = P; k, l = parts(I, len(V)); c = np.bincount(l[I[:, 0]], minlength=k); I = I[c[l[I[:, 0]]] <= most]; W = np.unique(I); mp = np.zeros(len(V), np.int64); mp[W] = np.arange(len(W)); return [V[W], N[W], U[W], mp[I]]

def big(P, least):
    V, N, U, I = P; k, l = parts(I, len(V)); lo = np.full((k, 3), 1e9); hi = -lo
    for a in range(3): np.minimum.at(lo[:, a], l, V[:, a]); np.maximum.at(hi[:, a], l, V[:, a])
    s = np.linalg.norm(hi - lo, axis=1); I = I[s[l[I[:, 0]]] > least]; W = np.unique(I); mp = np.zeros(len(V), np.int64); mp[W] = np.arange(len(W)); return [V[W], N[W], U[W], mp[I]]

def join(*L):
    v, n, u, i, b = [], [], [], [], 0
    for V, N, U, I in L: v.append(V); n.append(N); u.append(U if U is not None else np.zeros((len(V), 2))); i.append(I + b); b += len(V)
    return [np.concatenate(x) for x in (v, n, u, i)]

def obj(name, P, col, tris=0):
    V, N, U, I = P; me = bpy.data.meshes.new(name); me.from_pydata(np.c_[V[:, 0], -V[:, 2], V[:, 1]].tolist(), [], I.tolist()); uv = me.uv_layers.new(name="UVMap"); f = np.array([l.vertex_index for l in me.loops]); t = U[f].copy(); t[:, 1] = 1 - t[:, 1]; uv.data.foreach_set("uv", t.astype(np.float32).ravel())
    c = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); c.data.foreach_set("color", np.c_[col, np.zeros(len(V)), np.ones(len(V))].astype(np.float32).ravel()); me.shade_smooth()
    if not tris: me.normals_split_custom_set_from_vertices(np.c_[N[:, 0], -N[:, 2], N[:, 1]].tolist())
    me.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name)); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    if tris and len(I) > tris: bpy.context.view_layer.objects.active = o; m = o.modifiers.new("d", "DECIMATE"); m.ratio = tris / len(I); bpy.ops.object.modifier_apply(modifier="d")
    return o

def crown_light(V, mid, rad):
    d = (V - mid) / rad; r = np.linalg.norm(d, axis=1); up = np.clip((V[:, 1] - V[:, 1].min()) / np.ptp(V[:, 1]), 0, 1); return np.clip(0.25 + 0.75 * np.clip(r, 0, 1) ** 1.6, 0, 1) * (0.70 + 0.30 * up)

def picture(diff, alpha, out, size):
    im = Image.open(diff).convert("RGB").resize((size, size), Image.LANCZOS)
    if alpha:
        a = Image.open(alpha).convert("L").resize((size, size), Image.LANCZOS); rgb = np.array(im, float); m = (np.array(a) > 128)[..., None]; fill = rgb * m; w = m.astype(float)
        for k in (2, 4, 8, 16, 32): # the colour of the leaves runs out beyond their edge, so far away no background shows
            b = [np.array(Image.fromarray(np.uint8(np.clip(fill[..., i], 0, 255))).filter(ImageFilter.BoxBlur(k)), float) for i in range(3)]; bw = np.array(Image.fromarray(np.uint8(w[..., 0] * 255)).filter(ImageFilter.BoxBlur(k)), float) / 255
            ok = (w[..., 0] < .5) & (bw > .02); fill[ok] = (np.stack(b, -1) / np.maximum(bw, .02)[..., None])[ok]; w[ok] = 1
        im = Image.merge("RGBA", (*Image.fromarray(np.uint8(np.clip(fill, 0, 255))).split(), a))
    im.save(out, quality=90); return im

def plant(name, trunk, leaves, scale, trunk_tris, t_pic, l_pic, soft):
    """soft = how much the leaves borrow the normal of a round crown."""
    bpy.ops.wm.read_factory_settings(use_empty=True); obs = []; base = np.array([0.0, 0, 0]); lo = min(p[0][:, 1].min() for p in (trunk, leaves) if p); q = trunk or leaves; foot = q[0][q[0][:, 1] < lo + .25 * np.ptp(q[0][:, 1])]; base = np.array([foot[:, 0].mean(), lo + .02, foot[:, 2].mean()])
    for p in (trunk, leaves):
        if p: p[0] = (p[0] - base) * scale
    V = leaves[0]; mid = np.array([V[:, 0].mean(), V[:, 1].min() + np.ptp(V[:, 1]) * .45, V[:, 2].mean()]); rad = np.ptp(V, axis=0) * .52
    d = (V - mid) / rad; d /= np.linalg.norm(d, axis=1)[:, None] + 1e-6; d[:, 1] += .25; n = leaves[1] * np.sign((leaves[1] * d).sum(1))[:, None]; n = n * (1 - soft) + d * soft; leaves[1] = n / (np.linalg.norm(n, axis=1)[:, None] + 1e-9)
    if trunk: obs.append(obj("trunk", trunk, np.c_[np.clip(1.15 - np.linalg.norm((trunk[0] - mid) / rad, axis=1) * 0, 0, 1) * .6 + .0 * trunk[0][:, 0], np.zeros(len(trunk[0]))], trunk_tris))
    k, l = parts(leaves[3], len(V)); obs.append(obj("leaves", leaves, np.c_[crown_light(V, mid, rad), rng.random(k)[l]]))
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_yup=True, export_normals=True, export_texcoords=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
    print(name, "tris", [len(o.data.polygons) for o in obs], "size", np.round(np.ptp(V, axis=0), 2), "top", round(V[:, 1].max(), 2), os.path.getsize(f"{OUT}/{name}.glb") // 1024, "KB", flush=True); return obs, V

def shoot(name, obs, V, pics, w, h):
    """Three sides, colour times the light of the crown, nothing else."""
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = False; sc.cycles.transparent_max_bounces = 64; sc.render.film_transparent = True; sc.render.resolution_x = w; sc.render.resolution_y = h; sc.view_settings.view_transform = "Standard"; sc.render.threads_mode = "FIXED"; sc.render.threads = 2
    for o in obs:
        m = o.data.materials[0]; m.use_nodes = True; t = m.node_tree; t.nodes.clear(); im = t.nodes.new("ShaderNodeTexImage"); im.image = bpy.data.images.load(pics[o.name.split(".")[0]]); vc = t.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"; se = t.nodes.new("ShaderNodeSeparateColor"); t.links.new(vc.outputs[0], se.inputs[0])
        mr = t.nodes.new("ShaderNodeMapRange"); mr.inputs[3].default_value = .35; t.links.new(se.outputs[0], mr.inputs[0]); mx = t.nodes.new("ShaderNodeVectorMath"); mx.operation = "SCALE"; t.links.new(im.outputs[0], mx.inputs[0]); t.links.new(mr.outputs[0], mx.inputs["Scale"]); em = t.nodes.new("ShaderNodeEmission"); t.links.new(mx.outputs[0], em.inputs[0]); tr = t.nodes.new("ShaderNodeBsdfTransparent"); mi = t.nodes.new("ShaderNodeMixShader"); out = t.nodes.new("ShaderNodeOutputMaterial")
        if o.name.startswith("leaves"): t.links.new(im.outputs[1], mi.inputs[0])
        else: mi.inputs[0].default_value = 1
        t.links.new(tr.outputs[0], mi.inputs[1]); t.links.new(em.outputs[0], mi.inputs[2]); t.links.new(mi.outputs[0], out.inputs[0])
    top = V[:, 1].max(); wide = 2 * max(np.abs(V[:, 0]).max(), np.abs(V[:, 2]).max()); H = max(top * 1.01, wide * h / w); W = H * w / h; cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = max(H, W); co = bpy.data.objects.new("c", cam); bpy.context.collection.objects.link(co); sc.camera = co; views = []
    for k in range(3):
        a = math.radians(60 * k); co.location = (40 * math.sin(a), -40 * math.cos(a), H / 2); co.rotation_euler = (math.pi / 2, 0, a); f = f"/tmp/plant_{os.getpid()}.png"; sc.render.filepath = f; bpy.ops.render.render(write_still=True); views.append(Image.open(f).convert("RGBA").copy()); os.remove(f)
    return views, W, H

# ------------------------------------------------------------------ the plants
F = f"{SRC}/fir_tree_01"; L = f"{SRC}/island_tree_02"
picture(f"{F}/textures/fir_tree_01_twig_diff_1k.jpg", f"{F}/alpha.png", f"{OUT}/fir_leaves.webp", 1024); picture(f"{L}/textures/island_tree_02_leaves_diff_1k.jpg", f"{L}/alpha.png", f"{OUT}/broad_leaves.webp", 512)
picture(f"{L}/textures/island_tree_02_diff_1k.jpg", None, f"{OUT}/broad_trunk.webp", 512); picture(f"{F}/textures/fir_tree_01_bark_diff_1k.jpg", None, f"{OUT}/fir_trunk.webp", 512)
rows = []; sizes = {}
def turn(P, deg, mid, move=(0, 0, 0), size=(1, 1, 1)):
    a = math.radians(deg); R = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]); return [((P[0] - mid) * np.array(size)) @ R.T + mid + np.array(move), P[1] @ R.T, P[2], P[3]]
def keep_above(P, y): I = P[3][(P[0][P[3]][:, :, 1] > y).all(1)]; W = np.unique(I); mp = np.zeros(len(P[0]), np.int64); mp[W] = np.arange(len(W)); return [P[0][W], P[1][W], P[2][W] if P[2] is not None else np.c_[np.arctan2(P[0][W, 0], P[0][W, 2]) * .3, P[0][W, 1] * .4], mp[I]]
# the fir stood in a wood and is bare below: its crown twice, the second one lower, wider and turned, on a shorter trunk
f = read("fir_tree_01", "fir_tree_01_c", "tail.bin", 445212268); tw = small(f[2], 6); m = np.array([tw[0][:, 0].mean(), 7.0, tw[0][:, 2].mean()]); tr = keep_above(f[5], 3.4); ax = np.median(tr[0][:, [0, 2]], 0); near = (np.linalg.norm(tr[0][:, [0, 2]] - ax, axis=1)[tr[3]] < 1.5).all(1); tr[3] = tr[3][near]; tr = keep_above(tr, 0); low = turn(tw, 130, m, (0, -2.9, 0), (1.22, .95, 1.22)); mid_ = turn(tw, 250, m, (0, -1.2, 0), (1.10, 1.0, 1.10))
o, V = plant("fir", tr, thin(join(tw, low, mid_), 4800, 7.0, True), 1.0, 1200, "", "", .55); v, W, H = shoot("fir", o, V, {"trunk": f"{OUT}/fir_trunk.webp", "leaves": f"{OUT}/fir_leaves.webp"}, 512, 512); rows.append(v); sizes["fir"] = [W, H]
# the broad tree is an old low one: three turned crowns over each other make a round one
b = read("island_tree_02", "island"); lv = b[1]; m = lv[0].mean(0); tr = join(b[0], big(b[2], .30)); al = join(lv, turn(lv, 118, m, (.0, .55, .0), (.80, 1.0, .80)), turn(lv, 236, m, (0, .20, 0), (.92, 1.15, .92)), turn(lv, 60, m, (0, 1.15, 0), (.52, .9, .52)))
o, V = plant("broad", tr, thin(al, 5600, 3.8, True), 1.9, 2600, "", "", .66); v, W, H = shoot("broad", o, V, {"trunk": f"{OUT}/broad_trunk.webp", "leaves": f"{OUT}/broad_leaves.webp"}, 512, 512); rows.append(v); sizes["broad"] = [W, H]
# bushes: the crown without the tree, its foot in the ground
for k, (c, sz) in enumerate((("a", (.52, .66, .52)), ("b", (.66, .50, .44)))):
    q = turn(join(lv, turn(lv, 90, m, (0, -.35, 0), (.9, 1.0, .9))), 40 * k, m); q = [(q[0] - m) * np.array(sz) + np.array([0, .78, 0]), q[1], q[2], q[3]]; q = keep_above(q, .02); o, V = plant(f"bush_{c}", None, thin(q, 1300, 6.9, True), 1.0, 0, "", "", .55)
    if c == "a": v, W, H = shoot("bush", o, V, {"leaves": f"{OUT}/broad_leaves.webp"}, 512, 512); rows.append(v); sizes["bush"] = [W, H]
sheet = Image.new("RGBA", (1536, 1536))
for y, v in enumerate(rows):
    for x, im in enumerate(v): sheet.paste(im, (512 * x, 512 * y))
a = np.array(sheet, float); col = a[..., :3]; al = a[..., 3:] / 255; fill = col.copy()
for k in (3, 6, 12, 24): bw = np.array(Image.fromarray(np.uint8(al[..., 0] * 255)).filter(ImageFilter.BoxBlur(k)), float) / 255; bb = np.stack([np.array(Image.fromarray(np.uint8(col[..., i] * al[..., 0])).filter(ImageFilter.BoxBlur(k)), float) for i in range(3)], -1); ok = (al[..., 0] < .1) & (bw > .03) & (fill.sum(-1) < 1); fill[ok] = (bb / np.maximum(bw, .03)[..., None])[ok]
Image.fromarray(np.uint8(np.dstack([np.clip(fill, 0, 255), a[..., 3]]))).save(f"{OUT}/cards.webp", quality=92, exact=True)
# a tuft of grass: thirty blades, two pictures side by side
t = Image.new("RGBA", (1024, 512)); d = ImageDraw.Draw(t); r = np.random.default_rng(8)
for h in range(2):
    for k in range(70):
        x = 512 * h + 256 + r.normal(0, 70); hgt = r.uniform(.35, .96) * 480; lean = r.normal(0, 90); w = r.uniform(4, 9); g = r.uniform(.6, 1.15); c = (int(96 * g), int(118 * g), int(48 * g), 255) if r.random() > .3 else (int(150 * g), int(136 * g), int(78 * g), 255); x = min(max(x, 512 * h + 30), 512 * h + 482); lean = min(max(lean, 512 * h + 8 - x), 512 * h + 504 - x); P = [(x + lean * (s / 8) ** 1.8, 512 - hgt * s / 8, w * (1 - (s / 8) ** 1.6) + .8) for s in range(9)]
        d.polygon([(p[0] - p[2], p[1]) for p in P] + [(p[0] + p[2], p[1]) for p in P[::-1]], fill=c)
t = np.array(t); m = t[..., 3] > 0; t[~m, :3] = (104, 112, 56); Image.fromarray(t).resize((512, 256), Image.LANCZOS).save(f"{OUT}/tuft.webp", quality=90, exact=True)
json.dump(sizes, open(f"{OUT}/cards.json", "w")); print(sizes)
