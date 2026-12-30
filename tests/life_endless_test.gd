extends RefCounted
## The kinds of day also happen in endless play: they begin by the calendar, their acts run on the clock, and afterwards everything is as before.
var bad := []
func _need(ok: bool, text: String) -> void: if not ok: bad.append("life_endless: " + text)

func run() -> Array:
	var seen := {}; var fp: Variant = Game.free
	for d in 60:
		fp.open({"day": 20728 + d, "hour": 5.0, "traffic": 0.4, "staffing": {&"TWR": "PLAYER"}, "events": false}); var c: Dictionary = fp.today.duplicate()
		if c.is_empty() or seen.has(c.id) or not c.id in ["works", "slots", "radar", "visit", "freight"]: Game.to_menu(); continue
		var life: Life = Life.it; _need(life != null, "no life in endless play"); if life == null: break
		_need(life.day.is_empty(), "%s began before its time" % c.id); Sim.date = Almanac.date(int(floorf(c.from / 24.0))); Sim.hour = fposmod(c.from, 24.0) - 0.002
		var did := {"shut": 0, "gap": 0.0, "radar": false}; var speed: float = DayCurve.speed(Sim)
		for i in 60: Sim.step(0.1)
		var t := 0.0
		while fp.now() < float(c.to) + 0.03 and t < 9000.0:
			for i in 50: Sim.step(0.1)
			t += 5.0; if life.day.get("id", "") == c.id: seen[c.id] = true
			did.shut = maxi(did.shut, Sim.closed_runways.size()); did.gap = maxf(did.gap, life.slot_gap); did.radar = did.radar or life.spare_radar
		_need(seen.has(c.id), "%s never began (%.1f to %.1f, speed %.0f)" % [c.id, c.from, c.to, speed])
		match c.id:
			"works": _need(did.shut > 0, "runway works closed no runway")
			"slots": _need(did.gap > 0.0, "Center never asked for gaps")
			"radar": _need(did.radar, "the spare radar was never used")
		_need(Sim.closed_runways.is_empty() and life.slot_gap == 0.0 and not life.spare_radar and life.day.is_empty(), "%s left something behind: %s, gap %.0f, spare %s" % [c.id, Sim.closed_runways, life.slot_gap, life.spare_radar])
		print("DAY ", c.id, " %.1f to %.1f " % [c.from, c.to], did); Game.to_menu()
		if seen.size() >= 3: break
	_need(seen.size() >= 3, "only these days came: %s" % [seen.keys()]); return bad
