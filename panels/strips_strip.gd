class_name FlightStrip
extends Control
## One electronic flight strip. Coloured edge: blue departure, amber arrival. Drag up and down to reorder, sideways to cock it,
## right click to flag it, click to select the aircraft.

signal grabbed(s)            ## a drag has begun
signal dragged(s, y)         ## centre of the strip in bay coordinates while dragging
signal dropped(s)
signal cocked_changed(s)
signal picked(s)

const COL := [18.0, 218.0, 300.0, 388.0, 526.0, 648.0]      ## left edges of the boxes
const WID := [192.0, 74.0, 80.0, 130.0, 114.0]              ## their widths; the last one takes the rest of the strip
const EASY := [20.0, 258.0, 358.0, 618.0]                   ## the same for the strip in big print
const COCK := 34.0
const FLAGS := [Color.TRANSPARENT, UiKit.WARN, UiKit.ALERT, UiKit.GOOD]

var ac: Aircraft
var f := {}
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
var _sig := ""
var _press := Vector2.ZERO; var _grab := Vector2.ZERO; var _down := false; var _mode := ""; var _hot := false
var _flash := 0.0             ## brief highlight after changing bay
var _pop := 0.0
var easy := false             ## big print and plain words; experts get the dense strip with all its boxes

func _init(a: Aircraft) -> void:
	ac = a; mouse_filter = Control.MOUSE_FILTER_PASS; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func(): _hot = true; queue_redraw()); mouse_exited.connect(func(): _hot = false; queue_redraw())

## New contents. Redraws only when something visible has changed.
func show_fields(nf: Dictionary) -> void:
	f = nf
	var s := "%s|%s|%s|%s|%s|%d" % [f, selected, alerted, wake, easy, 1 if (f.req != "" or alerted or f.emergency != "") and UiKit.blink(1.2) else 0]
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
	modulate.a = born * (0.55 if f.get("preview", false) else 1.0)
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
	var h := size.y; var w := size.x; var arr := ac.is_arrival
	var base: Color = Color("1b1f1c") if arr else Color("101f2e"); var edge := UiKit.ARR if arr else UiKit.DEP
	if selected: base = Color("22465a")
	elif _hot: base = base.lightened(0.07)
	if _flash > 0.0: base = base.lerp(edge, _flash * 0.35)
	var border := UiKit.ACCENT if selected else UiKit.LINE2.darkened(0.25)
	var bw := 2 if selected else 1
	if alerted: border = UiKit.ALERT if UiKit.blink(1.2) else Color("7a322b"); bw = 3
	if dragging: draw_style_box(UiKit.sbox(Color(0, 0, 0, 0.5), 5), Rect2(5, 7, w, h))
	draw_style_box(UiKit.sbox(base, 4, border, bw), Rect2(0, 0, w, h))
	draw_rect(Rect2(bw, bw, 8, h - bw * 2), edge)
	if easy: _draw_easy(w, h, edge); return
	for i in range(1, 6): draw_line(Vector2(COL[i] - 7, 5), Vector2(COL[i] - 7, h - 5), Color(1, 1, 1, 0.10), 1.0)
	var m := h * 0.5; var t1 := Rect2(0, 3, 0, m - 1); var t2 := Rect2(0, m, 0, m - 4)
	var big := 27 if h > 58.0 else 24
	# callsign, type and wake, ticks
	_txt(0, t1, f.call, big, UiKit.TEXT if not selected else Color.WHITE, true)
	var ty: String = f.type + "/" + f.wake; _txt(0, t2, ty, 20, UiKit.WARN if f.wake in ["H", "J"] else UiKit.DIM.lightened(0.15), false, true)
	var x: float = COL[0] + WID[0] - 2.0 - f.marks.size() * 25.0
	for k in f.marks:
		var r := Rect2(x, m + 1, 22, m - 6)
		draw_style_box(UiKit.sbox(Color(UiKit.GOOD, 0.16) if k[1] else Color.TRANSPARENT, 2, Color(UiKit.GOOD, 0.7) if k[1] else Color(1, 1, 1, 0.13), 1), r)
		UiKit.label(self, r, k[0], 20, UiKit.GOOD if k[1] else Color(1, 1, 1, 0.22), UiKit.CENTER, false, true); x += 25.0
	_txt(1, t1, f.a, 24 if f.a.length() < 4 else 21, UiKit.TEXT, true, f.a.length() >= 4, UiKit.CENTER); _txt(1, t2, f.b, 20, UiKit.DIM.lightened(0.15), false, f.b.is_valid_int(), UiKit.CENTER)
	_txt(2, t1, f.rwy, 24, edge, true, false, UiKit.CENTER); _txt(2, t2, f.rwy2, 20, UiKit.TEXT, false, false, UiKit.CENTER)
	_txt(3, t1, f.via, 22, UiKit.TEXT); _txt(3, t2, f.via2, 20, UiKit.DIM.lightened(0.15))
	var lx := 18.0 if f.way != 0 or (not arr and ac.on_ground) else 0.0
	UiKit.label(self, Rect2(COL[4], t1.position.y, WID[4], t1.size.y), f.lvl, 22, UiKit.TEXT)
	if f.lvl2 != "" or lx > 0.0:
		if lx > 0.0 and f.lvl2 != "": UiKit.tri(self, Vector2(COL[4] + 7, t2.position.y + t2.size.y * 0.5), 7.0, 180.0 if f.way < 0 else 0.0, UiKit.ACCENT if f.way != 0 else UiKit.DIM)
		UiKit.label(self, Rect2(COL[4] + lx, t2.position.y, WID[4] - lx, t2.size.y), f.lvl2, 20, UiKit.DIM.lightened(0.15))
	_right(t1, t2, h)
	if flag > 0:
		draw_colored_polygon(PackedVector2Array([Vector2(w - 26, 1), Vector2(w - 1, 1), Vector2(w - 1, 26)]), FLAGS[flag])

## Four things only: who it is, its runway, where it is going, and what it is doing or asking for.
func _draw_easy(w: float, h: float, edge: Color) -> void:
	var m := h * 0.54; var tall := h > 66.0; var grey := UiKit.DIM.lightened(0.25)
	var ty: Dictionary = AircraftTypes.get_type(ac.type); var heavy: bool = f.wake in ["H", "J"]
	UiKit.label(self, Rect2(EASY[0], 2, 232, m), f.call, 31 if tall else 27, Color.WHITE if selected else UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(EASY[0], m - 1, 232, h - m - 3), str(ty.get("name", ac.type)) + (", heavy" if heavy else ""), 21, UiKit.WARN if heavy else grey)
	var r := Rect2(EASY[1], 8, 84, h - 16)
	draw_style_box(UiKit.sbox(Color(edge, 0.14), 5, Color(edge, 0.65), 2), r); UiKit.label(self, r, f.rwy, 31 if tall else 27, edge.lightened(0.25), UiKit.CENTER, true)
	var l := StripLogic.plain(ac, f, bay_pos)
	UiKit.label(self, Rect2(EASY[2], 2, 254, m), l[0], 24, UiKit.TEXT); UiKit.label(self, Rect2(EASY[2], m - 1, 254, h - m - 3), l[1], 22, grey)
	_right(Rect2(0, 3, 0, m - 1), Rect2(0, m, 0, h - m - 4), h)
	if flag > 0: draw_colored_polygon(PackedVector2Array([Vector2(w - 26, 1), Vector2(w - 1, 1), Vector2(w - 1, 26)]), FLAGS[flag])

func _txt(i: int, band: Rect2, s: String, fs: int, col: Color, bold := false, mono := false, align := UiKit.LEFT) -> void:
	if s != "": UiKit.label(self, Rect2(COL[i], band.position.y, WID[i], band.size.y), s, fs, col, align, bold, mono)

func _right(t1: Rect2, t2: Rect2, h: float) -> void:
	var x: float = EASY[3] if easy else COL[5]; var wd := size.x - 6.0 - x; var big := 25 if easy else 22
	if f.req != "":
		var c := PanelCommon.wait_color(f.wait); var on := UiKit.blink(1.2); var r := Rect2(x - 1, 5, wd + 2, h - 10)
		draw_style_box(UiKit.sbox(Color(c, 0.24 if on else 0.10), 4, c, 2), r)
		var k := clampf(f.wait / 120.0, 0.0, 1.0)
		draw_rect(Rect2(r.position.x + 3, r.end.y - 6, (r.size.x - 6) * k, 3), c)
		var tw := 62.0; var words: String = f.req if f.emergency == "" else f.emergency
		UiKit.label(self, Rect2(r.position.x + 10, r.position.y, r.size.x - 24 - tw, r.size.y - 3), words, big, Color.WHITE if f.emergency == "" else UiKit.ALERT.lightened(0.3), UiKit.LEFT, true)
		UiKit.label(self, Rect2(r.end.x - tw - 8, r.position.y, tw, r.size.y - 3), UiKit.mmss(f.wait), 24 if easy else 22, c, UiKit.RIGHT)
		return
	var fg := UiKit.TEXT
	if f.status.begins_with("Cleared t") or f.status in ["Rolling", "Landing", "Crossing"]: fg = UiKit.GOOD
	elif f.status in ["Holding", "Holding short", "Gives way"]: fg = UiKit.WARN
	elif f.status == "Go-around": fg = UiKit.ALERT
	var w1 := wd - (26.0 if flag > 0 else 0.0)
	if f.emergency != "":
		UiKit.label(self, Rect2(x, t1.position.y, w1, t1.size.y), f.emergency, big, UiKit.ALERT if UiKit.blink(1.2) else UiKit.ALERT.lightened(0.35), UiKit.LEFT, true)
		UiKit.label(self, Rect2(x, t2.position.y, wd, t2.size.y), f.status, 20, fg); return
	UiKit.label(self, Rect2(x, t1.position.y, w1, t1.size.y), f.status, 25 if easy else 21, fg, UiKit.LEFT, easy)
	if not wake.is_empty():
		var r := Rect2(x, t2.position.y + 3, wd - 4, t2.size.y - 5); var k: float = clampf(wake.left / wake.total, 0.0, 1.0)
		draw_style_box(UiKit.sbox(PanelCommon.WELL, 3, UiKit.WARN.darkened(0.4), 1), r); draw_rect(Rect2(r.position + Vector2(2, 2), Vector2((r.size.x - 4) * k, r.size.y - 4)), Color(UiKit.WARN, 0.32))
		UiKit.label(self, r.grow_individual(-8, 0, -6, 0), "Wake", 20, UiKit.WARN); UiKit.label(self, r.grow_individual(-8, 0, -8, 0), UiKit.mmss(wake.left), 20, UiKit.WARN, UiKit.RIGHT)
	elif f.sub != "": UiKit.label(self, Rect2(x, t2.position.y, wd, t2.size.y), f.sub, 22 if easy else 20, UiKit.DIM.lightened(0.15))
