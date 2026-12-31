extends RefCounted
## The rooms of the tower that nobody can see are not drawn (tower/tower.gd seen_from): no eye in the cab may see more than the steps when the radar room is left out, and no eye in the
## radar room may see the cab when that is left out. Rays through the stair hole, against the meshes that throw the shadows of the rooms (tools/make_merge.py): they are all walls and furniture.
const TOWER := preload("res://tower/tower.gd")
var f := []
var solid := {}

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var root: Node = load("res://assets/tower/tower.glb").instantiate(); var by := {}
	for mi: MeshInstance3D in root.find_children("*__shade", "MeshInstance3D", true, false): solid[String(mi.name).get_slice("__", 0)] = mi.mesh.generate_triangle_mesh()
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
	return f.slice(0, 12)

func _walk(y: float, look: Callable) -> void:
	for i in range(-28, 29): for k in range(-28, 29):
		var e := Vector3(i * 0.25, y, k * 0.25); var d := 0.0
		for q in 4: d = maxf(d, absf(e.x * sin(q * PI / 4.0) - e.z * cos(q * PI / 4.0)))
		if d < 6.95: look.call(e)

func _first(g: String, a: Vector3, b: Vector3) -> float:
	var h: Dictionary = solid[g].intersect_segment(a, b); return INF if h.is_empty() else a.distance_to(h.position)
