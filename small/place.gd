class_name SmallPlace
extends Node3D
## The small airport to look at: an island in the bay with one runway, its tower, planes, lamps, trees and the truck. What happens on it is decided in small/field.gd; here it is only shown.
## x east, z south, the middle of the runway is the origin, as in the field.

const AT := Vector3(-2200.0, 0.0, -3000.0)           ## in the world: open water, the wooded shore and the mountains to the north, the big airport three kilometres away across the bay
var station: SmallStation
var room: SmallRoom
var _shown := {}                         ## callsign -> [AircraftVisual, heading, bank, pitch, wheel way]
var _truck: Node3D
var _truck_p := Vector3(-157.0, 0.05, 50.0)
var _lamps: ShaderMaterial
var _level := PackedFloat32Array()
var plants: AfPlants
var _aimed := 0.0

func _init() -> void: name = "SmallPlace"; position = AT
## Where a person, a plane or a lamp of the field is in the world.
static func world(p: Vector2, h := 0.0) -> Vector3: return AT + Vector3(p.x, h, p.y)

func build(s: SmallStation) -> SmallPlace:
	station = s; _land(); _plants(); _lights(); _sock()
	room = SmallRoom.new(); room.position = Vector3(SmallField.YOU.x, -SmallRoom.UP, SmallField.YOU.y); add_child(room); room.build(s); room.switched.connect(func(i: int, k: bool) -> void: _level[i] = 1.0 if k else 0.0)
	_truck = load("res://vehicles/ground_vehicle.gd").new(); add_child(_truck); _truck.setup("ops"); _truck.position = _truck_p; return self

func _land() -> void:
	var n: Node3D = load(SmallRoom.DIR + "field.glb").instantiate(); add_child(n); var g := ShaderMaterial.new(); g.shader = load("res://small/ground.gdshader"); g.set_shader_parameter("mid", AT); g.set_shader_parameter("noise", load("res://assets/airfield/noise.png"))
	for k: Array in [["turf", "turf"], ["straw", "straw"], ["stone", "gravel"]]:
		g.set_shader_parameter(k[0] + "_a", load("res://assets/photo/%s_a.webp" % k[1])); if k[0] != "straw": g.set_shader_parameter(k[0] + "_n", load("res://assets/photo/%s_n.webp" % k[1]))
	SmallRoom.dress(n, func(m: String, _g: Node) -> Material: return g if m == "grass" else SmallRoom.outside(m))

func _plants() -> void:
	plants = AfPlants.new(); plants.name = "Plants"; add_child(plants); plants.position = -AT          # it thinks in the world
	var r := RandomNumberGenerator.new(); r.seed = 11
	for i in 420:
		var x := r.randf_range(-1040.0, 1040.0); var z := r.randf_range(266.0, 372.0) if r.randf() < 0.62 else r.randf_range(-176.0, -128.0); if z < 0.0 and r.randf() < 0.6: continue
		if absf(x) > 900.0 and absf(z - 105.0) > 190.0: continue
		if absf(x - 90.0) < 130.0 and z > 0.0 and z < 285.0: continue
		var kind: String = ["fir", "broad", "broad", "bush_a", "bush_b"][r.randi() % 5]; var low := z < 0.0; if low: kind = ["bush_a", "bush_b"][r.randi() % 2]
		plants.plant(kind, AT + Vector3(x, -0.15, z), r.randf_range(0.75, 1.25) * (0.8 if low else 1.0), Color(r.randf_range(0.85, 1.15), r.randf_range(0.85, 1.1), r.randf_range(0.0, 0.4)))
	for i in 46: plants.plant(["bush_a", "bush_b", "broad"][r.randi() % 3], AT + Vector3(r.randf_range(-190.0, -84.0), -0.1, r.randf_range(212.0, 236.0)), r.randf_range(0.6, 1.0), Color(1, 1, 0.2))
	plants.grow()

## The lamps of the field in four circuits, one for each switch on the desk: 0 runway, 1 taxiway, 2 apron, 3 beacon.
func _lights() -> void:
	var l: Array = []; var W := 0; var Y := 1; var G := 2; var R := 3; var B := 4; var half := SmallField.HALF
	for i in range(1, 31): var x := -half + i * 2.0 * half / 31.0; for s: float in [-1.0, 1.0]: l.append([Vector3(x, 0.35, s * 17.0), Y if x > half - 450.0 else W, 1.5, 0, 270.0, 2.5, Y if x < -half + 450.0 else W, 0.0, 0.0])
	for s: float in [-1.0, 1.0]:
		for k in 10: l.append([Vector3(s * (half + 1.5), 0.3, lerpf(-15.0, 15.0, k / 9.0)), G, 1.5, 0, 90.0 if s > 0.0 else 270.0, 2.5, R, 0.0, 0.0])
		for k in 4: l.append([Vector3(s * (half - 260.0), 0.8, -s * (26.0 + k * 6.0)), W, 6.0, 0, 90.0 if s > 0.0 else 270.0, 8.0, -1, 3.5 - k * 0.33, 0.0])          # four lamps that are white from above and red from below
		for k in 6: for q: float in [-1.0, 0.0, 1.0]: l.append([Vector3(s * (half + 60.0 + k * 30.0), 0.6, q * 2.2), W, 2.2, 0, 90.0 if s > 0.0 else 270.0, 3.0, -1, 0.0, 0.0])
	for i in 33: var x := lerpf(-157.0, 799.0, i / 32.0); for z: float in [-114.0, -96.0]: if absf(x - 72.0) > 10.0 or z > -100.0: l.append([Vector3(x, 0.3, -z), B, 1.0, 1, 0.0, 0.0, -1, 0.0, 0.0])
	for x: float in SmallField.LINKS.values(): for z: float in [30.0, 50.0, 70.0]: for s: float in [-8.0, 8.0]: l.append([Vector3(x + s, 0.3, z), B, 1.0, 1, 0.0, 0.0, -1, 0.0, 0.0])
	for x: float in [2.0, 70.0, 138.0, 200.0]: l.append([Vector3(x, 9.0, 206.0), 7, 7.0, 2, 0.0, 1.2, -1, 0.0, 0.0])
	l.append([Vector3(SmallField.YOU.x, 16.4, SmallField.YOU.y), 5, 9.0, 3, 0.0, 0.0, -1, 0.0, 6.0]); _level.resize(24); _level.fill(0.0)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = _quad(); mm.instance_count = l.size()
	for i in l.size(): var a: Array = l[i]; mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, a[0])); mm.set_instance_custom_data(i, Color(deg_to_rad(a[4]), a[5], a[7], a[8])); mm.set_instance_color(i, Color(a[1], a[6], a[2], a[3]))
	_lamps = ShaderMaterial.new(); _lamps.shader = load("res://airfield/lamps.gdshader"); _lamps.render_priority = 20; _lamps.set_shader_parameter("level", _level)
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = _lamps; mi.name = "Lamps"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.custom_aabb = AABB(Vector3(-1200, -5, -100), Vector3(2400, 40, 400)); add_child(mi)

## The same little sheet as the lamps of the big airport (airfield/af_lights.gd): the glow and its streak on wet ground.
static func _quad() -> ArrayMesh:
	var v := PackedVector3Array(); var u := PackedVector2Array(); var u2 := PackedVector2Array(); var ix := PackedInt32Array()
	for y in [-1.0, 0.0, 1.0]: # glow: a middle row lets the lower half lie on the ground
		for x in [-1.0, 1.0]: v.append(Vector3(x, y, 0)); u.append(Vector2(x * 0.5 + 0.5, y * 0.5 + 0.5)); u2.append(Vector2.ZERO)
	ix.append_array([0, 1, 3, 0, 3, 2, 2, 3, 5, 2, 5, 4])
	for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		v.append(Vector3(q[0], q[1], 0)); u.append(Vector2(q[0] * 0.5 + 0.5, q[1] * 0.5 + 0.5)); u2.append(Vector2(1, 0))
	ix.append_array([6, 7, 8, 6, 8, 9])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_TEX_UV2] = u2; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m

func _sock() -> void:
	var v := PackedVector3Array(); var u := PackedVector2Array(); var ix := PackedInt32Array()
	for i in 25: for k in 16: var a := TAU * k / 16.0; v.append(Vector3(0, cos(a), sin(a))); u.append(Vector2(i / 24.0, k / 16.0))
	for i in 24: for k in 16: var p := i * 16 + k; var q := i * 16 + (k + 1) % 16; ix.append_array([p, q, p + 16, q, q + 16, p + 16])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = v; a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_INDEX] = ix; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var g := MeshInstance3D.new(); g.mesh = m; var s := ShaderMaterial.new(); s.shader = load("res://airfield/windsock.gdshader"); g.material_override = s; g.position = Vector3(-120, 6.9, 62); g.custom_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12)); add_child(g)

# ------------------------------------------------------------------ what moves
func _process(d: float) -> void:
	if station == null: return
	var f := station.field; _lamps.set_shader_parameter("level", _level); _planes(f, d); _car(f, d); _gun(f, d)

func _planes(f: SmallField, d: float) -> void:
	var here := {}
	for a in f.planes:
		here[a.cs] = true; var far := a.p.length() > 16000.0
		if not _shown.has(a.cs):
			var v := AircraftVisual.new(); add_child(v); v.setup("C172" if a.type == "P28A" else a.type, "HBL" if a.turboprop else "", a.cs if not a.turboprop else "N%dHL" % (400 + hash(a.cs) % 90), float(hash(a.cs) % 997) / 997.0); _shown[a.cs] = [v, _way(a), 0.0, 0.0, 0.0]
		var e: Array = _shown[a.cs]; var v: AircraftVisual = e[0]; v.visible = not far; if far: continue
		var flying: bool = a.alt > 0.6; var want := _way(a); var turn := angle_difference(e[1], want); var most := (0.45 if not flying else 0.10) * d * maxf(absf(turn) * 2.2, 0.4); var did := clampf(turn, -most, most); e[1] += did
		e[2] = lerpf(e[2], clampf(did / maxf(d, 0.001) * 6.0, -0.42, 0.42) if flying else 0.0, 1.0 - exp(-d * 1.8)); var up := 0.0 if not flying else 0.11 if a.phase in [&"takeoff", &"climb"] else 0.035 if a.phase == &"final" and a.alt < 12.0 else 0.0; e[3] = lerpf(e[3], up, 1.0 - exp(-d * 1.5))
		v.transform = Transform3D(Basis(Vector3.UP, e[1]) * Basis(Vector3.RIGHT, e[3]) * Basis(Vector3.BACK, e[2]), Vector3(a.p.x, 0.05 + a.alt, a.p.y))
		var cam := get_viewport().get_camera_3d(); var m := v.global_position.distance_to(cam.global_position) if cam != null else 500.0; var z := m * tan(deg_to_rad(cam.fov * 0.5)) / 0.55 if cam != null else m; v.set_lod(0 if z < 170.0 * v.k + 60.0 else 1 if z < 900.0 * v.k + 200.0 else 2)
		v.gear(1.0, clampf(-turn, -0.5, 0.5) if not flying else 0.0); v.flaps(0.7 if a.phase in [&"base", &"final"] else 0.25 if a.phase in [&"downwind", &"takeoff", &"roll"] else 0.0)
		v.spin(0.0 if a.phase == &"parked" else 1.0 if a.phase in [&"takeoff", &"climb"] else 0.7 if flying else 0.45, d); e[4] += a.v * d; if not flying: v.wheels(a.v * d)
		v.flush()
	for k: String in _shown.keys(): if not here.has(k): _shown[k][0].queue_free(); _shown.erase(k)
static func _way(a: SmallPlane) -> float: return atan2(-a.dir.x, -a.dir.y) if a.phase != &"parked" else PI

func _car(f: SmallField, d: float) -> void:
	var x := f.other(SmallField.CARS); var to := Vector3(-150.0, 0.05, 88.0)
	if not x.is_empty(): to = Vector3(-157.0, 0.05, 52.0)
	if x.get("on", false): var left: float = x.until - f.t; to = Vector3(-157.0, 0.05, 2.0) if left > 160.0 or left < 24.0 and absf(_truck.position.x + 157.0) > 4.0 else Vector3(500.0, 0.05, 2.0) if left > 95.0 else Vector3(-157.0, 0.05, 2.0) if left > 24.0 else Vector3(-157.0, 0.05, 60.0)
	var go := to - _truck.position; go.y = 0.0; var l := go.length(); if l < 0.5: return
	var v := minf(14.0, l * 0.5 + 1.5); _truck.position += go / l * minf(v * d, l); _truck.rotation.y = lerp_angle(_truck.rotation.y, atan2(-go.x, -go.z), 1.0 - exp(-d * 3.0))

## The signal lamp: hold it on a plane for a moment. Green means cleared to land, red: go around.
func _gun(f: SmallField, d: float) -> void:
	var p: Node3D = Game.player; if p == null or not p.get("gun_on") or not p.shining: _aimed = 0.0; return
	var c: Camera3D = p.camera; var best: SmallPlane = null; var least := deg_to_rad(1.8)
	for a in f.planes: if a.alt > 2.0: var q := (-c.global_basis.z).angle_to(AT + Vector3(a.p.x, a.alt, a.p.y) - c.global_position); if q < least: least = q; best = a
	_aimed = _aimed + d if best != null else 0.0
	if _aimed > 1.2: _aimed = -3.0; var sig: String = p.SIGNALS[p.gun_signal]; f.light(best.cs, "green" if sig.ends_with("green") else "red"); Bus.toast.emit("%s light to %s" % ["Green" if sig.ends_with("green") else "Red", best.cs], "good")
