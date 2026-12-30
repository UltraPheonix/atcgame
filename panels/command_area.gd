extends Control
## The touching half of the radio screen. An area draws itself and, while drawing, lists what can be touched: the picture and the touch
## targets can never disagree. It only draws again when something changed.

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
		if minf(r.size.x, r.size.y) < 34.0 and not id.begins_with("word_"): audit.append("%s: key %s is too small for a finger (%s)" % [name, id, r.size])
		for t in targets: if t.r.grow(-3).intersects(r.grow(-3)) and not id.begins_with("word_") and not t.id.begins_with("row_"): audit.append("%s: keys %s and %s overlap" % [name, t.id, id])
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

static var audit: Array = []             ## tests: targets that lie badly
static var auditing := false

# ------------------------------------------------------------------ words
const SHORT_POS := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Center"}

## "1 mile", "3 miles"
static func many(n: int, one: String) -> String: return "%d %s%s" % [n, one, "" if n == 1 else "s"]
static func miles(a: Aircraft) -> String: return many(maxi(1, roundi(PanelCommon.final_nm(a))), "mile")
static func feet(ft: float) -> String: return StripLogic.feet(ft)

## Whom an aircraft listens to, in one line: "SKL123 is on Approach, 124.350"
static func whereabouts(a: Aircraft) -> String:
	return "%s is on %s, %s" % [a.callsign, SHORT_POS[a.controller], Airport.FREQ[a.controller]] if SHORT_POS.has(a.controller) else "%s talks to nobody right now" % a.callsign
