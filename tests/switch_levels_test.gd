extends RefCounted
## The coarser levels of knobs and switches (tools/bake_switches.gd) and their shadows. Mistakes this looks for: a model was made anew but not baked; a level is smaller than it says, or a part of it is gone;
## a level is darker than the real thing (the red frame of the fire alarm once turned brown two metres away, because a coarse face only had the dark corners at the glass); a knob costs four draw calls for a shadow nobody sees.
func run() -> Array:
	var f := []; var shapes: Dictionary = load("res://assets/switchgear/shapes.res").get_meta("shapes"); var n := 0
	for file in ["switchgear", "strip"]:
		var root: Node = load("res://assets/switchgear/%s.glb" % file).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh.get_surface_count() == 0: continue
			n += 1; var name := String(mi.name); if not shapes.has(name): f.append("%s was never baked: tools/bake_switches.gd" % name); continue
			var a: Array = mi.mesh.surface_get_arrays(0); var b: Array = shapes[name][0]; var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var q: PackedVector3Array = b[Mesh.ARRAY_VERTEX]; var same: bool = a[Mesh.ARRAY_INDEX] == b[Mesh.ARRAY_INDEX] and q.size() >= p.size()
			if same: for i in p.size(): if p[i].distance_to(q[i]) > 1e-5: same = false; break
			if not same: f.append("%s is not the one that was baked: tools/bake_switches.gd" % name); continue
			var lods: Dictionary = shapes[name][1]; var full := _about(b, b[Mesh.ARRAY_INDEX]); var last: int = b[Mesh.ARRAY_INDEX].size(); var steps := lods.keys(); steps.sort()
			if steps.is_empty(): f.append("%s has no levels" % name); continue
			if lods[steps[0]].size() > last * 0.75: f.append("%s: the first level has %d of %d triangles" % [name, lods[steps[0]].size() / 3, last / 3])
			for off: float in steps:
				var ix: PackedInt32Array = lods[off]; if ix.is_empty() or ix.size() >= last: f.append("%s: the level of %.1f mm has %d corners after %d" % [name, off * 1000.0, ix.size(), last]); continue
				last = ix.size(); var now := _about(b, ix); var gap: float = maxf((full[0].position - now[0].position).length(), (full[0].end - now[0].end).length())
				if gap > off * 1.2: f.append("%s: the level that says %.1f mm is %.1f mm smaller" % [name, off * 1000.0, gap * 1000.0])
				for k: Vector2i in full[1]:
					var was: Vector3 = full[1][k]
					if not now[1].has(k):
						if was.x > off * off * 40.0: f.append("%s: material %d of part %d is gone at %.1f mm" % [name, k.x, k.y, off * 1000.0])
						continue
					var is_: Vector3 = now[1][k]; if off < 0.003 and absf(is_.y / is_.x - was.y / was.x) > 0.14: f.append("%s: material %d of part %d lies %.2f open at %.1f mm, really %.2f" % [name, k.x, k.y, is_.y / is_.x, off * 1000.0, was.y / was.x])
		root.free()
	if n < 30: f.append("only %d models found" % n)
	# several in one mesh, as the game does it
	var m := HwKit.mesh([["plate_screws4", Transform3D.IDENTITY, Vector2.ZERO, 24], ["toggle_guard", Transform3D.IDENTITY, Vector2.ZERO, -1]]); var d := RenderingServer.mesh_get_surface(m.get_rid(), 0)
	if d.get("lods", []).size() < 3: f.append("a switch on its plate has %d levels" % d.get("lods", []).size())
	# shadows: a knob only while a lamp is near that can show it, the big lever always
	var tree: SceneTree = Engine.get_main_loop(); var knob := MeshInstance3D.new(); var big := MeshInstance3D.new(); var on := GeometryInstance3D.SHADOW_CASTING_SETTING_ON; var before := HwKit._near; await tree.process_frame
	HwKit.near_lamp(tree, false); HwKit.wear(knob, m); HwKit.wear(big, HwKit.mesh([["breaker_big", Transform3D.IDENTITY, Vector2.ZERO, -1]])); tree.root.add_child(knob); tree.root.add_child(big)
	if knob.cast_shadow == on or big.cast_shadow != on: f.append("by day: the knob throws %s, the main breaker %s" % [knob.cast_shadow == on, big.cast_shadow == on])
	HwKit.near_lamp(tree, true); if knob.cast_shadow != on or big.cast_shadow != on: f.append("in the light of the torch the knob throws %s, the main breaker %s" % [knob.cast_shadow == on, big.cast_shadow == on])
	HwKit.near_lamp(tree, false); if knob.cast_shadow == on or big.cast_shadow != on: f.append("after the torch: the knob throws %s, the main breaker %s" % [knob.cast_shadow == on, big.cast_shadow == on])
	HwKit.near_lamp(tree, before); knob.free(); big.free(); return f

## [box, {material and part: area, area times how open it lies}]
func _about(a: Array, ix: PackedInt32Array) -> Array:
	var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var c: PackedColorArray = a[Mesh.ARRAY_COLOR]; var w: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]; var b := AABB(p[ix[0]], Vector3.ZERO); var m := {}
	for t in range(0, ix.size(), 3):
		for q in 3: b = b.expand(p[ix[t + q]])
		var k := Vector2i(int(w[ix[t]].x * 32.0), int(w[ix[t]].y * 4.0)); var area := (p[ix[t + 1]] - p[ix[t]]).cross(p[ix[t + 2]] - p[ix[t]]).length() * 0.5; var open := (c[ix[t]].r + c[ix[t + 1]].r + c[ix[t + 2]].r) / 3.0
		area *= open * open + 0.02; m[k] = m.get(k, Vector3.ZERO) + Vector3(area, area * open * open, 0)      # what lies in the dark counts little
	return [b, m]
