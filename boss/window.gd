class_name BossWindow
extends RefCounted
## Work that needs a window of time. While somebody works on a machine it is really gone: the switch is off, the pump is out, the runway is closed in the simulation, and what it did somebody else has to carry.
## At the end it is really there again, and in good order. Every fourth job takes longer than promised, and one can call them back: then it is there again after a few minutes, but nothing is better than before.
##   blocked(machine)                  "" or why it cannot be taken away now: never the last one of two, never what everybody needs this minute
##   plan(machine, t0, minutes, who)   the job {id, machine, name, who, t0, t1, state "planned" "open" "closing" "done" "off", price, ...}
##   call_back(id)                     they put it together again: 2 to 4 minutes
##   tick(dt)                          gives back what happened: [{id, what "opened"|"waits"|"longer"|"back", text}]
## Plain data with times. boss/upkeep.gd opens and closes its services with the last three functions (take_for, more, give_back): there the work of whoever does it is the clock, and not a time of its own.

const LONGER := 0.25                     ## how many jobs take longer
const EXTRA := [0.3, 0.7]                ## by how much
const BACK := [120.0, 240.0]             ## s to put it together again
const HOT := 33.0                        ## the server hall must not be warmer than this when its cooling is taken away
## Why it takes longer. Nobody knew before. First what goes with the machine, else "": what goes with every one
const MORE := {"card": ["One card won't start.", "Everything came up and went down again. Once more from the beginning."], "relay": ["One relay sticks.", "There's a burnt wire behind it."], "seal": ["One bolt has rusted in.", "The new seal leaks. It has to come out again."], "filter": ["One bolt has rusted in.", "There's more dirt behind the filter than in it."],
	"lamp": ["There's water in one of the lamps.", "One cable is chewed through. Rabbits, I think."], "runway": ["There's a crack in it that has to be filled first.", "There's more rubber on it than it looked."], "motor": ["The new motor doesn't fit. It has to be filed down.", "One bolt has rusted in."], "": ["It's worse inside than it looked.", "The last one who was in there has put it together wrong."]}

var b: BossBrain
var jobs: Array = []
var _id := 1
var _again := false                      ## laid out from paper: take everything away once more, when the machines are there

func _init(brain: BossBrain) -> void: b = brain
func job(id: int) -> Dictionary:
	for j: Dictionary in jobs: if j.id == id: return j
	return {}
func open() -> Array: return jobs.filter(func(j: Dictionary) -> bool: return j.state in ["open", "closing"])
func out(machine: String) -> bool: return open().any(func(j: Dictionary) -> bool: return j.machine == machine)

# ------------------------------------------------------------------ orders
func plan(machine: String, t0: float, minutes := 0.0, who := "") -> Dictionary:
	if not BossUpkeep.M.has(machine) or jobs.any(func(x: Dictionary) -> bool: return x.machine == machine and x.state in ["planned", "open", "closing"]): return {}
	var m: Array = BossUpkeep.M[machine]; var s: float = (minutes if minutes > 0.0 else float(m[1])) * 60.0
	var j := {"id": _id, "machine": machine, "name": BossSystems.S[machine][0], "who": who, "t0": maxf(t0, b.time), "t1": maxf(t0, b.time) + s, "len": s, "ends": 0.0, "state": "planned", "price": m[4], "taken": [], "longer": false, "tell": -1.0, "waits": false, "called": false}; _id += 1; jobs.append(j); return j
func move(id: int, t0: float) -> bool:
	var j := job(id); if j.is_empty() or j.state != "planned": return false
	j.t0 = maxf(t0, b.time); j.t1 = j.t0 + j.len; j.waits = false; return true
func cancel(id: int) -> bool:
	var j := job(id); if j.is_empty() or j.state != "planned": return false
	j.state = "off"; return true
## They stop and put it together again. That takes a moment, too, and it has brought nothing
func call_back(id: int) -> float:
	var j := job(id); if j.is_empty() or j.state != "open": return 0.0
	j.state = "closing"; j.called = true; j.ends = minf(j.ends, b.time + b.rng.randf_range(BACK[0], BACK[1])); j.t1 = j.ends; j.tell = -1.0; return j.ends - b.time

# ------------------------------------------------------------------ may it go now
func blocked(machine: String) -> String:
	var d: Building = b.w.bld; var f: AirportField = b.w.f; var k: TowerWorks = b.w.works
	match machine:
		"gen1": if d.on_gen or not d.mains: return "The generator's carrying the tower right now"
		"transformer": if d.faults.has("gen_start") or d.gen_mode == "OFF" or not d.mains: return "Without it we'd only have the generator, and that isn't ready"
		"cooling_unit": if d.rack_temp > HOT: return "The server hall is too warm for that"
		"radar_computers": if d.servers.radar_a.state != Building.Srv.RUN: return "The other radar computer isn't running"
		"radio_main": if d.faults.has("radio_stby") or not d.live("radio_stby"): return "The spare radios are dead"
		"lifts": if b.incidents.running("lift_stuck"): return "People are stuck in it"
		"fuel_farm": if f.faults.has("pump_A") or f.faults.has("pump_B"): return ""      # they work on the broken one, and nothing more goes
		"bridges": if _gate() == "": return "A plane stands at every gate"
		"runway_lights", "runway_n", "runway_s": if Sim.closed_runways.keys().any(func(p: String) -> bool: return p != _runway(machine)): return "The other runway is closed"
		"fire_station": if f.trucks_ready() < 2 and not f.trucks.any(func(t: Dictionary) -> bool: return t.state == "fault"): return "The fire engines are out"
	return "" if k != null and f != null and d != null else "Nobody is there"
func _runway(machine: String) -> String:
	if machine == "runway_n": return "09L/27R"
	if machine == "runway_s": return "09R/27L"
	return b.w.pair_of(Sim.rwy_config.dep[0]) if b.w.pair_of(Sim.rwy_config.dep[0]) != b.w.pair_of(b.w.landing()) else "09R/27L"      # the lamps: where nobody lands
func _gate() -> String:
	for s: String in Airport.stands:
		if Airport.stands[s].kind == "gate" and b.w.f.stand_ok(s) and b.w.at_stand(s) == null and not b.gates.rows("terminal").any(func(r: Dictionary) -> bool: return r.id == s and r.free_until < Sim.time + 600.0): return s
	return ""
## What has to go for this work: plain words, each of them can be taken and given back. What is broken already stays out of it: they work on that one, and nothing more is missing
func _what(j: Dictionary) -> Array:
	var d: Building = b.w.bld; var f: AirportField = b.w.f; var k: TowerWorks = b.w.works; var key := "work_%s" % j.machine
	match String(j.machine):
		"gen1": return [["gen_mode", d.gen_mode]]
		"transformer": return [["transfer", d.transfer]]
		"batteries": for n: int in k.power.strings.size(): if k.power.strings[n].on and (n == k.power.weak() or k.power.weak() < 0): return [["string", n]]
		"chillers": if k.water.chillers.spare(): return [["pair", "chillers", k.water.chillers.other()]]
		"water": if k.water.pumps.spare(): return [["pair", "pumps", k.water.pumps.other()]]
		"cooling_unit": return [["breaker", "cooling"]]
		"radar_computers": return [["server", "radar_b"]]
		"radio_main": return [["breaker", "radio_main"], ["radio", d.radio_sel.duplicate()]]
		"lifts": return [["breaker", "lift"]]
		"grid": return [["fault", "feed_" + ("south" if f.grid == "north" else "north")]] if not f.faults.has("feed_" + f.grid) else []
		"ils_27R", "ils_09L": var e: String = str(j.machine).trim_prefix("ils_"); return [["fault", "loc_%s_1" % e], ["fault", "loc_%s_2" % e]]
		"radar_head": return [["fault", "radar"]]
		"fuel_farm": return [["fault", "pump_B"]] if not f.faults.has("pump_A") else []
		"bridges": return [["stand", _gate(), "Works on the bridge"]]
		"baggage": return [["fault", "belt_3"]]
		"fire_station": for n: int in f.trucks.size(): if f.trucks[n].state == "station": return [["fault", "truck_%d" % (n + 1)]] if not f.trucks.any(func(t: Dictionary) -> bool: return t.state == "fault") else []
		"runway_lights", "runway_n", "runway_s": return [["runway", _runway(j.machine), key, "Closed for a service"]]
	return []
## true = it was there and is gone now
func _take(x: Array) -> bool:
	var d: Building = b.w.bld; var f: AirportField = b.w.f; var k: TowerWorks = b.w.works
	match str(x[0]):
		"pair": var p: MachinePart.Pair = k.water.get(x[1]); var had: bool = p.well[int(x[2])]; p.well[int(x[2])] = false; k.changed.emit("water"); return had
		"breaker":
			var on: bool = d.breakers[x[1]] == "on"; if on: d.set_breaker(x[1], false)
			return on
		"fault": return f.break_part(x[1])
		"server": var run: bool = d.server_switch[x[1]]; d.set_server(x[1], false); return run
		"runway": b.w.close_runway(x[1], x[2], x[3]); return true
		"stand":
			var was: bool = f.stands.has(x[1]) and f.stands[x[1]].closed == ""; if was: b.w.close_stand(x[1], x[2])
			return was
		"string": var s: bool = k.power.strings[int(x[1])].on; k.power.set_string(int(x[1]), false); return s
		"gen_mode": d.set_gen_mode("OFF"); return true
		"transfer": d.set_transfer("GEN"); return true
		"radio":
			for q: String in d.radio_sel: d.set_radio(q, "STANDBY")
			return true
	return false
func _give(x: Array) -> void:
	var d: Building = b.w.bld; var f: AirportField = b.w.f; var k: TowerWorks = b.w.works
	match str(x[0]):
		"pair": var p: MachinePart.Pair = k.water.get(x[1]); p.well[int(x[2])] = true; k.changed.emit("water")
		"breaker": d.set_breaker(x[1], true)
		"fault": f.fix_part(x[1])
		"server": d.set_server(x[1], true)
		"runway": b.w.open_runway(x[1], x[2])
		"stand": b.w.close_stand(x[1], "")
		"string": k.power.strings[int(x[1])].health = 1.0; k.power.set_string(int(x[1]), true)
		"gen_mode": d.set_gen_mode(x[1])
		"transfer": d.set_transfer(x[1])
		"radio": for q: String in x[1]: if d.radio_sel.has(q): d.set_radio(q, x[1][q])

# ------------------------------------------------------------------ time
func tick(_dt: float) -> Array:
	var o := []; if _again: _again = false; for j: Dictionary in open(): for x: Array in j.taken: _take(x)
	for j: Dictionary in jobs:
		match str(j.state):
			"planned":
				if b.time < j.t0: continue
				var no := blocked(j.machine)
				if no != "":
					if not j.waits: j.waits = true; o.append({"id": j.id, "what": "waits", "text": "%s. We can't start yet." % no})
					continue
				_open(j); o.append({"id": j.id, "what": "opened", "text": "%s. Until %s." % [j.price if j.price != "" else "%s, we're starting" % j.name, b.clock(j.t1)]})
			"open":
				if j.tell >= 0.0 and b.time >= j.tell: j.longer = true; j.tell = -1.0; j.t1 = j.ends; o.append({"id": j.id, "what": "longer", "text": "%s Until %s." % [MORE[int(j.id) % MORE.size()], b.clock(j.ends)]})
				if b.time >= j.ends: _close(j, o)
			"closing": if b.time >= j.ends: _close(j, o)
	if jobs.size() > 40: jobs = jobs.filter(func(j: Dictionary) -> bool: return not j.state in ["done", "off"])
	return o
func _open(j: Dictionary) -> void:
	j.state = "open"; j.waits = false; j.t0 = b.time; j.t1 = b.time + j.len; j.ends = j.t1; j.taken = _what(j).filter(_take)
	if b.rng.randf() < LONGER: j.ends = j.t1 + j.len * b.rng.randf_range(EXTRA[0], EXTRA[1]); j.tell = b.time + j.len * b.rng.randf_range(0.5, 0.8)
func _close(j: Dictionary, o: Array) -> void:
	for x: Array in j.taken: _give(x)
	j.state = "done"; j.t1 = b.time; j.taken = []
	if not j.called: b.upkeep.cond[j.machine] = maxf(b.upkeep.condition(j.machine), clampf(90.0 + b.rng.randf_range(-6.0, 6.0), 0.0, 100.0))
	o.append({"id": j.id, "what": "back", "text": "%s: we've stopped, and it runs again as it was." % j.name if j.called else "%s: we're done." % j.name})

# ------------------------------------------------------------------ the services of boss/upkeep.gd
## The machine is taken away, for as long as the work lasts. s: the seconds of work. A patched machine is out already: they work on that one, and nothing more goes
## Whoever was called away has given it back (BossIncidents.drop_task), and takes it once more when he returns. said: he has told already that it takes longer
func take_for(machine: String, slot: int, who: String, s: float, said := false) -> void:
	var j := {"id": _id, "machine": machine, "name": BossSystems.S[machine][0], "who": who, "t0": b.time, "t1": b.time + s, "len": s, "ends": 1e12, "state": "open", "price": BossUpkeep.M[machine][4], "taken": [], "longer": false, "tell": -1.0, "waits": false, "called": true, "slot": slot}; _id += 1
	if b.upkeep.debt(machine).is_empty(): j.taken = _what(j).filter(_take)
	if j.price != "" and b.rng.randf() < LONGER and not said: j.tell = s * b.rng.randf_range(0.2, 0.5)
	jobs.append(j)
## It takes longer than he thought, once. left: his seconds of work still to do. {} or {s, text}
func more(slot: int, left: float) -> Dictionary:
	for j: Dictionary in jobs:
		if j.get("slot", 0) != slot or j.state != "open" or j.tell < 0.0 or left > j.tell: continue
		j.longer = true; j.tell = -1.0; return {"s": j.len * b.rng.randf_range(EXTRA[0], EXTRA[1]), "text": _why(j)}
	return {}
func _why(j: Dictionary) -> String: var l: Array = MORE.get("runway" if str(j.machine).begins_with("runway_") else str(BossUpkeep.M[j.machine][3]), MORE[""]); return l[int(j.id) % l.size()]
func give_back(slot: int) -> void:
	for j: Dictionary in jobs.duplicate():
		if j.get("slot", 0) != slot or j.state != "open": continue
		for x: Array in j.taken: _give(x)
		jobs.erase(j)
## An evening that is opened again: the machines come from their own files, as they were in the middle of the work. They are put together, and the service begins once more (boss/memory.gd plans it at once)
func settle() -> void:
	if not _again: return
	_again = false; for j: Dictionary in jobs: for x: Array in j.taken: _give(x)
	jobs.clear()

# ------------------------------------------------------------------ an evening that is left and opened again
func save() -> Dictionary: return {"jobs": jobs.filter(func(j: Dictionary) -> bool: return j.state in ["planned", "open", "closing"]).map(func(j: Dictionary) -> Dictionary: return j.duplicate(true)), "id": _id}
const SHAPE := {"id": 0, "machine": "", "name": "", "who": "", "t0": 0.0, "t1": 0.0, "len": 600.0, "ends": 0.0, "state": "planned", "price": "", "taken": [], "longer": false, "tell": -1.0, "waits": false, "called": false, "slot": 0}
const WORDS := {"pair": 3, "breaker": 2, "fault": 2, "server": 2, "runway": 4, "stand": 3, "string": 2, "gen_mode": 2, "transfer": 2, "radio": 2}
## What was open is open, what should have been over meanwhile comes back with the next tick. shift is added to every time
func lay(d: Dictionary, shift := 0.0) -> void:
	jobs.clear(); _id = maxi(1, Keep.fit(1, d.get("id")))
	for q: Variant in Keep.fit([], d.get("jobs")):
		if not q is Dictionary or not BossUpkeep.M.has(q.get("machine")) or not q.get("state") in ["planned", "open", "closing"]: continue
		var j: Dictionary = {}; for n: String in SHAPE: j[n] = Keep.fit(SHAPE[n], q.get(n))
		j.t0 += shift; j.t1 += shift; j.ends += shift; if j.tell >= 0.0: j.tell += shift
		j.taken = j.taken.filter(func(x: Variant) -> bool: return x is Array and not x.is_empty() and x.size() == WORDS.get(x[0], 0) and _known(x)); _id = maxi(_id, int(j.id) + 1); jobs.append(j)
	_again = true
func _known(x: Array) -> bool:
	match str(x[0]):
		"pair": return x[1] in ["pumps", "chillers"] and int(x[2]) in [1, 2]
		"breaker": return Building.CIRCUITS.has(x[1])
		"server": return Building.SERVERS.has(x[1])
		"runway": return Airport.PAIRS.has(x[1])
		"stand": return Airport.stands.has(x[1])
		"string": return int(x[1]) >= 0 and int(x[1]) < 4
		"fault": return x[1] is String
		"gen_mode": return x[1] in ["OFF", "AUTO", "RUN"]
		"transfer": return x[1] in ["AUTO", "MAINS", "GEN"]
		"radio": return x[1] is Dictionary
	return false
