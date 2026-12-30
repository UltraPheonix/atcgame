class_name TowerGlow
extends Node3D
## Light of the screens and lamps near the player. Screens: every group of them within reach is written into a small texture that all surfaces, hands and
## faces read (tower/screens.gdshaderinc), with the colour the picture really has: an alarm turns the desk faintly red. Lamps: one real lamp with shadows
## and two soft lights stand where the player is; everything else is baked.

const MAX := 14                          ## groups at once
const REACH := 9.0                       ## m from the eye
const GAIN := 3.4                        ## a screen is mostly dark glass; the eye has got used to the room

var tower: Node3D
var groups: Array = []                   ## [{at, front, area, power, list: [PanelScreen]}], nearest first
var lamp := SpotLight3D.new()            ## the desk lamp or task strip nearest to the player, with shadows
var soft: Array[OmniLight3D] = []        ## the nearest screens once more as real lights: shine on metal and glass
var night := 0.0
var _t := 0.0
var _slow := 0.0
var _img := Image.create(MAX + 1, 2, false, Image.FORMAT_RGBAF)
var _tex: ImageTexture
var _look: SubViewport
var _face: Control
var _lamps: Array = []                   ## [Vector3 in the tower, direction]
var _at := -1

func _init(t: Node3D) -> void: tower = t; name = "Glow"

func _ready() -> void:
	_tex = ImageTexture.create_from_image(_img)
	_look = SubViewport.new(); _look.size = Vector2i(MAX, 2); _look.disable_3d = true; _look.render_target_update_mode = SubViewport.UPDATE_DISABLED; _look.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS; _look.gui_disable_input = true; add_child(_look)
	_face = Control.new(); _face.size = Vector2(MAX, 2); _face.draw.connect(_paint); var m := ShaderMaterial.new(); m.shader = preload("res://tower/screen_average.gdshader"); _face.material = m; _look.add_child(_face)
	RenderingServer.global_shader_parameter_set("g_screens", _tex); RenderingServer.global_shader_parameter_set("g_screen_look", _look.get_texture())
	lamp.shadow_enabled = true; lamp.shadow_bias = 0.012; lamp.shadow_normal_bias = 0.6; lamp.shadow_blur = 1.6; lamp.spot_angle = 64.0; lamp.spot_angle_attenuation = 1.2; lamp.spot_range = 2.6; lamp.spot_attenuation = 1.3; lamp.light_specular = 0.5; lamp.light_cull_mask = 3; lamp.light_size = 0.03; lamp.visible = false; add_child(lamp)
	for i in 2: var o := OmniLight3D.new(); o.light_color = Color(0.62, 0.82, 1.0); o.omni_range = 2.0; o.omni_attenuation = 1.5; o.light_specular = 0.6; o.shadow_enabled = false; o.light_cull_mask = 3; o.visible = false; add_child(o); soft.append(o)
	for p: Array in TowerLayout.LAMPS: _lamps.append(Vector3(p[0], p[1], p[2]))
	for p: Array in (TowerLayout as Script).get_script_constant_map().get("TASKS", []): _lamps.append(Vector3(p[0][0], p[0][1], p[0][2]))

func _exit_tree() -> void:                # what is left must not shine on the next tower (tests build several)
	RenderingServer.global_shader_parameter_set("g_screens", null); RenderingServer.global_shader_parameter_set("g_screen_look", null)

func _process(d: float) -> void:
	_t -= d; _slow -= d
	if _t > 0.0: return
	_t = 0.25; var c := get_viewport().get_camera_3d(); if c == null: return
	var eye := c.global_position; if _slow <= 0.0: _slow = 1.0; _gather(eye)
	_write(); _real(eye)

## Screens that hang next to each other and look the same way count as one light.
func _gather(eye: Vector3) -> void:
	groups.clear()
	for id: String in tower.panels:
		var p: PanelScreen = tower.panels[id]; if not is_instance_valid(p) or not p.is_visible_in_tree(): continue
		var at := p.global_position; if absf(at.y - eye.y) > 3.0 or at.distance_squared_to(eye) > REACH * REACH: continue
		var z := p.global_basis.z.normalized(); var a := p.size_m.x * p.size_m.y; var home: Dictionary = {}
		for g in groups: if g.front.dot(z) > 0.9 and g.at.distance_to(at) < 0.75: home = g; break
		if home.is_empty(): groups.append({"at": at, "front": z, "area": a, "list": [p]}); continue
		var k: float = a / (home.area + a); home.at = home.at.lerp(at, k); home.front = home.front.lerp(z, k).normalized(); home.area += a; home.list.append(p)
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.distance_squared_to(eye) < b.at.distance_squared_to(eye))
	if groups.size() > MAX: groups.resize(MAX)

static func power_of(p: PanelScreen) -> float: return 0.0 if p.machine.dark() else lerpf(0.30, 1.70, p.bright) / 1.30

func _write() -> void:
	var n := 0; var far := 1.0
	for g in groups:
		var w := 0.0
		for p: PanelScreen in g.list: if is_instance_valid(p): w += power_of(p) * p.size_m.x * p.size_m.y
		g.power = w; if w <= 0.0: continue
		n += 1; far = 1.0 if n < MAX - 2 else 0.6; _img.set_pixel(n, 0, Color(g.at.x, g.at.y, g.at.z, g.area)); _img.set_pixel(n, 1, Color(g.front.x, g.front.y, g.front.z, w * GAIN * far * lerpf(0.55, 1.0, night)))
	_img.set_pixel(0, 0, Color(n, 0.25, 0, 0)); _tex.update(_img)
	_face.queue_redraw(); _look.render_target_update_mode = SubViewport.UPDATE_ONCE

## One dot per group: its pictures on top of each other, each as strong as its share.
func _paint() -> void:
	var x := 0
	for g in groups:
		if g.get("power", 0.0) <= 0.0: continue
		var sum := 0.0
		for p: PanelScreen in g.list:
			if not is_instance_valid(p): continue
			var a := p.size_m.x * p.size_m.y; sum += a; _face.draw_texture_rect(p.viewport.get_texture(), Rect2(x, 0, 1, 2), false, Color(1, 1, 1, a / sum))
		x += 1

## The real lights: the lamp nearest to the player, a little ahead of where he looks, and the two nearest groups of screens.
func _real(eye: Vector3) -> void:
	var l := tower.to_local(eye); var c := get_viewport().get_camera_3d(); var ahead := l + tower.global_basis.inverse() * (-c.global_basis.z) * 0.7; var best := -1; var far := 4.5
	for i in _lamps.size():
		var q: Vector3 = _lamps[i]; var d := q.distance_to(ahead) - (0.6 if i == _at else 0.0)      # it does not jump to and fro between two
		if d < far and absf(q.y - l.y) < 2.2: far = d; best = i
	var v: Variant = tower.mats.inner.values()[0].get_shader_parameter("lamp_l"); var lit: Vector3 = v if v is Vector3 else Vector3.ZERO      # what the baked lamps really get, power cuts included
	var on := maxf(lit.x, maxf(lit.y, lit.z)); var col := lit / maxf(on, 0.001); on *= smoothstep(0.2, 0.7, night) / 1.6; lamp.visible = best >= 0 and on > 0.02 and Settings.quality() >= 1
	if lamp.visible:
		if best != _at: _at = best; var p: Vector3 = _lamps[best]; var in_ := Vector3(-p.x, 0, -p.z).normalized() * 0.35; lamp.position = p - Vector3(0, 0.02, 0); lamp.basis = Basis.looking_at(Vector3(in_.x, -1.0, in_.z), Vector3(in_.x, 0, in_.z).normalized())
		lamp.light_color = Color(col.x, col.y, col.z).linear_to_srgb(); lamp.light_energy = 0.20 * on; lamp.shadow_enabled = Settings.quality() >= 2
	var k := 0
	for g in groups:
		if k >= soft.size(): break
		if g.get("power", 0.0) <= 0.0: continue
		soft[k].global_position = g.at + g.front * 0.40; soft[k].light_energy = 0.10 * minf(g.power * 2.0, 1.4) * smoothstep(0.15, 0.85, night); soft[k].visible = soft[k].light_energy > 0.004 and Settings.quality() >= 1; k += 1
	for i in range(k, soft.size()): soft[i].visible = false
