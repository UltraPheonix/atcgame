"""The small tower and its island: assets/small/tower.glb (outside), room.glb (inside, with the one desk), field.glb (island, runway, hall) and the light of the room (room_sky.png: how much of the sky every spot sees).
python3 tools/make_small.py [tower] [room] [field] [--sky]      --sky works the light out anew (4 minutes), else the old picture stays and only fits if the room has not changed.
Metres; here y is north and z is up, in the game -z is north and y is up. The places of runway, stands and desk are those of small/field.gd and small/place.gd."""
import bpy, bmesh, math, random, sys, os
from mathutils import Vector, Euler, noise
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = os.path.join(ROOT, 'assets/small/'); WHAT = [a for a in sys.argv[1:] if not a.startswith('-')] or ['tower', 'room', 'field', 'extra']; random.seed(3)
D = bpy.data
def fresh():
    global C; bpy.ops.wm.read_factory_settings(use_empty=True); C = bpy.context.scene.collection; M.clear()
M = {}
def mat(n):
    if n not in M: M[n] = D.materials.new(n)
    return M[n]
GROUP = ['static']                       # objects made now belong to this node of the file
def own(o): o['group'] = GROUP[0]; return o
def mesh(v, f, m, uv=None, smooth=False, par=None):
    k = D.meshes.new('m'); k.from_pydata(v, [], f); k.update(); o = D.objects.new('m', k); C.objects.link(o); k.materials.append(mat(m))
    if uv:
        l = k.uv_layers.new(name='UVMap'); [setattr(l.data[i], 'uv', uv[i]) for i in range(len(uv))]; o['keep_uv'] = 1
    if smooth: [setattr(p, 'use_smooth', True) for p in k.polygons]
    if par: o.parent = par
    return own(o)
def box(c, s, m, bev=0., rot=(0, 0, 0), par=None):
    x, y, z = [q / 2 for q in s]; v = [(a * x, b * y, d * z) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
    o = mesh(v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], m, par=par); o.location = c; o.rotation_euler = rot
    if bev: b = o.modifiers.new('b', 'BEVEL'); b.width = bev; b.segments = 2; b.harden_normals = True; [setattr(p, 'use_smooth', True) for p in o.data.polygons]
    return o
def cyl(a, b, r, m, n=20, r2=None, par=None, caps=True):
    a, b = Vector(a), Vector(b); d = b - a; q = d.to_track_quat('Z', 'Y'); r2 = r if r2 is None else r2; v = []; f = []
    for i in range(n): t = i * math.tau / n; v += [a + q @ Vector((math.cos(t) * r, math.sin(t) * r, 0)), b + q @ Vector((math.cos(t) * r2, math.sin(t) * r2, 0))]
    f = [(2 * i, 2 * ((i + 1) % n), 2 * ((i + 1) % n) + 1, 2 * i + 1) for i in range(n)]; o = mesh(v, f, m, smooth=True, par=par)
    if caps: mesh(v, [tuple(2 * i for i in reversed(range(n))), tuple(2 * i + 1 for i in range(n))], m, par=par)
    return o
UVQ = ((0, 0), (1, 0), (1, 1), (0, 1))
def disc(c, r, m, par=None, n=40): return mesh([(c[0] + math.cos(i * math.tau / n) * r, c[1], c[2] + math.sin(i * math.tau / n) * r) for i in range(n)], [tuple(range(n))], m, [(.5 + .5 * math.cos(i * math.tau / n), .5 + .5 * math.sin(i * math.tau / n)) for i in range(n)], par=par)
def quad(p, m, uv=UVQ, par=None): return mesh(p, [(0, 1, 2, 3)], m, uv, par=par)
def flat(x0, y0, x1, y1, z, m): return mesh([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [(0, 1, 2, 3)], m)
def empty(loc, rz=0, par=None):
    o = D.objects.new('e', None); C.objects.link(o); o.location = loc; o.rotation_euler = (0, 0, rz)
    if par: o.parent = par
    return o
def ring(k, b): R = Euler((0, 0, k * math.pi / 2)).to_matrix(); return lambda x, y, z: tuple(R @ Vector((x, y, z)))

def finish():
    """One mesh for every node; pictures on surfaces are laid on in metres, seen from the side a surface looks to."""
    bpy.context.view_layer.update(); dg = bpy.context.evaluated_depsgraph_get(); groups = {}
    for o in [o for o in D.objects if o.type == 'MESH']:
        me = D.meshes.new_from_object(o.evaluated_get(dg)); w = o.matrix_world.copy(); me.transform(w)
        if w.determinant() < 0: me.flip_normals()
        if not o.get('keep_uv'):
            l = me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap')
            for p in me.polygons:
                n = p.normal; k = max(range(3), key=lambda i: abs(n[i]))
                for li in p.loop_indices: v = me.vertices[me.loops[li].vertex_index].co; l.data[li].uv = (v.y, v.z) if k == 0 else (v.x, v.z) if k == 1 else (v.x, v.y)
        g = D.objects.new('q', me); C.objects.link(g); groups.setdefault(o['group'], []).append(g)
    for o in [o for o in D.objects if o.name != 'q' and not o.name.startswith('q.')]: D.objects.remove(o, do_unlink=True)
    out = {}
    for n, l in groups.items():
        bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in l]; bpy.context.view_layer.objects.active = l[0]; bpy.ops.object.join(); o = bpy.context.object; o.name = n; o.data.name = n; out[n] = o; k = bmesh.new(); k.from_mesh(o.data); bmesh.ops.triangulate(k, faces=k.faces); k.to_mesh(o.data); k.free()
        if n in PIVOT: c = Vector(PIVOT[n]); o.data.transform(__import__('mathutils').Matrix.Translation(-c)); o.location = c
    return out
PIVOT = {}
def save(name):
    bpy.ops.export_scene.gltf(filepath=OUT + name, export_format='GLB', export_apply=True, export_yup=True, export_texcoords=True, export_normals=True, export_tangents=True, export_materials='EXPORT', export_image_format='NONE', export_animations=False)
    print('wrote', name, os.path.getsize(OUT + name) // 1024, 'KB', {o.name: len(o.data.polygons) for o in D.objects if o.type == 'MESH'}, flush=True)

F = 12.0                                 # the floor of the room above the ground
B, TP, Z0, Z1 = 3.2, 3.75, F + .95, F + 2.75        # half width at the sill and at the ceiling: the windows lean outwards
DOOR = .46                               # half of the door to the gallery, in the south wall
def shell(inside):
    """The walls with their windows. Seen from inside they are boarded, from outside there is a blue band."""
    for k in range(4):
        P = ring(k, B); parts = [(-B, B)] if k != 2 else [(-B, -DOOR), (DOOR, B)]
        for a, b in parts:
            if inside:
                mesh([P(a, B, F), P(b, B, F), P(b, B, Z0), P(a, B, Z0)], [(0, 1, 2, 3)], 'boards'); n = max(1, round((b - a) / .8))
                for i in range(1, n): u = a + (b - a) * i / n; o = mesh([P(u - .004, B - .002, F + .09), P(u + .004, B - .002, F + .09), P(u + .004, B - .002, Z0 - .05), P(u - .004, B - .002, Z0 - .05)], [(0, 1, 2, 3)], 'gap')
                mesh([P(a, B - .018, F), P(b, B - .018, F), P(b, B - .018, F + .085), P(a, B - .018, F + .085), P(b, B, F + .085), P(a, B, F + .085)], [(0, 1, 2, 3), (3, 2, 4, 5)], 'skirt')
                mesh([P(a, B - .17, Z0), P(b, B - .17, Z0), P(b, B + .02, Z0), P(a, B + .02, Z0), P(a, B - .17, Z0 - .035), P(b, B - .17, Z0 - .035), P(a, B, Z0 - .035), P(b, B, Z0 - .035)], [(0, 1, 2, 3), (4, 5, 1, 0), (6, 7, 5, 4)], 'sill')
            else:
                mesh([P(a - (.06 if a == -B else 0), B + .06, F - .1), P(b + (.06 if b == B else 0), B + .06, F - .1), P(b + (.06 if b == B else 0), B + .06, Z0), P(a - (.06 if a == -B else 0), B + .06, Z0)], [(3, 2, 1, 0)], 'band')
                mesh([P(a, B - .02, Z0), P(b, B - .02, Z0), P(b, B + .11, Z0 - .01), P(a, B + .11, Z0 - .01), P(b, B + .11, Z0 - .05), P(a, B + .11, Z0 - .05)], [(0, 1, 2, 3), (3, 2, 4, 5)], 'frame')
        at = lambda u, z: P(u * (B + (TP - B) * (z - Z0) / (Z1 - Z0)), B + (TP - B) * (z - Z0) / (Z1 - Z0), z); third = [-1, -1 / 3, 1 / 3, 1]
        for i in range(3):
            if not inside:
                if k == 2 and i == 1: continue
                g = GROUP[0]; GROUP[0] = 'glass'; mesh([at(third[i], Z0), at(third[i + 1], Z0), at(third[i + 1], Z1), at(third[i], Z1)], [(0, 1, 2, 3)], 'glass', UVQ); GROUP[0] = g
        for i in range(4):
            if inside: cyl(at(third[i], Z0), at(third[i], Z1), .055 if i in (0, 3) else .032, 'frame', 14, caps=False)
        if inside:
            a, b = at(-1, Z1 - .05), at(1, Z1 - .05); cyl(a, b, .03, 'frame', 8, caps=False)
            for i, u in enumerate((-2 / 3, 0, 2 / 3)):                # blinds, rolled up as far as somebody last left them
                if k == 2 and i == 1: continue
                dz = (.20, .33, .24, .42, .18, .30, .26, .22, .36, .2, .28, .24)[k * 3 + i]; y = TP - .15; cyl(P((u - .30) * TP, y, Z1 - .075), P((u + .30) * TP, y, Z1 - .075), .038, 'steel', 14)
                mesh([P((u - .29) * TP, y - .05 - dz * .3, Z1 - .075 - dz), P((u + .29) * TP, y - .05 - dz * .3, Z1 - .075 - dz), P((u + .29) * TP, y - .035, Z1 - .075), P((u - .29) * TP, y - .035, Z1 - .075)], [(0, 1, 2, 3), (3, 2, 1, 0)], 'blind')
                cyl(P((u - .292) * TP, y - .05 - dz * .3, Z1 - .075 - dz), P((u + .292) * TP, y - .05 - dz * .3, Z1 - .075 - dz), .012, 'steel', 8); cyl(P((u + .2) * TP, y - .06 - dz * .3, Z1 - .08 - dz), P((u + .2) * TP, y - .07 - dz * .3, Z1 - .2 - dz), .002, 'blind', 5); cyl(P((u + .2) * TP, y - .07 - dz * .3, Z1 - .2 - dz), P((u + .2) * TP, y - .07 - dz * .3, Z1 - .235 - dz), .008, 'beige', 8)
    # the door to the gallery stands a hand wide open
    P = ring(2, B)
    if inside:
        for s in (-1, 1): box(P(s * (DOOR + .025), B, F + 1.37), (.05, .12, 2.74), 'frame', .006)
        g = GROUP[0]; GROUP[0] = 'door'; PIVOT['door'] = P(DOOR, B - .01, F); e = empty(P(0, B - .02, F)); W = DOOR * 2 - .01
        for x in (-W / 2 + .05, W / 2 - .05): box((x, 0, 1.03), (.1, .045, 2.04), 'frame', .005, par=e)
        for z, h in ((.06, .12), (.95, .12), (2.0, .1)): box((0, 0, z), (W - .2, .045, h), 'frame', .005, par=e)
        box((0, 0, .5), (W - .2, .02, .8), 'boards', 0, par=e); GROUP[0] = 'door_glass'; PIVOT['door_glass'] = PIVOT['door']; quad([(-W / 2 + .1, 0, 1.0), (W / 2 - .1, 0, 1.0), (W / 2 - .1, 0, 1.96), (-W / 2 + .1, 0, 1.96)], 'glass', par=e); GROUP[0] = 'door'
        box((W / 2 - .06, .045, 1.02), (.025, .05, .025), 'steel', .004, par=e); box((W / 2 - .11, .07, 1.02), (.12, .018, .02), 'steel', .006, par=e); GROUP[0] = g
        box(P(0, B, F + 2.42), (DOOR * 2, .05, .64), 'frame', .004)

def tower():
    fresh(); GROUP[0] = 'outside'
    box((0, 0, 5.85), (5.2, 5.2, 11.7), 'render', .03); box((0, 0, .25), (5.5, 5.5, .5), 'concrete', .02)
    for z in (1.9, 4.6, 7.3, 10.0):
        for (x, y, w, h) in ((-1.2, -2.61, .9, .06), (1.2, -2.61, .9, .06), (-2.61, 0, .06, .9), (.9, 2.61, .9, .06)):
            if z < 2 and y < 0 and x < 0: continue
            box((x, y, z), (w, h, 1.15), 'frame', .01); box((x * 1.006, y * 1.006, z), (w * .86, h, 1.03), 'pane'); box((x * 1.01, y * 1.01, z - .62), (w + .16 if w > .1 else .16, h + .1 if h > .1 else .16, .07), 'concrete', .01)
    box((-1.2, -2.62, 1.1), (1.0, .08, 2.1), 'band', .01); box((-1.2, -3.2, 2.35), (1.6, 1.2, .1), 'concrete', .01)
    box((0, 0, 11.80), (8.8, 8.8, .2), 'concrete', .02); box((0, 0, F - .07), (6.44, 6.44, .1), 'concrete')
    for s in (-1, 1):
        for w in (0, 1):
            for i in range(12): q = -4.3 + i * 8.6 / 11; a = (q, s * 4.3) if w else (s * 4.3, q); cyl((*a, 11.9), (*a, 12.95), .022, 'steel', 8)
            for z in (12.25, 12.6, 12.95): cyl((-4.3, s * 4.3, z) if w else (s * 4.3, -4.3, z), (4.3, s * 4.3, z) if w else (s * 4.3, 4.3, z), .024, 'steel', 8)
    shell(False); z1 = Z1
    box((0, 0, z1 + .22), (8.5, 8.5, .32), 'render', .03); box((0, 0, z1 + .42), (8.2, 8.2, .1), 'roof'); box((0, 0, z1 + .22), (8.53, 8.53, .11), 'band'); mesh([(-4.2, -4.2, z1 + .055), (-4.2, 4.2, z1 + .055), (4.2, 4.2, z1 + .055), (4.2, -4.2, z1 + .055)], [(0, 1, 2, 3)], 'render')
    cyl((0, 0, z1 + .4), (0, 0, z1 + 1.3), .5, 'render', 8); cyl((0, 0, z1 + 1.3), (0, 0, z1 + 1.34), .3, 'steel', 20); cyl((2.8, 2.8, z1 + .4), (2.8, 2.8, z1 + 5.2), .03, 'steel', 8); cyl((-2.9, 2.6, z1 + .4), (-2.9, 2.6, z1 + 3.4), .03, 'steel', 8)
    for i in range(4): cyl((-3.3, 2.6, z1 + 2 + i * .4), (-2.5, 2.6, z1 + 2 + i * .4), .018, 'steel', 6)
    cyl((3, -2.8, z1 + .4), (3, -2.8, z1 + 2.2), .03, 'steel', 8); cyl((2.6, -2.8, z1 + 2.2), (3.4, -2.8, z1 + 2.2), .02, 'steel', 6)
    GROUP[0] = 'beacon'; cyl((0, 0, z1 + 1.34), (0, 0, z1 + 1.75), .2, 'beacon', 16); GROUP[0] = 'outside'
    def flight(x, y0, y1, za, zb, w=.95):
        n = 14
        for i in range(n): t = (i + .5) / n; box((x, y0 + (y1 - y0) * t, za + (zb - za) * (i + 1) / n), (w, .28, .04), 'steel')
        for s in (-1, 1):
            cyl((x + s * w / 2, y0, za + .02), (x + s * w / 2, y1, zb + .02), .05, 'dark', 8); cyl((x + s * w / 2, y0, za + 1), (x + s * w / 2, y1, zb + 1), .022, 'steel', 8)
            for i in range(5): t = i / 4; cyl((x + s * w / 2, y0 + (y1 - y0) * t, za + (zb - za) * t), (x + s * w / 2, y0 + (y1 - y0) * t, za + (zb - za) * t + 1), .016, 'steel', 6)
    z = 0
    for i in range(4):
        a, c = (-1.9, 1.5) if i % 2 == 0 else (1.5, -1.9); X = -3.2 if i % 2 == 0 else -4.25; flight(X, a, c, z, z + 2.95); z += 2.95; yy = c + (.55 if c > 0 else -.55); box((-3.72, yy, z), (2.1, 1.1, .06), 'steel')
        for q in (-2.75, -4.7): cyl((q, yy + (.5 if c > 0 else -.5), 0), (q, yy + (.5 if c > 0 else -.5), min(z + 1, 11.8)), .04, 'dark', 8)
    finish(); save('tower.glb')

TOP = F + .74; Y = 2.72                  # the top of the desk, and how far north it stands
def keyboard(e, x, y, m, k, w, z=.012):
    box((x, y, z), (w, .155, .024), m, .006, par=e)
    for r in range(5):
        for c in range(15):
            if r == 0 and 3 < c < 10: continue
            box((x - w / 2 + .026 + c * (w - .052) / 14, y - .056 + r * .028, z + .016), ((w - .06) / 15.6, .022, .012), k, .002, par=e)
    box((x - .01, y - .056, z + .016), (w * .38, .022, .012), k, .002, par=e)
def cloth(w, L, top, drop, m, r=.05, foot=.0, seed=0, at=0.0, n=(64, 72), head=0.0):
    """A cover that lies on a bed and hangs over both long sides. Middle of the bed at the origin, head towards +y. w, L: what lies on top; head: how far its upper edge is from the head."""
    rnd = random.Random(5); ph = [rnd.uniform(0, 6.28) for _ in range(6)]; half = w / 2 - r; arc = r * math.pi / 2; S = half + arc + drop; V = []; Fc = []
    for j in range(n[1] + 1):
        y = -L / 2 + (L - head) * j / n[1]
        for i in range(n[0] + 1):
            s = -S + 2 * S * i / n[0]; a = abs(s); q = 1 if s > 0 else -1
            yy = y + at; lie = .006 * math.sin(yy * 7.1 + s * 3.0 + ph[0]) + .005 * math.sin(s * 11 + yy * 4.3 + ph[1]) + .004 * math.sin((s + yy) * 15 + ph[2])
            if a <= half: x, z, nx, nz = s, top, 0, 1
            elif a <= half + arc: t = (a - half) / r; x, z, nx, nz = q * (half + r * math.sin(t)), top - r + r * math.cos(t), q * math.sin(t), math.cos(t)
            else: d = a - half - arc; k = min(d / .2, 1); x, z, nx, nz = q * (half + r), top - r - d, q, 0; lie = lie * (1 - k) + k * .013 * (1.6 + math.sin(yy * 21 + ph[3] + q) + .6 * math.sin(yy * 37 + ph[4]))
            V.append((x + nx * lie, yy, z + nz * lie))
    for j in range(n[1]):
        for i in range(n[0]): a = j * (n[0] + 1) + i; Fc.append((a, a + 1, a + n[0] + 2, a + n[0] + 1))
    return V, Fc
def pillow(c, s, m, seed=0, rot=(0, 0, 0), par=None, n=26):
    rnd = random.Random(seed); ph = [rnd.uniform(0, 6.28) for _ in range(4)]; V = []; Fc = []
    for side in (1, -1):
        for j in range(n + 1):
            for i in range(n + 1):
                u, v = -1 + 2 * i / n, -1 + 2 * j / n; e = max(0, 1 - abs(u) ** 3.2) ** .5 * max(0, 1 - abs(v) ** 3.2) ** .5; pinch = 1 - .07 * (abs(u) * abs(v)) ** 2 - .035 * (1 - abs(u)) * abs(v) ** 6 - .035 * (1 - abs(v)) * abs(u) ** 6
                z = side * e * (1 + .10 * math.sin(u * 4 + ph[0]) * math.sin(v * 3 + ph[1])) * (1 if side > 0 else .5); V.append((u * s[0] / 2 * pinch, v * s[1] / 2 * pinch, z * s[2] / 2))
    k = (n + 1) ** 2
    for j in range(n):
        for i in range(n): a = j * (n + 1) + i; Fc += [(a, a + 1, a + n + 2, a + n + 1), (k + a, k + a + n + 1, k + a + n + 2, k + a + 1)]
    o = mesh(V, Fc, m, smooth=True, par=par); o.location = c; o.rotation_euler = rot; return o

BED = (-2.68, -1.90); BL, BW = 1.98, .90              # the bed stands in the south-west corner, its head to the north, next to the radiator
def bedroom():
    x, y = BED; e = empty((x, y, F)); hw = BW / 2
    for q, h in ((1, .80), (-1, .52)):
        for s in (-1, 1): box((s * (hw - .025), q * (BL / 2 - .025), h / 2), (.05, .05, h), 'oak', .006, par=e)
        box((0, q * (BL / 2 - .025), h - .09), (BW - .05, .026, .16), 'oak', .006, par=e); box((0, q * (BL / 2 - .025), .30), (BW - .05, .026, .12), 'oak', .006, par=e)
        if q > 0: [box((i * .12, q * (BL / 2 - .025), .52), (.05, .018, .36), 'oak', .004, par=e) for i in range(-3, 4)]
    for s in (-1, 1): box((s * (hw - .02), 0, .29), (.026, BL - .06, .14), 'oak', .006, par=e)
    box((0, 0, .415), (BW - .07, BL - .09, .17), 'sheet', .045, par=e)
    V, Q = cloth(BW - .02, BL - .12, .515, .19, 'sheet', .05, head=.50); mesh(V, Q, 'sheet', smooth=True, par=e)
    V, Q = cloth(BW + .004, BL - .11, .527, .235, 'blanket', .056, head=.78); mesh(V, Q, 'blanket', smooth=True, par=e)
    V, Q = cloth(BW + .030, .24, .541, .17, 'sheet', .062, at=BL / 2 - .74, n=(64, 12)); mesh(V, Q, 'sheet', smooth=True, par=e)                   # the sheet is turned back over the blanket
    V, Q = cloth(BW + .032, .46, .543, .22, 'plaid', .063, at=-BL / 2 + .36, n=(64, 24)); mesh(V, Q, 'plaid', smooth=True, par=e)
    pillow((.01, BL / 2 - .30, .575), (.66, .42, .15), 'sheet', 4, (.10, 0, .03), e); pillow((-.02, BL / 2 - .17, .66), (.62, .40, .14), 'pillow', 9, (.75, 0, -.04), e)
    # the table beside it: lamp, clock, a book with glasses on it, a glass of water
    tx, ty, th = -2.93, -.60, .52; [box((tx + a * .15, ty + b * .15, F + th / 2 - .02), (.03, .03, th - .04), 'oak', .004) for a in (-1, 1) for b in (-1, 1)]; box((tx, ty, F + th - .015), (.37, .37, .03), 'oak', .006); box((tx, ty, F + th - .10), (.32, .32, .11), 'oak', .004); cyl((tx + .165, ty, F + th - .10), (tx + .185, ty, F + th - .10), .011, 'steel', 12); box((tx, ty, F + .16), (.33, .33, .018), 'oak', .004); box((tx, ty, F + .185), (.15, .22, .03), 'book_c', .003, (0, 0, .2)); box((tx + .01, ty, F + .214), (.14, .2, .026), 'book_a', .003, (0, 0, -.1))
    cyl((tx - .08, ty + .09, F + th), (tx - .08, ty + .09, F + th + .016), .058, 'enamel', 28, .05); cyl((tx - .08, ty + .09, F + th), (tx - .08, ty + .09, F + th + .22), .006, 'steel', 10); cyl((tx - .08, ty + .09, F + th + .17), (tx - .08, ty + .09, F + th + .29), .088, 'enamel', 32, .045, caps=False); cyl((tx - .08, ty + .09, F + th + .175), (tx - .08, ty + .09, F + th + .285), .083, 'enamel_in', 32, .041, caps=False); cyl((tx - .08, ty + .09, F + th + .19), (tx - .08, ty + .09, F + th + .24), .022, 'bulb', 14, .018)
    box((tx + .06, ty + .10, F + th + .012), (.13, .19, .024), 'book_b', .003, (0, 0, .25)); cyl((tx - .11, ty - .10, F + th), (tx - .11, ty - .10, F + th + .10), .027, 'tumbler', 20, .03)
    for s in (-1, 1): box((-2.12 + s * .055, -1.62 - .03 * s, F + .018), (.085, .25, .034), 'dark', .014, (0, 0, .08 * s)); box((-2.12 + s * .055, -1.56 - .03 * s, F + .045), (.082, .13, .05), 'fabric', .022, (0, 0, .08 * s))                # slippers
    box((-1.86, -1.75, F + .006), (.62, 1.1, .012), 'rug2', .004)

OFF = (2.84, -1.24)                                   # the office corner: a bureau along the east wall
def office():
    ox, oy = OFF; t = F + .74; box((ox, oy, t - .016), (.60, 1.50, .032), 'oak', .005); box((ox + .02, oy, t - .085), (.52, 1.42, .10), 'oak', .004)
    for a in (-1, 1): [box((ox + b * .25, oy + a * .69, F + .32), (.045, .045, .64), 'oak', .005) for b in (-1, 1)]; box((ox + .02, oy + a * .355, t - .085), (.53, .66, .075), 'oak', .005); cyl((ox - .245, oy + a * .355, t - .085), (ox - .27, oy + a * .355, t - .085), .013, 'steel', 14)
    # steel cabinet and the safe
    cx, cy = 2.88, -2.46; box((cx, cy, F + .45), (.50, .62, .88), 'grey', .008); [box((cx - .255, cy, F + .165 + i * .285), (.016, .58, .265), 'grey', .006) for i in range(3)]; [box((cx - .275, cy, F + .21 + i * .285), (.022, .13, .016), 'steel', .004) for i in range(3)]; [box((cx - .2645, cy, F + .255 + i * .285), (.003, .11, .035), 'paper') for i in range(3)]
    sx, sy = 2.86, -1.00; box((sx, sy, F + .235), (.46, .46, .45), 'safe', .018); box((sx - .235, sy, F + .24), (.022, .39, .38), 'safe', .010); e = (sx - .247, sy - .03, F + .25); cyl(e, (e[0] - .022, e[1], e[2]), .047, 'steel', 32, .042); cyl((e[0] - .022, e[1], e[2]), (e[0] - .034, e[1], e[2]), .018, 'black', 20); [box((e[0] - .018, sy + .115, F + .25), (.014, .018, .12), 'steel', .005, (a, 0, 0)) for a in (0, math.pi / 2)]; [cyl((sx - .225, sy - .205, F + .12 + i * .24), (sx - .225, sy - .205, F + .18 + i * .24), .012, 'steel', 10) for i in range(2)]
    # on the bureau: green lamp, adding machine with its paper, tray with letters, spike with paid bills, a rack with the pay envelopes, stamp
    lx, ly = ox + .17, oy + .28; cyl((lx, ly, t), (lx, ly, t + .018), .075, 'brass', 32, .068); cyl((lx, ly, t), (lx, ly, t + .30), .007, 'brass', 12); e = empty((lx - .05, ly, t + .30)); N = 20; V = []; Q = []
    for i in range(N + 1): a = math.pi * i / N; [V.append((math.cos(a) * .065, yy, math.sin(a) * .055)) for yy in (-.13, .13)]
    for i in range(N): Q.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    mesh(V, Q, 'banker', smooth=True, par=e); [mesh([(0, yy, 0)] + [(math.cos(math.pi * i / N) * .065, yy, math.sin(math.pi * i / N) * .055) for i in range(N + 1)], [(0, i + 1, i + 2) for i in range(N)], 'banker', par=e) for yy in (-.13, .13)]; cyl((0, -.10, .022), (0, .10, .022), .012, 'bulb', 12, par=e)
    e = empty((ox + .10, oy - .42, t), 1.40); box((0, 0, .03), (.24, .30, .05), 'beige', .014, (.12, 0, 0), par=e); box((0, .11, .075), (.22, .09, .05), 'beige', .012, par=e); [box((-.072 + c * .036, -.10 + q * .034, .062 + .0041 * q), (.026, .024, .014), 'keys' if c < 3 else 'dark' if c == 3 else 'red', .003, (.12, 0, 0), par=e) for c in range(5) for q in range(4)]; box((0, .066, .088), (.15, .004, .024), 'dark', .001, par=e); cyl((-.055, .16, .105), (.055, .16, .105), .026, 'paper', 22, par=e)
    V = []; Q = []
    for i in range(15): k = i / 14; V += [(-.05, .13 - .02 * math.sin(k * 3), .10 + .15 * k - .11 * k ** 3), (.05, .13 - .02 * math.sin(k * 3) + .012 * k, .10 + .15 * k - .11 * k ** 3)] if k < .6 else [(-.05, .13 - .02 * math.sin(k * 3) + (k - .6) * .22, .10 + .15 * k - .11 * k ** 3), (.05, .13 - .02 * math.sin(k * 3) + .012 * k + (k - .6) * .22, .10 + .15 * k - .11 * k ** 3)]
    for i in range(14): Q.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
    mesh(V, Q, 'paper', smooth=True, par=e); mesh(V, [tuple(reversed(f)) for f in Q], 'paper', smooth=True, par=e)
    for i in range(2): z = t + .012 + i * .075; box((ox + .13, oy + .60, z), (.32, .23, .006), 'dark', .002); [box((ox + .13 + b * .157, oy + .60, z + .012), (.006, .23, .03), 'dark', .001) for b in (-1, 1)]; [box((ox + .13 + random.uniform(-.008, .008), oy + .60 + random.uniform(-.006, .006), z + .006 + k * .003), (.295, .208, .002), 'paper' if k % 3 else 'letter', 0, (0, 0, random.uniform(-.04, .04))) for k in range(6 - 2 * i)]
    [box((ox + .13 + a * .150, oy + .60 + b * .105, t + .045), (.006, .006, .08), 'dark') for a in (-1, 1) for b in (-1, 1)]
    cyl((ox - .17, oy + .60, t), (ox - .17, oy + .60, t + .012), .038, 'black', 24); cyl((ox - .17, oy + .60, t + .01), (ox - .17, oy + .60, t + .15), .0018, 'steel', 6, .0005); [box((ox - .17 + random.uniform(-.012, .012), oy + .60 + random.uniform(-.012, .012), t + .022 + k * .008), (.085, .12, .0012), 'paper' if k % 4 else 'letter', 0, (random.uniform(-.07, .07), random.uniform(-.07, .07), random.uniform(-1, 1))) for k in range(11)]
    e = empty((ox + .235, oy + .02, t), 0); box((0, 0, .008), (.085, .26, .016), 'oak', .003, par=e); [box((-.036 + k * .024, 0, .03), (.005, .26, .05), 'oak', .002, par=e) for k in range(4)]; [box((-.026 + k * .024, random.uniform(-.006, .006), .066), (.004, .215, .105), 'envelope', 0, (0, .08, 0), par=e) for k in range(3)]
    cyl((ox - .22, oy - .17, t), (ox - .22, oy - .17, t + .03), .019, 'black', 20); cyl((ox - .22, oy - .17, t + .03), (ox - .22, oy - .17, t + .07), .009, 'oak', 16, .014); box((ox - .22, oy - .25, t + .008), (.075, .055, .016), 'dark', .003); cyl((ox - .235, oy + .30, t + .006), (ox - .10, oy + .35, t + .006), .0042, 'black', 8)
    # the account book lies open in the middle: its two pages are written by the game (small/book.gd)
    box((ox - .09, oy + .04, t + .005), (.305, .43, .008), 'book_b', .002)

def room():
    fresh(); GROUP[0] = 'room'
    mesh([(-B - .02, -B - .02, F), (B + .02, -B - .02, F), (B + .02, B + .02, F), (-B - .02, B + .02, F)], [(0, 1, 2, 3)], 'lino'); mesh([(-TP, -TP, Z1), (-TP, TP, Z1), (TP, TP, Z1), (TP, -TP, Z1)], [(0, 1, 2, 3)], 'ceiling'); shell(True)
    for i in range(1, 6): q = -TP + i * TP / 3; box((q, 0, Z1 - .006), (.05, TP * 2, .012), 'ceiling', .002); box((0, q, Z1 - .008), (TP * 2, .05, .016), 'ceiling', .002)      # a little lower than the others: where two cross, one covers the other
    # the desk: one long board of oak on steel legs, a chest of drawers
    box((0, Y - .02, TOP - .02), (5.4, .78, .04), 'oak', .006); box((0, Y - .385, TOP - .075), (5.36, .03, .07), 'dark', .004)
    for x in (-2.65, -.95, .95, 2.65): box((x, Y - .33, F + .35), (.05, .05, .70), 'dark', .005); box((x, Y + .3, F + .35), (.05, .05, .70), 'dark', .005); box((x, Y - .02, F + .665), (.05, .6, .05), 'dark', .005); box((x, Y - .02, F + .03), (.05, .6, .05), 'dark', .005)
    box((1.8, Y - .02, F + .37), (1.5, .62, .6), 'beige', .008)
    for i in range(2): box((1.8, Y - .335, F + .225 + i * .29), (1.46, .02, .27), 'beige', .008); box((1.8, Y - .355, F + .25 + i * .29), (.3, .025, .03), 'steel', .006)
    cyl((-2.3, Y + .3, TOP - .05), (2.5, Y + .3, TOP - .05), .03, 'dark', 8); box((.1, Y + .33, F + .3), (.42, .05, .05), 'beige', .006)      # cables and a row of sockets
    for x in (-.5, .35, .9, 1.9): cyl((x, Y + .3, TOP - .05), (x + .05 - .1 * (x > .5), Y + .32, F + .32), .006, 'black', 6)
    e = empty((-.1, Y - .16, TOP), .03); box((0, 0, .03), (.372, .285, .012), 'grey', .002, (.22, 0, 0), par=e); [box((s * .186, 0, .034), (.010, .29, .026), 'steel', .003, (.22, 0, 0), par=e) for s in (-1, 1)]; box((0, -.148, .012), (.382, .010, .036), 'steel', .003, par=e); box((0, .135, .03), (.34, .02, .05), 'grey', .003, par=e)                                                     # the board for the strips
    e = empty((-1.5, Y - .02, TOP), .3); box((0, 0, .115), (.44, .14, .23), 'oak', .008, par=e); [cyl((s * .105, -.066, .12), (s * .105, -.085, .12), .096, 'black', 36, par=e) for s in (-1, 1)]; [disc((s * .105, -.0862, .12), .088, m, par=e) for s, m in ((-1, 'face_dir'), (1, 'face_kt'))]
    e = empty((2.0, Y - .05, TOP), -.45); box((0, 0, .07), (.52, .2, .14), 'grey', .008, par=e); quad([(-.25, -.1012, .005), (.25, -.1012, .005), (.25, -.1012, .135), (-.25, -.1012, .135)], 'face_lamps', par=e)
    box((2.85, .5, F + .42), (.55, 1.5, .84), 'oak', .008); [box((2.565, .12 + i * .76, F + .42), (.02, .72, .76), 'oak', .006) for i in range(2)]; [box((2.55, .42 + i * .16, F + .5), (.02, .02, .1), 'steel', .004) for i in range(2)]      # cupboard
    for i in range(9): box((-3.06, -.2 + i * .085, F + .38), (.13, .06, .55), 'radiator', .022)
    cyl((-3.1, -.25, F + .16), (-3.1, .55, F + .16), .014, 'radiator', 8); cyl((-3.1, .5, F), (-3.1, .5, F + .2), .012, 'radiator', 8)
    box((-.1, .95, F + .006), (2.3, 1.6, .012), 'rug', .004); box((-.1, .95, F + .0075), (2.0, 1.3, .012), 'rug2', .004)
    # on the south side: shelf with binders, notice board, coat hooks, extinguisher
    for s, x in ((-1, -1.52), (1, 2.05)): box((x, -B + .17, F + .44), (1.1, .3, .03), 'oak', .004); box((x, -B + .17, F + .85), (1.1, .3, .03), 'oak', .004); [box((x + q * .535, -B + .17, F + .44), (.03, .3, .86), 'oak', .004) for q in (-1, 1)]; box((x, -B + .17, F + .05), (1.1, .3, .03), 'oak', .004)
    for s, x in ((0, -1.52), (1, 2.05)):
        for r, z in enumerate((.065, .455)):
            q = x - .5
            while q < x + .36: w = random.uniform(.03, .065); h = random.uniform(.25, .31); box((q + w / 2, -B + .17, F + z + h / 2), (w - .003, .23, h), random.choice(['book_a', 'book_b', 'book_c', 'paper', 'grey']), .004, (0, 0 if random.random() < .9 else .12, 0)); q += w
    cyl((.72, -B + .1, F + .02), (.72, -B + .1, F + .42), .065, 'red', 20); cyl((.72, -B + .1, F + .42), (.72, -B + .1, F + .48), .05, 'red', 20, .02); cyl((.72, -B + .1, F + .48), (.72, -B + .1, F + .54), .012, 'black', 8); box((.72, -B + .15, F + .535), (.02, .12, .015), 'black', .003)
    cyl((0, .6, Z1), (0, .6, Z1 - .30), .006, 'black', 8); cyl((0, .6, Z1 - .44), (0, .6, Z1 - .30), .18, 'enamel', 32, .05, caps=False); cyl((0, .6, Z1 - .43), (0, .6, Z1 - .31), .17, 'enamel_in', 32, .045, caps=False); cyl((-1.05, 2.35, Z1), (-1.05, 2.35, Z1 - .015), .02, 'steel', 12)
    bedroom(); office()
    big = ['room']; GROUP[0] = 'things'
    # the tube monitor with its keyboard, and the laptop: the pictures on them are live (small/place.gd)
    e = empty((.42, Y - .02, TOP), -.16); box((0, .0, .03), (.3, .26, .05), 'beige', .02, par=e); fr = .035
    for (x, z, w, h) in ((0, .27 + .1425 + fr / 2 + .012, .47, fr + .02), (0, .27 - .1425 - fr / 2 - .018, .47, fr + .032), (-.19 - fr / 2 - .004, .27, fr + .01, .30), (.19 + fr / 2 + .004, .27, fr + .01, .30)): box((x, -.03, z), (w, .11, h), 'beige', .008, par=e)
    mesh([(-.2, .02, .08), (.2, .02, .08), (.2, .02, .45), (-.2, .02, .45), (-.13, .34, .12), (.13, .34, .12), (.13, .34, .37), (-.13, .34, .37)], [(0, 4, 7, 3), (1, 2, 6, 5), (3, 7, 6, 2), (0, 1, 5, 4), (4, 5, 6, 7), (0, 3, 2, 1)], 'beige', par=e)
    for i in range(7): box((0, .1 + i * .03, .4405 - .0115 * i * .8), (.2, .012, .004), 'dark', par=e)
    box((.17, -.0862, .085), (.022, .006, .010), 'led', par=e); [cyl((-.16 + i * .03, -.084, .085), (-.16 + i * .03, -.091, .085), .008, 'beige', 12, par=e) for i in range(3)]; keyboard(e, 0, -.27, 'beige', 'keys', .44)
    e = empty((-.62, Y - .1, TOP), .22); box((0, 0, .02), (.33, .27, .04), 'laptop', .008, par=e); keyboard(e, 0, .035, 'laptop', 'laptop_keys', .31, .032); box((0, -.085, .0415), (.09, .06, .003), 'laptop_keys', .001, par=e)
    h = empty((0, .13, .04)); h.parent = e; h.rotation_euler = (-math.radians(17), 0, 0); box((0, .010, .128), (.33, .016, .255), 'laptop', .006, par=h)
    for (x, z, w, q) in ((0, .24, .33, .03), (0, .012, .33, .022), (-.155, .128, .02, .2), (.155, .128, .02, .2)): box((x, 0, z), (w, .008, q), 'laptop', .002, par=h)
    # radio, paper, mugs, kettle, waste paper, pencils
    e = empty((1.0, Y - .16, TOP), -.3); box((0, 0, .02), (.1, .1, .04), 'black', .01, par=e); box((0, .005, .1), (.058, .036, .14), 'dark', .008, par=e); cyl((.018, .005, .17), (.018, .005, .33), .0055, 'black', 10, par=e); cyl((-.016, .005, .17), (-.016, .005, .182), .008, 'black', 14, par=e); box((.03, -.051, .022), (.006, .004, .006), 'led_amber', par=e); [box((0, -.0135, .05 + i * .008), (.036, .002, .003), 'black', par=e) for i in range(5)]
    for i, (x, y, w, h, r) in enumerate(((-.55, 2.42, .21, .15, .3), (.94, 2.43, .2, .14, -.2), (1.62, 2.62, .21, .297, .12), (-2.25, 2.56, .21, .297, -.25))): box((x, y, TOP + .003 + .002 * i), (w, h, .006), 'paper', 0, (0, 0, r))
    cyl((-.5, 2.37, TOP + .016), (-.62, 2.44, TOP + .016), .0038, 'pencil', 6); box((1.62, 2.62, TOP + .013), (.19, .27, .006), 'book_b', .002, (0, 0, .12))
    for i, (x, y, z, m) in enumerate(((2.8, .5, F + .84, 'red'), (2.82, .37, F + .84, 'mug'))): cyl((x, y, z), (x, y, z + .095), .041, m, 28, .044); [cyl((x + .044 + .022 * math.sin(a), y, z + .048 - .03 * math.cos(a)), (x + .044 + .022 * math.sin(a + .5), y, z + .048 - .03 * math.cos(a + .5)), .005, m, 6) for a in [q * .5 for q in range(1, 6)]]
    cyl((2.85, .9, F + .84), (2.85, .9, F + .86), .09, 'black', 28); cyl((2.85, .9, F + .86), (2.85, .9, F + 1.03), .085, 'steel', 32, .066); cyl((2.85, .9, F + 1.03), (2.85, .9, F + 1.05), .03, 'black', 12); box((2.85, .81, F + .96), (.025, .03, .16), 'black', .008); cyl((2.85, .98, F + .98), (2.85, 1.02, F + 1.01), .018, 'steel', 10, .012)
    cyl((-1.25, 2.45, F), (-1.25, 2.45, F + .3), .11, 'steel', 24, .14, caps=False); cyl((-1.25, 2.45, F + .01), (-1.25, 2.45, F + .29), .105, 'dark', 24, .136, caps=False); [cyl((-1.25 + random.uniform(-.05, .05), 2.45 + random.uniform(-.05, .05), F + .06 + i * .04), (-1.25 + random.uniform(-.05, .05), 2.45 + random.uniform(-.05, .05), F + .11 + i * .04), .035, 'paper', 7, .03) for i in range(5)]
    # whatever moves has a node of its own, with the point it turns about
    def node(n, c): GROUP[0] = n; PIVOT[n] = tuple(c)
    W = lambda loc, rz, p: tuple(Vector(loc) + Euler((0, 0, rz)).to_matrix() @ Vector(p))
    L = ((-1.5, Y - .02, TOP), .3)
    for s, n in ((-1, 'needle_dir'), (1, 'needle_kt')): node(n, W(*L, (s * .105, -.092, .12))); e = empty(*L); box((s * .105, -.092, .12 + .022), (.005, .003, .085), 'needle', .001, par=e); cyl((s * .105, -.086, .12), (s * .105, -.096, .12), .008, 'black', 14, par=e)
    L = ((2.0, Y - .05, TOP), -.45)
    for i in range(4): x = -.187 + i * .125; node('knob_%d' % i, W(*L, (x, -.1, .055))); e = empty(*L); cyl((x, -.1, .055), (x, -.128, .055), .021, 'black', 24, .018, par=e); box((x, -.13, .063), (.004, .005, .022), 'mug', par=e); node('lamp_%d' % i, W(*L, (x, -.1, .1))); cyl((x, -.1, .1), (x, -.107, .1), .007, 'pilot', 14, par=e)
    L = ((1.38, Y - .1, TOP), -.35); GROUP[0] = 'things'; e = empty(*L); box((0, 0, .035), (.17, .2, .07), 'red', .016, par=e); [box((s * .05, .02, .078), (.02, .05, .02), 'red', .004, par=e) for s in (-1, 1)]; quad([(-.05, -.085, .0705), (.05, -.085, .0705), (.05, -.045, .0705), (-.05, -.045, .0705)], 'label_phone', par=e)
    node('handset', W(*L, (0, .02, .1))); e = empty(*L); box((0, .02, .105), (.19, .04, .028), 'red', .012, par=e); [cyl((s * .085, .02, .075), (s * .085, .02, .112), .029, 'red', 22, .024, par=e) for s in (-1, 1)]
    node('light_gun', (-1.05, 2.35, F + 1.98)); e = empty((-1.05, 2.35, F + 1.9), .5); cyl((0, -.13, 0), (0, .11, 0), .055, 'black', 28, par=e); cyl((0, .11, 0), (0, .16, 0), .055, 'steel', 28, .066, par=e, caps=False); cyl((0, .12, 0), (0, .125, 0), .054, 'lens', 28, par=e); box((0, -.05, -.1), (.035, .05, .13), 'black', .008, (.25, 0, 0), par=e); cyl((0, -.06, .05), (0, .08, .075), .01, 'black', 10, par=e)
    node('mug', (-.93, 2.42, TOP)); cyl((-.93, 2.42, TOP), (-.93, 2.42, TOP + .095), .041, 'mug', 28, .044, caps=False); cyl((-.93, 2.42, TOP + .001), (-.93, 2.42, TOP + .085), .038, 'tea', 24, .041); [cyl((-.93 - .044 - .022 * math.sin(a), 2.42, TOP + .048 - .03 * math.cos(a)), (-.93 - .044 - .022 * math.sin(a + .5), 2.42, TOP + .048 - .03 * math.cos(a + .5)), .005, 'mug', 6) for a in [q * .5 for q in range(1, 6)]]
    node('binoculars', (-1.95, 2.6, TOP)); e = empty((-1.95, 2.6, TOP), .9); [cyl((s * .036, -.07, .03), (s * .036, .07, .045), .024, 'black', 20, .032, par=e) for s in (-1, 1)]; [cyl((s * .036, -.071, .03), (s * .036, -.08, .029), .02, 'dark', 20, .018, par=e) for s in (-1, 1)]; box((0, 0, .045), (.05, .05, .02), 'black', .006, par=e)
    tx, ty, th = -2.93, -.60, F + .52; L = ((tx + .10, ty - .075, th), .95); GROUP[0] = 'things'; e = empty(*L); cyl((0, .022, .058), (0, -.022, .058), .05, 'red', 36, par=e); disc((0, -.0255, .058), .045, 'face_clock', par=e); [cyl((s * .03, 0, .098), (s * .036, 0, .112), .019, 'steel', 20, .012, par=e) for s in (-1, 1)]; [cyl((s * .028, 0, .018), (s * .036, 0, 0), .004, 'steel', 8, par=e) for s in (-1, 1)]; cyl((0, 0, .105), (0, 0, .118), .004, 'steel', 8, par=e)
    for n, l, w in (('clock_h', .024, .004), ('clock_m', .035, .003)): node(n, W(*L, (0, -.027, .058))); e = empty(*L); box((0, -.0272 - .0008 * (n == 'clock_m'), .058 + l / 2 - .003), (w, .0008, l), 'black', par=e)
    node('stool', (0, 0, 0)); e = empty((0, 0, 0)); box((0, 0, .455), (.40, .40, .035), 'oak', .012, par=e); [cyl((a * .15, b * .15, .44), (a * .18, b * .18, 0), .017, 'oak', 12, .013, par=e) for a in (-1, 1) for b in (-1, 1)]; [box((0, b * .165, .20), (.32, .018, .03), 'oak', .004, par=e) for b in (-1, 1)]; [cyl((a * .16, -.18, .45), (a * .175, -.23, .86), .014, 'oak', 12, .012, par=e) for a in (-1, 1)]; box((0, -.225, .79), (.36, .02, .14), 'oak', .008, (.10, 0, 0), par=e); box((0, .005, .483), (.36, .36, .03), 'rug2', .012, par=e)
    node('chair', (0, 0, 0)); e = empty((0, 0, 0)); box((0, .02, .47), (.5, .48, .085), 'fabric', .035, par=e); box((0, -.25, .82), (.46, .075, .48), 'fabric', .035, (.10, 0, 0), par=e); cyl((0, 0, .1), (0, 0, .44), .028, 'black', 18, par=e); box((0, -.25, .55), (.05, .025, .32), 'black', .005, par=e); box((0, -.13, .41), (.05, .28, .02), 'black', .005, par=e); cyl((.2, .05, .41), (.3, .05, .40), .006, 'black', 8, par=e)
    for i in range(5): a = i * math.tau / 5; cyl((0, 0, .11), (math.cos(a) * .3, math.sin(a) * .3, .065), .022, 'black', 10, .014, par=e); cyl((math.cos(a) * .3 - .016, math.sin(a) * .3, .03), (math.cos(a) * .3 + .016, math.sin(a) * .3, .03), .03, 'black', 16, par=e)
    o = finish()
    if '--sky' in sys.argv: sky(o)
    else: unwrap(o['room'])
    save('room.glb')

def unwrap(o):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o; l = o.data.uv_layers.new(name='Sky'); o.data.uv_layers.active = l
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.0015, area_weight=0, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT')
def sky(o):
    """How much of an evenly bright sky every spot of the room sees, with the light that walls, floor and the field outside give back. The small things get it at their corners."""
    S = bpy.context.scene; S.render.engine = 'CYCLES'; S.cycles.samples = 192; S.cycles.max_bounces = 6; S.cycles.diffuse_bounces = 5; S.render.threads_mode = 'AUTO'; w = D.worlds.new('w'); S.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (1, 1, 1, 1)
    TONE = {'boards': .30, 'oak': .30, 'sill': .30, 'lino': .22, 'ceiling': .78, 'rug': .10, 'rug2': .12, 'blind': .55, 'beige': .55, 'radiator': .7, 'frame': .6, 'paper': .8, 'mug': .7, 'sheet': .75, 'pillow': .7, 'blanket': .12, 'plaid': .2, 'safe': .1, 'envelope': .5, 'dark': .04, 'black': .03}
    for n, m in M.items(): m.use_nodes = True; p = m.node_tree.nodes.get('Principled BSDF'); v = TONE.get(n, .2); p.inputs['Base Color'].default_value = (v, v, v, 1); p.inputs['Roughness'].default_value = 1; p.inputs['Specular IOR Level'].default_value = 0
    g = mesh([(-400, -400, 0), (400, -400, 0), (400, 400, 0), (-400, 400, 0)], [(0, 1, 2, 3)], 'outside_ground'); m = mat('outside_ground'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.16, .16, .16, 1); mesh([(-4.2, -4.2, Z1 + .05), (-4.2, 4.2, Z1 + .05), (4.2, 4.2, Z1 + .05), (4.2, -4.2, Z1 + .05)], [(0, 1, 2, 3)], 'outside_ground')
    o['door_glass'].hide_render = True; unwrap(o['room']); im = D.images.new('sky', 2048, 2048, float_buffer=True); im.colorspace_settings.name = 'Non-Color'
    for s in o['room'].material_slots: t = s.material.node_tree; n = t.nodes.new('ShaderNodeTexImage'); n.image = im; t.nodes.active = n
    b = S.render.bake; b.use_pass_direct = True; b.use_pass_indirect = True; b.use_pass_color = False; b.margin = 6; bpy.ops.object.select_all(action='DESELECT'); o['room'].select_set(True); bpy.context.view_layer.objects.active = o['room']
    print('the light of the room ..', flush=True); bpy.ops.object.bake(type='DIFFUSE')
    import numpy as np; from PIL import Image, ImageFilter
    a = np.empty(2048 * 2048 * 4, 'f4'); im.pixels.foreach_get(a); a = a.reshape(2048, 2048, 4)[::-1, :, 0]; print('least, middle, most', a[a > 0].min(), np.median(a[a > 0]), a.max()); Image.fromarray((np.sqrt(np.clip(a, 0, 1)) * 255 + .5).astype('u1')).filter(ImageFilter.MedianFilter(3)).filter(ImageFilter.GaussianBlur(.8)).save(OUT + 'room_sky.png')
    for n, q in o.items():
        if n in ('room', 'door_glass'): continue
        q.data.color_attributes.new('Sky', 'BYTE_COLOR', 'CORNER'); q.data.color_attributes.active_color = q.data.color_attributes['Sky']; bpy.ops.object.select_all(action='DESELECT'); q.select_set(True); bpy.context.view_layer.objects.active = q
        if n == 'chair': q.location = (-.1, 1.15, F); bpy.context.view_layer.update()
        S.render.bake.target = 'VERTEX_COLORS'; bpy.ops.object.bake(type='DIFFUSE')
        if n == 'chair': q.location = (0, 0, 0)
    for q in [q for q in D.objects if q.name not in o]: D.objects.remove(q, do_unlink=True)          # the field outside and the roof were only there for the light

R0 = 176.0                               # the middle of the runway lies so far north of the tower
def field():
    """Here the middle of the runway is the origin, as in small/field.gd."""
    fresh(); GROUP[0] = 'land'; n = 220; rows = []
    def edge(t):
        c, s = math.cos(t), math.sin(t); r = (abs(c / 1120.) ** 5 + abs((s) / 300.) ** 5) ** (-1 / 5); return r * (1 + .05 * noise.noise((c * 3.1, s * 3.1, 1.)) + .025 * noise.noise((c * 11, s * 11, 4.)) + .012 * noise.noise((c * 37, s * 37, 7.)))
    V = []; Fc = []; steps = (0, .25, .5, .7, .82, .90, .95, .98, 1.0)
    for j, k in enumerate(steps):
        for i in range(n): t = i * math.tau / n; r = edge(t) * k; V.append((r * math.cos(t), r * math.sin(t) - 105, 0 if k < .97 else -.25 if k < .99 else -.9))
    for (dr, z) in ((5, -2.3), (13, -4.2), (26, -5.6), (44, -6.6), (80, -9.5)):
        for i in range(n): t = i * math.tau / n; r = edge(t) + dr * (1 + .5 * noise.noise((math.cos(t) * 23, math.sin(t) * 23, 2.))); V.append((r * math.cos(t), r * math.sin(t) - 105, z + .35 * noise.noise((math.cos(t) * 61, math.sin(t) * 61, z))))
    for j in range(len(V) // n - 1):
        for i in range(n): a, b = j * n + i, j * n + (i + 1) % n; Fc.append((a, a + n, b + n, b)) if j else Fc.append((a + n, b + n, a))
    mesh(V, Fc, 'grass', smooth=True)
    GROUP[0] = 'paved'; z = .04; flat(-920, -15, 920, 15, z, 'rwy'); [flat(min(s * 920, s * 980), -15, max(s * 920, s * 980), 15, z - .005, 'shoulder') for s in (-1, 1)]; flat(-980, -18.5, 980, 18.5, z - .012, 'shoulder')
    for x, q in ((-157, 'link_a'), (799, 'link_b')): flat(x - 6, -105 + 6, x + 6, -15, z, q); flat(x - 8.5, -105 + 6, x + 8.5, -18, z - .014, 'shoulder')
    flat(-163, -111, 805, -99, z - .004, 'taxi'); flat(-165.5, -113.5, 807.5, -96.5, z - .016, 'shoulder'); flat(66, -142, 78, -111, z - .004, 'gate'); flat(63.5, -142, 80.5, -111, z - .018, 'shoulder'); flat(-3, -207, 203, -139, z - .020, 'shoulder'); flat(0, -204, 200, -142, z, 'apron')
    for x, s in ((-157, 1), (-157, -1), (799, 1), (799, -1)):         # round corners
        for (cy, d) in ((-15, -1), (-99, 1)):
            if abs(x + s * 6) > 804 and cy == -99: continue
            c = (x + s * 18, cy + d * 12); p = [(x + s * 6, cy, z - .002)] + [(c[0] - s * 12 * math.cos(a), c[1] - d * 12 * math.sin(a), z - .002) for a in [q * math.pi / 2 / 8 for q in range(9)]]; mesh(p, [tuple(range(len(p))) if s * d > 0 else tuple(reversed(range(len(p))))], 'taxi')
    for s in (-1, 1): p = [(72 + s * 6, -111, z - .003)] + [(72 + s * 16 - s * 10 * math.cos(a), -121 + 10 * math.sin(a), z - .003) for a in [q * math.pi / 2 / 8 for q in range(9)]]; mesh(p, [tuple(range(len(p))) if s < 0 else tuple(reversed(range(len(p))))], 'taxi')
    flat(-150, -245, 330, -239, .03, 'road'); flat(-64, -239, -56, -190, .03, 'road'); flat(40, -262, 160, -245, .03, 'road'); flat(-74, -190, -40, -168, .035, 'paving'); flat(76, -216, 124, -204, .035, 'paving'); flat(76, -239, 124, -228, .035, 'paving')
    GROUP[0] = 'paint'; w = z + .02
    for s in (-1, 1): flat(-905, s * 14.1 - .45, 905, s * 14.1 + .45, w, 'white')
    for i in range(-15, 16): flat(i * 50 - 15, -.45, i * 50 + 15, .45, w, 'white')
    for s in (-1, 1):
        for k in range(-6, 7):
            if abs(k) > 0: y = k * 2.1; flat(min(s * 912, s * 882), y - .85, max(s * 912, s * 882), y + .85, w, 'white')
        for k in (-1, 1):
            flat(min(s * 640, s * 595), k * 6 - 2.2, max(s * 640, s * 595), k * 6 + 2.2, w, 'white')
            for d in (760, 450):
                for q in range(2): flat(min(s * d, s * (d - 22)), k * (6 + q * 3) - .9, max(s * d, s * (d - 22)), k * (6 + q * 3) + .9, w, 'white')
    for txt, x, rz in (('27', 852, math.pi / 2), ('09', -852, -math.pi / 2)):
        bpy.ops.object.text_add(location=(x, 0, w), rotation=(0, 0, rz)); o = bpy.context.object; o.data.body = txt; o.data.align_x = 'CENTER'; o.data.align_y = 'CENTER'; o.data.size = 20; o.scale = (.62, 1.05, 1); bpy.ops.object.convert(target='MESH'); o = bpy.context.object; o.data.materials.clear(); o.data.materials.append(mat('white')); own(o)
    yl = lambda x0, y0, x1, y1: flat(x0, y0, x1, y1, w, 'yellow')
    for x in (-157, 799): yl(x - .09, -105, x + .09, 0); [yl(x - 6, -55 + q, x + 6, -55 + q + .18) for q in (0, .36)]; [yl(x - 6 + i * 1.8, -55 + q, x - 6 + i * 1.8 + .9, -55 + q + .18) for i in range(7) for q in (.72, 1.08)]
    yl(-157, -105.09, 799, -104.91); yl(71.91, -150, 72.09, -105); yl(12, -150.09, 184, -149.91)
    for x in (18, 46, 96, 136, 176): yl(x - .09, -178, x + .09, -150); yl(x - 1.2, -178.3, x + 1.2, -178)
    for i in range(30): flat(44 + i * 3.8, -251, 44.1 + i * 3.8, -245.6, .05, 'white')
    # the hall, a shed, the fence, the windsock, signs, the fuel tank
    GROUP[0] = 'houses'; e = empty((100, -222, 0)); hx, hy = 21., 6.
    box((0, 0, 2.1), (hx * 2, hy * 2, 4.2), 'render', .04, par=e); mesh([(-hx - .8, -hy - .8, 4.15), (hx + .8, -hy - .8, 4.15), (hx + .8, hy + .8, 4.15), (-hx - .8, hy + .8, 4.15), (-hx + 4, 0, 7.1), (hx - 4, 0, 7.1)], [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4), (3, 2, 1, 0)], 'tiles', par=e)
    for s in (1, -1):
        for i in range(10):
            x = -18 + i * 4
            if i == 4: box((x + 2, s * hy, 1.25), (3.2, .14, 2.5), 'frame', .01, par=e); box((x + 2, s * (hy + .03), 1.2), (2.9, .12, 2.3), 'pane', par=e)
            elif i != 5: box((x, s * hy, 2.1), (2.3, .12, 1.7), 'frame', .01, par=e); [box((x + q * .56, s * (hy + .03), 2.1), (1.02, .1, 1.5), 'pane', par=e) for q in (-1, 1)]
    box((0, hy + .07, 3.72), (hx * 2 - .2, .1, .34), 'band', par=e); box((9, -1, 7.0), (.8, .8, 1.6), 'brick', .02, par=e)
    bpy.ops.object.text_add(location=(100, -222 + hy + .14, 3.58), rotation=(math.pi / 2, 0, math.pi)); o = bpy.context.object; o.data.body = 'Halden'; o.data.align_x = 'CENTER'; o.data.size = .55; o.data.extrude = .012; bpy.ops.object.convert(target='MESH'); o = bpy.context.object; o.data.materials.clear(); o.data.materials.append(mat('mug')); own(o)
    box((-14, -214, 1.5), (7, 5, 3), 'render', .03); box((-14, -214, 3.1), (7.6, 5.6, .2), 'roof'); box((-14, -211.47, 1.2), (2.6, .1, 2.3), 'band', .01); box((226, -214, 2.6), (18, 14, 5.2), 'galva'); mesh([(216.5, -221.5, 5.2), (235.5, -221.5, 5.2), (235.5, -206.5, 5.2), (216.5, -206.5, 5.2), (216.5, -214, 7.4), (235.5, -214, 7.4)], [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], 'galva'); box((226, -206.95, 2.3), (12, .12, 4.4), 'band', .01)
    for i in range(1, 31):                       # the lamps along runway and taxiway, by day small posts
        x = -920 + i * 1840 / 31
        for s in (-1, 1): cyl((x, s * 17, 0), (x, s * 17, .28), .05, 'yellow', 6); cyl((x, s * 17, .28), (x, s * 17, .38), .07, 'mug', 6)
    for i in range(33):
        x = -157 + i * 956 / 32
        for y in (-114, -96): cyl((x, y, 0), (x, y, .3), .045, 'band', 6)
    for s in (-1, 1): [box((s * 660, s * (26 + k * 6), .45), (.9, 1.3, .5), 'yellow', .03) for k in range(4)]
    for x in (2, 70, 138, 200): cyl((x, -206, 0), (x, -206, 8.8), .1, 'steel', 10, .06); box((x, -205.7, 8.9), (1.1, .3, .25), 'dark', .02)
    box((100, -214.6, 3.0), (7, 2.6, .14), 'band', .02); [cyl((100 + s * 3.2, -213.6, 0), (100 + s * 3.2, -213.6, 3), .05, 'steel', 8) for s in (-1, 1)]; [box((88 + q, -214.8, .45), (1.7, .5, .06), 'wood', .01) for q in (0, 24)]; [box((88 + q + w, -214.8, .22), (.08, .45, .44), 'dark') for q in (0, 24) for w in (-.7, .7)]
    cyl((64, -214, 0), (64, -214, 8), .05, 'mug', 10, .03)
    for x0, y0, x1, y1 in ((-150, -236, -8, -236), (212, -236, 330, -236)):
        k = int(abs(x1 - x0) / 3)
        for i in range(k + 1): x = x0 + (x1 - x0) * i / k; cyl((x, y0, 0), (x, y0, 1.9), .03, 'steel', 6)
        for q in (.15, .6, 1.05, 1.5, 1.85): cyl((x0, y0, q), (x1, y0, q), .008, 'steel', 4)
    GROUP[0] = 'mast'; cyl((-120, -62, 0), (-120, -62, 7), .08, 'steel', 10); GROUP[0] = 'houses'
    for x, y in ((-157 - 10, -58), (799 - 10, -58), (-157 - 9, -94), (72 - 10, -116)): box((x, y, .55), (1.9, .18, .8), 'sign', .01); [box((x + q, y, .1), (.06, .06, .3), 'steel') for q in (-.7, .7)]
    finish(); save('field.glb')

def extra():
    """What the company can build: every building is a node of its own and stands there from the morning on which it is ready."""
    fresh(); z = .04; w = z + .02; yl = lambda x0, y0, x1, y1: flat(x0, y0, x1, y1, w, 'yellow')
    GROUP[0] = 'stands_ga'; flat(200, -204, 262, -142, z, 'apron'); flat(200, -207, 265, -139, z - .022, 'shoulder'); yl(184, -150.09, 248, -149.91); [(yl(x - .09, -178, x + .09, -150), yl(x - 1.2, -178.3, x + 1.2, -178)) for x in (214, 240)]
    GROUP[0] = 'waiting_room'; e = empty((129.2, -222, 0)); box((0, 0, .12), (13.2, 11.4, .24), 'concrete', .02, par=e); box((0, 0, 3.15), (14, 12.2, .22), 'band', .03, par=e); box((0, 0, 3.32), (13.4, 11.6, .14), 'roof', par=e)
    for s in (-1, 1):
        box((0, s * 5.5, 1.65), (12.8, .06, 2.8), 'pane', par=e); [box((-6.4 + i * 1.6, s * 5.5, 1.65), (.09, .14, 2.8), 'frame', .01, par=e) for i in range(9)]
    box((6.4, 0, 1.65), (.06, 11, 2.8), 'pane', par=e); [box((6.4, -5.5 + i * 1.57, 1.65), (.14, .09, 2.8), 'frame', .01, par=e) for i in range(8)]
    box((0, 1.5, .95), (4.6, .7, 1.1), 'wood', .02, par=e); box((0, 1.5, 1.52), (4.8, .85, .05), 'mug', .01, par=e)
    def table(x, y, r, p=None):
        cyl((x, y, 0), (x, y, .72), .035, 'steel', 8, par=p); cyl((x, y, .72), (x, y, .75), .42, 'mug', 20, par=p)
        for a in (r, r + 2.1, r + 4.2): cx, cy = x + math.cos(a) * .78, y + math.sin(a) * .78; box((cx, cy, .45), (.4, .4, .04), 'wood', .01, (0, 0, a), par=p); box((cx + math.cos(a) * .19, cy + math.sin(a) * .19, .7), (.03, .38, .42), 'wood', .01, (0, 0, a), par=p); [box((cx + math.cos(a + q) * .24, cy + math.sin(a + q) * .24, .22), (.03, .03, .44), 'steel', par=p) for q in (.78, 2.36, 3.93, 5.5)]
    [table(x, y, x * 1.7 + y, e) for x, y in ((-4.2, -2.8), (-1.2, -3.2), (2.2, -2.6), (4.6, .6))]
    flat(122, -216, 138, -208, .036, 'paving')
    for x, y, c in ((126, -212, 'red'), (131, -211, 'mug'), (135.6, -213, 'red')): table(x, y, x); cyl((x, y, 0), (x, y, 2.3), .03, 'steel', 8); cyl((x, y, 2.12), (x, y, 2.62), 1.45, c, 8, .02, caps=False)
    box((129.2, -215.9, 3.15), (4.4, .08, .5), 'mug', .01); bpy.ops.object.text_add(location=(129.2, -215.84, 2.99), rotation=(math.pi / 2, 0, math.pi)); o = bpy.context.object; o.data.body = 'Cafe'; o.data.align_x = 'CENTER'; o.data.size = .46; o.data.extrude = .01; bpy.ops.object.convert(target='MESH'); o = bpy.context.object; o.data.materials.clear(); o.data.materials.append(mat('dark')); own(o)
    GROUP[0] = 'fuel_farm'; flat(268, -222, 292, -206, .036, 'paving')
    cyl((273.5, -214, 2.0), (284.5, -214, 2.0), 1.5, 'mug', 32); [cyl((x, -214, 2.0), (x + s * .35, -214, 2.0), 1.5, 'mug', 32, .9) for x, s in ((273.5, -1), (284.5, 1))]; [box((279 + q, -214, .45), (.35, 2.4, .9), 'concrete', .02) for q in (-3.6, 3.6)]; box((279, -212.46, 2.1), (11, .03, .30), 'red'); cyl((279, -214, 3.4), (279, -214, 3.75), .3, 'steel', 16)
    [cyl((x, y, 0), (x, y, 1.05), .07, 'yellow', 10) for x in (271, 276.3, 281.7, 287) for y in (-209.6,)]; box((279, -208.2, .85), (1.5, .7, 1.7), 'red', .05); box((279, -207.83, 1.28), (.9, .03, .42), 'mug', .01); [cyl((279 + s * .84, -208.2, 1.3), (279 + s * .92, -208.2, .5), .03, 'dark', 8) for s in (-1, 1)]; cyl((284.5, -214, 1.0), (284.5, -208.2, .3), .05, 'steel', 8)
    GROUP[0] = 'isl_hangar'; e = empty((322, -214, 0)); n = 18; R = 11.0; hh = 9.0; A = [(math.cos(math.pi * i / n) * R, 2.2 + math.sin(math.pi * i / n) * 5.4) for i in range(n + 1)]; V = [(x, s * hh, q) for x, q in A for s in (-1, 1)]; mesh(V, [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(n)], 'club', par=e)
    for s in (-1, 1): box((s * R, 0, 1.1), (.12, hh * 2, 2.2), 'club', par=e); mesh([(x, s * hh, q) for x, q in A] + [(-R, s * hh, 0), (R, s * hh, 0)], [tuple(range(n + 3)) if s < 0 else tuple(reversed(range(n + 3)))], 'club', par=e)
    for i in range(6): box((-7.6 + i * 3.04, hh + .1 + .12 * (i % 2), 2.35), (2.98, .1, 4.7), 'mug', .02, par=e); [box((-7.6 + i * 3.04 + q, hh + .17 + .12 * (i % 2), 2.35), (.05, .05, 4.6), 'steel', par=e) for q in (-.9, 0, .9)]
    box((0, hh + .2, 4.85), (18.6, .3, .22), 'steel', par=e); flat(262, -198, 334, -186, z - .004, 'taxi'); flat(311, -205, 333, -197, z - .006, 'taxi'); flat(262, -200.5, 336, -183.5, z - .016, 'shoulder')
    bpy.ops.object.text_add(location=(322, -214 + hh + .16, 5.5), rotation=(math.pi / 2, 0, math.pi)); o = bpy.context.object; o.data.body = 'Flying club'; o.data.align_x = 'CENTER'; o.data.size = 1.0; o.data.extrude = .02; bpy.ops.object.convert(target='MESH'); o = bpy.context.object; o.data.materials.clear(); o.data.materials.append(mat('mug')); own(o)
    GROUP[0] = 'isl_approach'
    for k in range(1, 13):
        x = 980 + k * 30; zz = 0 if x < 1090 else -6; cyl((x, 0, zz), (x, 0, .5 if x < 1040 else 1.6), .09, 'yellow', 8); box((x, 0, .55 if x < 1040 else 1.65), (.25, 5.2 if k != 10 else 30, .14), 'yellow', .02); [cyl((x, y, zz), (x, y, 1.6), .09, 'yellow', 8) for y in ((-12, -6, 6, 12) if k == 10 else ())]
    GROUP[0] = 'isl_radar'; rx, ry = -104, -226; box((rx + 3.4, ry, 1.3), (3, 2.6, 2.6), 'render', .03); box((rx + 3.4, ry, 2.68), (3.4, 3, .14), 'roof'); hh = 13.0
    for a in range(4):
        c, s = ((-1, -1), (1, -1), (1, 1), (-1, 1))[a]; c2, s2 = ((1, -1), (1, 1), (-1, 1), (-1, -1))[a]; P = lambda q, u, v: (rx + u * (1.1 - .65 * q), ry + v * (1.1 - .65 * q), q * hh); cyl(P(0, c, s), P(1, c, s), .06, 'steel', 8)
        for i in range(7): q0, q1 = i / 7, (i + 1) / 7; cyl(P(q0, c, s), P(q1, c2, s2), .03, 'steel', 6); cyl(P(q1, c, s), P(q1, c2, s2), .03, 'steel', 6)
    box((rx, ry, hh + .1), (1.4, 1.4, .2), 'steel', .02); cyl((rx, ry, hh + .2), (rx, ry, hh + .7), .28, 'mug', 20)
    GROUP[0] = 'radar_head'; PIVOT['radar_head'] = (rx, ry, hh + .7); N = 16; V = [(rx + math.sin((i / N - .5) * 1.25) * 2.9, ry + .62 * math.cos((i / N - .5) * 1.9) - .35 + .12 * q, hh + .85 + q * .95) for i in range(N + 1) for q in (0, 1)]; mesh(V, [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(N)], 'red'); mesh(V, [(2 * i + 1, 2 * i + 3, 2 * i + 2, 2 * i) for i in range(N)], 'red'); cyl((rx, ry, hh + .7), (rx, ry, hh + 1.3), .09, 'steel', 12); cyl((rx, ry, hh + 1.3), (rx, ry - 1.3, hh + 1.2), .04, 'steel', 8); box((rx, ry - 1.35, hh + 1.2), (.5, .14, .2), 'dark', .02)
    finish(); save('extra.glb')

def faces():
    """The printed faces: wind, wind speed, lamps, and the label on the red telephone."""
    from PIL import Image, ImageDraw, ImageFont
    f = lambda n, b=False: ImageFont.truetype(os.path.join(ROOT, 'assets/fonts', 'B612-Bold.ttf' if b else 'B612-Regular.ttf'), n); ink = '#1d1f1e'; pap = '#efece0'
    for name, n, mark, step in (('face_dir', 36, {0: 'N', 9: 'E', 18: 'S', 27: 'W'}, 3), ('face_kt', 41, None, 5)):
        im = Image.new('RGB', (1024, 1024), pap); d = ImageDraw.Draw(im); c = 512
        for i in range(n):
            a = math.radians(i * 10) if mark else math.radians(-135 + i * 270 / 40); big = i % step == 0; r = 395 if big else 430; d.line([(c + math.sin(a) * r, c - math.cos(a) * r), (c + math.sin(a) * 470, c - math.cos(a) * 470)], ink, 12 if big else 6)
            if big: t = (mark.get(i) or str(i)) if mark else str(i); d.text((c + math.sin(a) * 320, c - math.cos(a) * 320), t, ink, f(92 if mark and i in mark else 64, bool(mark and i in mark)), anchor='mm')
        d.text((c, 700), 'Wind' if mark else 'Knots', '#5c5c55', f(52), anchor='mm'); im.save(OUT + name + '.png')
    im = Image.new('RGB', (1000, 260), '#7f8580'); d = ImageDraw.Draw(im)
    for i, t in enumerate(('Runway', 'Taxiway', 'Apron', 'Beacon')): x = 126 + i * 250; d.text((x, 24), t, '#f2f1ea', f(36, True), anchor='mm'); d.ellipse([x - 62, 93, x + 62, 217], outline='#5d625e', width=5); d.text((x - 88, 205), '0', '#f2f1ea', f(30), anchor='mm'); d.text((x + 88, 205), '1', '#f2f1ea', f(30), anchor='mm')
    im.save(OUT + 'face_lamps.png'); ck = Image.new('RGB', (512, 512), pap); d = ImageDraw.Draw(ck)
    for i in range(60): a = math.radians(i * 6); b = i % 5 == 0; d.line([(256 + math.sin(a) * (222 if b else 236), 256 - math.cos(a) * (222 if b else 236)), (256 + math.sin(a) * 248, 256 - math.cos(a) * 248)], ink, 8 if b else 3)
    [d.text((256 + math.sin(math.radians(i * 30)) * 184, 256 - math.cos(math.radians(i * 30)) * 184), str(i), ink, f(54, True), anchor='mm') for i in range(1, 13)]; ck.save(OUT + 'face_clock.png'); im = Image.new('RGB', (500, 200), '#f2f1ea'); d = ImageDraw.Draw(im); d.text((250, 66), 'Fire and rescue', '#a8281c', f(56, True), anchor='mm'); d.text((250, 140), 'lift to call', ink, f(42), anchor='mm'); im.save(OUT + 'label_phone.png')
if 'faces' in WHAT or len(WHAT) == 4: faces()
for w in WHAT:
    if w in ('tower', 'room', 'field', 'extra'): globals()[w]()
