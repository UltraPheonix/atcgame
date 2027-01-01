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
const STANDS := {"1": [18.0, 1], "2": [46.0, 1], "3": [96.0, 2], "4": [136.0, 2], "5": [176.0, 2], "6": [214.0, 1], "7": [240.0, 1]}          ## x, 1 = small planes, 2 = also turboprops
const OUTSIDE := {"the harbour": Vector2(6200, -6900), "the lighthouse": Vector2(-7400, -5600)}
const TYPES := {"C172": {"name": "Cessna", "cruise": 54.0, "circuit": 45.0, "final": 33.0, "pax": [1, 3]}, "P28A": {"name": "Piper", "cruise": 58.0, "circuit": 46.0, "final": 35.0, "pax": [1, 3]},
	"AT76": {"name": "ATR", "cruise": 125.0, "circuit": 82.0, "final": 58.0, "pax": [38, 70]}}
## want -> [words in the list, what the pilot says when he is asked again]
const WANTS := {"first": ["comes to you", "to land"], "land": ["wants to land", "waiting for a landing clearance"], "turn": ["waits for your turn", "still downwind, when may I turn?"], "park": ["needs a stand", "where do I park?"],
	"clearance": ["wants a clearance", "ready to copy the clearance"], "taxi": ["wants to taxi", "ready to taxi"], "takeoff": ["wants to take off", "ready at the runway"], "bye": ["leaves you", "may I leave your frequency?"], "silent": ["no answer", ""], "mayday": ["engine trouble", "I need the runway now"], "stuck": ["stands on the runway", "we can't move"], "doctor": ["needs a doctor", "where is the doctor?"]}
const PLACES := ["Bay City", "Port Ansel", "Marrow Point", "Dunes", "Skerry"]
const CARS := "Truck 1"
const FIRE := "Fire and rescue"
const HOME := Vector2(-150.0, 88.0)              ## here the truck waits
const GARAGE := Vector2(-14.0, 204.0)            ## and here the fire engine
const CENTER := "Bay Center"

var t := 8.0 * 3600.0
var wx := {"dir": 250.0, "kt": 8.0, "vis": 10.0, "clouds": "few, at 3,000 feet", "temp": 11.0, "qnh": 30.02}
var rwy := "27"
var lamps := false
var sunset := 18.6 * 3600.0
var mist_until := 0.0                             ## the morning mist lifts then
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
var near := false                                ## on a day of the company they call from 7 miles, not from 10
var closes := 21.0 * 3600.0                      ## nobody comes after that
var built: Array = []                            ## what the airport has bought: stands_ga, isl_approach ..
var out_of_order := {}                           ## thing -> until when it does not work: lights, weather, display
var moves: Array = []                            ## every landing and take-off of the day, as the books want them
var truck := {"p": HOME, "way": [], "stay": 0.0, "hook": ""}        ## the truck of the airfield: where it is, where it goes, whom it pulls
var birds := {"x": 0.0, "until": -1.0, "seen": false}       ## a flock on the runway
var rescue := {"at": -1.0, "for": ""}            ## when the red phone was lifted, and for whom
var engine := {"p": GARAGE, "way": [], "stay": 0.0, "hook": ""}                      ## the fire engine: it brings the doctor too
var news: Array = []                             ## what happened today and matters in the evening: {text, good, rep}
var _close_said := false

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

func _clean() -> void:
	planes.clear(); plan.clear(); others.clear(); log.clear(); _queue.clear(); _soon.clear(); _offered.clear(); moves.clear(); news.clear(); holder = ""; air_free = 0.0; landed = {"cs": "", "at": -9e9, "big": false}; _close_said = false
	marks = {"landings": 0, "takeoffs": 0, "around": 0, "close": 0, "late": 0, "on_time": 0}; truck = {"p": HOME, "way": [], "stay": 0.0, "hook": ""}; birds = {"x": 0.0, "until": -1.0, "seen": false}; rescue = {"at": -1.0, "for": ""}; engine = {"p": GARAGE, "way": [], "stay": 0.0, "hook": ""}

## A day of the company: planes come in waves, and between them it is quiet.
## o: {waves: [[hour, how many small planes]], large: [hours at which a turboprop lands and leaves again], trouble: [what goes wrong today], closes: hour}
func day(seed_no: int, hour: float, o: Dictionary) -> SmallField:
	rng.seed = seed_no; _clean(); near = true; t = hour * 3600.0; closes = float(o.get("closes", 21.0)) * 3600.0; _wind_to = [wx.dir, wx.kt]; var flight := 204
	for w: Array in o.waves:
		var at := float(w[0]) * 3600.0
		for i in int(w[1]): var q := _make(_reg(), "P28A" if rng.randf() < 0.35 else "C172", rng.randf() < (1.0 if w.size() > 2 else 0.58), at); q.stays = w.size() > 2 or rng.randf() < 0.75; plan.append(q); at += rng.randf_range(75.0, 190.0)
	for h: float in o.get("large", []):
		var a := _make("HBL%d" % flight, "AT76", true, h * 3600.0 + rng.randf_range(-240.0, 240.0)); a.ifr = true; a.place = "Bay City"; plan.append(a)
		var b := _make("HBL%d" % (flight + 1), "AT76", false, a.due + rng.randf_range(1680.0, 2100.0)); b.ifr = true; b.place = a.place; b.set_meta("after", a.cs); plan.append(b); flight += 2
	plan = plan.filter(func(a: SmallPlane) -> bool: return a.due > t + 240.0 and a.due < closes); _sort(); _truck_at = (float(o.waves[0][0]) + 2.6) * 3600.0 if o.waves.size() > 0 else 9e9
	for k: String in o.get("trouble", []): _trouble(k)
	return self

## Something is going to go wrong today: whom it hits is settled in the morning, when it shows is settled by the plane itself.
func _trouble(k: String) -> void:
	if k == "birds": var w := plan.filter(func(a: SmallPlane) -> bool: return a.due > t + 1500.0); if not w.is_empty(): birds = {"x": rng.randf_range(-320.0, 420.0), "from": w[rng.randi() % w.size()].due - 420.0, "until": 9e9, "seen": false}
	if k == "birds": return
	var l := plan.filter(func(a: SmallPlane) -> bool: return a.arriving and a.trouble == "" and a.due > t + 900.0 and (k == "ill" or k == "tyre" or not a.ifr)); if l.is_empty(): return
	if k == "ill" and l.any(func(a: SmallPlane) -> bool: return a.ifr): l = l.filter(func(a: SmallPlane) -> bool: return a.ifr)
	l[rng.randi() % l.size()].trouble = k

## For the file: who still wants to come or to leave. Who was in the air calls again when one comes back.
func pack() -> Dictionary:
	var l := []
	for a: SmallPlane in planes + plan + _offered.values():
		if a.arriving and a.phase in [&"roll", &"vacated", &"taxi_in", &"parked", &"stuck"] or a.phase in [&"takeoff", &"climb", &"gone"]: continue
		l.append({"cs": a.cs, "type": a.type, "arriving": a.arriving, "ifr": a.ifr, "place": a.place, "due": a.due, "stays": a.stays, "trouble": a.trouble.trim_suffix("!")})
	return {"t": t, "closes": closes, "wx": wx.duplicate(), "blow": _wind_to.duplicate(), "rwy": rwy, "marks": marks.duplicate(), "moves": moves.duplicate(true), "news": news.duplicate(true), "plan": l, "truck_at": _truck_at, "out": out_of_order.duplicate(), "mist": mist_until, "flock": birds.duplicate(), "last": _close_said}
func unpack(q: Dictionary, seed_no := 1) -> void:
	_clean(); near = true; rng.seed = seed_no; t = float(q.t); closes = float(q.get("closes", closes)); wx.merge(q.get("wx", {}), true); _wind_to = q.get("blow", _wind_to); rwy = str(q.get("rwy", "27")); moves = q.get("moves", []); news = q.get("news", []); _truck_at = float(q.get("truck_at", t + 5400.0)); out_of_order = q.get("out", {}); mist_until = float(q.get("mist", 0.0)); birds.merge(q.get("flock", {}), true); _close_said = bool(q.get("last", false))
	for k: String in marks: marks[k] = int(q.get("marks", {}).get(k, 0))
	var at := t + 620.0
	for x: Dictionary in q.get("plan", []):
		if not TYPES.has(x.get("type", "")): continue
		var a := _make(str(x.cs), x.type, bool(x.arriving), float(x.due)); a.ifr = bool(x.ifr); a.place = str(x.place); a.stays = bool(x.stays); a.trouble = str(x.get("trouble", "")); if a.due < at: a.due = at; at += 130.0
		plan.append(a)
	_sort()

## Nothing moves and nobody wants anything: then one may let the time pass.
func idle() -> bool:
	return _queue.is_empty() and t >= air_free and waiting().is_empty() and planes.all(func(a: SmallPlane) -> bool: return a.phase == &"parked" and not a.calling) and not truck_busy() and not (birds.get("from", 9e9) < t and birds.until > t)
func truck_busy() -> bool: return other(CARS).get("on", false)
## When the next one calls, s of the day; -1: nobody comes any more today
func next_call() -> float:
	var n := 9e9; for a in plan: n = minf(n, a.due - _early(a))
	if _truck_at < minf(closes, n): n = _truck_at
	return n if n < 9e9 else -1.0
func over() -> bool: return plan.is_empty() and _offered.is_empty() and idle()
func _early(a: SmallPlane) -> float: return ((560.0 if a.ifr else 400.0) if a.arriving else (480.0 if a.ifr else 240.0)) if near else ((660.0 if a.ifr else 560.0) if a.arriving else (540.0 if a.ifr else 300.0))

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
	var size := 2 if a.turboprop else 1; var o := STANDS.keys().filter(func(s: String) -> bool: return STANDS[s][1] >= size and (int(s) < 6 or "stands_ga" in built) and not planes.any(func(q: SmallPlane) -> bool: return q != a and q.stand == s))
	if not a.turboprop: o.sort_custom(func(p: String, q: String) -> bool: return STANDS[p][1] < STANDS[q][1] if STANDS[p][1] != STANDS[q][1] else int(p) < int(q))
	return o
func _ahead(a: SmallPlane) -> Array: return planes.filter(func(q: SmallPlane) -> bool: return q != a and q.said.at >= 0.0 and q.phase in [&"join", &"downwind", &"base", &"final"])
## Behind a turboprop a small plane is told about the air it leaves behind.
func _wake(a: SmallPlane) -> Variant:
	if a.turboprop or not landed.big or t - landed.at > 180.0: return ""
	return slot("wake", "", ["", "caution wake turbulence, ATR %s, " % ("just left" if landed.get("off", false) else "just landed")])

## The answers that fit, the usual one first. Nobody says which one is right: that is seen out of the window.
func orders(id: String) -> Array:
	var x := other(id); if not x.is_empty(): return _other_orders(x)
	if a_doc(id) != null: return [_o("DOCTOR", "The doctor is coming", [id, "I'm calling the doctor right now."])]
	if id == CARS: return [_o("CAR_CHECK", "Look at the runway", ["Truck 1, please look at the runway, enter at ", slot("exit", "A1", LINKS.keys()), "."])]
	var a := find(id); if a == null: return []
	var c := a.cs + ", "; var w := "wind %s, " % wind(); var r := slot("rwy", a.rwy if a.phase in [&"base", &"final"] else rwy, _rwys()); var hand := "right" if r.v == "27" else "left"
	var where := _o("WHERE", "Where are you?", [c, "say your position."]); var stop := _o("STOP", "Stop there", [c, "hold position."]); var o := []
	if a.trouble == "engine!" and a.alt > 1.0 and not a.cleared:
		return [_o("NOW", "Land right now", [c, "runway ", slot("rwy", rwy, _rwys()), " is yours, ", w, "cleared to land."]), _o("SOULS", "How many on board?", [c, "how many people on board?"]), where]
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
		&"stuck": o = [_o("STAY", "Help is coming", [c, "stay in the plane, help is coming."]), _o("OUT", "Get out", [c, "get out and walk to the grass."])]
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
		elif not x.is_empty(): _obey_other(x, o)
		elif o.id == "CAR_CHECK": _truck_ask("birds" if birds_there() else "look"); _obey_other(other(CARS), o.merged({"id": "CAR_IN"}, true)))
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
	if o.id in ["TAKEOFF", "LINE_UP"] and dark() and not lit(): _after(0.9, func() -> void: _says(a, "%s, I can't see the runway. Are the lamps on?" % a.cs, "takeoff")); return
	match o.id:
		"NOW":
			if a.path.size() > 0 and _reach(a, r) > 1.12 and not a.has_meta("refused"): a.set_meta("refused", true); a.again_at = t + 22.0; _after(0.9, func() -> void: _says(a, "%s, I won't make %s from here. Give me %s, please." % [a.cs, r, "09" if r == "27" else "27"], "mayday")); return
			_glide(a, r); back = "Runway %s, %s." % [r, a.cs]
		"SOULS": _after(0.8, func() -> void: _says(a, "%s, %d on board." % [a.cs, a.on_board + (1 if not a.turboprop else 4)], a.want)); return
		"DOCTOR": a.want = ""; call_rescue(); return
		"STAY", "OUT": a.set_meta("told_wait", true); back = "%s, %s." % ["Staying in" if o.id == "STAY" else "Getting out", a.cs]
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
		"PARK": _park(a, val(o, "stand"))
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
		"CAR_IN":
			x.on = true; x.exit = val(o, "exit"); holder = CARS; var e: float = LINKS[x.exit]; var in_ := [[Vector2(e, 52.0), ""], [Vector2(e, 2.0), ""]]; var out := [[Vector2(e, 2.0), ""], [Vector2(e, 58.0), "off"]]; var a := find(x.get("for", ""))
			match String(x.job):
				"tow": truck.way = in_ + ([[Vector2(a.p.x, 2.0), "hook"]] if a != null else []) + out
				"birds": truck.way = in_ + [[Vector2(birds.x, 2.0), "scare"], [Vector2(birds.x + 160.0, 2.0), ""]] + out
				_: truck.way = in_ + [[Vector2(520.0 if e < 0.0 else -60.0, 2.0), ""]] + out
			_after(1.0, func() -> void: _say(CARS, "Driving onto the runway at %s, I'll tell you when I'm off." % x.exit, "car"))
		"CAR_STAY":
			var m := float(val(o, "minutes")); others.erase(x); _after(1.0, func() -> void: _say(CARS, "All right, I stay away from it.", "car"))
			if x.job == "look": _truck_at = t + m * 60.0
			else: _after(m * 60.0, _truck_ask.bind(x.job, x.get("for", "")))
		"CAR_OFF":
			if truck.hook != "": _after(0.8, func() -> void: _say(CARS, "I have it on the hook, I can't go any faster.", "car"))
			else:
				var e: float = LINKS.A1 if absf(truck.p.x - LINKS.A1) < absf(truck.p.x - LINKS.A2) else LINKS.A2; truck.way = [[Vector2(e, truck.p.y), ""], [Vector2(e, 58.0), "off"]]; truck.stay = 0.0; x.early = true; _after(0.8, func() -> void: _say(CARS, "I'm getting off.", "car"))
		"CAR_ASK": var m := ceili(_way_left(truck, 7.0 if truck.hook != "" else 16.0) / 60.0); _after(1.0, func() -> void: _say(CARS, "About %d minute%s." % [m, "" if m == 1 else "s"], "car"))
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
	var away := rng.randf_range(-2.6, 0.9) if not a.ifr else rng.randf_range(-0.9, 0.5); a.p = Vector2(0, -(7.0 if near else 10.5) * NM).rotated(away); a.alt = 760.0; a.v = TYPES[a.type].cruise; a.phase = &"inbound"; a.path = [[a.p * 0.42, "near"]]; planes.append(a)
	if a.trouble == "mute": a.trouble = "mute!"; a.deaf = true; a.want = "silent"; a.want_at = t; _ring(CENTER, "Halden, a small plane, %s, answers nobody. It is %s of you and flies your way. Maybe its radio is dead." % [a.cs, where(a)]); return
	if a.trouble == "ill": a.trouble = "ill!"; a.set_meta("ill_at", t); _says(a, "Halden Tower, %s, %s, %s. A passenger has collapsed. We want to land as fast as we can, and we need a doctor." % [a.cs, a.name, where(a)], "first"); return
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
	var s := side(a.rwy); a.phase = &"takeoff"; a.path = ([[Vector2(birds.x, 0.0), "birds"]] if birds_there() and (a.p.x - birds.x) * s > 0.0 else []) + [[Vector2(-s * 2600.0, 0.0), "up"]]; landed = {"cs": a.cs, "at": t, "big": a.turboprop, "off": true}

## Is somebody really on the runway? Who asks sees it with his own eyes.
func on_runway(but: SmallPlane = null) -> String:
	for a in planes: if a != but and absf(a.p.y) < HOLD - 15.0 and absf(a.p.x) < HALF + 40.0 and a.alt < 12.0 and a.phase in [&"roll", &"lineup", &"takeoff", &"vacated", &"stuck"]: return a.cs
	if truck_busy(): return CARS
	return "the birds" if birds_there() else ""

func _reached(a: SmallPlane, what: String) -> void:
	match what:
		"near" when a.deaf: a.rwy = rwy; _to_circuit(a)
		"stuck": _stuck(a)
		"near": a.path = [[a.p * 0.45, "near"]] if a.p.length() > 2.2 * NM else []; if a.path.is_empty(): a.phase = &"outside"; a.set_meta("spot", "the field"); a.wait_until = t; a.path = []
		"spot": a.path = []
		"downwind":
			a.phase = &"downwind"; if a.deaf and a.around >= 2: a.cleared = true; news.append({"text": "%s landed without a light from you" % a.cs, "good": false, "rep": -0.8})
			if a.get_meta("report", "downwind") == "downwind" or a.around > 0: _says(a, "%s, downwind, runway %s." % [a.cs, a.rwy], "" if a.cleared else "land")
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
			a.path = [[Vector2(LINKS[a.exit], 0.0), "turn_off"], [Vector2(LINKS[a.exit], HOLD + 40.0), "clear"]]; a.want = ""; marks.landings += 1; _moved(a, true)
			if a.trouble in ["engine!", "tyre"]: a.trouble = "engine!" if a.trouble == "engine!" else "tyre!"; holder = a.cs; a.path = [[Vector2(a.p.x - side(a.rwy) * (430.0 if a.trouble == "engine!" else 620.0), 0.0), "stuck"]]
			elif a.deaf and a.around < 2: news.append({"text": "You brought %s down with the lamp alone" % a.cs, "good": true, "rep": 1.2})
			marks["on_time" if t - a.due < 300.0 else "late"] += 1
			if not a.turboprop and landed.big and t - landed.at < 110.0: happened.emit("wake", "%s landed close behind a turboprop" % a.cs)
			landed = {"cs": a.cs, "at": t, "big": a.turboprop, "off": false}; var l := preload("res://career/ledger.gd"); earned.emit(l.fee("C172" if a.type == "P28A" else a.type, true), "%s landed" % a.cs, "fee")
		"clear":
			a.phase = &"vacated"; a.gone_at = t; if holder == a.cs: holder = ""
			a.cleared = false
			if a.deaf: var f := _free_stands(a); if not f.is_empty(): _park(a, f[0])
			_says(a, "%s, clear of the runway at %s. Where do I park?" % [a.cs, a.exit], "park")
		"parked":
			a.phase = &"parked"; if a.trouble == "ill!": _ill_parked(a)
			else: _says(a, "%s, parked. Thank you, goodbye." % a.cs, "", "stand " + a.stand)
			_after(240.0, func() -> void: if a.phase == &"parked" and a.arriving and not a.turboprop and a.want == "": a.phase = &"gone")
		"hold": a.phase = &"holding"; if not a.cleared: _says(a, "%s, at %s, ready for take-off." % [a.cs, a.exit], "takeoff", "at %s, ready" % a.exit)
		"ready": if a.cleared: _roll_off(a)
		"birds": if birds_there(): a.set_meta("hit", true); news.append({"text": "%s was sent off through the birds" % a.cs, "good": false, "rep": -1.2})
		"up":
			_moved(a, false); if a.has_meta("hit"): a.set_meta("stay", true); a.trouble = "engine"; _say(a.cs, "%s, we hit some birds, we come back." % a.cs, "pilot")
			if a.get_meta("stay", false): a.arriving = true; a.due = t + 480.0; a.cleared = false; a.exit = ""; _to_circuit(a)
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
		&"glide": return d.final * 1.2
		&"roll": return clampf(absf(a.p.x - LINKS[a.exit]) * 0.07 + 7.0, 7.0, d.final) if absf(a.p.y) < 5.0 else 7.0
		&"takeoff": return d.circuit
		&"climb": return d.cruise * 0.8
	return 9.0 if a.phase != &"lineup" else 11.0

func lit() -> bool: return lamps and not out("lights")
func out(what: String) -> bool: return out_of_order.get(what, -1.0) > t
func birds_there() -> bool: return birds.has("from") and t >= birds.from and t < birds.until

## The wind is never quite the same, and over a day it can turn round: then the runway has to change.
var _wind_to := [250.0, 8.0]
func _blow(d: float) -> void:
	if mist_until > 0.0 and t > mist_until: wx.vis = minf(wx.vis + d / 150.0, 10.0); if wx.vis >= 10.0: mist_until = 0.0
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
	_cars(d)
	if not _close_said and t > 15.0 * 3600.0 and over(): _close_said = true; _say(CENTER, "Halden, that was the last one for you today. Good night.", "phone")

func _arrivals() -> void:
	while not plan.is_empty():
		var a := plan[0]; var early := _early(a)
		if a.due - early > t: break
		if a.ifr and a.arriving:
			if not other(CENTER).is_empty(): a.due += 60.0; _sort(); continue
			plan.erase(a); _offered[a.cs] = a; _phone(CENTER, "handover", "Halden, Bay Center. %s is 15 miles out for you, 5,000 feet, can you take it?" % a.cs, {"plane": a.cs}); continue
		plan.pop_front()
		if a.arriving: _come(a); continue
		var before: SmallPlane = find(a.get_meta("after", ""))
		if before != null and before.phase == &"parked": a.stand = before.stand; before.phase = &"gone"
		elif a.has_meta("after") and before == null and not _offered.has(a.get_meta("after")) and not plan.any(func(q: SmallPlane) -> bool: return q.cs == a.get_meta("after")): news.append({"text": "%s did not leave, its plane never came" % a.cs, "good": false, "rep": -0.5}); continue
		elif a.has_meta("after"): a.due += 300.0; plan.append(a); _sort(); break       # the plane it needs is not here yet
		elif _free_stands(a).is_empty(): a.due += 240.0; plan.append(a); _sort(); break
		else: a.stand = _free_stands(a)[0]
		a.phase = &"parked"; a.p = Vector2(STANDS[a.stand][0], PARK); planes.append(a)
		_says(a, "Halden Tower, %s on stand %s, request clearance to %s." % [a.cs, a.stand, a.place] if a.ifr else "Halden Tower, %s, %s on stand %s, ready to taxi, going to %s." % [a.cs, a.name, a.stand, a.place], "clearance" if a.ifr else "taxi")

func _fly(a: SmallPlane, d: float) -> void:
	if a.want != "" and a.want != "silent" and t > a.again_at: a.again_at = t + rng.randf_range(60.0, 90.0); if not a.deaf: _say(a.cs, "%s, %s." % [a.cs, WANTS[a.want][1]], "pilot", Callable(), "again")
	_hurts(a, d)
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
		if far < 1300.0 and dark() and not lit(): _around(a, true, "I can't see the runway"); return
		if far < 1300.0 and wx.vis < 3.0 and not a.turboprop and not a.has_meta("sees"): a.set_meta("sees", rng.randf() < (0.95 if "isl_approach" in built else 0.62)); if not a.get_meta("sees"): a.remove_meta("sees"); _around(a, true, "I can't see the runway in this mist"); return
		if far < 420.0 and a.cleared:
			var who := on_runway(a)
			if who == "the birds": _around(a, true, "birds on the runway"); return
			if who != "": marks.close += 1; happened.emit("close", "%s came in while %s was on the runway" % [a.cs, who]); _around(a, true, "somebody on the runway"); return
	elif a.phase == &"glide":
		a.alt -= a.sink * d; if a.alt <= 0.0 and a.path.size() > 0 and absf(a.p.x) > HALF + 15.0: _falls(a); return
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

func _cars(d: float) -> void:
	_drive(truck, d, 7.0 if truck.hook != "" else 16.0, _truck_at_place); _drive(engine, d, 19.0, _engine_at_place); var x := other(CARS)
	if truck.hook != "": var a := find(truck.hook); if a != null: a.p = a.p.move_toward(truck.p, maxf(a.p.distance_to(truck.p) - 11.0, 0.0)); a.dir = a.p.direction_to(truck.p)
	if x.is_empty() and t > _truck_at and t < closes: _truck_at = t + rng.randf_range(4.0, 6.0) * 3600.0; _truck_ask("look")
	var c := other(CENTER); if not c.is_empty() and c.get("again", 0.0) > 0.0 and t > c.again: c.again = 0.0; _say(CENTER, "Halden, can you take %s now?" % c.plane, "phone", func() -> void: c.want = "handover"; c.at = t)
	if birds_there() and not birds.seen:
		for a in planes: if not a.deaf and a.alt < 220.0 and a.phase in [&"final", &"holding", &"lineup"]: birds.seen = true; birds.until = t + 1500.0; _say(a.cs, "%s, there are birds on the runway, a lot of them, %s." % [a.cs, "near the middle" if absf(birds.x) < 200.0 else "in the eastern half" if birds.x > 0.0 else "in the western half"], "pilot"); _after(22.0, _truck_ask.bind("birds")); break

func _drive(c: Dictionary, d: float, v: float, at: Callable) -> void:
	if c.stay > 0.0: c.stay -= d; return
	var go := v * d
	while go > 0.0 and not c.way.is_empty() and c.stay <= 0.0:
		var to: Vector2 = c.way[0][0]; var l: float = c.p.distance_to(to); if l > go: c.p += c.p.direction_to(to) * go; return
		go -= l; c.p = to; var what: String = c.way[0][1]; c.way.pop_front(); if what != "": at.call(what)
static func _way_left(c: Dictionary, v: float) -> float:
	var l := 0.0; var p: Vector2 = c.p
	for q: Array in c.way:
		l += p.distance_to(q[0]); p = q[0]
		if q[1] == "off": break
	return l / v + c.stay

const ASKS := {"look": "Tower, Truck 1 at A1. I need to look at the runway, may I drive on?", "birds": "Tower, Truck 1. Shall I chase the birds away?", "tow": "Tower, Truck 1. I can pull %s off the runway. May I drive on?"}
func _truck_ask(job: String, cs := "") -> void:
	if not other(CARS).is_empty(): _after(30.0, _truck_ask.bind(job, cs)); return
	if job == "birds" and not birds_there() or job == "tow" and (find(cs) == null or find(cs).phase != &"stuck"): return
	var x := {"id": CARS, "kind": "car", "want": "", "text": {"look": "wants on the runway", "birds": "can chase the birds", "tow": "can pull %s off" % cs}[job], "at": t, "on": false, "job": job, "for": cs}; others.append(x)
	_say(CARS, ASKS[job] % cs if job == "tow" else ASKS[job], "car", func() -> void: if not x.on: x.want = "runway"; x.at = t)
func _truck_at_place(what: String) -> void:
	var x := other(CARS)
	match what:
		"hook": truck.stay = 22.0; truck.hook = x.get("for", "")
		"scare": birds.until = -1.0
		"off":
			if holder == CARS: holder = ""
			var job: String = x.get("job", "look"); var cs: String = x.get("for", ""); others.erase(x)
			_say(CARS, "Truck 1 is off the runway. " + ("I'm not finished there." if x.get("early", false) else {"look": "It's clean.", "birds": "The birds are gone.", "tow": "%s is on the hook, I take it to the stands." % cs}[job]), "car")
			if x.get("early", false) and job != "look": _after(70.0, _truck_ask.bind(job, cs))
			var a := find(truck.hook); var f := _free_stands(a) if a != null else []
			if a != null: if holder == a.cs: holder = ""
			if f.is_empty(): if a != null: a.phase = &"gone"
			if f.is_empty(): truck.hook = ""; truck.way = [[HOME, ""]]
			else: a.stand = f[0]; truck.way = [[Vector2(truck.p.x, TAXI), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(GATEWAY, LANE), ""], [Vector2(STANDS[f[0]][0], LANE), ""], [Vector2(STANDS[f[0]][0], PARK), "unhook"], [Vector2(GATEWAY, LANE), ""], [Vector2(GATEWAY, TAXI), ""], [HOME, ""]]
		"unhook": var a := find(truck.hook); truck.hook = ""; if a != null: a.phase = &"parked"; a.want = ""; a.arriving = true; a.trouble = ""; if not a.turboprop: _after(300.0, func() -> void: a.phase = &"gone")

func _park(a: SmallPlane, stand: String) -> void:
	a.stand = stand; a.phase = &"taxi_in"; var x: float = STANDS[stand][0]; a.path = [[Vector2(LINKS[a.exit], TAXI), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(GATEWAY, LANE), ""], [Vector2(x, LANE), ""], [Vector2(x, PARK), "parked"]]
func _moved(a: SmallPlane, land: bool) -> void:
	var late := t - a.due; var on := late < (300.0 if land else 600.0); moves.append({"callsign": a.cs, "airline": "HBL" if a.turboprop else "", "type": "C172" if a.type == "P28A" else a.type, "landing": land, "late_s": late, "on_time": on, "pax": a.on_board if a.turboprop else 0, "t": t, "clock": clock(t)})
## Somebody rings who has nothing to ask. A call that still waits for an answer is not pushed aside.
func _ring(who: String, text: String) -> void:
	if not other(who).is_empty(): _after(35.0, _ring.bind(who, text)); return
	_phone(who, "told", text)

# ------------------------------------------------------------------ when something goes wrong
func _hurts(a: SmallPlane, d: float) -> void:
	if a.trouble == "engine" and a.said.at >= 0.0 and a.phase in [&"join", &"downwind"] and a.p.length() < 4.6 * NM and not a.calling and a.orbit <= 0.0: _fails(a)
	if a.trouble != "engine!" or a.alt < 1.0 or a.phase == &"glide": return
	a.alt = maxf(a.alt - a.sink * d, 40.0)
	if t > a.get_meta("alone", 9e9): news.append({"text": "%s got no answer and had to decide alone" % a.cs, "good": false, "rep": -0.6}); _glide(a, _near_end(a)); _say(a.cs, "%s, I can't wait, I take runway %s." % [a.cs, a.rwy], "pilot")
func _near_end(a: SmallPlane) -> String: return "27" if a.p.distance_to(Vector2(HALF, 0.0)) < a.p.distance_to(Vector2(-HALF, 0.0)) else "09"
## It still gets to the nearer end if it turns within a minute. To the other one it usually does not.
func _fails(a: SmallPlane) -> void:
	a.trouble = "engine!"; a.cleared = false; a.want = ""; var v: float = TYPES[a.type].final * 1.2; var l := a.p.distance_to(Vector2(side(_near_end(a)) * (HALF + 250.0), 0.0)) + 250.0; a.sink = a.alt / (l / v + 62.0) * 0.97; a.set_meta("alone", t + 52.0)
	_says(a, "Mayday, mayday, mayday. %s, %s, %s. My engine is giving up, I can't hold my height. I need to land right now." % [a.cs, a.name, where(a)], "mayday"); a.again_at = t + 30.0
## How much of its height it needs to get to that end: more than 1 means it does not get there.
func _reach(a: SmallPlane, r: String) -> float: return (a.p.distance_to(Vector2(side(r) * (HALF + 250.0), 0.0)) + 250.0) / (TYPES[a.type].final * 1.2) * a.sink / maxf(a.alt, 1.0)
func _glide(a: SmallPlane, r: String) -> void:
	a.rwy = r; a.cleared = true; a.want = ""; a.phase = &"glide"; a.long_way = false; if holder == "" or find(holder) == null and holder != CARS: holder = a.cs
	var s := side(r); a.path = [[Vector2(s * (HALF + 250.0), 0.0), ""], [Vector2(s * HALF, 0.0), "touch"]]; var l := a.p.distance_to(a.path[0][0]) + 250.0; var need: float = l / (TYPES[a.type].final * 1.2); if a.alt / maxf(a.sink, 0.1) > need * 0.98: a.sink = a.alt / (need + 1.5)
func _falls(a: SmallPlane) -> void:
	var land := absf(a.p.x) < 1100.0 and a.p.y > -190.0 and a.p.y < 400.0; a.alt = 0.0; a.v = 0.0; a.path = []; a.phase = &"stuck"; a.want = ""; a.cleared = false; if holder == a.cs: holder = ""
	marks["bad"] = marks.get("bad", 0) + 1; happened.emit("crash", "%s came down %s" % [a.cs, "in the grass, short of the runway" if land else "in the water, short of the runway"])
	news.append({"text": "%s came down %s. Everybody got out." % [a.cs, "in the grass" if land else "in the water"], "good": false, "rep": -2.5 if land else -5.0}); _after(300.0, func() -> void: a.phase = &"gone")
func _stuck(a: SmallPlane) -> void:
	a.phase = &"stuck"; a.path = []; a.v = 0.0; holder = a.cs; var e := a.trouble == "engine!"
	_says(a, "%s, we're down and we're all right. The engine is dead, I can't move." % a.cs if e else "%s, a tyre has burst, we can't move. We block your runway, sorry." % a.cs, "stuck", "on the runway, can't move"); _after(34.0, _truck_ask.bind("tow", a.cs))
	if e: _after(80.0, func() -> void: if rescue["for"] != a.cs and a.phase == &"stuck": _say(a.cs, "%s, there's smoke coming out. Is somebody on the way?" % a.cs, "pilot")); _after(190.0, func() -> void: if rescue["for"] != a.cs: rescue["for"] = a.cs; news.append({"text": "Nobody called the fire engine for %s" % a.cs, "good": false, "rep": -1.6}))

## The red phone. It always goes to the one who needs help most.
func a_doc(id: String) -> SmallPlane: var a := find(id); return a if a != null and a.want == "doctor" else null
func call_rescue() -> String:
	var l := planes.filter(func(a: SmallPlane) -> bool: return a.trouble in ["engine!", "ill!"] and rescue["for"] != a.cs)
	if l.is_empty(): _say(FIRE, "Fire and rescue. Everything is quiet here.", "phone"); return ""
	var a: SmallPlane = l[0]; rescue = {"at": t, "for": a.cs}; _say(FIRE, "Fire and rescue, understood, %s. %s" % [a.cs, "The fire engine is at the runway in a minute." if a.trouble == "engine!" else "The doctor is at the stands in two minutes."], "phone")
	engine.way = [[Vector2(GATEWAY, LANE), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(LINKS.A1, TAXI), ""], [Vector2(LINKS.A1, 62.0), "ready"]] if a.trouble == "engine!" else [[Vector2(GATEWAY, 158.0), "doctor"]]; engine.stay = 14.0 if a.trouble == "engine!" else 100.0; return a.cs
func _engine_at_place(what: String) -> void:
	var a := find(rescue["for"])
	match what:
		"ready":
			if a == null: engine.way = [[Vector2(LINKS.A1, TAXI), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(GATEWAY, LANE), ""], [GARAGE, ""]]; return
			if a.phase == &"stuck": engine.way = [[Vector2(LINKS.A1, 5.0), ""], [Vector2(a.p.x - 18.0, 6.0), "beside"]] if a.p.y > -60.0 and absf(a.p.x) < 1100.0 else [[Vector2(LINKS.A1, 61.0), "beside"]]
			else: engine.stay = 3.0; engine.way = [[Vector2(LINKS.A1, 62.0), "ready"]]
		"beside": _say(FIRE, "We're beside %s. Nobody is hurt, the engine is cold." % (a.cs if a != null else "it"), "phone"); news.append({"text": "The fire engine was there when %s stopped" % rescue["for"], "good": true, "rep": 1.4}); engine.stay = 40.0; engine.way = [[Vector2(LINKS.A1, 5.0), ""], [Vector2(LINKS.A1, TAXI), ""], [Vector2(GATEWAY, TAXI), ""], [Vector2(GATEWAY, LANE), ""], [GARAGE, ""]]
		"doctor":
			if a != null and a.phase != &"parked": engine.stay = 3.0; engine.way = [[Vector2(GATEWAY, 158.0), "doctor"]]
			elif a != null: engine.way = [[Vector2(STANDS[a.stand][0] - 9.0, 166.0), "there"]]
			else: engine.way = [[GARAGE, ""]]
		"there": engine.stay = 60.0; engine.way = [[GARAGE, ""]]; if a != null: _ill_end(a)
func _ill_parked(a: SmallPlane) -> void:
	a.set_meta("in_at", t)
	if rescue["for"] == a.cs: _says(a, "%s, parked. They're bringing him out." % a.cs, "", "stand " + a.stand); return
	_says(a, "%s, parked. Where is the doctor?" % a.cs, "doctor", "stand " + a.stand); _after(260.0, func() -> void: if rescue["for"] != a.cs: a.want = ""; a.trouble = ""; news.append({"text": "No doctor came for the passenger on %s. A taxi took him to the ferry." % a.cs, "good": false, "rep": -2.2}))
func _ill_end(a: SmallPlane) -> void:
	var ok: bool = t - float(a.get_meta("in_at", t)) < 75.0 and t - float(a.get_meta("ill_at", t)) < 900.0; a.trouble = ""; a.want = ""
	_say(FIRE, "We've got him. He's breathing, he goes to the hospital now." if ok else "We've got him, but it took long. He's very weak.", "phone"); news.append({"text": "The passenger of %s is going to be all right" % a.cs if ok else "The passenger of %s waited too long and is very ill" % a.cs, "good": ok, "rep": 1.8 if ok else -1.0})

## The light gun: the only thing a pilot without a radio understands.
func light(cs: String, colour: String) -> void:
	var a := find(cs); if a == null: return
	if colour == "green" and a.phase in [&"join", &"downwind", &"base", &"final"]: a.cleared = true; a.want = ""; if holder == "" or find(holder) == null and holder != CARS: holder = a.cs
	elif colour == "red" and a.phase in [&"base", &"final"]: _around(a, false)
