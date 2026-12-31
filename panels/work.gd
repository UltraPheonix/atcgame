class_name WorkScreen
extends PanelCommon
## The long glass of a desk: everything the job needs on one screen. On top one line (time, wind, runways, the one warning), below it Planes, the map and Talk side by side.
## The three parts are the pages strips.gd, surface.gd or radar.gd, and command.gd with `inside` set; each keeps its own turn and is drawn only when it has changed.
## What belongs to all of them is here: one plane is chosen everywhere at once, a plane that calls opens its answer (_open_answer), and what is said stands beside the plane (work_speech.gd).

const FULL := Vector2(2400, 1040)
const TOP := 56.0
const PLANES := 470.0
const TALK := 640.0
const STATUS_H := 256.0
const Status := preload("res://panels/status_bar.gd")
const Speech := preload("res://panels/work_speech.gd")
const MODES := [["field", "Field"], ["air", "Air"]]

var planes: Control              ## who is here (strips.gd)
var field: Control               ## the airport from above and the final from the side (surface.gd)
var air: Control                 ## the air radar (radar.gd)
var talk: Control                ## the radio (command.gd)
var speech: Control              ## the words of the one who speaks, beside the plane
var modes: Control               ## Field | Air
var status: Control              ## everything about weather and runways, unfolded by a touch on the top line
var mode := "field"
var over_top := false            ## the pointer is on the top line
var _opened := {}                ## the answer this page has opened by itself: {id, stack}

## The parts stand from the beginning: the metal under the glass is made before anybody sees the page.
func setup(ctx: Dictionary) -> void:
	super(ctx); size = FULL; var h := size.y - TOP; var c := {"position": position_id}
	planes = _part("res://panels/strips.gd", c, Rect2(0, TOP, PLANES - 2, h)); talk = _part("res://panels/command.gd", c, Rect2(size.x - TALK + 2, TOP, TALK - 2, h))
	var m := map_rect(); var place: Array[Rect2] = [Rect2(0, 0, 210, 62)]
	field = _part("res://panels/surface.gd", c, m, {"keep": place}); air = _part("res://panels/radar.gd", c, m, {"keep": place}); air.visible = false
	speech = Speech.new(); speech.page = self; speech.position = m.position; speech.size = m.size; add_child(speech)
	modes = Control.new(); modes.name = "Modes"; modes.position = m.position + Vector2(10, 10); modes.size = Vector2(190, 46); modes.draw.connect(_draw_modes); modes.gui_input.connect(_modes_input); modes.mouse_exited.connect(modes.queue_redraw); add_child(modes)
	status = Status.new(); status.name = "Status"; status.setup({"position": position_id, "part": "more"}); status.size = Vector2(m.size.x, STATUS_H); status.position = Vector2(m.position.x, TOP); status.visible = false; add_child(status)

func build() -> void: rate = 0.25; own_clock(); status.mouse_filter = Control.MOUSE_FILTER_IGNORE; mouse_exited.connect(_leave_top)

func map_rect() -> Rect2: return Rect2(PLANES, TOP, size.x - PLANES - TALK, size.y - TOP)

func _part(script: String, ctx: Dictionary, r: Rect2, more := {}) -> Control:
	var c: Control = load(script).new(); c.setup(ctx); c.set("inside", true); for k in more: c.set(k, more[k])
	c.position = r.position; c.size = r.size; add_child(c); return c

func the_map() -> Control: return field if mode == "field" else air
func set_mode(m: String) -> void:
	if m == mode: return
	mode = m; field.visible = m == "field"; air.visible = m == "air"; modes.queue_redraw(); speech.place(true)

## The wheel turns the map under the pointer larger, and scrolls the list; over Talk it brings the glass closer (tower/player.gd).
func zooms_here() -> bool: return map_rect().has_point(get_local_mouse_position())
func scrolls_here() -> bool: return zooms_here() or get_local_mouse_position().x < PLANES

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

# ------------------------------------------------------------------ the top line
func tick(d: float) -> void:
	_join(); again()
	if status.visible: _fold -= d if not over_top else 0.0; if _fold <= 0.0: unfold(false)
var _fold := 0.0                 ## s until the unfolded line goes away by itself

func alarm() -> Array:
	var l := Status.warnings(position_id); var b: Dictionary = field.banner if field.visible else {}
	if b.get("urgent", false) and not l.any(func(w): return str(w[0]) == str(b.text)) and PanelCommon.emergencies(position_id).is_empty(): l.push_front([b.text, true])
	return l

func look() -> Variant:
	var wx := Sim.wx; var w = Sim.get("weather"); return [alarm(), _wind(), _runways(), Sim.atis.get("letter", ""), Sim.atis.get("stale", false), over_top, status.visible, mode, w != null, wx.rvr_ft < 6000.0]

func _wind() -> Array:
	var b: Building = Game.building; if b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == ""): return ["No data", 0.0, false]
	var wx := Sim.wx; var w = Sim.get("weather"); var dir: float = snappedf(w.mean_dir if w != null else wx.wind_dir, 10.0); var kt: float = w.mean_kt if w != null else wx.wind_kt; var gust: float = w.mean_gust if w != null else wx.gust_kt
	return ["calm", dir, false] if kt < 2.5 else ["%s° at %d%s" % [Units.hdg3(dir), roundi(kt), ", gusts %d" % roundi(gust) if gust > kt + 4.0 else ""], dir, true]

## Both runways: [name, what it is for, state, colour, who]
func _runways() -> Array:
	var out := []
	for b in StripLogic.bays(&"TWR"):
		if not b.has("pair"): continue
		var r := Status.runway(b.pair); out.append([str(r[0]).get_slice(", ", 0), str(r[0]).get_slice(", ", 1), r[1], r[2], r[3]])
	return out

const DOES := {"landing": "landings", "take-off": "take-offs", "both": "landings and take-offs", "not in use": "not in use"}
func paint() -> void:
	draw_rect(Rect2(0, 0, size.x, TOP), UiKit.UP if not over_top else UiKit.UP2); UiKit.hline(self, 0, size.x, TOP - 1); UiKit.vline(self, PLANES - 1, TOP, size.y); UiKit.vline(self, size.x - TALK + 1, TOP, size.y)
	var fs := 22; var x := UiKit.SIDE; var t := PanelCommon.desk_name(position_id); UiKit.label(self, Rect2(x, 0, 200, TOP), t, 25, UiKit.ON, UiKit.LEFT, true); x += UiKit.width(t, 25, true) + 22.0
	var cw := UiKit.width("00:00:00", 25); clock_face.put(Rect2(x, 0, cw + 4.0, TOP), 25, UiKit.TEXT); x += cw + 22.0
	var w := _wind(); x = _bar(x); UiKit.label(self, Rect2(x, 0, 70, TOP), "Wind", fs, UiKit.DIM); x += UiKit.width("Wind", fs) + 12.0
	if w[2]: UiKit.tri(self, Vector2(x + 9, TOP * 0.5), 9.0, float(w[1]) + 180.0, UiKit.TEXT); x += 28.0
	UiKit.label(self, Rect2(x, 0, 400, TOP), w[0], 24, UiKit.TEXT if w[0] != "No data" else UiKit.BAD, UiKit.LEFT, true); x += UiKit.width(w[0], 24, true) + 22.0
	for r in _runways():
		x = _bar(x); UiKit.label(self, Rect2(x, 0, 200, TOP), str(r[0]).trim_prefix("Runway "), 24, UiKit.ON, UiKit.LEFT, true); x += UiKit.width(str(r[0]).trim_prefix("Runway "), 24, true) + 10.0
		var d: String = DOES.get(r[1], r[1]); UiKit.label(self, Rect2(x, 0, 300, TOP), d, fs, UiKit.DIM); x += UiKit.width(d, fs) + 12.0
		var s := str(r[2]).to_lower() if r[2] != "Clear" else "free"; UiKit.label(self, Rect2(x, 0, 200, TOP), s, 24, UiKit.GO if r[2] == "Clear" else r[3], UiKit.LEFT, true); x += UiKit.width(s, 24, true) + 10.0
		var who := Status._short(str(r[4]), 230.0, fs) if not str(r[4]).begins_with("last take-off") else ""
		if who != "": UiKit.label(self, Rect2(x, 0, 240, TOP), who, fs, UiKit.DIM); x += UiKit.width(who, fs) + 10.0
		x += 12.0
	x = _bar(x); var stale: bool = Sim.atis.get("stale", false); UiKit.label(self, Rect2(x, 0, 130, TOP), "Information", fs, UiKit.DIM); x += UiKit.width("Information", fs) + 10.0
	var let := str(Sim.atis.get("letter", "A")) + (", old" if stale else ""); UiKit.label(self, Rect2(x, 0, 90, TOP), let, 24, UiKit.TEXT, UiKit.LEFT, true); x += UiKit.width(let, 24, true) + 22.0
	var l := alarm(); var e := size.x - 58.0; UiKit.tri(self, Vector2(size.x - 28, TOP * 0.5), 8.0, 0.0 if status.visible else 180.0, UiKit.ON if over_top else UiKit.DIM)
	if l.is_empty(): UiKit.label(self, Rect2(x, 0, e - x, TOP), "No warnings", fs, UiKit.FAINT, UiKit.RIGHT); return
	var bad: bool = l[0][1]; var more := ", and %d more" % (l.size() - 1) if l.size() > 1 else ""; var txt := Status._short(str(l[0][0]), e - x - 40.0 - UiKit.width(more, fs), 24, true); var tw := UiKit.width(txt, 24, true) + UiKit.width(more, fs) + 36.0
	var r := Rect2(e - tw, 0, tw, TOP - 2); draw_rect(r, UiKit.BAD_BG if bad else UiKit.UP3); draw_rect(Rect2(r.position, Vector2(6, r.size.y)), UiKit.BAD if bad else UiKit.TEXT)
	UiKit.label(self, Rect2(r.position.x + 20, 0, tw, TOP), txt, 24, UiKit.BAD if bad else UiKit.TEXT, UiKit.LEFT, true); if more != "": UiKit.label(self, Rect2(r.end.x - 14 - UiKit.width(more, fs), 0, 200, TOP), more, fs, UiKit.DIM)

func _bar(x: float) -> float: UiKit.vline(self, x - 2.0, 14, TOP - 14, UiKit.LINE2); return x + 18.0

func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse: return
	var on: bool = e.position.y < TOP
	if on != over_top: over_top = on; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW; queue_redraw()
	if on and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: UiKit.click("click"); unfold(not status.visible)
	accept_event()
func _leave_top() -> void: if over_top: over_top = false; queue_redraw()
## The whole status line, with altimeter, visibility, clouds, every warning and what works.
func unfold(on: bool) -> void: status.visible = on; _fold = 12.0; status.move_to_front(); if on: status.tick(0.0); status.queue_redraw()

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
