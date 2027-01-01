class_name AfPlants
extends Node3D
## Trees, bushes and standing grass on the airport. The nearest are drawn leaf by leaf, all others as three crossed cards; who is near is sorted out
## twice a second. One MultiMesh per kind for the near ones and a single one for all far ones, so a thousand trees cost a handful of draw calls. Models: tools/make_plants.py.

const NEAR := {"fir": 150.0, "broad": 150.0, "bush_a": 90.0, "bush_b": 90.0}      ## metres; a longer lens looks further
const MOST := {"fir": 12, "broad": 16, "bush_a": 24, "bush_b": 24}
const ROW := {"fir": 0, "broad": 1, "bush_a": 2, "bush_b": 2}
const DIR := "res://assets/plants/"

class Kind:
	var at: Array = []                    # Transform3D
	var tint: Array = []                  # Color
	var near: MultiMeshInstance3D
	var shown := PackedInt32Array()
	var card := PackedInt32Array()        # for every plant its place among the cards, -1 = it stands close and has none

var kinds := {}
var far: MultiMeshInstance3D          ## the cards of all kinds
var grass: MultiMeshInstance3D
var spots: Array = []        ## [position, size] of every tuft
var _t := 0.0
var _cam := Vector3.INF
var _zoom := 1.0
var _dir := Vector3.ZERO
var _who: Array = []         ## place among the cards -> [Kind, row, number]
var _mats := {}

func plant(kind: String, p: Vector3, size: float, tint: Color, turn := -1.0) -> void:
	if _on_road(p, 0.8): return
	if not kinds.has(kind): kinds[kind] = Kind.new()
	var h := absf(sin(p.x * 12.99 + p.z * 78.2)) * 43758.5; var f := h - floorf(h); var k: Kind = kinds[kind]
	k.at.append(Transform3D(Basis(Vector3.UP, (turn if turn >= 0.0 else f) * TAU).scaled(Vector3(size, size * (0.90 + 0.25 * fposmod(f * 7.0, 1.0)), size)), p)); k.tint.append(tint)

func _mat(pic: String, set_: Dictionary) -> ShaderMaterial:
	var key := pic + str(set_)
	if not _mats.has(key):
		var m := ShaderMaterial.new(); m.shader = load("res://airfield/plant.gdshader"); m.set_shader_parameter("pic", load(DIR + pic + ".webp")); for s in set_: m.set_shader_parameter(s, set_[s])
		_mats[key] = m
	return _mats[key]

func _model(kind: String) -> Mesh:
	var s: Node = (load(DIR + kind + ".glb") as PackedScene).instantiate(); var out := ArrayMesh.new(); var fam := "fir" if kind == "fir" else "broad"
	for n in ["trunk", "leaves"]:
		for mi: MeshInstance3D in s.find_children(n + "*", "MeshInstance3D", true, false):
			var a := mi.mesh.surface_get_arrays(0); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _fewer(a) if n == "leaves" else {}); out.surface_set_material(out.get_surface_count() - 1, _mat("%s_%s" % [fam, n], {"bark": 1.0 if n == "trunk" else 0.0, "tex_px": 1024.0 if fam == "fir" else 512.0}))
	s.free(); return out

## A level for the security cameras: 300 m away a tree is twelve dots high in their pictures, and it was drawn with all its leaves, three times with the shadow. Every eighth leaf stays, as much larger as it takes to
## cover the same. FEW_AT is the size of a dot in metres from which on the card takes it: for the eye in the tower that is ten times further than the last tree that has leaves at all.
const FEWER := 8
const FEW_AT := 0.9
func _fewer(a: Array) -> Dictionary:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ix := PackedInt32Array(); var had := v.size(); var wide := sqrt(float(FEWER))
	for q in range(0, had - 3, 4 * FEWER): # a leaf is four corners in a row
		var mid := (v[q] + v[q + 1] + v[q + 2] + v[q + 3]) * 0.25; var b := v.size(); for i in 4: v.append(mid + (v[q + i] - mid) * wide)
		ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	a[Mesh.ARRAY_VERTEX] = v
	for w in a.size():
		if a[w] == null or w in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_INDEX]: continue
		var l: Variant = a[w]; var m: int = l.size() / had; for q in range(0, had - 3, 4 * FEWER): l.append_array(l.slice(q * m, (q + 4) * m))
		a[w] = l
	return {FEW_AT: ix}

## Three cards through the middle, each with the picture taken from its side, a metre wide and high: airfield/plant.gdshader gives them the size and the row of their kind.
func _cards() -> ArrayMesh:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "cards.json")); var v := PackedVector3Array(); var n := PackedVector3Array(); var u := PackedVector2Array(); var ix := PackedInt32Array()
	for k in 3:
		var a := deg_to_rad(60.0 * k); var r := Vector3(cos(a), 0, -sin(a)); var b := v.size()
		for q in [[-0.5, 0.0], [0.5, 0.0], [0.5, 1.0], [-0.5, 1.0]]: v.append(r * float(q[0]) + Vector3(0, float(q[1]), 0)); n.append(Vector3.UP); u.append(Vector2((k + 0.5 + float(q[0]) * 0.985) / 3.0, 0.995 - 0.99 * float(q[1])))
		ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_TEX_UV] = u; arr[Mesh.ARRAY_INDEX] = ix
	var sizes := PackedVector2Array(); for k in ["fir", "broad", "bush"]: sizes.append(Vector2(all[k][0], all[k][1]))
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); m.surface_set_material(0, _mat("cards", {"card": 1.0, "lot": 1.0, "sizes": sizes, "tex_px": 1536.0})); return m

func _multi(nm: String, mesh: Mesh, n: int, box: AABB, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = n; mm.visible_instance_count = 0; mm.custom_aabb = box
	var i := MultiMeshInstance3D.new(); i.multimesh = mm; i.name = nm; i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(i); return i

func grow() -> void:
	var all := AABB(kinds.values()[0].at[0].origin, Vector3.ZERO); var many := 0
	for id in kinds:
		var k: Kind = kinds[id]; var box := AABB(k.at[0].origin, Vector3.ZERO); for x in k.at: box = box.expand(x.origin)
		all = all.merge(box); many += k.at.size(); k.near = _multi("Near_" + id, _model(id), mini(MOST[id], k.at.size()), box.grow(12.0), true); k.near.visible = false      # until one is near
	far = _multi("Far", _cards(), many, all.grow(12.0), true); far.visibility_range_end = 5200.0
	_sort(Vector3(0, 82, 95), 1.0)

## Tufts along the edges of the lawns in view of the tower. list: [position, size]
func tufts(list: Array) -> void:
	spots = list
	var v := PackedVector3Array(); var n := PackedVector3Array(); var u := PackedVector2Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	for k in 2:
		var r := Vector3(cos(k * PI * 0.5 + 0.3), 0, sin(k * PI * 0.5 + 0.3)); var b := v.size(); var x0 := 0.5 * k
		for q in [[-0.5, 0.0], [0.5, 0.0], [0.5, 1.0], [-0.5, 1.0]]: v.append(r * float(q[0]) * 1.3 + Vector3(0, float(q[1]) * 0.75, 0)); n.append((Vector3.UP * 2.0 + r * float(q[0])).normalized()); u.append(Vector2(x0 + 0.005 + (float(q[0]) + 0.5) * 0.49, 0.995 - 0.99 * float(q[1]))); c.append(Color(0.45 + 0.5 * float(q[1]), 0, 0))
		ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_TEX_UV] = u; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_INDEX] = ix; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); m.surface_set_material(0, _mat("tuft", {"tex_px": 512.0}))
	var box := AABB(spots[0][0], Vector3.ZERO); for s in spots: box = box.expand(s[0])
	grass = _multi("Tufts", m, spots.size(), box.grow(2.0), false); grass.visibility_range_end = 900.0; var mm := grass.multimesh; mm.visible_instance_count = spots.size()
	for i in spots.size(): var h := fposmod(i * 0.61803, 1.0); var s: float = spots[i][1]; mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, h * TAU).scaled(Vector3(s, s * (0.7 + 0.6 * fposmod(h * 5.0, 1.0)), s)), spots[i][0])); mm.set_instance_custom_data(i, Color(0.80 + 0.35 * fposmod(h * 3.0, 1.0), 0.85 + 0.2 * h, 3.0, h))

func set_quality(q: int) -> void:
	_cam = Vector3.INF; if grass != null: grass.visible = q >= 1
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(dt: float) -> void:
	_t -= dt; if _t > 0.0: return
	_t = 0.5; var cam := get_viewport().get_camera_3d(); if cam == null: return
	# binoculars: as if one stood that much closer, but only for what is in the picture
	var z := clampf(tan(deg_to_rad(30.0)) / tan(deg_to_rad(cam.fov * 0.5)), 1.0, 12.0); var dir := -cam.global_transform.basis.z; if z < 1.5: z = 1.0
	if cam.global_position.distance_to(_cam) > 6.0 or absf(z / _zoom - 1.0) > 0.15 or z > 1.0 and dir.angle_to(_dir) > deg_to_rad(cam.fov) * 0.33:
		_cam = cam.global_position; _zoom = z; _dir = dir; _sort(_cam, z, dir, cos(minf(deg_to_rad(cam.fov) * 1.3, PI)))

## With a long lens only what stands within `least` (cosine) of `dir` comes close.
func _sort(cp: Vector3, zoom: float, dir := Vector3.ZERO, least := -1.0) -> void:
	if _who.is_empty():
		for id in kinds: kinds[id].card.resize(kinds[id].at.size()); for i in kinds[id].at.size(): _who.append(null); _put(_who.size() - 1, kinds[id], ROW[id], i)
		far.multimesh.visible_instance_count = _who.size()
	for id in kinds:
		var k: Kind = kinds[id]; var reach: float = NEAR[id] * zoom * (0.6 if Settings.quality() == 0 else 1.0); var close := []
		for i in k.at.size():
			var d: float = k.at[i].origin.distance_squared_to(cp); if d < reach * reach and (zoom <= 1.0 or (k.at[i].origin - cp).dot(dir) > least * sqrt(d)): close.append([d, i])
		close.sort_custom(func(a, b) -> bool: return a[0] < b[0]); if close.size() > MOST[id]: close.resize(MOST[id])
		var key := PackedInt32Array(); for c in close: key.append(c[1])
		key.sort(); if key == k.shown: continue
		var now := {}; for i in key: now[i] = true; if k.card[i] >= 0: _take(k, i)
		for i in k.shown: if not now.has(i): _put(far.multimesh.visible_instance_count, k, ROW[id], i); far.multimesh.visible_instance_count += 1
		k.shown = key; var n := 0; for i in key: k.near.multimesh.set_instance_transform(n, k.at[i]); k.near.multimesh.set_instance_custom_data(n, k.tint[i]); n += 1
		k.near.multimesh.visible_instance_count = n; k.near.visible = n > 0; if n == 0: continue
		var box := AABB(k.at[key[0]].origin, Vector3.ZERO); for i in key: box = box.expand(k.at[i].origin)
		k.near.multimesh.custom_aabb = box.grow(12.0)      # so that they drop out of the picture, and out of the steps of the sun's shadow, when they are elsewhere

## Only the cards that change are written again: all of them at once would be a hitch at every turn of the binoculars.
func _put(n: int, k: Kind, row: int, i: int) -> void:
	var t: Color = k.tint[i]; t.b += 4.0 * row; far.multimesh.set_instance_transform(n, k.at[i]); far.multimesh.set_instance_custom_data(n, t); _who[n] = [k, row, i]; k.card[i] = n

## The last card goes to the place that becomes free.
func _take(k: Kind, i: int) -> void:
	var n := far.multimesh.visible_instance_count - 1; var last: Array = _who[n]; _put(k.card[i], last[0], last[1], last[2]); k.card[i] = -1; far.multimesh.visible_instance_count = n

# ------------------------------------------------------------------ where they stand
const GREEN := 0.0
var _keep: Array = []      ## Rect2 without plants
var _ways: Array = []      ## [a, b, half width, Rect2 round it]

func _open(p: Vector3, m: float) -> bool:
	for r: Rect2 in _keep:
		if r.grow(m).has_point(Vector2(p.x, p.z)): return false
	return not _on_road(p, m)

func _on_road(p: Vector3, m: float) -> bool:
	var q := Vector2(p.x, p.z)
	for w in _ways:
		if (w[3] as Rect2).has_point(q) and Geometry2D.get_closest_point_to_segment(q, w[0], w[1]).distance_to(q) < (w[2] as float) + m: return true
	return false

func airport(lay: AfLayout, roads: Array, paving: Array) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 4
	for q in paving: _keep.append(q["r"])
	for r in roads: var pts: PackedVector3Array = r["pts"]; for i in pts.size() - 1: var a := Vector2(pts[i].x, pts[i].z); var b := Vector2(pts[i + 1].x, pts[i + 1].z); _ways.append([a, b, (r["w"] as float) * 0.5, Rect2(a, Vector2.ZERO).expand(b).grow((r["w"] as float) * 0.5 + 5.0)])
	for s in [[AfNorth.HELI, 60.0, 26.0], [AfNorth.FIRE, 112.0, 34.0], [AfNorth.CLUB, 118.0, 36.0], [AfNorth.DOME, 22.0, 18.0], [AfNorth.BOATS, 42.0, 22.0]]: var c: Vector3 = s[0]; _keep.append(Rect2(c.x - (s[1] as float), c.z - (s[2] as float), 2.0 * (s[1] as float), 2.0 * (s[2] as float)))
	var leaf := func() -> Color:      # late summer: most are green, some start to turn
		var h := rng.randf_range(0.62, 1.10); var r := rng.randf(); return Color(h * rng.randf_range(0.85, 1.10), h, GREEN if r < 0.85 else (1.0 if r < 0.96 else 2.0), rng.randf())
	var pine := func() -> Color: var h := rng.randf_range(0.55, 0.95); return Color(h * rng.randf_range(0.85, 1.05), h, GREEN, rng.randf())
	var tree := func(p: Vector3, size: float, firs: float) -> void:
		if rng.randf() < firs: plant("fir", p, size * rng.randf_range(0.80, 1.45), pine.call(), rng.randf())
		else: plant("broad", p, size * rng.randf_range(0.80, 1.25), leaf.call(), rng.randf())
	var bush := func(p: Vector3, size: float) -> void: plant("bush_a" if rng.randf() < 0.5 else "bush_b", p, size * rng.randf_range(0.75, 1.35), leaf.call(), rng.randf())
	for lot: Rect2 in AfLandside.LOTS:
		var z: float = lot.position.y + 6.0
		while z + 17.4 < lot.end.y:
			for i in int((lot.size.x - 16.0) / AfLandside.STALL):
				if (i + 3) % 24 != 0: continue
				for q: float in [z + 2.6, z + 14.8]:
					var at := Vector3(lot.position.x + 8 + (i + 1.0) * AfLandside.STALL, 0, q)
					if rng.randf() < 0.86: plant("broad", at + Vector3(0, 0, rng.randfn(0.0, 0.5)), rng.randf_range(0.55, 0.92), leaf.call(), rng.randf())
					for e: float in [-1.6, 1.6]: if rng.randf() < 0.7: bush.call(at + Vector3(rng.randfn(0.0, 0.3), 0, e), 0.62)
			z += 17.4
	for i in 46: # avenue along the loop road, with gaps
		var x := -405.0 + i * 18.0
		if rng.randf() < 0.88: tree.call(Vector3(x + rng.randfn(0, 1.2), 0, 438.0 + rng.randfn(0, 0.8)), 1.05, 0.0)
		if rng.randf() < 0.85: tree.call(Vector3(x + 7 + rng.randfn(0, 2.0), 0, 467.0 + rng.randfn(0, 1.5)), 1.20, 0.25)
	for i in 15:
		tree.call(Vector3(-447.0 + rng.randfn(0, 1), 0, 200.0 + i * 16 + rng.randfn(0, 2)), 1.1, 0.35); tree.call(Vector3(447.0 + rng.randfn(0, 1), 0, 280.0 + i * 24 + rng.randfn(0, 3)), 1.1, 0.35); tree.call(Vector3(394.0, 0, 478.0 + i * 12), 1.1, 0.3)
		for s: float in [-1.0, 1.0]: if rng.randf() < 0.9: tree.call(Vector3(s * 162.0 + rng.randfn(0, 0.6), 0, 200 + i * 15 + rng.randfn(0, 1.2)), 0.90, 0.0)
	for i in 170: # copses beyond the car parks
		var c := i / 10; var p := Vector3(-400 + c * 50.0 + 20 * sin(c * 3.0), 0, 508 + 52 * cos(c * 2.1)) + Vector3(rng.randfn(0, 13), 0, rng.randfn(0, 13)); if _open(p, 3.0): tree.call(p, 1.25, 0.75 if c % 3 == 0 else 0.2)
	for i in 240: # hedges round the car parks
		var lot: Rect2 = AfLandside.LOTS[i % 2]; var t := rng.randf(); var side := rng.randi() % 3; var p := Vector3(lerpf(lot.position.x, lot.end.x, t), 0, lot.position.y - 1.6) if side == 0 else (Vector3(lot.position.x - 1.8, 0, lerpf(lot.position.y, lot.end.y, t)) if side == 1 else Vector3(lerpf(lot.position.x, lot.end.x, t), 0, lot.end.y + 1.8))
		if _open(p, -0.5) or side != 0: bush.call(p + Vector3(rng.randfn(0, 0.25), 0, rng.randfn(0, 0.25)), 0.85)
	# the far shore side: firs and birches in loose woods between the sites, bushes where nobody mows
	for c in 34:
		var ctr := Vector3(-1560.0 + c * 94.0 + rng.randf_range(-30.0, 30.0), 0, rng.randf_range(-1222.0, -1196.0)); var wide := rng.randf_range(9.0, 34.0); var firs: float = [0.9, 0.15, 0.7, 0.35][c % 4]; var old := rng.randf_range(0.75, 1.55)
		for i in int(wide * rng.randf_range(1.0, 1.7)): # one wood: thick in the middle, young trees and scrub round it
			var q := Vector2(rng.randfn(0, 0.5), rng.randfn(0, 0.5)); var p := ctr + Vector3(q.x * wide, 0, q.y * minf(wide, 15.0)); if p.z > -1172.0 or not _open(p, 3.0): continue
			tree.call(p, old * clampf(1.15 - 0.45 * q.length(), 0.45, 1.15), firs)
		for i in int(wide * 0.8): var p := ctr + Vector3(rng.randfn(0, 0.8) * wide, 0, rng.randfn(0, 0.7) * minf(wide, 14.0)); if p.z < -1172.0 and _open(p, 3.0): bush.call(p, 1.7)
	for c: Vector3 in [AfNorth.HELI, AfNorth.FIRE, AfNorth.CLUB, AfNorth.BOATS]:
		for i in 26:
			var a := rng.randf_range(-1.0, 1.0); var p := c + Vector3(a * 128.0, 0, -36.0 + 26.0 * absf(a) + rng.randfn(0, 5)); if not _open(p, 3.0) or p.z > -1070.0: continue
			if i % 3 == 0: bush.call(p, 1.4)
			else: tree.call(p, 0.95, 0.5)
	grow(); _tufts(lay, rng)

## High grass where the mower does not reach: along the paved edges within half a kilometre of the tower.
func _tufts(lay: AfLayout, rng: RandomNumberGenerator) -> void:
	var out := []; var eye := Vector3(0, 0, 40)
	for e in lay.edges:
		var pts: PackedVector3Array = e["pts"]; var side: float = e["side"]
		for i in pts.size() - 1:
			var d := pts[i + 1] - pts[i]; var l := d.length(); if l < 0.01: continue
			var r := AfLayout.right(d / l) * side; var n := int(l / 0.55) + (1 if rng.randf() < fposmod(l / 0.55, 1.0) else 0)
			for k in n:
				var p := pts[i] + d * rng.randf() + r * (AfLayout.SHOULDER + 0.10 + 2.6 * rng.randf() * rng.randf()); var far := Units.dist_h(p, eye)
				if far > 520.0 or rng.randf() > 1.15 - far / 520.0 or 0.5 + 0.5 * sin(p.x * 0.21) * cos(p.z * 0.17 + p.x * 0.05) < 0.22 or _paved(lay, p): continue
				out.append([p, rng.randf_range(0.45, 1.0)])
	for i in 1500: # the edge of the apron itself
		var p := Vector3(rng.randf_range(-420, 420), 0, -110.15 - 2.4 * rng.randf() * rng.randf()); if not _paved(lay, p) and 0.5 + 0.5 * sin(p.x * 0.17) > 0.15: out.append([p, rng.randf_range(0.45, 1.05)])
	if not out.is_empty(): tufts(out)

## On the pavement or on its shoulder, where nothing grows.
static func _paved(lay: AfLayout, p: Vector3) -> bool: return AfLayout.on_apron(p, 6.0) or AfLayout.on_runway(p, 7.6) or lay.on_taxiway(p, -AfLayout.SHOULDER)
