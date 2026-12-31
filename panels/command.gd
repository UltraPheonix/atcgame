extends Control
## The radio screen of one desk. Everything the player says goes out from here: choose a caller, choose an order, fill in what is open, press Transmit on the metal
## below. All desks share one brain (ui/composer.gd), so nothing is lost when the player walks from one to the next, but a desk only talks to the planes on its own
## frequency. What is drawn and touched: command_page.gd, with command_pick.gd for the larger choices.

const REACH_M := 2.6
const PAGE := preload("res://panels/command_page.gd")
## The six usual orders of each desk on the metal: [engraving, orders it stands for, the first that is possible counts]
const KEYS := {
	&"DEL": [["Clearance", ["CLEARANCE"]], ["Say again", ["SAY_AGAIN"]], ["Hand off", ["CONTACT"]]],
	&"GND": [["Push back", ["PUSHBACK"]], ["Taxi", ["TAXI", "TAXI_GATE"]], ["Give way", ["GIVE_WAY"]], ["Stop", ["HOLD_POSITION"]], ["Go on", ["CONTINUE_TAXI", "CROSS"]], ["Hand off", ["CONTACT"]]],
	&"TWR": [["Land", ["LAND"]], ["Take-off", ["TAKEOFF"]], ["Line up", ["LUAW"]], ["Cross", ["CROSS"]], ["Break off", ["GO_AROUND", "CANCEL_TAKEOFF"]], ["Hand off", ["CONTACT"]]],
	&"APP": [["Heading", ["HEADING"]], ["Height", ["ALTITUDE"]], ["Speed", ["SPEED"]], ["Point", ["DIRECT"]], ["Approach", ["APPROACH"]], ["Hand off", ["CONTACT"]]],
}
var position_id: StringName = &"TWR"
var house: Control = null                ## the long glass of a desk (panels/work.gd): then this has no picture of its own, its pages stand there where the layout wants them
var pages: Array = []                    ## what shows this talk; the first of them is `page`
var brain: Node = null
var page: Control
## older names of its parts
var head: Control: 
	get: return page
var rail: Control:
	get: return page
var talk: Control:
	get: return page
var work: Control:
	get: return page
var foot: Control:
	get: return page
var _screen: Node = null
var _t := 0.0
var _hear := 0.0
var _tries := 0

func setup(ctx: Dictionary) -> void: position_id = StringName(ctx.get("position", &"TWR"))

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	_many += 1; _nr = _many
	if house == null: page = PAGE.new(); page.size = size; page.name = "Page"; pages = [page]; add_child(page)
	else: page = pages[0]; mouse_filter = Control.MOUSE_FILTER_IGNORE; clip_contents = false
	for p in pages: p.panel = self
	_attach()

func _draw() -> void: if house == null: draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	var l: Array = KEYS[position_id].map(func(k): return {"id": "say_" + str(k[0]).to_lower().replace(" ", "_").replace("-", "_"), "text": k[0], "press": func(): _order(k[1]), "lamp": func(): return _lamp(k[1])})
	return [
		{"kind": "keys", "id": "orders", "cols": 3, "keys": l},
		{"kind": "list", "id": "value", "text": "Fill in", "say": func(): return _knob_says(), "write": func(d: int): page.turn(d), "press": func(): page.accept()},
		{"kind": "knob", "id": "volume", "text": "Volume", "min": 0.0, "max": 10.0, "step": 0.5, "read": func(): return Radio.channels[position_id].volume if Radio.channels.has(position_id) else 7.0, "write": func(v: float): PanelCommon.radio_box("volume", position_id, v)},
		{"kind": "wide", "id": "transmit", "text": "Transmit", "press": transmit}]

func _possible(l: Array) -> Dictionary:
	if brain == null or not mine(): return {}
	var first := {}
	for t in l:
		var d: Dictionary = brain.desc(t)
		if d.is_empty(): continue
		if d.enabled: return d
		if first.is_empty(): first = d
	return first

func _order(l: Array) -> void:
	if brain == null: return
	if ac() == null: brain.flash("Choose a plane first"); return
	if not mine(): brain.flash("%s is not on this frequency" % ac().callsign); return
	var d := _possible(l)
	if d.is_empty(): brain.flash("Not possible for %s now" % ac().callsign); return
	brain.touches += 1; page.say(d.t)

## White: part of the call. Orange: what fits now.
func _lamp(l: Array) -> String:
	if brain == null or not mine(): return ""
	if brain.stack.any(func(c): return c.t in l): return "white"
	var d := _possible(l); return "amber" if not d.is_empty() and d.enabled and d.get("primary", false) and brain.stack.is_empty() and PanelCommon.guide(d.t) == 2 else ""

func _knob_says() -> String:
	var s: Dictionary = brain.current_slot() if brain != null and mine() else {}
	return "Turn: %s. Press: next" % str(s.label).to_lower() if not s.is_empty() else "Fills in the open word"

func transmit() -> void:
	if brain == null: return
	if ac() == null: brain.flash("Choose a plane first"); return
	if not mine(): brain.flash("%s is not on this frequency" % ac().callsign); return
	if brain.stack.is_empty(): brain.flash("Choose an order first"); return
	brain.touches += 1; if brain.entry != "": brain.accept_entry()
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
	brain.add_desk(self); for p in pages: p.brain = brain
	for s in [brain.draft_changed, brain.commands_changed, brain.parameters_changed, brain.reply_changed, brain.hint_changed, brain.calls_changed]: s.connect(show_now if s != brain.calls_changed else page.update)
	brain.selection_changed.connect(func(_s): refresh()); brain.editing_changed.connect(func(_a): show_now()); Bus.settings_changed.connect(refresh); Bus.radio_message.connect(func(_m): _missed = maxi(_missed, 1 + _nr % 4); if _screen == null or not awake(): show_now())
	refresh()

func refresh() -> void: page.update(true)

## Draws the page again, or as soon as somebody can see it. What came over the radio is not drawn on all four desks in the same picture.
func show_now() -> void:
	if _screen != null and is_instance_valid(_screen) and _screen.hidden(): _missed = 1
	else: _missed = 0; _again()
func _again() -> void:
	for p in pages: p.list = page.list; p.queue_redraw()
	if house != null: house.arrange_soon()
var _missed := 0                         ## pictures until it is drawn again, 0 = up to date
var _nr := 0
static var _many := 0

func _process(d: float) -> void:
	if brain == null: _attach(); return
	if not is_instance_valid(brain):
		brain = null; _tries = 0; for p in pages: p.brain = null
		return
	if not awake(): return
	if _missed > 0: _missed -= 1; if _missed == 0: _again()
	_hear += d; if _hear > 0.05: _hear = 0.0; page.listen(); if page.levels.size() > 0 and page.levels[-1] > 0.0: page.meter.queue_redraw()
	_t -= d
	if _t > 0.0: return
	_t = 0.25; page.update(); var sec := int(Sim.hour * 3600.0) * 2 + int(Game.hovered != null) # the clock and the waiting times; everything else says so itself (_attach)
	if sec != _sec: _sec = sec; (page.waits if house != null else page).queue_redraw()
var _sec := -1
