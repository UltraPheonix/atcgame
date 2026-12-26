class_name HwHub
extends Node
## One small node for all switches and lamps: asks them 5 times a second to look at the simulation (a few per frame, never all at once), and passes on
## the mouse wheel, turning by hand and letting go, which tower/player.gd does not know about. It appears by itself with the first switch.

const HZ := 5.0
static var _me: HwHub
static var _items: Array = []
static var _held: Hw
static var _aim: Hw
static var _known := {}
var _at := 0.0

static func join(n: Node) -> void:
	if not _items.has(n): _items.append(n)
	if not is_instance_valid(_me):
		_me = HwHub.new(); _me.name = "HwHub"; n.get_tree().root.add_child.call_deferred(_me)

static func leave(n: Node) -> void:
	_items.erase(n)
	if _held == n: _held = null
	if _aim == n: _aim = null

## The button stays down until the player lets go. False when nobody can let go (scripts, tests).
static func hold(h: Hw) -> bool:
	if not is_instance_valid(_me) or not _me.is_inside_tree() or DisplayServer.get_name() == "headless": return false
	_held = h; return true

static func holds(h: Hw) -> bool: return _held == h
static func aimed_at(h: Hw) -> bool: return _aim == h and is_instance_valid(h)

static func sound_exists(n: String) -> bool:
	if not _known.has(n): _known[n] = Sounds.T.has(n) and (Sounds.T[n][1] > 0 or ResourceLoader.exists("res://assets/audio/%s.%s" % [n, Sounds.T[n][0]]))
	return _known[n]

func _process(dt: float) -> void:
	var p: Object = Game.player; var t: Object = p.get("_thing") if is_instance_valid(p) else null; var a: Hw = t as Hw if is_instance_valid(t) else null
	if a != _aim:
		if is_instance_valid(_aim): _aim.look.hot(false)
		_aim = a
		if a: a.look.hot(true)
	if _items.is_empty(): return
	if Engine.get_process_frames() % 30 == 0: HwKit.join_tower()
	var from := int(_at); _at += minf(_items.size() * HZ * dt, _items.size())
	for i in range(from, int(_at)):
		if _items.is_empty(): return
		var n: Node = _items[i % _items.size()]; n.poll()
	if _at >= _items.size(): _at = fmod(_at, _items.size())

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if is_instance_valid(_held) and _held.wants_drag(): _held.drag((e.screen_relative.x - e.screen_relative.y) / 420.0); get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton:
		if not e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _let_go()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and is_instance_valid(_aim) and _aim.wants_scroll():
			_aim.scroll(e.button_index == MOUSE_BUTTON_WHEEL_UP); get_viewport().set_input_as_handled()
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT and is_instance_valid(_aim) and _aim.wants_drag(): _held = _aim     # the click itself still arrives at the knob
	elif e is InputEventKey and not e.pressed and e.is_action_released("use"): _let_go()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _let_go()

func _let_go() -> void:
	var h := _held; _held = null
	if is_instance_valid(h): h.release()
