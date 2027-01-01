class_name SysEmergencyLight
extends Node3D
## A battery light: a white box with two round lamp heads, on a wall or under the ceiling. Dark until the mains fails.
## The box carries a green charging lamp; the model comes from systems/effects/make_effects_models.py.

const MODEL := "res://systems/effects/emergency_light.glb"
const WARM := Color(0.93, 0.97, 1.0)     ## cold white diodes, so that nobody takes them for the normal lights
static var _box := {}                    ## mount -> [[mesh, material name, transform]], loaded once
var _spots: Array[SpotLight3D] = []
var _shown := -1.0
var _mats: TowerMaterials

func setup(at: Vector3, facing: float, mount: String) -> void:
	transform = Transform3D(Basis(Vector3.UP, -deg_to_rad(facing)), at); name = "EmergencyLight"
	var t: Node3D = Game.tower; _mats = t.mats
	if not _mats.inner.has("sys_lens"): var lens: ShaderMaterial = _mats.get_mat("plastic_white", false).duplicate(); lens.set_shader_parameter("rough", 0.35); _mats.inner["sys_lens"] = lens
	var level: Vector3 = t.light_at(at)
	if ResourceLoader.exists(MODEL):
		if not _box.has(mount):
			_box[mount] = []; var root: Node = load(MODEL).instantiate()
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				var bits := String(mi.name).split("__"); if bits.size() > 1 and bits[0] == mount: _box[mount].append([mi.mesh, bits[1]])
			root.free()
		for part in _box[mount]:
			var mi := MeshInstance3D.new(); mi.mesh = part[0]; mi.name = part[1]; mi.material_override = TowerShade.grey() if part[1] == "shade" else _mats.get_mat(part[1], false); mi.layers = 2; mi.visibility_range_end = 40.0; add_child(mi)
			mi.set_instance_shader_parameter("level", level)
			if part[1] in ["sys_lens", "led_green"]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		TowerShade.brought(get_children()); TowerShade.join(self, [], "emergency_" + mount)
	for side in [-1.0, 1.0]:
		var s := SpotLight3D.new(); s.layers = 3; s.light_color = WARM; s.spot_range = 7.5; s.spot_angle = 58.0; s.spot_angle_attenuation = 0.7; s.spot_attenuation = 1.1; s.light_specular = 0.4; s.light_cull_mask = 3; s.visible = false
		s.shadow_enabled = false; s.shadow_bias = 0.04; s.shadow_blur = 1.4
		s.position = Vector3(0.085 * side, -0.055, -0.10) if mount == "wall" else Vector3(0.10 * side, -0.085, 0.0)
		s.basis = Basis(Vector3.UP, -side * deg_to_rad(38.0 if mount == "wall" else 90.0)) * Basis(Vector3.RIGHT, -deg_to_rad(40.0 if mount == "wall" else 52.0)); add_child(s); _spots.append(s)
	Bus.settings_changed.connect(_quality); _quality()

func _quality() -> void:
	for s in _spots: s.shadow_enabled = Settings.quality() >= 2

func shine(k: float) -> void:
	if absf(k - _shown) < 0.002: return
	_shown = k; _mats.inner["sys_lens"].set_shader_parameter("glow", Vector3(5.2, 5.6, 6.0) * k)
	for s in _spots: s.visible = k > 0.01; s.light_energy = 1.5 * k
