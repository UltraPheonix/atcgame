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
	return fails
