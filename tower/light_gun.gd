class_name LightGun
extends Node3D
## The signal lamp while the player holds it: sits in the lower right of the view, shines where the player looks.

const COLORS := {"green": Color(0.10, 1.0, 0.42), "red": Color(1.0, 0.10, 0.05), "white": Color(1.0, 0.96, 0.86)}
const HOLD_S := 1.1        ## the pilot has to see it for this long
var player: Node
var tower: Node3D
var _beam: MeshInstance3D
var _halo: MeshInstance3D
var _t := 0.0
var _on := 0.0
var _sent := -1
var _k := 0.0
var _tw: Tween

## Godot switches _process on again when the node becomes ready, so it has to be switched off here, not only in setup().
func _ready() -> void: set_process(false)

func setup(p: Node, t: Node3D) -> void:
	player = p; tower = t; name = "LightGun"
	_beam = MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 1.6; c.bottom_radius = 0.05; c.height = 90.0; c.cap_top = false; c.cap_bottom = false; c.radial_segments = 16; c.rings = 8; _beam.mesh = c
	var m := ShaderMaterial.new(); m.shader = preload("res://tower/beam.gdshader"); _beam.material_override = m; _beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0.075, -45.22)); add_child(_beam); _beam.visible = false
	_halo = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.34, 0.34); _halo.mesh = q; var h := ShaderMaterial.new(); h.shader = preload("res://tower/halo.gdshader"); _halo.material_override = h; _halo.position = Vector3(0, 0.075, -0.23); _halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_halo); _halo.visible = false
	visible = false; set_process(false)

func take() -> void:
	if _tw: _tw.kill()
	var g: Node3D = tower.light_gun; g.reparent(self, true); visible = true; set_process(true); _k = 0.0; _sent = -1
	_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT); _tw.tween_property(g, "transform", Transform3D.IDENTITY, 0.4)

func put_back() -> void:
	if _tw: _tw.kill()
	var g: Node3D = tower.light_gun; g.reparent(tower, true); _light(Color.BLACK, 0.0); set_process(false)
	_tw = tower.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT); _tw.tween_property(g, "transform", g.get_meta("home"), 0.5)
	_tw.parallel().tween_method(func(_x): tower.draw_gun_cable(), 0.0, 1.0, 0.5); _tw.tween_callback(tower.draw_gun_cable)

func _process(d: float) -> void:
	_t += d; _k = move_toward(_k, 1.0, d * 3.0)
	position = Vector3(0.17, -0.20 - 0.004 * absf(sin(player._bob)) * player._bob_a, -0.40); rotation = Vector3(0.022, 0.028, 0.0) # converges on the crosshair far away
	tower.draw_gun_cable()
	if tower.gun_reel.distance_to(global_position) > 4.6: Bus.toast.emit("The signal lamp's cable ends here.", "warn"); player.put_light_gun(); return
	var sig: String = player.SIGNALS[player.gun_signal]; var col: Color = COLORS.green; var lit := true
	if sig.begins_with("flashing"): lit = fmod(_t, 1.0) < 0.55
	if sig.ends_with("red"): col = COLORS.red
	elif sig.ends_with("white"): col = COLORS.white
	elif sig == "alternating": col = COLORS.red if fmod(_t, 1.6) < 0.8 else COLORS.green
	_light(col, 1.0 if player.shining and lit else 0.0)
	if not player.shining: _on = 0.0; _sent = -1; return
	var ac: Aircraft = player.aim_aircraft
	_on = _on + d if ac else 0.0
	if ac and _on > HOLD_S and _sent != ac.id:
		_sent = ac.id; Radio.transmit(&"TWR", ac, [{"t": "LIGHT", "signal": sig}]); Bus.toast.emit("%s to %s" % [player.SIGNAL_NAMES[player.gun_signal], ac.callsign], "good")

func progress() -> float:
	return clampf(_on / HOLD_S, 0.0, 1.0)

func _light(col: Color, p: float) -> void:
	_beam.visible = p > 0.0; _halo.visible = p > 0.0
	_beam.material_override.set_shader_parameter("color", col); _beam.material_override.set_shader_parameter("power", p * lerpf(0.25, 1.2, tower.night))
	_halo.material_override.set_shader_parameter("color", col); _halo.material_override.set_shader_parameter("power", p * 0.8)
	tower.mats.set_glow("gun_lens", Vector3(col.r, col.g, col.b) * p * 9.0)
