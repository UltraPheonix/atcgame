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
	# started as the game, not by a test: with a picture, in small steps
	if scene_file_path != "" and DisplayServer.get_name() != "headless" and not args.has("shot") and not args.has("shift") and not args.has("mock"):
		await _start()
		if args.has("bench"): var bad: Array = await load("res://core/bench.gd").new().run(self, args); for x: String in bad: printerr("BENCH ", x)
		if args.has("bench"): get_tree().quit()
		return
	for m in _wanted(): _build(m)
	_dress(); Radio.begin()
	if args.has("shot") or args.has("shift") or args.has("mock"): await _harness()

func _wanted() -> Array: return MODULES.keys().filter(func(m: String) -> bool: return (not args.has("mods") or args.mods.split(",").has(m)) and ResourceLoader.exists(MODULES[m]))
func _build(m: String) -> void:
	var s = load(MODULES[m])
	if s == null or not s.can_instantiate(): push_error("module failed: " + m); return
	var n: Node = s.new(); n.name = m.capitalize(); mods[m] = n
	match m:
		"world": Game.world = n
		"tower": Game.tower = n
		"player": Game.player = n
	add_child(n)
func _dress() -> void:
	if Game.tower != null: preload("res://guide/binder.gd").place_all(Game.tower); Game.tower.add_child(preload("res://tower/coat_hook.gd").new())

# ------------------------------------------------------------------ the start one sees
const WORDS := {"world": "Hills, sea and sky", "airfield": "Runways and taxiways", "aircraft": "Aircraft", "tower": "The tower", "systems": "Power, computers and radios", "field": "Lights, radar and landing beams", "interior": "Desks and screens", "floors": "The lower floors", "people": "Your people", "boss": "The boss desk"}
const BUILT := 0.45                      ## share of the bar for building, the rest is for showing it the first time
## Builds one part after the other while the picture stays alive. Nothing of the airport is drawn before all of it stands; then it is shown piece by piece, because every new piece makes the
## graphics card prepare its programs, and all at once would be minutes of a frozen black window on a computer that has never run the game.
func _start() -> void:
	var l := LoadingScreen.new(); l.first = str(Settings.get_v("game/prepared")) != _this_build(); add_child(l); var vp := get_viewport(); vp.disable_3d = true; await l.step(0.01, "Good morning")
	var want := _wanted(); var t0 := Time.get_ticks_msec(); var last: Array = want.filter(func(m: String) -> bool: return m == "menu"); want = want.filter(func(m: String) -> bool: return m != "menu")
	var took := []
	for i in want.size():
		await l.step(lerpf(0.02, BUILT, i / float(want.size())), WORDS.get(want[i], "")); var t := Time.get_ticks_msec(); _build(want[i]); took.append("%s %.1f" % [want[i], (Time.get_ticks_msec() - t) / 1000.0])
	_dress(); await l.step(BUILT, "Your Mac prepares the graphics" if OS.get_name() == "macOS" else "Preparing the graphics"); var t1 := Time.get_ticks_msec()
	for m in last: _build(m)                  # its camera looks at the airport
	get_tree().paused = true; var parts := _parts(); for n: Node3D in parts: n.visible = false
	vp.disable_3d = false; await l.step(BUILT + 0.02, "")
	var group := 5 if l.first else 60          # later starts have nothing to prepare, so they need not go slowly
	for i in parts.size():
		if is_instance_valid(parts[i]): parts[i].visible = true
		if i % group == group - 1 or i == parts.size() - 1: await l.step(lerpf(BUILT + 0.03, 0.97, (i + 1.0) / parts.size()), "")
	get_tree().paused = false; await l.step(1.0, "Welcome to the tower"); if l.first: Settings.data["game/prepared"] = _this_build(); Settings.save_file()
	print("Start: ", ", ".join(PackedStringArray(took))); print("Start: built in %.1f s, shown after %.1f s, %d parts" % [(t1 - t0) / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, parts.size()]); Radio.begin(); l.fade()
## Every branch of the airport that can be seen now, large ones in smaller pieces
func _parts() -> Array:
	var o := []
	for m: String in mods:
		if not mods[m] is Node3D: continue
		var c: Array = mods[m].get_children().filter(func(n: Node) -> bool: return n is Node3D and n.visible and not n is Camera3D and not n is Light3D)
		if m == "player" or c.is_empty(): continue
		for n: Node3D in c:
			var g: Array = n.get_children().filter(func(x: Node) -> bool: return x is Node3D and x.visible and not x is Camera3D and not x is Light3D) if n.get_class() == "Node3D" and n.get_script() == null else []; o.append_array(g if g.size() > 3 else [n])
	return o
static func _this_build() -> String: return "%s %s" % [ProjectSettings.get_setting("application/config/version", "0"), RenderingServer.get_video_adapter_name()]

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
