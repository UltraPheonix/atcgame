extends Control
## The command touchscreen of one desk (1000 x 1300). Everything the player says goes out from here: touch a caller, touch an
## instruction, fill in the blanks of the sentence, transmit. All four desks share one brain (ui/composer.gd), so nothing is lost when
## the player walks from one to the next, but a desk only talks to the planes on its own frequency: for any other plane it says where
## that one is and leads back to its own callers. See DESIGN.md, "Everything is worked on in-game screens".
##
## Easy to read from the chair: one line at the top always says what to do next, one key is brighter than all others, and rare things hide behind "More".
##   top      title bar, then the guide: step 1 who, 2 what, 3 check and send (command_head.gd)
##   rail     who calls or needs something soon: a big card while nobody is selected, a slim row otherwise (command_rail.gd)
##   card     the selected aircraft
##   sentence what will be said, blanks and values are keys (command_talk.gd)
##   work     instructions, pickers, all blanks at a glance (command_work.gd, command_pick.gd, command_map.gd)
##   foot     the pilot's answer, Correct, Transmit (command_foot.gd)

const REACH_M := 2.6
var position_id: StringName = &"TWR"
var brain: Node = null
var head: Control; var rail: Control; var talk: Control; var work: Control; var foot: Control; var idle: Control
var strip: AirportStrip = null        ## Tower and Approach: codes, wind and the worst warning of the runways, while nobody is selected (panels/airport_strip.gd)
var _screen: Node = null
var _t := 0.0
var _tries := 0
var _fade := 1.0

func setup(ctx: Dictionary) -> void: position_id = StringName(ctx.get("position", &"TWR"))

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	head = _area("head", Rect2(0, 0, 1000, 340)); rail = _area("rail", Rect2(16, 138, 968, 92)); talk = _area("talk", Rect2(16, 348, 968, 236))
	work = _area("work", Rect2(16, 594, 968, 496)); foot = _area("foot", Rect2(16, 1100, 968, 190)); idle = _area("idle", Rect2(16, 850, 968, 440))
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	if position_id in [&"TWR", &"APP"]: strip = AirportStrip.new(); strip.fs = 24; strip.position = Vector2(16, 786); strip.size = Vector2(968, 56); add_child(strip)
	_attach()

func _area(n: String, r: Rect2) -> Control:
	var a: Control = load("res://panels/command_%s.gd" % n).new(); a.panel = self; a.position = r.position; a.size = r.size; a.name = n.capitalize(); add_child(a)
	return a

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)

## The aircraft that is selected, at whatever desk.
func ac() -> Aircraft: return brain.ac if brain != null else null

## True when this desk can talk to the selected aircraft: it is on this frequency, and the player works here.
func mine() -> bool: return ac() != null and brain.pos == position_id

## False while nobody can see this screen: then it does nothing at all.
func awake() -> bool: return _screen == null or not is_instance_valid(_screen.on_screen) or _screen.on_screen.is_on_screen()

## True while the player is close enough to touch this screen (the shortcuts only work then).
func in_reach() -> bool:
	if _screen == null or not _screen.is_inside_tree(): return is_inside_tree()
	if _screen.get("focused") == true: return true
	var cam := get_tree().root.get_camera_3d()
	return cam != null and cam.global_position.distance_to(_screen.global_position) < REACH_M

func choose(a: Aircraft) -> void:
	if a == null: return
	if Game.is_player(a.controller): Game.set_active_position(a.controller)
	Game.select(a)
	if brain != null: brain.touches = 1

func _attach() -> void:
	brain = UiKit.composer()
	if brain == null or not brain.has_method("add_desk"):
		brain = null; _tries += 1
		if _tries < 5: return
		brain = load("res://ui/composer.gd").new(); add_child(brain)      # shown on its own, without the game around it
		if Game.selected != null: brain._on_select(Game.selected)
	brain.add_desk(self)
	for a in [head, rail, talk, work, foot, idle]: a.brain = brain
	brain.selection_changed.connect(func(_s): refresh()); brain.draft_changed.connect(_words); brain.commands_changed.connect(_words); brain.parameters_changed.connect(_words)
	brain.editing_changed.connect(func(_a): _fade = 0.0; _words()); brain.reply_changed.connect(_answer); brain.hint_changed.connect(_answer); brain.calls_changed.connect(rail.update)
	Bus.settings_changed.connect(refresh)
	refresh()

func refresh() -> void:
	var any := ac() != null; var on := mine()
	talk.visible = on; work.visible = any; idle.visible = not on
	if strip != null: strip.allow = not on
	rail.big = not any; rail.size.y = 92.0 if any else (638.0 if strip != null else 702.0); _fit(); rail.update(true); _words(); head.queue_redraw(); idle.queue_redraw()

## The pilot's answer needs room at the bottom only when there is one; without it the instructions get that room.
func _fit() -> void:
	var on := mine(); foot.visible = on or ac() != null and foot.tall()
	if ac() == null: return
	var h: float = foot.height(); var top := 1290.0 - h if on else 676.0; var y := 594.0 if on else 348.0
	if absf(foot.size.y - h) < 1.0 and absf(work.position.y - y) < 1.0: return
	foot.position.y = top; foot.size.y = h; work.position.y = y; work.size.y = top - 10.0 - y; work.queue_redraw(); foot.queue_redraw()

func _words() -> void:
	_fit(); head.queue_redraw(); talk.queue_redraw(); work.sync(); foot.queue_redraw(); talk.set_process(true)

func _answer() -> void: _fit(); head.queue_redraw(); foot.queue_redraw(); foot.set_process(true); if brain.stack.is_empty(): talk.queue_redraw()

func _process(d: float) -> void:
	if brain == null: _attach(); return
	if not is_instance_valid(brain):
		brain = null; _tries = 0
		for a in [head, rail, talk, work, foot, idle]: a.brain = null
		return
	if not awake(): return
	if _fade < 1.0: _fade = minf(1.0, _fade + d * 9.0); work.modulate.a = 0.35 + 0.65 * _fade
	_t -= d
	if _t > 0.0: return
	_t = 0.25
	rail.update(); head.queue_redraw(); _fit()
	if foot.visible: foot.queue_redraw()
	if not mine(): idle.queue_redraw(); work.queue_redraw()
	else:
		if brain.stack.is_empty(): talk.queue_redraw()
		if work.page() == "pick" and work.held == "" and brain.current_slot().kind in ["heading", "altitude", "traffic", "route"]: work.queue_redraw()
	if rail.lively(): rail.set_process(true)
