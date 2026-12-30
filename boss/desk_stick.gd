class_name DeskStick
extends Hw
## The joystick of the cameras: a real stick that leans under the hand and springs back. Pull it with the mouse (hold and move), or click a side, or turn with Q and E and the wheel:
## every step leans it for a moment. Built like the other controls (Hw), so aiming, prompts and sounds work the same way. Its model is the piece "stick" of the boss desk.

const LEAN := deg_to_rad(17.0)
var steer := Callable()                  ## (Vector2, dt) while it leans; x to the right, y away from the user
var at := Vector2.ZERO                   ## how far it leans now, -1..1
var _to := Vector2.ZERO
var _left := 0.0                         ## s it still leans after a click
var _grip := false
var _pull := Vector2.ZERO
var _arm: Node3D

static func make_stick(arm: Node3D, o := {}) -> DeskStick:
	var s := DeskStick.new(); o.merge({"strip": "l", "endless": true}); s._setup("knob", o); s.look.body.mesh = null; s.look.letters.mesh = null; s.look.foot = 0.026
	var c: CollisionShape3D = s.get_child(0); (c.shape as BoxShape3D).size = Vector3(0.056, 0.056, 0.056); c.position = Vector3(0, 0, 0.028); s.look.box = AABB(Vector3(-0.028, -0.028, 0), Vector3(0.056, 0.056, 0.056)); s.look.set_meta("rect", Rect2(-0.031, -0.031, 0.062, 0.062)); s.size = Vector2(0.062, 0.062)
	s._arm = arm; s.add_child(arm); s._lean(); return s

func dial() -> bool: return true
func sides() -> Array: return ["left", "right"]
func wants_drag() -> bool: return false
func turn(way: int) -> bool: lean(Vector2(way, 0)); return true
func scroll(up: bool) -> void: lean(Vector2(0, 1 if up else -1))
func push() -> void: pass
## Leans it for a moment
func lean(to: Vector2, s := 0.28) -> void:
	if not enabled: return
	if _to != to or _left <= 0.0: _sound("on", 4.0, 0.8)
	_to = to.limit_length(1.0); _left = s; set_process(true); moved.emit(_to)
func use_at(p := Vector2.INF, player = null) -> void:
	if not enabled: return
	_grip = player != null and is_inside_tree() and DisplayServer.get_name() != "headless"; _pull = Vector2.ZERO
	lean((p / 0.018).limit_length(1.0) if p != Vector2.INF and p.length() > 0.005 else Vector2.RIGHT); used.emit(player)

func _input(e: InputEvent) -> void:
	if not _grip: return
	if e is InputEventMouseMotion: _pull += e.screen_relative / 90.0; _pull = _pull.limit_length(1.0); _to = Vector2(_pull.x, -_pull.y); set_process(true); get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and not e.pressed or e is InputEventKey and not e.pressed: _grip = false; _left = 0.0

func _process(dt: float) -> void:
	_left -= dt; var goal := _to if _grip or _left > 0.0 else Vector2.ZERO; at = at.move_toward(goal, dt * 9.0); _lean()
	if at != Vector2.ZERO and steer.is_valid(): steer.call(at, dt)
	if at == Vector2.ZERO and not _grip and _left <= 0.0: _to = Vector2.ZERO; set_process(false)
func _lean() -> void: _arm.basis = Basis(Vector3(-at.y, at.x, 0).normalized(), at.length() * LEAN) * Basis(Vector3.RIGHT, PI * 0.5) if at != Vector2.ZERO else Basis(Vector3.RIGHT, PI * 0.5)
