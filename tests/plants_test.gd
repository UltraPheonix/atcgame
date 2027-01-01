extends RefCounted
## Trees, bushes and high grass: enough of them, none on a runway, a taxiway, an apron, a road or in a building; the near ones follow the eye.
func run() -> Array:
	var bad := []; var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var lay := AfLayout.new(); var roads := AfLandside.roads(); var pl := AfPlants.new(); tree.root.add_child(pl); pl.set_process(false); var t := Time.get_ticks_msec(); pl.airport(lay, roads, AfLandside.paving()); t = Time.get_ticks_msec() - t
	var all := 0; var line := ""; var wrong := {}
	for id in pl.kinds:
		var k: AfPlants.Kind = pl.kinds[id]; all += k.at.size(); line += "%s %d (north %d), " % [id, k.at.size(), k.at.filter(func(x: Transform3D) -> bool: return x.origin.z < -900.0).size()]
		for x: Transform3D in k.at:
			var p := x.origin; if AfLayout.on_runway(p, 60.0): wrong["runway"] = p
			if AfLayout.on_apron(p, 3.0): wrong["apron"] = p
			if lay.on_taxiway(p, -10.0): wrong["taxiway"] = p
			for r in roads: var pts: PackedVector3Array = r["pts"]; for i in pts.size() - 1: if Units.dist_h(Geometry3D.get_closest_point_to_segment(p, pts[i], pts[i + 1]), p) < (r["w"] as float) * 0.5: wrong["road at %.0f/%.0f" % [p.x, p.z]] = p
	var drawn := pl.far.multimesh.visible_instance_count; for id in pl.kinds: drawn += pl.kinds[id].near.multimesh.visible_instance_count
	if drawn != all: bad.append("%d plants, %d of them drawn: some twice or not at all" % [all, drawn])
	var g := pl.grass.multimesh
	for q in pl.spots:
		var p: Vector3 = q[0]; if AfLayout.on_apron(p, 5.9) or AfLayout.on_runway(p, 7.4) or lay.on_taxiway(p, 0.1 - AfLayout.SHOULDER): wrong["grass on pavement"] = p
	pl._sort(Vector3(0, 6, 300), 1.0); var near := 0; for id in pl.kinds: near += pl.kinds[id].near.multimesh.visible_instance_count
	print("STAY plants: %s%d tufts, %d drawn leaf by leaf between the car parks, built in %d ms" % [line, g.instance_count, near, t])
	if all < 500: bad.append("only %d plants" % all)
	if g.instance_count < 1500: bad.append("only %d tufts" % g.instance_count)
	if near < 20: bad.append("nothing near is drawn in detail")
	# the level for the security cameras: a list of the wrong length once took all the leaves away, and a kind nobody is near cost six draw calls
	for id in pl.kinds:
		var k: AfPlants.Kind = pl.kinds[id]; var m: ArrayMesh = k.near.multimesh.mesh
		if m.get_surface_count() != (1 if id.begins_with("bush") else 2): bad.append("%s has %d parts" % [id, m.get_surface_count()]); continue
		var top := m.get_surface_count() - 1; var lv: Array = RenderingServer.mesh_get_surface(m.get_rid(), top).get("lods", []); var full := m.surface_get_array_index_len(top)
		if lv.size() != 1 or lv[0].index_data.size() > full * 4 / 6 or lv[0].index_data.size() < full / 8: bad.append("%s: no proper level for the cameras" % id); continue
		if lv[0].edge_length < 0.5: bad.append("%s: the eye in the tower would get the level of the cameras" % id)
	pl._sort(Vector3(0, 9000, 0), 1.0); for id in pl.kinds: if pl.kinds[id].near.visible: bad.append("%s: nobody is near, but it is drawn" % id)
	for w in wrong: bad.append("a plant on the %s: %s" % [w, wrong[w]])
	pl.queue_free(); return bad
