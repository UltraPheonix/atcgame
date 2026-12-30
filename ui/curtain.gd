extends Control
## Hours pass: dark, the date in the middle, underneath what happened meanwhile. Goes by itself, or with any key or click.
var title := ""
var lines: Array = []
var _t := 0.0
var _stay := 4.0
var _out := false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; process_mode = Node.PROCESS_MODE_ALWAYS; _stay = 3.0 + 1.3 * lines.size()

func _process(d: float) -> void:
	_t += minf(d, 0.1)
	if _t > _stay: _out = true
	if _out: modulate.a = move_toward(modulate.a, 0.0, d / 1.4)
	if modulate.a <= 0.0 or Game.state != Game.State.SHIFT: queue_free()
	queue_redraw()

func _input(e: InputEvent) -> void:
	if _t > 0.6 and (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed(): _out = true

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.012, 0.018)); var y := size.y * 0.5 - 60.0 - lines.size() * 17.0
	UiKit.label(self, Rect2(0, y, size.x, 56), title, 38, Color(UiKit.TEXT, smoothstep(0.1, 0.9, _t)), UiKit.CENTER, true); y += 84.0
	for i in lines.size(): UiKit.label(self, Rect2(0, y, size.x, 30), str(lines[i]), 19, Color(UiKit.DIM, smoothstep(0.8 + i * 0.45, 1.6 + i * 0.45, _t)), UiKit.CENTER); y += 34.0
