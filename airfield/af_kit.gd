class_name AfKit
extends RefCounted
## Tiny mesh builder for buildings and equipment. Everything shares structures.gdshader: colour in COLOR (sRGB),
## night glow in COLOR.a, surface pattern in UV2.x with one parameter in UV2.y, metres in UV.

enum {PLAIN, SEAM, CORRUGATED, CURTAIN, PANEL, GLOW, PAINT, WINDOWS, ROOF, SKYLIGHT, LOUVER, DOOR, SOLAR, CHROME, LEAF, GLASS, CARPAINT, BARK}

var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var ix := PackedInt32Array()
var xf := Transform3D.IDENTITY
static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new(); _mat.shader = load("res://airfield/structures.gdshader"); _mat.set_shader_parameter("noise", load("res://assets/airfield/noise.png")); Photo.lay(_mat, {"zinc_": "zinc", "cast": "cast", "felt_": "felt_roof", "bark": "bark"})
	return _mat

## p0..p3 clockwise seen from the front. uv in metres: u along p0->p1, v along p0->p3.
func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, pat := 0, par := 0.0, glow := 0.0, uo := Vector2.ZERO) -> void:
	var a := xf * p0; var b := xf * p1; var d := xf * p2; var e := xf * p3
	var nr := (d - a).cross(b - a)
	if nr.length_squared() < 1e-12: nr = (e - a).cross(d - a)
	nr = nr.normalized()
	var base := v.size(); var w := p0.distance_to(p1); var h := p0.distance_to(p3)
	v.append_array([a, b, d, e]); n.append_array([nr, nr, nr, nr])
	var k := Color(col.r, col.g, col.b, glow); c.append_array([k, k, k, k])
	uv.append_array([uo, uo + Vector2(w, 0), uo + Vector2(w, h), uo + Vector2(0, h)])
	var u := Vector2(pat, par); uv2.append_array([u, u, u, u])
	ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

func tri(p0: Vector3, p1: Vector3, p2: Vector3, col: Color, pat := 0, par := 0.0) -> void:
	var a := xf * p0; var b := xf * p1; var d := xf * p2; var nr := (d - a).cross(b - a).normalized(); var base := v.size()
	v.append_array([a, b, d]); n.append_array([nr, nr, nr]); var k := Color(col.r, col.g, col.b, 0.0); c.append_array([k, k, k])
	uv.append_array([Vector2.ZERO, Vector2(p0.distance_to(p1), 0), Vector2(0, p0.distance_to(p2))]); var u := Vector2(pat, par); uv2.append_array([u, u, u]); ix.append_array([base, base + 1, base + 2])

## Vertical wall from a to b (seen from outside, a is on the left), y0..y1.
func wall(a: Vector2, b: Vector2, y0: float, y1: float, col: Color, pat := 0, par := 0.0, glow := 0.0) -> void:
	quad(Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b.x, y0, b.y), Vector3(a.x, y0, a.y), col, pat, par, glow)

## Horizontal rectangle facing up.
func flat(r: Rect2, y: float, col: Color, pat := 0, par := 0.0, glow := 0.0) -> void:
	quad(Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y), col, pat, par, glow)

## Axis-aligned box from centre of its base. sides/top may use different patterns.
func box(p: Vector3, s: Vector3, col: Color, pat := 0, par := 0.0, top_col := Color(0, 0, 0, 0), top_pat := -1, bottom := false, glow := 0.0) -> void:
	var x0 := p.x - s.x * 0.5; var x1 := p.x + s.x * 0.5; var z0 := p.z - s.z * 0.5; var z1 := p.z + s.z * 0.5; var y0 := p.y; var y1 := p.y + s.y
	wall(Vector2(x1, z0), Vector2(x0, z0), y0, y1, col, pat, par, glow); wall(Vector2(x0, z1), Vector2(x1, z1), y0, y1, col, pat, par, glow)
	wall(Vector2(x0, z0), Vector2(x0, z1), y0, y1, col, pat, par, glow); wall(Vector2(x1, z1), Vector2(x1, z0), y0, y1, col, pat, par, glow)
	flat(Rect2(x0, z0, s.x, s.z), y1, col if top_col.a == 0.0 else top_col, pat if top_pat < 0 else top_pat, par, glow)
	if bottom: quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), col, pat, par, glow)

## Square bar between two points.
func beam(a: Vector3, b: Vector3, w: float, col: Color, pat := 0) -> void:
	var d := (b - a).normalized(); var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var r := d.cross(up).normalized() * w * 0.5; var u := r.cross(d).normalized() * w * 0.5
	var q := [r + u, r - u, -r - u, -r + u]
	for i in 4:
		var e: Vector3 = q[i]; var f: Vector3 = q[(i + 1) % 4]
		quad(a + e, b + e, b + f, a + f, col, pat)
	quad(b + q[0], b + q[3], b + q[2], b + q[1], col, pat); quad(a + q[0], a + q[1], a + q[2], a + q[3], col, pat)

## Upright (tapered) cylinder with smooth sides and a cap.
func cyl(p: Vector3, r0: float, r1: float, h: float, seg: int, col: Color, pat := 0, par := 0.0, cap := true, glow := 0.0) -> void:
	var base := v.size(); var k := Color(col.r, col.g, col.b, glow); var u := Vector2(pat, par); var sl := (r0 - r1) / maxf(h, 0.001)
	for i in seg + 1:
		var a := TAU * i / seg; var d := Vector3(cos(a), 0, sin(a)); var nr := (xf.basis * Vector3(d.x, sl, d.z)).normalized()
		v.append(xf * (p + d * r0)); v.append(xf * (p + d * r1 + Vector3(0, h, 0))); n.append(nr); n.append(nr); c.append(k); c.append(k)
		uv.append(Vector2(a * r0, h)); uv.append(Vector2(a * r0, 0)); uv2.append(u); uv2.append(u)
	for i in seg:
		var q := base + i * 2; ix.append_array([q, q + 3, q + 1, q, q + 2, q + 3])
	if cap and r1 > 0.001:
		base = v.size(); var up := (xf.basis * Vector3.UP).normalized()
		v.append(xf * (p + Vector3(0, h, 0))); n.append(up); c.append(k); uv.append(Vector2.ZERO); uv2.append(u)
		for i in seg + 1:
			var a := TAU * i / seg; v.append(xf * (p + Vector3(cos(a) * r1, h, sin(a) * r1))); n.append(up); c.append(k); uv.append(Vector2(cos(a), sin(a)) * r1); uv2.append(u)
		for i in seg: ix.append_array([base, base + 1 + i, base + 2 + i])

## A flat round plate, facing up.
func disc(y: float, r: float, seg: int, col: Color, pat := 0) -> void:
	var base := v.size(); var up := (xf.basis * Vector3.UP).normalized()
	for i in seg:
		var a := TAU * i / seg; v.append(xf * Vector3(cos(a) * r, y, sin(a) * r)); n.append(up); c.append(Color(col.r, col.g, col.b, 0.0)); uv.append(Vector2(cos(a), sin(a)) * r); uv2.append(Vector2(pat, 0))
	for i in seg - 2: ix.append_array([base, base + 1 + i, base + 2 + i])

## Smooth surface y = f(x, z) over a grid, facing up (or down). f: Callable(x, z) -> float. uv = (x, z).
func sheet(x0: float, x1: float, z0: float, z1: float, nx: int, nz: int, f: Callable, col: Color, pat := 0, par := 0.0, down := false, glow := 0.0) -> void:
	var base := v.size(); var k := Color(col.r, col.g, col.b, glow); var u := Vector2(pat, par); var e := 0.05
	for i in nx + 1:
		var x := lerpf(x0, x1, float(i) / nx)
		for j in nz + 1:
			var z := lerpf(z0, z1, float(j) / nz); var y: float = f.call(x, z)
			var nr := Vector3(y - f.call(x + e, z), e, y - f.call(x, z + e)).normalized()
			v.append(xf * Vector3(x, y, z)); n.append(xf.basis * (-nr if down else nr)); c.append(k); uv.append(Vector2(x, z)); uv2.append(u)
	for i in nx:
		for j in nz:
			var a := base + i * (nz + 1) + j; var b := a + nz + 1
			if down: ix.append_array([a, a + 1, b + 1, a, b + 1, b])
			else: ix.append_array([a, b, b + 1, a, b + 1, a + 1])

## Copy another kit's geometry in with a transform.
func add(o: AfKit, t: Transform3D) -> void:
	var base := v.size(); var q := xf * t
	v.append_array(q * o.v); var b := Transform3D(q.basis.orthonormalized(), Vector3.ZERO); n.append_array(b * o.n)
	c.append_array(o.c); uv.append_array(o.uv); uv2.append_array(o.uv2)
	var k := ix.size(); ix.resize(k + o.ix.size())
	for i in o.ix.size(): ix[k + i] = o.ix[i] + base

func tris() -> int: return ix.size() / 3

## coarse: plainer versions for further away, [[kit, metres by which it is off], ...], finest first. The engine takes the next one where that is about a pixel, nearer or further with the binoculars.
func mesh(coarse := []) -> ArrayMesh:
	var a := []; a.resize(Mesh.ARRAY_MAX); var all := self; var lods := {}
	if coarse.size() > 0:
		all = AfKit.new(); all.add(self, Transform3D.IDENTITY)
		for q: Array in coarse: var from := all.ix.size(); all.add(q[0], Transform3D.IDENTITY); lods[float(q[1])] = all.ix.slice(from); all.ix.resize(from)
	a[Mesh.ARRAY_VERTEX] = all.v; a[Mesh.ARRAY_NORMAL] = all.n; a[Mesh.ARRAY_COLOR] = all.c; a[Mesh.ARRAY_TEX_UV] = all.uv; a[Mesh.ARRAY_TEX_UV2] = all.uv2; a[Mesh.ARRAY_INDEX] = all.ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods); m.surface_set_material(0, material()); return m

func node(nm: String, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = nm; mi.mesh = mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## For things that never move: one node to look at, which throws no shadow. Its triangles go into the common shade of the airport instead.
func spread(nm: String) -> MeshInstance3D:
	shade(); return node(nm, false)

const SQUARE := 400.0
const SHADES := "res://assets/airfield/shade.glb"
static var gather := false              ## only tests/airfield_shade_test.gd puts the shade together, the game has it ready
static var _shade := {}                ## square -> [points, indices, point -> index]

## Adds the triangles to the common shade, at every one of these places.
func shade(at: Array = [Transform3D.IDENTITY]) -> void:
	if not gather: return
	for t: Transform3D in at:
		var p := t * v
		for i in range(0, ix.size(), 3):
			var m := (p[ix[i]] + p[ix[i + 1]] + p[ix[i + 2]]) / 3.0; var q: Array = _shade.get_or_add(Vector2i((Vector2(m.x, m.z) / SQUARE).floor()), [PackedVector3Array(), PackedInt32Array(), {}])
			for j in 3:
				var o := p[ix[i + j]]; var k: int = q[2].get(o, -1)
				if k < 0: k = q[0].size(); q[0].append(o); q[2][o] = k
				q[1].append(k)

## The shadow of everything that went into shade(), as squares that only throw shadows. The sun's shadow reaches 1300 m in four steps: each step draws the few squares it covers instead of every
## building, mast and trolley of the airport four times. Ready in a file, lighter than the things themselves: no dot of the shadow map is smaller than 8 cm where they stand.
static func shades() -> Node3D:
	var root := Node3D.new(); root.name = "Shade"; if not ResourceLoader.exists(SHADES): push_warning("airfield: no " + SHADES); return root
	var all: Node = (load(SHADES) as PackedScene).instantiate()
	for mi: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
		mi.owner = null; mi.get_parent().remove_child(mi); mi.name = String(mi.name).get_slice("__", 0); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; root.add_child(mi)
	all.free(); return root

## Many copies of this mesh. xfs: Array[Transform3D], cols: tints (white = unchanged).
func multi(nm: String, xfs: Array, cols := [], far := 0.0, shadow := true, shape: Mesh = null) -> MultiMeshInstance3D:
	var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.use_custom_data = true; m.mesh = mesh() if shape == null else shape; m.instance_count = xfs.size(); var f := PackedFloat32Array(); f.resize(xfs.size() * 16)
	for i in xfs.size(): # all at once: one way to the graphics card instead of two for each
		var t: Transform3D = xfs[i]; var b := t.basis; var o := t.origin; var w: Color = cols[i] if i < cols.size() else Color(1, 1, 1, 0); var k := i * 16
		f[k] = b.x.x; f[k + 1] = b.y.x; f[k + 2] = b.z.x; f[k + 3] = o.x; f[k + 4] = b.x.y; f[k + 5] = b.y.y; f[k + 6] = b.z.y; f[k + 7] = o.y; f[k + 8] = b.x.z; f[k + 9] = b.y.z; f[k + 10] = b.z.z; f[k + 11] = o.z; f[k + 12] = w.r; f[k + 13] = w.g; f[k + 14] = w.b; f[k + 15] = w.a
	m.buffer = f
	var mi := MultiMeshInstance3D.new(); mi.multimesh = m; mi.name = nm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if far > 0.0: mi.visibility_range_end = far; mi.visibility_range_end_margin = far * 0.05
	return mi
