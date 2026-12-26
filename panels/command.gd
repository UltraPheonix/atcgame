extends Control
## The command touchscreen of one desk (1000 x 1300). Everything the player says goes out from here: touch a caller, touch an
## instruction, fill in the blanks of the sentence, transmit. All four desks show the same brain (ui/composer.gd), so nothing is lost
## when the player walks from one to the next. See DESIGN.md, "Everything is worked on in-game screens".
##
##   top      title bar with the frequency, who is on the air, clean calls in a row, points, clock (command_head.gd)
##   rail     who calls or needs something soon, most urgent first (command_rail.gd)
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
	head = _area("head", Rect2(0, 0, 1000, 372)); rail = _area("rail", Rect2(16, 70, 968, 196)); talk = _area("talk", Rect2(16, 382, 968, 222))
	work = _area("work", Rect2(16, 616, 968, 474)); foot = _area("foot", Rect2(16, 1100, 968, 190)); idle = _area("idle", Rect2(16, 286, 968, 1000))
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	if position_id in [&"TWR", &"APP"]: strip = AirportStrip.new(); strip.position = Vector2(16, 286); strip.size = Vector2(968, 52); add_child(strip); idle.position.y += 62.0; idle.size.y -= 62.0
	_attach()

func _area(n: String, r: Rect2) -> Control:
	var a: Control = load("res://panels/command_%s.gd" % n).new(); a.panel = self; a.position = r.position; a.size = r.size; a.name = n.capitalize(); add_child(a)
	return a

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)

## The aircraft all command screens work on.
func ac() -> Aircraft: return brain.ac if brain != null else null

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
	brain.editing_changed.connect(func(_a): _fade = 0.0; _words()); brain.reply_changed.connect(_answer); brain.hint_changed.connect(foot.queue_redraw); brain.calls_changed.connect(rail.update)
	Bus.settings_changed.connect(refresh)
	refresh()

func refresh() -> void:
	var on := ac() != null
	for a in [talk, work, foot]: a.visible = on
	if strip != null: strip.allow = not on
	idle.visible = not on; rail.update(true); _words(); head.queue_redraw(); idle.queue_redraw()

func _words() -> void:
	talk.queue_redraw(); work.sync(); foot.queue_redraw(); talk.set_process(true)

func _answer() -> void: head.queue_redraw(); foot.queue_redraw(); foot.set_process(true); if brain.stack.is_empty(): talk.queue_redraw()

func _process(d: float) -> void:
	if brain == null: _attach(); return
	if not is_instance_valid(brain): brain = null; for a in [head, rail, talk, work, foot, idle]: a.brain = null; _tries = 0; return
	if not awake(): return
	if _fade < 1.0: _fade = minf(1.0, _fade + d * 9.0); work.modulate.a = 0.35 + 0.65 * _fade
	_t -= d
	if _t > 0.0: return
	_t = 0.25
	rail.update(); head.queue_redraw()
	if idle.visible: idle.queue_redraw()
	else:
		if brain.stack.is_empty(): talk.queue_redraw()
		foot.queue_redraw()
		if work.page() == "pick" and work.held == "" and brain.current_slot().kind in ["heading", "altitude", "traffic", "route"]: work.queue_redraw()
	if rail.lively(): rail.set_process(true)
