extends RefCounted
## Where the video memory goes: every viewport with its size (what a screen in the tower costs), the largest pictures and meshes that are loaded, and how many reflection probes there are.
##   --suite=memory_list             checks the sums against their limits
##   --suite=memory_list --list=30   prints the largest ones
const MOST_SCREENS := 1150          ## MB for all pictures of screens together at "high", as calculated here
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var bad := []; var n := 0
	for s in OS.get_cmdline_user_args(): if s.begins_with("--list="): n = int(s.get_slice("=", 1))
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); for i in 5: await tree.process_frame
	var v := []; var sum := 0.0; var away := 0.0
	for s: SubViewport in tree.root.find_children("*", "SubViewport", true, false):
		var px := float(s.size.x * s.size.y); var many: int = [1, 2, 4, 8][s.msaa_2d]; var mb := px * (8.0 if s.use_hdr_2d else 4.0) * (1.0 + (many if many > 1 else 0)) / 1048576.0; sum += mb; var far: bool = s.get_parent() is Node3D and not s.get_parent().is_visible_in_tree(); if far: away += mb
		v.append([mb, "%s %s, msaa %d%s%s" % [s.get_parent().name, s.size, many, ", 3D" if not s.disable_3d else "", "   on a floor nobody is on" if far else ""]])
	if away > 1.0: bad.append("%.0f MB for screens on floors nobody is on" % away)
	_top("viewports %d, %.0f MB, of these %.0f MB on floors nobody is on" % [v.size(), sum, away], v, n); if sum > MOST_SCREENS: bad.append("the screens take %.0f MB" % sum)
	var t := []; sum = 0.0; var m := []; var msum := 0.0
	for f: String in load("res://tests/start_files_test.gd").files("res://assets"):
		if not ResourceLoader.has_cached(f): continue
		var r := load(f)
		if r is Texture2D: var i: Image = r.get_image(); var mb := (i.get_data_size() if i != null else 0) / 1048576.0; sum += mb; t.append([mb, "%s %d x %d %s" % [f, r.get_width(), r.get_height(), "" if i == null else "format %d%s" % [i.get_format(), "" if i.has_mipmaps() else " NO MIPMAPS"]]])
	_top("pictures loaded %d, %.0f MB" % [t.size(), sum], t, n)
	var seen := {}
	for g: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		var k: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh != null else null
		if g is MultiMeshInstance3D and g.multimesh != null and not seen.has(g.multimesh): seen[g.multimesh] = 1; var q: MultiMesh = g.multimesh; var mb := q.instance_count * (48 + (16 if q.use_colors else 0) + (16 if q.use_custom_data else 0)) / 1048576.0; msum += mb; m.append([mb, "places of %s, %d times" % [g.get_path(), q.instance_count]])
		if k == null or seen.has(k): continue
		seen[k] = 1; var mb := _mesh(k); msum += mb; m.append([mb, "%s %s" % [k.resource_path if k.resource_path != "" else "(made by a script)", str(g.get_path()).right(70)]])
	_top("meshes %d, %.0f MB" % [m.size(), msum], m, n); print("  reflection probes %d, decals %d, lights %d" % [tree.root.find_children("*", "ReflectionProbe", true, false).size(), tree.root.find_children("*", "Decal", true, false).size(), tree.root.find_children("*", "Light3D", true, false).size()])
	# Forward+ gives each reflection probe a place once and never takes it back: a probe too many does not wait for a free one, it never reflects anything at all
	var probes := tree.root.find_children("*", "ReflectionProbe", true, false).size(); var places := int(ProjectSettings.get_setting("rendering/reflections/reflection_atlas/reflection_count")); if probes > places: bad.append("%d reflection probes and only %d places for them: raise reflection_count in project.godot" % [probes, places])
	# a screen that goes and comes back: its picture is given back, taken again, and its content never notices
	var p: PanelScreen = Game.tower.panels.values()[0]; var c: Vector2 = p.content.size; var fl := TowerFloors.it
	fl._show(&"9"); if p.viewport.size != Vector2i(2, 2): bad.append("the screens of the cab keep their pictures while the player is on floor 9"); if p.content.size != c or p.content.get_viewport_rect().size != Vector2(p.res): bad.append("the content of %s changes its size: %s" % [p.id, p.content.get_viewport_rect().size])
	for i in 60: await tree.process_frame      # they come back a few at a time
	var there := 0; for q: PanelScreen in tree.root.find_children("*", "PanelScreen", true, false): if q.is_visible_in_tree(): there += 1; if q.viewport.size != q.res: bad.append("%s on floor 9 has no picture" % q.id)
	if there < 5: bad.append("only %d screens on floor 9" % there)
	fl._show(&"12"); for i in 60: await tree.process_frame
	if p.viewport.size != p.res: bad.append("the screens of the cab do not come back")
	main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return bad

func _mesh(k: Mesh) -> float:
	var b := 0; var all := [k]; if k is ArrayMesh and k.shadow_mesh != null: all.append(k.shadow_mesh)
	for x: Mesh in all:
		for i in x.get_surface_count():
			var s := RenderingServer.mesh_get_surface(x.get_rid(), i); if s.is_empty(): continue
			for p in ["vertex_data", "attribute_data", "skin_data", "index_data"]: b += s.get(p, PackedByteArray()).size()
			for l: Dictionary in s.get("lods", []): b += l.index_data.size()
	return b / 1048576.0
func _top(what: String, l: Array, n: int) -> void:
	print("  ", what); l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0]); for x: Array in l.slice(0, n): print("    %7.2f MB  %s" % x)
