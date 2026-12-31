extends RefCounted
## Reads the tapes after an accident or a serious near miss and says why it happened, in plain words.
## Finding.make(record, event) -> Dictionary, see bottom of the file for its fields. Pure logic: no nodes, no running simulation.
##
## How the cause is found. Runways: every clearance that let somebody onto the runway is judged against what was true at that second;
## the first one that was wrong is the cause. If none was wrong, either somebody was there without a clearance, or a needed
## instruction never came. In the air: each turn, climb or approach clearance is replayed on paper with and without it; the one that
## turned a safe picture into a collision course is the cause. Nothing is guessed: when the tapes show no cause, the finding says so.

const Record := preload("res://inquiry/record.gd")
const P := Aircraft.Phase
const NM := 1852.0
const NEED := {"HH": [4.0, 90.0], "HM": [5.0, 120.0], "HL": [6.0, 120.0], "ML": [4.0, 60.0]}   ## wake: miles on final, seconds between takeoffs
const RUNWAY_ORDERS := ["LAND", "LUAW", "TAKEOFF", "CROSS"]
const AIR_ORDERS := ["HEADING", "ALTITUDE", "DIRECT", "APPROACH", "GO_AROUND", "CANCEL_APPROACH", "TAKEOFF"]
const POS := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Center"}

var r: Record
var ev: Dictionary
var t := 0.0
var a: Record.Track
var b: Record.Track
var crash := true
var chain: Array = []             ## [{t, kind, text, sub, ids, by, root, bad}]
var prevent: Array = []           ## [{text, until}]
var saw: Array = []
var shares := {"you": 0.0, "colleague": 0.0, "crew": 0.0, "equipment": 0.0, "chance": 0.0}
var code := "unknown"
var category := "single"
var title := ""
var headline := ""
var lesson := ""
var place := ""
var _hour := 12.0
var _hour_t := 0.0

static func make(record: Record, event: Dictionary) -> Dictionary:
	var f = load("res://inquiry/finding.gd").new()
	return f._make(record, event)

func _make(record: Record, event: Dictionary) -> Dictionary:
	r = record; ev = event; t = event.t; crash = event.get("kind", "crash") == "crash"
	a = r.track(event.a); b = r.track(event.get("b", -1))
	if not r.weather.is_empty(): _hour = r.weather[-1].hour; _hour_t = r.weather[-1].t
	if a == null: a = b; b = null
	if a == null: return _pack()
	_classify()
	match category:
		"runway": _runway()
		"air": _air()
		"wake": _wake()
		"ground": _taxiing()
		_: _single()
	_alarms(); _equipment(); _eyes()
	var order := {"equipment": 0.0, "order": 0.01, "missing": 0.02, "pilots": 0.03, "alert": 0.04}
	chain.sort_custom(func(x, y): return x.t + order.get(x.kind, 0.0) < y.t + order.get(y.kind, 0.0))
	return _pack()

# ================================================================== words
func hour_at(x: float) -> float:
	return r.clock_at(x, fposmod(_hour + (x - _hour_t) / 3600.0, 24.0))

func clock(x: float, sec := true) -> String:
	var s := int(round(hour_at(x) * 3600.0)) % 86400
	return "%02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60] if sec else "%02d:%02d" % [s / 3600, (s / 60) % 60]

static func secs(x: float) -> String:
	var n := maxi(1, roundi(x))
	if n < 100: return "1 second" if n == 1 else "%d seconds" % n
	if n > 290 or n % 60 < 4 or n % 60 > 56: return "%d minutes" % roundi(n / 60.0)
	return "%d minute%s %d seconds" % [n / 60, "" if n < 120 else "s", n % 60]

static func miles(m: float) -> String:
	var x := m / NM
	return "%d m" % int(snappedf(m, 10.0)) if m < 450.0 else ("%.1f miles" % x if x < 9.95 else "%d miles" % roundi(x))

static func feet(f: float) -> String:
	var s := str(int(snappedf(f, 100.0 if f >= 950.0 else 10.0)))
	return (s.left(-3) + "," + s.right(3) if s.length() > 3 else s) + " feet"

func who(pos: StringName, by: String, cap := true) -> String:
	if by == "you": return "You" if cap else "you"
	return "%s" % POS.get(pos, "The controller")

func type_name(x: Record.Track) -> String:
	return str(x.perf().get("name", x.type))

## An instruction in the past tense, as it was sent.
func said(o: Dictionary, flown := false) -> String:
	var c: Dictionary = o.cmd if flown or not o.has("meant") else o.meant
	var w := who(o.pos, o.by); var cs: String = o.cs
	match str(c.get("t", "")):
		"LAND": return "%s cleared %s to land on runway %s." % [w, cs, c.get("runway", "")]
		"TAKEOFF": return "%s cleared %s for takeoff on runway %s." % [w, cs, c.get("runway", "")]
		"LUAW": return "%s told %s to line up on runway %s and wait." % [w, cs, c.get("runway", "")]
		"CROSS": return "%s told %s to cross runway %s." % [w, cs, c.get("runway", "")]
		"HEADING":
			var turn: String = {"L": "turn left", "R": "turn right"}.get(str(c.get("turn", "")).left(1).to_upper(), "fly")
			return "%s told %s to %s heading %s." % [w, cs, turn, Units.hdg3(float(c.get("hdg", 0)))]
		"ALTITUDE":
			var now := r.track(o.ids[0]).alt(o.t) if r.track(o.ids[0]) != null else 0.0; var ft := float(c.get("ft", 0))
			return "%s told %s to %s %s." % [w, cs, "climb to" if ft > now + 250.0 else ("descend to" if ft < now - 250.0 else "stay at"), feet(ft)]
		"SPEED": return "%s told %s to fly %s." % [w, cs, "%d knots" % int(c.get("kt", 0)) if float(c.get("kt", -1)) > 0.0 else "its own speed"]
		"DIRECT": return "%s sent %s direct to %s." % [w, cs, c.get("fix", "")]
		"APPROACH": return "%s cleared %s for the approach to runway %s." % [w, cs, c.get("runway", "")]
		"GO_AROUND": return "%s sent %s around." % [w, cs]
		"CANCEL_TAKEOFF": return "%s told %s to stop its takeoff." % [w, cs]
		"CANCEL_APPROACH": return "%s took back the approach clearance of %s." % [w, cs]
		"CONTACT": return "%s sent %s to %s." % [w, cs, POS.get(StringName(str(c.get("pos", ""))), "the next frequency")]
		"HOLD_POSITION": return "%s told %s to stop where it was." % [w, cs]
		"TRAFFIC": return "%s told %s about other traffic." % [w, cs]
		"TAXI", "TAXI_GATE": return "%s gave %s its taxi route." % [w, cs]
		"PUSHBACK": return "%s let %s push back." % [w, cs]
		"CONTINUE": return "%s told %s to continue its approach." % [w, cs]
	return "%s gave %s an instruction." % [w, cs]

func step(x: float, kind: String, text: String, sub := "", ids := [], by := "", root := false) -> Dictionary:
	var e := {"t": x, "clock": clock(x), "kind": kind, "text": text, "sub": sub, "ids": ids, "by": by, "root": root}
	chain.append(e)
	return e

func way_out(text: String, until := INF) -> void:
	if prevent.size() < 3: prevent.append({"text": text, "until": until, "clock": clock(until) if until < INF else "", "before": t - until if until < INF else 0.0})

func give(k: String, v: float) -> void:
	shares[k] = shares.get(k, 0.0) + v

## Who is to blame for something a controller did or did not do.
func side(by: String) -> String:
	return "you" if by == "you" else "colleague"

func holder(x: Record.Track, at: float) -> StringName:
	var c: StringName = x.state(at).get("controller", &"TWR")
	return &"APP" if c == &"CTR" else c

func mine(pos: StringName) -> bool:
	return ev.get("staffing", Game.staffing).get(pos, "AI") == "PLAYER"

# ================================================================== what kind of accident
func phase_at(x: Record.Track, at: float) -> int:
	var p := x.phase(at); var u := at
	while p == P.CRASHED and u > at - 8.0: u -= 0.2; p = x.phase(u)
	return p

func pair_at(p: Vector3) -> String:
	for k in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[k]
		if absf(p.z - q.z) < 85.0 and p.x > q.x0 - 700.0 and p.x < q.x1 + 700.0: return k
	return ""

func _classify() -> void:
	var p := a.pos(t); var pr := pair_at(p)
	if b != null:
		var q := b.pos(t)
		var low := minf(p.y, q.y)
		var known := str(ev.get("what", ""))
		if known == "wake" and not a.on_ground(t - 0.3): category = "wake"; return
		if pr == "": pr = pair_at(q)
		if pr != "" and low < 60.0 and (low < 3.0 or phase_at(a, t) in [P.LANDING_ROLL, P.TAKEOFF_ROLL] or phase_at(b, t) in [P.LANDING_ROLL, P.TAKEOFF_ROLL] or p.y < 60.0 and q.y < 60.0): category = "runway"; place = pr; return
		category = "ground" if low < 3.0 else "air"
		return
	if not a.on_ground(t - 0.3) and (not _wake_lead(a).is_empty() or r.about([a.id], "alert").any(func(e): return e.what == "wake" and e.t > t - 150.0 and e.t <= t)): category = "wake"; return
	category = "single"

# ================================================================== runways
func rwy_pair(rw) -> String:
	return Airport.RWY[rw].pair if Airport.RWY.has(rw) else (str(rw) if Airport.PAIRS.has(rw) else "")

## Seconds until an aircraft on approach reaches the runway, INF when it is not coming to it. Negative = already over it.
func inbound(x: Record.Track, at: float, pair: String) -> float:
	if x.on_ground(at) or not phase_at(x, at) in [P.FINAL, P.ARRIVAL]: return INF
	var st := x.state(at + 0.15); var rw := str(st.get("appr", ""))
	if rw_none(rw) or Airport.RWY[rw].pair != pair: return INF
	var l: Vector2 = Airport.rwy_local(rw, x.pos(at))
	if absf(l.y) > 1200.0 and -l.x < 12.0 * NM or -l.x > 16.0 * NM: return INF
	return -l.x / maxf(x.val(at, Record.GS) * 0.5144, 40.0)

func rw_none(rw: String) -> bool:
	return not Airport.RWY.has(rw)

func out_text(x: Record.Track, at: float, pair: String) -> String:
	var rw := str(x.state(at + 0.15).get("appr", ""))
	if rw_none(rw) or Airport.RWY[rw].pair != pair: return ""
	return miles(maxf(-Airport.rwy_local(rw, x.pos(at)).x, 0.0))

## The runway orders that were still in force for x at that second.
func leave_for(x: Record.Track, at: float, pair: String) -> Dictionary:
	var out := {}
	for o in x.orders:
		if o.t > at + 0.05: break
		var c: Dictionary = o.cmd
		match str(c.get("t", "")):
			"LAND", "LUAW", "TAKEOFF", "CROSS":
				if rwy_pair(c.get("runway", "")) == pair: out = o
				elif c.t == "LAND" and not out.is_empty() and out.cmd.t == "LAND": out = {}
			"GO_AROUND", "CANCEL_TAKEOFF", "CANCEL_APPROACH": out = {}
	return out

func role(x: Record.Track, at: float, pair: String) -> String:
	match phase_at(x, at):
		P.FINAL, P.LANDING_ROLL: return "landing"
		P.GO_AROUND: return "going around"
		P.TAKEOFF_ROLL, P.CLIMB: return "takeoff"
		P.LINED_UP: return "lined up"
		P.VACATING:
			var u := at
			while u > at - 90.0 and x.on_runway(u) == pair: u -= 1.0
			return "leaving" if phase_at(x, u) in [P.FINAL, P.LANDING_ROLL] or x.on_runway(at - 90.0) == pair else "crossing"
	var o := leave_for(x, at, pair)
	if not o.is_empty() and o.cmd.t in ["LUAW", "TAKEOFF"]: return "lined up"
	return "crossing"

## When x came onto this runway: touched down, or crossed the line.
func since(x: Record.Track, pair: String) -> float:
	var u := t
	while u > r.from and (x.on_runway(u) == pair): u -= 0.2
	return minf(u + 0.2, t)

## Was this clearance a mistake at the second it was given? {bad, why, sub}
func judge(o: Dictionary, x: Record.Track, y: Record.Track, pair: String) -> Dictionary:
	var at: float = o.t; var ok := {"bad": false, "why": ""}
	var on := y.on_runway(at) == pair; var ph := phase_at(y, at); var v := y.val(at, Record.GS); var coming := inbound(y, at, pair); var mine_ := inbound(x, at, pair)
	var has := leave_for(y, at - 0.05, pair); var rolling := ph == P.TAKEOFF_ROLL; var landing := ph == P.LANDING_ROLL
	var cleared: String = str(has.cmd.t) if not has.is_empty() else ""
	var before: bool = not on and cleared in ["LUAW", "TAKEOFF", "CROSS"] and y.on_ground(at) and at - has.t < 90.0 and not _left_since(y, has.t, at, pair)
	match str(o.cmd.t):
		"LAND":
			if on and not rolling and not landing and ph != P.VACATING and (mine_ < 70.0 or cleared != "TAKEOFF" and cleared != "CROSS"):
				return {"bad": true, "why": "%s was %s." % [y.callsign, "already standing on that runway" if v < 5.0 else "on that runway"]}
			if on and (rolling or landing or ph == P.VACATING) and mine_ < 22.0 and v < 60.0: return {"bad": true, "why": "%s was still on that runway." % y.callsign}
			if before and (cleared != "TAKEOFF" or mine_ < 60.0): return {"bad": true, "why": "%s had already been sent onto that runway %s earlier." % [y.callsign, secs(at - has.t)]}
			if coming < INF and coming < mine_ and _opposite(x, y, at): return {"bad": true, "why": "%s was landing on the same strip from the other end." % y.callsign}
		"LUAW", "TAKEOFF":
			var limit := 90.0 if o.cmd.t == "LUAW" else 62.0
			if coming < INF and _against(o, y, at): limit = 150.0
			if coming > -4.0 and coming < limit:
				var opp := _against(o, y, at)
				return {"bad": true, "why": "%s was %s from the runway%s%s." % [y.callsign, out_text(y, at, pair), ", coming the other way" if opp else "", " and cleared to land" if cleared == "LAND" else ""]}
			if landing and v > 30.0 and _toward(y, x, at): return {"bad": true, "why": "%s had just touched down and was rolling towards it." % y.callsign}
			if on and o.cmd.t == "TAKEOFF" and not rolling and not (landing and v > 50.0): return {"bad": true, "why": "%s was %s the runway." % [y.callsign, "still on" if v < 5.0 or ph == P.VACATING else "crossing"]}
			if on and rolling and _toward(y, x, at): return {"bad": true, "why": "%s was taking off towards it." % y.callsign}
			if before: return {"bad": true, "why": "%s had been sent onto the same runway %s earlier." % [y.callsign, secs(at - has.t)]}
		"CROSS":
			if coming > -4.0 and coming < 60.0: return {"bad": true, "why": "%s was %s from the runway%s." % [y.callsign, out_text(y, at, pair), " and cleared to land" if cleared == "LAND" else ""]}
			if on and rolling and _toward(y, x, at): return {"bad": true, "why": "%s was already rolling for takeoff." % y.callsign}
			if on and landing and v > 25.0 and _toward(y, x, at): return {"bad": true, "why": "%s had just landed and was rolling towards it." % y.callsign}
			if cleared == "TAKEOFF" and y.on_ground(at) and _toward(y, x, at): return {"bad": true, "why": "%s already had its takeoff clearance." % y.callsign}
	return ok

func _left_since(y: Record.Track, t0: float, at: float, pair: String) -> bool:
	var was := false; var u := t0
	while u <= at:
		if y.on_runway(u) == pair: was = true
		elif was: return true
		u += 1.0
	return false

func _toward(y: Record.Track, x: Record.Track, at: float) -> bool:
	return (x.pos(at) - y.pos(at)).dot(Units.dir(y.val(at, Record.HDG))) > -60.0

func _against(o: Dictionary, y: Record.Track, at: float) -> bool:
	var mine_rw := str(o.cmd.get("runway", "")); var rw := str(y.state(at + 0.15).get("appr", ""))
	return Airport.RWY.has(mine_rw) and Airport.RWY.has(rw) and Airport.RWY[rw].hdg != Airport.RWY[mine_rw].hdg

func _opposite(x: Record.Track, y: Record.Track, at: float) -> bool:
	var p := str(x.state(at + 0.15).get("appr", "")); var q := str(y.state(at + 0.15).get("appr", ""))
	return Airport.RWY.has(p) and Airport.RWY.has(q) and Airport.RWY[p].hdg != Airport.RWY[q].hdg

func _runway() -> void:
	var pair := place; var ra := role(a, t - 0.1, pair); var rb := role(b, t - 0.1, pair)
	# a is the one that was moving fast: the landing or the takeoff
	var rank := {"landing": 0, "going around": 0, "takeoff": 1, "leaving": 2, "lined up": 3, "crossing": 4}
	if rank[rb] < rank[ra]: var x := a; a = b; b = x; var y := ra; ra = rb; rb = y
	title = "%s on runway %s" % ["Collision" if crash else "Near miss", pair]
	var list := []
	for tr in [a, b]:
		for o in tr.orders:
			if o.t <= t and o.t > t - 420.0 and str(o.cmd.get("t", "")) in RUNWAY_ORDERS and rwy_pair(o.cmd.get("runway", "")) == pair: list.append([o, tr, b if tr == a else a])
	list.sort_custom(func(x, y): return x[0].t < y[0].t)
	var cur_a := leave_for(a, t, pair); var cur_b := leave_for(b, t, pair)
	var in_a := since(a, pair); var in_b := since(b, pair)
	# a clearance taken back by a go-around order no longer explains anything; one that was used up does
	var root := {}; var marks := {}
	for e in list:
		var o: Dictionary = e[0]
		if _taken_back(o, e[1]): continue
		var j := judge(o, e[1], e[2], pair); marks[o] = j
		if j.bad and root.is_empty(): root = {"o": o, "x": e[1], "y": e[2], "j": j}
	var perm_b := not cur_b.is_empty() or rb == "leaving"
	var perm_a := not cur_a.is_empty() or ra == "going around"
	if perm_b and rb == "crossing" and in_b - cur_b.get("t", in_b) > 240.0: perm_b = false
	var trespass: Record.Track = null
	if not perm_b and rb != "leaving": trespass = b
	elif not perm_a: trespass = a
	# somebody who was there without leave came first, unless a wrong clearance came even earlier for the pair as it was
	for e in list:
		var o: Dictionary = e[0]
		var is_root: bool = not root.is_empty() and root.o == o and trespass == null
		if not is_root and o.t < t - 240.0: continue
		var j: Dictionary = marks.get(o, {"bad": false, "why": ""})
		step(o.t, "order", said(o), j.why if j.bad else _fine_words(o, e[1], pair), [e[1].id], o.by, is_root)
	if trespass != null: _trespass(trespass, a if trespass == b else b, pair, in_b if trespass == b else in_a)
	elif not root.is_empty() and root.o.has("misread") and rwy_pair(root.o.meant.get("runway", "")) != pair: _misheard(root.o, root.x)
	elif not root.is_empty(): _wrong_clearance(root, pair, ra, rb)
	else: _too_long(pair, ra, rb, in_b, cur_b)
	_answers(pair)
	headline = headline if headline != "" else title

func _taken_back(o: Dictionary, x: Record.Track) -> bool:
	return x.orders.any(func(q): return q.t > o.t and q.t < t - 25.0 and str(q.cmd.get("t", "")) in ["GO_AROUND", "CANCEL_TAKEOFF"])

func _fine_words(o: Dictionary, x: Record.Track, pair: String) -> String:
	if o.cmd.t == "LAND":
		var d := out_text(x, o.t, pair)
		return "It was %s out." % d if d != "" else ""
	return ""

func _wrong_clearance(root: Dictionary, pair: String, ra: String, rb: String) -> void:
	var o: Dictionary = root.o; var x: Record.Track = root.x; var y: Record.Track = root.y; var w := who(o.pos, o.by)
	match str(o.cmd.t):
		"LAND":
			code = "land_occupied"
			headline = "%s cleared %s to land on a runway where %s was still standing." % [w, x.callsign, y.callsign] if y.on_runway(o.t) == pair else "%s cleared %s to land after %s had been sent onto the same runway." % [w, x.callsign, y.callsign]
			way_out("Leave %s without a landing clearance until %s is off the runway." % [x.callsign, y.callsign], o.t)
			lesson = "Before you say cleared to land, look down the whole runway, then at the strip bay."
		"LUAW", "TAKEOFF":
			var opp := _against(o, y, o.t)
			var coming := inbound(y, o.t, pair)
			code = "takeoff_against_landing" if o.cmd.t == "TAKEOFF" and coming < INF else ("lineup_before_landing" if coming < INF else "takeoff_occupied")
			if coming < INF: headline = "%s %s %s with %s %s from landing%s." % [w, "cleared" if o.cmd.t == "TAKEOFF" else "sent", x.callsign + (" for takeoff" if o.cmd.t == "TAKEOFF" else " onto the runway"), y.callsign, out_text(y, o.t, pair), " on the other end" if opp else ""]
			else: headline = "%s cleared %s for takeoff while %s was on the same runway." % [w, x.callsign, y.callsign]
			way_out("Keep %s behind the holding line until %s." % [x.callsign, y.callsign + (" has landed and turned off" if coming < INF else " is clear")], o.t)
			lesson = "Check the final approach before anybody enters a runway. A landing two miles out needs about 50 seconds."
		"CROSS":
			code = "crossing_wrong"
			var how := "about to land" if inbound(y, o.t, pair) < INF else ("rolling for takeoff" if phase_at(y, o.t) == P.TAKEOFF_ROLL else ("landing" if phase_at(y, o.t) == P.LANDING_ROLL else "cleared for takeoff"))
			headline = "%s told %s to cross the runway while %s was %s." % [w, x.callsign, y.callsign, how]
			way_out("Let %s wait at the line until %s has passed." % [x.callsign, y.callsign], o.t)
			lesson = "Crossing a runway is like entering it for takeoff: look both ways first."
	give(side(o.by), 0.85); give("crew", 0.1)

func _trespass(x: Record.Track, y: Record.Track, pair: String, entered: float) -> void:
	var before := x.orders.filter(func(o): return o.t <= entered + 0.5 and o.t > entered - 420.0)
	var last: Dictionary = before[-1] if not before.is_empty() else {}
	var landing := phase_at(x, t) in [P.FINAL, P.LANDING_ROLL]
	for e in r.about([x.id], "alert"): if e.what == "runway incursion" and absf(e.t - entered) < 1.5: entered = minf(entered, e.t)
	code = "no_clearance"
	var held: Array = before.filter(func(o): return "hold_short" in o.cmd or str(o.cmd.get("t", "")) in ["TAXI", "TAXI_GATE", "HOLD_POSITION"])
	if landing:
		headline = "%s landed on runway %s without a landing clearance." % [x.callsign, pair]
		step(entered, "pilots", "%s came in to land without a clearance." % x.callsign, "Nothing on the tapes allows it.", [x.id], "crew", true)
	else:
		headline = "%s went onto the runway without permission, in front of %s." % [x.callsign, y.callsign]
		step(entered, "pilots", "%s went over the holding line without permission." % x.callsign, ("Its last instruction came %s earlier: %s" % [secs(entered - last.t), _short(last)] if not last.is_empty() else "No instruction on the tapes allows it.") if held.is_empty() or last.is_empty() else "It had its taxi route, which ends at the line. Nobody cleared it any further.", [x.id], "crew", true)
	give("crew", 0.9); give("chance", 0.05)
	way_out("Only the crew of %s could have prevented the entry itself." % x.callsign, entered)
	lesson = "Keep looking at the holding lines, even when everybody has been told to wait. A runway alarm needs an answer at once."

func _short(o: Dictionary) -> String:
	var s := said(o); return s.left(1).to_lower() + s.substr(1) if o.by == "you" else s

func _misheard(o: Dictionary, x: Record.Track) -> void:
	var names := {"runway": "runway", "hdg": "heading", "ft": "altitude", "kt": "speed", "heading": "heading"}
	var k := str(o.get("misread", "")); var what: String = names.get(k, "instruction")
	var fmt := func(v) -> String: return feet(float(v)) if k == "ft" else (Units.hdg3(float(v)) if k in ["hdg", "heading"] else str(v))
	code = "misheard"
	headline = "%s heard %s %s instead of %s, read it back wrong, and nobody noticed." % [x.callsign, what, fmt.call(o.cmd.get(k)), fmt.call(o.meant.get(k))]
	for e in chain:
		if e.root: e.sub = "That would have kept them apart."
		e.root = false
	step(o.t + 0.05, "pilots", "%s read back %s %s. The instruction was %s." % [x.callsign, what, fmt.call(o.cmd.get(k)), fmt.call(o.meant.get(k))], "%s did not correct it." % who(o.pos, o.by), [x.id], "crew", true)
	give("crew", 0.62); give(side(o.by), 0.3)
	way_out("Say the %s again when the readback is wrong. You have about ten seconds before the crew acts on it." % what, o.t)
	lesson = "Listen to every readback to its end, above all to the numbers."

## Every clearance was right when it was given, but somebody was still there when the other one came.
func _too_long(pair: String, ra: String, rb: String, in_b: float, cur_b: Dictionary) -> void:
	code = "left_on_runway"
	var stay := t - in_b; var pos := holder(b, t - 1.0) if rb != "leaving" else &"TWR"
	var by := "you" if mine(&"TWR") else "colleague"
	var when := t
	while when > in_b and inbound(a, when, pair) == INF: when -= 1.0      # the crew has broken off by itself: back to the time when it was still coming
	while when > in_b and inbound(a, when, pair) < 45.0: when -= 1.0
	if when <= in_b: when = in_b + 1.0
	if rb == "lined up":
		var takeoff: bool = not cur_b.is_empty() and cur_b.cmd.t == "TAKEOFF"
		headline = "%s stood on the runway for %s and nobody moved it or sent %s around." % [b.callsign, secs(stay), a.callsign] if not takeoff else "%s was slow to start its takeoff and nobody sent %s around." % [b.callsign, a.callsign]
	elif rb == "leaving": headline = "%s was still leaving the runway when %s came, and nobody sent %s around." % [b.callsign, a.callsign, a.callsign]
	elif rb == "takeoff": headline = "%s and %s used the runway too close behind each other." % [b.callsign, a.callsign]
	else: headline = "%s was still crossing when %s came, and nobody sent %s around." % [b.callsign, a.callsign, a.callsign]
	step(when, "missing", "No instruction came." , "%s was on the runway and %s was %s away. This was the time to send %s around." % [b.callsign, a.callsign, secs(maxf(t - when, 2.0)), a.callsign], [a.id, b.id], by, true)
	give(side(by), 0.75); give("crew", 0.2)
	lesson = "When the runway is not free with a landing one mile out, send it around. It costs four minutes."

## Everything done about it once it was going wrong, and what else would have worked.
func _answers(pair: String) -> void:
	var danger := t
	for e in chain: if e.root: danger = e.t
	var landing: bool = phase_at(a, t - 0.2) in [P.FINAL, P.LANDING_ROLL, P.GO_AROUND]
	for tr in [a, b]:
		for o in tr.orders:
			if o.t < danger - 0.01 or o.t > t: continue
			if str(o.cmd.get("t", "")) in ["GO_AROUND", "CANCEL_TAKEOFF", "HOLD_POSITION"]: step(o.t, "order", said(o), "%s before %s. It was too late." % [secs(t - o.t), "the collision" if crash else "they met"] if crash else "That kept them apart.", [tr.id], o.by)
	for e in r.about([a.id, b.id], "refused"):
		if e.t > danger and e.t <= t and e.cmd.get("t", "") in ["GO_AROUND", "CANCEL_TAKEOFF"]: step(e.t, "order", "%s tried to stop %s." % [who(e.pos, e.by), e.cs], e.why, e.ids, e.by)
	for e in r.about([a.id, b.id], "phase"):
		if e.now == P.GO_AROUND and e.why != "" and e.t <= t and e.t > danger: step(e.t, "pilots", "The crew of %s broke off the landing by themselves." % e.cs, "They saw %s." % e.why if "traffic" in e.why else "", e.ids, "crew")
	if landing:
		var u := t
		while u > danger and not (inbound(a, u, pair) > 9.0 and inbound(a, u, pair) < INF): u -= 0.5
		if u > danger + 1.0: way_out("Send %s around. That works until it is over the runway edge." % a.callsign, u)
	else:
		var u := t
		while u > danger and a.val(u, Record.IAS) > 90.0: u -= 0.5
		if u > danger + 1.0: way_out("Tell %s to stop its takeoff. That works below about 95 knots." % a.callsign, u)

# ================================================================== in the air
## Puts an instruction into a flight's assigned values.
func apply(st: Dictionary, c: Dictionary) -> Dictionary:
	var s := st.duplicate()
	match str(c.get("t", "")):
		"HEADING": s.heading = float(c.get("hdg", 0.0)); s.fix = ""; s.est = false
		"ALTITUDE": s.alt = float(c.get("ft", 0.0))
		"DIRECT": s.fix = str(c.get("fix", "")); s.heading = -1.0
		"APPROACH": s.appr = str(c.get("runway", ""))
		"CANCEL_APPROACH": s.appr = ""; s.est = false
		"GO_AROUND":
			var rw := str(st.get("appr", "")); s.appr = ""; s.est = false; s.alt = float(c.get("alt", 3000.0)) if float(c.get("alt", 0.0)) > 0.0 else 3000.0
			if Airport.RWY.has(rw): s.heading = float(Airport.RWY[rw].hdg)
			s.around = true
		"TAKEOFF": if float(c.get("heading", -1.0)) >= 0.0: s.heading = float(c.heading)
	return s

## Where a flight goes from `at` on with these values: a point every two seconds.
func project(x: Record.Track, at: float, st: Dictionary, n: int) -> PackedVector3Array:
	var out := PackedVector3Array(); var p := x.pos(at); var trk := x.val(at, Record.TRK); var gs := maxf(x.val(at, Record.GS), 110.0) * 0.5144; var vs := x.val(at, Record.VS) / 196.85
	var goal: float = Units.y_from_alt(st.alt) if float(st.get("alt", -1.0)) > 0.0 else (p.y if absf(vs) < 3.0 else INF * signf(vs))
	var rate := maxf(absf(vs), 8.5); var est: bool = st.get("est", false) and Airport.RWY.has(st.get("appr", "")); var rw := str(st.get("appr", ""))
	for i in n:
		var want := trk
		if est: want = Airport.RWY[rw].hdg
		elif float(st.get("heading", -1.0)) >= 0.0: want = st.heading
		elif str(st.get("fix", "")) != "" and Airport.FIXES.has(st.fix): want = Units.bearing(p, Airport.fix_pos(st.fix))
		if not est and Airport.RWY.has(rw):
			var l: Vector2 = Airport.rwy_local(rw, p)
			if absf(l.y) < 700.0 and l.x < -3000.0 and absf(Units.turn(trk, Airport.RWY[rw].hdg)) < 60.0: est = true; want = Airport.RWY[rw].hdg
		var d := clampf(Units.turn(trk, want), -5.4, 5.4) # 2.7 degrees a second
		p += Units.dir(trk + d * 0.5) * gs * 2.0; trk += d
		if est: p.y = minf(p.y, maxf(Airport.glide_y(maxf(0.0, -Airport.rwy_local(rw, p).x)), 0.0)); p.z = move_toward(p.z, Airport.RWY[rw].thr.z, 20.0)
		elif goal == INF or goal == -INF: p.y += vs * 2.0
		else: p.y = move_toward(p.y, goal, rate * 2.0)
		out.append(p)
	return out

## How close two paths come: 1 = as far as the rules ask, 0 = the same place. {m, i}
static func apart(pa: PackedVector3Array, pb: PackedVector3Array) -> Dictionary:
	var best := {"m": INF, "i": 0}
	for i in mini(pa.size(), pb.size()):
		var h := Vector2(pa[i].x - pb[i].x, pa[i].z - pb[i].z).length() / (3.0 * NM); var v := absf(pa[i].y - pb[i].y) * 3.2808 / 1000.0
		var m := maxf(h, v)
		if m < best.m: best = {"m": m, "i": i}
	return best

func _air() -> void:
	title = "%s in the air" % ("Collision" if crash else "Near miss")
	var p := a.pos(t); place = "%s %s of the airport, at %s" % [miles(Vector2(p.x, p.z).length()), _compass(p), feet(minf(a.alt(t), b.alt(t)))]
	var list := []
	for tr in [a, b]:
		for o in tr.orders:
			if o.t <= t and o.t >= maxf(tr.first_t(), t - 290.0) and str(o.cmd.get("t", "")) in AIR_ORDERS: list.append([o, tr, b if tr == a else a])
	list.sort_custom(func(x, y): return x[0].t < y[0].t)
	var cur := {}; var at_ := {}; var best := {}; var drop := 0.0
	for e in list:
		var o: Dictionary = e[0]; var x: Record.Track = e[1]; var y: Record.Track = e[2]
		var had: Dictionary = cur[x.id] if cur.has(x.id) and o.t - at_[x.id] < 1.6 else x.state(o.t - 0.05)
		var now := apply(had, o.cmd); cur[x.id] = now; at_[x.id] = o.t
		var other: Dictionary = cur[y.id] if cur.has(y.id) and o.t - at_[y.id] < 1.6 else y.state(o.t - 0.02)
		var n := clampi(int((t - o.t) / 2.0) + 16, 20, 150)
		if x.on_ground(o.t) or y.on_ground(o.t) and not str(o.cmd.t) == "TAKEOFF": continue
		var py := project(y, o.t, other, n)
		var was: float = minf(apart(project(x, o.t, had, n), py).m, 1.5); var is_: float = minf(apart(project(x, o.t, now, n), py).m, 1.5)
		o.risk = [was, is_]
		if is_ < 0.5 and was - is_ > 0.2 and was - is_ >= drop * 0.6: best = {"o": o, "x": x, "y": y, "n": n}; drop = was - is_
	for e in list:
		var o: Dictionary = e[0]
		var root: bool = not best.is_empty() and best.o == o
		var risk: Array = o.get("risk", [])
		if not root and (risk.is_empty() or absf(risk[0] - risk[1]) < 0.12) and list.size() > 4: continue
		var x: Record.Track = e[1]; var y: Record.Track = e[2]
		step(o.t, "order", said(o), "That put it on a course to meet %s." % y.callsign if root else ("%s was %s away." % [y.callsign, miles(Units.dist_h(x.pos(o.t), y.pos(o.t)))] if not risk.is_empty() else ""), [x.id], o.by, root)
	var alarm := {}
	for e in r.about([a.id, b.id], "alert"):
		if e.t <= t and e.ids.has(a.id) and e.ids.has(b.id) and (alarm.is_empty() or e.t < alarm.t): alarm = e
	if not best.is_empty():
		var o: Dictionary = best.o; var x: Record.Track = best.x; var y: Record.Track = best.y
		if o.has("misread") and _harmless_if_heard(best): _misheard(o, x)
		else:
			code = "turned_together" if o.cmd.t in ["HEADING", "DIRECT", "APPROACH"] else ("levels_crossed" if o.cmd.t == "ALTITUDE" else "climbed_into")
			var height := feet(minf(a.alt(t), b.alt(t)))
			match str(o.cmd.t):
				"ALTITUDE": headline = "%s sent %s through the height where %s was flying." % [who(o.pos, o.by), x.callsign, y.callsign]
				"GO_AROUND", "TAKEOFF": headline = "%s sent %s up into the path of %s." % [who(o.pos, o.by), x.callsign, y.callsign]
				_: headline = "%s turned %s towards %s at the same height, %s." % [who(o.pos, o.by), x.callsign, y.callsign, height]
			give(side(o.by), 0.9); give("chance", 0.05)
			way_out("Keep %s 1,000 feet above or below %s until they have passed." % [x.callsign, y.callsign] if o.cmd.t == "ALTITUDE" else "Give %s another heading, or 1,000 feet of height between the two first." % x.callsign, o.t)
	else:
		code = "nobody_separated"
		var from: float = alarm.t if not alarm.is_empty() else maxf(t - 90.0, maxf(a.first_t(), b.first_t()))
		var pos := holder(a, from); var pos_b := holder(b, from); var by := "you" if mine(pos) or mine(pos_b) else "colleague"
		if by == "you" and not mine(pos): pos = pos_b
		headline = "%s and %s were on crossing courses at the same height, and nobody separated them." % [a.callsign, b.callsign]
		step(from, "missing", "No instruction came to keep them apart.", "Both were with %s." % ("you" if by == "you" and pos == pos_b else who(pos, by, false)) if pos == holder(b, from) else "One was with %s, the other with %s." % [POS.get(holder(a, from), "nobody"), POS.get(holder(b, from), "nobody")], [a.id, b.id], by, true)
		give(side(by), 0.8); give("crew", 0.1); give("chance", 0.1)
	var root_t := t
	for e in chain: if e.root: root_t = e.t
	var last_try := {}
	for e in list: if e[0].t > root_t + 1.0: last_try = e[0]
	if not last_try.is_empty() and not chain.any(func(c): return c.kind == "order" and c.t == last_try.t): step(last_try.t, "order", said(last_try), "%s before %s. It did not have time to work." % [secs(t - last_try.t), "the collision" if crash else "they met"], last_try.ids, last_try.by)
	var u := t - 35.0
	if u > root_t + 4.0: way_out("Turn one of them away or change its height. That works until about 35 seconds before.", u)
	lesson = "When you turn one flight, look along its new line for a minute of flying. Two at the same height must never point at each other." if code != "levels_crossed" else "Before you change a height, check who is flying at every height on the way."

func _harmless_if_heard(e: Dictionary) -> bool:
	var o: Dictionary = e.o; var x: Record.Track = e.x; var y: Record.Track = e.y
	return apart(project(x, o.t, apply(x.state(o.t - 0.05), o.meant), e.n), project(y, o.t, y.state(o.t - 0.02), e.n)).m > 0.6

func _compass(p: Vector3) -> String:
	return ["north", "north east", "east", "south east", "south", "south west", "west", "north west"][int(round(Units.hdg_of(p) / 45.0)) % 8]

# ================================================================== wake turbulence
## The heavier aircraft whose air x flew into: {lead, age, d}
func _wake_lead(x: Record.Track) -> Dictionary:
	var best := {}
	var spots := []
	for back in [0.0, 6.0, 12.0]: spots.append([t - back, x.pos(t - back)])
	for k in r.tracks:
		var l: Record.Track = r.tracks[k]
		if l == x or not NEED.has(l.wake + x.wake) or l.size() < 2: continue
		for s in spots:
			var u: float = s[0] - 175.0
			while u < s[0] - 6.0:
				var q := l.pos(u)
				if not l.on_ground(u) and u >= l.first_t() and u <= l.last_t() and Units.dist_h(q, s[1]) < 420.0 and q.y > s[1].y - 60.0 and q.y < s[1].y + 280.0:
					var age: float = s[0] - u
					if age < NEED[l.wake + x.wake][1] + 25.0 and (best.is_empty() or age < best.age): best = {"lead": l, "age": age, "d": l.pos(minf(s[0], l.last_t())).distance_to(s[1])}
				u += 2.0
		# a lighter jet lifts off sooner and climbs through the heavy one's path a little later: the same runway inside the interval is enough
		var off_x := _airborne_at(x); var off_l := _airborne_at(l)
		if best.is_empty() and off_x < INF and off_l < off_x and off_x - off_l < NEED[l.wake + x.wake][1] - 5.0 and t - off_x < 100.0 and absf(l.pos(off_l).z - x.pos(off_x).z) < 100.0: best = {"lead": l, "age": off_x - off_l, "d": l.pos(minf(t, l.last_t())).distance_to(x.pos(t))}
	return best

func _wake() -> void:
	if b != null and NEED.has(a.wake + b.wake) and not NEED.has(b.wake + a.wake): var x := a; a = b; b = x
	var f := _wake_lead(a); var l: Record.Track = f.get("lead", b)
	if l == null: category = "single"; _single(); return
	b = l
	var need: Array = NEED.get(l.wake + a.wake, [5.0, 120.0]); var heavy := "a heavy aircraft" if l.wake == "H" else "a bigger aircraft"
	title = "%s in wake turbulence" % ("Loss of control" if crash else "Upset"); code = "wake"
	var p := a.pos(t); place = "%s %s of the airport, at %s" % [miles(Vector2(p.x, p.z).length()), _compass(p), feet(a.alt(t))]
	var off_a := _airborne_at(a); var off_l := _airborne_at(l)
	var root := {}
	if off_a < INF and off_l < INF and not a.is_arrival:
		var gap := off_a - off_l
		for o in a.orders: if o.t <= off_a and str(o.cmd.get("t", "")) == "TAKEOFF": root = o
		if not root.is_empty():
			var warned: bool = bool(root.cmd.get("wake", false))
			for o in l.orders: if str(o.cmd.get("t", "")) == "TAKEOFF" and o.t < root.t: step(o.t, "order", said(o), "%s is %s." % [type_name(l), heavy], [l.id], o.by)
			step(off_l, "pilots", "%s left the ground." % l.callsign, "Its wake stays behind it for about two minutes.", [l.id])
			step(root.t, "order", said(root), "Only %s after %s had left the ground. The rule is %s.%s" % [secs(root.t - off_l), l.callsign, "two minutes" if need[1] >= 119.0 else secs(need[1]), " It was warned about the wake, but a warning does not make it safe." if warned else " Nobody warned it about the wake."], [a.id], root.by, true)
			headline = "%s cleared %s for takeoff too soon behind %s, %s." % [who(root.pos, root.by), a.callsign, l.callsign, heavy]
			way_out("Let %s wait until %s." % [a.callsign, clock(off_l + need[1])], root.t)
			step(t - minf(f.get("age", 60.0), 1.0), "pilots", "%s flew into the wake of %s." % [a.callsign, l.callsign], "%s had passed the same place %s earlier. The gap between the takeoffs was %s." % [l.callsign, secs(f.get("age", gap)), secs(gap)], [a.id, l.id], "chance")
			lesson = "Behind a heavy, start the clock when its wheels leave the ground and count two minutes."
			give(side(root.by), 0.85); give("chance", 0.15)
			return
	# on the approach: who let the gap shrink?
	var d: float = Units.dist_h(a.pos(t), l.pos(minf(t, l.last_t()))) if l.last_t() > t - 1.0 else f.get("age", 60.0) * a.val(t, Record.GS) * 0.5144
	var u := t; var first := t
	while u > maxf(a.first_t(), l.first_t()):
		if Units.dist_h(a.pos(u), l.pos(u)) < need[0] * NM * 0.97: first = u
		elif u < first - 20.0: break
		u -= 2.0
	for tr in [a, l]:
		for o in tr.orders:
			if o.t < first + 1.0 and o.t > first - 240.0 and str(o.cmd.get("t", "")) in ["SPEED", "HEADING", "APPROACH", "DIRECT"] and (root.is_empty() or o.t > root.t): root = o
	var pos := holder(a, first); var by := "you" if mine(pos) else "colleague"
	if not root.is_empty(): step(root.t, "order", said(root), "After this the gap to %s was too small." % (l.callsign if root.ids[0] == a.id else a.callsign), root.ids, root.by, true); by = root.by; pos = root.pos
	else: step(first, "missing", "The gap behind %s became too small." % l.callsign, "%s was %s behind. It needs %d miles behind %s. Nobody slowed it down." % [a.callsign, miles(Units.dist_h(a.pos(first), l.pos(first))), int(need[0]), heavy], [a.id, l.id], by, true)
	headline = "%s let %s fly only %s behind %s, %s. The rule is %d miles." % [who(pos, by), a.callsign, miles(d), l.callsign, heavy, int(need[0])]
	step(t - 0.5, "pilots", "%s flew into the wake of %s." % [a.callsign, l.callsign], "%s had passed the same place %s earlier." % [l.callsign, secs(f.get("age", d / 70.0))], [a.id, l.id], "chance")
	way_out("Slow %s down early, or send it around once the gap is under %d miles." % [a.callsign, int(need[0])], t - 20.0)
	lesson = "On final a jet needs five miles behind a heavy. Slow the second one down early, ten miles out."
	give(side(by), 0.8); give("chance", 0.2)

func _airborne_at(x: Record.Track) -> float:
	for e in r.about([x.id], "phase"): if e.now == P.CLIMB and e.old == P.TAKEOFF_ROLL and e.t <= t: return e.t
	return INF

# ================================================================== one aircraft alone, and on the taxiways
func _single() -> void:
	category = "single"; var p := a.pos(t)
	title = "%s of %s" % ["Loss" if crash else "Upset", a.callsign]; place = "%s %s of the airport" % [miles(Vector2(p.x, p.z).length()), _compass(p)] if pair_at(p) == "" else "runway " + pair_at(p)
	title = "Accident of %s" % a.callsign if crash else title
	var em := {}
	for e in r.about([a.id], "emergency"): if e.t <= t: em = e
	var st := a.state(t); var kind := str(em.get("what", st.get("emergency", "")))
	var low := {}
	for e in r.about([a.id], "alert"): if e.what == "low altitude" and e.t <= t: low = e
	if kind != "" and kind != "radio" and kind != "medical":
		var since_: float = em.get("t", a.first_t())
		code = "emergency_" + kind; var words: String = {"engine": "lost an engine", "fuel": "ran out of fuel", "gear": "had a landing gear that did not work", "bird": "flew into a flock of birds", "hydraulic": "lost its hydraulics"}.get(kind, "had a technical failure")
		step(since_, "pilots", "%s declared an emergency." % a.callsign, "It %s." % words if kind != "fuel" else "It was running out of fuel and asked to land first.", [a.id], "chance", true)
		if kind == "fuel" and t - since_ > 420.0:
			var pos := holder(a, t - 5.0); var by := "you" if mine(pos) else "colleague"
			step(since_ + 300.0, "missing", "It was not brought in directly.", "It flew for another %s after its first call." % secs(t - since_), [a.id], by); give(side(by), 0.45); give("chance", 0.5)
			headline = "%s ran out of fuel after %s in the air as an emergency." % [a.callsign, secs(t - since_)]
			way_out("Give it the shortest way to a free runway when it first calls.", since_ + 60.0); lesson = "Low fuel comes before everybody else. Move the others, not the one in trouble."
		else:
			headline = "%s %s. No controller caused this accident." % [a.callsign, words]; give("chance", 1.0)
			way_out("Nothing you could have said would have prevented it."); lesson = "Some days are lost before you pick up the microphone. Clear the runway, call the fire crew, and keep the others flying."
	elif not low.is_empty():
		var root := {}
		for o in a.orders: if o.t <= low.t + 1.0 and str(o.cmd.get("t", "")) == "ALTITUDE": root = o
		code = "too_low"
		if not root.is_empty():
			step(root.t, "order", said(root), low.text.split(", ")[-1].capitalize() + "." if ", " in low.text else low.text, [a.id], root.by, true)
			headline = "%s sent %s too low for the ground below it." % [who(root.pos, root.by), a.callsign]; give(side(root.by), 0.85); give("crew", 0.1)
			way_out("Stay above the minimum height on the radar map, 7,500 feet round the mountain in the north west.", root.t)
		else: headline = "%s went below the safe height by itself." % a.callsign; step(low.t, "pilots", "%s went below the safe height." % a.callsign, low.text, [a.id], "crew", true); give("crew", 0.8)
		lesson = "The heights on the radar map are floors. Never clear anybody below them."
	else:
		code = "unknown"; headline = "The tapes do not show why %s was lost. No instruction from the tower led to it." % a.callsign; give("chance", 1.0)
		step(t - 1.0, "pilots", "%s did not call for help." % a.callsign, "Everything it had been told was in order.", [a.id], "chance", true)
		way_out("Nothing on the tapes points to a way out."); lesson = "Keep a picture of everybody in your head. It helps the rescue when something ends without a warning."

func _taxiing() -> void:
	title = "%s on the taxiways" % ("Collision" if crash else "Near miss"); place = "the taxiways"
	var va := a.val(t - 0.4, Record.GS); var vb := b.val(t - 0.4, Record.GS)
	if vb > va: var x := a; a = b; b = x
	var root := {}
	for tr in [a, b]:
		for o in tr.orders:
			if o.t <= t and o.t > t - 280.0 and str(o.cmd.get("t", "")) in ["TAXI", "TAXI_GATE", "PUSHBACK", "CONTINUE_TAXI", "GIVE_WAY", "CROSS"] and (root.is_empty() or o.t > root.t): root = o
	code = "taxi"
	if root.is_empty():
		headline = "%s ran into %s. No instruction led to it." % [a.callsign, b.callsign]; step(t - 2.0, "pilots", "%s did not stop for %s." % [a.callsign, b.callsign], "", [a.id, b.id], "crew", true); give("crew", 0.9); give("chance", 0.1)
	else:
		var o_id: int = root.ids[0]; var x := r.track(o_id); var y := b if x == a else a
		step(root.t, "order", said(root), "Its way led past %s, %s off." % [y.callsign, miles(Units.dist_h(x.pos(root.t), y.pos(root.t)))], root.ids, root.by, true)
		headline = "%s sent %s along a way that was blocked by %s, and the crew did not stop in time." % [who(root.pos, root.by), x.callsign, y.callsign]; give(side(root.by), 0.5); give("crew", 0.5)
		way_out("Tell one of them to give way, or to hold until the other has passed.", root.t)
	lesson = "At a junction somebody has to go second. Say who."

# ================================================================== alarms, equipment, eyes
func _alarms() -> void:
	var ids := [a.id] + ([b.id] if b != null else [])
	var seen := []; var best := {}
	for e in r.about(ids, "alert"):
		if e.t > t or e.what in ["crash", "emergency", "stuck"] or e.end < t - 60.0: continue
		if b != null and not (e.ids.has(a.id) and e.ids.has(b.id)) and not (category == "runway" and e.what == "runway incursion"): continue
		if best.is_empty() or e.t < best.t: best = e
		seen.append(e)
	alerts.clear()
	for e in seen:
		var done := _first_answer(ids, e.t); var wait: float = (done.t if not done.is_empty() else t) - e.t
		alerts.append({"t": e.t, "clock": clock(e.t), "text": e.text, "level": e.steps[0][1], "what": e.what, "unanswered": wait, "answered": not done.is_empty()})
	if best.is_empty(): return
	var done := _first_answer(ids, best.t); var lead := t - float(best.t); var wait: float = lead if done.is_empty() else float(done.t) - float(best.t)
	var pos := holder(a, best.t); var by := "you" if mine(pos) or b != null and mine(holder(b, best.t)) or category == "runway" and mine(&"TWR") else "colleague"
	var name_: String = {"runway incursion": "The runway alarm", "conflict": "The conflict warning", "separation loss": "The separation alarm", "wake": "The wake warning", "low altitude": "The low altitude warning", "localizer": "The approach warning"}.get(best.what, "An alarm")
	if lead < 1.5: return
	var text := "%s came %s before%s." % [name_, secs(lead), " the collision" if crash and b != null and category != "wake" else (" the accident" if crash else " they met")]
	var sub := "Nobody answered it." if done.is_empty() else ("%s answered after %s." % [who(done.pos, done.by), secs(wait)] if wait > 2.5 else "%s answered at once." % who(done.pos, done.by))
	var ignored: bool = done.is_empty() and lead > 8.0 or wait > 15.0
	for e in r.about(ids, "phase"): if e.now == P.GO_AROUND and e.why != "" and absf(e.t - best.t) < 6.0 and done.is_empty(): ignored = false; sub = "The crew acted before anybody could speak."
	if done.is_empty() and lead <= 8.0: sub = "There was no time left to act on it."
	step(best.t, "alert", text, sub, best.ids, by if ignored else "")
	if ignored:
		var k := side(by); var weight := clampf(lead / 60.0, 0.12, 0.35 if code != "misheard" else 0.18) if done.is_empty() else 0.12
		give(k, weight)
		if code == "no_clearance": lesson = "The runway alarm sounded %s before. Send the landing around first and ask questions later." % secs(lead)

var alerts: Array = []

## The first instruction to one of them after a warning that could have helped.
func _first_answer(ids: Array, from: float) -> Dictionary:
	var best := {}
	for id in ids:
		var tr := r.track(id)
		if tr == null: continue
		for o in tr.orders:
			if o.t > from + 0.05 and o.t < t and not str(o.cmd.get("t", "")) in ["CONTACT", "LAND", "TAKEOFF", "LUAW", "CROSS", "RADAR_CONTACT", "CLEARANCE", "CONTINUE"] and (best.is_empty() or o.t < best.t): best = o
	return best

var broken: Array = []

func _equipment() -> void:
	broken.clear()
	var want := {"runway": ["asde_twr", "radio_twr", "command_twr", "lights_09R/27L", "lights_09L/27R"], "air": ["radar_app", "radio_app", "command_app"], "wake": ["radar_twr", "radio_twr"], "ground": ["asde_gnd", "radio_gnd"], "single": []}[category] as Array
	for e in r.of("equipment"):
		if e.t > t or e.end < t - 45.0: continue
		if e.id.begins_with("lights_") and category == "runway" and e.id != "lights_" + place: continue
		var matters := want.has(e.id)
		broken.append({"t": e.t, "what": e.what, "text": e.text, "matters": matters})
		if not matters: continue
		step(e.t, "equipment", "%s %s." % [e.what, e.text if e.text.begins_with("had") or e.text.begins_with("were") else "failed: " + e.text.left(1).to_lower() + e.text.substr(1)], "This made the work harder at the time.", [], "equipment")
		var heavy := 0.45 if e.id.begins_with("radio") else 0.2
		for k in ["you", "colleague"]: shares[k] *= 1.0 - heavy * 0.6
		give("equipment", heavy)
	for tr in [a, b]:
		if tr == null: continue
		if str(tr.state(t).get("emergency", "")) == "radio": step(maxf(tr.first_t(), t - 60.0), "equipment", "The radio of %s was dead." % tr.callsign, "It could not hear any instruction.", [tr.id], "equipment"); give("equipment", 0.4)
	for e in r.about([a.id] + ([b.id] if b != null else []), "no_answer"):
		if e.t > t - 90.0 and e.t <= t: step(e.t, "equipment", "%s did not answer." % e.cs, "It was not on this frequency.", e.ids, "")

## What the crews could see out of the window.
func _eyes() -> void:
	var w := r.weather_at(t); if w.is_empty(): return
	var h := hour_at(t); var dark: bool = float(w.get("dark", float(h < 5.8 or h > 20.2))) > 0.5; var see: float = w.vis * 1609.0
	if w.vis >= 9.5: see = 16000.0
	if b == null:
		saw.append({"callsign": a.callsign, "text": "%s, %s." % ["In cloud" if a.alt(t) > w.ceiling and w.cover > 0.5 else ("Dark, but clear" if dark else "Good sight of the ground"), "visibility %s miles" % _num(w.vis)]}); return
	if category == "wake": saw.append({"callsign": a.callsign, "text": "Wake cannot be seen. The crew of %s only felt the roll." % a.callsign}); return
	if category == "runway" or category == "ground":
		var limit := minf(see if w.vis >= 3.0 else minf(see, w.rvr * 0.3048 * 1.1), 1900.0 if dark else 2600.0)
		for pair_ in [[a, b], [b, a]]:
			var x: Record.Track = pair_[0]; var y: Record.Track = pair_[1]
			var u := t
			while u > maxf(r.from, t - 90.0) and x.pos(u).distance_to(y.pos(u)) < limit and (y.on_runway(u) != "" or not y.on_ground(u) or category == "ground"): u -= 0.25
			var had := t - u; var bearing := absf(Units.turn(x.val(t - 2.0, Record.HDG), Units.bearing(x.pos(maxf(u, t - 6.0)), y.pos(maxf(u, t - 6.0)))))
			var v := x.val(maxf(u, t - 20.0), Record.GS)
			if bearing > 100.0: saw.append({"callsign": x.callsign, "text": "%s came from behind. The crew could not see it." % y.callsign})
			elif had < 3.0: saw.append({"callsign": x.callsign, "text": "%s was in front of them only for the last %s." % [y.callsign, secs(had)]})
			elif v > 60.0: saw.append({"callsign": x.callsign, "text": "They could see %s on the runway for %s%s.%s" % [y.callsign, secs(had), " before the collision" if crash else "", _reaction(x, u)]})
			elif bearing > 55.0: saw.append({"callsign": x.callsign, "text": "%s came from the side. They would have had to look for it." % y.callsign})
			else: saw.append({"callsign": x.callsign, "text": "They could see %s for %s." % [y.callsign, secs(had)]})
		if w.vis < 3.0: saw.append({"callsign": "", "text": "Fog or rain: they could see about %s." % miles(limit)})
		elif dark: saw.append({"callsign": "", "text": "It was dark. An aircraft standing on a runway looks like its lights."})
	else:
		var cloud: bool = minf(a.alt(t), b.alt(t)) > w.ceiling and w.cover > 0.5
		if cloud: saw.append({"callsign": "", "text": "Both were in or above cloud. Neither crew could see the other."})
		else:
			var closing := (a.velocity(t - 1.0) - b.velocity(t - 1.0)).length(); var far := minf(see, 5500.0)
			saw.append({"callsign": "", "text": "In clear air they closed at %d knots. A crew sees another aircraft at about %s, %s away." % [roundi(closing / 0.5144), miles(far), secs(far / maxf(closing, 30.0))]})
	for o in a.orders + (b.orders if b != null else []):
		if o.t > t - 120.0 and o.t < t and (str(o.cmd.get("t", "")) == "TRAFFIC" or str(o.cmd.get("traffic", "")) != ""): saw.append({"callsign": o.cs, "text": "The crew had been told about other traffic."}); return
	saw.append({"callsign": "", "text": "Nobody had told the crews about each other."})

func _num(x: float) -> String:
	return str(roundi(x)) if x >= 3.0 else ("%.1f" % x)

func _reaction(x: Record.Track, from: float) -> String:
	for e in r.about([x.id], "phase"): if e.now == P.GO_AROUND and e.t > from and e.t <= t: return " They broke off %s before." % secs(t - e.t)
	if x.on_ground(t - 0.5) and x.val(t - 0.4, Record.GS) < x.val(maxf(from, t - 6.0), Record.GS) - 12.0: return " They braked as hard as they could."
	return " They were too close to stop or turn away." if t - from < 14.0 else ""

# ================================================================== the result
## {code, category, kind "crash"|"near", title, headline, place, t, clock, aircraft [{id, callsign, type, name, wake, role}], chain [{t, clock, kind, text, sub, ids, by, root}],
##  saw [{callsign, text}], prevent [{text, until, clock, before}], alerts [{t, clock, text, level, unanswered, answered}], broken [{what, text, matters}], shares {you, colleague, crew, equipment, chance},
##  fault, yours (bool), verdict, lesson, cost {money, reputation, days, lines}}
func _pack() -> Dictionary:
	var sum := 0.0
	for k in shares: sum += shares[k]
	for k in shares: shares[k] = shares[k] / sum if sum > 0.0 else 0.0
	var top := "chance"
	for k in shares: if shares[k] > shares[top] + 0.001: top = k
	var you: float = shares.you
	var verdict: String
	if you >= 0.6: verdict = "This was the tower's mistake, and it was yours."
	elif you >= 0.3: verdict = "Several things went wrong. Part of it was yours."
	elif you >= 0.1: verdict = "This was mostly not your mistake, but you could have softened it."
	else: verdict = {"colleague": "The mistake was made by a colleague in the tower, not by you.", "crew": "The crew made the mistake, not you.", "equipment": "Failed equipment caused it, not you.", "chance": "Nobody in the tower caused this."}.get(top, "Nobody in the tower caused this.")
	if not crash: verdict = verdict.trim_suffix(".") + ". Nobody was hurt."
	var acs := []
	for x in [a, b]: if x != null: acs.append({"id": x.id, "callsign": x.callsign, "type": x.type, "name": type_name(x), "wake": x.wake, "arrival": x.is_arrival, "role": role(x, t - 0.1, place) if category == "runway" else ""})
	return {"code": code, "category": category, "kind": "crash" if crash else "near", "title": title, "headline": headline, "place": ("runway " + place) if category == "runway" else place, "t": t, "clock": clock(t), "aircraft": acs, "chain": chain, "saw": saw, "prevent": prevent,
		"alerts": alerts, "broken": broken, "shares": shares, "fault": top, "yours": you >= 0.3, "verdict": verdict, "lesson": lesson, "miss": {"d": ev.get("d", 0.0), "h": ev.get("h", 0.0), "v": ev.get("v", 0.0)}, "cost": cost(crash, shares, float(ev.get("scale", 13.0)))}

## What it costs the airport. The same share as career/settle.gd (700 $ at the smallest airport times its scale), less when the tower was not to blame.
static func cost(crash_: bool, sh: Dictionary, scale := 13.0) -> Dictionary:
	var tower: float = sh.get("you", 0.0) + sh.get("colleague", 0.0) + sh.get("equipment", 0.0)
	var k := lerpf(0.35, 1.0, clampf(tower / 0.7, 0.0, 1.0))
	var lines := []
	if crash_:
		lines = [["Damage and claims, your share", roundi(420.0 * scale * k)], ["Runway closed and flights lost", roundi(180.0 * scale)], ["The investigation", roundi(100.0 * scale)]]
	else: lines = [["The investigation", roundi(45.0 * scale)], ["Fine from the safety board", roundi(75.0 * scale * clampf(tower / 0.7, 0.0, 1.0))]]
	lines = lines.filter(func(l): return l[1] > 0)
	var sum := 0
	for l in lines: sum += l[1]
	return {"money": -sum, "reputation": -snappedf((7.0 if crash_ else 1.5) * k, 0.1), "days": (4 if crash_ else 0), "share": k, "lines": lines}
