class_name AfLandside
extends RefCounted
## Everything outside the fence line: access road loop, car parks, cars, trees, street lamps, plus the perimeter road and fence.

const A = preload("res://airfield/af_kit.gd")
const L = preload("res://airfield/af_lines.gd")
const LOTS := [Rect2(-152, 196, 304, 226), Rect2(172, 196, 216, 226)]
const GARAGE := Rect2(-392, 196, 212, 118)
const STALL := 2.6
const CAR_COLS := [Color(0.90, 0.90, 0.89), Color(0.80, 0.81, 0.82), Color(0.55, 0.57, 0.59), Color(0.28, 0.29, 0.31), Color(0.10, 0.105, 0.115), Color(0.12, 0.17, 0.30), Color(0.42, 0.06, 0.06), Color(0.24, 0.32, 0.30), Color(0.62, 0.58, 0.50), Color(0.88, 0.88, 0.87)]

static var _roads := []
var root := Node3D.new()
var lt: AfLights
var cars: Array = []        ## MultiMeshInstance3D, thinned at low quality
var trees: MultiMeshInstance3D

static func _road(p: Array, w: float, mark: String, r := 26.0) -> void:
	_roads.append({"pts": Airport.smooth_path(p.map(func(q): return Vector3(q[0], 0, q[1])), r), "w": w, "mark": mark})

static func roads() -> Array:
	_roads = []
	_road([[432, 650], [432, 167], [-432, 167], [-432, 452], [408, 452], [408, 650]], 11.0, "one", 30.0)
	_road([[418, 181.5], [-418, 181.5]], 7.4, "one")
	_road([[-437, 262], [-1346, 262], [-1346, 180]], 8.0, "two")
	_road([[-942, 262], [-942, 180]], 7.0, "two"); _road([[-716, 262], [-716, 180]], 7.0, "two")
	_road([[437, 262], [1292, 262], [1292, 84]], 7.4, "two"); _road([[950, 262], [950, 150]], 6.5, "two")
	_road([[-437, 330], [-392, 330], [-300, 330], [-300, 314]], 7.0, "two", 10.0)
	for x in [-60, 60, 280]: _road([[x, 452], [x, 418]], 7.0, "two")
	# perimeter road
	_road([[668, 62], [668, 222], [2282, 222], [2282, -1238], [-2282, -1238], [-2282, 222], [-1386, 222], [-1386, 30], [-1330, 30]], 5.0, "", 40.0)
	_road([[-660, 60], [-660, 186], [-1003, 186], [-1003, 60]], 5.5, "plain", 14.0)
	_road([[-1300, 56], [1076, 56]], 6.4, "")
	return _roads

static func paving() -> Array:
	return [{"r": Rect2(-222, 150, 444, 11.4), "k": "paving"}, {"r": Rect2(-222, 173.5, 444, 4), "k": "paving"}, {"r": LOTS[0], "k": "road"}, {"r": LOTS[1], "k": "road"}, {"r": GARAGE.grow(4), "k": "road"},
		{"r": Rect2(-1352, 131, 332, 104), "k": "road"}, {"r": Rect2(-985, 170, 325, 12), "k": "road"}, {"r": Rect2(1200, 76, 152, 26), "k": "road"}, {"r": Rect2(-625, 136, 404, 26), "k": "road"}, {"r": Rect2(222, 136, 413, 26), "k": "road"}, {"r": Rect2(-26, 186, 52, 10), "k": "paving"}]

## Stall lines, zebra crossings: one dashed ribbon paints a whole row.
static func paint(ln: AfLines) -> void:
	for lot in LOTS:
		var z: float = lot.position.y + 6.0
		while z + 17.4 < lot.end.y:
			for q in [z + 2.6, z + 14.8]:
				ln.line(Vector3(lot.position.x + 8, 0, q), Vector3(lot.end.x - 8, 0, q), 5.2, L.WHITE, Vector2(STALL, 0.11))
			z += 17.4
	for x in [-95.0, 0.0, 95.0]:
		for z in [167.0, 181.5]: ln.line(Vector3(x - 3.6, 0, z), Vector3(x + 3.6, 0, z), 10.4 if z < 170.0 else 6.8, L.WHITE, Vector2(1.2, 0.6))
	for i in 34: ln.line(Vector3(-1335.0 + i * 9.4, 0, 131.5), Vector3(-1335.0 + i * 9.4, 0, 148.0), 0.12, L.WHITE)

func _init(lights: AfLights) -> void:
	root.name = "Landside"; lt = lights
	_garage(); _cars(); _trees(); _lamps(); _fence()

func _loft(k: AfKit, st: Array, col: Color, pat: int, glass := false) -> void:
	# st: [z, half width low, half width high, y low, y high]
	for i in st.size() - 1:
		var a: Array = st[i]; var b: Array = st[i + 1]
		k.quad(Vector3(a[1], a[3], a[0]), Vector3(a[2], a[4], a[0]), Vector3(b[2], b[4], b[0]), Vector3(b[1], b[3], b[0]), col, pat)
		k.quad(Vector3(-b[1], b[3], b[0]), Vector3(-b[2], b[4], b[0]), Vector3(-a[2], a[4], a[0]), Vector3(-a[1], a[3], a[0]), col, pat)
		k.quad(Vector3(-a[2], a[4], a[0]), Vector3(-b[2], b[4], b[0]), Vector3(b[2], b[4], b[0]), Vector3(a[2], a[4], a[0]), col, pat if not glass or i == 1 else A.CHROME)
	var f: Array = st[0]; var g: Array = st[-1]
	k.quad(Vector3(f[2], f[4], f[0]), Vector3(-f[2], f[4], f[0]), Vector3(-f[1], f[3], f[0]), Vector3(f[1], f[3], f[0]), col, pat)
	k.quad(Vector3(-g[2], g[4], g[0]), Vector3(g[2], g[4], g[0]), Vector3(g[1], g[3], g[0]), Vector3(-g[1], g[3], g[0]), col, pat)

## 0 saloon, 1 SUV, 2 van. About 70 triangles each; nose towards -Z.
func car(kind: int) -> AfKit:
	var k := A.new(); var body := Color(1, 1, 1); var glass := Color(0.05, 0.06, 0.07)
	if kind == 0:
		_loft(k, [[-2.25, 0.78, 0.74, 0.30, 0.62], [-1.0, 0.90, 0.84, 0.24, 0.88], [1.45, 0.90, 0.84, 0.24, 0.92], [2.25, 0.80, 0.76, 0.32, 0.86]], body, A.PAINT)
		_loft(k, [[-0.95, 0.80, 0.78, 0.86, 0.90], [-0.15, 0.80, 0.60, 0.86, 1.42], [0.95, 0.80, 0.60, 0.88, 1.40], [1.75, 0.78, 0.74, 0.86, 0.92]], glass, A.CHROME)
		k.quad(Vector3(-0.58, 1.435, -0.15), Vector3(0.58, 1.435, -0.15), Vector3(0.58, 1.415, 0.95), Vector3(-0.58, 1.415, 0.95), body, A.PAINT)
	elif kind == 1:
		_loft(k, [[-2.30, 0.82, 0.80, 0.36, 0.84], [-1.10, 0.94, 0.90, 0.30, 1.04], [2.15, 0.94, 0.90, 0.32, 1.08], [2.30, 0.88, 0.86, 0.40, 1.0]], body, A.PAINT)
		_loft(k, [[-1.05, 0.86, 0.84, 1.02, 1.06], [-0.40, 0.86, 0.68, 1.02, 1.68], [1.80, 0.86, 0.68, 1.04, 1.70], [2.20, 0.84, 0.80, 1.04, 1.12]], glass, A.CHROME)
		k.quad(Vector3(-0.66, 1.70, -0.40), Vector3(0.66, 1.70, -0.40), Vector3(0.66, 1.72, 1.80), Vector3(-0.66, 1.72, 1.80), body, A.PAINT)
	else:
		_loft(k, [[-2.65, 0.90, 0.86, 0.36, 0.98], [-2.0, 0.98, 0.94, 0.30, 1.16], [-1.35, 0.98, 0.90, 0.30, 1.98], [2.65, 0.98, 0.90, 0.34, 2.02]], body, A.PAINT)
		k.quad(Vector3(-0.82, 1.90, -1.42), Vector3(0.82, 1.90, -1.42), Vector3(0.88, 1.20, -2.0), Vector3(-0.88, 1.20, -2.0), glass, A.CHROME)
	for x in [-0.86, 0.86]:
		for z in [-1.4, 1.45]: k.box(Vector3(x, 0.0, z), Vector3(0.20, 0.64, 0.62), Color(0.045, 0.045, 0.05))
	k.flat(Rect2(-1.0, -2.4, 2.0, 4.85), 0.03, Color(0.10, 0.10, 0.10), A.PLAIN) # contact shadow
	return k

func set_quality(q: int) -> void:
	for m in cars:
		m.multimesh.visible_instance_count = -1 if q >= 2 else int(m.multimesh.instance_count * (0.7 if q == 1 else 0.45))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trees.multimesh.visible_instance_count = -1 if q >= 1 else int(trees.multimesh.instance_count * 0.6)

func _cars() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	var xf := [[], [], []]; var col := [[], [], []]
	var put := func(p: Vector3, yaw: float) -> void:
		var r := rng.randf(); var t := 0 if r < 0.46 else (1 if r < 0.90 else 2)
		xf[t].append(Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.03, 0.03)), p + Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.25, 0.25)))); col[t].append(Color(CAR_COLS[rng.randi() % CAR_COLS.size()], 0.0))
	for li in LOTS.size():
		var lot: Rect2 = LOTS[li]; var z: float = lot.position.y + 6.0
		while z + 17.4 < lot.end.y:
			var near := 1.0 - (z - lot.position.y) / lot.size.y
			for q in [[z + 2.6, 0.0], [z + 14.8, PI]]:
				var n := int((lot.size.x - 16.0) / STALL)
				for i in n:
					if (i + 3) % 24 < 2: continue # planted island
					if rng.randf() < lerpf(0.26, 0.80, near) * (1.0 if li == 0 else 0.72): put.call(Vector3(lot.position.x + 8 + (i + 0.55) * STALL, 0.0, q[0]), q[1] + (PI if rng.randf() < 0.18 else 0.0))
			z += 17.4
	for i in 70: # roof of the garage
		var c := i % 35; var row := i / 35
		if rng.randf() < 0.55: put.call(Vector3(GARAGE.position.x + 14 + c * 5.4, 12.45, GARAGE.position.y + 24 + row * 60.0), 0.0 if row == 0 else PI)
	for i in 26: put.call(Vector3(rng.randf_range(-205, 205), 0, 162.8 if i % 3 else 171.0), PI * 0.5 + (0.0 if true else 0.0))
	for i in 22: put.call(Vector3(-980 + i * 13.5 + rng.randf() * 3, 0, 176.0), 0.0)
	for i in 30: put.call(Vector3(1206 + i * 4.8, 0, 94.0), 0.0 if i % 2 else PI)
	for t in 3:
		for i in xf[t].size(): # how much lamplight falls on it at night
			var o: Vector3 = xf[t][i].origin; var lit := 0.035
			for q in _lot_lamps(): lit += 0.30 * pow(1.0 + pow(Units.dist_h(o, q) / 9.0, 2.0), -1.35)
			col[t][i].a = lit
		var perm := range(xf[t].size()); rng.seed = 100 + t # shuffled, so thinning the count thins evenly
		for i in range(perm.size() - 1, 0, -1): var j := rng.randi_range(0, i); var h: int = perm[i]; perm[i] = perm[j]; perm[j] = h
		xf[t] = perm.map(func(i): return xf[t][i]); col[t] = perm.map(func(i): return col[t][i])
		var m := car(t).multi(["Saloons", "Suvs", "Vans"][t], xf[t], col[t], 1400.0, true); cars.append(m); root.add_child(m)
	# lorries on the cargo docks
	var k := A.new(); k.box(Vector3(0, 1.1, 0), Vector3(2.5, 2.8, 12.2), Color(1, 1, 1), A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); k.box(Vector3(0, 0.5, 7.4), Vector3(2.4, 2.6, 2.2), Color(1, 1, 1), A.PAINT); k.box(Vector3(0, 1.9, 8.52), Vector3(2.1, 0.9, 0.06), Color(0.05, 0.06, 0.07), A.CHROME)
	for z in [-4.6, -3.4, 5.4, 7.8]: k.box(Vector3(0, 0, z), Vector3(2.45, 0.95, 0.9), Color(0.05, 0.05, 0.05))
	var tx := []; var tc := []
	for i in 34:
		if rng.randf() < 0.42: tx.append(Transform3D(Basis.IDENTITY, Vector3(-1330.3 + i * 9.4, 0, 138.0))); tc.append([Color(0.9, 0.9, 0.88, 0), Color(0.80, 0.36, 0.07, 0), Color(0.14, 0.24, 0.42, 0), Color(0.62, 0.64, 0.65, 0)][rng.randi() % 4])
	for i in 9: tx.append(Transform3D(Basis.IDENTITY, Vector3([-590, -528, -466, -404, -342, 260, 384, 446, 570][i], 0, 143.5))); tc.append([Color(0.9, 0.9, 0.88, 0), Color(0.13, 0.30, 0.46, 0), Color(0.72, 0.72, 0.70, 0)][i % 3])
	root.add_child(k.multi("Lorries", tx, tc, 1800.0))

func _garage() -> void:
	var k := A.new(); var g := GARAGE; var conc := Color(0.66, 0.65, 0.62)
	for lv in 4:
		var y := lv * 3.1 + 2.75
		k.box(Vector3(g.get_center().x, y, g.get_center().y), Vector3(g.size.x, 0.35, g.size.y), conc, A.PLAIN, 0.0, Color(0.42, 0.42, 0.41), A.ROOF, true)
		for e in [[Vector3(g.get_center().x, y + 0.3, g.position.y), Vector3(g.size.x + 0.4, 1.0, 0.3)], [Vector3(g.get_center().x, y + 0.3, g.end.y), Vector3(g.size.x + 0.4, 1.0, 0.3)], [Vector3(g.position.x, y + 0.3, g.get_center().y), Vector3(0.3, 1.0, g.size.y)], [Vector3(g.end.x, y + 0.3, g.get_center().y), Vector3(0.3, 1.0, g.size.y)]]: k.box(e[0], e[1], Color(0.80, 0.80, 0.78), A.PANEL)
	k.box(Vector3(g.get_center().x, 0, g.get_center().y), Vector3(g.size.x - 9.0, 12.0, g.size.y - 9.0), Color(0.16, 0.16, 0.165), A.PLAIN, 0.0, Color(0, 0, 0, 0), -1, false, 0.10)
	for i in 27:
		for z in [g.position.y + 0.8, g.end.y - 0.8]: k.box(Vector3(g.position.x + 2 + i * 8.0, 0, z), Vector3(0.6, 12.2, 0.6), conc)
	for z in [g.position.y + 8.0, g.end.y - 8.0]: # stair towers
		k.box(Vector3(g.end.x + 1.5, 0, z), Vector3(6, 16.5, 8), Color(0.42, 0.50, 0.53), A.CURTAIN, 3.1, Color(0.6, 0.6, 0.58), A.ROOF)
	root.add_child(k.node("Garage"))

func _trees() -> void:
	var k := A.new(); var rng := RandomNumberGenerator.new(); rng.seed = 4; var bark := Color(0.26, 0.21, 0.16)
	k.cyl(Vector3.ZERO, 0.19, 0.12, 2.5, 7, bark, A.PLAIN, 0.0, false)
	for i in 5: # limbs
		var a := TAU * i / 5.0 + 0.4; var from := Vector3(0, 1.9 + 0.22 * i, 0); var to := from + Vector3(cos(a) * 1.25, 1.7 + 0.2 * (i % 2), sin(a) * 1.25); var side := Vector3(-sin(a), 0, cos(a)) * 0.055
		k.quad(from - side, to - side * 0.4, to + side * 0.4, from + side, bark, A.PLAIN); k.quad(from + side, to + side * 0.4, to - side * 0.4, from - side, bark, A.PLAIN)
	var mesh := k.mesh(); _crown(mesh, rng)
	var xf := []; var cl := []
	var put := func(p: Vector3, s: float) -> void:
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s)), p)); var h := rng.randf_range(0.8, 1.15); cl.append(Color(h, h * rng.randf_range(0.95, 1.05), [0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 2.0, 3.0, 3.0][rng.randi() % 9], rng.randf()))
	for lot in LOTS:
		var z: float = lot.position.y + 6.0
		while z + 17.4 < lot.end.y:
			var n := int((lot.size.x - 16.0) / STALL)
			for i in n:
				if (i + 3) % 24 == 0:
					for q in [z + 2.6, z + 14.8]: put.call(Vector3(lot.position.x + 8 + (i + 1.0) * STALL, 0, q), rng.randf_range(0.75, 1.05))
			z += 17.4
	for i in 46: # avenue along the loop road
		var x := -405.0 + i * 18.0
		put.call(Vector3(x, 0, 436.0), rng.randf_range(0.9, 1.3)); put.call(Vector3(x + 7, 0, 466.0), rng.randf_range(1.0, 1.5))
	for i in 15:
		put.call(Vector3(-446.0, 0, 200.0 + i * 16), rng.randf_range(0.9, 1.4)); put.call(Vector3(446.0, 0, 280.0 + i * 24), rng.randf_range(0.9, 1.5)); put.call(Vector3(394.0, 0, 478.0 + i * 12), rng.randf_range(0.9, 1.4))
		for s in [-1.0, 1.0]: put.call(Vector3(s * 162.0, 0, 200 + i * 15), rng.randf_range(0.8, 1.2))
	for i in 150: # loose groups beyond the car parks
		var c := i / 10; var ctr := Vector3(-380 + c * 54.0 + 20 * sin(c * 3.0), 0, 505 + 55 * cos(c * 2.1)); put.call(ctr + Vector3(rng.randfn(0, 13), 0, rng.randfn(0, 13)), rng.randf_range(0.9, 1.9))
	trees = k.multi("Trees", xf, cl, 2600.0); trees.multimesh.mesh = mesh; root.add_child(trees)

## Leaf cards on the surface of a few overlapping lobes. Normals point away from the crown, so the cards shade like one round body.
func _crown(mesh: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var v := PackedVector3Array(); var n := PackedVector3Array(); var uv := PackedVector2Array(); var c := PackedColorArray(); var mid := Vector3(0, 4.3, 0)
	for l in [[Vector3(0, 4.3, 0), 1.75, 30], [Vector3(1.05, 3.6, 0.5), 1.15, 13], [Vector3(-0.95, 3.7, -0.65), 1.2, 13], [Vector3(0.1, 5.5, -0.2), 1.1, 13], [Vector3(-0.3, 3.5, 1.05), 1.0, 10]]:
		for i in int(l[2]):
			var y := 1.0 - 2.0 * (i + 0.5) / float(l[2]); var a := i * 2.39996 + rng.randf() * 0.5; var d := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
			if d.y < -0.75: continue
			var at: Vector3 = l[0] + d * (l[1] as float) * rng.randf_range(0.55, 0.95); var s := rng.randf_range(0.62, 0.95); var o := (at - mid) / Vector3(2.4, 2.3, 2.4); var deep := clampf(o.length(), 0.25, 1.0) * lerpf(0.72, 1.0, clampf((at.y - 2.4) / 3.2, 0.0, 1.0))
			var f := (d + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.5, 0.7), rng.randf_range(-0.7, 0.7))).normalized(); var r := f.cross(Vector3(0.13, 1, 0.07)).normalized(); var u := r.cross(f).normalized(); var t := rng.randf() * TAU; var r2 := r * cos(t) + u * sin(t); var u2 := u * cos(t) - r * sin(t)
			var q := [at - r2 * s - u2 * s, at + r2 * s - u2 * s, at + r2 * s + u2 * s, at - r2 * s + u2 * s]; var w := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
			for j in [0, 1, 2, 0, 2, 3]: v.append(q[j]); n.append(((q[j] as Vector3) - mid + Vector3(0, 0.5, 0)).normalized()); uv.append(w[j]); c.append(Color(deep, 0, 0))
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_COLOR] = c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); var m := ShaderMaterial.new(); m.shader = load("res://airfield/leaf_tree.gdshader"); m.set_shader_parameter("atlas", load("res://assets/world/trees.png")); mesh.surface_set_material(mesh.get_surface_count() - 1, m)

static func _lot_lamps() -> Array:
	var out := []
	for lot in LOTS:
		for i in int(lot.size.x / 38.0):
			for j in 6: out.append(Vector3(lot.position.x + 22 + i * 38.0, 0, lot.position.y + 23.4 + j * 34.8 + (-2.0 if j % 2 else 2.0)))
	return out

func _lamps() -> void:
	var k := A.new(); var grey := Color(0.36, 0.37, 0.38)
	k.cyl(Vector3.ZERO, 0.13, 0.08, 9.0, 6, grey, A.PAINT, 0.0, false); k.beam(Vector3(0, 8.9, 0), Vector3(0, 9.3, -1.8), 0.09, grey, A.PAINT); k.box(Vector3(0, 9.2, -2.0), Vector3(0.32, 0.12, 0.8), grey, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	var xf := []; var pools := []
	var put := func(p: Vector3, toward: Vector3) -> void:
		var b := Basis(Vector3.UP, Units.yaw(Units.hdg_of(toward))); xf.append(Transform3D(b, p)); var q := p + toward * 2.0
		lt.lamp(q + Vector3(0, 9.12, 0), AfLights.WARM, 0.85, AfLights.LANDSIDE); pools.append(q)
	for r in roads():
		if r.w < 6.0 or r.mark == "": continue
		for q in AfLayout.along(r.pts, 42.0, 12.0, 12.0):
			var side: Vector3 = AfLayout.right(q[1]) * (r.w * 0.5 + 1.2); var p: Vector3 = q[0] + side
			if p.z < 180.0 and absf(p.x) < 222.0: continue
			put.call(p, -side.normalized())
	for lot in LOTS:
		for i in int(lot.size.x / 38.0):
			for j in 6: put.call(Vector3(lot.position.x + 22 + i * 38.0, 0, lot.position.y + 23.4 + j * 34.8), Vector3(0, 0, -1 if j % 2 else 1))
	for i in 16: pools.append(Vector3(-202.0 + i * 27.0, 0, 158.0)); pools.append(Vector3(-202.0 + i * 27.0, 0, 164.0)) # the lit hall spills onto the kerb
	root.add_child(k.multi("StreetLamps", xf, [], 1500.0, false))
	# soft pools of light under them
	var pm := PlaneMesh.new(); pm.size = Vector2(64, 64); var mat := ShaderMaterial.new(); mat.shader = load("res://airfield/pool.gdshader"); pm.material = mat; mat.render_priority = -10
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = pm; mm.instance_count = pools.size()
	for i in pools.size(): mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pools[i] + Vector3(0, 0.05, 0)))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.name = "LampPools"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(mi)

func _fence() -> void:
	var k := A.new()
	var runs := [[[650, 100], [650, 240], [2306, 240], [2306, -1264], [-2306, -1264], [-2306, 240], [-1362, 240], [-1362, 128], [-1331, 128]], [[-1029, 128], [-1012, 128], [-1012, 240], [-640, 240], [-640, 100]], [[1196, 78], [1196, 240]], [[1356, 78], [1356, 240]]]
	for r in runs:
		for i in r.size() - 1:
			var a := Vector3(r[i][0], 0, r[i][1]); var b := Vector3(r[i + 1][0], 0, r[i + 1][1])
			var n := maxi(1, int(a.distance_to(b) / 60.0))
			for j in n:
				var p := a.lerp(b, float(j) / n); var q := a.lerp(b, float(j + 1) / n); k.quad(p + Vector3(0, 2.9, 0), q + Vector3(0, 2.9, 0), q - Vector3(0, 0.1, 0), p - Vector3(0, 0.1, 0), Color.WHITE)
	var m := k.mesh(); var mat := ShaderMaterial.new(); mat.shader = load("res://airfield/fence.gdshader"); m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.name = "Fence"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(mi)
