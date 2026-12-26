class_name FieldPuffs
extends MultiMeshInstance3D
## Snow dust, spray, steam and smoke of the airfield, one draw for all. Written once at birth, moved by the shader.

enum {STEAM, DROPS, SNOW, SMOKE, FLASH}
const N := 1100
var now := 0.0
var head := 0
var last := 0.0
var mat: ShaderMaterial

func _init() -> void:
	name = "Puffs"; var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = QuadMesh.new(); mm.instance_count = N; mm.custom_aabb = AABB(Vector3(-4000, -10, -4000), Vector3(8000, 600, 8000)); multimesh = mm
	mat = FieldKit.shader("puffs.gdshader"); material_override = mat; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; gi_mode = GeometryInstance3D.GI_MODE_DISABLED; visible = false
	for i in N: mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3(-1000, 1, 0), Vector3.ZERO), Vector3.ZERO))

func advance(dt: float, wind: Vector3) -> void:
	now += dt; visible = now < last
	if visible: mat.set_shader_parameter("now", now); mat.set_shader_parameter("wind", wind)

func spawn(p: Vector3, vel: Vector3, life: float, s0: float, s1: float, col: Color, kind: int) -> void:
	multimesh.set_instance_transform(head, Transform3D(Basis(vel, Vector3(now, life, randf()), Vector3(s0, s1, float(kind))), p)); multimesh.set_instance_color(head, col); head = (head + 1) % N; last = maxf(last, now + life)
