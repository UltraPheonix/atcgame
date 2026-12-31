class_name FlightStrip
extends Control
## One electronic flight strip: four cells, its edge blue for a departure and sand for an arrival. Drag up and down to reorder, sideways to cock it,
## right click to flag it, click to select the aircraft.

signal grabbed(s)            ## a drag has begun
signal dragged(s, y)         ## centre of the strip in bay coordinates while dragging
signal dropped(s)
signal cocked_changed(s)
signal picked(s)

const StripsLong := preload("res://panels/strips_long.gd")
const COCK := 34.0
const FLAGS := [Color.TRANSPARENT, UiKit.WARN, UiKit.ALERT, UiKit.GOOD]

var ac: Aircraft
var f := {}
var cells := []
var bay := ""
var bay_pos := &"TWR"         ## the desk this strip lies on
var target := Vector2.ZERO
var full_w := 876.0
var cocked := false
var flag := 0
var selected := false
var alerted := false
var runway_col := false       ## lies in a runway bay
var born := 0.0               ## 0..1 fade in
var leaving := false
var dragging := false
var wake := {}
var inside := false           ## on the long glass of a desk (strips_long.gd): a large row while it calls, else one line
var due := {}                 ## what it calls for, from the brain; {} = it does not call
var _sig := 0
var _press := Vector2.ZERO; var _grab := Vector2.ZERO; var _down := false; var _mode := ""; var _hot := false
var _flash := 0.0             ## brief highlight after changing bay
var _pop := 0.0

func _init(a: Aircraft) -> void:
	ac = a; mouse_filter = Control.MOUSE_FILTER_PASS; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func(): _hot = true; queue_redraw()); mouse_exited.connect(func(): _hot = false; queue_redraw())

## New contents. Redraws only when something visible has changed.
func show_fields(nf: Dictionary) -> void:
	f = nf
	cells = StripLogic.cells(ac, f, bay_pos, wake) if not inside else StripsLong.cells(ac, f, bay_pos, due, bay); var s := hash([cells, selected, alerted, bay])
	if s != _sig: _sig = s; queue_redraw()

func moved() -> void:
	_flash = 1.0; move_to_front(); queue_redraw()

func _x() -> float:
	return target.x + (COCK if cocked else 0.0)

func animate(d: float, snap: bool) -> bool:
	var busy := false
	if snap: born = 1.0 if not leaving else 0.0; _flash = 0.0
	born = move_toward(born, 0.0 if leaving else 1.0, d * 5.0)
	if _flash > 0.0: _flash = maxf(0.0, _flash - d * 0.9); queue_redraw(); busy = true
	modulate.a = born
	_fit_width()
	if dragging: return true
	var t := Vector2(_x() - (1.0 - born) * 60.0, target.y)
	if snap: position = t
	elif position.distance_squared_to(t) > 0.2: position = position.lerp(t, 1.0 - exp(-d * 13.0)); busy = true
	else: position = t
	return busy or born < 1.0

## A strip that is pulled out to the right gets shorter, so that its last words stay on the screen.
func _fit_width() -> void:
	var w := full_w - maxf(0.0, roundf(position.x - target.x))
	if size.x != w: size.x = w; queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if e.pressed: _press = e.position; _grab = position; _down = true; _mode = ""
			elif _down:
				_down = false
				if _mode == "": picked.emit(self)
				elif _mode == "move": dragging = false; dropped.emit(self)
				elif _mode == "cock": dragging = false; cocked = position.x - target.x > COCK * 0.5; cocked_changed.emit(self)
				_mode = ""
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed: accept_event(); flag = (flag + 1) % FLAGS.size(); Bus.ui_sound.emit("strip"); queue_redraw()
	elif e is InputEventMouseMotion and _down:
		accept_event()
		var par := get_parent() as Control; var at: Vector2 = position + e.position      # the strip moves under the pointer, so work in the parent's space
		var d: Vector2 = at - (_grab + _press)
		if _mode == "" and d.length() > 9.0:
			_mode = "cock" if absf(d.x) > absf(d.y) * 1.3 else "move"; dragging = true; move_to_front()
			if _mode == "move": grabbed.emit(self)
		if _mode == "move": position = Vector2(_grab.x + 8.0, clampf(_grab.y + d.y, -10.0, par.size.y + 4000.0)); dragged.emit(self, position.y + size.y * 0.5)
		elif _mode == "cock": position.x = clampf(_grab.x + d.x, target.x - 6.0, target.x + COCK + 10.0)

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	if f.is_empty(): return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, UiKit.UP2 if dragging else UiKit.BG.lerp(UiKit.side_col("arr" if ac.is_arrival else "dep"), _flash * 0.22))
	if inside: StripsLong.draw(self, r, cells, bay)
	else: UiKit.row(self, r, cells, {"fit": 600.0 * size.x / full_w, "side": "arr" if ac.is_arrival else "dep", "on": selected, "hot": _hot or dragging, "dim": 0.32 if f.get("preview", false) and f.emergency == "" else 0.0})
	if alerted: draw_rect(r.grow(-1.5), UiKit.BAD, false, 3.0)
	if flag > 0: draw_colored_polygon(PackedVector2Array([Vector2(size.x - 24, 0), Vector2(size.x, 0), Vector2(size.x, 24)]), FLAGS[flag])
