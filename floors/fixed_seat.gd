class_name FixedSeat
extends TowerChair
## Somewhere to sit that does not move: sofa, bench, armchair. The seat of the eyes comes from tower.extra_seats.

func place(t: Node3D, id: StringName, words: String, at: Transform3D) -> void:
	tower = t; pos_id = id; name = "Seat_" + String(id); transform = at; _desk = at; collision_layer = 0; collision_mask = 0; set_meta("fixed", true); set_physics_process(false)
	var i := Interactable.new(words); i.name = "Sit"; var s := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(0.62, 0.95, 0.62); s.shape = b; s.position.y = 0.48; i.add_child(s); add_child(i)
	i.used.connect(func(p: Node) -> void: if p.has_method("sit"): p.sit(self))

func _physics_process(_d: float) -> void: set_physics_process(false)      # the engine switches this on by itself when the seat enters the tree

func near_desk() -> bool: return true
func has_desk() -> bool: return true
func ride(_at: Vector3, _yaw: float, _d: float) -> void: pass
func push(_v: Vector3) -> void: pass
func take() -> void: occupied = true; $Sit.enabled = false; $Sit.collision_layer = 0
func leave(_stay := false) -> void: occupied = false; $Sit.enabled = true; $Sit.collision_layer = 8
