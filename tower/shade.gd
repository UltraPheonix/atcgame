class_name TowerShade
extends RefCounted
## Cheaper shadows that look the same. The sun draws everything that throws a shadow up to four times (once for each part of its shadow map), so a knob cost as much as a wall:
## of 2400 draw calls from the boss chair 2100 were shadows.
##
##   join(root, skip := [], key := "")   the meshes under `root`, which do not move against each other, throw their shadows as one invisible mesh. Equal things with the same key share it
##   tidy(root)                          what is too small or too flat for a dot of the shadow map (7 mm) throws none; the ambient occlusion still grounds it
##
## The big rooms get theirs from tools/make_merge.py ("cab__shade" in the model), lighter than the things themselves.

static var _made := {}          ## key -> mesh
static var _grey: StandardMaterial3D

static func join(root: Node3D, skip := [], key := "") -> MeshInstance3D:
	var v := PackedVector3Array(); var ix := PackedInt32Array(); var have: bool = key != "" and _made.has(key); var far := 0.0; var layers := 2; var n := 0
	for mi: MeshInstance3D in ([root] if root is MeshInstance3D else []) + root.find_children("*", "MeshInstance3D", true, false):
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or mi.mesh == null: continue
		var at := Transform3D.IDENTITY; var up: Node = mi; var out := false
		while up != root and not out: out = up in skip or up is Node3D and not (up as Node3D).visible; at = (up as Node3D).transform * at if up is Node3D else at; up = up.get_parent()
		if out: continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n += 1; layers = mi.layers; far = INF if mi.visibility_range_end == 0.0 else maxf(far, mi.visibility_range_end)
		if have or flat(mi.mesh.get_aabb().size * at.basis.get_scale()): continue
		for k in mi.mesh.get_surface_count():
			var q := mi.mesh.surface_get_arrays(k); var p: PackedVector3Array = q[Mesh.ARRAY_VERTEX]; var i: Variant = q[Mesh.ARRAY_INDEX]; var from := v.size(); v.append_array(at * p)
			if i == null or i.is_empty(): i = PackedInt32Array(range(p.size()))
			for e: int in i: ix.append(from + e)
	if n == 0: return null
	var m: ArrayMesh = _made.get(key) if have else ArrayMesh.new()
	if not have:
		if v.is_empty(): return null
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_INDEX] = ix; m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if key != "": _made[key] = m
	var o := one(m); o.layers = layers; o.visibility_range_end = 0.0 if far == INF else far; root.add_child(o); return o

static func grey() -> StandardMaterial3D:
	if _grey == null: _grey = StandardMaterial3D.new()
	return _grey

## A mesh nobody sees that throws a shadow.
static func one(m: Mesh) -> MeshInstance3D:
	var o := MeshInstance3D.new(); o.name = "Shade"; o.mesh = m; o.material_override = grey(); o.layers = 2; o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; return o

static func tidy(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and mi.mesh != null and flat(mi.mesh.get_aabb().size): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Knobs, keys, lamps, labels and sheets.
static func flat(s: Vector3) -> bool:
	var l := [s.x, s.y, s.z]; l.sort(); return l[2] < 0.052 or l[0] < 0.020 and l[1] < 0.125 or l[1] < 0.004 or l[0] < 0.0015
