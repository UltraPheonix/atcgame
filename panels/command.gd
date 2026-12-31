extends Control
## The radio glass of one desk and the metal under it. Everything the player says goes out from here: choose a plane, choose an order, change a word, and press the bar "Say it" on the metal (or Space).
## All desks share one brain (ui/composer.gd), so nothing is lost when the player walks from one to the next, but a desk only talks to the planes on its own frequency. What stands on the glass and
## is touched there: talk_page.gd.

const REACH_M := 2.6
var position_id: StringName = &"TWR"
var brain: Node = null
var page: Control
var _screen: Node = null
var _t := 0.0
var _tries := 0

func setup(ctx: Dictionary) -> void: position_id = StringName(ctx.get("position", &"TWR"))

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	_many += 1; _nr = _many; page = load("res://panels/talk_page.gd").new(); page.panel = self; page.size = size; page.name = "Page"; add_child(page)
	_attach()

func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)

## The metal strip under this glass (core/control_strip.gd): the short words that need no form, and the one bar that sends. It lights only when something is chosen and nothing is missing.
func controls() -> Array:
	var key := func(id: String, t: String, press: Callable, dim: Callable) -> Dictionary: return {"id": id, "text": t, "press": press, "dim": dim}
	return [
		{"kind": "keys", "id": "words", "keys": [key.call("roger", "Roger", _word.bind("ROGER"), _cannot.bind("ROGER")), key.call("stand_by", "Stand by", _word.bind("STANDBY"), _cannot.bind("STANDBY")), key.call("say_again", "Say again", _word.bind("SAY_AGAIN"), _cannot.bind("SAY_AGAIN")),
			key.call("light", "Light signal", _word.bind("LIGHT"), _cannot.bind("LIGHT")), key.call("erase", "Erase all", erase, func(): return brain == null or brain.stack.is_empty())]},
		{"kind": "bar", "id": "say_it", "text": func(): return "Show it" if brain != null and brain.stack.any(func(c): return c.t == "LIGHT") else "Say it", "note": "Space key", "ready": ready_to_say, "press": transmit},
		{"kind": "knob", "id": "volume", "text": "Volume", "min": 0.0, "max": 10.0, "step": 0.5, "read": func(): return Radio.channels[position_id].volume if Radio.channels.has(position_id) else 7.0, "write": func(v: float): PanelCommon.radio_box("volume", position_id, v)}]

func ready_to_say() -> bool: return brain != null and mine() and brain.ready_to_send()
func _cannot(t: String) -> bool: return brain == null or not mine() or page.no(t) != "" and brain.cmd_of(t).is_empty()
func _word(t: String) -> void:
	if not _somebody(): return
	brain.touches += 1; page.say(t)
func erase() -> void: if brain != null and not brain.stack.is_empty(): brain.touches += 1; brain.erase()
func _somebody() -> bool:
	if brain == null: return false
	if ac() == null: brain.flash("Touch a plane first"); return false
	if not mine(): brain.flash("%s is not on this frequency" % ac().callsign); return false
	return true

## The only way out. A word that is still missing opens instead, so nobody has to look for what is wrong.
func transmit() -> void:
	if not _somebody(): return
	if brain.stack.is_empty(): brain.flash("Choose what to say first"); return
	brain.touches += 1; if brain.entry != "": brain.accept_entry()
	if brain.open_count() > 0: for c in brain.stack: var l: Array = brain.open_blanks(c); if not l.is_empty(): brain.open_blank(c.t, l[0].key); UiKit.click("error"); return
	brain.transmit()

## The aircraft that is selected, at whatever desk.
func ac() -> Aircraft: return brain.ac if brain != null else null

## True when this desk can talk to the selected aircraft: it is on this frequency, and the player works here.
func mine() -> bool: return ac() != null and brain.pos == position_id

## False while nobody can see this screen: then it does nothing at all.
func awake() -> bool: return _screen == null or not is_instance_valid(_screen) or _screen.seen()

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
	brain.add_desk(self); page.brain = brain
	for s in [brain.draft_changed, brain.commands_changed, brain.parameters_changed, brain.reply_changed, brain.hint_changed, brain.calls_changed]: s.connect(show_now if s != brain.calls_changed else page.update)
	brain.selection_changed.connect(func(_s): refresh()); brain.editing_changed.connect(func(_a): show_now()); Bus.settings_changed.connect(refresh); Bus.radio_message.connect(func(_m): _missed = maxi(_missed, 1 + _nr % 4); if _screen == null or not awake(): show_now())
	refresh()

func refresh() -> void: page.update(true)

## Draws the page again, or as soon as somebody can see it. What came over the radio is not drawn on all four desks in the same picture.
func show_now() -> void:
	if _screen != null and is_instance_valid(_screen) and _screen.hidden(): _missed = 1
	else: _missed = 0; page.queue_redraw()
var _missed := 0                         ## pictures until it is drawn again, 0 = up to date
var _nr := 0
static var _many := 0

func _process(d: float) -> void:
	if brain == null: _attach(); return
	if not is_instance_valid(brain): brain = null; page.brain = null; _tries = 0; return
	if not awake(): return
	if _missed > 0: _missed -= 1; if _missed == 0: page.queue_redraw()
	_t -= d
	if _t > 0.0: return
	_t = 0.25; page.update()      # the waiting times, and what the planes do; everything else says so itself (_attach)
