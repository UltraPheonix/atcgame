class_name WorkScreen
extends PanelCommon
## The map glass of a desk: who waits and who comes next at the left (work_list.gd), the airport with everybody on it (work_field.gd) or the air (work_air.gd), the answer beside the chosen plane
## (work_card.gd), what you will say and the last call at the foot (work_foot.gd), and one line across the top (work_top.gd). To the right of it stands the radio glass (command.gd with talk_page.gd):
## there the same order lies open in all its parts. Both show what the one shared brain holds (ui/composer.gd), so what is chosen or built on one glass stands on the other in the same moment.
## What belongs to all parts is here: a plane that is chosen gets the usual answer to what it asked (_open_answer), and the card finds a place where it covers nobody.

const Answers := preload("res://panels/work_answers.gd")
const Status := preload("res://panels/status_bar.gd")
const Way := preload("res://panels/work_route.gd")
const Gate := preload("res://panels/work_gate.gd")
const Style := UiKit.Style
const FULL := Vector2(2400, 1040)
const TOP := 60.0
const FOOT := 72.0
const LIST := 336.0
const MAPS := {&"TWR": ["field", "air"], &"GND": ["field"], &"APP": ["air"], &"DEL": ["gates"]}      ## which maps a desk has, the usual one first
const MAP_NAMES := {"field": "Field", "air": "Air", "gates": "Gates"}

var top: Control
var list: Control
var maps := {}                           ## name -> the page: "field", "air", "gates"
var field: Control
var air: Control
var answer: Control
var foot: Control
var modes: Control                       ## Field | Air
var status: Control                      ## everything about weather and runways, unfolded by a touch on the top line
var mode := "field"
const CARDS := {&"APP": "res://panels/work_card_air.gd"}
var _wire := Control.new()               ## the line from the card to its plane
var _opened := {}                        ## the answer this page has opened by itself: {id, kinds of orders}

## The parts stand from the beginning: the metal under the glass is made before anybody sees the page.
func setup(ctx: Dictionary) -> void:
	super(ctx); size = FULL; var m := map_rect()
	for k: String in MAPS[position_id]: maps[k] = _part("res://panels/work_%s.gd" % k, m, {"house": self}); maps[k].visible = maps.size() == 1
	mode = MAPS[position_id][0]; field = maps.get("field"); air = maps.get("air")
	list = _part("res://panels/work_list.gd", Rect2(0, TOP, LIST + 16.0, m.size.y)); foot = _part("res://panels/work_foot.gd", Rect2(0, FULL.y - FOOT, FULL.x, FOOT), {"house": self}); top = _part("res://panels/work_top.gd", Rect2(0, 0, FULL.x, TOP), {"house": self})
	_wire.name = "Wire"; _wire.size = FULL; _wire.mouse_filter = Control.MOUSE_FILTER_IGNORE; _wire.draw.connect(_draw_wire); add_child(_wire); answer = _part(CARDS.get(position_id, "res://panels/work_card.gd"), Rect2(0, 0, 500, 120), {"house": self}); answer.visible = false
	modes = Control.new(); modes.name = "Modes"; modes.position = Vector2(FULL.x - 206.0, FULL.y - FOOT - 56.0); modes.size = Vector2(194, 46); modes.draw.connect(_draw_modes); modes.gui_input.connect(_modes_input); modes.mouse_exited.connect(modes.queue_redraw); modes.visible = maps.size() > 1; add_child(modes)
	status = Status.new(); status.name = "Status"; status.setup({"position": position_id, "part": "more"}); status.visible = false; add_child(status); status.position = Vector2(0, TOP); status.size = Vector2(FULL.x, 256.0)

func build() -> void: rate = 0.1; status.mouse_filter = Control.MOUSE_FILTER_IGNORE; Bus.selection_changed.connect(func(_a): _place.call_deferred()); Bus.transmission_started.connect(_said); Bus.player_focus_changed.connect(func(id): if not str(id).begins_with("talk_"): _lent = false)

func _part(script: String, r: Rect2, more := {}) -> Control:
	var q: Control = load(script).new(); if q.has_method("setup"): q.setup({"position": position_id})
	for k: String in more: q.set(k, more[k])
	q.name = script.get_file().get_basename().trim_prefix("work_").capitalize(); q.position = r.position; q.size = r.size; add_child(q); return q

func map_rect() -> Rect2: return Rect2(0, TOP, FULL.x, FULL.y - TOP - FOOT)
func card_rect() -> Rect2: return _at if answer.visible else Rect2()
func the_map() -> Control: return maps[mode]
func set_mode(m: String) -> void:
	if m == mode: return
	mode = m; modes.queue_redraw(); for k: String in maps: maps[k].visible = k == m
	_at = Rect2(); _place()

## The plane that is answered at this desk, or null.
func chosen() -> Aircraft: return _brain.ac if _brain != null and _brain.ac != null and _brain.pos == position_id else null
## Where it is, in pixels of this glass. INF = not on the map that is shown.
func spot(a: Aircraft) -> Vector2:
	var m := the_map(); var p: Vector2 = m.spot(a); return p + m.position if p != Vector2.INF else p

# ------------------------------------------------------------------ the answer
var _at := Rect2()                       ## where it stands
var _for := -1                           ## and the plane it belongs to
var _tied := Vector2.INF
func card_on(m: Control) -> Rect2: return Rect2(answer.position - m.position, answer.size) if answer.visible else Rect2()
func keeps(m: Control) -> Array: return [] if not modes.visible else [Rect2(modes.position - m.position, modes.size).grow(8.0)]

## It stays where it is as long as that is a good place: nothing slides away under the finger.
func _place() -> void:
	var a := chosen(); var tied := Vector2.INF
	if a == null: answer.visible = false; _for = -1
	else:
		answer.fill(); var sz: Array = answer.sizes(); var p := spot(a); var keep: bool = a.id == _for and _at.size == sz[1 if answer.tall else 0]
		if keep and p != Vector2.INF: keep = not _at.grow(12.0).has_point(p) and p.distance_to(p.clamp(_at.position, _at.end)) < 330.0
		if keep and p != Vector2.INF and answer._hot == "" and Time.get_ticks_msec() > _next and _under(a) > 0: # somebody of this desk came under it: another place, if there is one with fewer
			_next = Time.get_ticks_msec() + 3000; var was := _at; var tall: bool = answer.tall; var n := _under(a); _find(p, sz, a); if _under(a) >= n: _at = was; answer.tall = tall
		if not keep and not (answer._hot != "" and a.id == _for and _at.size.y >= sz[0].y):
			if p == Vector2.INF: _beside(list.row_of(a).position.y, sz[0])
			else: _find(p, sz, a)
		_for = a.id; tied = p; if answer.position != _at.position or answer.size != _at.size: answer.position = _at.position; answer.size = _at.size; answer.again(); if field != null: field.soon()
		if not answer.visible: answer.visible = true; answer.again()
	if tied != _tied: _tied = tied; _wire.queue_redraw()

var _next := 0
func _under(a: Aircraft) -> int: return Sim.aircraft.filter(func(b): return b != a and b.controller == position_id and not (b.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED] and b.request == &"") and _at.grow(10.0).has_point(spot(b))).size()

## For a plane that is not on the map that is shown: beside its line in the list, a little higher or lower when somebody is there.
func _beside(row: float, sz: Vector2) -> void:
	var y0 := TOP + 14.0; var y1 := FULL.y - FOOT - sz.y - 14.0; var y := clampf(TOP + row, y0, y1); var least := INF; answer.tall = false
	var pts := Sim.aircraft.filter(func(b): return not (b.phase == Aircraft.Phase.PARKED and b.request == &"")).map(spot).filter(func(q): return q != Vector2.INF)
	for i in 17:
		var q := Rect2(LIST + 44.0, clampf(y + ceilf(i * 0.5) * 50.0 * (1.0 if i % 2 == 1 else -1.0), y0, y1), sz.x, sz.y); var cost := i * 0.5
		for t: Vector2 in pts: if q.grow(16.0).has_point(t): cost += 14.0
		if cost < least: least = cost; _at = q

## The best place beside a plane, and the better of the two shapes: over the fewest planes, never over a runway or its name if there is another one.
func _find(p: Vector2, sizes: Array, a: Aircraft) -> void:
	var room := Rect2(LIST + 30.0, TOP + 12.0, FULL.x - LIST - 44.0, FULL.y - TOP - FOOT - 24.0); var least := INF; var pts := []; var ways := []
	for b: Aircraft in Sim.aircraft: if b != a: var q := spot(b); if q != Vector2.INF: pts.append([q, 2.0 if b.phase == Aircraft.Phase.PARKED and b.request == &"" else 14.0 if b.controller == position_id else 7.0])
	for w: Array in the_map().ways(): ways.append([Rect2(w[0].position + the_map().position, w[0].size), w[1]])
	for i: int in sizes.size():
		var sz: Vector2 = sizes[i]
		for gap: float in [52.0, 90.0, 140.0, 210.0, 300.0, 400.0]:
			for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(-1, 1), Vector2(0, -1), Vector2(0, 1)]:
				var g := gap * (0.75 if d.x != 0.0 and d.y != 0.0 else 1.0); var q := Rect2(p + Vector2(d.x * g + (0.0 if d.x > 0 else -sz.x if d.x < 0 else -sz.x * 0.5), d.y * g + (0.0 if d.y > 0 else -sz.y if d.y < 0 else -sz.y * 0.5)), sz); var cost := gap * 0.03 + i * 4.0
				if not room.encloses(q): q.position = q.position.clamp(room.position, room.end - sz); cost += 8.0
				if q.grow(30.0).has_point(p): cost += 200.0
				for b: Array in pts: if q.grow(24.0).has_point(b[0]): cost += b[1]
				for r: Array in ways: if q.intersects(r[0]): cost += r[1]
				if q.grow(6.0).intersects(Rect2(modes.position, modes.size)): cost += 30.0
				if cost < least: least = cost; _at = q; answer.tall = i == 1

func _draw_wire() -> void: if answer.visible and _tied != Vector2.INF: Style.card_line(_wire, _at, _tied, 28.0)

## What lies on top at a place of the glass: "top", "list", "foot", "card", "modes" or "map".
func part_at(p: Vector2) -> String:
	for q: Array in [["card", answer], ["modes", modes], ["top", top], ["foot", foot], ["list", list]]: if q[1].visible and Rect2(q[1].position, q[1].size).has_point(p): return q[0]
	return "map" if map_rect().has_point(p) else ""
## The wheel turns the map under the pointer larger; anywhere else it brings the glass closer (tower/player.gd).
func zooms_here() -> bool: return part_at(get_local_mouse_position()) == "map"
func scrolls_here() -> bool: return zooms_here()

# ------------------------------------------------------------------ one choice, and the answer to it
var _brain: Node = null
var _wish: StringName = &""
func _join() -> void:
	var b := UiKit.composer(); if b == null or b == _brain: return
	_brain = b; b.selection_changed.connect(_chosen); b.draft_changed.connect(func(): _place.call_deferred()); if b.ac != null: _chosen(false)

func _chosen(same: bool) -> void:
	if same: return
	if not _opened.is_empty() and (_brain.ac == null or _brain.ac.id != _opened.id): # nobody has touched what was opened: the next time it is opened anew, with what is true then
		if _as_opened(_brain._drafts.get(_opened.id, [])): _brain._drafts.erase(_opened.id)
		_opened = {}
	_wish = _brain.ac.request if _brain.ac != null else &""; _open_answer()

static func untouched(l: Array) -> bool: return l.all(func(c): return not "you" in c.get("_by", {}).values())
## True while only that is being said what this page has opened by itself: another order then takes its place instead of going with it.
func only_opened() -> bool: return not _opened.is_empty() and _brain != null and _brain.ac != null and _brain.ac.id == _opened.id and _as_opened(_brain.stack)
func _as_opened(l: Array) -> bool: return untouched(l) and l.map(func(c): return c.t) == _opened.kinds

## The usual answer lies open as soon as a plane is chosen. If something speaks against it, that stands there as a fact (talk_page.gd); what to do about it is the player's choice.
func _open_answer() -> void:
	if chosen() == null or not _brain.stack.is_empty() or _brain.can_correct() or _brain.wants_repeat() or _brain.reply().get("wait", false): return
	var t: String = Answers.usual(_brain); if t == "": return
	_brain.pick(t); if t in AIR and PanelCommon.guide(t) == 2: _all_three()
	if _brain.open_count() == 0: _brain.close_editor(false)      # nothing is missing: the radio glass shows all orders, not the choices for one word
	_opened = {"id": _brain.ac.id, "kinds": _brain.stack.map(func(c): return c.t)} if not _brain.stack.is_empty() else {}

const AIR := ["HEADING", "ALTITUDE", "SPEED"]
## Turn, height and speed are one thought: what the game proposes for them opens together, but nothing that the plane does already.
func _all_three() -> void:
	var a: Aircraft = _brain.ac
	for t: String in AIR:
		var d: Dictionary = _brain.desc(t); var c: Dictionary = d.get("cmd", {}); if d.is_empty() or not d.enabled or not _brain.cmd_of(t).is_empty(): continue
		if t == "ALTITUDE" and absf(float(c.get("ft", -1)) - a.asg_alt) > 50.0 or t == "SPEED" and int(c.get("kt", -1)) > 0 and absf(float(c.kt) - a.asg_speed) > 5.0: _brain._add(d)
	_brain.changed()

## It asks for something else now, or the usual answer has changed: what nobody has touched follows.
func _keep_up() -> void:
	var a := chosen(); if a == null or answer._hot != "": return
	if a.request != _wish: _wish = a.request; _brain.left_empty = -1; if only_opened(): _brain.clear()
	if _brain.stack.is_empty() and a.request != &"" and _brain.left_empty != a.id: _open_answer(); return
	if only_opened(): var t: String = Answers.usual(_brain); if t != "" and _brain.cmd_of(t).is_empty(): _brain.clear(); _open_answer()

const PLACES := ["entry", "at", "exit", "name", "short"]
## Does the map know what can stand in this blank: a runway, or a place where a plane holds or leaves it?
static func on_map(s: Dictionary) -> bool: return s.get("kind", "") == "runway" or s.get("key", "") in PLACES
## A touch on the pavement fills the open blank. True when nothing else may come of it: a half filled order is not lost by a finger beside the runway.
func take_from_map(p: Vector3, px_per_m: float) -> bool:
	if chosen() == null: return false
	if position_id == &"GND" and Way.touch(_brain, p, px_per_m): UiKit.click("click"); return true
	if _brain.stack.is_empty(): return false
	var s: Dictionary = _brain.current_slot(); var v: Variant = null
	if on_map(s):
		var ends := Airport.pair_of(p, maxf(6.0, 9.0 / px_per_m)); var o: Array = s.options.map(func(x): return str(x.value))
		if ends != "": for e in [StripLogic.active_end(ends)] + Array(ends.split("/")): if v == null and e in o: v = e
		var near := maxf(45.0, 26.0 / px_per_m)
		if v == null: for id: String in Airport.nodes: var n: Dictionary = Airport.nodes[id]; if n.kind == "hold" and id.get_slice("_", 1) in o and n.p.distance_to(p) < near: near = n.p.distance_to(p); v = id.get_slice("_", 1)
	if v != null: UiKit.click("click"); _brain.touches += 1; _brain.set_value(s.key, v); return true
	return not only_opened()

## Something has to be chosen on the other glass: who leans over this one now leans over that one, and comes back when it is said.
var _lent := false
func to_radio() -> void: _lean.call_deferred("work_", "talk_", true)
func _lean(from: String, to: String, lent: bool) -> void:
	var p: Object = Game.player; var k := String(position_id).to_lower(); if not is_instance_valid(p) or p.get("focused_panel_id") != from + k: return
	p.focus_panel(to + k); _lent = lent
func _said(m: Dictionary) -> void:
	if _lent and m.get("player", false) and m.get("pos") == position_id: _lent = false; get_tree().create_timer(0.7).timeout.connect(_lean.bind("talk_", "work_", false))

# ------------------------------------------------------------------ now and then
var _slow := 0.0
func tick(d: float) -> void:
	_join(); _slow -= d; if _brain != null and _slow <= 0.0: _slow = 0.5; _keep_up()
	_place(); again(); if status.visible: _fold -= d if not top.over else 0.0; if _fold <= 0.0: unfold(false)
func look() -> Variant: return 1
func paint() -> void: draw_rect(Rect2(Vector2.ZERO, size), Style.M_GROUND)

var _fold := 0.0                         ## s until the unfolded line goes away by itself
## The whole status line, with altimeter, visibility, clouds, every warning and what works.
func unfold(on: bool) -> void: status.visible = on; _fold = 12.0; top.queue_redraw(); if on: status.tick(0.0); status.queue_redraw()

# ------------------------------------------------------------------ Field | Air
func _mode_rect(i: int) -> Rect2: return Rect2(i * 98.0, 0, 94, 46)
func _draw_modes() -> void:
	var p := modes.get_local_mouse_position(); for i in maps.size(): var r := _mode_rect(i); var k: String = maps.keys()[i]; Style.word(modes, r, MAP_NAMES[k], k == mode, r.has_point(p))
func _modes_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion: modes.queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: for i in maps.size(): if _mode_rect(i).has_point(e.position): UiKit.click("click"); set_mode(maps.keys()[i])
	if e is InputEventMouse: modes.accept_event()

# ------------------------------------------------------------------ the metal under it
const VIEWS := {"field": [["27R", "27R"], ["Field", "field"], ["27L", "27L"], ["Gates", "gates"], ["Follow", "follow"]], "air": [["Air", "air"]]}
func controls() -> Array:
	var out := [{"kind": "list", "id": "pick", "text": "Plane", "say": func(): var a := Game.selected; return a.callsign if a != null else "Turn to choose", "write": _turn, "press": func(): if _brain != null: _brain.select_next()}]
	var v := []; if field != null: v.append_array(VIEWS.field)
	if air != null and field != null: v.append_array(VIEWS.air)
	if not v.is_empty(): out.append({"kind": "turn", "id": "view", "text": "View", "names": v.map(func(q): return q[0]), "values": v.map(func(q): return q[1]), "read": func() -> String: return "air" if mode == "air" else field.view, "write": _view})
	if field != null or air != null: out.append({"kind": "knob", "id": "zoom", "text": "Zoom", "min": 1.0, "max": 8.0, "step": 0.25, "read": func() -> float: return snappedf(field.z if mode == "field" else clampf(remap(-air.map.range_nm, -_wide(), -5.0, 1.0, 8.0), 1.0, 8.0), 0.25), "write": _zoom})
	out.append({"kind": "switch", "id": "labels", "text": "Labels", "read": func(): return the_map().opt.tags, "write": func(x): for k: String in maps: maps[k].opt.tags = x})
	if field != null: out.append({"kind": "switch", "id": "routes", "text": "Routes", "read": func(): return field.opt.routes, "write": func(x): field.opt.routes = x})
	if air != null: out.append({"kind": "switch", "id": "rain", "text": "Rain", "read": func(): return air.show_wx, "write": func(x): air.show_wx = x; air._wx_params()})
	out.append({"kind": "bright"}); return out

func _view(v: String) -> void:
	set_mode("air" if v == "air" else "field")
	if v != "air": field.set_view(v)
func _wide() -> float: return 40.0 if position_id == &"TWR" else 60.0
func _zoom(v: float) -> void:
	if mode == "air": air._set_view(air.map.ctr, -remap(v, 1.0, 8.0, -_wide(), -5.0)); return
	if field.whole(): field.c = field.f.mid
	field.set_zoom(v)
## The knob Plane: down the left edge, one after the other.
func _turn(d: int) -> void:
	var l: Array = list.rows.map(func(q): return q.ac); if l.is_empty(): return
	var i := l.find(Game.selected); PanelCommon.pick(l[posmod(i + d, l.size()) if i >= 0 else 0])
## Two that get too close: what the top line says. Whoever looks at the air is still warned of the runway.
func danger_text() -> String:
	var t := str(the_map().danger.get("text", "")); if t == "" and field != null and mode != "field": field._scan(); t = str(field.danger.get("text", ""))
	return t
