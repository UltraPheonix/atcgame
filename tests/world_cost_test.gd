extends RefCounted
## What the airport, the land and the planes cost to draw, from the places where somebody looks at them. Headless it checks the rules that keep it cheap (_rules); with a display it counts:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-method forward_plus --resolution 1920x1080 res://tests/runner.tscn -- --suite=world_cost --hours=13,17.6,22
## Options: --q=high (preset), --wx=fair, --views=tower,boss, --traffic=1.0 --warp=1500 (seconds of work before the picture is frozen), --nodes (what every part costs, per view: slow), --res=640 (pretend this width: the count
##   itself is always made for the full window, only the pixels are few), --out=DIR (pictures at full size, slow), --tag=before
## The same seed gives the same traffic, so two runs can be compared line by line.

## eye, what it looks at, upright degrees. TWR and BOSS sit as in tower/layout.gd.
const VIEWS := {
	"tower": [Vector3(1.1, 51.46, -5.52), Vector3(1.1, 46.5, -60.0), 60.0], "boss": [Vector3(-0.11, 51.9, -2.2), Vector3(-0.11, 47.5, -60.0), 60.0], "catwalk": [Vector3(-4.2, 50.75, -8.2), Vector3(-60.0, 40.0, -40.0), 70.0],
	"apron": [Vector3(-150.0, 9.0, -20.0), Vector3(60.0, 2.0, -62.0), 60.0], "aerial": [Vector3(300.0, 420.0, 700.0), Vector3(0.0, 0.0, -300.0), 60.0], "bino": [Vector3(1.1, 51.68, -5.42), Vector3(430.0, 0.0, -330.0), 9.0], "north": [Vector3(4.0, 51.68, -5.0), Vector3(300.0, 36.0, -500.0), 60.0],
}

func run() -> Array:
	if DisplayServer.get_name() == "headless": return await _rules()
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var main := await stage(tree, a); var root := tree.root; var rid := root.get_viewport_rid()
	var cam := Camera3D.new(); main.add_child(cam); cam.near = 0.05; cam.far = 90000.0; cam.make_current()
	if a.has("out"): DirAccess.make_dir_recursive_absolute(a.out)
	var tag: String = a.get("tag", ""); _nodes(main, tag); var cheap := not a.has("out")
	if cheap: # nothing that is switched off here changes a count, it only saves waiting: small shadow maps, no smoothing, no effects over the finished picture
		RenderingServer.directional_shadow_atlas_set_size(256, true); RenderingServer.viewport_set_msaa_3d(rid, RenderingServer.VIEWPORT_MSAA_DISABLED); var e: Environment = Game.world.env; e.ssao_enabled = false; e.ssil_enabled = false; e.ssr_enabled = false; e.glow_enabled = false
	for h in str(a.get("hours", "13")).split(","):
		Sim.hour = float(h); Game.world._snap = true; Bus.lighting_changed.emit(Game.lighting); var first := true
		for n: String in str(a.get("views", ",".join(VIEWS.keys()))).split(","):
			var v: Array = VIEWS[n]; cam.fov = v[2]; cam.global_position = v[0] + (Airport.TOWER_POS if n != "aerial" and n != "apron" else Vector3.ZERO); cam.look_at(v[1] + (Airport.TOWER_POS if n in ["tower", "boss", "catwalk", "north"] else Vector3.ZERO))
			RenderingServer.viewport_set_scaling_3d_scale(rid, 0.12)      # past the property on purpose: whoever asks for the size of the picture still hears the full one
			for i in (24 if first else 4): await tree.process_frame
			first = false; await RenderingServer.frame_post_draw; var c := count(rid); print("COST %s %s h=%s  visible: draws %d objects %d prims %d   shadow: draws %d objects %d prims %d   transparent objects %d   shadow lights %d" % ([tag, n, h] + c + [_clear_things(main, cam), _shadow_lights(main)]))
			if a.has("nodes"): await _each(tree, main, rid, n)
			if a.has("out"):
				RenderingServer.viewport_set_scaling_3d_scale(rid, 1.0); RenderingServer.viewport_set_measure_render_time(rid, true); var least := INF
				for i in int(a.get("frames", "2")): await RenderingServer.frame_post_draw; least = minf(least, RenderingServer.viewport_get_measured_render_time_gpu(rid)) if i > 1 else INF
				if least < INF: print("TIME %s %s h=%s  %.0f ms for a picture (shortest)" % [tag, n, h, least])
				RenderingServer.viewport_set_measure_render_time(rid, false); root.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, n, h]); print("SHOT %s %s" % [n, h])
	print("MEMORY %s textures %d MB, buffers %d MB, objects %d" % [tag, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576, Performance.get_monitor(Performance.OBJECT_COUNT)])
	main.queue_free(); return []

## [draws, objects, primitives] of what is seen and the same of all shadow maps
static func count(rid: RID) -> Array:
	var o := []
	for t in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		for k in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME]: o.append(RenderingServer.viewport_get_render_info(rid, t, k))
	return o

## A busy hour from a fixed seed, worked off by the computer and then frozen.
static func stage(tree: SceneTree, a := {}) -> Node3D:
	Settings.data["gfx/preset"] = a.get("q", "high"); Settings.data["gfx/vsync"] = false; seed(5)
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,field")}; tree.root.add_child(main); main.args.erase("out")
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "AI"
	Game.start_shift({"seed": int(a.get("seed", "7")), "hour": float(str(a.get("hours", "13")).split(",")[0]), "weather": a.get("wx", "fair"), "dynamic_weather": false, "events": false, "traffic": float(a.get("traffic", "1.0")), "staffing": staff, "minutes": 600.0})
	seed(5); for i in int(float(a.get("warp", "1500")) * 10.0): Sim.step(0.1); Radio._process(0.1)
	Sim.running = false; await tree.process_frame; print("STAGE %d aircraft, %d of them on the ground, %d that stay for days, %d vehicles" % [Sim.aircraft.size(), Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.on_ground).size(), LongStay.list.size(), Sim.vehicles.size()]); return main

func _drawn(main: Node, out: Array) -> void:
	for c in main.get_children():
		if c is GeometryInstance3D: out.append(c)
		_drawn(c, out)

func _nodes(main: Node3D, tag: String) -> void:
	for m: String in main.mods:
		var l := []; _drawn(main.mods[m], l); var multi := l.filter(func(x): return x is MultiMeshInstance3D).size(); var on := l.filter(func(x): return x.is_visible_in_tree())
		print("NODES %s %s: %d drawn nodes (%d of them many at once), %d switched on, %d cast shadows, %d of those switched on without an end in the distance" % [tag, m, l.size(), multi, on.size(), on.filter(func(x): return x.cast_shadow != 0).size(), on.filter(func(x): return x.visibility_range_end <= 0.0).size()])

static func see_through(g: GeometryInstance3D) -> bool:
	var m: Material = g.material_override
	if m == null and g is MeshInstance3D and g.mesh != null and g.mesh.get_surface_count() > 0: m = g.get_active_material(0)
	if m == null and g is MultiMeshInstance3D and g.multimesh != null and g.multimesh.mesh != null and g.multimesh.mesh.get_surface_count() > 0: m = g.multimesh.mesh.surface_get_material(0)
	if m is ShaderMaterial and m.shader != null: var code: String = m.shader.code; return code.contains("blend_add") or code.contains("ALPHA") and not code.contains("ALPHA_SCISSOR") and not code.contains("ALPHA_ANTIALIASING")
	return m is BaseMaterial3D and m.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS]

static func in_view(g: GeometryInstance3D, planes: Array, eye: Vector3) -> bool:
	var b := g.global_transform * g.get_aabb(); if g.custom_aabb.size != Vector3.ZERO: b = g.global_transform * g.custom_aabb
	if g.visibility_range_end > 0.0 and b.get_center().distance_to(eye) > g.visibility_range_end: return false
	for p: Plane in planes: if p.distance_to(b.get_support(-p.normal)) > 0.0: return false
	return true

func _clear_things(main: Node, cam: Camera3D) -> int:
	var l := []; _drawn(main, l); var fr := cam.get_frustum(); return l.filter(func(x: GeometryInstance3D) -> bool: return x.is_visible_in_tree() and see_through(x) and in_view(x, fr, cam.global_position)).size()

func _shadow_lights(main: Node) -> int:
	return main.find_children("*", "Light3D", true, false).filter(func(l: Light3D) -> bool: return l.is_visible_in_tree() and l.shadow_enabled and l.light_energy > 0.0).size()

## Takes one part away after the other and says what that saves.
func _each(tree: SceneTree, main: Node3D, rid: RID, view: String) -> void:
	var groups := {}; for m: String in main.mods: _parts(main.mods[m], [m], groups)
	await RenderingServer.frame_post_draw; var full := count(rid); var rows := []
	for g: String in groups:
		for n: Node3D in groups[g]: RenderingServer.instance_set_visible(n.get_instance(), false)
		await RenderingServer.frame_pre_draw; await RenderingServer.frame_post_draw; var c := count(rid); rows.append([g, groups[g].size()] + range(6).map(func(i: int) -> int: return full[i] - c[i]))
		for n: Node3D in groups[g]: RenderingServer.instance_set_visible(n.get_instance(), n.is_visible_in_tree())
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[4] + x[7] > y[4] + y[7])
	for r in rows: if r[2] + r[4] + r[5] + r[7] != 0: print("PART %s %-42s x%-4d visible: draws %4d objects %4d prims %8d   shadow: draws %4d objects %4d prims %8d" % ([view] + r))

func _parts(n: Node, path: Array, groups: Dictionary) -> void:
	for c in n.get_children():
		var p := path + [String(c.name).trim_prefix("@").get_slice("_", 0).get_slice("@", 0).rstrip("0123456789")]
		if c is GeometryInstance3D and c.is_visible_in_tree(): groups.get_or_add("/".join(p.slice(0, 3)), []).append(c)
		_parts(c, p, groups)

## Headless: what keeps it cheap must stay so. Limits lie a little above what there is.
func _rules() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var bad := []; var main := await stage(tree, {"warp": "400"}); var cam := Camera3D.new(); main.add_child(cam); cam.fov = 60.0; cam.far = 90000.0; cam.make_current(); cam.global_position = Airport.TOWER_POS + VIEWS.tower[0]; cam.look_at(Airport.TOWER_POS + VIEWS.tower[1])
	for i in 40: await tree.process_frame
	var land := 0; var sea := 0; var pieces := 0
	for c in Game.world.scenery.get_children():
		if c is MeshInstance3D and (String(c.name).begins_with("terrain_") or String(c.name).begins_with("range_")): land += _tris(c.mesh); pieces += 1
		if c is MeshInstance3D and String(c.name).begins_with("sea_"): sea += _tris(c.mesh)
	if land == 0 or land > 200000: bad.append("the land has %d triangles" % land)
	if sea == 0 or sea > 12000: bad.append("the sea has %d triangles" % sea)
	var layer: Node = main.mods.aircraft; var most := 0; var wide := []; var idle := 0; var casters := 0; var all := []; _drawn(main, all)
	for ac in layer.visuals: var l := []; _drawn(layer.visuals[ac].vis.model, l); var on := l.filter(func(x: GeometryInstance3D) -> bool: return x.is_visible_in_tree()).size(); most = maxi(most, on)
	if layer.visuals.is_empty() or most > 8: bad.append("one plane is drawn in %d pieces" % most)
	for v: GroundVehicleVisual in layer.find_children("*", "GroundVehicleVisual", true, false):
		var on := v.get_children().filter(func(x: Node) -> bool: return x is MeshInstance3D and x.visible).size(); if v.is_visible_in_tree() and not v.close and v.stowed and v.kind != "person" and on > (2 if v.movers.has("towbar") else 1): idle += 1
	if idle > 0: bad.append("%d vehicles far away are drawn in pieces" % idle)
	for g: GeometryInstance3D in all: # what throws a shadow and is as wide as the airport is drawn again for each of the four steps of the sun's shadow
		if not g.is_visible_in_tree() or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: continue
		casters += 1; var b := g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else ((g as MultiMeshInstance3D).multimesh.custom_aabb if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh.custom_aabb.size != Vector3.ZERO else g.get_aabb()); if maxf(b.size.x, b.size.z) > 1300.0: wide.append(String(g.name))
	for n: String in wide: if not n in ["FarShadows", "Far", "Near_fir", "Near_broad", "Near_bush_a", "Near_bush_b"] and not n.begins_with("trees_"): bad.append("%s throws a shadow and is as wide as the whole airport" % n)
	print("RULES land %d triangles in %d pieces, sea %d; a plane in %d pieces at most; %d things throw shadows, wide ones: %s" % [land, pieces, sea, most, casters, wide]); main.queue_free(); return bad

static func _tris(m: Mesh) -> int:
	var n := 0; for i in m.get_surface_count(): n += (m as ArrayMesh).surface_get_array_index_len(i) / 3
	return n
