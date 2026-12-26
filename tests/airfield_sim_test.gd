extends RefCounted
## The airfield against the real simulation: aircraft roll along the painted centrelines, and no bridge is out when one is pushed back.
const P := Aircraft.Phase
var segs := []      # painted centrelines as [a, b]

func run() -> Array:
	var fails := []
	var tree: SceneTree = Engine.get_main_loop()
	await tree.process_frame
	if not Sim.has_method("reset") or not ResourceLoader.exists("res://sim/ground.gd"): print("airfield_sim: skipped (no simulation yet)"); return []
	var staff := {}
	for p in Airport.POSITIONS: staff[p] = "AI"
	Game.start_shift({"seed": 11, "hour": 9.0, "weather": "fair", "traffic": 0.9, "minutes": 600.0, "staff": staff, "staffing": staff})
	var af = load("res://airfield/airfield.gd").new(); tree.root.add_child(af); await tree.process_frame
	af.set_process(false); Sim.running = false
	var mk := AfMarkings.new(af.layout, AfLandside.roads()) # what is really painted, not what the layout intends
	for l in mk.centre:
		for i in l.size() - 1: segs.append([l[i], l[i + 1]])
	for q in Airport.PAIRS.values(): segs.append([Vector3(q.x0 - 60, 0, q.z), Vector3(q.x1 + 60, 0, q.z)])
	var seen := {}; var off := {}; var pts := 0; var pushes := 0; var caught := {}
	var t := 0.0
	while t < 2400.0:
		Sim.step(0.1); t += 0.1
		if fmod(t, 0.5) < 0.1: af.ramp.step(0.5)
		if fmod(t, 2.0) >= 0.1: continue
		for ac in Sim.aircraft:
			if ac.phase == P.PUSHBACK:
				if not caught.has(ac.id): caught[ac.id] = true; pushes += 1
				if af.ramp.extension(ac.stand) > 0.02: fails.append("%s pushed from %s with the bridge at %.2f" % [ac.callsign, ac.stand, af.ramp.extension(ac.stand)]); break
			if not ac.phase in [P.TAXI_OUT, P.TAXI_IN] or ac.taxi_path.size() < 4: continue
			var key := "%d:%d:%s" % [ac.id, ac.taxi_path.size(), ac.taxi_path[-1]]
			if seen.has(key): continue
			seen[key] = true
			for i in range(3, ac.taxi_path.size()):
				var q: Vector3 = ac.taxi_path[i]; pts += 1
				var d := _dist(q)
				if d > 1.0: off["%d,%d" % [roundi(q.x / 20.0) * 20, roundi(q.z / 20.0) * 20]] = maxf(off.get("%d,%d" % [roundi(q.x / 20.0) * 20, roundi(q.z / 20.0) * 20], 0.0), d)
		if fails.size() > 4: break
	print("  %d taxi routes, %d points, %d pushbacks; off the paint at %d places: %s" % [seen.size(), pts, pushes, off.size(), str(off).substr(0, 900)])
	if seen.is_empty(): fails.append("nothing taxied in 40 minutes")
	for k in off:
		if off[k] > 4.0: fails.append("taxi path %.1f m off the painted line near %s" % [off[k], k])
	af.queue_free()
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	return fails

func _dist(p: Vector3) -> float:
	var b := INF
	for s in segs:
		var a: Vector3 = s[0]; var d: Vector3 = s[1] - a; var l := d.length_squared()
		var k := clampf((p - a).dot(d) / l, 0.0, 1.0) if l > 0.0001 else 0.0
		b = minf(b, Units.dist_h(p, a + d * k))
		if b < 0.3: return b
	return b
