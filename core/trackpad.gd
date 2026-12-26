class_name Trackpad
extends Node
## Two fingers on a Mac trackpad. macOS does not send wheel clicks for them but its own "pan" and "pinch" events, which nothing in the game listens to.
## This node turns them into what the hand means: a dial in front of the player turns (fingers up or right = right), binoculars zoom, a pinch brings a
## screen closer, and everything else gets ordinary wheel clicks. Menus with a real ScrollContainer handle the fingers by themselves.

const NOTCH := 1.7                       ## pan units for one wheel click (1 unit = 33 points of finger travel)
const KNOB := 0.9                        ## for one step of a knob
const PAUSE := 160                       ## ms without an event: a new movement of the fingers
var _sum := 0.0
var _mag := 0.0
var _last := 0
var _stepped := false                    ## a switch with positions moves once for each movement of the fingers, not five times

func _init() -> void:
	name = "Trackpad"; process_mode = Node.PROCESS_MODE_ALWAYS

func _input(e: InputEvent) -> void:
	if e is InputEventPanGesture: _pan(e)
	elif e is InputEventMagnifyGesture: _pinch(e)

func _player() -> Object:
	return Game.player if Game.state == Game.State.SHIFT and is_instance_valid(Game.player) else null

func _pan(e: InputEventPanGesture) -> void:
	var now := Time.get_ticks_msec()
	if now - _last > PAUSE: _sum = 0.0; _stepped = false
	_last = now; var p := _player(); var h: Hw = HwHub.aim() if p != null and p.focused_panel_id == "" and not p.binoculars_on else null
	if h != null and h.wants_scroll():
		_sum += e.delta.y - e.delta.x; var need := KNOB if h.kind == "knob" else (NOTCH * 2.5 if _stepped else KNOB)
		while absf(_sum) >= need:
			h.scroll(_sum > 0.0); _sum -= need * signf(_sum); _stepped = true
			if h.kind != "knob": _sum = 0.0
		get_viewport().set_input_as_handled(); return
	if p != null and p.binoculars_on: p.pinch(pow(1.05, clampf(e.delta.y, -6.0, 6.0))); get_viewport().set_input_as_handled(); return
	if _by_itself(): return
	_sum += e.delta.y
	while absf(_sum) >= NOTCH: _wheel(_sum < 0.0); _sum -= NOTCH * signf(_sum)
	get_viewport().set_input_as_handled()

func _pinch(e: InputEventMagnifyGesture) -> void:
	var p := _player(); if p == null or e.factor <= 0.0: return
	get_viewport().set_input_as_handled(); var now := Time.get_ticks_msec()
	if now - _last > PAUSE: _mag = 0.0
	_last = now; _mag += log(e.factor)
	if p.focused_panel_id == "" and not p.binoculars_on:
		if _mag > 0.15 and p._panel != null: _mag = 0.0; p.focus_panel(p._panel.id)      # towards a screen: lean in
		return
	if p.focused_panel_id != "" and p.has_own_zoom(p._tower.panels[p.focused_panel_id]):
		while absf(_mag) >= 0.165: _wheel(_mag > 0.0); _mag -= 0.165 * signf(_mag)             # a radar or a map: its own zoom, 1.18 a click
	else: p.pinch(e.factor)

## The pointer is over something that understands the fingers itself.
func _by_itself() -> bool:
	var c: Node = get_viewport().gui_get_hovered_control()
	while c is Control:
		if c is ScrollContainer or c is RichTextLabel or c is ItemList or c is Tree or c is TextEdit or c.has_meta("pan"): return true
		c = c.get_parent()
	return false

func _wheel(up: bool) -> void:
	for down in [true, false]:
		var b := InputEventMouseButton.new(); b.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN; b.pressed = down; b.factor = 1.0
		b.position = get_viewport().get_mouse_position(); b.global_position = b.position; get_viewport().push_input(b, true)
