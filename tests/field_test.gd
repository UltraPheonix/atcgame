extends RefCounted
## The airport's own systems: weather on the runway, teams, landing aids, fire cover, fuel, birds, power.
func run() -> Array:
	var f := []
	var ok := func(c: bool, t: String): if not c: f.append(t)
	var box := [AirportField.new(1, ["12", "14"])]; var a: AirportField = box[0]
	var go := func(s: float):
		for i in int(s): box[0].step(1.0)
	var said := []; var hear := func(w, t, _u): said.append("%s: %s" % [w, t])
	a.line.connect(hear)
	go.call(600.0)
	ok.call(a.faults.is_empty() and a.worst("09R/27L") == 6 and a.approach("27R").kind == "CAT I", "a healthy airport is not healthy: %s %s" % [a.approach("27R"), a.alarms.keys()])
	ok.call(a.overview().all(func(o): return o.state == "good") or a.bird_level > 0.1, "overview: %s" % [a.overview()])
	# ---- rain
	a.rain = 0.55; go.call(900.0); ok.call(a.worst("09R/27L") == 5, "ordinary rain should be code 5: %s" % [a.surface["09R/27L"]])
	a.break_part("drain_09R/27L_1"); a.rain = 1.0; go.call(1200.0); ok.call(a.code("09R/27L", 1) == 2 and a.code("09R/27L", 0) == 5, "a blocked drain should flood one third: %s" % [a.surface["09R/27L"]])
	ok.call(a.report_wrong("09R/27L") and a.alarms.has("grip_09R/27L"), "nobody notices standing water")
	# ---- a team asks before it enters, reports, and its report is what crews are told
	var before: Array = a.told_codes("27L"); ok.call(before.min() == 6, "crews know too early"); said.clear()
	var j: Dictionary = a.order_job("inspect", "09R/27L"); ok.call(j.ok, j.text); go.call(120.0)
	ok.call(a.asking("09R/27L").size() == 1 and a.on_runway("09R/27L").is_empty(), "the car did not wait: %s" % [a.jobs]); go.call(600.0); ok.call(a.on_runway("09R/27L").is_empty(), "the car entered without permission")
	ok.call(a.permit(j.id), "permit refused"); go.call(5.0); ok.call(a.on_runway("09R/27L").size() == 1, "not on the runway"); go.call(240.0); ok.call(a.on_runway("09R/27L").is_empty() and a.jobs.is_empty(), "the car never left: %s" % [a.jobs])
	ok.call(a.told_codes("27L")[1] == 2, "the report is wrong: %s" % [a.told_codes("27L")]); ok.call(a.braking_words("27L") == "Runway 27L, condition codes 5, 2, 5, braking action medium to poor", a.braking_words("27L")); ok.call(said.size() >= 5, "too quiet: %s" % [said])
	ok.call(a.order_job("repair", "", "drain_09R/27L_1").ok, "cannot repair the drain"); a.rain = 0.3; go.call(1200.0); ok.call(a.code("09R/27L", 1) == 5 and a.faults.is_empty(), "drain still blocked: %s" % [a.surface["09R/27L"][1]])
	a.rain = 0.0; go.call(3600.0); ok.call(a.worst("09R/27L") == 6, "runway never dries: %s" % [a.surface["09R/27L"][1]])
	# ---- snow and ice
	a = AirportField.new(2); box[0] = a; a.temp_c = -3.0; a.dew_c = -4.0; a.snow = 0.7
	for p in a.surface: for s in a.surface[p]: s.temp = -3.0
	var t := 0
	while a.worst("09L/27R") > 3 and t < 7200: a.step(1.0); t += 1
	ok.call(t > 300 and t < 1200, "snow needs %d s to matter" % t); ok.call(a.needs_deicing(), "wings do not need de-icing in snow"); go.call(900.0)
	j = a.order_job("plough", "09L/27R"); go.call(100.0); a.permit(j.id); go.call(500.0); ok.call(a.worst("09L/27R") == 5 and a.worst("09R/27L") == 3, "ploughing: %s, other runway %d" % [a.surface["09L/27R"], a.worst("09R/27L")])
	a.snow = 0.0; a.rain = 0.4; go.call(500.0); ok.call(a.worst("09R/27L") <= 1, "freezing rain leaves no ice: %s" % [a.surface["09R/27L"]]); ok.call(not a.usable("27L").ok or a.worst("09R/27L") == 1, "nil braking is still usable")
	a.rain = 0.0; j = a.order_job("plough", "09R/27L"); go.call(100.0); a.permit(j.id); go.call(500.0); ok.call(a.worst("09R/27L") <= 1, "a plough alone removes ice"); j = a.order_job("deice", "09R/27L"); go.call(100.0); a.permit(j.id); go.call(900.0); ok.call(a.worst("09R/27L") >= 5, "de-icing does not help: %s" % [a.surface["09R/27L"]])
	# a team called off half way leaves the rest
	a = AirportField.new(6); box[0] = a; a.temp_c = -3.0; a.snow = 0.9
	for p in a.surface: for s in a.surface[p]: s.temp = -3.0
	go.call(1500.0); j = a.order_job("plough", "09L/27R"); go.call(100.0); a.permit(j.id); go.call(170.0); a.recall(j.id); go.call(70.0); ok.call(a.on_runway("09L/27R").is_empty() and a.code("09L/27R", 2) < a.code("09L/27R", 0), "recall: %s" % [[a.code("09L/27R", 0), a.code("09L/27R", 1), a.code("09L/27R", 2)]])
	# ---- wings
	a = AirportField.new(7); box[0] = a; a.temp_c = -3.0; a.snow = 0.9
	a.deice(7); a.deice(8); a.deice(9); go.call(240.0); ok.call(a.treated.has(7) and a.treated.has(8) and not a.treated.has(9), "two trucks, three aircraft: %s" % [a.treated]); go.call(3000.0); ok.call(not a.treated.has(7), "the fluid lasts for ever in snow")
	# ---- landing aids
	a = AirportField.new(3); box[0] = a; go.call(5.0); ok.call(a.ils_ok("27R") and not a.ils_ok("09L"), "ILS at the start")
	a.break_part("gp_27R_1"); ok.call(a.approach("27R").kind == "LOC", "no glide path should mean LOC"); a.swap_transmitter("27R"); go.call(3.0); ok.call(not a.ils_ok("27R"), "the second transmitter needs a moment"); go.call(10.0); ok.call(a.approach("27R").kind == "CAT I" and "Second transmitter" in a.approach("27R").missing, "swap: %s" % a.approach("27R"))
	a.fix_part("gp_27R_1"); a.set_low_vis(true); ok.call(a.approach("27R").kind == "CAT III", "fog operations: %s" % a.approach("27R")); a.rvr_ft = 900.0; a.ceiling_ft = 100.0; a.vis_sm = 0.2; go.call(2.0); ok.call(a.usable("27R").ok, "CAT III lands in fog: %s" % a.usable("27R")); a.set_low_vis(false); ok.call(not a.usable("27R").ok, "CAT I must not land in 900 ft")
	a.active = {"arr": ["09L"], "dep": ["09R"]}; go.call(3.0); ok.call(not a.ils_ok("27R") and not a.ils_ok("09L"), "both ends of a runway transmit"); go.call(25.0); ok.call(a.ils_ok("09L"), "ILS does not follow the runway")
	# ---- lights
	a.break_part("reg_09L/27R/A"); ok.call(absf(a.light("09L/27R") - 0.5 * a.lamps["09L/27R"]) < 0.01, "half the lamps: %.2f" % a.light("09L/27R")); ok.call("half A" in a.fault_text("reg_09L/27R/A") and "09L/27R" in a.fault_text("reg_09L/27R/A"), a.fault_text("reg_09L/27R/A"))
	# ---- power
	a.break_part("feed_north"); ok.call(a.light("taxi") == 0.0 and not a.ils_ok("09L") and a.fuel_flow() == 0.0, "the airport works without electricity"); a.set_grid("south"); ok.call(a.light("taxi") > 0.9, "the south line does not help")
	# ---- fire cover
	ok.call(a.fire_category() == 9 and AirportField.category_needed(37.6) == 6 and AirportField.category_needed(76.3) == 10 and a.fire_cover_ok(76.3), "fire categories"); a.call_fire(2); ok.call(a.fire_category() == 5 and not a.fire_cover_ok(62.8) and a.fire_cover_ok(37.6), "two engines out: %d" % a.fire_category())
	a.fire_return(9000.0); go.call(120.0); ok.call(a.fire_category() == 5, "tanks fill in no time"); go.call(300.0); ok.call(a.fire_category() == 9, "engines never return: %s" % [a.trucks])
	# ---- wind shear
	a = AirportField.new(4); box[0] = a; a.wind_kt = 10.0; go.call(5.0); ok.call(a.shear_words("27L") == "", "shear on a calm day"); a.start_burst(Vector2(1500.0, -400.0), 35.0); go.call(120.0); ok.call(a.shear("27L") < -20.0, "a microburst on the threshold is not felt: %.0f" % a.shear("27L")); ok.call(a.alarms.has("shear") or not "27L" in a.active.dep, "no shear alarm"); go.call(400.0); ok.call(a.burst.is_empty(), "the burst never ends")
	# ---- birds
	a = AirportField.new(5); box[0] = a; a.hour = 6.2; a.bird_level = 0.9; go.call(1500.0); var r: float = maxf(a.strike_risk("09R/27L"), a.strike_risk("09L/27R")); ok.call(a.flocks.size() >= 2, "no birds at dawn")
	var p: String = "09R/27L" if a.strike_risk("09R/27L") >= r else "09L/27R"; j = a.order_job("birds", p); go.call(60.0); a.permit(j.id); go.call(300.0); ok.call(a.strike_risk(p) < maxf(0.02, r * 0.6) , "patrol: %.2f to %.2f" % [r, a.strike_risk(p)])
	# ---- debris, queue, every fault can be named and repaired
	a.drop_debris(p); j = a.order_job("inspect", p); go.call(60.0); a.permit(j.id); go.call(240.0); ok.call(not a.debris.has(p), "the inspection missed the debris")
	for id in ["loc_27R_1", "gp_27L_2", "reg_taxi/A", "reg_als_27R/B", "wind_27L", "rvr_09L/27R_2", "pump_A", "feed_south", "truck_1", "belt_2", "bridge_12", "drain_09L/27R_0", "bar_A1", "radar", "smr"]:
		ok.call(a.break_part(id), "cannot break %s" % id); ok.call(a.fault_text(id) != "" and not "%s" in a.fault_text(id) and not "%s" in a.fault_help(id), "%s: %s / %s" % [id, a.fault_text(id), a.fault_help(id)]); ok.call(a.order_job("repair", "", id).ok, "nobody repairs %s" % id)
	ok.call(a.jobs.size() == 15, "queue: %d" % a.jobs.size()); go.call(12000.0); ok.call(a.faults.is_empty(), "left broken: %s" % [a.faults.keys()])
	var t0 := Time.get_ticks_usec(); go.call(1000.0); var us := (Time.get_ticks_usec() - t0) / 1000.0; ok.call(us < 1500.0, "one step costs %.0f us" % us); print("field step %.0f us" % us)
	return f
