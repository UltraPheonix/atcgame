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
	st.index(); var im := ImporterMesh.new(); im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays()); im.generate_lods(25.0, 60.0, []); var m := im.get_mesh(); var steps := [im.get_surface_arrays(0)[Mesh.ARRAY_INDEX].size() / 3]
	for i in im.get_surface_lod_count(0): steps.append(im.get_surface_lod_indices(0, i).size() / 3)
	var e := ResourceSaver.save(m, "res://assets/vehicles/whole/%s.res" % name_, ResourceSaver.FLAG_COMPRESS); print("%-16s triangles %s%s" % [name_, steps, "" if e == OK else "  NOT SAVED: %d" % e])
