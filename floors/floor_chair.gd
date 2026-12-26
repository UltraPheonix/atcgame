class_name FloorChair
extends TowerChair
## An office chair on one of the lower floors.
var floor_y := 0.0

func _physics_process(d: float) -> void:
	move_and_slide(); position.y = floor_y
	velocity = velocity.move_toward(Vector3.ZERO, d * 2.2); rotation.y += _spin * d; _spin = move_toward(_spin, 0.0, d * 2.5)
	if velocity.length() < 0.02: velocity = Vector3.ZERO; set_physics_process(false)
