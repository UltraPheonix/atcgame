class_name Others
extends RefCounted
## Everybody who is not an airliner on a schedule: the rescue helicopter, the coastguard, a student flying circuits, the aircraft that checks the landing beams.
## Student and checker are ordinary aircraft in Sim.aircraft with a few extra steps of their own. Helicopters live here: they use no runway,
## only cross them, so what counts is the moment the tower lets them go.

const P := Aircraft.Phase
const NM := 1852.0
const CLOSE_M := 750.0                   ## nearer than this to something fast, at much the same height, is a close call
const HELIS := {
	"rescue": {"cs": "Rescue 2", "say": "Rescue two", "word": "Rescue", "no": "2", "voice": 6, "color": Color(0.93, 0.93, 0.9), "stripe": Color(0.78, 0.05, 0.04)},
	"coast": {"cs": "Coastguard 7", "say": "Coastguard seven", "word": "Coastguard", "no": "7", "voice": 2, "color": Color(0.95, 0.42, 0.06), "stripe": Color(0.96, 0.96, 0.95)}}

var life: Life
var rng := RandomNumberGenerator.new()
var heli := {}                           ## the one in the air: {who, ac, path, i, pos, hdg, v, state, q, t, asked, why, urgent, leg}
var student: Aircraft = null
var checker: Aircraft = null
var laps := 0
var _pupil := false                      ## a student may come today, although it is not the day of the flying school
var flown := {"heli": 0, "laps": 0, "passes": 0}
var close_calls := 0
var _circ := {}                          ## the student: {leg, t, left, full}
var _check := {}                         ## the checker: {left, bad}
var _last := {}
var view: HeliView = null
var _pad: Node3D = null

func _init(l: Life) -> void: life = l; rng.seed = hash("others") + int(l.cfg.get("seed", 1)); _pupil = rng.randf() < 0.3; l.act.connect(_on_act)
func close() -> void:
	if life.act.is_connected(_on_act): life.act.disconnect(_on_act)
	for n in [view, _pad, _parked]: if is_instance_valid(n): n.queue_free()
	heli = {}

func _on_act(what: String, value: Variant) -> void:
	if what != "guest": return
	match str(value):
		"student": start_student()
		"checker": start_checker()
		"rescue", "coast": start_heli(str(value))

## The director looks for something for this desk.
func offer(pos: StringName) -> bool:
	if pos != &"TWR": return false
	var l := ["rescue", "coast"]; if life.sim.time - float(_last.get("rescue", -9999.0)) < life.sim.time - float(_last.get("coast", -9999.0)): l.reverse()
	if life.sim.time > 240.0 and life.sim.time - float(_last.get(l[0], -9999.0)) > 900.0 and start_heli(l[0]): return true
	if _pupil and life.sim.time > 300.0 and (life.endless() or life.length() - life.passed() > 1100.0) and start_student(): _pupil = false; return true
	return false

# ================================================================== helicopters
## Rescue: from the pad to a patient north of the field and back with him, both ways across the two runways.
## Coastguard: along the shore, across the final where the arrivals come down.
func start_heli(who: String) -> bool:
	if not heli.is_empty() or not life.mine(&"TWR") or life.field() == null or life.sim.wx.vis_sm < 1.5 or life.sim.wx.wind_kt > 38.0: return false
	_last[who] = life.sim.time; var w: Dictionary = HELIS[who]; var a := Aircraft.new(); a.id = -201 if who == "rescue" else -202; a.callsign = w.cs; a.spoken_callsign = w.say; a.airline = w.word; a.flight_no = w.no; a.voice = w.voice; a.type = "C172"
	a.controller = &"TWR"; a.phase = P.TAXI_OUT; a.checked_in = true
	heli = {"who": who, "ac": a, "state": "wait", "q": 0, "t": life.sim.time, "asked": 0, "v": 0.0, "hdg": 0.0, "leg": 0, "near": false, "held": 0.0}
	if who == "rescue":
		heli.pos = HeliView.PAD; heli["way"] = [HeliView.PAD + Vector3(0, 45, -40), Vector3(-880, 105, -400), Vector3(-840, 120, -800), Vector3(-600, 160, -2200), Vector3(300, 180, -5200)]; heli.urgent = true
	else:
		var e := _final_side(); heli.pos = Vector3(e * 5200.0, 150, 2600); heli.hdg = 0.0; heli.v = 30.0; heli["way"] = [Vector3(e * 5400.0, 150, 700), Vector3(e * 5400.0, 150, -400), Vector3(e * 5300.0, 150, -800), Vector3(e * 5000.0, 150, -2600), Vector3(e * 3800.0, 170, -6200)]; heli.urgent = false
	flown.heli += 1; _show_heli(); _ask_heli(); return true

func _final_side() -> float: return 1.0 if life.sim.rwy_config.flow == "WEST" else -1.0

func _show_heli() -> void:
	if Game.main == null or not Game.main.is_inside_tree() or DisplayServer.get_name() == "headless": return
	_base()
	if heli.who == "rescue": view = _parked
	else: view = HeliView.make(HELIS[heli.who].color, HELIS[heli.who].stripe); Game.main.add_child(view)
	_place()

## The pad and the rescue helicopter on it are there all day, with the rotor standing still.
func _base() -> void:
	if is_instance_valid(_pad) or Game.main == null or not Game.main.is_inside_tree() or DisplayServer.get_name() == "headless": return
	_pad = HeliView.pad(); Game.main.add_child(_pad)
	_parked = HeliView.make(HELIS.rescue.color, HELIS.rescue.stripe); _parked.speed = 0.0; Game.main.add_child(_parked); _parked.position = HeliView.PAD
var _parked: HeliView = null

func _place() -> void:
	if not is_instance_valid(view): return
	view.move_to(heli.pos, Vector3(-clampf(heli.v * 0.0035, 0.0, 0.2), -deg_to_rad(heli.hdg), 0)); view.speed = 1.0 if heli.state != "done" else 0.2; view.visible = heli.state != "away"      # out of sight until it comes back

func _says(text: String) -> void: Radio.pilot_call(heli.ac, &"VEHICLE", {"text": text, "pos": &"TWR"})
func _tower(text: String) -> void:
	var a: Aircraft = heli.ac; var line := Phraseology.render("{cs}, " + Phraseology.tokenize(text), a); line.kind = "VEHICLE"; line.cmds = []
	Radio._sync(); Radio._enqueue(Radio.channels[&"TWR"], {"type": "ATC", "ac": a, "cmds": [], "line": line, "player": true, "prio": 1, "wait": 0.1, "fixed": {"vehicle": true}})

const WORDS := {"rescue0": ["at the pad with a doctor, request to cross both runways to the north", "has a doctor on board and wants to cross both runways to the north"],
	"rescue1": ["four miles north with a patient, request straight in across both runways", "brings a patient and wants to fly straight in across both runways"],
	"coast0": ["at the shore looking for a boat, request to cross the final three miles out, five hundred feet", "wants to cross the final three miles out at 500 ft"]}

func _ask_heli() -> void:
	var w: Array = WORDS[heli.who + str(heli.leg)]; heli.asked += 1; heli.t = life.sim.time; heli.state = "wait"; _says(w[0] if heli.asked == 1 else "still waiting, " + w[0].get_slice(", request", 0) if heli.asked == 2 else "we cannot wait much longer")
	heli.q = life.field().ask("%s %s" % [heli.ac.callsign, w[1]], look(), "Cross now", "Wait there", _answer_heli, heli.urgent)

## What stands in the way during the next minute, in words: the player still has to judge it.
func look() -> String:
	var l := []; var s := life.field()
	if heli.who == "rescue":
		for p in AirportField.PAIRS:
			var n: Array = s.next_landing(p); if n[0] < 75.0: l.append("%s lands in %d s" % [n[1].callsign if n[1] != null else "Somebody", int(n[0])])
		for a in life.sim.aircraft: if a.phase in [P.TAKEOFF_ROLL, P.LANDING_ROLL]: l.append("%s is on the runway" % a.callsign)
		return (". ".join(PackedStringArray(l)) + ". The crossing takes 40 seconds.") if not l.is_empty() else "Both runways are quiet for the next minute."
	for a in life.sim.aircraft:
		if a.phase != P.FINAL: continue
		var d := AirportSystems.final_nm(a); if d > 1.8 and d < 7.5: l.append("%s is %.0f miles out" % [a.callsign, d])
	return (", ".join(PackedStringArray(l)) + ". It crosses at three miles.") if not l.is_empty() else "Nobody is near the three mile point."

func _answer_heli(yes: bool) -> void:
	heli.q = 0; life.director.decided()
	if yes: heli.state = "go"; heli["i"] = 0; _tower("cross as requested, no delay" if heli.who == "rescue" else "cross the final as requested"); _says_later("crossing now")
	else: heli.state = "held"; heli.t = life.sim.time; _tower("hold your position, expect one minute")
var _later := {}
func _says_later(text: String) -> void: _later = {"t": life.sim.time + 7.0, "text": text}

func _step_heli() -> void:
	if not _later.is_empty() and life.sim.time > _later.t: _says(_later.text); _later = {}
	if heli.state in ["wait", "held"] and not life.mine(&"TWR"):      # the player has given the desk away: the colleague waits for a gap and lets them cross
		if heli.q != 0: life.field().withdraw(heli.q); heli.q = 0
		heli.asked = 0; heli.t = life.sim.time; var l := look()
		if l.begins_with("Both") or l.begins_with("Nobody"): heli.state = "go"; heli["i"] = 0
		return
	match heli.state:
		"wait":
			heli.held += 1.0
			if life.sim.time - heli.t > 45.0: _ignored()
			elif heli.q != 0: for q in life.field().questions: if q.id == heli.q: q.note = look()
		"held":
			heli.held += 1.0; if life.sim.time - heli.t > 40.0: _ask_heli()
		"go": _fly(1.0)
		"away": if life.sim.time > heli.t: _back()
		"done": if life.sim.time > heli.t: _end()

func _ignored() -> void:
	if heli.q != 0: life.field().withdraw(heli.q); heli.q = 0
	if heli.asked < 3: _ask_heli(); return
	_points(-25 if heli.urgent else -10, "%s got no answer and flew all the way round" % HELIS[heli.who].say); _says("we go round the field, that takes ten minutes more")
	var s := -_final_side() * 6500.0      # round the end where nobody comes in, low
	if heli.who == "coast": heli["way"] = [Vector3(-s * 1.25, 150, 2600), Vector3(-s * 1.25, 150, -6200)]
	elif heli.leg == 0: heli["way"] = [HeliView.PAD + Vector3(0, 45, 40), Vector3(s, 150, 900), Vector3(s, 150, -3000), Vector3(300, 180, -5200)]
	else: heli["way"] = [Vector3(s, 150, -3000), Vector3(s, 150, 900), HeliView.PAD + Vector3(0, 30, 70), HeliView.PAD]
	heli["i"] = 0; heli["round"] = true; heli.state = "go"

func _fly(dt: float) -> void:
	var to: Vector3 = heli["way"][heli.i]; var d: Vector3 = to - heli.pos; var top: float = 62.0 if heli.who == "rescue" else 55.0; var last: bool = heli.i == heli["way"].size() - 1
	if last and heli.leg == 1: top = clampf(d.length() * 0.18, 5.0, top)                # comes to the pad slowly
	heli.v = move_toward(heli.v, top, 4.0 * dt); heli.hdg = fposmod(heli.hdg + clampf(Units.turn(heli.hdg, Units.bearing(heli.pos, to)), -28.0 * dt, 28.0 * dt), 360.0) if Vector2(d.x, d.z).length() > 25.0 else heli.hdg
	heli.pos += d.normalized() * minf(heli.v * dt, d.length()); _near()
	if heli.pos.distance_to(to) > 6.0: return
	heli.i += 1; if heli.i < heli["way"].size(): return
	if heli.leg == 1:
		heli.pos = HeliView.PAD; heli.v = 0.0; heli.state = "done"; heli.t = life.sim.time + 90.0; _says("on the pad, thank you")
		if not heli.get("round", false): _heli_points(20 if heli.held < 60.0 else 8, "Rescue two brought its patient in %s" % ("without waiting" if heli.held < 60.0 else "after a wait"))
	elif heli.who == "rescue": _says("north of the field, see you soon" if heli.get("round", false) else "clear of the runways to the north, see you soon"); heli.state = "away"; heli.t = life.sim.time + rng.randf_range(200.0, 330.0)
	else:
		if not heli.get("round", false): _says("across, thank you for your help"); _heli_points(8, "Coastguard seven could go on with its search")
		heli.state = "done"; heli.t = life.sim.time + 5.0

func _back() -> void:
	heli.leg = 1; heli.asked = 0; heli["round"] = false; heli.held = 0.0; heli.near = false; heli.v = 20.0; heli.hdg = 180.0; heli.pos = Vector3(200, 180, -5600); heli["way"] = [Vector3(-600, 160, -2200), Vector3(-840, 120, -800), Vector3(-880, 105, -400), HeliView.PAD + Vector3(0, 30, -70), HeliView.PAD]; _ask_heli()

func _near() -> void:
	if heli.near: return
	for a: Aircraft in life.sim.aircraft:
		if a.gs < 60.0 or absf(a.pos.y - heli.pos.y) > 130.0 or Units.dist_h(a.pos, heli.pos) > CLOSE_M: continue
		heli.near = true; close_calls += 1; _heli_points(-40, "%s flew close to %s" % [HELIS[heli.who].say, a.callsign], a); _says("that was close, traffic right in front of us")
		if a.phase == P.FINAL and a.pos.y > 60.0: a.tags.event_go_around = true; life.sim.flight.go_around(a, life.sim.state_of(a), "A helicopter in front")
		return

func _end() -> void:
	if is_instance_valid(view):
		if view == _parked: view.speed = 0.0; view.visible = true
		else: view.queue_free()
	view = null; heli = {}

# ================================================================== a student in the circuit
func start_student() -> bool:
	if student != null or life.field() == null or not life.mine(&"TWR") or not life.sim.wx.is_vmc() or _shut(_circuit_runway()): return false
	var hour := float(life.sim.hour); if hour < Almanac.sunrise(life.sim.day_no) + 0.5 or hour > Almanac.sunset(life.sim.day_no) - maxf(0.5, 0.3 * life.sim.day_speed): return false      # three circuits take 18 minutes: down before it is dark
	var tr: TrafficManager = life.mod("traffic"); var a: Aircraft = tr.plans.make_arrival({"type": "C172", "ga": true}); var st := tr.pick_stand("C172"); if st == "": tr.plans.release(a); return false
	var rw := _circuit_runway(); a.stand = st; a.type = "C172"; a.vfr = true; a.pax = 1; a.assigned_runway = rw; a.phase = P.ARRIVAL; a.on_ground = false; a.engines_on = true; a.controller = &"TWR"; a.checked_in = true
	a.pos = Vector3(-_side(rw) * 2500.0, Units.y_from_alt(1500.0), -8200.0); a.heading = 180.0; a.track = 180.0; a.ias = 95.0; a.gs = 95.0; a.asg_heading = 180.0; a.asg_alt = 1500.0; a.asg_speed = 95.0
	a.lights = {"nav": true, "beacon": true, "strobe": true, "landing": true, "taxi": false}; a.tags.no_regular = true; a.tags.circuit = true; a.tags.no_turn = true
	tr._add_aircraft(a); student = a; _circ = {"leg": "join", "t": life.sim.time, "left": (3 if life.endless() else clampi(int((life.length() - life.passed()) / 420.0), 2, 5)), "q": 0, "wait": 0.0}; _quiet_ai(a)
	Radio.pilot_call(a, &"POSITION", {"text": "student pilot with a teacher, four miles north, we would like to fly %d circuits on runway %s" % [_circ.left, rw]}); life.note("A student pilot joins the circuit"); return true

func _shut(rw: String) -> bool: return life.sim.closed_runways.has(Airport.RWY[rw].pair)
func _circuit_runway() -> String: return "27R" if life.sim.rwy_config.flow == "WEST" else "09L"
func _side(rw: String) -> float: return 1.0 if rw == "27R" else -1.0                       ## +1: the start of the runway is in the east
func _quiet_ai(a: Aircraft) -> void: var ai: Variant = life.mod("ai_controllers"); if ai is AIControllers: ai._busy[a.id] = INF       ## nobody else gives him orders; the last landing gives him back

func _order(a: Aircraft, cmds: Array) -> void: for c in cmds: life.sim.commands.execute(a, c)

func _step_student() -> void:
	var a := student; if not life.sim.aircraft.has(a) or a.phase == P.CRASHED: student = null; return
	if life.extra_until < life.sim.time + 5.0: life.extra_nm = 2.0 + 1.5 * mini(int(_circ.get("turns", 0)), 2); life.extra_until = life.sim.time + 30.0            # Approach leaves him room, and more for the rest of his visit once he had to turn in circles
	var rw := a.assigned_runway; var l := Airport.rwy_local(rw, a.pos); var out := l.x / NM; var side := absf(l.y) / NM; var h := Airport.RWY[rw].hdg as float; var away := 0.0; var t: float = life.sim.time
	match str(_circ.leg):
		"join":
			_order(a, [{"t": "HEADING", "hdg": 180.0, "turn": ""}, {"t": "ALTITUDE", "ft": 1000.0}]); _circ.leg = "joining"
		"joining": if side < 2.1: _downwind(a, h)
		"climb":
			if a.alt() > 420.0 and a.phase == P.CLIMB: _order(a, [{"t": "HEADING", "hdg": h, "turn": ""}, {"t": "ALTITUDE", "ft": 1000.0}]); _circ.leg = "up"
		"up":
			if a.alt() > 650.0 and out > 1.7: a.is_arrival = true; a.approach_runway = ""; life.sim.set_phase(a, P.ARRIVAL); _order(a, [{"t": "HEADING", "hdg": 360.0, "turn": ""}]); _circ.leg = "cross"
		"cross": if side > 0.85: _downwind(a, h)
		"downwind":
			_keep_abreast(a, h, side); if out < 0.3: _circ.leg = "abeam"; _abeam(a, rw)
		"abeam":
			_keep_abreast(a, h, side)
			_look_for_gap(a, rw, out, h)
		"orbit":
			if _circ.t > 0.0 and t - _circ.t > 50.0: _circ.t = -t; _order(a, [{"t": "HEADING", "hdg": fposmod(h + 180.0, 360.0), "turn": _away(rw)}])
			elif _circ.t < 0.0 and t + _circ.t > 50.0: _circ.leg = "abeam"
		"final":
			_jet_behind(a, rw)
			if a.phase == P.GO_AROUND: a.tags.event_go_around = true; _circ.leg = "around"; _circ.t = t
			elif a.phase == P.LANDING_ROLL:
				if _circ.left <= 1: _circ.leg = "stop"; a.tags.erase("circuit"); life.sim.ai._busy.erase(a.id); a.tags.erase("no_turn"); flown.laps += 1
				else: _circ.leg = "touch"; _circ.t = t; a.tags["driver"] = _touch_and_go
		"around": _quiet_ai(a); if t - _circ.t > 6.0 and a.alt() > 420.0: life.sim.set_phase(a, P.ARRIVAL); a.approach_runway = ""; a.request = &""; _order(a, [{"t": "HEADING", "hdg": h, "turn": ""}, {"t": "ALTITUDE", "ft": 1000.0}]); _circ.leg = "up"
		"stop": if a.phase in [P.VACATING, P.TAXI_IN, P.ARRIVED]: student = null
	if student == null or not str(_circ.leg) in ["up", "cross", "downwind", "joining", "climb", "abeam", "orbit"]: return
	life.sim.state_of(a).last_call = t; a.tags.airborne_time = t - 30.0; if a.request in [&"HANDOFF", &"CHECKIN"]: a.request = &""                            # he stays with Tower

## Downwind at a mile and a half beside the runway, whatever the wind does.
func _keep_abreast(a: Aircraft, h: float, side: float) -> void: a.asg_turn = ""; a.asg_heading = roundf(fposmod(h + 180.0 + _side(a.assigned_runway) * clampf((side - 1.4) * 25.0, -25.0, 25.0), 360.0))

func _downwind(a: Aircraft, h: float) -> void:
	if life.sim.rwy_config.flow != ("WEST" if a.assigned_runway == "27R" else "EAST"): a.assigned_runway = _circuit_runway(); h = Airport.RWY[a.assigned_runway].hdg
	a.asg_speed = 95.0; _order(a, [{"t": "HEADING", "hdg": fposmod(h + 180.0, 360.0), "turn": ""}]); _circ.leg = "downwind"

## Seconds until he touches down when he turns in now.
func _eta(a: Aircraft, rw: String) -> float:
	var l := Airport.rwy_local(rw, a.pos); var out := l.x / NM; var fin := maxf(2.2, -out)
	return (maxf(2.2 + out, 0.0) + absf(l.y) / NM) / 95.0 * 3600.0 + (fin - 1.0) / 75.0 * 3600.0 + 65.0

## Seconds until this one touches down there; INF when it goes somewhere else. Those still on the way in count too, as Approach has planned them.
func _lands_in(a: Aircraft, rw: String) -> float:
	var ai: Variant = life.mod("ai_controllers"); var d := maxf(-Airport.rwy_local(rw, a.pos).x / NM, 0.0)
	if a.approach_runway != "" and a.approach_runway != rw or a.approach_runway == "" and (ai.approach.rwy_for(a) if ai is AIControllers else a.assigned_runway) != rw: return INF
	if a.phase == P.FINAL: return minf(d, 4.0) / 138.0 * 3600.0 + maxf(d - 4.0, 0.0) / maxf(a.gs, 150.0) * 3600.0
	if ai is AIControllers and ai.approach.info.has(a.id): var x: Dictionary = ai.approach.info[a.id]; return maxf(0.0, float(x.t if a.approach_runway != "" or ai.approach._note(a).base else x.sta) - (life.sim.time - ai.approach._stamp))
	return maxf(Units.dist_nm(a.pos, Airport.RWY[rw].thr), 4.0) / 170.0 * 3600.0

## A jet that comes up behind him on the same final sees him and breaks off, before it gets dangerous.
func _jet_behind(me: Aircraft, rw: String) -> void:
	var mine := -Airport.rwy_local(rw, me.pos).x / NM
	for a: Aircraft in life.sim.aircraft:
		if a == me or a.phase != P.FINAL or a.approach_runway != rw or a.on_ground: continue
		var d := AirportSystems.final_nm(a) - mine
		if d > 0.0 and d < 1.2 and a.gs > me.gs + 15.0 and a.pos.y > 60.0: a.tags.event_go_around = true; life.sim.flight.go_around(a, life.sim.state_of(a), "too close behind the small one in front")

## Who lands too close to that moment: [seconds, who], or [INF, null]. A minute behind the one in front, more behind a heavy, a minute and a half before the next.
func _in_the_way(me: Aircraft, rw: String, eta: float) -> Array:
	var best := [INF, null]; var ai: Variant = life.mod("ai_controllers"); if ai is AIControllers and life.sim.time - ai.approach._stamp > 5.0: ai.approach.update()
	for a: Aircraft in life.sim.aircraft:
		if a == me or not a.is_arrival or a.on_ground or a.phase == P.CRASHED: continue
		var t := _lands_in(a, rw); var gap := eta - t
		if gap < (110.0 if a.perf().wake in ["H", "J"] else 65.0) and gap > -90.0 and t < best[0]: best = [t, a]
	return best

## Abeam the start of the runway he asks: now, or behind somebody.
func _abeam(a: Aircraft, rw: String) -> void:
	var eta := _eta(a, rw); var n := _in_the_way(a, rw, eta); var last: bool = _circ.left <= 1; _circ.now = false
	Radio.pilot_call(a, &"POSITION", {"text": "downwind runway %s, %s" % [rw, "full stop this time" if last else "touch and go"]})
	if n[1] == null: return
	_circ.q = life.field().ask("%s is on downwind: before or after %s?" % [a.callsign, n[1].callsign], "%s lands in %s. The student needs %s from here." % [n[1].callsign, Life.mmss(n[0]), Life.mmss(eta)], "After it", "Before it", _turn_in.bind(n[1].callsign))

func _turn_in(after: bool, who: String) -> void:
	_circ.q = 0; _circ.now = not after; life.director.decided()
	life.controller_says(&"TWR", student, "number two behind %s, fly on a little" % who if after else "turn in now, short approach")

## He flies on until there is a gap; too far out he makes a full turn and looks again.
func _look_for_gap(a: Aircraft, rw: String, out: float, h: float) -> void:
	if out > -1.9 or _circ.q != 0 and out > -3.4: return
	if not _shut(rw) and (_circ.now or _in_the_way(a, rw, _eta(a, rw))[1] == null): _final(a, rw); return
	if out > -3.4: return
	if _circ.q != 0: life.field().withdraw(_circ.q); _circ.q = 0
	_circ.leg = "orbit"; _circ.t = life.sim.time; _circ["turns"] = int(_circ.get("turns", 0)) + 1; _order(a, [{"t": "HEADING", "hdg": h, "turn": _away(rw)}]); Radio.pilot_call(a, &"POSITION", {"text": "traffic on final, we make one full turn here"})
func _away(rw: String) -> String: return "L" if rw == "27R" else "R"

func _final(a: Aircraft, rw: String) -> void:
	if _circ.q != 0: life.field().withdraw(_circ.q); _circ.q = 0
	if not life.sim.commands.execute(a, {"t": "APPROACH", "runway": rw, "kind": "VIS"}).ok: return                # too close in still: a little farther
	_circ.leg = "final"; life.sim.ai._busy.erase(a.id)
	if a.request != &"LANDING": life.sim.commands.raise_request(a, life.sim.state_of(a), &"LANDING", {"text": "turning in for runway %s" % rw}, &"POSITION")

## Rolls for a moment, then takes off again. Called by the simulation instead of its own taxi and roll code.
func _touch_and_go(a: Aircraft, st, dt: float) -> void:
	var h: float = Airport.RWY[a.assigned_runway].hdg; var slow: bool = life.sim.time - _circ.t < 5.0
	st.v = maxf(st.v - 1.6 * dt, 21.0) if slow else st.v + 1.5 * dt; a.pos += Units.dir(h) * st.v * dt; a.pos.y = 0.0; a.heading = h; a.track = h; a.gs = st.v / 0.514444; a.ias = a.gs; a.thrust = 0.15 if slow else 0.95; a.flaps = 0.3
	if not slow and a.phase != P.TAKEOFF_ROLL: a.is_arrival = false; a.cleared_land = false; life.sim.set_phase(a, P.TAKEOFF_ROLL)
	if slow or a.ias < 60.0: a.pitch = move_toward(a.pitch, 0.0, 3.0 * dt); return
	a.pitch = minf(a.pitch + 4.0 * dt, 8.0); if a.pitch < 7.0: return
	st.decrab = 0.0; st.over_gs_t = 0.0; st.said.erase("landing"); st.said.erase("landing2"); a.approach_runway = ""; a.established = false      # nothing of the landing may stay behind
	a.tags.erase("driver"); a.asg_alt = 1000.0; a.initial_alt = 1000; life.sim.flight.lift_off(a, st); life.sim.departed -= 1; _circ.left -= 1; flown.laps += 1; laps += 1; _circ.leg = "climb"; _quiet_ai(a)

# ================================================================== the aircraft that checks the landing beams
func start_checker() -> bool:
	if checker != null: return false
	var tr: Variant = life.mod("traffic"); if not tr is TrafficManager: return false
	tr.invite({"type": "C56X", "ga": true}, 5.0, _checker_here); return true

func _checker_here(a: Aircraft) -> void:
	checker = a; _check = {"left": 2, "low": false}; a.tags.checker = true; a.callsign = "CHECK1"; a.spoken_callsign = "Check one"; a.airline = "Check"; a.flight_no = "1"; a.tags.no_regular = true
	Radio.pilot_call(a, &"POSITION", {"text": "we check your landing beams today. Two low passes on the I L S, please, then we land"}); life.note("The measuring aircraft is on its way in")

func _step_checker() -> void:
	var a := checker; if not life.sim.aircraft.has(a) or a.on_ground: checker = null; return
	if a.phase == P.FINAL and a.established and not _check.low and _check.left > 0 and AirportSystems.final_nm(a) < 7.0 and a.controller == &"TWR":
		_check.low = true; a.tags.event_go_around = true; Radio.pilot_call(a, &"POSITION", {"text": "this is a low pass, we go around at two hundred feet"})
	if a.phase == P.FINAL and _check.low and a.alt() < 230.0:
		_check.low = false; _check.left -= 1; flown.passes += 1; life.sim.flight.go_around(a, life.sim.state_of(a), "beam check"); var end := a.approach_runway if a.approach_runway != "" else a.assigned_runway
		if _check.left == 0: a.tags.erase("event_go_around"); _result(end)
		else: life.tell("Check one: beam %s is good so far. %d more." % [end, _check.left], "info")

## One beam in three is a little off: the electrician has to work on it, and everybody comes in without a glide path until he is done.
func _result(end: String) -> void:
	var f := life.field().f if life.field() != null else null
	if f == null or rng.randf() > 0.34: life.tell("Check one: all beams are exact. We land next time.", "good"); _points(10, "The landing beams are checked"); return
	f.break_part("gp_%s_%d" % [end, int(f.ils[end].tx)]); life.tell("Check one: the glide path of runway %s is too low. Please switch it over and have it repaired." % end, "warn")

## What a helicopter does while a colleague works Tower is not on the player's sheet.
func _heli_points(n: int, text: String, a: Aircraft = null) -> void: if life.mine(&"TWR"): _points(n, text, a)
func _points(n: int, text: String, a: Aircraft = null) -> void:
	var sc: Variant = life.mod("score"); if sc is ScoreKeeper: sc.add(n, text, "service", a, absi(n) >= 20)

# ================================================================== once a second
func second() -> void:
	_base()
	if not heli.is_empty(): _step_heli()
	if not heli.is_empty(): _place()
	if student != null: _step_student()
	if checker != null: _step_checker()

func report() -> Dictionary: return {"guests": flown.duplicate(), "close_calls": close_calls}
