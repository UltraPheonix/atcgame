extends SceneTree
## Offline step after tools/make_vehicles.py: joins the parts of every vehicle into one mesh with coarser levels for the distance, assets/vehicles/whole/<kind>.res
## (everything, stowed) and <kind>_solid.res (body and wheels, for when something on it is raised). godot --headless --script res://vehicles/bake_vehicles.gd
const Vis := preload("res://vehicles/ground_vehicle.gd")

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/vehicles/whole")
	for kind: String in VehicleData.D:
		var v := Vis.new(); v.kind = kind; v.d = VehicleData.D[kind]; var root: Node = (load("res://assets/vehicles/%s.glb" % kind) as PackedScene).instantiate(); var body: Mesh = null; var wheels := []; var rest := []; var stack: Array = [[root, Transform3D()]]
		while not stack.is_empty():
			var q: Array = stack.pop_back(); var n: Node = q[0]; var xf: Transform3D = q[1]
			if n is MeshInstance3D and n.mesh:
				var nm := String(n.name)
				if nm == "body": body = n.mesh
				elif nm.begins_with("w"): wheels.append([n.mesh, xf])
				else: var m := MeshInstance3D.new(); m.mesh = n.mesh; m.transform = xf; v.movers[nm] = [m, xf]; rest.append(nm)
			for c in n.get_children(): stack.append([c, xf * ((c as Node3D).transform if c is Node3D else Transform3D())])
		var parts := [[body, Transform3D()]] + wheels; _save(kind + "_solid", parts)
		if not rest.is_empty():
			v.solid = MeshInstance3D.new(); v.stowed = false; v.pose(2.2, 0.0)
			for nm: String in rest: if nm != "towbar": parts.append([v.movers[nm][0].mesh, v.movers[nm][0].transform])
			_save(kind, parts); v.solid.free()
		for nm: String in rest: v.movers[nm][0].free()
		v.free(); root.free()
	quit()

func _save(name_: String, parts: Array) -> void:
	var st := SurfaceTool.new()
	for p in parts: st.append_from(p[0], 0, p[1])
	st.index(); var a := st.commit_to_arrays(); var lods := _levels(a); var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods); var steps := [a[Mesh.ARRAY_INDEX].size() / 3]
	for k: float in lods: steps.append("%d from %d m" % [lods[k].size() / 3, k * 1250.0])
	var e := ResourceSaver.save(m, "res://assets/vehicles/whole/%s.res" % name_, ResourceSaver.FLAG_COMPRESS); print("%-16s triangles %s%s" % [name_, steps, "" if e == OK else "  NOT SAVED: %d" % e])

## The coarser levels: by how many metres a surface may leave its place. The card takes one as soon as SURE times that much is less than a dot of the picture: 1.2 cm from 45 m on, 25 cm beyond 900 m.
## SURE is for the light on a rounded edge: that is three times as wide as the edge is far from a sharp one.
## ImporterMesh.generate_lods counts the turn of the normals as well and was so careful that a bus 800 m away was drawn to the last screw, and three times more for its shadow.
const OFF := [0.012, 0.03, 0.06, 0.12, 0.25, 0.5]      # the last one is for the small pictures of the security cameras, which take three dots for one
const SURE := 3.0
const DECAL := 15      ## this material is a picture on a sheet: it stays as it is
func _levels(a: Array) -> Dictionary:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]; var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]; var out := {}; var mats := {}; var new := {}
	for t in range(0, ix.size(), 3): var m := roundi(c[ix[t]].r * 255.0); if not mats.has(m): mats[m] = PackedInt32Array()
	for t in range(0, ix.size(), 3): var m := roundi(c[ix[t]].r * 255.0); var l: PackedInt32Array = mats[m]; l.append_array([ix[t], ix[t + 1], ix[t + 2]]); mats[m] = l
	var last := ix.size(); var whole := AABB(p[0], Vector3.ZERO); for x in p: whole = whole.expand(x)
	var long := whole.get_longest_axis_size()
	for off: float in OFF:
		if off > long * (0.1 if long < 2.5 else 0.2): break      # of a person or a cone something has to be left
		var got := PackedInt32Array()
		for m: int in mats:
			if m == DECAL: got.append_array(mats[m]); continue
			# one corner per place, whatever its normals: else every edge would be a seam that nothing may cross
			var at := {}; var v := PackedVector3Array(); var who: Array[PackedInt32Array] = []; var w := PackedInt32Array()
			for i: int in mats[m]:
				var k := Vector3i((p[i] * 5000.0).round()); if not at.has(k): at[k] = v.size(); v.append(p[i]); who.append(PackedInt32Array())
				var j: int = at[k]; if not i in who[j]: who[j].append(i)
				w.append(j)
			var less := PackedInt32Array(); var round_ := PackedInt32Array()
			for one: PackedInt32Array in _pieces(v, w): # each for itself: bolts, handles and hoses that are smaller than a dot where this level begins fall away
				var box := AABB(v[one[0]], Vector3.ZERO); for i in one: box = box.expand(v[i])
				if box.size.length() <= off * 2.0: continue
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
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; c.append(c[i]); a[Mesh.ARRAY_COLOR] = c; for w in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]: var u: PackedVector2Array = a[w]; u.append(u[i]); a[w] = u
	var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]; var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized(); t.append_array([side.x, side.y, side.z, 1.0]); a[Mesh.ARRAY_TANGENT] = t; return new[k]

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
