class_name TowerChair
extends CharacterBody3D
## An office chair on castors: rolls when bumped into, and glides to its desk when somebody sits down.

var pos_id: StringName
var occupied := false
var tower: Node3D
var _desk: Transform3D          ## where it stands while in use (tower space)
var _tw: Tween
var _spin := 0.0

func setup(t: Node3D, id: StringName, visual: Node3D, idle: Transform3D, desk: Transform3D) -> void:
	tower = t; pos_id = id; name = "Chair_" + String(id); transform = idle; _desk = desk
	collision_layer = 1; collision_mask = 1 | 32; motion_mode = CharacterBody3D.MOTION_MODE_FLOATING; set_meta("chair", self)
	add_child(visual); visual.rotation.y = randf_range(-0.2, 0.2)
	var cs := CollisionShape3D.new(); var c := CylinderShape3D.new(); c.radius = 0.25; c.height = 0.85; cs.shape = c; cs.position.y = 0.50; add_child(cs)
	var it := Interactable.new("Sit down"); it.name = "Sit"; var s := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(0.58, 1.1, 0.58); s.shape = b; s.position.y = 0.75; it.add_child(s); add_child(it)
	it.used.connect(func(p): if p.has_method("sit"): p.sit(self))
	set_physics_process(false)

func has_desk() -> bool:
	return not String(pos_id).begins_with("SPARE")

func push(v: Vector3) -> void:
	if occupied: return
	velocity = Vector3(v.x, 0, v.z).limit_length(1.6); _spin = randf_range(-1.5, 1.5); set_physics_process(true)

func _physics_process(d: float) -> void:
	move_and_slide(); position.y = Airport.CAB_FLOOR_Y if position.y > Airport.CAB_FLOOR_Y - 1.0 else Airport.RADAR_FLOOR_Y
	velocity = velocity.move_toward(Vector3.ZERO, d * 2.2); rotation.y += _spin * d; _spin = move_toward(_spin, 0.0, d * 2.5)
	if velocity.length() < 0.02: velocity = Vector3.ZERO; set_physics_process(false)

## Rolls under the person; returns the eye position to use (tower space).
func take() -> void:
	occupied = true; set_physics_process(false); $Sit.enabled = false; $Sit.collision_layer = 0; collision_layer = 0
	if has_desk(): _glide(_desk)

func leave() -> void:
	occupied = false; $Sit.enabled = true; $Sit.collision_layer = 8
	if has_desk():
		var b := _desk.translated_local(Vector3(0.62, 0, 0.55)); b.basis = b.basis * Basis(Vector3.UP, -0.5); _glide(b)
	else: collision_layer = 1

func _glide(t: Transform3D) -> void:
	if _tw: _tw.kill()
	_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT); _tw.tween_property(self, "transform", t, 0.55)
	if not occupied: _tw.tween_callback(func(): collision_layer = 1)
