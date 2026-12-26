#!/usr/bin/env python3
"""Grows a few trees, renders them to an impostor atlas with Blender (as a Python module) -> assets/world/trees.png (colour*occlusion, alpha) and trees_n.png (normals).
Atlas 2048x2048. Top half: 4x2 single trees (512 px = 18 m, trunk base at the bottom centre). Bottom half: 2x3 rows of woodland edge (1024x341 px = 60x20 m).
"""
import os, sys, math
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = os.path.join(ROOT, "assets", "world"); TMP = os.path.join(ROOT, "tools", "cache", "world"); os.makedirs(TMP, exist_ok=True)
RES, SIZE = 512, 18.0

def tube(V, Fc, C, p0, p1, r0, r1, col):
    d = np.array(p1) - p0; L = np.linalg.norm(d); d /= max(L, 1e-6); u = np.cross(d, [0, 0, 1] if abs(d[2]) < 0.9 else [1, 0, 0]); u /= np.linalg.norm(u); w = np.cross(d, u); b = len(V)
    for k in range(6):
        a = k / 6 * 2 * math.pi; o = u * math.cos(a) + w * math.sin(a); V.append(p0 + o * r0); V.append(np.array(p1) + o * r1); C.append((o, col)); C.append((o, col))
    for k in range(6): j = (k + 1) % 6; Fc.append((b + 2 * k, b + 2 * j, b + 2 * j + 1, b + 2 * k + 1))

def leaves(V, Fc, C, pts, nrm, size, col, rng):
    n = len(pts); r = rng.normal(size=(n, 3)) + nrm * 0.8; r /= np.linalg.norm(r, axis=1, keepdims=True)
    u = np.cross(r, rng.normal(size=(n, 3))); u /= np.linalg.norm(u, axis=1, keepdims=True); w = np.cross(r, u); s = size * rng.uniform(0.6, 1.25, (n, 1)); b = len(V)
    for i in range(n):
        for q in (u[i] * s[i], w[i] * s[i] * 0.62, -u[i] * s[i], -w[i] * s[i] * 0.62): V.append(pts[i] + q); C.append((nrm[i], col[i]))
        Fc.append((b + 4 * i, b + 4 * i + 1, b + 4 * i + 2, b + 4 * i + 3))

def broadleaf(rng, H, W, trunk, cols, clumps=46, dens=330, bark=(.16, .13, .10), lean=0.0, leaf=0.17, bottom=0.22):
    V, Fc, C = [], [], []; top = np.array([lean, 0, H * 0.72]); tube(V, Fc, C, np.zeros(3), np.array([lean * .3, 0, H * 0.3]), trunk, trunk * .7, bark); tube(V, Fc, C, np.array([lean * .3, 0, H * 0.3]), top, trunk * .7, trunk * .15, bark)
    P, N, K = [], [], []; cz = H * (0.5 + bottom * 0.5); rz = H * (0.5 - bottom * 0.5)
    for i in range(clumps):
        d = rng.normal(size=3); d /= np.linalg.norm(d); rad = rng.uniform(0.45, 0.86) if i > clumps // 5 else rng.uniform(0.05, 0.4)
        prof = 1.0 - 0.32 * max(0, d[2]) ** 2; c = np.array([d[0] * W * 0.5 * rad * prof, d[1] * W * 0.5 * rad * prof, cz + d[2] * rz * rad])
        R = rng.uniform(0.13, 0.23) * (W + H) * 0.5; n = int(dens * rng.uniform(.8, 1.2)); q = rng.normal(size=(n, 3)); q /= np.linalg.norm(q, axis=1, keepdims=True)
        p = c + q * R * rng.uniform(0.45, 1.05, (n, 1)) * np.array([1, 1, 0.78]); out = (p - np.array([0, 0, cz - rz * .3])) / np.array([W * .5, W * .5, rz * 1.2])
        nn = q * 0.55 + out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), .2) * 0.75; nn /= np.linalg.norm(nn, axis=1, keepdims=True)
        base = np.array(cols[rng.integers(len(cols))]); k = base * rng.uniform(.78, 1.22, (n, 1)) * rng.uniform(.88, 1.12)
        P.append(p); N.append(nn); K.append(k); b0 = np.array([lean * .5, 0, H * rng.uniform(.25, .55)]); tube(V, Fc, C, b0, c, trunk * .28, trunk * .08, bark)
    leaves(V, Fc, C, np.vstack(P), np.vstack(N), leaf * H / 14, np.vstack(K), rng); return V, Fc, C

def conifer(rng, H, W, cols, bark=(.15, .11, .085), start=0.06, whorls=34, droop=0.32):
    V, Fc, C = [], [], []; tube(V, Fc, C, np.zeros(3), np.array([0, 0, H * .98]), 0.24, 0.03, bark); P, N, K = [], [], []
    for i in range(whorls):
        t = i / (whorls - 1); z = H * (start + (0.99 - start) * t ** 0.92); L = W * .5 * (1 - t) ** 0.82 * rng.uniform(.8, 1.1) + 0.12
        for b in range(9):
            a = rng.uniform(0, 2 * math.pi); d = np.array([math.cos(a), math.sin(a), 0]); m = int(26 + 120 * L / W); s = rng.random(m) ** .7; side = np.cross(d, [0, 0, 1]); l = L * rng.uniform(.7, 1.12)
            p = np.array([0, 0, z]) + d * (s * l)[:, None] + side * (rng.normal(size=m) * .16 * l * (1.1 - s))[:, None]; p[:, 2] += -droop * l * s + .12 * l * s ** 3 + rng.normal(size=m) * .09
            o = d * .75 + np.array([0, 0, .55]); nn = o + rng.normal(size=(m, 3)) * .25; nn /= np.linalg.norm(nn, axis=1, keepdims=True); k = np.array(cols[rng.integers(len(cols))]) * rng.uniform(.75, 1.25, (m, 1)) * (.72 + .5 * s[:, None]); P.append(p); N.append(nn); K.append(k)
    leaves(V, Fc, C, np.vstack(P), np.vstack(N), .20 * H / 16, np.vstack(K), rng); return V, Fc, C

def pine(rng, H, cols):
    V, Fc, C = broadleaf(rng, H, H * .52, .24, cols, 26, 420, (.36, .20, .12), .5, .15, .5); return V, Fc, C

SPECIES = {
    "oak": lambda r: broadleaf(r, 14.5, 15.0, .42, [(.20, .27, .085), (.24, .30, .10), (.17, .235, .08), (.29, .30, .10)], 56),
    "maple": lambda r: broadleaf(r, 13.0, 11.5, .30, [(.50, .33, .085), (.46, .25, .075), (.36, .32, .10), (.55, .40, .11)], 44),
    "ash": lambda r: broadleaf(r, 17.0, 11.5, .34, [(.235, .31, .10), (.28, .34, .115), (.21, .275, .095), (.36, .37, .12)], 50),
    "birch": lambda r: broadleaf(r, 15.0, 7.6, .17, [(.47, .43, .12), (.55, .47, .13), (.35, .37, .12)], 34, 260, (.62, .60, .56), .5, .14, .18),
    "beech": lambda r: broadleaf(r, 16.0, 13.0, .40, [(.36, .23, .09), (.40, .27, .10), (.29, .245, .09), (.23, .25, .085)], 54),
    "spruce": lambda r: conifer(r, 17.4, 6.6, [(.095, .145, .085), (.11, .165, .095), (.085, .13, .08)]),
    "pine": lambda r: pine(r, 16.0, [(.14, .195, .10), (.165, .215, .115), (.12, .17, .095)]),
    "bush": lambda r: broadleaf(r, 5.2, 6.4, .10, [(.22, .27, .095), (.29, .28, .10), (.33, .24, .09)], 30, 260, (.16, .13, .10), 0, .30, .02),
}

def render_all():
    import bpy
    out = {}
    for si, (name, fn) in enumerate(SPECIES.items()):
        bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
        V, Fc, C = fn(np.random.default_rng(100 + si)); me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in V], [], Fc); ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
        ca = me.color_attributes.new("col", "FLOAT_COLOR", "POINT"); na = me.color_attributes.new("nrm", "FLOAT_COLOR", "POINT")
        nr = np.array([c[0] for c in C]); co = np.array([c[1] for c in C]); one = np.ones((len(V), 1))
        ca.data.foreach_set("color", np.hstack([co, one]).ravel().astype(np.float32)); na.data.foreach_set("color", np.hstack([nr * .5 + .5, one]).ravel().astype(np.float32))
        cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = SIZE; co_ = bpy.data.objects.new("c", cam); co_.location = (0, -60, SIZE / 2); co_.rotation_euler = (math.pi / 2, 0, 0); sc.collection.objects.link(co_); sc.camera = co_
        sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.use_denoising = False; sc.cycles.device = "CPU"; sc.render.threads_mode = "FIXED"; sc.render.threads = 3; sc.render.film_transparent = True; sc.render.resolution_x = sc.render.resolution_y = RES
        sc.view_settings.view_transform = "Raw"; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"; sc.cycles.filter_width = 1.0
        for ps in ("col", "nrm"):
            mt = bpy.data.materials.new(ps); mt.use_nodes = True; nt = mt.node_tree; nt.nodes.clear(); o = nt.nodes.new("ShaderNodeOutputMaterial"); em = nt.nodes.new("ShaderNodeEmission"); at = nt.nodes.new("ShaderNodeVertexColor"); at.layer_name = ps
            if ps == "col":
                ao = nt.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = 2.2; ao.samples = 6; mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs["Factor"].default_value = 1.0
                pw = nt.nodes.new("ShaderNodeMapRange"); pw.inputs["To Min"].default_value = .28; pw.inputs["From Max"].default_value = .62
                nt.links.new(ao.outputs["AO"], pw.inputs["Value"]); nt.links.new(at.outputs["Color"], mx.inputs[6]); nt.links.new(pw.outputs["Result"], mx.inputs[7]); nt.links.new(mx.outputs[2], em.inputs["Color"])
            else: nt.links.new(at.outputs["Color"], em.inputs["Color"])
            nt.links.new(em.outputs[0], o.inputs[0]); me.materials.clear(); me.materials.append(mt); sc.render.filepath = os.path.join(TMP, "tree_%s_%s.png" % (name, ps)); bpy.ops.render.render(write_still=True)
        print(name, len(Fc), flush=True)

def load(name):
    c = np.asarray(Image.open(os.path.join(TMP, "tree_%s_col.png" % name)), float) / 255; n = np.asarray(Image.open(os.path.join(TMP, "tree_%s_nrm.png" % name)), float) / 255
    nn = n[..., :3] * 2 - 1; # blender x right, y away, z up -> card space: x right, y up, z towards the viewer
    return c[..., :3], c[..., 3], np.stack([nn[..., 0], nn[..., 2], -nn[..., 1]], -1)

def bleed(rgb, a):
    m = a > .35; i = ndi.distance_transform_edt(~m, return_distances=False, return_indices=True); return rgb[i[0], i[1]]

def compose():
    S = list(SPECIES); at = np.zeros((2048, 2048, 4)); nm = np.zeros((2048, 2048, 3)); data = {s: load(s) for s in S}
    def put(y, x, c, a, n):
        h, w = a.shape; n = bleed(n, a); n[..., 2] = np.maximum(n[..., 2], .05); n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
        at[y:y + h, x:x + w, :3] = bleed(c, a); at[y:y + h, x:x + w, 3] = a; nm[y:y + h, x:x + w] = n * .5 + .5
    for i, s in enumerate(S): c, a, n = data[s]; put((i // 4) * 512, (i % 4) * 512, c, a, n)
    mixes = [["oak", "ash", "oak", "ash", "beech"], ["ash", "oak", "birch", "oak", "pine"], ["maple", "beech", "birch", "oak", "ash"], ["beech", "maple", "ash", "birch", "beech"], ["spruce", "spruce", "pine", "spruce", "birch"], ["spruce", "pine", "spruce", "spruce", "spruce"]]
    rng = np.random.default_rng(7); W, Hh = 1024, 341; ppm = W / 60.0
    for k, mx in enumerate(mixes):
        C = np.zeros((Hh, W, 3)); A = np.zeros((Hh, W)); N = np.zeros((Hh, W, 3)); N[..., 2] = 1
        for layer in range(4):                                    # back row first, darker
            for j in range(13):
                s = mx[rng.integers(len(mx))]; c, a, n = data[s]; sc = ppm / (RES / SIZE) * rng.uniform(.82, 1.08) * (1.06 - .05 * layer); q = max(8, int(RES * sc)); fl = rng.random() < .5
                rs = lambda im, mode=None: np.asarray(Image.fromarray((np.clip(im, 0, 1) * 255).astype(np.uint8)).resize((q, q), Image.LANCZOS), float) / 255
                pc, pa, pn = rs(bleed(c, a)), rs(a), rs(bleed(n, a) * .5 + .5) * 2 - 1
                if fl: pc, pa, pn = pc[:, ::-1], pa[:, ::-1], pn[:, ::-1] * np.array([-1, 1, 1])
                x0 = int((j + rng.uniform(-.4, .4)) / 13 * W); y0 = Hh - q + int(rng.uniform(0, 5)) + (3 - layer) * 2; sh = (.62 + .13 * layer) * rng.uniform(.9, 1.1)
                for ox in (-W, 0, W):                             # wraps sideways
                    xa, xb = max(0, x0 + ox - q // 2), min(W, x0 + ox - q // 2 + q)
                    if xb <= xa: continue
                    ya = max(0, y0); yb = min(Hh, y0 + q); sx = slice(xa - (x0 + ox - q // 2), xb - (x0 + ox - q // 2)); sy = slice(ya - y0, yb - y0); al = pa[sy, sx][..., None]
                    C[ya:yb, xa:xb] = C[ya:yb, xa:xb] * (1 - al) + pc[sy, sx] * sh * al; N[ya:yb, xa:xb] = N[ya:yb, xa:xb] * (1 - al) + pn[sy, sx] * al; A[ya:yb, xa:xb] = np.maximum(A[ya:yb, xa:xb], al[..., 0])
        # bracken and brambles close the gap between the trunks, with a ragged top
        g = np.linspace(0, 1, Hh)[:, None]; tx = np.arange(W) / W * 2 * np.pi; top = .80 + sum(.022 / (1 + .35 * i) * np.sin(tx * f + rng.uniform(0, 6.28)) for i, f in enumerate([3, 7, 13, 29, 53, 97])) + rng.normal(0, .006, W)
        ug = np.clip((g - top[None, :]) / .012, 0, 1); leaf = np.asarray(Image.fromarray((rng.random((Hh // 3, W // 3)) * 255).astype(np.uint8)).resize((W, Hh), Image.BICUBIC), float)[..., None] / 255 * .6 + rng.random((Hh, W))[..., None] * .4
        uc = np.array([.088, .098, .040] if k < 4 else [.052, .068, .036]) * (.45 + 1.1 * leaf) * (1.15 - .75 * np.clip((g - .80) / .20, 0, 1))[..., None]
        C = C * (1 - .35 * np.clip((g - .55) / .45, 0, 1))[..., None]; C = C + uc * ug[..., None] * (1 - A[..., None]); C /= np.maximum(A + ug * (1 - A), 1e-3)[..., None]; A = A + ug * (1 - A)
        put(1024 + (k // 2) * 341, (k % 2) * 1024, C, A, N)
    # colours were handled as linear values of roughly sRGB-looking picks: store as they are and read with source_color
    Image.fromarray((np.clip(at, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "trees.png")); Image.fromarray((np.clip(nm, 0, 1) * 255 + .5).astype(np.uint8), "RGB").save(os.path.join(OUT, "trees_n.png"))
    sys.path.insert(0, os.path.join(ROOT, "tools")); import make_world_tex as T; T.write_import("trees.png"); T.write_import("trees_n.png")
    bg = np.full((2048, 2048, 3), .62); pv = bg * (1 - at[..., 3:]) + np.clip(at[..., :3], 0, 1) * at[..., 3:]; Image.fromarray((pv * 255).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS).save(os.path.join(TMP, "prev_trees.png"))

if __name__ == "__main__":
    if "compose" not in sys.argv: render_all()
    compose()
