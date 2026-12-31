class_name BossWords
extends Node3D
## What one can say to somebody who stands in front of one: a few short lines in the room, beside him. Look at one and press E, click it, or press its number.
## The answer is spoken. Nothing covers the picture, and whoever walks away has ended the conversation.
##   offer(options, anchor, pick)      options: [{id, label}], anchor: Callable -> where the head of the other one is (global), pick: Callable(option)

const MOST := 6
const SIZE := 0.0215                     ## m: height of a line at 1 m from the eye, it grows with the distance
const DIM := Color(0.80, 0.84, 0.86)
const LIT := Color(1.0, 0.86, 0.60)

var options: Array = []
var _rows: Array = []                    ## {node, label, box, shape, w}
var _anchor := Callable()
var _pick := Callable()
var _page := 0
var _at := Vector3.INF
var _in := 0.0
var _said := -1
var _bold: Font = load("res://assets/fonts/B612-Regular.ttf")
var _plate: MeshInstance3D               ## the quiet dark plate behind the lines: legible before a screen, a window or a jacket

func _ready() -> void:
	visible = false; set_process(false)
	var m := ShaderMaterial.new(); m.shader = load("res://boss/around/plate.gdshader"); m.render_priority = 6; var q := QuadMesh.new(); q.size = Vector2.ONE
	_plate = MeshInstance3D.new(); _plate.mesh = q; _plate.material_override = m; _plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _plate.name = "Plate"; add_child(_plate)
func on() -> bool: return visible
func unsaid() -> bool: return _said < 0

func offer(o: Array, anchor: Callable, pick: Callable) -> void:
	options = o; _anchor = anchor; _pick = pick; _page = 0; _at = Vector3.INF; _in = 0.0; _said = -1; _fill(); visible = not o.is_empty(); set_process(visible)
func away() -> void:
	visible = false; set_process(false); options = []; _said = -1
	for r: Dictionary in _rows: r.node.enabled = false; r.node.collision_layer = 0; r.node.visible = false

## The lines of this page: with more than six, the last one turns the page
func page() -> Array:
	if options.size() <= MOST: return options
	var n := MOST - 1; var o := options.slice(_page * n, _page * n + n); o.append({"id": "", "label": "Something else", "more": true}); return o

func _fill() -> void:
	var l := page()
	while _rows.size() < l.size(): _rows.append(_row(_rows.size()))
	for i in _rows.size():
		var r: Dictionary = _rows[i]; var has := i < l.size(); r.node.visible = has; r.node.enabled = has; r.node.collision_layer = 8 if has else 0
		if not has: continue
		var t := "%d   %s" % [i + 1, l[i].label]; r.label.text = t; r.w = _bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x / 48.0; r.node.prompt = "Say it" if not l[i].get("more", false) else "Think of something else"

func _row(i: int) -> Dictionary:
	var n := Interactable.new("Say it"); n.name = "Line%d" % i; var c := CollisionShape3D.new(); var b := BoxShape3D.new(); c.shape = b; n.add_child(c); add_child(n); n.used.connect(func(_p: Node) -> void: say(i))
	var l := Label3D.new(); l.font = _bold; l.font_size = 48; l.outline_size = 14; l.outline_modulate = Color(0.02, 0.03, 0.04, 0.78); l.pixel_size = 1.0 / 48.0; l.shaded = false; l.double_sided = true; l.no_depth_test = true; l.render_priority = 8; l.outline_render_priority = 7; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.fixed_size = false; n.add_child(l)
	return {"node": n, "label": l, "box": b, "shape": c, "w": 1.0}

func say(i: int) -> void:
	var l := page(); if not visible or i >= l.size() or _said >= 0: return
	if l[i].get("more", false): _page = (_page + 1) % ceili(options.size() / float(MOST - 1)); _fill(); return
	_said = i; _in = 0.0; var o: Dictionary = l[i]
	for k in _rows.size(): _rows[k].node.enabled = false; _rows[k].node.collision_layer = 0
	_pick.call(o)

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e is InputEventKey or not e.pressed or e.echo or _said >= 0: return
	var k: int = e.physical_keycode - KEY_1
	if k < 0 or k >= page().size() or Game.player == null or str(Game.player.get("focused_panel_id")) != "": return
	get_viewport().set_input_as_handled(); say(k)

func _process(d: float) -> void:
	var cam := get_viewport().get_camera_3d(); if cam == null or not _anchor.is_valid(): return
	var a: Vector3 = _anchor.call(); var v := a - cam.global_position; var dist := clampf(v.length(), 0.6, 4.0); var f := (v * Vector3(1, 0, 1)).normalized(); var r := f.cross(Vector3.UP); var h := SIZE * dist * 1.25; _in = minf(_in + d, 5.0)
	var want := a + r * (0.17 + 0.05 * dist) + Vector3(0, 0.02 + h * 0.5, 0); _at = want if _at == Vector3.INF else _at.lerp(want, 1.0 - exp(-d * 9.0)); var hot: Variant = Game.player.get("_thing") if Game.player != null else null
	global_transform = Transform3D(Basis(-r, Vector3.UP, r.cross(Vector3.UP)) if false else Basis(r, Vector3.UP, -f), _at)
	var n := 0; var wide := 0.0; var at_hot := -1.0; var show := smoothstep(0.0, 1.0, clampf(_in / 0.18, 0.0, 1.0)) if _said < 0 else 1.0 - smoothstep(1.0, 1.5, _in)
	for i in _rows.size():
		var q: Dictionary = _rows[i]; if not q.node.visible: continue
		n += 1; wide = maxf(wide, q.w * h); if hot == q.node or i == _said: at_hot = float(i)
		var l: Label3D = q.label; var is_hot: bool = hot == q.node or i == _said; var k := smoothstep(0.0, 1.0, clampf((_in - i * 0.05) / 0.22, 0.0, 1.0)); if _said >= 0: k = 1.0 - smoothstep(0.5 if i == _said else 0.0, 1.5 if i == _said else 0.25, _in)
		q.node.position = Vector3(0, -i * h * 1.75, 0); l.scale = Vector3.ONE * h; l.position = Vector3(0.02 * dist * (1.0 - k), 0, 0); l.modulate = Color(LIT if is_hot else DIM, k); l.outline_modulate.a = 0.78 * k
		q.box.size = Vector3(maxf(q.w * h, 0.1) + h, h * 1.7, 0.02); q.shape.position = Vector3(q.w * h * 0.5, 0, 0)
	var size := Vector2(wide + h * 1.9, n * h * 1.75 + h * 0.75); _plate.position = Vector3(wide * 0.5, -(n - 1) * h * 0.875, -0.004); _plate.scale = Vector3(size.x, size.y, 1.0)
	var pm: ShaderMaterial = _plate.material_override; pm.set_shader_parameter("size", size / h); pm.set_shader_parameter("row", (at_hot + 0.5) * 1.75 + 0.375 if at_hot >= 0.0 else -9.0); pm.set_shader_parameter("show", show)
	if _said >= 0 and _in > 1.6: away()
