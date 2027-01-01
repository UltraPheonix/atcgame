extends RefCounted
## The speed of the game on a real graphics card, in a window (core/bench.gd explains the line and all switches):
##   godot --path . --fixed-fps 60 --resolution 1920x1080 res://tests/runner.tscn -- --suite=bench --level=high
##   ... --suite=bench --level=high --views=tower,boss --off=all          what each effect costs
## Without a window it only checks that every view and every switch of the list exists.
func run() -> Array:
	var bench: RefCounted = load("res://core/bench.gd").new(); var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var t0 := Time.get_ticks_msec()
	if DisplayServer.get_name() == "headless": return _dry(bench)
	Settings.data["gfx/preset"] = a.get("level", "low").get_slice(",", 0); RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); if main.mods.has("menu"): main.mods.menu.hide_all()
	for i in 3: await tree.process_frame
	RenderingServer.render_loop_enabled = not a.has("blind"); print("BENCH built in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0)); var bad: Array = await bench.run(main, a); print("BENCH took %.0f s" % ((Time.get_ticks_msec() - t0) / 1000.0)); main.queue_free(); await tree.process_frame; return bad

func _dry(bench: RefCounted) -> Array:
	var bad := []
	for v: String in bench.VIEWS:
		var d: Array = bench.VIEWS[v]; if d.size() != (4 if d[3] is String else 7): bad.append("view %s is not complete" % v)
		if d[3] is StringName and d[3] != &"out" and not TowerFloors.FLOOR.has(d[3]): bad.append("view %s: no floor %s" % [v, d[3]])
	var m: GDScript = bench.Meter; var a := PackedFloat32Array([5, 1, 4, 2, 3]); if m.at(a, 0.5) != 3.0 or m.at(a, 0.95) != 5.0 or m.at(PackedFloat32Array(), 0.5) != 0.0: bad.append("the middle of 1 to 5 is %s, the slow one %s" % [m.at(a, 0.5), m.at(a, 0.95)])
	return bad
