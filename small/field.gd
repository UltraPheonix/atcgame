class_name SmallField
extends RefCounted
## The small airport while it is open: one runway, one taxiway, a few stands, and one person in the tower who does everything. No radar: a plane is where its pilot says it is.
## Planes, the truck, Bay Center on the phone: whoever wants something stands in waiting(). orders(id) says what one can answer, give(id, order) says it.

signal spoke(line: Dictionary)                   ## {t, who, text, kind: pilot | you | phone | car}
signal earned(amount: int, text: String, kind: String)
signal happened(what: String, text: String)      ## close | around | wake | rule : something went wrong, or nearly

const HALF := 920.0                              ## half of the runway
const SIDE := 1900.0                             ## the circuit flies this far north of it, over the water and away from the houses
const NM := 1852.0
const LINKS := {"A1": -157.0, "A2": 799.0}       ## the two ways to the runway
const TAXI := 105.0                              ## taxiway A
const HOLD := 55.0                               ## the painted line before the runway
const LANE := 150.0                              ## the line along the stands
const GATEWAY := 72.0                           ## from taxiway A to the stands
const PARK := 178.0                              ## the nose wheel stands here
const YOU := Vector2(-60.0, 176.0)               ## the tower
const STANDS := {"1": [18.0, 1], "2": [46.0, 1], "3": [96.0, 2], "4": [136.0, 2], "5": [176.0, 2]}          ## x, 1 = small planes, 2 = also turboprops
const OUTSIDE := {"the harbour": Vector2(6200, -6900), "the lighthouse": Vector2(-7400, -5600)}
const TYPES := {"C172": {"name": "Cessna", "cruise": 54.0, "circuit": 45.0, "final": 33.0, "pax": [1, 3]}, "P28A": {"name": "Piper", "cruise": 58.0, "circuit": 46.0, "final": 35.0, "pax": [1, 3]},
	"AT76": {"name": "ATR", "cruise": 125.0, "circuit": 82.0, "final": 58.0, "pax": [38, 70]}}
## want -> [words in the list, what the pilot says when he is asked again]
const WANTS := {"first": ["comes to you", "to land"], "land": ["wants to land", "waiting for a landing clearance"], "turn": ["waits for your turn", "still downwind, when may I turn?"], "park": ["needs a stand", "where do I park?"],
	"clearance": ["wants a clearance", "ready to copy the clearance"], "taxi": ["wants to taxi", "ready to taxi"], "takeoff": ["wants to take off", "ready at the runway"], "bye": ["leaves you", "may I leave your frequency?"], "silent": ["no answer", ""]}
const PLACES := ["Bay City", "Port Ansel", "Marrow Point", "Dunes", "Skerry"]
const CARS := "Truck 1"
const CENTER := "Bay Center"

var t := 8.0 * 3600.0
var wx := {"dir": 250.0, "kt": 8.0, "vis": 10.0, "clouds": "few, at 3,000 feet", "temp": 11.0, "qnh": 30.02}
var rwy := "27"
var lamps := false
var sunset := 18.6 * 3600.0
var planes: Array[SmallPlane] = []
var plan: Array[SmallPlane] = []                 ## who comes later today, by time
var others: Array[Dictionary] = []               ## the truck and the phones: {id, kind, want, text, at, ..}
var log: Array[Dictionary] = []                  ## everything that was said
var marks := {"landings": 0, "takeoffs": 0, "around": 0, "close": 0, "late": 0, "on_time": 0}
var air_free := 0.0                              ## the frequency is taken until then
var holder := ""                                 ## who has the runway as far as the tower knows: cleared onto it, and has not said that it is free
var landed := {"cs": "", "at": -9e9, "big": false}            ## the last one that rolled or took off, for the wake behind a turboprop
var rng := RandomNumberGenerator.new()
var _queue: Array = []                           ## [who, text, kind, what follows]: only one can speak at a time
var _soon: Array = []                            ## [when, Callable]
var _truck_at := 0.0

# ================================================================== the day
## rate: planes in an hour. large: also the turboprops of Harborlink.
func open(seed_no := 1, hour := 8.0, rate := 13.0, large := true) -> SmallField:
	rng.seed = seed_no; t = hour * 3600.0; _wind_to = [wx.dir, wx.kt]; planes.clear(); plan.clear(); others.clear(); log.clear(); _queue.clear(); _soon.clear(); holder = ""; air_free = 0.0
	_truck_at = t + rng.randf_range(900.0, 1500.0); var at := t + 240.0; var n := 0; var flight := 204
	while at < (hour + 10.0) * 3600.0:
		n += 1
		if large and n % 4 == 3:
			var a := _make("HBL%d" % flight, "AT76", true, at); a.ifr = true; a.place = "Bay City"; plan.append(a)
			var b := _make("HBL%d" % (flight + 1), "AT76", false, at + rng.randf_range(1680.0, 2100.0)); b.ifr = true; b.place = a.place; b.set_meta("after", a.cs); plan.append(b); flight += 2
		else: var q := _make(_reg(), "P28A" if rng.randf() < 0.35 else "C172", rng.randf() < 0.55, at); q.stays = rng.randf() < 0.75; plan.append(q)
		at += 3600.0 / rate * rng.randf_range(0.55, 1.5)
	_sort(); return self

func _sort() -> void: plan.sort_custom(func(a: SmallPlane, b: SmallPlane) -> bool: return a.due < b.due)
func _reg() -> String:
	for i in 50:
		var s := "N%d%s" % [rng.randi_range(2, 98), ["K", "RB", "TW", "LM", "P", "VA", "GS", "D"][rng.randi() % 8]]
		if find(s) == null and not plan.any(func(x: SmallPlane) -> bool: return x.cs == s): return s
	return "N1X"
func _make(cs: String, type: String, arriving: bool, due: float) -> SmallPlane:
	var a := SmallPlane.new(); var d: Dictionary = TYPES[type]; a.cs = cs; a.type = type; a.name = d.name; a.turboprop = type == "AT76"; a.arriving = arriving; a.due = due; a.place = PLACES[rng.randi() % PLACES.size()]
	a.on_board = rng.randi_range(d.pax[0], d.pax[1]); a.squawk = "%d%d%d%d" % [rng.randi_range(1, 6), rng.randi_range(0, 7), rng.randi_range(0, 7), rng.randi_range(1, 7)]; return a

func find(cs: String) -> SmallPlane:
	for a in planes: if a.cs == cs: return a
	return null
func other(id: String) -> Dictionary:
	for o in others: if o.id == id: return o
	return {}

static func clock(s: float, seconds := false) -> String: var n := int(s) % 86400; return "%02d:%02d:%02d" % [n / 3600, n / 60 % 60, n % 60] if seconds else "%02d:%02d" % [n / 3600, n / 60 % 60]
static func ago(s: float) -> String: return "%d:%02d" % [int(s) / 60, int(s) % 60]
func wind() -> String: var q := posmod(roundi(wx.dir / 10.0) * 10, 360); return "%03d at %d" % [q if q > 0 else 360, roundi(wx.kt)] if wx.kt >= 2.5 else "calm"
func side(r := "") -> float: return 1.0 if (rwy if r == "" else r) == "27" else -1.0        ## +1: one lands towards the west
func dark() -> bool: return t > sunset

# ================================================================== who waits
## Everybody who wants something from the one person in the tower, the longest wait first: {id, what, at, kind}
func waiting() -> Array:
	var o := []
	for a in planes: if a.want != "": o.append({"id": a.cs, "what": WANTS[a.want][0], "at": a.want_at, "kind": "silent" if a.want == "silent" else "plane"})
	for x in others: if x.want != "": o.append({"id": x.id, "what": x.text, "at": x.at, "kind": x.kind})
	o.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at); return o

func next_ones(n := 5) -> Array: return plan.filter(func(a: SmallPlane) -> bool: return a.stays).slice(0, n)

# ================================================================== what one can say
static func slot(k: String, v: String, all: Array) -> Dictionary: return {"k": k, "v": v, "all": all}
static func _o(id: String, label: String, parts: Array) -> Dictionary: return {"id": id, "label": label, "parts": parts}
static func sentence(o: Dictionary) -> String:
	var s := ""
	for q: Variant in o.parts: s += q.v if q is Dictionary else q
	return s.replace("  ", " ").replace(" ,", ",").replace(" .", ".").replace(",,", ",")
static func val(o: Dictionary, k: String) -> String:
	for q: Variant in o.parts: if q is Dictionary and q.k == k: return q.v
	return ""

func _rwys() -> Array: return ["27", "09"]
func _free_stands(a: SmallPlane) -> Array:
	var size := 2 if a.turboprop else 1; var o := STANDS.keys().filter(func(s: String) -> bool: return STANDS[s][1] >= size and not planes.any(func(q: SmallPlane) -> bool: return q != a and q.stand == s))
	return o
func _ahead(a: SmallPlane) -> Array: return planes.filter(func(q: SmallPlane) -> bool: return q != a and q.said.at >= 0.0 and q.phase in [&"join", &"downwind", &"base", &"final"])
## Behind a turboprop a small plane is told about the air it leaves behind.
func _wake(a: SmallPlane) -> Variant:
	if a.turboprop or not landed.big or t - landed.at > 180.0: return ""
	return slot("wake", "", ["", "caution wake turbulence, ATR %s, " % ("just left" if landed.get("off", false) else "just landed")])

## The answers that fit, the usual one first. Nobody says which one is right: that is seen out of the window.
func orders(id: String) -> Array:
	var x := other(id); if not x.is_empty(): return _other_orders(x)
	var a := find(id); if a == null: return []
	var c := a.cs + ", "; var w := "wind %s, " % wind(); var r := slot("rwy", a.rwy if a.phase in [&"base", &"final"] else rwy, _rwys()); var hand := "right" if r.v == "27" else "left"
	var where := _o("WHERE", "Where are you?", [c, "say your position."]); var stop := _o("STOP", "Stop there", [c, "hold position."]); var o := []
	match a.phase:
		&"inbound", &"outside":
			o = [_o("JOIN", "Join the circuit", [c, "join %s downwind runway " % hand, r, ", wind %s, altimeter %.2f, report " % [wind(), wx.qnh], slot("report", "downwind", ["downwind", "base"]), "."]),
				_o("STRAIGHT", "Straight in", [c, "straight in runway ", r, ", altimeter %.2f, report " % wx.qnh, slot("miles", "3", ["3", "5"]), " miles final."]),
				_o("OUTSIDE", "Wait outside", [c, "hold over ", slot("spot", "the harbour", OUTSIDE.keys()), " at ", slot("height", "1,500", ["1,500", "2,000", "2,500"]), " feet, expect ", slot("minutes", "5", ["5", "10", "15"]), " minutes."]), where]
		&"join": o = [_o("GO_ON", "Come on in", [c, "continue, report downwind."]), _o("OUTSIDE", "Wait outside", [c, "hold over ", slot("spot", "the harbour", OUTSIDE.keys()), " at ", slot("height", "1,500", ["1,500", "2,000", "2,500"]), " feet, expect ", slot("minutes", "5", ["5", "10", "15"]), " minutes."]), where]
		&"downwind", &"base", &"final":
			o = [_o("LAND", "Cleared to land", [c, _wake(a), w, "runway ", r, ", cleared to land."])]
			if a.phase == &"downwind":
				if a.long_way: o.push_front(_o("TURN", "Turn in now", [c, "turn base now, runway ", r, "."]))
				var ahead := _ahead(a)
				if not ahead.is_empty(): o.append(_o("FOLLOW", "Follow the other one", [c, "number ", slot("number", str(mini(ahead.size() + 1, 4)), ["2", "3", "4"]), ", follow the ", slot("who", _spot(ahead[0]), ahead.map(_spot)), "."]))
				if not a.long_way: o.append(_o("LONG", "Fly on for now", [c, "extend downwind, I will call your base."]))
				o.append(_o("CIRCLE", "One more circle", [c, "make one ", slot("way", "left", ["left", "right"]), " three-sixty, then report downwind."]))
			else: o.append(_o("GO_ON", "Keep coming", [c, "continue approach, runway ", r, ", ", slot("why", "one on the runway", ["one on the runway", "one to take off first", "truck on the runway"]), "."]))
			if a.phase != &"downwind": o.append(_o("AROUND", "Go around", [c, "go around, climb to 1,000 feet, join %s downwind runway " % ("right" if a.rwy == "27" else "left"), slot("rwy", a.rwy, _rwys()), "."]))
			o.append(where)
		&"roll": o = [_o("EXIT", "Leave the runway at ..", [c, "leave the runway at ", slot("exit", a.exit, LINKS.keys()), "."]), _o("EXIT_FAST", "Hurry, one behind you", [c, "leave the runway at ", slot("exit", a.exit, LINKS.keys()), ", without delay, traffic behind you."])]
		&"vacated": var s := _free_stands(a); o = [_o("PARK", "Taxi to a stand", [c, "taxi to stand ", slot("stand", s[0], s), " via A."])] if not s.is_empty() else []; o.append(_o("NO_STAND", "No stand is free yet", [c, "hold position, no stand is free, expect ", slot("minutes", "5", ["5", "10", "15"]), " minutes."]))
		&"taxi_in", &"taxi_out": o = [_o("MOVE", "Go on", [c, "continue taxi."]) if a.v < 0.1 and a.wait_until > t else stop, where]
		&"parked":
			if a.arriving: return []
			var out := "A2" if r.v == "27" else "A1"
			if a.ifr and not a.clearance: o = [_o("CLEARANCE", "Read the clearance", [c, "cleared to %s via " % a.place, slot("via", "DUNES", ["DUNES", "SALTY", "EMBER"]), ", climb ", slot("height", "3,000", ["2,000", "3,000", "5,000"]), " feet, squawk %s." % a.squawk])]
			else: o = [_o("TAXI", "Taxi to the runway", [c, "runway ", r, ", taxi via A to ", slot("hold", out, LINKS.keys()), ", hold short of the runway."])]
			if a.ifr and a.released < t: o.append(_o("RELEASE", "Ask Center to let it go", ["Bay Center, Halden, %s to %s, request release at %s." % [a.cs, a.place, clock(maxf(t + 300.0, a.due))]]))
			o.append(_o("WAIT", "Wait a little", [c, "hold position, expect ", slot("minutes", "5", ["2", "5", "10"]), " minutes."]))
		&"holding":
			o = [_o("TAKEOFF", "Cleared for take-off", [c, _wake(a), w, "runway ", slot("rwy", a.rwy, [a.rwy]), ", ", slot("out", "straight out approved", ["straight out approved", "right turn approved", "left turn approved", "stay in the circuit"]), ", cleared for take-off."]),
				_o("LINE_UP", "Line up and wait", [c, "runway %s, line up and wait." % a.rwy]), _o("SHORT", "Stay there", [c, "hold short of runway %s, " % a.rwy, slot("why", "one on final", ["one on final", "truck on the runway", "wait for the release"]), "."])]
			if a.ifr and a.released < t: o.append(_o("RELEASE", "Ask Center to let it go", ["Bay Center, Halden, %s to %s, ready, request release." % [a.cs, a.place]]))
		&"lineup": o = [_o("TAKEOFF", "Cleared for take-off", [c, _wake(a), w, "runway %s, cleared for take-off." % a.rwy]), _o("OFF_AGAIN", "Leave the runway again", [c, "leave the runway at ", slot("exit", "A1", LINKS.keys()), ", and hold there."])]
		&"takeoff": o = [_o("ABORT", "Stop, stop, stop", [c, "stop immediately, ", slot("why", "truck on the runway", ["truck on the runway", "plane on the runway", "smoke from your engine"]), "."])] if a.alt < 1.0 and a.v < 30.0 else []
		&"climb": o = [_o("BYE", "Goodbye", [c, "contact Bay Center, 132.600, good day." if a.ifr else "frequency change approved, good day."])]
	return o

func _spot(a: SmallPlane) -> String: return "%s %s" % [a.name, {"join": "ahead of you", "downwind": "on downwind", "base": "on base", "final": "on final"}.get(String(a.phase), "ahead")]

func _other_orders(x: Dictionary) -> Array:
	if x.id == CARS:
		if x.get("on", false): return [_o("CAR_OFF", "Off the runway, now", ["Truck 1, leave the runway now, plane at ", slot("miles", "3", ["1", "2", "3", "5"]), " miles."]), _o("CAR_ASK", "How much longer?", ["Truck 1, how much longer?"])]
		return [_o("CAR_IN", "Drive onto the runway", ["Truck 1, enter the runway at ", slot("exit", "A1", LINKS.keys()), ", report when you are off."]), _o("CAR_STAY", "Stay away from it", ["Truck 1, stay clear of the runway, ", slot("minutes", "5", ["2", "5", "10"]), " minutes."])]
	if x.want == "handover": return [_o("TAKE", "Send it to me", ["Halden, I take %s, runway " % x.plane, slot("rwy", rwy, _rwys()), "."]), _o("LATER", "Keep it a little", ["Halden, I am full, please keep %s " % x.plane, slot("minutes", "5", ["3", "5", "10"]), " more minutes."])]
	return [_o("PHONE_OK", "Thank you", ["Halden, understood, thank you."])]

# ================================================================== saying it
func give(id: String, o: Dictionary) -> void:
	var a := find(id); var x := other(id); var text := sentence(o)
	if o.id == "RELEASE": _say("You", text, "you", _release.bind(a)); return
	_say("You", text, "you", func() -> void:
		if a != null: _obey(a, o)
		elif not x.is_empty(): _obey_other(x, o))
	if a != null and not a.deaf: a.want = ""
	if not x.is_empty(): x.want = ""

## One voice at a time. what follows: called when the sentence is over.
func _say(who: String, text: String, kind: String, then := Callable(), sort := "") -> void:
	var at := _queue.size()
	if kind == "you": at = 0; while at < _queue.size() and _queue[at][2] == "you": at += 1      # who presses the button speaks before those who only want to
	_queue.insert(at, [who, text, kind, then, sort])
func _after(s: float, f: Callable) -> void: _soon.append([t + s, f])
func _says(a: SmallPlane, text: String, want := "", what := "") -> void:
	if a.deaf: return
	_queue = _queue.filter(func(q: Array) -> bool: return not (q[0] == a.cs and q[4] == "news")); a.calling = true            # what he wanted to say before is out of date
	_say(a.cs, text, "pilot", func() -> void:
		a.calling = false; a.said = {"p": a.p, "what": what if what != "" else where(a), "at": t}; a.expect_at = -1.0
		if want != "" : a.want = want; a.want_at = t; a.again_at = t + rng.randf_range(55.0, 80.0), "news")

func where(a: SmallPlane) -> String:
	match a.phase:
		&"inbound", &"join":
			var d := a.p.length() / NM; if d < 2.5: return "near the field"
			return "%d miles %s" % [roundi(d), _compass(a.p)]
		&"outside": return "over " + a.get_meta("spot", "the harbour")
		&"downwind": return "downwind"
		&"base": return "base"
		&"final": return "%s final" % ("short" if absf(a.p.x) - HALF < 0.8 * NM else "%d miles" % roundi((absf(a.p.x) - HALF) / NM))
		&"roll": return "on the runway"
		&"vacated": return "clear, at " + a.exit
		&"taxi_in", &"taxi_out": return "on taxiway A"
		&"parked": return "stand " + a.stand
		&"holding": return "at " + a.exit
		&"lineup": return "on the runway"
		&"takeoff", &"climb": return "leaving" if a.alt > 1.0 else "on the runway"
	return ""
static func _compass(q: Vector2) -> String: return ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"][posmod(roundi(rad_to_deg(atan2(q.x, -q.y)) / 45.0), 8)]

func _obey(a: SmallPlane, o: Dictionary) -> void:
	if a.deaf: a.want = "silent"; a.want_at = minf(a.want_at, t) if a.want_at > 0.0 and a.want == "silent" else t; return
	var s := sentence(o).trim_prefix(a.cs + ", "); var back := s.trim_suffix(".").replace("report ", "will report ").replace("say your position", "").replace("your base", "my base"); for q: String in ["wind %s, " % wind(), "altimeter %.2f, " % wx.qnh, "caution wake turbulence, ATR just left, ", "caution wake turbulence, ATR just landed, ", ", without delay, traffic behind you"]: back = back.replace(q, "")
	back += ", " + a.cs + "."; a.told = o.label; var r := val(o, "rwy")
	match o.id:
		"WHERE": _after(1.0, func() -> void: _says(a, "%s, %s%s." % [a.cs, where(a), ", %s feet" % _feet(a) if a.alt > 30.0 else ""], a.want)); return
		"JOIN": a.rwy = r; a.set_meta("report", val(o, "report")); _to_circuit(a); back = "%s downwind runway %s, will report %s, %s." % ["right" if r == "27" else "left", r, val(o, "report"), a.cs]
		"STRAIGHT": a.rwy = r; a.phase = &"inbound"; a.path = [[Vector2(side(r) * (HALF + 9.5 * NM), 0.0) if a.p.length() > 8.0 * NM else Vector2(side(r) * (HALF + 4.0 * NM), 0.0), "final"], [Vector2(side(r) * (HALF + float(val(o, "miles")) * NM), 0.0), "report"], [Vector2(side(r) * HALF, 0.0), "touch"]]
		"OUTSIDE": a.phase = &"outside"; a.set_meta("spot", val(o, "spot")); a.path = [[OUTSIDE[val(o, "spot")], "spot"]]; a.wait_until = t + float(val(o, "minutes")) * 60.0
		"GO_ON": pass
		"LAND": a.cleared = true; a.rwy = r if a.phase == &"downwind" else a.rwy; holder = a.cs if holder == "" or find(holder) == null else holder
		"TURN": a.long_way = false; _base(a)
		"LONG": a.long_way = true
		"CIRCLE": a.orbit = 120.0
		"FOLLOW": a.number = int(val(o, "number")); a.set_meta("gap", 100.0)
		"AROUND": a.rwy = r; _around(a, false)
		"EXIT", "EXIT_FAST": a.exit = val(o, "exit"); a.path = [[Vector2(LINKS[a.exit], 0.0), "turn_off"], [Vector2(LINKS[a.exit], HOLD + 40.0), "clear"]]
		"PARK": a.stand = val(o, "stand"); a.phase = &"taxi_in"; var x: float = STANDS[a.stand][0]; a.path = [[Vector2(LINKS[a.exit], TAXI), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(GATEWAY, LANE), ""], [Vector2(x, LANE), ""], [Vector2(x, PARK), "parked"]]
		"STOP": a.wait_until = t + 600.0
		"NO_STAND": _after(float(val(o, "minutes")) * 60.0, func() -> void: if a.phase == &"vacated" and a.want == "": _says(a, "%s, is there a stand now?" % a.cs, "park"))
		"MOVE": a.wait_until = 0.0
		"CLEARANCE": a.clearance = true; _after(9.0, func() -> void: _says(a, "%s, ready to taxi." % a.cs, "taxi"))
		"TAXI": a.rwy = r; a.exit = val(o, "hold"); a.phase = &"taxi_out"; var x: float = STANDS[a.stand][0]; a.path = [[Vector2(x, LANE), ""], [Vector2(GATEWAY, LANE), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(LINKS[a.exit], TAXI), ""], [Vector2(LINKS[a.exit], HOLD), "hold"]]; a.stand = ""
		"WAIT": _after(float(val(o, "minutes")) * 60.0, func() -> void: if a.phase == &"parked" and a.want == "": _says(a, "%s, ready again." % a.cs, "taxi" if a.clearance or not a.ifr else "clearance"))
		"TAKEOFF":
			if a.ifr and a.released < t: happened.emit("rule", "%s left without a release" % a.cs); _after(25.0, func() -> void: _phone(CENTER, "told", "Who let %s go? I had no release for it." % a.cs))
			a.cleared = true; a.set_meta("stay", val(o, "out") == "stay in the circuit"); holder = a.cs
			if a.phase == &"holding": _line_up(a)
			else: _roll_off(a)
		"LINE_UP": holder = a.cs; _line_up(a)
		"SHORT": _after(150.0, func() -> void: if a.phase == &"holding" and a.want == "": _says(a, "%s, still ready at %s." % [a.cs, a.exit], "takeoff"))
		"OFF_AGAIN": a.exit = val(o, "exit"); a.phase = &"vacated"; a.path = [[Vector2(LINKS[a.exit], 0.0), ""], [Vector2(LINKS[a.exit], HOLD), "hold"]]; holder = ""
		"ABORT": a.cleared = false; a.v = minf(a.v, 20.0); a.phase = &"vacated"; a.exit = "A1" if side(a.rwy) > 0.0 else "A2"; a.path = [[Vector2(LINKS[a.exit], 0.0), ""], [Vector2(LINKS[a.exit], HOLD), "hold"]]; back = "Stopping, %s." % a.cs
		"BYE": a.phase = &"gone"
	_after(rng.randf_range(0.5, 1.4), func() -> void: _say(a.cs, back.left(1).to_upper() + back.substr(1), "pilot", func() -> void: if a.phase in [&"join", &"outside"]: a.said = {"p": a.p, "what": where(a), "at": t}))

func _obey_other(x: Dictionary, o: Dictionary) -> void:
	match o.id:
		"CAR_IN": x.on = true; x.until = t + 170.0; x.exit = val(o, "exit"); holder = CARS; _after(1.0, func() -> void: _say(CARS, "Driving onto the runway at %s, I'll tell you when I'm off." % x.exit, "car"))
		"CAR_STAY": _truck_at = t + float(val(o, "minutes")) * 60.0; others.erase(x); _after(1.0, func() -> void: _say(CARS, "All right, I stay away from it.", "car"))
		"CAR_OFF": x.until = t + 22.0; _after(0.8, func() -> void: _say(CARS, "I'm getting off.", "car"))
		"CAR_ASK": var m := ceili((x.until - t) / 60.0); _after(1.0, func() -> void: _say(CARS, "About %d minute%s." % [m, "" if m == 1 else "s"], "car"))
		"TAKE":
			var a := _from_center(x.plane); others.erase(x); if a != null: a.rwy = val(o, "rwy"); _come(a)
			_after(0.8, func() -> void: _say(CENTER, "%s comes to you now. Goodbye." % x.plane, "phone"))
		"LATER": x.at = t; x.again = t + float(val(o, "minutes")) * 60.0; _after(0.8, func() -> void: _say(CENTER, "%s minutes, then I need an answer." % val(o, "minutes"), "phone"))
		"PHONE_OK": others.erase(x)

func _phone(who: String, want: String, text: String, more := {}) -> void:
	var x := {"id": who, "kind": "phone", "want": "", "text": "", "at": t}; x.merge(more, true); var old := other(who); if not old.is_empty(): others.erase(old)
	others.append(x); _say(who, text, "phone", func() -> void: x.want = want; x.at = t; x.text = {"handover": "has %s for you" % x.get("plane", ""), "told": "is on the phone"}.get(want, want))

func _release(a: SmallPlane) -> void:
	_after(rng.randf_range(3.0, 14.0), func() -> void:
		if a == null or a.phase == &"gone": return
		a.released = t + 600.0; _say(CENTER, "%s is released until %s." % [a.cs, clock(a.released)], "phone"))

# ================================================================== flying and driving
var _offered := {}                               ## planes that Bay Center still has and wants to send
func _from_center(cs: String) -> SmallPlane: var a: SmallPlane = _offered.get(cs); _offered.erase(cs); return a
func _feet(a: SmallPlane) -> String: var f := roundi(a.alt * 3.281 / 100.0) * 100; return "%d,%03d" % [f / 1000, f % 1000] if f >= 1000 else str(f)

func _come(a: SmallPlane) -> void:
	var away := rng.randf_range(-2.6, 0.9) if not a.ifr else rng.randf_range(-0.9, 0.5); a.p = Vector2(0, -10.5 * NM).rotated(away); a.alt = 760.0; a.v = TYPES[a.type].cruise; a.phase = &"inbound"; a.path = [[a.p * 0.42, "near"]]; planes.append(a)
	_says(a, "Halden Tower, %s, %s, %s, %s feet, to land." % [a.cs, a.name, where(a), _feet(a)], "first")
func _to_circuit(a: SmallPlane) -> void:
	var s := side(a.rwy); a.phase = &"join"; a.long_way = false; a.path = [[Vector2(-s * 1300.0, -SIDE), "downwind"], [Vector2(s * 2600.0, -SIDE), "turn_base"]]
func _base(a: SmallPlane) -> void: var s := side(a.rwy); a.phase = &"base"; a.path = [[Vector2(a.p.x + s * 250.0, 0.0), "final"], [Vector2(s * HALF, 0.0), "touch"]]
func _around(a: SmallPlane, own := true, why := "") -> void:
	var s := side(a.rwy); a.cleared = false; a.around += 1; a.phase = &"join"; a.path = [[Vector2(-s * 2300.0, 0.0), ""], [Vector2(-s * 2300.0, -SIDE), ""], [Vector2(-s * 1300.0, -SIDE), "downwind"], [Vector2(s * 2600.0, -SIDE), "turn_base"]]; marks.around += 1
	if holder == a.cs: holder = ""
	if own: _says(a, "%s, %s, going around." % [a.cs, why], "", "going around"); happened.emit("around", "%s went around: %s" % [a.cs, why])
func _line_up(a: SmallPlane) -> void: var s := side(a.rwy); a.phase = &"lineup"; a.path = [[Vector2(LINKS[a.exit], 0.0), ""], [Vector2(s * (HALF - 60.0), 0.0), "ready"]]
func _roll_off(a: SmallPlane) -> void:
	var s := side(a.rwy); a.phase = &"takeoff"; a.path = [[Vector2(-s * 2600.0, 0.0), "up"]]; landed = {"cs": a.cs, "at": t, "big": a.turboprop, "off": true}

## Is somebody really on the runway? Who asks sees it with his own eyes.
func on_runway(but: SmallPlane = null) -> String:
	for a in planes: if a != but and absf(a.p.y) < HOLD - 15.0 and absf(a.p.x) < HALF + 40.0 and a.alt < 12.0 and a.phase in [&"roll", &"lineup", &"takeoff", &"vacated"]: return a.cs
	var x := other(CARS); return CARS if not x.is_empty() and x.get("on", false) else ""

func _reached(a: SmallPlane, what: String) -> void:
	match what:
		"near": a.path = [[a.p * 0.45, "near"]] if a.p.length() > 2.2 * NM else []; if a.path.is_empty(): a.phase = &"outside"; a.set_meta("spot", "the field"); a.wait_until = t; a.path = []
		"spot": a.path = []
		"downwind": a.phase = &"downwind"; if a.get_meta("report", "downwind") == "downwind" or a.around > 0: _says(a, "%s, downwind, runway %s." % [a.cs, a.rwy], "" if a.cleared else "land")
		"turn_base":
			if a.long_way:
				a.path = [[a.p + Vector2(side(a.rwy) * 7000.0, 0.0), "turn_base"]]
				if a.want == "": a.want = "turn"; a.want_at = t; a.again_at = t + 70.0
			else:
				_base(a)
				if a.get_meta("report", "") == "base": _says(a, "%s, base, runway %s." % [a.cs, a.rwy], "" if a.cleared else "land")
		"final": a.phase = &"final"; if not a.cleared: _says(a, "%s, final, runway %s." % [a.cs, a.rwy], "land")
		"report": _says(a, "%s, %s, runway %s." % [a.cs, where(a), a.rwy], "" if a.cleared else "land")
		"touch":
			a.phase = &"roll"; a.alt = 0.0; if a.exit == "": a.exit = "A1" if side(a.rwy) > 0.0 else "A2"
			a.path = [[Vector2(LINKS[a.exit], 0.0), "turn_off"], [Vector2(LINKS[a.exit], HOLD + 40.0), "clear"]]; a.want = ""; marks.landings += 1; marks["on_time" if t - a.due < 300.0 else "late"] += 1
			if not a.turboprop and landed.big and t - landed.at < 110.0: happened.emit("wake", "%s landed close behind a turboprop" % a.cs)
			landed = {"cs": a.cs, "at": t, "big": a.turboprop, "off": false}; var l := preload("res://career/ledger.gd"); earned.emit(l.fee("C172" if a.type == "P28A" else a.type, true), "%s landed" % a.cs, "fee")
		"clear":
			a.phase = &"vacated"; a.gone_at = t; if holder == a.cs: holder = ""
			a.cleared = false; _says(a, "%s, clear of the runway at %s. Where do I park?" % [a.cs, a.exit], "park")
		"parked":
			a.phase = &"parked"; _says(a, "%s, parked. Thank you, goodbye." % a.cs, "", "stand " + a.stand); _after(240.0, func() -> void: if a.phase == &"parked" and a.arriving and not a.turboprop: a.phase = &"gone")
		"hold": a.phase = &"holding"; if not a.cleared: _says(a, "%s, at %s, ready for take-off." % [a.cs, a.exit], "takeoff", "at %s, ready" % a.exit)
		"ready": if a.cleared: _roll_off(a)
		"up":
			if a.get_meta("stay", false): a.arriving = true; a.cleared = false; a.exit = ""; _to_circuit(a)
			else: a.phase = &"climb"; a.path = [[a.p + Vector2(-side(a.rwy) * 30000.0, -9000.0), "away"]]; _says(a, "%s, %s feet, leaving you to the %s." % [a.cs, _feet(a), _compass(a.path[0][0])], "bye")
			marks.takeoffs += 1; if holder == a.cs: holder = ""
			var l := preload("res://career/ledger.gd"); earned.emit(l.fee("C172" if a.type == "P28A" else a.type, false), "%s took off" % a.cs, "fee")
		"away": a.phase = &"gone"

func _speed(a: SmallPlane) -> float:
	var d: Dictionary = TYPES[a.type]
	match a.phase:
		&"inbound", &"outside": return lerpf(d.circuit, d.cruise, clampf(a.p.length() / NM / 6.0 - 0.5, 0.0, 1.0))
		&"join", &"downwind": return d.circuit
		&"base": return lerpf(d.circuit, d.final, 0.5)
		&"final": return d.final
		&"roll": return clampf(absf(a.p.x - LINKS[a.exit]) * 0.07 + 7.0, 7.0, d.final) if absf(a.p.y) < 5.0 else 7.0
		&"takeoff": return d.circuit
		&"climb": return d.cruise * 0.8
	return 9.0 if a.phase != &"lineup" else 11.0

## The wind is never quite the same, and over a day it can turn round: then the runway has to change.
var _wind_to := [250.0, 8.0]
func _blow(d: float) -> void:
	if int(t / 1500.0) != int((t - d) / 1500.0): _wind_to = [fposmod(_wind_to[0] + rng.randfn(0.0, 28.0), 360.0), clampf(_wind_to[1] + rng.randfn(0.0, 3.0), 0.0, 24.0)]
	wx.dir = rad_to_deg(lerp_angle(deg_to_rad(wx.dir), deg_to_rad(_wind_to[0]), d / 400.0)); if wx.dir < 0.0: wx.dir += 360.0
	wx.kt = lerpf(wx.kt, _wind_to[1], d / 400.0)

func step(d: float) -> void:
	t += d; _blow(d)
	while not _queue.is_empty() and _queue[0][4] == "again" and (find(_queue[0][0]) == null or find(_queue[0][0]).want == ""): _queue.pop_front()        # he has got his answer meanwhile
	if t >= air_free and not _queue.is_empty():
		var q: Array = _queue.pop_front(); air_free = t + 0.8 + String(q[1]).length() / 15.0; var line := {"t": t, "who": q[0], "text": q[1], "kind": q[2]}; log.append(line); if log.size() > 300: log.pop_front()
		spoke.emit(line); if (q[3] as Callable).is_valid(): _soon.append([air_free, q[3]])
	for q: Array in _soon.duplicate(): if q[0] <= t: _soon.erase(q); (q[1] as Callable).call()
	_arrivals()
	for a in planes.duplicate(): _fly(a, d)
	planes = planes.filter(func(a: SmallPlane) -> bool: return a.phase != &"gone")
	_cars()

func _arrivals() -> void:
	while not plan.is_empty():
		var a := plan[0]; var early := (660.0 if a.ifr else 560.0) if a.arriving else (540.0 if a.ifr else 300.0)
		if a.due - early > t: break
		if a.ifr and a.arriving:
			if not other(CENTER).is_empty(): a.due += 60.0; _sort(); continue
			plan.erase(a); _offered[a.cs] = a; _phone(CENTER, "handover", "Halden, Bay Center. %s is 15 miles out for you, 5,000 feet, can you take it?" % a.cs, {"plane": a.cs}); continue
		plan.pop_front()
		if a.arriving: _come(a); continue
		var before: SmallPlane = find(a.get_meta("after", ""))
		if before != null and before.phase == &"parked": a.stand = before.stand; before.phase = &"gone"
		elif a.has_meta("after"): a.due += 300.0; plan.append(a); _sort(); break       # the plane it needs is not here yet
		elif _free_stands(a).is_empty(): a.due += 240.0; plan.append(a); _sort(); break
		else: a.stand = _free_stands(a)[0]
		a.phase = &"parked"; a.p = Vector2(STANDS[a.stand][0], PARK); planes.append(a)
		_says(a, "Halden Tower, %s on stand %s, request clearance to %s." % [a.cs, a.stand, a.place] if a.ifr else "Halden Tower, %s, %s on stand %s, ready to taxi, going to %s." % [a.cs, a.name, a.stand, a.place], "clearance" if a.ifr else "taxi")

func _fly(a: SmallPlane, d: float) -> void:
	if a.want != "" and a.want != "silent" and t > a.again_at: a.again_at = t + rng.randf_range(60.0, 90.0); if not a.deaf: _say(a.cs, "%s, %s." % [a.cs, WANTS[a.want][1]], "pilot", Callable(), "again")
	if a.orbit > 0.0:
		a.orbit -= d; a.v = _speed(a); a.dir = a.dir.rotated(d * TAU / 120.0); a.p += a.dir * a.v * d
		if a.orbit <= 0.0: _says(a, "%s, downwind again." % a.cs, "land")
		return
	if a.phase == &"outside" and a.path.is_empty() and t > a.wait_until and a.want == "" and not a.calling: _says(a, "%s, over %s, may I come in?" % [a.cs, a.get_meta("spot", "the harbour")], "first")
	var still: bool = a.phase in [&"parked", &"holding"] or a.path.is_empty() or a.wait_until > t and a.phase in [&"taxi_in", &"taxi_out"]
	var want_v := 0.0 if still else _speed(a); a.v = move_toward(a.v, want_v, d * (3.4 if a.phase == &"roll" else 2.2 if a.phase in [&"takeoff", &"climb"] else 1.5 if a.alt < 1.0 else 2.0))
	if a.phase == &"final":
		var far := (absf(a.p.x) - HALF); a.alt = maxf(far * 0.0524, 0.0)
		if far < 700.0 and not a.cleared: _around(a, true, "no clearance to land"); return
		if far < 420.0 and a.cleared: var who := on_runway(a); if who != "": marks.close += 1; happened.emit("close", "%s came in while %s was on the runway" % [a.cs, who]); _around(a, true, "somebody on the runway"); return
	elif a.phase == &"takeoff" and a.v > (55.0 if a.turboprop else 31.0) or a.phase == &"climb" and a.alt < (2400.0 if a.turboprop else 900.0): a.alt += d * 5.0
	elif a.phase in [&"join", &"downwind", &"base"]: a.alt = move_toward(a.alt, 300.0 if a.phase != &"base" else 200.0, d * 4.0)
	elif a.phase in [&"inbound"]: a.alt = move_toward(a.alt, 460.0, d * 1.0)
	if still or a.path.is_empty(): return
	var go := a.v * d
	while go > 0.0 and not a.path.is_empty():
		var to: Vector2 = a.path[0][0]; var left := a.p.distance_to(to)
		if left > go: a.dir = a.p.direction_to(to); a.p += a.dir * go; return
		go -= left; if left > 0.01: a.dir = a.p.direction_to(to)
		a.p = to; var what: String = a.path[0][1]; a.path.pop_front(); var was := a.path; if what != "": _reached(a, what); if a.path != was: return

func _cars() -> void:
	var x := other(CARS)
	if x.is_empty():
		if t > _truck_at: _truck_at = t + 5400.0; x = {"id": CARS, "kind": "car", "want": "", "text": "wants on the runway", "at": t, "on": false}; others.append(x); _say(CARS, "Tower, Truck 1 at A1. I need to look at the runway, may I drive on?", "car", func() -> void: x.want = "runway"; x.at = t)
		return
	if x.get("on", false) and t > x.until:
		others.erase(x); _say(CARS, "Truck 1 is off the runway. It's clean.", "car")
		if holder == CARS: holder = ""
	var c := other(CENTER); if not c.is_empty() and c.get("again", 0.0) > 0.0 and t > c.again: c.again = 0.0; _say(CENTER, "Halden, can you take %s now?" % c.plane, "phone", func() -> void: c.want = "handover"; c.at = t)

## The light gun: the only thing a pilot without a radio understands.
func light(cs: String, colour: String) -> void:
	var a := find(cs); if a == null: return
	if colour == "green" and a.phase in [&"downwind", &"base", &"final"]: a.cleared = true; a.want = ""
	elif colour == "red" and a.phase in [&"base", &"final"]: _around(a, false)
