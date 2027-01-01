extends RefCounted
## Coarser levels of a mesh that say how far off they really are, for the bakes of the vehicles and the switches (vehicles/bake_vehicles.gd, tools/bake_switches.gd).
## ImporterMesh.generate_lods counts the turn of the normals as well: it was so careful that a bus 800 m away was drawn to the last screw, and three times more for its shadow,
## and at other places so careless that a cone was a scrap of orange.
##
##   Levels.new(steps, of, keep).levels(arrays)     steps: by how many metres a surface may leave its place. of(arrays, vertex): what belongs together, for example the number of the material; only that is
##                                                  joined. keep: those that stay as they are. Gives {metres * SURE: indices} for add_surface_from_arrays(); some corners are added to `arrays`
##
## It thinks in the size of a car: what is smaller than a hand has to be made larger first.

## For the light on a rounded edge: that is three times as wide as the edge is far from a sharp one.
const SURE := 3.0
var steps := []
var of: Callable
var keep := []
## The colour of a corner says something about its place (the switches: red is how open it lies, green how worn it is), and a coarse face has only corners: a whole plate would be as dark as its rim. With
## `soft` every piece gets the corner colours that come closest to the surface it stands for, and where that is still more than MISS beside it in the mean, the piece stays as it was.
var soft := false
const MISS := 0.10

func _init(steps_: Array, of_: Callable, keep_ := []) -> void: steps = steps_; of = of_; keep = keep_

func levels(a: Array) -> Dictionary:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var out := {}; var mats := {}; var new := {}; var kind := []; for t in range(0, ix.size(), 3): kind.append(of.call(a, ix[t]))
	for t in range(0, ix.size(), 3): var m: int = kind[t / 3]; if not mats.has(m): mats[m] = PackedInt32Array()
	for t in range(0, ix.size(), 3): var m: int = kind[t / 3]; var l: PackedInt32Array = mats[m]; l.append_array([ix[t], ix[t + 1], ix[t + 2]]); mats[m] = l
	var last := ix.size(); var whole := AABB(p[0], Vector3.ZERO); for x in p: whole = whole.expand(x)
	var long := whole.get_longest_axis_size()
	for off: float in steps:
		if off > long * (0.1 if long < 2.5 else 0.2): break      # of a person or a cone something has to be left
		var got := PackedInt32Array()
		for m: int in mats:
			if m in keep: got.append_array(mats[m]); continue
			# one corner per place, whatever its normals: else every edge would be a seam that nothing may cross
			var at := {}; var v := PackedVector3Array(); var who: Array[PackedInt32Array] = []; var w := PackedInt32Array()
			for i: int in mats[m]:
				var k := Vector3i((p[i] * 5000.0).round()); if not at.has(k): at[k] = v.size(); v.append(p[i]); who.append(PackedInt32Array())
				var j: int = at[k]; if not i in who[j]: who[j].append(i)
				w.append(j)
			var less := PackedInt32Array(); var round_ := PackedInt32Array()
			_skin = {}; if soft: for t in range(0, w.size(), 3): var l: PackedInt32Array = mats[m]; _skin[Vector3i(w[t], w[t + 1], w[t + 2])] = [l[t], l[t + 1], l[t + 2]]
			for one: PackedInt32Array in _pieces(v, w): # each for itself: bolts, handles and hoses that are smaller than a dot where this level begins fall away
				var box := AABB(v[one[0]], Vector3.ZERO); for i in one: box = box.expand(v[i])
				if box.size.length() <= off * 2.0: continue
				if soft: got.append_array(_dyed(a, v, who, one, off, box, new)); continue
				if one.size() == 36: # a plain box stays: made flat it could end up under what it lies on. Only its narrow sides go
					for t in range(0, 36, 3): if _width(v[one[t]], v[one[t + 1]], v[one[t + 2]]) > off * 0.5: less.append_array([one[t], one[t + 1], one[t + 2]])
					continue
				var hoop := _hoop(v, one, off); if not hoop.is_empty(): round_.append_array(hoop); continue
				var hard := _box(v, one, off)
				for t in range(0, hard.size(), 3): if _width(hard[t][1], hard[t + 1][1], hard[t + 2][1]) > off * 0.5: for h: Array in hard.slice(t, t + 3): got.append(_corner(a, who[h[0]][0], h[2], new, h[1]))
				var q := _wheel(v, one, off, box) if hard.is_empty() else PackedInt32Array(); less.append_array(q if not q.is_empty() or not hard.is_empty() else _simpler(v, one, off))
			var flat := less.size(); less.append_array(round_)
			for t in range(0, less.size(), 3): # the corner of the full mesh whose normal fits this face best: round things stay round, edges stay sharp
				var f := (v[less[t + 2]] - v[less[t]]).cross(v[less[t + 1]] - v[less[t]]).normalized(); if f == Vector3.ZERO: continue
				for q in 3:
					var best := -1; var bd := -2.0
					for i in who[less[t + q]]: if n[i].dot(f) > bd: bd = n[i].dot(f); best = i
					got.append(best if bd > (0.9 if t < flat else 0.8) else _corner(a, best, f, new))      # the edge had a bevel that is gone: it gets the normal of the face, or the light would run over it
		if got.size() < last * 0.8: out[off * SURE] = got; last = got.size()
	return out

## The faces of each thing that hangs together
func _pieces(v: PackedVector3Array, w: PackedInt32Array) -> Array:
	var to: Array = range(v.size()); var root := func(i: int) -> int:
		while to[i] != i: to[i] = to[to[i]]; i = to[i]
		return i
	for t in range(0, w.size(), 3): for q in [1, 2]: to[root.call(w[t + q])] = root.call(w[t])
	var o := {}; for t in range(0, w.size(), 3): var r: int = root.call(w[t]); if not o.has(r): o[r] = []
	for t in range(0, w.size(), 3): o[root.call(w[t])].append_array([w[t], w[t + 1], w[t + 2]])
	return o.values().map(func(l: Array) -> PackedInt32Array: return PackedInt32Array(l))

## The fewest triangles that stay within `off` of the full thing and it of them. The engine only says how far they are off in the mean: it is measured here, for more and more triangles until it is enough.
func _simpler(v: PackedVector3Array, w: PackedInt32Array, off: float) -> PackedInt32Array:
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_INDEX] = w; var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); var st := SurfaceTool.new(); st.create_from(am, 0); var many := 2; var full := w.size() / 3
	while many < full:
		var o := st.generate_lod(1.0, many * 3); if not o.is_empty() and o.size() < w.size() and _away(v, w, o, off * 1.1) and _away(v, o, w, off * 1.1): return o
		many += maxi(2, many / 6)
	return w

## A corner like number i with another normal, and perhaps in another place, added to the mesh.
func _corner(a: Array, i: int, n: Vector3, new: Dictionary, at := Vector3.INF) -> int:
	var k := [i, Vector3i((n * 50.0).round()), at]; if new.has(k): return new[k]
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; new[k] = p.size(); p.append(p[i] if at == Vector3.INF else at); a[Mesh.ARRAY_VERTEX] = p; var m: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; m.append(n); a[Mesh.ARRAY_NORMAL] = m
	if a[Mesh.ARRAY_COLOR] != null: var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; c.append(c[i]); a[Mesh.ARRAY_COLOR] = c
	for w in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]: if a[w] != null: var u: PackedVector2Array = a[w]; u.append(u[i]); a[w] = u
	if a[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]; var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized(); var sign_ := 1.0; var was := Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2]).slide(n)
		if soft and was.length() > 0.1: side = was.normalized(); sign_ = t[i * 4 + 3]      # the brushing of the metal goes on as it did
		t.append_array([side.x, side.y, side.z, sign_]); a[Mesh.ARRAY_TANGENT] = t
	return new[k]

var _skin := {}            ## a face -> its corners in the full mesh, where every place has as many as it has normals

## One piece of a mesh with `soft`: its coarser faces with the colours that fit, or the faces it had.
func _dyed(a: Array, v: PackedVector3Array, who: Array[PackedInt32Array], one: PackedInt32Array, off: float, box: AABB, new: Dictionary) -> PackedInt32Array:
	var had := PackedInt32Array(); for t in range(0, one.size(), 3): had.append_array(_skin[Vector3i(one[t], one[t + 1], one[t + 2])])
	var f := [] # [[place, place, place], normal, normals of the corners]
	var hoop := _hoop(v, one, off); var hard := _box(v, one, off) if hoop.is_empty() else []; var less := hoop
	if one.size() == 36: less = one
	elif hoop.is_empty() and hard.is_empty(): less = _wheel(v, one, off, box); if less.is_empty(): less = _simpler(v, one, off)
	for t in range(0, hard.size(), 3): f.append([hard[t], hard[t + 1], hard[t + 2]])
	for t in range(0, less.size(), 3): f.append([[less[t], v[less[t]]], [less[t + 1], v[less[t + 1]]], [less[t + 2], v[less[t + 2]]]])
	if f.size() * 3 >= one.size() and one.size() != 36: return had
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var places: Array[Vector3] = []; var ways: Array[Vector3] = []; var from := PackedInt32Array(); var of_ := {}; var tri := PackedInt32Array(); var way := PackedVector3Array()
	for q: Array in f:
		var x: Vector3 = q[0][1]; var y: Vector3 = q[1][1]; var z: Vector3 = q[2][1]; if _width(x, y, z) < off * (0.5 if one.size() == 36 or not hard.is_empty() else 0.01): continue
		var up := (z - x).cross(y - x).normalized(); way.append(up)
		for c: Array in q:
			var best: int = who[c[0]][0]; for i in who[c[0]]: if n[i].dot(up) > n[best].dot(up): best = i
			var to := n[best] if hard.is_empty() and n[best].dot(up) > (0.9 if hoop.is_empty() else 0.8) else up; var k := [c[1], Vector3i((to * 50.0).round())]
			if not of_.has(k): of_[k] = places.size(); places.append(c[1]); ways.append(to); from.append(best)
			tri.append(of_[k])
	if tri.is_empty(): return had
	# what the surface looks like, at the middle of its faces and nearer to each of their corners, and which coarse face stands there
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]; var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var at := []; var boxes: Array[AABB] = []
	for t in range(0, tri.size(), 3): boxes.append(AABB(places[tri[t]], Vector3.ZERO).expand(places[tri[t + 1]]).expand(places[tri[t + 2]]).grow(off * 2.0))
	for t in range(0, had.size(), 3):
		var x := had[t]; var y := had[t + 1]; var z := had[t + 2]; var big := (p[z] - p[x]).cross(p[y] - p[x]); if big.length() < 1e-9: continue
		var up := big.normalized()
		for b: Vector3 in [Vector3(1, 1, 1) / 3.0, Vector3(4, 1, 1) / 6.0, Vector3(1, 4, 1) / 6.0, Vector3(1, 1, 4) / 6.0]:
			var o := p[x] * b.x + p[y] * b.y + p[z] * b.z; var c := col[x] * b.x + col[y] * b.y + col[z] * b.z; var near := -1; var nd := INF
			for g in boxes.size():
				if not boxes[g].has_point(o) or way[g].dot(up) < 0.4: continue
				var d := _gap(o, places[tri[g * 3]], places[tri[g * 3 + 1]], places[tri[g * 3 + 2]]); if d < nd: nd = d; near = g
			if near < 0: continue
			var e := Geometry3D.get_triangle_barycentric_coords(o, places[tri[near * 3]], places[tri[near * 3 + 1]], places[tri[near * 3 + 2]]).clampf(0.0, 1.0); e /= maxf(e.x + e.y + e.z, 1e-6)
			at.append([near, e, big.length() * (c.r * c.r + 0.02), c.r, c.g, _width(p[x], p[y], p[z])])      # what lies in the dark, behind something, counts little
	var sum := [0.0, 0.0, 0.0]; for q: Array in at: sum[0] += q[2]; sum[1] += q[2] * q[3]; sum[2] += q[2] * q[4]
	if at.is_empty(): return had
	var dye: Array[Vector2] = []; for i in places.size(): dye.append(Vector2(sum[1], sum[2]) / sum[0])
	var mean: Vector2 = dye[0]; var hold: float = sum[0] / places.size() * 0.002; var rows := []; for i in places.size(): rows.append([])
	for q: Array in at: for c in 3: if q[1][c] > 1e-3: rows[tri[q[0] * 3 + c]].append([q, c])
	for again in 40: for i in places.size():
		var top := mean * hold; var low := hold
		for r: Array in rows[i]:
			var q: Array = r[0]; var b: float = q[1][r[1]]; var rest := Vector2(q[3], q[4]); for c in 3: if c != r[1]: rest -= dye[tri[q[0] * 3 + c]] * q[1][c]
			top += rest * b * q[2]; low += b * b * q[2]
		dye[i] = (top / low).clampf(0.0, 1.0)
	var miss := 0.0; var worn := 0.0; var gone := 0.0
	for q: Array in at:
		var g := Vector2.ZERO; for c in 3: g += dye[tri[q[0] * 3 + c]] * q[1][c]
		miss += q[2] * (absf(g.x * g.x - q[3] * q[3]) + absf(g.y - q[4]) * 0.3)
		if q[4] > 0.25 and q[5] > off * SURE: worn += q[2]; gone += q[2] * maxf(q[4] - g.y, 0.0) / q[4]
	if gone > worn * 0.3: return had      # a worn edge is a bright line: it stays as long as it is wider than a dot
	if miss / sum[0] > MISS * clampf(off * 30.0 / box.size.length(), 1.0, 4.0): return had      # the smaller it is in the picture, the less one sees of that
	var mark := Color(); var ids := PackedInt32Array()
	for i in places.size():
		new.clear(); var id := _corner(a, from[i], ways[i], new, places[i]); ids.append(id); col = a[Mesh.ARRAY_COLOR]; mark = col[id]; mark.r = dye[i].x; mark.g = dye[i].y; col[id] = mark; a[Mesh.ARRAY_COLOR] = col
	var out := PackedInt32Array(); for i in tri: out.append(ids[i])
	return out

## A box with bevelled edges (44 triangles, most things are such boxes) gets its sharp edges back: twelve, and every side stays exactly in its plane. A rubber mat a centimetre above the metal would be under it
## otherwise. [[corner of the full mesh, place, normal], ...] three for each triangle; empty: no such box, or its edges are rounder than `off` allows.
func _box(v: PackedVector3Array, w: PackedInt32Array, off: float) -> Array:
	if w.size() != 132: return []
	var quads := []; var tip := {}; var left := range(0, 132, 3); var side := {}; var planes: Array[Plane] = []; var at := {}; var out := []
	while not left.is_empty(): # two triangles in one plane with a common edge are a side or a bevel, the eight that are left over are the tips
		var t: int = left.pop_front(); var with := -1; var a := Plane(v[w[t]], v[w[t + 1]], v[w[t + 2]]).normal
		for u: int in left: if range(3).filter(func(q: int) -> bool: return w[t + q] in [w[u], w[u + 1], w[u + 2]]).size() == 2 and a.dot(Plane(v[w[u]], v[w[u + 1]], v[w[u + 2]]).normal) > 0.9999: with = u; break
		if with < 0: for q in 3: tip[w[t + q]] = t
		else: left.erase(with); quads.append([t, with])
	for q: Array in quads: # a side reaches from tip to tip, a bevel has two corners of the same one
		var l := []; for t: int in q: l.append_array([w[t], w[t + 1], w[t + 2]])
		var tips := {}; for i: int in l: tips[tip.get(i, -1)] = true
		if tips.size() != 4 or tips.has(-1): continue
		planes.append(Plane(v[l[0]], v[l[1]], v[l[2]])); out.append_array(l); for i: int in l: side[i] = planes.size() - 1
	if planes.size() != 6 or side.size() != 24: return []
	for t in range(0, 132, 3):
		if tip.get(w[t], -1) != t: continue
		var s := [side[w[t]], side[w[t + 1]], side[w[t + 2]]]
		var c: Variant = planes[s[0]].intersect_3(planes[s[1]], planes[s[2]]); if c == null: return []
		for q in 3: if v[w[t + q]].distance_to(c) > off * 2.0: return []
		for q in 3: at[w[t + q]] = c
	if at.size() != 24: return []
	return out.map(func(i: int) -> Array: return [i, at[i], planes[side[i]].normal])

## How wide a half of a four-cornered side is.
func _width(a: Vector3, b: Vector3, c: Vector3) -> float: return (b - a).cross(c - a).length() / maxf(maxf(maxf(a.distance_to(b), b.distance_to(c)), c.distance_to(a)), 1e-6)

## Something round that stands upright across the vehicle, a tyre, a rim or a disc: a drum with few sides, from corners that are there, with the hole of the tyre in it. The engine's own way does not get
## through the tread. Empty: not round, or too far off.
func _wheel(v: PackedVector3Array, w: PackedInt32Array, off: float, box: AABB) -> PackedInt32Array:
	var o := PackedInt32Array(); var r := box.size.y * 0.5; var mid := box.get_center(); var hole := r; if absf(box.size.y - box.size.z) > r * 0.03 or off < 0.02: return o
	for i in w: var d := Vector2(v[i].y - mid.y, v[i].z - mid.z).length(); hole = minf(hole, d); if d > r * 1.03: return o
	var n := 12 if r * 0.14 > off else 8; var open := hole > r * 0.3; var ring := [[], [], [], []]      # outer and inner corners of one side, then of the other
	for side in 2: for k in n: for inner in (2 if open else 1):
		var far := hole if inner == 1 else r; var want := Vector3(mid.x + box.size.x * (side - 0.5), mid.y + far * sin(TAU * k / n), mid.z + far * cos(TAU * k / n)); var best := w[0]
		for i in w: if v[i].distance_squared_to(want) < v[best].distance_squared_to(want): best = i
		ring[side * 2 + inner].append(best)
	for k in n:
		var l := (k + 1) % n
		if open: _four(o, ring[1][k], ring[1][l], ring[0][k], ring[0][l]); _four(o, ring[2][k], ring[2][l], ring[3][k], ring[3][l])
		elif k > 0 and k < n - 1: o.append_array([ring[0][0], ring[0][l], ring[0][k], ring[2][0], ring[2][k], ring[2][l]])
		if box.size.x > off * 0.5: _four(o, ring[0][k], ring[0][l], ring[2][k], ring[2][l])
	return o if _away(v, w, o, off * 1.1) and _away(v, o, w, off * 1.1) else PackedInt32Array()

func _four(o: PackedInt32Array, a: int, b: int, c: int, d: int) -> void: o.append_array([a, b, c, b, d, c])

## An upright tube or cone without lids, rings of twelve corners: every second one is enough, and a tip is a tip. Empty: something else, or too round for `off`.
func _hoop(v: PackedVector3Array, w: PackedInt32Array, off: float) -> PackedInt32Array:
	var o := PackedInt32Array(); var high := {}; for i in w: var y := roundi(v[i].y * 5000.0); if not high.has(y): high[y] = {}
	for i in w: high[roundi(v[i].y * 5000.0)][i] = true
	var ys := high.keys(); ys.sort(); if ys.size() < 2 or ys.size() > 6 or ys.any(func(y: int) -> bool: return high[y].size() != 12): return o
	var rings := []; var mid := Vector3.ZERO; for i: int in high[ys[0]]: mid += v[i] / 12.0
	for y: int in ys:
		var l: Array = high[y].keys(); l.sort_custom(func(a: int, b: int) -> bool: return atan2(v[a].z - mid.z, v[a].x - mid.x) < atan2(v[b].z - mid.z, v[b].x - mid.x)); rings.append([l[0], l[2], l[4], l[6], l[8], l[10]])
	var r := func(k: int) -> float: return Vector2(v[rings[k][0]].x - mid.x, v[rings[k][0]].z - mid.z).length()
	if r.call(0) * 0.134 > off: return o
	for k in range(1, rings.size()):
		if k < rings.size() - 1 and r.call(k) < off * 1.1: rings[k] = rings[-1]      # the last one is the tip
		for i in 6:
			var j := (i + 1) % 6; o.append_array([rings[k - 1][i], rings[k - 1][j], rings[k][i]]); if r.call(k) > 0.005: o.append_array([rings[k - 1][j], rings[k][j], rings[k][i]])
		if r.call(k) < 0.005: break
	return o

## Is every corner and every middle of the faces `a` within `most` of the faces `b`, and does one of them look the same way? Else a thing would be gone from behind. Faces narrower than that may look anywhere.
func _away(v: PackedVector3Array, a: PackedInt32Array, b: PackedInt32Array, most: float) -> bool:
	var pts := {}; for i in a: pts[v[i]] = Vector3.ZERO
	for t in range(0, a.size(), 3):
		var x := v[a[t]]; var y := v[a[t + 1]]; var z := v[a[t + 2]]; var n := (z - x).cross(y - x); var l := maxf(maxf(x.distance_to(y), y.distance_to(z)), z.distance_to(x)); pts[(x + y + z) / 3.0] = n.normalized() if n.length() > l * most else Vector3.ZERO
	var near: Array[AABB] = []; var way := PackedVector3Array()
	for t in range(0, b.size(), 3): near.append(AABB(v[b[t]], Vector3.ZERO).expand(v[b[t + 1]]).expand(v[b[t + 2]]).grow(most)); way.append((v[b[t + 2]] - v[b[t]]).cross(v[b[t + 1]] - v[b[t]]).normalized())
	for p: Vector3 in pts:
		var ok := false; var n: Vector3 = pts[p]
		for t in near.size(): if near[t].has_point(p) and (n == Vector3.ZERO or way[t].dot(n) > 0.4) and _gap(p, v[b[t * 3]], v[b[t * 3 + 1]], v[b[t * 3 + 2]]) <= most: ok = true; break
		if not ok: return false
	return true

func _gap(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a); var d := INF
	if n.length_squared() > 1e-14:
		n = n.normalized(); var f := p - n * n.dot(p - a)
		if (b - a).cross(f - a).dot(n) >= 0.0 and (c - b).cross(f - b).dot(n) >= 0.0 and (a - c).cross(f - c).dot(n) >= 0.0: return absf(n.dot(p - a))
	for e: Array in [[a, b], [b, c], [c, a]]: d = minf(d, Geometry3D.get_closest_point_to_segment(p, e[0], e[1]).distance_to(p))
	return d
