extends Node3D
## Boots the game: builds the world modules, then shows the menu. Also hosts the screenshot harness (see DESIGN.md, tools/gd.sh shot).

const MODULES := {
	"world": "res://world/world.gd", "airfield": "res://airfield/airfield.gd", "aircraft": "res://aircraft/aircraft_layer.gd",
	"tower": "res://tower/tower.gd", "systems": "res://systems/systems.gd", "field": "res://field/airport_systems.gd", "interior": "res://tower/interior/interior.gd", "floors": "res://floors/floors.gd", "player": "res://tower/player.gd", "people": "res://people/people.gd", "hud": "res://ui/hud.gd", "composer": "res://ui/composer.gd", "menu": "res://ui/main_menu.gd", "boss": "res://boss/boss_mode.gd",
}
var mods := {}
var args := {}

func _ready() -> void:
	Game.main = self; add_child(Trackpad.new())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("panel"): _panel_shot(); return
	var want: Array = MODULES.keys()
	if args.has("mods"): want = args.mods.split(",")
	for m in MODULES:
		if want.has(m) and ResourceLoader.exists(MODULES[m]):
			var s = load(MODULES[m])
			if s == null or not s.can_instantiate(): push_error("module failed: " + m); continue
			var n: Node = s.new(); n.name = m.capitalize(); mods[m] = n
			match m:
				"world": Game.world = n
				"tower": Game.tower = n
				"player": Game.player = n
			add_child(n)
	if Game.tower != null: preload("res://guide/binder.gd").place_all(Game.tower)
	if Game.tower != null: Game.tower.add_child(preload("res://tower/coat_hook.gd").new())
	if args.has("shot") or args.has("shift") or args.has("mock"): await _harness()

func arg_f(k: String, d: float) -> float:
	return float(args[k]) if args.has(k) else d

func arg_v3(k: String, d: Vector3) -> Vector3:
	if not args.has(k): return d
	var p: PackedStringArray = args[k].split(","); return Vector3(float(p[0]), float(p[1]), float(p[2]))

func _start_from_args() -> void:
	var staff := {}
	for p in Airport.POSITIONS: staff[p] = "PLAYER" if args.get("play", "TWR").split(",").has(String(p)) else "AI"
	Game.start_shift({"seed": int(arg_f("seed", 7)), "hour": arg_f("hour", 10.0), "weather": args.get("wx", "fair"), "traffic": arg_f("traffic", 0.7), "minutes": arg_f("minutes", 600.0), "flow": args.get("flow", "WEST"), "events": args.has("events"), "dynamic_weather": false, "staffing": staff})
	if args.has("mock"):
		load("res://core/mock_traffic.gd").populate(); Sim.running = false
	var warp := arg_f("warp", 0.0)
	while warp > 0.0: Sim.step(0.1); warp -= 0.1
	if args.has("select"):
		for ac in Sim.aircraft:
			if ac.callsign == args.select or args.select == "first": Game.select(ac); break

func _harness() -> void:
	if not args.has("menu"): _start_from_args() # the menu runs its own backdrop
	if args.has("shift") and not args.has("shot"): return
	var cam: Camera3D = null
	if args.has("cam") and not args.has("menu"):
		cam = Camera3D.new(); add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.fov = arg_f("fov", 60.0)
		cam.global_position = arg_v3("cam", Vector3(0, 60, 95))
		if args.has("look"): cam.look_at(arg_v3("look", Vector3.ZERO))
		else: cam.rotation_degrees = Vector3(arg_f("pitch", 0.0), -arg_f("yaw", 0.0), 0) # yaw = compass heading
		cam.make_current()
	for i in int(arg_f("frames", 10)):
		await get_tree().process_frame
		if cam: cam.make_current()
	var t0 := Time.get_ticks_msec()
	await RenderingServer.frame_post_draw
	_save(get_viewport(), t0)

func _panel_shot() -> void:
	_start_from_args()
	var d: Dictionary = PanelRegistry.P[args.panel]
	var vp := SubViewport.new(); vp.size = d.res; vp.disable_3d = true; vp.gui_embed_subwindows = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.msaa_2d = Viewport.MSAA_4X
	add_child(vp)
	var c := PanelScreen.make_content(args.panel); vp.add_child(c)
	if args.has("click"): # --click=x,y;x,y  clicks in panel pixels, a few frames apart
		for s in args.click.split(";"):
			for i in 3: await get_tree().process_frame
			var q: PackedStringArray = s.split(","); var px := Vector2(float(q[0]), float(q[1]))
			for down in [true, false]:
				var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.position = px; e.global_position = px; e.pressed = down; vp.push_input(e, true)
	for i in int(arg_f("frames", 6)): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save(vp, Time.get_ticks_msec())

func _save(vp: Viewport, _t0: int) -> void:
	var img := vp.get_texture().get_image()
	img.save_png(args.get("shot", "user://shot.png"))
	print("SHOT ", args.get("shot", ""), " ", img.get_width(), "x", img.get_height(), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " vram_mb=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576)
	get_tree().quit()
