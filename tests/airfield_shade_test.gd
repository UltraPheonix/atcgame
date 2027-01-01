extends RefCounted
## The ready shadow of the airport (assets/airfield/shade.glb) belongs to the buildings, masts and trolleys that stand there now.
##   --suite=airfield_shade                     checks
##   --suite=airfield_shade --write=DIR         writes what throws a shadow into DIR; then python3 tools/make_lean.py airfield --from=DIR makes the file, and the game is imported
const LIST := "res://assets/airfield/shade.json"
func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var bad := []; var out := ""; var now := {}; var room := {}
	for s in OS.get_cmdline_user_args(): if s.begins_with("--write="): out = s.trim_prefix("--write=")
	AfKit.gather = true; var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": "world,airfield"}; tree.root.add_child(main); for i in 3: await tree.process_frame
	for id: Vector2i in AfKit._shade:
		var q: Array = AfKit._shade[id]; var p: PackedVector3Array = q[0]; var box := _box(p, q[1]); if not box.has_volume(): continue
		room["Shade_%d_%d" % [id.x, id.y]] = [_room(p, q[1], box.get_center()), box.get_center()]
		now["Shade_%d_%d" % [id.x, id.y]] = [q[1].size() / 3, p.size()] + [box.position, box.end].reduce(func(l: Array, v: Vector3) -> Array: return l + [snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1)], [])
		if out != "": FileAccess.open("%s/Shade_%d_%d.points" % [out, id.x, id.y], FileAccess.WRITE).store_buffer(p.to_byte_array()); FileAccess.open("%s/Shade_%d_%d.faces" % [out, id.x, id.y], FileAccess.WRITE).store_buffer((q[1] as PackedInt32Array).to_byte_array())
	AfKit.gather = false; AfKit._shade.clear()
	if out != "": FileAccess.open(LIST, FileAccess.WRITE).store_string(JSON.stringify(now, "", true)); print("  %d squares written" % now.size())
	else:
		var then: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LIST)); var ready := {}; for n in main.find_children("Shade_*", "MeshInstance3D", true, false): ready[String(n.name)] = n
		if then.size() != now.size(): bad.append("%d squares stand there, the file knows %d" % [now.size(), then.size()])
		for id: String in now:
			if not ready.has(id): bad.append(id + " is not in the file"); continue
			if not then.has(id) or range(8).any(func(i: int) -> bool: return absf(float(then[id][i]) - float(now[id][i])) > (0.15 if i > 1 else 0.5)): bad.append("%s is %s now and was %s when the shadow was made (see the top of this file)" % [id, now[id], then.get(id)]); continue
			var m: Array = (ready[id] as MeshInstance3D).mesh.surface_get_arrays(0); var b := _box(m[Mesh.ARRAY_VERTEX], m[Mesh.ARRAY_INDEX]); var in_it := _room(m[Mesh.ARRAY_VERTEX], m[Mesh.ARRAY_INDEX], room[id][1])
			var was: float = room[id][0]; if absf(was) > 200.0 and absf(in_it / was - 1.0) > 0.1: bad.append("the shadow of %s holds %.0f m3, its things %.0f: inside out or full of holes" % [id, in_it, was])
			var l: Array = [b.position.x, b.position.y, b.position.z, b.end.x, b.end.y, b.end.z]
			for i in 6: if absf(l[i] - float(now[id][i + 2])) > 1.0: bad.append("the shadow of %s ends at %s, its things at %s" % [id, l, now[id].slice(2)]); break
	main.queue_free(); await tree.process_frame; return bad

## Around everything larger than a hand: smaller things throw no shadow here.
func _box(p: PackedVector3Array, ix: PackedInt32Array) -> AABB:
	var box := AABB(); var any := false
	for i in range(0, ix.size(), 3):
		var a := p[ix[i]]; var b := p[ix[i + 1]]; var c := p[ix[i + 2]]; if (b - a).cross(c - a).length() < 0.04: continue
		if not any: any = true; box = AABB(a, Vector3.ZERO)
		box = box.expand(a).expand(b).expand(c)
	return box

## How many cubic metres lie between the faces and this place; the sign says which way they look.
func _room(p: PackedVector3Array, ix: PackedInt32Array, mid: Vector3) -> float:
	var o := 0.0
	for i in range(0, ix.size(), 3): o += (p[ix[i]] - mid).dot((p[ix[i + 1]] - mid).cross(p[ix[i + 2]] - mid)) / 6.0
	return o
