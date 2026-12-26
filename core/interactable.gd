class_name Interactable
extends StaticBody3D
## A physical thing the player can use with E or a click: door, coffee machine, binoculars, light gun...
## Add a CollisionShape3D child. Lives on physics layer 4.
signal used(player)
@export var prompt := "Use"
var enabled := true
func _init(p := "Use") -> void:
	prompt = p; collision_layer = 8; collision_mask = 0
	set_meta("interactable", self)
func use(player) -> void:
	if enabled: used.emit(player)
