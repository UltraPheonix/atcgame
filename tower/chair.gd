class_name TowerChair
extends CharacterBody3D
## An office chair on castors: rolls when bumped into, and glides to its desk when somebody sits down close to it. Whoever sits in it can roll
## through the room (player.gd moves it with ride()); it stays where it was left.

var pos_id: StringName
var occupied := false
var tower: Node3D
var _desk: Transform3D          ## where it stands while in use (tower space)
var _tw: Tween
var _spin := 0.0

func setup(t: Node3D, id: StringName, visual: Node3D, idle: Transform3D, desk: Transform3D) -> void:
	tower = t; pos_id = id; name = "Chair_" + String(id); transform = idle; _desk = desk
	collision_layer = 1; collision_mask = 1 | 32; motion_mode = CharacterBody3D.MOTION_MODE_FLOATING; set_meta("chair", self)
	add_child(visual); visual.rotation.y = clampf(angle_difference(idle.basis.get_euler().y, desk.basis.get_euler().y), -0.2, 0.2)      # a little towards its desk: turned by chance the back stood before a screen
	var cs := CollisionShape3D.new(); var c := CylinderShape3D.new(); c.radius = 0.25; c.height = 0.85; cs.shape = c; cs.position.y = 0.50; add_child(cs)
	var it := Interactable.new("Sit down"); it.name = "Sit"; var s := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(0.58, 1.1, 0.58); s.shape = b; s.position.y = 0.75; it.add_child(s); add_child(it)
	it.used.connect(func(p): if p.has_method("sit"): p.sit(self))
	set_physics_process(false)

const NEAR_DESK := 1.5         ## m: from here it still belongs to its desk

## Close enough to its desk to slide back there by itself?
func near_desk() -> bool:
	return has_desk() and absf(position.y - _desk.origin.y) < 0.5 and Vector2(position.x - _desk.origin.x, position.z - _desk.origin.z).length() < NEAR_DESK

## Carries somebody: stands under that person and turns with the way they look. Global space.
func ride(at: Vector3, yaw: float, d: float) -> void:
	if _tw: _tw.kill(); _tw = null
	var k := 1.0 - exp(-d * 9.0); var g := global_position; g.x = lerpf(g.x, at.x, k); g.z = lerpf(g.z, at.z, k); g.y = at.y
	global_position = g; global_rotation.y = lerp_angle(global_rotation.y, yaw, 1.0 - exp(-d * 5.0))

func has_desk() -> bool:
	return not String(pos_id).begins_with("SPARE")

func push(v: Vector3) -> void:
	if occupied: return
	velocity = Vector3(v.x, 0, v.z).limit_length(1.6); _spin = randf_range(-1.5, 1.5); set_physics_process(true)

func _physics_process(d: float) -> void:
	var from := position; var low := _floor(); move_and_slide(); var now := _floor()
	if now < -90.0 or absf(now - low) > 0.03: position = from; velocity *= -0.25          # a step, the stairs or the edge of the owner's platform: castors stop there
	else: position.y = now
	velocity = velocity.move_toward(Vector3.ZERO, d * 2.2); rotation.y += _spin * d; _spin = move_toward(_spin, 0.0, d * 2.5)
	if velocity.length() < 0.02: velocity = Vector3.ZERO; set_physics_process(false)

## Height of the floor under the castors: one desk stands on a step of its own.
func _floor() -> float:
	var at := global_position; var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.3, 0), at - Vector3(0, 0.5, 0), 1, [get_rid()]))
	return -99.0 if hit.is_empty() else tower.to_local(hit.position).y

## Rolls under the person; returns the eye position to use (tower space).
func take() -> void:
	occupied = true; set_physics_process(false); $Sit.enabled = false; $Sit.collision_layer = 0; collision_layer = 0
	create_tween().tween_property(get_child(0), "rotation:y", 0.0, 0.5)      # straight under whoever sits in it
	if near_desk(): _glide(_desk)

## stay: it was rolled somewhere and remains there
func leave(stay := false) -> void:
	occupied = false; $Sit.enabled = true; $Sit.collision_layer = 8
	if stay or has_desk() and not near_desk(): # solid again as soon as the person has stepped away
		get_tree().create_timer(0.7).timeout.connect(func(): if is_instance_valid(self) and not occupied: collision_layer = 1)
	elif has_desk():
		var b := _desk.translated_local(Vector3(0.62, 0, 0.55)); b.basis = b.basis * Basis(Vector3.UP, -0.5); _glide(b)
	else: collision_layer = 1

func _glide(t: Transform3D) -> void:
	if _tw: _tw.kill()
	_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT); _tw.tween_property(self, "transform", t, 0.55)
	if not occupied: _tw.tween_callback(func(): collision_layer = 1)
