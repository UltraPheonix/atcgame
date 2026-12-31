extends Node3D
## The table football of the break room: eight rods whose men slide after the ball and kick it. Everything of one material is one MultiMesh, so the whole team costs six draw calls.
## The table itself is part of the room (tools/make_floors.py table_football, same sizes).

const L := 1.30
const W := 0.72
const MEN := [1, 2, 3, 5, 5, 3, 2, 1]             ## on each rod, from the west goal
const RED := [0, 1, 3, 5]                          ## these rods are yours: they shoot to the east
const FLOOR_Y := -0.074                            ## where the ball rolls, from the axes of the rods up here

var ball := MeshInstance3D.new()
var slide := PackedFloat32Array()                  ## metres along the rod
var turn := PackedFloat32Array()                   ## radians, > 0 = the feet to the east
var _sets := {}                                    ## what -> MultiMesh
var _first := {}                                   ## rod -> its first man among those of the same colour, and among all

func setup(f: TowerFloors) -> void:
	name = "Football"; transform = f.spot(&"8", "football"); slide.resize(8); turn.resize(8); var reds := 0; var blues := 0; var all := 0
	for i in 8:
		turn[i] = randf_range(-0.24, 0.24); _first[i] = Vector2i(reds if i in RED else blues, all); all += MEN[i]
		if i in RED: reds += MEN[i]
		else: blues += MEN[i]
	var rod := CylinderMesh.new(); rod.top_radius = 0.007; rod.bottom_radius = 0.007; rod.height = W + 0.29; rod.radial_segments = 10; rod.rings = 0
	var grip := CylinderMesh.new(); grip.top_radius = 0.016; grip.bottom_radius = 0.016; grip.height = 0.12; grip.radial_segments = 12; grip.rings = 0
	var body := BoxMesh.new(); body.size = Vector3(0.020, 0.062, 0.026); var foot := BoxMesh.new(); foot.size = Vector3(0.022, 0.018, 0.024); var head := SphereMesh.new(); head.radius = 0.012; head.height = 0.024; head.radial_segments = 10; head.rings = 5
	for q in [["rod", rod, "chrome", 8], ["grip", grip, "rubber", 8], ["red", body, "red", reds], ["blue", body, "marker_blue", blues], ["foot", foot, "rubber", all], ["head", head, "cork", all]]:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = q[1]; mm.instance_count = q[3]; mm.custom_aabb = AABB(Vector3(-0.7, -0.15, -0.85), Vector3(1.4, 0.3, 1.7)); _sets[q[0]] = mm
		var o := MultiMeshInstance3D.new(); o.multimesh = mm; o.material_override = f.mats.get_mat(q[2], false); o.layers = 2; o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; o.visibility_range_end = 14.0; add_child(o); o.set_instance_shader_parameter("level", f.light_at(position))
	var sm := SphereMesh.new(); sm.radius = 0.016; sm.height = 0.032; sm.radial_segments = 16; sm.rings = 8; ball.mesh = sm; ball.material_override = f.mats.get_mat("plastic_white", false); ball.layers = 2; ball.position = Vector3(0.10, FLOOR_Y, 0.06); add_child(ball); ball.set_instance_shader_parameter("level", f.light_at(position))
	for i in 8: _place(i)

static func rod_x(i: int) -> float: return -L * 0.5 + (i + 0.5) * L / 8.0
static func man_z(i: int, k: int) -> float: return (k - (MEN[i] - 1) * 0.5) * (W - 0.16) / maxi(MEN[i], 2)

## How far this rod has to slide so that one of its men stands behind a ball at z.
static func reach(i: int, z: float) -> float:
	var best := INF; for k in MEN[i]: var d := z - man_z(i, k); if absf(d) < absf(best): best = d
	var most := minf(W * 0.5 - 0.05 - absf(man_z(i, 0)), 0.14); return clampf(best, -most, most)

func _place(i: int) -> void:
	var red: bool = i in RED; var s := 1.0 if red else -1.0; var axis := Transform3D(Basis(), Vector3(rod_x(i), -0.006, slide[i])); var lie := Basis(Vector3.RIGHT, PI * 0.5); var tilt := axis * Transform3D(Basis(Vector3.BACK, turn[i]), Vector3.ZERO); var from: Vector2i = _first[i]
	_sets.rod.set_instance_transform(i, axis * Transform3D(lie, Vector3(0, 0, s * 0.095))); _sets.grip.set_instance_transform(i, axis * Transform3D(lie, Vector3(0, 0, s * (W * 0.5 + 0.21))))
	for k in MEN[i]:
		var z := man_z(i, k); _sets["red" if red else "blue"].set_instance_transform(from.x + k, tilt.translated_local(Vector3(0, -0.012, z)))
		_sets.foot.set_instance_transform(from.y + k, tilt.translated_local(Vector3(0.002, -0.052, z))); _sets.head.set_instance_transform(from.y + k, tilt.translated_local(Vector3(0, 0.030, z)))

func _slide(v: float, i: int) -> void: slide[i] = v; _place(i)
func _turn(v: float, i: int) -> void: turn[i] = v; _place(i)

## One goal: the ball goes from rod to rod, then into the goal. `hit` is called at every kick, `goal` when it is in.
func play(mine: bool, hit: Callable, goal: Callable, done: Callable) -> void:
	var tw := create_tween(); var stops := []; var last := 3
	for n in 5: last = clampi(last + [-2, -1, 1, 2].pick_random(), 1, 6); stops.append(last)
	stops.append(5 if mine else 2)
	for i: int in stops:
		var side := 1.0 if i in RED else -1.0; var z := man_z(i, randi() % MEN[i]) + randf_range(-0.06, 0.06); var to := reach(i, z); z = clampf(z, -0.28, 0.28); var s := randf_range(0.16, 0.30)
		tw.tween_property(ball, "position", Vector3(rod_x(i) + side * 0.026, FLOOR_Y, z), s)
		tw.parallel().tween_method(_slide.bind(i), slide[i], to, s * 0.8); tw.parallel().tween_method(_turn.bind(i), 0.0, -side * 0.7, s * 0.9); slide[i] = to
		tw.tween_callback(hit); tw.tween_method(_turn.bind(i), -side * 0.7, side * 0.9, 0.05)
		tw.tween_callback(func() -> void: create_tween().tween_method(_turn.bind(i), side * 0.9, 0.0, 0.18))
	tw.tween_property(ball, "position", Vector3(0.62 if mine else -0.62, FLOOR_Y, randf_range(-0.05, 0.05)), 0.12); tw.tween_callback(goal)
	tw.tween_interval(0.7); tw.tween_property(ball, "position", Vector3(0.0, FLOOR_Y, 0.0), 0.3); tw.tween_callback(done)
