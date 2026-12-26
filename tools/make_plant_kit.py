"""Modelling kit for the equipment room and the cab panels (used by tools/make_plant.py). Extends the tower's kit (make_tower_lib) with
worn edges, one print atlas that is filled while modelling, light baking and one glb per panel.

Vertex colour, stored as square roots like in the tower: r = daylight, g = ceiling lamps, b = emergency lamps; alpha = 1 minus wear (edges where the paint goes)."""
import math, os, random, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bpy, bmesh
from PIL import Image, ImageDraw, ImageFont
from make_tower_lib import *
import make_tower_lib as lib
from make_tower_tex import write as handwrite

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "plant")


# ------------------------------------------------------------------ geometry with worn edges
class Kit(Scene):
    """Like Scene, but every bevel remembers that it is an edge (alpha 0 in the middle of the bevel, 1 on the flat)."""
    def __init__(s): super().__init__(); s.wear = 1.0

    def emit(s, bm, mat, m=None, uv="box", smooth=42.0, tess=None, group=None, uvs=None, wear=None):
        wear = s.wear if wear is None else wear
        lay = bm.faces.layers.int.get("edge")
        t = TESS[0] if tess is None else tess
        if t > 0: tessellate(bm, t)
        bm.normal_update(); bm.verts.index_update(); bm.faces.index_update()
        g = s.groups[(group or s.group, mat)]; g.setdefault("a", [])
        if lay is None or wear <= 0: g["a"].extend([1.0] * sum(len(f.loops) for f in bm.faces))
        else:
            ring = {v: all(f[lay] for f in v.link_faces) for v in bm.verts}
            for f in bm.faces:
                a = [(1.0 - wear if ring[l.vert] else 1.0 - wear * .55) if f[lay] else 1.0 for l in f.loops]
                if (s.M() @ (m or Matrix.Identity(4))).to_3x3().determinant() < 0: a.reverse()
                g["a"].extend(a)
        super().emit(bm, mat, m, uv, smooth, 0, group, uvs)

    @staticmethod
    def _bevel(bm, edges, b, seg):
        lay = bm.faces.layers.int.new("edge")
        r = bmesh.ops.bevel(bm, geom=edges, offset=b, segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
        for f in r["faces"]: f[lay] = 1

    def box(s, size, mat, m=None, bevel=0.003, seg=2, **k):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        b = min(bevel, min(size) * 0.45)
        if b > 0.0002: s._bevel(bm, bm.edges[:], b, seg)
        s.emit(bm, mat, m, **k)

    def prism(s, poly, h, mat, m=None, bevel=0.0, seg=2, **k):
        bm = bmesh.new(); vs = [bm.verts.new((p[0], p[1], -h / 2)) for p in poly]; f = bm.faces.new(vs)
        for e in bmesh.ops.extrude_face_region(bm, geom=[f])["geom"]:
            if isinstance(e, bmesh.types.BMVert): e.co.z = h / 2
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel > 0: s._bevel(bm, [e for e in bm.edges if e.calc_face_angle(0) > 0.6], bevel, seg)
        s.emit(bm, mat, m, **k)

    def cyl(s, r, h, mat, m=None, seg=24, bevel=0.0, r2=None, caps=True, **k):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
        if bevel > 0: s._bevel(bm, [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.9], bevel, 2)
        bmesh.ops.rotate(bm, matrix=Matrix.Rotation(-math.pi / 2, 3, 'X'), verts=bm.verts[:]); s.emit(bm, mat, m, **k)

    # ---- small things used everywhere
    def disc(s, r, mat, m, h=.002, seg=20, **k): s.cyl(r, h, mat, m @ RX(90), seg, min(h * .3, r * .2), **k)

    def screw(s, m, r=.0042, mat="brass", kind="slot", rnd=random.Random(3)):
        """Screw head on a surface facing +z."""
        with s.at(m @ RZ(rnd.uniform(0, 180))):
            s.lathe([(r, 0), (r, r * .22), (r * .82, r * .46), (0, r * .52)], mat, RX(90), 14, tess=0)
            for a in ((0,) if kind == "slot" else (0, 90)): s.box((r * 1.55, r * .30, r * .10), "slot", T(0, 0, r * .50) @ RZ(a), 0, tess=0)

    def screws(s, w, h, m, inset=.011, r=.0042, mat="brass", kind="slot"):
        for sx in (-1, 1):
            for sy in (-1, 1): s.screw(m @ T(sx * (w / 2 - inset), sy * (h / 2 - inset), 0), r, mat, kind)

    def hexbolt(s, m, r=.007, mat="steel"):
        s.cyl(r * 1.35, .0015, mat, m @ RX(90) @ T(0, .0007, 0), 18, .0003, tess=0); s.cyl(r, r * .8, mat, m @ RX(90) @ T(0, r * .4 + .0015, 0), 6, r * .12, tess=0, smooth=20)

    def gland(s, m, r=.012, mat="brass"):
        """Cable gland standing on a surface facing +z."""
        s.cyl(r * 1.45, r * .7, mat, m @ RX(90) @ T(0, r * .35, 0), 6, r * .1, tess=0, smooth=20); s.cyl(r * 1.2, r * 1.0, mat, m @ RX(90) @ T(0, r * 1.2, 0), 16, r * .15, tess=0); s.cyl(r * 1.02, r * .5, "rubber", m @ RX(90) @ T(0, r * 1.85, 0), 16, r * .2, tess=0)

    def print_(s, w, h, draw, m, mat="print", ppm=4000, curl=0.0):
        """A printed rectangle facing +z; draw(Pen) paints it. Returns its place in the atlas."""
        r = ATLAS.take(w, h, draw, ppm); s.decal(w, h, r, mat, m, curl); return r

    def plate(s, text, m, size=.010, col="white", ink=None, w=None, h=None, screws=True, thick=.0016, font="b", ppm=5000, pad=None):
        """Engraved two-layer plastic plate: the text shows the colour underneath. '|' starts a new line. Origin in the middle, facing +z."""
        lines = text.split("|"); tw = max(ATLAS.width(l, font, size) for l in lines); pad = size * .62 if pad is None else pad; ear = .009 if screws else 0
        w = w or tw + pad * 2 + ear * 2; h = h or size * 1.18 * len(lines) + pad * 1.15
        bg, fg = {"white": ((226, 224, 214), (28, 30, 34)), "black": ((30, 32, 36), (226, 224, 214)), "red": ((150, 26, 22), (240, 236, 226)), "yellow": ((232, 184, 34), (24, 24, 26)), "green": ((28, 92, 62), (232, 232, 222)), "blue": ((34, 74, 122), (232, 232, 222))}[col]; fg = ink or fg
        s.rbox((w, h, thick), min(.0022, h * .2), {"white": "ivory", "black": "plastic_black", "red": "red", "yellow": "yellow", "green": "green", "blue": "marker_blue"}[col], m @ T(0, 0, thick / 2), .0005, 1, 3, tess=0, wear=.0)
        def draw(p):
            p.fill(bg)
            for i, l in enumerate(lines): p.text(p.w / 2, p.h / 2 + (i - (len(lines) - 1) / 2) * size * 1.18, l, size, fg, font, "mm")
        s.print_(w - .0018, h - .0018, draw, m @ T(0, 0, thick + .00025), "engrave", ppm)
        if screws:
            for sx in (-1, 1): s.screw(m @ T(sx * (w / 2 - .0052), 0, thick), .0022)
        return w, h

    def warning(s, m, size=.07, text=None):
        """Yellow triangle with a lightning flash; text under it on a yellow field."""
        ls = text.split("|") if text else []; W, H = size * 1.0 + (max(ATLAS.width(l, "b", size * .15) for l in ls) + size * .12 if ls else 0), size * (.88 if not text else 1.0)
        def draw(p):
            p.fill((236, 190, 32)); c = (22, 22, 24); x = size * .5; b = H * (.90 if not text else .72); t = H * .06; hw = (b - t) * .58
            p.poly([(x, t), (x + hw, b), (x - hw, b)], c); k = size * .035; p.poly([(x, t + k * 2.3), (x + hw - k * 2.1, b - k * 1.05), (x - hw + k * 2.1, b - k * 1.05)], (236, 190, 32))
            f = lambda px, py: (x + px * size, t + (py) * (b - t)); p.poly([f(.035, .34), f(-.075, .66), f(-.008, .64), f(-.055, .92), f(.075, .56), f(.012, .58)], c)
            if text:
                for i, l in enumerate(ls): p.text(size * 1.02, H * .5 + (i - (len(ls) - 1) / 2) * size * .19, l, size * .15, c, "b", "lm")
        s.print_(W, H, draw, m, "print", 4000)


# ------------------------------------------------------------------ the print atlas
FONT = {"b": "B612-Bold", "r": "B612-Regular", "m": "B612Mono-Regular", "mb": "B612Mono-Bold"}
class Pen:
    """Paints in metres on a patch of the atlas, twice as fine as the result."""
    def __init__(s, w, h, k): s.w, s.h, s.k = w, h, k; s.im = Image.new("RGB", (max(2, round(w * k)), max(2, round(h * k))), (200, 200, 200)); s.d = ImageDraw.Draw(s.im)
    def fill(s, c): s.d.rectangle([0, 0, s.im.width, s.im.height], fill=c)
    def rect(s, x0, y0, x1, y1, c=None, out=None, lw=.0005): s.d.rectangle([x0 * s.k, y0 * s.k, x1 * s.k, y1 * s.k], fill=c, outline=out, width=max(1, round(lw * s.k)))
    def rrect(s, x0, y0, x1, y1, r, c=None, out=None, lw=.0005): s.d.rounded_rectangle([x0 * s.k, y0 * s.k, x1 * s.k, y1 * s.k], r * s.k, fill=c, outline=out, width=max(1, round(lw * s.k)))
    def line(s, pts, c, lw=.001): s.d.line([(x * s.k, y * s.k) for x, y in pts], fill=c, width=max(1, round(lw * s.k)), joint="curve")
    def poly(s, pts, c): s.d.polygon([(x * s.k, y * s.k) for x, y in pts], fill=c)
    def dot(s, x, y, r, c=None, out=None, lw=.0005): s.d.ellipse([(x - r) * s.k, (y - r) * s.k, (x + r) * s.k, (y + r) * s.k], fill=c, outline=out, width=max(1, round(lw * s.k)))
    def text(s, x, y, t, size, c=(28, 30, 34), font="r", anchor="la"): s.d.text((x * s.k, y * s.k), t, font=ATLAS.font(font, size * s.k), fill=c, anchor=anchor)
    def hand(s, x, y, t, size, c=(30, 50, 120), w=.0006, seed=1):
        import make_tower_tex as mt
        need = 2 * x + len(t) * size * .90; size *= min(1.0, s.w / need); k = s.k / mt.SS; handwrite(s.d, x * k, y * k, t, size * k, c, max(.6, w * k), random.Random(seed))


class Atlas:
    """Collects the prints while modelling; pack() finds a place for each afterwards and corrects the texture coordinates."""
    MATS = ("print", "print_gloss", "engrave", "exit")
    def __init__(s, w, h): s.w, s.h = w, h; s.fonts = {}; s.items, s.seen = [], {}
    def font(s, n, px):
        k = (n, max(4, round(px)))
        if k not in s.fonts: s.fonts[k] = ImageFont.truetype(f"{ROOT}/assets/fonts/{FONT[n]}.ttf", k[1])
        return s.fonts[k]
    def width(s, t, n, size): return s.font(n, 400).getlength(t) / 400 * size
    def take(s, w, h, draw, ppm):
        """Draws it and returns a stand-in for its place: item i has u from 2i to 2i + 1."""
        a = w * h; ppm = min(ppm, 3600 if a < .004 else 2900 if a < .02 else 2300 if a < .08 else 1900)      # one print pixel is about a third of a millimetre
        pw, ph = max(4, round(w * ppm)), max(4, round(h * ppm)); p = Pen(w, h, ppm * 2); draw(p); im = p.im.resize((pw, ph), Image.LANCZOS); k = (pw, ph, im.tobytes())
        if k not in s.seen: s.seen[k] = len(s.items); s.items.append(im)
        i = s.seen[k]; return (2 * i, 0.0, 2 * i + 1, 1.0)
    def pack(s, sc, path):
        PAD = 6; im = Image.new("RGB", (s.w, s.h), (196, 196, 192)); x = y = 4; row = 0; R = np.zeros((len(s.items), 4)); used = 0
        for i in sorted(range(len(s.items)), key=lambda i: (-s.items[i].height, -s.items[i].width)):
            q = s.items[i]; pw, ph = q.size
            if x + pw + PAD > s.w: x = 4; y += row; row = 0
            if y + ph + PAD > s.h: raise RuntimeError("the print atlas is full")
            ext = q.resize((pw + 4, ph + 4), Image.NEAREST); ext.paste(q, (2, 2)); im.paste(ext, (x - 2, y - 2))   # the border repeats the edge so that mipmaps do not bleed
            R[i] = ((x + .5) / s.w, (y + .5) / s.h, (x + pw - .5) / s.w, (y + ph - .5) / s.h); x += pw + PAD; row = max(row, ph + PAD); used += pw * ph
        for (grp, mat), g in sc.groups.items():
            if mat not in s.MATS: continue
            u = np.array(g["uv"], np.float64); i = np.minimum(np.floor(u[:, 0] / 2 + 1e-6), len(R) - 1).astype(int); f = np.clip(u[:, 0] - 2 * i, 0, 1); r = R[i]
            g["uv"] = np.stack([r[:, 0] + (r[:, 2] - r[:, 0]) * f, r[:, 1] + (r[:, 3] - r[:, 1]) * np.clip(u[:, 1], 0, 1)], 1).tolist()
        im.save(path, optimize=True); print("atlas %d x %d: %d prints, %.0f%% used, filled to %d" % (s.w, s.h, len(s.items), 100 * used / s.w / s.h, y + row), flush=True)
ATLAS = Atlas(4096, 4096)


# ------------------------------------------------------------------ light and export
def add_alpha(sc, obs):
    for (grp, mat), g in sc.groups.items():
        o = obs.get(grp + "__" + mat)
        if o is not None: o["wear"] = 1; o.data.attributes.new("wear", "FLOAT", "CORNER").data.foreach_set("value", np.array(g.get("a", []) + [1.0] * (len(o.data.loops) - len(g.get("a", []))), np.float32))


def bake(obs, frames, lights, samples, albedo, solo):
    """lights: {"r": [...], "g": [...], "b": [...]} of (kind, position, size, power, direction, colour ignored). Groups in `solo` are baked alone with plain ambient occlusion."""
    s = bpy.context.scene; s.render.engine = "CYCLES"; s.cycles.device = "CPU"; s.cycles.samples = samples; s.cycles.use_denoising = False; s.cycles.max_bounces = 4; s.cycles.diffuse_bounces = 4; s.cycles.use_adaptive_sampling = False
    s.render.threads_mode = "FIXED"; s.render.threads = int(os.environ.get("THREADS", "3")); s.cycles.caustics_reflective = False; s.cycles.caustics_refractive = False
    for m in bpy.data.materials:
        m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); o = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfDiffuse"); a = albedo.get(m.name, .3); b.inputs[0].default_value = (a, a, a, 1); nt.links.new(b.outputs[0], o.inputs[0])
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs[0].default_value = (1, 1, 1, 1)
    L = {"r": [], "g": [], "b": []}
    for ch, ls in lights.items():
        for l in ls:
            if l["kind"] == "area": d = bpy.data.lights.new("l", "AREA"); d.shape = "RECTANGLE"; d.size, d.size_y = l["size"]
            elif l["kind"] == "spot": d = bpy.data.lights.new("l", "SPOT"); d.spot_size = math.radians(l["deg"]); d.spot_blend = .8; d.shadow_soft_size = l["size"]
            else: d = bpy.data.lights.new("l", "POINT"); d.shadow_soft_size = l["size"]
            d.energy = l["power"]; ob = bpy.data.objects.new("l", d); p = l["at"]; ob.location = (p[0], -p[2], p[1]); v = l.get("to", (0, -1, 0)); ob.rotation_euler = Vector((v[0], -v[2], v[1])).to_track_quat('-Z', 'Y').to_euler(); bpy.context.collection.objects.link(ob); L[ch].append(ob)
    def joined(name, objs):
        me = bpy.data.meshes.new(name); V, F, N, mi, off = [], [], [], [], 0
        for k, o in enumerate(objs):
            d = o.data; me.materials.append(d.materials[0]); nv = len(d.vertices); c = np.empty(nv * 3, np.float32); d.vertices.foreach_get("co", c); V.append(c.reshape(-1, 3)); F += [[v + off for v in p.vertices] for p in d.polygons]; mi += [k] * len(d.polygons); off += nv
            n = np.empty(len(d.loops) * 3, np.float32); d.corner_normals.foreach_get("vector", n); N.append(n.reshape(-1, 3))
        me.from_pydata(np.concatenate(V).tolist(), [], F); me.polygons.foreach_set("material_index", mi); me.shade_smooth(); me.normals_split_custom_set(np.concatenate(N).tolist())
        me.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); me.color_attributes.active_color_index = 0; j = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(j); return j
    g = lambda n: n.split("__")[0]; ghost = lambda n: n.split("__")[1] in ("glass",)
    stat = [o for n, o in obs.items() if g(n) not in solo and not ghost(n)]; res = {o: np.zeros((len(o.data.loops), 3), np.float32) for n, o in obs.items()}
    for o in obs.values(): o.hide_render = True
    bk = s.render.bake; bk.target = "VERTEX_COLORS"; bk.use_pass_direct = bk.use_pass_indirect = True; bk.use_pass_color = False; bk.margin = 0
    def run(j, objs, chans):
        for x in bpy.context.selected_objects: x.select_set(False)
        j.select_set(True); bpy.context.view_layer.objects.active = j; bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
        a = np.empty(len(j.data.loops) * 4, np.float32); j.data.color_attributes[0].data.foreach_get("color", a); a = a.reshape(-1, 4)[:, 0]; i = 0
        for o in objs:
            n = len(o.data.loops)
            for c in chans: res[o][:, c] = a[i:i + n]
            i += n
    J = joined("static", stat); bg.inputs[1].default_value = 0.0
    for ch, k in enumerate("rgb"):
        for c in "rgb":
            for l in L[c]: l.hide_render = c != k
        t = time.time(); run(J, stat, [ch]); print("bake", k, round(time.time() - t), "s", flush=True)
    J.hide_render = True
    for c in "rgb":
        for l in L[c]: l.hide_render = True
    bg.inputs[1].default_value = 1.0; s.cycles.samples = max(24, samples // 2); s.cycles.max_bounces = 1; s.cycles.diffuse_bounces = 1
    for pre in sorted({g(n) for n in obs if g(n) in solo}):
        m = [o for n, o in obs.items() if g(n) == pre and not ghost(n)]
        if m: j = joined(pre, m); run(j, m, [0, 1, 2]); bpy.data.objects.remove(j)
    bpy.data.objects.remove(J)
    return res


def denoise(obs, res, big):
    """Averages neighbours on the same flat surface; big smooth surfaces reach further."""
    from scipy.spatial import cKDTree
    for name, o in obs.items():
        if name.split("__")[1] == "glass": res[o][:] = 1.0; continue
        me = o.data; nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]; nn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
        sig = big.get(name.split("__")[1], .035); lit = res[o]
        key = np.round(np.hstack([co * 500, nn * 4])).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); P = np.hstack([co[first], nn[first] * sig * 4]); cnt = np.bincount(inv); V = np.stack([np.bincount(inv, lit[:, c]) / cnt for c in range(3)], 1); k = min(24, len(P))
        if k < 3: continue
        d, j = cKDTree(P).query(P, k=k, workers=2); w = np.exp(-(d / sig) ** 2); res[o] = ((V[j] * w[..., None]).sum(1) / w.sum(1)[:, None])[inv].astype(np.float32)


def materials():
    """Names in the order of systems/room/materials.gd."""
    import re
    s = open(f"{ROOT}/systems/room/materials.gd").read(); t = s[s.index("const T := {"):]; t = t[:t.index("\n}")]; names = re.findall(r'"(\w+)": \["', t); g = dict((a, float(b)) for a, b in re.findall(r'"(\w+)": ([\d.]+)', s[s.index("const PRINTS"):].split("\n")[0])); return {n: i for i, n in enumerate(names)}, g


def finish(sc, obs, frames, res, only=None):
    """Writes the vertex colours, moves every group into its own frame, joins everything that shares a material, and saves one glb per family (the part of the group name before the first dash)."""
    rows, gloss = materials(); own = {"glass", "acrylic", "torch_glass", "lamp", "sky", "emerg", "led_green", "leds", "mimic", "ribbon"}; lost = {m for _, m in sc.groups} - set(rows) - set(gloss) - own
    if lost: raise RuntimeError("no such material in systems/room/materials.gd: " + ", ".join(sorted(lost)))
    C = np.array(((1, 0, 0), (0, 0, -1), (0, 1, 0)), np.float64); total = 0; fam, out = {}, {}      # Godot axes to Blender axes
    for (grp, mat), g in sc.groups.items():
        kind = "body" if mat in rows else "print" if mat in gloss else mat; fr = np.array(frames.get(grp, frames.get(grp.split("-")[0], Matrix.Identity(4))).inverted()); n = len(g["n"])
        v = np.array(g["v"], np.float64) @ fr[:3, :3].T + fr[:3, 3]; nn = np.array(g["n"], np.float64) @ fr[:3, :3].T; uv = np.array(g["uv"], np.float32); uv[:, 1] = 1 - uv[:, 1]; u2 = np.empty((n, 2), np.float32); u2[:, 0] = (rows[mat] + .5) / 80 if mat in rows else gloss.get(mat, .5); u2[:, 1] = 0.0 if mat == "exit" else 1.0      # v is turned round in the file
        col = np.full((n, 4), .75, np.float32); col[:, 3] = 1.0
        if res is not None: col[:, :3] = np.sqrt(np.clip(res[obs[grp + "__" + mat]], 0, 1))
        a = np.array(g.get("a", []), np.float32); col[:len(a), 3] = a; o = out.setdefault((grp, kind), {"v": [], "f": [], "n": [], "uv": [], "u2": [], "c": [], "k": 0})
        o["v"].append(v @ C.T); o["f"] += [[i + o["k"] for i in f] for f in g["f"]]; o["k"] += len(v); o["n"].append(nn @ C.T); o["uv"].append(uv); o["u2"].append(u2); o["c"].append(col)
    for ob in list(bpy.data.objects): bpy.data.objects.remove(ob)
    for me in list(bpy.data.meshes): bpy.data.meshes.remove(me)
    for (grp, kind), o in out.items():
        me = bpy.data.meshes.new("%s__%s" % (grp, kind)); me.from_pydata(np.concatenate(o["v"]).tolist(), [], o["f"]); me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(o["uv"]).ravel()); me.uv_layers.new(name="Row").data.foreach_set("uv", np.concatenate(o["u2"]).ravel())
        me.shade_smooth(); me.normals_split_custom_set(np.concatenate(o["n"]).tolist()); at = me.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); at.data.foreach_set("color", np.concatenate(o["c"]).ravel()); me.color_attributes.active_color_index = 0; me.color_attributes.render_color_index = 0
        me.materials.append(bpy.data.materials.get("m_" + kind) or bpy.data.materials.new("m_" + kind)); ob = bpy.data.objects.new(me.name, me); bpy.context.collection.objects.link(ob); fam.setdefault(grp.split("-")[0], []).append(ob)
    for f, os_ in fam.items():
        if only and f not in only: continue
        for x in bpy.context.selected_objects: x.select_set(False)
        for ob in os_: ob.select_set(True)
        p = f"{OUT}/{f}.glb"; bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", use_selection=True, export_apply=False, export_yup=True, export_normals=True, export_tangents=False, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_animations=False, export_lights=False, export_cameras=False, export_extras=False)
        n = sum(sum(len(q.vertices) - 2 for q in ob.data.polygons) for ob in os_); total += n; print("%-16s %7d triangles in %2d meshes, %5.0f kB" % (f, n, len(os_), os.path.getsize(p) / 1024))
    print("all", total, "triangles,", sum(map(len, fam.values())), "meshes")
