extends Control
## One part of the command touchscreen. An area draws itself and, while drawing, lists what can be touched: the picture and the touch
## targets can never disagree. It only draws again when something changed.

const WELL := Color("040b11")
const SURF := Color("10202c")
const KEY := Color("1a2f3f")
const KEY_HI := Color("234055")
const EDGE := Color("3a5a70")
const SOFT := Color("b7cbd6")            ## second voice: notes and captions, still easy to read
const GO := Color("1f7591")
const GO_HI := Color("2788a8")
const MINE := Color("154a5c")            ## a blank the player filled in
const GIVEN := Color("1b2f3d")           ## a blank the computer filled in

var panel: Control                       ## panels/command.gd
var brain: Node
var targets: Array = []                  ## [{id, r: Rect2, do: Callable, drag: Callable}]
var hot := ""
var held := ""
var _pulse := {}                         ## target id -> seconds left of the flash after a touch

func _init() -> void: mouse_filter = Control.MOUSE_FILTER_STOP; clip_contents = true; set_process(false)
func _ready() -> void: mouse_exited.connect(func(): if hot != "": hot = ""; queue_redraw())
func _draw() -> void:
	targets.clear()
	if brain != null: paint()
func paint() -> void: pass

## Declares a touch target. do runs on the press (a touchscreen answers at once), drag(pos, done) while the finger stays down.
func target(id: String, r: Rect2, do := Callable(), drag := Callable()) -> void:
	if auditing:
		if not Rect2(Vector2(-3, -3), size + Vector2(6, 6)).encloses(r): audit.append("%s: key %s lies outside" % [name, id])
		if minf(r.size.x, r.size.y) < 38.0 and not id.begins_with("word_"): audit.append("%s: key %s is too small for a finger (%s)" % [name, id, r.size])
		for t in targets: if t.r.grow(-3).intersects(r.grow(-3)) and not id.begins_with("word_"): audit.append("%s: keys %s and %s overlap" % [name, t.id, id])
	targets.append({"id": id, "r": r, "do": do, "drag": drag})

func find(id: String) -> Dictionary:
	for t in targets: if t.id == id: return t
	return {}

func _at(p: Vector2) -> Dictionary:
	for i in range(targets.size() - 1, -1, -1): if targets[i].r.has_point(p): return targets[i]
	return {}

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var t := _at(e.position); var h: String = t.get("id", "")
		if h != hot: hot = h; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW; queue_redraw()
		if held != "": var g := find(held); if not g.is_empty() and g.drag.is_valid(): g.drag.call(e.position, false)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var t := _at(e.position)
			if t.is_empty(): return
			held = t.id; hot = t.id; _pulse[t.id] = 0.16; set_process(true); queue_redraw()
			if brain != null: brain.touches += 1
			if t.drag.is_valid(): UiKit.click("click"); t.drag.call(e.position, false)
			elif t.do.is_valid(): UiKit.click("click"); t.do.call()
		elif held != "":
			var g := find(held); held = ""; queue_redraw()
			if not g.is_empty() and g.drag.is_valid(): g.drag.call(e.position, true)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: wheel(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1, e.position)
	accept_event()

func wheel(_d: int, _p: Vector2) -> void: pass

func _process(d: float) -> void:
	for k in _pulse.keys(): _pulse[k] -= d; if _pulse[k] <= 0.0: _pulse.erase(k)
	queue_redraw()
	if _pulse.is_empty() and not lively(): set_process(false)
## True while something on this area moves by itself.
func lively() -> bool: return false

# ------------------------------------------------------------------ drawing
const SMALLEST := 24                     ## px: below this nobody can read the screen from the chair
static var audit: Array = []             ## tests: texts that had to be cut, and targets that lie badly
static var auditing := false

## One line of text inside a rect, centred on the capitals. It shrinks to the smallest readable size before anything is cut.
func txt(r: Rect2, s: String, fs := 22, col := UiKit.TEXT, align := UiKit.LEFT, bold := false, mono := false) -> void:
	if s == "": return
	var full := s; var f := UiKit.font(bold, mono); var w := f.get_string_size(s, UiKit.LEFT, -1, fs).x
	if w > r.size.x and fs > SMALLEST:
		fs = maxi(SMALLEST, int(fs * r.size.x / w)); w = f.get_string_size(s, UiKit.LEFT, -1, fs).x
		while w > r.size.x and fs > SMALLEST: fs -= 1; w = f.get_string_size(s, UiKit.LEFT, -1, fs).x
	if w > r.size.x + 1.0:
		if auditing: audit.append("%s: cut \"%s\" (%d of %d px)" % [name, s, int(r.size.x), int(w)])
		while w > r.size.x and s.length() > 3: s = s.left(s.length() - 3).strip_edges() + ".."; w = f.get_string_size(s, UiKit.LEFT, -1, fs).x
	if auditing and not Rect2(Vector2(-1, -1), size + Vector2(2, 2)).encloses(Rect2(r.position.x, r.get_center().y - fs * 0.5, minf(w, r.size.x), fs)): audit.append("%s: outside \"%s\"" % [name, s])
	var x := r.position.x + (0.0 if align == UiKit.LEFT else (r.size.x - w) * (0.5 if align == UiKit.CENTER else 1.0))
	draw_string(f, Vector2(x, r.position.y + r.size.y * 0.5 + fs * 0.36), s, UiKit.LEFT, -1, fs, col)
	if UiKit.spy.is_valid(): UiKit.spy.call(self, Vector2(x, r.position.y + r.size.y * 0.5 + fs * 0.36), w, fs, s, full)

func surface(r: Rect2, col := SURF, line := UiKit.LINE, radius := 8) -> void: UiKit.box(self, r, col, radius, line, 1)

## A key with a little depth. o: note, cap (keyboard letter), n (small number), on, kind "" | go | danger | plain | hint, fs, off (reason why not), align, tint
func key(id: String, r: Rect2, label: String, do: Callable, o := {}) -> void:
	var off: bool = o.has("off"); var on: bool = o.get("on", false); var kind: String = o.get("kind", ""); var fs: int = o.get("fs", 28)
	var hover := hot == id and not off; var press: float = 1.0 if held == id and not off else 0.0; var flash: float = clampf(_pulse.get(id, 0.0) / 0.16, 0.0, 1.0)
	var face := KEY_HI if hover else KEY; var line := EDGE; var ink := UiKit.TEXT; var soft := SOFT
	match kind:
		"go": face = GO_HI if hover else GO; line = Color("4db4d3"); ink = Color("f4fcff"); soft = Color("cdeaf4")
		"danger": face = Color("5a2521") if hover else Color("421c1a"); line = Color("8f3b33"); ink = Color("ffdcd6"); soft = Color("e2a79f")
		"plain": face = Color(KEY, 0.55) if hover else Color(KEY, 0.25); line = Color(EDGE, 0.7); ink = SOFT if not hover else UiKit.TEXT
		"hint": line = Color(UiKit.ACCENT, 0.75)
	if on: face = Color("17566b") if not hover else Color("1b6179"); line = UiKit.ACCENT; ink = Color("f0fbff"); soft = Color("bfe3ef")
	if off: face = Color(KEY, 0.22); line = Color(EDGE, 0.35); ink = Color("5b7282"); soft = Color("5b7282")
	if flash > 0.0: face = UiKit.mix(face, Color("3aa6c6"), flash * 0.55)
	var f := r
	if not off and kind != "plain":
		UiKit.box(self, Rect2(r.position + Vector2(0, 4), r.size - Vector2(0, 4)), face.darkened(0.55), 8)
		f = Rect2(r.position + Vector2(0, 3.0 * press), r.size - Vector2(0, 5))
	UiKit.box(self, f, face, 8, line, 2 if on or kind == "hint" else 1)
	if not off and kind != "plain": draw_line(f.position + Vector2(9, 1.5), f.position + Vector2(f.size.x - 9, 1.5), Color(1, 1, 1, 0.07), 1.0)
	if o.has("tint"): UiKit.box(self, Rect2(f.position + Vector2(8, 12), Vector2(5, f.size.y - 24)), o.tint, 2)
	var align: int = o.get("align", UiKit.CENTER); var side := 12.0 if align == UiKit.LEFT else 6.0; var ir := f.grow_individual(-(22.0 if align == UiKit.LEFT or o.has("tint") else side), 0, -side, 0)
	var cap: String = o.get("cap", "") if brain == null or brain.help() != "trainee" else ""
	if cap != "":
		var cr := Rect2(f.end.x - 44, f.position.y + 10, 32, 30) if f.size.y > 74 else Rect2(f.end.x - 42, f.get_center().y - 15, 32, 30)
		UiKit.box(self, cr, Color(0, 0, 0, 0.22), 4, Color(ink, 0.22), 1); txt(cr, cap, 24, Color(ink, 0.62), UiKit.CENTER, false, true); ir.size.x -= 40.0
	if o.has("n"): txt(Rect2(f.position + Vector2(10, 6), Vector2(20, 22)), str(o.n), 24, Color(ink, 0.36), UiKit.LEFT, false, true)
	var note := str(o.off) if off else str(o.get("note", ""))
	if note == "": txt(ir, label, fs, ink, align, o.get("bold", true))
	else:
		var nh := 29.0; var lh := fs * 1.2; var gap := 4.0; var y := f.position.y + (f.size.y - lh - nh - gap) * 0.5
		var nw := f.end.x - ir.position.x - side; var lines := UiKit.wrap(note, nw, SMALLEST) if f.size.y > 93.0 else PackedStringArray([note])
		if lines.size() > 1: lh = fs * 1.05; nh = 27.0; gap = 1.0; y = f.position.y + (f.size.y - lh - nh * 2.0 - gap) * 0.5
		txt(Rect2(ir.position.x, y, ir.size.x, lh), label, fs, ink, align, o.get("bold", true))
		for i in mini(lines.size(), 2): txt(Rect2(ir.position.x, y + lh + gap + i * nh, nw, nh), lines[i], SMALLEST, o.get("note_col", soft), align)
	if not off: target(id, r, do)

## A small arrow head, for paging and stepping
func arrow_key(id: String, r: Rect2, deg: float, do: Callable) -> void:
	key(id, r, "", do, {"kind": "plain"}); UiKit.tri(self, r.get_center() - Vector2(0, 1), 9.0, deg, UiKit.TEXT if hot == id else SOFT)

func dashed(r: Rect2, col: Color, w := 2.0) -> void:
	var a := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4: draw_dashed_line(a[i], a[(i + 1) % 4], col, w, 7.0)

static func title_of(kind: String) -> String: return kind.capitalize()

# ------------------------------------------------------------------ words
const SHORT_POS := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Center"}

## "1 mile", "3 miles"
static func many(n: int, one: String) -> String: return "%d %s%s" % [n, one, "" if n == 1 else "s"]
static func miles(a: Aircraft) -> String: return many(maxi(1, roundi(PanelCommon.final_nm(a))), "mile")
static func feet(ft: float) -> String: return StripLogic.feet(ft)

## Whom an aircraft listens to, in one line: "SKL123 is on Approach, 124.350"
static func whereabouts(a: Aircraft) -> String:
	return "%s is on %s, %s" % [a.callsign, SHORT_POS[a.controller], Airport.FREQ[a.controller]] if SHORT_POS.has(a.controller) else "%s talks to nobody right now" % a.callsign
