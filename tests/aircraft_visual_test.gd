extends RefCounted
## Every type loads with all moving parts, matches the size tables, and the layer survives add / remove / reset / crash.

## The box round all vertices of one level of detail, posed as the shader does it.
func _box(v: AircraftVisual, l: int) -> AABB:
	var a: Array = v.rig.mesh[l].surface_get_arrays(0); var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var C: PackedColorArray = a[Mesh.ARRAY_COLOR]; var b := AABB(V[0], Vector3.ZERO)
	for i in V.size():
		var p := roundi(C[i].a * 255.0); var q := v._pose[p * 2]; var t := v._pose[p * 2 + 1]
		if t.w > 0.5: b = b.expand(Quaternion(q.x, q.y, q.z, q.w) * V[i] + Vector3(t.x, t.y, t.z))
	b.position += v.model.position; return b

func run() -> Array:
	var fails := []
	var tree: SceneTree = Engine.get_main_loop()
	await tree.process_frame
	for id in AircraftTypes.T:
		var T: Dictionary = AircraftTypes.T[id]
		if not AircraftData.D.has(id): fails.append(id + " has no model data"); continue
		var v := AircraftVisual.new(); v.setup_static(id, "MBA"); tree.root.add_child(v)
		for n in ["body", "flap1_L", "flap1_R", "ail_L", "ail_R", "elev_L", "elev_R", "rudder", "steer_N", "wheel_N0", "wheel_L0", "wheel_R0"]:
			if not v.has_part(n): fails.append("%s lacks part %s" % [id, n])
		for i in T.engines if T.eng.begins_with("jet") else 0:
			for n in ["fan_%d", "fanblur_%d", "rev_%d"]:
				if not v.has_part(n % (i + 1)): fails.append("%s lacks part %s" % [id, n % (i + 1)])
		if T.eng in ["prop", "piston"]:
			for i in T.engines:
				if not v.has_part("prop_%d" % (i + 1)): fails.append(id + " lacks a propeller")
		for l in 3:
			v.set_lod(l); v.pose(); var b := _box(v, l)
			if absf(b.size.x - T.span) > T.span * 0.02 + 0.1: fails.append("%s L%d span %.1f, table %.1f" % [id, l, b.size.x, T.span])
			if absf(b.size.z - T.len) > T.len * 0.03 + 0.1: fails.append("%s L%d length %.1f, table %.1f" % [id, l, b.size.z, T.len])
			if absf(b.end.y - T.height) > 0.4: fails.append("%s L%d height %.2f, table %.2f" % [id, l, b.end.y, T.height])
			if absf(b.position.y) > 0.05: fails.append("%s L%d does not stand on the ground: %.2f" % [id, l, b.position.y])
			if absf(-b.position.z - T.nose) > 0.15: fails.append("%s L%d nose at %.2f, table %.2f" % [id, l, -b.position.z, T.nose])
			v.set_lod(l); v.pose(0.5, 0.7, 0.5, 0.5, 0.8, true); v.wheels(3.0); v.controls(.1, .1, .1); v.pose(0.0); v.pose(1.0)
		v.queue_free()
	for code in Liveries.airlines():
		if Liveries.material("A320", code, "N123AB", 0.4) == null: fails.append("no livery for " + code)
	# the layer itself
	var L = load("res://aircraft/aircraft_layer.gd").new(); tree.root.add_child(L)
	Sim.running = false; Sim.wx = WeatherState.from_preset("fair")      # an earlier suite in the same run may have left fog, and in fog the far planes fade rightly
	load("res://core/mock_traffic.gd").populate()
	for i in 4: await tree.process_frame
	if L.visuals.size() != Sim.aircraft.size(): fails.append("visuals %d for %d aircraft" % [L.visuals.size(), Sim.aircraft.size()])
	for ac in Sim.aircraft:
		var n: Node3D = L.visual_of(ac)
		if n == null: fails.append("no visual for " + ac.callsign); continue
		if n.global_position.distance_to(ac.pos) > 0.3: fails.append("%s drawn %.1f m away" % [ac.callsign, n.global_position.distance_to(ac.pos)])
	var ac: Aircraft = Sim.aircraft[11]; ac.phase = Aircraft.Phase.CRASHED; ac.on_fire = true; Bus.crash.emit(ac, Sim.aircraft[10], ac.pos)
	for i in 30: L._process(0.05)
	Sim.remove_aircraft(Sim.aircraft[3]); await tree.process_frame
	if L.visuals.size() != Sim.aircraft.size(): fails.append("visual not removed")
	# cloud swallows what is above the ceiling, distance picks the level of detail
	Sim.wx.cover = 1.0; Sim.wx.ceiling_ft = 300.0; for i in 4: L._process(.05)      # small planes take turns
	for a in Sim.aircraft:
		var en = L.visuals[a]
		if a.pos.y > 250.0 and en.vis.model.visible: fails.append(a.callsign + " is visible inside cloud")
		if a.pos.y < 1.0 and en.fade < 0.99 and en.px > 1.0: fails.append(a.callsign + " fades on the ground")
	Sim.wx.cover = 0.1; Sim.wx.ceiling_ft = 99999.0; L._process(.05)
	for a in Sim.aircraft:
		var en = L.visuals[a]; var want := 0 if en.px > 210.0 else (1 if en.px > 46.0 else 2)
		if Settings.quality() > 0 and en.vis.lod != want and not en.wrecked: fails.append("%s uses detail level %d at %d px" % [a.callsign, en.vis.lod, en.px])
	# picking body on layer 5
	await tree.physics_frame; await tree.physics_frame
	var tgt: Aircraft = Sim.aircraft[7]; var q := PhysicsRayQueryParameters3D.create(tgt.pos + Vector3(0, 60, 0), tgt.pos - Vector3(0, 5, 0), 1 << 4); var hit: Dictionary = L.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.collider.get_meta("aircraft") != tgt: fails.append("picking ray missed " + tgt.callsign)
	Sim.aircraft.clear(); await tree.process_frame; await tree.process_frame
	if L.visuals.size() != 0: fails.append("visuals left after a reset")
	var t0 := Time.get_ticks_usec(); load("res://core/mock_traffic.gd").populate(); await tree.process_frame; print("  spawn of 21 aircraft: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	Sim.running = true; t0 = Time.get_ticks_usec()
	for i in 100: L._process(0.016)
	print("  layer update: %.2f ms per frame with %d aircraft" % [(Time.get_ticks_usec() - t0) / 100000.0, Sim.aircraft.size()]); Sim.running = false
	L.queue_free()
	return fails
