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
	var t: Node3D = Game.tower; var seen := func() -> Array: return tree.root.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh != null and m.is_visible_in_tree())
	var all: Array = seen.call(); print("%d screens, %d meshes" % [t.panels.size(), all.size()])
	if OS.get_cmdline_user_args().has("--why"):
		var q: PanelScreen = t.panels.work_twr; for m: MeshInstance3D in all: if (m.global_transform * m.mesh.get_aabb()).intersects(AABB(q.global_position, Vector3.ZERO).grow(0.3)): var k := m.mesh.generate_triangle_mesh(); print("  near %s/%s surfaces %d faces %d solid %s" % [m.get_parent().name, m.name, m.mesh.get_surface_count(), k.get_faces().size() / 3 if k else -1, _solid(m)])
	_whole(t)
	# floor by floor, the way somebody sees it who stands there: the other floors are not drawn then
	var ids: Array = t.panels.keys(); var on := {}; var here: StringName = &"12"
	for id in ids: on[id] = t.floors.level_at(t.to_local(t.panels[id].global_position)) if t.floors != null else here
	ids.sort_custom(func(a, b): return String(on[a]) < String(on[b]))
	for id in ids:
		if id == "console": continue                                  # lives in a shut drawer
		if on[id] != here: here = on[id]; t.floors._show(here); await tree.process_frame; all = seen.call(); print("level %s: %d meshes" % [here, all.size()])
		var p: PanelScreen = t.panels[id]; var g := p.global_transform; var near := []; var mid := g.origin
		for m: MeshInstance3D in all:
			if p.is_ancestor_of(m) or m == (p as Node) or not _solid(m): continue
			var bb: AABB = (m.global_transform * m.mesh.get_aabb()).grow(0.05)
			if bb.intersects(AABB(mid, Vector3.ZERO).grow(0.8)): near.append(m)
		_look(id, "from the front", p, near, func(at: Vector3) -> Vector3: return at + g.basis.z * 0.30)
		var eye := _eye(t, p)
		if eye != Vector3.INF: _look(id, "from the chair", p, near, func(at: Vector3) -> Vector3: return at + (eye - at) * minf(1.0, 0.7 / maxf(eye.distance_to(at), 0.01)))
	if t.floors != null: t.floors._show(&"12"); await tree.process_frame; all = seen.call()
	var crew: Node = main.get_node_or_null("People"); _switches(main, all if crew == null else all.filter(func(m): return not crew.is_ancestor_of(m)))      # the hand of a colleague at work moves on
	main.queue_free(); await tree.process_frame
	return f

## No switch may stick in a wall of its cabinet, in a neighbour or under a sheet of paper: looks at the whole front of each one from 12 cm.
func _switches(main: Node, all: Array) -> void:
	var n := 0; var boxes := []
	for m: MeshInstance3D in all: if _solid(m): boxes.append([m, (m.global_transform * m.mesh.get_aabb()).grow(0.01)])
	for h: Hw in main.find_children("*", "Hw", true, false) + Game.tower.find_children("*", "Hw", true, false):
		if h.has_meta("seen"): continue
		h.set_meta("seen", true); n += 1; var g := h.global_transform; var top: float = h.look.box.end.z; var c: Vector3 = h.look.box.get_center(); var half: Vector3 = h.look.box.size * 0.5; var hits := {}; var k := 0
		var near := []; for b in boxes: if (b[1] as AABB).intersects(AABB(g.origin, Vector3.ZERO).grow(0.14)) and not h.is_ancestor_of(b[0]) and not (String(b[0].name).begins_with("door") or String(b[0].name).begins_with("cover") or "lid" in String(b[0].name) or "lid" in String(b[0].get_parent().name)): near.append(b[0])
		for iy in 9: for ix in 9:
			var l := Vector3(c.x + half.x * 0.94 * (ix / 4.0 - 1.0), c.y + half.y * 0.94 * (iy / 4.0 - 1.0), maxf(0.002, minf(top, 0.004))); var at: Vector3 = g * l; var o: Vector3 = g * (l + Vector3(0, 0, 0.12))
			for m: MeshInstance3D in near:
				if not tris.has(m.mesh): tris[m.mesh] = m.mesh.generate_triangle_mesh()
				if tris[m.mesh] == null: continue
				var inv: Transform3D = m.global_transform.affine_inverse(); var r: Dictionary = (tris[m.mesh] as TriangleMesh).intersect_segment(inv * o, inv * at)
				if not r.is_empty(): k += 1; var key := "%s in %s, %s" % [m.name, Game.tower.get_path_to(m.get_parent()), (m.global_transform * m.mesh.get_aabb()).size.snappedf(0.001)]; hits[key] = hits.get(key, 0) + 1; break
		if k > 4: f.append("switch %s (%s) is covered %d%% by %s at %s" % [h.get_meta("id", h.name), h.noun(), roundi(k / 0.81), hits, Game.tower.to_local(g.origin).snappedf(0.01)])
	print("%d switches" % n)

## Glass, glow and pictures of light do not hide anything.
## From the chair the map and the radio glass are whole in the picture, in a window of any usual shape. The lens is the one of tower/player.gd, 60 degrees upright at 16 : 9.
func _whole(t: Node3D) -> void:
	for k: String in ["TWR", "GND", "APP", "DEL"]:
		for sits: bool in [true, false]:
			var e: Transform3D = t.seat_transform(StringName(k), sits).affine_inverse(); var h := tan(deg_to_rad(30.0))
			for id: String in ["work_" + k.to_lower(), "talk_" + k.to_lower()]:
				var p: PanelScreen = t.panels[id]
				for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var v := e * (p.global_transform * Vector3(p.size_m.x * 0.5 * c.x, p.size_m.y * 0.5 * c.y, 0.0)); var at := Vector2(v.x / -v.z / (h * 16.0 / 9.0), v.y / -v.z / h)
					if v.z >= 0.0 or absf(at.x) > 0.98 or absf(at.y) > 0.98: f.append("%s, %s: the %s is cut off at the edge of the picture, %s" % [k, "in the chair" if sits else "standing", id, at])
			var m: ControlStrip = t.panels["talk_" + k.to_lower()].strip      # a sentence that is ready, and the bar that says it nowhere to be seen: that must not be
			for x: float in [-0.5, 0.5]: var v := e * (m.global_transform * Vector3(m.width * x, -m.high * 0.5, 0.0)); var at := Vector2(v.x / -v.z / (h * 16.0 / 9.0), v.y / -v.z / h); if absf(at.x) > 0.98 or absf(at.y) > 0.96: f.append("%s, %s: the bar under the radio glass is cut off, %s" % [k, "in the chair" if sits else "standing", at])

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
		var uv := Vector2((ix + 0.5) / NX, (iy + 0.5) / NY); var l := Vector3((uv.x - 0.5) * p.size_m.x, (0.5 - uv.y) * p.size_m.y, 0.0001); var at: Vector3 = p.global_transform * l; var o: Vector3 = from.call(at)
		for m: MeshInstance3D in near:
			if not tris.has(m.mesh): tris[m.mesh] = m.mesh.generate_triangle_mesh()
			var tm: TriangleMesh = tris[m.mesh]; if tm == null: continue
			var inv: Transform3D = m.global_transform.affine_inverse(); var h: Dictionary = tm.intersect_segment(inv * o, inv * at)
			if h.is_empty(): continue
			n += 1; var w: Vector3 = p.global_transform.affine_inverse() * (m.global_transform * (h.position as Vector3)); var key := "%s/%s" % [m.get_parent().name, m.name]
			if not hits.has(key): hits[key] = [0, Rect2(uv, Vector2.ZERO), 0.0]
			hits[key][0] += 1; hits[key][1] = (hits[key][1] as Rect2).expand(uv); hits[key][2] = maxf(hits[key][2], w.z); seen[key] = Game.tower.to_local(m.global_transform * (h.position as Vector3)); break
	var part := 100.0 * n / (NX * NY)
	if part > (0.2 if hits.keys().any(func(k): return "print" in k or "paper" in k) else 4.0):          # a lamp arm far above a corner is fine, paper never is
		var s := []
		for k in hits: var r: Rect2 = hits[k][1]; s.append("%s %.0f%% x %.2f-%.2f y %.2f-%.2f, %.0f mm in front, at %s" % [k, 100.0 * hits[k][0] / (NX * NY), r.position.x, r.end.x, r.position.y, r.end.y, hits[k][2] * 1000.0, (seen[k] as Vector3).snappedf(0.01)])
		f.append("%s is covered %.0f%% %s: %s" % [id, part, how, "; ".join(s)])
