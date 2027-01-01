class_name WorldScenery
extends Node3D
## Land, sea, woods, towns, traffic and shipping, assembled from the baked assets/world/world.res. Owns their materials and keeps them in step with the weather.

const DATA := "res://assets/world/world.res"
const SEA_Y := -6.1
var mats: Array[ShaderMaterial] = []      ## everything lit that takes cloud shadows
var m_terrain: ShaderMaterial
var m_range: ShaderMaterial      ## the snowy range behind the land
var m_sea: ShaderMaterial
var m_trees: ShaderMaterial
var m_build: ShaderMaterial
var m_rotor: ShaderMaterial
var m_timed: Array[ShaderMaterial] = []   ## materials with a clock "t"
var lighthouse := Vector3(3350, 24, -2650)
var night_nodes: Array[Node3D] = []       ## only worth drawing in the dark
var _ships: Array = []
var _beam: MeshInstance3D
var _t := 0.0
var _data: WorldData

func _tex(n: String) -> Texture2D:
	return load("res://assets/world/" + n) if ResourceLoader.exists("res://assets/world/" + n) else null

func _mat(shader: String, tex := {}, clouds := true) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://world/" + shader)
	for k in tex: m.set_shader_parameter(k, _tex(tex[k]))
	if clouds: m.set_shader_parameter("cloud_map", _tex("cumulus.png")); mats.append(m)
	return m

func _mesh_node(mesh: Mesh, mat: Material, shadows := false) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = mesh; n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(n); return n

## Which of the sectors in the file are drawn together: enough pieces that what lies behind the eye drops out, few enough that the tower's view to the north is three of them.
const WOODS := [[2, 3, 4], [5, 6], [7, 8, 9], [23, 12], [13, 14], [15, 16], [17, 18], [19, 20], [21, 22]]      ## twelve sectors near the airport, twelve far out
const TOWNS := [[6, 7, 0, 1], [2], [3], [4], [5]]                                                                ## eight sectors, the north nearly empty; the four full ones each alone: two together were a box around the tower

## One MultiMeshInstance3D per group of sectors.
func _multi(key: String, mesh: Mesh, mat: Material, colors: bool, custom: bool, shadow_chunks := 0, aabb := AABB(), groups := [[0]]) -> Array:
	var out := []
	if not _data.buffers.has(key): return out
	var inf: Dictionary = _data.info[key]; var st := int(inf.stride); var buf: PackedFloat32Array = _data.buffers[key]; var sizes: Array = inf.get("chunks", [inf.n]); var first := [0]
	for c in sizes: first.append(first[-1] + int(c))
	for i in groups.size():
		var some := PackedFloat32Array(); for c: int in groups[i]: some.append_array(buf.slice(first[c] * st, first[c + 1] * st))
		var n := some.size() / st
		if n > 0:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = colors; mm.use_custom_data = custom; mm.mesh = mesh; mm.instance_count = n
			mm.buffer = some
			if aabb.size != Vector3.ZERO: mm.custom_aabb = aabb
			var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i < shadow_chunks else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.name = "%s_%d" % [key, i]; add_child(mi, true); out.append(mi)
	return out

func build() -> bool:
	if not ResourceLoader.exists(DATA): push_warning("world: " + DATA + " missing, run tools/make_world.py and world/bake_world.gd"); return false
	_data = load(DATA)
	m_terrain = _mat("terrain.gdshader", {"land_near": "land_near.png", "land_far": "land_far.png", "mask_near": "mask_near.png", "mask_far": "mask_far.png", "detail": "detail.png"}); m_terrain.set_shader_parameter("edges", load("res://assets/airfield/edges.png")); m_terrain.set_shader_parameter("fringe", load("res://assets/airfield/fringe.png")); Photo.lay(m_terrain, {"turf": "turf", "straw": "straw", "gravel": "gravel", "meadow_": "meadow", "verge_": "verge"})
	m_range = _mat("range.gdshader", {"range_a": "range.png", "range_n": "range_n.png", "detail": "detail.png"})
	m_sea = _mat("sea.gdshader", {"waves": "waves.png", "sea_map": "sea.png", "detail": "detail.png"})
	for k in _data.meshes:
		if k.begins_with("terrain_"): _mesh_node(_data.meshes[k], m_terrain).name = k
		elif k.begins_with("range_"): _mesh_node(_data.meshes[k], m_range).name = k
		elif k.begins_with("sea_"): _mesh_node(_data.meshes[k], m_sea).name = k
	# woods
	m_trees = _mat("trees.gdshader", {"atlas": "trees.png", "atlas_n": "trees_n.png"})
	var tn := _multi("trees", _quad(), m_trees, false, true, 3, AABB(), WOODS)
	for n in tn: n.extra_cull_margin = 40.0
	# towns
	m_build = _mat("buildings.gdshader")
	_multi("b_box", _box(), m_build, true, true, 0, AABB(), TOWNS); _multi("b_gable", _gable(), m_build, true, true, 0, AABB(), TOWNS)
	# bridge, cranes, lighthouse, masts
	var m_props := _mat("props.gdshader")
	if _data.meshes.has("props"): _mesh_node(_data.meshes.props, m_props)
	if _data.meshes.has("lines"): _mesh_node(_data.meshes.lines, _mat("lines.gdshader"))
	m_rotor = _mat("props.gdshader")
	if _data.info.has("turbines"):
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = _data.meshes.rotor; mm.instance_count = _data.info.turbines.size()
		for i in mm.instance_count:
			var p: Array = _data.info.turbines[i]; mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.25), Vector3(p[0], p[1], p[2]))); mm.set_instance_custom_data(i, Color(fposmod(i * 0.37, 1.0), 0, 0, 0))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = m_rotor; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)
	# lamps
	var m_l := _mat("lamps.gdshader", {}, false); m_timed.append(m_l)
	night_nodes.append_array(_multi("lights", _quad_c(), m_l, true, false, 0, AABB(), TOWNS))
	# road traffic
	if _data.info.has("paths"):
		var pi: Dictionary = _data.info.paths; var bytes: PackedByteArray = _data.buffers.paths.to_byte_array()
		var tex := ImageTexture.create_from_image(Image.create_from_data(int(pi.w), int(pi.h), false, Image.FORMAT_RGBF, bytes)); var lens := PackedFloat32Array(pi.len); lens.resize(8)
		var box := AABB(Vector3(-14000, -60, -13500), Vector3(28000, 400, 29000))
		for s in ["cars.gdshader", "car_lights.gdshader"]:
			var m := _mat(s, {}, s == "cars.gdshader"); m.set_shader_parameter("paths", tex); m.set_shader_parameter("path_len", lens); m_timed.append(m)
			var nodes := _multi("cars", _car() if s == "cars.gdshader" else _quad_c(), m, true, true, 0, box)
			if s == "car_lights.gdshader": night_nodes.append_array(nodes)
	_build_ships(m_props)
	if _data.info.has("lighthouse"): var a: Array = _data.info.lighthouse; lighthouse = Vector3(a[0], a[1], a[2])
	_build_beam()
	_data = null # the RenderingServer holds the buffers now
	return true

# ------------------------------------------------------------------ small meshes
func _arr(v: PackedVector3Array, n: PackedVector3Array, uv := PackedVector2Array()) -> ArrayMesh:
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n
	if uv.size(): a[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m

func _quad() -> ArrayMesh: # stands on the origin, 1 x 1
	return _arr(PackedVector3Array([Vector3(-.5, 0, 0), Vector3(-.5, 1, 0), Vector3(.5, 1, 0), Vector3(-.5, 0, 0), Vector3(.5, 1, 0), Vector3(.5, 0, 0)]), _rep(Vector3.BACK, 6), PackedVector2Array([Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]))

func _quad_c() -> ArrayMesh:
	return _arr(PackedVector3Array([Vector3(-.5, -.5, 0), Vector3(-.5, .5, 0), Vector3(.5, .5, 0), Vector3(-.5, -.5, 0), Vector3(.5, .5, 0), Vector3(.5, -.5, 0)]), _rep(Vector3.BACK, 6), PackedVector2Array([Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]))

func _rep(n: Vector3, k: int) -> PackedVector3Array:
	var a := PackedVector3Array(); a.resize(k); a.fill(n); return a

func _faces(quads: Array) -> ArrayMesh: # each quad counter-clockwise from outside
	var v := PackedVector3Array(); var n := PackedVector3Array()
	for q in quads:
		var nn: Vector3 = (q[1] - q[0]).cross(q[-1] - q[0]).normalized()
		for i in ([0, 2, 1, 0, 3, 2] if q.size() == 4 else [0, 2, 1]): v.append(q[i]); n.append(nn)
	return _arr(v, n)

func _box() -> ArrayMesh: # no floor
	var a := Vector3(-.5, 0, .5); var b := Vector3(.5, 0, .5); var c := Vector3(.5, 0, -.5); var d := Vector3(-.5, 0, -.5); var u := Vector3.UP
	return _faces([[a, b, b + u, a + u], [b, c, c + u, b + u], [c, d, d + u, c + u], [d, a, a + u, d + u], [a + u, b + u, c + u, d + u]])

func _gable() -> ArrayMesh: # ridge along x, eaves at 62 % of the height, small overhang
	var e := 0.62; var a := Vector3(-.5, 0, .5); var b := Vector3(.5, 0, .5); var c := Vector3(.5, 0, -.5); var d := Vector3(-.5, 0, -.5); var u := Vector3(0, e, 0); var l := Vector3(-.5, 1, 0); var r := Vector3(.5, 1, 0); var o := Vector3(.04, 0, 0); var f := Vector3(0, -.05, .06)
	return _faces([[a, b, b + u, a + u], [b, c, c + u, b + u], [c, d, d + u, c + u], [d, a, a + u, d + u], [b + u, c + u, r], [d + u, a + u, l], [a + u - o + f, b + u + o + f, r + o, l - o], [c + u + o + f * Vector3(1, 1, -1), d + u - o + f * Vector3(1, 1, -1), l - o, r + o]])

func _car() -> ArrayMesh:
	return _box()

# ------------------------------------------------------------------ ships
func _build_ships(mat: Material) -> void:
	var drop := func(p: Vector3) -> float: return pow(maxf(0.0, Vector2(p.x, p.z).length() - 2500.0), 2.0) / (2.0 * 6371000.0)
	# mesh, route (x, z), speed m/s, start fraction. A single point = moored.
	var rows := [
		["ship_container", [Vector2(3720, 1672)], 0.0, 90.0], ["ship_bulk", [Vector2(3990, 2160)], 0.0, 270.0],
		["ship_ferry", [Vector2(4900, 1500), Vector2(6400, 300), Vector2(7200, -1900), Vector2(6200, -3300), Vector2(5000, -5400), Vector2(3000, -5300)], 7.0, 0.35],
		["ship_container", [Vector2(23000, -9000), Vector2(14500, -3000), Vector2(9200, 700), Vector2(6200, 1500)], 5.0, 0.30],
		["ship_bulk", [Vector2(9300, -5200), Vector2(9330, -5215)], 0.02, 0.0], ["ship_bulk", [Vector2(16000, 4200), Vector2(18500, -7000), Vector2(26000, -16000)], 4.5, 0.2],
	]
	for r in rows:
		if not _data.meshes.has(r[0]): continue
		var n := _mesh_node(_data.meshes[r[0]], mat)
		if r[1].size() == 1:
			n.position = Vector3(r[1][0].x, SEA_Y, r[1][0].y); n.rotation.y = PI * 0.5 - deg_to_rad(r[3])
		else:
			var c := Curve2D.new()
			for i in r[1].size():
				var tan := Vector2.ZERO
				if i > 0 and i < r[1].size() - 1: tan = (r[1][i + 1] - r[1][i - 1]) * 0.2
				c.add_point(r[1][i], -tan, tan)
			_ships.append({"n": n, "c": c, "v": r[2], "s": c.get_baked_length() * r[3], "drop": drop, "d": 1.0, "new": true})
	# weekend sailors in the bay
	if _data.meshes.has("boat_sail"):
		var rng := RandomNumberGenerator.new(); rng.seed = 11
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _data.meshes.boat_sail; mm.instance_count = 26
		var spots := [Vector2(1200, -2700), Vector2(3000, -3900), Vector2(-700, -2700), Vector2(4700, -2500), Vector2(5400, 1700), Vector2(6500, 2300)]
		_sail = []
		for i in mm.instance_count:
			var s: Vector2 = spots[i % spots.size()]; _sail.append([s + Vector2(rng.randfn(0, 420), rng.randfn(0, 230)), rng.randf() * TAU, rng.randf_range(1.6, 3.0), rng.randf_range(260, 520), rng.randf_range(0.8, 1.35), 1.0]); _sail[i][2] = roundf(_sail[i][2] / _sail[i][3] * 7200.0 / TAU) * TAU / 7200.0      # rad/s, whole turns until _t starts again
		_sail_mm = MultiMeshInstance3D.new(); _sail_mm.multimesh = mm; _sail_mm.material_override = mat; _sail_mm.custom_aabb = AABB(Vector3(-3000, -20, -6000), Vector3(11000, 60, 10000)); _sail_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_sail_mm)

var _sail: Array = []
var _sail_mm: MultiMeshInstance3D

func _build_beam() -> void:
	_beam = MeshInstance3D.new(); var m := QuadMesh.new(); m.size = Vector2(1, 1); _beam.mesh = m; _beam.position = lighthouse; _beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _beam.custom_aabb = AABB(Vector3(-900, -200, -900), Vector3(1800, 400, 1800))
	var sm := ShaderMaterial.new(); sm.shader = load("res://world/beacon.gdshader"); _beam.material_override = sm; m_timed.append(sm); add_child(_beam); night_nodes.append(_beam)

## s: smoothed weather/lighting state from world.gd
func update(delta: float, s: Dictionary) -> void:
	_t = fposmod(_t + delta, 7200.0)
	if Game.field == null: RenderingServer.global_shader_parameter_set("snow_cover", s.snow)      # in a shift field/world/field_surface.gd lets it grow and melt
	for m in mats: m.set_shader_parameter("cloud_shadow", s.cloud_shadow)
	for m in m_timed: m.set_shader_parameter("t", _t)
	for m in [m_terrain, m_range]: m.set_shader_parameter("ceiling", Vector4(s.haze.x, s.haze.y, s.haze.z, s.ceil))
	m_build.set_shader_parameter("window_light", s.window_light); m_build.set_shader_parameter("fill", s.fill)
	_sway += delta * (0.5 + s.wind_ms * 0.16); m_trees.set_shader_parameter("sway", _sway)
	# waves follow the wind slowly: they are laid out from the middle of the airport, a quick turn would sweep them sideways over the bay
	_sea_dir = s.wind_dir if s.get("jump", false) or _sea_dir == Vector2.ZERO else Vector2.from_angle(lerp_angle(_sea_dir.angle(), s.wind_dir.angle(), 1.0 - exp(-delta / 900.0))); _sea_way += _sea_dir * delta
	m_sea.set_shader_parameter("t", _t); m_sea.set_shader_parameter("wind_dir", _sea_dir); m_sea.set_shader_parameter("way", _sea_way); m_sea.set_shader_parameter("wind_ms", s.wind_ms); m_sea.set_shader_parameter("rain", s.rain)
	_spin = fposmod(_spin + delta * clampf(s.wind_ms * 0.16, 0.12, 1.5), TAU * 10.0); m_rotor.set_shader_parameter("spin", _spin + 0.01)
	for n in night_nodes: n.visible = s.night > 0.10 or s.vis_m < 6000.0
	for sh in _ships:
		# there and back again: at the end of its line a ship turns on the spot
		var l: float = sh.c.get_baked_length(); var p: Vector2 = sh.c.sample_baked(sh.s); var q: Vector2 = sh.c.sample_baked(clampf(sh.s + 30.0 * sh.d, 0.0, l)); var n: Node3D = sh.n; var p3 := Vector3(p.x, SEA_Y, p.y)
		p3.y -= sh.drop.call(p3); n.position = p3
		var yaw: float = -atan2(q.y - p.y, q.x - p.x) if p.distance_to(q) > 1.0 and (sh.v > 0.1 or sh.new) else n.rotation.y      # one at anchor only drifts
		n.rotation = Vector3(0, yaw if sh.new else rotate_toward(n.rotation.y, yaw, delta * 0.03), 0); sh.new = false
		if absf(angle_difference(n.rotation.y, yaw)) < 0.5: sh.s += delta * sh.v * sh.d
		if sh.s >= l or sh.s <= 0.0: sh.d = -1.0 if sh.s >= l else 1.0; sh.s = clampf(sh.s, 0.0, l)
	if _sail_mm:
		# one after the other they go home when it gets dark, windy or hazy
		var any := false
		for i in _sail.size():
			var b: Array = _sail[i]; var r := fposmod(i * 0.618, 1.0); var out: bool = s.night < lerpf(0.40, 0.72, r) and s.wind_ms < lerpf(8.5, 11.5, r) and s.vis_m > lerpf(8000.0, 5000.0, r)
			b[5] = move_toward(b[5], float(out), 1.0 if s.get("jump", false) else delta / 20.0); any = any or b[5] > 0.0
		_sail_mm.visible = any
		if any:
			for i in _sail.size():
				var b: Array = _sail[i]; var a: float = b[1] + _t * b[2]; var pos := Vector3(b[0].x + cos(a) * b[3], SEA_Y, b[0].y + sin(a) * b[3] * 0.45); var hd := atan2(cos(a) * 0.45, -sin(a))
				pos.y -= pow(maxf(0.0, Vector2(pos.x, pos.z).length() - 2500.0), 2.0) / 12742000.0
				_sail_mm.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -hd) * Basis(Vector3.RIGHT, 0.10 + 0.012 * s.wind_ms + 0.03 * sin(_t * 0.9 + i)) * Basis.from_scale(Vector3.ONE * b[4] * maxf(b[5], 0.001)), pos))

var _sway := 0.0
var _sea_dir := Vector2.ZERO
var _sea_way := Vector2.ZERO
var _spin := 0.0
