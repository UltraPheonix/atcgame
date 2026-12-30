class_name HouseMachines
extends MachinePart
## The machines that have been here longer: supply, generators, battery cabinets, computers, cooling unit, radio sets, radar station. Their
## simulation is systems/building.gd and systems/startup/startup.gd; this only puts them into the same list as the new ones. They light the alarm
## windows by themselves, so nothing here does it a second time.

const ROOM := "Equipment room"

func gen2_word() -> String:
	return "red blink" if b.gen2 == Building.Gen.FAILED else ("green" if Building.turning(b.gen2) else ("off" if b.gen2_mode == "OFF" else "white"))

func status() -> Array:
	var o := []; var g := Building.Gen; var st := w.st
	var src := b.source()
	if b.mains and b.board.MAIN: o.append(line("supply", "Electricity", "11", ROOM, "ok", "%d volts from the town, %.0f of %.0f kilowatts in use." % [roundi(b.supply_volts()), b.mains_kw(), Building.MAINS_LIMIT]))
	elif b.mains: o.append(line("supply", "Electricity", "11", ROOM, "warn", "The town delivers, but the main breaker is open.", "The everyday board is dark%s." % ("" if b.board.ESS else ", and the essential one too: runway lights, main radios, cooling"), "Close the main breaker, equipment room.", false))
	else: o.append(line("supply", "Electricity", "11", ROOM, "warn" if b.board.ESS else "fault", "No electricity from outside. %s." % {"gen": "Generator 1 carries the tower", "gen2": "Generator 2 carries what is necessary"}.get(src, "Only the batteries are left: %s" % many(roundi(b.ups_minutes()), "minute")),
		"Lift, window heating and the everyday lights are off.", "Nothing to do while a generator runs. Watch its fuel." if b.board.ESS else "Turn the change-over switch to Auto, equipment room." if b.transfer == "MAINS" and (Building.turning(b.gen) or Building.turning(b.gen2)) else "Start a generator: Reset or RUN, equipment room or power board 2.", false))
	for n in [1, 2]:
		var s: int = b.gen if n == 1 else b.gen2; var fuel: float = (b.fuel / Building.TANK_L if n == 1 else b.fuel2 / Building.TANK2_L); var mode: String = b.gen_mode if n == 1 else b.gen2_mode
		var id := "gen%d" % n; var nm := "Generator %d" % n; var lv := "11" if n == 1 else "B"; var rm := ROOM if n == 1 else "Plant hall"
		if n == 1 and w.no_generator: continue
		if s == g.FAILED: o.append(line(id, nm, lv, rm, "fault", "It did not start.", "Only the batteries are left in a power cut." if b.mains else "The tower lives on batteries.", "Press Reset on its panel, %s." % ("equipment room" if n == 1 else "plant hall, or on power board 2"), false))
		elif mode == "OFF" and n == 1: o.append(line(id, nm, lv, rm, "warn", "Its key is on OFF.", "It will not start in a power cut.", "Turn the key to AUTO, equipment room.", false))
		else: o.append(line(id, nm, lv, rm, "ok", "%s, fuel %d %%." % [["Ready", "Cranking", "Warming up", "Running", "Cooling down", ""][s] if mode != "OFF" else "Switched off", roundi(fuel * 100.0)]))
	o.append(line("ups", "Battery cabinets", "11", ROOM, "warn" if b.on_battery() else ("ok" if b.ups_on else "off"), "%s: %d %%, %s." % ["In use" if b.on_battery() else "Full" if b.ups_share() > 0.97 else "Charging", roundi(b.ups_share() * 100.0), many(roundi(minf(b.ups_minutes(), 99.0)), "minute")], "They run empty." if b.on_battery() else "", "Bring the generator or the town back." if b.on_battery() else "", false))
	var dead := Building.SERVERS.keys().filter(func(s): return b.servers[s].state in [Building.Srv.FAULT, Building.Srv.HOT])
	if dead.is_empty(): o.append(line("computers", "Computers", "11", ROOM, "ok" if b.live("rack_a") and b.live("rack_b") else "off", "%d of %d are running." % [Building.SERVERS.keys().filter(func(s): return b.running(s)).size(), Building.SERVERS.size()]))
	else:
		var s: String = dead[0]; var far: bool = Building.SERVERS[s][1] == "rack_c"; var alone := b.server_for(Building.job_of(s)) == ""
		o.append(line("computers", "Computers", "10" if far else "11", "Server hall" if far else ROOM, "fault" if alone else "warn", "%s %s." % [Building.SERVERS[s][0], "has stopped" if b.servers[s].state == Building.Srv.FAULT else "switched itself off, it is too hot"], ("You lose: %s." % Building.JOB_LOSS.get(Building.job_of(s), "its screens")) if alone else "Its partner does the work alone.",
			"Type \"restart %s\" on the Systems desk, or hold its button on the rack." % s.replace("_", " ") if b.servers[s].state == Building.Srv.FAULT else "Get the cooling going first.", false))
	var hot := b.rack_temp > 32.0
	if b.faults.has("cooling") or b.knobs.get("cooling_on", true) == false: o.append(line("cooling_unit", "Cooling unit", "11", ROOM, "fault", "It stands still, the racks have %d degrees." % roundi(b.rack_temp), "The computers switch themselves off at 46 degrees.", "Press Reset on the unit, or switch it off and on, equipment room.", false))
	else: o.append(line("cooling_unit", "Cooling unit", "11", ROOM, "warn" if hot else ("ok" if b.live("cooling") else "off"), "The racks have %d degrees." % roundi(b.rack_temp), "Too warm for the computers." if hot else "", "Look at chillers and cooling water, plant hall." if hot else "", false))
	var trip := b.breakers.keys().filter(func(c): return b.breakers[c] == "tripped")
	if trip.is_empty(): o.append(line("breakers", "Breakers", "11", ROOM, "ok", "None has tripped."))
	else: o.append(line("breakers", "Breakers", "11", ROOM, "warn", "\"%s\" has tripped." % Building.CIRCUITS[trip[0]][0], "It is without electricity.", "Push it off, then on, equipment room.", false))
	var why := ""
	for p in Airport.POSITIONS: if not b.radio(p).ok and why == "": why = b.radio(p).why
	o.append(line("radio_sets", "Radio sets", "11", ROOM, "ok" if why == "" else "fault", "Every desk can talk." if why == "" else "A desk cannot talk. %s." % why, "" if why == "" else "Pilots get no answer.", "" if why == "" else "Turn the switch of that desk to the other radio.", false))
	if st != null:
		if st.radar_trip != "": o.append(line("radar_station", "Radar station", "11", "Radar room", "fault", st.radar_trip, "Approach has no radar picture.", "Press Reset on the station console, then turn \"Transmitter\" to On air.", false))
		else: o.append(line("radar_station", "Radar station", "11", "Radar room", "ok" if st.radar_ok() else ("off" if st.quiet() else "warn"), "It sends with %.0f kilovolts." % st.kv if st.radar_ok() else "The radar does not send.", "", "", false))
	return o
