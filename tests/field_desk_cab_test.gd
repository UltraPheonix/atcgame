extends RefCounted
## Pictures of the airfield desk standing in the cab (needs a display, skipped when headless):
##   xvfb-run godot ... -- --suite=field_desk_cab --out=DIR --shots=walk,seat,phone,panel,card,back --hour=18.2 --wx=fair --mood=0 --up=1 --mods=tower
## up=1: the handset is off the hook and Ops is talking. mood: 0 fine, 3 fog, 4 trouble. player=line: what the player sees with the handset at his ear.
const SHOTS := {"walk": [Vector3(2.7, 51.65, 0.9), Vector3(6.4, 50.75, -0.9), 62], "seat": [Vector3(5.05, 51.62, -0.82), Vector3(6.35, 50.72, -0.82), 78], "phone": [Vector3(5.45, 51.42, -1.72), Vector3(6.30, 50.86, -1.74), 48],
	"panel": [Vector3(5.42, 51.45, -0.14), Vector3(6.32, 50.85, -0.14), 52], "card": [Vector3(5.62, 51.20, -0.72), Vector3(6.06, 50.70, -1.02), 48], "right": [Vector3(5.55, 51.16, 0.42), Vector3(6.10, 50.70, 0.05), 50], "back": [Vector3(4.4, 51.6, 1.9), Vector3(6.4, 50.6, -1.0), 60], "screen": [Vector3(5.45, 51.45, -1.09), Vector3(6.32, 50.85, -1.09), 48], "far": [Vector3(-3.0, 51.6, 0.6), Vector3(7, 50.6, -0.6), 75]}

func run() -> Array:
	if DisplayServer.get_name() == "headless": print("skipped, no display"); return []
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; var bad := []
	RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "tower,player")}; Sim.hour = float(a.get("hour", "18.2")); Sim.wx = WeatherState.from_preset(a.get("wx", "fair")); tree.root.add_child(main)
	for i in 3: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": float(a.get("hour", "18.2")), "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.7}); Sim.time = 900.0; load("res://core/mock_traffic.gd").populate(); Sim.running = false
	var f := AirportField.new(5, Airport.stands.keys()); f.hour = Sim.hour; Game.field = f; f.wind_dir = 262.0; f.wind_kt = 12.0; f.active = {"arr": ["27R"], "dep": ["27L"]}
	for i in 60: f.step(1.0)
	var mood := int(a.get("mood", "0"))
	if mood == 3: f.rvr_ft = 700.0; f.vis_sm = 0.2; f.ceiling_ft = 100.0; f.set_low_vis(true)
	if mood == 4: for x in ["loc_27R_1", "wind_27L", "pump_A", "feed_south", "truck_1", "truck_2"]: f.break_part(x)
	if mood == 4: f.surface["09L/27R"][0].ice = 1.0; f.surface["09L/27R"][1].water = 5.0
	for i in 30: f.step(1.0)
	var desk := AirfieldDesk.it
	if desk == null: desk = load("res://field/desk/desk.gd").new(); main.add_child(desk)
	var cam := Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); cam.fov = 60.0; cam.global_position = Airport.TOWER_POS + Vector3(5.05, 51.6, -0.82); cam.look_at(Airport.TOWER_POS + Vector3(6.35, 50.7, -0.82)); cam.make_current()
	f.order_job("inspect", "09L/27R"); f.order_job("lamps", "09R/27L")
	for i in 60: f.step(1.0)
	if a.has("lid"): desk.lift_cover(true)
	if a.has("up"): desk.phone.zoom = a.has("player"); desk.phone.toggle()
	if a.has("player"): Game.player.go_to_position(&"TWR")
	for i in int(a.get("wait", "30")): await tree.process_frame
	await tree.create_timer(1.6).timeout
	for n in a.get("shots", "seat").split(",", false):
		if n == "player": (Game.player as Node).camera.make_current()
		elif SHOTS.has(n): var s: Array = SHOTS[n]; cam.fov = s[2]; cam.global_position = s[0] + Airport.TOWER_POS; cam.look_at(s[1] + Airport.TOWER_POS); cam.make_current()
		else: bad.append("no shot " + n); continue
		for i in 12: await tree.process_frame
		RenderingServer.render_loop_enabled = true
		for i in 3: await tree.process_frame
		await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/cab_%s%s.png" % [a.get("out", "user://"), n, a.get("tag", "")]); print("SHOT ", n, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)); RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true; main.queue_free(); return bad
