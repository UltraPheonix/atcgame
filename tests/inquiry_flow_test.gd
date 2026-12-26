extends RefCounted
## The whole way through, without a screen: accident, silence, investigation, report; near miss and back to work; a normal end with clips and a new shift after it.
const StageT := preload("res://tests/inquiry_stage_test.gd")
const P := Aircraft.Phase
class FakeMain extends Node:
	var mods := {}
	var args := {"shift": "1"}

var out := []
var tree: SceneTree
var main: FakeMain
var inq
var menu

func ok(b: bool, what: String) -> void:
	if not b: out.append(what)
	print("    %s %s" % ["ok  " if b else "FAIL", what])

func frames(n := 3) -> void:
	for i in n: await tree.process_frame

## Lets the inquiry live through `s` seconds quickly.
func pass_time(s: float) -> void:
	var t := 0.0
	var n := 0
	while t < s:
		inq._process(0.1); t += 0.1; n += 1
		if inq.stage.is_open: inq.stage._process(0.1)
		if inq.page != null: inq.page._process(0.1)
		if n % 5 == 0: await tree.process_frame

func shift(o := {}) -> void:
	var c := {"seed": 11, "hour": 17.6, "weather": "fair", "traffic": 0.0, "minutes": 600.0, "events": false, "dynamic_weather": false, "empty": true, "title": "Test shift"}; c.merge(o, true)
	Game.start_shift(c); Sim.running = false
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	if Sim.traffic != null and "paused" in Sim.traffic: Sim.traffic.paused = true

func run_until(f: Callable, limit := 300.0, each := Callable()) -> bool:
	var t := 0.0
	while t < limit and not f.call():
		if each.is_valid(): each.call(t)
		Sim.step(0.1); inq.recorder.tick(); inq.goals.tick(); t += 0.1
	return f.call()

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var had := {}
	for k in ["game/best_scores", "game/tutorial_done"]: had[k] = Settings.data.get(k)
	main = FakeMain.new(); tree.root.add_child(main); Game.main = main
	for m in [["aircraft", "res://aircraft/aircraft_layer.gd"], ["menu", "res://ui/main_menu.gd"]]:
		var n: Node = load(m[1]).new(); main.mods[m[0]] = n; main.add_child(n)
	await frames(2); menu = main.mods.menu; inq = main.mods.get("inquiry")
	ok(inq != null, "the menu brings the inquiry with it")
	if inq == null: return out
	await _crash(); await _near(); await _normal()
	Game.to_menu(); await frames(3)
	ok(not inq.stage.is_open and Sim.aircraft.size() > 0 and Game.state == Game.State.MENU, "back in the menu with a living airport")
	main.queue_free(); Game.main = null; await frames(2)
	for k in had: Settings.data[k] = had[k]
	return out

func _pair(nm: float) -> Array:
	var b := StageT.holding("MBA214", "A320"); var a := StageT.on_final("SKL88", "B738", "27L", nm); return [a, b]

func _crash() -> void:
	print("  a collision")
	shift(); var ended := []; var told := []
	var h := func(r): ended.append(r)
	var hf := func(f): told.append(f)
	Bus.shift_ended.connect(h); Bus.connect("inquiry_finished", hf)
	var ab := _pair(4.0); var a: Aircraft = ab[0]; var b: Aircraft = ab[1]
	run_until(func(): return Sim.time > 30.0); StageT.cmd(b, {"t": "LUAW", "runway": "27L"}); run_until(func(): return a.pos.x < 2600.0)
	var radio := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Radio"))
	Sim.crash(a, b) # the flight model saves itself more often than not, so the contact is made here
	ok(inq.busy(), "it takes over at once"); ok(Game.state == Game.State.SHIFT, "the shift is not cut off")
	await pass_time(2.0); ok(Sim.time_scale < 0.3, "slow time (%.2f)" % Sim.time_scale); ok(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Radio")) < radio - 20.0 or inq._bus.is_empty(), "silence")
	await pass_time(4.0); await frames(2)
	ok(Game.state == Game.State.REPORT and ended.size() == 1, "then the shift is over, once (%d)" % ended.size()); ok(told.size() == 1, "the finding is announced")
	ok(ended[0].get("inquiry", {}).get("cost", {}).get("money", 0) < -1000, "the report carries the cost"); ok(ended[0].inquiry.cost.reputation < 0.0, "and the reputation")
	ok(menu._page_name != "report", "the report waits"); ok(inq.page != null and inq.stage.is_open, "the investigation is open")
	await pass_time(4.5); var g: Aircraft = Sim.by_id(a.id)
	ok(g != null and g != a and Sim.aircraft.has(g), "stand-ins are flying"); ok(g.phase != P.CRASHED and not g.on_fire, "without a wreck")
	var x0 := g.pos.x; await pass_time(3.0); ok(absf(g.pos.x - x0) > 60.0, "and they move (%.0f m)" % absf(g.pos.x - x0)); ok(inq.stage.playing, "the tape runs by itself")
	for m in ["free", "tower", "above", "guided"]:
		inq.stage.mode = m; inq.stage._process(0.02); var c: Camera3D = inq.stage.camera; ok(is_finite(c.global_position.x) and c.global_position.y > -4.0 and c.fov > 4.0, "camera %s at %s" % [m, c.global_position.snapped(Vector3.ONE)])
	var list := []
	for part in [inq.stage, inq.page, inq.page.plan, inq.page.over]:
		var c0 := Time.get_ticks_usec()
		for i in 200: part._process(0.016)
		list.append("%.3f" % ((Time.get_ticks_usec() - c0) / 200000.0))
	print("      ms a frame, replay, page, map, tags: ", ", ".join(list))
	inq.page._seek(inq.stage.stop_at - 1.0); inq.stage.play(); await pass_time(9.0)
	ok(not inq.stage.playing and inq.stage.t < inq.finding.t, "it stops before the contact"); ok(inq.page._open > 0.95, "then the finding is there"); ok(inq.page.sheet.hot.size() == inq.finding.chain.size() and inq.finding.chain.size() >= 1, "with %d steps" % inq.finding.chain.size())
	print("      ", inq.finding.code, ": ", inq.finding.headline)
	inq.page.leave.emit(); await pass_time(1.0); await frames(2)
	ok(Sim.aircraft.has(a) and Sim.by_id(a.id) == a and a.phase == P.CRASHED, "everything is put back"); ok(menu._page_name == "report", "the report follows")
	ok(not inq.busy() and is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Radio")), radio), "sound is back")
	Bus.shift_ended.disconnect(h); Bus.disconnect("inquiry_finished", hf)

func _near() -> void:
	print("  a near miss")
	shift(); var a: Aircraft; var b: Aircraft; var ab := _pair(5.0); a = ab[0]; b = ab[1]
	run_until(func(): return Sim.time > 20.0)
	inq._on_very_close({"a": a.id, "b": b.id, "t": Sim.time - 2.0, "d": 60.0, "h": 55.0, "v": 80.0, "kind": "runway incursion"})
	ok(inq.busy(), "it takes over"); await pass_time(4.6); ok(Game.state == Game.State.PAUSED, "the shift waits"); ok(menu._page_name != "pause", "without the pause page"); ok(inq.page != null, "the investigation is open")
	var t: float = Sim.time; var list: Array = inq.stage._kept.aircraft; await pass_time(1.0); inq.page.leave.emit(); await pass_time(1.0); await frames(1)
	ok(Game.state == Game.State.SHIFT and Sim.running and is_equal_approx(Sim.time_scale, 1.0), "work goes on"); Sim.running = false
	ok(is_same(Sim.aircraft, list) and Sim.aircraft.has(a) and Sim.state_of(a) != null and Sim.by_id(b.id) == b and Sim.time - t < 1.0, "with the same aircraft at the same time")
	var x := a.pos.x; for i in 20: Sim.step(0.1)
	ok(a.pos.x != x, "and they fly on"); ok(inq.near_misses.size() == 1, "it is noted")
	inq._on_very_close({"a": a.id, "b": b.id, "t": Sim.time - 2.0, "d": 60.0, "h": 55.0, "v": 80.0, "kind": "runway incursion"}); ok(not inq.busy() and inq.near_misses.size() == 2, "a second one is only noted")

func _normal() -> void:
	print("  a normal end")
	shift({"minutes": 30.0}); var a := StageT.on_final("HBL331", "A320", "27R", 4.0); var done := [false]
	run_until(func(): return Sim.landed >= 1 and Sim.time > 190.0, 400.0, func(t): if t > 3.0 and not done[0]: done[0] = true; StageT.cmd(a, {"t": "LAND", "runway": "27R"}))
	ok(inq.goals.goals.size() == 3, "three goals: " + inq.goals.words())
	Game.end_shift(); await frames(2)
	ok(menu._page_name == "report", "straight to the report"); ok(inq.recorder.clips.size() >= 1, "%d clips" % inq.recorder.clips.size())
	var d = menu.page.get_child(0)
	for i in 14: d._process(0.1)
	ok(inq.stage.is_open and Sim.by_id(a.id) != a, "the best moment plays behind it"); var t: float = inq.stage.t; inq.stage._process(0.1); inq.stage._process(0.1); ok(inq.stage.t > t, "and moves")
	for r in d.reasons(menu._report): print("      %s %d: %s" % [r[0], roundi(r[1]), r[2]])
	print("      ", d.headline(menu._report)); print("      tip: ", d.tip(menu._report)); print("      ", d.almost(menu._report))
	d._leave_with(d.again); await frames(3)
	ok(Game.state == Game.State.SHIFT and not inq.stage.is_open and Sim.time < 5.0 and not Sim.aircraft.has(a), "a new shift starts clean"); ok(inq.recorder.clips.is_empty() and inq.finding.is_empty(), "with an empty tape")
	Sim.running = false
