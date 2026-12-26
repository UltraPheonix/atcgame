extends RefCounted
## Words on the radio: exact controller phraseology, sane pilot lines for every kind, determinism.
var f := []

static func craft(o := {}) -> Aircraft:
	var a := Aircraft.new(); a.id = 501; a.airline = "MBA"; a.flight_no = "214"; a.callsign = "MBA214"; a.spoken_callsign = "Meridian two fourteen"; a.type = "A320"
	a.sid = "SALTY2"; a.fix = "SALTY"; a.dest_name = "Seattle"; a.destination = "KSEA"; a.cruise_fl = 350; a.squawk = "4521"; a.stand = "14"; a.assigned_runway = "27L"; a.controller = &"GND"
	for k in o: a.set(k, o[k])
	return a

func eq(got: String, want: String) -> void:
	if got != want: f.append("got  '%s'\n         want '%s'" % [got, want])

func atc(pos: StringName, a: Aircraft, cmds: Array, spoken: String, text := "", opts := {}) -> void:
	var r := Phraseology.controller(pos, a, cmds, opts)
	eq(r.spoken, spoken)
	if text != "": eq(r.text, text)

func run() -> Array:
	Sim.running = false
	var keep := [Sim.aircraft.duplicate(), Sim.wx, Sim.rwy_config, Sim.hour]
	Sim.aircraft.clear(); Sim.hour = 9.5; Sim.rwy_config = {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
	var wx := WeatherState.new(); wx.wind_dir = 262.0; wx.wind_kt = 8.0; Sim.wx = wx
	var P := Phraseology
	for t in [["214", "two fourteen"], ["611", "six eleven"], ["1405", "fourteen zero five"], ["200", "two hundred"], ["7", "seven"], ["9", "niner"], ["90", "ninety"], ["99", "ninety nine"], ["305", "three zero five"], ["2000", "two thousand"], ["1200", "twelve hundred"], ["1191", "eleven ninety one"], ["42", "forty two"]]: eq(P.group(t[0]), t[1])
	for t in [[3000, "three thousand"], [2500, "two thousand five hundred"], [11000, "one one thousand"], [10000, "one zero thousand"], [18000, "flight level one eight zero"], [700, "seven hundred"], [3490, "three thousand five hundred"]]: eq(P.altitude(t[0]), t[1])
	for t in [["118.300", "one one eight point three"], ["121.850", "one two one point eight five"], ["132.600", "one three two point six"]]: eq(P.frequency(t[0]), t[1])
	eq(P.runway("27L"), "two seven left"); eq(P.runway("09R"), "zero niner right"); eq(P.runway("09R/27L"), "two seven left"); eq(P.taxiway("A1"), "Alpha one"); eq(P.procedure("HARBR3"), "Harbor Three")
	eq(P.speak_free("Runway 27L occupied until 3,000 ft on 118.3 via A1"), "Runway two seven left occupied until three thousand ft on one one eight point three via Alpha one")

	var n310 := craft({"id": 502, "airline": "NTC", "callsign": "NTC310", "flight_no": "310", "spoken_callsign": "Northcoast three ten"}); Sim.aircraft.append(n310)
	var free := P.pilot(craft(), &"STUCK", &"GND", {"text": "we are nose to nose with NTC310 short of 09R/27L, 12 minutes from HARBR at 4,000"}, {"first": false})
	eq(free.text, "Meridian 214, we are nose to nose with Northcoast 310 short of 27L, 12 minutes from HARBR at 4,000."); eq(free.spoken, "Meridian two fourteen, we are nose to nose with Northcoast three ten short of two seven left, twelve minutes from Harbor at four thousand."); Sim.aircraft.clear()
	var a := craft(); var h := craft({"type": "B77W", "flight_no": "611", "callsign": "MBA611", "spoken_callsign": "Meridian six eleven"})
	var g := craft({"airline": "", "flight_no": "", "callsign": "N72HB", "spoken_callsign": "", "type": "C172"})
	eq(P.callsign(h), "Meridian six eleven heavy"); eq(P.callsign_text(h), "Meridian 611 heavy"); eq(P.callsign(g), "Skyhawk seven two hotel bravo"); eq(P.callsign_text(g), "Skyhawk 72HB")
	h.spoken_callsign = "Meridian six eleven heavy"; eq(P.callsign(h), "Meridian six eleven heavy"); eq(P.callsign(craft({"spoken_callsign": "Meridian 214"})), "Meridian two fourteen")

	# --- delivery and ground
	atc(&"DEL", a, [{"t": "CLEARANCE", "sid": "SALTY2", "alt": 5000, "cruise": 350, "squawk": "4521"}], "Meridian two fourteen, Halden Delivery, cleared to Seattle airport via the Salty Two departure, then as filed. Maintain five thousand, expect flight level three five zero one zero minutes after departure. Departure frequency one two four point three five, squawk four five two one.",
		"Meridian 214, Halden Delivery, cleared to Seattle airport via the SALTY2 departure, then as filed. Maintain 5,000, expect flight level 350 one zero minutes after departure. Departure frequency 124.35, squawk 4521.", {"first": true})
	atc(&"GND", a, [{"t": "PUSHBACK", "face": "E"}], "Meridian two fourteen, pushback approved, face east, advise ready to taxi.")
	atc(&"GND", a, [{"t": "TAXI", "runway": "27L", "entry": "A1", "route": [], "via": ["K", "G", "A", "A1"]}], "Meridian two fourteen, runway two seven left, taxi via Kilo, Golf, Alpha, hold short runway two seven left.", "Meridian 214, runway 27L, taxi via K, G, A, hold short runway 27L.")
	atc(&"GND", a, [{"t": "TAXI", "runway": "27L", "entry": "A2", "route": [], "via": ["K", "H", "A"]}], "Meridian two fourteen, runway two seven left at Alpha two, taxi via Kilo, Hotel, Alpha, hold short runway two seven left.")
	var rt: Array = Airport.route("K_S5", "H_C1", {"heading": 90.0})
	atc(&"GND", a, [{"t": "TAXI", "runway": "27R", "entry": "C1", "route": rt, "via": Airport.route_names(rt)}], "Meridian two fourteen, runway two seven right, taxi via " + ", ".join(Airport.route_names(rt).slice(0, -1).map(P.taxiway)) + ", hold short runway two seven left.")
	atc(&"GND", a, [{"t": "TAXI_GATE", "stand": "14", "via": ["A", "F", "K"], "route": []}], "Meridian two fourteen, taxi to gate fourteen via Alpha, Foxtrot, Kilo.")
	atc(&"GND", a, [{"t": "HOLD_POSITION"}], "Meridian two fourteen, hold position.")
	atc(&"GND", a, [{"t": "CONTACT", "pos": &"TWR"}], "Meridian two fourteen, contact Tower one one eight point three.", "Meridian 214, contact Tower 118.3.")
	a.pos = Vector3(0, 0, -145); a.heading = 90.0
	var o := craft({"id": 502, "airline": "NTC", "callsign": "NTC310", "flight_no": "310", "spoken_callsign": "Northcoast three ten", "type": "B738", "pos": Vector3(0, 0, 40)}); Sim.aircraft.append(o)
	atc(&"GND", a, [{"t": "GIVE_WAY", "to": "NTC310"}], "Meridian two fourteen, give way to the Northcoast Boeing seven thirty seven from your right.")
	# --- tower
	a.pos = Airport.nodes["H_A1"].p; a.phase = Aircraft.Phase.HOLD_SHORT
	atc(&"TWR", a, [{"t": "LUAW", "runway": "27L"}], "Meridian two fourteen, Halden Tower, runway two seven left, line up and wait.", "", {"first": true})
	atc(&"TWR", a, [{"t": "TAKEOFF", "runway": "27L", "heading": -1}], "Meridian two fourteen, wind two six zero at eight, runway two seven left, cleared for takeoff.", "Meridian 214, wind 260 at 8, runway 27L, cleared for takeoff.")
	atc(&"TWR", a, [{"t": "TAKEOFF", "runway": "27L", "heading": 250}], "Meridian two fourteen, fly heading two five zero, wind two six zero at eight, runway two seven left, cleared for takeoff.")
	a.pos = Airport.nodes["H_A2"].p
	atc(&"TWR", a, [{"t": "LUAW", "runway": "27L"}], "Meridian two fourteen, runway two seven left at Alpha two, line up and wait.")
	atc(&"TWR", a, [{"t": "CANCEL_TAKEOFF"}], "Meridian two fourteen, cancel takeoff clearance.")
	a.phase = Aircraft.Phase.TAKEOFF_ROLL; atc(&"TWR", a, [{"t": "CANCEL_TAKEOFF"}], "Meridian two fourteen, abort takeoff, Meridian two fourteen, abort takeoff.")
	wx.gust_kt = 24.0; wx.wind_kt = 14.0; atc(&"TWR", a, [{"t": "WIND"}], "Meridian two fourteen, wind two six zero at one four gusts two four.")
	wx.wind_kt = 1.0; atc(&"TWR", a, [{"t": "WIND"}], "Meridian two fourteen, wind calm.", "Meridian 214, wind calm."); wx.wind_kt = 8.0; wx.gust_kt = 0.0
	var ar := craft({"is_arrival": true, "controller": &"TWR", "phase": Aircraft.Phase.FINAL, "approach_runway": "27R", "approach_kind": "ILS", "on_ground": false, "origin": "KORD"}); ar.pos = Airport.final_point("27R", 5.0) + Vector3(0, Airport.glide_y(5 * 1852.0), 0); ar.ias = 145; ar.gs = 145; ar.track = 270; ar.heading = 270
	Sim.aircraft.append(ar)
	atc(&"TWR", ar, [{"t": "EXIT", "name": "C5"}, {"t": "LAND", "runway": "27R"}], "Meridian two fourteen, wind two six zero at eight, runway two seven right, cleared to land, plan left at Charlie five if able.")
	atc(&"TWR", ar, [{"t": "GO_AROUND"}], "Meridian two fourteen, go around, fly runway heading, climb and maintain three thousand.", "", {"first": true})
	atc(&"TWR", ar, [{"t": "CONTACT", "pos": &"GND"}], "Meridian two fourteen, contact Ground point seven.", "Meridian 214, contact Ground .7.")
	var ah := craft({"id": 503, "callsign": "SKL1400", "airline": "SKL", "flight_no": "1400", "spoken_callsign": "Skylark fourteen hundred", "type": "B738", "phase": Aircraft.Phase.FINAL, "on_ground": false, "approach_runway": "27R"}); ah.pos = Airport.final_point("27R", 2.0); Sim.aircraft.append(ah)
	atc(&"TWR", ar, [{"t": "CONTINUE"}], "Meridian two fourteen, number two, follow the Skylark Boeing seven thirty seven on a two mile final, continue runway two seven right.")
	Sim.aircraft.erase(ah)
	ar.phase = Aircraft.Phase.VACATING; ar.on_ground = true; ar.pos = Airport.nodes["HN_M"].p
	atc(&"TWR", ar, [{"t": "CROSS", "runway": "09R/27L"}, {"t": "CONTACT", "pos": &"GND"}], "Meridian two fourteen, cross runway two seven left at Mike, contact Ground point seven.")
	# --- approach
	ar.on_ground = false; ar.phase = Aircraft.Phase.ARRIVAL; ar.controller = &"APP"; ar.pos = Vector3(9 * 1852, Units.y_from_alt(5000), -800 - 3 * 1852); ar.ias = 230; ar.track = 180
	atc(&"APP", ar, [{"t": "HEADING", "hdg": 260, "turn": "L"}, {"t": "ALTITUDE", "ft": 3000}, {"t": "SPEED", "kt": 190}], "Meridian two fourteen, turn left heading two six zero, descend and maintain three thousand, reduce speed to one niner zero knots.", "Meridian 214, turn left heading 260, descend and maintain 3,000, reduce speed to 190 knots.")
	atc(&"APP", ar, [{"t": "APPROACH", "runway": "27R", "kind": "ILS"}, {"t": "ALTITUDE", "ft": 3000}, {"t": "HEADING", "hdg": 240, "turn": "R"}], "Meridian two fourteen, eight miles from the runway, turn right heading two four zero, descend and maintain three thousand until established on the localizer, cleared I L S runway two seven right approach.")
	atc(&"APP", ar, [{"t": "ALTITUDE", "ft": 7000}], "Meridian two fourteen, climb and maintain seven thousand."); atc(&"APP", ar, [{"t": "ALTITUDE", "ft": 5000}], "Meridian two fourteen, maintain five thousand.")
	atc(&"APP", ar, [{"t": "SPEED", "kt": -1}], "Meridian two fourteen, resume normal speed."); atc(&"APP", ar, [{"t": "DIRECT", "fix": "BRYNE"}], "Meridian two fourteen, proceed direct Brine."); atc(&"APP", ar, [{"t": "HEADING", "hdg": 0, "turn": ""}], "Meridian two fourteen, fly heading three six zero.")
	atc(&"APP", ar, [{"t": "APPROACH", "runway": "27R", "kind": "VIS"}], "Meridian two fourteen, cleared visual approach runway two seven right.")
	atc(&"APP", ar, [{"t": "RADAR_CONTACT"}, {"t": "CONTACT", "pos": &"TWR"}], "Meridian two fourteen, radar contact, contact Tower one one eight point three.")
	o.pos = ar.pos + Vector3(4 * 1852, 300, 0); o.on_ground = false; o.track = 270.0
	atc(&"APP", ar, [{"t": "TRAFFIC", "id": 502}], "Meridian two fourteen, traffic, nine o'clock, four miles, westbound, Boeing seven thirty seven, six thousand.")
	var c := P.correction(&"APP", ar, {"t": "HEADING", "hdg": 260, "turn": "L"}); eq(c.spoken, "Meridian two fourteen, negative, turn left heading two six zero.")

	# --- pilots: every kind, every accent, first call and repeats. No leftovers, no digits in speech, stable wording
	var bad := RegEx.create_from_string("[{}%<>\\d]|\\bnull\\b|,\\s*[,.]|  ")
	var kinds := [&"CLEARANCE", &"PUSH", &"TAXI", &"TAKEOFF", &"CROSS", &"LANDING", &"TAXI_IN", &"CHECKIN", &"HANDOFF", &"GOING_AROUND", &"MAYDAY", &"PAN", &"POSITION", &"CLEAR_OF_RUNWAY", &"REJECTED_TAKEOFF", &"MIN_FUEL", &"FIELD_IN_SIGHT", &"TRAFFIC_IN_SIGHT", &"BIRD_STRIKE", &"WINDSHEAR", &"RADIO_CHECK", &"SOMETHING_NEW"]
	for k in kinds:
		var seen := {}
		for v in 40:
			var x: Aircraft = [a, h, g, ar][v % 4]; x.voice = v; x.asg_alt = 3000.0; x.hold_short = ["09R/27L"]
			for rep in [0, 1, 2, 3, 5]:
				var r := P.pilot(x, k, x.controller, {"reason": "Traffic on runway 27R"} if k == &"GOING_AROUND" else {}, {"seed": v / 4, "repeat": rep, "first": v % 3 != 0, "waited": rep * 50.0})
				if bad.search(r.spoken) != null: f.append("%s spoken: %s" % [k, r.spoken])
				if r.text.contains("{") or r.text.contains("%"): f.append("%s text: %s" % [k, r.text])
				if r.text != P.pilot(x, k, x.controller, {"reason": "Traffic on runway 27R"} if k == &"GOING_AROUND" else {}, {"seed": v / 4, "repeat": rep, "first": v % 3 != 0, "waited": rep * 50.0}).text: f.append("not deterministic: " + r.text)
				if rep == 0: seen[r.text.replace(P.callsign_text(x), "@").trim_suffix(".")] = true
		if seen.size() < 3: f.append("%s has only %d variants" % [k, seen.size()])
		print("  ", k, ": ", seen.keys()[0], " | ", seen.keys()[seen.size() / 2], " | ", seen.keys()[-1])
	for k in [&"PUSH", &"TAKEOFF", &"LANDING", &"CHECKIN"]: print("  repeat ", k, ": ", range(1, 4).map(func(n): return P.pilot(a, k, &"TWR", {}, {"repeat": n, "waited": n * 45.0, "seed": 3}).text))
	var cmds := [{"t": "CLEARANCE", "sid": "SALTY2", "alt": 5000, "cruise": 350, "squawk": "4521"}, {"t": "PUSHBACK", "face": "W"}, {"t": "TAXI", "runway": "27L", "entry": "A1", "via": ["K", "G", "A"]}, {"t": "TAXI_GATE", "stand": "33", "via": ["A", "K"]}, {"t": "GIVE_WAY", "to": "NTC310"}, {"t": "HOLD_POSITION"}, {"t": "CONTINUE_TAXI"}, {"t": "CROSS", "runway": "09R/27L"}, {"t": "LUAW", "runway": "27L"}, {"t": "TAKEOFF", "runway": "27L", "heading": 250}, {"t": "CANCEL_TAKEOFF"}, {"t": "CONTINUE"}, {"t": "LAND", "runway": "27R"}, {"t": "GO_AROUND"}, {"t": "EXIT", "name": "C5"}, {"t": "HEADING", "hdg": 260, "turn": "L"}, {"t": "ALTITUDE", "ft": 3000}, {"t": "SPEED", "kt": 190}, {"t": "DIRECT", "fix": "BRYNE"}, {"t": "APPROACH", "runway": "27R", "kind": "ILS"}, {"t": "CANCEL_APPROACH"}, {"t": "CONTACT", "pos": &"TWR"}, {"t": "RADAR_CONTACT"}, {"t": "ROGER"}, {"t": "STANDBY"}, {"t": "WIND"}, {"t": "TRAFFIC", "id": 502}]
	for cmd in cmds:
		var seen := {}
		for v in 46:
			ar.voice = v; var r := P.readback(ar, [cmd], {"seed": v}); seen[r.text] = true
			if bad.search(r.spoken) != null or r.text.contains("{"): f.append("%s readback: %s / %s" % [cmd.t, r.text, r.spoken])
			var u := P.readback(ar, [], {"seed": v, "refused": [{"cmd": cmd, "reason": "Runway 27L occupied until 3,000 ft."}]})
			if bad.search(u.spoken) != null: f.append("%s unable: %s" % [cmd.t, u.spoken])
		if seen.size() < 3: f.append("%s readback has only %d variants" % [cmd.t, seen.size()])
		print("  ", cmd.t, " -> ", seen.keys()[0], " | ", seen.keys()[1], " | ", seen.keys()[-1])
	print("  combined -> ", P.readback(ar, [cmds[15], cmds[16], cmds[17]], {"seed": 4}).text, " | ", P.readback(ar, [cmds[16]], {"seed": 4, "refused": [{"cmd": cmds[19], "reason": "Too high for the glideslope"}]}).text)
	a.emergency = "engine"; a.on_fire = true; print("  ", P.pilot(a, &"MAYDAY", &"TWR").text)
	var at := P.atis("B"); print("  ", at.text); print("  ", at.spoken)
	if bad.search(at.spoken) != null: f.append("atis: " + at.spoken)
	Sim.aircraft.assign(keep[0]); Sim.wx = keep[1]; Sim.rwy_config = keep[2]; Sim.hour = keep[3]
	return f
