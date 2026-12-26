class_name PlayerOverlay
extends CanvasLayer
## What the player's own eyes add to the picture: binocular mask, signal lamp selector, the short cut between floors.

var player: Node
var black := 0.0
var _mask: ColorRect
var _view: View
var _black: ColorRect

func _ready() -> void:
	layer = 1; name = "PlayerOverlay"
	_mask = ColorRect.new(); var m := ShaderMaterial.new(); m.shader = preload("res://tower/binoculars.gdshader"); _mask.material = m; _full(_mask); _mask.visible = false
	_view = View.new(); _view.o = self; _full(_view)
	_black = ColorRect.new(); _black.color = Color(0, 0, 0, 0); _full(_black); _black.visible = false

func _full(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(c)

func update(_d: float) -> void:
	var k: float = player._bino_k; _mask.visible = k > 0.01
	if _mask.visible: _mask.material.set_shader_parameter("k", k); _mask.material.set_shader_parameter("aspect", _mask.size.x / maxf(_mask.size.y, 1.0)); _mask.material.set_shader_parameter("shift", Vector2(0, (1.0 - smoothstep(0.0, 0.8, k)) * 0.9))
	_black.visible = black > 0.001; _black.color.a = black
	_view.visible = player.gun_on or (player.binoculars_on and player.bino_readout); if _view.visible: _view.queue_redraw()

class View extends Control:
	var o: PlayerOverlay
	var f := preload("res://assets/fonts/B612-Regular.ttf")
	var fm := preload("res://assets/fonts/B612Mono-Regular.ttf")
	func _draw() -> void:
		var p := o.player
		if p.gun_on: _signals(p)
		else:
			var c: Camera3D = p.camera; var s := "HDG %s" % Units.hdg3(Units.hdg_of(-c.global_transform.basis.z)); if p.aim_aircraft: s += "   %.1f NM" % Units.nm(c.global_position.distance_to(p.aim_aircraft.pos))
			draw_string(fm, Vector2(0, size.y * 0.86), s, HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Color(1.0, 0.62, 0.35, 0.85))
	func _signals(p: Node) -> void:
		var w := 132.0; var g := 6.0; var n: int = p.SIGNALS.size(); var x := (size.x - n * (w + g) + g) * 0.5; var y := size.y - 128.0
		for i in n:
			var r := Rect2(x + i * (w + g), y, w, 44); var on: bool = i == p.gun_signal; var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.11, 0.15, 0.9 if on else 0.6); sb.set_corner_radius_all(4); sb.set_border_width_all(1); sb.border_color = Color(0.35, 0.78, 0.91) if on else Color(0.14, 0.22, 0.29); draw_style_box(sb, r)
			var a: Color = LightGun.COLORS[["green", "green", "red", "red", "white", "red"][i]]; var c := r.position + Vector2(20, 22)
			draw_circle(c, 8.0, a if i != 1 and i != 3 and i != 4 or fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.55 else Color(a, 0.25), true, -1, true); if i == 5: draw_circle(c + Vector2(6, 0), 8.0, LightGun.COLORS.green, true, -1, true)
			draw_string(f, r.position + Vector2(38, 20), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.5, 0.6, 0.65)); draw_string(f, r.position + Vector2(38, 36), p.SIGNAL_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, w - 42, 13, Color(0.84, 0.89, 0.92) if on else Color(0.5, 0.6, 0.65))
		if p.shining and p.aim_aircraft: draw_arc(size * 0.5, 22.0, -PI / 2.0, -PI / 2.0 + TAU * p._gun.progress(), 40, Color(0.35, 0.78, 0.91), 3.0, true)
