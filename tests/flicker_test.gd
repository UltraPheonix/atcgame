extends RefCounted
## Two faces of different material in one plane flicker, because the card cannot tell which one is in front: once there were patches of wood in the steel of the kitchen sink. This finds such places in the
## top room, on the stair and in the radar room (assets/tower/tower.glb), if a player can see them. Half a millimetre between the two is enough, see props.sink() in tools/make_tower_props.py.
const FILE := "res://assets/tower/tower.glb"
const GAP := 0.0001          ## closer than this is one plane
const SMALL := 0.00003       ## triangles below 0.3 square centimetres are not looked at
const PLACE := 0.0001        ## so much of two faces has to lie in one another, in one place of half a metre: one square centimetre
const CELL := 0.25
var p := PackedVector3Array(); var mat := PackedInt32Array(); var names: Array[String] = []; var solid := []

func run() -> Array:
	var f := []; var t0 := Time.get_ticks_msec(); _read()
	var found := _places(); var eyes := _eyes(); var seen := 0; var hidden := 0
	for k in found:
		var g: Dictionary = found[k]; if g.area < PLACE: continue
		var sight := false
		for q: Vector3 in g.at: if _visible(q, g.n, eyes): sight = true; f.append("%s and %s lie in one plane at %s: %.1f square centimetres" % [names[k[0]], names[k[1]], str(q.snappedf(0.01)), g.area * 1e4]); break
		if sight: seen += 1
		else: hidden += 1
	print("  faces in one plane: %d triangles looked at, %d places where nobody sees it, %d in sight, %.1f s" % [mat.size(), hidden, seen, (Time.get_ticks_msec() - t0) / 1000.0])
	if mat.size() < 200000 or hidden < 20: f.append("the search does not work: %d triangles, %d places" % [mat.size(), hidden])
	return f

## the points as they are in the file: the engine rounds them to a quarter of a millimetre
func _read() -> void:
	var b := FileAccess.get_file_as_bytes(FILE); var n := b.decode_u32(12); var j: Dictionary = JSON.parse_string(b.slice(20, 20 + n).get_string_from_utf8()); var at := 28 + n
	var part := func(i: int) -> Array: # [type, number, bytes, bytes for one]
		var a: Dictionary = j.accessors[i]; var v: Dictionary = j.bufferViews[a.bufferView]; var o: int = at + int(v.get("byteOffset", 0)) + int(a.get("byteOffset", 0)); return [int(a.componentType), int(a.count), b.slice(o, o + int(v.byteLength)), int(v.byteLength) / int(a.count)]
	for nd: Dictionary in j.nodes:
		var w := String(nd.name).split("__"); if not w[0] in ["cab", "stair", "radar"] or "shade" in w or w[1].ends_with("glass") or w[1] == "water": continue
		var q: Dictionary = j.meshes[nd.mesh].primitives[0]; var v: PackedFloat32Array = part.call(q.attributes.POSITION)[2].to_float32_array(); var c: Array = part.call(q.attributes.COLOR_0); var ix: Array = part.call(q.indices); var faces := PackedVector3Array(); var fam := w[1].begins_with("fam_"); var own := {}
		for i in ix[1]: var e: int = (ix[2].decode_u16(i * 2) if ix[0] == 5123 else ix[2].decode_u32(i * 4)) * 3; faces.append(Vector3(v[e], v[e + 1], v[e + 2]))
		for t in range(0, faces.size(), 3):
			if (faces[t + 1] - faces[t]).cross(faces[t + 2] - faces[t]).length_squared() < SMALL * SMALL * 4.0: continue
			var k := -1; if fam: var e: int = ix[2].decode_u16(t * 2) if ix[0] == 5123 else ix[2].decode_u32(t * 4); k = c[2][e * 4 + 3] if c[0] == 5121 else roundi((c[2].decode_u16(e * 8 + 6) / 65535.0 if c[0] == 5123 else c[2].decode_float(e * 16 + 12)) * 255.0)
			if not own.has(k):
				var s := w[1] + ("/%d" % k if fam else ""); own[k] = names.find(s)
				if own[k] < 0: own[k] = names.size(); names.append(s)
			p.append(faces[t]); p.append(faces[t + 1]); p.append(faces[t + 2]); mat.append(own[k])
		var box := AABB(faces[0], Vector3.ZERO); for x in faces: box = box.expand(x)
		var tm := TriangleMesh.new(); tm.create_from_faces(faces); solid.append([box.grow(0.001), tm])

func _normal(t: int) -> Vector3: return (p[t * 3 + 1] - p[t * 3]).cross(p[t * 3 + 2] - p[t * 3]).normalized()

## what may lie in one plane: the same quarter of a metre, the same direction, the same millimetre along it (and the next one)
func _keys(t: int) -> PackedInt64Array:
	var o := PackedInt64Array(); var n := _normal(t); var b := AABB(p[t * 3], Vector3.ZERO).expand(p[t * 3 + 1]).expand(p[t * 3 + 2]); var lo := Vector3i((b.position / CELL - Vector3.ONE * 0.01).floor()); var hi := Vector3i((b.end / CELL + Vector3.ONE * 0.01).floor())
	var way := ((roundi(n.x * 10.0) + 16) * 32 + roundi(n.y * 10.0) + 16) * 32 + roundi(n.z * 10.0) + 16
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1):
		var d := n.dot(p[t * 3] - Vector3(x, y, z) * CELL) * 1000.0; var r := floori(d); var k := ((((x + 512) * 1024 + y + 512) * 1024 + z + 512) * 32768 + way) * 2048 + r + 1024
		o.append(k); o.append(k + (1 if d - r > 0.5 else -1))
	return o

func _places() -> Dictionary:
	var many := {}; var at := {}; var out := {}; var done := {}
	for t in mat.size(): for k in _keys(t): if many.get_or_add(k, mat[t]) != mat[t]: many[k] = -1
	for t in mat.size(): for k in _keys(t):
		if many[k] == -1: at.get_or_add(k, []).append(t)
	for q in at:
		var l: Array = at[q]
		for i in l.size(): for j in range(i + 1, l.size()):
			var a: int = l[i]; var b: int = l[j]; if mat[a] == mat[b]: continue
			var key := Vector2i(mini(a, b), maxi(a, b)); if done.has(key): continue
			done[key] = true; if (p[a * 3 + 1] - p[a * 3]).cross(p[a * 3 + 2] - p[a * 3]).length_squared() < (p[b * 3 + 1] - p[b * 3]).cross(p[b * 3 + 2] - p[b * 3]).length_squared(): var c := a; a = b; b = c
			var n := _normal(a); var m := _normal(b); if n.dot(m) < 0.9999: continue
			var u := (p[a * 3 + 1] - p[a * 3]).normalized(); var w := n.cross(u); var o := p[a * 3]; var g := [PackedVector2Array(), PackedVector2Array()]
			for s in 2: for c in 3: var e := p[[a, b][s] * 3 + c] - o; g[s].append(Vector2(e.dot(u), e.dot(w)))
			for c: PackedVector2Array in Geometry2D.intersect_polygons(g[0], g[1]):
				var area := 0.0; var mid := Vector2.ZERO
				for e in c.size(): area += c[e].cross(c[(e + 1) % c.size()]) * 0.5; mid += c[e] / c.size()
				var x := o + u * mid.x + w * mid.y; if absf((x - p[b * 3]).dot(m)) > GAP: continue
				var k := [mini(mat[a], mat[b]), maxi(mat[a], mat[b]), Vector3i((n * 9.0).round()), Vector3i((x * 2.0).round())]
				if not out.has(k): out[k] = {"area": 0.0, "n": n, "at": []}
				out[k].area += absf(area); if out[k].at.size() < 8 and absf(area) > 1e-6: out[k].at.append(x)
	return out

## where the eyes of somebody who stands or sits can be: in the top room, in the radar room, on the stair (none of them inside the wall at z 2.78 to 2.9)
func _eyes() -> PackedVector3Array:
	var o := PackedVector3Array()
	for x in range(-10, 11): for z in range(-10, 11):
		var q := Vector3(x, 0, z) * 0.65; if maxf(maxf(absf(q.x), absf(q.z)), (absf(q.x) + absf(q.z)) / sqrt(2.0)) > 6.5: continue
		for h in [51.2, 51.65, 46.7, 47.15]: o.append(Vector3(q.x, h, q.z))
	for i in 20: for z in [3.1, 3.5, 3.9]: o.append(Vector3(-4.0 + i * 0.32, 47.2 + i * 0.22, z))
	return o

func _visible(x: Vector3, n: Vector3, eyes: PackedVector3Array) -> bool:
	var to := x + n * 0.0006
	for e in eyes:
		if (e - x).dot(n) < 0.05 * e.distance_to(x): continue
		var free := true
		for s in solid: if s[0].intersects_segment(e, to) and not s[1].intersect_segment(e, to).is_empty(): free = false; break
		if free: return true
	return false
