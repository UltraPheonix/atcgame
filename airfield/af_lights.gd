class_name AfLights
extends Node3D
## Airfield lighting: every lamp in one MultiMesh, switched by circuit.

enum {RWY_S, RWY_N, ALS_27L, ALS_09R, ALS_27R, ALS_09L, PAPI_27L, PAPI_09R, PAPI_27R, PAPI_09L, SEQ_27L, SEQ_09R, SEQ_27R, SEQ_09L, TWY_EDGE, TWY_CL, STOPBAR, GUARD, APRON, OBSTRUCTION, LANDSIDE, BEACON, COUNT}
enum {WHITE, YELLOW, GREEN, RED, BLUE, FLASH, WARM, FLOOD}
const ENDS := ["27L", "09R", "27R", "09L"]
const FITTING_SQUARE := 200.0
const FITTING_REACH := 520.0          ## as in airfield/fitting.gdshader
const STEP := [0.0, 0.16, 0.32, 0.62, 1.15, 2.1]   ## visual brightness of control-panel steps 0..5

var level := PackedFloat32Array()     ## shown now
var target := PackedFloat32Array()    ## where it is heading (lamps take about half a second)
var stop_bars := {}                   ## hold node id -> {ids: PackedInt32Array, on: bool}
var mat := ShaderMaterial.new()
var fixtures := {"edge": [], "twy": []}   ## positions of elevated fittings
var als_posts: Array = []             ## [pos, width along z] for the structures
var _l: Array = []                    ## [pos, front heading, sharpness, papi, flash, colour, back, intensity, circuit]
var mm: MultiMesh
var lay: AfLayout
var fittings: MultiMesh               ## the hardware under the lamps near the eye
var _fit: MultiMeshInstance3D
var _squares := {}                    ## all of it: square -> [box, buffer]
var _near := []
var _eye := Vector3.INF
var _reach := 0.0

func _init(l: AfLayout) -> void:
	name = "Lights"; lay = l
	level.resize(24); target.resize(24); level.fill(0.0)
	for id in Airport.PAIRS: _runway(id)
	for i in 4: _approach(ENDS[i], i)
	_taxiways()
	_holds()

## A lamp. `front` = compass heading the beam points to; sharp 0 = all round.
func lamp(p: Vector3, col: int, power: float, circuit: int, front := 0.0, sharp := 0.0, back := -1, papi := 0.0, flash := 0.0) -> int:
	_l.append([p, front, sharp, papi, flash, col, back, power, circuit])
	return _l.size() - 1

func _runway(pair: String) -> void:
	var q: Dictionary = Airport.PAIRS[pair]; var c := RWY_S if pair == "09R/27L" else RWY_N
	var len: float = q.x1 - q.x0; var n := int(round(len / 60.0))
	for i in range(0, n + 1):
		var x: float = lerpf(q.x0, q.x1, float(i) / n)
		if i == 0 or i == n: continue
		var to_w := YELLOW if x > q.x1 - 600.0 else WHITE   # seen by traffic heading east
		var to_e := YELLOW if x < q.x0 + 600.0 else WHITE
		for s in [-1.0, 1.0]:
			var p := Vector3(x, 0.38, q.z + s * 24.3)
			lamp(p, to_w, 1.5, c, 270.0, 2.5, to_e); fixtures.edge.append(p)
	for e in [[q.x0, -1.0, 270.0], [q.x1, 1.0, 90.0]]:
		for k in 16: # threshold green outwards, runway end red inwards
			var z: float = q.z + lerpf(-22.8, 22.8, k / 15.0)
			var p := Vector3(e[0] + e[1] * 1.8, 0.30, z)
			lamp(p, GREEN, 1.5, c, e[2], 2.5, RED); fixtures.edge.append(p)
	var m := int(len / 15.0)
	for i in range(1, m):
		var x: float = q.x0 + i * 15.0
		var f := func(rem: float) -> int: return WHITE if rem > 900.0 else (RED if rem < 300.0 or i % 2 == 0 else WHITE)
		lamp(Vector3(x, 0.03, q.z + 0.65), f.call(q.x1 - x), 0.75, c, 270.0, 5.0, f.call(x - q.x0))
	for side in [[q.x0, 1.0, 270.0], [q.x1, -1.0, 90.0]]:
		for i in range(1, 31):
			for s in [-1.0, 1.0]:
				for k in 3: lamp(Vector3(side[0] + side[1] * i * 30.0, 0.03, q.z + s * (9.6 + k * 1.5)), WHITE, 0.55, c, side[2], 6.0)

func _approach(id: String, i: int) -> void:
	var rw: Dictionary = Airport.RWY[id]
	var d := Units.dir(rw.hdg).round(); var r := AfLayout.right(d); var out: float = fposmod(rw.hdg + 180.0, 360.0)
	var A := ALS_27L + i; var S := SEQ_27L + i
	var P := func(dist: float, x: float) -> Vector3: return rw.thr - d * dist + r * x + Vector3(0, _als_y(rw.thr - d * dist), 0)
	var full: bool = id in ["27R", "09L"]
	var ft := 0.3048
	if full: # ALSF-2
		for k in range(1, 25):
			var x := k * 100.0 * ft
			for j in 5: lamp(P.call(x, (j - 2) * 1.02), WHITE, 1.5, A, out, 2.2)
			als_posts.append([P.call(x, 0.0), 4.6])
			if k < 10: # red side rows
				for s in [-1.0, 1.0]:
					for j in 3: lamp(P.call(x, s * (10.9 + j * 1.5)), RED, 1.2, A, out, 2.2)
					als_posts.append([P.call(x, s * 12.4), 3.4])
			if k == 5:
				for s in [-1.0, 1.0]:
					for j in 4: lamp(P.call(x, s * (4.0 + j * 1.5)), WHITE, 1.3, A, out, 2.2)
					als_posts.append([P.call(x, s * 6.2), 5.0])
			if k == 10:
				for s in [-1.0, 1.0]:
					for j in 8: lamp(P.call(x, s * (4.5 + j * 1.52)), WHITE, 1.4, A, out, 2.2)
					als_posts.append([P.call(x, s * 9.8), 11.4])
			if k >= 10: lamp(P.call(x, 0.0) + Vector3(0, 0.25, 0) - d * 0.6, FLASH, 7.0, S, out, 1.6, -1, 0.0, 1.0 + (24 - k) / 14.0)
	else: # MALSR
		for k in range(1, 8):
			var x := k * 200.0 * ft
			for j in 5: lamp(P.call(x, (j - 2) * 0.76), WHITE, 1.4, A, out, 2.2)
			als_posts.append([P.call(x, 0.0), 3.6])
			if k == 5:
				for s in [-1.0, 1.0]:
					for j in 5: lamp(P.call(x, s * (6.6 + j * 0.76)), WHITE, 1.4, A, out, 2.2)
					als_posts.append([P.call(x, s * 8.1), 3.6])
		for k in range(8, 13):
			lamp(P.call(k * 200.0 * ft, 0.0), FLASH, 7.0, S, out, 1.6, -1, 0.0, 1.0 + (12 - k) / 4.0); als_posts.append([P.call(k * 200.0 * ft, 0.0), 0.8])
		for s in [-1.0, 1.0]: lamp(rw.thr + r * s * 35.0 + Vector3(0, 0.7, 0), FLASH, 6.0, S, out, 1.6, -1, 0.0, 5.0)
	# PAPI on the left, 320 m in; the unit nearest the runway is set highest
	for k in 4:
		var c: Vector3 = rw.thr + d * Airport.AIM_DIST - r * (22.5 + 15.0 + k * 9.0) + Vector3(0, 0.75, 0)
		for j in [-0.45, 0.45]: lamp(c + r * j - d * 0.7, RED, 2.6, PAPI_27L + i, out, 8.0, -1, [3.5, 3.17, 2.83, 2.5][k])

## Approach lights stay level with the runway; past the shore they stand on a pier.
static func _als_y(p: Vector3) -> float:
	return 0.45 + clampf((absf(p.x) - 1900.0) / 400.0, 0.0, 1.0) * 1.1

func _taxiways() -> void:
	var placed := {}
	for e in lay.edges:
		var straight: bool = e.pts.size() <= 3
		var off := AfLayout.offset(e.pts, 2.6 * e.side)
		for q in AfLayout.along(off, 46.0 if straight else 14.0, 1.0, 1.0):
			var p: Vector3 = q[0]
			if lay.on_taxiway(p, -1.2) or AfLayout.on_runway(p, 9.0) or AfLayout.on_apron(p): continue
			if _crowded(placed, p, 9.0): continue
			p.y = 0.36; lamp(p, BLUE, 0.85, TWY_EDGE); fixtures.twy.append(p)
	# apron north edge
	for x in range(-1350, 1351, 45):
		var skip := false
		for c in Airport.CONNECTORS.values(): skip = skip or absf(x - c) < 27.0
		if not skip: lamp(Vector3(x, 0.36, AfLayout.CONCRETE_N - 1.5), BLUE, 0.85, TWY_EDGE); fixtures.twy.append(Vector3(x, 0.36, AfLayout.CONCRETE_N - 1.5))
	var cl := {}
	for c in lay.curves:
		if c.stand: continue
		if c.rwy and Airport.CROSSINGS.values().has(Airport.nodes[c.node].p.x): continue
		var i := 0
		for q in AfLayout.along(c.pts, 12.0):
			if not _crowded(cl, q[0], 5.0):
				var h := Units.hdg_of(q[1]); var col := YELLOW if c.rwy and i % 2 == 1 else GREEN
				lamp(q[0] + Vector3(0, 0.03, 0) + AfLayout.right(q[1]) * 0.35, col, 0.62, TWY_CL, h, 4.0, col)
			i += 1
	for n in lay.lines:
		var a: Vector3 = lay.lines[n][0]; var b: Vector3 = lay.lines[n][1]
		var exit: bool = Airport.EXITS.has(n); var i := 0
		for q in AfLayout.along(PackedVector3Array([a, b]), 30.0 if not exit else 15.0, 6.0, 6.0):
			i += 1
			if AfLayout.on_runway(q[0], 2.0) or _crowded(cl, q[0], 11.0): continue
			var h := Units.hdg_of(q[1])
			var rz: float = Airport.PAIRS[Airport.EXITS[n].pair].z if exit else 0.0
			var col := YELLOW if exit and i % 2 == 0 and absf(q[0].z - rz) < Airport.HOLD_DIST else GREEN
			lamp(q[0] + Vector3(0, 0.03, 0) + AfLayout.right(q[1]) * 0.35, col, 0.62, TWY_CL, h, 4.0, col)

func _crowded(set: Dictionary, p: Vector3, r: float) -> bool:
	var k := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o in set.get(k + Vector2i(dx, dz), []):
				if Units.dist_h(o, p) < r: return true
	if not set.has(k): set[k] = []
	set[k].append(p)
	return false

func _holds() -> void:
	for id in Airport.nodes:
		var nd: Dictionary = Airport.nodes[id]
		if nd.kind != "hold": continue
		var d := AfMarkings.to_runway(id); var r := AfLayout.right(d); var away := Units.hdg_of(-d)
		var ids := PackedInt32Array()
		for k in 9: ids.append(lamp(nd.p - d * 1.9 + r * (k - 4) * 2.7 + Vector3(0, 0.04, 0), RED, 1.15, STOPBAR, away, 1.6))
		stop_bars[id] = {"ids": ids, "on": true}
		for s in [-1.0, 1.0]: # runway guard lights
			var c: Vector3 = nd.p - d * 0.6 + r * s * 14.8 + Vector3(0, 0.62, 0)
			lamp(c - r * 0.28, YELLOW, 2.0, GUARD, away, 1.8, -1, 0.0, 3.0); lamp(c + r * 0.28, YELLOW, 2.0, GUARD, away, 1.8, -1, 0.0, 4.0)
			fixtures.twy.append(c)

func build() -> void:
	mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = _quad(); mm.instance_count = _l.size()
	for i in _l.size():
		var a: Array = _l[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, a[0]))
		mm.set_instance_custom_data(i, Color(deg_to_rad(a[1]), a[2], a[3], a[4]))
		mm.set_instance_color(i, Color(a[5], a[6], a[7], a[8]))
	mm.custom_aabb = AABB(Vector3(-2700, -20, -1300), Vector3(5400, 120, 2000))
	mat.shader = load("res://airfield/lamps.gdshader"); mat.render_priority = 20
	mat.set_shader_parameter("level", level)
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat; mi.name = "Lamps"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi); _fittings()

## The hardware under the elevated lamps, in one MultiMesh that holds the squares near the eye (see _near_fittings).
func _fittings() -> void:
	var k := AfKit.new(); var metal := Color(0.62, 0.60, 0.52, 0.0)
	k.box(Vector3(0, -0.33, 0), Vector3(0.34, 0.05, 0.34), Color(0.30, 0.30, 0.30, 0.0), 0)
	k.cyl(Vector3(0, -0.30, 0), 0.035, 0.035, 0.18, 5, metal, 0, 0.0, false)
	k.cyl(Vector3(0, -0.13, 0), 0.075, 0.09, 0.07, 7, metal); k.cyl(Vector3(0, -0.06, 0), 0.08, 0.045, 0.13, 7, Color(1, 1, 1, 1))
	fittings = MultiMesh.new(); fittings.transform_format = MultiMesh.TRANSFORM_3D; fittings.use_custom_data = true; fittings.mesh = k.mesh()
	for q in [[fixtures.edge, Color(0.9, 0.9, 0.85)], [fixtures.twy, Color(0.10, 0.22, 0.9)]]:
		for p: Vector3 in q[0]:
			var s: Array = _squares.get_or_add(Vector2i((Vector2(p.x, p.z) / FITTING_SQUARE).floor()), [AABB(p, Vector3.ZERO), PackedFloat32Array()]); var c: Color = q[1]
			s[0] = s[0].expand(p); s[1].append_array(PackedFloat32Array([1, 0, 0, p.x, 0, 1, 0, p.y, 0, 0, 1, p.z, c.r, c.g, c.b, c.a]))
	var sm := ShaderMaterial.new(); sm.shader = load("res://airfield/fitting.gdshader")
	_fit = MultiMeshInstance3D.new(); _fit.multimesh = fittings; _fit.name = "Fittings"; _fit.material_override = sm; _fit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _fit.visible = false; add_child(_fit)

## fitting.gdshader folds each fitting away beyond 520 m (more through a longer lens): squares that lie wholly beyond are not in the MultiMesh at all.
func _near_fittings() -> void:
	var cam := get_viewport().get_camera_3d(); if cam == null: return
	var p := cam.global_position; var reach := FITTING_REACH / maxf(tan(deg_to_rad(cam.fov) * 0.5) * 1.7, 0.01)
	if p.distance_squared_to(_eye) < 100.0 and absf(reach - _reach) < 1.0: return
	_eye = p; _reach = reach; var near := []
	for id: Vector2i in _squares: var b: AABB = _squares[id][0]; if (p - p.clamp(b.position, b.end)).length() < reach + 12.0: near.append(id)
	if near == _near: return
	_near = near; _fit.visible = not near.is_empty(); if near.is_empty(): return
	var buf := PackedFloat32Array(); var box: AABB = _squares[near[0]][0]
	for id: Vector2i in near: buf.append_array(_squares[id][1]); box = box.merge(_squares[id][0])
	fittings.instance_count = buf.size() / 16; fittings.buffer = buf; fittings.custom_aabb = box.grow(0.5)

func _quad() -> ArrayMesh:
	var v := PackedVector3Array(); var u := PackedVector2Array(); var u2 := PackedVector2Array(); var ix := PackedInt32Array()
	for y in [-1.0, 0.0, 1.0]: # glow: a middle row lets the lower half lie on the ground
		for x in [-1.0, 1.0]: v.append(Vector3(x, y, 0)); u.append(Vector2(x * 0.5 + 0.5, y * 0.5 + 0.5)); u2.append(Vector2.ZERO)
	ix.append_array([0, 1, 3, 0, 3, 2, 2, 3, 5, 2, 5, 4])
	for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		v.append(Vector3(q[0], q[1], 0)); u.append(Vector2(q[0] * 0.5 + 0.5, q[1] * 0.5 + 0.5)); u2.append(Vector2(1, 0))
	ix.append_array([6, 7, 8, 6, 8, 9])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m

func set_stop_bar(id: String, on: bool) -> void:
	var b: Dictionary = stop_bars[id]
	if b.on == on: return
	b.on = on
	for i in b.ids:
		var a: Array = _l[i]; mm.set_instance_color(i, Color(a[5], a[6], a[7] if on else 0.0, a[8]))

func step(dt: float) -> void:
	_near_fittings()
	var moved := false
	for i in COUNT:
		if absf(level[i] - target[i]) > 0.001:
			level[i] = move_toward(level[i], target[i], maxf(0.05, target[i]) * dt * 2.5); moved = true
	if moved: mat.set_shader_parameter("level", level)

func snap() -> void:
	for i in 24: level[i] = target[i]
	mat.set_shader_parameter("level", level)
