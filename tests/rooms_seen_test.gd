extends RefCounted
## The rooms of the tower that nobody can see are not drawn (tower/tower.gd seen_from): no eye in the cab may see more than the steps when the radar room is left out, and no eye in the
## radar room may see the cab when that is left out. Rays through the stair hole, against the meshes that throw the shadows of the rooms (tools/make_merge.py): they are all walls and furniture.
const TOWER := preload("res://tower/tower.gd")
var f := []
var solid := {}

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var root: Node = load("res://assets/tower/tower.glb").instantiate(); var by := {}
	var thick := {}
	for mi: MeshInstance3D in root.find_children("*__shade*", "MeshInstance3D", true, false): var g := String(mi.name).get_slice("__", 0); var v: PackedVector3Array = thick.get(g, PackedVector3Array()); v.append_array(mi.mesh.get_faces()); thick[g] = v
	for g: String in thick: solid[g] = TriangleMesh.new(); solid[g].create_from_faces(thick[g])
	for g in ["cab", "radar", "stair"]: if not solid.has(g): f.append("tower.glb has no shadow mesh for " + g + ": run tools/make_merge.py")
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false): var g := String(mi.name).get_slice("__", 0); if not by.has(g): by[g] = {}; by[g][String(mi.name).get_slice("__", 1)] = true
	for g in by: for fam in TowerMaterials.FAMILY: for m in TowerMaterials.FAMILY[fam]: if by[g].has(m) and by[g].has("fam_" + fam): f.append("%s__%s is not in the mesh of its family" % [g, m])
	root.free()
	if not f.is_empty(): return f
	var hole := []; var x := -1.45
	while x < 2.9:
		for z: float in [2.96, 3.2, 3.48, 3.76, 3.99]: hole.append(Vector3(x, Airport.CAB_FLOOR_Y, z))
		x += 0.29
	var left := [0, 0]; var all := [0, 0]
	var up := func(e: Vector3) -> void:
		if e.x > -1.65 and e.x < 2.95 and e.z > 2.8 and e.z < 4.15: return
		all[0] += 1
		if TOWER.seen_from(e).radar: return
		left[0] += 1
		for h: Vector3 in hole:
			var d := (h - e).normalized()
			if _first("cab", e, h + d * 0.6) < INF: continue
			var room := _first("radar", h, h + d * 14.0); if room < _first("stair", h, h + d * 14.0) and room < INF: f.append("from %.2v in the cab one sees the radar room at %.2v, but it is not drawn" % [e, h + d * room]); return
	var down := func(e: Vector3) -> void:
		if _first("radar", e, e - Vector3(0, 2.2, 0)) == INF: return                      # inside something
		all[1] += 1
		if TOWER.seen_from(e).cab: return
		left[1] += 1
		for h: Vector3 in hole:
			if _first("radar", e, h) == INF and _first("stair", e, h) == INF: f.append("from %.2v in the radar room one sees the cab through %.2v, but it is not drawn" % [e, h]); return
	for y: float in [51.15, 51.68, 51.9]: _walk(y, up)
	for y: float in [46.7, 47.2, 47.5]: _walk(y, down)
	for e: Vector3 in [Vector3(9, 51, 0), Vector3(0, 60, 0), Vector3(0, 49.2, 3.5), Vector3(300, 2, 0)]: var o: Dictionary = TOWER.seen_from(e); if not (o.cab and o.radar): f.append("both rooms belong to the picture from %.1v" % e)
	print("the radar room is left out for %d of %d places in the cab, the cab for %d of %d in the radar room" % [left[0], all[0], left[1], all[1]])
	if left[0] < all[0] * 0.7 or left[1] < all[1] * 0.6: f.append("the rooms are hidden too rarely")
	_sun("res://assets/tower/tower.glb", "cab", Airport.CAB_FLOOR_Y); _sun("res://assets/tower/tower.glb", "radar", 45.5); _sun("res://assets/tower/tower.glb", "ext", Airport.CAB_FLOOR_Y); _sun("res://assets/tower/tower.glb", "ext", 45.5)
	for l in [["l10", 41.2], ["l9", 36.9], ["l8", 32.6], ["l7", 28.3], ["lb", -36.0]]: _sun("res://assets/floors/%s.glb" % l[0], l[0], l[1])
	return f.slice(0, 12)

func _walk(y: float, look: Callable) -> void:
	for i in range(-28, 29): for k in range(-28, 29):
		var e := Vector3(i * 0.25, y, k * 0.25); var d := 0.0
		for q in 4: d = maxf(d, absf(e.x * sin(q * PI / 4.0) - e.z * cos(q * PI / 4.0)))
		if d < 6.95: look.call(e)

func _first(g: String, a: Vector3, b: Vector3) -> float:
	var h: Dictionary = solid[g].intersect_segment(a, b); return INF if h.is_empty() else a.distance_to(h.position)

## The sun comes in where there is a window and nowhere else: what one sees of a room and what throws its shadow (tools/make_lean.py) must hold it back at the same places. The shadow map only draws
## fronts, so the light goes on through everything that shows it its back. Small things throw no shadow: of a hundred rays that the walls hold one may get through.
func _sun(path: String, g: String, y: float) -> void:
	var root: Node = load(path).instantiate(); var all := PackedVector3Array(); var sh := PackedVector3Array()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name).split("__"); if n[0] != g: continue
		if n[1] == "shade": sh.append_array(mi.mesh.get_faces())
		elif not (n[1].contains("glass") or n[1].contains("print") or n[1].begins_with("led_") or n[1].begins_with("ph_") or n[1] in ["water", "sky_ceiling", "star", "engraved"]): all.append_array(mi.mesh.get_faces())
	root.free(); var walls := TriangleMesh.new(); walls.create_from_faces(all); var shade := TriangleMesh.new(); shade.create_from_faces(sh); var r := RandomNumberGenerator.new(); r.seed = 4; var held := 0; var through := 0; var n := 0
	while n < 4000:
		var e := Vector3(r.randf_range(-6.5, 6.5), y + r.randf_range(1.15, 1.9), r.randf_range(-6.5, 6.5)); var d := Vector3(r.randfn(), absf(r.randfn()) * 0.7, r.randfn()).normalized(); n += 1
		if not walls.intersect_segment(e, Vector3(e.x, y + 0.55, e.z)).is_empty() or not _holds(walls, all, e, d): continue
		held += 1; if not _holds(shade, sh, e, d): through += 1
	print("    %s: the walls hold %d of %d rays of the sun, its shadow lets %d of them through" % [g, held, n, through])
	if held < 50: f.append("%s: only %d rays of the sun end on a wall" % [g, held])
	elif through > maxf(4.0, held * 0.03): f.append("%s: the sun comes through what throws the shadow, %d of %d rays: tools/make_lean.py" % [g, through, held])

func _holds(m: TriangleMesh, v: PackedVector3Array, e: Vector3, d: Vector3) -> bool:
	var a := e + d * 30.0
	for i in 24:
		var h := m.intersect_segment(a, e); if h.is_empty(): return false
		var k: int = h.face_index * 3; if Plane(v[k], v[k + 1], v[k + 2]).normal.dot(d) > 0.0: return true      # h.normal is turned towards the ray, that says nothing
		a = h.position - d * 0.0003; if (a - e).dot(d) <= 0.0: return false
	return false
