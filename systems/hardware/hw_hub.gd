class_name HwHub
extends Node
## One small node for all switches and lamps: asks those around the player 5 times a second to look at the simulation (a few per frame, never all at once), the ones in
## other rooms and on other floors every two seconds and at once when somebody comes near; and passes on
## the mouse wheel, turning by hand and letting go, which tower/player.gd does not know about. It appears by itself with the first switch.

const HZ := 5.0
const NEAR := 14.0                   ## m to the side, and
const STOREY := 3.3                  ## m up or down: farther away, on another floor or behind the back nobody can tell where a switch stands
const FAR_EVERY := 8                 ## the ones far away: every so many rounds of _sort, four rounds a second
static var _me: HwHub
static var _items: Array = []
static var _held: Hw
static var _aim: Hw
static var _held_t := 0.0            ## s the button is down on a dial without moving: after a moment it turns on by itself
static var _ran := false
static var _slip := Vector2.ZERO      ## how far the mouse has moved since the button went down on a knob
const SLIP := 6.0                    ## pixels a finger moves during a click without meaning it
static var _known := {}
static var _last := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _at := 0.0
static var _near: Array = []
static var _is_near := {}
var _sorted := 0.0
var _round := 0

static func join(n: Node) -> void:
	if not _items.has(n): _items.append(n)
	if not is_instance_valid(_me):
		_me = HwHub.new(); _me.name = "HwHub"; n.get_tree().root.add_child.call_deferred(_me)

static func leave(n: Node) -> void:
	_items.erase(n); if _is_near.erase(n): _near.erase(n)
	if _held == n: _held = null
	if _aim == n: _aim = null

## The button stays down until the player lets go. False when nobody can let go (scripts, tests).
static func hold(h: Hw) -> bool:
	if not is_instance_valid(_me) or not _me.is_inside_tree() or DisplayServer.get_name() == "headless": return false
	_held = h; return true

static func holds(h: Hw) -> bool: return _held == h
const WAIT := 0.45                   ## s before a held dial starts to run, then RUN steps per second
const RUN := 11.0
static func aim() -> Hw: return _aim if is_instance_valid(_aim) else null
static func aimed_at(h: Hw) -> bool: return _aim == h and is_instance_valid(h)

## The click of a switch, from where it is: "sys_<kind>_on" or "_off" of audio/sounds.gd when that catalogue has it, else our own from
## assets/switchgear/sounds. Without either it is silent. Nothing is played in headless runs.
const LOUD := {"breaker": -7.0, "breaker_big": -3.0, "toggle": -13.0, "toggle_guard": -11.0, "cover": -12.0, "button": -14.0, "button_latch": -13.0, "mushroom": -7.0, "rotary": -11.0, "key": -11.0, "knob": -20.0, "rocker": -11.0, "call_point": -6.0, "lever": -9.0}
static var heard: Array = []         ## the last clicks, for tests
static func click(kind: String, way: String, at: Vector3, vol := 0.0, pitch := 1.0) -> void:
	heard.append(kind + "_" + way)
	if heard.size() > 40: heard = heard.slice(20)
	if not is_instance_valid(_me) or not _me.is_inside_tree(): return
	var a := _me.get_node_or_null("/root/Audio")
	if a == null or not a.get("live"): return
	if sound_exists("sys_%s_%s" % [kind, way]): a.play_at("sys_%s_%s" % [kind, way], at, vol, pitch); return
	var s := stream(kind, way); var now := Time.get_ticks_msec()
	if s == null or now - _last < 28: return          # a knob turned fast
	_last = now
	while _me._voices.size() < 5:
		var n := AudioStreamPlayer3D.new(); n.bus = &"Effects"; n.unit_size = 2.0; n.max_db = 3.0; n.max_distance = 45.0; n.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE; n.attenuation_filter_cutoff_hz = 9000.0; n.attenuation_filter_db = -12.0; _me.add_child(n); _me._voices.append(n)
	var p: AudioStreamPlayer3D = _me._voices.pop_front(); _me._voices.append(p); p.stream = s; p.volume_db = float(LOUD.get(kind, -10.0)) + vol; p.pitch_scale = pitch * randf_range(0.97, 1.03); p.global_position = at; p.play()

static func stream(kind: String, way: String) -> AudioStream:
	var path := "res://assets/switchgear/sounds/%s_%s.wav" % [kind, way]
	if not _known.has(path): _known[path] = load(path) if ResourceLoader.exists(path) else null
	return _known[path]

static func sound_exists(n: String) -> bool:
	if not _known.has(n): _known[n] = Sounds.T.has(n) and (Sounds.T[n][1] > 0 or ResourceLoader.exists("res://assets/audio/%s.%s" % [n, Sounds.T[n][0]]))
	return _known[n]

func _process(dt: float) -> void:
	var p: Object = Game.player; var t: Object = p.get("_thing") if is_instance_valid(p) else null; var a: Hw = t as Hw if is_instance_valid(t) else null
	if a != _aim:
		if is_instance_valid(_aim): _aim.look.hot(false)
		_aim = a
		if a: a.look.hot(true)
	if is_instance_valid(_held) and Game.state in [Game.State.PAUSED, Game.State.REPORT]: _let_go(false)
	if is_instance_valid(_held) and _held.kind == "knob" and _held.has_meta("click") and not _held.has_meta("drag"):
		var before := _held_t; _held_t += dt
		for i in maxi(0, floori((_held_t - WAIT) * RUN)) - maxi(0, floori((before - WAIT) * RUN)): var at: Vector2 = _held.get_meta("click"); _ran = true; _held.turn(1 if at == Vector2.INF or at.x >= 0.0 else -1)
	if _items.is_empty(): return
	if Engine.get_process_frames() % 30 == 0: HwKit.join_tower()
	_sort(dt)
	var from := int(_at); _at += minf(_near.size() * HZ * dt, _near.size())
	for i in range(from, int(_at)):
		if _near.is_empty(): return
		var n: Node = _near[i % _near.size()]; n.poll()
	if _at >= _near.size(): _at = fmod(_at, maxf(_near.size(), 1.0))

## Who is near the eye? A few are looked at per picture, everybody four times a second.
func _sort(dt: float) -> void:
	var cam := get_viewport().get_camera_3d(); var eye := cam.global_position if cam != null else Vector3.ZERO; var look := -cam.global_basis.z if cam != null else Vector3.ZERO; var from := int(_sorted); _sorted += minf(_items.size() * 4.0 * dt, _items.size())
	for i in range(from, int(_sorted)):
		if _items.is_empty(): return
		var n: Node3D = _items[i % _items.size()]; var d := n.global_position - eye; var close := cam == null or (absf(d.y) < STOREY and d.x * d.x + d.z * d.z < NEAR * NEAR and (d.dot(look) > -0.6 or d.length_squared() < 1.5))
		if close != _is_near.has(n):
			if close: _is_near[n] = true; _near.append(n); n.poll()
			else: _is_near.erase(n); _near.erase(n)
		elif not close and (_round + i) % FAR_EVERY == 0: n.poll()
	if _sorted >= _items.size(): _sorted = fmod(_sorted, maxf(_items.size(), 1.0)); _round += 1

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if is_instance_valid(_held) and _held.wants_drag():
			_slip += e.screen_relative; var by: Vector2 = e.screen_relative if _held.has_meta("drag") else _slip
			if _held.has_meta("drag") or _slip.length() > SLIP: _held.drag((by.x - by.y) / 420.0)
			get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton:
		if not e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _let_go()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and is_instance_valid(_aim) and _aim.wants_scroll():
			_aim.scroll(e.button_index == MOUSE_BUTTON_WHEEL_UP); get_viewport().set_input_as_handled()
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT and is_instance_valid(_aim) and _aim.wants_drag(): _held = _aim; _held_t = 0.0; _ran = false; _slip = Vector2.ZERO     # the click itself still arrives at the knob
	elif e is InputEventKey and not e.pressed and e.is_action_released("use"): _let_go()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _let_go(false)

func _let_go(meant := true) -> void:
	var h := _held; _held = null
	if is_instance_valid(h):
		if _ran and h.has_meta("click"): h.remove_meta("click")          # it has turned already
		h.release(meant)
	_ran = false
