class_name ScoreKeeper
extends RefCounted
## Points while the shift runs and the report at its end. Only what the positions staffed by the player did (or failed to
## do) counts; the AI's mistakes are listed under "traffic" but never cost the player anything.

const P := Aircraft.Phase
## command type -> position that gives it
const OWNER := {"CLEARANCE": &"DEL", "PUSHBACK": &"GND", "TAXI": &"GND", "TAXI_GATE": &"GND", "GIVE_WAY": &"GND", "CROSS": &"TWR", "LUAW": &"TWR", "TAKEOFF": &"TWR", "CANCEL_TAKEOFF": &"TWR",
	"LAND": &"TWR", "GO_AROUND": &"TWR", "CONTINUE": &"TWR", "EXIT": &"TWR", "HEADING": &"APP", "ALTITUDE": &"APP", "SPEED": &"APP", "DIRECT": &"APP", "APPROACH": &"APP", "CANCEL_APPROACH": &"APP"}
const REQUEST_POS := {&"CLEARANCE": &"DEL", &"PUSH": &"GND", &"TAXI": &"GND", &"TAXI_IN": &"GND", &"TAKEOFF": &"TWR", &"CROSS": &"TWR", &"LANDING": &"TWR", &"CHECKIN": &"APP"}
const REQUEST_NAME := {&"CLEARANCE": "clearance", &"PUSH": "pushback", &"TAXI": "taxi", &"TAXI_IN": "taxi in", &"TAKEOFF": "takeoff", &"CROSS": "crossing", &"LANDING": "landing", &"CHECKIN": "check-in"}
## Waiting this long (s) is nobody's fault.
const FAIR_WAIT := {&"CLEARANCE": 45.0, &"PUSH": 90.0, &"TAXI": 60.0, &"TAXI_IN": 60.0, &"TAKEOFF": 180.0, &"CROSS": 90.0, &"LANDING": 40.0, &"CHECKIN": 30.0}
const GRACE := 50.0              ## s after taking over an aircraft during which its problems are still the previous controller's

var sim
var points := 0
var n := {}                      ## counters for the player's positions
var traffic := {}                ## counters for everybody
var waits := {}                  ## request kind -> [count, total seconds, longest]
var moments: Array = []          ## [{time, text, good}]
var _since := {}                 ## aircraft id -> time the present controller took over
var _prev := {}                  ## aircraft id -> previous controller
var _blamed := {}                ## alert keys already counted
var _nagged := {}                ## aircraft id|request -> repeats already charged
var _gave := {}                  ## aircraft id -> {position: number of commands}
var _streak := 0
var _staffed := {}               ## position -> seconds the player worked it
var _chk := 0.0
var seconds := 0.0              ## how long this visit lasts; more than sim.time after "Continue"
var _done: Array = []           ## the last waits that ended: [when, seconds]

func setup(s) -> void:
	sim = s; points = 0; moments.clear(); waits.clear(); _since.clear(); _prev.clear(); _blamed.clear(); _nagged.clear(); _gave.clear(); _staffed.clear(); _streak = 0; seconds = 0.0; _done.clear()
	n = {"clearances": 0, "wrong_clearances": 0, "strip_errors_caught": 0, "pushes": 0, "taxied": 0, "parked": 0, "takeoffs": 0, "landings": 0, "crossings": 0, "handoffs": 0, "early_handoffs": 0,
		"losses": 0, "wake": 0, "incursions": 0, "go_arounds": 0, "readbacks_missed": 0, "readbacks_caught": 0, "unanswered": 0, "low_altitude": 0, "emergencies": 0, "emergencies_ok": 0, "crashes": 0}
	traffic = {"departed": 0, "landed": 0, "losses": 0, "wake": 0, "incursions": 0, "go_arounds": 0}
	_publish()
	for c in _links():
		if not c[0].is_connected(c[1]): c[0].connect(c[1])

func detach() -> void:
	for c in _links():
		if c[0].is_connected(c[1]): c[0].disconnect(c[1])

func _links() -> Array:
	var l := [[Bus.command_executed, _on_command], [Bus.alert_raised, _on_alert], [Bus.phase_changed, _on_phase], [Bus.controller_changed, _on_controller],
		[Bus.request_cleared, _on_request_cleared], [Bus.radio_message, _on_radio], [Bus.crash, _on_crash], [Bus.aircraft_removed, _on_removed]]
	if Radio.has_signal("readback_missed"): l.append([Radio.readback_missed, _on_missed]); l.append([Radio.readback_corrected, _on_caught])
	return l

func _mine(pos: StringName) -> bool:
	return Game.staffing.get(pos, "AI") == "PLAYER"

func _publish() -> void:
	sim.score.points = points
	for k in n: sim.score[k] = n[k]
	sim.score.streak = _streak

## Clean calls in a row are counted where the calls are built (ui/composer.gd). Without it, everything that earns points counts.
func _count_streak(pts: int) -> void:
	var desk = UiKit.composer_node
	if desk != null and is_instance_valid(desk) and "streak" in desk: _streak = desk.streak
	else: _streak = _streak + 1 if pts > 0 else (0 if pts < 0 else _streak)

## Books points for the player. Other modules (events) use it too.
func add(pts: int, text: String, kind := "info", ac: Aircraft = null, notable := false) -> void:
	points += pts; _count_streak(pts); _publish()
	if notable or pts <= -40: moments.append({"time": sim.time, "clock": UiKit.clock(sim.hour), "text": text, "good": pts >= 0, "points": pts}); _least_out()
	Bus.score_event.emit({"points": pts, "text": text, "kind": kind, "ac": ac, "time": sim.time})

## An emergency: it counts in the report, nothing pops up while or after people were in danger.
func quietly(pts: int, text: String, good: bool) -> void:
	points += pts; _publish(); moments.append({"time": sim.time, "clock": UiKit.clock(sim.hour), "text": text, "good": good, "points": pts}); _least_out()

## Endless play makes endless moments: the smallest ones go.
func _least_out() -> void:
	if moments.size() <= 80: return
	moments.sort_custom(func(a, b): return absi(a.points) > absi(b.points)); moments.resize(50); moments.sort_custom(func(a, b): return a.time < b.time)

# ------------------------------------------------------------------ commands
func _on_command(ac: Aircraft, cmd: Dictionary) -> void:
	var pos: StringName = OWNER.get(cmd.get("t", ""), &"")
	if pos == &"" : return
	var g: Dictionary = _gave.get_or_add(ac.id, {}); g[pos] = g.get(pos, 0) + 1
	if not _mine(pos): return
	match cmd.t:
		"CLEARANCE":
			var was := str(ac.tags.get("clearance_said", "")); var wrong := FlightPlans.clearance_errors(ac, cmd)      # said again to put it right: one clearance, and a right one is paid once
			ac.tags.clearance_said = "ok" if wrong.is_empty() else "bad"
			if was == "": n.clearances += 1
			if wrong.is_empty():
				if was == "ok": pass
				elif ac.tags.get("strip_error", "") != "" or not ac.plan_errors.is_empty(): n.strip_errors_caught += 1; add(25, "%s: strip error caught" % ac.callsign, "clearance", ac, true)
				else: add(10, "%s cleared to %s" % [ac.callsign, ac.dest_name if ac.dest_name != "" else ac.destination], "clearance", ac)
			else:
				n.wrong_clearances += 1
				add(-30, "%s: wrong %s in the clearance" % [ac.callsign, {"sid": "departure", "alt": "initial altitude", "cruise": "cruise level", "squawk": "squawk"}.get(wrong[0], wrong[0])], "clearance", ac, true)
		"PUSHBACK": n.pushes += 1; add(5, "%s pushing back" % ac.callsign, "push", ac)
		"CROSS": n.crossings += 1; add(5, "%s crossing %s" % [ac.callsign, cmd.get("runway", "")], "cross", ac)

func _on_controller(ac: Aircraft, old: StringName, now: StringName) -> void:
	_since[ac.id] = sim.time; _prev[ac.id] = old
	if not _mine(old) or ac.phase in [P.GO_AROUND, P.CRASHED] or ac.emergency == "radio": return   # those change frequency by themselves
	n.handoffs += 1
	match old:
		&"GND":
			if now == &"TWR": n.taxied += 1; add(10, "%s taxied to the runway" % ac.callsign, "handoff", ac)
		&"APP":
			if now == &"TWR":
				if ac.established:
					var sp := _spacing(ac)
					if sp > 0.0 and sp >= 3.4 and sp <= 6.0: add(35, "%s on final, %.1f miles in trail" % [ac.callsign, sp], "handoff", ac)
					else: add(25, "%s delivered to the localizer" % ac.callsign, "handoff", ac)
				else: n.early_handoffs += 1; add(-5, "%s handed to Tower before it was established" % ac.callsign, "handoff", ac)
			elif now == &"CTR": add(15, "%s on its way" % ac.callsign, "handoff", ac)
		_: add(3, "%s handed over" % ac.callsign, "handoff", ac)

func _spacing(ac: Aircraft) -> float:
	var best := -1.0; var me: float = -Airport.rwy_local(ac.approach_runway, ac.pos).x if ac.approach_runway != "" else 0.0
	for o in sim.aircraft:
		if o == ac or o.phase != P.FINAL or o.approach_runway != ac.approach_runway: continue
		var g: float = (me + Airport.rwy_local(o.approach_runway, o.pos).x) / Units.M_PER_NM
		if g > 0.0 and (best < 0.0 or g < best): best = g
	return best

func _on_phase(ac: Aircraft, old, now) -> void:
	match now:
		P.CLIMB:
			if old != P.TAKEOFF_ROLL: return
			traffic.departed += 1
			if _mine(&"TWR"): n.takeoffs += 1; add(25, "%s airborne" % ac.callsign, "takeoff", ac)
		P.LANDING_ROLL:
			traffic.landed += 1
			if _mine(&"TWR"): n.landings += 1; add(25, "%s down on %s" % [ac.callsign, ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway], "landing", ac)
			elif _mine(&"APP") and _gave.get(ac.id, {}).get(&"APP", 0) > 0: n.landings += 1; add(10, "%s landed" % ac.callsign, "landing", ac)
		P.ARRIVED:
			if _mine(&"GND"): n.parked += 1; add(15, "%s on stand %s" % [ac.callsign, ac.stand], "parked", ac)
		P.GO_AROUND:
			traffic.go_arounds += 1
			_go_around(ac)

func _go_around(ac: Aircraft) -> void:
	var st = sim.state_of(ac) if sim.has_method("state_of") else null
	var why: String = st.ga_reason if st != null else ""
	if ac.emergency != "" or ac.tags.has("event_go_around"): return
	if "wind" in why: return
	if st != null and Airport.RWY.has(st.dep_rwy) and sim.closed_runways.has(Airport.RWY[st.dep_rwy].pair): return     # nobody could have landed there
	var pos := &"TWR"
	if "stable" in why or "high" in why: pos = &"APP"
	elif _fresh(ac, 25.0): pos = _prev.get(ac.id, &"TWR")
	if not _mine(pos): return
	if why == "" and _mine(&"TWR"): # the player ordered it: right when the runway is blocked
		n.go_arounds += 1; add(-10, "%s sent around" % ac.callsign, "go_around", ac, true); return
	n.go_arounds += 1
	add(-40, "%s went around%s" % [ac.callsign, ": " + why if why != "" else ""], "go_around", ac, true)

# ------------------------------------------------------------------ safety
func _fresh(ac: Aircraft, limit := GRACE) -> bool:
	return sim.time - _since.get(ac.id, -1e9) < limit

## Was a position of the player's responsible for these aircraft?
func responsible(list: Array) -> bool:
	for a in list:
		if not a is Aircraft: continue
		var pos: StringName = a.controller
		if _fresh(a) and _prev.has(a.id): pos = _prev[a.id]
		if pos == &"CTR": pos = &"APP"
		if _mine(pos): return true
	return false

func _on_alert(al: Dictionary) -> void:
	var kind := String(al.get("kind", "")).to_lower(); var level := str(al.get("level", ""))
	var ids: Array = al.get("ac", [])
	var acs := ids.map(func(i): return i if i is Aircraft else _by_id(i)).filter(func(a): return a != null)
	var cat := ""
	if "wake" in kind: cat = "wake"
	elif "incursion" in kind or "occupied" in kind or "runway" in kind and "closed" not in kind: cat = "incursions"
	elif "loss" in kind or "separation" in kind or kind in ["conflict", "los"]: cat = "losses"
	elif "terrain" in kind or "msaw" in kind or "altitude" in kind: cat = "low_altitude"
	if cat == "" or level in ["info", "warn", "warning", "caution", "predicted"] and cat != "low_altitude" or al.get("predicted", false): return
	var key := cat + ",".join(acs.map(func(a): return str(a.id)))
	if sim.time - _blamed.get(key, -1e9) < 180.0: return
	_blamed[key] = sim.time
	if traffic.has(cat): traffic[cat] += 1
	if not responsible(acs): return
	n[cat] += 1
	var names := " and ".join(acs.map(func(a): return a.callsign))
	match cat:
		"wake": add(-50, "Wake spacing lost: %s" % names, "wake", acs[0] if acs else null, true)
		"incursions": add(-150, "Runway incursion: %s" % names, "incursion", acs[0] if acs else null, true)
		"losses": add(-100, "Separation lost: %s" % names, "separation", acs[0] if acs else null, true)
		"low_altitude": add(-40, "%s below the minimum safe altitude" % names, "altitude", acs[0] if acs else null, true)

func _by_id(i) -> Aircraft:
	for a in sim.aircraft:
		if a.id == i or a.callsign == str(i): return a
	return null

func _on_crash(a, b, _pos) -> void:
	n.crashes += 1
	var names: String = (a.callsign if a else "An aircraft") + (" and " + b.callsign + " collided" if b else " crashed")
	if responsible([a, b]) or _mine(&"TWR"): add(-1000, names, "crash", a, true)
	else: moments.append({"time": sim.time, "clock": UiKit.clock(sim.hour), "text": names, "good": false, "points": 0})

# ------------------------------------------------------------------ radio work
func _on_request_cleared(ac: Aircraft) -> void:
	pass # the waiting time is read in step(), where the kind of request is still known

func _on_radio(m: Dictionary) -> void:
	if m.get("from", "") != "PILOT" or int(m.get("repeat", 0)) <= 0: return
	var pos: StringName = m.get("pos", &"")
	if not _mine(pos): return
	n.unanswered += 1
	add(-5 if int(m.repeat) == 1 else -10, "%s had to call again" % m.get("callsign", ""), "unanswered", _by_id(m.get("ac_id", -1)))

func _on_missed(ac: Aircraft, _info: Dictionary) -> void:
	n.readbacks_missed += 1; add(-25, "%s read back the wrong %s and nobody noticed" % [ac.callsign, _word(_info)], "readback", ac, true)

func _on_caught(ac: Aircraft, _info: Dictionary) -> void:
	n.readbacks_caught += 1; add(15, "Wrong readback from %s corrected" % ac.callsign, "readback", ac, true)

func _word(i: Dictionary) -> String:
	return {"hdg": "heading", "ft": "altitude", "kt": "speed", "runway": "runway", "heading": "heading", "squawk": "squawk", "alt": "altitude"}.get(i.get("key", ""), "instruction")

func _on_removed(ac: Aircraft) -> void:
	for d in [_since, _prev, _gave, _nagged, _pending]: d.erase(ac.id)

var _pending := {}               ## aircraft id -> {kind, t0, charged}

func step(dt: float) -> void:
	_chk += dt
	if _chk < 1.0: return
	for p in Airport.POSITIONS:
		if _mine(p): _staffed[p] = _staffed.get(p, 0.0) + _chk
	seconds += _chk; _chk = 0.0
	if Game.free != null: Game.free.second()
	for a in sim.aircraft:
		var w: Dictionary = _pending.get(a.id, {})
		if not w.is_empty() and (a.request != w.kind or w.mine != _mine(a.controller)): _close_wait(a, w); w = {}     # a desk that changes hands starts a new count
		if a.request == &"" or not REQUEST_POS.has(a.request): continue
		if w.is_empty(): w = {"kind": a.request, "t0": sim.time, "charged": 0, "mine": _mine(a.controller)}; _pending[a.id] = w
		var over: float = sim.time - w.t0 - FAIR_WAIT.get(a.request, 60.0)
		if _mine(a.controller) and over > 60.0 * (w.charged + 1):
			w.charged += 1
			add(-5, "%s is still waiting for %s" % [a.callsign, REQUEST_NAME.get(a.request, "an answer")], "delay", a)

func _close_wait(a: Aircraft, w: Dictionary) -> void:
	_pending.erase(a.id)
	if not w.mine: return
	var t: float = sim.time - w.t0; var k: StringName = w.kind
	var r: Array = waits.get_or_add(k, [0, 0.0, 0.0])
	r[0] += 1; r[1] += t; r[2] = maxf(r[2], t); _done.append([sim.time, t]); if _done.size() > 300: _done = _done.slice(-200)

## Pilots who are still waiting for the player at this moment: [[kind, seconds]]
func open_waits() -> Array:
	return _pending.values().filter(func(w): return w.mine).map(func(w): return [w.kind, sim.time - w.t0])

## The longest anybody had to wait, answered or not; with `since` only what ended after that moment.
func longest_wait(since := -INF) -> float:
	var x := 0.0
	if since == -INF: for k in waits: x = maxf(x, waits[k][2])
	else: for w in _done: if w[0] >= since: x = maxf(x, w[1])
	for w in open_waits(): x = maxf(x, w[1])
	return x

# ------------------------------------------------------------------ the end
func grade_of(pct: float) -> String:
	for g in [[97.0, "A+"], [92.0, "A"], [87.0, "A-"], [82.0, "B+"], [76.0, "B"], [70.0, "C+"], [62.0, "C"], [50.0, "D"]]:
		if pct >= g[0]: return g[1]
	return "F"

func report() -> Dictionary:
	var time := maxf(sim.time, seconds); var hours := maxf(time / 3600.0, 0.05); var k_ := 1.0 / maxf(hours, 1.0) if DayCurve.on_sim(sim) else 1.0       # whoever works for six hours may make six times the mistakes of one
	var work: int = n.clearances + n.pushes + n.taxied + n.parked + n.takeoffs + n.landings + n.crossings + n.handoffs
	var safety := clampf(100.0 - (n.losses * 16.0 + n.wake * 9.0 + n.incursions * 28.0 + n.low_altitude * 6.0) * k_ - n.crashes * 100.0, 0.0, 100.0)
	var late := 0.0; var cnt := 0; var delays := {}
	var all := waits.duplicate(true)
	for w in open_waits(): # nobody answered them; those who have only just called are left out
		if w[1] > FAIR_WAIT[w[0]]: var r: Array = all.get_or_add(w[0], [0, 0.0, 0.0]); r[0] += 1; r[1] += w[1]; r[2] = maxf(r[2], w[1])
	for k in all:
		var r: Array = all[k]
		delays[REQUEST_NAME[k]] = {"count": r[0], "average": r[1] / maxi(r[0], 1), "longest": r[2]}
		late += maxf(0.0, r[1] / maxi(r[0], 1) - FAIR_WAIT[k] * 0.6) * r[0]; cnt += r[0]
	var avg_late := late / maxi(cnt, 1)
	var service := clampf(100.0 - avg_late * 0.55 - float(n.unanswered) / maxf(work, 6.0) * 110.0 - n.go_arounds * 7.0 * k_, 0.0, 100.0)
	var accuracy := clampf(100.0 - float(n.wrong_clearances) / maxi(n.clearances, 1) * 120.0 - (n.readbacks_missed * 9.0 + n.early_handoffs * 4.0) * k_, 0.0, 100.0)
	var pct := safety * 0.5 + service * 0.3 + accuracy * 0.2
	if n.crashes > 0: pct = 0.0
	elif work < 3: pct = minf(pct, 75.0)
	var top := moments.duplicate(); top.sort_custom(func(a, b): return absi(a.points) > absi(b.points)); top = top.slice(0, 10)
	top.sort_custom(func(a, b): return a.time < b.time)
	var tot := [0, 0.0]
	for k in all: tot[0] += all[k][0]; tot[1] += all[k][1]
	return {"grade": grade_of(pct), "percent": snappedf(pct, 0.1), "points": points, "minutes": time / 60.0, "safety": safety, "service": service, "accuracy": accuracy,
		"movements": traffic.departed + traffic.landed, "departed": traffic.departed, "landed": traffic.landed, "movements_per_hour": (traffic.departed + traffic.landed) / hours,
		"counts": n.duplicate(), "traffic": traffic.duplicate(), "delays": delays, "average_wait": tot[1] / maxi(tot[0], 1), "handled": work,
		"moments": top, "staffed": _staffed.duplicate(), "summary": _summary(pct, work)}

func _summary(pct: float, work: int) -> String:
	if n.crashes > 0: return "The shift ended in an accident."
	if work < 3: return "A short stint: not much passed through your hands."
	if n.incursions > 0: return "Traffic moved, but a runway was not protected. That comes before everything else."
	if n.losses > 0: return "%s of separation. Keep an eye on the pairs that converge." % ("One loss" if n.losses == 1 else "%d losses" % n.losses)
	if n.unanswered > work * 0.25: return "Safe, but the pilots had to ask twice too often."
	if pct >= 92.0: return "A clean, brisk shift. The next controller finds a tidy board."
	if pct >= 76.0: return "Solid work with a few loose ends."
	return "You got through it. There is time to win back on the ground and on the radio."

# ------------------------------------------------------------------ the endless airport remembers (core/freeplay.gd): one visit goes on after "Continue"
const FORGET := ["sim"]
func save() -> Dictionary:
	var d := Keep.of(self, FORGET); d.staffed = _staffed.duplicate(); d.time = sim.time; return d
func load(d: Dictionary) -> void:
	Keep.into(self, d, FORGET); for p in Airport.POSITIONS: if d.get("staffed") is Dictionary and d.staffed.has(p): _staffed[p] = Keep.fit(0.0, d.staffed[p])
	var t: float = Keep.fit(0.0, d.get("time")); moments = moments.filter(func(m): return m is Dictionary and m.has("text") and m.has("points")); for m in moments: m.time = float(m.get("time", 0.0)) - t
	for k in waits.keys(): if not REQUEST_NAME.has(k) or not waits[k] is Array or waits[k].size() != 3: waits.erase(k)
	_publish()
