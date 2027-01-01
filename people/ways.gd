class_name PeopleWays
extends RefCounted
## Where people can walk: a grid of standing places on one or more floors, felt out once with the physics of the building, so that whatever is built later (another
## desk, a higher platform) is walked around by itself. Chairs move, so they are looked at when a way is asked for.

const CELL := 0.2
const BODY := 0.21             ## m: half the width of somebody walking
const STEP := 0.24             ## m: the highest step
const CHAIR := 0.44            ## m kept from the middle of a chair

var tower: Node3D
var star := AStar3D.new()
var at := {}                   ## Vector3i(x, z, level) -> point id; more floors than one lie above each other
var ready := false
var _todo: Array = []          ## [level, height, x, z]
var _new: Array = []
var _shape := CapsuleShape3D.new()
var _skip: Array[RID] = []
var _ids := PackedInt64Array()
var _n := 0
var _seen := {}
var _front: Array[int] = []
var _under := {}               ## Vector4(place, radius) -> the ids of the places there, once the plan is ready
var _groups: Array = []        ## places that hang together, the largest one is the floor

## levels: name -> [floor height, Rect2 in x and z] in tower space
func _init(t: Node3D, levels: Dictionary) -> void:
	tower = t; _shape.radius = BODY; _shape.height = 1.44; var n := 0
	for l in levels:
		var r: Rect2 = levels[l][1]
		for i in range(ceili(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			for j in range(ceili(r.position.y / CELL), floori(r.end.y / CELL) + 1): _todo.append([n, float(levels[l][0]), float(levels[l][2]) if levels[l].size() > 2 else 0.5, i, j])
		n += 1

## Feels out some more of the building; true when it is all known.
func work(ms := 1.5) -> bool:
	if ready: return true
	var sp := tower.get_world_3d().direct_space_state; var t0 := Time.get_ticks_usec(); var g := tower.global_transform
	if _skip.is_empty(): for c: Variant in tower.chairs.values(): if is_instance_valid(c) and c is CollisionObject3D: _skip.append(c.get_rid())
	if tower.get("floors") != null and tower.floors.things != null: for d: Dictionary in tower.floors.things.doors.values(): if not d.node.get_rid() in _skip: _skip.append(d.node.get_rid())          # doors open for whoever walks through them
	var room := TowerLift._room(); if room != null and room.parts.has("door") and not room.parts.door.get_rid() in _skip: _skip.append(room.parts.door.get_rid())
	while not _todo.is_empty():
		var c: Array = _todo.pop_back(); _feel(sp, g, c[0], c[1], c[2], c[3], c[4])
		if Time.get_ticks_usec() - t0 > ms * 1000.0: return false
	while not _new.is_empty():
		_join(_new.pop_back()); if Time.get_ticks_usec() - t0 > ms * 1000.0: return false
	if not _islands(t0 + int(minf(ms, 1e6) * 1000.0)): return false
	ready = true; return true

## Corners that nobody can walk to (behind a sofa, on a cupboard) are no places: whoever stood up beside one would find no way out. True when they are gone.
func _islands(until: int) -> bool:
	if _ids.is_empty(): _ids = star.get_point_ids()
	while _n < _ids.size() or not _front.is_empty():
		if _front.is_empty():
			var id := _ids[_n]; _n += 1; if not _seen.has(id): _seen[id] = true; _groups.append([id]); _front.append(id)
		else:
			for o: int in star.get_point_connections(_front.pop_back()): if not _seen.has(o): _seen[o] = true; _groups[-1].append(o); _front.append(o)
		if Time.get_ticks_usec() > until: return false
	_groups.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size()); var dead := {}
	for g: Array in _groups.slice(1): for id: int in g: dead[id] = true; star.remove_point(id)
	if not dead.is_empty(): for k: Vector3i in at.keys(): if dead.has(at[k]): at.erase(k)
	_groups.clear(); _seen.clear(); _ids = PackedInt64Array(); return true

func _feel(sp: PhysicsDirectSpaceState3D, g: Transform3D, n: int, y: float, depth: float, i: int, j: int) -> void:
	var p := Vector3(i * CELL, y, j * CELL); var q := PhysicsRayQueryParameters3D.create(g * (p + Vector3(0, 0.6, 0)), g * (p - Vector3(0, depth, 0)), 1, _skip); var hit := sp.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.7: return
	var f: Vector3 = g.affine_inverse() * (hit.position as Vector3); var s := PhysicsShapeQueryParameters3D.new(); s.shape = _shape; s.collision_mask = 1 | 32; s.exclude = _skip
	s.transform = Transform3D(Basis(), g * (f + Vector3(0, 0.26 + 0.72, 0)))
	if not sp.intersect_shape(s, 1).is_empty(): return
	var k := Vector3i(i, j, n); var id := star.get_available_point_id(); at[k] = id; star.add_point(id, f); star.set_point_weight_scale(id, 1.0); _new.append(id)

func _join(id: int) -> void:
	var p := star.get_point_position(id); var i := roundi(p.x / CELL); var j := roundi(p.z / CELL); var free := 0
	for n in 4:
		for a in [[1, 0], [0, 1], [1, 1], [1, -1], [-1, 0], [0, -1]]:
			var o: int = at.get(Vector3i(i + a[0], j + a[1], n), -1)
			if o < 0 or o == id: continue
			var h := absf(star.get_point_position(o).y - p.y)
			if h > STEP: continue
			if absi(a[0]) + absi(a[1]) == 1: free += 1
			if a[0] != 0 and a[1] != 0 and not (_has(i + a[0], j, p.y) and _has(i, j + a[1], p.y)): continue
			star.connect_points(id, o)
	if free < 4: star.set_point_weight_scale(id, 1.8)             # along walls and desks only when there is no better way

func _has(i: int, j: int, y: float) -> bool:
	for n in 4:
		var o: int = at.get(Vector3i(i, j, n), -1)
		if o >= 0 and absf(star.get_point_position(o).y - y) <= STEP: return true
	return false

func _near(p: Vector3, r := 1.4) -> int:
	var i := roundi(p.x / CELL); var j := roundi(p.z / CELL); var best := -1; var bd := r * r; var m := ceili(r / CELL)
	for n in 4:
		for a in range(-m, m + 1):
			for b in range(-m, m + 1):
				var o: int = at.get(Vector3i(i + a, j + b, n), -1)
				if o < 0 or star.is_point_disabled(o): continue
				var q := star.get_point_position(o); var d := q.distance_squared_to(p) + 6.0 * (q.y - p.y) * (q.y - p.y)
				if d < bd: bd = d; best = o
	return best

## The nearest place where somebody can stand (tower space); INF when there is none.
func stand(p: Vector3, r := 1.4, avoid: Array = []) -> Vector3:
	var off := _block(avoid); var id := _near(p, r); for o: int in off: star.set_point_disabled(o, false)
	return Vector3.INF if id < 0 else star.get_point_position(id)

## Room for a body at this very place?
func room(p: Vector3) -> bool: return _has(roundi(p.x / CELL), roundi(p.z / CELL), p.y)

## Closes the places around these things and says which ones, so that they can be opened again
func _block(avoid: Array) -> Array[int]:
	var off: Array[int] = []
	for a: Array in avoid:
		var k := Vector4(a[0].x, a[0].y, a[0].z, a[1]); var l: Variant = _under.get(k)
		if l == null:
			l = _around(a[0], a[1])
			if ready:
				if _under.size() >= 200: _under.clear()
				_under[k] = l
		for o: int in l: if not star.is_point_disabled(o): star.set_point_disabled(o, true); off.append(o)
	return off

## The places within r of p on its own floor. Chairs stand still most of the time, so they are looked up once and kept (_under); one that has moved is another place
func _around(p: Vector3, r: float) -> PackedInt64Array:
	var l := PackedInt64Array(); var i := roundi(p.x / CELL); var j := roundi(p.z / CELL); var m := ceili(r / CELL)
	for n in 4:
		for x in range(-m, m + 1):
			for z in range(-m, m + 1):
				var o: int = at.get(Vector3i(i + x, j + z, n), -1); if o < 0: continue
				var q := star.get_point_position(o)
				if absf(q.y - p.y) < 0.6 and Vector2(q.x - p.x, q.z - p.z).length() < r: l.append(o)
	return l

## Chairs that stand around, as things to walk around.
func chairs(but: Node = null) -> Array:
	var o := []
	for c: Node3D in tower.chairs.values():
		if c != but and c is TowerChair and not c.has_meta("fixed"): o.append([tower.to_local(c.global_position), CHAIR])
	return o

## A way from a to b (tower space) as corner points, empty when there is none. avoid: [[place, radius], ...]
func way(a: Vector3, b: Vector3, avoid: Array = []) -> PackedVector3Array:
	var off := _block(avoid); var s := _near(a); var e := _near(b); var out := PackedVector3Array()
	if s >= 0 and e >= 0:
		var raw := star.get_point_path(s, e)
		if raw.size() > 0: out = _straight(raw, a, b)
	for o: int in off: star.set_point_disabled(o, false)
	return out

func _straight(raw: PackedVector3Array, a: Vector3, b: Vector3) -> PackedVector3Array:
	var p := PackedVector3Array([a]); p.append_array(raw)
	if raw[raw.size() - 1].distance_to(b) > 0.05: p.append(b)
	var out := PackedVector3Array([p[0]]); var i := 0
	while i < p.size() - 1:
		var j := mini(i + 40, p.size() - 1)
		while j > i + 1 and not _clear(p[i], p[j]): j -= 1
		out.append(p[j]); i = j
	return out

func _clear(a: Vector3, b: Vector3) -> bool:
	var n := ceili(Vector2(a.x - b.x, a.z - b.z).length() / (CELL * 0.5)); var last := a.y
	for k in range(1, n):
		var q := a.lerp(b, float(k) / n); var ok := false; var i := roundi(q.x / CELL); var j := roundi(q.z / CELL)
		for m in 4:
			var o: int = at.get(Vector3i(i, j, m), -1)
			if o < 0 or star.is_point_disabled(o): continue
			var y := star.get_point_position(o).y
			if absf(y - last) <= STEP * 0.75 and absf(y - q.y) < 0.12: ok = true; last = y; break
		if not ok: return false
	return true
