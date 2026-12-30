extends RefCounted
## "Mixed": both runways are used for landing and for takeoff. The list, the landing order, the ground radar and Talk must show every plane on its own runway,
## and a gap is only a gap between two planes that land on the same one.
const Landing := preload("res://panels/landing_order.gd")
const P := Aircraft.Phase
var out := []
func ok(b: bool, what: String) -> void: if not b and not out.has(what): out.append(what)

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; Game.building = Building.new(); var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain)
	Game.start_shift({"seed": 21, "hour": 16.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false
	Sim.set_runway_config({"flow": "WEST", "arr": ["27R", "27L"], "dep": ["27R", "27L"]})
	var gone := {"27R": 0, "27L": 0}
	Bus.phase_changed.connect(func(a: Aircraft, _o, now): if now == P.TAKEOFF_ROLL: gone[a.assigned_runway] = int(gone.get(a.assigned_runway, 0)) + 1)
	var map := PanelScreen.make_content("asde_twr"); var v := SubViewport.new(); v.size = PanelRegistry.P["asde_twr"].res; tree.root.add_child(v); v.add_child(map)
	var seen := {"27R": 0, "27L": 0}; var both := 0; var talks := {"27R": 0, "27L": 0}; var had := {}
	for i in 24000:
		Sim.step(0.1); Radio._process(0.1)
		if i % 50 != 0 or i < 6000: continue
		var bays := {}; for b in StripLogic.bays(&"TWR"): if b.has("pair"): bays[b.pair] = b; ok(b.lands and b.starts and str(b.name).ends_with("both ways"), "the group of runway %s is called '%s'" % [b.pair, b.name])
		ok(bays.size() == 2, "%d runway groups in the list" % bays.size())
		var l := Landing.order(); var last := {}; var ends := {}
		for q in l:
			ends[q.end] = true; ok(q.ac.approach_runway == "" or q.end == q.ac.approach_runway, "%s lands on %s, the order says %s" % [q.ac.callsign, q.ac.approach_runway, q.end])
			ok(q.front == last.get(q.end), "the gap of %s is measured to a plane on another runway" % q.ac.callsign); last[q.end] = q.ac
			if q.ac.phase == P.FINAL and q.ac.approach_runway != "" and not had.has(q.ac.id): had[q.ac.id] = true; seen[q.ac.approach_runway] = int(seen.get(q.ac.approach_runway, 0)) + 1
		if ends.size() == 2: both += 1
		for a: Aircraft in Sim.aircraft:
			var bay := StripLogic.bay_of(a, &"TWR"); if not bay.begins_with("rwy:"): continue
			var rw := StripLogic.landing_runway(a) if a.is_arrival else a.assigned_runway
			if a.is_arrival and a.phase == P.FINAL or not a.is_arrival and a.phase in [P.HOLD_SHORT, P.LINED_UP, P.TAKEOFF_ROLL]: ok(bay == "rwy:" + Airport.RWY[rw].pair, "%s uses %s and stands in the group %s" % [a.callsign, rw, bay])
		if i % 500 == 0:
			map._scan(); var s: Array = map._side_planes(); ok(s.all(func(f): return f.rwy == f.ac.approach_runway), "the ground radar shows a plane on the wrong final")
			for q in l: if q.ac.phase == P.FINAL and q.nm < 9.0 and Airport.rwy_local(q.end, q.ac.pos).x < -50.0 and s.size() < 6: ok(s.any(func(f): return f.ac == q.ac), "%s on the final of %s is missing on the ground radar (%s of the runway, %.1f miles)" % [q.ac.callsign, q.ac.approach_runway, Airport.rwy_local(q.ac.approach_runway, q.ac.pos), q.nm])
			var b: Variant = map._behind(s) if not s.is_empty() else null; ok(b == null or b.rwy == s[0].rwy, "a gap between two runways on the ground radar")
		if i % 200 == 0:
			for a: Aircraft in Sim.aircraft: # what Talk writes for a landing or a takeoff names the runway of that plane
				if a.controller != &"TWR" or not a.phase in [P.FINAL, P.HOLD_SHORT] or Radio.busy(&"TWR"): continue
				var t := "LAND" if a.is_arrival else "TAKEOFF"; var c: Dictionary = InstructionBook.truth({"t": t}, a, &"TWR"); var rw := a.approach_runway if a.is_arrival else a.assigned_runway
				ok(c.get("runway", "") == rw, "%s for %s on %s names %s" % [t, a.callsign, rw, c.get("runway", "")]); talks[rw] = int(talks.get(rw, 0)) + 1
				if t == "LAND": var n := l.filter(func(q): return q.end == rw and q.nm < Landing.Flow.togo_nm(a)).size(); ok(int(c.get("sequence", 1)) <= n + 1, "%s is number %d on %s, but %d planes are in front of it there" % [a.callsign, c.get("sequence", 1), rw, n])
	print("  final approaches %s, takeoffs {27R: %d, 27L: %d}, orders checked %s, landing order with both runways in %d of 360 looks; landed %d, departed %d, go-arounds %d" % [seen, gone["27R"], gone["27L"], talks, both, Sim.landed, Sim.departed, Sim.go_arounds])
	ok(seen["27R"] > 0 and seen["27L"] > 0, "planes land on one runway only: %s" % [seen]); ok(gone["27R"] > 0 and gone["27L"] > 0, "planes take off from one runway only"); ok(not Sim.crashed, "a crash")
	v.queue_free(); brain.queue_free(); await tree.process_frame; return out
