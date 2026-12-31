class_name HeliView
extends Node3D
## The helicopter one sees from the tower. HOOK: as soon as assets/aircraft/HELI.glb exists it is used (nose to -Z, wheels on y = 0,
## nodes "rotor" and "tail_rotor" turn). Until then a plain one is built here from simple bodies.

const MODEL := "res://assets/aircraft/HELI.glb"
const PAD := Vector3(-748.0, 0.0, 10.0)  ## beside the fire station

var rotor: Node3D
var tail: Node3D
var beacon: MeshInstance3D
var speed := 1.0                         ## rotor: 0 stands, 1 flies
var _t := 0.0
var _from := [Vector3.ZERO, Vector3.ZERO]
var _to := [Vector3.ZERO, Vector3.ZERO]
var _at := -1.0

## Where it is now, told once a second of the simulation: it glides there until the next one.
func move_to(p: Vector3, r: Vector3) -> void:
	if _at < 0.0 or p.distance_to(position) > 150.0: position = p; rotation = r
	_from = [position, rotation]; _to = [p, r]; _at = Sim.time

static func make(color: Color, stripe: Color) -> HeliView:
	var v := HeliView.new(); v.name = "Helicopter"
	if ResourceLoader.exists(MODEL):
		var m: Node3D = load(MODEL).instantiate(); v.add_child(m); v.rotor = m.find_child("rotor", true, false); v.tail = m.find_child("tail_rotor", true, false)
	else: v._build(color, stripe)
	v.beacon = _part(v, SphereMesh.new(), Vector3(0, 3.35, 1.2), Vector3(0.28, 0.28, 0.28), _paint(Color(1, 0.05, 0.03), 0.4, 6.0)); return v

static func _paint(c: Color, rough := 0.35, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic_specular = 0.6
	if glow > 0.0: m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = glow
	return m

static func _part(to: Node3D, mesh: Mesh, at: Vector3, size: Vector3, mat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new(); i.mesh = mesh; i.position = at; i.scale = size; i.rotation_degrees = turn; i.material_override = mat; to.add_child(i); return i

func _build(color: Color, stripe: Color) -> void:
	var body := _paint(color); var band := _paint(stripe); var glass := _paint(Color(0.03, 0.05, 0.07), 0.08); var dark := _paint(Color(0.12, 0.13, 0.14), 0.6)
	var ball := SphereMesh.new(); ball.radius = 0.5; ball.height = 1.0; ball.radial_segments = 28; ball.rings = 14
	var box := BoxMesh.new(); var rod := CylinderMesh.new(); rod.top_radius = 0.5; rod.bottom_radius = 0.5; rod.height = 1.0; rod.radial_segments = 14
	_part(self, ball, Vector3(0, 1.75, -0.6), Vector3(2.2, 2.35, 6.4), body); _part(self, ball, Vector3(0, 1.95, -1.75), Vector3(2.08, 1.95, 4.0), glass)
	_part(self, box, Vector3(0, 1.42, 0.35), Vector3(2.215, 0.34, 2.6), band); _part(self, box, Vector3(0, 2.85, 0.7), Vector3(1.25, 0.75, 2.9), body)
	var cone := CylinderMesh.new(); cone.top_radius = 0.19; cone.bottom_radius = 0.62; cone.height = 5.6; cone.radial_segments = 18
	_part(self, cone, Vector3(0, 2.1, 5.0), Vector3.ONE, body, Vector3(90, 0, 0)); _part(self, box, Vector3(0, 3.0, 7.75), Vector3(0.16, 2.3, 0.95), band, Vector3(-24, 0, 0)); _part(self, box, Vector3(0, 2.2, 6.7), Vector3(2.5, 0.1, 0.6), body)
	for x in [-1.05, 1.05]:
		_part(self, rod, Vector3(x, 0.09, -0.3), Vector3(0.13, 4.6, 0.13), dark, Vector3(90, 0, 0))
		for z in [-1.5, 0.9]: _part(self, rod, Vector3(x * 0.8, 0.55, z), Vector3(0.09, 1.15, 0.09), dark, Vector3(0, 0, 24.0 * signf(x)))
	_part(self, rod, Vector3(0, 3.45, 0.2), Vector3(0.24, 0.8, 0.24), dark)
	rotor = Node3D.new(); rotor.position = Vector3(0, 3.85, 0.2); add_child(rotor); for i in 4: var b := _part(rotor, box, Units.dir(i * 90.0) * 2.75, Vector3(0.3, 0.05, 5.3), dark, Vector3(0, -i * 90.0, 0)); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tail = Node3D.new(); tail.position = Vector3(0.24, 3.1, 7.9); add_child(tail); for i in 2: _part(tail, box, Vector3.ZERO, Vector3(0.05, 1.9, 0.16), dark, Vector3(i * 90.0, 0, 0))

## A small landing place with an H.
static func pad() -> Node3D:
	var n := Node3D.new(); n.name = "HeliPad"; n.position = PAD; var box := BoxMesh.new(); var white := _paint(Color(0.86, 0.87, 0.85), 0.8)
	_part(n, box, Vector3(0, 0.03, 0), Vector3(22, 0.06, 22), _paint(Color(0.17, 0.18, 0.19), 0.95))
	for s in [[Vector3(-2.2, 0.07, 0), Vector3(1.0, 0.02, 7.5)], [Vector3(2.2, 0.07, 0), Vector3(1.0, 0.02, 7.5)], [Vector3(0, 0.07, 0), Vector3(3.6, 0.02, 1.0)], [Vector3(0, 0.07, -10.2), Vector3(21, 0.02, 0.4)], [Vector3(0, 0.07, 10.2), Vector3(21, 0.02, 0.4)], [Vector3(-10.2, 0.07, 0), Vector3(0.4, 0.02, 21)], [Vector3(10.2, 0.07, 0), Vector3(0.4, 0.02, 21)]]: _part(n, box, s[0], s[1], white)
	return n

func _process(dt: float) -> void:
	_t += dt; beacon.visible = speed > 0.0 and fmod(_t, 1.0) < 0.14
	if _at >= 0.0:
		var k := clampf(Sim.time - _at, 0.0, 1.0); position = _from[0].lerp(_to[0], k)
		rotation = Vector3(lerpf(_from[1].x, _to[1].x, k), lerp_angle(_from[1].y, _to[1].y, k), 0.0)
	if rotor != null: rotor.rotate_y(-dt * 38.0 * speed)
	if tail != null: tail.rotate_x(dt * 90.0 * speed)
