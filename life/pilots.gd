class_name Pilots
extends RefCounted
## About forty crews who come back. Each has a voice, a skill, habits and a memory of how you treated them (user://life/pilots.json).
##
## habits: mix_runway mix_height mix_heading mix_freq   reads back the wrong one now and then: radio/radio.gd makes the mistake, the player hears and reads it
##         slow      rolls to a late exit after landing, and says so on the final
##         lost      takes a wrong turn on the way, stops there and tells Ground
##         visual sidestep speed early level   asks for a favour (life/wishes.gd)
## english below 0.7: long orders with three or more parts have to be said again.

const FILE := "user://life/pilots.json"
const P := Aircraft.Phase
const MIX := {"mix_runway": ["LAND", "APPROACH"], "mix_height": ["ALTITUDE"], "mix_heading": ["HEADING", "TAKEOFF"], "mix_freq": ["CONTACT"]}
const SHARE := 0.6                       ## of the flights at the player's desks that are flown by somebody known

static var _all: Array = []
static var always := false              ## for tests: every order that can be misheard is
var life: Life
var memory := {}                         ## id -> {met, good, last: "", shift}
var flying := {}                         ## aircraft id -> pilot
var met: Array = []                      ## ids of this shift
var slips := 0                           ## wrong readbacks in this shift, caught
var caught := 0
var _treated := {}                       ## aircraft id -> {good, why}
var _lost := {}                          ## aircraft id -> {goal, kind}
var _heard := {}
var rng := RandomNumberGenerator.new()

static func all() -> Array:
	if _all.is_empty(): var j: Variant = load("res://sim/data/regulars.json"); _all = j.data if j is JSON else []
	return _all

func _init(l: Life) -> void:
	life = l; rng.seed = hash("pilots") + int(l.cfg.get("seed", 1)); memory = Logbook.read(FILE, {})
	Bus.aircraft_added.connect(_on_added); Bus.aircraft_removed.connect(_on_removed); Bus.command_executed.connect(_on_order); Radio.readback_error.connect(_on_slip); Radio.readback_corrected.connect(_on_caught)

func close() -> void:
	Bus.aircraft_added.disconnect(_on_added); Bus.aircraft_removed.disconnect(_on_removed); Bus.command_executed.disconnect(_on_order); Radio.readback_error.disconnect(_on_slip); Radio.readback_corrected.disconnect(_on_caught)
	for id in flying.keys(): _remember(id)
	if not met.is_empty(): Logbook.write(FILE, memory)

func of(ac: Aircraft) -> Dictionary: return flying.get(ac.id, {}) if ac != null else {}
func has(ac: Aircraft, habit: String) -> bool: return habit in of(ac).get("habits", [])
func past(id: String) -> Dictionary: return memory.get(id, {"met": 0, "good": 0, "last": ""})

func _on_added(ac: Aircraft) -> void:
	if ac.tags.has("no_regular") or rng.randf() > SHARE: return
	var pool := all().filter(func(p): return p.airline == ac.airline and _free(p.id)); if pool.is_empty(): return
	var w := pool.map(func(p): return 2.2 if int(past(p.id).met) == 0 else 1.0); var r: float = rng.randf() * float(w.reduce(func(a, b): return a + b)); var i := 0
	while i < pool.size() - 1 and r > w[i]: r -= w[i]; i += 1
	seat(ac, pool[i])

var _last := {}          ## who -> when we put him into a plane
## Once in a shift. The endless airport sees them again: after 40 minutes, and when they have left.
func _free(id: String) -> bool:
	if not met.has(id): return true
	return life.endless() and life.sim.time - float(_last.get(id, 0.0)) > 2400.0 and not flying.values().any(func(q: Dictionary) -> bool: return q.id == id)

func seat(ac: Aircraft, p: Dictionary) -> void:
	flying[ac.id] = p; _last[p.id] = life.sim.time; if not met.has(p.id): met.append(p.id)
	ac.voice = int(p.voice); ac.tags.pilot = p.name; _treated[ac.id] = {"good": 0, "why": ""}

# ------------------------------------------------------------------ how they fly and listen (asked by radio/radio.gd)
## Chance that this crew reads something back wrongly.
func slip_rate(ac: Aircraft, base: float) -> float:
	var p := of(ac); if p.is_empty(): return base
	if always: return 1.0
	var bad: bool = p.habits.any(func(h): return MIX.has(h)); return clampf((0.55 if bad else base) * (1.35 - float(p.skill)) * (1.0 - 0.08 * clampf(float(past(p.id).good), -2.0, 5.0)), 0.0, 0.5)

## Out of the orders that can be misheard, the ones this crew mixes up; all of them when it has no such habit.
func likes(ac: Aircraft, can: Array) -> Array:
	var ts := []; for h in of(ac).get("habits", []): ts.append_array(MIX.get(h, []))
	var l := can.filter(func(c): return c.t in ts); return can if ts.is_empty() else l

func ask_again_rate(ac: Aircraft, base: float, parts: int) -> float:
	var p := of(ac); if p.is_empty() or float(p.english) >= 0.7: return base
	return 0.55 if parts >= 3 else (0.12 if parts == 2 else base)

## The first words of a crew to this position: who it is, what it remembers, how it talks.
func dress(ac: Aircraft, kind: StringName, line: Dictionary) -> Dictionary:
	var p := of(ac); if p.is_empty() or not kind in [&"CLEARANCE", &"PUSH", &"TAXI", &"TAXI_IN", &"LANDING", &"CHECKIN", &"TAKEOFF"]: return line
	if not ac.tags.has("hello"):
		if not Game.is_player(ac.controller): return line
		ac.tags.hello = {"kind": kind, "text": _hello(ac, p)}
	if ac.tags.hello.kind == kind and ac.tags.hello.text != "": _add(line, ac.tags.hello.text)
	if kind == &"LANDING" and has(ac, "slow") and not ac.tags.has("said_slow"): ac.tags.said_slow = true; _add(line, "we would like to roll to the end after landing")
	return line

static func _add(line: Dictionary, text: String) -> void:
	for k in ["text", "spoken"]: line[k] = str(line[k]).trim_suffix(".") + ". " + text[0].to_upper() + text.substr(1) + "."

func _hello(_ac: Aircraft, p: Dictionary) -> String:
	var m := past(p.id); var first: String = str(p.name).get_slice(" ", 0) if not str(p.name).begins_with("Dr ") and not str(p.name).begins_with("Old") else str(p.name)
	if int(m.met) == 0: return "please speak slowly for us" if float(p.english) < 0.7 else (str(p.talk) if rng.randf() < 0.4 else "")
	match str(m.last):
		"caught": return "%s here, thanks for catching my mistake last time" % first
		"favour": return "%s here, thanks for your help last time" % first
		"waited": return "%s here, we hope it goes faster than last time" % first
		"around": return "%s here, we would like to land at the first try today" % first
		"refused": return "%s here, no special wishes today" % first
	return "%s here, good to hear you again" % first if rng.randf() < 0.6 else str(p.talk)

# ------------------------------------------------------------------ memory
## How the player treated this crew. Only the strongest impression stays.
func impression(ac: Aircraft, good: int, why: String) -> void:
	if not _treated.has(ac.id): return
	var t: Dictionary = _treated[ac.id]; t.good += good
	if why != "" and (t.why == "" or absi(good) >= 1): t.why = why

func _on_slip(ac: Aircraft, _e) -> void: slips += 1; if of(ac).is_empty(): return
func _on_caught(ac: Aircraft, _e) -> void: caught += 1; impression(ac, 1, "caught")
func _on_removed(ac: Aircraft) -> void: _remember(ac.id); _lost.erase(ac.id)

func _remember(id: int) -> void:
	if not flying.has(id): return
	var p: Dictionary = flying[id]; flying.erase(id); var t: Dictionary = _treated.get(id, {"good": 0, "why": ""}); _treated.erase(id)
	if not _heard.has(id): return                                             # never spoke to the player
	var m: Dictionary = past(p.id).duplicate(); m.met = int(m.met) + 1; m.good = clampi(int(m.good) + signi(int(t.good)), -5, 8); m.last = t.why; memory[p.id] = m

# ------------------------------------------------------------------ once a second
func second() -> void:
	for ac: Aircraft in life.sim.aircraft:
		if not flying.has(ac.id): continue
		if Game.is_player(ac.controller) and ac.checked_in: _heard[ac.id] = true
		if ac.request != &"" and Game.is_player(ac.controller) and life.sim.time - ac.request_time > 150.0 and not ac.tags.has("waited"): ac.tags.waited = true; impression(ac, -1, "waited")
		if ac.phase == P.FINAL and has(ac, "slow") and not ac.tags.has("late_exit"): _late_exit(ac)
		if _lost.has(ac.id): _follow(ac)

func _late_exit(ac: Aircraft) -> void:
	var st: Variant = life.sim.state_of(ac); if st == null or ac.approach_runway == "" or st.exit_pref != "": return
	ac.tags.late_exit = true; var l: Array = Airport.exits(ac.approach_runway); if l.size() > 1: st.exit_pref = l[-1].name

# ------------------------------------------------------------------ a wrong turn
func _on_order(ac: Aircraft, cmd: Dictionary) -> void:
	if str(cmd.get("t", "")) == "GO_AROUND": impression(ac, -1, "around")
	if not str(cmd.get("t", "")) in ["TAXI", "TAXI_GATE"]: return
	if _lost.has(ac.id): _lost.erase(ac.id); return                           # new instructions: found again
	if has(ac, "lost") and mine_ground(ac) and not ac.tags.has("was_lost") and ac.phase != P.PUSHBACK and rng.randf() < 0.75: misturn(ac)
func mine_ground(ac: Aircraft) -> bool: return Game.is_player(&"GND") and ac.controller == &"GND"

## Leaves the route at a crossing further on, goes down the other taxiway and stops there. False when no wrong turn is safe.
func misturn(ac: Aircraft) -> bool:
	var st: Variant = life.sim.state_of(ac); var ids: Array = ac.taxi_nodes.duplicate(); if st == null or ids.size() < 5: return false
	for k in range(1, ids.size() - 2):
		var a: String = ids[k - 1]; var b: String = ids[k]; var h := Units.bearing(Airport.nodes[a].p, Airport.nodes[b].p)
		if not _plain(a) or not _plain(b) or not _plain(ids[k + 1]) or Units.dist_h(ac.pos, Airport.nodes[b].p) < 160.0: continue
		for key in Airport.edges:
			if not key.begins_with(b + ">"): continue
			var n: String = key.get_slice(">", 1); var leg := Units.dist_h(Airport.nodes[b].p, Airport.nodes[n].p)
			if n == a or ids.has(n) or not _plain(n) or leg < 90.0 or leg > 500.0 or Airport.edges[key].get("kind", "") == "cross": continue
			var out := Units.bearing(Airport.nodes[b].p, Airport.nodes[n].p); if absf(Units.turn(h, out)) > 100.0: continue
			if Airport.route(n, st.goal, {"heading": out}).size() < 2 or life.sim.aircraft.any(func(o): return o != ac and o.on_ground and Units.dist_h(o.pos, Airport.nodes[n].p) < 320.0): continue
			_lost[ac.id] = {"goal": st.goal, "node": n, "t": life.sim.time}; ac.tags.was_lost = true
			life.sim.ground.new_route(ac, st, ids.slice(0, k + 1) + [n], n); life.note("%s takes a wrong turn at %s" % [ac.callsign, b]); return true
	return false
static func _plain(id: String) -> bool: return Airport.nodes.has(id) and Airport.nodes[id].kind == "taxi"

func _follow(ac: Aircraft) -> void:
	var st: Variant = life.sim.state_of(ac); var l: Dictionary = _lost[ac.id]
	if st == null or st.goal != l.node: _lost.erase(ac.id); return
	if st.v > 0.05 or not st.at_stop or st.hold_cmd: return
	_lost.erase(ac.id); st.at_stop = true; ac.holding = true; ac.request = &""
	if ac.controller != &"GND": life.sim.set_controller(ac, &"GND"); st.call_t = -1.0         # handed over already: it goes back to Ground
	life.sim.commands.raise_request(ac, st, &"TAXI_IN" if ac.is_arrival else &"TAXI", {"text": "sorry, we took a wrong turn and stopped on %s. Request new taxi instructions" % where(ac)}, &"POSITION")

## The taxiway it stands on, in words.
static func where(ac: Aircraft) -> String:
	var best := ""; var bd := INF
	for key in Airport.edges:
		var e: Dictionary = Airport.edges[key]; var nm := str(e.get("name", "")); if nm == "": continue
		var a: Vector3 = Airport.nodes[key.get_slice(">", 0)].p; var b: Vector3 = Airport.nodes[key.get_slice(">", 1)].p
		var d := Geometry3D.get_closest_point_to_segment(ac.pos, a, b).distance_to(ac.pos); if d < bd: bd = d; best = nm
	return "taxiway " + best if best != "" else "the wrong taxiway"

func report() -> Dictionary:
	return {"pilots_met": met.filter(func(id): return memory.has(id) or flying.values().any(func(p): return p.id == id)).size(), "slips": slips, "slips_caught": caught}
