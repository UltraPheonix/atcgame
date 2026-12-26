extends Control
## The command touchscreen of one desk (1000 x 1300): who is calling, who is on frequency and what is wrong on the left, the command
## window on the right. A view of the one shared brain, so all desks agree. `panels/command.gd` only has to extend this file.

const Win := preload("res://ui/composer_window.gd")
const VIEW := Vector2(591.5, 769.0)      ## everything is laid out in this size and enlarged to the screen
const COL := Rect2(8, 8, 187, 753)
const REACH_M := 2.6
const SHORT := {&"CLEARANCE": "Clearance", &"PUSH": "Pushback", &"TAXI": "Taxi", &"TAKEOFF": "Ready to depart", &"CROSS": "Cross the runway", &"LANDING": "On final", &"TAXI_IN": "Taxi to stand", &"CHECKIN": "Checking in", &"HANDOFF": "Next frequency",
	&"STUCK": "Cannot move", &"VECTOR": "Wants a heading"}

var position_id: StringName = &"TWR"
var brain: Node = null
var win: Control = null
var root: Control
var list: Control
var _rows: Array = []                    ## [{r: Rect2, ac}]
var _hover := -1
var _t := 0.0
var _tries := 0
var _screen: Node = null

func setup(ctx: Dictionary) -> void: position_id = ctx.get("position", &"TWR")

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = UiKit.BG; bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	var s := size.y / VIEW.y
	root = Control.new(); root.size = VIEW; root.scale = Vector2(s, s); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(root)
	list = Control.new(); list.position = COL.position; list.size = COL.size; list.mouse_filter = Control.MOUSE_FILTER_STOP; list.draw.connect(_draw_list); list.gui_input.connect(_list_input); list.mouse_exited.connect(func(): _hover = -1; list.queue_redraw()); root.add_child(list)
	var v := get_viewport()
	if v is SubViewport and "oversampling_override" in v: v.oversampling_override = s # letters drawn at their real size, not blown up
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()

## True while the player is close enough to touch this screen (also used for the shortcuts).
func in_reach() -> bool:
	if _screen == null or not _screen.is_inside_tree(): return is_inside_tree()
	if _screen.get("focused") == true: return true
	var cam := get_tree().root.get_camera_3d()
	return cam != null and cam.global_position.distance_to(_screen.global_position) < REACH_M

func _attach() -> void:
	brain = UiKit.composer()
	if brain == null or not brain.has_method("add_desk"):
		brain = null; _tries += 1
		if _tries < 5: return
		brain = load("res://ui/composer.gd").new(); brain.overlay_mode = &"never"; add_child(brain) # shown on its own, without the game around it
	brain.add_desk(self)
	win = Win.new(brain); win.position = Vector2(VIEW.x - 384.0 - 6.0, 8.0); win.size = Vector2(384, 752); root.add_child(win); win.panel.position = Vector2.ZERO
	brain.calls_changed.connect(list.queue_redraw); brain.selection_changed.connect(func(_s): root.queue_redraw(); list.queue_redraw())
	root.draw.connect(_draw_idle); root.queue_redraw()

func _process(d: float) -> void:
	if brain == null: _attach(); return
	_t -= d
	if _t > 0.0 or (_screen and not _screen.on_screen.is_on_screen()): return
	_t = 0.25; list.queue_redraw()

func _draw_idle() -> void:
	if brain.ac != null: return
	var r := Rect2(VIEW.x - 390.0, 8, 384, 752); UiKit.box(root, r, Color(UiKit.RAISED, 0.28), 9, UiKit.LINE, 1)
	UiKit.label(root, Rect2(r.position.x, 340, r.size.x, 30), "No aircraft selected", 20, UiKit.TEXT, UiKit.CENTER, true)
	UiKit.label(root, Rect2(r.position.x + 20, 372, r.size.x - 40, 22), "Touch one in the list, on a scope or on a strip", 14, UiKit.DIM, UiKit.CENTER)

# ------------------------------------------------------------------ left column
func _state(ac: Aircraft) -> String:
	var P := Aircraft.Phase
	match ac.phase:
		P.FINAL: return "%.0f nm final%s" % [maxf(0.0, Units.dist_nm(ac.pos, Airport.rwy(ac.approach_runway).thr)), ", cleared" if ac.cleared_land else ""] if Airport.RWY.has(ac.approach_runway) else "Final"
		P.ARRIVAL, P.CLIMB, P.GO_AROUND: return "%d ft, %s" % [int(snappedf(maxf(ac.alt(), 0.0), 100.0)), Units.hdg3(ac.heading)]
		P.PARKED: return "Stand %s" % ac.stand
		P.TAXI_IN, P.VACATING: return "To stand %s" % ac.stand
		P.TAXI_OUT: return "Taxiing to %s" % ac.assigned_runway
	return ac.phase_name()

func _draw_list() -> void:
	_rows.clear(); var w := COL.size.x; var y := 0.0
	UiKit.box(list, Rect2(0, 0, w, 46), UiKit.RAISED, 6, UiKit.LINE, 1); UiKit.text(list, Vector2(12, 31), String(position_id), 22, UiKit.TEXT, true)
	UiKit.label(list, Rect2(70, 0, w - 80, 46), str(Airport.FREQ.get(position_id, "")), 17, UiKit.ACCENT, UiKit.RIGHT); y = 54.0
	# what is wrong, worst first
	var al := Sim.alerts.values(); al.sort_custom(func(a, b): return _level(a) > _level(b))
	for a in al.slice(0, 2):
		var hot := _level(a) > 1; var on := hot and UiKit.blink(1.6); var ls := UiKit.wrap(str(a.get("text", "")), w - 20.0, 13); var h := 12.0 + mini(ls.size(), 3) * 16.0
		UiKit.box(list, Rect2(0, y, w, h), Color("8c241b") if on else (Color("4a1a17") if hot else Color("33290f")), 5, UiKit.ALERT if hot else UiKit.WARN, 1)
		for i in mini(ls.size(), 3): UiKit.text(list, Vector2(10, y + 18.0 + i * 16.0), ls[i], 13, Color("ffe3de") if hot else Color("ffe2a8"))
		var who: Array = a.get("ac", []); if not who.is_empty() and who[0] is Aircraft: _rows.append({"r": Rect2(0, y, w, h), "ac": who[0], "plain": true})
		y += h + 6.0
	var here := Game.is_player(position_id); var calls: Array = brain.waiting(position_id) if brain and here else []
	_caption(y, "Calling" if not calls.is_empty() else ("Nobody is calling" if here else "The computer has this desk")); y += 22.0
	for a in calls.slice(0, 6):
		var r := Rect2(0, y, w, 44); var wait: float = Sim.time - a.request_time; _row(r, a, Color("33290f"), Color(UiKit.WARN, 1.0 if wait > 60.0 else 0.5))
		UiKit.label(list, Rect2(12, y + 3, w - 66, 22), a.callsign, 17, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(list, Rect2(w - 58, y + 3, 50, 22), UiKit.mmss(wait), 14, UiKit.WARN, UiKit.RIGHT)
		UiKit.label(list, Rect2(12, y + 23, w - 22, 18), ("Emergency, " if a.emergency != "" else "") + str(SHORT.get(a.request, String(a.request).capitalize())), 13, Color("ffe2a8")); y += 48.0
	if calls.size() > 6: UiKit.text(list, Vector2(4, y + 13), "and %d more" % (calls.size() - 6), 13, UiKit.WARN); y += 20.0
	# the player's other desks: only that somebody is waiting there
	if brain:
		for p in Airport.POSITIONS:
			if p == position_id or not Game.is_player(p): continue
			var n: int = brain.waiting(p).size()
			if n == 0: continue
			UiKit.label(list, Rect2(4, y, w - 8, 22), "%d waiting at %s" % [n, UiKit.pos_name(p)], 13, UiKit.WARN); y += 22.0
	var rest := Sim.aircraft.filter(func(a): return a.controller == position_id and not calls.has(a) and not (a.phase == Aircraft.Phase.PARKED and position_id != &"DEL") and a.phase != Aircraft.Phase.CRASHED)
	y += 8.0; var room := int((COL.size.y - y - 22.0) / 38.0)
	if rest.is_empty() or room < 1: return
	_caption(y, "On frequency"); y += 22.0
	for a in rest.slice(0, room if rest.size() <= room else room - 1):
		_row(Rect2(0, y, w, 35), a, Color(UiKit.RAISED, 0.7), UiKit.LINE)
		UiKit.label(list, Rect2(12, y + 1, w - 20, 19), a.callsign, 15, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(list, Rect2(12, y + 17, w - 20, 16), _state(a), 12, UiKit.DIM); y += 38.0
	if rest.size() > room: UiKit.text(list, Vector2(4, y + 14), "and %d more" % (rest.size() - room + 1), 13, UiKit.DIM)

static func _level(a: Dictionary) -> int: return {"info": 0, "caution": 1, "warn": 1, "warning": 1}.get(str(a.get("level", "")), 2)

func _caption(y: float, s: String) -> void: UiKit.text(list, Vector2(2, y + 14), s, 14, UiKit.DIM)

func _row(r: Rect2, a: Aircraft, bg: Color, line: Color) -> void:
	var sel := a == Game.selected; var hov := _hover >= 0 and _hover < _rows.size() + 1 and _hover == _rows.size()
	UiKit.box(list, r, Color("143541") if sel else (bg.lightened(0.06) if hov else bg), 5, UiKit.ACCENT if sel else line, 2 if sel else 1); list.draw_rect(Rect2(3, r.position.y + 7, 3, r.size.y - 14), UiKit.ac_color(a))
	_rows.append({"r": r, "ac": a})

func _list_input(e: InputEvent) -> void:
	if not (e is InputEventMouse): return
	var h := -1
	for i in _rows.size(): if _rows[i].r.has_point(e.position): h = i
	if h != _hover: _hover = h; list.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h >= 0 else Control.CURSOR_ARROW; list.queue_redraw()
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and h >= 0: UiKit.click(); Game.select(_rows[h].ac)
	list.accept_event()
