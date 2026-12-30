extends RefCounted
## Who has which voice: fitting the airline, the same all day and in a saved game, never two alike on one frequency, one voice for each co-worker.
const Ph := preload("res://tests/radio_phraseology_test.gd")
var f := []

func _plane(i: int, airline: String, ctl: StringName, voice := -1) -> Aircraft:
	return Ph.craft({"id": i, "callsign": "%s%d" % [airline if airline != "" else "N", 100 + i * 7], "airline": airline, "voice": voice if voice >= 0 else i, "controller": ctl, "type": "A320"})

func _need(ok: bool, what: String) -> void: if not ok: f.append(what)

func run() -> Array:
	var was: Array = Sim.aircraft.duplicate(); Sim.aircraft.clear(); var S := RadioVoices.SPEAKERS; var air := RadioCast.HOME.keys()
	_need(RadioCast.ABOUT.size() == S.size(), "every speaker needs his row")
	# --- the people of the airport: one voice each, woman or man as in the name
	var used := {}
	for id in RadioCast.PEOPLE:
		var p: Array = RadioCast.PEOPLE[id]; _need(S[p[0]][1] == p[5], "%s speaks with the voice of the other sex (%s)" % [id, S[p[0]][0]]); _need(p[0] != RadioCast.PLAYER, id + " has the voice of the player")
		_need(RadioCast.ABOUT[p[0]][0] > 0.0, "%s has a voice that was found bad" % id)
	for team in [["walter", "ingrid", "samuel", "noor", "june", "helena", "tomas"], ["hana", "tomas", "grace", "emil", "bea", "olav"], ["viktor", "priya", "callum", "rosa"],
		["walter", "ingrid", "samuel", "noor", "elif", "jonas", "bea", "olav", "ops1", "electric", "guard", "chief", "ramp", "tug", "snow", "liaison", "helena"], ["ops1", "snow", "electric", "chief", "fuel", "terminal", "met"]]:
		used.clear()
		for id in team: var s: int = RadioCast.staff(id).speaker; _need(not used.has(s), "%s and %s speak with one voice" % [id, used.get(s)]); used[s] = id
	for pair in [["walter", "Walter Holm"], ["walter", "Walter"], ["fire", "chief"], ["ops", "ops1"], ["winter", "Snow team"], ["ingrid", "INGRID"], ["liaison", "Grace Tan"]]:
		_need(RadioCast.staff(pair[0]).speaker == RadioCast.staff(pair[1]).speaker, "%s and %s are one person" % pair)
	_need(RadioCast.desk(&"TWR").speaker == RadioCast.staff("walter").speaker and RadioCast.desk(&"APP").speaker == RadioCast.staff("ingrid").speaker, "the desk and the person there")
	for n in ["Amara Berg", "Umar Haddad", "Zoe Price", "Oskar Quist"]: var a := RadioCast.staff(n); _need(a == RadioCast.staff(n) and a.speaker != RadioCast.PLAYER and S[a.speaker][1] == ("f" if n[0] in ["A", "Z"] else "m"), "a new colleague: %s %s" % [n, a])
	for n in RadioCast.KNOWN: _need(not RadioCast.KNOWN[n][0] in RadioCast.HERE and RadioCast.ABOUT[RadioCast.KNOWN[n][0]][0] > 0.0, n + " has the voice of a controller or a bad one")
	# --- a sky full of traffic
	var women := 0; var count := 0; var fits := {}; var many := {}; var all := {}; var alike := 0
	for round_ in 40:
		Sim.aircraft.clear()
		for i in 24:
			var a := _plane(round_ * 31 + i, air[(i * 5 + round_) % air.size()], [&"DEL", &"GND", &"TWR", &"APP"][i % 4], (round_ + i) % 23); Sim.aircraft.append(a); var p := RadioCast.pilot(a)
			_need(not p.speaker in RadioCast.HERE, "a crew with the voice of a controller"); _need(p == RadioCast.pilot(a), "the voice changes from one call to the next"); count += 1; all[p.speaker] = all.get(p.speaker, 0) + 1
			if S[p.speaker][1] == "f": women += 1
			many[a.airline] = many.get(a.airline, 0) + 1
			if RadioCast.HOME[a.airline].has(S[p.speaker][2]): fits[a.airline] = fits.get(a.airline, 0) + 1
			for b: Aircraft in Sim.aircraft:
				if b == a or b.controller != a.controller: continue
				if int(b.tags.mouth[0]) == p.speaker and absf(float(b.tags.mouth[2]) - p.pitch) < 0.05: f.append("two crews with one voice on %s: %s %s, %s" % [a.controller, a.callsign, b.callsign, S[p.speaker][0]])
				elif RadioCast.ALIKE.get(p.speaker, []).has(int(b.tags.mouth[0])): alike += 1
	print("  %d crews, %d voices, %d%% women, %d pairs that sound alike on one frequency" % [count, all.size(), 100 * women / count, alike / 2])
	var fitting := ""; for a in many: fitting += "%s %d%%  " % [a if a != "" else "private", 100 * fits.get(a, 0) / many[a]]; _need(float(fits.get(a, 0)) / many[a] > 0.6, "accents of %s" % a)
	print("  accent of the airline's own places: ", fitting)
	_need(women > count * 0.3 and women < count * 0.65, "women and men: %d of %d" % [women, count]); _need(all.size() >= 30, "only %d voices are used" % all.size()); _need(alike < 12, "%d crews could be mixed up" % (alike / 2))
	# --- the same flight tomorrow, and out of a saved game with other traffic around
	Sim.aircraft.clear(); var a := _plane(3, "PCR", &"APP", 1); var p := RadioCast.pilot(a); var b := _plane(3, "PCR", &"APP", 1); _need(RadioCast.pilot(b) == p, "the same flight has another voice the next time")
	var saved: Variant = JSON.parse_string(JSON.stringify(a.tags)); for i in 10: var o := _plane(900 + i, "PCR", &"APP", 1); Sim.aircraft.append(o); RadioCast.pilot(o)
	var c := _plane(3, "PCR", &"APP", 1); c.tags = saved; Sim.aircraft.append(c); _need(RadioCast.pilot(c).speaker == p.speaker and is_equal_approx(RadioCast.pilot(c).pitch, p.pitch), "another voice after loading")
	Sim.aircraft.erase(c); _need(RadioCast.of_message({"from": "PILOT", "callsign": c.callsign, "ac_id": 99999}).speaker == p.speaker, "a replay finds the voice of an aircraft that has left")
	# --- people one knows by name keep their voice, and a double gets out of their way
	Sim.aircraft.clear(); a = _plane(1, "MBA", &"TWR"); a.tags.pilot = "Ellen Marsh"; Sim.aircraft.append(a); _need(RadioCast.pilot(a).speaker == RadioCast.KNOWN["Ellen Marsh"][0], "Ellen Marsh has another voice")
	b = _plane(2, "MBA", &"TWR"); b.tags.pilot = "Ellen Marsh"; Sim.aircraft.append(b); _need(absf(RadioCast.pilot(b).pitch - RadioCast.pilot(a).pitch) > 0.05, "two people of one voice sound the same")
	# --- what the microphone hears
	for t in [["C172", "air_piston"], ["AT76", "air_prop"], ["B77W", "air_heavy"], ["A320", "air_jet"]]: a.type = t[0]; _need(RadioCast.scene(a).behind == t[1], "%s sounds like %s" % [t[0], RadioCast.scene(a).behind])
	a.pos = Vector3(2000, 0, 0); var near: Dictionary = RadioCast.scene(a); a.pos = Vector3(70000, 3000, 0); _need(float(RadioCast.scene(a).far) > float(near.far) + 0.5 and near.far < 0.1, "distance is not heard"); _need(RadioCast.scene(null, true).kind == &"clean", "a desk has no cockpit")
	a.emergency = "engine"; a.on_ground = false; _need(RadioCast.scene(a).get("alarm", false), "no alarm behind a crew with an engine out"); a.id = -101; a.type = "C172"; a.callsign = "Ops 1"; _need(RadioCast.scene(a).behind == "air_car", "a car sounds like an aircraft")
	for s in ["air_jet", "air_heavy", "air_biz", "air_prop", "air_piston", "air_rotor", "air_car", "air_truck", "air_office", "air_yard", "air_chime", "air_hum", "air_squeal", "air_crackle", "air_key", "air_tail", "air_gong"]: _need(Audio.sound(s) != null, "no sound " + s)
	Sim.aircraft.assign(was); return f
