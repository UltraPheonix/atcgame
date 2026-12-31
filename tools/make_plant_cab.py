"""The panels in the cab and the radar room: every one a separate scene with its own frame. See tools/make_plant.py."""
from make_plant_kit import *

SL = 26.0; YL = 0.68; DF = 6.15; DS = 6.40; SLEN = 0.62; YE = YL + SLEN * math.sin(math.radians(SL)); CAB = 50.0; RAD = 45.5       # the consoles of tools/make_tower.py
def slope(t, s): return T(t, YL + s * math.sin(math.radians(SL)), -(DS + s * math.cos(math.radians(SL)))) @ RX(-(90 - SL))
def cab(h, m): return T(0, CAB, 0) @ face(h) @ m
INK = (30, 32, 36); CREAM = (226, 224, 214); DARK = (30, 32, 35)


def dzus(sc, m):
    """Quarter-turn fastener, as on every real console insert."""
    with sc.at(m): sc.lathe([(.0066, 0), (.0066, .0012), (.0050, .0022), (0, .0022)], "steel", RX(90), 18, tess=0); sc.box((.0088, .0016, .0004), "slot", T(0, 0, .0022) @ RZ(random.Random(str(m.translation)).uniform(-70, 70)), 0, tess=0)

def insert(sc, w, h, z=.016, mat="panel"):
    """Console insert lying on the desk: rubber seal, bevelled plate, four fasteners. The top is at z."""
    sc.rbox((w + .008, h + .008, .005), .007, "rubber", T(0, 0, .0025), .001, tess=0, wear=0); sc.rbox((w, h, z - .002), .006, mat, T(0, 0, (z + .002) / 2), .0025, tess=.12)
    for sx in (-1, 1):
        for sy in (-1, 1): dzus(sc, T(sx * (w / 2 - .013), sy * (h / 2 - .013), z))
    return z

def line(sc, x0, x1, y, z): sc.box((x1 - x0, .0010, .0003), "ivory", T((x0 + x1) / 2, y, z + .00015), 0, tess=0, wear=0)
def legend(sc, x, y, z, t, size=.0085, c=CREAM, w=None, font="b"):
    w_ = w or ATLAS.width(t, font, size) + .004; sc.print_(w_, size * 1.5, lambda p: (p.fill(DARK), p.text(p.w / 2, p.h / 2, t, size, c, font, "mm")), T(x, y, z + .0004), "engrave", 5000)


def light_desk(sc, b):
    W, H = .62, .45; z = insert(sc, W, H); sc.plate("AIRFIELD LIGHTS BY HAND", T(0, H / 2 - .022, z), .0100, "black")
    for sx, pair, t in ((-1, "09L/27R", "RUNWAY 09L / 27R"), (1, "09R/27L", "RUNWAY 09R / 27L")):
        k = "n" if sx < 0 else "s"
        def strip(p, t=t):       # a small runway with its lights
            p.fill(DARK); y = p.h * .66; p.rect(.030, y - .0045, p.w - .030, y + .0045, (74, 78, 84)); [p.line([(.036 + i * .0105, y), (.041 + i * .0105, y)], (214, 214, 206), .0009) for i in range(int((p.w - .072) / .0105))]
            for s_ in (-1, 1): [p.dot(.034 + i * (p.w - .068) / 11, y + s_ * .0068, .0010, (246, 240, 214)) for i in range(12)]; [p.dot(p.w / 2 + s_ * (p.w / 2 - .024 + j * .0048), y, .0011, (240, 170, 60)) for j in range(5)]
            p.text(p.w / 2, p.h * .24, t, .0092, CREAM, "b", "mm")
        sc.print_(.20, .042, strip, T(sx * .190, .150, z + .0004), "engrave", 5000)
        b.ctl("edge_" + k, "rotary", (sx * .190 - .048, .072, z), "Edge lights", {"positions": ["0", "1", "2", "3", "4", "5"], "values": [0, 1, 2, 3, 4, 5], "what": "Edge lights of runway %s, step" % pair, "seed": 101 + (sx > 0)}, 'room.light("rwy", "%s")' % pair, 'room.set_light("rwy", v, "%s")' % pair)
        b.ctl("approach_" + k, "rotary", (sx * .190 + .048, .072, z), "Approach", {"positions": ["0", "1", "2", "3", "4", "5"], "values": [0, 1, 2, 3, 4, 5], "what": "Approach lights of runway %s, step" % pair, "seed": 103 + (sx > 0)}, 'room.light("als", "%s")' % pair, 'room.set_light("als", v, "%s")' % pair)
        b.lamp("field_" + k, "pilot", (sx * .058, .080, z), "Power", {"color": "green"}, 'airfield_light("%s")' % pair, tell='"Runway %s: " + room.light_words("%s")' % (pair, pair))
    line(sc, -W / 2 + .03, W / 2 - .03, .008, z)
    b.ctl("stopbars", "toggle", (-.255, -.050, z), "Stop bars", {"what": "Red stop bars at the runway", "color": "red", "seed": 105}, 'room.light("stopbars")', 'room.set_light("stopbars", v)')
    b.ctl("rabbit", "toggle", (-.200, -.050, z), "Flashers", {"what": "Running flashes on the approach lights", "seed": 106}, 'room.light("rabbit")', 'room.set_light("rabbit", v)')
    b.ctl("beacon", "toggle", (-.145, -.050, z), "Beacon", {"what": "Airport beacon", "seed": 107}, 'room.light("beacon")', 'room.set_light("beacon", v)')
    b.ctl("taxi", "rotary", (-.060, -.055, z), "Taxiways", {"positions": ["0", "1", "2", "3", "4", "5"], "values": [0, 1, 2, 3, 4, 5], "what": "Taxiway lights, step", "seed": 108}, 'room.light("twy")', 'room.set_light("twy", v)')
    b.ctl("lights_auto", "button", (.040, -.050, z), "Automatic", {"what": "Automatic lights", "color": "green", "action": "let the computer set all steps", "seed": 109}, "", 'room.set_light("auto", true)', lit='room.light("auto")')
    # guarded, inside its own hazard border
    sc.print_(.180, .118, lambda p: (p.fill((226, 176, 30)), [p.poly([(x, 0), (x + .010, 0), (x + .010 - p.h, p.h), (x - p.h, p.h)], (24, 24, 26)) for x in [i * .020 for i in range(16)]], p.rect(.008, .008, p.w - .008, p.h - .008, DARK), p.text(.076, .030, "ALL LIGHTS", .0110, (240, 190, 60), "b", "lm"), p.text(.076, .046, "FULL", .0160, (240, 190, 60), "b", "lm"), p.text(.076, .070, "For a pilot in", .0084, CREAM, "r", "lm"), p.text(.076, .081, "trouble who can", .0084, CREAM, "r", "lm"), p.text(.076, .092, "not see the runway", .0084, CREAM, "r", "lm")), T(.202, -.052, z + .0004), "engrave", 5000)
    b.ctl("all_full", "toggle_guard", (.152, -.052, z), "", {"what": "All lights full", "plate": True, "color": "red", "positions": ["Normal", "Full"], "seed": 110}, "room.all_full", "room.set_all_full(v)")
    sc.print_(.56, .062, lambda p: (p.fill(DARK), p.text(.004, .012, "STEP", .0092, (240, 190, 60), "b", "lm"), [p.text(.052 + i * .102, .012, a, .0092, (240, 190, 60), "b", "lm") or p.text(.052 + i * .102, .028, c, .0084, CREAM, "r", "lm") for i, (a, c) in enumerate((("1", "clear night"), ("2", "a little haze"), ("3", "dusk, rain"), ("4", "poor view"), ("5", "fog, low sun")))], p.text(.004, .049, "Too bright blinds a pilot close to the ground. The touchscreen and these knobs always show the same.", .0080, (170, 170, 164), "r", "lm")), T(0, -.172, z + .0004), "engrave", 4200)


WINDOWS = [   # id, two lines, lamp colour, alarms that light it: ids of Building, of the machine rooms (systems/machines) and of the room itself
    ("mains", ["Mains", "failed"], "red", ["mains", "lines"]), ("generator", ["Generator", "check"], "amber", ["gen_fail", "gen_on", "gen2_fail", "gen2_on"]), ("battery", ["On", "battery"], "amber", ["battery", "battery_low", "strings"]), ("fuel", ["Fuel", "low"], "amber", ["fuel", "fuel2", "fuel_store"]),
    ("shed", ["Lights", "shed"], "amber", ["shed"]), ("breaker", ["Breaker", "tripped"], "amber", ["breaker"]), ("heat", ["Room", "too hot"], "red", ["rack_hot"]), ("machines", ["Machines", "check"], "amber", ["chillers", "water", "cooling_unit", "transformer"]),
    ("server", ["Computer", "stopped"], "amber", ["server", "recorder", "cards"]), ("network", ["Network", "down"], "red", ["network", "fibre"]), ("screens", ["Screens", "cameras"], "amber", ["display", "cameras", "cams"]), ("radio", ["Radio", "failed"], "red", ["radio", "transmitters", "aerials"]),
    ("radar", ["Radar", "or wind"], "amber", ["radar_drive", "radar_tx", "masts", "cloud"]), ("runway_lights", ["Runway", "lights off"], "red", ["runway_lights"]), ("fire", ["Fire", ""], "red", ["fire", "smoke", "fire_pump"]), ("door", ["Door", "open"], "white", ["door", "doors"])]

def alarm_panel(sc, b):
    """A wedge standing on the console: 60 degrees up, so that it can be read from every chair."""
    W, L, A = .565, .345, 34.0; ca, sa = math.cos(math.radians(A)), math.sin(math.radians(A)); y0 = -.165; z0 = .018
    poly = [(0, y0 - .006), (z0, y0), (z0 + L * sa, y0 + L * ca), (z0 + L * sa - .012, y0 + L * ca + .016), (.0, .215)]       # (z, y) of the side
    sc.rbox((W + .012, .392, .004), .008, "rubber", T(0, .022, .002), .001, tess=0, wear=0); sc.prism(poly, W, "panel", RY(90) @ S(-1, 1, -1), .005, tess=.12)
    with sc.at(T(0, y0, z0) @ RX(A) @ T(0, L / 2, 0)):
        Z = .0002; sc.rbox((W - .024, L - .022, .004), .006, "plastic_black", T(0, 0, .0010), .0015, tess=.1); Z = .0030
        [dzus(sc, T(sx * (W / 2 - .022), sy * (L / 2 - .021), Z)) for sx in (-1, 1) for sy in (-1, 1)]
        legend(sc, -.115, L / 2 - .030, Z, "TOWER ALARMS", .0125, w=.24); legend(sc, .150, L / 2 - .030, Z, "point at a window to read what to do", .0074, (170, 170, 164), .19, "r")
        for i, (id, lines, col, al) in enumerate(WINDOWS):
            x, y = -.183 + (i % 4) * .122, .0990 - (i // 4) * .0535; frame(sc, .110, .048, .005, .010, "metal_dark", T(x, y, Z), .003, .005, .0012, back=False, tess=0)
            b.lamp("alarm_" + id, "tile", (x, y, Z), " ".join(lines).strip(), {"lines": lines if lines[1] else [lines[0]], "w": .108, "h": .046, "color": col}, 'room.window("%s")' % id, tell='room.window_words("%s")' % id, size=(.108, .046))
        b.ctl("acknowledge", "button", (-.183, -.122, Z), "Acknowledge", {"what": "Acknowledge", "color": "amber", "action": "silence the horn and stop the blinking", "seed": 121}, "", "room.acknowledge()", lit="room.unacknowledged()")
        b.ctl("lamp_test", "button", (-.110, -.122, Z), "Lamp test", {"what": "Lamp test", "color": "white", "action": "light every lamp for three seconds", "seed": 122}, "", "press_lamp_test()", lit="lamp_test > 0.0")
        sc.print_(.30, .050, lambda p: (p.fill(DARK), [p.text(.004, .010 + i * .0148, t, .0088, CREAM, "r", "lm") for i, t in enumerate(("Blinking: new, nobody has seen it yet.", "Steady: seen, but still there.", "Dark: all is well."))]), T(.078, -.122, Z + .0004), "engrave", 4400)


def power_panel(sc, b):
    W, H = .42, .45; z = insert(sc, W, H); sc.plate("POWER", T(0, H / 2 - .022, z), .0100, "black"); legend(sc, 0, .172, z, "generator and batteries, downstairs", .0076, (170, 170, 164), None, "r")
    b.ctl("gen_start", "toggle_guard", (-.150, .092, z), "Start", {"what": "Generator start", "color": "red", "positions": ["Auto", "Run"], "seed": 131}, 'gen_mode == "RUN"', "room.cab_generator(v)")
    b.lamp("cab_gen_running", "pilot", (-.0885, .092, z), "Running", {"color": "green"}, "room.gen_word()"); b.lamp("cab_gen_failed", "pilot", (-.0285, .092, z), "Failed", {"color": "red"}, '"red blink" if gen == 5 else "off"', tell='"The generator did not start. Go downstairs, turn its key to OFF, press Reset, then turn it to RUN" if gen == 5 else "The generator has not failed"')
    b.lamp("cab_mains", "pilot", (.0315, .092, z), "Mains", {"color": "white"}, "mains_volts > 340.0"); b.lamp("cab_volts", "gauge", (.128, .085, z), "Volts", {"min": 0, "max": 500, "unit": "V", "marks": 6, "zones": [[380, 420, "green"]], "size": .110}, "gen_volts if on_gen else mains_volts", tell='"The tower gets " + room.text("supply_volts")')
    line(sc, -W / 2 + .03, W / 2 - .03, .020, z)
    b.ctl("emergency_lights", "rotary", (-.130, -.050, z), "Emergency lights", {"positions": ["Off", "Auto", "On"], "values": ["OFF", "AUTO", "ON"], "what": "Emergency lights on the stairs", "seed": 132}, "knobs.emergency_lights", 'set_knob("emergency_lights", v)')
    b.lamp("cab_battery", "pilot", (-.048, -.045, z), "Battery", {"color": "amber"}, '"amber blink" if on_battery() else "off"', tell='room.battery_words()'); sc.rbox((.150, .060, .003), .004, "slot", T(.090, -.040, z + .0008), .001, tess=0)
    b.lamp("cab_minutes", "seven", (.090, -.040, z + .0024), "Minutes left", {"digits": 3, "size": .026, "color": "amber"}, "minf(ups_minutes(), 999.0) if ups_on else 0.0", tell="room.battery_words()", size=(.13, .055)); legend(sc, .090, -.082, z, "BATTERY MINUTES", .0080)
    sc.print_(.36, .066, lambda p: (p.fill(DARK), [p.text(p.w / 2, .013 + i * .0165, t, .0088, CREAM if i else (240, 190, 60), "b" if i == 0 else "r", "mm") for i, t in enumerate(("MAINS GONE?", "Wait 15 seconds. The generator starts by itself.", "No green lamp then? Lift the cover, press Start.", ))]), T(0, -.165, z + .0004), "engrave", 4400)


def window_panel(sc, b):
    W, H = .58, .45; z = insert(sc, W, H); sc.plate("WINDOWS", T(0, H / 2 - .022, z), .0100, "black")
    b.ctl("wipers", "rotary", (-.215, .105, z), "Wipers", {"positions": ["Off", "Slow", "Fast"], "values": [0, 1, 2], "what": "Wipers", "seed": 141}, "int(knobs.wipers)", 'set_knob("wipers", v)')
    b.ctl("washer", "button", (-.125, .100, z), "Washer", {"what": "Window washer", "color": "blue", "action": "spray water on the glass", "seed": 142}, "", 'room.push("washer")', lit='room.state.washer')
    b.ctl("glass_heat", "button_latch", (-.050, .100, z), "Heating", {"what": "Window heating", "color": "amber", "seed": 143}, "knobs.glass_heat", 'set_knob("glass_heat", v)', lit='knobs.glass_heat and live("glass_heat")')
    b.lamp("fogged", "pilot", (.010, .100, z), "Fogged", {"color": "white"}, "fog_glass > 0.25", tell='"The glass is fogging up. Switch the window heating on" if fog_glass > 0.25 else "The glass is clear"')
    def shade(p):
        p.fill(DARK); p.rrect(.002, .002, p.w - .002, p.h - .002, .006, None, (120, 122, 124), .0010); p.text(p.w / 2, .013, "ALL SUN SHADES", .0088, CREAM, "b", "mm")
    sc.print_(.200, .125, shade, T(.165, .092, z + .0004), "engrave", 4600)
    for x, id, t, v in ((.103, "shades_up", "Up", 1), (.165, "shades_stop", "Stop", 0), (.227, "shades_down", "Down", -1)): b.ctl(id, "button", (x, .078, z), t, {"what": "Sun shades " + t.lower(), "color": "white" if v else "red", "action": {1: "raise all of them", 0: "stop them where they are", -1: "lower all of them"}[v], "seed": 144 + v}, "", "room.move_shades(%d)" % v, lit="room.state.shades_way == %d and room.state.shades_way != 0" % v)
    line(sc, -W / 2 + .03, W / 2 - .03, .010, z)
    def card(p):
        p.fill(DARK)
        for i, (a, t) in enumerate((("WIPERS", "only for the three windows that face the runways"), ("WASHER", "a short press is enough; the wipers follow by themselves"), ("HEATING", "keeps the glass clear on cold, wet nights; takes about 20 seconds"), ("SHADES", "against low sun; they need the breaker \"Sun shades\""))): y = .014 + i * .0245; p.text(.004, y, a, .0090, (240, 190, 60), "b", "lm"); p.text(.078, y, t, .0084, CREAM, "r", "lm")
    sc.print_(.52, .105, card, T(0, -.065, z + .0004), "engrave", 4400)
    sc.print_(.21, .030, lambda p: (p.fill((238, 224, 160)), p.hand(.006, .006, "DON'T WIPE DRY GLASS!", .0110, (150, 40, 34), .0010, 4)), T(-.13, -.165, z + .0008) @ RZ(-1.4), "print", 4200, .003)


def climate_panel(sc, b):
    W, H = .33, .45; z = insert(sc, W, H); sc.plate("CAB AIR", T(0, H / 2 - .022, z), .0100, "black")
    b.lamp("cab_temp", "gauge", (-.085, .095, z), "Cab", {"min": 0, "max": 40, "unit": "C", "marks": 5, "zones": [[19, 24, "green"]], "size": .120, "damping": .9}, "cab_temp", tell='"It is %.0f degrees in the cab" % cab_temp')
    b.ctl("cab_temp_set", "knob", (.045, .095, z), "Temperature", {"what": "Cab temperature", "min": 16, "max": 28, "step": 1, "unit": " degrees", "marks": 7, "seed": 151}, "knobs.cab_temp", 'set_knob("cab_temp", v)')
    b.lamp("air_on", "pilot", (.120, .100, z), "Air on", {"color": "green"}, 'live("hvac_cab")', tell='"The air conditioning is running" if live("hvac_cab") else "The air conditioning has no power"')
    line(sc, -W / 2 + .03, W / 2 - .03, .010, z)
    for i in range(14): sc.prism([(0, 0), (.006, -.0008), (.006, -.0020), (0, .0045)], .24, "panel", T(0, -.045 - i * .0095, z) @ RY(-90), 0, tess=0); sc.box((.24, .0030, .0012), "slot", T(0, -.0475 - i * .0095, z + .0002), 0, tess=0)
    legend(sc, 0, -.195, z, "Slow: the room needs minutes, not seconds", .0076, (170, 170, 164), None, "r")


def crash_box(sc, b):
    """Red box on the ledge behind the red telephone, with a clear cover over the button."""
    W, H, D = .150, .150, .095; k = dict(tess=0); poly = [(-.050, 0), (.050, 0), (.050, .030), (.014, H), (-.050, H)]
    sc.prism(poly, W, "red", RY(90) @ S(-1, 1, -1), .005, **k); a = math.degrees(math.atan2(.036, H - .030)); m = T(0, .030, .050) @ RX(-a) @ T(0, .064, 0)
    with sc.at(m):
        sc.print_(.138, .104, lambda p: (p.fill((226, 176, 30)), [p.poly([(x, 0), (x + .010, 0), (x + .010 - p.h, p.h), (x - p.h, p.h)], (24, 24, 26)) for x in [i * .020 for i in range(13)]], p.rect(.007, .007, p.w - .007, p.h - .007, (150, 26, 22))), T(0, -.002, .0003), "print", 4200)
        b.ctl("crash_alarm", "mushroom", (0, -.004, .0006), "Crash alarm", {"what": "Crash alarm", "color": "red", "seed": 161}, "room.state.crash", "room.set_crash(v)", behind="crash_cover", say="room.crash_words()")
        keep = sc.group; sc.group = keep + "-cover"; mc = T(0, .054, .004); b.frames[sc.group] = sc.M() @ mc; b.part("crash_cover", mc, "cover", {"open": -115.0, "axis": "x", "size": [.112, .112, .060], "offset": [0, -.054, .032], "words": ["Lift the cover of the crash alarm", "Close the cover"], "time": .22, "back": 9.0})
        with sc.at(mc):
            for a_, b_ in (((-.052, -.108, .052), (.052, 0, .0545)), ((-.052, -.108, .0), (-.0495, 0, .052)), ((.0495, -.108, .0), (.052, 0, .052)), ((-.052, -.108, 0), (.052, -.1055, .052))): sc.boxa(a_, b_, "acrylic", .0006, wear=0, **k)
            sc.cyl(.004, .112, "steel", RZ(90), 12, .0006, **k); sc.boxa((-.018, -.116, .044), (.018, -.106, .056), "red", .002, **k); sc.print_(.094, .013, lambda p: (p.fill((236, 234, 226)), p.text(p.w / 2, p.h / 2, "LIFT, THEN PUSH", .0085, (150, 26, 22), "b", "mm")), T(0, -.012, .0549), "print", 4600)
        sc.group = keep
    sc.plate("AIRCRAFT CRASH", T(0, .015, .0502), .0100, "white", w=.13, screws=False)


def radio_box(sc, b, pos, name, z=.015):
    """Beside every voice panel: main or standby, volume, headset or speaker, and a lamp while you transmit."""
    W, H = .390, .134; z = insert(sc, W, H, z); p_ = pos.lower(); P = '&"%s"' % pos
    b.ctl("radio_" + p_, "toggle_guard", (-.143, -.001, z), "Standby", {"what": name + " radio", "positions": ["Main", "Standby"], "values": ["MAIN", "STANDBY"], "color": "amber", "seed": 170 + ord(p_[0])}, 'radio_sel[%s]' % P, 'set_radio(%s, v)' % P)
    b.lamp("radio_ok_" + p_, "pilot", (-.079, 0, z), "Radio", {"color": "green"}, 'room.radio_lamp(%s)' % P, tell='room.radio_words(%s)' % P)
    b.ctl("volume_" + p_, "knob", (-.001, -.001, z), "Volume", {"what": name + " volume", "min": 0, "max": 10, "step": 1, "marks": 6, "seed": 171 + ord(p_[0])}, 'room.state.volume_%s' % p_, 'room.put("volume_%s", v)' % p_)
    b.ctl("speaker_" + p_, "rocker", (.076, 0, z), "Speaker", {"what": name + " speaker", "positions": ["Headset", "Speaker"], "values": [False, True], "color": "green", "seed": 172 + ord(p_[0])}, 'room.state.speaker_%s' % p_, 'room.put("speaker_%s", v)' % p_)
    b.lamp("on_air_" + p_, "pilot", (.141, 0, z), "On air", {"color": "red"}, 'room.on_air(%s)' % P, tell='room.on_air_words(%s)' % P)


def fire_point(sc, b, id, where):
    """Break-glass point with its bell and a small sign, on a wall."""
    k = dict(tess=0)
    b.ctl(id, "call_point", (0, 0, 0), "", {"what": "Fire alarm", "color": "red", "seed": 180 + len(where)}, 'room.state.fire == "%s"' % id, 'room.set_fire("%s", v)' % id, say="room.fire_words()")
    sc.print_(.094, .034, lambda p: (p.fill((176, 30, 24)), p.text(p.w / 2, .011, "FIRE", .0125, (244, 240, 232), "b", "mm"), p.text(p.w / 2, .025, "press the glass", .0085, (244, 240, 232), "r", "mm")), T(0, .072, .0008), "print", 4200)
    with sc.at(T(0, .235, 0)):       # bell
        sc.cyl(.030, .022, "metal_dark", T(0, 0, .011) @ RX(90), 24, .003, **k); sc.lathe([(.012, .020), (.060, .020), (.074, .024), (.075, .028), (.068, .040), (.045, .052), (.010, .057), (0, .057)], "red", RX(90), 36, wear=0, **k); sc.cyl(.008, .006, "steel", T(0, 0, .059) @ RX(90), 6, .001, **k); sc.cyl(.007, .020, "steel", T(0, -.082, .030) @ RX(90), 12, .002, **k); sc.boxa((-.004, -.085, .012), (.004, -.030, .018), "steel", .001, **k)
    sc.tube([(0, .125, .010), (0, .205, .010)], .008, "red", seg=10, **k)

def smoke(sc, b, id):
    with sc.at(Matrix.Identity(4)):
        sc.lathe([(0, .050), (.030, .049), (.040, .040), (.044, .030), (.052, .028), (.055, .010), (.055, 0)][::-1], "plastic_white", RX(90), 28, tess=0, wear=0)
        for i in range(16): a = i * math.pi / 8; sc.box((.012, .004, .008), "slot", RZ(math.degrees(a)) @ T(.042, 0, .035), 0, tess=0)
        b.lamp(id, "led", (.024, 0, .0492), "", {"color": "red", "size": .006}, 'room.smoke("%s")' % id, tell='"Smoke detector. The red lamp shines when it smells smoke"', size=(.014, .014))


# ---- everyday things
def kettle_pod(sc, b):
    k = dict(tess=0); sc.rbox((.150, .060, .070), .010, "plastic_white", T(0, .030, 0), .005, 3, wear=0, **k)
    b.ctl("kettle", "rocker", (-.045, .031, .0352), "Kettle", {"what": "The kettle", "color": "red", "seed": 190}, "room.state.kettle", 'room.set_kettle(v)', lit='room.state.kettle and live("sockets")')
    sc.rbox((.052, .040, .003), .008, "plastic_grey", T(.030, .031, .0360), .001, **k); sc.cyl(.017, .010, "plastic_white", T(.030, .031, .040) @ RX(90), 24, .003, wear=0, **k); sc.cyl(.009, .020, "plastic_black", T(.030, .031, .052) @ RX(90), 16, .004, **k)
    sc.tube(smooth([(.030, .031, .062), (.030, .020, .085), (-.02, .006, .095), (-.10, .005, .075), (-.165, .006, .050), (-.185, .010, .012)], 7), .0038, "cable_black", seg=8, wear=0, **k)
    b.spot("kettle_steam", T(-.165, .255, -.02)); b.spot("kettle", T(-.25, .11, .0))

def tap(sc, b):
    b.thing("tap", "touch", (.050, .042, .006), (.12, .10, .07), "", words=["Open the tap", "Close the tap"], key="tap"); b.spot("water", T(0, .208, .155)); b.spot("water_end", T(0, -.166, .155))

def microwave(sc, b):
    b.thing("microwave", "touch", (.182, .125, .170), (.10, .15, .04), "", words=["Warm up your lunch for 30 seconds", "Stop the microwave"], key="microwave"); b.spot("microwave_light", T(-.055, .145, .150))
    b.lamp("microwave_time", "seven", (.182, .225, .1640), "", {"digits": 3, "size": .016, "color": "green", "plate": False}, "room.state.microwave_left", size=(.07, .026))

def fridge(sc, b, w):
    """The fridge door stands a little proud of the cupboards. What is inside is painted by systems/room/fridge.gdshader on one square, so the cupboard needs no hole."""
    k = dict(tess=0); H = .75; b.spot("fridge_inside", T(0, H / 2, .0245)); frame(sc, w - .03, H - .03, .014, .010, "plastic_grey", T(0, H / 2, .024), .006, .006, .002, back=False, wear=0, **k)
    m = T(w / 2, 0, .032); keep = sc.group; sc.group = keep + "-door"; b.frames[sc.group] = sc.M() @ m; b.part("fridge_door", m, "door", {"open": 100.0, "size": [w, H, .06], "offset": [-w / 2, H / 2, .018], "words": ["Open the fridge", "Close the fridge"], "time": .45, "sound": "fridge", "key": "fridge"})
    with sc.at(m @ T(-w / 2, H / 2, 0)):
        sc.rbox((w, H, .034), .008, "metal_light", T(0, 0, .017), .005, tess=.15, wear=0); sc.rbox((w - .05, H - .05, .012), .02, "white_gloss", T(0, 0, -.006), .004, tess=.2, wear=0); frame(sc, w - .05, H - .05, .016, .010, "plastic_grey", T(0, 0, -.002) @ RY(180), .02, .006, .003, back=False, wear=0, **k)
        for y in (-.22, .02): sc.boxa((-w / 2 + .06, y, -.060), (w / 2 - .06, y + .006, -.010), "acrylic", .002, wear=0, **k); sc.boxa((-w / 2 + .06, y, -.063), (w / 2 - .06, y + .055, -.059), "acrylic", .002, wear=0, **k)
        for x, c, h_ in ((-.16, "white_gloss", .20), (-.07, "marker_blue", .17), (.03, "red", .15), (.12, "book_green", .19)): sc.lathe([(0, 0), (.028, 0), (.030, .006), (.030, h_ * .62), (.013, h_ * .82), (.013, h_), (0, h_)], c, T(x, -.213, -.034), 20, wear=0, **k)
        for x in (-.12, .02): sc.boxa((x - .045, .028, -.052), (x + .045, .095, -.016), "ivory" if x < 0 else "yellow", .004, wear=0, **k)
        x = -w / 2 + .038; sc.tube(smooth([(x, -.20, .034), (x, -.20, .060), (x, 0, .064), (x, .20, .060), (x, .20, .034)], 5), .0078, "steel", seg=12, **k)
        def note(p): p.fill((250, 226, 120)); p.hand(.008, .012, "MILK IS FOR", .0118, (30, 60, 140), .0011, 3); p.hand(.008, .034, "EVERYBODY!", .0118, (30, 60, 140), .0011, 4); p.hand(.008, .062, "NIGHT SHIFT PAYS", .0090, (150, 40, 34), .0009, 5)
        sc.print_(.115, .085, note, T(.08, .20, .0345) @ RZ(-3), "print", 3200, .006); sc.cyl(.009, .006, "red", T(.08, .235, .0375) @ RX(90), 18, .002, wear=0, **k)
    sc.group = keep

def wall_radio(sc, b): b.thing("music", "touch", (.075, .062, .052), (.06, .06, .035), "", words=["Turn the radio on", "Turn the radio off"], key="music"); b.spot("radio_dial", T(.075, .115, .0382)); b.spot("music", T(-.06, .085, .05))

def door_release(sc, b):
    sc.rbox((.088, .125, .012), .006, "plastic_white", T(0, 0, .006), .003, tess=0, wear=0); b.ctl("door_release", "button", (0, -.012, .012), "Door", {"what": "Door to the catwalk", "color": "green", "action": "open it", "seed": 195}, "", "room.release_door()", lit="room.door_open()"); legend(sc, 0, .042, .0122, "PRESS TO OPEN", .0072)

def lift_plate(sc, b):
    """Over the painted call plate of the lift: a real button and a display that counts the floors."""
    sc.rbox((.105, .230, .024), .006, "steel", T(0, 0, .012), .002, tess=0, wear=0); [sc.screw(T(0, y, .024), .0036, "steel") for y in (-.105, .105)]
    b.ctl("lift_call", "button", (0, -.045, .024), "Call", {"what": "The lift", "color": "white", "action": "call it", "seed": 196}, "", "room.call_lift()", lit="room.state.lift_called", say="room.lift_words()"); sc.rbox((.080, .058, .003), .004, "slot", T(0, .050, .0248), .001, tess=0)
    b.lamp("lift_floor", "seven", (0, .050, .0264), "Floor", {"digits": 2, "size": .032, "color": "red"}, 'room.state.lift_floor if live("lift") else ""', tell="room.lift_words()", size=(.072, .052))
