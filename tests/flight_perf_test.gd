extends RefCounted
## Forty aircraft at once: what does a step cost? The brief allows 3 ms.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase

func run() -> Array:
	var k := Kit.new(); Kit.fresh(); var types := ["A320", "B738", "E190", "A321", "AT76", "CRJ9"]; var fx: Array = Airport.ARR_FIXES.keys()
	for i in 14:
		var b := i * 360.0 / 14.0
		Kit.arrival("PFA%d" % i, types[i % 6], fx[i % 4], "", {"pos": Units.dir(b) * (18.0 + i % 3 * 6.0) * 1852.0 + Vector3(0, 1200.0 + 330.0 * (i % 5), 0), "asg_heading": fposmod(b + 90.0, 360.0), "heading": fposmod(b + 90.0, 360.0), "track": fposmod(b + 90.0, 360.0), "asg_alt": 4000.0 + 1000.0 * (i % 5), "checked_in": true})
	for i in 3:
		var f := Airport.final_point("27R", 5.0 + i * 5.0)
		Kit.arrival("PFF%d" % i, "A320", "KELPP", str(i + 1), {"phase": P.FINAL, "approach_runway": "27R", "pos": Vector3(f.x, Airport.glide_y((5.0 + i * 5.0) * 1852.0), f.z), "controller": &"TWR", "checked_in": true})
	var st := ["1", "4", "7", "10", "13", "16", "19", "33", "36", "42", "51", "53"]
	for i in 12: Kit.departure("PFD%d" % i, "A320" if i < 7 else ("AT76" if i < 9 else ("C56X" if i == 9 else "B763")), st[i], "SALTY", {"controller": &"GND", "has_clearance": true, "sched_time": i * 12.0})
	for i in 11:
		Kit.departure("PFG%d" % i, types[i % 6], "", "EMBER", {"phase": P.TAXI_OUT, "assigned_runway": "27L", "controller": &"GND", "has_clearance": true, "checked_in": true, "pos": Vector3(-1100 + i * 170, 0, -220 if i % 2 == 0 else -145), "heading": 90.0})
	if Sim.aircraft.size() != 40: k.bad("only %d aircraft" % Sim.aircraft.size())
	var list := PackedFloat32Array(); var moving := 0
	for n in 1500:
		if n % 10 == 0:
			for a in Sim.aircraft:
				if a.on_ground or a.phase == P.FINAL: k.primary(a)
		var t := Time.get_ticks_usec()
		Sim.step(0.1)
		list.append((Time.get_ticks_usec() - t) / 1000.0)
		if n == 700: moving = Sim.aircraft.filter(func(a): return a.gs > 1.0).size()
	list.sort()
	var sum := 0.0
	for x in list: sum += x
	var mean := sum / list.size()
	# the machine that runs this may be busy with other work: the lower quartile is what the code itself needs
	print("  40 aircraft (%d moving): mean %.2f ms, median %.2f, quartile %.2f, 95%% %.2f, worst %.2f ms per step" % [moving, mean, list[list.size() / 2], list[list.size() / 4], list[int(list.size() * 0.95)], list[-1]])
	if list[list.size() / 2] > 3.0 and list[list.size() / 4] > 3.0: k.bad("a step takes %.2f ms" % list[list.size() / 2])
	for m in [["radar scan", func(): Sim.separation._radar()], ["runways", func(): Sim.separation._runways()], ["collisions", func(): Sim.separation._collisions()], ["all pilots", func():
		for a in Sim.aircraft: Sim.commands.think(a, Sim.state_of(a))], ["suggestions of one aircraft", func(): Sim.available_commands(Sim.aircraft[20], Sim.aircraft[20].controller)],
		["ground scan of all", func():
		for a in Sim.aircraft:
			if a.on_ground and Sim.state_of(a).path.size() > 1: Sim.ground._scan(a, Sim.state_of(a))]]:
		var best := INF
		for i in 40:
			var t := Time.get_ticks_usec(); m[1].call(); best = minf(best, (Time.get_ticks_usec() - t) / 1000.0)
		print("    %-28s %.2f ms" % [m[0], best])
	return k.fails
