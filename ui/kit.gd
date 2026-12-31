class_name UiKit
extends RefCounted
## The one look of every screen (SCREENS.md, docs/screens/tower_station.jpg): palette, text sizes, theme, ready parts to draw and a few widgets.
## How to use it, with examples: docs/screens/KIT.md. The map of the airfield is ui/kit_field.gd (KitField).
## Everything is static or an inner class, e.g. UiKit.text(self, Vector2(20, 40), "Hello", 22), UiKit.Btn.new().

# ------------------------------------------------------------------ the palette: the only place with numbers of colour
const BG := Color("0a0c0d")          ## the glass
const UP := Color("101315")          ## one step up: top line, headline of a group
const UP2 := Color("171b1e")         ## two steps up: a choice on the glass, the chosen row
const UP3 := Color("262c30")         ## under the pointer, or on
const LINE := Color("23292d")        ## the hairline between cells, 2 px
const LINE2 := Color("3a4248")       ## edge of a choice, scales, tracks
const TEXT := Color("dde2e4")
const DIM := Color("8d969c")         ## captions: what explains the value
const FAINT := Color("5b646b")       ## not in use, times, numbers of a scale
const ARR := Color("d9bf85")         ## arriving
const DEP := Color("8fb8d8")         ## departing
const CAR := Color("c9a1e0")         ## vehicles on the field
const WAIT := Color("f08c3e")        ## needs you
const WAIT_BG := Color("2b1f16")     ## ground of a cell that needs you
const BAD := Color("ef5145")         ## danger
const BAD_BG := Color("331614")
const GO := Color("7dbb8c")          ## free, good
const ON := Color("ffffff")          ## selected, callsigns, the title
const ON_INK := Color("0a0c0d")      ## text on white
const WAIT_INK := Color("1a0c02")    ## text on orange, red, green, sand and blue
# maps
const M_PAVE := Color("191d20")      ## taxiways and aprons
const M_EDGE := Color("444d53")      ## their edges
const M_APRON := Color("191d20")
const M_LINE := Color("4d4a35")      ## yellow centre line of a taxiway
const M_RWY := Color("22272a")
const M_RWY_EDGE := Color("59636a")
const M_RWY_BUSY := Color("2b2517")  ## somebody is on it (its edge is then ARR)
const M_MARK := Color("7d868c")      ## centre line of a runway, scales
const M_THR := Color("a9b1b5")       ## threshold bars, runways on a radar
const M_BUILD := Color("14181a")
const M_BUILD_EDGE := Color("4a535a")
const M_PARKED := Color("79838a")    ## planes at the gates, planes that are not ours
const M_STAND := Color("57614e")     ## the line a plane parks on
const M_NAME := Color("a3947a")      ## letters of taxiways
const M_RING := Color("1f2528")      ## distance rings
const M_RING_NO := Color("59636a")   ## their numbers, the compass
const M_WATER := Color("33505a")     ## coast and rivers

# older names, still used by many screens
const RAISED := UP2
const RAISED2 := UP3
const PRESSED := UP
const ACCENT := ON
const GOOD := GO
const WARN := WAIT
const ALERT := BAD

# ------------------------------------------------------------------ text sizes, in pixels of a station screen (0.45 mm each). Three per screen.
const MM := 0.45                     ## mm per pixel on the desks; a screen with another scale passes k = MM / its own mm per pixel
const S_CLOCK := 46                  ## the time in the status bar
const S_BIG := 38                    ## one large number
const S_STAT := 36                   ## values in the status bar
const S_CALL := 31                   ## callsigns in rows
const S_VALUE := 27                  ## the value under a caption, and in a field
const S_SAY := 25                    ## the sentence you are about to say
const S_TITLE := 23                  ## what the screen is for
const S_HEARD := 23                  ## the log
const S_KEY := 22                    ## a choice on the glass, caption of a field
const S_FACT := 21                   ## facts beside the title
const S_HEAD := 20                   ## headline of a group
const S_SMALL := 19                  ## captions; the smallest on a desk is 17, on maps only
const TOP_H := 50.0                  ## height of the top line
const BAY_H := 36.0                  ## height of a headline
const KEYS_H := 72.0                 ## a row of choices on the glass (a station has metal keys instead: control_strip.gd)
const STRIP_H := 82.0                ## one row of a grid
const FIELD_H := 58.0                ## one row of a form
const SIDE := 18.0                   ## where text starts, from the edge of the glass
const HAIR := 2.0                    ## thickness of a hairline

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

static var _widths := {}     ## size and weight -> {text: width}. The same words stand on the screens for minutes: measure them once
static func width(s: String, size := 20, bold := false, mono := false) -> float:
	var k := size * 4 + (2 if bold else 0) + (1 if mono else 0); var d: Dictionary = _widths.get_or_add(k, {}); var w: float = d.get(s, -1.0); if w >= 0.0: return w
	w = font(bold, mono).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x; if d.size() > 1500: d.clear()
	d[s] = w; return w

## Text on one line inside a rect, vertically centred on the capitals. Shrinks (down to 70 %) and then trims so it never overflows.
static func label(ci: CanvasItem, r: Rect2, s: String, size := 20, col := TEXT, align := LEFT, bold := false, mono := false) -> void:
	if s == "": return
	var f := font(bold, mono); var full := s
	var w := width(s, size, bold, mono)
	var sz := size
	while w > r.size.x and sz > int(size * 0.7):
		sz -= 1; w = width(s, sz, bold, mono)
	while w > r.size.x and s.length() > 2:
		s = s.substr(0, s.length() - 2).strip_edges() + "."; w = width(s, sz, bold, mono)
	var x := r.position.x
	if align == CENTER: x += (r.size.x - w) * 0.5
	elif align == RIGHT: x += r.size.x - w
	ci.draw_string(f, Vector2(x, r.position.y + r.size.y * 0.5 + sz * 0.36), s, LEFT, -1, sz, col)
	if spy.is_valid(): spy.call(ci, Vector2(x, r.position.y + r.size.y * 0.5 + sz * 0.36), w, sz, s, full)

## Word-wrapped text; returns the lines.
static var _wraps := {}      ## the logs show the same sentences for minutes: measure them once
static func wrap(s: String, w: float, size := 20, bold := false, mono := false) -> PackedStringArray:
	var key := [s, roundi(w), size, bold, mono]; if _wraps.has(key): return (_wraps[key] as PackedStringArray).duplicate()
	var out := _wrap(s, w, size, bold, mono); if _wraps.size() > 500: _wraps.clear()
	_wraps[key] = out.duplicate(); return out
static func _wrap(s: String, w: float, size: int, bold: bool, mono: bool) -> PackedStringArray:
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
	ci.draw_style_box(sbox(bg, mini(radius, 3), border, bw), r) # real screens have no round corners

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
	t.set_stylebox("panel", "TooltipPanel", _pad(sbox(UP2, 8).duplicate(), 12, 8))
	t.set_color("font_color", "TooltipLabel", TEXT); t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_color("font_color", "Label", TEXT)
	for sb in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb, _pad(sbox(Color(1, 1, 1, 0.03), 3).duplicate(), 3, 3))
		t.set_stylebox("grabber", sb, sbox(LINE2, 3)); t.set_stylebox("grabber_highlight", sb, sbox(FAINT, 3)); t.set_stylebox("grabber_pressed", sb, sbox(DIM, 3))
	_theme = t
	return t

static func _pad(s: StyleBox, x: float, y: float) -> StyleBox:
	s.content_margin_left = x; s.content_margin_right = x; s.content_margin_top = y; s.content_margin_bottom = y
	return s

# ------------------------------------------------------------------ ready parts. k = scale, 1 on the desks (see MM)
## Text colour that can be read on `bg`.
static func ink(bg: Color) -> Color:
	return TEXT if bg.get_luminance() < 0.18 else (ON_INK if bg.s < 0.1 else WAIT_INK)

## Moves v towards `to`, fast first and soft at the end. For everything that glides: strips, bars, maps.
static func glide(v: float, to: float, d: float, speed := 10.0) -> float:
	var n := lerpf(v, to, 1.0 - exp(-speed * d)); return to if absf(n - to) < 0.3 else n

## Dark glass over the whole control. Call it first in _draw.
static func glass(ci: CanvasItem, size: Vector2) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), BG)

static func hline(ci: CanvasItem, x0: float, x1: float, y: float, col := LINE, w := HAIR) -> void: ci.draw_rect(Rect2(x0, y - w * 0.5, x1 - x0, w), col)
static func vline(ci: CanvasItem, x: float, y0: float, y1: float, col := LINE, w := HAIR) -> void: ci.draw_rect(Rect2(x - w * 0.5, y0, w, y1 - y0), col)

## Top line: the name of the screen, one fact beside it, the clock (or another word) at the right. `dot` puts a small square light before the fact.
## Returns the free pixels between fact and clock: [from, to], for lights().
static func top(ci: CanvasItem, w: float, title: String, fact := "", k := 1.0, fact_col := DIM, dot := Color.TRANSPARENT, right := "clock", right_col := DIM) -> Array:
	var h := TOP_H * k; ci.draw_rect(Rect2(0, 0, w, h), UP); hline(ci, 0, w, h - HAIR * 0.5)
	var face: Variant = ci.get("clock_face") if right == "clock" else null
	if right == "clock": right = clock_s()
	var fs := int(S_FACT * k); var rw := width(right, fs) if right != "" else 0.0; var e := w - SIDE * k - rw
	var ts := int(S_TITLE * k); var tw := minf(width(title, ts, true), e - SIDE * k); label(ci, Rect2(SIDE * k, 0, tw + 2.0, h), title, ts, ON, LEFT, true)
	var x := SIDE * k + tw + 20.0 * k
	if dot.a > 0.0 and fact != "": ci.draw_rect(Rect2(x, h * 0.5 - 5.0 * k, 11.0 * k, 11.0 * k), dot); x += 20.0 * k
	if fact != "": var fw := minf(width(fact, fs), e - x - 14.0 * k); label(ci, Rect2(x, 0, fw + 2.0, h), fact, fs, fact_col); x += fw
	if face is Clock: face.put(Rect2(e - 21.0, 0, rw + 22.0, h), fs, right_col)
	elif right != "": label(ci, Rect2(e - 1.0, 0, rw + 2.0, h), right, fs, right_col, RIGHT)
	return [x + 20.0 * k, e - 18.0 * k]

## The time at the end of a title line on a canvas of its own: every second only this is drawn again, not the page under it.
class Clock extends Control:
	var at := Rect2()
	var px := 20
	var col := Color.WHITE
	var tail := false                ## only the seconds, ":24", behind a large time: `at` begins on the line the words stand on
	var _shown := ""
	func _init() -> void: name = "ClockFace"; mouse_filter = Control.MOUSE_FILTER_IGNORE
	func put(r: Rect2, size_px: int, c: Color) -> void:
		if at != r or px != size_px or col != c: at = r; px = size_px; col = c; queue_redraw()
	func says() -> String: return UiKit.clock_s() if not tail else UiKit.clock_s().right(3)
	func look() -> void: if says() != _shown: queue_redraw()
	func _draw() -> void:
		_shown = says(); if at.size.x <= 0.0: return
		if tail: UiKit.text(self, at.position, _shown, px, col)
		else: UiKit.label(self, at, _shown, px, col, UiKit.RIGHT)

## Small square lights with a word, right to left from `x`: [["Radar", UiKit.GO], ...]. Returns where they begin.
static func lights(ci: CanvasItem, x: float, mid: float, l: Array, k := 1.0) -> float:
	for i in range(l.size() - 1, -1, -1):
		var w := width(l[i][0], int(S_HEAD * k)); x -= w; label(ci, Rect2(x, mid - 16 * k, w + 1, 32 * k), l[i][0], int(S_HEAD * k), DIM if l[i][1] in [GO, FAINT] else l[i][1]); x -= 20.0 * k
		ci.draw_rect(Rect2(x, mid - 5.0 * k, 11.0 * k, 11.0 * k), l[i][1]); x -= 22.0 * k
	return x

## Headline of a group: "27R arrivals" bold, "next in 2:46" beside it, the state at the right. y = top; takes BAY_H * k.
static func headline(ci: CanvasItem, y: float, w: float, strong: String, word := "", state := "", state_col := DIM, k := 1.0, x := SIDE) -> void:
	var s := int(S_HEAD * k); var h := BAY_H * k; ci.draw_rect(Rect2(0, y, w, h), UP); hline(ci, 0, w, y); hline(ci, 0, w, y + h)
	var r := Rect2(x * k, y, w - x * 2.0 * k, h); var sw := width(strong, s, true) + (10.0 * k if strong != "" else 0.0); var tw := minf(width(state, s), maxf(r.size.x - sw, 0.0))
	if strong != "": label(ci, r, strong, s, TEXT, LEFT, true)
	if word != "": label(ci, Rect2(r.position.x + sw, y, r.size.x - sw - tw - 14.0 * k, h), word, s, DIM)
	if state != "": label(ci, Rect2(r.end.x - tw - 1.0, y, tw + 2.0, h), state, s, state_col, RIGHT)

enum { KEY_OFF, KEY_ON, KEY_DEAD, KEY_WAIT, KEY_BAD, KEY_HOT, KEY_DOWN }
## A choice on the glass, drawn. For ones that work by themselves use Keys or Btn.
static func key(ci: CanvasItem, r: Rect2, t: String, state := KEY_OFF, k := 1.0, size := S_KEY) -> void:
	var bg: Color = [UP2, UP3, UP, WAIT_BG, BAD_BG, UP3, UP][state]; var fg: Color = [TEXT, ON, FAINT, WAIT, BAD, ON, DIM][state]; var edge: Color = [LINE2, FAINT, LINE, WAIT, BAD, LINE2, LINE2][state]
	box(ci, r, bg, 3, edge, maxi(1, int(2 * k)))
	if state == KEY_ON: ci.draw_rect(Rect2(r.position.x + 2 * k, r.end.y - 5 * k, r.size.x - 4 * k, 4 * k), ON)
	label(ci, r.grow_individual(-8 * k, 0, -8 * k, 0), t, int(size * k), fg, CENTER)

## A short orange word at the right of a line. Its right edge and middle are at `at`; returns its rect. Pass another colour for danger or good.
static func pill(ci: CanvasItem, at: Vector2, t: String, k := 1.0, col := WAIT, size := S_VALUE) -> Rect2:
	var s := int(size * k); var w := width(t, s, true) + 24.0 * k; var r := Rect2(at.x - w, at.y - size * 0.9 * k, w, size * 1.8 * k)
	ci.draw_rect(r, UP2.lerp(col, 0.12)); label(ci, r, t, s, col, CENTER, true); return r

## One row of a grid: hairlines between the cells, a caption over each value, a 6 px edge in the colour of the plane.
## cells: [{w (pixels, the last one takes the rest), cap, val, col, wait (needs you: orange), bad, head (a callsign: the value stands above the caption)}]
## o: side ("arr", "dep", "car" or a colour), on (chosen: white frame), hot (pointer over it), dim 0..1
static func row(ci: CanvasItem, r: Rect2, cells: Array, o := {}, k := 1.0) -> void:
	var a := 1.0 - float(o.get("dim", 0.0)); var on: bool = o.get("on", false)
	if on or o.get("hot", false): ci.draw_rect(r, UP2 if on else UP)
	var x := r.position.x + 6.0 * k; var cs := int(S_SMALL * k); var fit := maxf(1.0, r.size.x / float(o.get("fit", r.size.x)))      # fit: the width these cells were measured for; a wider row shares out the rest
	for i in cells.size():
		var c: Dictionary = cells[i]; var w: float = r.end.x - x if i == cells.size() - 1 else float(c.get("w", 100.0)) * k * fit; var q := Rect2(x + 12.0 * k, r.position.y, w - 20.0 * k, r.size.y); var y := r.position.y + r.size.y * 0.5 - 32.0 * k
		var wait: bool = c.get("wait", false); var bad: bool = c.get("bad", false); var cap := str(c.get("cap", "")); var val := str(c.get("val", "")); var vc: Color = WAIT if wait else BAD if bad else c.get("col", ON if c.get("head", false) else TEXT)
		if wait or bad: ci.draw_rect(Rect2(x, r.position.y, w, r.size.y), WAIT_BG if wait else BAD_BG)
		if c.get("head", false):
			label(ci, Rect2(q.position.x, y, q.size.x, 36 * k), val, int(S_CALL * k), fade(vc, a), LEFT, true); label(ci, Rect2(q.position.x, y + 37 * k, q.size.x, 24 * k), cap, cs, fade(DIM, a))
		else:
			label(ci, Rect2(q.position.x, y, q.size.x, 24 * k), cap, cs, fade(DIM, a)); label(ci, Rect2(q.position.x, y + 25 * k, q.size.x, 36 * k), val, int(S_VALUE * k), fade(vc, a), LEFT, true)
		x += w
		if i < cells.size() - 1: vline(ci, x, r.position.y, r.end.y)
	ci.draw_rect(Rect2(r.position, Vector2(6.0 * k, r.size.y)), fade(side_col(o.get("side", "")), a)); hline(ci, r.position.x, r.end.x, r.end.y)
	if on: ci.draw_rect(r.grow(-1.5 * k), ON, false, 3.0 * k)

## The same row from fewer words. s: call, side, a (caption under the callsign), b and value (caption and value at the right), quiet or pill instead of value, on, hot, dim
static func strip(ci: CanvasItem, r: Rect2, s: Dictionary, k := 1.0) -> void:
	var p := str(s.get("pill", "")); var last := {"cap": s.get("b", ""), "val": p if p != "" else s.get("value", s.get("quiet", ""))}
	if p != "": last["wait"] = s.get("pill_col", WAIT) == WAIT; last["col"] = s.get("pill_col", WAIT)
	elif s.has("value_col"): last["col"] = s.value_col
	row(ci, r, [{"head": true, "w": s.get("call_w", 230.0), "val": s.get("call", ""), "cap": s.get("a", "")}, last], s, k)

static func side_col(side: Variant) -> Color:
	return side if side is Color else ARR if str(side) == "arr" else DEP if str(side) == "dep" else CAR if str(side) == "car" else M_PARKED

## One row of a form: caption, value and up to a few choices at the right. o: wait (orange, still open), choices [text, ...], picked (index), hot (index), capw. Takes FIELD_H; returns the rects of the choices.
static func field(ci: CanvasItem, y: float, w: float, caption: String, value: String, o := {}, k := 1.0) -> Array:
	var h := FIELD_H * k; var cw: float = float(o.get("capw", 150.0)) * k; var wait: bool = o.get("wait", false); var out := []
	if wait: ci.draw_rect(Rect2(0, y, w, h), WAIT_BG)
	hline(ci, 0, w, y); hline(ci, 0, w, y + h); vline(ci, cw, y, y + h)
	label(ci, Rect2(SIDE * k, y, cw - SIDE * k - 8 * k, h), caption, int(S_KEY * k), WAIT if wait else DIM); var e := w - 10.0 * k; var ch: Array = o.get("choices", [])
	for i in range(ch.size() - 1, -1, -1):
		var t := str(ch[i]); var bw := width(t, int(S_HEARD * k)) + 28.0 * k; e -= bw; var r := Rect2(e, y + 8 * k, bw, h - 16 * k); out.push_front(r)
		key(ci, r, t, KEY_ON if o.get("picked", -1) == i else KEY_HOT if o.get("hot", -1) == i else KEY_OFF, k, S_HEARD); e -= 6.0 * k
	label(ci, Rect2(cw + 16 * k, y, e - cw - 24 * k, h), value, int(S_VALUE * k), WAIT if wait else o.get("col", ON)); return out

## A blank in a sentence: filled = plain and underlined, still open = orange. p = left end of the baseline. Returns its rect.
static func blank(ci: CanvasItem, p: Vector2, t: String, state := KEY_OFF, size := S_SAY, k := 1.0) -> Rect2:
	var s := int(size * k); var w := width(t, s); var c: Color = [TEXT, ON, FAINT, WAIT, BAD, ON, DIM][state]; text(ci, p, t, s, c)
	ci.draw_rect(Rect2(p.x, p.y + 5 * k, w, 2 * k), c if state in [KEY_WAIT, KEY_BAD, KEY_ON, KEY_HOT] else LINE2); return Rect2(p.x - 4 * k, p.y - s * 1.0, w + 8 * k, s * 1.4)

## A bar that is filled from the left. share 0..1.
static func bar(ci: CanvasItem, r: Rect2, share: float, col := TEXT) -> void:
	ci.draw_rect(r, UP3); ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(share, 0.0, 1.0), r.size.y)), col)

## Caption over a large value with a small grey unit or word behind it, for status bars. p = top left; 118 * k high. Returns the width it took, without the margin.
static func status(ci: CanvasItem, p: Vector2, caption: String, value: String, col := ON, k := 1.0, hairline := true, more := "", vsize := S_STAT) -> float:
	var cs := int(S_FACT * k); var vs := int(vsize * k); var ms := int(24 * k); var vw := width(value, vs, true); var w := maxf(width(caption, cs), vw + (width(more, ms) + 10 * k if more != "" else 0.0))
	text(ci, p + Vector2(0, 30 * k), caption, cs, DIM); text(ci, p + Vector2(0, 74 * k), value, vs, col, true)
	if more != "": text(ci, p + Vector2(vw + 10 * k, 74 * k), more, ms, DIM)
	if hairline: vline(ci, p.x + w + 26 * k, p.y - 14 * k, p.y + 110 * k)
	return w

## Label beside a plane on a map: the callsign, one or two short lines ("B748 74 kt\nStand 52"). No box: a dark halo keeps it readable. Its size: tag_size(). Where to put it: KitLabels.
static func tag(ci: CanvasItem, r: Rect2, call_: String, line := "", side: Variant = "", on := false, k := 1.0, a := 1.0, line_col := Color.TRANSPARENT) -> void:
	var y := r.position.y + 19 * k; _halo(ci, Vector2(r.position.x + 4 * k, y), call_, int(21 * k), fade(line_col if line == "" and line_col.a > 0.0 else (ON if on else TEXT), a), true)
	var i := 0
	for l in line.split("\n", false): y += 20 * k; _halo(ci, Vector2(r.position.x + 4 * k, y), l, int(18 * k), fade(line_col if line_col.a > 0.0 and i == 0 else (side_col(side) if i == 0 else DIM), a), false); i += 1
static func tag_size(call_: String, line := "", k := 1.0) -> Vector2:
	var w := width(call_, int(21 * k), true); var n := 0
	for l in line.split("\n", false): w = maxf(w, width(l, int(18 * k))); n += 1
	return Vector2(w + 8 * k, (26 + 20 * n) * k)
static func _halo(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, bold: bool) -> void:
	ci.draw_string_outline(font(bold), p, s, LEFT, -1, size, 7, Color(BG, col.a)); text(ci, p, s, size, col, bold)

## Round dots along a line on the screen: the way ahead. Give `walk` a slowly growing number to let them wander forwards.
static func dots(ci: CanvasItem, pts: PackedVector2Array, col := TEXT, k := 1.0, walk := 0.0, gap := 13.0) -> void:
	dash(ci, pts, col, 2.0 * k, 7.0 * k, (gap - 7.0) * k, walk)

## A dashed line through several points.
static func dash(ci: CanvasItem, pts: PackedVector2Array, col := TEXT, w := 2.0, on := 7.0, off := 6.0, walk := 0.0) -> void:
	var g := on + off; var s := 0.0
	for i in pts.size() - 1:
		var a := pts[i]; var l := a.distance_to(pts[i + 1])
		if l < 0.01: continue
		var d := (pts[i + 1] - a) / l; var t := -fposmod(s - walk, g) # where the dash that is running began
		while t < l:
			var x0 := maxf(t, 0.0); var x1 := minf(t + on, l)
			if x1 > x0: ci.draw_line(a + d * x0, a + d * x1, col, w, true)
			t += g
		s += l

## The pilot's voice as a row of thin bars. levels 0..1, one bar each 5 px; what has not been heard yet is a flat line.
static func wave(ci: CanvasItem, r: Rect2, levels: PackedFloat32Array, heard := 1.0, col := DEP, k := 1.0) -> void:
	var n := int(r.size.x / (5.0 * k)); var c := r.get_center().y
	for i in n:
		var x := r.position.x + i * 5.0 * k; var u := float(i) / n
		if u > heard or levels.is_empty(): ci.draw_rect(Rect2(x, c - 1, 2 * k, 2), LINE2)
		else: var h := maxf(3.0, levels[mini(int(u * levels.size()), levels.size() - 1)] * r.size.y); ci.draw_rect(Rect2(x, c - h * 0.5, 2 * k, h), col)

## The wind as a small instrument: a ring of ticks, the runway as a grey bar, an arrow the way the wind blows. from_deg = where it comes from.
static func wind(ci: CanvasItem, c: Vector2, radius: float, from_deg: float, kt: float, k := 1.0, runway_deg := 90.0) -> void:
	ci.draw_arc(c, radius, 0, TAU, 64, LINE2, 2.0 * k, true)
	for i in 36: var d := Vector2.UP.rotated(deg_to_rad(i * 10.0)); ci.draw_line(c + d * radius, c + d * radius * (0.89 if i % 9 else 0.78), M_MARK, (1.5 if i % 9 else 2.5) * k, true)
	var rd := Vector2.UP.rotated(deg_to_rad(runway_deg)) * radius * 0.65; ci.draw_line(c - rd, c + rd, FAINT, radius * 0.2)
	if kt < 1.0: ci.draw_circle(c, 5 * k, ON, true, -1.0, true); return
	var v := Vector2.UP.rotated(deg_to_rad(from_deg + 180.0)); var l := radius * 0.82; var e := c + v * l * 0.45; var n := v.orthogonal() * radius * 0.17
	ci.draw_line(c - v * l, e, ON, 3.5 * k, true); ci.draw_line(e, e - v * radius * 0.26 + n, ON, 3.5 * k, true); ci.draw_line(e, e - v * radius * 0.26 - n, ON, 3.5 * k, true)

# ------------------------------------------------------------------ parts of a radar
## Ticks every 10 degrees and numbers every 30 round a circle. Only what lies inside `inside` is drawn.
static func compass(ci: CanvasItem, c: Vector2, radius: float, inside: Rect2, k := 1.0) -> void:
	for i in 36:
		var d := Vector2.UP.rotated(deg_to_rad(i * 10.0)); var e := c + d * radius
		if inside.has_point(e): ci.draw_line(e, e - d * (7.0 if i % 3 else 14.0) * k, M_RING_NO, 1.5 * k, true)
		if i % 3 == 0:
			var q := c + d * (radius - 29.0 * k); var r := Rect2(q - Vector2(20, 11) * k, Vector2(40, 22) * k)
			if inside.encloses(r): label(ci, r, "%03d" % (360 if i == 0 else i * 10), int(17 * k), M_RING_NO, CENTER)

## Distance rings with their number at the top. at: distances, px = pixels for one of them.
static func rings(ci: CanvasItem, c: Vector2, px: float, at: Array, inside: Rect2, k := 1.0) -> void:
	for i in at.size():
		var r: float = float(at[i]) * px; ci.draw_arc(c, r, 0, TAU, 128, M_RING if i < at.size() - 1 else LINE2, 1.5 * k, true); var q := Rect2(c.x + 5 * k, c.y - r + 3 * k, 34 * k, 20 * k)
		if inside.encloses(q): label(ci, q, str(at[i]), int(17 * k), M_RING_NO)

## Where a plane has been: dots that fade, newest first.
static func trail(ci: CanvasItem, pts: Array, col: Color, k := 1.0) -> void:
	for i in pts.size(): ci.draw_circle(pts[i], maxf(1.2, 2.6 - i * 0.3) * k, Color(col, maxf(0.12, 0.7 - i * 0.13)), true, -1.0, true)

## A target on a radar.
static func target(ci: CanvasItem, p: Vector2, col: Color, k := 1.0, on := false) -> void:
	var s := 7.2 * k; ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), col)
	if on: ci.draw_arc(p, 14.0 * k, 0, TAU, 32, ON, 2.0 * k, true)

## A length to compare with: 100, 200, 500 m or 1, 2 km, whatever comes near 130 px. p = left end.
static func scale_bar(ci: CanvasItem, p: Vector2, px_per_m: float, k := 1.0) -> void:
	var m := 50.0
	for q in [100.0, 200.0, 500.0, 1000.0, 2000.0]: if q * px_per_m <= 175.0 * k: m = q
	var w := m * px_per_m; ci.draw_line(p, p + Vector2(w, 0), M_MARK, 2.0 * k); vline(ci, p.x, p.y - 6 * k, p.y + 6 * k, M_MARK, 2 * k); vline(ci, p.x + w, p.y - 6 * k, p.y + 6 * k, M_MARK, 2 * k)
	text(ci, p + Vector2(w + 12 * k, 6 * k), "%d m" % int(m) if m < 1000.0 else "%d km" % int(m / 1000.0), int(17 * k), DIM)

## The name plate of a second window, top left in it, and the hairline round it.
static func inset(ci: CanvasItem, r: Rect2, title: String, k := 1.0) -> void:
	var w := width(title, int(18 * k)) + 24 * k; ci.draw_rect(Rect2(r.position, Vector2(w, 30 * k)), BG); label(ci, Rect2(r.position.x + 12 * k, r.position.y, w - 12 * k, 30 * k), title, int(18 * k), DIM)
	ci.draw_rect(r, LINE, false, HAIR)

## Side view of a final approach: miles to the runway along the bottom, the 3 degree beam, and each plane at its true height.
## planes: [{call, nm, ft, line ("142 kt"), type, col, on}], nearest first. Draws the still part; put the planes' labels with KitLabels at final_at().
static func final_view(ci: CanvasItem, r: Rect2, title: String, miles := 10, k := 1.0) -> void:
	label(ci, Rect2(r.position.x + 20 * k, r.position.y + 8 * k, r.size.x * 0.6, 28 * k), title, int(18 * k), DIM)
	var a := final_at(r, 0.0, 0.0, miles, k); var b := final_at(r, float(miles), 0.0, miles, k); ci.draw_line(a, b, M_RWY_EDGE, 2.0 * k)
	for i in miles + 1:
		var x := lerpf(a.x, b.x, float(i) / miles); vline(ci, x, a.y - (12 if i % 2 == 0 else 6) * k, a.y, M_MARK, 1.5 * k)
		if i % 2 == 0: label(ci, Rect2(x - 20 * k, a.y + 8 * k, 40 * k, 26 * k), str(i), int(18 * k), DIM, CENTER)
	ci.draw_line(a, final_at(r, float(miles), miles * 318.4, miles, k), M_MARK.darkened(0.55), 1.5 * k, true)
static func final_at(r: Rect2, nm: float, ft: float, miles := 10, k := 1.0) -> Vector2:
	var y := r.end.y - 100 * k; return Vector2(r.position.x + 40 * k + (r.size.x - 64 * k) * nm / miles, y - (y - r.position.y - 62 * k) * ft / (miles * 318.4))

static var _shapes := {}
## Outline of a type in metres, nose towards -y, origin at the main gear.
static func shape(type: String) -> PackedVector2Array:
	if _shapes.has(type): return _shapes[type]
	var t := AircraftTypes.get_type(type); var f: float = t.fus_d * 0.62; var n: float = t.nose; var l: float = t.len; var tl: float = l - n; var h: float = t.span * 0.5; var straight: bool = t.eng in ["prop", "piston"]
	var sweep: float = 0.0 if straight else h * 0.50; var root: float = l * (0.13 if straight else 0.21); var tip: float = root * (0.62 if straight else 0.27); var w0: float = -root * (0.62 if straight else 0.80); var th := h * 0.37; var ts: float = 0.02 * l if straight else th * 0.46
	var r: Array[Vector2] = [Vector2(0, -n), Vector2(f * 0.45, -n + f * 0.28), Vector2(f * 0.82, -n + f * 1.0), Vector2(f, -n + f * 2.2)]
	var lead := func(u: float) -> float: return w0 + sweep * u # the front edge of the wing, u = 0 at the root .. 1 at the tip
	r.append(Vector2(f, w0))
	var pods: Array = [0.32] if t.engines == 2 and t.eng != "jet_tail" else [0.30, 0.58] if t.engines == 4 else []; var pr: float = maxf(f * 0.36, l * 0.019)
	for u in pods: var x: float = maxf(h * u, f + pr * 1.6); var y: float = lead.call(x / h); r.append_array([Vector2(x - pr, y - 0.2), Vector2(x - pr, y - pr * 1.9), Vector2(x - pr * 0.6, y - pr * 2.5), Vector2(x + pr * 0.6, y - pr * 2.5), Vector2(x + pr, y - pr * 1.9), Vector2(x + pr, y)])
	r.append_array([Vector2(h * 0.985, lead.call(0.985)), Vector2(h, lead.call(1.0) + tip * 0.45), Vector2(h, lead.call(1.0) + tip), Vector2(h * 0.36, maxf(w0 + root * 1.04, lead.call(0.36) + root * 0.62)), Vector2(f, w0 + root * 1.12)])
	if t.eng == "jet_tail": var ey: float = tl - l * 0.34; r.append_array([Vector2(f, ey), Vector2(f + pr * 2.3, ey), Vector2(f + pr * 2.3, ey + l * 0.12), Vector2(f, ey + l * 0.13)])
	r.append_array([Vector2(f * 0.86, tl - l * 0.20), Vector2(f * 0.55, tl - l * 0.115), Vector2(th, tl - l * 0.115 + ts), Vector2(th, tl - l * 0.115 + ts + l * 0.045), Vector2(f * 0.32, tl - l * 0.028), Vector2(0, tl)])
	var o := PackedVector2Array(r)
	for i in range(r.size() - 2, 0, -1): o.append(Vector2(-r[i].x, r[i].y))
	_shapes[type] = o
	return o

## A plane as a true silhouette. deg = where the nose points on the screen (0 = up), px = its length in pixels.
static func plane(ci: CanvasItem, c: Vector2, deg: float, col: Color, px := 40.0, type := "A320", edge := Color.TRANSPARENT) -> void:
	var t := AircraftTypes.get_type(type); var s: float = px / float(t.len); var mid: float = float(t.len) * 0.5 - float(t.nose)
	var pts := Transform2D(deg_to_rad(deg), Vector2(s, s), 0.0, c) * (Transform2D(0.0, Vector2(0, -mid)) * shape(type))
	if edge.a > 0.0: var o := pts.duplicate(); o.append(o[0]); ci.draw_polyline(o, edge, maxf(3.0, px * 0.12), true)
	ci.draw_colored_polygon(pts, col)

## Length in pixels for a small sign of a plane on a map: big ones look bigger, small ones stay readable.
static func plane_px(type: String, base := 40.0) -> float:
	return base * [0.62, 0.62, 0.86, 1.0, 1.25][clampi(int(AircraftTypes.get_type(type).size), 0, 4)]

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

## With seconds, as the top lines show it: "17:13:24"
static func clock_s() -> String:
	return "%s:%02d" % [clock(), int(fposmod(Sim.hour * 3600.0, 60.0))]

static func thousands(v: int) -> String: return "%d,%03d" % [v / 1000, v % 1000] if v >= 1000 else str(v)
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
		"STUCK": return "Cannot move, needs a way out"
		"VECTOR": return "Wants a heading to fly"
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
		var r := Rect2(Vector2.ZERO, size); var lit := on or kind == PRIMARY; var edge := UiKit.LINE2
		var bg := UiKit.mix(UiKit.UP2, UiKit.UP3, _h); var fg := UiKit.TEXT; var down := button_pressed or get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
		if kind == PRIMARY: bg = UiKit.TEXT.lerp(UiKit.ON, _h); fg = UiKit.ON_INK; edge = bg
		elif on: bg = UiKit.UP3; fg = UiKit.ON; edge = UiKit.FAINT
		elif kind == DANGER: fg = UiKit.mix(UiKit.BAD, UiKit.WAIT_INK, _h); bg = UiKit.mix(UiKit.UP2, UiKit.BAD, _h)
		elif kind in [GHOST, TAB]: bg = Color(UiKit.UP2, _h); fg = UiKit.mix(UiKit.DIM, UiKit.TEXT, _h); edge = Color(edge, _h)
		if down and not disabled: bg = bg.darkened(0.25)
		if disabled: bg = Color(UiKit.UP, 0.0 if kind in [GHOST, TAB] else 1.0); fg = UiKit.FAINT; lit = false; edge = Color(UiKit.LINE, bg.a)
		UiKit.box(self, r, bg, 3, edge, 2 if fs >= 18 else 1)
		if on and not disabled: draw_rect(Rect2(2, r.size.y - 5.0, r.size.x - 4, 4.0), accent if accent != UiKit.ACCENT else UiKit.ON)
		var pad := minf(fs * 0.6, r.size.x * 0.1); var ns := mini(int(fs * 0.8), note_fs) if note_fs > 0 else int(fs * 0.8)
		var ir := r.grow_individual(-pad, 0, -pad, 0)
		if key != "":
			var cs := fs * 1.35; var kw := maxf(cs, UiKit.width(key, int(fs * 0.78), false, true) + fs * 0.6)
			var kr := Rect2(r.end.x - kw - fs * 0.45, r.size.y * 0.5 - cs * 0.5, kw, cs)
			UiKit.box(self, kr, Color(fg, 0.10), 4)
			UiKit.label(self, kr, key, int(fs * 0.78), Color(fg, 0.75), UiKit.CENTER, false, true)
			ir.size.x -= kw + fs * 0.2
		if closable:
			UiKit.cross(self, Vector2(r.end.x - fs * 0.85, r.size.y * 0.5), fs * 0.24, Color(fg, 0.6 + 0.4 * _h), maxf(1.5, fs * 0.09)); ir.size.x -= fs * 0.9
		if note != "":
			var lh := minf(fs * 1.2, (r.size.y - 3.0) * 0.56); var nh := minf(ns * 1.2, (r.size.y - 3.0) * 0.44); var ty := (r.size.y - lh - nh) * 0.5
			UiKit.label(self, Rect2(ir.position.x, ty, ir.size.x, lh), text, fs, fg, align, bold or lit)
			UiKit.label(self, Rect2(ir.position.x, ty + lh, ir.size.x, nh), note, ns, UiKit.FAINT if disabled else Color(fg, 0.7) if lit else UiKit.DIM, align)
		else: UiKit.label(self, ir, text, fs, fg, align, bold or lit)
		if deco.is_valid(): deco.call(self)
		if badge > 0:
			var bc := Vector2(r.end.x - fs * 0.68, r.position.y + fs * 0.68); draw_circle(bc, fs * 0.56, UiKit.WARN, true, -1.0, true)
			UiKit.label(self, Rect2(bc - Vector2.ONE * fs * 0.55, Vector2.ONE * fs * 1.1), str(badge), int(fs * 0.76), UiKit.WAIT_INK, UiKit.CENTER, true)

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

## The key row at the bottom of a screen: at most five keys. options: [{id, text}]. One of them may be on (`on`), others can light on their own (light()).
##   var keys := UiKit.Keys.new([{"id": "mine", "text": "Mine"}, {"id": "all", "text": "All"}], "mine"); keys.place(self); keys.picked.connect(func(id): ...)
class Keys extends HBoxContainer:
	signal picked(id: String)
	var on := "":
		set(v): on = v; _mark()
	var k := 1.0
	var radio := true                    ## picking a key also puts it on
	var _lit := {}
	func _init(options := [], start := "", scale_k := 1.0) -> void:
		k = scale_k; add_theme_constant_override("separation", int(6 * k)); set_keys(options, start)
	## Puts the row at the bottom of a screen.
	func place(on_what: Control) -> Keys:
		on_what.add_child(self); set_anchors_preset(Control.PRESET_BOTTOM_WIDE); offset_left = 12 * k; offset_right = -12 * k; offset_top = -63 * k; offset_bottom = -9 * k; return self
	func set_keys(options: Array, start := "") -> void:
		for c in get_children(): remove_child(c); c.queue_free()
		for o in options:
			var b := Btn.new(str(o.text), Btn.NORMAL, int(UiKit.S_KEY * k), Vector2(10, 54 * k)); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.size_flags_stretch_ratio = float(o.get("wide", 1.0)); b.set_meta("id", str(o.id)); b.tooltip_text = str(o.get("tip", ""))
			b.pressed.connect(_press.bind(str(o.id), o.get("radio", true)))
			add_child(b)
		on = start
	func _press(id: String, stays: bool) -> void:
		if radio and stays: on = id
		picked.emit(id)
	func key(id: String) -> Btn:
		for c in get_children(): if c.get_meta("id") == id: return c
		return null
	## Lights one key on its own (a switch such as "Rain"), whatever else is on.
	func light(id: String, yes: bool) -> void: _lit[id] = yes; _mark()
	func _mark() -> void:
		for c in get_children(): c.on = _lit.get(c.get_meta("id"), c.get_meta("id") == on and on != "")
