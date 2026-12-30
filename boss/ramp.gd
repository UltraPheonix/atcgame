class_name BossRamp
extends RefCounted
## What a plane needs before it can leave, and the few people who can give it: four fuel trucks, five baggage teams, three cleaning teams for the whole airport.
## A plane is ready when it is fuelled, loaded, cleaned and boarded (nobody boards before it is clean). Whoever leaves first is served first, unless the boss says otherwise.
## Nothing here follows a script: one slow pump, a dead battery in a truck or a storm, and planes stay at their gates, so the next ones have nowhere to go.
##   ramp.info("ac12")   what is done and what is missing;  ramp.crews   who is where;  ramp.first("ac12"), ramp.more("fuel")   what the boss can do

const P := Aircraft.Phase
## kind: [name of many, how many, name of one, what a plane waits for, how fast they drive m/s]
const KINDS := {"fuel": ["Fuel trucks", 4, "Fuel truck", "fuel", 7.0], "bags": ["Baggage teams", 5, "Baggage team", "its bags", 5.5], "clean": ["Cleaners", 3, "Cleaning team", "the cleaners", 5.0]}
const JOBS := ["fuel", "bags", "clean", "board"]
const NAMES := {"fuel": "Fuel", "bags": "Bags", "clean": "Cleaning", "board": "Boarding"}
const NEED := {"fuel": [140.0, 200.0, 290.0, 460.0], "bags": [180.0, 250.0, 330.0, 520.0], "clean": [110.0, 150.0, 220.0, 360.0], "board": [180.0, 270.0, 330.0, 480.0]}      ## s, by the size of the plane
const START := 1500.0                    ## s before it leaves the work on a plane begins

var b: BossBrain
var turns := {}                          ## id of the plane -> {id, cs, jobs: {name: {need, left, state "waits" "way" "work" "done", crew}}, late, first, hitch}
var crews: Array = []                    ## {id, kind, n, state "free" "way" "work" "down" "coming", ac, x, left, until, v (the car one sees)}
var order: Array = []                    ## planes the boss wants served first
var asked_first := 0
var _stopped := false
var _minute := 60.0

func _init(brain: BossBrain) -> void:
	b = brain; for k: String in KINDS: for n in int(KINDS[k][1]): _crew(k, n + 1)
func _crew(kind: String, n: int) -> Dictionary:
	var c := {"id": "%s%d" % [kind, n], "kind": kind, "n": n, "state": "free", "ac": 0, "x": b.rng.randf_range(-300.0, 300.0), "left": 0.0, "until": 0.0, "v": {}}; crews.append(c); return c
func release() -> void:
	var v: Object = _cars(); if v != null: v.led = false
	for c: Dictionary in crews: c.v = {}
func _cars() -> Object: var v: Variant = Sim.modules.get("vehicles") if b.with_cars else null; return v if v is Object and "led" in v else null

# ------------------------------------------------------------------ questions
func turn_of(key: String) -> Dictionary: return turns.get(int(key.trim_prefix("ac")), {}) if key.begins_with("ac") else {}
func of_kind(kind: String) -> Array: return crews.filter(func(c: Dictionary) -> bool: return c.kind == kind)
func crew_name(c: Dictionary) -> String: return "%s %d" % [KINDS[c.kind][2], c.n]
## {kind, name, all, busy, down, waiting: planes that wait for one}
func crew_state(kind: String) -> Dictionary:
	var l := of_kind(kind); var wait := 0; for t: Dictionary in turns.values(): if t.jobs[kind].state == "waits": wait += 1
	return {"kind": kind, "name": KINDS[kind][0], "all": l.filter(func(c: Dictionary) -> bool: return c.state != "coming").size(), "busy": l.filter(func(c: Dictionary) -> bool: return c.state in ["way", "work"]).size(), "down": l.filter(func(c: Dictionary) -> bool: return c.state == "down").size(), "coming": l.filter(func(c: Dictionary) -> bool: return c.state == "coming").size(), "waiting": wait}
## Why nobody works outside just now, "" = they do
func stopped() -> String: return "Lightning, nobody works outside" if Sim.wx.thunder and _stopped else ""
## Seconds until it is ready to leave, as far as one can say now
func ready_in(t: Dictionary) -> float:
	var q := func(k: String) -> float:
		var j: Dictionary = t.jobs[k]; if j.state == "done": return 0.0
		var wait := 0.0; if j.state == "waits" and k != "board": wait = 90.0 + 60.0 * _before(t, k)
		return j.left / maxf(0.15, _pace(k, t)) + wait
	return maxf(maxf(q.call("fuel"), q.call("bags")), q.call("clean") + q.call("board"))
func _before(t: Dictionary, k: String) -> int: return _queue(k).find(t)
## The one thing the plane waits for now
func missing(t: Dictionary) -> String:
	var worst := ""; var s := 0.0
	for k: String in JOBS: var j: Dictionary = t.jobs[k]; if j.state != "done" and (k != "board" or t.jobs.clean.state == "done"): var v: float = j.left + (240.0 if j.state == "waits" else 0.0); if v > s: s = v; worst = k
	return worst
## [[name, word, share done, minutes left], ...] for the glass
func info(key: String) -> Array:
	var t := turn_of(key); if t.is_empty(): return []
	return JOBS.map(func(k: String) -> Array:
		var j: Dictionary = t.jobs[k]; var c := _crew_of(j)
		var word: String = {"done": "done", "waits": "nobody yet" if k != "board" else ("after the cleaners" if t.jobs.clean.state != "done" else "not yet"), "way": "on the way", "work": BossBrain.mins(j.left / maxf(0.15, _pace(k, t)))}[j.state]
		if j.state == "work" and stopped() != "" and k in ["fuel", "bags"]: word = "stopped"
		return [NAMES[k], word, 1.0 - j.left / j.need, j.left, j.state, crew_name(c) if not c.is_empty() else ""])
func _crew_of(j: Dictionary) -> Dictionary:
	for c: Dictionary in crews: if c.id == j.crew: return c
	return {}

# ------------------------------------------------------------------ what the boss can do
## This one before all others. The next team that gets free goes there, and one that is only on its way turns round
func first(key: String) -> Dictionary:
	var t := turn_of(key); if t.is_empty(): return b.no("There's nothing to do on that one now.", "ramp")
	if missing(t) == "": return b.no("%s is ready. It's only waiting for the tower." % t.cs, "ramp")
	order.erase(t.id); order.push_front(t.id); t.first = true; asked_first += 1; if order.size() > 3: order.pop_back()
	var loses := ""
	for k: String in KINDS:
		if t.jobs[k].state != "waits" or crews.any(func(c: Dictionary) -> bool: return c.kind == k and c.state == "free"): continue
		var far: Array = crews.filter(func(c: Dictionary) -> bool: return c.kind == k and c.state == "way" and not c.ac in order); if far.is_empty(): continue
		var c: Dictionary = far[0]; var o: Dictionary = turns.get(c.ac, {}); if not o.is_empty(): o.jobs[k].state = "waits"; o.jobs[k].crew = ""; loses = o.cs
		_go(c, t)
	_give(); b.touch("gates")
	return b.yes(["%s goes first.%s", "OK, everybody to %s.%s", "Right. %s first.%s"][b.rng.randi() % 3] % [t.cs, " %s has to wait then." % loses if loses != "" else ""], "ramp")
## People from home: they cost money and take a while
func more(kind: String, sure := false) -> Dictionary:
	if of_kind(kind).size() >= int(KINDS[kind][1]) + 2: return b.no("There's nobody left I could call in.", "ramp")
	if not sure: return b.ask_sure("One more costs two thousand, and it takes ten minutes or so. Shall I call them?", "ramp")
	var c := _crew(kind, of_kind(kind).size() + 1); c.state = "coming"; c.until = b.time + b.rng.randf_range(480.0, 840.0); b.day.spend(2.0, KINDS[kind][2]); b.touch("gates"); return b.yes("They're getting in the car. Ten minutes, maybe a bit more.", "ramp")
## The doors close: what is not on board yet stays here
func shut_doors(id: int) -> void:
	var t: Dictionary = turns.get(id, {}); if t.is_empty(): return
	for k: String in ["bags", "clean", "board"]: if t.jobs[k].state != "done": _done(t, k)

# ------------------------------------------------------------------ time
func tick(dt: float) -> void:
	var cars: Object = _cars(); if cars != null and not cars.led: cars.led = true
	_weather(); _planes(); _move(dt); _give(); _board(dt); _late(dt)
	_minute -= dt; if _minute <= 0.0: _minute = 60.0; _breaks()
func _weather() -> void:
	if Sim.wx.thunder and not _stopped:
		_stopped = true; if not turns.is_empty() and b.reports("ramp", ""): b.say("ramp", "Lightning close by. I'm taking everybody off the ramp until it has passed.", "radio"); b.happened("ramp", "Nobody works on the ramp: lightning", "terminal", "warn")
	elif not Sim.wx.thunder and _stopped:
		_stopped = false; if not turns.is_empty() and b.reports("ramp", ""): b.say("ramp", "Lightning's gone. We're going back out.", "radio")
func _planes() -> void:
	var here := {}
	for a: Aircraft in Sim.aircraft:
		if a.phase != P.PARKED or a.is_arrival or a.airline == "" or a.request == &"PUSH" or a.stand == "" or Airport.stands.get(a.stand, {}).get("kind", "ga") == "ga": continue
		here[a.id] = true; if not turns.has(a.id) and a.sched_time - Sim.time < START: _begin(a)
	for id: int in turns.keys():
		if here.has(id): continue
		for c: Dictionary in crews: if c.ac == id: _free(c)
		turns.erase(id); order.erase(id); b.gates.why.erase(id)
func _begin(a: Aircraft) -> void:
	var s := clampi(int(a.perf().size) - 1, 0, 3); var t := {"id": a.id, "cs": a.callsign, "jobs": {}, "late": 0.0, "first": false, "hitch": b.rng.randf() < 0.20, "told": false}; var due := a.sched_time - Sim.time
	for k: String in JOBS:
		var need: float = NEED[k][s] * b.rng.randf_range(0.82, 1.22); t.jobs[k] = {"need": need, "left": need, "state": "waits", "crew": ""}
	if b.rng.randf() < 0.18: t.jobs.fuel.left = 0.0                         # has enough on board from the last airport
	# met on the way: as much is done as should be done by now
	var share := clampf(1.0 - (due - 60.0) / 900.0, 0.0, 1.0); if share > 0.0: for k: String in JOBS: t.jobs[k].left = maxf(0.0, t.jobs[k].need * (1.0 - share * b.rng.randf_range(1.05, 1.5)))
	if a.has_clearance and due < 90.0: for k: String in JOBS: t.jobs[k].left = 0.0
	turns[a.id] = t; for k: String in JOBS: if t.jobs[k].left <= 0.0: t.jobs[k].state = "done"
func _pace(k: String, _t: Dictionary) -> float:
	var f := b.w.f; if k in ["fuel", "bags"] and _stopped: return 0.0
	var wet := 0.88 if Sim.wx.precip != "none" else 1.0
	match k:
		"fuel": return (f.fuel_flow() if f != null else 1.0) * wet
		"bags": return (0.30 + 0.70 * f.bags_flow() if f != null else 1.0) * wet
		"board": return 0.0 if f != null and f.faults.has("bridge_" + _stand(_t.id)) else (0.8 if Airport.stands.get(_stand(_t.id), {}).get("kind", "") == "remote" else 1.0)
	return 1.0
func _stand(id: int) -> String: var a: Aircraft = Sim.by_id(id); return a.stand if a != null else ""
func _x(id: int) -> float: return float(Airport.stands.get(_stand(id), {}).get("x", 0.0))
func _queue(k: String) -> Array:
	var l := turns.values().filter(func(t: Dictionary) -> bool: return t.jobs[k].state == "waits")
	l.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		var i := order.find(p.id); var j := order.find(q.id); if i != j: return (i if i >= 0 else 99) < (j if j >= 0 else 99)
		var m: Aircraft = Sim.by_id(p.id); var n: Aircraft = Sim.by_id(q.id); return m != null and n != null and m.sched_time < n.sched_time)
	return l
## Whoever is free goes to the plane that has to leave first
func _give() -> void:
	for k: String in KINDS:
		if k != "clean" and _stopped: continue
		var free := crews.filter(func(c: Dictionary) -> bool: return c.kind == k and c.state == "free"); if free.is_empty(): continue
		for t: Dictionary in _queue(k):
			if free.is_empty(): break
			var x := _x(t.id); var best: Dictionary = free[0]; for c: Dictionary in free: if absf(c.x - x) < absf(best.x - x): best = c
			free.erase(best); _go(best, t)
func _go(c: Dictionary, t: Dictionary) -> void:
	var x := _x(t.id); c.state = "way"; c.ac = t.id; c.left = 25.0 + absf(c.x - x) / KINDS[c.kind][4]; c.x = x; t.jobs[c.kind].state = "way"; t.jobs[c.kind].crew = c.id
	var cars: Object = _cars(); var a: Aircraft = Sim.by_id(t.id); if cars == null or a == null or c.kind == "clean": return
	if c.v.is_empty() or c.v.ac_id != 0 and c.v.ac_id != c.ac and c.v.state != "service": c.v = cars.bring("baggage" if c.kind == "bags" else c.kind, a)
	else: cars.send_on(c.v, a)
	if not c.v.is_empty(): c.left = 240.0                                   # as long as one sees it drive
func _free(c: Dictionary) -> void: c.state = "free"; c.ac = 0; var cars: Object = _cars(); if cars != null and not c.v.is_empty(): cars.done_with(c.v)
func _move(dt: float) -> void:
	for c: Dictionary in crews:
		match c.state:
			"way":
				c.left -= dt; var t: Dictionary = turns.get(c.ac, {}); if t.is_empty(): _free(c); continue
				if c.left <= 0.0 or not c.v.is_empty() and c.v.state == "service": c.state = "work"; t.jobs[c.kind].state = "work"; if not c.v.is_empty(): c.v.t = 1e9
			"work":
				var t: Dictionary = turns.get(c.ac, {}); if t.is_empty(): _free(c); continue
				var j: Dictionary = t.jobs[c.kind]; j.left -= dt * _pace(c.kind, t); if t.hitch and j.left < j.need * 0.45: _hitch(t, c)
				if j.left <= 0.0: _done(t, c.kind)
			"down", "coming":
				if b.time > c.until:
					if b.reports("ramp", ""): b.say("ramp", "%s is %s." % [crew_name(c), "running again" if c.state == "down" else "here"], "radio")
					c.state = "free"
func _done(t: Dictionary, k: String) -> void:
	var j: Dictionary = t.jobs[k]; j.left = 0.0; j.state = "done"; for c: Dictionary in crews: if c.id == j.crew and c.ac == t.id: _free(c)
	j.crew = ""; b.touch("gates")
## One plane in five has a small trouble of its own
func _hitch(t: Dictionary, c: Dictionary) -> void:
	t.hitch = false; var j: Dictionary = t.jobs[c.kind]; var s := ""
	match c.kind:
		"bags": j.left += 130.0; j.need += 130.0; s = ["%s: one passenger hasn't turned up, so his bag has to come off again.", "%s: we've loaded a container that belongs on another flight. It has to come out again."][b.rng.randi() % 2]
		"fuel": j.left += 80.0; j.need += 80.0; s = "%s: the pilots want more fuel than planned, for the weather."
		"clean": j.left += 100.0; j.need += 100.0; s = "%s: somebody was sick in there. It'll take the cleaners a bit longer."
	if b.reports("ramp", "") and b.rng.randf() < 0.6: b.say("ramp", s % t.cs, "radio")
func _board(dt: float) -> void:
	for t: Dictionary in turns.values():
		var j: Dictionary = t.jobs.board; if j.state == "done" or t.jobs.clean.state != "done": continue
		var a: Aircraft = Sim.by_id(t.id); if a == null or a.sched_time - Sim.time > j.left + 240.0 and not t.first: continue       # nobody sits in there half an hour too early
		j.state = "work"; j.left -= dt * _pace("board", t); if j.left <= 0.0: _done(t, "board")
## A plane that is not ready stays, and everything behind it moves too
func _late(dt: float) -> void:
	for t: Dictionary in turns.values():
		var a: Aircraft = Sim.by_id(t.id); if a == null: continue
		var k := missing(t); if k == "": b.gates.why.erase(t.id) if t.late > 0.0 and str(b.gates.why.get(t.id, "")).begins_with("Waits for") else null; continue
		if a.sched_time - Sim.time > ready_in(t) or a.sched_time - Sim.time > 240.0: continue
		a.sched_time += dt; var st: Variant = Sim.state_of(a) if Sim.has_method("state_of") else null; if st != null and st.ready_t > 0.0: st.ready_t += dt
		if a.request == &"" and not a.has_clearance: a.tags.call_at = maxf(a.tags.get("call_at", 0.0), Sim.time) + dt * 0.5
		t.late += dt; b.gates.why[t.id] = "Waits for %s" % (KINDS[k][3] if KINDS.has(k) else "the last people")
## Trucks are machines too
func _breaks() -> void:
	for k: String in KINDS:
		if k == "clean" or b.rng.randf() > 0.016 * b.lv.speed: continue
		var l := crews.filter(func(c: Dictionary) -> bool: return c.kind == k and c.state in ["work", "free"]); if l.size() < 2 or crews.any(func(c: Dictionary) -> bool: return c.kind == k and c.state == "down"): continue
		var c: Dictionary = l[b.rng.randi() % l.size()]; var t: Dictionary = turns.get(c.ac, {}); if not t.is_empty() and t.jobs[k].crew == c.id: t.jobs[k].state = "waits"; t.jobs[k].crew = ""
		_free(c); c.state = "down"; c.until = b.time + b.rng.randf_range(420.0, 1000.0)
		if b.reports("ramp", ""): b.say("ramp", (["%s won't start. We're looking at it.", "%s has a flat tyre. That leaves us one short for a while.", "%s is leaking oil. I'm taking it out."][b.rng.randi() % 3]) % crew_name(c), "radio"); b.happened("ramp", "%s is out of order" % crew_name(c), "terminal", "warn")
