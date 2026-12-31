extends SceneTree
## Offline step after tools/make_tower_out.py: one mesh for the shadow of the operations building and one for the parts on the tower, instead of one for each of their
## twenty materials in every step of the sun's shadow. godot --headless --script res://airfield/bake_shade.gd
func _init() -> void:
	for file in ["base", "skin"]:
		var s: Node3D = (load("res://assets/tower_out/%s.glb" % file) as PackedScene).instantiate(); var at := {}; var v := PackedVector3Array(); var ix := PackedInt32Array()
		for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name).get_slice("__", 1) in AfTowerOut.NO_SHADE: continue
			var a := mi.mesh.surface_get_arrays(0); var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for i: int in a[Mesh.ARRAY_INDEX]:
				var q: Vector3 = (mi.transform * p[i]).snapped(Vector3.ONE * 0.0005)
				if not at.has(q): at[q] = v.size(); v.append(q)
				ix.append(at[q])
		var out := []; out.resize(Mesh.ARRAY_MAX); out[Mesh.ARRAY_VERTEX] = v; out[Mesh.ARRAY_INDEX] = ix; var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		var e := ResourceSaver.save(m, "res://assets/tower_out/shade_%s.res" % file, ResourceSaver.FLAG_COMPRESS); print("shade_%s: %d triangles, %d points%s" % [file, ix.size() / 3, v.size(), "" if e == OK else ", NOT SAVED: %d" % e]); s.free()
	quit()
