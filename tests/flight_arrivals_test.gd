extends RefCounted
## An arrival on each STAR, vectored to each runway by commands, landed, taken off the runway, across and to a stand.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase

func run() -> Array:
	var out := []
	var types := ["A320", "B77W", "AT76", "E190", "B738", "C56X", "B748", "A333", "CRJ9", "A321", "B789", "C172", "B763", "A320", "E190", "B738"]
	var stands := {"A320": "3", "B77W": "9", "AT76": "33", "E190": "31", "B738": "15", "C56X": "42", "B748": "11", "A333": "7", "CRJ9": "36", "A321": "20", "B789": "12", "C172": "41", "B763": "52"}
	var i := 0
	for fix in Airport.ARR_FIXES:
		for rw in ["27R", "27L", "09L", "09R"]:
			var k := Kit.new(); var ty: String = types[i]; i += 1
			var flow: Dictionary = Kit.flow_of(rw)
			Kit.fresh({"flow": flow.flow, "weather": ["clear", "fair", "rain", "overcast"][i % 4]}); Sim.set_runway_config(flow)
			var a := Kit.arrival("ARR%d" % i, ty, fix, stands[ty])
			var t0 := Time.get_ticks_msec(); var info := ""
			var tag := "%s %s to %s" % [ty, fix, rw]
			if k.until(func(): return a.on_ground, 3000.0, tag + " to land", func(): k.vector(a, rw); k.tower(a)):
				var tl: float = Sim.time; var td: float = a.tags.touchdown_x; var fpm: float = a.tags.touchdown_fpm
				if td < 150.0 or td > 720.0: k.bad("%s touched down %.0f m past the threshold" % [tag, td])
				if fpm < -420.0: k.bad("%s hit the runway at %.0f fpm" % [tag, fpm])
				if absf(a.pos.z - Airport.RWY[rw].thr.z) > 6.0: k.bad("%s touched down %.0f m off the centreline" % [tag, a.pos.z - Airport.RWY[rw].thr.z])
				k.until(func(): return a.phase == P.VACATING, 120.0, tag + " to turn off")
				info = "exit %s" % Sim.state_of(a).exit.get("name", "?")
				var rot: float = Sim.time - tl
				k.until(func(): return a.phase == P.ARRIVED, 1500.0, tag + " to reach the stand", func():
					if a.request == &"CROSS" or a.request == &"TAXI_IN" or a.request == &"HANDOFF" or (a.controller == &"TWR" and Sim.state_of(a).cleared_rwy): k.primary(a))
				if a.phase == P.ARRIVED and Units.dist_h(a.pos, Airport.stand_pos(a.stand, ty)) > 1.0: k.bad("%s parked %.1f m from its mark" % [tag, Units.dist_h(a.pos, Airport.stand_pos(a.stand, ty))])
				if a.phase == P.ARRIVED and absf(Units.turn(a.heading, 180.0)) > 2.0: k.bad("%s parked crooked: %.1f" % [tag, a.heading])
				print("  %-26s land %5.0f s, td %3.0f m %4.0f fpm, %s, off runway %3.0f s, parked %5.0f s   (%d ms, off centre %.0f, yaw %.0f)" % [tag, tl, td, fpm, info, rot, Sim.time, Time.get_ticks_msec() - t0, k.max_off, k.max_yaw])
			else: print("  %-26s phase %s pos %s alt %d rw %s lat %d" % [tag, a.phase_name(), a.pos / 1852.0, a.alt(), a.approach_runway, Sim.state_of(a).lat if Sim.state_of(a) else -1])
			for l in Sim.separation.losses: k.bad("%s: %s" % [tag, l.text])
			out.append_array(k.fails)
	return out
