extends RefCounted
## How long one tick() of each console panel takes with a full board, in ms. Painting is not measured: redraws are only queued here.
func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); var fails := []
	await tree.process_frame
	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false})
	for i in 6000: Sim.step(0.1)
	Sim.running = false; print("aircraft: ", Sim.aircraft.size())
	for id in ["strips_del", "strips_gnd", "strips_twr", "strips_app", "delivery", "voice_twr", "atis", "lighting", "runway_config", "emergency", "staffing"]:
		var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c)
		for i in 4: await tree.process_frame
		var t := Time.get_ticks_usec()
		for i in 60: c.tick(0.1)
		var ms := (Time.get_ticks_usec() - t) / 60000.0; print("%-14s %.2f ms" % [id, ms])
		if ms > 12.0: fails.append("%s takes %.1f ms per tick" % [id, ms])
		v.queue_free()
	Sim.running = false; await _boss(tree, fails); return fails

## The twelve screens of the boss with nine open incidents behind them: one whole picture each, in ms (his screens draw themselves anew four times a second)
func _boss(tree: SceneTree, fails: Array) -> void:
	var rig: Object = load("res://tests/boss_rig_test.gd").new(); var b: BossBrain = await rig.start({"seed": 7}); rig.go(1500.0); BossMode.brain = b; print("open incidents: ", b.incidents.list.size())
	for id in ["incidents", "people", "gates", "systems", "phone", "bar_l", "bar", "bar_r", "sky", "camera", "airport", "next"]:
		var v := SubViewport.new(); v.size = PanelRegistry.P["boss_" + id].res; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(v); var c := PanelScreen.make_content("boss_" + id); v.add_child(c); c.set_process(false)
		for i in 6: c.queue_redraw(); await tree.process_frame
		var base := Time.get_ticks_usec(); for i in 40: await tree.process_frame
		var t := Time.get_ticks_usec(); for i in 40: c.queue_redraw(); await tree.process_frame
		var ms := (Time.get_ticks_usec() - t - (t - base)) / 40000.0; print("boss_%-10s %.2f ms" % [id, ms]); if ms > 12.0: fails.append("boss_%s takes %.1f ms for a picture" % [id, ms])
		v.queue_free()
	BossMode.brain = null; rig.stop()
