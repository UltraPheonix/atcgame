class_name AircraftPuffs
extends MultiMeshInstance3D
## Ring buffer of smoke, spray and fire puffs drawn in one call. A puff is written once; puffs.gdshader moves and fades it.

const N := 900
var now := 0.0
var head := 0
var _wind := Vector3.ZERO      ## a puff keeps the wind it was born into: with that of now a gust would push the whole cloud about
var mat := ShaderMaterial.new()
var last_life := 0.0

func _init() -> void:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; var q := QuadMesh.new(); mm.mesh = q; mm.instance_count = N
	mm.custom_aabb = AABB(Vector3(-20000, -100, -20000), Vector3(40000, 6000, 40000)); multimesh = mm
	mat.shader = preload("res://aircraft/puffs.gdshader"); material_override = mat; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; gi_mode = GeometryInstance3D.GI_MODE_DISABLED; visible = false
	for i in N: mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3(-1000, 1, 0), Vector3.ZERO), Vector3.ZERO))

func advance(dt: float, wind: Vector3) -> void:
	now += dt; _wind = wind; visible = now < last_life
	if visible: mat.set_shader_parameter("now", now)

func spawn(p: Vector3, vel: Vector3, life: float, s0: float, s1: float, col: Color, kind: int) -> void:
	multimesh.set_instance_transform(head, Transform3D(Basis(vel, Vector3(now, life, randf()), Vector3(s0, s1, float(kind))), p)); multimesh.set_instance_color(head, col); multimesh.set_instance_custom_data(head, Color(_wind.x, _wind.y, _wind.z, 0.0))
	head = (head + 1) % N; last_life = maxf(last_life, now + life)

## Sheets above both wings and four crossed ribbons trailing from the flap ends.
static func vapour_mesh(d: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var w := Vector3(d.wing_root[0], d.wing_root[1], d.wing_root[2] - d.mlg); var e := Vector3(d.flap_end[0], d.flap_end[1], d.flap_end[2] - d.mlg); var c: float = d.chord
	for s in [1.0, -1.0]:
		var a := Vector3(w.x * s, w.y + .5, w.z + c * .35); var b := Vector3(e.x * s, e.y + .55, e.z - c * .55)
		_quad(st, a, b, b + Vector3(0, .1, c * 1.0), a + Vector3(0, .1, c * 1.5), Color(1, 0, 0))
		for tilt in [Vector3(.35, 0, 0), Vector3(0, .35, 0)]: var p := Vector3(e.x * s, e.y, e.z); _quad(st, p - tilt * .4, p + tilt * .4, p + tilt * 2.2 + Vector3(0, .2, c * 6.0), p - tilt * 2.2 + Vector3(0, .2, c * 6.0), Color(0, 0, 0))
	return st.commit()

## Two crossed sheets behind every jet pipe.
static func haze_mesh(d: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in d.eng:
		var p := Vector3(e[0], e[1], e[2] + e[4] * .97 - d.mlg); var r: float = e[3]
		for tilt in [Vector3(1, 0, 0), Vector3(0, 1, 0)]: _quad(st, p - tilt * r * .75, p + tilt * r * .75, p + tilt * r * 2.0 + Vector3(0, .5, 15.0 * r), p - tilt * r * 2.0 + Vector3(0, .5, 15.0 * r), Color(0, 0, 0))
	return st.commit()

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var v := [a, b, c, a, c, d]; var u := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in 6: st.set_color(col); st.set_uv(u[i]); st.set_normal(Vector3.UP); st.add_vertex(v[i])

static func debris(d: Dictionary, seed_: float, _mat: Material) -> Node3D:
	var r := RandomNumberGenerator.new(); r.seed = int(seed_ * 1e6) + 3; var n := Node3D.new(); var m := StandardMaterial3D.new(); m.albedo_color = Color(.10, .10, .105); m.roughness = .8; m.metallic = .3; var bx := BoxMesh.new(); bx.size = Vector3(1, 1, 1); bx.material = m
	for i in 26: var mi := MeshInstance3D.new(); mi.mesh = bx; var s: float = r.randf_range(.3, 1.8); mi.transform = Transform3D(Basis.from_euler(Vector3(r.randf() * 6, r.randf() * 6, r.randf() * 6)).scaled_local(Vector3(s, s * .08, s * r.randf_range(.3, 1.2))), Vector3(r.randfn(0, d.L * .28), .15, r.randfn(0, d.L * .35))); n.add_child(mi)
	return n
