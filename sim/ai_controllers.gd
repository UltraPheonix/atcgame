class_name AIControllers
extends RefCounted
## Runs every position nobody staffs, strictly through Radio.transmit with the same commands the player has:
## about one decision a second per position, and never over somebody who is talking.
## suggest(pos) returns the next sensible transmission for any position: {ac, cmds, why} or {} (tutorial, hints).

const P := Aircraft.Phase

var sim
var approach: ApproachBrain
var closed := {}                 ## runway pair -> reason, while nothing may use it (events.gd)
var late := {}                   ## StringName pos -> s this desk takes longer between two instructions: who sits there is slow, or far away (career/firm_staff.gd)
var holds := {}                  ## StringName pos -> bool: AI for that position is told to pause (tutorials)
var sent_count := {&"DEL": 0, &"GND": 0, &"TWR": 0, &"APP": 0}
var last := {}                   ## pos -> {time, ac, cmds, why}: what the AI said most recently, and its reason
var rng := RandomNumberGenerator.new()
var _timer := {&"DEL": 0.2, &"GND": 0.45, &"TWR": 0.7, &"APP": 0.95}
var _busy := {}                  ## aircraft id -> time until which it has an instruction under way
var _open := {}                  ## aircraft id -> number of commands not yet acted on
var _refused := {}               ## "id|t" -> time of the last refusal
var _dep_log := {}               ## pair -> {time, ac, wake, type, fix} last takeoff clearance
var _held := {}                  ## aircraft id -> since when Ground holds it after a tow
var _load := {}                  ## pos -> smoothed share of time the frequency is in use
var _written := -1e9             ## time of the last clearance by Delivery
var _cfg_due := -1.0
var asked := {}                  ## what the boss has told them (boss/talk.gd): space (nm more), no_takeoff, no_push, no_clearance
var _atis_due := -1.0

func setup(s) -> void:
	sim = s
	rng.seed = hash("ai") + int((sim.cfg if "cfg" in sim else {}).get("seed", 1))
	approach = ApproachBrain.new(); approach.setup(self)
	asked = {}; closed.clear(); holds.clear(); _busy.clear(); _open.clear(); _refused.clear(); _dep_log.clear(); _cfg_due = -1.0; _atis_due = -1.0; _written = -1e9; _before = {}; _instead = {}; _shut_at = -1.0; _free_at = -1.0
	for p in sent_count: sent_count[p] = 0
	if not Bus.command_executed.is_connected(_on_executed):
		Bus.command_executed.connect(_on_executed); Bus.command_rejected.connect(_on_rejected); Bus.phase_changed.connect(_on_phase)

func detach() -> void:
	if Bus.command_executed.is_connected(_on_executed):
		Bus.command_executed.disconnect(_on_executed); Bus.command_rejected.disconnect(_on_rejected); Bus.phase_changed.disconnect(_on_phase)

# ------------------------------------------------------------------ bookkeeping
func _on_executed(ac: Aircraft, _cmd: Dictionary) -> void:
	_settle(ac)

func _on_rejected(ac: Aircraft, cmd: Dictionary, _reason: String) -> void:
	_refused["%d|%s" % [ac.id, cmd.get("t", "")]] = sim.time
	_settle(ac)

func _settle(ac: Aircraft) -> void:
	if not _open.has(ac.id): return
	_open[ac.id] -= 1
	if _open[ac.id] <= 0: _open.erase(ac.id); _busy[ac.id] = sim.time + 0.8

func _on_phase(ac: Aircraft, _old, now) -> void:
	if now == P.TAKEOFF_ROLL:
		var pair := Airport.pair_of(ac.pos, 20.0)
		if pair != "": _dep_log[pair] = {"time": sim.time, "id": ac.id, "ac": ac, "wake": ac.wake(), "type": ac.type, "fix": ac.fix}

## True when the aircraft has nothing outstanding from us.
func available(ac: Aircraft) -> bool:
	return sim.time >= _busy.get(ac.id, -1.0) and not ac.tags.has("excursion")      # stands where it stopped until the tug comes

func refused(ac: Aircraft, t: String, within := 20.0) -> bool:
	return sim.time - _refused.get("%d|%s" % [ac.id, t], -1e9) < within

func _quiet(pos: StringName) -> bool:
	if Radio.has_method("busy") and Radio.busy(pos): return false
	return not (Radio.has_method("queue_len") and Radio.queue_len(pos) > 0)

## How busy a frequency has been over the last few minutes, 0..1.
func load_of(pos: StringName) -> float:
	return _load.get(pos, 0.0)

func final_spacing() -> float: ## nm between arrivals that we aim for
	var t: float = (sim.cfg if "cfg" in sim else {}).get("traffic", 0.5)
	var nm := lerpf(4.9, 4.1, clampf(t, 0.0, 1.0))
	if sim.wx.rvr_ft < 2600.0: nm += 1.0
	if FogSteps.it() != null and FogSteps.in_force(): nm *= FogSteps.FEWER if sim.wx.rvr_ft >= 2600.0 else FogSteps.FEWER - 0.15
	return nm + Life.room() + Outage.spacing() + float(asked.get("space", 0.0))

func wait_of(ac: Aircraft) -> float:
	return sim.time - ac.request_time if ac.request != &"" else 0.0

# ------------------------------------------------------------------ running
func step(dt: float) -> void:
	for pos in _timer:
		_timer[pos] -= dt
		if _timer[pos] > 0.0: continue
		_timer[pos] = 1.0
		_load[pos] = lerpf(_load.get(pos, 0.3), 0.0 if _quiet(pos) else 1.0, 0.008)
		if Game.staffing.get(pos, "AI") == "PLAYER" or holds.get(pos, false) or not _quiet(pos) or Game.free.crew.mouth_full(pos): continue
		var act := think(pos)
		if act.is_empty(): continue
		_send(pos, act); _timer[pos] = 1.0 + float(late.get(pos, 0.0))
	_supervise()

func think(pos: StringName) -> Dictionary:
	var act := {}
	match pos:
		&"DEL": act = _delivery()
		&"GND": act = _ground()
		&"TWR": act = _tower()
		&"APP": return approach.think()
	return act if not act.is_empty() else _stand_by(pos)

## Nothing to do, and somebody has asked for something that cannot be given yet: at least he should know that he has been heard.
func _stand_by(pos: StringName) -> Dictionary:
	var a: Aircraft = null
	for o: Aircraft in sim.aircraft:
		if o.controller != pos or not o.request in [&"CLEARANCE", &"PUSH", &"TAXI", &"TAXI_IN", &"TAKEOFF", &"CROSS"] or o.emergency == "radio" or wait_of(o) < 28.0 or not available(o) or refused(o, "STANDBY", 60.0): continue
		if Radio.stood_by(o) > 240.0 and (a == null or o.request_time < a.request_time): a = o
	return {} if a == null else _act(a, [{"t": "STANDBY"}], "It cannot go yet. Tell it that you have heard it", 12.0)

## The next sensible thing to say at a position, in plain words.
func suggest(pos: StringName) -> Dictionary:
	var keep := _busy.duplicate()
	if Radio.get("channels") is Dictionary and Radio.channels.has(pos): # leave out aircraft the player has already spoken to
		for q in Radio.channels[pos].queue:
			if q.get("type", "") == "ATC": _busy[q.ac.id] = sim.time + 1.0
		var it: Dictionary = Radio.channels[pos].item
		if it.get("type", "") == "ATC": _busy[it.ac.id] = sim.time + 1.0
		var rp: Dictionary = Radio.channels[pos].reply
		if rp.has("ac"): _busy[rp.ac.id] = sim.time + 1.0
	var act := think(pos)
	_busy = keep
	if act.is_empty(): return {}
	return {"ac": act.ac, "cmds": act.cmds, "why": act.why}

func _send(pos: StringName, act: Dictionary) -> void:
	var ac: Aircraft = act.ac
	_open[ac.id] = act.cmds.size(); _busy[ac.id] = sim.time + 22.0
	if act.cmds[0].t == "CLEARANCE": _written = sim.time
	sent_count[pos] += 1; last[pos] = {"time": sim.time, "ac": ac, "cmds": act.cmds, "why": act.why}
	if pos == &"APP": approach.sent(act)
	Radio.transmit(pos, ac, act.cmds)

static func _act(ac: Aircraft, cmds: Array, why: String, u := 50.0) -> Dictionary:
	return {"ac": ac, "cmds": cmds, "why": why, "u": u}

func _best(list: Array) -> Dictionary:
	var b := {}
	for x in list:
		if b.is_empty() or x.u > b.u: b = x
	return b

## Jobs that belong to the tower supervisor when the player does not hold the position: runway changes and the ATIS.
func _supervise() -> void:
	if sim.time < 60.0 or fmod(sim.time, 5.0) > 0.11: return
	var w = module("weather")
	if w is WeatherModel and Game.staffing.get(&"TWR", "AI") != "PLAYER" and closed.size() < 2:
		_keep_open()
		var want: String = w.preferred_flow(sim.rwy_config.flow)
		if want == sim.rwy_config.flow: _cfg_due = -1.0
		elif _cfg_due < 0.0: _cfg_due = sim.time + 60.0
		elif sim.time > _cfg_due: _cfg_due = -1.0; _turn_round(want)
	if sim.atis.get("stale", false) and Game.staffing.get(&"DEL", "AI") != "PLAYER":
		if _atis_due < 0.0: _atis_due = sim.time + rng.randf_range(15.0, 35.0)
		elif sim.time > _atis_due: _atis_due = -1.0; sim.publish_atis()
	else: _atis_due = -1.0

static func config_for(flow: String) -> Dictionary:
	return Firm.one({"flow": "WEST", "arr": ["27R"], "dep": ["27L"]} if flow == "WEST" else {"flow": "EAST", "arr": ["09L"], "dep": ["09R"]})

var _before := {}        ## the runways in use before one of them closed
var _instead := {}       ## what the Tower uses since then; when somebody else has chosen differently in the meantime, that stays
var _shut_at := -1.0
var _free_at := -1.0

## One of the runways in use has closed: everybody uses the other one until it opens again.
func _keep_open() -> void:
	if closed.is_empty():
		_shut_at = -1.0
		if _before.is_empty(): return
		if _free_at < 0.0: _free_at = sim.time
		elif sim.time - _free_at > 20.0:
			if sim.rwy_config == _instead: sim.set_runway_config(_before)
			_before = {}; _free_at = -1.0
		return
	_free_at = -1.0; var c := _open_only(sim.rwy_config.duplicate(true))
	if c.arr == sim.rwy_config.arr and c.dep == sim.rwy_config.dep: _shut_at = -1.0; return
	if _shut_at < 0.0: _shut_at = sim.time
	elif sim.time - _shut_at > 12.0: _shut_at = -1.0; _before = sim.rwy_config.duplicate(true); sim.set_runway_config(c); _instead = sim.rwy_config

func _turn_round(flow: String) -> void:
	var c := config_for(flow); _before = {} if closed.is_empty() else c.duplicate(true); sim.set_runway_config(_open_only(c)); _instead = sim.rwy_config

## The other runway of the same direction, "" when it is closed as well.
func beside(rw: String) -> String:
	var o: String = OTHER[rw]; return "" if closed.has(Airport.RWY[o].pair) else o

const OTHER := {"27R": "27L", "27L": "27R", "09L": "09R", "09R": "09L"}
## The same direction without the closed runway.
func _open_only(c: Dictionary) -> Dictionary:
	for k in ["arr", "dep"]:
		var l := []
		for r in c[k]:
			var n: String = r if not closed.has(Airport.RWY[r].pair) or beside(r) == "" else beside(r)
			if not l.has(n): l.append(n)
		c[k] = l
	return c

## Another operations module by its file name.
func module(n: String) -> RefCounted:
	return sim.modules.get(n) if "modules" in sim else null

func _state(ac: Aircraft) -> RefCounted:
	return sim.state_of(ac) if sim.has_method("state_of") else null

# ================================================================== DELIVERY
func _delivery() -> Dictionary:
	var list := []; var writing: bool = sim.time - _written < Outage.by_hand()
	for a in sim.aircraft:
		if a.controller != &"DEL" or not available(a) or a.phase != P.PARKED or a.is_arrival: continue
		if not a.has_clearance:
			if a.request != &"CLEARANCE" or writing or asked.has("no_clearance"): continue
			var c := FlightPlans.correct(a)
			var why := "Clear it to %s as filed" % (a.dest_name if a.dest_name != "" else a.destination)
			if not a.plan_errors.is_empty(): why = _error_text(a, c)
			list.append(_act(a, [{"t": "CLEARANCE", "sid": c.sid, "alt": c.alt, "cruise": c.cruise, "squawk": c.squawk}], why, 40.0 + wait_of(a) * 0.2))
		else: list.append(_act(a, [{"t": "CONTACT", "pos": &"GND"}], "Clearance read back correctly: Ground has it next", 30.0))
	return _best(list)

func _error_text(ac: Aircraft, ok: Dictionary) -> String:
	match ac.plan_errors[0]:
		"cruise": return "The strip is wrong: %s flies %s, so the level must be %s. Use FL%d" % [ac.destination, "east" if ac.tags.get("course", 90.0) < 180.0 else "west", "odd" if ac.tags.get("course", 90.0) < 180.0 else "even", ok.cruise]
		"sid": return "The strip is wrong: the route starts at %s, so the departure must be %s" % [ac.fix, ok.sid]
		"squawk": return "The strip is wrong: code %s is already in use. Give it %s" % [ac.squawk, ok.squawk]
	return "Correct the strip before you read the clearance"

# ================================================================== GROUND
func _on_field() -> Array:
	return sim.aircraft.filter(func(a): return a.on_ground and not a.phase in [P.PARKED, P.ARRIVED, P.CRASHED])

func _outbound() -> int:
	var n := 0
	for a in sim.aircraft: n += int(not a.is_arrival and a.on_ground and a.phase in [P.PUSHBACK, P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP])
	return n

func dep_runway(ac: Aircraft = null) -> String:
	if ac != null and ac.assigned_runway in sim.rwy_config.dep and not closed.has(Airport.RWY[ac.assigned_runway].pair): return ac.assigned_runway
	for r in sim.rwy_config.dep:
		if not closed.has(Airport.RWY[r].pair): return r
	return ""

## Its runway has closed on the way there and another one is in use: it needs a new way.
func _must_change(a: Aircraft) -> bool:
	return not a.is_arrival and a.phase in [P.TAXI_OUT, P.HOLD_SHORT] and not a.cleared_takeoff and not a.luaw and Airport.RWY.has(a.assigned_runway) and closed.has(Airport.RWY[a.assigned_runway].pair) and dep_runway(a) != ""

func _ground() -> Dictionary:
	var list := []; var field := _on_field()
	for a in sim.aircraft:
		if a.controller != &"GND" or not available(a) or not a.on_ground: continue
		var w := wait_of(a)
		if _must_change(a):
			if refused(a, "TAXI", 10.0): continue
			var n := _taxi_out(a, field); var to := dep_runway(a); var en := _pick_entry(a, to)
			if n.is_empty() and not sim.commands.over_closed(a, _state(a), en.node).is_empty(): n = {"t": "TAXI", "runway": to, "entry": en.name}
			if not n.is_empty(): list.append(_act(a, [n], "Runway %s is closed: taxi to %s instead" % [a.assigned_runway, n.runway], 60.0))
			continue
		match a.request:
			&"PUSH":
				if a.is_arrival or refused(a, "PUSHBACK", 12.0) or asked.has("no_push"): continue
				var r := _push(a, field)
				var h := TakeoffSlots.hurry(a, TakeoffSlots.way(a)); if h < 0.0: continue      # it would only stand at the runway and wait for its slot
				if not r.is_empty(): list.append(_act(a, [{"t": "PUSHBACK", "face": r.face}], r.why if h == 0.0 else "Its slot ends at %s: push it in time" % Choices.clock(TakeoffSlots.of(a).to), 30.0 + w * 0.12 + h * 40.0))
			&"TAXI":
				if refused(a, "TAXI", 10.0): continue
				var c := _taxi_out(a, field)
				if not c.is_empty(): list.append(_act(a, [c], "Taxi to %s for departure" % c.runway, 44.0 + w * 0.3))
			&"TAXI_IN":
				if refused(a, "TAXI_GATE", 10.0): continue
				var c := _taxi_in(a, field)
				if not c.is_empty(): list.append(_act(a, [c], "Clear of the runways: taxi to stand %s" % c.stand, 52.0 + w * 0.3))
			_:
				if a.phase == P.TAXI_OUT and not a.is_arrival and (_to_go(a) < 420.0 or a.request == &"HANDOFF"):
					list.append(_act(a, [{"t": "CONTACT", "pos": &"TWR"}], "Close to the runway: hand over to Tower", 48.0))
				elif a.request == &"HANDOFF": list.append(_act(a, [{"t": "CONTACT", "pos": &"TWR"}], "It is waiting to change frequency", 40.0))
				else:
					var u := _unstick(a, field)
					if not u.is_empty(): list.append(u)
	return _best(list)

## Without ground radar in the fog the next one waits until nobody else moves; whoever has waited seven minutes may go as the second one.
func _one_moves(a: Aircraft, field: Array) -> bool:
	if not Outage.one_at_a_time(): return false
	return field.filter(func(o): return o != a and (o.phase in [P.TAXI_OUT, P.TAXI_IN, P.VACATING] and (o.gs > 0.5 or not available(o)) or o.phase == P.PUSHBACK and o.request == &"")).size() > (1 if wait_of(a) > 420.0 else 0)

## Metres of taxi route left.
func _to_go(a: Aircraft) -> float:
	var st := _state(a)
	if st != null and not st.cum.is_empty(): return maxf(0.0, st.cum[-1] - st.s)
	var l := 0.0; var p := a.pos
	for n in a.taxi_nodes:
		var q: Vector3 = Airport.nodes[n].p; l += Units.dist_h(p, q); p = q
	return l

func _remaining(a: Aircraft) -> Array:
	return a.taxi_nodes

## Pushback: the lane it will use, from the stand to the way out, must not be needed the other way by anybody for a few minutes.
func _push(a: Aircraft, field: Array) -> Dictionary:
	if _outbound() >= Life.pushes() or dep_runway(a) == "" or _one_moves(a, field): return {}
	var s: Dictionary = Airport.stands[a.stand]
	var reach: float = a.perf().len + 45.0
	for o in field:
		if o != a and o.pos.z > -112.0 and o.pos.z < -20.0 and absf(o.pos.x - s.x) < reach and not (o.gs > 4.0 and (s.x - o.pos.x) * Units.dir(o.heading).x < -20.0): return {}
	var goal: String = Airport.entries(dep_runway(a))[0].node
	var claims := _claims(a, field)
	for face in Airport.push_faces(a.stand, goal):
		var r: Array = Airport.route("K_S" + a.stand, goal, {"heading": 90.0 if face == "E" else 270.0})
		if r.is_empty() or not _push_free(r, claims, a, s.x, 1.0 if face == "E" else -1.0): continue
		return {"face": face, "why": "The taxilane behind stand %s is free: push, facing %s" % [a.stand, "east" if face == "E" else "west"]}
	return {}

func _push_free(r: Array, claims: Dictionary, a: Aircraft, x: float, way: float) -> bool:
	var lane := [] # only the apron lane counts: further on there is a choice of taxiways
	for id in r:
		lane.append(id)
		if not id.begins_with("K_"): break
	if not _headon(lane, claims, 135.0).is_empty(): return false
	for id in claims.nodes: # anybody who comes through, or stops, right behind the stand while it is being pushed
		var nd: Dictionary = Airport.nodes[id]
		if absf(nd.p.z + 70.0) > 4.0 or absf(nd.p.x - x) > a.perf().len * 0.6 + 42.0: continue
		if claims.nodes[id][1] < 1000.0: return false
	for o in claims.pushing: # and no two pushes side by side
		if absf(o[0] - x) < 150.0 + (60.0 if (o[0] - x) * way > 0.0 else 0.0): return false
	return true

## Where a pushed-back aircraft will taxi, before it has a clearance.
func _expected(o: Aircraft) -> Array:
	if o.is_arrival or not Airport.stands.has(o.stand) or dep_runway(o) == "": return []
	var face := o.push_face
	if face == "": return []
	return Airport.route("K_S" + o.stand, Airport.entries(dep_runway(o))[0].node, {"heading": 90.0 if face == "E" else 270.0})

## What the others are going to use: edges "a>b" -> [aircraft, metres until it gets there, seconds it may be late], nodes the same way, nodes somebody blocks by
## standing there, and the pushes under way [[x, aircraft]].
func _claims(me: Aircraft, field: Array) -> Dictionary:
	var edges := {}; var blocked := {}; var nodes := {}; var pushing := []
	for o in field:
		if o == me: continue
		var r := _remaining(o); var run := 0.0; var p: Vector3 = o.pos; var late := 0.0 if o.gs > 2.0 else 45.0
		if o.phase == P.PUSHBACK or r.is_empty() and o.request == &"TAXI":
			r = _expected(o); run = 420.0 if o.phase == P.PUSHBACK else 60.0     # it still has to start up and ask
			late = 125.0 if o.phase == P.PUSHBACK else 50.0
			if o.phase == P.PUSHBACK: pushing.append([Airport.stands[o.stand].x if Airport.stands.has(o.stand) else o.pos.x, o])
			if not r.is_empty(): p = Airport.nodes[r[0]].p
		if r.size() > 0: # the edge it is on right now
			var nn := Airport.nearest_node(o.pos)
			if nn != r[0] and Airport.edges.has(nn + ">" + r[0]): edges[nn + ">" + r[0]] = [o, 0.0, late]
		for i in r.size():
			var q: Vector3 = Airport.nodes[r[i]].p; run += Units.dist_h(p, q); p = q
			if not nodes.has(r[i]) or nodes[r[i]][1] > run: nodes[r[i]] = [o, run]
			if i + 1 < r.size(): edges[r[i] + ">" + r[i + 1]] = [o, run, late]
		if o.request == &"STUCK" or o.phase == P.PUSHBACK or (r.size() <= 1 and o.gs < 2.0 and o.phase in [P.TAXI_OUT, P.TAXI_IN, P.VACATING] and o.request in [&"TAXI", &"TAXI_IN"]):
			var keep: float = o.perf().len * 0.5 + 32.0
			for id in Airport.nodes:
				var nd: Dictionary = Airport.nodes[id]
				if nd.kind in ["taxi", "apron"] and Units.dist_h(nd.p, o.pos) < keep: blocked[id] = o
	for o in sim.aircraft: # one that is being told to push at this moment
		if o != me and o.phase == P.PARKED and not o.is_arrival and o.controller == &"GND" and _busy.get(o.id, -1.0) > sim.time and Airport.stands.has(o.stand): pushing.append([Airport.stands[o.stand].x, o])
	return {"edges": edges, "blocked": blocked, "nodes": nodes, "pushing": pushing}

## Nodes of the first edge of a route on which it would meet somebody coming the other way; [] when one of the two is out of the
## shared stretch well before the other gets there. start_s: seconds until this aircraft begins to roll.
func _headon(r: Array, claims: Dictionary, start_s := 10.0) -> Array:
	var run := 0.0; var first := {}
	for i in r.size() - 1:
		var l: float = Airport.edges[r[i] + ">" + r[i + 1]].len
		var c = claims.edges.get(r[i + 1] + ">" + r[i])
		if c != null:
			var who := ""
			if start_s + (run + l + 70.0) / 6.0 + 12.0 < c[1] / 8.5: who = "me"
			elif c[2] + (c[1] + l + 70.0) / 6.0 < start_s + run / 8.5: who = "him"
			if who == "" or first.get(c[0].id, who) != who: return [r[i], r[i + 1]]
			first[c[0].id] = who
		if i > 0 and claims.blocked.has(r[i]): return [r[i]]
		run += l
	return []

func _route_cost(r: Array) -> float:
	# keep the parallels one-way with the traffic flow: against the stream costs extra
	var c := 0.0; var east: bool = sim.rwy_config.flow == "WEST"
	for i in r.size() - 1:
		var e: Dictionary = Airport.edges[r[i] + ">" + r[i + 1]]
		var dx: float = Airport.nodes[r[i + 1]].p.x - Airport.nodes[r[i]].p.x
		var against := (dx < -1.0) if east else (dx > 1.0)
		c += e.len * (1.7 if against and e.name in ["A", "B", "K"] else 1.0)
		if e.kind == "cross": c += 200.0
	return c

func _best_route(from: String, goal: String, hdg: float, me: Aircraft, field: Array, patience: float) -> Array:
	var claims := _claims(me, field)
	var best := []; var bc := INF; var fallback := []; var fc := INF
	for via in [[], ["A"], ["B"], ["K"], ["A", "K"], ["B", "K"]]:
		var avoid := []
		for k in 3:
			var o := {"heading": hdg, "via": via}
			if not avoid.is_empty(): o.avoid = avoid
			var r: Array = Airport.route(from, goal, o)
			if r.is_empty(): break
			var c := _route_cost(r); var h := _headon(r, claims)
			if h.is_empty():
				if c < bc: bc = c; best = r
				break
			if c < fc: fc = c; fallback = r
			var more := h.filter(func(n): return n != from and n != goal and not avoid.has(n))
			if more.is_empty(): break
			avoid = avoid + more
	if not best.is_empty() and (bc < fc + 1500.0 or patience > 25.0 or fallback.is_empty()): return best
	return fallback if patience > 240.0 else []

## Where a new route has to begin as the simulation sees it: {node, heading}.
func _start(a: Aircraft) -> Dictionary:
	if "ground" in sim and sim.ground != null and sim.ground.has_method("start_of"): return sim.ground.start_of(a, _state(a))
	return {"node": _node_ahead(a), "heading": a.heading}

func _pick_entry(a: Aircraft, rwy: String) -> Dictionary:
	var en: Array = Airport.entries(rwy)
	return en[0]

func _taxi_out(a: Aircraft, field: Array) -> Dictionary:
	var rwy := dep_runway(a)
	if rwy == "" or _one_moves(a, field): return {}
	var en := _pick_entry(a, rwy); var f := _start(a)
	var r := _best_route(f.node, en.node, f.heading, a, field, wait_of(a))
	if r.is_empty(): return {}
	return {"t": "TAXI", "runway": rwy, "entry": en.name, "route": r, "via": Airport.route_names(r)}

func _node_ahead(a: Aircraft) -> String:
	var f := Units.dir(a.heading); var bd := INF; var bn := ""
	for id in Airport.nodes:
		var nd: Dictionary = Airport.nodes[id]
		if not nd.kind in ["taxi", "apron", "hold"]: continue
		var v: Vector3 = nd.p - a.pos; var l := v.length()
		if l > 260.0 or (l > 12.0 and v.dot(f) < l * 0.55): continue
		if l < bd: bd = l; bn = id
	return bn if bn != "" else Airport.nearest_node(a.pos)

func stand_occupied(id: String, me: Aircraft) -> bool:
	var s: Dictionary = Airport.stands[id]
	for o in sim.aircraft:
		if o == me: continue
		if o.phase in [P.PARKED, P.ARRIVED] and o.stand == id: return true
		if o.on_ground and absf(o.pos.x - s.x) < 20.0 and o.pos.z > -40.0 and absf(o.pos.z - s.z) < 85.0: return true
	return false

func _taxi_in(a: Aircraft, field: Array) -> Dictionary:
	var tr = module("traffic")
	if a.stand == "" or not Airport.stands.has(a.stand) or (stand_occupied(a.stand, a) and wait_of(a) > 20.0):
		if tr is TrafficManager: tr.reassign_stand(a)
	if a.stand == "" or stand_occupied(a.stand, a) or _one_moves(a, field): return {}
	var f := _start(a)
	var r := _best_route(f.node, Airport.stands[a.stand].node, f.heading, a, field, wait_of(a))
	if r.is_empty(): return {}
	return {"t": "TAXI_GATE", "stand": a.stand, "route": r, "via": Airport.route_names(r)}

## Told to hold position by whoever had this desk before; nobody else is going to release it.
func _held_back(a: Aircraft) -> bool:
	var st := _state(a)
	return st != null and st.hold_cmd and not a.tags.has("stuck") and not a.phase in [P.PARKED, P.ARRIVED] and (a.phase == P.PUSHBACK or not a.tags.get("tug", false)) and not refused(a, "CONTINUE_TAXI", 10.0)

## Somebody has been standing nose to nose for a while: send one of them another way.
func _unstick(a: Aircraft, field: Array) -> Dictionary:
	if a.tags.has("stuck"): return {}                  # it stands there with a flat tyre: words do not help
	if (a.phase == P.PUSHBACK or a.taxi_nodes.size() < 2) and _held_back(a): return _act(a, [{"t": "CONTINUE_TAXI"}], "Nothing holds it any more: let it continue", 52.0)
	if not a.phase in [P.TAXI_OUT, P.TAXI_IN] or a.taxi_nodes.size() < 2 or a.gs > 1.0: return {}
	var st := _state(a)
	if st != null and a.tags.get("tug", false) and not st.hold_cmd: return _act(a, [{"t": "HOLD_POSITION"}], "It has just been towed clear: hold it there until the other one is past", 70.0)
	if st != null and st.hold_cmd and not a.tags.get("tug", false):
		if not _held.has(a.id): _held[a.id] = sim.time
		var way := a.taxi_nodes.duplicate(); var here := Airport.nearest_node(a.pos)
		if Airport.edges.has(here + ">" + way[0]): way.push_front(here)
		if _headon(way, _claims(a, field)).is_empty() or sim.time - _held[a.id] > 180.0:
			_held.erase(a.id); return _act(a, [{"t": "CONTINUE_TAXI"}], "The way is free again: let it continue", 52.0)
		return {}
	if st == null or st.stopped_t < 40.0 or st.limit_kind == "runway" or refused(a, "TAXI", 30.0) or refused(a, "TAXI_GATE", 30.0): return {}
	var by: Aircraft = null
	for o in field:
		if o.id == st.block_by: by = o
	if by == null or by.gs > 1.0 or absf(Units.turn(a.heading, by.heading)) < 100.0 or a.id < by.id and st.stopped_t < 80.0: return {}
	var goal: String = a.taxi_nodes[-1]; var f := _start(a)
	var r := _best_route(f.node, goal, f.heading, a, field, 0.0)
	if r.is_empty() or r == a.taxi_nodes: return {}
	var c := {"t": "TAXI", "runway": a.assigned_runway, "entry": goal.trim_prefix("H_"), "route": r, "via": Airport.route_names(r)} if not a.is_arrival else {"t": "TAXI_GATE", "stand": a.stand, "route": r, "via": Airport.route_names(r)}
	return _act(a, [c], "Nose to nose with %s: take another taxiway" % by.callsign, 58.0)

# ================================================================== TOWER
## What is on and near a runway pair.
func runway_picture(pair: String) -> Dictionary:
	var pic := {"on": [], "rolling": null, "lined": null, "landing": null, "crossing": [], "arr": [], "go": []}
	for a in sim.aircraft:
		if a.on_ground:
			if a.phase in [P.PARKED, P.ARRIVED, P.PUSHBACK]: continue
			var on: bool = Airport.pair_of(a.pos, 26.0) == pair
			if not on: continue
			pic.on.append(a)
			match a.phase:
				P.TAKEOFF_ROLL: pic.rolling = a
				P.LINED_UP: pic.lined = a
				P.LANDING_ROLL: pic.landing = a
				_: pic.crossing.append(a)
		else:
			if a.phase == P.FINAL and a.approach_runway != "" and Airport.RWY[a.approach_runway].pair == pair:
				var d: float = -Airport.rwy_local(a.approach_runway, a.pos).x / Units.M_PER_NM
				pic.arr.append([d, a])
			elif a.phase == P.GO_AROUND: pic.go.append(a)
	pic.arr.sort_custom(func(x, y): return x[0] < y[0])
	return pic

func _tower() -> Dictionary:
	var list := []; var pics := {}
	for p in Airport.PAIRS: pics[p] = runway_picture(p)
	var queue := []
	for a in sim.aircraft:
		if a.controller != &"TWR": continue
		if not a.on_ground:
			if a.phase == P.FINAL: _tower_arrival(a, pics, list)
			elif a.phase == P.GO_AROUND and a.alt() > 400.0 and available(a) and _beside(a): list.append(_act(a, [{"t": "HEADING", "hdg": sim.separation.away_heading(_state(a).dep_rwy, 30.0), "turn": ""}], "Somebody climbs out beside it: turn it away", 118.0))
			elif available(a) and (a.phase == P.CLIMB and a.alt() > 700.0 or a.phase in [P.GO_AROUND, P.ARRIVAL] and a.alt() > 1500.0) and not refused(a, "CONTACT", 6.0):
				list.append(_act(a, [{"t": "CONTACT", "pos": &"APP"}], "Airborne and climbing: hand over to Approach", 64.0 + minf(a.alt() / 250.0, 20.0)))
			continue
		if not available(a): continue
		if _must_change(a):
			if not refused(a, "CONTACT", 6.0): list.append(_act(a, [{"t": "CONTACT", "pos": &"GND"}], "Its runway is closed: back to Ground for a new way", 60.0))
			continue
		if a.cleared_takeoff and a.gs < 90.0 and closed.has(Airport.RWY[_dep_rwy_of(a)].pair) and not refused(a, "CANCEL_TAKEOFF", 10.0):
			list.append(_act(a, [{"t": "CANCEL_TAKEOFF"}], "The runway has just been closed: stop it", 130.0)); continue
		if _held_back(a) and a.phase != P.LINED_UP and (a.phase == P.TAXI_OUT or not a.request in [&"TAKEOFF", &"CROSS"]): list.append(_act(a, [{"t": "CONTINUE_TAXI"}], "Nothing holds it any more: let it continue", 55.0)); continue
		if a.request == &"TAKEOFF" or a.phase == P.LINED_UP and not a.cleared_takeoff: queue.append(a)
		elif a.request == &"CROSS": _crossing(a, pics, list)
		elif a.is_arrival and a.phase in [P.VACATING, P.TAXI_IN] and Airport.pair_of(a.pos, 45.0) == "" and _no_more_crossings(a) and not refused(a, "CONTACT", 6.0):
			list.append(_act(a, [{"t": "CONTACT", "pos": &"GND"}], "Clear of the runways: Ground takes it from here", 54.0))
		elif a.request == &"HANDOFF" and a.phase != P.HOLD_SHORT:
			list.append(_act(a, [{"t": "CONTACT", "pos": &"GND"}], "It is waiting to change frequency", 30.0))
	var rank := {P.LINED_UP: 0, P.HOLD_SHORT: 1}   # whoever is at the line goes before those still behind it
	queue.sort_custom(func(x, y): return rank.get(x.phase, 2) < rank.get(y.phase, 2) or (x.phase == y.phase and _turn_of(x) < _turn_of(y)))
	var used := {}
	for a in queue:
		var rw := _dep_rwy_of(a); var pair: String = Airport.RWY[rw].pair
		if a.phase != P.LINED_UP and TakeoffSlots.hurry(a) < 0.0: continue      # its slot is not open yet: somebody else first
		if used.has(pair): continue      # the same strip of concrete from either end
		used[pair] = true
		_depart(a, rw, pics[pair], list)
	return _best(list)

## Who asked first, but a slot that ends soon counts like waiting time.
func _turn_of(a: Aircraft) -> float: return a.request_time - maxf(TakeoffSlots.hurry(a), 0.0) * 480.0

func _dep_rwy_of(a: Aircraft) -> String:
	if Airport.RWY.has(a.assigned_runway): return a.assigned_runway
	return sim.rwy_config.dep[0] if not sim.rwy_config.dep.is_empty() else "27L"

func _no_more_crossings(a: Aircraft) -> bool:
	if a.request == &"CROSS": return false
	for h in a.hold_short:
		if Airport.PAIRS.has(h): return false
	var r: Array = a.taxi_nodes
	for i in r.size() - 1:
		var e: Dictionary = Airport.edges.get(r[i] + ">" + r[i + 1], {})
		if e.get("kind", "") == "cross": return false
	return absf(a.pos.z) < 330.0

func _secs(d_nm: float, a: Aircraft) -> float:
	return maxf(d_nm, 0.0) / maxf(a.gs, 60.0) * 3600.0

## A missed approach that still flies along the runway while a departure from the other one does the same next to it.
func _beside(a: Aircraft) -> bool:
	var rw: String = _state(a).dep_rwy
	if not Airport.RWY.has(rw) or a.asg_heading >= 0.0 and absf(Units.turn(a.asg_heading, Airport.RWY[rw].hdg)) > 12.0: return false
	return sim.aircraft.any(func(o): return not o.is_arrival and (o.phase == P.CLIMB and o.alt() < 5000.0 or o.phase == P.TAKEOFF_ROLL) and Airport.RWY.has(o.assigned_runway) and Airport.RWY[o.assigned_runway].pair != Airport.RWY[rw].pair and Units.dist_nm(o.pos, a.pos) < 4.0)

func _tower_arrival(a: Aircraft, pics: Dictionary, list: Array) -> void:
	var rw := a.approach_runway
	if rw == "" or not available(a): return
	var pair: String = Airport.RWY[rw].pair; var pic: Dictionary = pics[pair]
	var d: float = -Airport.rwy_local(rw, a.pos).x / Units.M_PER_NM
	var t := _secs(d, a)
	if closed.has(pair):
		var to := beside(rw)
		if to != "" and a.checked_in and d > 3.3 and d < 9.0 and sim.wx.is_vmc() and not refused(a, "LAND", 12.0): # lined up with the closed one and the other one in sight
			var q: Dictionary = pics[Airport.RWY[to].pair]
			if (q.lined == null or q.lined.cleared_takeoff) and q.arr.all(func(o): return o[1] == a or absf(o[0] - d) > 3.0):
				list.append(_act(a, [{"t": "LAND", "runway": to}], "Runway %s is closed: over to %s, cleared to land there" % [rw, to], 105.0)); return
		if d < 5.0 and a.alt() < 2400.0: list.append(_act(a, [{"t": "GO_AROUND"}], "The runway is closed: send it around", 100.0))
		return
	# ---- is anything in the way that will not be gone in time?
	var stuck: Aircraft = null
	for o in pic.on:
		if o.phase == P.TAKEOFF_ROLL and o.gs > 60.0: continue
		if o.phase == P.LANDING_ROLL and t > 26.0: continue
		if o in pic.crossing and t > 30.0: continue
		if o.phase == P.LINED_UP and o.cleared_takeoff and t > 55.0: continue
		if o.phase == P.LINED_UP and not o.cleared_takeoff and t > 75.0: continue
		stuck = o
	if stuck != null and t < 24.0 and d > 0.25: list.append(_act(a, [{"t": "GO_AROUND"}], "%s is still on the runway: send it around" % stuck.callsign, 120.0)); return
	if a.cleared_land: return
	if a.emergency == "radio": # no radio: a light is all it can see
		if stuck == null and d < 5.0 and not refused(a, "LIGHT", 12.0): list.append(_act(a, [{"t": "LIGHT", "signal": "steady_green"}], "%s cannot hear us: steady green light, cleared to land" % a.callsign, 110.0))
		return
	var ahead: Aircraft = null; var gap := 99.0
	for x in pic.arr:
		if x[1] != a and x[0] < d and d - x[0] < gap: ahead = x[1]; gap = d - x[0]
	var lined: bool = pic.lined != null and not pic.lined.cleared_takeoff
	if a.checked_in and stuck == null and not lined and d < 9.0 and (ahead == null or gap > 2.4) and not refused(a, "LAND", 8.0):
		list.append(_act(a, [{"t": "LAND", "runway": rw}], "Runway %s is yours to give: clear it to land" % rw if ahead == null else "Number two behind %s: clear it to land" % ahead.callsign, 60.0 + clampf(9.0 - d, 0.0, 9.0) * 5.5))
	elif a.request == &"LANDING" and wait_of(a) > 3.0 and not a.tags.has("told_continue"):
		a.tags.told_continue = true
		list.append(_act(a, [{"t": "CONTINUE"}], "The runway is not free yet: tell it to continue", 42.0))

## May somebody cross this pair now?
func crossing_ok(pic: Dictionary, x: float) -> bool:
	if pic.landing != null or pic.lined != null and pic.lined.cleared_takeoff: return false
	if pic.rolling != null:
		var r: Aircraft = pic.rolling # behind a departure that has already passed the crossing point
		var dirx := Units.dir(r.heading).x
		if (r.pos.x - x) * dirx < 120.0: return false
	for q in pic.arr:
		if q[0] < 3.0 or _secs(q[0], q[1]) < 75.0: return false
	return true

func _crossing(a: Aircraft, pics: Dictionary, list: Array) -> void:
	var pair := "09R/27L"
	for h in a.hold_short:
		if Airport.PAIRS.has(h): pair = h; break
	if refused(a, "CROSS", 6.0) or not ((closed.has(pair) or crossing_ok(pics[pair], a.pos.x)) and _advice("crossing", a, pair)): return
	if not _room_beyond(a, pair): return
	list.append(_act(a, [{"t": "CROSS", "runway": pair}], "Runway %s is quiet: let it cross" % pair, 50.0 + minf(wait_of(a), 80.0) * 0.45))

## Nobody crosses a runway unless there is room to get completely off it on the other side.
func _room_beyond(a: Aircraft, pair: String) -> bool:
	var z0: float = Airport.PAIRS[pair].z; var way := signf(z0 - a.pos.z)
	for o in sim.aircraft:
		if o == a or not o.on_ground or o.phase in [P.PARKED, P.ARRIVED, P.TAKEOFF_ROLL, P.LANDING_ROLL] or absf(o.pos.x - a.pos.x) > 45.0: continue
		var past: float = (o.pos.z - z0) * way
		if past < -35.0:
			if past > (a.pos.z - z0) * way + 10.0: return false       # still in front of it on this side
			continue
		if past > a.perf().len + o.perf().len * 0.5 + 100.0: continue
		if o.gs < 3.0 or o.taxi_nodes.size() <= 1 or Units.dir(o.heading).z * way < -0.5: return false
	return true

## Takeoff, line-up or wait.
func _depart(a: Aircraft, rw: String, pic: Dictionary, list: Array) -> void:
	var pair: String = Airport.RWY[rw].pair
	if closed.has(pair) or refused(a, "TAKEOFF", 5.0) and refused(a, "LUAW", 5.0): return
	var on_rwy: bool = a.phase == P.LINED_UP
	if a.phase != P.HOLD_SHORT and not on_rwy: return
	if asked.has("no_takeoff") and not on_rwy and a.emergency == "": return
	var others: Array = pic.on.filter(func(o): return o != a)
	var crossing_soon := false
	for o in sim.aircraft: # somebody cleared to cross who has not entered yet, or is being told right now
		if o == a or not o.on_ground or o.phase in [P.PARKED, P.ARRIVED]: continue
		if _cross_pending(o, pair) or o.controller == &"TWR" and _busy.get(o.id, -1.0) > sim.time and (o.request == &"CROSS" or o.phase == P.HOLD_SHORT and Airport.RWY[_dep_rwy_of(o)].pair == pair): crossing_soon = true
	var d := 99.0
	if not pic.arr.is_empty(): d = pic.arr[0][0]
	var last: Dictionary = _dep_log.get(pair, {})
	var since: float = sim.time - last.time if not last.is_empty() else 999.0
	var need := _interval(last, a)
	var prev_ok := true
	if not last.is_empty() and sim.aircraft.has(last.ac) and last.ac.controller != &"CTR" and (not last.ac.on_ground or last.ac.phase == P.TAKEOFF_ROLL): # not one that stopped its takeoff
		var p: Aircraft = last.ac
		var gap := Units.dist_h(p.pos, a.pos)
		prev_ok = not p.on_ground and (gap > 4300.0 or gap > 2600.0 and p.gs > 150.0 and p.gs > a.perf().v2 + 5.0)
	for g in pic.go: # a missed approach is climbing out over the departure end
		if Units.dist_h(g.pos, Airport.RWY[rw].end) < 9000.0 and g.alt() < 4500.0: prev_ok = false
	for o in sim.aircraft: # somebody low over the departure end who has just gone around or is coming back in trouble
		if o.is_arrival and not o.on_ground and o.approach_runway == "" and o.alt() < 4500.0 and Units.dist_h(o.pos, Airport.RWY[rw].end) < 9000.0 and _ahead_of(o, rw): prev_ok = false
	var slow := false; var cover: bool = covered(a)
	for o in sim.aircraft: # a slow one still straight ahead
		if o != a and o.phase == P.CLIMB and o.alt() < 5000.0 and Units.dist_h(o.pos, a.pos) < (6500.0 if ApproachGeometry.is_slow(a.type) else 9500.0) and o.gs < 150.0: prev_ok = false; slow = true
	var room: float = 3.0 if on_rwy else 4.6
	var arr_ok: bool = d > room
	if others.is_empty() and prev_ok and cover and not crossing_soon and since > need and arr_ok and _advice("takeoff", a, rw):
		var hdg := -1.0
		var against: bool = not sim.rwy_config.dep.has(rw) and not sim.rwy_config.arr.any(func(r): return Airport.RWY[r].hdg == Airport.RWY[rw].hdg)
		against = against or sim.aircraft.any(func(o): return o.phase == P.FINAL and Airport.RWY.has(o.approach_runway) and absf(Units.turn(Airport.RWY[o.approach_runway].hdg, Airport.RWY[rw].hdg)) > 90.0)
		if against or ApproachGeometry.is_slow(a.type): hdg = fposmod(Airport.RWY[rw].hdg + (50.0 if against else 30.0) * (-1.0 if Airport.RWY[rw].hdg > 180.0 else 1.0), 360.0)     # the runways were turned round while it waited: out of the way of those who now come in on that side
		if hdg < 0.0 and sim.rwy_config.dep.size() > 1: hdg = sim.separation.away_heading(rw)      # both runways send planes out: turn each one away from the other
		list.append(_act(a, [{"t": "TAKEOFF", "runway": rw, "heading": hdg}], "Runway %s is clear and the one ahead is far enough away" % rw, 72.0 + minf(wait_of(a), 60.0) * 0.25))
	elif not on_rwy and cover and not slow and _advice("lineup", a, rw) and pic.lined == null and not crossing_soon and pic.crossing.is_empty() and d > 6.5 and since > 8.0 and since > need - 55.0 and (pic.rolling == null or pic.rolling.gs > 60.0) and pic.landing == null and pic.go.is_empty():
		if _waiting_to_cross() >= 2 and since < need - 20.0: return
		list.append(_act(a, [{"t": "LUAW", "runway": rw}], "It can line up while the one ahead gets away", 47.0 + minf(wait_of(a), 60.0) * 0.1))

## Is this one where a departure from here will fly? Not when it has turned off and moves away to the side, and not when it is on its way round:
## else one plane that waits on the runway sends the next one round, and that one keeps it waiting for the one after.
func _ahead_of(o: Aircraft, rw: String) -> bool:
	var side: float = Airport.rwy_local(rw, o.pos).y
	if absf(side) > 4500.0: return false
	var turned := Units.turn(Airport.RWY[rw].hdg, o.heading)      # to the right is plus, like the side
	return absf(side) < 1200.0 or absf(turned) < 50.0 or signf(turned) != signf(side) or absf(turned) > 175.0

## Enough fire engines on call for its size: without them no crew takes off or lands.
func covered(a: Aircraft) -> bool: return Game.field == null or a.emergency != "" or a.tags.has("engines_wait") or Game.field.fire_cover_ok(a.perf().len)

func _cross_pending(o: Aircraft, pair: String) -> bool:
	var st = _state(o)
	return st != null and st.cross_ok.has(pair) and not o.luaw and not o.cleared_takeoff

## The same runway check that the player's command window shows (separation.gd); true when it is not there.
func _advice(kind: String, a: Aircraft, what: String) -> bool:
	var sep = sim.get("separation")
	if sep == null or not sep.has_method(kind + "_advice"): return true
	return sep.call(kind + "_advice", a, what).ok

func _waiting_to_cross() -> int:
	var n := 0
	for o in sim.aircraft: n += int(o.request == &"CROSS" and o.controller == &"TWR")
	return n

## Seconds between two takeoff clearances.
func _interval(last: Dictionary, a: Aircraft) -> float:
	if last.is_empty(): return 0.0
	var t := 62.0
	if last.wake == "H": t = 122.0
	elif last.wake == "M" and a.wake() == "L": t = 122.0
	if last.type == "C172": t = maxf(t, 100.0)
	elif last.type == "AT76" and a.type != "AT76": t = maxf(t, 85.0)
	return t

func report() -> Dictionary:
	return {"transmissions": sent_count.duplicate()}
