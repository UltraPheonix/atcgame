class_name WorkScreen
extends PanelCommon
## The long glass of a desk: everything the job needs on one screen. It is made of parts that know nothing of each other's place: the list of planes (strips.gd), the field from above and the air
## radar (surface.gd, radar.gd), the answer to a plane (command_long.gd, with command.gd behind it), the radio (work_radio.gd), the other desks (work_desks.gd), the line across the top (work_top.gd).
## Each keeps its own turn and is drawn only when it has changed. Where they stand says a layout (work_layout.gd), what they look like ui/style.gd.
## What belongs to all of them is here: one plane is chosen everywhere at once, a plane that calls opens its answer (_open_answer), and what is said stands beside the plane (work_speech.gd).

const FULL := Vector2(2400, 1040)
const LAYOUT := "res://panels/work_layout.gd"
const Status := preload("res://panels/status_bar.gd")
const MODES := [["field", "Field"], ["air", "Air"]]
const SCRIPTS := {"top": "res://panels/work_top.gd", "planes": "res://panels/strips.gd", "waiting": "res://panels/strips.gd", "order": "res://panels/command_long.gd", "say": "res://panels/command_long.gd", "desks": "res://panels/work_desks.gd", "radio": "res://panels/work_radio.gd"}

var layout: RefCounted           ## where everything stands
var parts := {}                  ## name -> Control: everything the layout can place
var planes: Control              ## who is here
var field: Control               ## the airport from above and the final from the side
var air: Control                 ## the air radar
var talk: Control                ## the radio of this desk, without a picture of its own: the answer, the sentence and the log are its pages
var speech: Control              ## the words of the one who speaks, beside the plane
var modes: Control               ## Field | Air
var status: Control              ## everything about weather and runways, unfolded by a touch on the top line
var mode := "field"
var keep: Array[Rect2] = []      ## places of the map that something lies on: Field | Air first. No labels there
var _frames := Control.new()     ## the frames of what lies over the map
var _opened := {}                ## the answer this page has opened by itself: {id, stack}

## The parts stand from the beginning: the metal under the glass is made before anybody sees the page.
func setup(ctx: Dictionary) -> void:
	super(ctx); size = FULL; var l: Variant = ctx.get("layout", LAYOUT); layout = l if l is RefCounted else load(str(l)).new(); layout.w = self; var c := {"position": position_id}; var m: Rect2 = layout.map(); var list: Dictionary = layout.parts()
	field = _part("res://panels/surface.gd", c, {"inside": true, "keep": keep, "final": layout.final()}, m); air = _part("res://panels/radar.gd", c, {"inside": true, "keep": keep}, m); air.visible = false
	speech = load("res://panels/work_speech.gd").new(); speech.page = self; speech.position = m.position; speech.size = m.size; add_child(speech); talk = load("res://panels/command.gd").new(); talk.setup(c); talk.house = self
	for n: String in list:
		if n == "modes": continue
		var more: Dictionary = list[n].duplicate(); if n in ["planes", "waiting"]: more.inside = true; if list.has("waiting"): more["only"] = ["calls", "sos"] if n == "waiting" else ["-calls", "-sos"]
		if n in ["top", "desks"]: more.house = self
		if n == "radio": more.talk = talk
		parts[n] = _part(SCRIPTS[n], c, more); parts[n].name = n.capitalize(); if n in ["order", "say"]: talk.pages.append(parts[n])
	planes = parts.planes; add_child(talk)
	modes = Control.new(); modes.name = "Modes"; modes.draw.connect(_draw_modes); modes.gui_input.connect(_modes_input); modes.mouse_exited.connect(modes.queue_redraw); add_child(modes); if list.has("modes"): parts.modes = modes
	modes.visible = list.has("modes")
	_frames.name = "Frames"; _frames.size = size; _frames.mouse_filter = Control.MOUSE_FILTER_IGNORE; _frames.draw.connect(_draw_frames); add_child(_frames)
	status = Status.new(); status.name = "Status"; status.setup({"position": position_id, "part": "more"}); status.visible = false; add_child(status); arrange()

func build() -> void: rate = 0.1 if layout.moves() else 0.25; status.mouse_filter = Control.MOUSE_FILTER_IGNORE; Bus.selection_changed.connect(func(_a): arrange_soon()); arrange()

func _part(script: String, ctx: Dictionary, more: Dictionary, r := Rect2()) -> Control:
	var c: Control = load(script).new(); if c.has_method("setup"): c.setup(ctx)
	for k in more: c.set(k, more[k])
	c.position = r.position; c.size = r.size; add_child(c); return c

# ------------------------------------------------------------------ where everything stands
func map_rect() -> Rect2: return layout.map()
## The plane that is answered at this desk, or null.
func chosen() -> Aircraft: return talk.ac() if talk.mine() else null
func need(part: String) -> float:
	if not _need.has(part): _need[part] = parts[part].need()
	return _need[part]
var _need := {}
var _late := false
## Something has changed that can change the places. It is done once, after everything else of this picture and before anything is drawn.
func arrange_soon() -> void: if not _late: _late = true; arrange.call_deferred()
func arrange() -> void: _late = false; _need = {}; _put()

func _put() -> void:
	var at: Dictionary = layout.place(); var m: Rect2 = layout.map(); var changed := false
	for n: String in parts:
		var c: Control = parts[n]; var r: Rect2 = at.get(n, Rect2()); var on := r.has_area()
		if c.visible != on: c.visible = on; c.set_process(on); changed = true
		if on and (c.position != r.position or c.size != r.size): c.position = r.position; c.size = r.size; changed = true
	var s: Rect2 = at.status; status.position = s.position; status.size = s.size
	if changed or _tie() != _tied: _frames.queue_redraw()
	if not changed: return
	keep.clear(); if parts.has("modes"): keep.append(Rect2(modes.position - m.position, modes.size).grow_individual(10, 10, 10, 6))
	for n: String in layout.over(): if parts[n].visible: keep.append(Rect2(parts[n].position - m.position, parts[n].size).grow(4.0))
	if final_apart().has_area(): keep.append(final_apart())
	queue_redraw()
func final_apart() -> Rect2: return layout.final() if field.visible and field.side != null else Rect2()

var _tied := Vector2.INF
func _tie() -> Vector2: var a := chosen(); return spot(a) + map_rect().position if a != null and layout.tied() != "" else Vector2.INF
func _draw_frames() -> void:
	_tied = _tie(); for n: String in layout.over(): if parts[n].visible: UiKit.Style.card(_frames, Rect2(parts[n].position, parts[n].size), _tied if n == layout.tied() else Vector2.INF)

## Where a plane is on the map that is shown, in its pixels: on the field, on the final from the side, on the radar; else the edge of the map in its direction.
func spot(a: Aircraft) -> Vector2:
	var m := the_map(); if m == air: return m._px(a.pos).clamp(Vector2(12, 12), m.size - Vector2(12, 12))
	var v: Control = m.main_view; var p: Vector2 = v.position + v.m(a.pos)
	if Rect2(v.position, v.size).grow(-6).has_point(p): return p
	if m.side != null: for f in m._side_planes(): if f.ac == a: return m.side.position + UiKit.final_at(Rect2(Vector2.ZERO, m.side.size), minf(f.d, 10.2), minf(a.alt(), 3600.0))
	return p.clamp(v.position + Vector2(12, 12), v.position + v.size - Vector2(12, 12))

## A place for a box of this size beside a point of the map, where it covers the fewest planes, labels and runways. a: the plane it belongs to, avoid: what must stay free.
func beside(p: Vector2, sz: Vector2, a: Aircraft, avoid := []) -> Rect2:
	var m := the_map(); var room := Rect2(Vector2(8, 66), m.size - Vector2(16, 74)); if sz.y > room.size.y: room = Rect2(Vector2(8, 8), m.size - Vector2(16, 16))
	var best := Rect2(); var least := INF; var pts := []; for b: Aircraft in Sim.aircraft: if b != a and not (b.phase == Aircraft.Phase.PARKED and b.request == &""): pts.append(spot(b))
	var rects: Array = [] if m == air else m.main_view.labels.rects.values(); var ways: Array = []
	if m == field: for k in Airport.PAIRS: var e: PackedStringArray = k.split("/"); ways.append(Rect2(m.main_view.m(Airport.RWY[e[0]].thr), Vector2.ZERO).expand(m.main_view.m(Airport.RWY[e[1]].thr)).grow(14))
	for gap: float in [34.0, 80.0, 140.0]:
		for d: Vector2 in [Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0)]:
			var q := Rect2(p + Vector2(d.x * gap + (0.0 if d.x > 0 else -sz.x if d.x < 0 else -sz.x * 0.5), d.y * gap + (0.0 if d.y > 0 else -sz.y if d.y < 0 else -sz.y * 0.5)), sz); var c := gap * 0.02
			if not room.encloses(q): c += 40.0; q.position = q.position.clamp(room.position, room.end - sz); if q.grow(16).has_point(p): c += 90.0
			for b in pts: if q.grow(8).has_point(b): c += 6.0
			for r: Rect2 in rects: if q.intersects(r.grow(4)): c += 4.0
			for r: Rect2 in ways: if q.intersects(r): c += 1.5
			for r: Rect2 in avoid: if q.intersects(r): c += 60.0
			if c < least: least = c; best = q
	return best

func the_map() -> Control: return field if mode == "field" else air
func set_mode(m: String) -> void:
	if m == mode: return
	mode = m; field.visible = m == "field"; air.visible = m == "air"; modes.queue_redraw(); arrange(); speech.place(true)

## What lies on top at a place of the glass: a part, "map", or "".
func part_at(p: Vector2) -> String:
	for n: String in parts: if parts[n].visible and Rect2(parts[n].position, parts[n].size).has_point(p): return n
	return "map" if map_rect().has_point(p) else ""
## The wheel turns the map under the pointer larger, and scrolls the list; over Talk it brings the glass closer (tower/player.gd).
func zooms_here() -> bool: return part_at(get_local_mouse_position()) in ["map", "modes"]
func scrolls_here() -> bool: return part_at(get_local_mouse_position()) in ["map", "modes", "planes", "waiting"]

# ------------------------------------------------------------------ one choice, and the answer to it
var _brain: Node = null
func _join() -> void:
	if talk.brain == null or talk.brain == _brain: return
	_brain = talk.brain; _brain.selection_changed.connect(_chosen)
	if _brain.ac != null: _chosen(false)

func _chosen(same: bool) -> void:
	if same or _brain != talk.brain: return
	if not _opened.is_empty() and (_brain.ac == null or _brain.ac.id != _opened.id): # nobody has touched what was opened: the next time it is opened anew, with what is true then
		if untouched(_opened.stack): _brain._drafts.erase(_opened.id)
		_opened = {}
	_open_answer()

static func untouched(l: Array) -> bool: return l.all(func(c): return not "you" in c.get("_by", {}).values())
## True while Talk shows only what this page has opened by itself: another order then takes its place instead of going with it.
func only_opened() -> bool: return not _opened.is_empty() and _brain != null and _brain.ac != null and _brain.ac.id == _opened.id and _brain.stack == _opened.stack and untouched(_brain.stack)

const ANSWER := {"CLEARANCE": "CLEARANCE", "PUSH": "PUSHBACK", "TAXI": "TAXI", "TAXI_IN": "TAXI_GATE", "TAKEOFF": "TAKEOFF", "CROSS": "CROSS", "LANDING": "LAND", "HANDOFF": "CONTACT"}
## A plane that calls has asked for one thing: the order that grants it is open at once. Not when the tower sees something against it: then all orders are shown, and the choice is the player's.
func _open_answer() -> void:
	var a: Aircraft = _brain.ac
	if a == null or _brain.pos != position_id or not _brain.stack.is_empty() or a.request == &"" or PanelCommon.sos(a) or _brain.can_correct() or _brain.wants_repeat() or _brain.reply().get("wait", false): return
	var t: String = ANSWER.get(String(a.request), ""); var d: Dictionary = _brain.desc(t) if t != "" else {}
	if d.is_empty() or not d.enabled or _brain.warning(d) != "": return
	_brain.pick(t); _opened = {"id": a.id, "stack": _brain.stack}

const PLACES := ["entry", "at", "exit", "name", "short"]
## Does the map know what can stand in this blank: a runway, or a place where a plane holds or leaves it?
static func on_map(s: Dictionary) -> bool: return s.get("kind", "") == "runway" or s.get("key", "") in PLACES
## A touch on the pavement fills the open blank. True when nothing else may come of it: a half filled order is not lost by a finger beside the runway.
func take_from_map(p: Vector3, px_per_m: float) -> bool:
	if _brain == null or _brain.ac == null or _brain.pos != position_id or _brain.stack.is_empty(): return false
	var s: Dictionary = _brain.current_slot(); var v: Variant = null
	if on_map(s):
		var ends := Airport.pair_of(p, maxf(6.0, 9.0 / px_per_m)); var o: Array = s.options.map(func(x): return str(x.value))
		if ends != "": for e in [StripLogic.active_end(ends)] + Array(ends.split("/")): if v == null and e in o: v = e
		var near := maxf(45.0, 26.0 / px_per_m)
		if v == null: for id: String in Airport.nodes: var n: Dictionary = Airport.nodes[id]; if n.kind == "hold" and id.get_slice("_", 1) in o and n.p.distance_to(p) < near: near = n.p.distance_to(p); v = id.get_slice("_", 1)
	if v != null: UiKit.click("click"); _brain.touches += 1; _brain.set_value(s.key, v); return true
	return not only_opened()

# ------------------------------------------------------------------ now and then
func tick(d: float) -> void:
	_join(); if layout.moves(): _put()
	again(); if status.visible: _fold -= d if not (parts.has("top") and parts.top.over) else 0.0; if _fold <= 0.0: unfold(false)
func look() -> Variant: return layout.lines()
func paint() -> void: for r: Rect2 in layout.lines(): draw_rect(r, UiKit.LINE)

var _fold := 0.0                 ## s until the unfolded line goes away by itself
## The whole status line, with altimeter, visibility, clouds, every warning and what works.
func unfold(on: bool) -> void:
	status.visible = on; _fold = 12.0; if parts.has("top"): parts.top.queue_redraw()
	if on: status.tick(0.0); status.queue_redraw()

# ------------------------------------------------------------------ Field | Air
func _mode_rect(i: int) -> Rect2: return Rect2(i * 95.0, 0, 92, 44)
func _draw_modes() -> void:
	var p := modes.get_local_mouse_position()
	for i in MODES.size(): var r := _mode_rect(i); UiKit.key(modes, r, MODES[i][1], UiKit.KEY_ON if MODES[i][0] == mode else UiKit.KEY_HOT if r.has_point(p) else UiKit.KEY_OFF, 1.0, 22)
func _modes_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion: modes.queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: for i in MODES.size(): if _mode_rect(i).has_point(e.position): UiKit.click("click"); set_mode(MODES[i][0])

# ------------------------------------------------------------------ the metal under it
## Everything the three parts had under their own glass, on one plate: the planes at the left, the map in the middle, the radio at the right.
func controls() -> Array:
	var left: Array = planes.controls(); var mid := []; var right: Array = talk.controls()
	for c: Dictionary in field.controls():
		if c.kind == "bright": continue
		if c.id == "view": c.names.append("Air"); c.values.append("air"); c.read = func() -> String: return "air" if mode == "air" else field.view; c.write = _view
		elif c.id == "zoom": c.read = func() -> float: return field.main_view.z if mode == "field" else remap(-air.map.range_nm, -40.0, -5.0, 1.0, 8.0); c.write = _zoom
		mid.append(c)
	mid.append({"kind": "switch", "id": "rain", "text": "Rain", "read": func(): return air.show_wx, "write": func(v): air.show_wx = v; air._wx_params()})
	for c: Dictionary in right: if c.kind == "keys": for i in c.keys.size(): c.keys[i].n = i + 1      # the numbers 1 to 6 stay the usual orders
	return left + mid + right + [{"kind": "bright"}]

func _view(v: String) -> void:
	set_mode("air" if v == "air" else "field")
	if v != "air": field.set_view(v)
func _zoom(v: float) -> void:
	if mode == "field": field.main_view.set_zoom(v)
	else: air._set_view(air.map.ctr, -remap(v, 1.0, 8.0, -40.0, -5.0))
