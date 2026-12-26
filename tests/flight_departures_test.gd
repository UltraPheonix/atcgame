extends RefCounted
## A departure from every kind of stand to every runway, handled only through the "primary" suggestions of Sim.available_commands,
## from clearance to the hand-off to Center.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase

func run() -> Array:
	var out := []
	var who := [["1", "A320"], ["10", "B748"], ["20", "A321"], ["34", "AT76"], ["42", "C56X"], ["41", "C172"], ["52", "B763"]]
	var fixes := ["SALTY", "EMBER", "DUNES", "WESTN"]; var i := 0
	for w in who:
		for rw in ["27L", "27R", "09R", "09L"]:
			var k := Kit.new(); i += 1
			var flow: Dictionary = Kit.flow_of(rw)
			Kit.fresh({"flow": flow.flow, "weather": ["clear", "fair", "rain"][i % 3]}); Sim.set_runway_config(flow)
			var a := Kit.departure("DEP%d" % i, w[1], w[0], fixes[i % 4])
			var tag := "%s stand %s to %s" % [w[1], w[0], rw]
			var t0 := Time.get_ticks_msec(); var marks := {}
			var each := func():
				if not marks.has(a.phase): marks[a.phase] = Sim.time
				k.primary(a)
			if k.until(func(): return a.controller == &"CTR", 2600.0, tag + " to reach Center", each):
				var vr: float = a.perf().vr
				var roll: float = marks.get(P.CLIMB, 0.0) - marks.get(P.TAKEOFF_ROLL, 0.0)
				print("  %-26s push %4.0f s, taxi %4.0f s, lined up after %3.0f s, roll %2.0f s, CTR at %5.0f s %5d ft %3d kt  (%d ms, off centre %.0f, yaw %.0f)" % [tag, marks.get(P.TAXI_OUT, 0.0) - marks.get(P.PUSHBACK, 0.0), marks.get(P.HOLD_SHORT, marks.get(P.LINED_UP, 0.0)) - marks.get(P.TAXI_OUT, 0.0), marks.get(P.TAKEOFF_ROLL, 0.0) - marks.get(P.HOLD_SHORT, marks.get(P.LINED_UP, 0.0)), roll, Sim.time, a.alt(), a.ias, Time.get_ticks_msec() - t0, k.max_off, k.max_yaw])
				if roll < 10.0 or roll > 60.0: k.bad("%s: takeoff roll of %.0f s (VR %.0f)" % [tag, roll, vr])
				for ph in [P.PUSHBACK, P.TAXI_OUT, P.LINED_UP, P.TAKEOFF_ROLL, P.CLIMB]:
					if not marks.has(ph): k.bad("%s never was in phase %d" % [tag, ph])
			else: print("  %-26s %s at %s ctl %s req %s limit %s stop %s" % [tag, a.phase_name(), a.pos, a.controller, a.request, Sim.state_of(a).limit_kind, Sim.state_of(a).at_stop])
			for l in Sim.separation.losses: k.bad("%s: %s" % [tag, l.text])
			out.append_array(k.fails)
	return out
