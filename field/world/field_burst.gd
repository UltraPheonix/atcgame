class_name FieldBurst
extends Node3D
## The microburst from AirportField.burst: a dark shaft of rain under the cloud, and where it hits the ground a ring of dust or spray that rolls outwards.

var shaft: MeshInstance3D
var ring: MeshInstance3D
var strength := 0.0                     ## 0..1 now, also for the sound
var radius := 0.0
var _t := 0.0

func _init() -> void:
	name = "Microburst"; shaft = _sheet(FieldKit.grid(48, 14, 4), 0, 1); ring = _sheet(FieldKit.grid(96, 10, 3), 1, 2)

func _sheet(mesh: ArrayMesh, kind: int, prio: int) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = mesh; m.material_override = FieldKit.shader("burst.gdshader", {"noise": FieldKit.noise(), "kind": kind}, prio); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; m.visible = false; add_child(m); return m

func advance(f: AirportField, dt: float, sky: Dictionary) -> void:
	_t += dt; var on := not f.burst.is_empty(); strength = move_toward(strength, f._burst_power() if on else 0.0, dt * 0.2 if dt > 0.0 else 0.0); shaft.visible = strength > 0.01; ring.visible = false
	if not shaft.visible: return
	if on: set_meta("b", f.burst.duplicate())
	var b: Dictionary = get_meta("b", {}); if b.is_empty(): return
	var p := Vector3(b.pos.x, float(b.r) * 0.34, b.pos.y); var top := clampf(float(sky.base) * 1.02, 250.0, 1600.0); var age: float = maxf(0.0, float(b.t) - 25.0)
	radius = 120.0 + float(b.r) * 1.25 * (1.0 - exp(-fmod(age, 150.0) / 60.0)); var fade := clampf(fmod(age, 150.0) / 10.0, 0.0, 1.0) * clampf((150.0 - fmod(age, 150.0)) / 45.0, 0.0, 1.0)          # it comes in pulses
	ring.visible = age > 0.0 and fade > 0.01; var wet := clampf(float(sky.wet) * 1.4 + f.rain * 0.6, 0.0, 1.0)
	for m in [shaft, ring]:
		var s: ShaderMaterial = m.material_override; s.set_shader_parameter("at", p); s.set_shader_parameter("power", strength); s.set_shader_parameter("top", top); s.set_shader_parameter("t", fposmod(_t, 3600.0)); s.set_shader_parameter("light", sky.cloud); s.set_shader_parameter("sun", sky.sun); s.set_shader_parameter("sun_dir", sky.sun_dir)
		s.set_shader_parameter("ring", Vector4(radius, clampf(18.0 + float(b.kt) * 1.1, 20.0, 70.0) * (0.6 + 0.4 * minf(age / 40.0, 1.0)), fade, wet)); m.custom_aabb = AABB(Vector3(p.x - 2200.0, -5, p.z - 2200.0), Vector3(4400, top + 10.0, 4400))
