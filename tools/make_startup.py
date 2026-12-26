#!/usr/bin/env python3
"""Builds the boards with which the tower is switched on by hand: the station console in the radar room, the isolator in the equipment room and the checklists.
   python3 tools/make_startup.py [--fast]    -> assets/startup/*.glb, assets/startup/atlas.png, systems/startup/places.gd      (--fast: no light bake)
Same workshop as tools/make_plant.py. Switches and lamps are only placed here; what they do is written beside them and runs on systems/startup/startup.gd."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_plant_kit as kit
kit.ATLAS = kit.Atlas(3072, 2560); kit.OUT = os.path.join(kit.ROOT, "assets", "startup")
from make_plant_kit import *
from make_plant_gear import skin, louvre, heading, GEAR
from make_plant_cab import dzus, legend, line, CREAM, DARK
import make_plant as mp

FAST = "--fast" in sys.argv; RAD = 45.5; R0 = T(0, RAD, 0)
W, PW = 1.62, .530                                                       # console and one of its three columns
P0, P1 = (.500, .740), (.170, 1.030)                                     # the sloped desk: front edge and back edge as (z, y)
SLOPE = math.degrees(math.atan2(P1[1] - P0[1], P0[0] - P1[0])); SL_LEN = math.hypot(P1[1] - P0[1], P0[0] - P1[0])
UP_Y0, UP_Y1, UP_Z = 1.046, 1.836, .165
COL = (-PW, 0.0, PW)
def upright(i): return T(COL[i], (UP_Y0 + UP_Y1) / 2, UP_Z)
def desk(i): return T(COL[i], (P0[1] + P1[1]) / 2, (P0[0] + P1[0]) / 2) @ RX(-(90 - SLOPE))
Z = .012                                                                 # how far a module stands proud
SETS = (("DEL", "DELIVERY"), ("GND", "GROUND"), ("TWR", "TOWER"), ("APP", "APPROACH"), ("EMG", "EMERGENCY"))
REGS = (("rwy_n", "RUNWAY 09L/27R"), ("rwy_s", "RUNWAY 09R/27L"), ("als_n", "APPROACH 09L/27R"), ("als_s", "APPROACH 09R/27L"), ("twy", "TAXIWAYS"), ("stop", "STOP BARS"))
ENDS = ("09L", "27R", "09R", "27L")
GROUPS = ("power", "computers", "radios", "weather", "radar", "lights", "beams", "checks")


def module(sc, w, h, title):
    """One drawer of the console: charcoal plate, rounded edge, quarter-turn screws, two handles, title."""
    sc.rbox((w - .004, h - .004, .005), .005, "rubber", T(0, 0, .0025), .001, tess=0, wear=0); sc.rbox((w - .010, h - .010, Z - .002), .005, "panel", T(0, 0, (Z + .002) / 2), .0022, tess=.10)
    for sx in (-1, 1):
        for sy in (-1, 1): dzus(sc, T(sx * (w / 2 - .016), sy * (h / 2 - .016), Z))
    sc.plate(title, T(0, h / 2 - .024, Z), .0125, "black")
    return Z

def rule(sc, y, x0=-.245, x1=.245): line(sc, x0, x1, y, Z)
def small(sc, x, y, t, s=.0062): legend(sc, x, y, Z, t, s, font="r")


def cabinet(sc, b):
    """The steel body of the console with its cheeks, doors, air slots, kick plate and cable duct."""
    k = dict(tess=0); b.solid(-W / 2, 0, 0, W / 2, P1[1], P1[0]); b.solid(-W / 2, 0, 0, W / 2, P0[1], P0[0]); b.solid(-W / 2, P1[1], 0, W / 2, UP_Y1, UP_Z)
    prof = [(0, .10), (P0[0] - .02, .10), (P0[0] - .02, P0[1] - .055), (P0[0], P0[1] - .035), (P0[0], P0[1]), (P1[0], P1[1]), (UP_Z, UP_Y0), (UP_Z, UP_Y1), (0, UP_Y1)]
    sc.prism([(z - .004 if z > .01 else z, y) for z, y in prof], W - .044, GEAR, RY(-90), .0, tess=.12, smooth=20)
    for sx in (-1, 1):                                                   # cheeks: 22 mm painted board with a worn edge
        e = [(0, 0), (P0[0] + .012, 0), (P0[0] + .012, P0[1] + .010), (P1[0] + .016, P1[1] + .016), (UP_Z + .014, UP_Y0 + .004), (UP_Z + .014, UP_Y1 + .010), (0, UP_Y1 + .010)]
        sc.prism(e, .022, "paint_blue", T(sx * (W / 2 - .011), 0, 0) @ RY(-90), .003, tess=.12, smooth=20)
    sc.boxa((-W / 2 + .02, 0, .02), (W / 2 - .02, .10, P0[0] - .06), "paint_dark", .003)
    for i in range(3):                                                   # three doors underneath, with air slots
        x = COL[i]
        with sc.at(T(x, 0, P0[0] - .020)): skin(sc, -PW / 2 + .006, .125, PW / 2 - .006, .675, .010, GEAR, "l" if i < 2 else "r", 1)
        louvre(sc, T(x, .245, P0[0] - .010), .30, .11, 7); sc.plate(("RADIO SETS", "RADAR|high voltage inside", "LIGHTING CONTROL")[i], T(x, .575, P0[0] - .010), .0115, "black" if i != 1 else "yellow")
    sc.warning(T(.0, .44, P0[0] - .0095), .10)
    sc.tube(smooth([(-W / 2 + .06, P0[1] - .075, P0[0] + .004), (-W / 2 + .06, P0[1] - .075, P0[0] + .040), (W / 2 - .06, P0[1] - .075, P0[0] + .040), (W / 2 - .06, P0[1] - .075, P0[0] + .004)], 5), .0095, "steel", seg=12, **k)      # grab rail
    sc.boxa((-W / 2 + .03, UP_Y1 - .002, .012), (W / 2 - .03, UP_Y1 + .030, .110), "metal_light", .003, **k)                                             # cable duct on the top
    for i in range(6): sc.screw(T(-W / 2 + .12 + i * (W - .24) / 5, UP_Y1 + .014, .110), .0034, "steel", "cross")
    sc.plate("STATION CONTROL", T(0, UP_Y1 + .014, .110), .0135, "black", h=.024, screws=False)
    # a pencil and a strip of tape somebody left
    with sc.at(desk(1) @ T(.0, -.206, Z + .004)): sc.cyl(.0036, .150, "yellow", RZ(90), 6, 0, tess=0, wear=0, smooth=10)


def radios(sc, b):
    h = UP_Y1 - UP_Y0; module(sc, PW, h, "RADIOS")
    for i, (id, name) in enumerate(SETS):
        y = .272 - i * .098; lo = id.lower(); rule(sc, y + .044)
        legend(sc, -.250 + ATLAS_W(name, .0080) / 2, y + .032, Z, name, .0080)
        b.ctl(lo + "_on", "toggle", (-.226, y - .010, Z), "", {"what": "Power of the %s radio" % name.lower(), "plate": False, "seed": 300 + i}, 'radio_on["%s"]' % id, 'radio_power("%s", v)' % id)
        b.lamp(lo + "_ready", "led", (-.186, y - .010, Z), "", {"size": .006, "color": "green", "seed": i}, 'radio_lamp("%s")' % id, tell='radio_words("%s")' % id)
        b.lamp(lo + "_act", "seven", (-.118, y - .006, Z), "", {"digits": 7, "size": .0145, "color": "amber", "plate": False}, 'radio_digits("%s", true)' % id); small(sc, -.118, y - .030, "ACTIVE")
        b.ctl(lo + "_swap", "button", (-.040, y - .006, Z), "", {"what": "Swap the %s frequencies" % name.lower(), "action": "bring the right-hand frequency into use", "plate": False, "color": "white", "seed": 310 + i}, "", 'radio_swap("%s")' % id); small(sc, -.040, y - .036, "SWAP")
        b.lamp(lo + "_stb", "seven", (.036, y - .006, Z), "", {"digits": 7, "size": .0145, "color": "green", "plate": False}, 'radio_digits("%s", false)' % id); small(sc, .036, y - .030, "NEXT")
        b.ctl(lo + "_mhz", "knob", (.112, y - .004, Z), "", {"what": "%s, whole MHz" % name.capitalize(), "min": 118, "max": 136, "step": 1, "unit": " MHz", "plate": False, "seed": 320 + i}, 'radio_mhz("%s")' % id, 'radio_tune("%s", v, -1.0)' % id); small(sc, .112, y - .036, "MHz")
        b.ctl(lo + "_khz", "knob", (.166, y - .004, Z), "", {"what": "%s, thousandths" % name.capitalize(), "min": 0, "max": 975, "step": 25, "unit": " kHz", "plate": False, "seed": 330 + i}, 'radio_khz("%s")' % id, 'radio_tune("%s", -1.0, v)' % id); small(sc, .166, y - .036, "kHz")
        b.ctl(lo + "_test", "button", (.224, y - .004, Z), "", {"what": "Radio check on %s" % name.lower(), "action": "call Ops 1 and listen for the answer", "shape": "square", "plate": False, "color": "blue", "seed": 340 + i}, "", 'radio_check("%s")' % id, lit='checked.has("%s")' % id); small(sc, .224, y - .036, "TEST")
    y = -.262; rule(sc, y + .068)
    b.ctl("squelch", "knob", (-.206, y, Z), "Squelch", {"min": 0, "max": 10, "step": 1, "marks": 6, "what": "Squelch"}, "squelch", "set_squelch(v)")
    b.ctl("tx_power", "rotary", (-.118, y, Z), "Power", {"positions": ["Low", "High"], "values": ["LOW", "HIGH"], "what": "Transmitter power"}, "tx_power", "set_tx_power(v)")
    b.ctl("radio_set", "rotary", (-.034, y, Z), "Set", {"positions": ["Main", "Stby"], "values": ["MAIN", "STANDBY"], "what": "Radio set for all desks"}, "radio_set()", "set_radio_set(v)")
    b.ctl("aerial", "rotary", (.050, y, Z), "Aerial", {"positions": ["Roof", "Mast"], "values": ["ROOF", "MAST"], "what": "Radio aerial"}, "aerial", "set_aerial(v)")
    b.lamp("swr", "gauge", (.180, y + .002, Z), "Returned", {"min": 0, "max": 100, "unit": "%", "marks": 5, "zones": [[0, 20, "green"], [45, 100, "red"]], "size": .112}, "returned()", tell='"%d %% of the radio power comes back from the aerial. Below 20 is good" % int(returned())')
    small(sc, -.075, -.342, "EMERGENCY LISTENS ON 121.500 ALL DAY", .0066)


def radar(sc, b):
    h = UP_Y1 - UP_Y0; module(sc, PW, h, "APPROACH RADAR")
    for x, id, lab, o, g, t in ((-.166, "rpm", "Aerial", {"min": 0, "max": 15, "unit": "rpm", "marks": 6, "zones": [[11.5, 13.5, "green"]]}, "rpm", '"The aerial turns %.1f times a minute. 12.5 is normal" % rpm'),
                                (0, "kv", "High voltage", {"min": 0, "max": 30, "unit": "kV", "marks": 7, "zones": [[23, 26, "green"], [28, 30, "red"]]}, "kv", '"%.1f kilovolts on the transmitter" % kv'),
                                (.166, "echo", "Receiver", {"min": 0, "max": 100, "unit": "%", "marks": 5, "zones": [[40, 70, "green"], [85, 100, "red"]]}, "echo()", "echo_words()")):
        b.lamp("radar_" + id, "gauge", (x, .235, Z), lab, {**o, "size": .150}, g, tell=t)
    rule(sc, .142)
    for x, id, lab, c, g in ((-.186, "warm", "Warming", "amber", 'radar_lamp("warm")'), (-.106, "ready", "Ready", "green", 'radar_lamp("ready")'), (-.026, "air", "On the air", "blue", 'radar_lamp("air")'), (.054, "trip", "Tripped", "red", 'radar_lamp("trip")')): b.lamp("radar_" + id, "pilot", (x, .094, Z), lab, {"color": c, "plate_min": "Vector2(0.07, 0.056)"}, g)
    b.lamp("radar_count", "seven", (.180, .096, Z), "Seconds left", {"digits": 3, "size": .026, "color": "amber"}, "warm_left()"); rule(sc, .046)
    b.ctl("radar_turn", "toggle", (-.196, -.020, Z), "Aerial", {"what": "Motor of the radar aerial", "plate_min": "Vector2(0.066, 0.074)"}, "turning", "set_turning(v)")
    b.ctl("radar_tx", "rotary", (-.060, -.020, Z), "Transmitter", {"positions": ["Off", "Warm", "On air"], "values": ["OFF", "WARM", "AIR"], "what": "Radar transmitter"}, "radar_tx", "set_radar_tx(v)")
    b.ctl("radar_reset", "button", (.066, -.020, Z), "Reset", {"what": "Radar reset", "color": "red", "action": "clear the trip"}, "", "reset_radar()", lit="radar_trip != \"\"")
    sc.warning(T(.186, -.018, Z + .0006), .086, None); small(sc, .186, -.072, "25 000 VOLTS", .0072); rule(sc, -.082)
    b.ctl("radar_gain", "knob", (-.150, -.150, Z), "Gain", {"min": 0, "max": 10, "step": 1, "marks": 6, "what": "Receiver gain", "plate_min": "Vector2(0.09, 0.09)"}, "gain", "set_gain(v)")
    b.ctl("radar_rain", "knob", (-.030, -.150, Z), "Rain filter", {"min": 0, "max": 10, "step": 1, "marks": 6, "what": "Rain filter", "plate_min": "Vector2(0.09, 0.09)"}, "rain_filter", "set_rain_filter(v)")
    def note(p):
        p.fill((240, 238, 230)); p.rect(0, 0, p.w, .020, (150, 26, 22)); p.text(p.w / 2, .010, "BEFORE YOU GO ON AIR", .0088, (244, 240, 232), "b", "mm")
        for i, t in enumerate(("1  Turn the aerial first.", "2  WARM, until the green lamp.", "3  Then ON AIR.", "4  Gain until the needle is green.")): p.text(.008, .031 + i * .0136, t, .0084, (30, 32, 36), "r", "lm")
    sc.print_(.186, .086, note, T(.140, -.152, Z + .0006), "print_gloss", 4200); [sc.screw(T(.140 + sx * .088, -.152 + sy * .038, Z + .0006), .0022) for sx in (-1, 1) for sy in (-1, 1)]
    rule(sc, -.214)
    def mimic(p):                                                        # what is connected to what, from the aerial to the scope
        p.fill(DARK); c = CREAM; y = p.h * .50; n = ("AERIAL", "SWITCH", "RECEIVER", "COMPUTER", "SCOPES"); w = .078; g = (p.w - 5 * w - .008) / 4
        for i, t in enumerate(n):
            x = .004 + i * (w + g); p.rrect(x, y - .013, x + w, y + .013, .003, None, c, .0009); p.text(x + w / 2, y, t, .0078, c, "b", "mm")
            if i: p.line([(x - g, y), (x, y)], c, .0010); p.poly([(x - .001, y), (x - .008, y - .0036), (x - .008, y + .0036)], c)
        x = .004 + w + g + w / 2; p.line([(x, y + .013), (x, y + .030)], c, .0010); p.rrect(x - w / 2 - .012, y + .030, x + w / 2 + .012, y + .052, .003, None, c, .0009); p.text(x, y + .041, "TRANSMITTER", .0078, c, "b", "mm")
    sc.print_(.470, .130, mimic, T(0, -.300, Z + .0004), "engrave", 4000)


def lights(sc, b):
    h = UP_Y1 - UP_Y0; module(sc, PW, h, "RUNWAY AND TAXI LIGHTS")
    for i, (id, name) in enumerate(REGS):
        x = (-.130, .130)[i % 2]; y = .262 - (i // 2) * .152; rule(sc, y + .066, x - .118, x + .118)
        legend(sc, x, y + .053, Z, "%d  %s" % (i + 1, name), .0078)
        b.lamp("amps_" + id, "gauge", (x - .080, y - .008, Z), "", {"min": 0, "max": 8, "unit": "A", "marks": 5, "zones": [[2.6, 6.8, "green"]], "size": .080}, 'amps("%s")' % id, tell='amps_words("%s")' % id)
        b.ctl("reg_" + id, "rotary", (x + .042, y - .008, Z), "", {"positions": ["Off", "1", "2", "3", "4", "5", "Tower"], "values": [0, 1, 2, 3, 4, 5, 6], "what": name.capitalize().replace("09l/27r", "09L/27R").replace("09r/27l", "09R/27L") + " lights", "seed": 360 + i}, 'regs["%s"]' % id, 'set_reg("%s", v)' % id)
    y = -.262; rule(sc, y + .070)
    b.lamp("lamp_fault", "gauge", (-.180, y, Z), "Dark lamps", {"min": 0, "max": 20, "unit": "%", "marks": 5, "zones": [[0, 5, "green"], [10, 20, "red"]], "size": .118}, "dark_lamps()", tell="dark_words()")
    b.ctl("fault_sel", "rotary", (-.050, y, Z), "Circuit", {"positions": ["1", "2", "3", "4", "5", "6"], "values": [0, 1, 2, 3, 4, 5], "what": "Lamp meter, circuit"}, "fault_sel", "set_fault_sel(v)")
    def note(p):
        p.fill((240, 238, 230)); p.rect(0, 0, p.w, .018, (34, 74, 122)); p.text(p.w / 2, .009, "WHO DECIDES?", .0085, (240, 240, 236), "b", "mm")
        for i, t in enumerate(("1 to 5: this board, for tests.", "TOWER: the light desk upstairs.", "Leave all six on TOWER.")): p.text(.007, .029 + i * .0140, t, .0082, (30, 32, 36), "r", "lm")
    sc.print_(.176, .070, note, T(.140, y, Z + .0006), "print_gloss", 4200); [sc.screw(T(.140 + sx * .083, y + sy * .030, Z + .0006), .0022) for sx in (-1, 1) for sy in (-1, 1)]


def weather(sc, b):
    h = SL_LEN; module(sc, PW, h, "WEATHER AND ALTIMETERS")
    b.ctl("sensors", "toggle", (-.216, .078, Z), "Sensors", {"what": "Weather sensors", "plate_min": "Vector2(0.060, 0.074)"}, "sensors", "set_sensors(v)")
    b.lamp("baro", "seven", (-.112, .092, Z), "Sensor", {"digits": 5, "size": .0185, "color": "white"}, "baro_digits()", tell="baro_words()")
    for i, x in ((1, .030), (2, .150)):
        b.lamp("alt%d" % i, "seven", (x, .092, Z), "Altimeter %d" % i, {"digits": 5, "size": .0185, "color": "green"}, "alt_digits(%d)" % (i - 1))
        b.ctl("alt%d_set" % i, "knob", (x, .014, Z), "", {"what": "Altimeter %d" % i, "min": 27.5, "max": 31.5, "step": .01, "digits": 2, "unit": " inches", "plate": False, "seed": 380 + i}, "alt[%d]" % (i - 1), "set_alt(%d, v)" % (i - 1)); small(sc, x, -.016, "SET %d" % i, .0070)
    b.lamp("alt_ok", "led", (.226, .092, Z), "Agree", {"side": "below", "size": .007}, "alt_lamp()", tell="alt_words()")
    rule(sc, -.036)
    b.ctl("wind_sel", "rotary", (-.182, -.098, Z), "Wind mast", {"positions": list(ENDS), "values": list(ENDS), "what": "Wind mast"}, "wind_sel", "set_wind_sel(v)")
    b.lamp("wind_read", "seven", (-.044, -.092, Z), "Wind, knots", {"digits": 6, "size": .0185, "color": "white"}, "wind_digits()", tell="wind_words()")
    b.ctl("atis_rec", "button", (.082, -.098, Z), "Record ATIS", {"what": "Weather recording for pilots (ATIS)", "color": "red", "action": "record a new one", "plate_min": "Vector2(0.080, 0.070)"}, "", "record_atis()", lit="recording > 0.0")
    b.lamp("atis_on", "pilot", (.190, -.094, Z), "ATIS playing", {"color": "green"}, "atis_done and voice_ok()", tell="atis_words()")


def beams(sc, b):
    h = SL_LEN; module(sc, PW, h, "LANDING BEAMS")
    for i, e in enumerate(ENDS):
        x = (-.192, -.066, .066, .192)[i]; sc.plate(e, T(x, .136, Z), .0125, "white", screws=False)
        b.lamp("beam_" + e, "pilot", (x, .086, Z), "On the air", {"color": "green", "plate_min": "Vector2(0.076, 0.056)"}, 'beam_lamp("%s")' % e, tell='beam_words("%s")' % e)
        b.ctl("beam_on_" + e, "toggle", (x, .014, Z), "Beam", {"what": "Landing beam %s" % e, "plate_min": "Vector2(0.060, 0.074)", "seed": 400 + i}, 'beam("%s")' % e, 'set_beam("%s", v)' % e)
        b.ctl("beam_tx_" + e, "rotary", (x, -.066, Z), "Transmitter", {"positions": ["1", "2"], "values": [1, 2], "what": "Transmitter of beam %s" % e, "seed": 410 + i}, 'beam_tx("%s")' % e, 'set_beam_tx("%s", v)' % e)
    for x, t in ((-.129, "RUNWAY NORTH"), (.129, "RUNWAY SOUTH")): line(sc, x - .105, x + .105, .158, Z)
    sc.box((.0010, .28, .0003), "ivory", T(0, .008, Z + .00015), 0, tess=0, wear=0); rule(sc, -.112)
    b.ctl("listen", "button", (-.196, -.158, Z), "Listen", {"what": "Name of the beam in Morse code", "color": "blue", "action": "hear it"}, "", "listen()", lit="morse_on()")
    b.lamp("monitor", "gauge", (-.100, -.160, Z), "", {"min": 0, "max": 100, "unit": "%", "marks": 3, "zones": [[90, 100, "green"]], "size": .076}, "monitor", tell="monitor_words()"); small(sc, -.030, -.146, "MONITOR", .0072)
    small(sc, .118, -.150, "ONE BEAM FOR EACH RUNWAY.", .0076); small(sc, .118, -.166, "SWITCH ONE OFF BEFORE THE OTHER.", .0076)


def station(sc, b):
    h = SL_LEN; module(sc, PW, h, "CHECKS")
    for i, g in enumerate(GROUPS):
        b.lamp("group_" + g, "tile", (-.214 + (i % 4) * .074, .134 - (i // 4) * .046, Z), "", {"lines": [g.capitalize()], "w": .070, "h": .042, "color": "green"}, 'group_lamp("%s")' % g, tell='group_words("%s")' % g)
    rule(sc, .056, -.250, .060)
    b.lamp("clock", "seven", (-.170, .016, Z), "Station clock", {"digits": 8, "size": .0185, "color": "amber"}, "clock_digits()", tell="clock_words()")
    b.ctl("sync", "button", (-.040, .014, Z), "Sync", {"what": "Clock", "color": "white", "action": "set it by the time signal"}, "", "sync_clock()", lit="synced")
    rule(sc, -.034, -.250, .060)
    b.ctl("recorder", "toggle", (-.214, -.092, Z), "Recorder", {"what": "Voice recorder", "plate_min": "Vector2(0.064, 0.074)"}, "recorder", "set_recorder(v)")
    b.lamp("rec_lamp", "led", (-.170, -.092, Z), "", {"color": "red", "size": .007}, "rec_lamp()", tell="rec_words()")
    b.ctl("lamps", "button", (-.120, -.092, Z), "Lamp test", {"what": "Lamp test", "color": "amber", "action": "light every warning lamp"}, "", "test_lamps()", lit="lamps_tested")
    b.ctl("obstruction", "toggle", (-.040, -.092, Z), "Red lights", {"what": "Red warning lights and beacon on the roof", "plate_min": "Vector2(0.066, 0.074)"}, "obstruction", "set_obstruction(v)")
    b.ctl("cooling", "rocker", (.036, -.092, Z), "Air", {"what": "Cooling of the computers"}, "cooling()", "set_cooling(v)")
    # the last switch has a field of its own, framed in red and white
    n = 22; x0, x1, y0, y1 = .092, .246, -.150, .150
    def stripes(p):
        p.fill((226, 224, 214)); s = .016
        for i in range(-20, 40): p.poly([(i * 2 * s, 0), (i * 2 * s + s, 0), (i * 2 * s + s - p.h, p.h), (i * 2 * s - p.h, p.h)], (176, 34, 28))
    sc.print_(x1 - x0, y1 - y0, stripes, T((x0 + x1) / 2, (y0 + y1) / 2, Z + .0004), "print", 3000); sc.rbox((x1 - x0 - .020, y1 - y0 - .020, .003), .004, "panel", T((x0 + x1) / 2, (y0 + y1) / 2, Z + .0015), .0008, tess=0)
    b.lamp("open_lamp", "pilot", ((x0 + x1) / 2, .096, Z + .003), "Tower open", {"color": "green", "light": True, "light_range": 0.45, "light_energy": 0.02}, 'open_lamp()')
    b.ctl("open", "toggle_guard", ((x0 + x1) / 2, -.032, Z + .003), "Open the tower", {"positions": ["Closed", "Open"], "values": [False, True], "what": "The tower", "color": "red"}, "is_open", "open_tower(v)")


def console(sc, b):
    cabinet(sc, b)
    for m, f in ((upright(0), radios), (upright(1), radar), (upright(2), lights), (desk(0), weather), (desk(1), beams), (desk(2), station)): sc.push(m); f(sc, b); sc.pop()


def isolator(sc, b):
    """Where the electricity of the town enters the building."""
    w, h, d = .48, .66, .16; k = dict(tess=0); b.solid(-w / 2, -h / 2, 0, w / 2, h / 2, d)
    sc.boxa((-w / 2, -h / 2, 0), (w / 2, h / 2, d - .014), GEAR, .006); skin(sc, -w / 2, -h / 2, w / 2, h / 2, d, GEAR, "l", 2); heading(sc, T(0, h / 2 - .044, d), "INCOMING SUPPLY", "400 volts from the town", .34)
    b.lamp("in_volts", "gauge", (-.100, .165, d), "Volts", {"min": 0, "max": 500, "unit": "V", "marks": 6, "zones": [[380, 420, "green"]], "size": .118}, "line_volts()", tell='"%d volts arrive from the town" % int(line_volts())')
    b.lamp("in_hz", "gauge", (.100, .165, d), "Hertz", {"min": 45, "max": 55, "unit": "Hz", "marks": 6, "zones": [[49.5, 50.5, "green"]], "size": .118}, "line_hz()", tell='"%.1f hertz" % line_hz()')
    for i, x in enumerate((-.110, 0, .110)): b.lamp("phase%d" % (i + 1), "pilot", (x, .052, d), "Line %d" % (i + 1), {"color": ("red", "yellow", "blue")[i]}, "line_volts() > 200.0")
    b.ctl("isolator", "lever", (-.070, -.110, d), "Isolator", {"positions": ["Off", "On"], "what": "Isolator of the incoming supply"}, "isolator", "set_isolator(v)")
    def rule_(p):
        p.fill((240, 238, 230)); p.rect(0, 0, p.w, .020, (150, 26, 22)); p.text(p.w / 2, .010, "ORDER", .0090, (244, 240, 232), "b", "mm")
        for i, t in enumerate(("1  Isolator", "2  Main breaker", "3  Batteries", "4  Generator")): p.text(.008, .032 + i * .0150, t, .0088, (30, 32, 36), "r", "lm")
    sc.print_(.120, .094, rule_, T(.130, -.100, d + .0008), "print_gloss", 4200); sc.warning(T(-.0, -.245, d + .0008), .070, "Never move it under load|open the main breaker first")
    for x in (-.14, 0, .14): sc.gland(T(x, h / 2, .07) @ RX(-90), .015, "brass"); sc.tube(smooth([(x, h / 2 + .02, .07), (x, h / 2 + .40, .07), (x, h / 2 + .74, .085), (x, h / 2 + 1.05, .10)], 5), .0125, "cable_black", seg=10, wear=0, **k)


CHECK = [   # group, lines of the wall card (what, where)
    ("power", "Power", ["Isolator ON", "Main breaker ON", "Batteries ON", "Generator: RUN, wait, AUTO"]), ("computers", "Computers", ["Breakers with a down handle: ON", "Cooling ON", "Network A and B, wait for green", "All other computers"]),
    ("radios", "Radios", ["Five sets ON, warm up 20 s", "Frequencies as on the card", "Squelch 3 to 6, power HIGH", "Aerial with the low needle", "TEST: Ops 1 must answer"]),
    ("weather", "Weather", ["Sensors ON", "Mast at the landing runway", "Both altimeters = sensor", "Record ATIS"]), ("radar", "Radar", ["Aerial turning", "WARM, wait for green", "ON AIR, needle in the green"]),
    ("lights", "Lights", ["All six on TOWER"]), ("beams", "Landing beam", ["Beam of the landing runway", "Monitor above 90, listen"]), ("checks", "Checks", ["Clock, recorder, lamp test", "Red lights ON"])]

def laminate(sc, w, h, draw):
    """A laminated sheet hanging on a bulldog clip."""
    sc.rbox((w + .012, h + .012, .0012), .006, "plastic_white", T(0, 0, .0036), .0003, tess=0, wear=0); sc.print_(w, h, draw, T(0, 0, .0046), "print_gloss", 3600)
    sc.boxa((-.030, h / 2 - .008, .002), (.030, h / 2 + .010, .012), "metal_dark", .003, tess=0); sc.tube(smooth([(-.016, h / 2 + .008, .010), (-.013, h / 2 + .032, .010), (.013, h / 2 + .032, .010), (.016, h / 2 + .008, .010)], 6), .0016, "steel", seg=8, tess=0); sc.screw(T(0, h / 2 + .030, 0), .0050, "steel", "cross")

def card(groups, w, h, title, foot):
    """Draws the list and returns where the tick boxes are."""
    at = {}
    lines = sum(1.35 + len(c[2]) for c in CHECK if c[0] in groups); step = (h - .064) / lines
    def draw(p):
        p.fill((246, 246, 240)); p.rect(0, 0, p.w, .036, (30, 98, 64)); p.text(p.w / 2, .024, title, .0135, (240, 240, 232), "b", "mm"); y = .046
        for g, n, ls in CHECK:
            if g not in groups: continue
            s = min(.0112, step * .62); p.rect(.010, y + step * .12, .010 + s * 1.25, y + step * .12 + s * 1.25, (255, 255, 255), (40, 44, 50), .0007); at[g] = (.010 + s * .62, y + step * .12 + s * .62, s * 1.25)
            p.text(.032, y + step * .12 + s * .62, "%d  %s" % ([c[0] for c in CHECK].index(g) + 1, n), s, (24, 26, 30), "b", "lm"); y += step * 1.18
            for t in ls: p.text(.040, y + step * .42, t, min(.0096, step * .56), (40, 42, 46), "r", "lm"); y += step
            y += step * .17
        p.text(p.w / 2, p.h - .010, foot, .0080, (110, 112, 116), "r", "mm")
    return draw, at

def tick(sc, x, y, s, name):
    """A tick with a grease pencil; the game shows it when the group is done."""
    keep = sc.group; sc.group = keep + "-tick_" + name; a = [(-.50, .02), (-.30, .16), (-.12, -.10), (.46, .66), (.58, .56), (-.10, -.46)]
    sc.prism([(p[0] * s, p[1] * s) for p in a], .0006, "red", T(x, y, .0052), 0, tess=0, wear=0); sc.group = keep

def cards(groups, w, h, title, foot):
    def f(sc, b):
        draw, at = card(groups, w, h, title, foot); laminate(sc, w, h, draw)
        for g, (x, y, s) in at.items(): b.frames[b.id + "-tick_" + g] = b.frames[b.id]; tick(sc, x - w / 2, h / 2 - y, s * 1.5, g)
        b.thing("hint_" + b.id, "hint", (0, 0, .008), (w + .01, h + .01, .010), "Checklist")
    return f

def freq_card(sc, b):
    def draw(p):
        p.fill((250, 246, 226)); p.rect(0, 0, p.w, .030, (34, 74, 122)); p.text(p.w / 2, .020, "FREQUENCIES", .0110, (240, 240, 236), "b", "mm")
        for i, (n, f) in enumerate(FREQS): p.text(.010, .043 + i * .0180, n, .0098, (30, 32, 36), "r", "lm"); p.text(p.w - .010, .043 + i * .0180, f, .0122, (20, 24, 60), "mb", "rm")
    laminate(sc, .20, .130, draw)

def freqs():
    import re
    s = open(f"{ROOT}/core/airport.gd").read(); d = dict(re.findall(r'&"(\w+)": "([\d.]+)"', s[s.index("const FREQ"):].split("\n")[0]))
    return [("Delivery", d["DEL"]), ("Ground", d["GND"]), ("Tower", d["TWR"]), ("Approach", d["APP"]), ("Emergency", "121.500")]
FREQS = freqs()
def ATLAS_W(t, s): return kit.ATLAS.width(t, "b", s)

WALL = lambda t, y: R0 @ face(270) @ T(t, y, -6.968)
PANELS = {   # id: (transform, drawing function, stands in the equipment room?)
    "console": (WALL(1.74, 0), console, False), "list_console": (WALL(.785, 1.500), cards([c[0] for c in CHECK], .220, .520, "OPENING THE TOWER", "Look at it and press to hide the hints"), False), "list_freq": (WALL(.785, 1.110), freq_card, False),
    "isolator": (R0 @ T(-1.470, 1.420, 4.166), isolator, True), "list_room": (R0 @ T(2.752, 1.560, 4.166), cards(["power", "computers"], .250, .330, "FIRST DOWN HERE", "Then upstairs: radar room, west wall"), True),
}

def write_table(book):
    f = open(f"{ROOT}/systems/startup/places.gd", "w"); w = lambda *a: print(*a, file=f); g = lambda v: mp.gd(v)
    w("class_name StartupPlaces\nextends RefCounted\n## GENERATED by tools/make_startup.py, do not edit. Every switch, lamp and sheet of the start-up boards. Positions are relative to Airport.TOWER_POS (tower coordinates).")
    w("## A transform is [origin, x axis, y axis, z axis]. get / set / lit / tell are expressions run on the Startup (systems/startup/startup.gd), v = the new value.")
    for name, d in (("PANELS", book.panels), ("CONTROLS", book.controls), ("LAMPS", book.lamps), ("THINGS", book.things)):
        w("\nconst %s := {" % name)
        for k, e in d.items():
            e = {a: v for a, v in e.items() if a not in ("m", "floor", "level", "solo")}
            if name == "PANELS": e["room"] = PANELS[k][2]
            w("\t%s: %s," % (g(k), g(e)))
        w("}")
    w("\n## Colliders: [size, transform, panel]\nconst BOXES := ["); [w("\t%s," % g(x)) for x in book.boxes]; w("]"); f.close()

def main():
    t0 = time.time(); bpy.ops.wm.read_factory_settings(use_empty=True); os.makedirs(kit.OUT, exist_ok=True); sc = Kit(); book = mp.Book()
    for id, (m, fn, room) in PANELS.items():
        sc.group = id; TESS[0] = .10; b = mp.Panel(book, sc, id, m, RAD, True); sc.push(m); fn(sc, b); sc.pop(); assert len(sc.stack) == 1, id
    sc.group = "zz"; sc.box((.01, .01, .01), "panel", T(0, 0, 0), 0, tess=0)
    print("modelled in %.0f s: %d controls, %d lamps" % (time.time() - t0, len(book.controls), len(book.lamps)), flush=True)
    kit.ATLAS.pack(sc, f"{kit.OUT}/atlas.png"); obs = build_objects(sc); res = None; solo = {g for g, _ in sc.groups if g != "zz"}
    if not FAST:
        res = bake(obs, book.frames, {"r": [], "g": [], "b": []}, 96, mp.ALBEDO, solo); denoise(obs, res, {"paint_grey": .07, "paint_dark": .05, "panel": .05})
        for n, o in obs.items():
            if n.startswith("list_"): res[o][:] = np.maximum(res[o], np.median(res[o], axis=0) * .8)      # a clip must not shade the title of its own sheet
    finish(sc, obs, book.frames, res, list(PANELS)); write_table(book); print("done in %.0f s" % (time.time() - t0))

if __name__ == "__main__": main()
