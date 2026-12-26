#!/usr/bin/env python3
"""Builds the equipment room, everything in it, and the switch panels of the cab.
   python3 tools/make_plant.py [--fast] [--only family,family]    -> assets/plant/*.glb, assets/plant/atlas.png, systems/room/places.gd
   --fast: no light bake (for looking at shapes and for the table)
Sources: make_plant_kit.py (tools), make_plant_room.py (shell, trays, generator), make_plant_gear.py (machines), make_plant_cab.py (cab panels).
The switches and lamps themselves are NOT modelled here: this only leaves room for them and writes the table that says what goes where."""
import json, logging, re, struct; logging.disable(logging.INFO)
from make_plant_kit import *
import make_plant_kit as kit
import make_plant_room as room, make_plant_gear as gear, make_plant_cab as cabs
from make_plant_cab import cab, slope, YE, CAB, RAD

ARGS = sys.argv[1:]; FAST = "--fast" in ARGS; ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else None


def building_tables():
    """Circuits and servers straight from the simulation, so that the labels cannot drift away from it."""
    s = open(f"{ROOT}/systems/building.gd").read(); num = r"[-\d.]+"
    c = {m[0]: (m[1], m[2], float(m[3])) for m in re.findall(r'"(\w+)": \["([^"]+)", "(MAIN|ESS|UPS)", (%s)\]' % num, s)}
    v = {m[0]: (m[1], m[2]) for m in re.findall(r'"(\w+)": \["([^"]+)", "(rack_[ab])", %s, %s\]' % (num, num), s)}
    assert len(c) >= 25 and len(v) == 11, (len(c), len(v)); return c, v
CIRCUITS, SERVERS = building_tables()


def g12(m):
    """Godot transform as [origin, x axis, y axis, z axis]."""
    o = [round(v, 5) + 0.0 for v in m.translation]; c = m.to_3x3().normalized()
    for i in range(3): o += [round(c[r][i], 5) + 0.0 for r in range(3)]
    return o


class Book:
    def __init__(s): s.controls, s.lamps, s.parts, s.things, s.panels, s.spots, s.boxes, s.frames, s.slots = {}, {}, {}, {}, {}, {}, [], {}, {}


class Panel:
    """What a drawing function gets: it writes into the one table."""
    def __init__(s, book, sc, id, m, floor, solo): s.book, s.sc, s.id, s.floor, s.solo = book, sc, id, floor, solo; s.controls, s.frames, s.slot = book.controls, book.frames, book.slots; book.panels[id] = {"at": g12(m), "floor": floor, "solo": solo}; s.frames[id] = m.copy()
    def names(s, board): return [v[0] for v in CIRCUITS.values() if v[1] == board]
    def _m(s, at): return s.sc.M() @ (at if isinstance(at, Matrix) else T(*at))
    def _entry(s, id, kind, at, label, opts, get): return {"panel": s.id, "kind": kind, "at": g12(s._m(at)), "label": label, "opts": opts, "get": get, "m": s._m(at), "floor": s.floor}
    def ctl(s, id, kind, at, label, opts, get, set_, hold=None, lit=None, behind=None, say=None, size=None):
        assert id not in s.book.controls, id; e = s._entry(id, kind, at, label, opts, get); e["set"] = set_
        for k, v in (("hold", hold), ("lit", lit), ("behind", behind), ("say", say), ("room", size)):
            if v is not None: e[k] = v
        s.book.controls[id] = e
    def lamp(s, id, kind, at, label, opts, get, tell=None, size=None, behind=None):
        assert id not in s.book.lamps, id; e = s._entry(id, kind, at, label, opts, get)
        for k, v in (("tell", tell), ("room", size), ("behind", behind)):
            if v is not None: e[k] = v
        s.book.lamps[id] = e
    def part(s, id, m, kind, o): assert id not in s.book.parts, id; s.book.parts[id] = {"panel": s.id, "group": s.sc.group, "kind": kind, "at": g12(s._m(m)), "m": s._m(m), "floor": s.floor, **o}
    def thing(s, id, kind, at, size, what, words=None, behind=None, key=None): s.book.things[id] = {"panel": s.id, "kind": kind, "at": g12(s._m(at)), "size": list(size), "what": what, "m": s._m(at), "floor": s.floor, **({"words": words} if words else {}), **({"behind": behind} if behind else {}), **({"key": key} if key else {})}
    def spot(s, id, m): s.book.spots[id] = g12(s._m(m))
    def solid(s, x0, y0, z0, x1, y1, z1): s.book.boxes.append([[round(abs(b - a), 4) for a, b in ((x0, x1), (y0, y1), (z0, z1))], g12(s._m(T((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))), s.id])


# ------------------------------------------------------------------ where every panel stands
R0 = T(0, RAD, 0); D = room.DIAG / math.sqrt(2)
def app(t, s):        # sloped front of the right wing of the radar console
    tl = math.degrees(math.atan2(.23, .80)); return T(.55, 0, -5.30) @ RY(-28) @ T(.62, 0, 5.30) @ T(t, 0, 0) @ T(0, .72 + s * math.cos(math.radians(tl)), -6.02 + .30 - s * math.sin(math.radians(tl))) @ RX(-tl)
PANELS = {
    # id: (transform, floor, drawing function, baked alone?)
    "room": (R0, RAD, room.shell, False), "door": (R0 @ T(3.986, 0, 2.826), RAD, room.door_leaf, True), "generator": (R0 @ T(-2.95, 0, 5.35) @ RY(90), RAD, room.generator, False),
    "switchboard": (R0 @ T(-.20, 0, 4.17), RAD, gear.switchboard, False), "distribution": (R0 @ T(1.27, 0, 4.19), RAD, lambda sc, b: gear.distribution(sc, b, CIRCUITS), False), "battery": (R0 @ T(2.25, 0, 4.185), RAD, gear.battery, False),
    "gen_panel": (R0 @ T(-2.038, 1.45, 4.565) @ RY(90), RAD, gear.gen_panel, False),
    "rack_a": (R0 @ T(-.72, 0, 6.91) @ RY(180), RAD, lambda sc, b: gear.racks(sc, b, "a", SERVERS, 0), False), "rack_b": (R0 @ T(-.10, 0, 6.91) @ RY(180), RAD, lambda sc, b: gear.racks(sc, b, "b", SERVERS, 5), False),
    "radio": (R0 @ T(.52, 0, 6.91) @ RY(180), RAD, gear.radio, False), "cooling": (R0 @ T(1.42, 0, 6.92) @ RY(180), RAD, gear.cooling, False), "bench": (R0 @ face(135) @ T(1.60, 0, -D + .004), RAD, gear.bench, False),
    "room_switch": (R0 @ T(5.10, 1.14, room.ZV + .001), RAD, lambda sc, b: b.ctl("room_light", "rocker", (0, 0, 0), "Lights", {"what": "Equipment room lights", "color": "white", "seed": 91}, "room.state.room_light", 'room.put("room_light", v)', lit='room.state.room_light and live("radar_lights")'), True),
    "fire_equipment": (R0 @ T(5.185, 1.44, room.ZV + .001), RAD, lambda sc, b: cabs.fire_point(sc, b, "fire_equipment", "equipment room"), True),
    "fire_radar": (R0 @ T(3.80, 1.40, 2.839) @ RY(180), RAD, lambda sc, b: cabs.fire_point(sc, b, "fire_radar", "radar room"), True), "fire_cab": (T(-1.51, CAB + 1.38, 2.7605) @ RY(180), CAB, lambda sc, b: cabs.fire_point(sc, b, "fire_cab", "cab"), True),
    "smoke_radar": (R0 @ T(1.6, 3.10, 1.2) @ RX(90), RAD, lambda sc, b: cabs.smoke(sc, b, "smoke_radar"), True), "smoke_cab": (T(1.7, CAB + 3.72, 1.7) @ RX(90), CAB, lambda sc, b: cabs.smoke(sc, b, "smoke_cab"), True),
    "lift_plate": (R0 @ T(-4.49, 1.10, 4.05) @ RY(180), RAD, cabs.lift_plate, True), "radio_app": (R0 @ app(-.04, .548), RAD, lambda sc, b: cabs.radio_box(sc, b, "APP", "Approach"), True),
    "light_desk": (cab(45, slope(-.12, .335)), CAB, cabs.light_desk, True), "alarm_panel": (cab(45, slope(.52, .31)), CAB, cabs.alarm_panel, True), "power_panel": (cab(45, slope(1.04, .335)), CAB, cabs.power_panel, True),
    "window_panel": (cab(45, slope(1.60, .335)), CAB, cabs.window_panel, True), "climate_panel": (cab(45, slope(2.11, .335)), CAB, cabs.climate_panel, True), "crash_box": (cab(45, T(-1.18, YE, -7.02)), CAB, cabs.crash_box, True),
    "radio_gnd": (cab(0, slope(-.49, .553)), CAB, lambda sc, b: cabs.radio_box(sc, b, "GND", "Ground"), True), "radio_twr": (cab(0, slope(2.285, .553)), CAB, lambda sc, b: cabs.radio_box(sc, b, "TWR", "Tower"), True), "radio_del": (cab(315, slope(.40, .553)), CAB, lambda sc, b: cabs.radio_box(sc, b, "DEL", "Delivery"), True),
    "kettle_pod": (cab(135, T(1.82, .90, -6.86)), CAB, cabs.kettle_pod, True), "tap": (cab(135, T(.775, .90, -7.12)), CAB, cabs.tap, True), "microwave": (cab(135, T(-1.75, .90, -6.94)), CAB, cabs.microwave, True),
    "fridge": (cab(135, T(-1.4719, .10, -6.62)), CAB, lambda sc, b: cabs.fridge(sc, b, .6095), True), "music": (cab(90, T(.70, .735, -6.98)), CAB, cabs.wall_radio, True), "door_release": (T(-.62, CAB + 1.20, 7.18) @ RY(180), CAB, cabs.door_release, True),
}

# grey value of each material while the light bounces about
ALBEDO = {"block": .55, "block_low": .22, "skirt": .06, "tile": .35, "tile_perf": .25, "mat": .05, "soffit": .60, "foam": .06, "concrete": .35, "paint_grey": .45, "paint_white": .75, "paint_dark": .05, "paint_black": .03, "paint_green": .12, "paint_blue": .12, "server_black": .03, "server_grey": .25, "metal_light": .5, "zinc": .45, "metal_dark": .05, "rubber": .03, "slot": .01, "print": .7, "print_gloss": .7, "lamp": .8, "oak": .3, "plastic_black": .03, "foil": .55, "sky": .8, "emerg": .8, "cable_black": .03}
EMISSIVE = ("lamp", "sky", "emerg", "exit", "leds", "mimic", "led_green")

def lights():
    W = lambda x, y, z: (x, RAD + y, z)
    g = [{"kind": "area", "at": W(x, room.CEIL - .095, z), "size": (.07, 1.18), "power": 40, "to": (0, -1, .0001)} for x, z in room.BATTENS] + [{"kind": "point", "at": W(-3.0, room.CEIL - .16, 4.75), "size": .08, "power": 9}, {"kind": "area", "at": tuple((PANELS["bench"][0] @ T(0, 1.885, .075)).translation), "size": (.80, .06), "power": 5, "to": (0, -1, 0)}]
    lv = R0 @ T(-3.685, 1.75, 6.115) @ RY(135) @ T(0, 0, .10); r = [{"kind": "area", "at": tuple(lv.translation), "size": (1.0, .92), "power": 100, "to": tuple(lv.to_3x3() @ Vector((0, -.15, 1)))}]
    b = [{"kind": "spot", "at": W(4.45 + s * .13, 2.60, 3.04), "size": .035, "deg": 100, "power": 60, "to": (s * .55, -.62, .85)} for s in (-1, 1)]
    return {"r": r, "g": g, "b": b}


def tower_light():
    """Baked light on the consoles and walls of the existing tower: (positions, normals, light)."""
    try: d = open(f"{ROOT}/assets/tower/tower.glb", "rb").read()
    except OSError: return None
    n = struct.unpack("<I", d[12:16])[0]; j = json.loads(d[20:20 + n]); B = d[28 + n:]; P, N, C = [], [], []
    def acc(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; t = {5126: np.float32, 5123: np.uint16, 5121: np.uint8}[a["componentType"]]; k = {"VEC2": 2, "VEC3": 3, "VEC4": 4, "SCALAR": 1}[a["type"]]; x = np.frombuffer(B, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k).astype(np.float32); return x / (65535 if t is np.uint16 else 255 if t is np.uint8 else 1) if a.get("normalized") else x
    for nd in j["nodes"]:
        q = nd.get("name", "").split("__")
        if "mesh" not in nd or q[0].startswith("dyn") or q[0] in ("ext", "glass"): continue
        for p in j["meshes"][nd["mesh"]]["primitives"]:
            a = p["attributes"]
            if "COLOR_0" in a: P.append(acc(a["POSITION"])); N.append(acc(a["NORMAL"])); C.append(acc(a["COLOR_0"])[:, :3])
    return np.concatenate(P), np.concatenate(N), np.concatenate(C)

def linear(c): return np.stack([2 * np.clip(c[:, 0], 0, 1) ** 1.5, 5 * np.clip(c[:, 1], 0, 1) ** 2, 3 * np.clip(c[:, 2], 0, 1) ** 2], 1)      # the same curve as the shaders

def sampler(P, N, C):
    from scipy.spatial import cKDTree
    t = cKDTree(P); L = linear(C)
    def f(m, reach=.35):
        p = np.array(m.translation); z = np.array((m.to_3x3() @ Vector((0, 0, 1))).normalized()); i = np.array(t.query_ball_point(p, reach), dtype=int)
        if len(i): i = i[(N[i] @ z > .75) & (L[i].sum(1) > .02)]
        if len(i) < 3: return None
        w = np.exp(-(np.linalg.norm(P[i] - p, axis=1) / (reach * .5)) ** 2); return (L[i] * w[:, None]).sum(0) / w.sum()
    return f


# ------------------------------------------------------------------ the table as a script
def script(t):
    """Python spelling to class Expression: that one has no "a if c else b", so it becomes room.pick(c, a, b)."""
    import ast
    class Pick(ast.NodeTransformer):
        def visit_IfExp(s, n): s.generic_visit(n); return ast.Call(ast.Attribute(ast.Name("room"), "pick"), [n.test, n.body, n.orelse], [])
    if not t: return t
    u = ast.unparse(Pick().visit(ast.parse(t.replace('&"', '"'), mode="eval"))); return re.sub(r"'([^'\"]*)'", r'"\1"', u)

def gd(v):
    if isinstance(v, bool): return "true" if v else "false"
    if isinstance(v, str): return v if v.startswith("Vector2(") else '"%s"' % v.replace("\\", "\\\\").replace('"', '\\"')
    if isinstance(v, (list, tuple)): return "[" + ", ".join(gd(x) for x in v) + "]"
    if isinstance(v, dict): return "{" + ", ".join("%s: %s" % (gd(k), gd(x)) for k, x in v.items()) + "}"
    if isinstance(v, float): return repr(round(v, 5))
    return repr(v)

CUTS = [   # what tools/make_tower.py has to leave open for the door (metres from Airport.TOWER_POS)
    ("wall under the flight, z 2.84 to 2.90", [3.97, 45.5, 2.84], [4.93, 47.62, 2.90]), ("rubber skirting on that wall", [3.90, 45.5, 2.80], [5.00, 45.62, 2.90]), ("partition at z 4.05: ends at x 2.95, everything east of it goes", [2.95, 45.5, 4.05], [6.30, 48.60, 4.15])]
BOXES_NEW = [   # colliders that replace [7.36, 4.65, 0.06] at x 2.72 and [12.8, 4.65, 0.1] at z 4.1 in TowerLayout.BOXES
    ([4.93, 4.65, .06], [1.505, 47.625, 2.87]), ([1.47, 4.65, .06], [5.665, 47.625, 2.87]), ([.96, 2.33, .06], [4.45, 48.785, 2.87]), ([9.35, 4.65, .1], [-1.725, 47.625, 4.1])]

def write_table(book):
    f = open(f"{ROOT}/systems/room/places.gd", "w"); w = lambda *a: print(*a, file=f); skip = ("m",)
    w("class_name SystemPlaces\nextends RefCounted")
    w("## GENERATED by tools/make_plant.py, do not edit. Every switch, lamp and movable thing: where it is and what it is connected to.")
    w("## Positions are relative to Airport.TOWER_POS; a transform is [origin, x axis, y axis, z axis] as 12 numbers. The front of a control looks along its z axis.")
    w("## get / set / hold / lit / say / tell are expressions run on the Building (class Expression). They also know: v = the new value, room = the SystemRoom, game = Game.")
    w("## behind = the door (PARTS) that must be open first. level = baked light that arrives there: daylight, ceiling lamps, emergency or desk lamps. floor = height of the floor one stands on.")
    w("\nconst TOTAL := {\"controls\": %d, \"lamps\": %d, \"parts\": %d, \"things\": %d}" % (len(book.controls), len(book.lamps), len(book.parts), len(book.things)))
    for name, d, doc in (("PANELS", book.panels, "one scene each: assets/plant/<id>.glb"), ("CONTROLS", book.controls, "made with Hw.make(kind, opts)"), ("LAMPS", book.lamps, "made with HwLamp.make(kind, opts)"), ("PARTS", book.parts, "pieces of a panel that move: doors, drawers, fans, things to carry"), ("THINGS", book.things, "places one can touch without a switch of their own")):
        w("\n## %s\nconst %s := {" % (doc, name))
        for k, e in d.items(): w("\t%s: %s," % (gd(k), gd({a: script(b) if name in ("CONTROLS", "LAMPS") and a in ("get", "set", "hold", "lit", "say", "tell") else b for a, b in e.items() if a not in skip})))
        w("}")
    w("\n## Alarm windows: id -> alarms of the Building (or of the SystemRoom: fire, door) that light it.\nconst ALARM_WINDOWS := {")
    for id, lines, col, al in cabs.WINDOWS: w("\t%s: {\"color\": %s, \"alarms\": %s}," % (gd(id), gd(col), gd(al)))
    w("}\n\n## Number of each server in the lights shader (systems/room/leds.gdshader); 12 to 16 are the receivers in the radio rack.\nconst SLOTS := %s" % gd(book.slots)); w("\n## Marked places without anything of their own.\nconst SPOTS := {")
    for k, m in book.spots.items(): w("\t%s: %s," % (gd(k), gd(m)))
    w("}\n\n## Colliders of the room: [size, transform, panel].\nconst BOXES := [")
    for b in book.boxes: w("\t%s," % gd(b))
    w("]\n\n## What the tower model must leave open: [what, corner, opposite corner].\nconst CUTS := [")
    for c in CUTS: w("\t%s," % gd(list(c)))
    w("]\n## Colliders for the tower instead of its two long walls: [size, middle].\nconst TOWER_BOXES := [")
    for c in BOXES_NEW: w("\t%s," % gd(list(c)))
    w("]\n\nstatic func xf(a: Array) -> Transform3D:\n\treturn Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))"); f.close()


def main():
    t0 = time.time(); bpy.ops.wm.read_factory_settings(use_empty=True); os.makedirs(OUT, exist_ok=True); sc = Kit(); book = Book()
    for id, (m, floor, fn, solo) in PANELS.items():
        sc.group = id; TESS[0] = .12 if not solo else .10; b = Panel(book, sc, id, m, floor, solo); sc.push(m)
        fn(sc, b); sc.pop()
        assert len(sc.stack) == 1, id
    print("modelled in %.0f s: %d controls, %d lamps, %d parts" % (time.time() - t0, len(book.controls), len(book.lamps), len(book.parts)), flush=True)
    ATLAS.pack(sc, f"{OUT}/atlas.png")
    solo = {g for g, _ in sc.groups if "-" in g or PANELS[g][3]}; obs = build_objects(sc); res = None
    print("objects", len(obs), "triangles", tri_count(obs), flush=True)
    if not FAST:
        S_ = int(os.environ.get("SAMPLES", "160")); res = bake(obs, book.frames, lights(), S_, ALBEDO, solo)
        denoise(obs, res, {"block": .16, "block_low": .16, "tile": .18, "soffit": .25, "foam": .2, "concrete": .2, "paint_grey": .07, "paint_white": .07, "paint_dark": .05})
        # one scale for each kind of light, so that a bright spot in the room is as bright as a bright spot in the tower
        floor = np.concatenate([res[obs["room__" + k]] for k in ("tile", "block", "block_low")])
        for c, want in enumerate((.10, .20, .16)):
            q = np.percentile(floor[:, c], 90 if c else 99); print("light", "rgb"[c], "scale", round(want / max(q, 1e-6), 4))
            for n, o in obs.items():
                if n.split("__")[0] not in solo: res[o][:, c] *= want / max(q, 1e-6)
        for n, o in obs.items():
            if n.split("__")[1] in EMISSIVE: res[o][:] = np.maximum(res[o], .15)
        P, N, C = [], [], []
        for n, o in obs.items():
            if n.split("__")[0] in solo or n.split("__")[1] in EMISSIVE + ("glass",): continue
            me = o.data; k = len(me.loops); vi = np.empty(k, np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]; nn = np.empty(k * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
            P.append(np.stack([co[:, 0], co[:, 2], -co[:, 1]], 1)); N.append(np.stack([nn[:, 0], nn[:, 2], -nn[:, 1]], 1)); C.append(np.sqrt(np.clip(res[o], 0, 1)))
        own = sampler(np.concatenate(P), np.concatenate(N), np.concatenate(C)); tl = tower_light(); tow = sampler(*tl) if tl else None
        for d in (book.controls, book.lamps, book.parts, book.things):
            for k, e in d.items(): 
                inside = not book.panels[e["panel"]]["solo"] or e["panel"] in ("door", "room_switch", "fire_equipment"); f = own if inside else tow; l = f(e["m"]) if f else None
                if l is None and f: l = f(e["m"], 1.0)
                e["level"] = [round(float(x), 4) for x in (l if l is not None else (.35, .40, .15))]
        for k, e in book.panels.items():
            if e["solo"]:
                m = PANELS[k][0]; f = own if k in ("door", "room_switch", "fire_equipment") else tow; l = f(m, .45) if f else None; l = l if l is not None else (f(m, 1.2) if f else None); e["level"] = [round(float(x), 4) for x in (l if l is not None else (.35, .40, .15))]
    finish(sc, obs, book.frames, res, ONLY); write_table(book)
    print("done in %.0f s" % (time.time() - t0))

if __name__ == "__main__": main()
