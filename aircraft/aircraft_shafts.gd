class_name AircraftShafts
extends MultiMeshInstance3D
## The visible beams of landing and taxi lights in haze, rain and fog. Filled anew every frame by the aircraft layer.

const MAX := 48
var n := 0

func _init() -> void:
	var q := QuadMesh.new(); q.size = Vector2.ONE; var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.use_colors = true; m.use_custom_data = true; m.mesh = q; m.instance_count = MAX; m.visible_instance_count = 0
	m.custom_aabb = AABB(Vector3(-90000, -5000, -90000), Vector3(180000, 40000, 180000)); multimesh = m; name = "Shafts"
	var mat := ShaderMaterial.new(); mat.shader = preload("res://aircraft/shaft.gdshader"); mat.render_priority = 5; material_override = mat; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; gi_mode = GeometryInstance3D.GI_MODE_DISABLED

## p lamp, fwd direction, power 0..1, vis_m how far one can see: clean air shows no beam.
func add(p: Vector3, fwd: Vector3, col: Color, power: float, vis_m: float, night: float, length := 110.0) -> void:
	var thick := clampf(1500.0 / vis_m, 0.0, 1.0) * smoothstep(26000.0, 9000.0, vis_m); var k := thick * power * (0.05 + 0.42 * night)
	if n >= MAX or k < 0.004: return
	var len := minf(length, vis_m * 0.12); var z := fwd * len; var x := fwd.cross(Vector3.UP).normalized()
	multimesh.set_instance_transform(n, Transform3D(Basis(x, x.cross(fwd), z), p)); multimesh.set_instance_color(n, col); multimesh.set_instance_custom_data(n, Color(len * 0.10, k, 0, 0)); n += 1

func flush() -> void:
	multimesh.visible_instance_count = n; visible = n > 0; n = 0
