class_name Cabinets
extends RefCounted
## Solid boxes for cupboards and desks that have switches INSIDE them (breakers behind a door, servers in a rack, a switch in a sloped desk).
## The whole box stops the feet, on physics layer 6 like the windows. What the eyes meet, on layer 1, ends just behind the deepest switch, so that the
## hand always reaches it. Without this a box hides its own switches: the ray from the eye stops at the box.

const BODY := 32                         ## physics layer 6: stops people, not sight
const BEHIND := 0.006                    ## m: how far behind a switch the solid part begins

## boxes: [size, transform in the space of `parent`], inside: positions of everything one can use, in the same space
static func build(parent: Node3D, boxes: Array, inside: Array) -> void:
	var eyes := StaticBody3D.new(); eyes.name = "Solid"; eyes.collision_layer = 1; eyes.collision_mask = 0; parent.add_child(eyes)
	var feet := StaticBody3D.new(); feet.name = "Body"; feet.collision_layer = BODY; feet.collision_mask = 0; parent.add_child(feet)
	for b in boxes:
		var size: Vector3 = b[0]; var at: Transform3D = b[1]; var cut := trim(size, at, inside)
		if cut < 0.0: _box(eyes, size, at); continue
		_box(feet, size, at)
		if cut > 0.004: _box(eyes, Vector3(size.x, size.y, cut), at.translated_local(Vector3(0, 0, (cut - size.z) * 0.5)))

## How deep the box may be, from its back (local -z), before it swallows a switch; -1 = nothing is inside.
static func trim(size: Vector3, at: Transform3D, inside: Array) -> float:
	var inv := at.affine_inverse(); var h := size * 0.5; var cut := -1.0
	for p: Vector3 in inside:
		var l := inv * p
		if absf(l.x) > h.x + 0.01 or absf(l.y) > h.y + 0.01 or l.z < -h.z - 0.001 or l.z > h.z - 0.0005: continue
		var z := maxf(0.0, l.z + h.z - BEHIND); cut = z if cut < 0.0 else minf(cut, z)
	return cut

static func _box(s: StaticBody3D, size: Vector3, at: Transform3D) -> void:
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = size; cs.shape = bx; cs.transform = at; s.add_child(cs)
