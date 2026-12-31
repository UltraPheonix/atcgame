extends RefCounted
## Plays the real simulation (all positions AI) under the visual layer: nothing may jump, sink, or be left behind. Vehicles far away may move by one point of the screen at a time.

func run() -> Array:
	var fails := []; var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var staff := {}
	for p in Airport.POSITIONS: staff[p] = "AI"
	Game.start_shift({"seed": 11, "hour": 21.0, "weather": "rain", "traffic": 0.8, "minutes": 60.0, "flow": "WEST", "staffing": staff, "events": false})
	Sim.set_process(false); Sim.set_physics_process(false)
	var L = load("res://aircraft/aircraft_layer.gd").new(); tree.root.add_child(L); L.set_process(false); var G: Node3D = L.vehicles; Sim.running = true
	var last := {}; var worst := 0.0; var who := ""; var low := 0.0; var vj := 0.0; var vwho := ""; var vlast := {}; var gap := 0.0; var us := 0; var n := 0; var peak := 0; var glare := 0; var pool := 0; var seen := {}; var sink := 0.0; var puff := 0
	for i in 7200:
		Sim.step(.1); var t0 := Time.get_ticks_usec(); L._process(.1); us += Time.get_ticks_usec() - t0; n += 1; peak = maxi(peak, Sim.aircraft.size()); glare = maxi(glare, L.glare_n); pool = maxi(pool, L.pool_n); puff = maxi(puff, L.puffs.head)
		for ac in Sim.aircraft:
			seen[ac.phase] = true; var v: Node3D = L.visual_of(ac)
			if v == null: fails.append("no visual for " + ac.callsign); return fails
			if last.has(ac): var j: float = v.position.distance_to(last[ac]) - maxf(ac.gs, ac.ias) * 1.6 * .5144 * .1; if j > worst: worst = j; who = "%s phase %d" % [ac.callsign, ac.phase]
			last[ac] = v.position
			if ac.on_ground and absf(ac.pitch) > 2.0: # main wheels in the drawn position while the nose is up
				var w: Vector3 = v.model.global_transform * Vector3(0, 0, 0); sink = maxf(sink, absf(w.y - L.visuals[ac].heave * minf(v.k, 1.6)))
		if G and i % 2 == 0:
			for id in G.sim_vis:
				var g: Node3D = G.sim_vis[id].vis
				if vlast.has(id) and vlast[id][1] == g: var j: float = g.pos.distance_to(vlast[id][0]) - 1.0 / G._px(g.pos, 1.0); if j > vj: vj = j; vwho = "%s %d %s" % [G.sim_vis[id].model, id, str(Sim.vehicles.filter(func(q): return q.id == id)[0].get("state", ""))]
				vlast[id] = [g.pos, g]
	print("  12 min: phases %s, peak %d aircraft, %.2f ms per frame, glare %d, pools %d, puffs used %s" % [str(seen.keys()), peak, us / 1000.0 / n, glare, pool, "yes" if puff > 0 else "no"])
	print("  largest unexplained aircraft step %.2f m (%s), vehicle step in 0.2 s %.2f m (%s), wheel height error %.2f m" % [worst, who, vj, vwho, sink])
	if worst > 3.0: fails.append("aircraft jumped %.1f m (%s)" % [worst, who])
	if vj > 4.0: fails.append("vehicle jumped %.1f m (%s)" % [vj, vwho])
	if sink > .5: fails.append("main wheels %.2f m off the runway in rotation" % sink)
	for p in [Aircraft.Phase.TAKEOFF_ROLL, Aircraft.Phase.LANDING_ROLL]: if seen.has(p) and puff == 0: fails.append("no tyre smoke or spray on a wet runway")
	if glare >= 640: fails.append("lamp buffer is full")
	Sim.running = false; Sim.aircraft.clear(); L.queue_free()
	return fails
