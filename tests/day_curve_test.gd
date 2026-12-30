extends Node
## sim/day_curve.gd: the shape of a day, and whether the airport really gets the traffic the curve promises at 07, 13, 18 and 03 o'clock.

func _avg(l: Array) -> float: return l.reduce(func(a, b): return a + b, 0.0) / l.size()

func run() -> Array:
	var f := []; var h := func(a: float, b: float, wd := 3) -> float: return _avg(range(20).map(func(i): return DayCurve.busy(lerpf(a, b, i / 19.0), wd)))
	# ---- the curve itself
	if absf(h.call(6.0, 22.0) - 1.0) > 0.06: f.append("the average between 6 and 22 is %.2f, not 1" % h.call(6.0, 22.0))
	for w in [[6.5, 8.8, "dawn"], [12.0, 13.5, "noon"], [16.5, 19.5, "evening"]]: if h.call(w[0], w[1]) < 1.1: f.append("no %s wave: %.2f" % [w[2], h.call(w[0], w[1])])
	for w in [[9.7, 11.0, "late morning"], [14.3, 15.3, "slack hours"]]: if h.call(w[0], w[1]) > 0.95: f.append("the %s is too busy: %.2f" % [w[2], h.call(w[0], w[1])])
	if h.call(0.5, 4.5) > 0.35 or h.call(0.5, 4.5) < 0.1: f.append("the night is %.2f" % h.call(0.5, 4.5))
	if h.call(14.0, 21.0, 6) > h.call(14.0, 21.0, 3) * 0.8: f.append("Saturday afternoon is not quieter than a Wednesday")
	if h.call(17.0, 20.0, 0) <= h.call(17.0, 20.0, 3) or h.call(6.0, 9.0, 0) > h.call(6.0, 9.0, 3) * 0.75: f.append("Sunday does not start late and end full")
	for i in 240: var a := DayCurve.busy(i * 0.1); var b := DayCurve.busy(i * 0.1 + 0.1); if absf(a - b) > 0.12: f.append("a jump at %.1f: %.2f to %.2f" % [i * 0.1, a, b]); break
	if DayCurve.weekday_of({"year": 2026, "month": 10, "day": 2}) != 5: f.append("2 October 2026 is a Friday, not %d" % DayCurve.weekday_of({"year": 2026, "month": 10, "day": 2}))
	if DayCurve.on({"minutes": 30.0}) or not DayCurve.on({"endless": true}): f.append("the switch cfg.endless does not work")
	# ---- an ordinary shift is untouched
	Game.start_shift({"seed": 5, "minutes": 30.0, "events": false}); var tr: TrafficManager = Sim.traffic
	if absf(tr.demand(300.0) - (1.0 + 0.38 * sin(300.0 / 2700.0 * TAU + tr._bank_phase))) > 0.001: f.append("ordinary shifts lost their banks")
	Game.to_menu()
	# ---- what is scheduled: 40 minutes at real time, before anything can go wrong on the way
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "AI"
	var got := {}
	for hour in [7.0, 13.0, 18.0, 2.0]:
		for lv in [0.2, 0.7]:
			Game.start_shift({"endless": true, "minutes": 0.0, "hour": hour, "date": {"year": 2026, "month": 10, "day": 7}, "day_speed": 1.0, "traffic": lv, "seed": 11, "events": false, "dynamic_weather": false, "staffing": staff}); Sim.running = false; tr = Sim.traffic
			var land := 0.0; var leave := 0.0; var t := 0.0; var t2 := 0.0; var cargo := 0; var n := 0
			while t < 7200.0: t = maxf(t + 1.0, DayCurve.after(tr, t, 1.0)); land += 1.0; var k := DayCurve.kind(tr, t); n += 1; cargo += int(k.get("cargo", false))
			while t2 < 7200.0: t2 = DayCurve.after(tr, t2, 1.0, false); leave += 1.0
			got["%d/%.1f" % [hour, lv]] = [land / 2.0, leave / 2.0, float(cargo) / n, Sim.aircraft.size()]
			if land * 0.5 < DayCurve.LEAST * 0.9: f.append("%d o'clock at level %.1f: only %.1f landings an hour" % [hour, lv, land * 0.5])
			if hour == 2.0 and lv == 0.7 and float(cargo) / n < 0.5: f.append("the night is not cargo: %.2f" % (float(cargo) / n))
			if hour != 2.0 and float(cargo) / n > 0.25: f.append("%d o'clock: %.2f cargo by day" % [hour, float(cargo) / n])
			if Sim.aircraft.size() < 4: f.append("%d o'clock: an empty airport at the start, %d planes" % [hour, Sim.aircraft.size()])
	if got["18/0.7"][0] < 2.0 * got["2/0.7"][0] or got["18/0.7"][0] < 1.5 * got["18/0.2"][0]: f.append("level or hour do not matter: %s" % str(got))
	print("     hour/level [landings/h, takeoffs/h, cargo, planes at the start] ", got)
	# ---- arrivals of the evening stay for the night and leave in the dawn wave
	Game.start_shift({"endless": true, "minutes": 0.0, "hour": 23.0, "date": {"year": 2026, "month": 10, "day": 7}, "day_speed": 4.0, "traffic": 0.5, "seed": 3, "events": false, "staffing": staff}); Sim.running = false; tr = Sim.traffic
	var stays := 0; var early := 0
	for a in Sim.aircraft: if a.phase == Aircraft.Phase.PARKED and not tr._is_cargo(a) and a.airline != "":
		var at: float = DayCurve.moment(Sim, DayCurve.leave_at(tr, a, Sim.time + 900.0))[0]
		if at >= 5.3 and at < 9.5: stays += 1
		else: early += 1
	if stays == 0 or early > 0: f.append("night stops: %d wait for the dawn wave, %d do not" % [stays, early])
	Game.to_menu(); return f
