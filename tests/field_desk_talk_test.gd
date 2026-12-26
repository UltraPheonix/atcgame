extends RefCounted
## The words and the hotline of the airfield desk, without any screen: the gap, what to do about each alarm, who rings and what every answer does.
var bad := []
var f: AirportField

func ok(v: bool, what: String) -> void: if not v: bad.append(what)
func eq(a: Variant, b: Variant, what: String) -> void: if a != b: bad.append("%s: got %s, wanted %s" % [what, a, b])
func run_for(s: float, dt := 0.5) -> void:
	var t := 0.0
	while t < s: f.step(dt); t += dt

func fresh() -> Hotline:
	f = AirportField.new(5, ["1", "12", "31"]); f.bird_level = 0.0; f.hour = 12.0; f.rng.seed = 3; Game.field = f; Sim.aircraft = []; return Hotline.main()

func plane(rwy: String, nm: float, call := "MBA214") -> Aircraft:
	var a := Aircraft.new(); var r: Dictionary = Airport.RWY[rwy]; a.id = Sim.aircraft.size() + 70; a.callsign = call; a.is_arrival = true; a.phase = Aircraft.Phase.FINAL; a.on_ground = false; a.gs = 140.0; a.approach_runway = rwy
	a.pos = r.thr + Vector3(nm * Units.M_PER_NM * (1.0 if rwy.begins_with("27") else -1.0), nm * 97.0, 0.0); Sim.aircraft.append(a); return a

func run() -> Array:
	var keep: Array = Sim.aircraft; var had: AirportField = Game.field; var wx: WeatherState = Sim.wx
	_gap(); _steps(); _fog(); _calls(); _calling(); _every_answer()
	Sim.aircraft = keep; Game.field = had; Sim.wx = wx; return bad

func _gap() -> void:
	fresh(); var p := "09L/27R"
	eq(AirportCommon.gap(f, p).verdict, "free", "an empty sky is free")
	plane("27R", 10.0); var l := AirportCommon.arrivals(p); eq(l.size(), 1, "one arrival"); ok(l[0].eta > 230.0 and l[0].eta < 280.0, "ten miles take about four minutes: %s" % l[0].eta)
	eq(AirportCommon.arrivals("09R/27L").size(), 0, "not on the other runway")
	var id: int = f.order_job("birds", p).id; run_for(57.0); var j := f.job(id); eq(j.state, "asks", "Ops 1 asks")
	eq(AirportCommon.gap(f, p, j).verdict, "fits", "168 s of birds fit before a landing in four minutes")
	Sim.aircraft[0].pos.x = 1600.0 + 6.0 * Units.M_PER_NM; var g := AirportCommon.gap(f, p, j); eq(g.verdict, "part", "six miles: only part of it"); ok(absf(g.call_off - (g.left - 45.0 - 15.0)) < 0.1, "when to call them off")
	Sim.aircraft[0].pos.x = 1600.0 + 2.0 * Units.M_PER_NM; eq(AirportCommon.gap(f, p, j).verdict, "no", "two miles: no")
	var a := plane("27R", 0.0, "FLY9"); a.on_ground = true; a.phase = Aircraft.Phase.LANDING_ROLL; a.pos = Vector3(200, 0, -800); eq(AirportCommon.gap(f, p, j).verdict, "busy", "somebody is on it"); ok(AirportCommon.occupied(f, p), "occupied by an aircraft")
	Sim.aircraft = []; ok(not AirportCommon.occupied(f, p), "empty again"); f.permit(id); ok(AirportCommon.occupied(f, p), "occupied by a team")
	eq(AirportCommon.job_words(f, f.job(id)), "On runway 09L/27R, 0 %", "words about the job")

func _press(id: String) -> void:
	var s := AirportCommon.next_step(f, id); ok(s.has("run"), "a button for " + id); if s.has("run"): s.run.call()

func _steps() -> void:
	fresh(); f.break_part("loc_27R_1"); f.step(0.5)
	eq(AirportCommon.next_step(f, "fault_loc_27R_1").get("label", ""), "Use transmitter 2", "the fast way comes first"); _press("fault_loc_27R_1"); eq(f.ils["27R"].tx, 2, "changed over")
	eq(AirportCommon.next_step(f, "fault_loc_27R_1").get("label", ""), "Send electrician", "then the repair"); _press("fault_loc_27R_1"); eq(f.jobs.size(), 1, "on the way"); ok(AirportCommon.next_step(f, "fault_loc_27R_1").get("busy", false), "and then a note instead of a button")
	fresh(); f.break_part("feed_north"); f.step(0.5); ok(not f.has_power(), "dark"); _press("fault_feed_north"); eq(f.grid, "south", "the other line"); ok(f.has_power(), "light again")
	fresh(); f.set_fuel_stop(true); f.step(0.5); _press("fuel"); ok(not f.fuel_stop, "pumps on")
	fresh(); f.rvr_ft = 900.0; f.vis_sm = 0.2; f.step(0.5); _press("low_vis"); ok(f.low_vis, "low visibility rules on")
	fresh(); f.start_drone(Vector2(100, -800)); f.step(0.5); eq(AirportCommon.next_step(f, "drone").get("label", ""), "Got it", "nothing to order"); _press("drone"); ok(f.alarms.drone.ack, "seen"); f.step(0.5); eq(AirportCommon.next_step(f, "drone").get("note", ""), "Seen", "quiet")
	fresh(); f.temp_c = -4.0; f.snow = 1.0; f.dew_c = -4.0; run_for(2400.0, 2.0); ok(f.worst("09L/27R") <= 3, "snow lies"); eq(AirportCommon.cleaning(f, "09L/27R"), "plough", "snow: plough")
	fresh(); f.break_part("drain_09R/27L_1"); f.rain = 1.0; run_for(1500.0, 1.0)
	if f.alarms.has("grip_09R/27L"): var s := AirportCommon.next_step(f, "grip_09R/27L"); eq(s.get("label", ""), "Send electrician", "standing water from a blocked drain is a job for the electrician")
	else: bad.append("a blocked drain in heavy rain should give standing water")
	var l := AirportCommon.attention(f); ok(l.size() > 0 and l[0].has("text"), "a list")
	for i in range(1, l.size()): ok(l[i - 1].rank <= l[i].rank, "most important first")

func _fog() -> void:
	fresh(); f.step(25.0); var end := "27R"
	var names := func() -> Array: return AirportCommon.fog_list(f, end).filter(func(r): return not r.ok).map(func(r): return r.id)
	eq(names.call(), ["rules"], "only the rules are missing on a normal day")
	for r in AirportCommon.fog_list(f, end): if r.id == "rules": r.run.call()
	eq(names.call(), [], "all green"); eq(f.approach(end).kind, "CAT III", "and the field agrees")
	f.break_part("loc_27R_1"); f.break_part("rvr_09L/27R_0"); f.break_part("rvr_09L/27R_1"); f.break_part("reg_stopbars/A"); f.lamps["als_27R"] = 0.9; f.step(0.5)
	eq(names.call(), ["beam", "sensors", "bars", "lights"], "four things wrong"); eq(f.approach(end).kind == "CAT III", false, "no fog landings")
	for r in AirportCommon.fog_list(f, end): if not r.ok: ok(r.label != "" and r.run.is_valid(), "a button for " + r.id); r.run.call()
	eq(f.ils[end].tx, 2, "transmitter 2"); eq(f.jobs.size(), 3, "three jobs ordered")
	for r in AirportCommon.fog_list(f, end): ok(r.name.length() < 34 and r.note.length() < 44, "short words: %s / %s" % [r.name, r.note])

func _calls() -> void:
	var h := fresh(); var rung := []; h.ringing.connect(func(l): rung.append(l)); var id: int = f.order_job("inspect", "09L/27R").id
	eq(h.state("ops"), "", "a readback of your own order does not light a button"); run_for(60.0)
	eq(h.state("ops"), "ring", "Ops 1 rings to be let on"); eq(rung, ["ops"], "it rang once"); eq(h.state("fire"), "", "the others stay dark")
	var heard := []; h.spoken.connect(func(w, t, _u): heard.append([w, t])); h.lift(); eq(h.on, "ops", "lifting the handset takes the call"); ok(h.said.contains("request to enter"), "they say what they want"); eq(h.answers.size(), 3, "three answers"); eq(h.state("ops"), "talk", "button steady")
	h.answer(1); ok(h.said.begins_with("Holding short"), "not yet"); eq(f.job(id).state, "asks", "they wait"); eq(h.state("ops"), "talk", "still on the line"); for i in 80: h.tick(0.1)
	ok(not h.up, "the handset goes back by itself"); eq(h.state("ops"), "", "no nagging"); run_for(160.0); h.tick(0.1); eq(h.state("ops"), "ring", "asks again when there is a gap"); h.press("ops"); h.answer(0); eq(f.job(id).state, "working", "now they may"); ok(h.said.contains("entering runway"), "and say so: " + h.said)
	h.press("ops"); ok(not h.up, "the same button ends the talk"); run_for(300.0); eq(h.state("ops"), "message", "the result is only a message"); h.lift("ops"); ok(h.said.contains("codes") or h.said.contains("clear of"), "news: " + h.said); h.hang_up(); eq(h.state("ops"), "", "listened to")
	ok(heard.size() >= 4, "everything heard was spoken")
	f.start_drone(Vector2(0, -800)); eq(h.first().topic, "drone", "urgent first"); h.lift(); h.answer(0); ok(h.said.contains("09L/27R"), "where it is: " + h.said); eq(h.answers.size(), 1, "one more thing to say"); h.answer(0); ok(h.bye > 0.0, "done")
	h = fresh(); f.order_job("sweep", "09R/27L"); run_for(100.0); eq(h.state("ops"), "ring", "the snow team calls through Ops"); var j: Dictionary = f.asking()[0]; f.permit(j.id); eq(h.state("ops"), "", "let on from the screen: the telephone falls silent")
	h = fresh(); f.start_drone(Vector2.ZERO); run_for(110.0); h.tick(0.1); eq(h.state("ops"), "message", "an urgent call does not ring for ever"); run_for(200.0); h.tick(0.1); eq(h.state("ops"), "", "and then it is forgotten")

func _calling() -> void:
	var h := fresh(); h.lift(); eq(h.on, "", "nobody calls: dial tone"); eq(h.answers.size(), 0, "nothing to answer"); h.press("ops"); eq(h.on, "ops", "we call Ops"); eq(h.answers.size(), 3, "three things to order")
	h.answer(0); eq(f.jobs.size(), 1, "an order by telephone"); ok(h.said.begins_with("Roger"), "read back: " + h.said)
	h.press("fire"); ok(h.said.contains("category 9"), "fire station: " + h.said); h.answer(0); eq(f.trucks_ready(), 1, "two engines out"); h.press("fire"); h.press("fire"); var go := h.answers.map(func(a): return a.text).find("You can go home again"); ok(go >= 0, "send them home"); h.answer(go); eq(f.trucks.filter(func(t): return t.state == "refill").size(), 2, "filling up")
	h.press("fuel"); h.press("fuel") if h.on == "fuel" and h.answers.is_empty() else null; ok(h.answers[0].text.begins_with("Stop"), "fuel"); h.answer(0); ok(f.fuel_stop, "stopped by telephone")
	h.press("terminal"); ok(h.said.begins_with("Terminal"), "terminal"); f.break_part("bridge_12"); h.press("terminal"); h.press("terminal"); h.answer(0); ok(not f.stand_ok("12") and f.stands["12"].closed != "", "stand closed")
	f.break_part("wind_27R"); h.press("met"); var w := h.answers.map(func(a): return a.text).find("Which wind can I trust?"); h.answer(w); ok(h.said.contains("27R") and h.said.contains("27L"), "the weather office knows the right sensor: " + h.said)
	h.press("electric"); h.answer(0); ok(f.jobs.any(func(j): return j.kind == "repair"), "repair ordered")

## Every line in many situations: never more than three answers, never empty, no text too long for the little screen, and no answer breaks anything.
func _every_answer() -> void:
	var longest := ""; var said := ""; var n := 0
	for mood in 5:
		for line in AirportCommon.LINES:
			for i in 3:
				var h := fresh(); _mood(mood); h.lift(line); ok(h.answers.size() >= 1 and h.answers.size() <= 3, "%s in mood %d: %d answers" % [line, mood, h.answers.size()])
				if h.said.length() > said.length(): said = h.said
				for a in h.answers: if a.text.length() > longest.length(): longest = a.text
				if i < h.answers.size(): h.answer(i); n += 1; ok(h.said != "", "a reply"); if h.said.length() > said.length(): said = h.said
	ok(longest.length() <= 40, "too long for a button: " + longest); ok(said.length() <= 175, "too long to read: %s" % said); print("  %d answers tried. Longest: \"%s\" / \"%s\"" % [n, longest, said])

func _mood(m: int) -> void:
	match m:
		1: f.thunder = true; f.rain = 0.9; f.start_burst(Vector2(1500, -780)); run_for(200.0, 1.0)
		2: f.temp_c = -3.0; f.dew_c = -3.0; f.snow = 0.8; for i in 4: f.deice(i)
		3: f.rvr_ft = 700.0; f.vis_sm = 0.2; f.low_vis = true
		4:
			for x in ["loc_27R_1", "gp_27L_2", "reg_taxi/A", "wind_27L", "rvr_09L/27R_2", "pump_A", "feed_south", "truck_1", "belt_2", "bridge_12", "drain_09R/27L_1", "radar", "smr"]: f.break_part(x)
			f.drop_debris("09L/27R"); f.debris["09L/27R"].known = true; f.set_fuel_stop(true); f.start_drone(Vector2(-900, -500)); f.call_fire(2); f.order_job("inspect", "09L/27R"); f.order_job("repair", "", "wind_27L")
	run_for(130.0, 1.0)
