class_name AfPavement
extends RefCounted
## Pavement surfaces. Layers sit a centimetre apart (grass -0.06, shoulders, concrete, taxiways, runways, paint at 0) which the
## reversed-Z depth buffer resolves cleanly at any distance we can see.

const Y_SHOULDER := -0.042
const Y_RWY_SHOULDER := -0.036
const Y_APRON := -0.030
const Y_TAXI := -0.022
const Y_RUNWAY := -0.012
const Y_ROAD := -0.032
const BLAST := 120.0

var _shader: Shader
var _noise: Texture2D
var _v := {}      ## kind -> PackedVector3Array of triangles
var root := Node3D.new()

func _init(l: AfLayout, roads: Array, paving: Array) -> void:
	root.name = "Pavement"
	_shader = load("res://airfield/pavement.gdshader"); _noise = load("res://assets/airfield/noise.png")
	# taxiways
	for n in l.lines:
		if n == "K": continue
		var a: Vector3 = l.lines[n][0]; var b: Vector3 = l.lines[n][1]
		# connectors stop where the concrete starts
		if a.z > AfLayout.CONCRETE_N: a.z = AfLayout.CONCRETE_N + 1.0
		if b.z > AfLayout.CONCRETE_N: b.z = AfLayout.CONCRETE_N + 1.0
		_ribbon("taxi", PackedVector3Array([a, b]), AfLayout.HW, Y_TAXI)
		_ribbon("shoulder", PackedVector3Array([a, b]), AfLayout.HW + AfLayout.SHOULDER, Y_SHOULDER)
		for e in [a, b]:
			if e.z > AfLayout.CONCRETE_N or AfLayout.on_runway(e): continue
			_disc("taxi", e, AfLayout.HW, Y_TAXI); _disc("shoulder", e, AfLayout.HW + AfLayout.SHOULDER, Y_SHOULDER)
	for c in l.curves:
		if c.apron: continue
		_ribbon("taxi", c.pts, AfLayout.HW, Y_TAXI)
		_ribbon("shoulder", c.pts, AfLayout.HW + AfLayout.SHOULDER, Y_SHOULDER)
	# flares where the connectors meet the apron
	for n in Airport.CONNECTORS:
		var x: float = Airport.CONNECTORS[n]
		for s in [-1.0, 1.0]:
			_flare("taxi", Vector3(x + s * AfLayout.HW, 0, AfLayout.CONCRETE_N), s, 14.0, Y_TAXI)
			_flare("shoulder", Vector3(x + s * (AfLayout.HW + AfLayout.SHOULDER), 0, AfLayout.CONCRETE_N - AfLayout.SHOULDER), s, 10.0, Y_SHOULDER)
	for r in AfLayout.APRONS:
		_rect("apron", r, Y_APRON)
		_rect("shoulder", r.grow(6.0), Y_SHOULDER)
	# runways
	var i := 0
	for q in Airport.PAIRS:
		var d: Dictionary = Airport.PAIRS[q]
		_rect("rwy%d" % i, Rect2(d.x0, d.z - 22.5, d.x1 - d.x0, 45.0), Y_RUNWAY)
		_rect("rshoulder", Rect2(d.x0 - BLAST, d.z - 30.0, d.x1 - d.x0 + BLAST * 2.0, 60.0), Y_RWY_SHOULDER)
		i += 1
	for r in roads: _ribbon("road", r.pts, r.w * 0.5, Y_ROAD)
	for q in paving: _rect(q.k, q.r, Y_ROAD - 0.004)
	var kinds := {"taxi": 1, "apron": 2, "shoulder": 3, "rshoulder": 3, "road": 4, "paving": 5, "rwy0": 0, "rwy1": 0}
	for k in _v: root.add_child(_mesh(k, kinds[k]))

func _mesh(k: String, kind: int) -> MeshInstance3D:
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = _v[k]
	var nr := PackedVector3Array(); nr.resize(_v[k].size()); nr.fill(Vector3.UP); a[Mesh.ARRAY_NORMAL] = nr
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new(); mat.shader = _shader
	mat.set_shader_parameter("kind", kind); mat.set_shader_parameter("noise", _noise)
	Photo.lay(mat, {"ph": ["tar_dark", "tar", "apron", "tar_old", "tar", "apron"][kind], "mid_": "stain" if kind == 2 else "tar_air"})
	if kind == 2: mat.set_shader_parameter("mid_s", 1.0 / 9.0)      # one slab shows nearly the whole stain photo, never the same piece twice
	if k.begins_with("rwy"):
		var d: Dictionary = Airport.PAIRS.values()[int(k[3])]
		mat.set_shader_parameter("rwy", Vector4(d.x0, d.x1, d.z, 0))
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.name = k
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _tri(k: String, a: Vector3, b: Vector3, c: Vector3) -> void:
	if not _v.has(k): _v[k] = PackedVector3Array()
	# front faces are clockwise in Godot; keep everything facing up
	if (b - a).cross(c - a).y > 0.0: _v[k].append_array([a, c, b])
	else: _v[k].append_array([a, b, c])

func _rect(k: String, r: Rect2, y: float) -> void:
	var a := Vector3(r.position.x, y, r.position.y); var c := Vector3(r.end.x, y, r.end.y)
	_tri(k, a, Vector3(c.x, y, a.z), c); _tri(k, a, c, Vector3(a.x, y, c.z))

func _ribbon(k: String, p: PackedVector3Array, hw: float, y: float) -> void:
	var l := AfLayout.offset(p, -hw); var r := AfLayout.offset(p, hw)
	for i in p.size(): l[i].y = y; r[i].y = y
	for i in p.size() - 1:
		_tri(k, l[i], r[i], r[i + 1]); _tri(k, l[i], r[i + 1], l[i + 1])

func _disc(k: String, c: Vector3, r: float, y: float) -> void:
	c.y = y
	for i in 24: _tri(k, c, c + Vector3(cos(TAU * i / 24), 0, sin(TAU * i / 24)) * r, c + Vector3(cos(TAU * (i + 1) / 24), 0, sin(TAU * (i + 1) / 24)) * r)

## Concave quarter-circle fillet in the corner between a north-south edge and the apron's north edge.
func _flare(k: String, corner: Vector3, side: float, r: float, y: float) -> void:
	corner.y = y; var ctr := corner + Vector3(side * r, 0, -r)
	for i in 8:
		var a := PI * 0.5 * i / 8; var b := PI * 0.5 * (i + 1) / 8
		_tri(k, corner, ctr + Vector3(-side * cos(a), 0, sin(a)) * r, ctr + Vector3(-side * cos(b), 0, sin(b)) * r)
