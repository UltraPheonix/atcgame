"""The equipment itself: switchboard, breaker board, battery cabinet, generator panel, racks, radio rack, cooling unit, workbench. See tools/make_plant.py.
Every unit is drawn in its own frame: origin on the floor at the middle of its back, x to the right for the person in front, z towards that person."""
from make_plant_kit import *
from make_plant_room import loom, R, XG, ZS, CEIL
import re

INK = (30, 32, 36); PAPER = (240, 238, 230)
GEAR = "paint_grey"


def skin(sc, x0, y0, x1, y1, z, mat=GEAR, hinge="l", locks=2, t=.018, tess=None):
    """A sheet-steel door or cover standing 3 mm proud, with quarter-turn locks and hinge pins."""
    sc.boxa((x0 + .003, y0 + .003, z - t), (x1 - .003, y1 - .003, z), mat, .0035, tess=tess)
    if locks:
        lx = x1 - .028 if hinge == "l" else x0 + .028
        for i in range(locks):
            y = y0 + (y1 - y0) * ((i + .5) / locks if locks > 1 else .5) if y1 - y0 < .6 else (y0 + .16 + (y1 - y0 - .32) * i / max(1, locks - 1)); sc.cyl(.0125, .006, "steel", T(lx, y, z + .003) @ RX(90), 22, .0015, tess=0); sc.cyl(.0085, .002, "slot", T(lx, y, z + .0055) @ RX(90), 18, 0, tess=0); sc.box((.003, .012, .003), "steel", T(lx, y, z + .0062) @ RZ(20 * (i % 2)), .0004, tess=0)
    if hinge:
        hx = x0 + .001 if hinge == "l" else x1 - .001
        for f in (.14, .86): sc.cyl(.0055, .055, "steel", T(hx, y0 + (y1 - y0) * f, z + .002), 12, .001, tess=0)

def louvre(sc, m, w, h, n, mat=GEAR):
    """Pressed air slots."""
    for i in range(n):
        y = -h / 2 + (i + .5) * h / n; sc.box((w, h / n * .34, .002), "slot", m @ T(0, y - h / n * .16, .0005), 0, tess=0); sc.prism([(0, 0), (.0085, -.001), (.0085, -.0025), (0, h / n * .52)], w, mat, m @ T(0, y, 0) @ RY(-90) @ S(1, 1, 1), 0, tess=0, smooth=30)

def heading(sc, m, title, sub=None, w=None):
    sc.plate(title + ("|" + sub if sub else ""), m, .0145, "black", w=w)

def plinth(sc, w, d, x=0):
    sc.boxa((x - w / 2 + .006, 0, .01), (x + w / 2 - .006, .10, d - .025), "paint_dark", .004)


# ================================================================== 1. main switchboard
def switchboard(sc, b):
    W, D, H = 1.8, .42, 2.0; k = dict(tess=0); b.solid(-W / 2, 0, 0, W / 2, H, D)
    plinth(sc, W, D); sc.boxa((-W / 2, .10, 0), (W / 2, H, D - .018), GEAR, .006); sc.boxa((-W / 2 - .008, H - .0, -.0), (W / 2 + .008, H + .022, D + .010), "paint_dark", .005)
    F = D
    for i, (t, s_) in enumerate((("1  MAINS", "from the airport ring"), ("2  CHANGE-OVER", "mains or generator"), ("3  BOARDS", "what is live now"))):
        x0 = -W / 2 + i * .6; x1 = x0 + .6; xc = x0 + .3
        skin(sc, x0, 1.88, x1, H - .004, F, hinge=None, locks=0); heading(sc, T(xc, 1.94, F), t, s_, .40)
        if i == 0: skin(sc, x0, 1.44, x1, 1.88, F, locks=2); skin(sc, x0, .92, x1, 1.44, F, locks=0, hinge=None); skin(sc, x0, .10, x1, .92, F, locks=2)
        elif i == 1: skin(sc, x0, .86, x1, 1.88, F, locks=2); skin(sc, x0, .10, x1, .86, F, locks=2)
        else: skin(sc, x0, 1.20, x1, 1.88, F, "paint_grey", "r", 2); skin(sc, x0, .10, x1, 1.20, F, hinge="r", locks=2)
        louvre(sc, T(xc, .26, F), .40, .16, 8); [sc.hexbolt(T(x0 + sx, y, F), .005) for sx in (.02, .58) for y in (1.90, 1.985)]
    sc.warning(T(-.72, .66, F + .0008), .10, "DANGER|400 volts"); sc.warning(T(.0, .62, F + .0008), .10, "Two supplies|can feed this board"); sc.plate("EARTH", T(.80, .14, F), .009, "green")
    # ---- cubicle 1: meters, phase lamps, main breaker in a black recess
    for x, id, lab, o, g in ((-.755, "mains_volts", "Mains volts", {"min": 0, "max": 500, "unit": "V", "marks": 6, "zones": [[380, 420, "green"]]}, "mains_volts"), (-.60, "mains_amps", "Mains amps", {"min": 0, "max": 250, "unit": "A", "marks": 6, "zones": [[160, 250, "red"]]}, 'load_kw["MAIN"] * 1.55'),
                             (-.445, "supply_hz", "Hertz", {"min": 45, "max": 55, "unit": "Hz", "marks": 6, "zones": [[49, 51, "green"]]}, "room.supply_hz()")):
        b.lamp(id, "gauge", (x, 1.765, F), lab, {**o, "size": .110}, g, tell='"%s: " + room.text("%s")' % (lab, id))
    for i, (x, c) in enumerate(((-.70, "red"), (-.60, "amber"), (-.50, "blue"))): b.lamp("phase_%d" % (i + 1), "pilot", (x, 1.56, F), "L%d" % (i + 1), {"color": c}, "mains_volts > 180.0", tell='"Mains phase L%d is " + ("there" if mains_volts > 180.0 else "missing")' % (i + 1))
    frame(sc, .29, .42, .022, .012, "paint_dark", T(-.60, 1.18, F), .006, .010, .002, back=False, **k); sc.boxa((-.745, .97, F - .004), (-.455, 1.39, F + .0015), "plastic_black", 0, **k)
    b.ctl("main_breaker", "breaker_big", (-.60, 1.18, F + .0015), "Main breaker", {"what": "The main breaker", "seed": 11}, "main_breaker", "set_main_breaker(v)")
    sc.print_(.20, .10, lambda p: (p.fill(PAPER), p.rect(0, 0, p.w, .022, (156, 32, 26)), p.text(p.w / 2, .011, "BEFORE YOU SWITCH OFF", .0105, (246, 240, 230), "b", "mm"), [p.text(.010, .035 + i * .0145, t, .0088, INK, "r", "lm") for i, t in enumerate(("Tell the tower controller first.", "The generator takes the essential", "board about 10 seconds later.", "Lights, lift and heating stay off."))]), T(-.60, .72, F + .0008), "print_gloss", 3800)
    # ---- cubicle 2: the mimic diagram, change-over switch
    mimic(sc, b, T(0, 1.55, F))
    b.lamp("on_mains", "pilot", (-.155, 1.055, F), "On mains", {"color": "amber"}, 'board["ESS"] and not on_gen'); b.lamp("on_generator", "pilot", (.155, 1.055, F), "On generator", {"color": "green"}, 'board["ESS"] and on_gen')
    b.ctl("transfer", "rotary", (0, 1.06, F), "Change-over", {"positions": ["Mains", "Auto", "Generator"], "values": ["MAINS", "AUTO", "GEN"], "what": "The change-over switch", "seed": 12}, "transfer", "set_transfer(v)")
    sc.print_(.30, .058, lambda p: (p.fill(PAPER), [p.text(p.w / 2, .012 + i * .0165, t, .0100, INK, "b" if i == 0 else "r", "mm") for i, t in enumerate(("Leave this switch at AUTO", "MAINS and GENERATOR choose by hand,", "even when that supply is dead."))]), T(0, .93, F + .0008), "print_gloss", 3600)
    # ---- cubicle 3: loads and what is live
    for x, id, lab, g, mx, red in ((.445, "load_main", "Main load", 'load_kw["MAIN"]', 120, 95), (.60, "load_ess", "Essential load", 'load_kw["ESS"]', 100, 80), (.755, "load_ups", "Clean load", 'load_kw["UPS"]', 12, 10)):
        b.lamp(id, "gauge", (x, 1.765, F), lab, {"min": 0, "max": mx, "unit": "kW", "marks": 7 if mx == 120 else 6 if mx == 100 else 5, "zones": [[red, mx, "red"]], "size": .110}, g, tell='"%s: " + room.text("%s")' % (lab, id))
    for x, bd, lab, c in ((.445, "MAIN", "Main live", "amber"), (.60, "ESS", "Ess. live", "green"), (.755, "UPS", "Clean live", "blue")): b.lamp("live_" + bd.lower(), "pilot", (x, 1.60, F), lab, {"color": c}, 'board["%s"]' % bd)
    def sched(p):
        p.fill(PAPER); p.rect(0, 0, p.w, .030, (44, 48, 54)); p.text(.014, .015, "WHAT IS ON WHICH BOARD", .0125, (236, 232, 222), "b", "lm"); y = .046
        for t, c, ls in (("MAIN  stops when the mains fails", (176, 106, 20), b.names("MAIN")), ("ESSENTIAL  mains or generator", (30, 110, 70), b.names("ESS")), ("CLEAN  batteries keep it alive", (34, 84, 150), b.names("UPS"))):
            p.rect(.012, y - .008, .020, y + .008, c); p.text(.027, y, t, .0105, c, "b", "lm"); y += .0165
            for i in range(0, len(ls), 2): p.text(.027, y, ls[i], .0082, INK, "r", "lm"); p.text(p.w / 2 + .012, y, ls[i + 1] if i + 1 < len(ls) else "", .0082, INK, "r", "lm"); y += .0128
            y += .0085
        p.hand(.18, .322, "SEE ALSO LOGBOOK P. 41", .0095, (30, 60, 140), .0008, 3)
    sc.print_(.36, .335, sched, T(.60, .93, F + .0010), "print_gloss", 3800); frame(sc, .36, .335, .010, .006, "alu", T(.60, .93, F), .004, .004, .001, back=False, **k)
    # lifting eyes and cable glands on top
    for x in (-.86, -.34, .34, .86): sc.cyl(.012, .02, "steel", T(x, H + .03, .21), 14, .002, **k); sc.tube([(x + .020 * math.cos(a), H + .058 + .020 * math.sin(a), .21) for a in [2 * math.pi * i / 16 for i in range(16)]], .0055, "steel", seg=8, closed=True, **k)
    for x in (-.65, -.61, -.57, -.53, .0, .04, .08, .52, .56, .60): sc.gland(T(x - .02, H + .022, .235) @ RX(-90), .014, "plastic_grey")


def mimic(sc, b, m):
    """Painted one-line diagram; the raised strips light up where power flows (their number is in the first texture coordinate)."""
    w, h = .56, .60; X = lambda x: x + w / 2; Y = lambda y: h / 2 - y; AMB, GRN, BLU = (190, 116, 20), (30, 116, 72), (34, 88, 158); G = (150, 152, 150)
    def draw(p):
        p.fill((226, 225, 217)); p.rect(.004, .004, p.w - .004, p.h - .004, None, (120, 122, 122), .0010); L = lambda pts, c=G, lw=.0095: p.line([(X(x), Y(y)) for x, y in pts], c, lw)
        t = lambda x, y, s, z=.0115, c=INK, f="b", a="mm": p.text(X(x), Y(y), s, z, c, f, a)
        t(-.17, .272, "AIRPORT MAINS", .0125); t(.17, .272, "GENERATOR", .0125)
        for x, s, c in ((-.17, "~", AMB), (.17, "G", GRN)): p.dot(X(x), Y(.232), .024, (244, 243, 236), c, .0028); t(x, .231, s, .027, c)
        p.rect(X(-.188), Y(.170), X(-.152), Y(.134), (244, 243, 236), INK, .0018); L([(-.182, .140), (-.158, .164)], INK, .0026); t(-.142, .152, "Main breaker", .0100, a="lm", f="r")
        t(-.262, .094, "MAIN BOARD", .0125, AMB, a="lm"); t(-.262, .030, "lights, sockets, heating,", .0092, INK, "r", "lm"); t(-.262, .018, "windows, lift, shades", .0092, INK, "r", "lm")
        p.rrect(X(.012), Y(.052), X(.108), Y(-.022), .004, (244, 243, 236), INK, .0014); t(.060, .062, "Change-over", .0092, f="r")
        t(-.032, -.054, "ESSENTIAL BOARD", .0125, GRN, a="lm"); t(-.262, -.080, "runway lights, radios,", .0092, INK, "r", "lm"); t(-.262, -.092, "cooling, charger", .0092, INK, "r", "lm")
        p.rrect(X(.030), Y(-.134), X(.150), Y(-.186), .004, (244, 243, 236), BLU, .0018); t(.090, -.153, "BATTERIES", .0115, BLU); t(.090, -.171, "about 25 minutes", .0088, f="r")
        t(-.032, -.212, "CLEAN BOARD", .0125, BLU, a="lm"); t(-.262, -.234, "computers, desks,", .0092, INK, "r", "lm"); t(-.262, -.246, "voice, alarm panel", .0092, INK, "r", "lm")
    sc.box((w + .016, h + .016, .004), "alu", m @ T(0, 0, .002), .0015, tess=0); sc.print_(w, h, draw, m @ T(0, 0, .0043), "print_gloss", 3200); [sc.screw(m @ T(sx * (w / 2 - .012), sy * (h / 2 - .012), .0045), .0036, "steel", "cross") for sx in (-1, 1) for sy in (-1, 1)]
    V = [(0, [(-.17, .206), (-.17, .172)]), (1, [(-.17, .132), (-.17, .078)]), (2, [(-.262, .073), (-.048, .073)]), (3, [(-.053, .073), (-.018, .073), (-.018, .036), (.018, .036)]), (4, [(.17, .206), (.17, -.006), (.102, -.006)]), (5, [(.060, -.024), (.060, -.074)]), (6, [(-.032, -.076), (.262, -.076)]),
         (7, [(.090, -.078), (.090, -.132)]), (8, [(.090, -.188), (.090, -.232)]), (9, [(-.032, -.234), (.262, -.234)]), (13, [(.024, .034), (.060, -.012)]), (14, [(.096, -.004), (.060, -.012)])]
    for i in range(6): V.append((10, [(-.245 + i * .037, .071), (-.245 + i * .037, .050)]))
    for i in range(6): V.append((11, [(.120 + i * .027, -.078), (.120 + i * .027, -.100)]))
    for i in range(6): V.append((12, [(.120 + i * .027, -.236), (.120 + i * .027, -.258)]))
    keep = sc.group; sc.group = keep + "-mimic"
    for n, pts in V:
        lw = .0058 if n in (10, 11, 12) else (.013 if n in (2, 6, 9) else .0085)
        for a, q in zip(pts, pts[1:]):
            d = Vector((q[0] - a[0], q[1] - a[1], 0)); u = d.normalized(); L = d.length + (lw if n not in (10, 11, 12) else 0); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); lay = bm.loops.layers.uv.new("UVMap")
            for v in bm.verts: v.co = Vector((v.co.x * L, v.co.y * lw, v.co.z * .0022))
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.0006, segments=1, affect='EDGES')
            for f in bm.faces:
                for l in f.loops: l[lay].uv = ((n + .5) / 16, .5)
            sc.emit(bm, "mimic", m @ T((a[0] + q[0]) / 2, (a[1] + q[1]) / 2, .0050) @ RZ(math.degrees(math.atan2(d.y, d.x))), uv="keep", tess=0)
    sc.group = keep


# ================================================================== 2. breaker board
def distribution(sc, b, circuits):
    W, H, D, Y0 = 1.02, 1.30, .19, .70; k = dict(tess=0)      # wide enough for twelve breakers in a row; b.solid(-W / 2, Y0, 0, W / 2, Y0 + H, D)
    for y in (.80, 1.90): sc.boxa((-.36, y - .02, -.02), (.36, y + .02, .0), "zinc", .002, **k)
    t = .010                                                                 # open steel box
    sc.boxa((-W / 2, Y0, 0), (W / 2, Y0 + H, t), GEAR, .001); sc.boxa((-W / 2, Y0, 0), (-W / 2 + t, Y0 + H, D), GEAR, .003); sc.boxa((W / 2 - t, Y0, 0), (W / 2, Y0 + H, D), GEAR, .003); sc.boxa((-W / 2, Y0, 0), (W / 2, Y0 + t, D), GEAR, .003); sc.boxa((-W / 2, Y0 + H - t, 0), (W / 2, Y0 + H, D), GEAR, .003)
    Z = .118; sc.boxa((-W / 2 + t, Y0 + t, Z - .004), (W / 2 - t, Y0 + H - t, Z), "paint_white", 0, tess=.09)             # dead front
    for sx in (-1, 1):
        for y in (Y0 + .03, Y0 + H / 2, Y0 + H - .03): sc.screw(T(sx * (W / 2 - .03), y, Z), .0055, "steel", "cross")
    rows = [("MAIN", "MAIN BOARD", "stops when the mains fails", (176, 106, 20), "yellow", 1.80), ("ESS", "ESSENTIAL BOARD", "mains or generator", (30, 110, 70), "green", 1.40), ("UPS", "CLEAN BOARD", "from the batteries", (34, 84, 150), "blue", 1.00)]
    note = {"glass_heat": ("WET = TRIPS!", (176, 40, 34)), "sockets": ("KETTLE + MICROWAVE", (30, 60, 140)), "radio_main": ("CALL TWR FIRST", (176, 40, 34)), "sensors": ("NEW 11/25", (30, 60, 140)), "hvac_cab": ("SLOW FUSE", (30, 60, 140))}
    for bd, title, sub, col, pc, y in rows:
        ids = [c for c in circuits if circuits[c][1] == bd]; n = len(ids); pitch = .0795; x0 = -(n - 1) * pitch / 2
        sc.box((W - .05, .002, .001), "slot", T(0, y - .190, Z + .0005), 0, **k) if bd != "UPS" else None
        tw, _ = sc.plate(title, T(-W / 2 + .115, y + .100, Z), .0120, pc, w=.180); sc.print_(.25, .016, lambda p, s_=sub, c=col: (p.fill((214, 213, 206)), p.text(.002, p.h / 2, s_, .0112, c, "r", "lm")), T(-W / 2 + .335, y + .100, Z + .0004), "print", 4000)
        w_ = n * pitch + .012; sc.box((w_, .112, .012), "slot", T(0, y, Z - .004), 0, **k); frame(sc, w_, .108, .012, .008, "metal_light", T(0, y, Z), .004, .003, .001, back=False, **k)
        sc.box((w_, .035, .006), "zinc", T(0, y, Z - .002), .001, **k)
        for i, c in enumerate(ids):
            x = x0 + i * pitch; kw = circuits[c][2]; amps = 16 if kw < 3 else 32 if kw < 8 else 63
            b.ctl("brk_" + c, "breaker", (x, y, Z + .001), "", {"what": circuits[c][0] + " breaker", "poles": 3 if kw >= 4.5 else 2, "amps": amps, "side": "none", "plate": False, "seed": 20 + len(b.controls)}, 'breakers["%s"]' % c, 'set_breaker("%s", v == "on")' % c, behind="board_door")
            def lab(p, name=circuits[c][0], c=c, i=i, col=col, amps=amps):
                p.fill((246, 245, 238)); p.rect(0, 0, p.w, .0040, col); ws = name.split(" "); ls = [""]
                for q in ws:
                    if ATLAS.width((ls[-1] + " " + q).strip(), "b", .0083) > p.w - .003: ls.append(q)
                    else: ls[-1] = (ls[-1] + " " + q).strip()
                for j, l in enumerate(ls): p.text(p.w / 2, .0132 + j * .0098, l, .0083, INK, "b", "mm")
                p.text(p.w / 2, p.h - .0052, "%d A" % amps, .0066, (110, 110, 106), "r", "mm")
            sc.print_(.0755, .050, lab, T(x, y - .090, Z + .0008), "print", 5200)
            if c in note:
                s_, nc = note[c]
                sc.print_(.066, .017, lambda p, s_=s_, nc=nc: (p.fill((250, 226, 120)), p.hand(.004, .0045, s_, .0070 if len(s_) < 14 else .0052, nc, .00055, 5)), T(x + .003, y - .128, Z + .0010) @ RZ(R.uniform(-3, 3)), "print", 5200, .003)
    # plastic pocket with the circuit list and a pencil on a string: electricians do this
    sc.print_(.30, .040, lambda p: (p.fill((250, 249, 243)), p.text(.006, .012, "A breaker with an ORANGE flag has tripped.", .0088, INK, "b", "lm"), p.text(.006, .027, "Push it fully DOWN, then UP.", .0088, INK, "r", "lm")), T(.24, .735, Z + .0010), "print_gloss", 4200)
    b.part("board_door", T(-W / 2, Y0, D), "door", {"group": sc.group + "-door", "open": -104.0, "size": [W, H, .022], "offset": [W / 2, H / 2, .011], "words": ["Open the breaker board", "Close the breaker board"], "time": .7, "sound": "panel_door"})
    keep = sc.group; sc.group = keep + "-door"; b.frames[sc.group] = sc.M() @ T(-W / 2, Y0, D)
    with sc.at(T(-W / 2, Y0, D)):
        sc.boxa((.002, .002, .002), (W - .002, H - .002, .020), GEAR, .004); sc.boxa((.05, .05, -.012), (W - .05, H - .05, .003), GEAR, .006); [sc.cyl(.006, .06, "steel", T(.0, y, .010), 12, .001, **k) for y in (.18, H - .18)]
        for y in (.32, H - .32): sc.rbox((.030, .120, .010), .010, "metal_dark", T(W - .042, y, .024), .002, **k); sc.cyl(.0095, .008, "steel", T(W - .042, y + .035, .031) @ RX(90), 18, .0015, **k); sc.boxa((W - .052, y - .045, .029), (W - .032, y + .018, .044), "plastic_black", .004, **k)
        heading(sc, T(W / 2, H - .10, .020), "BREAKER BOARD", "one switch for every circuit", .44); sc.warning(T(W / 2, H - .30, .0208), .12, "DANGER|230 volts|inside"); sc.print_(.26, .36, lambda p: circuit_list(p, b), T(W / 2, .40, -.0125) @ RY(180), "print_gloss", 2600)
        for i, (t_, c_) in enumerate((("FLIGHT SAFETY EQUIPMENT", "red"), ("Ask the tower before you switch anything off", None))): sc.plate(t_, T(W / 2, .52 - i * .042, .020), .0125 if i == 0 else .0095, c_ or "white")
    sc.group = keep
    for x in (.30, .36): sc.gland(T(x, Y0 + H, .10) @ RX(-90), .011, "plastic_grey")
    for x in (-.17, -.13, -.09, -.05, -.01, .03): sc.gland(T(x, Y0 + H, .09) @ RX(-90), .012, "plastic_grey")


def circuit_list(p, b):
    p.fill((248, 247, 240)); p.text(.012, .018, "CIRCUIT LIST", .013, INK, "b", "lm"); y = .038
    for bd, c in (("MAIN", (176, 106, 20)), ("ESS", (30, 110, 70)), ("UPS", (34, 84, 150))):
        for i, n in enumerate(b.names(bd)): p.text(.014, y, "%s%d" % (bd[0] if bd != "UPS" else "C", i + 1), .0080, c, "b", "lm"); p.text(.040, y, n, .0080, INK, "r", "lm"); p.line([(.012, y + .0054), (p.w - .012, y + .0054)], (206, 206, 200), .0004); y += .0112
        y += .004
    p.hand(.150, .110, "2ND RUN 2024", .0065, (30, 60, 140), .0006, 2)


# ================================================================== 3. battery cabinet
def battery(sc, b):
    W, D, H = .62, .62, 1.62; k = dict(tess=0); b.solid(-W / 2, 0, 0, W / 2, H, D); plinth(sc, W, D)
    sc.boxa((-W / 2, .10, .01), (W / 2, H, D - .018), "paint_dark", .008); F = D; skin(sc, -W / 2, 1.02, W / 2, H - .004, F, "paint_dark", None, 0); skin(sc, -W / 2, .10, W / 2, 1.02, F, "paint_dark", "l", 2)
    louvre(sc, T(0, .42, F), .44, .40, 18, "paint_dark"); louvre(sc, T(-W / 2, 1.2, .33) @ RY(-90), .36, .26, 12, "paint_dark")
    sc.boxa((-.245, 1.045, F - .002), (.245, 1.575, F + .002), "plastic_black", .001, tess=.1); sc.print_(.36, .030, lambda p: (p.fill((30, 32, 35)), p.text(0, p.h / 2, "BATTERIES", .021, (230, 226, 214), "b", "lm"), p.text(p.w, p.h / 2, "for the clean board", .0120, (170, 170, 164), "r", "rm")), T(-.0, 1.540, F + .0025), "print", 3800)
    b.lamp("ups_bar", "bar", (0, 1.475, F + .002), "Charge", {"segments": 12, "low": .25, "color": "green", "w": .32, "h": .026}, "ups_kwh / 3.2", tell='"Batteries %d percent full" % roundi(ups_kwh / 3.2 * 100.0)', size=(.36, .034))
    b.lamp("ups_minutes", "seven", (-.075, 1.395, F + .002), "Minutes left", {"digits": 3, "size": .030, "color": "amber"}, "minf(ups_minutes(), 999.0) if ups_on else 0.0", tell='"At this load the batteries last %d minutes" % roundi(ups_minutes())', size=(.14, .065))
    b.lamp("ups_load", "seven", (.120, 1.395, F + .002), "Load kW", {"digits": 3, "decimals": 1, "size": .022, "color": "amber"}, 'load_kw["UPS"]', tell='"The computers draw %.1f kW" % load_kw["UPS"]', size=(.12, .05))
    for x, id, lab, c, g in ((-.195, "ups_ok", "Output on", "green", 'board["UPS"]'), (-.126, "ups_charging", "Charging", "blue", 'live("ups_in") and ups_kwh < 3.19'), (-.058, "ups_on_battery", "On battery", "amber", '"amber blink" if on_battery() else "off"')): b.lamp(id, "pilot", (x, 1.285, F + .002), lab, {"color": c}, g)
    b.ctl("ups_switch", "toggle_guard", (.13, 1.275, F + .002), "Battery", {"what": "The battery switch", "positions": ["Off", "On"], "color": "red", "seed": 31}, "ups_on", "set_ups(v)")
    sc.print_(.40, .125, lambda p: (p.fill((30, 32, 35)), p.rrect(.002, .002, p.w - .002, p.h - .002, .006, None, (150, 34, 28), .0016), p.text(p.w / 2, .022, "Off = every computer in the tower stops", .0125, (238, 190, 70), "b", "mm"), [p.text(.018, .046 + i * .018, t, .0105, (206, 204, 196), "r", "lm") for i, t in enumerate(("Steady blue: charging. Blinking amber: running down.", "Under 6 minutes: switch off rack B, then the desks", "nobody is using. Start the generator by hand."))]), T(0, 1.135, F + .0025), "print", 3600)
    sc.warning(T(0, .86, F + .0008), .085, "Acid and high current|inside. Do not open.") ; [sc.gland(T(x, H, .27) @ RX(-90), .014, "plastic_grey") for x in (-.04, 0, .04)]; sc.boxa((-W / 2 - .006, H, .002), (W / 2 + .006, H + .018, D + .006), "paint_dark", .005)
    sc.print_(.05, .05, lambda p: (p.fill((40, 132, 82)), p.text(p.w / 2, .018, "TESTED", .0085, (240, 240, 232), "b", "mm"), p.text(p.w / 2, .034, "11/25", .0120, (240, 240, 232), "b", "mm")), T(.215, .96, F + .0010) @ RZ(4), "print", 3600)


# ================================================================== 4. generator panel (on the window wall)
def gen_panel(sc, b):
    W, H, D = .60, 1.00, .16; k = dict(tess=0); b.solid(-W / 2, -H / 2, 0, W / 2, H / 2, D)
    sc.boxa((-W / 2, -H / 2, 0), (W / 2, H / 2, D - .014), GEAR, .006); skin(sc, -W / 2, -H / 2, W / 2, H / 2, D, GEAR, "l", 2); F = D; heading(sc, T(0, H / 2 - .055, F), "GENERATOR", "100 kVA diesel", .36)
    for x, id, lab, o, g in ((-.195, "gen_speed", "Engine speed", {"min": 0, "max": 2000, "unit": "rpm", "marks": 5, "zones": [[1450, 1550, "green"]]}, "gen_hz * 30.0"), (-.065, "gen_volts", "Volts", {"min": 0, "max": 500, "unit": "V", "marks": 6, "zones": [[380, 420, "green"]]}, "gen_volts"), (.065, "gen_temp", "Water", {"min": 0, "max": 120, "unit": "C", "marks": 7, "zones": [[98, 120, "red"]]}, "gen_temp"), (.195, "gen_fuel", "Fuel", {"min": 0, "max": 180, "unit": "l", "marks": 4, "zones": [[0, 36, "red"]]}, "fuel")):
        b.lamp(id, "gauge", (x, .285, F), lab, {**o, "size": .110}, g, tell='"%s: " + room.text("%s")' % (lab, id))
    for x, id, lab, c, g in ((-.18, "gen_ready", "Ready", "white", 'gen_mode == "AUTO" and gen == 0'), (-.06, "gen_running", "Running", "green", 'room.gen_word()'), (.06, "gen_load", "On load", "green", 'on_gen and board["ESS"]'), (.18, "gen_failed", "Failed", "red", '"red blink" if gen == 5 else "off"')): b.lamp(id, "pilot", (x, .145, F), lab, {"color": c}, g)
    b.ctl("gen_key", "key", (-.13, .01, F), "Generator", {"positions": ["Off", "Auto", "Run"], "values": ["OFF", "AUTO", "RUN"], "what": "The generator key", "seed": 41}, "gen_mode", "set_gen_mode(v)")
    b.ctl("gen_reset", "button", (.13, .01, F), "Reset", {"what": "Generator reset", "color": "amber", "action": "clear a failed start", "seed": 42}, "", "reset_gen()", lit="gen == 5")
    def how(p):
        p.fill(PAPER); p.rect(0, 0, p.w, .028, (30, 98, 64)); p.text(p.w / 2, .014, "START BY HAND", .0135, (240, 240, 232), "b", "mm")
        for i, t in enumerate(("Turn the key to OFF.", "Press Reset. The red lamp goes out.", "Turn the key to RUN and wait 10 seconds.", "Volts at 400? The change-over does the rest.", "Mains back: turn the key to AUTO again.")): y = .046 + i * .0205; p.dot(.018, y, .0088, (30, 98, 64)); p.text(.018, y, str(i + 1), .0105, (240, 240, 232), "b", "mm"); p.text(.034, y, t, .0105, INK, "r", "lm")
    sc.print_(.40, .152, how, T(-.02, -.175, F + .0009), "print_gloss", 3600); frame(sc, .40, .152, .008, .006, "alu", T(-.02, -.175, F), .003, .003, .001, back=False, **k)
    sc.warning(T(-.10, -.365, F + .0009), .085, "Can start|at any moment"); sc.print_(.105, .072, lambda p: (p.fill((250, 226, 120)), p.hand(.006, .008, "BATTERY CHARGER", .0072, (30, 60, 140), .0007, 3), p.hand(.006, .024, "REPLACED OCT.", .0072, (30, 60, 140), .0007, 4), p.hand(.006, .044, "TEST RUN MONDAYS", .0072, (30, 60, 140), .0007, 5)), T(.15, -.365, F + .0012) @ RZ(-4), "print", 4200, .006)
    for x in (-.20, -.15, -.10): sc.gland(T(x, H / 2, .07) @ RX(-90), .011, "plastic_grey"); sc.tube(smooth([(x, H / 2 + .02, .07), (x, H / 2 + .22, .07), (x - .01, H / 2 + .40, .08), (x - .02, H / 2 + .52, .10)], 5), .0075, "cable_black", seg=8, wear=0, **k)


# ================================================================== 5. computer racks
U = .04445
def rack_box(sc, b, W=.62, D=.90, H=2.06, name="RACK A", solid=True):
    k = dict(tess=0)
    if solid: b.solid(-W / 2, 0, 0, W / 2, H, D)
    sc.boxa((-W / 2 + .01, 0, .02), (W / 2 - .01, .08, D - .03), "paint_black", .004)
    for sx in (-1, 1): sc.boxa((sx * W / 2 - (0 if sx > 0 else -.016) - (.016 if sx > 0 else .0), .08, 0), (sx * W / 2 + (0 if sx > 0 else .016), H - .03, D), "paint_black", .003)
    sc.boxa((-W / 2, .08, 0), (W / 2, H, .02), "paint_black", .002); sc.boxa((-W / 2, .06, .0), (W / 2, .085, D), "paint_black", .003); sc.boxa((-W / 2, H - .035, 0), (W / 2, H, D), "paint_black", .005); sc.boxa((-.12, H - .002, .24), (.12, H + .006, .38), "rubber", .003, **k)
    F = D - .10
    for sx in (-1, 1):                                   # mounting rails with square holes
        sc.boxa((sx * .2415 - .011, .09, F - .03), (sx * .2415 + .022 * (1 if sx > 0 else -1) + (.0 if sx > 0 else .0), H - .04, F - .0015), "metal_dark", .001, **k)
        sc.boxa((sx * .285 - .012, .09, F - .02), (sx * .285 + .012, H - .04, F - .004), "plastic_black", .002, **k)
    return F

def blank(sc, y, u, F, vent=False):
    k = dict(tess=0); h = u * U - .0012; sc.boxa((-.2413, y, F - .002), (.2413, y + h, F + .0015), "server_black", .0008, **k); [sc.screw(T(sx * .2330, y + yy, F + .0015), .0036, "steel", "cross") for sx in (-1, 1) for yy in ((h / 2,) if u < 2 else (.012, h - .012))]
    if vent:
        for i in range(int(h / .011)): sc.boxa((-.20, y + .008 + i * .011, F + .0012), (.20, y + .012 + i * .011, F + .0020), "slot", 0, **k)

def leds(sc, x, y, z, n, dx, idx, col=0, dy=0.0, sz=(.0030, .0020)):
    """Little network lights: first texture coordinate = machine, second = colour + a random phase; systems/room/leds.gdshader makes them flicker."""
    keep = sc.group; sc.group = keep.split("-")[0] + "-leds"
    for i in range(n):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); lay = bm.loops.layers.uv.new("UVMap"); c = col[i % len(col)] if isinstance(col, (list, tuple)) else col; uv = ((idx + .5) / 32, c + R.uniform(.05, .95))
        for v in bm.verts: v.co = Vector((v.co.x * sz[0], v.co.y * sz[1], v.co.z * .0012))
        for f in bm.faces:
            for l in f.loops: l[lay].uv = uv
        sc.emit(bm, "leds", T(x + i * dx, y + i * dy, z + .0006), uv="keep", tess=0)
    sc.group = keep

def server(sc, b, id, name, y, u, F, idx, style, circuit):
    """One machine: face, ears, handles, drives or ports, name plate, a real power button and a status light."""
    k = dict(tess=0); h = u * U - .0014; ym = y + h / 2; dark = "server_black" if style != "radar" else "server_grey"; Z = F + .010
    sc.boxa((-.2235, y, F - .45), (.2235, y + h, F), "metal_dark", 0, tess=.25); sc.rbox((.4470, h, .014), .003, dark, T(0, ym, F + .003), .0016, **k)
    for sx in (-1, 1):                                   # ears with thumb screws and handles
        sc.boxa((sx * .2413, y, F - .002), (sx * .2240, y + h, F + .0022), "metal_light", .0008, **k); sc.cyl(.0056, .010, "steel", T(sx * .2327, y + .012, F + .006) @ RX(90), 16, .001, **k); sc.cyl(.0056, .010, "steel", T(sx * .2327, y + h - .012, F + .006) @ RX(90), 16, .001, **k)
        if u >= 3: sc.tube(smooth([(sx * .2327, y + .030, F), (sx * .2327, y + .030, F + .026), (sx * .2327, y + h - .030, F + .026), (sx * .2327, y + h - .030, F)], 4), .0038, "metal_dark", seg=8, **k)
    # right-hand service strip: button and light
    sc.rbox((.080, h - .008, .003), .003, "plastic_black", T(.178, ym, Z), .0006, **k)
    b.ctl("srv_" + id, "button", (.195, ym - .012 if u > 2 else ym - .006, Z + .0015), "", {"what": name, "plate": False, "color": "white", "hold": .9, "hold_action": "restart it", "seed": 60 + idx}, 'server_switch["%s"]' % id, 'set_server("%s", v)' % id, hold='restart_server("%s")' % id, behind="rack_a_door" if circuit == "rack_a" else "rack_b_door", say='room.server_words("%s")' % id, size=(.030, .034))
    b.lamp("led_" + id, "led", (.155, ym - .012 if u > 2 else ym - .006, Z + .0015), "", {"size": .007}, 'room.server_light("%s")' % id, size=(.010, .010))
    b.thing("bay_" + id, "module", (-.04, ym, F + .014), (.34, h - .010, .012), name, behind="rack_a_door" if circuit == "rack_a" else "rack_b_door")
    def tag(p): p.fill((228, 226, 216)); p.text(.0035, p.h / 2, name, .0092, INK, "b", "lm")
    tw = ATLAS.width(name, "b", .0092) + .007; lx = -.2155 + tw / 2
    if style == "net":                                    # 24 ports in two rows with lights over them, patch cables come from the panel above
        for i in range(24):
            x = -.200 + (i % 12) * .0262 + (i % 12 // 6) * .006; yy = ym + (.013 if i < 12 else -.013); sc.box((.0165, .0135, .004), "metal_dark", T(x, yy, Z + .0002), .0006, **k); sc.box((.0125, .0095, .0012), "slot", T(x, yy - .0006, Z + .0022), 0, **k)
        leds(sc, -.2045, ym + .0235, Z, 12, .0267, idx, [0, 0, 1, 0]); leds(sc, -.1965, ym + .0235, Z, 12, .0267, idx, 0); leds(sc, -.2045, ym - .0025 + .0025, Z, 12, .0267, idx, 0)
        sc.print_(tw, .0125, tag, T(lx, y + h - .0085, Z + .0004), "print", 6000)
    elif style == "radar":                                # big machine: 8 disks, screen, mesh
        for i in range(8):
            x = -.196 + i * .0372; sc.rbox((.0340, h * .52, .008), .002, "metal_light", T(x, y + h * .34, Z), .0014, **k); sc.box((.020, h * .52 - .040, .002), "slot", T(x - .003, y + h * .34 + .006, Z + .0038), 0, **k); sc.box((.024, .010, .005), "red" if i < 2 else "marker_blue", T(x, y + h * .34 - h * .26 + .010, Z + .0045), .0012, **k); leds(sc, x + .0115, y + h * .34 + h * .20, Z + .004, 2, 0, idx, [0, 2], -.006)
        for i in range(5): sc.box((.21, .0042, .002), "slot", T(-.105, y + h * .70 + i * .0085, Z + .0002), 0, **k)
        leds(sc, .03, y + h * .80, Z, 6, .0075, idx, [0, 0, 0, 1, 0, 2]); sc.print_(tw, .0145, tag, T(-.2085 + tw / 2 + .22, y + h - .013, Z + .0004), "print", 6000)
    elif style == "drives":                               # recorder: tape slot and disks
        sc.rbox((.150, .042, .004), .002, "plastic_black", T(-.125, y + h * .70, Z), .001, **k); sc.box((.110, .006, .002), "slot", T(-.125, y + h * .70, Z + .0022), 0, **k); leds(sc, -.060, y + h * .70 - .013, Z + .002, 2, .007, idx, [1, 0])
        for i in range(8): x = -.196 + i * .0372; sc.rbox((.0340, h * .40, .008), .002, "metal_dark", T(x, y + h * .26, Z), .0014, **k); sc.box((.022, .0035, .002), "steel", T(x, y + h * .12, Z + .0042), .0008, **k); leds(sc, x + .011, y + h * .40, Z + .004, 1, 0, idx, 0)
        sc.print_(tw, .0145, tag, T(.0 + tw / 2 - .02, y + h - .018, Z + .0004), "print", 6000)
    else:                                                 # ordinary machine: honeycomb front and a few lights
        sc.box((.290, h - .030, .0016), "perf_dark", T(-.064, ym - .008, Z), 0, uv="box", **k); leds(sc, .098, ym - .012, Z, 4, 0, idx, [0, 0, 1, 2] if style != "wx" else [0, 0, 0, 2], .0095)
        sc.print_(tw, .0125, tag, T(lx, y + h - .0095, Z + .0004), "print", 6000)

def patch(sc, y, F, rows=1):
    """Patch panel with numbered ports and the cable tidy under it. Returns the places of its ports."""
    k = dict(tess=0); P = []; h = U - .0012; sc.boxa((-.2413, y, F - .002), (.2413, y + h, F + .003), "server_black", .001, **k); [sc.screw(T(sx * .2330, y + h / 2, F + .003), .0036, "steel", "cross") for sx in (-1, 1)]
    for i in range(24): x = -.206 + i * .0178 + (i // 6) * .003; sc.box((.0150, .0165, .003), "plastic_grey", T(x, y + h * .42, F + .004), .0006, **k); sc.box((.0115, .0095, .001), "slot", T(x, y + h * .40, F + .0056), 0, **k); P.append((x, y + h * .40))
    sc.print_(.432, .0068, lambda p: (p.fill((40, 42, 46)), [p.text(.011 + i * .0178 + (i // 6) * .003, p.h / 2, "%02d" % (i + 1), .0056, (222, 220, 210), "mb", "mm") for i in range(24)]), T(.002, y + h * .86, F + .0036), "print", 5000)
    return P

def patch_cables(sc, P, ym, F, seed, n=20):
    """Cables from a patch panel down to the switch: each hangs in its own loose loop."""
    r = random.Random(seed); Z = F + .012; cols = ["cable_blue"] * 6 + ["cable_white"] * 3 + ["cable_yellow", "cable_green", "cable_red"]; used = list(range(24)); r.shuffle(used)
    for i in used[:n]:
        a = P[i]; j = i if i < 12 else i; q = (-.200 + (j % 12) * .0262 + (j % 12 // 6) * .006, ym + (.013 if j < 12 else -.013) - .0006); out = r.uniform(.030, .062); dip = r.uniform(.004, .030); c = r.choice(cols); side = r.uniform(-.018, .018)
        for (x, y, z0) in ((a[0], a[1], F + .006), (q[0], q[1], Z + .002)): sc.box((.0108, .0088, .020), c, T(x, y, z0 + .008), .0014, tess=0, wear=0)
        sc.tube(smooth([(a[0], a[1], F + .020), (a[0] + side * .3, a[1] - .002, F + .020 + out * .75), ((a[0] + q[0]) / 2 + side, (a[1] + q[1]) / 2 - dip, F + .022 + out), (q[0] + side * .3, q[1] + .002, Z + .014 + out * .7), (q[0], q[1], Z + .020)], 6), .0027, c, seg=6, tess=0, wear=0)

def rack_door(sc, b, id, name, W=.62, D=.90, H=2.06, hinge=1):
    """Glass door in a steel frame. hinge 1 = on the right-hand side of the person in front."""
    k = dict(tess=0); keep = sc.group; sc.group = keep + "-door"; h = H - .10; w = W - .008; m = T(hinge * w / 2, .085, D + .002); b.frames[sc.group] = sc.M() @ m
    b.part(id + "_door", m, "door", {"open": 112.0 * hinge, "size": [w, h, .03], "offset": [-hinge * w / 2, h / 2, .012], "words": ["Open %s" % name, "Close %s" % name], "time": .55, "sound": "panel_door"})
    with sc.at(m @ T(-hinge * w / 2, h / 2, 0)):
        for sx in (-1, 1): sc.boxa((sx * w / 2 - (.055 if sx > 0 else 0), -h / 2, 0), (sx * w / 2 + (0 if sx > 0 else .055), h / 2, .022), "paint_black", .004)
        for sy in (-1, 1): sc.boxa((-w / 2 + .05, sy * h / 2 - (.075 if sy > 0 else 0), .0005), (w / 2 - .05, sy * h / 2 + (0 if sy > 0 else .075), .0215), "paint_black", .003)
        sc.quads([[(-w / 2 + .054, -h / 2 + .074, .011), (w / 2 - .054, -h / 2 + .074, .011), (w / 2 - .054, h / 2 - .074, .011), (-w / 2 + .054, h / 2 - .074, .011)]], "glass", tess=0)
        x = -hinge * (w / 2 - .028); sc.rbox((.026, .170, .008), .008, "metal_light", T(x, -.02, .025), .002, **k); sc.rbox((.018, .120, .012), .006, "plastic_black", T(x, -.035, .034), .003, **k); sc.cyl(.007, .006, "steel", T(x, .048, .030) @ RX(90), 14, .001, **k)
        for y in (-h / 2 + .2, h / 2 - .2): sc.cyl(.007, .07, "steel", T(hinge * w / 2, y, .004), 12, .001, **k)
        sc.print_(.18, .040, lambda p: (p.fill((26, 28, 31)), p.text(p.w / 2, p.h / 2, name.upper(), .028, (232, 228, 216), "b", "mm")), T(0, h / 2 - .037, .0225), "print", 3400)
    sc.group = keep

def racks(sc, b, which, servers, idx0):
    W, D, H = .62, .90, 2.06; a = which == "a"; F = rack_box(sc, b, W, D, H); k = dict(tess=0); S_ = lambda id: (id, servers[id][0]); c = "rack_" + which
    # slots counted in rack units from y = 0.10
    y = lambda u: .10 + u * U
    if a: slots = [("surface", 7, 3, "plain"), ("radar_a", 10.4, 4, "radar"), ("flight_a", 19.2, 2, "plain"), ("voice_a", 22, 2, "wx"), ("net_a", 28, 2, "net")]
    else: slots = [("record", 7, 3, "drives"), ("radar_b", 10.4, 4, "radar"), ("wx", 16, 2, "wx"), ("flight_b", 19.2, 2, "plain"), ("voice_b", 22, 2, "wx"), ("net_b", 28, 2, "net")]
    for i, (id, u0, u, st) in enumerate(slots): server(sc, b, id, servers[id][0], y(u0), u, F, idx0 + i, st, c); b.slot[id] = idx0 + i
    P = patch(sc, y(31), F); patch(sc, y(35), F); patch(sc, y(34), F); ym = y(28) + (2 * U - .0014) / 2; patch_cables(sc, P, ym, F, 5 if a else 9, 21)
    # tidy arms: cables loop sideways into the vertical duct
    r = random.Random(7 if a else 8); Q = [(-.206 + i * .0178 + (i // 6) * .003, y(34) + .017) for i in range(24)]
    for i in r.sample(range(24), 15): q = Q[i]; sx = -1 if i < 12 else 1; c_ = r.choice(["cable_blue", "cable_white", "cable_blue", "cable_yellow"]); sc.box((.0108, .0088, .020), c_, T(q[0], q[1], F + .014), .0014, tess=0, wear=0); sc.tube(smooth([(q[0], q[1], F + .022), (q[0] + sx * .01, q[1] - .008, F + .044), ((q[0] + sx * .272) * .55, q[1] - .030 - r.uniform(0, .012), F + .052), (sx * .262, q[1] - .036, F + .030), (sx * .272, q[1] - .12, F + .010), (sx * (.272 + r.uniform(-.006, .006)), y(8), F + .008 + r.uniform(0, .012))], 5), .0027, c_, seg=6, tess=0, wear=0)
    for u0, u, v in ((0.0, 1, False), (1, 3, True), (4, 3, True), (33, 1, True), (36, 3, False), (39, 1, True), (30, 1, False), (24, 4, True)) + (((14.6, 1.4, False),) if a else ((14.6, 1.3, False), (18, 1.2, False), (21.2, .8, False))): blank(sc, y(u0), u, F, v)
    if a: blank(sc, y(18.2), 1, F); blank(sc, y(21.2), .8, F); console(sc, b, y(16.2), F)
    # three fans in the roof tray, seen through their grilles
    for i in range(3):
        x = -.14 + i * .14; 
        for r_ in (.018, .032, .046): sc.tube([(x + r_ * math.cos(q), y(37.5) + r_ * math.sin(q), F + .003) for q in [2 * math.pi * j / 24 for j in range(24)]], .0011, "steel", seg=4, closed=True, **k)
        sc.cyl(.052, .003, "slot", T(x, y(37.5), F + .0008) @ RX(90), 28, 0, **k); [sc.box((.104, .0022, .0018), "steel", T(x, y(37.5), F + .003) @ RZ(q), 0, **k) for q in (45, 135)]
        sc.group = "rack_%s-fan%d" % (which, i); b.frames[sc.group] = sc.M() @ T(x, y(37.5), F + .0018); b.part("rack_%s_fan%d" % (which, i), T(x, y(37.5), F + .0018), "fan", {"circuit": "rack_" + which, "speed": 30.0})
        for q in range(7): sc.box((.034, .017, .0008), "plastic_black", T(x, y(37.5), F + .0020) @ RZ(q * 360 / 7) @ T(.028, 0, 0) @ RX(24), 0, tess=0, wear=0)
        sc.group = "rack_" + which
    rack_door(sc, b, "rack_" + which, "Rack " + which.upper(), W, D, H, 1 if a else -1)

def console(sc, b, y, F):
    """Pull-out keyboard and screen in rack A."""
    k = dict(tess=0); keep = sc.group; sc.group = keep + "-console"; m = T(0, y, F); b.frames[sc.group] = sc.M() @ m; b.part("console", m, "drawer", {"out": .47, "size": [.44, .045, .05], "offset": [0, .0215, .02], "words": ["Pull out the service console", "Push the service console back"], "time": .5, "behind": "rack_a_door"})
    with sc.at(m):
        h = 1.9 * U; sc.boxa((-.2413, .0, -.002), (.2413, h - .001, .008), "server_black", .0015, **k); sc.boxa((-.215, .004, -.40), (.215, .012, .0), "metal_dark", .001, **k); [sc.boxa((sx * .215 - .003, .004, -.40), (sx * .215 + .003, .034, 0), "metal_dark", .001, **k) for sx in (-1, 1)]
        sc.tube(smooth([(-.07, .022, .008), (-.07, .022, .026), (.07, .022, .026), (.07, .022, .008)], 4), .0045, "metal_light", seg=10, **k); sc.plate("SERVICE CONSOLE", T(-.155, .060, .008), .0080, "white", screws=False)
        for r_ in range(5):
            for c in range(14): 
                if r_ == 0 and 3 < c < 10: continue
                sc.box((.0165, .007, .0155), "plastic_black", T(-.150 + c * .0185 + r_ * .002, .0155, -.105 - r_ * .0185), .0016, wear=0, **k)
        sc.box((.110, .007, .0155), "plastic_black", T(-.028, .0155, -.105), .0016, wear=0, **k); sc.rbox((.09, .06, .003), .004, "slot", T(.150, .0135, -.14) @ RX(-90), .001, **k)
    sc.group = keep + "-screen"; m2 = m @ T(0, .030, -.375); b.frames[sc.group] = sc.M() @ m2; b.part("console_screen", m2, "lid", {"parent": "console", "open": 104.0, "screen": [.340, .2349, .133], "at": [0, .030, -.375]})
    with sc.at(m2):       # closed: the lid lies forward over the keys, picture side down. Modelled closed.
        sc.box((.410, .012, .262), "plastic_black", T(0, .006, .133), .004, **k); sc.box((.356, .001, .248), "slot", T(0, -.0002, .133), 0, **k)
    sc.group = keep


# ================================================================== 7. radio rack
def radio(sc, b):
    W, D, H = .62, .90, 2.06; F = rack_box(sc, b, W, D, H); k = dict(tess=0); y = lambda u: .10 + u * U; sc.print_(.26, .030, lambda p: (p.fill((26, 28, 31)), p.text(p.w / 2, p.h / 2, "RADIO", .024, (232, 228, 216), "b", "mm")), T(0, H - .0175, D + .0008), "print", 3400)
    def tx(id, title, u0, sel):
        h = 6 * U - .002; y0 = y(u0); ym = y0 + h / 2; sc.rbox((.4826, h, .012), .003, "server_grey", T(0, ym, F + .002), .002, **k); Z = F + .008
        for sx in (-1, 1): sc.tube(smooth([(sx * .222, ym - .075, F), (sx * .222, ym - .075, F + .040), (sx * .222, ym + .075, F + .040), (sx * .222, ym + .075, F)], 4), .0052, "metal_light", seg=10, **k); [sc.screw(T(sx * .2335, y0 + yy, Z), .0042, "steel", "cross") for yy in (.012, h - .012)]
        sc.plate(title, T(-.075, y0 + h - .024, Z), .0120, "black"); sc.plate("118 to 137 MHz", T(.125, y0 + h - .024, Z), .0080, "white")
        b.lamp("%s_power" % id, "gauge", (-.150, ym - .022, Z), "Output", {"min": 0, "max": 60, "unit": "W", "marks": 4, "size": .110, "damping": .5}, 'room.tx_power("%s")' % id, tell='room.tx_words("%s")' % id)
        for i, p_ in enumerate(("DEL", "GND", "TWR", "APP")): b.lamp("%s_%s" % (id, p_.lower()), "pilot", (-.0625 + i * .0600, ym + .012, Z), {"DEL": "Delivery", "GND": "Ground", "TWR": "Tower", "APP": "Approach"}[p_], {"color": "green"}, 'room.tx_lamp("%s", "%s")' % (sel, p_), tell='room.tx_desk_words("%s", "%s")' % (sel, p_))
        b.lamp("%s_fault" % id, "pilot", (.1795, ym + .012, Z), "Fault", {"color": "red"}, '"red blink" if faults.has("radio_%s") and live("radio_%s") else "off"' % (sel, sel)); b.ctl("%s_reset" % id, "button", (.1795, ym - .062, Z), "Reset", {"what": title.capitalize() + " reset", "color": "amber", "action": "start it again", "seed": 70 + u0}, "", 'room.reset_part("radio_%s")' % sel, lit='faults.has("radio_%s")' % sel)
        for i in range(9): sc.box((.150, .0040, .002), "slot", T(.010, y0 + .020 + i * .0092, Z), 0, **k)
    tx("tx_main", "MAIN TRANSMITTER", 27, "main"); tx("tx_stby", "STANDBY TRANSMITTER", 20.4, "stby")
    # receivers: eight thin modules with a signal light each
    y0 = y(14); h = 5 * U; sc.boxa((-.2413, y0, F - .002), (.2413, y0 + h, F + .002), "server_black", .001, **k)
    for i, n in enumerate(("121.85", "121.70", "118.30", "124.35", "121.50", "SPARE", "SPARE", "POWER")):
        x = -.196 + i * .056; sc.rbox((.052, h - .012, .008), .002, "server_grey", T(x, y0 + h / 2, F + .005), .0014, **k); sc.cyl(.0052, .010, "brass", T(x, y0 + .034, F + .013) @ RX(90), 14, .001, **k); [sc.screw(T(x, y0 + q, F + .009), .003, "steel") for q in (.014, h - .014)]
        sc.print_(.045, .026, lambda p, n=n, i=i: (p.fill((222, 221, 212)), p.text(p.w / 2, .008, ["Delivery", "Ground", "Tower", "Approach", "Emergency", "", "", ""][i], .0074, INK, "r", "mm"), p.text(p.w / 2, .0185, n, .0094, INK, "mb", "mm")), T(x, y0 + h - .040, F + .0094), "print", 5200); leds(sc, x, y0 + .078, F + .009, 3, 0, 12 + min(i, 4), [0, 0, 2], .010, (.005, .005))
    for i in (0, 2): x = -.196 + i * .056; sc.tube(smooth([(x, y0 + .034, F + .018), (x, y0 + .030, F + .045), (x + .04, y0 - .06, F + .050), (x + .055, y0 - .16, F + .030), (x + .055, y0 - .24, F + .010)], 6), .0032, "cable_black", seg=6, wear=0, **k)
    # aerial combiner: silver cavities with connectors
    y1 = y(6.5); hh = 6.5 * U; sc.boxa((-.2413, y1, F - .002), (.2413, y1 + hh, F + .002), "metal_light", .001, **k)
    for i in range(4): x = -.165 + i * .110; sc.cyl(.046, .05, "brushed", T(x, y1 + .155, F + .026) @ RX(90), 32, .004, **k); sc.cyl(.012, .02, "brass", T(x, y1 + .155, F + .060) @ RX(90), 6, .001, smooth=20, **k); sc.cyl(.0035, .03, "steel", T(x, y1 + .155, F + .072) @ RX(90), 10, .0006, **k); sc.cyl(.010, .022, "steel", T(x, y1 + .060, F + .012) @ RX(90), 18, .001, **k); sc.tube(smooth([(x, y1 + .060, F + .024), (x, y1 + .052, F + .052), (x + .055 - .11 * (i % 2), y1 + .022, F + .058), (x + .06 - .12 * (i % 2), y1 - .05, F + .03)], 6), .0065, "cable_black", seg=8, wear=0, **k)
    sc.plate("AERIAL COMBINER", T(-.14, y1 + hh - .022, F + .002), .0095, "white")
    for u0, u, v in ((0, 3, True), (3, 3.5, True), (13, 1, False), (19, 1.4, False), (26.4, .6, False), (33, 2, True), (35, 3, False), (38, 2, True)): blank(sc, y(u0), u, F, v)


# ================================================================== 6. cooling unit
def cooling(sc, b):
    W, D, H = .90, .55, 1.98; k = dict(tess=0); b.solid(-W / 2, 0, 0, W / 2, H, D); plinth(sc, W, D); F = D
    sc.boxa((-W / 2, .10, 0), (W / 2, H, D - .018), "paint_white", .010); skin(sc, -W / 2, .10, W / 2, 1.05, F, "paint_white", "l", 2); skin(sc, -W / 2, 1.05, W / 2, 1.52, F, "paint_white", None, 0)
    # return grille with the filter behind it
    frame(sc, .70, .62, .022, .02, "metal_light", T(0, .62, F), .006, .008, .002, back=False, **k); sc.box((.70, .62, .002), "filter", T(0, .62, F - .001), 0, tess=.1, wear=0)
    for i in range(24): sc.box((.70, .0022, .016), "metal_light", T(0, .325 + i * .0257, F + .002) @ RX(-28), 0, wear=0, **k)
    for x in (-.233, 0, .233): sc.box((.004, .62, .010), "metal_light", T(x, .62, F + .001), 0, wear=0, **k)
    # supply grille: vanes and the ribbons that show the air moving (they are cloth in the shader)
    sc.boxa((-.40, 1.56, F - .06), (.40, 1.92, F - .012), "slot", 0, **k); frame(sc, .80, .36, .025, .03, "metal_light", T(0, 1.74, F), .006, .006, .002, back=False, **k)
    for i in range(9): sc.box((.80, .0025, .045), "metal_light", T(0, 1.585 + i * .039, F - .016) @ RX(18), .0006, wear=0, **k)
    for i in range(15): sc.box((.0022, .36, .02), "metal_light", T(-.35 + i * .05, 1.74, F - .034), 0, wear=0, **k)
    keep = sc.group; sc.group = keep + "-ribbon"
    for i, x in enumerate((-.29, -.17, -.04, .09, .21, .32)): sc.surf(lambda u, v, x=x, i=i: (x + (v - .5) * .011, 1.60 + (i % 3) * .078, F + .004 + u * (.17 + .03 * (i % 2))), 14, 1, "ribbon", None, uv="keep", tess=0, wear=0)
    sc.group = keep
    # control strip
    sc.rbox((.74, .30, .006), .008, "plastic_black", T(0, 1.285, F + .001), .002, **k); sc.print_(.30, .024, lambda p: (p.fill((30, 32, 35)), p.text(0, p.h / 2, "ROOM COOLING", .0170, (230, 226, 214), "b", "lm")), T(-.205, 1.412, F + .0045), "print", 3800)
    Z = F + .004
    b.lamp("rack_temp", "gauge", (-.285, 1.300, Z), "Room", {"min": 10, "max": 50, "unit": "C", "marks": 5, "zones": [[18, 27, "green"], [36, 50, "red"]], "size": .120}, "rack_temp", tell='"The equipment room is at %.0f degrees" % rack_temp')
    b.ctl("cool_switch", "rocker", (-.165, 1.295, Z), "Cooling", {"what": "The cooling", "color": "green", "seed": 51}, 'knobs.get("cooling_on", true)', 'set_knob("cooling_on", v)')
    b.ctl("cool_temp", "knob", (-.060, 1.295, Z), "Set temperature", {"what": "Equipment room temperature", "min": 16, "max": 28, "step": 1, "unit": " degrees", "marks": 7, "seed": 52}, 'knobs.get("cooling_temp", 21.0)', 'set_knob("cooling_temp", v)')
    b.lamp("cool_running", "pilot", (.050, 1.300, Z), "Running", {"color": "green"}, 'live("cooling") and knobs.get("cooling_on", true) and not faults.has("cooling")'); b.lamp("cool_filter", "pilot", (.110, 1.300, Z), "Filter", {"color": "amber"}, '"amber blink" if faults.has("filter") else "off"', tell='"The filter is blocked. Press Reset after you change it" if faults.has("filter") else "The air filter is clean"'); b.lamp("cool_fault", "pilot", (.170, 1.300, Z), "Fault", {"color": "red"}, '"red blink" if faults.has("cooling") and live("cooling") else "off"', tell='"The compressor has stopped. Press Reset to start it again" if faults.has("cooling") else "The compressor is fine"')
    b.ctl("cool_reset", "button", (.245, 1.300, Z), "Reset", {"what": "Cooling reset", "color": "amber", "action": "start the compressor again", "seed": 53}, "", 'room.reset_part("cooling")', lit='faults.has("cooling") or faults.has("filter")')
    sc.print_(.66, .030, lambda p: (p.fill((30, 32, 35)), p.text(p.w / 2, p.h / 2, "Above 36 degrees the computers get into trouble. At 46 they switch themselves off.", .0120, (238, 190, 70), "r", "mm")), T(0, 1.178, F + .0045), "print", 3400)
    # copper pipes with grey foam going up and out
    for i, (x, r_, c) in enumerate(((.30, .022, "rubber"), (.36, .017, "rubber"))): sc.tube(smooth([(x, H, .14), (x, H + .35, .14), (x, 2.78, .14), (x, 2.90, .10), (x, 2.90, -.02)], 6), r_, c, seg=14, wear=0, **k); [sc.cyl(r_ + .002, .014, "steel", T(x, yy, .14), 16, .001, **k) for yy in (2.12, 2.45)]
    sc.cyl(.013, .03, "copper", T(.30, H + .005, .14), 16, .002, **k); sc.cyl(.010, .03, "copper", T(.36, H + .005, .14), 16, .002, **k); sc.plate("DRAIN PUMP INSIDE", T(-.32, .16, F), .0085, "white")


# ================================================================== 8. workbench
def bench(sc, b):
    """Frame: middle of the bench on the wall, x to the right for the person in front."""
    W, D, H = 1.75, .62, .90; k = dict(tess=0); b.solid(-W / 2, 0, 0, W / 2, H, D)
    sc.boxa((-W / 2, H - .045, .0), (W / 2, H, D), "oak", .006, tess=.09); sc.boxa((-W / 2 + .02, H - .10, .03), (W / 2 - .02, H - .045, D - .03), "metal_dark", .003)
    for x in (-W / 2 + .05, W / 2 - .05):
        for z in (.06, D - .06): sc.boxa((x - .025, 0, z - .025), (x + .025, H - .05, z + .025), "metal_dark", .003); sc.box((.07, .012, .07), "rubber", T(x, .006, z), .003, **k)
    sc.boxa((-W / 2 + .05, .22, .06), (W / 2 - .05, .245, D - .06), "oak", .003); sc.boxa((-W / 2, H, 0), (W / 2, H + .06, .018), "oak", .003)
    # drawer unit under the right end
    sc.boxa((.34, .26, .05), (.80, H - .10, D - .05), "paint_blue", .005)
    for i in range(4): y0 = .27 + i * .132; sc.boxa((.348, y0, D - .052), (.792, y0 + .125, D - .034), "paint_blue", .003, **k); sc.boxa((.48, y0 + .078, D - .036), (.66, y0 + .100, D - .018), "metal_light", .005, **k); sc.print_(.09, .020, lambda p, i=i: (p.fill((246, 245, 238)), p.text(p.w / 2, p.h / 2, ["Fuses", "Lamps", "Connectors", "Meter leads"][i], .0125, INK, "r", "mm")), T(.57, y0 + .045, D - .0332), "print", 3400)
    # tool board
    with sc.at(T(0, 1.46, .0)):
        sc.boxa((-.85, -.40, 0), (.85, .40, .016), "oak", .004, tess=.09); [sc.screw(T(x, y, .016), .005) for x in (-.80, 0, .80) for y in (-.36, .36)]; tools(sc)
    # lamp over the bench, switched with the room
    sc.boxa((-.45, 1.90, .02), (.45, 1.955, .13), "metal_dark", .006, **k); sc.boxa((-.42, 1.892, .04), (.42, 1.902, .11), "lamp", .002, wear=0, **k)
    # logbook lying open: the pages are written by systems/room/logbook.gd
    b.spot("logbook", T(-.30, H, .33) @ RX(-90)); b.thing("logbook", "logbook", (-.30, H + .012, .33), (.46, .03, .33), "Logbook")
    with sc.at(T(-.30, H, .33)):
        sc.boxa((-.226, 0, -.158), (.226, .004, .158), "book_red", .002, **k)
        for sx in (-1, 1): sc.surf(lambda u, v, sx=sx: (sx * u * .215, .004 + .014 * math.sin(min(1, u * 1.15) * math.pi) ** .8 * (1 - u * .35) + .003, (v - .5) * .30), 14, 2, "paper", None, thick=.0, flip=sx > 0, uv="box", tess=0, wear=0); sc.boxa((sx * .010 if sx > 0 else -.217, .003, -.150), (.217 if sx > 0 else -.010, .008, .150), "paper", .001, wear=0, **k)
    sc.rod((-.02, H + .006, .42), (.115, H + .006, .40), .0042, "marker_blue", 10, **k); sc.rod((.115, H + .006, .40), (.128, H + .006, .398), .003, "metal_light", 8, r2=.0008, **k)
    # spare modules in their foam box: two servers' worth
    for i in range(3): spare_module(sc, b, i)
    # multimeter, coffee, fuse box, tape
    with sc.at(T(.42, H, .36) @ RY(-14)): meter(sc)
    with sc.at(T(.13, H, .22)): sc.lathe([(0, .004), (.030, .0), (.036, .006), (.038, .09), (.035, .09), (.033, .010), (0, .008)], "white_gloss", None, 32, wear=0, **k); sc.lathe([(0, .076), (.0355, .076)], "coffee", None, 24, wear=0, **k); sc.tube(smooth([(.036, .072, 0), (.062, .070, 0), (.064, .035, 0), (.036, .022, 0)], 6), .0048, "white_gloss", seg=10, wear=0, **k); sc.surf(lambda u, v: (.0384 * math.sin((u - .5) * 1.7), .022 + v * .045, .0384 * math.cos((u - .5) * 1.7)), 10, 1, "marker_blue", None, tess=0, wear=0)
    fuses(sc, T(.70, H, .20) @ RY(8)); sc.lathe([(.024, 0), (.036, 0), (.036, .019), (.024, .019), (.024, 0)][::-1], "cable_blue", T(.60, H, .44), 28, wear=0, **k); sc.lathe([(.024, .0195), (.036, .0195), (.036, .038), (.024, .038), (.024, .0195)][::-1], "cable_yellow", T(.603, H, .438), 28, wear=0, **k)
    # box of parts and a coil of cable on the lower shelf
    for x, w_, h_, c in ((-.62, .34, .20, "cardboard"), (-.24, .28, .26, "cardboard")): sc.boxa((x - w_ / 2, .245, .12), (x + w_ / 2, .245 + h_, .46), c, .004, **k); sc.boxa((x - .024, .245 + h_ - .0, .12), (x + .024, .2462 + h_, .46), "tape", 0, wear=0, **k); sc.print_(.16, .07, lambda p, x=x: (p.fill((206, 176, 132)), p.hand(.006, .012, "PATCH LEADS" if x < -.5 else "FANS 120 MM", .018, (40, 38, 36), .0022, 5), p.hand(.006, .042, "ROOM 2" if x < -.5 else "GOOD ONES", .015, (40, 38, 36), .0020, 6)), T(x, .245 + h_ * .5, .4606), "print", 2200)
    coil(sc, T(.12, .30, .32))
    for x in (-.71,): b.spot("torch", T(x, 1.55, .055))
    torch(sc, b, T(-.71, 1.545, .052))


def tools(sc):
    """Tools on the board, each in front of its painted outline."""
    k = dict(tess=0); Z = .016; hook = lambda x, y: sc.tube(smooth([(x, y, Z), (x, y, Z + .022), (x, y + .012, Z + .026)], 3), .0022, "steel", seg=8, **k)
    def shadow(x, y, w, h, a=0): sc.rbox((w, h, .0008), min(w, h) * .3, "tool_shadow", T(x, y, Z + .0004) @ RZ(a), 0, wear=0, **k)
    for i, (L, c) in enumerate(((.21, "red"), (.19, "red"), (.17, "yellow"), (.15, "yellow"), (.13, "marker_blue"))):    # screwdrivers
        x = -.46 + i * .052; shadow(x, .16 - L / 2 + .02, .026, L + .01); hook(x - .013, .14); hook(x + .013, .14); sc.lathe([(0, 0), (.011, .002), (.0135, .02), (.012, .05), (.0135, .08), (.008, .092), (0, .093)], c, T(x, .115, Z + .014), 16, wear=0, **k); sc.rod((x, .117, Z + .014), (x, .205 - L, Z + .014), .0032, "steel", 10, **k)
    for i, (x, c) in enumerate(((-.12, "red"), (.02, "marker_blue"), (.15, "yellow"))):                                   # pliers, cutters, strippers
        shadow(x, .10, .075, .21); hook(x, .150)
        for sx in (-1, 1): sc.tube(smooth([(x + sx * .006, .125, Z + .012), (x + sx * .016, .09, Z + .012), (x + sx * .026, .04, Z + .012), (x + sx * .020, .0, Z + .012)], 5), .0068, c, seg=10, wear=0, **k); sc.prism([(sx * .001, 0), (sx * .013, .004), (sx * .010, .03), (sx * .0025, .062 - .012 * i), (sx * .0008, .062 - .012 * i)][::1 if sx > 0 else -1], .009, "steel", T(x, .128, Z + .012), .0014, **k)
        sc.cyl(.009, .013, "steel", T(x, .128, Z + .012) @ RX(90), 18, .0015, **k)
    shadow(.31, .08, .05, .30); hook(.300, .165); hook(.322, .165); sc.rod((.31, .20, Z + .016), (.31, -.03, Z + .016), .0095, "oak", 14, r2=.012, **k); sc.lathe([(0, -.032), (.013, -.032), (.0145, -.018), (.010, .0), (.012, .02), (.009, .034), (0, .034)], "steel", T(.31, .205, Z + .016) @ RZ(90), 18, **k)      # hammer
    for i in range(6): x = .42 + i * .035; L = .19 - i * .018; shadow(x, .185 - L / 2, .022, L); hook(x, .175); sc.box((.010, L - .03, .004), "steel", T(x, .185 - L / 2, Z + .006), .0014, **k); [sc.cyl(.0105 - i * .0008, .006, "steel", T(x, .185 - L / 2 + s_ * (L / 2 - .008), Z + .006) @ RX(90), 6 if s_ < 0 else 18, .001, **k) for s_ in (-1, 1)]    # spanners
    sc.tube([(-.62 + .062 * math.cos(a) * (1 + .02 * math.sin(a * 5)), -.16 + .080 * math.sin(a), Z + .012 + .008 * math.sin(a * 1.7 + 1)) for a in [i * math.pi / 14 for i in range(28 * 4 + 1)]], .0036, "cable_yellow", seg=6, wear=0, **k); hook(-.62, -.075)       # coil of wire
    sc.print_(.21, .148, lambda p: (p.fill((246, 246, 240)), p.text(.012, .016, "WHEN A SERVER DIES", .0110, INK, "b", "lm"), [p.text(.012, .034 + i * .0165, t, .0088, INK, "r", "lm") for i, t in enumerate(("Red light: hold its button. It restarts.", "Red again? The module is broken.", "Take a spare from this bench.", "Open the rack, use the spare on the", "dead machine. Then wait.", "Tell the controllers it is back."))]), T(-.23, -.235, Z + .0010) @ RZ(.8), "print", 3600, .004)
    sc.print_(.16, .20, lambda p: (p.fill((222, 214, 196)), p.rect(.008, .008, p.w - .008, .125, (88, 126, 160)), p.poly([(.008, .125), (.05, .07), (.08, .100), (.115, .055), (p.w - .008, .125)], (70, 96, 84)), p.dot(.118, .034, .012, (246, 226, 170)), p.hand(.012, .138, "SUMMER PARTY", .012, (40, 60, 120), .0011, 3), p.hand(.012, .162, "BRING THE KIDS", .010, (40, 60, 120), .0010, 4)), T(.02, -.215, Z + .0014) @ RZ(-2.5), "print", 2600, .008)
    for i, x in enumerate((.20, .245, .29, .335)): hook(x, -.14); sc.tube([(x + .009 * math.cos(a), -.155 + .009 * math.sin(a), Z + .012) for a in [2 * math.pi * j / 14 for j in range(14)]], .0015, "steel", seg=6, closed=True, **k); sc.rbox((.016, .040, .002), .003, "brass" if i % 2 else "metal_light", T(x, -.184, Z + .013), .0006, **k); sc.print_(.030, .015, lambda p, i=i: (p.fill(PAPER), p.text(p.w / 2, p.h / 2, ["ROOF", "LIFT", "GATE", "TANK"][i], .0080, INK, "b", "mm")), T(x, -.118, Z + .0008), "print", 4200)      # keys
    # inspection mirror and roll of cable ties
    for i in range(9): sc.rod((.46 + i * .006, -.10 + .004 * (i % 2), Z + .010 + .004 * (i % 3)), (.45 + i * .009, -.34, Z + .010), .0016, "plastic_black" if i % 3 else "cable_white", 5, wear=0, **k)
    sc.rbox((.085, .030, .030), .006, "metal_light", T(.482, -.17, Z + .015), .003, **k)

def meter(sc):
    k = dict(tess=0)
    with sc.at(T(0, .021, 0) @ RX(-90)):
        sc.rbox((.092, .185, .040), .012, "yellow", None, .006, wear=.6, **k); sc.rbox((.076, .165, .004), .006, "plastic_black", T(0, 0, .021), .001, **k); sc.rbox((.064, .038, .002), .003, "lcd", T(0, .052, .0238), .0005, wear=0, **k); sc.cyl(.021, .012, "plastic_black", T(0, -.012, .027) @ RX(90), 28, .003, **k); sc.box((.003, .018, .002), "white_gloss", T(.0, -.006, .0335), 0, wear=0, **k)
        sc.print_(.060, .034, lambda p: (p.fill((158, 172, 150)), p.text(p.w - .004, p.h * .56, "229.8", .024, (24, 30, 26), "mb", "rm"), p.text(.004, .007, "V~", .008, (24, 30, 26), "b", "lm")), T(0, .052, .0250), "print_gloss", 4200)
        for x, c in ((-.024, "red"), (.0, "cable_black"), (.024, "cable_black")): sc.cyl(.0068, .006, c, T(x, -.066, .025) @ RX(90), 14, .001, wear=0, **k)
    for x, c, e in ((-.024, "red", (-.16, .004, .02)), (.0, "cable_black", (-.13, .004, .10))): sc.tube(smooth([(x, .046, .066), (x, .056, .085), (x - .03, .012, .13), (x - .09, .004, .11), e], 7), .0024, c, seg=6, wear=0, **k); sc.rod(e, (e[0] - .075, .008, e[2] - .03), .0052, c, 10, wear=0, **k); sc.rod((e[0] - .075, .008, e[2] - .03), (e[0] - .10, .008, e[2] - .04), .0012, "steel", 6, **k)

def fuses(sc, m):
    k = dict(tess=0)
    with sc.at(m):
        sc.boxa((-.085, 0, -.055), (.085, .003, .055), "cable_blue", .001, wear=0, **k); [sc.boxa(a, b_, "cable_blue", .001, wear=0, **k) for a, b_ in (((-.085, 0, -.055), (-.082, .032, .055)), ((.082, 0, -.055), (.085, .032, .055)), ((-.085, 0, -.055), (.085, .032, -.052)), ((-.085, 0, .052), (.085, .032, .055)), ((-.001, 0, -.05), (.001, .028, .05)))]
        r = random.Random(12)
        for i in range(16): x, z, y = r.uniform(-.066, .066), r.uniform(-.036, .036), .009 + .008 * (i // 8); a = r.uniform(-50, 50); M_ = T(x, y, z) @ RY(a) @ RZ(90); sc.cyl(.0050, .030, "ivory", M_, 12, 0, wear=0, **k); [sc.cyl(.0056, .007, "brass" if i % 3 else "metal_light", M_ @ T(0, s_ * .0135, 0), 12, .0006, **k) for s_ in (-1, 1)]

def coil(sc, m):
    r = random.Random(4); sc.tube([tuple(m @ Vector(((.125 + r.uniform(-.004, .004) + .010 * (i // 24 % 2)) * math.cos(i * math.pi / 12), .010 + .0035 * (i / 24) * 2.2, (.105 + r.uniform(-.004, .004)) * math.sin(i * math.pi / 12)))) for i in range(24 * 7)], .0050, "cable_grey", seg=6, tess=0, wear=0)

def spare_module(sc, b, i):
    """A server module in an antistatic bag tray; each is a movable part."""
    k = dict(tess=0); keep = sc.group; x = -.72 + .0; m = T(-.70, .90 + .012 + i * .052, .30) @ RY((-3, 2, -1)[i]); g = "spare%d" % (i + 1); sc.group = keep + "-" + g; b.frames[sc.group] = sc.M() @ m; b.part(g, m, "spare", {"size": [.26, .05, .40], "offset": [0, .024, 0], "words": ["Take a spare server module", ""]})
    with sc.at(m):
        sc.boxa((-.12, 0, -.18), (.12, .044, .16), "metal_light", .002, **k); sc.rbox((.24, .044, .012), .002, "server_black", T(0, .022, .166), .001, **k); sc.box((.16, .030, .002), "perf_dark", T(-.025, .020, .1725), 0, **k); sc.boxa((.085, .010, .170), (.108, .034, .186), "marker_blue", .003, **k); sc.print_(.15, .10, lambda p: (p.fill((236, 234, 224)), p.rect(0, 0, p.w, .022, (34, 84, 150)), p.text(p.w / 2, .011, "SPARE SERVER", .0125, (240, 240, 232), "b", "mm"), p.text(.008, .040, "Fits: any machine", .0100, INK, "r", "lm"), p.text(.008, .056, "in rack A or B", .0100, INK, "r", "lm"), p.text(.008, .080, "Tested OK", .0100, (30, 110, 70), "b", "lm")), T(0, .0446, -.02) @ RX(-90), "print", 3200); [sc.screw(T(x_, .044, z_) @ RX(-90), .003, "steel", "cross") for x_ in (-.108, .108) for z_ in (-.165, .145)]
    sc.group = keep

def torch(sc, b, m):
    """Big rubber torch, head down in a spring clip. The torch itself is a movable part whose origin is its middle and whose beam leaves along -z."""
    k = dict(tess=0)
    with sc.at(m): sc.boxa((-.025, -.02, -.036), (.025, .06, -.030), "metal_light", .002, **k); [sc.tube(smooth([(0, y, -.032), (sx * .030, y, -.022), (sx * .034, y, .004), (sx * .022, y, .022)], 5), .003, "steel", seg=8, **k) for sx in (-1, 1) for y in (.0, .04)]; sc.plate("TORCH", T(0, .155, -.036), .0110, "yellow")
    keep = sc.group; sc.group = keep + "-torch"; mm = m @ RX(-90); b.frames[sc.group] = sc.M() @ mm; b.part("torch", mm, "torch", {"size": [.09, .09, .27], "offset": [0, 0, -.02], "words": ["Take the torch", "Hang the torch back"]})
    with sc.at(mm):
        A = RX(-90)   # lathe axis y -> -z
        sc.lathe([(0, -.118), (.018, -.118), (.0215, -.112), (.0215, .055), (.026, .070), (.037, .092), (.040, .100), (.040, .128), (.036, .131)], "rubber", A, 30, wear=.4, **k); [sc.lathe([(.0216, y), (.0232, y + .002), (.0232, y + .006), (.0216, y + .008)], "rubber", A, 24, **k) for y in [-.10 + i * .014 for i in range(10)]]
        sc.lathe([(.0405, .108), (.0412, .110), (.0412, .120), (.0405, .122)], "yellow", A, 30, wear=0, **k); sc.lathe([(.036, .131), (.030, .112), (.010, .095), (0, .093)], "chrome", A, 26, wear=0, **k); sc.lathe([(0, .127), (.036, .127)][::1], "torch_glass", A, 24, wear=0, **k); sc.rbox((.014, .030, .006), .004, "red", T(0, .0235, .0) @ RX(-90), .002, wear=0, **k)
        sc.tube(smooth([(0, .0, .118), (.012, -.02, .135), (.004, -.045, .145), (-.010, -.02, .137), (0, 0, .118)], 6), .0016, "cable_yellow", seg=6, wear=0, **k)
    sc.group = keep
