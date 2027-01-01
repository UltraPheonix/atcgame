#!/usr/bin/env python3
"""Models of systems/effects: the battery light (emergency_light.glb, versions for wall and ceiling) and the window wiper (wiper.glb).

    python3 systems/effects/make_effects_models.py

Built with the kit of the tower (tools/make_tower_lib.py), so sizes, bevels and material names match: every mesh is called <part>__<material> with
names from tower/tower_materials.gd ("sys_lens" is ours). Vertex colour carries only occlusion, as for everything movable in the tower.
"""
import os, sys, math
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "..", "..", "tools"))
import bpy, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from make_tower_lib import Scene, T, RX, RY, RZ, build_objects, tri_count, TESS
TESS[0] = 0

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def shade(obs, ground=None, rays=64, reach=.12):
    """Occlusion in the vertex colours, group by group; ground = a plane (point, normal) the thing is fixed to."""
    rng = np.random.default_rng(5); d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1)[:, None]
    groups = {}
    for n, o in obs.items(): groups.setdefault(n.split("__")[0], []).append(o)
    for g in groups.values():
        V, F = [], []
        for o in g: b = len(V); V += [v.co[:] for v in o.data.vertices]; F += [[b + i for i in p.vertices] for p in o.data.polygons]
        tree = BVHTree.FromPolygons(V, F)
        for o in g:
            me = o.data; at = me.color_attributes.new("ao", "FLOAT_COLOR", "CORNER"); memo = {}
            for i, l in enumerate(me.loops):
                n = Vector(l.normal); key = (l.vertex_index, round(n.x, 1), round(n.y, 1), round(n.z, 1))
                if key not in memo:
                    p = me.vertices[l.vertex_index].co + n * .0008; hit = 0.0; tot = 0.0
                    for r in d:
                        r = Vector(r); c = r.dot(n)
                        if c < 0: r = -r; c = -c
                        tot += c; h = tree.ray_cast(p, r, reach)
                        if h[0] is not None: hit += c * (1 - h[3] / reach) ** .5
                        elif ground is not None:
                            k = r.dot(ground[1])
                            if k < -1e-4:
                                t = (ground[0] - p).dot(ground[1]) / k
                                if 0 < t < reach: hit += c * (1 - t / reach)
                    memo[key] = max(.12, 1 - hit / tot)
                a = memo[key]; at.data[i].color = (a, a, a, 1)
            me.color_attributes.active_color_index = 0; me.color_attributes.render_color_index = 0

def export(obs, name):
    for m in bpy.data.materials: m.use_nodes = True
    for ob in list(bpy.data.objects):
        if ob.type != "MESH": bpy.data.objects.remove(ob)
    path = os.path.join(HERE, name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_skins=False, export_morph=False, export_lights=False, export_cameras=False, export_image_format="NONE")
    print(name, tri_count(obs), "triangles", os.path.getsize(path) // 1024, "KB")

def screw(sc, m, r=.0042):
    sc.lathe([(0, 0), (r, 0), (r, .0008), (r * .82, .0021), (r * .4, .0026), (0, .0026)], "steel", m, 10)
    sc.box((r * 1.35, .0006, .0011), "plastic_black", m @ T(0, .0026, 0) @ RY(33), 0); sc.box((.0011, .0006, r * 1.35), "plastic_black", m @ T(0, .0026, 0) @ RY(33), 0)

def head(sc, m):
    """One lamp: ribbed aluminium body, white ring, faceted lens. Shines along local -Z; the pivot is at the origin."""
    with sc.at(m):
        sc.lathe([(0, .040), (.020, .040), (.026, .037), (.030, .030), (.032, .018), (.0325, -.010)][::-1], "plastic_white", RX(90), 24)      # y of the lathe runs to +Z after the turn
        for i in range(4): sc.lathe([(.0322, 0), (.0352, .0010), (.0322, .0034)], "plastic_white", T(0, 0, .001 + i * .0066) @ RX(90), 24)
        sc.lathe([(.0325, 0), (.0385, .001), (.0405, .004), (.0405, .011), (.0390, .0135), (.0360, .0140), (.0345, .0125), (.0340, .008)], "plastic_white", T(0, 0, -.010) @ RX(-90), 28)
        sc.lathe([(0, .0105), (.012, .0100), (.024, .0086), (.0342, .0062)][::-1], "sys_lens", T(0, 0, -.010) @ RX(-90), 24)
        for k in range(3):      # the three diodes behind it, as a slightly raised pattern
            a = math.radians(90 + 120 * k); sc.lathe([(0, .0028), (.005, .0022), (.0078, 0)][::-1], "sys_lens", T(.0135 * math.cos(a), .0135 * math.sin(a), -.0196) @ RX(-90), 10)

def knuckle(sc, m):
    """Swivel between box and lamp."""
    with sc.at(m):
        sc.lathe([(0, 0), (.0125, 0), (.0125, .004), (.0100, .006), (.0100, .012), (0, .012)], "plastic_white", None, 16)
        sc.box((.006, .026, .018), "plastic_white", T(-.0085, .021, 0), .0015); sc.box((.006, .026, .018), "plastic_white", T(.0085, .021, 0), .0015)
        sc.cyl(.0045, .026, "steel", T(0, .027, 0) @ RZ(90), 14, .0006)

def box_face(sc, w, h, m):
    """Front of the box: charging lamp, test button, rating plate, four screws. x right, y up, +z out of it."""
    with sc.at(m):
        sc.rbox((w - .030, h - .034, .0016), .006, "plastic_white", T(0, 0, .0002), .0006)
        for x in (-1, 1):
            for y in (-1, 1): screw(sc, T(x * (w / 2 - .0095), y * (h / 2 - .0095), 0) @ RX(90))
        sc.lathe([(.0058, 0), (.0058, .0016), (.0044, .0022), (.0040, .0014)], "chrome", T(.088, -.018, .0008) @ RX(90), 14); sc.lathe([(0, .0040), (.0022, .0034), (.0038, .0016)][::-1], "led_green", T(.088, -.018, .0008) @ RX(90), 10)
        sc.lathe([(.0078, 0), (.0078, .0018), (.0064, .0024), (.0060, .0016)], "plastic_black", T(.112, -.018, .0008) @ RX(90), 16); sc.lathe([(0, .0036), (.0050, .0034), (.0058, .0024), (.0058, .0010)][::-1], "marker_blue", T(.112, -.018, .0008) @ RX(90), 12)
        sc.box((.052, .024, .0006), "metal_light", T(-.098, -.012, .0012), .0002)
        for i in range(4): sc.box((.030 + .010 * ((i * 7) % 3) / 2, .0011, .0003), "plastic_black", T(-.100, -.004 - i * .0045, .0016), 0)

def emergency():
    clear(); sc = Scene(); W, H, D = .300, .115, .062
    sc.group = "wall"          # fixed to a wall at z = 0, looks along -Z
    sc.rbox((W + .006, H + .006, .006), .010, "plastic_white", T(0, 0, -.003), .0015)
    sc.rbox((W, H, D), .012, "plastic_white", T(0, 0, -.006 - D / 2) , .0055, 2, 4)
    box_face(sc, W, H, T(0, 0, -.006 - D) @ RY(180))
    for s in (-1, 1): knuckle(sc, T(.085 * s, H / 2 - .001, -.040)); head(sc, T(.085 * s, H / 2 + .029, -.052) @ RY(-s * 24) @ RX(-26))
    sc.tube([(-W / 2 + .03, H / 2, -.012), (-W / 2 + .03, H / 2 + .05, -.010), (-W / 2 + .03, H / 2 + .06, -.006), (-W / 2 + .03, H / 2 + .062, 0)], .0042, "plastic_white", None, 12)
    sc.lathe([(0, 0), (.0085, 0), (.0085, .007), (.0065, .010), (0, .010)], "plastic_grey", T(-W / 2 + .03, H / 2 - .001, -.012), 6 * 3)
    sc.group = "ceiling"       # under a ceiling at y = 0
    sc.rbox((W + .006, H + .006, .006), .010, "plastic_white", T(0, -.003, 0) @ RX(90), .0015); sc.rbox((W, H, .046), .012, "plastic_white", T(0, -.006 - .023, 0) @ RX(90), .0055, 2, 4)
    box_face(sc, W - .02, H, T(0, -.052, 0) @ RX(90))
    for s in (-1, 1): knuckle(sc, T(.150 * s, -.030, 0) @ RZ(-90 * s)); head(sc, T(.182 * s, -.038, 0) @ RY(-s * 90) @ RX(-46))
    obs = build_objects(sc)
    for o in obs.values(): o.data.validate()
    # each version is lit against the surface it hangs on (Blender: x, -z, y)
    wall = {n: o for n, o in obs.items() if n.startswith("wall")}; ceil = {n: o for n, o in obs.items() if n.startswith("ceiling")}
    shade(wall, (Vector((0, 0, 0)), Vector((0, 1, 0)))); shade(ceil, (Vector((0, 0, 0)), Vector((0, 0, -1)))); export(obs, "emergency_light.glb")

def wiper():
    """Pantograph wiper of a ship's bridge: the arm sweeps, a second rod steadies it. Glass is the plane z = 0, outside is -z, the spindle is the origin."""
    clear(); sc = Scene(); R0, R1 = .75, 2.25; Z = -.034
    sc.group = "base"
    sc.lathe([(0, 0), (.046, 0), (.046, .010), (.040, .015), (.030, .018), (.026, .030), (.024, .032), (0, .032)], "metal_dark", RX(-90), 32)
    for k in range(4): a = math.radians(45 + 90 * k); sc.cyl(.0058, .005, "steel_ext", T(.037 * math.cos(a), .037 * math.sin(a), -.0165) @ RX(90), 6, .0006)
    sc.lathe([(0, 0), (.020, 0), (.020, .012), (.012, .017), (0, .018)], "metal_dark", T(.075, -.035, 0) @ RX(-90), 24)
    sc.group = "arm"
    sc.prism([(-.022, -.030), (.022, -.030), (.026, -.010), (.026, .030), (.013, .120), (-.013, .120), (-.026, .030), (-.026, -.010)], .020, "metal_dark", T(0, 0, Z - .012), .004)      # head
    sc.cyl(.0125, .012, "steel_ext", T(0, 0, Z - .027) @ RX(90), 6, .0012); sc.cyl(.0060, .008, "steel_ext", T(0, 0, Z - .036) @ RX(90), 14, .0008)
    mid = (R0 + R1) / 2
    def bar(y0, y1, w0, w1, z0, z1, t=.0065, x0=0, x1=0):      # flat steel strip that thins out
        n = 7; L = []
        for i in range(n):
            u = i / (n - 1); L.append((x0 + (x1 - x0) * u, y0 + (y1 - y0) * u, z0 + (z1 - z0) * (u ** 1.6), w0 + (w1 - w0) * u))
        for a, b in zip(L, L[1:]):
            q = [(a[0] - a[3] / 2, a[1], a[2]), (a[0] + a[3] / 2, a[1], a[2]), (b[0] + b[3] / 2, b[1], b[2]), (b[0] - b[3] / 2, b[1], b[2])]; k = [(x, y, z - t) for x, y, z in q]
            sc.quads([q, k[::-1], [q[0], q[3], k[3], k[0]], [q[1], k[1], k[2], q[2]]] + ([[q[0], k[0], k[1], q[1]]] if a is L[0] else []) + ([[q[3], q[2], k[2], k[3]]] if b is L[-1] else []), "metal_dark")
    bar(.10, mid, .024, .015, Z - .008, -.030)
    sc.rod((.010, -.004, Z - .012), (.026, mid - .02, -.040), .0042, "steel_ext", 10)      # steadying rod
    sc.tube([(0, .13, Z - .020)] + [(.0042 * math.cos(a / 5 * 2 * math.pi), .14 + a * .0011, Z - .024 + .0042 * math.sin(a / 5 * 2 * math.pi)) for a in range(0, 86, 1)] + [(0, .25, Z - .020)], .0011, "steel_ext", None, 5)      # spring that presses it to the glass
    sc.box((.034, .062, .016), "metal_dark", T(.004, mid, -.034), .004); sc.cyl(.0052, .046, "steel_ext", T(.004, mid, -.034) @ RZ(90), 12, .0008)
    # the blade: whippletree, spine and rubber
    for s in (-1, 1):
        sc.rod((0, mid, -.030), (0, mid + s * .40, -.021), .0048, "metal_dark", 10); sc.box((.014, .030, .012), "metal_dark", T(0, mid + s * .40, -.020), .002)
        for q in (-1, 1): sc.rod((0, mid + s * .40, -.020), (0, mid + s * .40 + q * .20, -.0165), .0036, "metal_dark", 8); sc.box((.013, .018, .010), "metal_dark", T(0, mid + s * .40 + q * .20, -.0150), .0018)
    sc.box((.012, R1 - R0, .0050), "metal_dark", T(0, mid, -.0118), .0015)
    sc.prism([(-.0045, -.0095), (.0045, -.0095), (.0050, -.0070), (.0020, -.0050), (.0009, 0), (-.0009, 0), (-.0020, -.0050), (-.0050, -.0070)], R1 - R0 + .012, "rubber", T(0, mid, 0) @ RX(90), 0)      # profile: across, depth
    obs = build_objects(sc)
    for o in obs.values(): o.data.validate()
    shade(obs, None, 48, .06); export(obs, "wiper.glb")

if __name__ == "__main__":
    which = sys.argv[1:]
    if not which or "emergency" in which: emergency()
    if not which or "wiper" in which: wiper()
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools")); import make_lean; make_lean.main(["effects"], False)      # plain meshes for their shadows
