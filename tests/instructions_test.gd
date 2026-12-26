extends RefCounted
## The instruction book: right answers pass, every wrong or missing blank is noticed, and all of it can be spoken.
const P := Aircraft.Phase
var f := []

func _ac(cs: String, type: String, arr: bool, phase: int, p: Vector3, hdg: float) -> Aircraft:
	var a := Aircraft.new(); a.id = 9000 + Sim.aircraft.size(); a.callsign = cs; a.airline = cs.substr(0, 3); a.flight_no = cs.substr(3); a.type = type; a.is_arrival = arr
	a.phase = phase as Aircraft.Phase; a.pos = p; a.heading = hdg; a.track = hdg; a.ias = 180.0; a.gs = 180.0; a.on_ground = p.y < 1.0
	a.destination = "KBOS"; a.dest_name = "Boston"; a.fix = "EMBER"; a.sid = "EMBER5"; a.squawk = "4271"; a.cruise_fl = 350
	a.assigned_runway = "27R" if arr else "27L"
	if arr and phase == P.FINAL: a.approach_runway = "27R"; a.approach_kind = "ILS"
	Sim.aircraft.append(a); return a

func _levels(c: Dictionary, a: Aircraft, pos: StringName) -> Array:
	return InstructionBook.check(c, a, pos).map(func(i): return "%s:%s" % [i.key, i.level])

func _say(c: Dictionary, a: Aircraft, pos: StringName, blanks := false) -> Dictionary:
	return Phraseology.render("{cs}, " + InstructionBook.phrase(c, a, pos, blanks), a, "Halden Tower")

func run() -> Array:
	var keep := Sim.aircraft.duplicate(); Sim.aircraft.clear()
	Sim.wx = WeatherState.from_preset("rain"); Sim.wx.wind_dir = 262.0; Sim.rwy_config = {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
	var near := _ac("MBA214", "B738", true, P.FINAL, Vector3(1600 + 1852 * 3, 290, -800), 270.0)
	var far := _ac("NVC77", "A320", true, P.FINAL, Vector3(1600 + 1852 * 7, 680, -800), 270.0)
	var inb := _ac("PCR9", "B789", true, P.ARRIVAL, Vector3(1852 * 14, 1200, -1852 * 9), 230.0)
	var hold: Vector3 = Airport.nodes["H_A1"].p
	var dep := _ac("MBA501", "A320", false, P.HOLD_SHORT, hold, 0.0)
	var heavy := _ac("VTX18", "B77W", false, P.CLIMB, Vector3(-1700 - 1852 * 3, 500, -400), 270.0)
	var gate := _ac("NVC620", "A321", false, P.PARKED, Vector3(0, 0, 40), 0.0)
	var route: Array = Airport.route("K_S5", "H_A1", {"heading": 90.0})
	var rolled := _ac("MBA33", "B738", true, P.TAXI_IN, Airport.nodes["K_S5"].p, 90.0)
	var out_taxi := _ac("MBA34", "B738", false, P.TAXI_OUT, Airport.nodes["K_S5"].p, 90.0)

	var cases := [
		[{"t": "LAND"}, far, &"TWR"], [{"t": "LAND"}, near, &"TWR"], [{"t": "CONTINUE"}, far, &"TWR"], [{"t": "TAKEOFF"}, dep, &"TWR"], [{"t": "LUAW"}, dep, &"TWR"], [{"t": "CROSS"}, dep, &"TWR"],
		[{"t": "GO_AROUND", "reason": "runway"}, near, &"TWR"], [{"t": "EXIT", "name": "C5"}, near, &"TWR"], [{"t": "CLEARANCE"}, gate, &"DEL"], [{"t": "PUSHBACK", "face": "E"}, gate, &"GND"],
		[{"t": "TAXI", "entry": "A1", "route": route}, out_taxi, &"GND"], [{"t": "TAXI_GATE", "stand": "5", "route": route}, rolled, &"GND"], [{"t": "GIVE_WAY", "to": "MBA501"}, rolled, &"GND"],
		[{"t": "RADAR_CONTACT"}, inb, &"APP"], [{"t": "HEADING", "hdg": 250.0}, inb, &"APP"], [{"t": "ALTITUDE", "ft": 3000}, inb, &"APP"], [{"t": "SPEED", "kt": 170}, inb, &"APP"], [{"t": "SPEED", "kt": -1}, inb, &"APP"],
		[{"t": "DIRECT", "fix": "COVES"}, inb, &"APP"], [{"t": "APPROACH", "kind": "ILS"}, inb, &"APP"], [{"t": "APPROACH", "kind": "VIS"}, inb, &"APP"], [{"t": "APPROACH", "kind": "RNAV"}, inb, &"APP"],
		[{"t": "CONTACT", "pos": &"TWR"}, inb, &"APP"], [{"t": "TRAFFIC", "id": near.id}, far, &"TWR"],
	]
	var words := 0; var blanks := 0
	for c in cases:
		var a: Aircraft = c[1]; var full: Dictionary = InstructionBook.complete(c[0], a, c[2]); var nm: String = c[0].t
		if nm == "APPROACH" and c[0].kind != "ILS": full = full.duplicate() # in this rain only the ILS is right
		var bad := _levels(full, a, c[2]).filter(func(x): return not (nm == "APPROACH" and x == "kind:wrong"))
		if not bad.is_empty(): f.append("%s: the right answer is marked wrong: %s" % [nm, bad])
		var s := _say(full, a, c[2]); words += 1
		if s.spoken.contains("{") or s.text.contains("[[") or s.text.contains(", ,") or s.text.contains("  "): f.append("%s: broken words: %s" % [nm, s.text])
		var rx := RegEx.create_from_string("\\d")
		if rx.search(s.spoken) != null: f.append("%s: digits left in the spoken words: %s" % [nm, s.spoken])
		print("  ", c[2], "  ", s.text)
		# every blank left out one at a time is noticed, unless it is optional or there is nothing to say
		var truth: Dictionary = InstructionBook.truth(full, a, c[2])
		for sl in InstructionBook.slots(full, a, c[2]):
			if sl.optional or not full.has(sl.key): continue
			blanks += 1
			var less: Dictionary = full.duplicate(true); less.erase(sl.key)
			var said: String = _say(less, a, c[2]).text
			if said.contains("{") or said.contains(", ,") or said.contains("  "): f.append("%s without %s: broken words: %s" % [nm, sl.key, said])
			if not InstructionBook.phrase(less, a, c[2], true).contains("[[" + sl.key) and sl.key != "follow_nm": f.append("%s: no blank shown for %s: %s" % [nm, sl.key, InstructionBook.phrase(less, a, c[2], true)])
			var nothing: bool = truth.has(sl.key) and str(truth[sl.key]) in ["", "0"] or (sl.key == "sequence" and truth.get("sequence", 0) == 1)
			var miss := InstructionBook.check(less, a, c[2]).filter(func(i): return i.key == sl.key and i.level == "missing")
			if miss.is_empty() and not nothing: f.append("%s: nobody noticed the missing %s" % [nm, sl.key])
			if sl.options.size() > 0 and truth.has(sl.key) and sl.kind != "route" and not sl.options.any(func(o): return str(o.value) == str(truth[sl.key])): f.append("%s: the right %s (%s) is not on offer" % [nm, sl.key, truth[sl.key]])

	# wrong answers
	var land: Dictionary = InstructionBook.complete({"t": "LAND"}, far, &"TWR")
	var wrong := land.duplicate(true); wrong.runway = "27L"
	if not "runway:danger" in _levels(wrong, far, &"TWR"): f.append("wrong landing runway is not dangerous")
	wrong = land.duplicate(true); wrong.wind = {"dir": 90, "kt": 14, "gust": 21}
	if _levels(wrong, far, &"TWR") != ["wind:wrong"]: f.append("wrong wind: %s" % [_levels(wrong, far, &"TWR")])
	wrong = land.duplicate(true); wrong.sequence = 1; wrong.erase("follow"); wrong.erase("follow_nm")
	if not "sequence:danger" in _levels(wrong, far, &"TWR"): f.append("not mentioning the aircraft ahead passes")
	var to: Dictionary = InstructionBook.complete({"t": "TAKEOFF"}, dep, &"TWR")
	if to.get("wake", "") != "VTX18": f.append("wake caution behind the heavy: %s" % [to.get("wake")])
	var taxi: Dictionary = InstructionBook.complete({"t": "TAXI", "entry": "C1", "route": route}, out_taxi, &"GND")
	if not "entry:wrong" in _levels(taxi, out_taxi, &"GND"): f.append("a holding point on the other runway passes")
	var ils: String = _say(InstructionBook.complete({"t": "APPROACH", "kind": "ILS"}, inb, &"APP"), inb, &"APP").text
	if not ils.contains("cleared ILS runway 27R approach"): f.append("ILS wording: " + ils)
	# slots never give the answer away
	var a0 := InstructionBook.slots({"t": "LAND"}, near, &"TWR").map(func(s): return s.key); var a1 := InstructionBook.slots({"t": "LAND"}, far, &"TWR").map(func(s): return s.key)
	if a0 != a1: f.append("the blanks give away that there is traffic ahead: %s / %s" % [a0, a1])
	# points: better work is worth more
	var g0: Dictionary = InstructionBook.grade([land], far, &"TWR", 12.0); var g1: Dictionary = InstructionBook.grade([wrong], far, &"TWR", 12.0); var g2: Dictionary = InstructionBook.grade([{"t": "LAND"}], far, &"TWR", 12.0)
	var g3: Dictionary = InstructionBook.grade([land], far, &"TWR", 12.0, "expert")
	print("  points: all right ", g0.points, "  as expert ", g3.points, "  traffic ahead forgotten ", g1.points, "  bare 'cleared to land' ", g2.points, " (", g2.right, "/", g2.total, ")")
	if not (g3.points > g0.points and g0.points > 0 and g2.points < 0 and g1.points < 0): f.append("scores are out of order")
	print("  pilot asks: ", InstructionBook.check({"t": "LAND"}, far, &"TWR").map(func(i): return Phraseology.render(InstructionBook.question(i), far).text))
	print("  blank form: ", InstructionBook.phrase({"t": "LAND"}, far, &"TWR", true))
	print("  ", words, " instructions, ", blanks, " blanks tested")
	Sim.aircraft.assign(keep)
	return f
