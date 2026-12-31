extends Control
## The touching half of a radio glass. The page is made of parts; each one draws itself and, while drawing, lists what can be touched on it, so the picture and the touch targets can never disagree.
## A part is drawn again only when what it shows has changed (sig), so a clock that counts or a key under the finger never costs the whole page.

class Part extends Control:
	var paint_it: Callable               ## draws the part
	var shows: Callable                  ## all that its picture depends on
	var sig: Variant = null
	var targets: Array = []
	func _init(n: String, p: Callable, s: Callable) -> void: name = n; paint_it = p; shows = s; mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void: targets.clear(); paint_it.call()

var panel: Control                       ## panels/command.gd
var brain: Node
var parts: Array = []
var targets: Array:                      ## [{id, r: Rect2, do: Callable}] of all parts, in the coordinates of the page
	get:
		var out := []; for p in parts: out.append_array(p.targets)
		return out
var hot := ""
var held := ""
var on: Control                          ## the part that is drawing now: what draws gives it to UiKit

func _init() -> void: mouse_filter = Control.MOUSE_FILTER_STOP; clip_contents = true
func _ready() -> void: mouse_exited.connect(_hover.bind("")); resized.connect(_fit); _fit()
func _fit() -> void: for p in parts: p.size = size
func part(n: String, paint_it: Callable, shows: Callable) -> Part:
	var p := Part.new(n, Callable(), shows); p.paint_it = _paint.bind(p, paint_it); parts.append(p); add_child(p); return p
func _paint(p: Part, how: Callable) -> void: on = p; if brain != null: how.call()

## Draws the ground, and has those parts drawn again whose picture has changed. queue_redraw() on the page is therefore cheap.
func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG); look()
func look() -> void:
	if brain == null: return
	think()
	for p in parts: var s: Variant = p.shows.call(); if s != p.sig: p.sig = s; p.queue_redraw()
func think() -> void: pass

## Declares a touch target of the part that is drawing. do runs on the press: a touchscreen answers at once.
func target(id: String, r: Rect2, do := Callable()) -> void: on.targets.append({"id": id, "r": r, "do": do})
func find(id: String) -> Dictionary:
	for t in targets: if t.id == id: return t
	return {}
func _at(p: Vector2) -> Dictionary:
	var l := targets
	for i in range(l.size() - 1, -1, -1): if l[i].r.has_point(p): return l[i]
	return {}

func _hover(id: String) -> void:
	if id == hot: return
	var was := hot; hot = id; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
	for p in parts: if p.targets.any(func(t): return t.id == id or t.id == was): p.queue_redraw()
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion: _hover(_at(e.position).get("id", ""))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var t := _at(e.position) if e.pressed else {}; held = t.get("id", "")
		if held != "":
			_hover(held); if brain != null: brain.touches += 1
			if t.do.is_valid(): UiKit.click("click"); t.do.call()
	accept_event()

## For tests: what lies badly on the page as it stands now.
func flaws() -> Array:
	var out := []; var l := targets
	for i in l.size():
		var t: Dictionary = l[i]; if not Rect2(Vector2(-1, -1), size + Vector2(2, 2)).encloses(t.r): out.append("key %s lies outside" % t.id)
		if minf(t.r.size.x, t.r.size.y) < 33.0: out.append("key %s is too small for a finger (%s)" % [t.id, t.r.size])
		for k in i: if l[k].r.grow(-2).intersects(t.r.grow(-2)): out.append("keys %s and %s overlap" % [l[k].id, t.id])
	return out
