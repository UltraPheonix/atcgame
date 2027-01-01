class_name CoatHook
extends Node3D
## The coat stand beside the balcony door: your coat, a scarf, a colleague's cap. "Take your coat" is the way home: in endless play it opens the page
## with your report and the times to come back, in an ordinary shift the pause page. Built from code; core/main.gd puts it into the tower.

const AT := Vector3(1.42, 50.0, 6.80)          ## in tower metres
const TOP := 1.74
var _coat: MeshInstance3D

func _ready() -> void:
	name = "CoatHook"; position = AT; rotation.y = 2.75; var m: TowerMaterials = Game.tower.mats
	_add(_turn([[0.0, 0.0], [0.19, 0.0], [0.20, 0.012], [0.19, 0.024], [0.06, 0.036], [0.030, 0.05], [0.022, 0.08]], 36), m.get_mat("metal_dark", false))
	_add(_turn([[0.0215, 0.07], [0.0195, 0.9], [0.018, TOP - 0.05], [0.024, TOP - 0.03], [0.030, TOP], [0.026, TOP + 0.03], [0.012, TOP + 0.05], [0.0, TOP + 0.053]], 24), m.get_mat("oak", false))
	for i in 6:
		var a := i * TAU / 6.0 + 0.3; var up := i % 2 == 0; var y := TOP - 0.06 if up else TOP - 0.24; var out := Vector3(cos(a), 0, sin(a)); var p := []
		for q in [[0.015, 0.0], [0.06, -0.012], [0.105, 0.004], [0.128, 0.045], [0.135, 0.082]] if up else [[0.015, 0.0], [0.045, -0.018], [0.075, -0.008], [0.090, 0.028]]: p.append(out * q[0] + Vector3.UP * (y + q[1]))
		_add(_pipe(p, func(_v): return 0.0062, 10, 24), m.get_mat("brass", false)); var ball := SphereMesh.new(); ball.radius = 0.0105; ball.height = 0.021; ball.radial_segments = 14; ball.rings = 8; _add(ball, m.get_mat("brass", false), p[-1])
	# the coat hangs by its loop from an upper hook, the scarf and the cap from two others
	_coat = MeshInstance3D.new(); _coat.mesh = _coat_mesh(); _coat.material_override = m.get_mat("fabric_dark", false); _coat.position = _hook(0) + Vector3(0, -0.03, 0); _coat.rotation.y = -(0.3) + PI * 0.5; add_child(_coat)
	for i in 4: var b := SphereMesh.new(); b.radius = 0.0105; b.height = 0.009; b.radial_segments = 16; b.rings = 6; _add(b, m.get_mat("metal_dark", false), _front(0.25 + i * 0.145), _coat, Vector3(PI * 0.5, 0, 0))
	var s := _hook(2) - Vector3(0, 0.03, 0); var o := Vector3(cos(2.0 * TAU / 6.0 + 0.3), 0, sin(2.0 * TAU / 6.0 + 0.3)); var side := o.cross(Vector3.UP)
	for w in [[-1.0, 0.62], [1.0, 0.50]]: _add(_pipe([s + Vector3(0, 0.006, 0) - side * w[0] * 0.004, s + side * w[0] * 0.030 + Vector3(0, -0.035, 0), s + side * w[0] * 0.040 + Vector3(0, -0.22, 0) + o * 0.01, s + side * w[0] * 0.036 + Vector3(0, -w[1], 0)], func(v): return lerpf(0.020, 0.034, smoothstep(0.0, 0.35, v)), 14, 26, 0.42), m.get_mat("wool", false))
	var cap := Node3D.new(); add_child(cap); cap.position = _hook(4) + Vector3(0, -0.012, 0); cap.rotation = Vector3(0.5, -(4.0 * TAU / 6.0 + 0.3) + PI * 0.5, 0.0)
	_add(_turn([[0.099, 0.0], [0.101, 0.03], [0.128, 0.068], [0.130, 0.076], [0.10, 0.088], [0.0, 0.092]], 40), m.get_mat("fabric_blue", false), Vector3.ZERO, cap); _add(_turn([[0.1015, 0.002], [0.1035, 0.004], [0.1045, 0.028], [0.1025, 0.030]], 40), m.get_mat("leather", false), Vector3.ZERO, cap)
	var level: Vector3 = Game.tower.light_at(AT + Vector3(0, 0.2, 0)); for x: MeshInstance3D in find_children("*", "MeshInstance3D", true, false): x.set_instance_shader_parameter("level", level); x.layers = 2      # inside: no shadows of clouds on it, no lightning, and the cameras out of doors do not draw its shadow
	var i := Interactable.new("Take your coat and go home"); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(0.52, 1.8, 0.52); c.shape = b; c.position.y = 0.92; i.add_child(c); add_child(i); i.used.connect(_take)
	var body := StaticBody3D.new(); var bs := CollisionShape3D.new(); var cy := CylinderShape3D.new(); cy.radius = 0.2; cy.height = 1.8; bs.shape = cy; bs.position.y = 0.9; body.add_child(bs); add_child(body)
	TowerShade.join(_coat); TowerShade.join(self, [_coat])
	Bus.shift_started.connect(func(_c): _hang(false)); Bus.game_state_changed.connect(func(st): if st == Game.State.SHIFT: _hang(false))

func _hook(i: int) -> Vector3: var a := i * TAU / 6.0 + 0.3; return Vector3(cos(a) * 0.118, TOP - 0.06 + 0.012, sin(a) * 0.118)

func _take(_p: Node) -> void:
	Bus.ui_sound.emit("page"); _hang(true)
	if DayCurve.on(Game.config): Game.end_shift()          # leads to the page with the report and the ways to come back
	else: Game.set_paused(true)

func _hang(gone: bool) -> void: _coat.visible = not gone

# ------------------------------------------------------------------ shapes
func _add(m: Mesh, mat: Material, at := Vector3.ZERO, parent: Node3D = null, turn := Vector3.ZERO) -> void:
	var i := MeshInstance3D.new(); i.mesh = m; i.material_override = mat; i.position = at; i.rotation = turn; (parent if parent != null else self).add_child(i)

## A surface from a grid of points, with soft normals, UVs in metres and tangents along the rows. closed: the last column lies on the first.
static func _skin(rows: Array, closed: bool) -> ArrayMesh:
	var n: int = rows[0].size(); var v := 0.0; var p := PackedVector3Array(); var uv := PackedVector2Array(); var ix := PackedInt32Array(); var no := PackedVector3Array(); var ta := PackedFloat32Array(); no.resize(rows.size() * n)
	for r in rows.size():
		var u := 0.0
		if r > 0: v += (rows[r][n / 4] as Vector3).distance_to(rows[r - 1][n / 4])
		for i in n:
			if i > 0: u += (rows[r][i] as Vector3).distance_to(rows[r][i - 1])
			p.append(rows[r][i]); uv.append(Vector2(u, v))
	for r in rows.size() - 1:
		for i in n - 1:
			var a := r * n + i
			for t in [[a, a + n, a + 1], [a + 1, a + n, a + n + 1]]:
				var f := (p[t[2]] - p[t[0]]).cross(p[t[1]] - p[t[0]])
				for k in t: ix.append(k); no[k] += f
	for r in rows.size():
		if closed: var q := no[r * n] + no[r * n + n - 1]; no[r * n] = q; no[r * n + n - 1] = q
		for i in n:
			var k := r * n + i; var q := no[k].normalized() if no[k].length() > 1e-12 else Vector3.UP; no[k] = q
			var d := p[r * n + (i + 1) % n] - p[r * n + maxi(i - 1, 0)]; d = d - q * q.dot(d); d = d.normalized() if d.length() > 1e-6 else q.cross(Vector3(0.36, 0.48, 0.8)).normalized(); ta.append_array([d.x, d.y, d.z, 1.0])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = p; arr[Mesh.ARRAY_NORMAL] = no; arr[Mesh.ARRAY_TANGENT] = ta; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

## Turned on a lathe: [[radius, height], ...] from the bottom up.
static func _turn(p: Array, n: int) -> ArrayMesh:
	var rows := []
	for q in p: rows.append(range(n + 1).map(func(i: int): var a := -TAU * i / n; return Vector3(cos(a) * q[0], q[1], sin(a) * q[0])))
	return _skin(rows, true)

## A tube along points. radius(v) for v 0..1; flat < 1 presses it together.
static func _pipe(p: Array, radius: Callable, n: int, steps: int, flat := 1.0) -> ArrayMesh:
	var c := Curve3D.new(); for i in p.size(): var t: Vector3 = (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]) / 6.0; c.add_point(p[i], -t, t)
	var rows := []; var side := Vector3.ZERO; var l := c.get_baked_length()
	for s in steps + 1:
		var v := float(s) / steps; var at := c.sample_baked(l * v); var dir := (c.sample_baked(minf(l, l * v + 0.004)) - c.sample_baked(maxf(0.0, l * v - 0.004))).normalized()
		if side == Vector3.ZERO: side = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - dir * side.dot(dir)).normalized(); var up := side.cross(dir); var r: float = radius.call(v) * (1.0 if v < 0.985 or steps < 20 or flat == 1.0 else 0.8)
		rows.append(range(n + 1).map(func(i: int): var a := -TAU * i / n; return at + side * cos(a) * r + up * sin(a) * r * flat))
	return _skin(rows, true)

## Where the buttons sit: the middle of the front, v from the collar to the hem.
static func _front(v: float) -> Vector3: var d := lerpf(0.022, 0.070, smoothstep(0.0, 0.22, v)) + 0.028 * smoothstep(0.35, 1.0, v); return Vector3(0.012, -1.02 * v, d * 1.55 + 0.014)

## A wool coat on one hook: the shoulders fall steeply, the cloth makes long folds that open towards the hem. x = width, z = away from the pole.
static func _coat_mesh() -> ArrayMesh:
	var rows := []; var n := 72; var steps := 44; var all := ArrayMesh.new()
	for s in steps + 1:
		var v := float(s) / steps; var y := -1.02 * v
		var w := lerpf(0.030, 0.165, smoothstep(0.0, 0.26, v)) + 0.050 * smoothstep(0.3, 1.0, v); var d := lerpf(0.022, 0.070, smoothstep(0.0, 0.22, v)) + 0.028 * smoothstep(0.35, 1.0, v); var f := smoothstep(0.10, 0.9, v)
		rows.append(range(n + 1).map(func(i: int):
			var a := TAU * i / n; var fold := 1.0 + f * (0.19 * sin(a * 7.0 + 0.6 + v * 0.8) + 0.08 * sin(a * 12.0 + 2.0 - v)); var q := wrapf(a - PI * 0.5, -PI, PI); fold = lerpf(fold, 1.0, exp(-q * q * 9.0)); var front := 0.012 * smoothstep(0.03, 0.10, v) * smoothstep(0.02, -0.02, q - 0.10) * smoothstep(-0.9, -0.3, q)      # the edge where it is buttoned
			return Vector3(cos(a) * w * fold, y - 0.012 * f * sin(a * 3.0), sin(a) * d * fold + front + d * 0.55)))
	var parts := [_skin(rows, true)]
	# sleeves hang beside it, collar on top
	for sx in [-1.0, 1.0]: parts.append(_pipe([Vector3(sx * 0.095, -0.13, 0.045), Vector3(sx * 0.165, -0.24, 0.062), Vector3(sx * 0.196, -0.46, 0.078), Vector3(sx * 0.188, -0.74, 0.092)], func(v): return lerpf(0.050, 0.043, v) * (1.0 + 0.05 * sin(v * 22.0)), 20, 30, 0.72))
	parts.append(_pipe([Vector3(-0.060, -0.115, 0.095), Vector3(-0.058, -0.03, 0.062), Vector3(0.0, 0.004, 0.028), Vector3(0.058, -0.03, 0.062), Vector3(0.060, -0.115, 0.095)], func(v): return 0.030 - 0.012 * absf(v - 0.5), 14, 26, 0.45))
	for x in parts: all.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, x.surface_get_arrays(0))
	return all
