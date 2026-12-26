extends RefCounted
## A short film at the Tower desk: the screens start, you sign on, lean in to the radar, the ground radar loses its feed and comes back.
## xvfb-run godot --write-movie demo.avi --fixed-fps 15 --resolution 854x480 res://tests/runner.tscn -- --suite=demo --mods=world,airfield,aircraft,tower --play=TWR --traffic=0.9 --hour=18.2 --wx=fair
func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gfx="): Settings.set_v("gfx/preset", a.substr(6), false)
	var main: Node3D = load("res://core/main.tscn").instantiate(); tree.root.add_child(main)
	main._start_from_args(); Sim.time_scale = 0.0
	for i in 3000: Sim.step(0.1)
	Sim.time_scale = 2.0
	var tw = Game.tower; var cam := Camera3D.new(); main.add_child(cam); cam.near = 0.03; cam.far = 90000.0; cam.make_current()
	var seat: Transform3D = tw.seat_transform(&"TWR", true)
	var mine := ["asde_twr", "radar_twr", "strips_twr", "command_twr", "voice_twr"]
	for id in mine: tw.panels[id].machine.turn_off(); tw.panels[id].machine.speed = 1.6; tw.panels[id]._warm = 0.0; tw.panels[id]._mat.set_shader_parameter("power", 0.0)
	var asde: PanelScreen = tw.panels.asde_twr; var radar: PanelScreen = tw.panels.radar_twr
	var asp := tree.root.get_visible_rect().size.aspect()
	var up := seat.looking_at(seat.origin + Vector3(0.25, -0.10, -1.0) * 10.0); var desk := seat.looking_at((asde.global_position + radar.global_position) * 0.5 + Vector3(0, 0.12, 0))
	var on_radar := radar.focus_transform(50.0, asp, 0.95); var on_asde := asde.focus_transform(50.0, asp, 0.98)
	var path := [[0.0, up], [1.2, up], [2.6, desk], [6.2, desk], [7.4, on_radar], [9.6, on_radar], [10.8, on_asde], [15.2, on_asde], [16.6, up], [18.0, up]]
	var todo := [
		[1.6, func(): asde.machine.boot(); tw.panels.strips_twr.machine.boot()],
		[2.0, func(): radar.machine.boot(true)],
		[5.6, func(): radar.pointer_button(Vector2(550, 700), MOUSE_BUTTON_LEFT, true); radar.pointer_button(Vector2(550, 700), MOUSE_BUTTON_LEFT, false)],
		[11.6, func(): asde.set_fault(0.45)], [11.9, func(): asde.set_fault(0.1)], [12.2, func(): asde.set_fault(0.75)],
		[12.6, func(): asde.set_fault(0.0); asde.machine.feed = "Surface radar feed A"; asde.machine.lose_signal(2.0)],
	]
	var t := 0.0; var n := 0; var w0 := Time.get_ticks_msec()
	while t < 18.0:
		while not todo.is_empty() and todo[0][0] <= t: todo.pop_front()[1].call()
		for i in path.size() - 1:
			if t >= path[i][0] and t < path[i + 1][0]: cam.global_transform = path[i][1].interpolate_with(path[i + 1][1], smoothstep(0.0, 1.0, (t - path[i][0]) / (path[i + 1][0] - path[i][0])))
		cam.fov = 58.0 if t < 6.2 or t > 16.0 else 50.0
		cam.make_current(); await tree.process_frame
		t += main.get_process_delta_time(); n += 1
		if n % 15 == 0: print("FILM %.1f s, %d ms a frame" % [t, (Time.get_ticks_msec() - w0) / n])
	Sim.running = false
	return []
