extends RefCounted
## The planes that stay for days: enough of them, never in the way of a flight, gone when a shift ends.
func _run(cfg: Dictionary, minutes: float) -> Dictionary:
	Game.start_shift({"seed": 7, "weather": "fair", "dynamic_weather": false, "events": false}.merged(cfg, true))
	for p in Game.staffing: Game.staffing[p] = "AI"
	Bus.staffing_changed.emit()
	var P := Aircraft.Phase; var out := {"full": [], "stays": [], "no_stand": 0, "clash": 0, "free_mid": 99, "free_big": 99}; var tr: TrafficManager = Sim.traffic
	for i in int(minutes * 600.0):
		Sim.step(0.1); Radio._process(0.1)
		if i % 300 != 0: continue
		var on := {}
		for a in Sim.aircraft:
			if a.phase in [P.PARKED, P.ARRIVED]: on[a.stand] = true
			if (a.is_arrival or a.phase in [P.PARKED, P.ARRIVED]) and a.stand != "" and not LongStay.on(a.stand).is_empty() and i > 0: out.clash += 1
			if a.is_arrival and a.stand == "" and a.phase != P.CRASHED: out.no_stand += 1
		out.stays.append(LongStay.stands().size()); out.full.append(float(on.size() + LongStay.stands().size()) / Airport.stands.size())
		var f := LongStay._free(tr); out.free_mid = mini(out.free_mid, f.mid.size()); out.free_big = mini(out.free_big, f.big.size())
	return out

func run() -> Array:
	var bad := []; var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	for c in [{"hour": 10.0, "traffic": 0.7}, {"hour": 17.0, "traffic": 1.0}, {"hour": 23.0, "traffic": 0.4}, {"hour": 9.0, "traffic": 0.2}]:
		var r := _run(c, 75.0 if c.traffic > 0.5 else 45.0); var lo: float = r.full.min(); var hi: float = r.full.max(); var mid: float = 0.0; for x in r.full: mid += x / r.full.size()
		print("STAY %s: full %.0f to %.0f, mean %.0f percent; long stays %d to %d; least free middle %d big %d; no stand %d, clashes %d" % [c, lo * 100, hi * 100, mid * 100, r.stays.min(), r.stays.max(), r.free_mid, r.free_big, r.no_stand, r.clash])
		if r.clash > 0: bad.append("%s: %d times a flight and a long-stay plane on one stand" % [c, r.clash])
		if r.no_stand > 0: bad.append("%s: flights without a stand" % c)
		if mid < (0.80 if c.hour > 22.0 else 0.55): bad.append("%s: only %.0f percent of the stands are full" % [c, mid * 100])
	Sim.reset({"modules": false}); if not LongStay.list.is_empty(): bad.append("long-stay planes left over after the shift")
	return bad
