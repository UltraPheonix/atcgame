extends RefCounted
## The look of every screen, all of it in this one file: letters, colours, sizes of words, thickness of lines, and the shape of a row, a button, a blank, a plane and its label.
## Another look is another file with the same names: copy this one, change it, and name it in the line `const Style := preload(...)` at the top of ui/kit.gd. No screen has to change.
## Screens never ask this file for a number of a colour: they draw with UiKit (docs/screens/KIT.md), and the two glasses of a desk (panels/work.gd, panels/talk_page.gd) also with the shapes from here (UiKit.Style).

# ------------------------------------------------------------------ letters: usual, bold, and both with equally wide signs
const FONTS := [preload("res://assets/fonts/B612-Regular.ttf"), preload("res://assets/fonts/B612-Bold.ttf"), preload("res://assets/fonts/B612Mono-Regular.ttf"), preload("res://assets/fonts/B612Mono-Bold.ttf")]

# ------------------------------------------------------------------ colours: the only place with numbers of colour
const BG := Color("0c0f10")          ## the glass
const UP := Color("14191b")          ## one step up: top line, headline of a group
const UP2 := Color("1c2326")         ## two steps up: a choice on the glass, the chosen row
const UP3 := Color("2a3236")         ## under the pointer, or on
const LINE := Color("2a3236")        ## the hairline between cells, 2 px
const LINE2 := Color("46515a")       ## edge of a choice, scales, tracks
const TEXT := Color("dde2e4")
const DIM := Color("98a1a7")         ## captions: what explains the value
const FAINT := Color("69737a")       ## not in use, times, numbers of a scale
const ARR := Color("d9bf85")         ## arriving
const DEP := Color("8fb8d8")         ## departing
const CAR := Color("c9a1e0")         ## vehicles on the field
const WAIT := Color("f08c3e")        ## needs you
const WAIT_BG := Color("2e2117")     ## ground of a cell that needs you
const BAD := Color("ef5145")         ## danger
const BAD_BG := Color("351715")
const GO := Color("7dbb8c")          ## free, good
const ON := Color("ffffff")          ## selected, callsigns, the title
const ON_INK := Color("0a0c0d")      ## text on white
const WAIT_INK := Color("1a0c02")    ## text on orange, red, green, sand and blue
# maps
const M_GROUND := Color("050707")   ## the grass: the darkest of all, so that everything else stands on it
const M_HOLD := Color("c9483e")     ## the bar where a plane must wait before a runway
const M_PAVE := Color("191e21")      ## taxiways and aprons
const M_EDGE := Color("454f56")      ## their edges
const M_APRON := Color("171b1e")
const M_LINE := Color("4d4a35")      ## yellow centre line of a taxiway
const M_RWY := Color("22282b")
const M_RWY_EDGE := Color("606b72")
const M_RWY_BUSY := Color("2b2517")  ## somebody is on it (its edge is then ARR)
const M_MARK := Color("7d868c")      ## centre line of a runway, scales
const M_THR := Color("a9b1b5")       ## threshold bars, runways on a radar
const M_BUILD := Color("14181a")
const M_BUILD_EDGE := Color("4a535a")
const M_PARKED := Color("79838a")    ## planes at the gates, planes that are not ours
const M_STAND := Color("57614e")     ## the line a plane parks on
const M_NAME := Color("b5a485")      ## letters of taxiways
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
# the two glasses of a desk: the map and the radio
const S_HEADLINE := 30               ## top line: the desk, the time and the values
const S_HEADCAP := 26                ## in it: the word before a value, the warning
const S_LIST := 25                   ## left edge: headline of a group, what a plane wants
const S_LIST_NAME := 33              ## left edge: who waits
const S_LIST_TIME := 31              ## and for how long
const S_LIST_ROW := 26               ## who comes next
const S_CARD := 29                   ## the card beside the chosen plane: its name
const S_CARD_TIME := 28
const S_CARD_TEXT := 24              ## what it has said, and the first key
const S_CARD_KEY := 23               ## the other keys
const S_SPEAK := 30                  ## foot of the map: what you will say (bold); when it is long S_SPEAK_LONG, then two lines of S_CARD_TEXT
const S_SPEAK_LONG := 26
const S_HEAR := 25                   ## what was said, foot and radio
const S_WHO := 24                    ## who said it
const S_NAME := 38                   ## radio: the chosen plane
const S_NAME_TIME := 32
const S_ROW := 24                    ## radio: a part of the order and its choices
const S_KNOWN := 27                  ## a part that is known already
const S_NOTE := 22
const S_FULL := 28                   ## the sentence in full
const S_MAIN := 32                   ## "Say it"
const S_SECOND := 27                 ## "Clear"
# maps
const S_TAG := 21                    ## the name beside a plane
const S_TAG_LINE := 18               ## the line below it
const S_MAP_END := 20                ## the end of a runway
const S_MAP_USE := 25                ## the end of a runway that is in use
const S_MAP_WAY := 19                ## the letter of a taxiway
const S_MAP_WAY_BIG := 21            ## on the map glass
const S_MAP_RWY := 36                ## the runway in use, beside its end (map glass)
const S_MAP_STATE := 24              ## and below it: free, or who is on it
const S_MAP_NAME := 27               ## the name beside a plane (map glass)
const S_MAP_WORD := 23               ## and what it does
const S_MAP_FAR := 21                ## a plane another desk talks to: only its name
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
const RADIUS := 4                    ## corners of keys, never rounder than this
const SAY_LINE := 36.0               ## from line to line in the sentence
const HEAR_LINE := 31.0              ## and in the conversation
const MAP_LABELS := 1.25             ## the labels on the large map of a desk are so much larger
const MAP_PLANE := 28.0              ## a plane on the whole field, in pixels
const MAP_PLANE_BIG := 44.0          ## and on the map glass of a desk
const MAP_PLANE_FAR := 32.0          ## there: one another desk talks to
const MAP_WAY_BIG := 19.0            ## there a taxiway is at least so wide
const MAP_RWY_BIG := 46.0            ## and a runway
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
	var t := AircraftTypes.get_type(type); var s: float = px / float(t.len); var at := Transform2D(deg_to_rad(deg), Vector2(s, s), 0.0, c); at = at.translated_local(Vector2(0, float(t.nose) - float(t.len) * 0.5))
	if edge.a > 0.0: var o := at * UiKit.shape(type); o.append(o[0]); ci.draw_polyline(o, edge, maxf(3.0, px * 0.12), true)
	ci.draw_mesh(_body(type), null, at, col)
## The silhouette as a mesh: cut into triangles once and not at every drawing
static var _bodies := {}
static func _body(type: String) -> ArrayMesh:
	if _bodies.has(type): return _bodies[type]
	var l: PackedVector2Array = UiKit.shape(type); var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = l; a[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(l)
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); _bodies[type] = m; return m

## The ring round the chosen plane; r = how far the plane reaches from its middle.
static func ring(ci: CanvasItem, c: Vector2, r: float, k := 1.0) -> void: ci.draw_arc(c, r + 6 * k, 0, TAU, 48, ON, MAP_RING * k, true)

static func target(ci: CanvasItem, p: Vector2, col: Color, k := 1.0, on := false) -> void:
	var s := 7.2 * k; ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), col)
	if on: ci.draw_arc(p, 14.0 * k, 0, TAU, 32, ON, 2.0 * k, true)

static func tag(ci: CanvasItem, r: Rect2, call_: String, line := "", side: Variant = "", on := false, k := 1.0, a := 1.0, line_col := Color.TRANSPARENT) -> void:
	var y := r.position.y + 19 * k; _halo(ci, Vector2(r.position.x + 4 * k, y), call_, int(S_TAG * k), UiKit.fade(line_col if line == "" and line_col.a > 0.0 else (ON if on else TEXT), a), true)
	var i := 0
	for l in line.split("\n", false): y += 20 * k; _halo(ci, Vector2(r.position.x + 4 * k, y), l, int(S_TAG_LINE * k), UiKit.fade(line_col if line_col.a > 0.0 and i == 0 else (side_col(side) if i == 0 else DIM), a), false); i += 1
## Labels of the map glass: larger, and a plane of another desk has only its name, small and grey.
static func tag_big(ci: CanvasItem, r: Rect2, call_: String, line: String, col: Color, far := false, on := false) -> void:
	if far: _halo(ci, Vector2(r.position.x + 4, r.position.y + S_MAP_FAR), call_, S_MAP_FAR, TEXT if on else col, false); return
	_halo(ci, Vector2(r.position.x + 4, r.position.y + S_MAP_NAME - 2), call_, S_MAP_NAME, ON, true); var y := r.position.y + S_MAP_NAME + 25; var c := col
	for l in line.split("\n", false): _halo(ci, Vector2(r.position.x + 4, y), l, S_MAP_WORD, c, false); y += 27; c = DIM      # a third line is only a fact
static func tag_big_size(call_: String, line := "", far := false) -> Vector2:
	if far: return Vector2(UiKit.width(call_, S_MAP_FAR) + 8, 27)
	var w := UiKit.width(call_, S_MAP_NAME, true); var n := 0
	for l in line.split("\n", false): w = maxf(w, UiKit.width(l, S_MAP_WORD)); n += 1
	return Vector2(w + 8, 32 + 27 * n + (1 if n > 0 else 0))
static func tag_size(call_: String, line := "", k := 1.0) -> Vector2:
	var w := UiKit.width(call_, int(S_TAG * k), true); var n := 0
	for l in line.split("\n", false): w = maxf(w, UiKit.width(l, int(S_TAG_LINE * k))); n += 1
	return Vector2(w + 8 * k, (26 + 20 * n) * k)
static func _halo(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, bold: bool) -> void:
	ci.draw_string_outline(UiKit.font(bold), p, s, LEFT, -1, size, 7, Color(BG, col.a)); UiKit.text(ci, p, s, size, col, bold)

## The thin line from a plane to its label.
static func leader(ci: CanvasItem, a: Vector2, b: Vector2, side: Variant, on := false, k := 1.0, a_ := 1.0) -> void: ci.draw_line(a, b, Color(ON if on else side_col(side), 0.75 * a_), 1.7 * k, true)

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

# ================================================================== the two glasses of a desk
## Left edge of the map: a plane that waits. o: on (chosen), bad (in trouble), quiet (it does not wait, but something is to be done), col (its colour when quiet), hot
static func waiting(ci: CanvasItem, r: Rect2, name_: String, what: String, time: String, o := {}) -> void:
	var on: bool = o.get("on", false); var bad: bool = o.get("bad", false); var quiet: bool = o.get("quiet", false) and not bad; var g: Color = UP3 if on else BAD_BG if bad else UP if quiet else WAIT_BG; var c: Color = BAD if bad else o.get("col", DIM) if quiet else WAIT
	ci.draw_rect(r, g.lightened(0.05) if o.get("hot", false) and not on else g); ci.draw_rect(Rect2(r.position, Vector2(8, r.size.y)), c); var x := r.position.x + 28.0; var tw := UiKit.width(time, S_LIST_TIME, true)
	UiKit.label(ci, Rect2(x, r.position.y + 11, r.size.x - 46 - tw - 6, 42), name_, S_LIST_NAME, ON, LEFT, true); UiKit.label(ci, Rect2(x, r.position.y + 53, r.size.x - 40, 34), what, S_LIST, TEXT)
	if time != "": UiKit.label(ci, Rect2(r.end.x - 20 - tw, r.position.y + 11, tw + 2, 42), time, S_LIST_TIME, c, RIGHT, true)
	if on: var y := r.position.y + 49.0; ci.draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 0.5, y - 16), Vector2(r.end.x + 16, y), Vector2(r.end.x - 0.5, y + 16)]), g)
## Below them: who comes next, one line. col = the colour of the word at the right
static func next(ci: CanvasItem, r: Rect2, name_: String, word: String, col := DIM, on := false, hot := false) -> void:
	if on or hot: ci.draw_rect(r, UP3 if on else UP)
	var w := UiKit.width(word, S_LIST_ROW); UiKit.label(ci, Rect2(r.position.x + 28, r.position.y, r.size.x - 52 - w, r.size.y), name_, S_LIST_ROW, ON if on else TEXT); UiKit.label(ci, Rect2(r.end.x - 20 - w, r.position.y, w + 2, r.size.y), word, S_LIST_ROW, col, RIGHT)

## The card beside the chosen plane, and the line to it. at = the plane; r0 = the ring round it
static func card(ci: CanvasItem, r: Rect2) -> void: UiKit.box(ci, r, UP2, 5, ON, 3)
static func card_line(ci: CanvasItem, r: Rect2, at: Vector2, r0: float) -> void:
	var e := at.clamp(r.position + Vector2(8, 8), r.end - Vector2(8, 8)); var d := e - at; if d.length() > r0 + 2.0: ci.draw_line(at + d.normalized() * r0, e, ON, 2.0, true)

## A key on the glass. main: white, the one that matters. dead: not now.
static func button(ci: CanvasItem, r: Rect2, t: String, main := false, hot := false, size := S_CARD_KEY, dead := false) -> void:
	UiKit.box(ci, r, UP if dead else (TEXT if hot else ON) if main else UP3 if hot else UP2, RADIUS, Color.TRANSPARENT if main and not dead else LINE if dead else LINE2, 0 if main and not dead else 2)
	UiKit.label(ci, r.grow_individual(-6, 0, -6, 0), t, size, FAINT if dead else ON_INK if main else TEXT, CENTER, main)

## One word that can be chosen in a row of the order. on: chosen. open: the row still waits for a choice. off: not possible now
static func word(ci: CanvasItem, r: Rect2, t: String, on := false, hot := false, open := false, off := false) -> void:
	if on: UiKit.box(ci, r, UP3, RADIUS, ON, 2)
	elif hot: UiKit.box(ci, r, UP2, RADIUS)
	UiKit.label(ci, r, t, S_ROW, FAINT if off else ON if on or hot else TEXT if open else DIM, CENTER, on)
static func word_w(t: String, on := false) -> float: return UiKit.width(t, S_ROW, on) + 26.0
## The caption of a row. open: something has to be chosen here
static func caption(ci: CanvasItem, r: Rect2, t: String, open := false) -> void: UiKit.hline(ci, r.position.x, r.end.x, r.position.y); UiKit.label(ci, r, t, S_ROW, WAIT if open else DIM)

## The end of a runway in use, beside it, and below it what is on it. right: the words end at p (the runway lies to the right of them)
static func runway_end(ci: CanvasItem, p: Vector2, name_: String, state: String, col: Color, right := false) -> void:
	for q in [[name_, S_MAP_RWY, ON, true, 4.0], [state, S_MAP_STATE, col, false, 34.0]]: var x: float = p.x - UiKit.width(q[0], q[1], q[3]) if right else p.x; _halo(ci, Vector2(x, p.y + q[4]), q[0], q[1], q[2], q[3])
## Words on a map, with a dark edge round them
static func words(ci: CanvasItem, p: Vector2, t: String, size: int, col: Color, bold := false) -> void: _halo(ci, p, t, size, col, bold)

enum { KEY_OFF, KEY_ON, KEY_DEAD, KEY_WAIT, KEY_BAD, KEY_HOT, KEY_DOWN }
static func key(ci: CanvasItem, r: Rect2, t: String, state := KEY_OFF, k := 1.0, size := S_KEY) -> void:
	var bg: Color = [UP2, UP3, UP, WAIT_BG, BAD_BG, UP3, UP][state]; var fg: Color = [TEXT, ON, FAINT, WAIT, BAD, ON, DIM][state]; var edge: Color = [LINE2, FAINT, LINE, WAIT, BAD, LINE2, LINE2][state]
	UiKit.box(ci, r, bg, RADIUS, edge, maxi(1, int(2 * k)))
	if state == KEY_ON: ci.draw_rect(Rect2(r.position.x + 2 * k, r.end.y - 5 * k, r.size.x - 4 * k, 4 * k), ON)
	UiKit.label(ci, r.grow_individual(-8 * k, 0, -8 * k, 0), t, int(size * k), fg, CENTER)

static func blank(ci: CanvasItem, p: Vector2, t: String, state := KEY_OFF, size := S_SAY, k := 1.0) -> Rect2:
	var s := int(size * k); var w := UiKit.width(t, s); var c: Color = [TEXT, ON, FAINT, WAIT, BAD, ON, DIM][state]; UiKit.text(ci, p, t, s, c)
	ci.draw_rect(Rect2(p.x, p.y + 5 * k, w, 2 * k), c if state in [KEY_WAIT, KEY_BAD, KEY_ON, KEY_HOT] else LINE2); return Rect2(p.x - 4 * k, p.y - s * 1.0, w + 8 * k, s * 1.4)

static func bar(ci: CanvasItem, r: Rect2, share: float, col := TEXT) -> void:
	ci.draw_rect(r, UP3); ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(share, 0.0, 1.0), r.size.y)), col)

static func status(ci: CanvasItem, p: Vector2, caption: String, value: String, col := ON, k := 1.0, hairline := true, more := "", vsize := S_STAT) -> float:
	var cs := int(S_FACT * k); var vs := int(vsize * k); var ms := int(24 * k); var vw := UiKit.width(value, vs, true); var w := maxf(UiKit.width(caption, cs), vw + (UiKit.width(more, ms) + 10 * k if more != "" else 0.0))
	UiKit.text(ci, p + Vector2(0, 30 * k), caption, cs, DIM); UiKit.text(ci, p + Vector2(0, 74 * k), value, vs, col, true)
	if more != "": UiKit.text(ci, p + Vector2(vw + 10 * k, 74 * k), more, ms, DIM)
	if hairline: UiKit.vline(ci, p.x + w + 26 * k, p.y - 14 * k, p.y + 110 * k)
	return w
