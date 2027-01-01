class_name OldKit
extends Control
## What the two old computers of the small tower draw with: 640 x 480 points, blocky letters, flat greys. One picture point is two of the texture, so that it stays sharp on the glass.
## A page writes _paint(); everything is placed from the top left corner. Whatever can be clicked puts itself on a list while it is drawn: hit(rect, what happens).

const W := 640
const H := 480
const FACE := Color("c6c6bd"); const HI := Color("f2f2ea"); const LO := Color("86867d"); const DK := Color("262624"); const BLUE := Color("2c5170"); const PAPER := Color("f6f6ee"); const PRESSED := Color("dedbc8")
const RED := Color("b2401a"); const GREEN := Color("2f6d3c"); const YELLOW := Color("e2c868"); const WATER := Color("9db9c6"); const LAND := Color("a9b68c"); const SOFT := Color("4c4c47"); const FAINT := Color("8d8d85")
static var _fonts := {}
static func font(n: String) -> FontFile:
	if not _fonts.has(n): _fonts[n] = load("res://assets/fonts/old/%s.fnt" % n)
	return _fonts[n]
static func wide(s: String, f := "sans12") -> int: return int(font(f).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font(f).fixed_size).x)

var hits: Array = []                       ## [Rect2, Callable, is it a button]
var mouse := Vector2(-9, -9)
var over := -1                             ## the one under the pointer
var down := -1                             ## and the one that is being pressed
var out_of_place: Array[String] = []       ## text that does not fit: the tests read this
var _again := 0.0

func _init() -> void: texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; mouse_filter = Control.MOUSE_FILTER_STOP; clip_contents = true; focus_mode = Control.FOCUS_NONE
func _draw() -> void: hits.clear(); out_of_place.clear(); draw_set_transform(Vector2.ZERO, 0.0, size / Vector2(W, H)); _paint()
func _paint() -> void: pass
## Old computers draw their page a few times a second and not more.
func _process(d: float) -> void:
	_again -= d
	if _again <= 0.0: _again = 0.2; queue_redraw()

# ------------------------------------------------------------------ letters
## a: l, r or c : what x means. Returns where the text ends.
func text(x: float, y: float, s: String, f := "sans12", c := DK, a := "l") -> int:
	var w := wide(s, f); var px := roundi(x - (w if a == "r" else w / 2 if a == "c" else 0)); var ft := font(f)
	if px < 0 or px + w > W: out_of_place.append(s)
	draw_string(ft, Vector2(px, roundi(y) + ft.get_ascent(ft.fixed_size)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, ft.fixed_size, c); return px + w
## The same, but never wider than w: the end is cut off with two points.
func fit(x: float, y: float, s: String, w: int, f := "sans12", c := DK, a := "l") -> int: return text(x, y, cut(s, w, f), f, c, a)
static func cut(s: String, w: int, f := "sans12") -> String:
	if wide(s, f) <= w: return s
	while s.length() > 1 and wide(s + "..", f) > w: s = s.left(-1)
	return s.strip_edges() + ".."
static func lines(s: String, w: int, f := "sans12") -> Array:
	var o := []
	for part in s.split("\n"):
		var l := ""
		for q in part.split(" "):
			if l != "" and wide(l + " " + q, f) > w: o.append(l); l = q
			else: l = (l + " " + q) if l != "" else q
		o.append(l)
	return o
## Text over several lines. Returns the y below it.
func para(x: float, y: float, s: String, w: int, f := "sans12", c := DK, gap := 17, most := 99) -> float:
	var l := lines(s, w, f); if l.size() > most: l = l.slice(0, most); l[-1] = cut(l[-1] + " ....", w, f)
	for q: String in l: text(x, y, q, f, c); y += gap
	return y

# ------------------------------------------------------------------ boxes
func box(x: float, y: float, w: float, h: float, c: Color, edge := Color.TRANSPARENT) -> void:
	draw_rect(Rect2(x, y, w, h), c)
	if edge.a > 0.0: frame(x, y, w, h, edge)
func frame(x: float, y: float, w: float, h: float, c: Color) -> void: draw_rect(Rect2(x, y, w, 1), c); draw_rect(Rect2(x, y + h - 1, w, 1), c); draw_rect(Rect2(x, y, 1, h), c); draw_rect(Rect2(x + w - 1, y, 1, h), c)
## A plate that stands out, or lies deeper (inn).
func plate(x: float, y: float, w: float, h: float, c := FACE, inn := false) -> void:
	box(x, y, w, h, c); var a := LO if inn else HI; var b := HI if inn else LO
	draw_rect(Rect2(x, y, w, 1), a); draw_rect(Rect2(x, y, 1, h), a); draw_rect(Rect2(x, y + h - 1, w, 1), b); draw_rect(Rect2(x + w - 1, y, 1, h), b)
	if not inn: frame(x - 1, y - 1, w + 2, h + 2, DK)
func line(a: Vector2, b: Vector2, c: Color, w := 1.0) -> void:
	if absf(a.x - b.x) < 0.5: draw_rect(Rect2(a.x, minf(a.y, b.y), w, absf(a.y - b.y) + 1), c)
	elif absf(a.y - b.y) < 0.5: draw_rect(Rect2(minf(a.x, b.x), a.y, absf(a.x - b.x) + 1, w), c)
	else: # steps, the way such a screen draws a slanted line
		var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y)))
		for i in n + 1: var q := a.lerp(b, float(i) / n).round(); draw_rect(Rect2(q, Vector2(w, w)), c)
func poly(p: Array, c: Color, w := 1.0) -> void: for i in p.size() - 1: line(p[i], p[i + 1], c, w)
func dashed(p: Array, c: Color, on := 5, off := 4, w := 1.0) -> void:
	var k := 0.0
	for i in p.size() - 1:
		var a: Vector2 = p[i]; var b: Vector2 = p[i + 1]; var l := a.distance_to(b); var at := 0.0
		while at < l:
			var m := fposmod(k + at, on + off)
			if m < on: var e := minf(at + on - m, l); line(a.lerp(b, at / l).round(), a.lerp(b, maxf(e - 1.0, at) / l).round(), c, w); at = e + 0.01
			else: at += on + off - m + 0.01
		k += l
func ring(c: Vector2, r: float, col: Color) -> void:
	var n := int(maxf(r * 6.3, 12.0)); for i in n: draw_rect(Rect2((c + Vector2.from_angle(TAU * i / n) * r).round(), Vector2.ONE), col)
func fill(p: PackedVector2Array, c: Color, edge := Color.TRANSPARENT) -> void:
	draw_colored_polygon(p, c); if edge.a > 0.0: var q := Array(p); q.append(p[0]); poly(q, edge)
func meter(x: float, y: float, w: float, k: float, c := BLUE, h := 10.0) -> void: plate(x, y, w, h, PAPER, true); box(x + 1, y + 1, maxf(1.0, roundf((w - 2) * clampf(k, 0.0, 1.0))), h - 2, c)

# ------------------------------------------------------------------ what can be clicked
func hit(x: float, y: float, w: float, h: float, f: Callable, button := false) -> int: hits.append([Rect2(x, y, w, h), f, button]); return hits.size() - 1
func button(x: float, y: float, w: float, s: String, f: Callable, main := false, on := true, h := 24.0) -> void:
	var i := hit(x, y, w, h, f, true) if on else -1; var inn := i >= 0 and down == i; plate(x, y, w, h, FACE, inn); var q := 1.0 if inn else 0.0
	if main and on: frame(x - 2, y - 2, w + 4, h + 4, DK)
	text(x + w / 2 + q, y + h / 2 - 8 + q, s, "sans12b" if main else "sans12", DK if on else FAINT, "c")
	if wide(s, "sans12b" if main else "sans12") > w - 6: out_of_place.append(s)
func _at(p: Vector2) -> int:
	for i in range(hits.size() - 1, -1, -1): if hits[i][0].has_point(p): return i
	return -1
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse: mouse = e.position / size * Vector2(W, H); var o := _at(mouse); if o != over: over = o; queue_redraw()
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: down = _at(mouse); queue_redraw()
		else:
			var was := down; down = -1; queue_redraw()
			if was >= 0 and was == _at(mouse): Bus.ui_sound.emit("tap"); (hits[was][1] as Callable).call(); queue_redraw()
		accept_event()
## For tests: clicks the place as a player would.
func click(p: Vector2) -> bool:
	var i := _at(p); if i < 0: return false
	(hits[i][1] as Callable).call(); queue_redraw(); return true
func key(_k: int) -> bool: return false
