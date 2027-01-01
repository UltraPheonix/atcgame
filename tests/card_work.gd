extends RefCounted
## What the graphics card has to draw for one eye, counted without a graphics card, the way the engine (4.7.2) decides it:
##   what one sees     every box that touches the view, with its distance limits and layers (renderer_scene_cull.cpp _scene_cull)
##   levels of detail  the coarsest level whose error stays below mesh_lod_threshold points, measured to the nearest corner of its box; full inside the box (mesh_storage.h mesh_surface_get_lod)
##   shadows           the same things again for each split of the sun or the moon whose light reaches the view there (rendering_light_culler.cpp). Splits that blend reach back over the one before
## The engine's own number (RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) is the same but for three things: it counts many-at-once meshes with levels only once (engine_says does that too), lamps with
## shadows and the pictures of the security cameras come on top of it.
##
##   look(tree root, eye: Transform3D, fov, mask, width, threshold, lights) -> {seen, drawn, shadow: [..4], shadow_drawn: [..4], rows: [{who, seen, shadow: [..4], ...}]}

const ASPECT := 16.0 / 9.0
static var _tris := {}              ## mesh rid -> [[all, level 1, ...], [error 1, ...]] per surface

static func of_mesh(base: RID) -> Array:
	if _tris.has(base): return _tris[base]
	var o := []
	for i in RenderingServer.mesh_get_surface_count(base):
		var d := RenderingServer.mesh_get_surface(base, i); var wide := 2 if d.vertex_count <= 65536 else 4; var n: int = d.get("index_count", 0); if n == 0: n = d.vertex_count
		var by := 3 if d.primitive == RenderingServer.PRIMITIVE_TRIANGLES else 1; var t := [n / by]; var e := []
		for l in d.get("lods", []): t.append(l.index_data.size() / wide / by); e.append(l.edge_length)
		o.append([t, e])
	_tris[base] = o; return o

## The box of many things at once: the engine knows it, without a graphics card nobody does.
static func box(g: GeometryInstance3D) -> AABB:
	if g.custom_aabb.size != Vector3.ZERO: return g.global_transform * g.custom_aabb
	var b := g.get_aabb()
	if g is MultiMeshInstance3D:
		var mm: MultiMesh = g.multimesh
		if mm.custom_aabb.size != Vector3.ZERO: b = mm.custom_aabb
		elif b.size == Vector3.ZERO:
			var one := mm.mesh.get_aabb(); var n := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count; var f := mm.buffer; var w := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
			if mm.transform_format == MultiMesh.TRANSFORM_3D and f.size() >= n * w:
				for i in n:
					var k := i * w; var at := Transform3D(Vector3(f[k], f[k + 4], f[k + 8]), Vector3(f[k + 1], f[k + 5], f[k + 9]), Vector3(f[k + 2], f[k + 6], f[k + 10]), Vector3(f[k + 3], f[k + 7], f[k + 11])) * one
					b = at if i == 0 else b.merge(at)
	if g.extra_cull_margin > 0.0: b = b.grow(g.extra_cull_margin)
	return g.global_transform * b

static func _out(b: AABB, planes: Array) -> bool:
	for p: Plane in planes: if p.distance_to(Vector3(b.position.x if p.normal.x > 0.0 else b.end.x, b.position.y if p.normal.y > 0.0 else b.end.y, b.position.z if p.normal.z > 0.0 else b.end.z)) > 0.0: return true
	return false

## The eight corners of a piece of the view: [near or far][left, right][bottom, top]
static func _corners(eye: Transform3D, fov: float, a: float, b: float, aspect := ASPECT) -> PackedVector3Array:
	var o := PackedVector3Array(); var h := tan(deg_to_rad(fov) * 0.5)
	for d: float in [a, b]: for x: float in [-1.0, 1.0]: for y: float in [-1.0, 1.0]: o.append(eye * Vector3(x * h * aspect * d, y * h * d, -d))
	return o
const FACES := [[0, 1, 3], [4, 6, 7], [0, 4, 5], [2, 3, 7], [0, 2, 6], [1, 5, 7]]                          # near, far, left, right, bottom, top
const EDGES := [[0, 1, 0, 2], [2, 3, 0, 3], [0, 2, 0, 4], [1, 3, 0, 5], [4, 5, 1, 2], [6, 7, 1, 3], [4, 6, 1, 4], [5, 7, 1, 5], [0, 4, 2, 4], [1, 5, 2, 5], [2, 6, 3, 4], [3, 7, 3, 5]]      # two corners, the two faces that meet there
static func _hull(c: PackedVector3Array) -> Array:
	var mid := Vector3.ZERO; var o := []
	for p in c: mid += p / 8.0
	for f: Array in FACES: var p := Plane(c[f[0]], c[f[1]], c[f[2]]); o.append(-p if p.distance_to(mid) > 0.0 else p)
	return o

## What can throw a shadow into that piece of the view.
static func _sweep(c: PackedVector3Array, light: Transform3D) -> Array:
	var faces := _hull(c); var ray := -light.basis.z.normalized(); var mid := Vector3.ZERO; var o := []; var away := faces.map(func(p: Plane) -> bool: return p.normal.dot(ray) > 0.0)
	for p in c: mid += p / 8.0
	for i in 6: if away[i]: o.append(faces[i])
	for e: Array in EDGES:
		if away[e[2]] == away[e[3]]: continue
		var p := Plane(c[e[0]], c[e[1]], c[e[0]] - ray); if p.normal.length() > 0.5: o.append(-p if p.distance_to(mid) > 0.0 else p)
	for k in 2: # and the box of the map itself
		var v: Vector3 = (light.basis.x if k == 0 else light.basis.y).normalized(); var lo := INF; var hi := -INF
		for p in c: lo = minf(lo, v.dot(p)); hi = maxf(hi, v.dot(p))
		o.append(Plane(v, hi)); o.append(Plane(-v, -lo))
	return o

static func splits(l: DirectionalLight3D) -> Array:
	var m := l.directional_shadow_max_distance
	return [0.05, l.directional_shadow_split_1 * m, l.directional_shadow_split_2 * m, l.directional_shadow_split_3 * m, m] if l.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS else [0.05, l.directional_shadow_split_1 * m, m]

static func all_of(n: Node, o := []) -> Array:
	if n is GeometryInstance3D and n.is_visible_in_tree(): o.append(n)
	for c in n.get_children(): all_of(c, o)
	return o

static func look(root: Node, eye: Transform3D, fov := 60.0, mask := 0xFFFFF, width := 1600.0, threshold := 1.0, far := 90000.0, aspect := ASPECT) -> Dictionary:
	eye = eye.orthonormalized(); var view := _hull(_corners(eye, fov, 0.05, far, aspect)); var suns := []; var wide := 2.0 * tan(deg_to_rad(fov) * 0.5) * aspect
	for l: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false): if l.is_visible_in_tree() and l.shadow_enabled and l.layers & mask != 0: suns.append(l)
	var maps := []; var out := {"seen": 0, "drawn": 0, "shadow": [], "shadow_drawn": [], "engine_says": 0, "rows": []}
	for l: DirectionalLight3D in suns:
		var s := splits(l)
		for i in s.size() - 1: maps.append([_sweep(_corners(eye, fov, s[maxi(i - 1, 0)] if l.directional_shadow_blend_splits else s[i], s[i + 1], aspect), l.global_transform), l.shadow_caster_mask]); out.shadow.append(0); out.shadow_drawn.append(0)
	var same := {}
	for g: GeometryInstance3D in all_of(root):
		if g.layers & mask == 0: continue
		var base := g.get_base(); var many := 1
		if g is MultiMeshInstance3D:
			if g.multimesh == null or g.multimesh.mesh == null: continue
			base = g.multimesh.mesh.get_rid(); many = g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else g.multimesh.instance_count
		elif g is GPUParticles3D or g is CPUParticles3D or not base.is_valid(): continue
		if many == 0: continue
		var b := box(g); var d := eye.origin.distance_to(b.get_center())
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end or g.visibility_range_begin > 0.0 and d < g.visibility_range_begin: continue
		var only := g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; var casts := g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var seen := not only and not _out(b, view); var hit := []
		for k in maps.size(): hit.append(casts and maps[k][1] & g.layers != 0 and not _out(b, maps[k][0]))
		if not seen and not hit.has(true): continue
		var near := eye.origin.distance_to(eye.origin.clamp(b.position, b.end)); var scale: Vector3 = g.global_transform.basis.get_scale().abs(); var big := maxf(scale.x, maxf(scale.y, scale.z)) * g.lod_bias; var t := 0; var full := 0; var level := 0; var first := 0; var surfaces := of_mesh(base)
		for s: Array in surfaces:
			var k := 0
			for e: float in s[1]:
				if near <= 0.0 or e * big / (near * wide) > threshold / width: break
				k += 1
			t += s[0][k] * many; full += s[0][0] * many; level = maxi(level, k); first += s[0][k] * (1 if not s[1].is_empty() else many)
		var row := {"who": g, "seen": t if seen else 0, "shadow": hit.map(func(x: bool) -> int: return t if x else 0), "level": level, "levels": surfaces.reduce(func(n: int, s: Array) -> int: return maxi(n, s[1].size()), 0), "full": full, "far": near, "many": many}
		if seen: out.seen += t; out.engine_says += first; _count(same, out, "drawn", -1, g, base, surfaces.size(), level, many)
		for k in maps.size(): if hit[k]: out.shadow[k] += t; out.engine_says += first; _count(same, out, "shadow_drawn", k, g, base, surfaces.size(), level, many)
		out.rows.append(row)
	out.rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return sum(x) > sum(y)); return out

static func sum(r: Dictionary) -> int: return r.seen + r.shadow.reduce(func(a: int, b: int) -> int: return a + b, 0)
## Equal things behind each other are one call.
static func _count(same: Dictionary, out: Dictionary, what: String, k: int, g: GeometryInstance3D, base: RID, n: int, level: int, many: int) -> void:
	var key := [what, k, base, level, g.material_override if k < 0 else null]; if many == 1 and g is MeshInstance3D and g.skin == null and same.has(key): return
	same[key] = true
	if k < 0: out[what] += n
	else: out[what][k] += n
