extends RefCounted
## How fast the game is on this computer, the same way every time: a fixed airport (seed 7), a fixed clock, eight views, one line each. Needs a window and a real graphics card.
##   from the project folder:  godot --path . --fixed-fps 60 --resolution 1920x1080 res://tests/runner.tscn -- --suite=bench --level=high
##   the finished app:         "Halden Tower.app/Contents/MacOS/Halden Tower" --fixed-fps 60 --resolution 1920x1080 -- --bench --level=high     (--fixed-fps ties the clock of the airport to the pictures)
##   --level=low,medium,high (all three without it; ultra too)   --views=tower,boss,...   --pictures=120   --scale=1.0   --out=FILE (the lines again, in a file; in a folder it is called bench.txt)   --mods=... (only these parts)
##   --steady=0   a Mac draws the way Windows does, without MetalFX
##   --off=ssil,ssao,ssr,glow,shadows,msaa,screens,people,clouds,lamps,probes,light (or --off=all): each of them alone switched off in every view, and what that saves
## A line: view, level | frame, script, draw, card: middle / 95 of 100 pictures in ms | draw calls (those for shadows) | video memory.
## On Metal the card has no clock: "~" is the time of the whole frame while the processor waits for the card, "<" says that the card is faster than the processor.

const Meter := preload("res://core/frame_meter.gd")
## id: [what stands in the list, hour, weather, how to look: "sit:SEAT" | level, from, to, upright degrees]
const VIEWS := {
	"tower": ["Tower chair", 10.0, "fair", "sit:TWR"],
	"middle": ["Middle of the cab", 10.0, "fair", &"12", Vector3(0.6, 1.68, 1.6), Vector3(-0.4, 1.0, -7.0), 78.0],
	"catwalk": ["Catwalk", 10.0, "fair", &"12", Vector3(-4.2, 0.75, 7.1), Vector3(-9.5, 0.2, -8.0), 75.0],
	"radar": ["Radar room", 10.0, "fair", &"11", Vector3(3.6, 1.8, 1.6), Vector3(-1.2, 0.8, -5.5), 75.0],
	"monitor": ["Monitoring centre", 10.0, "fair", &"9", Vector3(-2.0, 1.7, 3.0), Vector3(0.3, 1.2, -6.0), 75.0],
	"gates": ["Sunset at the gates", 17.55, "fair", &"out", Vector3(-470.0, 7.0, -118.0), Vector3(-190.0, 9.0, 24.0), 42.0],
	"night": ["Tower chair, night and rain", 22.5, "rain", "sit:TWR"],
	"boss": ["Boss chair, all screens", 16.5, "fair", "sit:BOSS"],
}
const SWITCHES := ["ssil", "ssao", "ssr", "glow", "shadows", "msaa", "screens", "people", "clouds", "lamps", "probes", "light"]
var a := {}
var bad := []
var tree: SceneTree
var vp: Viewport
var cam := Camera3D.new()
var _file: FileAccess
var _keep := {}

## main: core/main.gd with everything built
func run(main: Node3D, args: Dictionary) -> Array:
	a = args; tree = main.get_tree(); vp = main.get_viewport(); var had := Settings.data.duplicate(true); var to: String = a.get("out", ""); if to != "" and DirAccess.dir_exists_absolute(to): to = to.path_join("bench.txt")
	if to != "": _file = FileAccess.open(to, FileAccess.WRITE); if _file == null: bad.append("cannot write " + to)
	Settings.data["gfx/vsync"] = false; Settings.data["gfx/show_fps"] = false; if a.has("steady"): Settings.data["gfx/steady"] = a.steady != "0"
	Settings.data["gfx/render_scale"] = clampf(float(a.get("scale", "1.0")), 0.5, 1.0); if Settings.data.has("gfx/max_fps"): Settings.data["gfx/max_fps"] = "none"
	cam.near = 0.05; cam.far = 90000.0; main.add_child(cam); var s := vp.get_visible_rect().size; var px: Vector2i = vp.size if vp is Window else Vector2i(s)
	_say("BENCH Halden Tower %s, %s, %s (%s), %d x %d, %s%s" % [ProjectSettings.get_setting("application/config/version"), OS.get_name(), RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name(), px.x, px.y, "debug build" if OS.is_debug_build() else "release build", "" if Engine.get_process_frames() > 0 and _fixed() else ", clock not fixed (start with --fixed-fps 60)"])
	for l: String in a.get("level", "low,medium,high").split(",", false):
		if not Settings.CHOICES["gfx/preset"].has(l): bad.append("no level " + l); continue
		Settings.data["gfx/preset"] = l; Bus.settings_changed.emit(); Engine.max_fps = 0; await _views(l)
	Settings.data = had; Bus.settings_changed.emit(); cam.queue_free(); if _file != null: _file.close()
	return bad

static func _fixed() -> bool: return OS.get_cmdline_args().has("--fixed-fps") or Engine.get_main_loop().root.get_process_delta_time() == 1.0 / 60.0

func _views(level: String) -> void:
	var want: PackedStringArray = a.get("views", ",".join(VIEWS.keys())).split(",", false); var warp := float(a.get("warp", "240")); var boss := 0
	for v in want:
		if not VIEWS.has(v): bad.append("no view " + v); continue
		if v == "boss": seed(7); BossMode.demo(warp, {"seed": 7}); boss = 1
		elif boss != 0 or v == want[0]:
			seed(7); boss = 0; Game.start_shift({"seed": 7, "hour": 10.0, "weather": "fair", "dynamic_weather": false, "events": false, "traffic": 0.8, "minutes": 600.0}); for i in int(warp * 10.0): Sim.step(0.1)
		if not await _look(v): continue
		var m := Meter.new(vp); await m.run(int(a.get("pictures", "120"))); var f0 := _line(VIEWS[v][0], level, m)
		var off: PackedStringArray = a.get("off", "").split(",", false); if off.has("all"): off = PackedStringArray(SWITCHES)
		for w in off:
			if not _switch(w, false): bad.append("no switch " + w); continue
			var k := Meter.new(vp); await k.run(int(a.get("pictures", "120")) / 2, 8); _switch(w, true)
			_say("    without %-8s frame %6.2f (%+.2f)   script %5.2f (%+.2f)   draw %5.2f (%+.2f)   card %6.2f (%+.2f)   calls %d (%+d)" % [w, Meter.at(k.frame, 0.5), Meter.at(k.frame, 0.5) - f0[0], Meter.at(k.game, 0.5), Meter.at(k.game, 0.5) - f0[1], Meter.at(k.draw, 0.5), Meter.at(k.draw, 0.5) - f0[2], k.card_time(0.5), k.card_time(0.5) - f0[3], Meter.at(k.calls, 0.5), Meter.at(k.calls, 0.5) - f0[4]])

func _line(view: String, level: String, m: Meter) -> Array:
	var f := [Meter.at(m.frame, 0.5), Meter.at(m.game, 0.5), Meter.at(m.draw, 0.5), m.card_time(0.5), Meter.at(m.calls, 0.5)]; var sign := "" if not m.card.is_empty() else "~" if m.card_known() else "<"
	if m.frame.is_empty(): bad.append("%s: no picture was drawn" % view); return [0.0, 0.0, 0.0, 0.0, 0.0]
	_say("BENCH %-28s %-6s | frame %6.2f / %6.2f | script %5.2f / %5.2f | draw %5.2f / %5.2f | card %s%.2f / %s%.2f | calls %d (shadows %d) | triangles %.2f M | video %d MB (pictures %d, meshes %d)" % [view, level, f[0], Meter.at(m.frame, 0.95), f[1], Meter.at(m.game, 0.95), f[2], Meter.at(m.draw, 0.95), sign, f[3], sign, m.card_time(0.95), f[4],
		RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576])
	return f
func _say(s: String) -> void:
	print(s); if _file != null: _file.store_line(s); _file.flush()

## The clock, the weather and the camera of a view; the player stands there too, because a floor is only drawn for him
func _look(v: String) -> bool:
	var d: Array = VIEWS[v]; Sim.hour = d[1]; Sim.wx = WeatherState.from_preset(d[2]); if Game.world != null: Game.world._snap = true
	if Game.tower == null and str(d[3]).begins_with("sit"): bad.append("%s: no tower" % v); return false
	var fl: Node = TowerFloors.it; var l: StringName = &"12" if d[3] is String or d[3] == &"out" else d[3]
	if fl != null: fl.go(l); await tree.process_frame; await tree.process_frame
	elif l != &"12": bad.append("%s: no floors" % v); return false
	if d[3] is String:
		var id := StringName(d[3].get_slice(":", 1)); if id == &"BOSS" and BossMode.brain == null: bad.append("%s: nobody is the boss" % v); return false
		cam.global_transform = Game.tower.window_transform(id); cam.fov = 50.0
	else:
		var o: Vector3 = Airport.TOWER_POS + Vector3(0, TowerFloors.FLOOR[l], 0) if d[3] != &"out" else Vector3.ZERO; cam.global_position = o + d[4]; cam.look_at(o + d[5]); cam.fov = d[6]
	if Game.player != null: Game.player.global_position = cam.global_position - Vector3(0, 1.68, 0); Game.player.set_physics_process(false); Game.player.visible = false
	for i in 10: cam.make_current(); await tree.process_frame
	return true

## Switches one thing off, or back to what it was
func _switch(w: String, on: bool) -> bool:
	var env: Environment = Game.world.env if Game.world != null and "env" in Game.world else null
	match w:
		"ssil", "ssao", "ssr", "glow": _set_all([env], w + "_enabled", false, on)
		"shadows": _set_all(vp.find_children("*", "Light3D", true, false), "shadow_enabled", false, on)
		"msaa": for p: Array in [["msaa_3d", Viewport.MSAA_DISABLED], ["screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED], ["use_taa", false], ["scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR]]: _set_all([vp], p[0], p[1], on)
		"lamps": _set_all(vp.find_children("*", "OmniLight3D", true, false) + vp.find_children("*", "SpotLight3D", true, false), "visible", false, on)
		"probes": _set_all(vp.find_children("*", "ReflectionProbe", true, false), "visible", false, on)
		"light": _set_all([vp], "debug_draw", Viewport.DEBUG_DRAW_UNSHADED, on)      # what all light together costs: surfaces show only their colour
		"screens": _set_all(vp.find_children("*", "PanelScreen", true, false), "process_mode", Node.PROCESS_MODE_DISABLED, on)
		"people": var p: Node3D = Game.main.mods.get("people") if Game.main != null else null; _set_all([p], "visible", false, on); _set_all([p], "process_mode", Node.PROCESS_MODE_DISABLED, on)
		"clouds":
			if Game.world == null: return true
			_set_all([Game.world], "process_mode", Node.PROCESS_MODE_DISABLED, on); _set_all(Game.world._decals, "visible", false, on); if on: Settings.data["gfx/preset"] = Settings.data["gfx/preset"]; Game.world._on_settings()
			else: Game.world.sky_mat.set_shader_parameter("steps", 1)
		_: return false
	return true
func _set_all(l: Array, prop: String, v: Variant, back: bool) -> void:
	for n: Object in l:
		if n == null: continue
		var k := "%d %s" % [n.get_instance_id(), prop]
		if not back: _keep[k] = n.get(prop); n.set(prop, v)
		elif _keep.has(k): n.set(prop, _keep[k]); _keep.erase(k)
