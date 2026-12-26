extends RefCounted
## A film of the game as it is today, with stills. On a Mac:
## Godot --path . --write-movie tour.avi --fixed-fps 30 res://tests/runner.tscn -- --suite=tour --stills=/folder --mods=world,airfield,aircraft,tower --play=TWR --traffic=0.95 --hour=17.6 --wx=fair
var tree: SceneTree
var main: Node3D
var cam: Camera3D
var stills := ""
var t := 0.0
var todo := []

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stills="): stills = a.substr(9)
	main = load("res://core/main.tscn").instantiate(); tree.root.add_child(main)
	main._start_from_args(); Sim.time_scale = 0.0
	cam = Camera3D.new(); main.add_child(cam); cam.near = 0.05; cam.far = 90000.0
	var tw = Game.tower
	tw.set_room_light(1.0, "cab"); tw.set_room_light(0.6, "radar"); tw.set_lamps("warm")
	for i in 2400: Sim.step(0.1)
	# ---- 1. a landing, from the grass beside the runway
	var ac := _next_landing(0.13)
	Sim.time_scale = 1.0
	if ac:
		var r: String = ac.approach_runway; var d := Units.dir(Airport.RWY[r].hdg); var p: Vector3 = Airport.RWY[r].thr + d * 420.0
		var side := Vector3(p.x, 2.4, p.z + 62.0)
		await _shot(9.0, func(_k): cam.global_position = side; cam.fov = clampf(3300.0 / maxf(cam.global_position.distance_to(ac.pos), 40.0), 9.0, 50.0); cam.look_at(ac.pos + Vector3(0, 3, 0) + d * 6.0), [[0.62, "landing"]])
	# ---- 2. over the gates
	var a0 := Vector3(330, 46, -20); var a1 := Vector3(190, 60, 30)
	await _shot(5.0, func(k): cam.fov = 52.0; cam.global_position = a0.lerp(a1, k); cam.look_at(Vector3(-120, 6, -160).lerp(Vector3(-200, 12, -260), k)), [[0.5, "gates"]])
	# ---- 3. up the stairs, across the room, down into the chair
	var enter: Transform3D = tw.spawn_transform(); var seat: Transform3D = tw.seat_transform(&"TWR", true); var asde: PanelScreen = tw.panels.asde_twr; var radar: PanelScreen = tw.panels.radar_twr
	var mine := ["asde_twr", "radar_twr", "strips_twr", "voice_twr"]
	for id in mine: var q: PanelScreen = tw.panels[id]; q.machine.turn_off(); q.machine.speed = 1.5; q._warm = 0.0; q._mat.set_shader_parameter("power", 0.0)
	var desk := seat.looking_at((asde.global_position + radar.global_position) * 0.5 + Vector3(0, 0.10, 0))
	todo = [[3.6, func(): asde.machine.boot(); tw.panels.strips_twr.machine.boot(); tw.panels.voice_twr.machine.boot()], [3.9, func(): radar.machine.boot(true)]]
	await _shot(5.0, func(k): cam.fov = 66.0; cam.global_transform = enter.interpolate_with(desk, smoothstep(0.12, 0.95, k)), [[0.02, "cab"], [0.98, "desk_starting"]])
	todo = [[2.4, func(): _touch(radar, Vector2(550, 700))]]
	await _shot(3.4, func(_k): cam.global_transform = desk, [[0.55, "sign_on"], [0.98, "desk"]])
	# ---- 4. leaning in to both screens; the ground radar loses its feed and comes back
	var asp := tree.root.get_visible_rect().size.aspect(); var on_radar := radar.focus_transform(46.0, asp, 0.92); var on_asde := asde.focus_transform(46.0, asp, 0.97)
	await _shot(4.0, func(k): cam.fov = lerpf(66.0, 46.0, smoothstep(0.0, 0.35, k)); cam.global_transform = desk.interpolate_with(on_radar, smoothstep(0.0, 0.35, k)), [[0.8, "radar"]])
	todo = [[2.2, func(): asde.set_fault(0.5)], [2.5, func(): asde.set_fault(0.1)], [2.7, func(): asde.set_fault(0.8)], [3.0, func(): asde.set_fault(0.0); asde.machine.feed = "Ground radar"; asde.machine.lose_signal(1.8)]]
	await _shot(6.2, func(k): cam.global_transform = on_radar.interpolate_with(on_asde, smoothstep(0.0, 0.2, k)), [[0.33, "ground_radar"], [0.62, "no_signal"]])
	# ---- 5. night and rain
	Sim.hour = 21.4; Sim.wx = WeatherState.from_preset("rain"); Bus.weather_changed.emit(Sim.wx); tw.set_room_light(0.25, "cab")
	for i in 90: Sim.time_scale = 0.0; cam.global_transform = desk; cam.make_current(); await tree.process_frame     # let the light and the wet ground settle (cut out of the film)
	Sim.time_scale = 1.0; ac = _next_landing(1.6); Sim.time_scale = 1.0
	print("CUT %.2f to %.2f" % [t, t + 90.0 * main.get_process_delta_time()])
	var stand: Transform3D = tw.seat_transform(&"TWR", false); var look := stand.looking_at(stand.origin + Vector3(0.45, -0.13, -1.0) * 10.0)
	await _shot(5.5, func(k): cam.fov = 60.0; cam.global_transform = stand.looking_at(stand.origin + Vector3(0.1, -0.16, -1.0) * 10.0).interpolate_with(look, smoothstep(0.0, 1.0, k)), [[0.6, "night_rain"]])
	Sim.running = false
	return []

func _touch(p: PanelScreen, px: Vector2) -> void:
	p.pointer_button(px, MOUSE_BUTTON_LEFT, true); p.pointer_button(px, MOUSE_BUTTON_LEFT, false)

## Runs the simulation forward until somebody is this many miles from landing.
func _next_landing(nm: float) -> Aircraft:
	for i in 6000:
		for a: Aircraft in Sim.aircraft:
			if a.phase == Aircraft.Phase.FINAL and a.approach_runway != "":
				a.cleared_land = true          # nobody sits at the Tower desk while we film
				var d := -Airport.rwy_local(a.approach_runway, a.pos).x / Units.M_PER_NM
				if d < nm and d > nm - 0.05: return a
		Sim.step(0.1)
	return null

func _shot(seconds: float, move: Callable, pics: Array) -> void:
	var s := 0.0
	while s < seconds:
		while not todo.is_empty() and todo[0][0] <= s: todo.pop_front()[1].call()
		move.call(s / seconds); cam.make_current()
		await tree.process_frame
		if not pics.is_empty() and s / seconds >= pics[0][0]:
			var n: String = pics.pop_front()[1]
			if stills != "": await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_jpg("%s/%s.jpg" % [stills, n], 0.9); print("STILL ", n)
		var dt := main.get_process_delta_time(); s += dt; t += dt
	todo = []
	print("SCENE ends at %.2f" % t)
