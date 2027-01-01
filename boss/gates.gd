class_name BossGates
extends RefCounted
## The 37 stands the simulation really uses. What is moved here is where the plane goes: planes on their way get their stand from this plan (traffic.gd keeps it free for them).

const P := Aircraft.Phase
const TYPES := {"": ["A320", "A320", "A321", "B738", "E190"], "cargo": ["B763", "B738"]}
const TAXI_S := 300.0
const TURN_S := {1: 1400.0, 2: 1500.0, 3: 1950.0, 4: 3000.0}

var b: BossBrain
var why := {}                            ## aircraft id -> why it is late
var closed_until := {}                   ## stand -> t
var held := {}                           ## visit key -> s still to hold
var _visits: Array = []
var _n := 0
var _tows: Array = []
var moves := 0                           ## how many planes the boss has sent to another stand

func _init(brain: BossBrain) -> void: b = brain; Bus.aircraft_added.connect(_added)
func release() -> void: Bus.aircraft_added.disconnect(_added)

## Planes that are still far away: Center has told us what comes, so they can have a stand already
func plan() -> void:
	var tr := b.w.tr; if tr == null: return
	for p in tr.pending:
		if p.has("key") or p.slot > Sim.time + 2700.0: continue
		_n += 1; p.key = "in%d" % _n; var o: Dictionary = p.opts
		if o.get("ga", false): continue
		if not o.has("type"):
			var al: Dictionary = tr.plans.pick_airline(o.get("cargo", false), o.get("sizes", [])); if al.is_empty(): continue
			o.airline = al.get("icao", al.get("code", "")); o.type = tr.plans.pick_type(al, o.get("sizes", [])); if o.airline == "": o.erase("airline")
		var s: String = _stand_for(o.type, o.get("cargo", false), p.slot + TAXI_S); if s != "": p.stand = s
func _stand_for(type: String, cargo: bool, t0: float) -> String:
	var bad := _visits.filter(func(v): return v.t1 > t0 - 240.0 and v.t0 < t0 + 1500.0).map(func(v): return v.stand)
	if b.w.f != null: for s in Airport.stands: if not b.w.f.stand_ok(s): bad.append(s)
	var some := bad + LongStay.stands(); for s in Airport.stands: if not some.has(s) and b.rng.randf() < 0.5: some.append(s)
	var r := Airport.find_stand(type, some, cargo); if r == "": r = Airport.find_stand(type, bad + LongStay.stands(), cargo)
	return r if r != "" else Airport.find_stand(type, bad, cargo)
func _added(ac: Aircraft) -> void:
	if b == null or b.w.tr == null or not ac.is_arrival: return
	for p in b.w.tr.pending: if p.get("stand", "") != "" and p.fix == ac.fix and absf(p.slot - ac.sched_time) < 0.01: ac.stand = p.stand; ac.tags.boss_key = p.key; return

func refresh() -> void:
	_visits.clear(); var n := Sim.time
	for a: Aircraft in Sim.aircraft:
		if a.stand == "": continue
		var late: float
		if a.phase == P.PARKED or a.phase == P.PUSHBACK:
			late = maxf(0.0, n - a.sched_time); var ready := clampf(1.0 - (a.sched_time - n) / 1500.0, 0.0, 1.0); var h := []; if why.has(a.id): h.append(why[a.id])
			_visits.append(_v("ac%d" % a.id, a, a.callsign, a.type, a.airline, a.pax, "departure", a.stand, n - 600.0, maxf(a.sched_time, n + 60.0), late, "leaving" if a.phase == P.PUSHBACK else "here", ready, h))
		elif a.is_arrival and a.phase != P.CRASHED and a.phase != P.ARRIVED:
			var eta := n + (120.0 if a.on_ground else maxf(TAXI_S * 0.5, a.sched_time - n + TAXI_S)); _visits.append(_v("ac%d" % a.id, a, a.callsign, a.type, a.airline, a.pax, "arrival", a.stand, eta, eta + TURN_S[int(a.perf().size)], maxf(0.0, n - a.sched_time), "landed" if a.on_ground else "inbound", 0.0, []))
		elif a.phase == P.ARRIVED: _visits.append(_v("ac%d" % a.id, a, a.callsign, a.type, a.airline, a.pax, "arrival", a.stand, n - 60.0, n + TURN_S[int(a.perf().size)], 0.0, "here", 0.1, []))
	if b.w.tr != null: for p in b.w.tr.pending: if p.get("stand", "") != "" : _visits.append(_v(p.key, null, "Flight from the %s" % {"MOSSI": "north-west", "WINDR": "north-east", "KELPP": "south-east", "HARBR": "south-west"}.get(p.fix, "west"), p.opts.get("type", "A320"), p.opts.get("airline", ""), 0, "arrival", p.stand, p.slot + TAXI_S, p.slot + TAXI_S + TURN_S[int(AircraftTypes.get_type(p.opts.get("type", "A320")).size)], 0.0, "planned", 0.0, []))
	for i in _visits.size(): for j in range(i + 1, _visits.size()):
		var x: Dictionary = _visits[i]; var y: Dictionary = _visits[j]; if x.stand == y.stand and x.t0 < y.t1 and y.t0 < x.t1: x.clash = y.key; y.clash = x.key
	b.touch("gates")
func _v(key: String, a: Aircraft, cs: String, type: String, al: String, people: int, kind: String, stand: String, t0: float, t1: float, late: float, state: String, ready: float, holds: Array) -> Dictionary:
	var d := "none"; if a != null and b.w.f != null: var q: Dictionary = b.w.f.deicing; d = "now" if q.busy.has(a.id) else ("queued" if a.id in q.queue else ("done" if b.w.f.treated.has(a.id) else ("needed" if kind == "departure" and b.w.f.needs_deicing() else "none")))
	return {"key": key, "callsign": cs, "ac_id": a.id if a != null else 0, "type": type, "size": int(AircraftTypes.get_type(type).size), "airline": al, "airline_name": FlightPlans.airline(al).get("name", "") if al != "" else "Private", "people": people, "kind": kind, "stand": stand, "t0": t0, "t1": t1, "planned0": t0 - late, "planned1": t1 - late, "late_s": late, "state": state, "ready": ready, "holds": holds, "clash": "", "tow": {}, "deice": d, "connection": ""}

# ------------------------------------------------------------------ questions
func visit(key: String) -> Dictionary:
	for v in _visits: if v.key == key: return v
	return {}
## One walk through the visits and the troubles for all stands: asking all of them for every stand was the dearest thing on the Gates page.
func rows(kind := "", only := "") -> Array:
	var o := []; var by := {}; var trouble := {}
	for v in _visits: if only == "" or v.stand == only: (by.get_or_add(v.stand, []) as Array).append(v)
	for i in b.incidents.list: if not trouble.has(i.ref.stand): trouble[i.ref.stand] = i.id
	for s in ([only] if only != "" and Airport.stands.has(only) else [] if only != "" else Airport.stands):
		var q: Dictionary = Airport.stands[s]; var is_gate: bool = q.kind == "gate"
		if kind != "" and not (kind == "terminal" and is_gate or kind == q.kind): continue
		var vs: Array = by.get(s, []); if vs.size() > 1: vs.sort_custom(func(l, r): return l.t0 < r.t0)
		var now := false; for v in vs: if v.t0 <= Sim.time: now = true; break
		o.append({"id": s, "name": "%s %s" % ["Gate" if is_gate else "Stand", s], "kind": q.kind, "size": int(q.size), "closed": b.w.f.stands[s].closed if b.w.f != null and b.w.f.stands.has(s) else "", "bridge": "" if not is_gate else ("stuck" if b.w.f != null and b.w.f.faults.has("bridge_" + s) else "ok"), "visits": vs, "free_until": (vs[0].t0 if not vs.is_empty() else INF) if not now else Sim.time, "incident": trouble.get(s, 0)})
	return o
func clashes(minutes := 60) -> Array:
	var o := []; for v in _visits: if v.clash != "" and v.t0 < Sim.time + minutes * 60.0: var q := visit(v.clash); if not q.is_empty() and v.t0 <= q.t0 and v.key != q.key and not o.any(func(c): return c.a == q.key): o.append({"a": v.key, "b": q.key, "stand": v.stand, "t": q.t0, "gap_s": q.t0 - v.t1})
	return o
func can_use(key: String, stand: String) -> Dictionary:
	var v := visit(key); if v.is_empty() or not Airport.stands.has(stand): return {"ok": false, "why": "I don't know that plane", "late_s": 0.0, "walk_min": 0}
	var q: Dictionary = Airport.stands[stand]; var walk := int(absf(q.x - Airport.stands.get(v.stand, q).x) / 80.0); var w := ""; var late := 0.0
	if int(q.size) < v.size: w = "It is too wide for this one"
	elif b.w.f != null and not b.w.f.stand_ok(stand): w = "Closed: %s" % b.w.f.stands[stand].closed if b.w.f.stands[stand].closed != "" else "Its bridge is stuck"
	for o in _visits: if o.stand == stand and o.key != key and o.t0 < v.t1 and v.t0 < o.t1: late = maxf(late, o.t1 - v.t0); if late > 900.0: w = "%s is there" % o.callsign
	return {"ok": w == "", "why": w, "late_s": late, "walk_min": walk}
func best(key: String, n := 3) -> Array:
	var v := visit(key); var o := []; if v.is_empty(): return o
	for s in Airport.stands: if s != v.stand: var c := can_use(key, s); if c.ok: o.append({"stand": s, "score": 100.0 - c.walk_min * 4.0 - c.late_s / 20.0 - (14.0 if Airport.stands[s].kind != "gate" else 0.0) - 5.0 * absi(int(Airport.stands[s].size) - v.size), "note": "%s%s" % ["Same pier" if c.walk_min < 2 else "%d minutes to walk" % c.walk_min, ", by bus" if Airport.stands[s].kind == "remote" else ""]})
	o.sort_custom(func(l, r): return l.score > r.score); return o.slice(0, n)
func deicing() -> Dictionary:
	var a := b.w.f; if a == null: return {"needed": false, "order": [], "working": [], "fluid_l": 0.0, "minutes_each": 4}
	return {"needed": a.needs_deicing(), "order": a.deicing.queue.map(func(i): return "ac%d" % i), "working": a.deicing.busy.keys().map(func(i): return "ac%d" % i), "fluid_l": a.deicing.fluid_l, "minutes_each": 4}
func free_stands(kind := "terminal") -> Dictionary:
	var k := "gate" if kind == "terminal" else kind; var all := Airport.stands.keys().filter(func(s): return Airport.stands[s].kind == k); var t: Array = b.w.tr.taken_stands() if b.w.tr != null else []
	return {"free": all.filter(func(s): return not t.has(s) and LongStay.on(s).is_empty() and (b.w.f == null or b.w.f.stand_ok(s))).size(), "of": all.size()}

# ------------------------------------------------------------------ orders
func move(key: String, stand: String, sure := false) -> Dictionary:
	var v := visit(key); var c := can_use(key, stand); if v.is_empty(): return b.no(c.why + ".")
	if not c.ok: return b.no(c.why + ".", "ramp")
	if c.late_s > 0.0 and not sure: return b.ask_sure("Then it has to wait about %s for the other one. Are you sure?" % b.span(c.late_s), "ramp")
	if v.state == "here" or v.state == "leaving": return tow(key, stand, sure)
	var more := BossAirlines.walk(stand) - BossAirlines.walk(v.stand) if v.stand != "" and Airport.stands[stand].kind == "gate" else 0
	if v.ac_id != 0: var a: Aircraft = Sim.by_id(v.ac_id); a.stand = stand
	else: for p in b.w.tr.pending: if p.get("key", "") == key: p.stand = stand
	if b.w.f != null and Airport.stands[stand].kind == "remote": b.day.spend(0.4, "Buses")
	moves += 1; refresh(); b.incidents.list.filter(func(i): return i.kind == "gate_blocked" and i.ref.get("waiting", 0) == v.ac_id and v.ac_id != 0).map(func(i): b.incidents._close(i, "Another gate"))
	return b.yes("%s goes to %s%s." % [v.callsign, "gate " + stand if Airport.stands[stand].kind == "gate" else "stand " + stand, ". That's %s minutes more to walk" % BossPanel.number(more) if more > 1 else ""], "ramp")
const TOW := "A plane is being towed here"
func tow(key: String, stand: String, sure := false) -> Dictionary:
	var v := visit(key); if v.is_empty() or v.ac_id == 0: return b.no("There is nothing to tow yet.")
	var c := can_use(key, stand); if not c.ok: return b.no(c.why + ".", "tug")
	var x: Dictionary = b.staff.p.tug; if (not x.task.is_empty() or x.then.is_valid() or x.doing.begins_with("towing")) and not sure: return b.ask_sure("We're in the middle of something. Should we drop it?", "tug")
	if not x.task.is_empty(): b.incidents.drop_task(x.task)
	for t: Dictionary in _tows.duplicate(): _tows.erase(t); b.w.close_stand(t.stand, "")            # what they leave stays where it is
	var q := {"id": v.ac_id, "stand": stand, "t": INF, "doing": "going to tow %s" % v.callsign}     # booked at once: the stand waits for it, and only as long as somebody is on the way
	var s := b.staff.go("tug", "stand:" + v.stand, func(): q.t = b.time + 150.0; x.state = "work"; x.doing = "towing %s" % v.callsign, q.doing); _tows.append(q)
	moves += 1; b.w.close_stand(stand, TOW); return b.yes("%s All in all %s." % [b.voice.of("tug", "go", b.up(b.span(s))), b.span(s + 150.0)], "tug")
func hurry(key: String, _sure := false) -> Dictionary:
	var a: Aircraft = _ac(key); if a == null or a.phase != P.PARKED: return b.no("It isn't boarding.", "ramp")
	a.sched_time = minf(a.sched_time, Sim.time + 150.0); a.tags.call_at = minf(a.tags.get("call_at", INF), Sim.time + 5.0); b.day.hit("people", 0.8, "%s left without some of its bags" % a.callsign); if b.ramp != null: b.ramp.shut_doors(a.id)
	return b.yes("Doors close in two minutes. Some bags stay here.", "ramp")
func hold(key: String, minutes := 5, _sure := false) -> Dictionary:
	var a: Aircraft = _ac(key); if a == null or a.phase != P.PARKED: return b.no("It isn't here.", "ramp")
	b.w.delay(a, minutes * 60.0); why[a.id] = "Waits for passengers"; b.day.good("people", 0.6, "%s waited for its passengers" % a.callsign); return b.yes("OK, it'll wait %d minutes." % minutes, "ramp")
func close(stand: String, minutes := 0, reason := "The boss closed it", _sure := false) -> Dictionary:
	if not Airport.stands.has(stand): return b.no("Which one?")
	b.w.close_stand(stand, reason if reason != "" else "Closed"); if minutes > 0: closed_until[stand] = b.time + minutes * 60.0
	return b.yes("%s is closed." % place(stand), "ramp")
func open(stand: String, _sure := false) -> Dictionary: b.w.close_stand(stand, ""); closed_until.erase(stand); return b.yes("%s is open again." % place(stand), "ramp")
static func place(stand: String) -> String: return ("Gate " if Airport.stands[stand].kind == "gate" else "Stand ") + stand
func deice_first(key: String, _sure := false) -> Dictionary:
	var a: Aircraft = _ac(key); if a == null or b.w.f == null: return b.no("It isn't here.", "snow")
	b.w.f.deicing.queue.erase(a.id); b.w.f.deicing.queue.push_front(a.id); return b.yes("%s is next." % a.callsign, "snow")
func _ac(key: String) -> Aircraft: return Sim.by_id(int(key.trim_prefix("ac"))) if key.begins_with("ac") else null

# ------------------------------------------------------------------ time
func tick(_dt: float) -> void:
	for s in closed_until.keys(): if b.time > closed_until[s]: open(s)
	for t in _tows.duplicate(): if t.t == INF and b.staff.p.tug.doing != t.doing: _tows.erase(t); b.w.close_stand(t.stand, "")      # they were sent somewhere else
	for t in _tows.duplicate(): if b.time > t.t:
		_tows.erase(t); b.w.close_stand(t.stand, ""); var a: Aircraft = Sim.by_id(t.id); var x: Dictionary = b.staff.p.tug; if x.task.is_empty(): x.state = "free"; x.doing = ""; x.since = b.time
		if a != null and a.phase == P.PARKED: a.stand = t.stand; a.pos = Airport.stand_pos(t.stand, a.type); b.happened("tow", "%s stands at %s now" % [a.callsign, t.stand], "stand:" + t.stand, "good")
	for a: Aircraft in Sim.aircraft:       # one has landed and somebody still stands on its gate
		if not a.is_arrival or not a.on_ground or a.stand == "" or a.phase == P.ARRIVED or a.phase == P.CRASHED or a.tags.has("boss_wait"): continue
		var o := b.w.at_stand(a.stand); if o != null and o != a: a.tags.boss_wait = true; if b.incidents.can("gate_blocked"): b.incidents.start("gate_blocked", {"stand": a.stand, "callsign": o.callsign, "ac_id": o.id, "waiting": a.id, "waiting_cs": a.callsign})
func clear_stand(i: Dictionary) -> void:
	var a: Aircraft = Sim.by_id(i.ref.ac_id); if a == null or a.phase != P.PARKED: return
	var c := best("ac%d" % a.id, 1); if not c.is_empty(): a.stand = c[0].stand; a.pos = Airport.stand_pos(a.stand, a.type)
func send_elsewhere(i: Dictionary) -> void:
	var a: Aircraft = Sim.by_id(int(i.ref.get("waiting", 0))); if a == null: return
	var c := best("ac%d" % a.id, 1)
	if not c.is_empty(): a.stand = c[0].stand
	elif b.w.tr != null: b.w.tr.reassign_stand(a)
