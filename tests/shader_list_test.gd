extends RefCounted
## core/shaders.tres has every surface of the game: all .gdshader files, and every ready-made material (StandardMaterial3D ...) that a script creates.
##   --suite=shader_list            checks       --suite=shader_list --write     makes the file again (after new shaders or materials)
const OUT := "res://core/shaders.tres"
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false; var bad := []; var list := {}
	for p: String in shaders("res://"): var m := ShaderMaterial.new(); m.shader = load(p); list[p] = m
	var files := list.size(); var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); for i in 5: await tree.process_frame
	Game.start_shift({"seed": 7, "hour": 10.0, "weather": "rain", "minutes": 600.0}); for i in 5: await tree.process_frame
	var seen := {}
	for n: Node in tree.root.find_children("*", "Node", true, false):
		if n is GeometryInstance3D: _take(n.material_override, list, seen); _take(n.material_overlay, list, seen)
		if n is MeshInstance3D: for i in n.get_surface_override_material_count(): _take(n.get_surface_override_material(i), list, seen)
		var ms: Array = [n.mesh] if n is MeshInstance3D or n is CPUParticles3D else [n.multimesh.mesh] if n is MultiMeshInstance3D and n.multimesh != null else [n.draw_pass_1, n.draw_pass_2] if n is GPUParticles3D else []
		if n is GPUParticles3D: _take(n.process_material, list, seen)
		for m: Mesh in ms: if m != null: for i in m.get_surface_count(): _take(m.surface_get_material(i), list, seen)
		if n is CanvasItem: _take(n.material, list, seen)
	print("  %d shader files, %d ready-made materials of %d looked at" % [files, list.size() - files, seen.size()])
	if OS.get_cmdline_user_args().has("--write"):
		var r: Resource = load("res://core/shader_list.gd").new(); var l: Array[Material] = []; var k := list.keys(); k.sort(); for x: String in k: l.append(list[x])
		r.materials = l; var e := ResourceSaver.save(r, OUT); if e != OK: bad.append("cannot write %s: %s" % [OUT, error_string(e)])
		print("  written: %d kB" % (FileAccess.get_file_as_bytes(OUT).size() / 1000))
	elif not ResourceLoader.exists(OUT): bad.append("no " + OUT)
	else:
		var have := {}; for m: Material in load(OUT).materials: have[_key(m)] = 1
		for k: String in list: if not have.has(k): bad.append("%s is not in core/shaders.tres (make it again: --suite=shader_list --write)" % k.left(160))
	Game.to_menu(); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return bad

func _take(m: Material, list: Dictionary, seen: Dictionary) -> void:
	if m == null or seen.has(m): return
	seen[m] = 1; if m.next_pass != null: _take(m.next_pass, list, seen)
	var k := _key(m); if list.has(k): return
	if m is ShaderMaterial: var c := ShaderMaterial.new(); c.shader = m.shader; list[k] = c; return
	var c: Material = m.duplicate(); c.next_pass = null; c.resource_name = ""
	for p in c.get_property_list(): if c.get(p.name) is Texture: c.set(p.name, null)
	list[k] = c
## Two materials with the same key use the same graphics program: the file of the shader, or the switches of a ready-made one (numbers, colours and pictures do not matter)
func _key(m: Material) -> String:
	if m is ShaderMaterial: return "" if m.shader == null else m.shader.resource_path if m.shader.resource_path != "" and not m.shader.resource_path.contains("::") else "code " + m.shader.code.md5_text()
	var o := [m.get_class()]
	for p in m.get_property_list(): if p.usage & PROPERTY_USAGE_STORAGE and p.type in [TYPE_BOOL, TYPE_INT] and not p.name in ["render_priority", "resource_local_to_scene"] and not str(p.name).begins_with("stencil_ref") and m.get(p.name) != ClassDB.class_get_property_default_value(m.get_class(), p.name): o.append("%s=%s" % [p.name, m.get(p.name)])
	return " ".join(PackedStringArray(o))
static func shaders(d: String) -> Array:
	var o := []
	for x in DirAccess.get_directories_at(d): if not x.begins_with(".") and not x in ["tests", "tools", "vendor", "build", "installer"]: o.append_array(shaders(d.path_join(x)))
	for f in DirAccess.get_files_at(d): if f.get_extension() == "gdshader": o.append(d.path_join(f))
	return o
