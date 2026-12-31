extends RefCounted
## Ground vehicles: models load, stands are dressed and cleared before push-back, simulated vehicles are drawn where the simulation has them.

func run() -> Array:
	var fails := []; var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var V = load("res://vehicles/ground_vehicle.gd")
	for k in VehicleData.D:
		var lib: Dictionary = V.library(k)
		if lib.solid == null or lib.body == null: fails.append("vehicle model missing: " + k); continue
		var g = V.new(); g.setup(k); tree.root.add_child(g); g.set_close(true); g.place(Vector3(1, 0, 1), 30.0, .05); g.place(Vector3(2, 0, 0), 60.0, .05); g.lamps(1, 1, 1, 1); g.raise(3.2, .5); g.set_close(false); var b: AABB = lib.solid.get_aabb()
		if absf(b.position.y) > .12 and k != "person": fails.append("%s wheels at %.2f" % [k, b.position.y])
		if VehicleData.D[k].has("len") and k != "belt" and absf(b.size.z - float(VehicleData.D[k].len)) > 2.6: fails.append("%s length %.1f" % [k, b.size.z])
		g.queue_free()
	Sim.running = false; Sim.aircraft.clear(); Sim.vehicles.clear(); load("res://core/mock_traffic.gd").populate()
	var L = load("res://aircraft/aircraft_layer.gd").new(); tree.root.add_child(L); L.set_process(false); Sim.running = true; Sim.time_scale = 1.0
	var G: Node3D = L.vehicles
	if G == null: return fails + ["layer has no ground vehicles"]
	for i in 40: L._process(.05)
	var gate: Aircraft = null
	for ac in Sim.aircraft: if ac.phase == Aircraft.Phase.PARKED and Airport.stands[ac.stand].kind == "gate" and ac.request != &"PUSH" and AircraftTypes.T[ac.type].size == 3: gate = ac
	if gate == null: return fails + ["mock traffic has no parked jet"]
	var s = G.dressed.get(gate.stand)
	if s == null or s.items.is_empty() or s.people.is_empty(): fails.append("stand %s is bare" % gate.stand)
	else:
		for it in s.items:
			var q: Vector3 = (it.vis.pos - gate.pos) * Vector3(1, 0, 1)
			if q.length() > 45.0: fails.append("%s waits %.0f m from the aircraft" % [it.kind, q.length()])
		gate.request = &"PUSH"; gate.has_clearance = true
		for i in 1400: L._process(.05)
		if not s.items.is_empty(): fails.append("%d vehicles still on the stand 70 s after the push request" % s.items.size())
		if s.cones_n > .5: fails.append("cones left out")
		if not s.people.is_empty(): fails.append("%d people left on the stand" % s.people.size())
	# arrival: everything drives in
	gate.request = &""; gate.has_clearance = false; gate.phase = Aircraft.Phase.ARRIVED; G._free_stand(G.dressed[gate.stand]); G.dressed.erase(gate.stand); G.scan = 0.0; L._process(.05); s = G.dressed.get(gate.stand); var jump := 0.0; var last := {}
	var point := func(p: Vector3) -> float: return G.cp.distance_to(p) * L.fov_tan / (L.view_h * .5)      # m that one point of the screen shows there: nothing may be drawn farther off than that
	for i in 2600:
		L._process(.05)
		for it in s.items:
			if it.state in ["in", "work"] and last.has(it): jump = maxf(jump, last[it].distance_to(it.vis.pos) - point.call(it.vis.pos))
			if it.state in ["in", "work"]: last[it] = it.vis.pos
	if jump > .5: fails.append("a vehicle jumped %.1f m" % jump)
	for it in s.items: if it.state != "work": fails.append("%s has not arrived after 130 s (%s)" % [it.kind, it.state])
	# simulated vehicles
	var tug := {"id": 1, "kind": "tug", "pos": Vector3(-600, 0, 40), "heading": 90.0, "speed": 0.0, "ac_id": 0, "lights": false, "state": "idle"}; Sim.vehicles.append(tug)
	Sim.vehicles.append({"id": 2, "kind": "baggage", "pos": Vector3(-500, 0, 56), "heading": 90.0, "speed": 5.0, "ac_id": 0, "lights": true, "state": "to_stand"}); Sim.vehicles.append({"id": 3, "kind": "fire", "pos": Vector3(-800, 0, 40), "heading": 90.0, "speed": 0.0, "ac_id": 0, "lights": true, "state": "standby"})
	for i in 200:
		Sim.vehicles[1].pos.x += .25; Sim.vehicles[1].heading = 90.0 + 30.0 * sin(i * .05); L._process(.05)
	var bg = G.sim_vis[2].vis
	if bg.pos.distance_to(Sim.vehicles[1].pos) > .1 + point.call(bg.pos): fails.append("baggage tractor drawn %.2f m from its position, %.2f m are a point of the screen" % [bg.pos.distance_to(Sim.vehicles[1].pos), point.call(bg.pos)])
	for i in 20:
		Sim.vehicles[1].pos.x += .1; G.update(.02, .02, bg.pos + Vector3(4, 2, 15))
		if bg.pos.distance_to(Sim.vehicles[1].pos) > .1: fails.append("baggage tractor drawn %.2f m from its position beside the eye" % bg.pos.distance_to(Sim.vehicles[1].pos)); break
	for i in bg.trailers.size():
		var dd: float = bg.trail_pos[i].distance_to(bg.pos)
		if dd > 5.0 + i * 5.0 or dd < 2.0: fails.append("trailer %d is %.1f m from the tractor" % [i, dd])
	gate.phase = Aircraft.Phase.PUSHBACK; tug.ac_id = gate.id; tug.state = "push"; tug.pos = gate.pos + Units.dir(gate.heading) * (gate.perf().nose_gear + 4.2)
	for i in 300: gate.pos -= Units.dir(gate.heading) * .05; tug.pos = gate.pos + Units.dir(gate.heading) * (gate.perf().nose_gear + 4.2); L._process(.05)
	var vis = L.visuals[gate].vis; var ng: Vector3 = vis.model.global_transform * Vector3(0, 0, vis.d.nlg - vis.d.mlg); var gap: float = absf((G.sim_vis[1].vis.pos - ng).length() - VehicleData.D.tug.front)
	if gap > .4: fails.append("tug is %.1f m off the nose gear" % gap)
	Sim.vehicles.clear(); L._process(.05)
	if not G.sim_vis.is_empty(): fails.append("vehicles left after a reset")
	Sim.aircraft.clear(); G.scan = 0.0; L._process(.05); L._process(.05)
	Sim.running = false; load("res://core/mock_traffic.gd").populate()
	for i in 5: L._process(.05)
	var t0 := Time.get_ticks_usec()
	for i in 100: G.update(.016, .016, Vector3(0, 52, 95))
	print("  ground vehicles: %.2f ms per frame, %d stands dressed" % [(Time.get_ticks_usec() - t0) / 100000.0, G.dressed.size()])
	Sim.aircraft.clear(); L.queue_free()
	return fails
