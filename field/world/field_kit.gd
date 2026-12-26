class_name FieldKit
extends RefCounted
## Shared tools of the airfield's moving world: vehicle meshes, small mesh builders, lamps that glow in fog, paths.

const HALF_RWY := 22.5
static var _lib := {}
static var _far := {}
static var _mat: ShaderMaterial
static var _noise: Texture2D

static func noise() -> Texture2D:
	if _noise == null: _noise = load("res://assets/airfield/noise.png")
	return _noise

static func shader(path: String, params := {}, priority := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://field/world/" + path); m.render_priority = priority
	for k in params: m.set_shader_parameter(k, params[k])
	return m

# ------------------------------------------------------------------ vehicles
static func data(kind: String) -> Dictionary: return FieldVehicleData.D[kind] if FieldVehicleData.D.has(kind) else VehicleData.D[kind]
static func own(kind: String) -> bool: return FieldVehicleData.D.has(kind)
static func material(kind: String) -> ShaderMaterial:
	if not own(kind): return GroundVehicleVisual.material()
	if _mat == null:
		_mat = ShaderMaterial.new(); _mat.shader = load("res://vehicles/vehicle.gdshader"); var im: Image = load("res://assets/field/decals.png").get_image()
		if im.is_compressed(): im.decompress()
		im.generate_mipmaps(); _mat.set_shader_parameter("decals", ImageTexture.create_from_image(im))
	return _mat

## {name: [mesh, rest transform]}; "body" is always there.
static func parts(kind: String) -> Dictionary:
	if _lib.has(kind): return _lib[kind]
	var out := {}; var sc: PackedScene = load(("res://assets/field/%s.glb" if own(kind) or kind in ["gull", "goose"] else "res://assets/vehicles/%s.glb") % kind)
	if sc != null:
		var root := sc.instantiate(); var stack: Array = [[root, Transform3D()]]
		while not stack.is_empty():
			var q: Array = stack.pop_back(); var n: Node = q[0]
			if n is MeshInstance3D and n.mesh: out[String(n.name)] = [n.mesh, q[1]]
			for c in n.get_children(): stack.append([c, q[1] * (c.transform if c is Node3D else Transform3D())])
		root.free()
	_lib[kind] = out; return out

## One mesh for the whole vehicle in a named pose: {part: transform in vehicle space}.
static func merged(kind: String, key: String, pose := {}) -> ArrayMesh:
	var id := kind + "/" + key
	if not _far.has(id):
		var st := SurfaceTool.new(); var p := parts(kind)
		for n in p: st.append_from(p[n][0], 0, pose.get(n, p[n][1]))
		_far[id] = st.commit() if not p.is_empty() else ArrayMesh.new()
	return _far[id]

# ------------------------------------------------------------------ mesh builders
static func grid(nu: int, nv: int, layers := 1) -> ArrayMesh:      ## UV grid for the shaders that place every vertex themselves; COLOR.r = layer
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var c := PackedColorArray(); var nr := PackedVector3Array(); var ix := PackedInt32Array()
	for l in layers:
		var b := v.size()
		for i in nu + 1:
			for j in nv + 1: v.append(Vector3(i, j, l) * 0.01); uv.append(Vector2(float(i) / nu, float(j) / nv)); c.append(Color((l + 0.5) / layers, 0, 0)); nr.append(Vector3.UP)
		for i in nu:
			for j in nv: var a := b + i * (nv + 1) + j; ix.append_array([a, a + nv + 1, a + 1, a + 1, a + nv + 1, a + nv + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_NORMAL] = nr; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

static func rect(x0: float, x1: float, z0: float, z1: float, y: float, nx := 1) -> ArrayMesh:
	var v := PackedVector3Array(); var nr := PackedVector3Array(); var ix := PackedInt32Array()
	for i in nx + 1: v.append(Vector3(lerpf(x0, x1, float(i) / nx), y, z0)); v.append(Vector3(lerpf(x0, x1, float(i) / nx), y, z1)); nr.append(Vector3.UP); nr.append(Vector3.UP)
	for i in nx: ix.append_array([i * 2, i * 2 + 2, i * 2 + 1, i * 2 + 1, i * 2 + 2, i * 2 + 3])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nr; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

## A hose or cable through the points, in the vehicle shader's colours (material id).
static func tube(pts: PackedVector3Array, r: float, id := 2, sides := 7) -> ArrayMesh:
	var v := PackedVector3Array(); var nr := PackedVector3Array(); var c := PackedColorArray(); var uv := PackedVector2Array(); var ix := PackedInt32Array()
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized(); var a := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized(); var b := a.cross(d)
		for k in sides + 1: var t := TAU * k / sides; var n := a * cos(t) + b * sin(t); v.append(pts[i] + n * r); nr.append(n); c.append(Color(id / 255.0, 1, 0, 0)); uv.append(Vector2(pts[i].z, pts[i].y))
	for i in pts.size() - 1:
		for k in sides: var q := i * (sides + 1) + k; ix.append_array([q, q + 1, q + sides + 1, q + 1, q + sides + 2, q + sides + 1])
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nr; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = uv; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

static func curve(pts: Array, n := 24) -> PackedVector3Array:        ## Catmull-Rom through the points
	var out := PackedVector3Array(); var m := pts.size() - 1
	for i in m * n + 1:
		var f := minf(float(i) / n, m - 0.0001); var k := int(f); f -= k; var p0: Vector3 = pts[maxi(k - 1, 0)]; var p1: Vector3 = pts[k]; var p2: Vector3 = pts[k + 1]; var p3: Vector3 = pts[mini(k + 2, m)]
		out.append(p1.cubic_interpolate(p2, p0, p3, f))
	return out

static func multi(mesh: Mesh, n: int, custom := false, colors := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = custom; mm.use_colors = colors; mm.mesh = mesh; mm.instance_count = n
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; return mi

# ------------------------------------------------------------------ ways across the airfield
## A polyline walked by distance.
class Way extends RefCounted:
	var p := PackedVector3Array(); var at := PackedFloat32Array(); var len := 0.0
	func _init(pts: PackedVector3Array) -> void:
		for q in pts:
			if p.is_empty() or p[-1].distance_to(q) > 0.05:
				if not p.is_empty(): len += p[-1].distance_to(q)
				p.append(q); at.append(len)
	func pos(s: float) -> Vector3:
		if p.size() < 2: return p[0] if not p.is_empty() else Vector3.ZERO
		if s <= 0.0: return p[0]
		if s >= len: return p[-1]
		var i := at.bsearch(s); i = clampi(i, 1, p.size() - 1); return p[i - 1].lerp(p[i], inverse_lerp(at[i - 1], at[i], s))
	func hdg(s: float) -> float: return Units.hdg_of(pos(minf(s + 2.5, len)) - pos(maxf(s - 2.5, 0.0))) if len > 0.1 else 0.0

static func node_way(ids: Array) -> Array: return Airport.node_points(ids)

## Screen size of something `size` metres big at p.
static func pixels(cam: Camera3D, p: Vector3, size: float) -> float:
	if cam == null: return 0.0
	return size / maxf(cam.global_position.distance_to(p), 0.5) * cam.get_viewport().get_visible_rect().size.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
