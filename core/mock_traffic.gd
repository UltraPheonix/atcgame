extends RefCounted
## A frozen, varied snapshot of traffic for testing visuals and panels without the real simulation (--mock).
static func populate() -> void:
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	var P := Aircraft.Phase
	var al := [["MBA", "Meridian"], ["NTC", "Northcoast"], ["ALB", "Albatross"], ["SKL", "Skylark"], ["VTX", "Vertex Cargo"], ["RDG", "Ridgeline"]]
	var rows := [
		# type, airline idx, phase, stand/pos, hdg, alt y, ias, controller, request, arrival
		["B77W", 0, P.PARKED, "11", &"DEL", &"CLEARANCE"], ["A320", 1, P.PARKED, "4", &"GND", &"PUSH"], ["B738", 3, P.PARKED, "16", &"DEL", &""], ["A359", 2, P.PARKED, "9", &"DEL", &""],
		["E190", 5, P.PARKED, "33", &"DEL", &""], ["AT76", 5, P.PARKED, "36", &"GND", &"PUSH"], ["B748", 4, P.PARKED, "53", &"DEL", &""], ["C172", -1, P.PARKED, "42", &"DEL", &""],
		["A321", 2, P.TAXI_OUT, Vector3(520, 0, -220), 90.0, &"GND", &""], ["CRJ9", 5, P.TAXI_OUT, Vector3(-350, 0, -120), 0.0, &"GND", &""],
		["A320", 3, P.HOLD_SHORT, Vector3(1660, 0, -292), 0.0, &"TWR", &"TAKEOFF"], ["B789", 0, P.LINED_UP, Vector3(1610, 0, -400), 270.0, &"TWR", &""],
		["B738", 1, P.VACATING, Vector3(-1120, 0, -520), 180.0, &"TWR", &"CROSS"], ["E190", 3, P.CLIMB, Vector3(-3800, 420, -400), 270.0, &"APP", &""],
		["B738", 2, P.FINAL, 3.2, 270.0, &"TWR", &"LANDING"], ["B763", 4, P.FINAL, 7.5, 270.0, &"TWR", &""], ["AT76", 5, P.FINAL, 11.6, 270.0, &"APP", &""],
		["A321", 0, P.ARRIVAL, Vector2(18, 9), 230.0, &"APP", &""], ["A333", 1, P.ARRIVAL, Vector2(24, -12), 300.0, &"APP", &"CHECKIN"], ["B738", 3, P.ARRIVAL, Vector2(-20, 21), 130.0, &"APP", &""], ["A320", 2, P.CLIMB, Vector2(-9, 14), 20.0, &"APP", &""],
	]
	var i := 0
	for r in rows:
		var a := Aircraft.new(); a.id = 9000 + i; a.type = r[0] if AircraftTypes.T.has(r[0]) else "B789"; a.phase = r[2]; a.voice = i
		if r[1] >= 0:
			a.airline = al[r[1]][0]; a.flight_no = str(120 + i * 37); a.callsign = a.airline + a.flight_no; a.spoken_callsign = al[r[1]][1] + " " + a.flight_no
		else: a.callsign = "N172HB"; a.spoken_callsign = "Skyhawk one seven two hotel bravo"; a.vfr = true
		a.squawk = "%d%d%d%d" % [1 + i % 6, i % 8, (i * 3) % 8, (i * 5) % 8]
		a.destination = ["KSEA", "EGLL", "CYVR", "KDEN", "KORD", "PANC"][i % 6]; a.origin = "KHDB"; a.fix = ["SALTY", "EMBER", "DUNES", "WESTN"][i % 4]; a.sid = a.fix + "2"; a.cruise_fl = 240 + (i % 9) * 20
		if r[3] is String:
			a.stand = r[3]; a.pos = Airport.stand_pos(r[3], a.type); a.heading = 180.0; a.controller = r[4]; a.request = r[5]; a.lights.nav = true
		else:
			a.heading = r[4]; a.controller = r[5]; a.request = r[6]
			if r[2] == P.FINAL:
				var f := Airport.final_point("27R", r[3]); a.pos = Vector3(f.x, Airport.glide_y(r[3] * Units.M_PER_NM), f.z); a.ias = a.perf().vref + 5; a.is_arrival = true; a.flaps = 1.0; a.vs = -720; a.pitch = 2.5; a.approach_runway = "27R"; a.approach_kind = "ILS"; a.established = true; a.asg_alt = 3000
			elif r[3] is Vector2: a.pos = Vector3(r[3].x * 1852, Units.y_from_alt(4000 + i * 300), -r[3].y * 1852); a.ias = 220; a.is_arrival = r[2] == P.ARRIVAL; a.asg_alt = 4000; a.asg_heading = r[4]
			else: a.pos = r[3]; a.ias = 165 if r[2] == P.CLIMB else 0
			a.on_ground = r[2] in [P.TAXI_OUT, P.HOLD_SHORT, P.LINED_UP, P.VACATING]; a.gs = a.ias; a.track = a.heading; a.gear = 1.0 if a.on_ground or r[2] == P.FINAL else 0.0
			a.engines_on = true; a.thrust = 0.3; a.lights = {"nav": true, "beacon": true, "strobe": not a.on_ground or r[2] == P.LINED_UP, "landing": r[2] in [P.FINAL, P.LINED_UP, P.CLIMB], "taxi": a.on_ground}
			if not a.is_arrival: a.assigned_runway = "27L"
			else: a.assigned_runway = "27R"; a.origin = a.destination; a.destination = "KHDB"; a.stand = str(2 + i)
			if a.is_arrival or a.phase == P.VACATING: a.fix = ["HARBR", "KELPP", "WINDR", "MOSSI"][i % 4]
		a.has_clearance = a.phase != P.PARKED; a.request_time = Sim.time
		Sim.add_aircraft(a); i += 1
