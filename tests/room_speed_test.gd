extends RefCounted
## What the graphics card is asked to draw for the inside of the tower, from every chair and standing on every floor (needs a display, skipped when headless). The numbers do not
## depend on the size of the picture or on the card, so a tiny window will do:
##   xvfb-run -s "-screen 0 320x180x24" godot --resolution 320x180 ... res://tests/runner.tscn -- --suite=room_speed --hour=15 [--views=TWR,BOSS] [--parts] [--out=DIR]
## calls: draw calls in the picture (depth and colour) + in shadow maps; tris: thousands of triangles. --parts: what goes away without each part of the building. --out: also saves the pictures.
const VIEWS := {
	"TWR": ["12", "sit:TWR"], "GND": ["12", "sit:GND"], "DEL": ["12", "sit:DEL"], "APP": ["11", "sit:APP"], "BOSS": ["12", "sit:BOSS"],
	"middle": ["12", Vector3(0.4, 1.70, 2.3), Vector3(1.5, 0.9, -6.0), 72.0], "east": ["12", Vector3(1.9, 1.70, -4.6), Vector3(4.9, 0.8, -4.6), 72.0], "back": ["12", Vector3(1.6, 1.70, -4.4), Vector3(-1.5, 0.8, 5.0), 72.0], "stairs": ["12", Vector3(3.4, 1.70, 3.5), Vector3(-3.0, -2.0, 3.5), 72.0],
	"radar": ["11", Vector3(3.2, 1.70, 1.4), Vector3(-2.5, 1.0, -5.0), 72.0], "plant": ["11", Vector3(3.6, 1.70, 5.2), Vector3(-3.0, 1.0, 5.6), 72.0],
	"10": ["10", Vector3(3.8, 1.70, 2.4), Vector3(-2.0, 0.9, -4.0), 72.0], "9": ["9", Vector3(3.6, 1.70, 1.0), Vector3(-2.0, 0.9, -5.0), 72.0], "8": ["8", Vector3(3.8, 1.70, 2.0), Vector3(-2.5, 0.8, -4.0), 72.0], "7": ["7", Vector3(3.8, 1.70, 1.0), Vector3(-2.5, 0.8, -4.0), 72.0], "B": ["B", Vector3(5.5, 1.70, 3.0), Vector3(-5.0, 1.0, -3.0), 72.0], "Roof": ["Roof", Vector3(2.6, 1.70, 2.6), Vector3(-2.0, 1.5, -2.0), 72.0],
}
var a := {}
var tree: SceneTree
var cam: Camera3D

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop(); await tree.process_frame
	Settings.data["gfx/preset"] = a.get("q", "high")
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "tower,systems,field,interior,floors,player,boss")}
	Sim.hour = float(a.get("hour", "15")); Sim.wx = WeatherState.from_preset(a.get("wx", "fair")); RenderingServer.render_loop_enabled = false
	tree.root.add_child(main); for i in 3: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": float(a.get("hour", "15")), "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": 0.5}); Sim.running = false
	cam = Camera3D.new(); cam.near = 0.05; cam.far = 9000.0; main.add_child(cam); for i in 40: await tree.process_frame
	if not a.has("out"): print("plain: %d materials" % _plain(tree.root)); await tree.process_frame
	RenderingServer.directional_shadow_atlas_set_size(1024, true); tree.root.positional_shadow_atlas_size = 1024; tree.root.msaa_3d = Viewport.MSAA_DISABLED
	var fl: Node = main.mods.get("floors"); var vp := tree.root.get_viewport_rid()
	for v: String in a.get("views", ",".join(PackedStringArray(VIEWS.keys()))).split(","):
		var q: Array = VIEWS[v]; if fl != null: fl.go(StringName(q[0])); await tree.process_frame
		if q[1] is String: cam.global_transform = Game.tower.seat_transform(StringName(String(q[1]).get_slice(":", 1)), true); cam.fov = 60.0
		else: var up := Airport.TOWER_POS + Vector3(0, TowerFloors.FLOOR[StringName(q[0])], 0); cam.fov = q[3]; cam.global_position = q[1] + up; cam.look_at(q[2] + up)
		if Game.player != null: Game.player.global_position = cam.global_position - Vector3(0, 1.68, 0); Game.player.set_physics_process(false); Game.player.visible = false; if Game.player.camera != null: Game.player.camera.global_transform = cam.global_transform
		cam.make_current(); for i in 30: await tree.process_frame; cam.make_current()
		var n: Array = await _draw(vp, 4 if a.has("out") else 3); print("ROOM %-7s %s" % [v, _say(n)])
		if a.has("out"): tree.root.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, v, a.get("hour", "15")])
		if a.has("parts"): await _parts(main, vp, n)
	main.queue_free(); await tree.process_frame; return []

## The numbers need no beauty: every material becomes a grey one of its own (as see-through as before), so that nothing has to be compiled or loaded onto the card.
var grey := {}
var _solid := Shader.new()
var _glass := Shader.new()
func _plain(n: Node) -> int:
	_solid.code = "shader_type spatial; void fragment() { ALBEDO = vec3(0.5); }"; _glass.code = "shader_type spatial; void fragment() { ALBEDO = vec3(0.5); ALPHA = 0.5; }"
	for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		if m.material_override != null: m.material_override = _grey(m.material_override)
		elif m is MeshInstance3D and m.mesh != null: for s in m.mesh.get_surface_count(): m.set_surface_override_material(s, _grey(m.get_active_material(s)))
	for e: WorldEnvironment in n.find_children("*", "WorldEnvironment", true, false): e.environment.ssr_enabled = false; e.environment.ssil_enabled = false; e.environment.ssao_enabled = false; e.environment.glow_enabled = false
	return grey.size()
func _grey(m: Material) -> Material:
	if grey.has(m): return grey[m]
	if m in grey.values(): return m
	var g := ShaderMaterial.new(); g.render_priority = m.render_priority if m != null else 0; var see := false
	if m is ShaderMaterial and m.shader != null: var c: String = m.shader.code; see = RegEx.create_from_string("\\bALPHA\\s*[=*]").search(c) != null and not "ALPHA_SCISSOR" in c or "blend_add" in c
	elif m is BaseMaterial3D: see = m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	g.shader = _glass if see else _solid; grey[m] = g; return g

func _draw(vp: RID, frames: int) -> Array:
	RenderingServer.render_loop_enabled = true
	for i in frames: await tree.process_frame; cam.make_current()
	await RenderingServer.frame_post_draw
	var o := []
	for t in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]: for i in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME]: o.append(RenderingServer.viewport_get_render_info(vp, t, i))
	RenderingServer.render_loop_enabled = false; return o

static func _say(n: Array) -> String: return "calls %5d + %5d shadow = %5d | tris %5dk + %5dk | objects %5d + %5d" % [n[0], n[3], n[0] + n[3], n[1] / 1000, n[4] / 1000, n[2], n[5]]

## Everything in the tower that is drawn, taken away branch by branch.
func _parts(main: Node, vp: RID, all: Array) -> void:
	var g := {}
	for m in main.find_children("*", "GeometryInstance3D", true, false) + Game.tower.find_children("*", "GeometryInstance3D", true, false):
		if not m.is_visible_in_tree(): continue
		var p := String(main.get_path_to(m)).split("/"); var k := p[0] + "/" + (p[1].get_slice("__", 0) if p.size() > 1 else ""); if k.contains("@"): k = p[0] + "/loose"
		if k.begins_with("Tower/Panel_"): k = "Tower/Panel_*"
		if k in ["Systems/Room", "Systems/Startup", "Floors/Machines"] and p.size() > 2: k += "/" + ("*" if p[2].contains("@") else p[2])
		if not m in g.get_or_add(k, []): g[k].append(m)
	var rows := []
	for k in g:
		for m in g[k]: m.set_meta("was", m.visible); m.visible = false
		var n: Array = await _draw(vp, 1); rows.append([all[0] - n[0] + all[3] - n[3], k, all[0] - n[0], all[3] - n[3], (all[1] - n[1]) / 1000, (all[4] - n[4]) / 1000, g[k].size()])
		for m in g[k]: m.visible = m.get_meta("was")
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for r in rows: if r[0] != 0: print("   PART %-34s calls %4d + %4d | tris %4dk + %4dk | nodes %d" % [r[1], r[2], r[3], r[4], r[5], r[6]])
