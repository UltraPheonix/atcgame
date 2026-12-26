extends RefCounted
## Nothing may lie on or hang in front of a screen: no sticky note, card, cup or lamp. Looks at every screen of the building straight from the front, as when
## leaning in, and from the chair of its desk, against the real triangles of everything in the room.
var f := []
var tris := {}              ## Mesh -> TriangleMesh
const NX := 28
const NY := 18

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft", "player"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Game.player = null
	for i in 6: await tree.process_frame
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.3})
	for i in 20: await tree.process_frame
	var t: Node3D = Game.tower; var all := tree.root.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh != null and m.is_visible_in_tree())
	print("%d screens, %d meshes" % [t.panels.size(), all.size()])
	if OS.get_cmdline_user_args().has("--why"):
		var q: PanelScreen = t.panels.asde_twr; for m: MeshInstance3D in all: if (m.global_transform * m.mesh.get_aabb()).intersects(AABB(q.global_position, Vector3.ZERO).grow(0.3)): var k := m.mesh.generate_triangle_mesh(); print("  near %s/%s surfaces %d faces %d solid %s" % [m.get_parent().name, m.name, m.mesh.get_surface_count(), k.get_faces().size() / 3 if k else -1, _solid(m)])
	for id in t.panels:
		var p: PanelScreen = t.panels[id]; var g := p.global_transform; var near := []; var mid := g.origin
		for m: MeshInstance3D in all:
			if p.is_ancestor_of(m) or m == (p as Node) or not _solid(m): continue
			var bb: AABB = (m.global_transform * m.mesh.get_aabb()).grow(0.05)
			if bb.intersects(AABB(mid, Vector3.ZERO).grow(0.8)): near.append(m)
		_look(id, "from the front", p, near, func(at: Vector3) -> Vector3: return at + g.basis.z * 0.30)
		var eye := _eye(t, p)
		if eye != Vector3.INF: _look(id, "from the chair", p, near, func(at: Vector3) -> Vector3: return at + (eye - at) * minf(1.0, 0.7 / maxf(eye.distance_to(at), 0.01)))
	main.queue_free(); await tree.process_frame
	return f

## Glass, glow and pictures of light do not hide anything.
func _solid(m: MeshInstance3D) -> bool:
	var n := (String(m.name) + " " + (m.material_override.resource_name if m.material_override else "")).to_lower()
	for w in ["glass", "glow", "beam", "halo", "ray", "dust", "steam", "rain"]: if n.contains(w): return false
	return true

func _eye(t: Node3D, p: PanelScreen) -> Vector3:
	var best := Vector3.INF
	for k in TowerLayout.SEATS:
		var e: Vector3 = t.seat_transform(StringName(k), true).origin; var d: Vector3 = e - p.global_position
		if d.length() < 1.6 and d.normalized().dot(p.global_transform.basis.z) > 0.25 and (best == Vector3.INF or d.length() < best.distance_to(p.global_position)): best = e
	return best

func _look(id: String, how: String, p: PanelScreen, near: Array, from: Callable) -> void:
	var hits := {}; var n := 0; var seen := {}
	for iy in NY: for ix in NX:
		var uv := Vector2((ix + 0.5) / NX, (iy + 0.5) / NY); var l := Vector3((uv.x - 0.5) * p.size_m.x, (0.5 - uv.y) * p.size_m.y, 0.0015); var at: Vector3 = p.global_transform * l; var o: Vector3 = from.call(at)
		for m: MeshInstance3D in near:
			if not tris.has(m.mesh): tris[m.mesh] = m.mesh.generate_triangle_mesh()
			var tm: TriangleMesh = tris[m.mesh]; if tm == null: continue
			var inv: Transform3D = m.global_transform.affine_inverse(); var h: Dictionary = tm.intersect_segment(inv * o, inv * at)
			if h.is_empty(): continue
			n += 1; var w: Vector3 = p.global_transform.affine_inverse() * (m.global_transform * (h.position as Vector3)); var key := "%s/%s" % [m.get_parent().name, m.name]
			if not hits.has(key): hits[key] = [0, Rect2(uv, Vector2.ZERO), 0.0]
			hits[key][0] += 1; hits[key][1] = (hits[key][1] as Rect2).expand(uv); hits[key][2] = maxf(hits[key][2], w.z); seen[key] = Game.tower.to_local(m.global_transform * (h.position as Vector3)); break
	var part := 100.0 * n / (NX * NY)
	if part > 0.9:
		var s := []
		for k in hits: var r: Rect2 = hits[k][1]; s.append("%s %.0f%% x %.2f-%.2f y %.2f-%.2f, %.0f mm in front, at %s" % [k, 100.0 * hits[k][0] / (NX * NY), r.position.x, r.end.x, r.position.y, r.end.y, hits[k][2] * 1000.0, (seen[k] as Vector3).snappedf(0.01)])
		f.append("%s is covered %.0f%% %s: %s" % [id, part, how, "; ".join(s)])
