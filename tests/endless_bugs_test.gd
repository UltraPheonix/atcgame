extends RefCounted
## Fourteen things that once went wrong in the airport that never closes, one short check for each. (The accident of the boss, number 0, is in hands_bugs_test.gd: both lists had it.)
## Without a picture, with the machines of the tower and the systems of the airport running. --part=fuel runs one of them alone.
const FILE := "user://endless_bugs.json"
const DAY := {"day": 20728, "hour": 9.0, "weather": "fair", "traffic": 0.45, "events": false, "day_speed": 4.0}
const PARTS := ["boss_desks", "engines", "orders", "turned", "fuel", "desks", "student", "helicopter", "check_shift", "sofa", "pilots", "hour", "runways"]
class FakeMain extends Node3D:
	var mods := {}
	var args := {}
var f := []
var where := ""
var fp: FreePlay
var sys: TowerSystems
var ap: AirportSystems

func ok(yes: bool, what: String) -> void: if not yes: f.append("%s: %s" % [where, what])
func staff(his: Array) -> Dictionary:
	var d := {}; for p: StringName in Airport.POSITIONS: d[p] = "PLAYER" if p in his else "AI"
	return d
func open(his := [&"TWR"], more := {}) -> void: fp.open(DAY.merged({"staffing": staff(his)}, true).merged(more, true))
func mine() -> Array: return Airport.POSITIONS.filter(func(p: StringName) -> bool: return Game.is_player(p))
func again() -> void: fp.save_now(); Game.to_menu(); ok(fp.resume() == "", "cannot continue")
func go(seconds: float) -> void:
	var t := Sim.time + seconds; var next := Sim.time + 1.0
	while Sim.time < t and Game.state == Game.State.SHIFT:
		Sim.step(0.1)
		if Sim.time >= next: next += 1.0; sys._sim_t = Sim.time; sys.advance(1.0); ap._sim_t = Sim.time; ap.advance(1.0)

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var only := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): only = a.trim_prefix("--part=")
	fp = Game.free; fp.path = FILE; Keep.erase(FILE); var was: Node = Game.main
	var main := FakeMain.new(); tree.root.add_child(main); Game.main = main; ap = AirportSystems.new(); main.mods["field"] = ap; main.add_child(ap); sys = TowerSystems.new(); main.mods["systems"] = sys; main.add_child(sys); await tree.process_frame
	for n: String in PARTS:
		if only != "" and n != only: continue
		where = n; var had := f.size(); var t0 := Time.get_ticks_msec(); await call("_" + n); print("  %-13s %s  %d s" % [n, "ok" if f.size() == had else "FAILED", (Time.get_ticks_msec() - t0) / 1000]); Game.to_menu(); Keep.erase(FILE)
	fp.path = FreePlay.PATH; fp.file = ""; Game.main = was; main.queue_free(); await tree.process_frame; return f

## The boss has no desk of his own: not when he opens, and not when he comes back to a file that was written before he became the boss.
func _boss_desks() -> void:
	open([&"TWR", &"GND"], {"boss": "normal"}); ok(mine().is_empty(), "the boss also works %s" % [mine()]); fp.save_now(); var s: Dictionary = Keep.read(FILE).state; s.setup.staffing = staff([&"TWR"]); Keep.write(FILE, fp._head(s), s)
	Game.to_menu(); fp.resume(); ok(fp.setup.boss == "normal" and mine().is_empty(), "after Continue the boss works %s" % [mine()])

## Fire engines that were out when the airport was saved are home soon after.
func _engines() -> void:
	open(); go(60.0); Sim.alert_rescue(null, 3); go(5.0); ok(Game.field.trucks.all(func(t: Dictionary) -> bool: return t.state == "out"), "nobody drove out: %s" % [Game.field.trucks.map(func(t: Dictionary) -> String: return t.state)])
	again(); go(240.0); ok(Game.field.trucks_ready() == 3, "four minutes after Continue: %s" % [Game.field.trucks.map(func(t: Dictionary) -> String: return t.state)])

## A part whose repair was cut short by going home is repaired later. Also in a file from before.
func _orders() -> void:
	open(); go(5.0); Game.field.break_part("pump_A"); Game.field.order_job("repair", "", "pump_A"); ok(Game.field.faults.pump_A.fixing, "nobody has the order")
	again(); ok(Game.field.faults.pump_A.fixing == Game.field.jobs.any(func(j: Dictionary) -> bool: return j.target == "pump_A"), "Continue: the order and the job do not agree")
	Game.field.jobs.clear(); again(); ok(not Game.field.faults.get("pump_A", {}).get("fixing", false), "a file from before: the pump waits for a team that has no order")
	Game.field.break_part("pump_A"); Game.field.break_part("belt_1"); for id: String in ["pump_A", "belt_1"]: Game.field.faults[id].fixing = true
	fp._wear(0.0); ok(not Game.field.faults.values().any(func(x: Dictionary) -> bool: return x.fixing), "at home: somebody still waits for a team")

## One runway is shut and the wind turns: the colleague at Tower turns the airport round and uses the other one, and both again when it opens.
func _turned() -> void:
	open([&"GND"]); go(120.0); ap.close_runway("09R/27L", "accident", "a wreck"); fp._one_runway("09R/27L"); go(3.0); ok(Sim.rwy_config.arr == ["27R"] and Sim.ai.closed.size() == 1, "not on one runway: %s" % Sim.rwy_config)
	_wind(90.0); go(200.0); ok(Sim.rwy_config.flow == "EAST" and Sim.rwy_config.arr == ["09L"] and Sim.rwy_config.dep == ["09L"], "with 17 knots from the east they still use %s" % Sim.rwy_config)
	ap.open_runway("09R/27L", "accident"); go(30.0); ok(Sim.rwy_config.dep == ["09R"], "with both runways open they stay on one: %s" % Sim.rwy_config)
func _wind(from: float) -> void:
	var w: WeatherModel = Sim.weather; w.climate = null; w.dynamic = false; Sim.wx.wind_dir = from; Sim.wx.wind_kt = 17.0; Sim.wx.gust_kt = 0.0; w.mean_dir = from; w.frames = [w._state(Sim.time)]

## The fuel that was stopped for a spill flows again when nobody knows of a spill any more.
func _fuel() -> void:
	open(); go(5.0); Game.field.set_fuel_stop(true); ok(Game.field.fuel_flow() == 0.0, "the stop does not stop"); again(); ok(not Game.field.fuel_stop, "after Continue nobody gets fuel")
	Game.field.set_fuel_stop(true); fp.come_back(16.0); ok(not Game.field.fuel_stop, "after going home nobody gets fuel")

## The desks the player has now are his when he comes back, also one he only left for a break. A desk lent for the night is not.
func _desks() -> void:
	open(); Game.set_staffing(&"GND", "PLAYER"); again(); ok(mine() == [&"GND", &"TWR"], "Tower and Ground became %s" % [mine()])
	for p: StringName in [&"GND", &"TWR"]: Game.set_staffing(p, "AI")
	Game.set_staffing(&"APP", "PLAYER"); fp.come_back(16.0); ok(mine() == [&"APP"], "Approach became %s" % [mine()])
	fp.start_break(); ok(mine().is_empty(), "no break"); again(); ok(mine() == [&"APP"], "after a break: %s" % [mine()])
	Game.set_staffing(&"DEL", "PLAYER"); fp._asked[&"DEL"] = "yes"; again(); ok(mine() == [&"APP"], "the desk of a colleague who only went home for the night: %s" % [mine()])

## A student pilot flies by day. The clock on the wall says when that is, not the hours one has played.
func _student() -> void:
	for q: Array in [[8.0, 22.0, false], [20.0, 10.0, true]]:
		open([&"TWR"], {"hour": q[0]}); Sim.set_runway_config(AIControllers.config_for("WEST")); Sim.time = 12600.0; Sim.hour = q[1]; ok(Life.it.others.start_student() == q[2], "opened at %d, now %d o'clock: %s" % [q[0], q[1], "no student" if q[2] else "a student in the dark"]); Game.to_menu()

## Rescue two asks, and the player gives Tower away: the colleague lets it cross, and nobody loses points for a question he could not answer.
func _helicopter() -> void:
	open([&"TWR", &"GND"]); go(20.0); ok(Life.it.others.start_heli("rescue"), "no helicopter"); go(3.0); ok(Life.it.others.heli.q != 0, "it asks nobody"); Game.set_staffing(&"TWR", "AI"); var events := []; var hear := func(e: Dictionary) -> void: events.append(e.text)
	Bus.score_event.connect(hear); var left := false
	for i in 40: go(15.0); left = left or Life.it.others.heli.is_empty() or Life.it.others.heli.state in ["go", "away", "done"]
	Bus.score_event.disconnect(hear); ok(left, "it waits for ever"); var hers := events.filter(func(s: String) -> bool: return s.contains("Rescue") or s.contains("flew close")); ok(hers.is_empty(), "points for a desk that is not his: %s" % [hers])

## No promise of a check shift that cannot be passed.
func _check_shift() -> void:
	var old: Dictionary = Logbook.book(); var b := old.duplicate(true); b.desks["TWR"] = {"shifts": 9, "hours": 5.0, "movements": 90, "rating": 1, "check": true}; Logbook.write(Logbook.FILE, b); ok(Logbook.checks(["TWR"]) == ["TWR"], "the book does not say that a check shift is next")
	open(); go(10.0); ok(Life.it._checks.is_empty(), "it is announced in the airport that never ends"); ok(Logbook.checks(["TWR"]) == ["TWR"], "the next single shift is no check shift any more"); Logbook.write(Logbook.FILE, old)

## The boss sits down in the break room: his telephone does not ring four times as fast.
func _sofa() -> void:
	var was: Node3D = Game.player; var at := FakeSeat.new(); var who := FakePlayer.new(); who.seated = at; Game.player = who
	for boss: String in ["normal", ""]:
		open([], {"boss": boss}); Sim.alerts.clear(); for i in 8: fp._watch_break()
		ok(Sim.time_scale == (1.0 if boss != "" else 4.0), "%s sits on a sofa: time runs at %.0f" % ["the boss" if boss != "" else "a visitor", Sim.time_scale]); Game.to_menu()
	Game.player = was; who.free(); at.free()
class FakeSeat extends Node3D:
	var pos_id := &"SOFA8_1"
class FakePlayer extends Node3D:
	var seated: Node3D

## In a long sitting the crews one knows come back, but nobody is in two planes at once.
func _pilots() -> void:
	open(); var c: Pilots = Life.it.pilots; for a: Aircraft in Sim.aircraft.duplicate(): c._on_removed(a)
	var lines: Array = Pilots.all().map(func(q: Dictionary) -> String: return q.airline); var known := []; var twice := false
	for half in 5:
		var n := 0; var up := []
		for i in 60: var a := Aircraft.new(); a.id = 90000 + half * 100 + i; a.airline = lines[(i * 7 + half) % lines.size()]; c._on_added(a); up.append(a); n += int(not c.of(a).is_empty()); var ids: Array = c.flying.values().map(func(q: Dictionary) -> String: return q.id); twice = twice or ids.any(func(id: String) -> bool: return ids.count(id) > 1)
		known.append(n); for a: Aircraft in up: c._on_removed(a)
		Sim.time += 2700.0
	ok(known[4] * 2 >= known[0] and known[0] > 5, "known crews among sixty, every three quarters of an hour: %s" % [known]); ok(not twice, "one pilot in two planes"); ok(c.met.size() == {}.merged(c.met.reduce(func(d: Dictionary, id: String) -> Dictionary: d[id] = true; return d, {})).size(), "somebody is met twice in the book")

## What was worked in an open hour is still in it after Continue and after going home.
func _hour() -> void:
	open(); go(5.0); Sim.landed += 4; Sim.departed += 5; again(); go(2.0); var now: Dictionary = fp.figures().now; ok(now.get("landed", 0) >= 4 and now.get("departed", 0) >= 5, "Continue: the open hour has %s" % now)
	var h := int(Sim.hour); fp.come_back(16.0); var e: Array = fp.hours.filter(func(x: Dictionary) -> bool: return int(x.h) == h); ok(e.size() == 1 and e[0].landed >= 4 and e[0].departed >= 5, "at home: the hour he left in has %s" % [e]); ok(fp.figures().totals.landed >= 4, "and the total %s" % fp.figures().totals)

## The runways his Tower has chosen are in use when he comes back.
func _runways() -> void:
	open([&"TWR"], {"flow": "WEST"}); go(2.0); Sim.set_runway_config({"flow": "WEST", "arr": ["27L"], "dep": ["27R"]}); go(2.0); again(); ok(Sim.rwy_config.arr == ["27L"] and Sim.rwy_config.dep == ["27R"], "landing 27L and leaving 27R became %s" % Sim.rwy_config); ok(not Sim.atis.get("stale", false), "the broadcast is out of date")
	Sim.set_runway_config({"flow": "WEST", "arr": [], "dep": []}); again(); ok(not Sim.rwy_config.arr.is_empty(), "every runway stays closed after Continue")
