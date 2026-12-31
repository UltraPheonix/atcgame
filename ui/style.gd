extends RefCounted
## The look of every screen, all of it in this one file: letters, colours, sizes of words, thickness of lines, and the shape of a row, a button, a blank, a plane and its label.
## Another look is another file with the same names: copy this one, change it, and name it in the line `const Style := preload(...)` at the top of ui/kit.gd. No screen has to change.
## Screens never ask this file for a number of a colour: they draw with UiKit (docs/screens/KIT.md), and the long glass of a desk (panels/work.gd) also with the shapes from here (UiKit.Style).
## Where the parts of the long glass stand is not a matter of look: panels/work_layout.gd.

# ------------------------------------------------------------------ letters: usual, bold, and both with equally wide signs
const FONTS := [preload("res://assets/fonts/B612-Regular.ttf"), preload("res://assets/fonts/B612-Bold.ttf"), preload("res://assets/fonts/B612Mono-Regular.ttf"), preload("res://assets/fonts/B612Mono-Bold.ttf")]

# ------------------------------------------------------------------ colours: the only place with numbers of colour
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

# ------------------------------------------------------------------ sizes of words, in pixels of a station screen (0.45 mm each). Three per screen.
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
# the long glass of a desk
const S_NAME := 42                   ## the plane that is chosen
const S_MAIN := 31                   ## the one key that matters, "Say it"
const S_WANT := 29                   ## what the chosen plane wants
const S_FILL := 26                   ## what stands in a blank
const S_LINE_CALL := 24              ## a plane in one line: who
const S_LINE := 22                   ## its value at the right
const S_LINE_CAP := 20               ## the words between
const S_TITLE_NAME := 25             ## top line: the desk and the time
const S_TITLE_VAL := 24              ## a value in it
const S_TITLE_CAP := 22              ## the word before a value
const S_BUBBLE := 21                 ## what is said, beside the plane
# maps
const S_TAG := 21                    ## the name beside a plane
const S_TAG_LINE := 18               ## the line below it
const S_MAP_END := 20                ## the end of a runway
const S_MAP_USE := 25                ## the end of a runway that is in use
const S_MAP_WAY := 19                ## the letter of a taxiway
const S_MAP_GATE := 17               ## the number of a gate

# ------------------------------------------------------------------ thickness of lines, heights, distances
const TOP_H := 50.0                  ## height of the top line
const BAY_H := 36.0                  ## height of a headline
const KEYS_H := 72.0                 ## a row of choices on the glass (a station has metal keys instead: control_strip.gd)
const STRIP_H := 82.0                ## one row of a grid
const FIELD_H := 58.0                ## one row of a form
const SIDE := 18.0                   ## where text starts, from the edge of the glass
const HAIR := 2.0                    ## thickness of a hairline
const EDGE := 6.0                    ## the edge at the left of a row, in the colour of the plane
const FRAME := 3.0                   ## the white frame round what is chosen
const RADIUS := 3                    ## corners of keys, never rounder than this
const CALL_H := 84.0                 ## long glass: the row of a plane that waits
const LINE_H := 46.0                 ## and of one that does not
const HEAD_H := 92.0                 ## the head of the chosen plane
const WANT_H := 56.0                 ## below it: what it wants
const MAIN_H := 76.0                 ## "Say it", with the air round it
const FILL_H := 66.0                 ## a blank of the form
const PICK_H := 62.0                 ## one thing one can say
const TALK_LINE := 27.0              ## from line to line in the radio log
const BUBBLE_W := 330.0              ## the words beside a plane: how wide, and from line to line
const BUBBLE_LINE := 28.0
const MAP_LABELS := 1.25             ## the labels on the large map of a desk are so much larger
const MAP_PLANE := 28.0              ## a plane on the whole field, in pixels
const MAP_LINE := 1.5                ## edges of the pavement
const MAP_CENTRE := 1.2              ## the yellow line of a taxiway
const MAP_WAY := 2.0                 ## the way ahead of a plane
const MAP_RING := 2.0                ## the ring round the chosen plane

const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

# Functions with the name of one in ui/kit.gd are what that one draws: what goes into them is written there.
# ================================================================== a plane and its label
static func plane(ci: CanvasItem, c: Vector2, deg: float, col: Color, px := 40.0, type := "A320", edge := Color.TRANSPARENT) -> void:
	var t := AircraftTypes.get_type(type); var s: float = px / float(t.len); var mid: float = float(t.len) * 0.5 - float(t.nose)
	var pts := Transform2D(deg_to_rad(deg), Vector2(s, s), 0.0, c) * (Transform2D(0.0, Vector2(0, -mid)) * UiKit.shape(type))
	if edge.a > 0.0: var o := pts.duplicate(); o.append(o[0]); ci.draw_polyline(o, edge, maxf(3.0, px * 0.12), true)
	ci.draw_colored_polygon(pts, col)

## The ring round the chosen plane; r = how far the plane reaches from its middle.
static func ring(ci: CanvasItem, c: Vector2, r: float, k := 1.0) -> void: ci.draw_arc(c, r + 6 * k, 0, TAU, 48, ON, MAP_RING * k, true)

static func target(ci: CanvasItem, p: Vector2, col: Color, k := 1.0, on := false) -> void:
	var s := 7.2 * k; ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), col)
	if on: ci.draw_arc(p, 14.0 * k, 0, TAU, 32, ON, 2.0 * k, true)

static func tag(ci: CanvasItem, r: Rect2, call_: String, line := "", side: Variant = "", on := false, k := 1.0, a := 1.0, line_col := Color.TRANSPARENT) -> void:
	var y := r.position.y + 19 * k; _halo(ci, Vector2(r.position.x + 4 * k, y), call_, int(S_TAG * k), UiKit.fade(line_col if line == "" and line_col.a > 0.0 else (ON if on else TEXT), a), true)
	var i := 0
	for l in line.split("\n", false): y += 20 * k; _halo(ci, Vector2(r.position.x + 4 * k, y), l, int(S_TAG_LINE * k), UiKit.fade(line_col if line_col.a > 0.0 and i == 0 else (side_col(side) if i == 0 else DIM), a), false); i += 1
static func tag_size(call_: String, line := "", k := 1.0) -> Vector2:
	var w := UiKit.width(call_, int(S_TAG * k), true); var n := 0
	for l in line.split("\n", false): w = maxf(w, UiKit.width(l, int(S_TAG_LINE * k))); n += 1
	return Vector2(w + 8 * k, (26 + 20 * n) * k)
static func _halo(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, bold: bool) -> void:
	ci.draw_string_outline(UiKit.font(bold), p, s, LEFT, -1, size, 7, Color(BG, col.a)); UiKit.text(ci, p, s, size, col, bold)

## The thin line from a plane to its label.
static func leader(ci: CanvasItem, a: Vector2, b: Vector2, side: Variant, on := false, k := 1.0, a_ := 1.0) -> void: ci.draw_line(a, b, Color(ON if on else side_col(side), 0.75 * a_), 1.7 * k, true)

## The words of the one who speaks, in a box beside his plane. mine: they are yours. at = the plane.
static func bubble(ci: CanvasItem, r: Rect2, at: Vector2, col: Color, lines: PackedStringArray, mine: bool) -> void:
	var e := at.clamp(r.position, r.end); ci.draw_line(at, e, col, 2.0, true); ci.draw_circle(at, 4.0, col, true, -1.0, true)
	ci.draw_rect(r, Color(UP2, 0.96)); ci.draw_rect(Rect2(r.position, Vector2(4, r.size.y)), col); ci.draw_rect(r, UiKit.fade(col, 0.55), false, 1.5)
	for i in lines.size(): UiKit.text(ci, r.position + Vector2(18, 8 + S_BUBBLE + i * BUBBLE_LINE), lines[i], S_BUBBLE, ON if not mine else TEXT)
static func bubble_size(lines: PackedStringArray) -> Vector2:
	var w := 0.0; for l in lines: w = maxf(w, UiKit.width(l, S_BUBBLE))
	return Vector2(w + 32.0, lines.size() * BUBBLE_LINE + 14.0)

## A part of the long glass that lies over the map: what sets it off from the map. at = the plane it belongs to, INF = none.
static func card(ci: CanvasItem, r: Rect2, at := Vector2.INF, col := ON) -> void:
	if at != Vector2.INF: var e := at.clamp(r.position, r.end); ci.draw_line(at, e, col, 2.0, true); ci.draw_circle(at, 4.0, col, true, -1.0, true)
	ci.draw_rect(r.grow(1.0), LINE2, false, HAIR)

# ================================================================== rows
static func side_col(side: Variant) -> Color:
	return side if side is Color else ARR if str(side) == "arr" else DEP if str(side) == "dep" else CAR if str(side) == "car" else M_PARKED

static func row(ci: CanvasItem, r: Rect2, cells: Array, o := {}, k := 1.0) -> void:
	var a := 1.0 - float(o.get("dim", 0.0)); var on: bool = o.get("on", false)
	if on or o.get("hot", false): ci.draw_rect(r, UP2 if on else UP)
	var x := r.position.x + EDGE * k; var cs := int(S_SMALL * k); var fit := maxf(1.0, r.size.x / float(o.get("fit", r.size.x)))      # fit: the width these cells were measured for; a wider row shares out the rest
	for i in cells.size():
		var c: Dictionary = cells[i]; var w: float = r.end.x - x if i == cells.size() - 1 else float(c.get("w", 100.0)) * k * fit; var q := Rect2(x + 12.0 * k, r.position.y, w - 20.0 * k, r.size.y); var y := r.position.y + r.size.y * 0.5 - 32.0 * k
		var wait: bool = c.get("wait", false); var bad: bool = c.get("bad", false); var cap := str(c.get("cap", "")); var val := str(c.get("val", "")); var vc: Color = WAIT if wait else BAD if bad else c.get("col", ON if c.get("head", false) else TEXT)
		if wait or bad: ci.draw_rect(Rect2(x, r.position.y, w, r.size.y), WAIT_BG if wait else BAD_BG)
		if c.get("head", false):
			UiKit.label(ci, Rect2(q.position.x, y, q.size.x, 36 * k), val, int(S_CALL * k), UiKit.fade(vc, a), LEFT, true); UiKit.label(ci, Rect2(q.position.x, y + 37 * k, q.size.x, 24 * k), cap, cs, UiKit.fade(DIM, a))
		else:
			UiKit.label(ci, Rect2(q.position.x, y, q.size.x, 24 * k), cap, cs, UiKit.fade(DIM, a)); UiKit.label(ci, Rect2(q.position.x, y + 25 * k, q.size.x, 36 * k), val, int(S_VALUE * k), UiKit.fade(vc, a), LEFT, true)
		x += w
		if i < cells.size() - 1: UiKit.vline(ci, x, r.position.y, r.end.y)
	ci.draw_rect(Rect2(r.position, Vector2(EDGE * k, r.size.y)), UiKit.fade(side_col(o.get("side", "")), a)); UiKit.hline(ci, r.position.x, r.end.x, r.end.y)
	if on: ci.draw_rect(r.grow(-FRAME * 0.5 * k), ON, false, FRAME * k)

## A plane in one line: who, a word, and the value at the right. o: side, on (chosen), hot (pointer over it), dim 0..1
static func line(ci: CanvasItem, r: Rect2, call_: String, word: String, value: String, o := {}) -> void:
	var on: bool = o.get("on", false); var a := 1.0 - float(o.get("dim", 0.0)); if on or o.get("hot", false): ci.draw_rect(r, UP2 if on else UP)
	var x := r.position.x + SIDE; var tw := UiKit.width(call_, S_LINE_CALL, true); var vw := UiKit.width(value, S_LINE)
	UiKit.label(ci, Rect2(x, r.position.y, tw + 2.0, r.size.y), call_, S_LINE_CALL, UiKit.fade(ON, a), LEFT, true); x = maxf(x + tw + 16.0, r.position.x + 150.0)
	UiKit.label(ci, Rect2(x, r.position.y, r.end.x - 24.0 - vw - x, r.size.y), word, S_LINE_CAP, UiKit.fade(DIM, a)); UiKit.label(ci, Rect2(r.end.x - 15.0 - vw, r.position.y, vw + 1.0, r.size.y), value, S_LINE, UiKit.fade(TEXT, a), RIGHT)
	ci.draw_rect(Rect2(r.position, Vector2(EDGE, r.size.y)), UiKit.fade(side_col(o.get("side", "")), a)); UiKit.hline(ci, r.position.x, r.end.x, r.end.y)
	if on: ci.draw_rect(r.grow(-FRAME * 0.5), ON, false, FRAME)

static func headline(ci: CanvasItem, y: float, w: float, strong: String, word := "", state := "", state_col := DIM, k := 1.0, x := SIDE) -> void:
	var s := int(S_HEAD * k); var h := BAY_H * k; ci.draw_rect(Rect2(0, y, w, h), UP); UiKit.hline(ci, 0, w, y); UiKit.hline(ci, 0, w, y + h)
	var r := Rect2(x * k, y, w - x * 2.0 * k, h); var sw := UiKit.width(strong, s, true) + (10.0 * k if strong != "" else 0.0); var tw := minf(UiKit.width(state, s), maxf(r.size.x - sw, 0.0))
	if strong != "": UiKit.label(ci, r, strong, s, TEXT, LEFT, true)
	if word != "": UiKit.label(ci, Rect2(r.position.x + sw, y, r.size.x - sw - tw - 14.0 * k, h), word, s, DIM)
	if state != "": UiKit.label(ci, Rect2(r.end.x - tw - 1.0, y, tw + 2.0, h), state, s, state_col, RIGHT)

static func field(ci: CanvasItem, y: float, w: float, caption: String, value: String, o := {}, k := 1.0) -> Array:
	var h := FIELD_H * k; var cw: float = float(o.get("capw", 150.0)) * k; var wait: bool = o.get("wait", false); var out := []
	if wait: ci.draw_rect(Rect2(0, y, w, h), WAIT_BG)
	UiKit.hline(ci, 0, w, y); UiKit.hline(ci, 0, w, y + h); UiKit.vline(ci, cw, y, y + h)
	UiKit.label(ci, Rect2(SIDE * k, y, cw - SIDE * k - 8 * k, h), caption, int(S_KEY * k), WAIT if wait else DIM); var e := w - 10.0 * k; var ch: Array = o.get("choices", [])
	for i in range(ch.size() - 1, -1, -1):
		var t := str(ch[i]); var bw := UiKit.width(t, int(S_HEARD * k)) + 28.0 * k; e -= bw; var r := Rect2(e, y + 8 * k, bw, h - 16 * k); out.push_front(r)
		key(ci, r, t, KEY_ON if o.get("picked", -1) == i else KEY_HOT if o.get("hot", -1) == i else KEY_OFF, k, S_HEARD); e -= 6.0 * k
	UiKit.label(ci, Rect2(cw + 16 * k, y, e - cw - 24 * k, h), value, int(S_VALUE * k), WAIT if wait else o.get("col", ON)); return out

static func pill(ci: CanvasItem, at: Vector2, t: String, k := 1.0, col := WAIT, size := S_VALUE) -> Rect2:
	var s := int(size * k); var w := UiKit.width(t, s, true) + 24.0 * k; var r := Rect2(at.x - w, at.y - size * 0.9 * k, w, size * 1.8 * k)
	ci.draw_rect(r, UP2.lerp(col, 0.12)); UiKit.label(ci, r, t, s, col, CENTER, true); return r

# ================================================================== the plane one talks to, and the answer to it
## Its head: the name, the type below it. more = room at the right that belongs to since().
static func head(ci: CanvasItem, r: Rect2, call_: String, what: String, col: Color, more := 0.0) -> void:
	ci.draw_rect(r, UP); ci.draw_rect(Rect2(r.position, Vector2(EDGE, r.size.y)), col); var x := r.position.x + SIDE; var w := r.size.x - SIDE * 2.0 - more
	UiKit.label(ci, Rect2(x, r.position.y + 10, w, 46), call_, S_NAME, ON, LEFT, true); UiKit.label(ci, Rect2(x, r.position.y + 56, w, 28), what, S_KEY, DIM)
const SINCE_W := 118.0               ## how wide since() is
## At the right of the head: for how long it waits.
static func since(ci: CanvasItem, r: Rect2, t: String) -> void:
	var x := r.end.x - SIDE - SINCE_W; UiKit.label(ci, Rect2(x, r.position.y + 12, SINCE_W, 24), "Waits", S_HEAD, WAIT, RIGHT); UiKit.label(ci, Rect2(x, r.position.y + 38, SINCE_W, 44), t, S_BIG, WAIT, RIGHT, true)
## What it wants, the one line that has to be seen first. hot: it waits for an answer.
static func want(ci: CanvasItem, r: Rect2, word: String, what: String, col: Color, hot := false, bad := false) -> void:
	ci.draw_rect(Rect2(r.position.x + EDGE, r.position.y, r.size.x - EDGE, r.size.y), BAD_BG if bad else WAIT_BG if hot else BG); ci.draw_rect(Rect2(r.position, Vector2(EDGE, r.size.y)), col); UiKit.hline(ci, r.position.x, r.end.x, r.end.y)
	var x := r.position.x + SIDE; var cw := UiKit.width(word, S_KEY); var most := r.size.x * 0.6; UiKit.label(ci, Rect2(x, r.position.y, minf(cw + 2, most), r.size.y), word, S_KEY, DIM if not hot and not bad else TEXT)
	UiKit.label(ci, Rect2(x + minf(cw, most) + 14, r.position.y, r.size.x - SIDE * 2.0 - minf(cw, most) - 14, r.size.y), what, S_WANT, BAD if bad else WAIT if hot else TEXT, LEFT, true)

enum { KEY_OFF, KEY_ON, KEY_DEAD, KEY_WAIT, KEY_BAD, KEY_HOT, KEY_DOWN }
static func key(ci: CanvasItem, r: Rect2, t: String, state := KEY_OFF, k := 1.0, size := S_KEY) -> void:
	var bg: Color = [UP2, UP3, UP, WAIT_BG, BAD_BG, UP3, UP][state]; var fg: Color = [TEXT, ON, FAINT, WAIT, BAD, ON, DIM][state]; var edge: Color = [LINE2, FAINT, LINE, WAIT, BAD, LINE2, LINE2][state]
	UiKit.box(ci, r, bg, RADIUS, edge, maxi(1, int(2 * k)))
	if state == KEY_ON: ci.draw_rect(Rect2(r.position.x + 2 * k, r.end.y - 5 * k, r.size.x - 4 * k, 4 * k), ON)
	UiKit.label(ci, r.grow_individual(-8 * k, 0, -8 * k, 0), t, int(size * k), fg, CENTER)

## One thing one can say. o: off (not now), on (part of the call, or what fits best), hot, col (another colour of the words), bad_note
static func choice(ci: CanvasItem, r: Rect2, t: String, note := "", o := {}) -> void:
	var off: bool = o.get("off", false); var on: bool = o.get("on", false); UiKit.box(ci, r, UP if off else UP3 if o.get("hot", false) or on else UP2, RADIUS, LINE if off else ON if on else LINE2, 2)
	var two := note != "" and r.size.y > 50.0; UiKit.label(ci, Rect2(r.position.x + 12, r.position.y + (5 if two else 0), r.size.x - 20, 28 if two else r.size.y), t, S_HEARD, FAINT if off else o.get("col", ON if on else TEXT), LEFT, on)
	if two: UiKit.label(ci, Rect2(r.position.x + 12, r.position.y + 31, r.size.x - 20, 20), note, S_SMALL, FAINT if off else BAD if o.get("bad_note", false) else DIM)

## The order that is being filled in, among the others of the same call (key()).
static func open_order(ci: CanvasItem, r: Rect2, t: String) -> void: UiKit.box(ci, r, UP3, RADIUS, ON, 2); UiKit.label(ci, r, t, S_HEARD, ON, CENTER, true)

## A blank of the form. o: has (filled), here (open now), hot, k (how much lower than usual, 0.76 to 1), hint (what to do while it is empty)
static func fill(ci: CanvasItem, r: Rect2, word: String, value: String, o := {}) -> void:
	var here: bool = o.get("here", false); var has: bool = o.get("has", false); var k: float = o.get("k", 1.0); var x := r.position.x + SIDE; var y := r.position.y
	if here or o.get("hot", false): ci.draw_rect(r, UP3 if here else UP)
	elif not has: ci.draw_rect(r, UP2)
	UiKit.label(ci, Rect2(x, y + 6 * k, r.size.x - 30, 24 * k), word, int(S_SMALL * maxf(k, 0.9)), DIM if not here else TEXT)
	UiKit.label(ci, Rect2(x, y + 29 * k, r.size.x - 30, 32 * k), value if has or here else "?", int(S_FILL * k), ON if has or here else TEXT, LEFT, true)
	if not has and not here: UiKit.label(ci, Rect2(x + 26, y + 29 * k, r.size.x - 60, 32 * k), o.get("hint", ""), S_SMALL, DIM)
	UiKit.hline(ci, r.position.x, r.end.x, r.end.y)
static func fill_frame(ci: CanvasItem, r: Rect2) -> void: ci.draw_rect(r.grow(-2), ON, false, 2.5)
## The ground of the choices that hang on the open blank
static func fill_ground(ci: CanvasItem, r: Rect2) -> void: ci.draw_rect(r, UP); ci.draw_rect(Rect2(r.position, Vector2(5, r.size.y)), ON); UiKit.hline(ci, r.position.x, r.end.x, r.end.y)

static func blank(ci: CanvasItem, p: Vector2, t: String, state := KEY_OFF, size := S_SAY, k := 1.0) -> Rect2:
	var s := int(size * k); var w := UiKit.width(t, s); var c: Color = [TEXT, ON, FAINT, WAIT, BAD, ON, DIM][state]; UiKit.text(ci, p, t, s, c)
	ci.draw_rect(Rect2(p.x, p.y + 5 * k, w, 2 * k), c if state in [KEY_WAIT, KEY_BAD, KEY_ON, KEY_HOT] else LINE2); return Rect2(p.x - 4 * k, p.y - s * 1.0, w + 8 * k, s * 1.4)

## A word of the sentence that is still open. here: its blank is the one being filled in.
static func open_word(ci: CanvasItem, r: Rect2, p: Vector2, t: String, here: bool) -> void:
	ci.draw_rect(r, UP3); ci.draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), ON if here else DIM); UiKit.text(ci, p, t, S_SAY, ON)

enum { MAIN_READY, MAIN_NOT_YET, MAIN_SAYS }
## The one key that matters: MAIN_READY white, a touch does it; MAIN_NOT_YET quiet, the note says what is missing; MAIN_SAYS only a word to the player.
static func main_key(ci: CanvasItem, r: Rect2, t: String, state := MAIN_READY, note := "", hot := false, size := S_MAIN) -> void:
	if state == MAIN_SAYS: UiKit.box(ci, r, UP2, RADIUS, LINE2, 2); UiKit.label(ci, r, t, S_HEARD, TEXT, CENTER); return
	var ready := state == MAIN_READY; if ready: UiKit.box(ci, r, ON if not hot else TEXT, RADIUS)
	else: UiKit.box(ci, r, UP if not hot else UP2, RADIUS, LINE2, 2)
	if ready and note == "": UiKit.label(ci, r, t, size, ON_INK, CENTER, true); return
	UiKit.label(ci, Rect2(r.position.x + 22, r.position.y, 110, r.size.y), t, size, ON_INK if ready else FAINT, LEFT, true); UiKit.label(ci, Rect2(r.position.x + 146, r.position.y, r.size.x - 164, r.size.y), note, S_KEY, ON_INK if ready else TEXT, RIGHT)

## What was said on the radio, one message. y = top; returns where the next one begins. col = the edge, now: it is the latest one
static func said(ci: CanvasItem, x: float, y: float, lines: PackedStringArray, col: Color, now: bool) -> float:
	ci.draw_rect(Rect2(x, y + 4, 4, lines.size() * TALK_LINE - 4), col)
	for t in lines: UiKit.text(ci, Vector2(x + 16, y + 21), t, S_FACT, TEXT if now else DIM); y += TALK_LINE
	return y + 5.0

# ================================================================== the top line of the long glass, and a status bar
static func title_ground(ci: CanvasItem, r: Rect2, hot: bool) -> void: ci.draw_rect(r, UP if not hot else UP2); UiKit.hline(ci, r.position.x, r.end.x, r.end.y - 1)
## The one warning. Its words end at `end`; more = how many others there are.
static func warning(ci: CanvasItem, end: float, h: float, t: String, more: String, bad: bool) -> void:
	var w := UiKit.width(t, S_TITLE_VAL, true) + UiKit.width(more, S_TITLE_CAP) + 36.0; var r := Rect2(end - w, 0, w, h - 2); ci.draw_rect(r, BAD_BG if bad else UP3); ci.draw_rect(Rect2(r.position, Vector2(EDGE, r.size.y)), BAD if bad else TEXT)
	UiKit.label(ci, Rect2(r.position.x + 20, 0, w, h), t, S_TITLE_VAL, BAD if bad else TEXT, LEFT, true); if more != "": UiKit.label(ci, Rect2(r.end.x - 14 - UiKit.width(more, S_TITLE_CAP), 0, 200, h), more, S_TITLE_CAP, DIM)

static func bar(ci: CanvasItem, r: Rect2, share: float, col := TEXT) -> void:
	ci.draw_rect(r, UP3); ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(share, 0.0, 1.0), r.size.y)), col)

static func status(ci: CanvasItem, p: Vector2, caption: String, value: String, col := ON, k := 1.0, hairline := true, more := "", vsize := S_STAT) -> float:
	var cs := int(S_FACT * k); var vs := int(vsize * k); var ms := int(24 * k); var vw := UiKit.width(value, vs, true); var w := maxf(UiKit.width(caption, cs), vw + (UiKit.width(more, ms) + 10 * k if more != "" else 0.0))
	UiKit.text(ci, p + Vector2(0, 30 * k), caption, cs, DIM); UiKit.text(ci, p + Vector2(0, 74 * k), value, vs, col, true)
	if more != "": UiKit.text(ci, p + Vector2(vw + 10 * k, 74 * k), more, ms, DIM)
	if hairline: UiKit.vline(ci, p.x + w + 26 * k, p.y - 14 * k, p.y + 110 * k)
	return w
