extends RefCounted
## What is said and read back: the answer fits the instruction, a refusal is a sentence, and no right answer of the book is marked wrong.
const Ph := preload("res://tests/radio_phraseology_test.gd")
const P := Aircraft.Phase
var f := []

func _back(a: Aircraft, c: Dictionary) -> Array:
	var out := []
	for v in 23:
		for s in 4: a.voice = v; out.append(Phraseology.readback(a, [c], {"seed": s}).text)
	return out

func _all(a: Aircraft, c: Dictionary, want: String, what: String) -> void:
	for x in _back(a, c): if not x.to_lower().contains(want.to_lower()): f.append("%s: %s" % [what, x]); return

func _none(a: Aircraft, c: Dictionary, bad: String, what: String) -> void:
	for x in _back(a, c): if x.to_lower().contains(bad.to_lower()): f.append("%s: %s" % [what, x]); return

func run() -> Array:
	var keep := Sim.aircraft.duplicate(); Sim.aircraft.clear(); Game.config = {"seed": 5}
	Sim.rwy_config = {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
	var gnd: Aircraft = Ph.craft({"id": 2, "callsign": "MBA215", "flight_no": "215", "spoken_callsign": "Meridian 215", "controller": &"GND", "phase": P.TAXI_OUT, "assigned_runway": "27L"})
	var air: Aircraft = Ph.craft({"id": 3, "callsign": "MBA216", "flight_no": "216", "spoken_callsign": "Meridian 216", "controller": &"APP", "phase": P.ARRIVAL, "on_ground": false, "is_arrival": true, "ias": 210.0, "assigned_runway": "27R"}); air.pos = Vector3(12000, 1500, -800)
	Sim.aircraft.append_array([gnd, air])

	# a stuck aircraft waits for the tug, it does not push
	_none(gnd, {"t": "PUSHBACK"}, "push", "stuck on the taxiway, told to wait for the tug")
	if not Phraseology.controller(&"GND", gnd, [{"t": "PUSHBACK", "face": ""}]).text.contains("tug"): f.append("stuck: " + Phraseology.controller(&"GND", gnd, [{"t": "PUSHBACK", "face": ""}]).text)
	gnd.phase = P.PARKED; _all(gnd, {"t": "PUSHBACK", "face": "W"}, "west", "pushback facing west")
	_none(gnd, {"t": "PUSHBACK"}, "east", "nobody said which way to face"); gnd.phase = P.TAXI_OUT
	# the runway to hold short of is the one that was said
	var rt: Array = Airport.route("K_S5", "H_C1", {"heading": 90.0})
	_all(gnd, {"t": "TAXI", "runway": "27R", "entry": "C1", "route": rt, "short": "27L"}, "27L", "told to hold short of 27L")
	_none(gnd, {"t": "TAXI", "runway": "27R", "entry": "C1", "route": rt, "short": "27L"}, "09R", "told to hold short of 27L")
	# runway heading is read back
	_all(gnd, {"t": "TAKEOFF", "runway": "27L", "heading": -2}, "runway heading", "runway heading"); _none(gnd, {"t": "TAKEOFF", "runway": "27L", "heading": -1}, "heading", "no heading given")
	# the kind of approach
	_all(air, {"t": "APPROACH", "kind": "RNAV", "runway": "27R"}, "RNAV", "cleared for the RNAV"); _all(air, {"t": "APPROACH", "kind": "ILS", "runway": "27R"}, "ILS", "cleared for the ILS"); _all(air, {"t": "APPROACH", "kind": "VIS", "runway": "27R"}, "visual", "cleared for the visual")
	if not Phraseology.correction(&"APP", air, {"t": "APPROACH", "kind": "RNAV", "runway": "27R"}).text.contains("RNAV"): f.append("the correction of an RNAV clearance names another approach")
	# the speed it is flying already
	_none(air, {"t": "SPEED", "kt": 210}, "speeding up", "maintain the present speed"); _none(air, {"t": "SPEED", "kt": 210}, "slowing", "maintain the present speed")
	# a refusal that is a question is a sentence
	for why in ["Which runway?", "Say again?", "Nobody answers on that frequency, say it again?", "We are at 5200 now, confirm the altitude?", "Our minimum speed is 145"]:
		for v in 23:
			for cmds in [[], [{"t": "HEADING", "hdg": 250}]]:
				air.voice = v; var x: String = Phraseology.readback(air, cmds, {"seed": v, "refused": [{"cmd": {"t": "ALTITUDE", "ft": 3000}, "reason": why}]}).text
				if x.contains("?,") or x.contains("?.") or x.trim_suffix(".").trim_suffix("?").contains("?") or not x.contains("216"): f.append("refusal: " + x); break
	# heights in free text are spoken as heights
	var s: String = Phraseology.render(Phraseology.tokenize("we are at 5200 now, 2700 and 12000, squawk 4271"), air).spoken
	if not s.contains("five thousand two hundred") or not s.contains("two thousand seven hundred") or not s.contains("four two seven one"): f.append("numbers in free text: " + s)
	# one minute is one minute, and a four-seater does not carry five
	air.fuel_min = 1.4
	for v in 12: var y: String = Phraseology.pilot(air, &"MIN_FUEL", &"APP", {}, {"seed": v}).text; if y.contains("1 minutes"): f.append("fuel: " + y); break
	var small: Aircraft = Ph.craft({"id": 4, "callsign": "N214AB", "flight_no": "", "airline": "", "type": "C172", "spoken_callsign": "Skyhawk two one four alpha bravo", "controller": &"APP", "phase": P.ARRIVAL, "on_ground": false, "is_arrival": true, "pax": 3, "emergency": "engine"})
	var may: String = Phraseology.pilot(small, &"MAYDAY", &"APP").text
	if not may.contains("4 souls"): f.append("three passengers and the pilot: " + may)
	# "push complete" only from somebody who was pushed
	gnd.request = &"TAXI"
	for v in 23:
		for q in 6: gnd.voice = v; var z: String = Phraseology.pilot(gnd, &"TAXI", &"GND", {}, {"seed": q}).text; if z.contains("push complete"): f.append("already taxiing: " + z); break
	# rolling onto the runway it stands at no holding point any more (the nearest one is on the other side)
	var dep: Aircraft = Ph.craft({"id": 5, "callsign": "MBA217", "flight_no": "217", "spoken_callsign": "Meridian 217", "controller": &"TWR", "phase": P.HOLD_SHORT, "assigned_runway": "27L"}); Sim.aircraft.append(dep)
	dep.pos = Airport.nodes["H_A1"].p
	if InstructionBook.truth({"t": "TAKEOFF"}, dep, &"TWR").get("at", "") != "A1": f.append("standing at A1: " + str(InstructionBook.truth({"t": "TAKEOFF"}, dep, &"TWR")))
	for x in range(1400, 1701, 20):
		dep.pos = Vector3(x, 0, -400); var at: String = InstructionBook.truth({"t": "TAKEOFF"}, dep, &"TWR").get("at", "")
		if at != "": f.append("on the runway the book wants 'at %s'" % at); break
	# far away beside or behind the runway is not "1 mile from the runway"
	air.pos = Vector3(-1852 * 18, 2000, -1852 * 20); var nm: int = InstructionBook.truth({"t": "APPROACH", "kind": "ILS", "runway": "27R"}, air, &"APP").nm
	if absi(nm - 27) > 1: f.append("27 miles northwest is called %d miles from the runway" % nm)
	air.pos = Airport.final_point("27R", 6.0)
	if Phraseology.distance_out(air, "27R") != 6: f.append("6 miles on final is called %d" % Phraseology.distance_out(air, "27R"))
	var clr: String = Phraseology.render("{cs}, " + InstructionBook.phrase(InstructionBook.complete({"t": "CLEARANCE"}, gnd, &"DEL"), gnd, &"DEL", false), gnd).text
	if RegEx.create_from_string("\\d \\d+ minutes").search(clr) != null: f.append("two numbers run together: " + clr)
	# the book: every approach that can be flown is right, in cloud the visual is not
	var bad := func(c: Dictionary, key: String) -> bool: return InstructionBook.check(c, air, &"APP").any(func(i): return i.key == key and i.level != "missing")
	for wx in ["fair", "fog"]:
		Sim.wx = WeatherState.from_preset(wx); var vmc: bool = Sim.wx.is_vmc()
		if vmc != (wx == "fair"): f.append("the weather %s is not what this test needs" % wx)
		for k in ["ILS", "RNAV", "VIS"]:
			var right: bool = k != "VIS" or vmc; var c: Dictionary = InstructionBook.complete({"t": "APPROACH", "kind": k}, air, &"APP"); c.kind = k
			if bad.call(c, "kind") == right: f.append("%s approach in %s weather is marked %s" % [k, wx, "wrong" if right else "right"])
			var r: Dictionary = InstructionBook.complete({"t": "RADAR_CONTACT", "approach": k}, air, &"APP"); r.approach = k
			if bad.call(r, "approach") == right: f.append("'expect %s' in %s weather is marked %s" % [k, wx, "wrong" if right else "right"])
	Sim.wx = WeatherState.new(); Sim.aircraft.assign(keep)
	return f
