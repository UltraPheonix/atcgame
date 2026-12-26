extends SceneTree
## Offline step after tools/make_world.py: packs tools/cache/world/* into assets/world/world.res.
## AGENT=environment tools/gd.sh raw --headless --script res://world/bake_world.gd -- /abs/repo/tools/cache/world /abs/repo/assets/world/world.res
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2: print("usage: -- <cache dir> <output .res>"); quit(1); return
	var dir: String = a[0]; var d := WorldData.new()
	var mj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/mesh.json"))
	var sc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/scatter.json"))
	for k in ["terrain", "sea"]:
		for i in mj[k].size(): d.meshes["%s_%02d" % [k, i]] = _mesh(dir, "%s_%02d" % [k, i], false)
	for n in sc.meshes: d.meshes[n] = _mesh(dir, n, true)
	for n in sc:
		if n == "meshes": continue
		d.info[n] = sc[n]
		if FileAccess.file_exists(dir + "/" + n + ".f32"): d.buffers[n] = FileAccess.get_file_as_bytes(dir + "/" + n + ".f32").to_float32_array()
	var e := ResourceSaver.save(d, a[1], ResourceSaver.FLAG_COMPRESS)
	print("baked ", a[1], " err ", e, " meshes ", d.meshes.size(), " buffers ", d.buffers.keys())
	quit()

func _mesh(dir: String, n: String, colours: bool) -> ArrayMesh:
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = FileAccess.get_file_as_bytes(dir + "/" + n + ".pos").to_vector3_array()
	arr[Mesh.ARRAY_NORMAL] = FileAccess.get_file_as_bytes(dir + "/" + n + ".nrm").to_vector3_array()
	arr[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(dir + "/" + n + ".idx").to_int32_array()
	if colours:
		var c := FileAccess.get_file_as_bytes(dir + "/" + n + ".col").to_vector3_array(); var o := PackedColorArray(); o.resize(c.size())
		for i in c.size(): o[i] = Color(c[i].x, c[i].y, c[i].z)
		arr[Mesh.ARRAY_COLOR] = o
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m
