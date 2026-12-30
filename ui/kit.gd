class_name UiKit
extends RefCounted
## The one look of every screen ("black glass", SCREENS.md): palette, text sizes, theme, ready parts to draw and a few widgets.
## How to use it, with examples: docs/screens/KIT.md. The map of the airfield is ui/kit_field.gd (KitField).
## Everything is static or an inner class, e.g. UiKit.text(self, Vector2(20, 40), "Hello", 22), UiKit.Btn.new().

# ------------------------------------------------------------------ the palette: the only place with numbers of colour
const BG := Color("060708")          ## black glass
const UP := Color("101214")          ## one step up: a key that is dead, a quiet field
const UP2 := Color("1a1d20")         ## two steps up: a key, a filled blank, the chosen strip
const UP3 := Color("262a2e")         ## under the pointer
const LINE := Color("23272b")        ## the one hairline
const LINE2 := Color("3a4046")       ## scales, marks on maps, tracks of sliders
const TEXT := Color("f3f4f5")
const DIM := Color("9ca1a6")         ## what explains the white
const FAINT := Color("646a70")       ## not in use, numbers of a scale
const ARR := Color("ffcf80")         ## arriving
const DEP := Color("8ec9ff")         ## departing
const WAIT := Color("ff7d3f")        ## waits for you (a filled pill)
const BAD := Color("ff4a3d")         ## danger
const GO := Color("45cf7c")          ## free, good
const ON := Color("f3f4f5")          ## selected, or the key that is on
const ON_INK := Color("000000")      ## text on white
const WAIT_INK := Color("1a0800")    ## text on orange, red, green, sand and blue
# maps
const M_PAVE := Color("212528")      ## taxiways
const M_APRON := Color("15181a")
const M_RWY := Color("353a3f")
const M_RWY_BUSY := Color("4a3a22")  ## somebody is on it
const M_MARK := Color("8b9197")      ## centre line of a runway
const M_THR := Color("c9cdd1")       ## threshold bars, runways on a radar
const M_BUILD := Color("2a2e32")
const M_PARKED := Color("7d848b")    ## planes at the gates, planes that are not ours
const M_NAME := Color("8f959b")      ## letters of taxiways
const M_RING := Color("1b1f22")      ## distance rings
const M_RING_NO := Color("565c62")
const M_WATER := Color("2c4a50")     ## coast and rivers

# names from before the black glass, still used by many screens
const RAISED := UP2
const RAISED2 := UP3
const PRESSED := UP
const ACCENT := ON
const GOOD := GO
const WARN := WAIT
const ALERT := BAD

# ------------------------------------------------------------------ text sizes, in pixels of a station screen (0.45 mm each). Three per screen.
const MM := 0.45                     ## mm per pixel on the desks; a screen with another scale passes k = MM / its own mm per pixel
const S_CLOCK := 62                  ## the time in the status bar
const S_BIG := 54                    ## the plane you talk to
const S_STAT := 38                   ## values in the status bar
const S_CALL := 36                   ## callsigns in strips
const S_SAY := 35                    ## the sentence you are about to say
const S_TITLE := 33                  ## what the screen is for
const S_VALUE := 31                  ## the number at the right of a strip
const S_HEARD := 29                  ## what the pilot said
const S_FACT := 27                   ## the one fact in the top line
const S_KEY := 26                    ## keys, first line of a strip
const S_HEAD := 25                   ## headline of a group
const S_SMALL := 23                  ## second line; nothing on a desk is smaller
const TOP_H := 78.0                  ## height of the top line
const KEYS_H := 104.0                ## height of the key row with the space around it
const STRIP_H := 96.0
const SIDE := 28.0                   ## where text starts, from the edge of the glass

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

## Black glass over the whole control. Call it first in _draw.
static func glass(ci: CanvasItem, size: Vector2) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), BG)

## Top line: what the screen is for, and one fact at the right. `dot` puts a small round light before the fact.
static func top(ci: CanvasItem, w: float, title: String, fact := "", k := 1.0, fact_col := DIM, dot := Color.TRANSPARENT) -> void:
	var fw := minf(width(fact, int(S_FACT * k)), w * 0.6); var r := Rect2(SIDE * k, 0, w - SIDE * 2.0 * k, TOP_H * k)
	label(ci, Rect2(r.position, Vector2(r.size.x - fw - 20.0 * k, r.size.y)), title, int(S_TITLE * k), TEXT, LEFT, true)
	if fact != "": label(ci, Rect2(r.end.x - fw - 1.0, 0, fw + 2.0, r.size.y), fact, int(S_FACT * k), fact_col, RIGHT)
	if dot.a > 0.0: ci.draw_circle(Vector2(r.end.x - fw - 17.0 * k, r.size.y * 0.5 + 1.0), 6.0 * k, dot, true, -1.0, true)

## Headline of a group: "27R" white and bold, "landing" beside it, the state at the right. y = top; takes 44 * k.
static func headline(ci: CanvasItem, y: float, w: float, strong: String, word := "", state := "", state_col := DIM, k := 1.0, x := SIDE) -> void:
	var s := int(S_HEAD * k); var r := Rect2(x * k, y, w - x * 2.0 * k, 44.0 * k); var sw := width(strong, s, true) + (9.0 * k if strong != "" else 0.0)
	var tw := minf(width(state, s), r.size.x * 0.6)
	if strong != "": label(ci, r, strong, s, TEXT, LEFT, true)
	label(ci, Rect2(r.position.x + sw, y, r.size.x - sw - tw - 14.0 * k, r.size.y), word, s, DIM)
	if state != "": label(ci, Rect2(r.end.x - tw - 1.0, y, tw + 2.0, r.size.y), state, s, state_col, RIGHT)

enum { KEY_OFF, KEY_ON, KEY_DEAD, KEY_WAIT, KEY_BAD, KEY_HOT, KEY_DOWN }
## A key, drawn. For keys that work by themselves use Keys or Btn.
static func key(ci: CanvasItem, r: Rect2, t: String, state := KEY_OFF, k := 1.0, size := S_KEY) -> void:
	var bg: Color = [UP2, ON, UP, WAIT, BAD, UP3, UP][state]; var fg := FAINT if state == KEY_DEAD else ink(bg); var strong := state in [KEY_ON, KEY_WAIT, KEY_BAD]
	box(ci, r, bg, int(12 * k))
	if state in [KEY_OFF, KEY_HOT]: ci.draw_line(r.position + Vector2(12 * k, 0.5), Vector2(r.end.x - 12 * k, r.position.y + 0.5), Color(1, 1, 1, 0.08), 1.0)
	label(ci, r.grow_individual(-8 * k, 0, -8 * k, 0), t, int(size * k), fg, CENTER, strong)

## An orange pill: this waits for you. Its right edge and middle are at `at`; returns its rect. Pass another colour for danger or good.
static func pill(ci: CanvasItem, at: Vector2, t: String, k := 1.0, col := WAIT, size := 28) -> Rect2:
	var s := int(size * k); var w := width(t, s, true) + 32.0 * k; var r := Rect2(at.x - w, at.y - size * 0.96 * k, w, size * 1.92 * k)
	box(ci, r, col, int(10 * k)); label(ci, r, t, s, ink(col), CENTER, true); return r

## One plane in a list. s: call, side ("arr", "dep" or ""), a and b (two short lines), value (bold, right), quiet (grey word at the right, "next"),
## pill (orange, "Ready 1:19"), pill_col, value_col, on (selected), hot (pointer over it), dim (0..1, fades it)
static func strip(ci: CanvasItem, r: Rect2, s: Dictionary, k := 1.0) -> void:
	var a := 1.0 - float(s.get("dim", 0.0)); var on: bool = s.get("on", false); var mid := r.get_center().y; var call_w: float = float(s.get("call_w", 186.0)) * k
	if on: box(ci, r, UP2, int(12 * k), ON, maxi(2, int(3 * k)))
	elif s.get("hot", false): box(ci, r, UP, int(12 * k))
	box(ci, Rect2(r.position.x + 10 * k, r.position.y + 20 * k, 7 * k, r.size.y - 40 * k), fade(side_col(s.get("side", "")), a), int(4 * k))
	label(ci, Rect2(r.position.x + 28 * k, r.position.y, call_w - 10 * k, r.size.y), s.get("call", ""), int(S_CALL * k), fade(TEXT, a), LEFT, true)
	var x := r.position.x + 28 * k + call_w; var e := r.end.x - 14 * k
	if s.get("pill", "") != "": e = pill(ci, Vector2(e, mid), s.pill, k, s.get("pill_col", WAIT)).position.x - 12 * k
	elif s.get("value", "") != "": var vw := width(s.value, int(S_VALUE * k), true); label(ci, Rect2(e - vw - 1, r.position.y, vw + 2, r.size.y), s.value, int(S_VALUE * k), fade(s.get("value_col", TEXT), a), RIGHT, true); e -= vw + 12 * k
	elif s.get("quiet", "") != "": var qw := width(s.quiet, int(S_VALUE * 0.9 * k)); label(ci, Rect2(e - qw - 1, r.position.y, qw + 2, r.size.y), s.quiet, int(S_VALUE * 0.9 * k), fade(DIM, a), RIGHT); e -= qw + 12 * k
	var one: bool = s.get("b", "") == ""
	label(ci, Rect2(x, mid - (17 if one else 33) * k, e - x, 34 * k), s.get("a", ""), int(S_KEY * k), fade(TEXT, a))
	if not one: label(ci, Rect2(x, mid + 1 * k, e - x, 30 * k), s.b, int(S_SMALL * k), fade(DIM, a))

static func side_col(side: Variant) -> Color:
	return side if side is Color else ARR if str(side) == "arr" else DEP if str(side) == "dep" else M_PARKED

## A blank in a sentence: filled = dark grey, still open = orange. p = left end of the baseline. Returns its rect.
static func blank(ci: CanvasItem, p: Vector2, t: String, state := KEY_OFF, size := S_SAY, k := 1.0) -> Rect2:
	var s := int(size * k); var w := width(t, s, true) + 28.0 * k; var r := Rect2(p.x, p.y - s * 1.02, w, s * 1.4); var bg: Color = [UP2, ON, UP, WAIT, BAD, UP3, UP][state]
	box(ci, r, bg, int(10 * k)); label(ci, r, t, s, FAINT if state == KEY_DEAD else ink(bg), CENTER, true); return r

## A bar that is filled from the left. share 0..1.
static func bar(ci: CanvasItem, r: Rect2, share: float, col := TEXT) -> void:
	var rad := int(minf(r.size.y * 0.5, 8.0)); box(ci, r, UP2, rad)
	var w := r.size.x * clampf(share, 0.0, 1.0)
	if w >= 1.0: box(ci, Rect2(r.position, Vector2(maxf(w, minf(r.size.y, r.size.x)), r.size.y)), col, rad)

## Caption over a large value, for status bars. p = top left; height 100 * k. Returns the width it took.
static func status(ci: CanvasItem, p: Vector2, caption: String, value: String, col := TEXT, k := 1.0, hairline := true) -> float:
	var cs := int(S_SMALL * k); var vs := int(S_STAT * k); var w := maxf(width(caption, cs), width(value, vs, true))
	text(ci, p + Vector2(0, 31 * k), caption, cs, DIM); text(ci, p + Vector2(0, 76 * k), value, vs, col, true)
	if hairline: ci.draw_line(p + Vector2(w + 28 * k, 6 * k), p + Vector2(w + 28 * k, 88 * k), LINE, 2.0)
	return w

## Label beside a plane on a map: the callsign and one short line, on glass so that the map stays readable. Its size: tag_size().
static func tag(ci: CanvasItem, r: Rect2, call_: String, line := "", side: Variant = "", on := false, k := 1.0, a := 1.0) -> void:
	box(ci, r, Color(BG, 0.92 * a), int(9 * k), ON if on else Color.TRANSPARENT, maxi(2, int(3 * k)) if on else 0)
	box(ci, Rect2(r.position + Vector2(9, 9) * k, Vector2(5 * k, r.size.y - 18 * k)), fade(side_col(side), a), int(3 * k))
	var x := r.position.x + 22 * k; var w := r.end.x - x - 6 * k
	label(ci, Rect2(x, r.position.y + (7 if line != "" else 0) * k, w, 27 * k if line != "" else r.size.y), call_, int(S_HEAD * k), fade(TEXT, a), LEFT, true)
	if line != "": label(ci, Rect2(x, r.position.y + 32 * k, w, 24 * k), line, int(20 * k), fade(DIM, a))
static func tag_size(call_: String, line := "", k := 1.0) -> Vector2:
	return Vector2(maxf(width(call_, int(S_HEAD * k), true), width(line, int(20 * k))) + 33 * k, (62 if line != "" else 42) * k)

## Round dots along a line on the screen: the way ahead. Give `walk` a slowly growing number to let them wander forwards.
static func dots(ci: CanvasItem, pts: PackedVector2Array, col := TEXT, k := 1.0, walk := 0.0, gap := 13.0) -> void:
	var g := gap * k; var left := g - fposmod(walk, g); var rad := 2.1 * k; if left >= g: left = 0.0
	for i in pts.size() - 1:
		var a := pts[i]; var l := a.distance_to(pts[i + 1])
		if l < 0.01: continue
		var d := (pts[i + 1] - a) / l; var t := left
		while t <= l: ci.draw_circle(a + d * t, rad, col, true, -1.0, true); t += g
		left = t - l

## The pilot's voice as a row of thin bars. levels 0..1, one bar each 6 px; what has not been heard yet is a dotted line.
static func wave(ci: CanvasItem, r: Rect2, levels: PackedFloat32Array, heard := 1.0, col := DEP, k := 1.0) -> void:
	var n := int(r.size.x / (6.0 * k)); var c := r.get_center().y
	for i in n:
		var x := r.position.x + i * 6.0 * k; var u := float(i) / n
		if u > heard or levels.is_empty(): ci.draw_rect(Rect2(x, c - 1, 3 * k, 2), LINE2)
		else: var h := maxf(3.0, levels[mini(int(u * levels.size()), levels.size() - 1)] * r.size.y); box(ci, Rect2(x, c - h * 0.5, 3 * k, h), col, 1)

## An arrow that shows where the wind blows to. from_deg = the direction it comes from; below 1 knot it is a dot.
static func wind(ci: CanvasItem, c: Vector2, radius: float, from_deg: float, kt: float, k := 1.0) -> void:
	ci.draw_arc(c, radius, 0, TAU, 48, LINE2, 3.0 * k, true)
	if kt < 1.0: ci.draw_circle(c, 5 * k, TEXT, true, -1.0, true); return
	var d := Vector2.UP.rotated(deg_to_rad(from_deg + 180.0)); var l := radius * 0.72; ci.draw_line(c - d * l, c + d * (l - 14 * k), TEXT, 5.0 * k, true); tri(ci, c + d * (l - 11 * k), 12 * k, from_deg + 180.0, TEXT)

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
		var r := Rect2(Vector2.ZERO, size); var rad := int(clampf(fs * 0.46, 5.0, 14.0)); var lit := on or kind == PRIMARY
		var bg := UiKit.mix(UiKit.UP2, UiKit.UP3, _h); var fg := UiKit.TEXT; var down := button_pressed or get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
		if lit: bg = (accent if on else UiKit.ON).darkened(0.06 * _h); fg = UiKit.ink(bg)
		elif kind == DANGER: fg = UiKit.mix(UiKit.BAD, UiKit.WAIT_INK, _h); bg = UiKit.mix(UiKit.UP2, UiKit.BAD, _h)
		elif kind in [GHOST, TAB]: bg = Color(UiKit.UP2, _h); fg = UiKit.mix(UiKit.DIM, UiKit.TEXT, _h)
		if down and not disabled: bg = bg.darkened(0.25)
		if disabled: bg = Color(UiKit.UP, 0.0 if kind in [GHOST, TAB] else 1.0); fg = UiKit.FAINT; lit = false
		if bg.a > 0.0: UiKit.box(self, r, bg, rad)
		if not lit and not disabled and kind in [NORMAL, DANGER]: draw_line(Vector2(rad, 0.5), Vector2(r.size.x - rad, 0.5), Color(1, 1, 1, 0.07), 1.0)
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
		k = scale_k; add_theme_constant_override("separation", int(10 * k)); set_keys(options, start)
	## Puts the row at the bottom of a screen.
	func place(on_what: Control) -> Keys:
		on_what.add_child(self); set_anchors_preset(Control.PRESET_BOTTOM_WIDE); offset_left = 20 * k; offset_right = -20 * k; offset_top = -90 * k; offset_bottom = -20 * k; return self
	func set_keys(options: Array, start := "") -> void:
		for c in get_children(): remove_child(c); c.queue_free()
		for o in options:
			var b := Btn.new(str(o.text), Btn.NORMAL, int(UiKit.S_KEY * k), Vector2(10, 70 * k)); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.size_flags_stretch_ratio = float(o.get("wide", 1.0)); b.set_meta("id", str(o.id)); b.tooltip_text = str(o.get("tip", ""))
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
