extends RefCounted
## What lies near is drawn first (core/main.gd, FIRST and _order). The list names real shaders, and only such as the engine draws as solid surfaces: see-through ones are sorted by the same number, and one
## with a number would be painted over the window panes. On the finished game: every material of the list has its number, whatever had one before keeps it, and doing it twice changes nothing.
const Main := preload("res://core/main.gd")
## What makes the engine count a surface as see-through (scene_shader_forward_clustered.h, uses_alpha_pass), besides an ALPHA without an edge to cut it at
const CLEAR := ["blend_add", "blend_sub", "blend_mul", "blend_premul_alpha", "depth_draw_never", "depth_test_disabled", "depth_test_inverted", "alpha_to_coverage", "ALPHA_ANTIALIASING_EDGE", "ALPHA_TEXTURE_COORDINATE",
	"hint_screen_texture", "hint_depth_texture", "hint_normal_roughness_texture"]
var bad := []

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	for k: String in Main.FIRST:
		var p := "res://%s.gdshader" % k
		if not ResourceLoader.exists(p): bad.append("no shader " + p); continue
		var c := _text(p)
		for w: String in CLEAR: if w in c: bad.append("%s is see-through for the engine (%s)" % [k, w])
		if RegEx.create_from_string("\\bALPHA\\s*[*+-]?=[^=]").search(c) != null and not "ALPHA_SCISSOR_THRESHOLD" in c: bad.append("%s is see-through" % k)
	var plant := _text("res://airfield/plant.gdshader"); if not CLEAR.any(func(w: String) -> bool: return w in plant): bad.append("the scanned plants are solid now and can have a place in the list")
	# the numbers on the finished game
	RenderingServer.render_loop_enabled = false; var main: Node3D = Main.new(); main.args = {"mods": "world,airfield,aircraft,tower,systems,field,interior,floors,player,boss"}; tree.root.add_child(main); for i in 3: await tree.process_frame
	var got := {}; var own := {}; var wrong := {}; var late := 0; var all := _materials(tree)
	for m: ShaderMaterial in all:
		var k := m.shader.resource_path.trim_prefix("res://").trim_suffix(".gdshader")
		if Main.FIRST.has(k):
			got[k] = got.get(k, 0) + 1
			if m.render_priority != Main.FIRST[k]: wrong[k] = m.render_priority; late += 1
		elif m.render_priority != 0: own[k] = m.render_priority
	var n := 0; for k: String in got: n += got[k]
	print("  %d of %d materials have a place in the order, %d shaders had a number of their own: %s" % [n, all.size(), own.size(), own])
	# a chair and a screen are made a picture later: they have 0 and come between the room and the land
	for k: String in wrong: if wrong[k] != 0: bad.append("%s is drawn at %d, not at %d" % [k, wrong[k], Main.FIRST[k]])
	if late > 8: bad.append("%d materials have no place in the order: they are made after main.gd has given it" % late)
	for k: String in Main.FIRST: if not got.has(k): bad.append("nothing in the game is made of " + k)
	for q: Array in [["airfield/lines", -20], ["airfield/letters", -5], ["airfield/lamps", 20], ["world/rain_glass", 2], ["aircraft/shaft", 5]]: if own.get(q[0]) != q[1]: bad.append("%s was drawn at %d and is now at %s" % [q[0], q[1], own.get(q[0])])
	main._order(); var b4 := all.map(func(m: Material) -> int: return m.render_priority); var t := Time.get_ticks_usec(); main._order(); print("  once more: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	if b4 != all.map(func(m: Material) -> int: return m.render_priority): bad.append("the second time changes the order")
	Game.player = null; main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true; return bad

## The text of a shader with everything it includes, without remarks
func _text(p: String) -> String:
	var out := ""
	for l: String in FileAccess.get_file_as_string(p).split("\n"):
		l = l.get_slice("//", 0) if not l.begins_with("#include") else l
		out += _text(l.get_slice("\"", 1)) if l.begins_with("#include") else l + "\n"
	return out

func _materials(tree: SceneTree) -> Array:
	var o := {}
	for g: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		var l: Array[Material] = [g.material_override]
		if g is MeshInstance3D and g.mesh != null:
			for i in g.mesh.get_surface_count(): l.append(g.get_active_material(i))
		if g is MultiMeshInstance3D and g.multimesh != null and g.multimesh.mesh != null:
			for i in g.multimesh.mesh.get_surface_count(): l.append(g.multimesh.mesh.surface_get_material(i))
		for m in l: if m is ShaderMaterial and m.shader != null: o[m] = true
	return o.keys()
