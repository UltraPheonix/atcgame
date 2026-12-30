"""Switches, buttons, dials and lamps of the tower's own systems (used by systems/hardware/).
   python3 tools/make_switchgear.py [models] [strip] [textures] [sounds]     -> assets/switchgear/switchgear.glb, detail.png, normals.png, letters.png and systems/hardware/hw_font.gd, sounds/*.wav

Every model is ONE mesh with ONE material: the vertex says what it is made of (uv2.x), which moving part it belongs to (uv2.y: 0 fixed, 1, 2), how much sky it
sees (colour r) and whether it lies on an edge where paint wears off (colour g). systems/hardware/hw.gdshader does the rest, so a whole switch is one draw call.
Modelled in millimetres, Godot axes: x right, y up, z out of the panel; z = 0 is the panel."""
import math, os, random, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); OUT = ROOT + "/assets/switchgear"
# the order is the material number; systems/hardware/hw_kit.gd has the colours
MATS = ["light", "charcoal", "black", "rubber", "chrome", "steel", "brass", "ivory", "tint", "lens", "red", "yellow", "orange", "hole", "dial", "alu", "needle", "smoke", "blue", "white", "milk", "glow", "spun", "matte"]
ID = {n: i for i, n in enumerate(MATS)}


# =================================================================================================== models
def models(only=""):
    import bpy, bmesh
    from mathutils import Matrix, Vector
    from mathutils.bvhtree import BVHTree
    from make_tower_lib import Scene, T, RX, RY, RZ, S, rrect, smooth, frame
    bpy.ops.wm.read_factory_settings(use_empty=True)
    R = random.Random(3)

    class Kit(Scene):
        """Same primitives as the tower, but every corner also carries material, part and edge wear."""
        def __init__(s): super().__init__(); s.V = []; s.F = []; s.UV = []; s.N = []; s.C = []; s.P = []; s.part = 0
        def emit(s, bm, mat, m=None, uv="box", smooth=42.0, tess=None, group=None, uvs=None, wear=1.0):
            bm.normal_update(); M = s.M() @ (m or Matrix.Identity(4)); N = M.to_3x3().inverted().transposed(); base = len(s.V); cs = math.cos(math.radians(smooth)); bm.verts.index_update()
            for v in bm.verts: s.V.append(tuple(M @ v.co))
            area = {f: f.calc_area() for f in bm.faces}; flip = M.to_3x3().determinant() < 0; edge = {}
            for v in bm.verts:
                k = 0.0
                for e in v.link_edges:
                    if len(e.link_faces) == 2: k = max(k, math.degrees(e.calc_face_angle_signed(0.0)))
                edge[v] = min(1.0, max(0.0, (k - 17.0) / 26.0)) * wear
            for f in bm.faces:
                fn = f.normal; ax = max(range(3), key=lambda i: abs(fn[i])); idx, uvl, nl, cl = [], [], [], []
                wide = area[f] / max(1e-9, max(e.calc_length() for e in f.edges))          # a broad face stays painted right up to its bevel
                for l in f.loops:
                    co = l.vert.co; idx.append(base + l.vert.index); uvl.append(((co.z, co.y), (co.x, co.z), (co.x, co.y))[ax]); n = Vector((0, 0, 0))
                    for lf in l.vert.link_faces:
                        if lf is f or lf.normal.dot(fn) > cs: n += lf.normal * area[lf]
                    n = N @ n; nl.append(tuple(n.normalized() if n.length > 1e-12 else (N @ fn).normalized())); cl.append(0.0 if wide > 1.6 else edge[l.vert])
                if flip: idx.reverse(); uvl.reverse(); nl.reverse(); cl.reverse()
                s.F.append(idx); s.UV += uvl; s.N += nl; s.C += cl; s.P += [(ID[mat], s.part)] * len(idx)
            bm.free()

        def hollow(s, outer, tools, mat, m=None, **k):
            """outer minus the tools (functions that fill a bmesh), sharp inner edges."""
            def ob(fn):
                bm = bmesh.new(); fn(bm); me = bpy.data.meshes.new("t"); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(o); return o
            a = ob(outer); bs = [ob(t) for t in tools]
            for b in bs: md = a.modifiers.new("b", "BOOLEAN"); md.operation = "DIFFERENCE"; md.solver = "EXACT"; md.object = b
            dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(a.evaluated_get(dg)); bm = bmesh.new(); bm.from_mesh(me)
            for o in [a] + bs: bpy.data.objects.remove(o)
            bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges[:]); s.emit(bm, mat, m, **k)

    def fbox(size, at=(0, 0, 0), bevel=0.0, seg=2):
        def f(bm):
            bmesh.ops.create_cube(bm, size=1.0)
            for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
            if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
            for v in bm.verts: v.co += Vector(at)
        return f
    def fprism(poly, h, m=None, bevel=0.0, seg=2):
        def f(bm):
            vs = [bm.verts.new((p[0], p[1], -h / 2)) for p in poly]; fc = bm.faces.new(vs); r = bmesh.ops.extrude_face_region(bm, geom=[fc])
            for e in r["geom"]:
                if isinstance(e, bmesh.types.BMVert): e.co.z = h / 2
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            if bevel: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > 0.6], offset=bevel, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
            if m: bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
        return f
    def fcyl(r, h, at=(0, 0, 0), seg=24, r2=None):       # along z
        def f(bm):
            bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
            for v in bm.verts: v.co += Vector(at)
        return f

    Z = RX(90)                                            # things made round y stand up along +z after this
    YZ = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))      # a prism drawn as (y, z), running along x
    done = {}
    def lat(k, prof, mat, x=0, y=0, seg=40, **kw): k.lathe(prof, mat, T(x, y, 0) @ Z, seg, **kw)
    def screw(k, x, y, z, r=2.6, mat="brass", a=None):
        """Slotted cheese head: two half moons on a dark floor."""
        a = R.uniform(0, 180) if a is None else a; g = r * 0.14
        with k.at(T(x, y, z) @ RZ(a)):
            k.lathe([(r * 1.10, 0), (r * 1.10, r * .10), (r * .98, r * .22), (0, r * .22)], mat, Z, 16, wear=0)
            for s_ in (0, 180):
                p = [(r * math.cos(t), r * math.sin(t)) for t in [math.asin(g / r) + i * (math.pi - 2 * math.asin(g / r)) / 9 for i in range(10)]]
                k.prism(p, r * .52, mat, RZ(s_) @ T(0, 0, r * .30), r * .13, 1, wear=.5)
    def hexbolt(k, x, y, z, af=13, h=7, mat="steel", a=None, washer=True):
        a = R.uniform(0, 60) if a is None else a; r = af / 2 / math.cos(math.pi / 6)
        with k.at(T(x, y, z)):
            if washer: k.lathe([(af * .80, 0), (af * .80, 1.0), (af * .77, 1.4), (0, 1.4)], mat, Z, 28)
            k.prism([(r * math.cos(math.radians(60 * i)), r * math.sin(math.radians(60 * i))) for i in range(6)], h, mat, RZ(a) @ T(0, 0, 1.4 + h / 2), .5, 1)
            k.lathe([(af * .44, h + 1.4), (af * .40, h + 1.85), (0, h + 1.9)], mat, Z, 24)
    def pozi(k, x, y, z, r=3.2, mat="steel"):
        """Terminal screw down in its hole."""
        with k.at(T(x, y, z) @ RZ(R.uniform(0, 90))):
            k.lathe([(r, -1), (r, .0), (r * .9, .35), (0, .35)], mat, Z, 18)
            for q in (0, 90): k.box((r * 1.15, r * .26, .2), "hole", RZ(q) @ T(0, 0, .30), 0)

    # ------------------------------------------------------------------ plate: stretched to any size by hw_kit.gd (corner vertices keep their distance to the corner)
    k = Kit(); k.rbox((60, 60, 2.2), 2.4, "tint", T(0, 0, 1.1), .55, 2, 4); done["plate"] = k
    k = Kit()
    for x in (-25.5, 25.5):
        for y in (-25.5, 25.5): screw(k, x, y, 2.1, 2.1, "brass")
    done["plate_screws4"] = k
    k = Kit()
    for x in (-25.5, 25.5): screw(k, x, 0, 2.1, 2.1, "brass")
    done["plate_screws2"] = k

    # ------------------------------------------------------------------ the strips under the screens (core/control_strip.gd): own file, "strip" makes only these
    if only:
        done = {}
        def dark_knob(r, h):
            """Black moulded knob: fine ribs, a disc with a ring round it, one white line across the top and down the side."""
            k = Kit(); lat(k, [(r + .9, 0), (r + .9, .7), (r + .3, 1.1), (0, 1.1)], "rubber", seg=48); k.part = 1
            n = 32; star = []; d = 2 * math.pi / n; a0 = d * .5
            for i in range(n):
                a = d * i + a0
                for o, q in ((.0, r - 1.05), (.16, r - .95), (.30, r), (.70, r), (.84, r - .95)): star.append((q * math.cos(a + d * o), q * math.sin(a + d * o)))
            k.prism(star, h - 3.4, "matte", T(0, 0, 1.5 + (h - 3.4) / 2), 0, smooth=24)
            lat(k, [(r - .5, h - 2.2), (r - .7, h - 1.2), (r - 1.5, h - .45), (r * .80, h), (r * .74, h), (r * .72, h - .5)], "charcoal", seg=64)
            lat(k, [(r * .72, h - .5), (r * .715, h - .35), (r * .69, h - .3), (r * .68, h - .5)], "steel", seg=64); lat(k, [(r * .68, h - .5), (0, h - .35)], "matte", seg=48)
            k.box((1.7, r * .52, .5), "white", T(0, r * .70, h - .02), .1, 1); k.box((1.7, .7, h - 5.0), "white", T(0, r - .12, h * .5 + .2), .1, 1); k.part = 0; return k
        done["s_knob_l"] = dark_knob(16.0, 19.0); done["s_knob"] = dark_knob(14.5, 17.5); done["s_knob_s"] = dark_knob(12.5, 16.0)
        k = Kit(); lat(k, [(15.4, 0), (15.4, .8), (14.9, 1.2), (0, 1.2)], "rubber", seg=48); k.part = 1
        lat(k, [(14.4, 1.4), (14.4, 5.6), (13.9, 6.7), (12.8, 7.3), (0, 7.3)], "charcoal", seg=56)
        w = [(-4.2, -13.0), (-3.0, -14.2), (3.0, -14.2), (4.2, -13.0), (4.5, 8.0), (3.4, 14.4), (2.2, 15.6), (-2.2, 15.6), (-3.4, 14.4), (-4.5, 8.0)]
        k.prism(w[::-1][::-1], 11.4, "matte", T(0, 0, 12.6), 1.3, 3); k.box((1.6, 11.0, .5), "white", T(0, 8.6, 18.2), .12, 1); k.box((1.6, .6, 7.0), "white", T(0, 15.5, 12.8), .1, 1); k.part = 0; done["s_rotary"] = k
        # a key of any size: stretched like the plates, so only its corners are modelled. The cap can take the colour of a plate.
        k = Kit(); frame(k, 18.2, 16.2, .9, 2.2, "black", T(0, 0, 0), .9, 2.0, .35, back=False); k.box((19, 17, .3), "hole", T(0, 0, .25), 0)
        k.part = 1; k.rbox((17.4, 15.4, 9.4), 1.3, "tint", T(0, 0, 4.6), 1.15, 4, 5); k.part = 0; done["s_key"] = k
        k = Kit(); k.part = 1; frame(k, 8.6, 1.9, .5, .7, "black", T(0, 0, 9.05), .4, .55, .12, back=False); k.rbox((8.5, 1.8, .6), .4, "lens", T(0, 0, 9.15), .2, 2, 3); k.part = 0; done["s_lamp"] = k
        k = Kit(); k.rbox((60, 60, 26), 3.0, "charcoal", T(0, 0, -13.0), 1.6, 3, 5); done["s_house"] = k
        k = Kit(); k.rbox((60, 60, 2.4), 2.6, "tint", T(0, 0, 1.0), .8, 3, 4); done["s_plate"] = k
        k = Kit()
        for x in (-24.4, 24.4):
            for y in (-24.4, 24.4): lat(k, [(3.3, 2.15), (3.3, 2.3), (2.7, 2.35)], "hole", x, y, 20); screw(k, x, y, 2.2, 2.5, "steel")
        done["s_screws"] = k
        export(done, bpy, BVHTree, Vector, "strip.glb"); return

    # ------------------------------------------------------------------ circuit breaker, 1 to 3 poles
    for n in (1, 2, 3):
        k = Kit(); W = 18 * n
        side = [(-42.5, 0), (42.5, 0), (42.5, 25), (41.5, 26), (24, 26), (22.6, 38.0), (21.6, 39), (-21.6, 39), (-22.6, 38), (-24, 26), (-41.5, 26), (-42.5, 25)]     # y, z
        for i in range(n):
            x = (i - (n - 1) / 2) * 18; f = RY(90) @ RZ(0)
            poly = [(-z, y) for y, z in side]                       # prism runs along z, turned so that it runs along x
            tools = [fcyl(3.9, 14, (0, 33.2, 26)), fcyl(3.9, 14, (0, -33.2, 26)), fbox((12.4, 21, 18), (0, 3.0, 36))]
            if i == n // 2: tools.append(fbox((9.0, 4.4, 9), (0, -14.6, 38)))
            k.hollow(fprism(poly[::-1], 17.7, RY(90), .55, 2), tools, "light", T(x, 0, 0))
            for y in (33.2, -33.2): pozi(k, x, y, 20.5); k.lathe([(3.9, 25.6), (4.5, 26.05), (4.5, 25.9)], "light", T(x, y, 0) @ Z, 20)
            k.box((13.2, 24, 1), "hole", T(x, 3, 27.6), 0)
            # little rib marks on the shoulders and the clip foot
            for j in range(4): k.box((9, .7, .5), "light", T(x, 28.2 - j * 1.2, 26.1), .2, 1)
            k.box((9, 5.4, 3), "charcoal", T(x, -43.6, 4), .8)
            k.part = 1
            with k.at(T(x, 3.0, 30.0)):
                k.cyl(7.6, 11.4, "blue", RZ(90), 28, .4); k.prism([(-2.4, 5), (2.4, 5), (1.9, 16.4), (1.3, 17.3), (-1.3, 17.3), (-1.9, 16.4)], 11.4, "blue", YZ, .5, 2)
                for j in (-1.0, 0, 1.0): k.box((10.4, .5, .7), "blue", T(0, j * 1.1, 17.4), .2, 1)
            k.part = 0
        if n > 1:
            k.part = 1; k.box((W - 7.6, 3.4, 5.0), "blue", T(0, 3.0, 44.6), .7, 2); k.part = 0
        k.part = 2; k.box((9.6, 5.6, .8), "hole", T(((n // 2) - (n - 1) / 2) * 18, -14.6, 35.0), 0); k.box((9.6, 5.6, .8), "orange", T(((n // 2) - (n - 1) / 2) * 18, -20.4, 35.0), 0); k.part = 0
        done["breaker%d" % n] = k

    # ------------------------------------------------------------------ main breaker with a U handle
    k = Kit()
    body = [(-92, 0), (92, 0), (92, 34), (88, 38), (66, 40), (61, 66), (57, 70), (-57, 70), (-61, 66), (-66, 40), (-88, 38), (-92, 34)]
    vents = [fbox((3.0, 13, 8), (x, s_ * 79, 40), 0) for x in range(-48, 49, 8) for s_ in (-1, 1) if abs(abs(x) - 24) > 3]
    k.hollow(fprism([(-z, y) for y, z in body][::-1], 128, RY(90), 2.2, 3), [fbox((36, 17, 14), (0, -34, 70), 0)] + vents, "charcoal")
    for x in (-24, 24):
        for s_ in (-1, 1): k.boxa((x - 1.3, s_ * 65, 30), (x + 1.3, s_ * 94, 46), "charcoal", .8)
    for x in (-54, 54):
        for y in (-48, 48): screw(k, x, y, 69.6, 4.2, "steel")
    frame(k, 36, 17, 4.0, 3.4, "black", T(0, -34, 70.0), 2.4, 2.6, .7, back=False)
    k.part = 2; k.box((38, 17.6, .8), "hole", T(0, -34, 64.0), 0); k.box((38, 17.6, .8), "orange", T(0, -52, 64.0), 0); k.part = 0
    for s_ in (-1, 1):                                              # bearings on both sides
        k.cyl(17, 7, "steel", T(s_ * 66.5, 0, 34) @ RZ(90), 40, .8); k.boxa((s_ * 64, -30, 0), (s_ * 72, 30, 22), "charcoal", 1.4)
    k.part = 1
    with k.at(T(0, 0, 34)):
        for s_ in (-1, 1):
            arm = [(-13, -13), (13, -13), (10.5, 10), (8.2, 96), (5.5, 100), (-5.5, 100), (-8.2, 96), (-10.5, 10)]
            k.prism([(y, z) for y, z in arm], 6.0, "steel", T(s_ * 74, 0, 0) @ YZ, .9, 2)
            with k.at(T(s_ * 77, 0, 0) @ RY(s_ * 90)): hexbolt(k, 0, 0, 0, 15, 7)
            with k.at(T(s_ * 77, 0, 88) @ RY(s_ * 90)): k.lathe([(5.4, 0), (5.4, 1.4), (4.2, 2.6), (0, 2.8)], "steel", Z, 20)
        k.cyl(8.0, 144, "steel", T(0, 0, 88) @ RZ(90), 24, .6)
        prof = [(11.2, -61), (13.6, -60), (14.2, -57), (13.4, -53)]
        for j in range(-5, 6): prof += [(13.0, j * 9 - 3.4), (13.7, j * 9 - 1.8), (13.7, j * 9 + 1.8), (13.0, j * 9 + 3.4)]
        prof += [(13.4, 53), (14.2, 57), (13.6, 60), (11.2, 61)]
        k.lathe(prof, "tint", T(0, 0, 88) @ RZ(90), 32, smooth=50, wear=.5)
    k.part = 0; done["breaker_big"] = k

    # ------------------------------------------------------------------ toggle, and the red cover that goes over it
    def bush(k, up=0.0):
        k.lathe([(9.6, 0), (9.6, .7), (9.2, 1.1), (6.2, 1.1)], "steel", Z, 32)
        r = 7.0 / math.cos(math.pi / 6); k.prism([(r * math.cos(math.radians(60 * i + 30)), r * math.sin(math.radians(60 * i + 30))) for i in range(6)], 3.0, "chrome", RZ(8) @ T(0, 0, 2.6), .45, 2)
        pr = [(5.9, 1.0)]
        for j in range(5): pr += [(5.9, 4.0 + j * .95), (5.35, 4.45 + j * .95)]
        pr += [(5.8, 8.9), (5.3, 9.6), (3.9, 9.8), (3.4, 7.0), (0, 6.6)]; k.lathe(pr, "chrome", Z, 32, smooth=30)
    for name in ("toggle", "toggle_tip", "toggle_guard"):
        k = Kit(); bush(k); k.part = 1
        with k.at(T(0, 0, 7.6)):
            k.lathe([(0, -1), (2.6, -.5), (3.2, .8), (2.5, 2.3), (2.0, 3.2), (2.1, 6), (3.3, 21), (3.55, 23.5), (3.3, 25.2), (2.2, 26.5), (0, 26.9)], "chrome", Z, 24)
            if name == "toggle_tip": k.lathe([(3.0, 11.4), (3.75, 11.6), (4.35, 22.6), (4.5, 24.6), (4.1, 26.6), (2.7, 28.0), (0, 28.4)], "tint", Z, 28)
        k.part = 0
        if name == "toggle_guard":
            k.box((25, 44, 1.2), "steel", T(0, 1.5, .6), .4)                       # its foot, a yoke round the bushing
            for s_ in (-1, 1): k.prism([(17, 0), (27, 0), (27, 9), (24, 12), (19, 12), (17, 9)], 1.2, "steel", T(s_ * 11.6, 0, 0) @ YZ, .3, 1)
            k.cyl(1.7, 27, "steel", T(0, 22, 7.6) @ RZ(90), 16, .3)
            for j in range(7): k.lathe([(2.3, -.6), (2.7, -.3), (2.7, .3), (2.3, .6)], "steel", T(-5 + j * 1.4, 22, 7.6) @ RZ(90), 14)
            k.part = 2
            with k.at(T(0, 22, 7.6)):
                pf = [(1.6, 3.4), (-2, 11), (-7, 22), (-12, 28.4), (-18, 31.4), (-25, 32.0), (-33, 30.4), (-39, 26.0), (-42.5, 19), (-44, 10), (-44.4, 1.0)]      # y, z of the front skin
                pts = smooth([(0, y, z) for y, z in pf], 3); n = len(pts) - 1
                k.surf(lambda u, v: (-10.6 + 21.2 * u, pts[round(v * n)][1], pts[round(v * n)][2]), 1, n, "tint", None, 1.1, flip=False, smooth=30)
                for s_ in (-1, 1):
                    poly = [(p[1], p[2] - .2) for p in pts] + [(-30, 1.0), (-4, 1.0), (-2.2, -2.6), (2.2, -2.6), (3.0, 1.0)]
                    k.prism(poly, 1.1, "tint", T(s_ * 10.4, 0, 0) @ YZ, .35, 1)
                k.prism([(-12, -1.2), (12, -1.2), (12, .2), (9, 5.2), (6, 6.4), (-6, 6.4), (-9, 5.2), (-12, .2)], 1.3, "tint", T(0, -44.3, 2.6) @ RX(90), .4, 2)      # lip for the finger
            k.part = 0
        done[name] = k

    # ------------------------------------------------------------------ push buttons
    k = Kit(); lat(k, [(15.6, 0), (15.6, 2.0), (15.0, 3.6), (13.6, 5.0), (12.6, 5.3), (11.7, 4.8), (11.5, 3.8), (11.5, -1)], "chrome", seg=48); lat(k, [(11.6, .2), (0, .2)], "hole", seg=24)
    lat(k, [(15.7, 1.0), (16.0, .8), (16.0, 0)][::-1], "rubber", seg=48)
    k.part = 1; lat(k, [(10.9, .4), (10.9, 7.6), (10.6, 8.6), (9.9, 9.3), (9.1, 9.4), (8.8, 9.0), (6.4, 9.35), (3.2, 9.6), (0, 9.7)], "lens", seg=44, smooth=30); k.part = 0; done["button"] = k
    k = Kit(); frame(k, 28, 28, 4.6, 8, "black", T(0, 0, 0), 3.2, 7.0, 1.0, back=False); k.box((30, 30, .4), "hole", T(0, 0, .3), 0)
    frame(k, 27.4, 27.4, .7, 3, "steel", T(0, 0, 4.6), .8, 2.7, .2, back=False)
    k.part = 1; k.rbox((26.8, 26.8, 10), 1.6, "lens", T(0, 0, 6.6), .9, 3); k.part = 0; done["button_square"] = k
    # a latched one sits in the same bezel; mushroom: push, twist to release
    k = Kit(); lat(k, [(24.5, 0), (24.5, 1.2), (24.0, 1.8), (13, 1.8)], "yellow", seg=56); lat(k, [(15.6, 1.8), (15.6, 6.4), (14.9, 7.4), (11.2, 7.6), (10.6, 6.4), (10.6, 0)], "chrome", seg=44)
    k.part = 1; lat(k, [(9.0, 0), (9.0, 17), (10.4, 18.6)], "charcoal", seg=28)
    k.lathe([(10.4, 18.4), (17.6, 18.4), (19.4, 19.2), (20.4, 21.4), (20.4, 25.6), (19.8, 28.4), (17.8, 31.0), (14, 33.0), (8, 34.2), (0, 34.6)], "tint", Z, 56)
    for i in range(12): a = math.radians(30 * i); k.rod((20.25 * math.cos(a), 20.25 * math.sin(a), 20.6), (20.25 * math.cos(a), 20.25 * math.sin(a), 26.4), .75, "tint", 8)
    k.part = 0; done["mushroom"] = k

    # ------------------------------------------------------------------ selector, key switch, continuous knob
    k = Kit(); lat(k, [(19.0, 0), (19.0, 1.6), (18.3, 3.0), (16.4, 3.6), (0, 3.6)], "chrome", seg=52)
    k.part = 1; lat(k, [(15.4, 3.4), (15.6, 6.4), (15.0, 7.6), (13.8, 8.0), (0, 8.0)], "black", seg=44)
    wing = [(-5.0, -13.0), (-3.4, -14.8), (3.4, -14.8), (5.0, -13.0), (5.4, 6), (3.9, 17.6), (2.6, 19.2), (-2.6, 19.2), (-3.9, 17.6), (-5.4, 6)]
    k.prism(wing, 17, "black", T(0, 0, 15.4), 1.7, 3); k.box((1.9, 15.4, .5), "white", T(0, 9.2, 23.8), .15, 1); k.box((1.9, .6, 9.5), "white", T(0, 19.05, 17.6), .1, 1); k.part = 0; done["rotary"] = k
    k = Kit(); lat(k, [(15.4, 0), (15.4, 3.0), (14.6, 5.4), (12.6, 6.6), (10.6, 6.4), (10.2, 5.6), (10.2, 0)], "chrome", seg=48)
    k.part = 1; lat(k, [(9.9, 0), (9.9, 5.6), (9.4, 6.2), (0, 6.2)], "brass", seg=40); k.box((1.7, 4.4, .4), "white", T(0, 7.0, 6.3), 0)
    k.box((2.0, 7.4, 12), "steel", T(0, 0, 11.0), .3, 1); k.box((2.4, 9.0, .3), "hole", T(0, 0, 6.3), 0)
    hd = [(-3.6, 15), (3.6, 15), (5.0, 17.4), (10.6, 19.0), (12.4, 22.4), (12.4, 34.2), (9.6, 38.6), (4.4, 40.2), (-4.4, 40.2), (-9.6, 38.6), (-12.4, 34.2), (-12.4, 22.4), (-10.6, 19.0), (-5.0, 17.4)]
    k.hollow(fprism(hd[::-1], 5.0, YZ, 1.2, 3), [lambda bm: (fcyl(2.6, 20)(bm), bmesh.ops.transform(bm, matrix=T(0, 0, 35.2) @ RY(90), verts=bm.verts[:]))], "tint")
    k.tube([(3.2 * math.sin(a) * 2.6, 9.5 * (1 - math.cos(a)) * -1.0 + 0, 35.2 + 0 * a) for a in [2 * math.pi * i / 28 for i in range(28)]], .75, "steel", T(0, 1.2, 0) @ RZ(8), 8, True)
    k.part = 0; done["key"] = k
    k = Kit(); lat(k, [(18.0, 0), (18.0, .8), (17.4, 1.2), (0, 1.2)], "rubber", seg=44)
    k.part = 1; lat(k, [(17.0, 1.4), (17.0, 2.6), (16.2, 3.8), (13.4, 4.4)], "alu", seg=52)
    n = 40; star = []
    for i in range(n): a = 2 * math.pi * i / n; d = 2 * math.pi / n; star += [(13.3 * math.cos(a + d * o), 13.3 * math.sin(a + d * o)) if h else (12.55 * math.cos(a + d * o), 12.55 * math.sin(a + d * o)) for o, h in ((0, 0), (.28, 1), (.72, 1))]
    k.prism(star, 15.5, "alu", T(0, 0, 11.6), 0, smooth=20); lat(k, [(13.1, 19.2), (12.9, 20.0), (12.2, 20.7), (11.2, 20.9), (10.6, 20.4)], "spun", seg=48); lat(k, [(10.6, 20.3), (0, 20.3)], "black", seg=36)
    k.box((1.9, 9.6, .5), "white", T(0, 6.0, 20.35), .12, 1); k.box((1.9, 3.6, .4), "white", T(0, 15.0, 4.05) @ RX(-13), 0); k.part = 0; done["knob"] = k

    # ------------------------------------------------------------------ rocker
    for name, mat in (("rocker", "black"), ("rocker_lit", "lens")):
        k = Kit(); frame(k, 20.6, 32.6, 3.6, 5, "black", T(0, 0, 0), 2.6, 4.0, .8, back=False); k.box((22, 34, .3), "hole", T(0, 0, .3), 0)
        k.part = 1; arc = [(-16, 9.2), (-15.4, 10.0)] + [(y, 5.2 + 4.9 * (abs(y) / 15.4) ** 1.6) for y in (-13, -10, -7, -4, 0, 4, 7, 10, 13)] + [(15.4, 10.0), (16, 9.2), (16, 0), (-16, 0)]
        k.prism([(-z, y) for y, z in arc], 19.8, mat, T(0, 0, 0) @ RY(90), .5, 2, smooth=50)
        for s_ in (-1, 1):
            for j in range(3): k.box((11, .7, .6), mat, T(0, s_ * (11.2 + j * 1.5), [8.3, 9.1, 9.9][j] + .1) @ RX(s_ * -24), .2, 1)
        k.part = 0; done[name] = k

    # ------------------------------------------------------------------ fire call point
    k = Kit(); red = rrect(87, 87, 7, 5)
    k.hollow(fprism(red, 46, T(0, 0, 23), 3.2, 3), [fbox((62, 46, 30), (0, -4, 42), 0)], "red"); frame(k, 60, 44, 2.6, 3, "red", T(0, -4, 45.4), 1.5, 1.6, .7, back=False)
    k.box((62, 46, .6), "hole", T(0, -4, 28.0), 0); k.box((60, 9, 1), "yellow", T(0, 13.2, 29), .1)
    jag = [(-30, 0.0), (-24, 1.6), (-19, -1.2), (-12, 2.4), (-6, .2), (-1, -2.0), (5, 1.4), (11, -.4), (16, 2.0), (23, -1.6), (30, .6)]
    k.part = 1; k.prism([(-30, 18)] + [(x, y - 4) for x, y in jag] + [(30, 18)], 1.6, "white", T(0, 0, 42.6), 0)
    k.part = 2; k.prism([(30, -26)] + [(x, y - 4) for x, y in jag[::-1]] + [(-30, -26)], 1.6, "white", T(0, 0, 42.6), 0); k.part = 0
    k.lathe([(3.4, 45.2), (3.4, 46.4), (2.5, 46.9), (2.3, 46.6)], "chrome", T(32, 32, 0) @ Z, 20); k.lathe([(2.3, 45.6), (2.1, 47.4), (1.2, 48.2), (0, 48.4)], "lens", T(32, 32, 0) @ Z, 16)
    screw(k, 0, -34.5, 45.9, 2.4, "steel")
    done["call_point"] = k

    # ------------------------------------------------------------------ lever in a slotted quadrant
    k = Kit(); k.hollow(fprism(rrect(34, 116, 5, 5), 9, T(0, 0, 4.5), 1.2, 3), [fprism(rrect(9.5, 100, 4.6, 6), 30, T(0, 0, 4))], "charcoal"); k.box((12, 102, .4), "hole", T(0, 0, .3), 0)
    for s_ in (-1, 1): k.box((3.9, 99, 1.2), "rubber", T(s_ * 2.55, 0, 6.6) @ RY(s_ * 14), .3, 1)
    for x in (-12.4, 12.4):
        for y in (-52.5, 52.5): screw(k, x, y, 8.8, 2.1, "steel")
    k.part = 1
    with k.at(T(0, 0, -18)):
        k.prism([(-5.2, 0), (5.2, 0), (3.6, 88), (-3.6, 88)], 3.6, "steel", YZ, .7, 2)
        k.lathe([(4.2, 84), (5.2, 85), (5.2, 90), (6.4, 91.5), (9.6, 95), (11.6, 100), (12.2, 105), (11.4, 110.5), (8.8, 115), (5.0, 117.4), (0, 118.2)], "tint", Z, 36)
    k.part = 0; done["lever"] = k

    # ------------------------------------------------------------------ things that only show something
    k = Kit(); lat(k, [(4.6, 0), (4.6, 1.2), (4.2, 1.9), (3.3, 2.1), (2.9, 1.7), (2.9, 0)], "chrome", seg=26); lat(k, [(2.75, .2), (2.75, 2.4), (2.4, 3.7), (1.5, 4.7), (0, 5.1)], "lens", seg=22); done["led"] = k
    k = Kit(); lat(k, [(2.0, 0), (2.0, .9), (1.7, 1.5), (.9, 1.9), (0, 2.0)], "lens", seg=14); done["led_small"] = k
    k = Kit(); lat(k, [(15.4, 0), (15.4, 3.2), (14.7, 5.6), (13.4, 6.6), (12.2, 6.4), (11.6, 5.4), (11.6, 0)], "chrome", seg=48)
    ribs = [(11.4, 1), (11.4, 7.4)]
    for j in range(5): t0, t1 = j / 5, (j + .8) / 5; ribs += [(11.4 * math.cos(t0 * 1.45) ** .8, 7.4 + 8.2 * math.sin(t0 * 1.45) + .55), (11.4 * math.cos(t1 * 1.45) ** .8 - .1, 7.4 + 8.2 * math.sin(t1 * 1.45) + .25)]
    k.lathe(ribs + [(0, 15.9)], "lens", Z, 48, smooth=24); done["pilot"] = k
    k = Kit(); frame(k, 54, 54, 3.0, 9, "black", T(0, 0, 0), 1.6, 8.0, .8, back=False)
    k.rbox((53.6, 53.6, 2.0), .6, "milk", T(0, 0, 5.4), .5, 2, 2); done["tile"] = k
    for name, hx, hy, r in (("gauge", 31.0, -31.0, 1.0), ("gauge_round", 0.0, 0.0, .62)):
        k = Kit(); frame(k, 82, 82, 7.0, 15, "black", T(0, 0, 0), 4.0, 14.0, 1.6, back=False); frame(k, 80.6, 80.6, .8, 6, "matte", T(0, 0, 0), .8, 11.0, .2, back=False)
        k.box((84, 84, 1), "dial", T(0, 0, 5.5), 0)
        if name == "gauge": k.prism([(41, -41), (41, -22)] + [(31 + 12 * math.cos(math.radians(a)), -31 + 12 * math.sin(math.radians(a))) for a in range(48, 224, 11)] + [(21, -41)], 2.4, "black", T(0, 0, 9.6), .4, 1)   # cover over the movement
        else: lat(k, [(6.4, 9.0), (6.4, 10.8), (5.8, 11.4), (0, 11.4)], "black", seg=28)
        k.part = 1
        with k.at(T(hx, hy, 8.0)):
            L = 58.0 * r; k.prism([(-1.5, -8), (1.5, -8), (.95, L * .62), (.35, L), (-.35, L), (-.95, L * .62)], .55, "needle", None, 0)
            k.lathe([(3.4, 0), (3.4, .9), (2.6, 1.3), (0, 1.3)], "needle", Z, 20)
        k.part = 0; screw(k, *((0, -45.0, 13.2)), 2.3, "black", 12) if name == "gauge" else None; done[name] = k
    k = Kit(); frame(k, 52, 22, 4.0, 10, "black", T(0, 0, 0), 2.2, 9.0, 1.0, back=False); k.box((53, 23, .6), "smoke", T(0, 0, 4.6), 0); done["display"] = k
    # a loose end of cable gland, useful at the back of anything
    k = Kit(); k.prism([(11.5 * math.cos(math.radians(60 * i)), 11.5 * math.sin(math.radians(60 * i))) for i in range(6)], 6, "matte", T(0, 0, 3), .7, 2); lat(k, [(9.6, 6), (9.6, 9), (9.2, 9.6)], "matte", seg=30)
    k.prism([(10.6 * math.cos(math.radians(60 * i + 20)), 10.6 * math.sin(math.radians(60 * i + 20))) for i in range(6)], 9, "matte", T(0, 0, 14), .9, 2); lat(k, [(9.6, 18.4), (7.6, 21.6), (5.2, 22.6), (4.9, 22.0)], "matte", seg=30); done["gland"] = k

    export(done, bpy, BVHTree, Vector)


def place_on_lens(k):
    """Where a corner lies on the glowing cap it belongs to (0..1 across it), so that the shader can put the bulb behind its middle."""
    out = np.full((len(k.P), 2), .5, np.float32); V = np.array(k.V, np.float32); idx = np.concatenate([np.array(f) for f in k.F]); m = np.array([p[0] for p in k.P])
    for i in (ID["lens"], ID["milk"]):
        q = m == i
        if q.any(): c = V[idx[q]][:, :2]; lo = c.min(0); hi = c.max(0); out[q] = (c - lo) / (hi - lo)
    return out

def export(done, bpy, BVHTree, Vector, file="switchgear.glb"):
    rng = np.random.default_rng(5); n = 40; u = (np.arange(n) + .5) / n; ph = np.arange(n) * 2.399963; rr = np.sqrt(u); DIR = np.stack([rr * np.cos(ph), rr * np.sin(ph), np.sqrt(1 - u)], 1)
    total = 0
    for name, k in done.items():
        parts = {}                                                        # a moving part shades itself and what it covers at rest; a cover does not darken what is under it
        P = np.array([p[1] for p in k.P]); V = [Vector(v) for v in k.V]; at = 0; fp = []
        for f in k.F: fp.append(int(P[at])); at += len(f)
        skip = {0: {2} if name in ("toggle_guard", "call_point") else set(), 1: {2} if name == "toggle_guard" else set(), 2: set()}
        tree = {q: BVHTree.FromPolygons(V, [f for f, a in zip(k.F, fp) if a not in skip[q]]) for q in set(fp)}
        cache = {}; ao = np.ones(len(k.N)); i = 0; floor = name not in ("plate", "s_plate", "s_house")
        for f, q in zip(k.F, fp):
            for vi in f:
                nn = k.N[i]; key = (vi, q, round(nn[0], 1), round(nn[1], 1), round(nn[2], 1))
                if key not in cache:
                    N = Vector(nn); a = Vector((0, 1, 0)) if abs(N.y) < .9 else Vector((1, 0, 0)); X = N.cross(a).normalized(); Y = N.cross(X); o = V[vi] + N * .06; open_ = 0.0
                    for d in DIR:
                        w = X * d[0] + Y * d[1] + N * d[2]; h = tree[q].ray_cast(o, w, 34.0); dist = h[3] if h[0] is not None else 99.0
                        if floor and w.z < -1e-4 and o.z > 0: dist = min(dist, o.z / -w.z)          # the panel it stands on
                        open_ += min(1.0, dist / 34.0) ** .7
                    cache[key] = open_ / len(DIR)
                ao[i] = cache[key]; i += 1
        me = bpy.data.meshes.new(name); me.from_pydata([(v.x / 1000, -v.z / 1000, v.y / 1000) for v in V], [], k.F); L = len(k.N)
        uv = me.uv_layers.new(name="UVMap"); a = np.array(k.UV, np.float32) / 1000.0 * 20.0; a[:, 1] = 1.0 - a[:, 1]; uv.data.foreach_set("uv", a.ravel())                # one repeat of the detail textures is 5 cm
        u2 = me.uv_layers.new(name="UV2"); a = (np.array(k.P, np.float32) + .5) / np.array([32.0, 4.0], np.float32); a[:, 1] = 1.0 - a[:, 1]; u2.data.foreach_set("uv", a.ravel())
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER"); a = np.ones((L, 4), np.float32); a[:, 0] = np.sqrt(np.clip(ao * 1.12, 0, 1)); a[:, 1] = k.C; a[:, 2:] = place_on_lens(k); col.data.foreach_set("color", a.ravel()); me.color_attributes.active_color_index = 0
        me.shade_smooth(); me.normals_split_custom_set([(q[0], -q[2], q[1]) for q in k.N])
        m = bpy.data.materials.get("sw") or bpy.data.materials.new("sw"); m.use_nodes = True; me.materials.append(m); ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
        t = sum(len(f) - 2 for f in k.F); total += t; print("  %-15s %5d tris" % (name, t), flush=True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT + "/" + file, export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_apply=False)
    print("total", total, "tris,", os.path.getsize(OUT + "/" + file) // 1024, "KB")


# =================================================================================================== textures
def textures():
    from PIL import Image, ImageDraw, ImageFont
    from scipy import ndimage as nd
    os.makedirs(OUT, exist_ok=True); rng = np.random.default_rng(11); n = 512; R = random.Random(4)
    blur = lambda a, s_: nd.gaussian_filter(a, s_, mode="wrap")
    unit = lambda a: (a - a.min()) / (a.max() - a.min())
    std = lambda a: (a - a.mean()) / a.std()
    def fbm(octs, base=4, fall=.55):
        f = np.fft.fftfreq(n) * n; q = np.hypot(*np.meshgrid(f, f)); amp = np.where(q < base, 0, 1 / np.maximum(q, 1) ** (1 + fall)); amp[q > base * 2 ** octs] = 0
        return unit(np.clip(std(np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * amp))), -2.6, 2.6))
    # r fine grain, g scratches, b smudges and dust, a where paint chips first. One repeat = 5 cm
    peel = std(blur(rng.standard_normal((n, n)), 2.2)); fine = std(blur(rng.standard_normal((n, n)), .8))
    big = Image.new("L", (n * 2, n * 2), 0); d = ImageDraw.Draw(big)
    for i in range(120):
        x, y, a, l = R.uniform(0, 2 * n), R.uniform(0, 2 * n), R.gauss(.5, .9), R.expovariate(1 / 60) + 8; v = int(R.uniform(40, 220)) if R.random() < .25 else int(R.uniform(15, 80)); c = R.uniform(-.004, .004)
        pts = [(x + math.cos(a + c * t) * t, y + math.sin(a + c * t) * t) for t in np.linspace(0, l, 14)]
        for ox in (-2 * n, 0, 2 * n):
            for oy in (-2 * n, 0, 2 * n): d.line([(p[0] + ox, p[1] + oy) for p in pts], fill=v, width=1 if R.random() < .8 else 2)
    scr = np.asarray(big.resize((n, n), Image.BOX), np.float32) / 255 * 1.6
    chips = unit(np.clip(std(fbm(5, 7, .2)) + .35 * peel, -2.4, 2.4)); smudge = fbm(5, 2, .8)
    save = lambda f, a: Image.fromarray((np.clip(np.dstack(a), 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(OUT + "/" + f)
    save("detail.png", [.5 + peel * .11 + fine * .07, np.clip(scr, 0, 1), smudge, chips])
    def nrm(h, k): return np.clip(.5 - (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k, 0, 1), np.clip(.5 + (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k, 0, 1)
    hair = nd.gaussian_filter1d(rng.standard_normal((n, n)), 26, axis=1, mode="wrap"); hair = std(hair)
    a, b = nrm(peel + .12 * fine - scr * 1.2, .22), nrm(hair * .8 - scr * .8, .14); save("normals.png", [a[0], a[1], b[0], b[1]])
    letters(Image, ImageDraw, ImageFont, nd)
    spec = {"detail.png": (2, 0), "normals.png": (2, 0), "letters.png": (0, 0)}
    for f, (mode, nm) in spec.items():
        p = OUT + "/" + f + ".import"; t = open(p).read() if os.path.exists(p) else '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\ncompress/normal_map=0\nmipmaps/generate=false\ndetect_3d/compress_to=1\n'
        for a, v in (("compress/mode", mode), ("compress/high_quality", "true" if mode == 2 else "false"), ("compress/normal_map", 2), ("mipmaps/generate", "true"), ("detect_3d/compress_to", 0)): t = re.sub(re.escape(a) + "=.*", "%s=%s" % (a, v), t)
        open(p, "w").write(t)


def letters(Image, ImageDraw, ImageFont, nd):
    """One picture with the distance to the edge of every letter: stays sharp at any size, and gives engraved letters their bevel. The same for handwriting."""
    from make_tower_tex import G as STROKES
    EM, SS, SP = 58, 8, 7; W, H = 1024, 1024; f = ImageFont.truetype(ROOT + "/assets/fonts/B612-Bold.ttf", EM * SS)
    chars = [chr(c) for c in range(33, 127)] + list("°·–—±×Ω²³µ←→↑↓●ÅÄÖåäöéèüØøÆæ"); cmap = set(ImageFontMap(ROOT + "/assets/fonts/B612-Bold.ttf")); atlas = np.zeros((H, W), np.float32); x = y = 2; row = 0; out = {}; hand = {}
    def place(mask, ox, top, adv, into, ch):
        """mask: SS times too large, with a border of SP; ox, top: where its corner lies from the pen, y up, in letter pixels."""
        nonlocal x, y, row
        inside = nd.distance_transform_edt(mask) - nd.distance_transform_edt(~mask); h, w = mask.shape[0] // SS, mask.shape[1] // SS
        q = inside[:h * SS, :w * SS].reshape(h, SS, w, SS).mean((1, 3)) / SS; q = np.clip(.5 + q / (2 * SP), 0, 1)
        if x + w + 2 > W: x = 2; y += row + 2; row = 0
        assert y + h + 2 <= H, "letters.png is full"
        atlas[y:y + h, x:x + w] = q; into[ch] = [adv / EM, ox / EM, (top - h) / EM, (ox + w) / EM, top / EM, x / W, y / H, (x + w) / W, (y + h) / H]; x += w + 2; row = max(row, h)
    for ch, pts in (("▲", [(4, 4), (40, 4), (22, 38)]), ("▼", [(4, 38), (22, 4), (40, 38)])):       # the font has no matching pair
        w, h = (44 + 2 * SP) * SS, (42 + 2 * SP) * SS; im = Image.new("L", (w, h), 0); ImageDraw.Draw(im).polygon([((a + SP) * SS, h - (b + SP) * SS) for a, b in pts], fill=255); place(np.asarray(im) > 127, -SP, 42 + SP, 44, out, ch)
    for ch in chars:
        if ch in out: continue
        if ord(ch) not in cmap: print("no letter", ch); continue
        bb = f.getbbox(ch, anchor="ls"); pad = SP * SS; x0 = math.floor(bb[0] / SS) * SS - pad; y0 = math.floor(bb[1] / SS) * SS - pad; w = math.ceil((bb[2] + pad - x0) / SS) * SS; h = math.ceil((bb[3] + pad - y0) / SS) * SS
        im = Image.new("L", (w, h), 0); ImageDraw.Draw(im).text((-x0, -y0), ch, font=f, fill=255, anchor="ls"); place(np.asarray(im) > 127, x0 / SS, -y0 / SS, f.getlength(ch) / SS, out, ch)
    x = 2; y += row + 2; row = 0; R = random.Random(8); u = EM * .72 / 6 * SS
    for ch, st in STROKES.items():
        narrow = ch in "I1.,:'!"; pad = SP * SS + 20; w = int(5.6 * u + 2 * pad); h = int(7 * u + 2 * pad); w -= w % SS; h -= h % SS; im = Image.new("L", (w, h), 0); d = ImageDraw.Draw(im); by = h - pad
        for stroke in st.split("|"):
            P = [((int(t[0]) - (1 if narrow else 0)) * u + int(t[1]) * u * .12 + R.uniform(-.12, .12) * u + pad, by - int(t[1]) * u + R.uniform(-.12, .12) * u) for t in stroke.split()]; Q = []
            for i in range(len(P) - 1):
                a, b, c, e = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
                for j in range(8): t = j / 8; Q.append(tuple(.5 * (2 * b[m] + (c[m] - a[m]) * t + (2 * a[m] - 5 * b[m] + 4 * c[m] - e[m]) * t * t + (3 * b[m] - a[m] - 3 * c[m] + e[m]) * t ** 3) for m in (0, 1)))
            Q.append(P[-1]); r = .36 * u
            for a, b in zip(Q, Q[1:]): d.line([a, b], fill=255, width=int(2 * r))
            for a in Q: d.ellipse([a[0] - r, a[1] - r, a[0] + r, a[1] + r], fill=255)
        place(np.asarray(im) > 127, -pad / SS, by / SS, ((2.6 if narrow else 5.4) * u) / SS, hand, ch)
    Image.fromarray((atlas * 255 + .5).astype(np.uint8), "L").save(OUT + "/letters.png"); cap = f.getbbox("H", anchor="ls"); fm = lambda d_: "{" + ", ".join('"%s": %s' % (("\\" + c) if c in '"\\' else c, [round(float(v), 5) for v in m]) for c, m in d_.items()) + "}"
    open(ROOT + "/systems/hardware/hw_font.gd", "w").write('class_name HwFont\nextends RefCounted\n## GENERATED by tools/make_switchgear.py, do not edit. Letters in assets/switchgear/letters.png.\n## letter -> [advance, x0, y0, x1, y1 (from the pen, y up, in em), u0, v0, u1, v1]\n'
        "const CAP := %.5f            ## height of a capital letter, in em\nconst SPACE := %.5f\nconst HAND_CAP := 0.72\nconst EDGE := %.5f           ## em from the edge of a letter to where the picture reaches black or white\nconst PRINT := %s\nconst HAND := %s\n" % (-cap[1] / SS / EM, f.getlength(" ") / SS / EM, SP / EM, fm(out), fm(hand)))
    print("letters", len(out), "+", len(hand), "rows to", y + row, "of", H)


def ImageFontMap(path):
    """The letters a font has (reads the cmap table, format 4)."""
    import struct
    b = open(path, "rb").read(); tabs = {b[12 + i * 16:16 + i * 16]: struct.unpack(">II", b[20 + i * 16:28 + i * 16]) for i in range(struct.unpack(">H", b[4:6])[0])}; o = tabs[b"cmap"][0]; out = []
    for i in range(struct.unpack(">H", b[o + 2:o + 4])[0]):
        pid, eid, off = struct.unpack(">HHI", b[o + 4 + i * 8:o + 12 + i * 8]); q = o + off
        if struct.unpack(">H", b[q:q + 2])[0] != 4: continue
        n2 = struct.unpack(">H", b[q + 6:q + 8])[0]; ends = struct.unpack(">%dH" % (n2 // 2), b[q + 14:q + 14 + n2]); starts = struct.unpack(">%dH" % (n2 // 2), b[q + 16 + n2:q + 16 + 2 * n2])
        for s_, e in zip(starts, ends): out += range(s_, min(e, 0xfffe) + 1)
    return out


def sounds():
    """What each switch sounds like under the hand: struck metal and plastic, no samples. Written to assets/switchgear/sounds/<kind>_on.wav and _off.wav."""
    import make_audio as A
    from make_audio import modes, put, sec, tt, bp, lp, noise, fade, _tap as tap
    dst = OUT + "/sounds"; os.makedirs(dst, exist_ok=True); done = {}
    def make(name, length, hits, extra=None, wet=.12):
        A.rng = np.random.default_rng(sum((i + 1) * ord(c) for i, c in enumerate(name)) * 7919 % 2 ** 31); x = np.zeros(sec(length))
        for at, gain, ms, click in hits: put(x, tap(ms, .16, click), at, gain)
        if extra: extra(x)
        done[name] = fade(A.tower_room(x, wet), .0004, .05)
    def rub(at, dur, lo, hi, g):                                    # one part slides along another
        def f(x):
            n = sec(dur); t = tt(n) / dur; put(x, bp(noise(n), lo, hi) * np.sin(np.pi * t) ** .7 * (1 + .5 * np.sin(2 * np.pi * 34 * tt(n))), at, g)
        return f
    snap = [(410, .015, 1.2), (1130, .010, 1.0), (2550, .006, .8), (4300, .004, .4)]; low = [(k * .84, d * 1.15, g) for k, d, g in snap]
    make("breaker_on", .34, [(.004, .22, [(900, .006, 1), (2300, .004, .5)], .3), (.022, 1.0, snap, .9), (.031, .4, [(1700, .006, 1), (3600, .004, .6)], .5)])
    make("breaker_off", .34, [(.004, 1.0, low, .8), (.017, .35, [(1350, .007, 1), (3000, .004, .5)], .4)])
    slam = [(96, .075, 1.5), (172, .055, 1.1), (330, .035, 1.0), (760, .020, .9), (1650, .011, .7), (3400, .006, .5)]
    def wind(x):
        rub(.0, .27, 300, 2400, .10)(x)
        for i in range(7): put(x, tap([(1500 + 60 * i, .004, 1), (3200, .003, .5)], .03, .4), .03 + .034 * i, .05 + .012 * i)
        put(x, modes(sec(.45), [(2140, .16, .05), (2870, .12, .04), (1310, .20, .04)]), .335)        # the spring sings
    make("breaker_big_on", .95, [(.330, 1.0, slam, 1.2), (.347, .45, [(k * 1.3, d * .7, g) for k, d, g in slam], .9)], wind, .2)
    make("breaker_big_off", .85, [(.232, .95, [(k * .9, d, g) for k, d, g in slam], 1.0), (.255, .35, [(k * 1.2, d * .6, g) for k, d, g in slam], .7)], rub(.0, .22, 260, 1900, .08), .2)
    make("toggle_on", .22, [(.003, .25, [(2600, .003, 1)], .3), (.012, 1.0, [(780, .008, .8), (1980, .005, 1), (3900, .003, .7)], .7)])
    make("toggle_off", .22, [(.003, .2, [(2300, .003, 1)], .3), (.011, 1.0, [(690, .009, .9), (1720, .005, 1), (3500, .003, .6)], .6)])
    make("toggle_guard_on", .24, [(.003, .25, [(2300, .003, 1)], .3), (.012, 1.0, [(560, .010, 1), (1640, .006, 1), (3500, .004, .6)], .7)])
    make("toggle_guard_off", .24, [(.003, .2, [(2100, .003, 1)], .3), (.011, 1.0, [(500, .011, 1), (1450, .006, 1), (3200, .004, .5)], .6)])
    def spring(x): put(x, modes(sec(.3), [(1870, .07, .06), (2630, .05, .05), (3480, .04, .03)]), .01)
    make("cover_on", .42, [(.002, .35, [(1300, .006, 1), (2700, .004, .5)], .4), (.180, 1.0, [(640, .013, 1), (1480, .008, .8), (2900, .004, .4)], .5)], spring)
    make("cover_off", .42, [(.150, 1.0, [(520, .014, 1.1), (1250, .009, .9), (2600, .005, .5)], .6), (.172, .3, [(700, .010, 1), (1700, .006, .5)], .3)], spring)
    make("button_on", .20, [(.003, 1.0, [(370, .010, .7), (930, .006, 1), (2350, .004, .6)], .35)])
    make("button_off", .20, [(.003, 1.0, [(480, .008, .5), (1240, .005, 1), (2900, .003, .6)], .3)])
    make("button_latch_on", .22, [(.003, .7, [(370, .010, .7), (930, .006, 1), (2350, .004, .5)], .35), (.034, 1.0, [(610, .009, .7), (1560, .005, 1), (3300, .003, .6)], .45)])
    make("button_latch_off", .22, [(.003, .6, [(420, .010, .7), (1060, .006, 1)], .3), (.028, 1.0, [(740, .008, .6), (1850, .005, 1), (3600, .003, .6)], .4)])
    make("mushroom_on", .40, [(.004, 1.0, [(185, .028, 1.2), (430, .018, 1.2), (1040, .011, 1), (2400, .006, .6)], .8), (.026, .5, [(820, .009, 1), (1900, .006, .7)], .5)])
    make("mushroom_off", .50, [(.205, 1.0, [(260, .020, .9), (640, .013, 1), (1700, .008, .8), (3100, .005, .4)], .6)], rub(.0, .21, 500, 3200, .10))
    make("rotary_on", .26, [(.002, .3, [(1500, .005, 1), (2900, .003, .5)], .4), (.036, 1.0, [(460, .013, 1), (1220, .009, 1), (2700, .005, .6)], .6)])
    make("rotary_off", .26, [(.002, .3, [(1400, .005, 1), (2700, .003, .5)], .4), (.034, 1.0, [(420, .014, 1), (1110, .009, 1), (2450, .005, .6)], .6)])
    pins = [(.004 + .017 * i, .12 + .02 * (i % 3), [(3100 + 420 * ((i * 5) % 7), .003, 1), (1700 + 110 * i, .004, .5)], .5) for i in range(6)]
    make("key_on", .42, pins + [(.128, 1.0, [(390, .016, 1.1), (1080, .010, 1), (2430, .007, .7), (3900, .011, .22)], .8)])
    make("key_off", .42, pins[::-1] + [(.120, 1.0, [(350, .017, 1.1), (970, .010, 1), (2200, .007, .6), (3700, .010, .18)], .7)])
    make("knob_on", .10, [(.002, 1.0, [(1650, .003, 1), (2900, .002, .5), (420, .005, .4)], .25)], None, .06)
    make("knob_off", .10, [(.002, 1.0, [(1480, .003, 1), (2650, .002, .5), (390, .005, .4)], .25)], None, .06)
    make("rocker_on", .22, [(.003, .3, [(1700, .004, 1)], .3), (.014, 1.0, [(430, .011, 1), (1180, .007, 1), (2750, .004, .7)], .6)])
    make("rocker_off", .22, [(.003, .3, [(1550, .004, 1)], .3), (.013, 1.0, [(390, .012, 1), (1040, .007, 1), (2450, .004, .6)], .55)])
    def shards(x):
        r = A.rng
        for i in range(46):
            at = .012 + r.exponential(.10); m = sec(.16); f = r.uniform(3200, 9800); put(x, modes(m, [(f, r.uniform(.006, .030), 1), (f * r.uniform(1.3, 1.7), r.uniform(.004, .014), .5)]), min(at, .75), r.uniform(.05, .32) * np.exp(-at * 2.6))
        n = sec(.06); put(x, bp(noise(n), 3000, 12000) * np.exp(-tt(n) / .011), .008, .7)
    make("call_point_on", 1.05, [(.004, 1.0, [(520, .012, 1), (1500, .008, 1), (4100, .012, .9), (6900, .008, .6)], 1.3), (.060, .5, [(300, .018, 1), (900, .010, .8)], .4)], shards, .16)
    make("call_point_off", .45, [(.200, 1.0, [(560, .012, 1), (1420, .008, .9), (3000, .005, .5)], .5)], rub(.0, .20, 1800, 6500, .09))
    make("lever_on", .50, [(.232, 1.0, [(210, .024, 1.1), (480, .016, 1.1), (1240, .010, .9), (2600, .006, .5)], .7)], rub(.0, .24, 350, 2600, .13))
    make("lever_off", .50, [(.232, 1.0, [(190, .026, 1.1), (430, .017, 1.1), (1100, .010, .9), (2350, .006, .5)], .7)], rub(.0, .24, 320, 2300, .13))
    for n, x in done.items():
        x = np.asarray(x, float); x = x - x.mean(); x = x / np.max(np.abs(x)) * 10 ** (-3 / 20); A.wavfile.write(dst + "/" + n + ".wav", A.SR, np.round(x * 32767).astype(np.int16))
    print("sounds", len(done), sum(os.path.getsize(dst + "/" + n + ".wav") for n in done) // 1024, "KB")


if __name__ == "__main__":
    a = sys.argv[1:] or ["textures", "models", "sounds"]
    if "sounds" in a: sounds()
    if "textures" in a: textures()
    if "models" in a: models()
    if "models" in a or "strip" in a: models("strip")
