extends RefCounted
## The traffic on the service roads: it moves, it stops, it gives way to planes, it never drives through one.
## args: --road_seed=5 (with 2 and 5 cars came under planes before they looked where these go)
func run() -> Array:
	var bad := []; var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var seed_ := 5; for x in OS.get_cmdline_user_args(): if x.begins_with("--road_seed="): seed_ = int(x.trim_prefix("--road_seed="))
	Game.start_shift({"seed": seed_, "hour": 11.0, "weather": "fair", "dynamic_weather": false, "events": false, "traffic": 0.8})
	for p in Game.staffing: Game.staffing[p] = "AI"
	Bus.staffing_changed.emit()
	var layer: Node3D = load("res://aircraft/aircraft_layer.gd").new(); layer.set_process(false); tree.root.add_child(layer); var gv = layer.vehicles; var rl: RoadLife = gv.roads
	gv.update(0.1, 0.1, Vector3(0, 82, 95)); var moved := {}; var hit := 0; var bump := 0; var far := 0; var wait := 0.0; var drive := 0.0; var seen := {}
	if rl.cars.size() < 15 or rl.walkers.size() < 10: bad.append("only %d cars and %d people" % [rl.cars.size(), rl.walkers.size()])
	for i in 18000:
		Sim.step(0.1); Radio._process(0.1); gv.t += .1; gv.update(0.1, 0.1, Vector3(0, 82, 95))
		if i % 5 != 0: continue
		for c in rl.cars:
			var p: Vector3 = c.vis.pos; moved[c] = moved.get(c, 0.0) + c.v * .5; if c.v > .3: drive += .5
			else: wait += .5
			if p.x < -1000.0 or p.x > 1100.0 or p.z > 60.0 or p.z < -40.0: far += 1
			for a in Sim.aircraft:
				if a.on_ground and (a.gs > 1.0 or a.phase == Aircraft.Phase.PUSHBACK):
					var r: Vector3 = p - a.pos; var f := Units.dir(a.heading); var along := r.dot(f); var side := absf(r.dot(Units.dir(a.heading + 90.0)))
					if side < a.perf().fus_d * .5 + 1.5 and along < a.perf().nose and along > a.perf().nose - a.perf().len: hit += 1; if not seen.has([a.callsign, c.kind]): seen[[a.callsign, c.kind]] = 1; print("STAY road: ", c.kind, " at ", p, " under ", a.callsign, " ", a.type, " ", a.pos, " phase ", a.phase, " gs ", snappedf(a.gs, .1), " stand ", a.stand, " heading ", int(a.heading), "; the car: v ", snappedf(c.v, .1), " heads ", int(c.h), " wait ", snappedf(c.wait, .1), " stuck ", snappedf(c.stuck, .1), " ghost ", snappedf(c.ghost, .1), " wants ", snappedf(c.want, .1))
			for q in LongStay.list: if absf(p.x - q.pos.x) < 3.2 and p.z < q.pos.z + AircraftTypes.T[q.type].nose and p.z > q.pos.z + AircraftTypes.T[q.type].nose - AircraftTypes.T[q.type].len: hit += 1
			for o in Sim.vehicles: if o.pos.distance_to(p) < 2.6: bump += 1
	var least := INF; var most := 0.0; for c in rl.cars: if not c.patrol: least = minf(least, moved.get(c, 0.0)); most = maxf(most, moved.get(c, 0.0))
	print("STAY road life, 30 minutes: %d cars, each drove %.0f to %.0f m, standing %.0f percent; under a plane %d, through a vehicle %d (half seconds), outside %d" % [rl.cars.size(), least, most, 100.0 * wait / (wait + drive), hit, bump, far])
	if hit > 0: bad.append("%d half seconds under a plane" % hit)
	if bump > 60: bad.append("%d half seconds inside another vehicle" % bump)
	if least < 1200.0: bad.append("one car only drove %.0f m" % least)
	if far > 0: bad.append("cars left the roads")
	layer.queue_free(); Sim.reset({"modules": false}); return bad
