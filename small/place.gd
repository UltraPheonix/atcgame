class_name SmallPlace
extends Node3D
## The small airport to look at: an island in the bay with one runway, its tower, planes, lamps, trees and the truck. What happens on it is decided in small/field.gd; here it is only shown.
## x east, z south, the middle of the runway is the origin, as in the field.

const AT := Vector3(-2200.0, 0.0, -3000.0)           ## in the world: open water, the wooded shore and the mountains to the north, the big airport three kilometres away across the bay
var station: SmallStation
var room: SmallRoom
var _shown := {}                         ## callsign -> [AircraftVisual, heading, bank, pitch, wheel way]
var _truck: Node3D
var _engine: Node3D
var _smoke: FieldPuffs
var _puff := 0.0
var _flock: MultiMeshInstance3D
var _up := 0.0                           ## how far the birds have flown away, 0 they sit on the runway
var _extra: Node3D
var _head: Node3D                        ## the antenna that turns
var _far_lamps: ShaderMaterial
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
	_truck = load("res://vehicles/ground_vehicle.gd").new(); add_child(_truck); _truck.setup("ops"); _engine = load("res://vehicles/ground_vehicle.gd").new(); add_child(_engine); _engine.setup("fire")
	for v: Array in [[_truck, SmallField.HOME, 0.0], [_engine, SmallField.GARAGE, 90.0]]: v[0].place(Vector3(v[1].x, 0.05, v[1].y), v[2], 0.0); v[0].stand()
	_smoke = FieldPuffs.new(); add_child(_smoke); _birds(); _extra = load(SmallRoom.DIR + "extra.glb").instantiate(); add_child(_extra); SmallRoom.dress(_extra, func(m: String, _g: Node) -> Material: return SmallRoom.outside(m)); _head = _extra.find_child("radar_head", true, false); grown(); return self

## What the company has built stands there from the morning on.
func grown() -> void:
	var b := station.field.built
	for g: MeshInstance3D in _extra.find_children("*", "MeshInstance3D", true, false): g.visible = ("isl_radar" if g == _head else String(g.name)) in b
	if "isl_approach" in b and _far_lamps == null: _far_lamps = _row(_approach())
	if _far_lamps != null: _far_lamps.set_shader_parameter("level", _level)
func _approach() -> Array:
	var l := []; for k in range(1, 13): var x := SmallField.HALF + 60.0 + k * 30.0; for q in ([-2.2, -1.1, 0.0, 1.1, 2.2] if k != 10 else range(-7, 8).map(func(i: int) -> float: return i * 2.1)): l.append([Vector3(x, 0.7 if x < 1040.0 else 1.8, q), 0, 7.0, 0, 90.0, 3.0, -1, 0.0, 0.0])
	return l

func _land() -> void:
	var n: Node3D = load(SmallRoom.DIR + "field.glb").instantiate(); add_child(n); var g := ShaderMaterial.new(); g.shader = load("res://small/ground.gdshader"); g.set_shader_parameter("mid", AT); g.set_shader_parameter("noise", load("res://assets/airfield/noise.png"))
	for k: Array in [["turf", "turf"], ["straw", "straw"], ["stone", "gravel"]]:
		g.set_shader_parameter(k[0] + "_a", load("res://assets/photo/%s_a.webp" % k[1])); if k[0] != "straw": g.set_shader_parameter(k[0] + "_n", load("res://assets/photo/%s_n.webp" % k[1]))
	SmallRoom.dress(n, func(m: String, _g: Node) -> Material: return g if m == "grass" else SmallRoom.outside(m))

## Woods in groups along the south shore, a row behind the car park, a hedge at the road, scrub where nobody mows, tall grass along the paved edges.
func _plants() -> void:
	plants = AfPlants.new(); plants.name = "Plants"; add_child(plants); plants.position = -AT; plants.top_level = true; plants.global_position = Vector3.ZERO          # it thinks in the world
	var r := RandomNumberGenerator.new(); r.seed = 11
	var leaf := func() -> Color: var h := r.randf_range(0.62, 1.08); var q := r.randf(); return Color(h * r.randf_range(0.85, 1.10), h, AfPlants.GREEN if q < 0.82 else 1.0 if q < 0.95 else 2.0, r.randf())
	var pine := func() -> Color: var h := r.randf_range(0.55, 0.92); return Color(h * r.randf_range(0.85, 1.05), h, AfPlants.GREEN, r.randf())
	var tree := func(x: float, z: float, size: float, firs: float) -> void: var f := r.randf() < firs; plants.plant("fir" if f else "broad", AT + Vector3(x, -0.12, z), size * r.randf_range(0.8, 1.4), pine.call() if f else leaf.call(), r.randf())
	var bush := func(x: float, z: float, size: float) -> void: plants.plant("bush_a" if r.randf() < 0.5 else "bush_b", AT + Vector3(x, -0.1, z), size * r.randf_range(0.75, 1.35), leaf.call(), r.randf())
	for c in 30:
		var cx := -960.0 + c * 66.0 + r.randf_range(-22.0, 22.0); var cz := 322.0 + 26.0 * sin(c * 1.7); var wide := r.randf_range(12.0, 38.0); var firs: float = [0.85, 0.15, 0.6, 0.3][c % 4]; var old := r.randf_range(0.85, 1.5); if absf(cx) > 930.0: cz = 290.0
		for i in int(wide * 1.1): var q := Vector2(r.randfn(0, 0.5), r.randfn(0, 0.5)); tree.call(cx + q.x * wide, minf(cz + q.y * minf(wide, 20.0), 372.0), old * clampf(1.15 - 0.45 * q.length(), 0.5, 1.15), firs)
		for i in int(wide * 0.7): bush.call(cx + r.randfn(0, 0.8) * wide, minf(cz + r.randfn(0, 0.7) * minf(wide, 18.0), 374.0), 1.6)
	for i in 15: tree.call(36.0 + i * 9.4 + r.randfn(0, 0.9), 268.5 + r.randfn(0, 0.8), 1.0, 0.0)
	for i in 70: bush.call(-146.0 + i * 1.95, 249.5 + r.randfn(0, 0.3), 0.8)
	for c: Array in [[-104.0, 216.0, 0.3], [-124.0, 227.0, 0.1], [352.0, 222.0, 0.5]]: for i in 7: tree.call(c[0] + r.randfn(0, 6.0), c[1] + r.randfn(0, 4.0), 0.95, c[2])
	for i in 110: bush.call(r.randf_range(-1000.0, 1000.0), r.randf_range(-176.0, -150.0), 1.3)
	plants.grow(); var out := []
	for e: Array in [[-920.0, 18.9, 920.0, 18.9], [-165.0, 97.0, -165.0, 20.0], [-148.0, 92.0, -148.0, 20.0], [-148.0, 96.0, 790.0, 96.0], [-166.0, 114.2, 62.0, 114.2], [82.0, 114.2, 560.0, 114.2], [-3.4, 139.0, -3.4, 207.0], [-3.0, 138.5, 62.0, 138.5], [82.0, 138.5, 203.0, 138.5], [-150.0, 238.6, -66.0, 238.6], [-150.0, 245.5, 38.0, 245.5], [-64.5, 192.0, -64.5, 238.0], [-55.5, 192.0, -55.5, 238.0]]:
		var a := Vector2(e[0], e[1]); var b := Vector2(e[2], e[3]); var side := (b - a).normalized().orthogonal(); for i in int(a.distance_to(b) / 0.5): var p := a.lerp(b, r.randf()) + side * r.randfn(0.0, 0.35); var far := p.distance_to(Vector2(-60, 176)); if far < 420.0 and r.randf() < 1.1 - far / 420.0: out.append([AT + Vector3(p.x, 0.0, p.y), r.randf_range(0.4, 0.95)])
	if not out.is_empty(): plants.tufts(out)
	var w: Node = Game.world; if w != null and "scenery" in w and w.scenery.m_trees != null: w.scenery.m_trees.set_shader_parameter("round_off", 1.0)
	if w != null and "scenery" in w: w.scenery.keep_off(Rect2(AT.x - 1150.0, AT.z - 560.0, 2300.0, 1120.0))
func _exit_tree() -> void:
	var w: Node = Game.world; if is_instance_valid(w) and "scenery" in w and w.scenery.m_trees != null: w.scenery.m_trees.set_shader_parameter("round_off", 0.0)
	if is_instance_valid(w) and "scenery" in w: w.scenery.keep_off(Rect2())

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
	_lamps = _row(l)

func _row(l: Array) -> ShaderMaterial:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = _quad(); mm.instance_count = l.size()
	for i in l.size(): var a: Array = l[i]; mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, a[0])); mm.set_instance_custom_data(i, Color(deg_to_rad(a[4]), a[5], a[7], a[8])); mm.set_instance_color(i, Color(a[1], a[6], a[2], a[3]))
	var lamps_ := ShaderMaterial.new(); lamps_.shader = load("res://airfield/lamps.gdshader"); lamps_.render_priority = 20; lamps_.set_shader_parameter("level", _level)
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = lamps_; mi.name = "Lamps"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.custom_aabb = AABB(Vector3(-1200, -5, -100), Vector3(2400, 40, 400)); add_child(mi); return lamps_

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
	if station == null or Game.state == Game.State.PAUSED: return
	var f := station.field; var on := _level.duplicate(); if f.out("lights"): on[0] = 0.0; on[1] = 0.0
	_lamps.set_shader_parameter("level", on); if _far_lamps != null: _far_lamps.set_shader_parameter("level", on)
	_planes(f, d); _cars(f, d); _gun(f, d); _fly(f, d); if _head.visible: _head.rotate_y(-d * 1.6)
	_smoke.advance(d, Vector3(sin(deg_to_rad(f.wx.dir + 180.0)), 0.0, -cos(deg_to_rad(f.wx.dir + 180.0))) * f.wx.kt * 0.5); _puff -= d; if _puff < 0.0: _puff = 0.07; _smokes(f)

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

func _cars(f: SmallField, d: float) -> void:
	for v: Array in [[_truck, f.truck, 0.0], [_engine, f.engine, 90.0]]:
		var n: Node3D = v[0]; var c: Dictionary = v[1]; var to := Vector3(c.p.x, 0.05, c.p.y); var go: Vector3 = to - n.position; go.y = 0.0; var hd: float = n.heading
		if go.length() > 40.0: n.place(to, hd, 0.0); continue                       # time has run fast
		if go.length() > 0.02: hd = fposmod(hd + clampf(Units.turn(hd, Units.hdg_of(go)), -95.0 * d, 95.0 * d), 360.0)
		n.place(to, hd, d); var busy: bool = not c.way.is_empty(); n.lamps(1.0 if busy or room.night > 0.4 and busy else 0.0, 0.6 if busy else 0.0, n.braking, 1.0 if busy else 0.0); var cam := get_viewport().get_camera_3d(); if cam != null: n.set_close(cam.global_position.distance_to(n.global_position) < 260.0)

## A failing engine smokes, one that has come down smokes until the fire engine is there, and a burst tyre leaves dust.
func _smokes(f: SmallField) -> void:
	for a in f.planes:
		if a.trouble != "engine!" or a.phase == &"parked" or f.truck.hook == a.cs or a.p.length() > 9000.0: continue
		var down: bool = a.phase == &"stuck"; if down and f.engine.p.distance_to(a.p) < 60.0: continue
		var nose := Vector3(a.p.x + a.dir.x * 1.9, a.alt + 1.3, a.p.y + a.dir.y * 1.9); var k := randf_range(0.10, 0.20)
		_smoke.spawn(nose, Vector3(a.dir.x, 0.0, a.dir.y) * (0.0 if down else a.v * 0.25) + Vector3(randf_range(-0.4, 0.4), 1.7 if down else 0.2, randf_range(-0.4, 0.4)), 7.5 if down else 3.6, 0.8, 9.0 if down else 4.2, Color(k, k, k, 0.62 if down else 0.42), FieldPuffs.SMOKE)

## Gulls: two bent wings each. They sit in a loose crowd on the runway; when the truck comes they go up together and out over the water.
const GULLS := 38
const SIT := 0.06          ## how high the runway lies
var _sitting: MultiMeshInstance3D
## A body drawn along a line: every ring is [height, place, half width, half height, colour]; the upper half may have a colour of its own.
static func _loft(st: SurfaceTool, rings: Array, back: Color) -> void:
	var n := 7
	for i in rings.size() - 1:
		for k in n:
			var c: Array[Vector3] = []; var col: Array[Color] = []
			for q: Array in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var r: Array = rings[q[0]]; var w := TAU * float(q[1]) / n; c.append(Vector3(sin(w) * r[2], r[0] + cos(w) * r[3], r[1])); col.append(back if r.size() > 5 and cos(w) > 0.1 else r[4])
			for m: int in [0, 2, 1, 0, 3, 2]: st.set_color(col[m].srgb_to_linear()); st.add_vertex(c[m])
static func _flat(st: SurfaceTool, l: Array, c: Color) -> void: for v: Vector3 in l: st.set_color(c.srgb_to_linear()); st.add_vertex(v)
static func gull(flying: bool) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(0); var white := Color("e9e9e4"); var grey := Color("8d969c"); var dark := Color("2b2c2e"); var beak := Color("d9a02c")
	if flying:
		_loft(st, [[0.0, 0.32, 0.05, 0.008, white], [0.0, 0.16, 0.05, 0.035, white], [0.0, 0.0, 0.075, 0.065, white, 1], [0.0, -0.13, 0.065, 0.06, white, 1], [0.02, -0.22, 0.04, 0.042, white], [0.02, -0.28, 0.035, 0.035, white], [0.015, -0.30, 0.012, 0.012, beak], [0.01, -0.36, 0.002, 0.003, beak]], grey)
		for s: float in [-1.0, 1.0]:
			var a := [Vector3(s * 0.04, 0.03, -0.13), Vector3(s * 0.04, 0.03, 0.07), Vector3(s * 0.34, 0.10, -0.17), Vector3(s * 0.32, 0.10, 0.03), Vector3(s * 0.60, 0.05, -0.05), Vector3(s * 0.56, 0.05, 0.06), Vector3(s * 0.74, 0.01, 0.09)]
			_flat(st, [a[0], a[1], a[2], a[1], a[3], a[2], a[2], a[3], a[4], a[3], a[5], a[4]], grey); _flat(st, [a[4], a[5], a[6]], dark)
	else:
		_loft(st, [[0.205, 0.33, 0.012, 0.006, dark], [0.215, 0.24, 0.035, 0.022, grey, 1], [0.225, 0.10, 0.075, 0.07, white, 1], [0.24, -0.04, 0.085, 0.085, white, 1], [0.26, -0.13, 0.07, 0.08, white], [0.315, -0.17, 0.045, 0.06, white], [0.375, -0.185, 0.042, 0.045, white], [0.378, -0.225, 0.03, 0.03, white], [0.372, -0.25, 0.011, 0.012, beak], [0.362, -0.31, 0.002, 0.003, beak]], grey)
		for s: float in [-1.0, 1.0]: var x := s * 0.032; _flat(st, [Vector3(x - 0.006, 0.17, 0.0), Vector3(x + 0.006, 0.17, 0.0), Vector3(x, 0.0, 0.0), Vector3(x - 0.02, 0.004, -0.05), Vector3(x + 0.02, 0.004, -0.05), Vector3(x, 0.004, 0.01)], Color("c98f5a"))
	st.generate_normals(); return st.commit()
func _birds() -> void:
	for fly in [true, false]:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = gull(fly); mm.instance_count = GULLS; var n := MultiMeshInstance3D.new(); n.multimesh = mm; var m := ShaderMaterial.new(); m.shader = load("res://small/gull.gdshader"); m.set_shader_parameter("beat", 1.0 if fly else 0.0); n.material_override = m; n.visible = false; n.custom_aabb = AABB(Vector3(-1200, -2, -500), Vector3(2400, 200, 900)); add_child(n)
		if fly: _flock = n
		else: _sitting = n
func _fly(f: SmallField, d: float) -> void:
	var here := f.birds_there(); var seen := _flock.visible; if here: _up = 0.0
	elif seen: _up += d / 26.0
	if here and not seen: for i in 3: _cry(f)
	if not here and seen and _up < d / 20.0: _cry(f)
	_flock.visible = here or _up > 0.0 and _up < 1.0; _sitting.visible = _flock.visible; if not _flock.visible: return
	var t := Time.get_ticks_msec() * 0.001; var none := Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(f.birds.x, -1.0, 0.0))
	for i in GULLS:
		var k := fmod(i * 0.7549 + 0.13, 1.0); var q := fmod(i * 0.5698 + 0.41, 1.0); var p := Vector3(f.birds.x + (k - 0.5) * 34.0, SIT, (q - 0.5) * 22.0); var u := clampf(_up * 1.35 - k * 0.35, 0.0, 1.0)
		if u <= 0.0:          # it stands with its head into the wind, and now and then it turns a little
			var turn := deg_to_rad(-float(f.wx.dir)) + (q - 0.5) * 1.1 + 0.5 * sin(t * 0.16 + i * 2.4); _sitting.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * (1.05 + 0.25 * q)), p)); _flock.multimesh.set_instance_transform(i, none); continue
		var w := u * u * (3.0 - 2.0 * u); p += Vector3((q - 0.5) * 190.0 * w + sin(t * 0.7 + i) * 9.0 * w, 34.0 * sin(minf(u * 2.0, 1.0) * PI * 0.5) + sin(t + i) * 2.0 * w, -330.0 * w)
		_sitting.multimesh.set_instance_transform(i, none); _flock.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, (q - 0.5) * 0.9) * Basis.from_scale(Vector3.ONE * 1.1), p))
func _cry(f: SmallField) -> void: Audio.play_at("field_gull_%d" % randi_range(1, 5), AT + Vector3(f.birds.x + randf_range(-20, 20), 3.0, 0.0))

## The signal lamp: hold it on a plane for a moment. Green means cleared to land, red: go around.
func _gun(f: SmallField, d: float) -> void:
	var p: Node3D = Game.player; if p == null or not p.get("gun_on") or not p.shining: _aimed = 0.0; return
	var c: Camera3D = p.camera; var best: SmallPlane = null; var least := deg_to_rad(1.8)
	for a in f.planes: if a.alt > 2.0: var q := (-c.global_basis.z).angle_to(AT + Vector3(a.p.x, a.alt, a.p.y) - c.global_position); if q < least: least = q; best = a
	_aimed = _aimed + d if best != null else 0.0
	if _aimed > 1.2: _aimed = -3.0; var sig: String = p.SIGNALS[p.gun_signal]; f.light(best.cs, "green" if sig.ends_with("green") else "red"); Bus.toast.emit("%s light to %s" % ["Green" if sig.ends_with("green") else "Red", best.cs], "good")
