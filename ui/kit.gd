class_name UiKit
extends RefCounted
## Shared look for panels and overlays: palette, fonts, theme, drawing helpers and a few widgets.
## Everything is static or an inner class, e.g. UiKit.text(self, Vector2(20, 40), "Hello", 22), UiKit.Btn.new().

const BG := Color("071018")
const RAISED := Color("0f1c27")
const RAISED2 := Color("172936")
const PRESSED := Color("0a151e")
const LINE := Color("23394a")
const LINE2 := Color("35536a")
const TEXT := Color("d7e4ea")
const DIM := Color("7f97a5")
const FAINT := Color("4d6474")
const ACCENT := Color("58c7e8")
const GOOD := Color("5fd38a")
const WARN := Color("f2b84b")
const ALERT := Color("ff5d4d")
const DEP := Color("6fb3ff")
const ARR := Color("ffcf70")

const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

const _F := [preload("res://assets/fonts/B612-Regular.ttf"), preload("res://assets/fonts/B612-Bold.ttf"), preload("res://assets/fonts/B612Mono-Regular.ttf"), preload("res://assets/fonts/B612Mono-Bold.ttf")]
static var _boxes := {}
static var _theme: Theme

# ------------------------------------------------------------------ fonts and text
static func font(bold := false, mono := false) -> Font:
	return _F[(1 if bold else 0) + (2 if mono else 0)]

## Text with its baseline starting at `p`.
## tests/panels_audit_test.gd listens here to every line of text that is drawn: (who, where, width, size, text, text before trimming)
static var spy := Callable()

static func text(ci: CanvasItem, p: Vector2, s: String, size := 20, col := TEXT, bold := false, mono := false) -> void:
	ci.draw_string(font(bold, mono), p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	if spy.is_valid(): spy.call(ci, p, width(s, size, bold, mono), size, s, s)

static func width(s: String, size := 20, bold := false, mono := false) -> float:
	return font(bold, mono).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## Text on one line inside a rect, vertically centred on the capitals. Shrinks (down to 70 %) and then trims so it never overflows.
static func label(ci: CanvasItem, r: Rect2, s: String, size := 20, col := TEXT, align := LEFT, bold := false, mono := false) -> void:
	if s == "": return
	var f := font(bold, mono); var full := s
	var w := f.get_string_size(s, LEFT, -1, size).x
	var sz := size
	while w > r.size.x and sz > int(size * 0.7):
		sz -= 1; w = f.get_string_size(s, LEFT, -1, sz).x
	while w > r.size.x and s.length() > 2:
		s = s.substr(0, s.length() - 2).strip_edges() + "."; w = f.get_string_size(s, LEFT, -1, sz).x
	var x := r.position.x
	if align == CENTER: x += (r.size.x - w) * 0.5
	elif align == RIGHT: x += r.size.x - w
	ci.draw_string(f, Vector2(x, r.position.y + r.size.y * 0.5 + sz * 0.36), s, LEFT, -1, sz, col)
	if spy.is_valid(): spy.call(ci, Vector2(x, r.position.y + r.size.y * 0.5 + sz * 0.36), w, sz, s, full)

## Word-wrapped text; returns the lines.
static func wrap(s: String, w: float, size := 20, bold := false, mono := false) -> PackedStringArray:
	var out := PackedStringArray(); var cur := ""; var f := font(bold, mono)
	for word in s.split(" ", false):
		var t := word if cur == "" else cur + " " + word
		if cur != "" and f.get_string_size(t, LEFT, -1, size).x > w: out.append(cur); cur = word
		else: cur = t
	if cur != "": out.append(cur)
	return out

# ------------------------------------------------------------------ shapes
static func sbox(bg: Color, radius := 5, border := Color.TRANSPARENT, bw := 0) -> StyleBoxFlat:
	var k := "%s|%d|%s|%d" % [bg.to_html(), radius, border.to_html(), bw]
	if _boxes.has(k): return _boxes[k]
	if _boxes.size() > 600: _boxes.clear() # animated colours could otherwise grow this for ever
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.set_corner_radius_all(radius); s.border_color = border; s.set_border_width_all(bw)
	s.corner_detail = 5; s.anti_aliasing = radius > 0
	_boxes[k] = s
	return s

static func box(ci: CanvasItem, r: Rect2, bg: Color, radius := 5, border := Color.TRANSPARENT, bw := 0) -> void:
	ci.draw_style_box(sbox(bg, radius, border, bw), r)

## Filled triangle pointing along `ang` degrees (0 = up, clockwise).
static func tri(ci: CanvasItem, c: Vector2, s: float, ang: float, col: Color) -> void:
	var a := deg_to_rad(ang)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s).rotated(a), c + Vector2(s * 0.85, s * 0.75).rotated(a), c + Vector2(-s * 0.85, s * 0.75).rotated(a)]), col)

static func cross(ci: CanvasItem, c: Vector2, s: float, col: Color, w := 2.0) -> void:
	ci.draw_line(c - Vector2(s, s), c + Vector2(s, s), col, w, true); ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, w, true)

static func tick(ci: CanvasItem, c: Vector2, s: float, col: Color, w := 2.0) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-s, 0), c + Vector2(-s * 0.25, s * 0.75), c + Vector2(s, -s * 0.8)]), col, w, true)

static func mix(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(snappedf(t, 0.125), 0.0, 1.0))

static func fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

## True for the "on" half of a blink that stays in step across every screen. hz = blinks a second.
static func blink(hz := 1.6) -> bool:
	return fposmod(Time.get_ticks_msec() * 0.001 * hz, 1.0) < 0.6

static func theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = font(); t.default_font_size = 16
	t.set_stylebox("panel", "TooltipPanel", _pad(sbox(Color("132431"), 4, LINE2, 1).duplicate(), 9, 6))
	t.set_color("font_color", "TooltipLabel", TEXT); t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_color("font_color", "Label", TEXT)
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, _pad(sbox(Color(1, 1, 1, 0.03), 3).duplicate(), 3, 3))
		t.set_stylebox("grabber", sb, sbox(LINE2, 3)); t.set_stylebox("grabber_highlight", sb, sbox(FAINT, 3)); t.set_stylebox("grabber_pressed", sb, sbox(ACCENT, 3))
	_theme = t
	return t

static func _pad(s: StyleBox, x: float, y: float) -> StyleBox:
	s.content_margin_left = x; s.content_margin_right = x; s.content_margin_top = y; s.content_margin_bottom = y
	return s

# ------------------------------------------------------------------ words about flights
static func ac_color(ac: Aircraft) -> Color:
	return ARR if ac.is_arrival else DEP

static func pos_name(p: StringName) -> String:
	if p == &"CTR": return "Center"
	return Airport.POSITION_NAMES.get(p, "nobody")

static func clock(h := -1.0) -> String:
	if h < 0.0: h = Sim.hour
	var s := int(fposmod(h, 24.0) * 3600.0)
	return "%02d:%02d" % [s / 3600, (s / 60) % 60]

static func mmss(sec: float) -> String:
	var s := maxi(0, int(sec)); return "%d:%02d" % [s / 60, s % 60]

static func wake_name(w: String) -> String:
	return {"H": "Heavy", "M": "Medium", "L": "Light", "J": "Super"}.get(w, w)

## What the pilot is waiting for, in plain words ("" when nothing).
static func request_text(ac: Aircraft) -> String:
	match String(ac.request):
		"CLEARANCE": return "Requests clearance to " + (ac.dest_name if ac.dest_name != "" else ac.destination)
		"PUSH": return "Requests pushback, stand " + ac.stand
		"TAXI": return "Requests taxi" + (", runway " + ac.assigned_runway if ac.assigned_runway != "" else "")
		"TAKEOFF": return "Ready for departure" + (", runway " + ac.assigned_runway if ac.assigned_runway != "" else "")
		"CROSS": return "Holding short, wants to cross" + (" " + str(ac.hold_short[0]) if not ac.hold_short.is_empty() and Airport.PAIRS.has(str(ac.hold_short[0])) else "")
		"LANDING": return "On final" + (", runway " + (ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway)) + ", wants to land"
		"TAXI_IN": return "Clear of the runway, wants taxi to stand" + (" " + ac.stand if ac.stand != "" else "")
		"CHECKIN": return "Checking in" + (" via " + ac.fix if ac.fix != "" else "")
		"HANDOFF": return "Ready for the next frequency"
		"": return ""
	return String(ac.request).capitalize()

static var composer_node: Node ## the command window registers itself here
static func composer() -> Node:
	if is_instance_valid(composer_node) and not composer_node.is_queued_for_deletion(): return composer_node
	if Game.main == null or not ("mods" in Game.main): return null
	return Game.main.mods.get("composer")

static func click(n := "click") -> void:
	Bus.ui_sound.emit(n)

# ================================================================== widgets
## Button with an optional second line, a key cap and an on state. Draws itself, scales with `fs`.
class Btn extends BaseButton:
	enum { NORMAL, PRIMARY, GHOST, DANGER, TAB }
	var text := "":
		set(v): text = v; queue_redraw()
	var note := "":
		set(v): note = v; queue_redraw()
	var key := "":        ## key cap shown on the right
		set(v): key = v; queue_redraw()
	var kind := NORMAL:
		set(v): kind = v; queue_redraw()
	var on := false:
		set(v):
			if on != v: on = v; queue_redraw()
	var fs := 16:
		set(v): fs = v; queue_redraw()
	var accent := UiKit.ACCENT:
		set(v): accent = v; queue_redraw()
	var align := UiKit.CENTER
	var bold := false
	var note_fs := 0                                      ## size limit for the second line
	var closable := false                                 ## draws a small cross (chips)
	var sound := "click"
	var deco := Callable()                                ## extra drawing on top: func(b: Btn)
	var badge := 0:                                       ## small count in the top right corner
		set(v):
			if badge != v: badge = v; queue_redraw()
	var _h := 0.0
	func _init(t := "", k := NORMAL, size_px := 16, min_size := Vector2(0, 0)) -> void:
		text = t; kind = k; fs = size_px; focus_mode = Control.FOCUS_NONE
		custom_minimum_size = min_size if min_size != Vector2.ZERO else Vector2(UiKit.width(t, size_px) + size_px * 1.6, size_px * 2.3)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		set_process(false)
	func _ready() -> void:
		mouse_entered.connect(func(): set_process(true)); mouse_exited.connect(func(): set_process(true))
		button_down.connect(queue_redraw); button_up.connect(queue_redraw)
		pressed.connect(func(): if sound != "": Bus.ui_sound.emit(sound))
	func _process(d: float) -> void:
		var want := 1.0 if is_hovered() and not disabled else 0.0
		_h = move_toward(_h, want, d * 9.0); queue_redraw()
		if _h == want: set_process(false)
	func set_disabled_soft(v: bool) -> void:
		if disabled != v: disabled = v; mouse_default_cursor_shape = Control.CURSOR_ARROW if v else Control.CURSOR_POINTING_HAND; queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := UiKit.RAISED; var bd := UiKit.LINE; var fg := UiKit.TEXT; var down := button_pressed or get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
		match kind:
			PRIMARY: bg = UiKit.mix(Color("1d6c86"), Color("2685a4"), _h); bd = UiKit.mix(Color("3fa9c9"), accent, _h); fg = Color("f2fbff")
			GHOST: bg = UiKit.mix(Color(UiKit.RAISED, 0.0), UiKit.RAISED2, _h); bd = Color.TRANSPARENT; fg = UiKit.mix(UiKit.DIM, UiKit.TEXT, _h)
			DANGER: bg = UiKit.mix(Color("3a1a1a"), Color("5a2421"), _h); bd = UiKit.mix(Color("7a322b"), UiKit.ALERT, _h); fg = Color("ffd9d3")
			TAB: bg = UiKit.mix(Color(UiKit.RAISED, 0.0), UiKit.RAISED2, _h); bd = UiKit.LINE; fg = UiKit.mix(UiKit.DIM, UiKit.TEXT, _h)
			_: bg = UiKit.mix(UiKit.RAISED, UiKit.RAISED2, _h); bd = UiKit.mix(UiKit.LINE, UiKit.LINE2, _h)
		if on: bg = UiKit.mix(Color(accent, 1.0).darkened(0.74), Color(accent, 1.0).darkened(0.66), _h); bd = accent; fg = Color("eefaff")
		if down and not disabled: bg = bg.darkened(0.22)
		if disabled: bg = Color(UiKit.RAISED, 0.35); bd = Color(UiKit.LINE, 0.6); fg = UiKit.FAINT
		UiKit.box(self, r, bg, 5, bd, 0 if bd.a == 0.0 else (2 if on else 1))
		var pad := minf(fs * 0.6, r.size.x * 0.1); var ns := mini(int(fs * 0.8), note_fs) if note_fs > 0 else int(fs * 0.8)
		var ir := r.grow_individual(-pad, 0, -pad, 0)
		if key != "":
			var cs := fs * 1.35; var kw := maxf(cs, UiKit.width(key, int(fs * 0.78), false, true) + fs * 0.6)
			var kr := Rect2(r.end.x - kw - fs * 0.45, r.size.y * 0.5 - cs * 0.5, kw, cs)
			UiKit.box(self, kr, Color(0, 0, 0, 0.22), 3, Color(fg, 0.28), 1)
			UiKit.label(self, kr, key, int(fs * 0.78), Color(fg, 0.75), UiKit.CENTER, false, true)
			ir.size.x -= kw + fs * 0.2
		if closable:
			UiKit.cross(self, Vector2(r.end.x - fs * 0.85, r.size.y * 0.5), fs * 0.24, UiKit.mix(UiKit.DIM, UiKit.TEXT, _h), maxf(1.5, fs * 0.09)); ir.size.x -= fs * 0.9
		if note != "":
			var lh := minf(fs * 1.2, (r.size.y - 3.0) * 0.56); var nh := minf(ns * 1.2, (r.size.y - 3.0) * 0.44); var ty := (r.size.y - lh - nh) * 0.5
			UiKit.label(self, Rect2(ir.position.x, ty, ir.size.x, lh), text, fs, fg, align, bold or kind == PRIMARY)
			UiKit.label(self, Rect2(ir.position.x, ty + lh, ir.size.x, nh), note, ns, UiKit.mix(UiKit.DIM, UiKit.TEXT, 0.75 if kind == PRIMARY else 0.3 if on else 0.0) if not disabled else UiKit.FAINT, align)
		else: UiKit.label(self, ir, text, fs, fg, align, bold or kind == PRIMARY)
		if deco.is_valid(): deco.call(self)
		if badge > 0:
			var bc := Vector2(r.end.x - fs * 0.68, r.position.y + fs * 0.68); draw_circle(bc, fs * 0.56, UiKit.WARN, true, -1.0, true)
			UiKit.label(self, Rect2(bc - Vector2.ONE * fs * 0.55, Vector2.ONE * fs * 1.1), str(badge), int(fs * 0.76), Color("201400"), UiKit.CENTER, true)

## Horizontal slider with a caption and value text.
class Slide extends Control:
	signal changed(v: float)
	var lo := 0.0; var hi := 1.0; var step := 0.05
	var value := 0.5:
		set(v): value = clampf(snappedf(v, step), lo, hi); queue_redraw()
	var caption := ""; var fs := 16
	var fmt := func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
	var _drag := false
	func _init(c := "", v := 0.5, size_px := 16) -> void:
		caption = c; fs = size_px; value = v; custom_minimum_size = Vector2(size_px * 10.0, size_px * 2.3); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _track() -> Rect2:
		var y := size.y - fs * 0.55
		return Rect2(fs * 0.5, y, size.x - fs, 0)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.button_index == MOUSE_BUTTON_LEFT:
				_drag = e.pressed
				if e.pressed: _seek(e.position.x)
			elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: value += step; changed.emit(value)
			elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: value -= step; changed.emit(value)
			accept_event()
		elif e is InputEventMouseMotion and _drag: _seek(e.position.x); accept_event()
	func _seek(x: float) -> void:
		var t := _track(); var o := value; value = lerpf(lo, hi, clampf((x - t.position.x) / t.size.x, 0.0, 1.0))
		if value != o: changed.emit(value)
	func _draw() -> void:
		var t := _track(); var k := (value - lo) / (hi - lo); var x := t.position.x + t.size.x * k
		UiKit.label(self, Rect2(fs * 0.3, 0, size.x * 0.65, size.y - fs * 1.1), caption, fs, UiKit.DIM)
		UiKit.label(self, Rect2(size.x * 0.4, 0, size.x * 0.6 - fs * 0.3, size.y - fs * 1.1), fmt.call(value), fs, UiKit.TEXT, UiKit.RIGHT, false, true)
		draw_line(t.position, t.position + Vector2(t.size.x, 0), UiKit.LINE2, fs * 0.2)
		draw_line(t.position, Vector2(x, t.position.y), UiKit.ACCENT, fs * 0.2)
		draw_circle(Vector2(x, t.position.y), fs * 0.42, UiKit.TEXT, true, -1.0, true)

## A row of mutually exclusive buttons. options: [{value, label, note}]
class Seg extends HBoxContainer:
	signal picked(value)
	var value: Variant = null:
		set(v): value = v; _mark()
	var fs := 16
	func _init(options := [], v: Variant = null, size_px := 16, h := 0.0) -> void:
		fs = size_px; add_theme_constant_override("separation", int(size_px * 0.35)); set_options(options, v, h)
	func set_options(options: Array, v: Variant, h := 0.0) -> void:
		for c in get_children(): remove_child(c); c.queue_free()
		for o in options:
			var b := Btn.new(str(o.get("label", o.value)), Btn.NORMAL, fs); b.note = str(o.get("note", "")); b.set_meta("v", o.value)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if h > 0.0: b.custom_minimum_size.y = h
			b.pressed.connect(func(): value = o.value; picked.emit(o.value))
			add_child(b)
		value = v
	func _mark() -> void:
		for c in get_children(): c.on = typeof(c.get_meta("v")) == typeof(value) and c.get_meta("v") == value or (value != null and str(c.get_meta("v")) == str(value))
