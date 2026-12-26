extends RefCounted
## The things in the cab that are not screens: every one must change something real.
var fails: Array[String] = []
func ok(c: bool, t: String) -> void:
	if not c: fails.append(t)

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for i in 10: await tree.process_frame
	if Game.tower == null: return ["the tower did not load"]
	var it: TowerInterior = main.mods.get("interior"); if it == null: return ["interior did not load"]
	Game.start_shift({"seed": 5, "hour": 12.0}); for i in 6: await tree.process_frame
	Sim.running = false; Sim.wx.precip = "none"; Sim.wx.cover = 0.0
	for s in ["b2_gen2", "g_wdir", "timer0", "scenes", "pa_button", "telescope", "museum"]: ok(TowerLayout.SPOTS.has(s), "no place for " + s)
	var u: Building = Game.building
	# breakers of board 2 switch real circuits
	it.controls.b2_desk_ramp.set_value("on"); it.controls.b2_desk_ramp.use(null); await _wait(tree, 0.4); u.step(0.1); ok(u.breakers.desk_ramp == "off" and not u.live("desk_ramp"), "ramp breaker did nothing: %s" % u.breakers.desk_ramp)
	it.controls.b2_desk_ramp.use(null); await _wait(tree, 0.4); u.step(0.1); ok(u.live("desk_ramp"), "ramp desk did not come back")
	# generator 2 starts by its switch
	u.gen2_mode = "OFF"; it.controls.b2_gen2._change("RUN"); ok(u.gen2_mode == "RUN" and u.gen2 != Building.Gen.OFF, "generator 2: %s %s" % [u.gen2_mode, u.gen2]); u.set_gen2_mode("OFF")
	it.controls.b2_ups2._change(false); ok(not u.ups2_on, "battery 2 stays on"); u.set_ups2(true)
	# timers
	it.start_timer(0); ok(it.left[0] == 120.0, "timer"); it.start_timer(0); ok(it.left[0] == 0.0, "timer stops")
	# scenes
	it.set_scene(3); ok(Game.tower.lamp_mode == "red" and Game.tower.room_level.cab == 0.0, "red scene"); it.set_scene(0); ok(Game.tower.room_level.cab == 1.0, "day scene")
	# the technician repairs what he finds
	u.trip("deck_lights"); ok(it.first_fault().get("id", "") == "deck_lights", "technician sees %s" % it.first_fault()); it.call_technician(); ok(not it.tech.is_empty(), "nobody comes"); it.tech.t = 0.05
	await _wait(tree, 0.3); ok(u.breakers.deck_lights == "on" and it.tech.is_empty(), "not mended: %s" % u.breakers.deck_lights)
	ok(it.first_fault().is_empty(), "still a fault: %s" % it.first_fault())
	# sun reaches the building
	await _wait(tree, 0.7); ok(absf(u.hour - Sim.hour) < 0.1, "hour %s" % u.hour); ok(u.sun_kw() > 5.0, "no sun power at noon: %.1f" % u.sun_kw())
	ok(TowerCameras.it != null, "no cameras")
	# telescope
	Game.player.use_telescope(); ok(Game.player.binoculars_on and Game.player.zoom > 12.0, "telescope"); Game.player.set_binoculars(false); ok(Game.player.zoom <= 12.0, "zoom stays")
	main.queue_free(); await tree.process_frame
	return fails

func _wait(tree: SceneTree, s: float) -> void:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t: await tree.process_frame
