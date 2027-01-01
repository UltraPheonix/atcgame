extends Node3D
## Boots the game: builds the world modules, then shows the menu. Also hosts the screenshot harness (see DESIGN.md, tools/gd.sh shot).

const MODULES := {
	"world": "res://world/world.gd", "airfield": "res://airfield/airfield.gd", "aircraft": "res://aircraft/aircraft_layer.gd",
	"tower": "res://tower/tower.gd", "systems": "res://systems/systems.gd", "field": "res://field/airport_systems.gd", "interior": "res://tower/interior/interior.gd", "floors": "res://floors/floors.gd", "player": "res://tower/player.gd", "people": "res://people/people.gd", "hud": "res://ui/hud.gd", "composer": "res://ui/composer.gd", "menu": "res://ui/main_menu.gd", "boss": "res://boss/boss_mode.gd",
}
var mods := {}
var built := {}                          ## how many ms each of them took to load and build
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
	_dress(); Radio.begin(); print("Start: built without a picture")      # tools/try_game.py waits for this line
	if args.has("shot") or args.has("shift") or args.has("mock"): await _harness()

func _wanted() -> Array: return MODULES.keys().filter(func(m: String) -> bool: return (not args.has("mods") or args.mods.split(",").has(m)) and ResourceLoader.exists(MODULES[m]))
## quiet: hidden until the whole airport stands, so that no screen draws its picture before it is needed
func _build(m: String, quiet := false) -> void:
	var t := Time.get_ticks_msec(); var s = load(MODULES[m])
	if s == null or not s.can_instantiate(): push_error("module failed: " + m); return
	var n: Node = s.new(); n.name = m.capitalize(); mods[m] = n
	match m:
		"world": Game.world = n
		"tower": Game.tower = n
		"player": Game.player = n
	if quiet and n is Node3D: n.visible = false
	add_child(n); built[m] = Time.get_ticks_msec() - t
func _dress() -> void:
	if Game.tower != null: preload("res://guide/binder.gd").place_all(Game.tower); Game.tower.add_child(preload("res://tower/coat_hook.gd").new()); _indoors()
	_order()
	_lid(); if TowerFloors.it != null: TowerFloors.it.level_changed.connect(_lid.unbind(1))

## The ceiling of the cab, for the sky behind it (world/sky_half.gdshader): 15 cm above the upper edge of the windows (tower.gd, _make_rain), and 7.75 m from the middle. The walls are 8.1 m away there, but
## from 7.86 m on there is a gap between ceiling and window with only the back of the roof behind it, which is not drawn (tests/sky_lid_test.gd). None while the player is on another floor: the cab is not
## drawn then, and the replay "From the tower" (inquiry/replay_stage.gd) looks at the whole sky from where it would be.
func _lid() -> void:
	if Game.tower == null or Game.world == null: return
	Game.world.sky_mat.set_shader_parameter("lid", Vector4(Airport.TOWER_POS.x, Airport.TOWER_POS.z, Airport.TOWER_POS.y + Airport.CAB_FLOOR_Y + 3.85 + 0.15, 7.75 if Game.tower._rooms_shown else 0.0))

## What lies near is drawn first, so that the card does not work out runways and hills which a desk hides a moment later. Without these numbers the order is that in which the shaders were loaded,
## and that differs from start to start. The engine sorts solid surfaces by render_priority too, although its help speaks only of see-through ones: look again after an update of the engine.
## Only solid surfaces may be in the list (tests/draw_order_test.gd): a see-through one with a number would be painted over the window panes. The scanned plants (airfield/plant) count as see-through
## for the engine, because their edges are smoothed. What is not in the list, planes, vehicles and people, has 0 and comes between the room and the land.
const FIRST := {"core/screen": -50, "systems/hardware/hw": -45, "tower/surf_wood": -40, "tower/surf_wood_f": -40, "tower/surf_metal": -30, "tower/surf_metal_f": -30, "tower/surf_thing": -30, "tower/surf_cloth": -30, "tower/surf_cloth_f": -30, "tower/surf_leaf": -30,
	"tower/surf_in": -20, "tower/surf_in_f": -20, "tower/surf_carpet": -10, "airfield/tower_out": 10, "tower/surf_out": 10, "airfield/structures": 20, "world/trees": 20, "world/buildings": 20, "world/props": 20, "world/cars": 20,
	"airfield/pavement": 30, "world/terrain": 40, "world/sea": 45, "world/range": 50}
func _order() -> void:
	for g: GeometryInstance3D in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var l: Array[Material] = [g.material_override]
		if g is MeshInstance3D and g.mesh != null:
			for i in g.mesh.get_surface_count(): l.append(g.get_active_material(i))
		if g is MultiMeshInstance3D and g.multimesh != null and g.multimesh.mesh != null:
			for i in g.multimesh.mesh.get_surface_count(): l.append(g.multimesh.mesh.surface_get_material(i))
		for m in l:
			if m is ShaderMaterial and m.shader != null and m.render_priority == 0: m.render_priority = FIRST.get(m.shader.resource_path.trim_prefix("res://").trim_suffix(".gdshader"), 0)

## Layer 2 is the inside of the tower: no shadows of clouds (decals on layer 1) and no lightning through the walls (world/weather_fx.gd). What the modules have put up in there belongs on it.
func _indoors() -> void:
	var own := {}; for m: Material in Game.tower.mats.inner.values(): own[m] = true
	for v: GeometryInstance3D in Game.tower.find_children("*", "GeometryInstance3D", true, false): if v.layers == 1 and (v is Label3D or own.has(v.material_override)): v.layers = 2
	for q in [["interior", "BossDesk"], ["field", "AirfieldDesk"]]:
		var n: Node = mods[q[0]].get_node_or_null(q[1]) if mods.has(q[0]) else null
		if n != null: for v: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false): if v.layers == 1: v.layers = 2

# ------------------------------------------------------------------ the start one sees
const WORDS := {"world": "Hills, sea and sky", "airfield": "Runways and taxiways", "aircraft": "Aircraft", "tower": "The tower", "systems": "Power, computers and radios", "field": "Lights, radar and landing beams", "interior": "Desks and screens", "floors": "The lower floors", "people": "Your people", "boss": "The boss desk"}
const Best := preload("res://core/best.gd")
const Ahead := preload("res://core/ahead.gd")
const Meter := preload("res://core/frame_meter.gd")
const CODE := 0.16                       ## share of the bar until all scripts are ready,
const BUILT := 0.45                      ## and for building; the rest is for showing it the first time
const SURFACES := "res://core/shaders.tres"
const SAMPLE := "walter"                 ## one of the colleagues of every day
var surfaces: Resource                   ## every surface of the game, held as long as the game runs: a shader that nobody holds is thrown away with its graphics programs, and the next one who needs it waits for them again
## Builds one part after the other while the picture stays alive. Nothing of the airport is drawn before all of it stands; then it is shown piece by piece, because every new piece makes the
## graphics card prepare its programs, and all at once would be minutes of a frozen black window on a computer that has never run the game.
func _start() -> void:
	get_tree().root.close_requested.connect(_on_close); var search: bool = not args.has("bench") and not Best.settle(); if search: Best.take(Best.ladder(Best.size())[Best.guess(Best.size())])      # before anything is prepared, so that it is prepared for the right level
	var l := LoadingScreen.new(); l.first = str(Settings.get_v("game/prepared")) != _this_build(); add_child(l); var vp := get_viewport(); vp.disable_3d = true; await l.step(0.01, "Good morning")
	var ahead := Ahead.new(); _ahead = ahead; var t0 := Time.get_ticks_msec()
	if not args.has("no-ahead"):             # --no-ahead: to measure what that wins, and a way in if a computer ever stops here
		ahead.begin(PackedStringArray([SURFACES]) + Ahead.people([SAMPLE]))      # all files on several cores, and with the first one all graphics programs
		if not await _compile(ahead, l): _leave(); return
	get_tree().root.close_requested.disconnect(_on_close)
	var t3 := Time.get_ticks_msec(); var want := _wanted(); var last: Array = want.filter(func(m: String) -> bool: return m == "menu"); want = want.filter(func(m: String) -> bool: return m != "menu")
	var took := []
	for i in want.size():
		var w := Time.get_ticks_msec(); await l.step(lerpf(CODE, BUILT, i / float(want.size())), WORDS.get(want[i], "")); w = Time.get_ticks_msec() - w; _build(want[i], true); took.append("%s %.1f (picture %.1f)" % [want[i], built.get(want[i], 0) / 1000.0, w / 1000.0])
	_dress(); surfaces = ahead.take(SURFACES); var later := _later(); ahead.end(); await l.step(BUILT, "Your Mac prepares the graphics" if OS.get_name() == "macOS" else "Preparing the graphics"); var t1 := Time.get_ticks_msec()
	for m in last: _build(m)                  # its camera looks at the airport
	get_tree().paused = true; var parts := _parts(); parts.push_front(later)
	for n: Node3D in parts: n.visible = false
	for m: String in mods: if mods[m] is Node3D: mods[m].visible = true
	vp.disable_3d = false; await l.step(BUILT + 0.02, ""); if vp.get_camera_3d() != null: later.reparent(vp.get_camera_3d(), false)      # only now: until the first picture the camera is still the one of the player, in the tower. And it moves
	var group := 5 if l.first else 60; var i := 0; var slow := []          # a few at a time where every new piece makes the graphics card prepare its programs, more as soon as it goes quickly
	while i < parts.size():
		var now: Array = parts.slice(i, i + group); i += now.size(); var w := Time.get_ticks_msec()
		for n: Variant in now: if is_instance_valid(n): n.visible = true
		await l.step(lerpf(BUILT + 0.03, 0.97, i / float(parts.size())), ""); w = Time.get_ticks_msec() - w; slow.append([w, "%d parts from %s/%s" % [now.size(), now[0].get_parent().name, now[0].name] if is_instance_valid(now[0]) else ""])
		group = mini(group * 2, 120) if w < 80 else maxi(group / 2, 3) if w > 500 else group
	later.queue_free(); get_tree().paused = false; if l.first: await _calm()
	var t2 := Time.get_ticks_msec(); if not args.has("bench"): search = not Best.settle(get_window().size)      # made large or small while it loads: before the menu stood, nobody watched the window. By now it has its real size, and what is known for that is not looked for again
	if search: await Best.search(self, func(share: float, what: String) -> void: await l.step(lerpf(0.97, 1.0, share), what))
	await l.step(1.0, "Welcome to the tower"); if l.first: Settings.data["game/prepared"] = _this_build(); Settings.save_file()
	slow.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0]); print("Start: ", ", ".join(PackedStringArray(took))); print("Start: longest pictures ", ", ".join(PackedStringArray(slow.slice(0, 6).map(func(x: Array) -> String: return "%.1f s %s" % [x[0] / 1000.0, x[1]]))))
	print("Start: built in %.1f s (scripts %.1f), shown after %.1f s, %d parts%s" % [(t1 - t0) / 1000.0, (t3 - t0) / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, parts.size(), ", of this %.1f s to find the best setting" % ((Time.get_ticks_msec() - t2) / 1000.0) if search else ""]); Radio.begin(); l.fade()
	_ahead.ask(Ahead.people(People.ROLES.keys()))      # the people of the first shift, while the player looks at the menu. Whoever is faster waits only for the rest of them
	Bus.shift_started.connect(func(_c: Dictionary) -> void: _ahead.end(), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
## The scripts of all parts, compiled while the files load. To end the program in the middle of that was memory damage: whoever closes the window now is heard, and the game ends as soon as the script at hand is
## ready. Every other way out goes through _exit_tree.
func _compile(ahead: Ahead, l: LoadingScreen) -> bool:
	var tree := get_tree(); if _closing: return false
	tree.auto_accept_quit = false; await ahead.compile(func(share: float) -> bool: await l.step(lerpf(0.01, CODE, share), ""); return not _closing); tree.auto_accept_quit = true; return not _closing
var _ahead: Ahead
var _closing := false
func _on_close() -> void: _closing = true
func _leave() -> void: get_tree().quit()
func _exit_tree() -> void: if _ahead != null: _ahead.halt(); get_tree().auto_accept_quit = true
## What one meets only later, once each, so that its graphics programs are made behind the loading picture as well and not in the middle of a shift: a colleague with hair and a mug, and from the evening with
## the boss the plate behind what one can say, a lamp and the small display; and a turning propeller and the white line behind an airliner high up (turned round: it runs backwards), which the airport behind the menu does not always have. A program belongs to a surface and a form of mesh, and it lives as long as somebody holds the surface: that is "surfaces".
func _later() -> Node3D:
	var n := Node3D.new(); n.name = "Later"; add_child(n); var say := BossWords.new(); var rooms := BossRooms.new(null)
	var disc := MeshInstance3D.new(); disc.mesh = AircraftVisual.rig_of("AT76").discs[0][0][0]; var m := ShaderMaterial.new(); m.shader = AircraftVisual.DISC; disc.material_override = m
	for x: Node3D in [PeopleProps.mug(Color.WHITE), say, rooms, disc, AircraftOverflights.trail()] + ([PeopleLook.build(SAMPLE).root] if PeopleLook.ready_to_use(SAMPLE) else []): n.add_child(x); x.transform = Transform3D(Basis(), Vector3(0, -1, -5))      # the menu looks through a narrow lens: nearer, the mug would be below the picture
	n.get_child(4).rotation.y = PI; rooms.release(); say.visible = true; for x: Node3D in rooms.get_children(): x.position = Vector3.UP
	for x: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false): x.visible = true
	for x: Node3D in rooms.get_children(): x.visible = true
	return n
## The graphics card still makes its best programs in the background while simpler ones already draw: the first start waits for them behind the picture, 8 s at most, so that nothing stumbles afterwards.
func _calm() -> void:
	var seen := -1; var calm := 0; var t := Time.get_ticks_msec()
	while calm < 8 and Time.get_ticks_msec() - t < 8000: await get_tree().process_frame; var n := Meter.compiled(); calm = calm + 1 if n == seen else 0; seen = n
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
## Asked for on the settings page: the picture of the tower covers the trying out
func find_best() -> Dictionary:
	var l := LoadingScreen.new(); add_child(l); var r: Dictionary = await Best.search(self, func(share: float, what: String) -> void: await l.step(share, what)); await l.step(1.0, ""); l.fade(); return r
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
