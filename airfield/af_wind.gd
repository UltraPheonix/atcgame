class_name AfWind
extends RefCounted
## Lit windsocks beside each touchdown zone, at the helicopter base and at the flying club; the cloth follows g_wind in the shader, so there is nothing to update here.

const OFF := 58.0      ## metres from the runway centreline
var root := Node3D.new()
var spots: Array = []

func _init(lay: AfLayout, lights: AfLights) -> void:
	root.name = "Windsocks"
	for id in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[id]
		for e in [[q.x0, 1.0], [q.x1, -1.0]]:
			for d in [330.0, 390.0, 450.0, 270.0]: # the first clear bit of grass
				var p := Vector3(e[0] + e[1] * d, 0, q.z + OFF)
				if not lay.on_taxiway(p, 12.0): spots.append(p); break
	spots.append(AfNorth.HELI + Vector3(62, 0, 44)); spots.append(AfNorth.CLUB + Vector3(92, 0, 34))      # the helicopters and the flying club
	var k := AfKit.new(); var ws := AfKit.new(); var A := AfKit
	for p in spots:
		k.cyl(p - Vector3(0, 0.1, 0), 1.1, 1.1, 0.16, 12, Color(0.55, 0.55, 0.53), A.PAINT)
		k.cyl(p, 0.10, 0.065, 7.2, 8, Color(0.86, 0.36, 0.08), A.PAINT)
		k.beam(p + Vector3(-0.55, 7.15, 0), p + Vector3(0.55, 7.15, 0), 0.05, Color(0.7, 0.7, 0.7)); k.beam(p + Vector3(0, 7.15, -0.55), p + Vector3(0, 7.15, 0.55), 0.05, Color(0.7, 0.7, 0.7))
		lights.lamp(p + Vector3(0, 7.5, 0), AfLights.RED, 0.8, AfLights.OBSTRUCTION)
	root.add_child(k.spread("Poles"))
	var sm := ShaderMaterial.new(); sm.shader = load("res://airfield/windsock.gdshader"); var cone := _cone()
	for i in spots.size():
		for shade in [false, true]:
			var mi := MeshInstance3D.new(); mi.mesh = cone; mi.name = ("Shade%d" if shade else "Sock%d") % i; mi.position = spots[i] + Vector3(0, 6.75, 0); mi.extra_cull_margin = 8.0; mi.material_override = sm; root.add_child(mi)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shade else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _cone() -> ArrayMesh:
	var v := PackedVector3Array(); var u := PackedVector2Array(); var n := PackedVector3Array(); var ix := PackedInt32Array()
	const S := 12; const N := 16
	for i in N + 1:
		for j in S + 1:
			var a := TAU * j / S; var o := Vector3(0, cos(a), sin(a)); v.append(o); n.append(o); u.append(Vector2(float(i) / N, float(j) / S))
	for i in N:
		for j in S: var b := i * (S + 1) + j; ix.append_array([b, b + 1, b + S + 1, b + 1, b + S + 2, b + S + 1])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TEX_UV] = u; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m
