class_name PeopleProps
extends RefCounted
## The things people carry: a mug of their own and a toolbox. Small meshes in the look of the clothes shader, so they take the light of the room like the people do.

static func _st() -> Dictionary: return {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "u2": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()}

static func _mesh(a: Dictionary) -> ArrayMesh:
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = a.v; arr[Mesh.ARRAY_NORMAL] = a.n; arr[Mesh.ARRAY_TEX_UV] = a.uv; arr[Mesh.ARRAY_TEX_UV2] = a.u2; arr[Mesh.ARRAY_COLOR] = a.c; arr[Mesh.ARRAY_INDEX] = a.i
	var t := PackedFloat32Array(); for n: Vector3 in a.n: var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized(); t.append_array([x.x, x.y, x.z, 1.0])
	arr[Mesh.ARRAY_TANGENT] = t; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); return m

static func _put(a: Dictionary, p: Vector3, n: Vector3, slot: int, open := 0.9) -> void:
	a.v.append(p); a.n.append(n); a.uv.append(Vector2(p.x + p.z, p.y)); a.u2.append(Vector2(slot, 1.0)); a.c.append(Color(open, open, open, 1))

## Turned round the y axis: profile [radius, height] from bottom to top.
static func _lathe(a: Dictionary, prof: Array, slot: int, seg := 20, open := 0.9) -> void:
	var b: int = a.v.size(); var k := prof.size()
	for i in k:
		var p: Array = prof[i]; var q: Array = prof[maxi(i - 1, 0)]; var r: Array = prof[mini(i + 1, k - 1)]; var n := Vector2(r[1] - q[1], -(r[0] - q[0])).normalized()
		for j in seg + 1: var g := TAU * j / seg; _put(a, Vector3(p[0] * cos(g), p[1], p[0] * sin(g)), Vector3(n.x * cos(g), n.y, n.x * sin(g)), slot, open)
	for i in k - 1:
		for j in seg: var o := b + i * (seg + 1) + j; a.i.append_array([o, o + seg + 1, o + 1, o + 1, o + seg + 1, o + seg + 2])

static func _tube(a: Dictionary, pts: Array, r: float, slot: int, seg := 8) -> void:
	var b: int = a.v.size(); var x := Vector3.RIGHT
	for i in pts.size():
		var t: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - pts[maxi(i - 1, 0)]).normalized(); x = (x - t * x.dot(t)); x = x.normalized() if x.length() > 0.05 else t.cross(Vector3.UP).normalized(); var y := t.cross(x)
		for j in seg + 1: var g := TAU * j / seg; var n := x * cos(g) + y * sin(g); _put(a, pts[i] + n * r, n, slot)
	for i in pts.size() - 1:
		for j in seg: var o := b + i * (seg + 1) + j; a.i.append_array([o, o + 1, o + seg + 1, o + 1, o + seg + 2, o + seg + 1])

static func _box(a: Dictionary, c: Vector3, s: Vector3, slot: int, bevel := 0.006) -> void:
	var h := s * 0.5
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO; n[ax] = sg; var u := Vector3.ZERO; u[(ax + 1) % 3] = 1.0; var w := n.cross(u); var b: int = a.v.size(); var hu := h[(ax + 1) % 3] - bevel; var hw := absf(w.dot(h)) - bevel
			for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]: _put(a, c + n * h[ax] + u * hu * q[0] + w * hw * q[1], (n * 3.0 + u * q[0] * 0.5 + w * q[1] * 0.5).normalized(), slot)
			a.i.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
	# the bevels: one thin band per edge keeps the box from looking like paper
	for ax in 3:
		var u := Vector3.ZERO; u[ax] = 1.0; var p := Vector3.ZERO; p[(ax + 1) % 3] = 1.0; var w := Vector3.ZERO; w[(ax + 2) % 3] = 1.0
		for sp: float in [-1.0, 1.0]:
			for sw: float in [-1.0, 1.0]:
				var b: int = a.v.size(); var hp := h[(ax + 1) % 3]; var hh := h[(ax + 2) % 3]; var hu := h[ax] - bevel; var n := (p * sp + w * sw).normalized()
				for q in [[-1, 0], [1, 0], [1, 1], [-1, 1]]: _put(a, c + u * hu * q[0] + p * sp * (hp if q[1] == 0 else hp - bevel) + w * sw * (hh - bevel if q[1] == 0 else hh), n, slot)
				if sp * sw > 0.0: a.i.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
				else: a.i.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

static func _dress(m: ArrayMesh, colors: Array, kinds: Array) -> MeshInstance3D:
	var mt := ShaderMaterial.new(); mt.shader = load("res://people/cloth.gdshader"); mt.set_shader_parameter("weave", PeopleLook.tex("cloth.png")); var c := PackedVector3Array(); var k: Array[Vector4] = []
	for i in 18: var l: Color = (colors[mini(i, colors.size() - 1)] as Color).srgb_to_linear(); c.append(Vector3(l.r, l.g, l.b)); k.append(PeopleLook.KINDS[kinds[mini(i, kinds.size() - 1)]])
	mt.set_shader_parameter("colors", c); mt.set_shader_parameter("kinds", k); var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mt; mi.layers = 2; return mi

## A mug with coffee in it; origin at the middle of the handle, the mug stands along -x of it.
static func mug(color: Color) -> MeshInstance3D:
	var a := _st(); _lathe(a, [[0.0, 0.0], [0.034, 0.0], [0.039, 0.006], [0.041, 0.05], [0.041, 0.092], [0.0395, 0.095], [0.0375, 0.092], [0.037, 0.02]], 0, 22); _lathe(a, [[0.0372, 0.078], [0.0, 0.0781]], 1, 22, 0.7)
	var h := []; for i in 11: var g := lerpf(-1.25, 1.25, i / 10.0); h.append(Vector3(0.040 + 0.030 * cos(g), 0.048 + 0.030 * sin(g), 0)); 
	_tube(a, h, 0.0058, 0); for i in a.v.size(): a.v[i] -= Vector3(0.066, 0.048, 0)
	return _dress(_mesh(a), [color, Color(0.09, 0.05, 0.03)], ["horn", "horn"])

## A steel toolbox; origin in the middle of its handle, long side along z.
static func toolbox(color: Color) -> MeshInstance3D:
	var a := _st(); _box(a, Vector3(0, -0.185, 0), Vector3(0.20, 0.17, 0.42), 0, 0.010); _box(a, Vector3(0, -0.085, 0), Vector3(0.16, 0.05, 0.42), 0, 0.010); _box(a, Vector3(0, -0.108, 0), Vector3(0.206, 0.008, 0.424), 1, 0.002)
	for s: float in [-1.0, 1.0]: _box(a, Vector3(0.101, -0.115, 0.12 * s), Vector3(0.012, 0.05, 0.03), 2, 0.003); _box(a, Vector3(0, -0.268, 0.17 * s), Vector3(0.18, 0.012, 0.03), 1, 0.002)
	_tube(a, [Vector3(0, -0.062, 0.115), Vector3(0, -0.02, 0.105), Vector3(0, 0.0, 0.085), Vector3(0, 0.0, 0.0), Vector3(0, 0.0, -0.085), Vector3(0, -0.02, -0.105), Vector3(0, -0.062, -0.115)], 0.0095, 1)
	return _dress(_mesh(a), [color, Color(0.05, 0.05, 0.055), Color(0.6, 0.6, 0.58)], ["horn", "rubber", "steel"])
