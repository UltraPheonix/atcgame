class_name AfLines
extends RefCounted
## Collects painted lines, stains and painted text into one mesh for lines.gdshader. Drawn in the order added.

const WHITE := Color(0.74, 0.74, 0.71)
const YELLOW := Color(0.70, 0.445, 0.050)
const BLACK := Color(0.018, 0.018, 0.02)
const RED := Color(0.255, 0.024, 0.020)
const Y := 0.004

var _v := PackedVector3Array(); var _c := PackedColorArray(); var _uv := PackedVector2Array(); var _uv2 := PackedVector2Array()
var _cu := PackedFloat32Array(); var _ix := PackedInt32Array()

## A stripe `w` metres wide along pts. dash = Vector2(period, painted length) or ZERO. soft = blurred stain.
func stripe(pts: PackedVector3Array, w: float, col: Color, dash := Vector2.ZERO, soft := false, start := 0.0) -> void:
	if pts.size() < 2: return
	var p := pts
	for i in pts.size() - 1:
		if pts[i].distance_to(pts[i + 1]) > 70.0: p = AfLayout.resample(pts, 60.0); break
	var total := AfLayout.length(p)
	var s := 0.0; var base := _v.size(); var n := p.size()
	var u2 := Vector2(-1.0, 0.0) if soft else dash
	for i in n:
		if i > 0: s += p[i].distance_to(p[i - 1])
		var lat := AfLayout.lateral(p, i)
		var k := lat.length(); lat /= k
		var end := -1.0 if i == 0 else (1.0 if i == n - 1 else 0.0)
		for side in [-1.0, 1.0]:
			_v.append(Vector3(p[i].x, Y, p[i].z)); _c.append(col); _uv.append(Vector2(s + start, total + start)); _uv2.append(u2)
			_cu.append(lat.x); _cu.append(lat.z); _cu.append(w * 0.5 * side); _cu.append(end)
		if i > 0:
			var q := base + i * 2
			_ix.append_array([q - 2, q - 1, q, q, q - 1, q + 1])

func line(a: Vector3, b: Vector3, w: float, col: Color, dash := Vector2.ZERO) -> void:
	stripe(PackedVector3Array([a, b]), w, col, dash)

## Rectangle centred on c, `len` along d, `w` across.
func bar(c: Vector3, d: Vector3, len: float, w: float, col: Color) -> void:
	stripe(PackedVector3Array([c - d * len * 0.5, c + d * len * 0.5]), w, col)

func outline(r: Rect2, w: float, col: Color, dash := Vector2.ZERO) -> void:
	var a := Vector3(r.position.x, 0, r.position.y); var c := Vector3(r.end.x, 0, r.end.y)
	var b := Vector3(c.x, 0, a.z); var d := Vector3(a.x, 0, c.z)
	line(a, b, w, col, dash); line(b, c, w, col, dash); line(c, d, w, col, dash); line(d, a, w, col, dash)

func _quad(o: Vector3, r: Vector3, u: Vector3, uv0: Vector2, uv1: Vector2, col: Color, kind: float) -> void:
	var b := _v.size()
	for q in [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0]]:
		var p: Vector3 = o + r * q[0] + u * q[1]
		_v.append(Vector3(p.x, Y, p.z)); _c.append(col); _uv.append(Vector2(lerpf(uv0.x, uv1.x, q[0]), lerpf(uv1.y, uv0.y, q[1]))); _uv2.append(Vector2(-kind, 0))
		_cu.append_array([1.0, 0.0, 0.0, 0.0])
	_ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

## Soft irregular stain (oil, tyre scuffs).
func blotch(c: Vector3, size: Vector2, col: Color, d := Vector3(0, 0, -1)) -> void:
	var r := AfLayout.right(d)
	_quad(c - r * size.x * 0.5 - d * size.y * 0.5, r * size.x, d * size.y, Vector2.ZERO, Vector2.ONE, col, 3.0)

static func text_width(t: String, cap: float) -> float:
	var w := 0.0
	for ch in t: w += AfGlyphs.G[ch].adv * cap if ch != " " else cap * 0.4
	return w

## Painted text read by someone looking along d; c = centre of the baseline, cap = letter height, sx = horizontal scale.
func text(t: String, c: Vector3, d: Vector3, cap: float, col: Color, sx := 1.0) -> void:
	var r := AfLayout.right(d)
	var x := -text_width(t, cap) * 0.5 * sx
	for ch in t:
		if ch == " ": x += cap * 0.4 * sx; continue
		var g: Dictionary = AfGlyphs.G[ch]
		_quad(c + r * (x + g.ox * cap * sx) + d * g.oy * cap, r * g.gw * cap * sx, d * g.gh * cap, Vector2(g.u, g.v), Vector2(g.u + g.w, g.v + g.h), col, 2.0)
		x += g.adv * cap * sx

## FAA runway numeral, w x h metres, baseline centre at c.
func numeral(ch: String, c: Vector3, d: Vector3, w: float, h: float, col: Color) -> void:
	var g: Dictionary = AfGlyphs.G["rwy_" + ch]; var r := AfLayout.right(d)
	var px: float = g.px * w; var py: float = g.py * h
	_quad(c - r * (w * 0.5 + px) - d * py, r * (w + px * 2.0), d * (h + py * 2.0), Vector2(g.u, g.v), Vector2(g.u + g.w, g.v + g.h), col, 2.0)

func count() -> int:
	return _ix.size() / 3

func build(mat: Material, name: String) -> MeshInstance3D:
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v; a[Mesh.ARRAY_COLOR] = _c; a[Mesh.ARRAY_TEX_UV] = _uv; a[Mesh.ARRAY_TEX_UV2] = _uv2; a[Mesh.ARRAY_CUSTOM0] = _cu; a[Mesh.ARRAY_INDEX] = _ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.name = name; mi.mesh = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = m.get_aabb().grow(40.0); mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi
