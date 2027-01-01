extends SceneTree
## Offline step after tools/make_switchgear.py: every model with coarser levels for the distance, assets/switchgear/shapes.res, which systems/hardware/hw_kit.gd puts together.
## godot --headless --script res://tools/bake_switches.gd
const Levels := preload("res://tools/levels.gd")
## Metres. A dot at 1440 lines is 1.2 mm large 1.5 m away: from there on the first one is drawn, from 4 m and 9 m on the others. More levels would only cost time at the start.
const OFF := [0.0004, 0.001, 0.0025]
const LARGER := 40.0      ## to the size of a car, which tools/levels.gd thinks in

func _init() -> void:
	var out := {}
	for file in ["switchgear", "strip"]:
		var root: Node = load("res://assets/switchgear/%s.glb" % file).instantiate()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh.get_surface_count() == 0: continue
			var a: Array = mi.mesh.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; for i in v.size(): v[i] *= LARGER
			a[Mesh.ARRAY_VERTEX] = v; var full: int = a[Mesh.ARRAY_INDEX].size() / 3; var had := v.size()
			# what belongs together: the material and the part that moves
			var bake := Levels.new(OFF.map(func(x: float) -> float: return x * LARGER), func(q: Array, i: int) -> int: var w: Vector2 = q[Mesh.ARRAY_TEX_UV2][i]; return int(w.x * 32.0) * 4 + int(w.y * 4.0)); bake.soft = true; var l: Dictionary = bake.levels(a)
			_used(a, l, had)
			v = a[Mesh.ARRAY_VERTEX]; for i in v.size(): v[i] /= LARGER
			a[Mesh.ARRAY_VERTEX] = v; var lods := {}; var say := []
			for k: float in l: lods[k / LARGER] = l[k]; say.append("%d at %.1f mm" % [l[k].size() / 3, k / LARGER / Levels.SURE * 1000.0])
			out[String(mi.name)] = [a, lods]; print("%-16s %5d triangles, %5d corners + %4d; %s" % [mi.name, full, had, v.size() - had, ", ".join(say)])
		root.free()
	var r := Resource.new(); r.set_meta("shapes", out); var e := ResourceSaver.save(r, "res://assets/switchgear/shapes.res", ResourceSaver.FLAG_COMPRESS); print("saved" if e == OK else "NOT SAVED: %d" % e); quit()

## Corners of levels that were not taken go.
func _used(a: Array, l: Dictionary, had: int) -> void:
	var to := {}; for k: float in l: for i: int in l[k]: if i >= had and not to.has(i): to[i] = had + to.size()
	for k: float in l: var x: PackedInt32Array = l[k]; for i in x.size(): x[i] = to.get(x[i], x[i])
	for w in a.size():
		if a[w] == null or w == Mesh.ARRAY_INDEX: continue
		var m := 4 if w == Mesh.ARRAY_TANGENT else 1; var o: Variant = a[w].slice(0, had * m); for i: int in to: o.append_array(a[w].slice(i * m, (i + 1) * m))
		a[w] = o
