extends RefCounted
## The tower's machines as a player meets them: every switch position leads somewhere, every order can be finished, a message is true at the
## moment it appears, and what one trouble breaks is whole again before the next one. One part per bug that was found by playing.
var f := []
var s: TowerSystems
var w: TowerWorks
var b: Building
var toasts := []
var points := 0

func check(ok: bool, what: String) -> void: if not ok: f.append(what)
func go(seconds: float, step := 0.5) -> void:
	for i in int(ceil(seconds / step)): Sim.time += step; s._sim_t = Sim.time; s.advance(step)
func fresh(cfg := {}) -> void:
	var c := {"seed": 3, "hour": 14.0, "events": false, "dynamic_weather": false, "empty": true}; c.merge(cfg, true)
	Game.start_shift(c); Sim.running = false; w = s.works; b = s.b; toasts.clear(); points = 0; go(2.0)
func said(part: String) -> int: return toasts.filter(func(t): return part.to_lower() in t[0].to_lower()).size()
func words() -> String: return " | ".join(PackedStringArray(toasts.map(func(t): return t[0])))

var main: Node3D

func begin() -> void:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	main = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; s = main.mods["systems"]; Bus.toast.connect(func(x, k): toasts.append([x, k])); Bus.score_event.connect(func(e): points += int(e.points))
	for i in 5: await tree.process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
func finish() -> void:
	var tree: SceneTree = Engine.get_main_loop()
	main.process_mode = Node.PROCESS_MODE_INHERIT; Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame

func run() -> Array:
	await begin(); var tree: SceneTree = Engine.get_main_loop()
	var only: PackedStringArray = OS.get_environment("ONLY").split(",", false)
	for part in ["standby", "to_generator", "reset", "refuses", "breaker", "prevented", "colleagues", "told", "smoke", "leak", "dry_air", "sent", "airport", "next_shift", "sounds", "else", "sums", "words"]:
		if not only.is_empty() and not part in only: continue
		var was := f.size(); var t0 := Time.get_ticks_msec(); call("_" + part); print("  %-12s %s  %.1f s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was), (Time.get_ticks_msec() - t0) / 1000.0]); await tree.process_frame
	await finish(); return f

## Power cut and no generator: the main radio is dead, the standby one lives on the batteries, until those are empty too
func _standby() -> void:
	fresh({"hour": 1.0}); s.trouble.trigger("power_cut_gen_fails"); go(2.0); var m := b.ups_minutes(); go(18.0)
	check(not b.board.ESS and b.board.UPS, "standby: the test has no dead essential board"); check(not b.radio(&"TWR").ok, "main radio without electricity"); b.set_radio(&"TWR", "STANDBY"); go(1.0)
	check(b.radio(&"TWR").ok, "power cut without generator: the standby radio is dead too: %s" % b.radio(&"TWR").why); check(Radio.out_of_order(&"TWR") == "", "nobody hears the standby radio: " + Radio.out_of_order(&"TWR"))
	check(m > 24.0 and m < 32.0, "half an hour of batteries is %.1f minutes" % m); check(absf(b.load_kw.UPS - Building.CIRCUITS.keys().filter(b.live).filter(func(c): return Building.CIRCUITS[c][1] == "UPS" or c == "radio_stby").reduce(func(a, c): return a + b._draw(c), 0.0)) < 0.01, "the batteries do not feel the standby radio: %.2f kW" % b.load_kw.UPS)
	go(2.0); check(b.radio_sel[&"GND"] == "STANDBY" and b.radio(&"GND").ok, "a colleague sits at a dead radio"); check(said("standby") > 0, "nobody says that the standby radio works: " + words())
	b.set_breaker("radio_stby", false); go(0.5); check(not b.radio(&"TWR").ok, "its breaker does nothing"); b.set_breaker("radio_stby", true)
	b.ups_kwh = 0.0; go(1.0); check(not b.radio(&"TWR").ok, "empty batteries feed a radio")

## The messages for low voltage and for a hot transformer say: turn to Generator. Its key is on Auto, as it should be
func _to_generator() -> void:
	fresh(); b.set_transfer("GEN"); var dark := 0.0
	for i in 60: go(0.5); dark += 0.5 * float(not b.board.ESS)
	check(b.source() == "gen", "transfer switch on Generator, key on Auto: the essential board gets \"%s\", generator %s" % [b.source(), Building.Gen.keys()[b.gen]]); check(dark < 1.5, "the runway lights were off for %.0f s on the way to the generator" % dark)
	b.set_transfer("AUTO"); go(90.0); check(b.source() == "mains" and b.gen == Building.Gen.OFF, "back on Auto: %s, generator %s" % [b.source(), Building.Gen.keys()[b.gen]])
	b.set_transfer("GEN"); go(20.0); w.power.set_valve(1, false); b.fuel = 0.0; go(3.0); check(b.board.ESS, "the generator ran dry and the town was there, but the essential board stays dark")
	fresh(); s.trouble.trigger("brownout", {"seconds": 80.0, "volts": 315.0}); go(2.0); check(said("generator") > 0, "low voltage: no advice"); b.set_transfer("GEN"); go(20.0); check(points > 0, "low voltage: the advice was followed and nothing came of it")
	fresh(); s.trouble.trigger("transformer_hot"); go(3.0); w.quick("transformer_hot"); go(20.0); check(b.board.ESS, "hot transformer: the way round makes the airport dark")

## Reset with the key on Run: it says "may try again" and must do so. The same after an empty tank was filled
func _reset() -> void:
	fresh(); b.break_part("gen_start"); b.set_gen_mode("RUN"); go(5.0); check(b.gen == Building.Gen.FAILED, "reset: no failed start to try"); b.faults.erase("gen_start"); b.reset_gen(); go(15.0); check(b.gen == Building.Gen.RUN, "key on Run, Reset pressed: the generator is %s" % Building.Gen.keys()[b.gen])
	fresh(); b.faults["gen2_start"] = true; b.set_gen2_mode("RUN"); go(5.0); b.faults.erase("gen2_start"); b.reset_gen2(); go(15.0); check(b.gen2 == Building.Gen.RUN, "key on Run, Reset pressed: generator 2 is %s" % Building.Gen.keys()[b.gen2])
	fresh(); b.set_gen_mode("RUN"); go(12.0); w.power.set_valve(1, false); b.fuel = 0.0; go(2.0); check(b.gen != Building.Gen.RUN, "it runs without fuel"); b.fuel = 60.0; go(15.0); check(b.gen == Building.Gen.RUN, "key on Run and fuel is back: the generator is %s" % Building.Gen.keys()[b.gen])

## The fault that stops the first start is cured by Reset, whoever caused it, and never waits for the next power cut
func _refuses() -> void:
	fresh(); b.set_gen_mode("OFF"); s.trouble.trigger("power_cut_gen_fails", {"seconds": 30.0}); go(40.0); check(s.trouble.running.is_empty(), "a short cut never ends"); b.set_gen_mode("AUTO"); go(130.0)
	s.trouble.trigger("power_cut", {"seconds": 120.0}); go(20.0); check(b.gen == Building.Gen.RUN, "a plain power cut later: the generator is %s because of the last one" % Building.Gen.keys()[b.gen])
	fresh({"machine": {"worn": 1.0}, "faults": [{"at_s": 5.0, "lasts_s": 300.0, "mains_off_s": 300.0}]}); go(30.0); check(b.gen == Building.Gen.FAILED, "career cut with a worn generator: %s" % Building.Gen.keys()[b.gen]); b.reset_gen(); go(20.0); check(b.gen == Building.Gen.RUN, "career cut: Reset does not help, the generator is %s" % Building.Gen.keys()[b.gen])
	fresh(); s.trouble.trigger("power_cut_gen_fails", {"seconds": 400.0}); go(12.0); check(b.gen == Building.Gen.FAILED, "it should refuse the first time"); b.reset_gen(); go(20.0); check(b.gen == Building.Gen.RUN and points > 0, "Reset does not help")
	fresh(); b.set_transfer("MAINS"); toasts.clear(); s.trouble.trigger("power_cut", {"seconds": 200.0}); go(25.0); check(b.gen == Building.Gen.RUN and not b.board.ESS, "change-over on Mains: nothing to see here"); check(said("change-over") > 0 or said("transfer") > 0, "the generator runs, everything stays dark, and nobody says why: " + words())
	b.set_transfer("AUTO"); go(2.0); check(b.board.ESS, "back on Auto does not help")

## A breaker trips that is really on, and the warning tells the reason that is true
func _breaker() -> void:
	for n in 8:
		fresh({"seed": 40 + n}); for c in SystemTrouble.TRIPS: if c != "sockets": b.set_breaker(c, false)
		s.trouble.trigger("breaker_trips"); go(2.0); var x := s.trouble.get_running("breaker_trips")
		if not x.is_empty(): check(b.breakers[x.id] == "tripped", "\"%s\" is said to have tripped, but it is %s" % [x.id, b.breakers[x.id]])
	fresh(); b.set_knob("glass_heat", false); toasts.clear(); s.trouble.warn("breaker_trips", 30.0); go(1.0); var lie := said("too much is switched on"); check(lie == 0 or s.trouble._load() > 0.86, "load %.0f %% and the warning says too much is switched on" % (s.trouble._load() * 100.0))
	fresh(); s.trouble.trigger("server_hang", {"id": "surface"}); s.trouble.trigger("breaker_trips", {"id": "lamps"}); go(2.0); toasts.clear(); b.trip("beacon"); go(3.0); check(said("Beacon") > 0, "a second breaker trips and nobody says so: " + words())
	toasts.clear(); b.break_part("wx"); go(3.0); check(said("Weather server") > 0, "a second computer stops and nobody says so: " + words())

## Nobody is praised for preventing something when the electricity went away
func _prevented() -> void:
	fresh(); s.trouble.warn("cooling_fails", 60.0); go(5.0); b.set_gen_mode("OFF"); b.fail_mains(); go(5.0); check(points == 0, "a power cut is paid as a cooling failure that was prevented")
	fresh(); s.trouble.warn("server_hang", 60.0, {"id": "surface"}); go(5.0); b.set_gen_mode("OFF"); b.ups_kwh = 0.0; b.fail_mains(); go(3.0); check(points == 0, "dead racks are paid as a computer that was saved")

## Colleagues change their radio whatever the reason is that the main one is silent
func _colleagues() -> void:
	fresh(); w.radio.stuck.GND = true; go(12.0); check(b.radio_sel[&"GND"] == "STANDBY", "a stuck transmitter: the colleague at Ground stays on the dead radio")
	w.radio.stop_sending("GND"); go(45.0); check(b.radio_sel[&"GND"] == "MAIN", "the transmitter is back, the colleague stays on standby")
	fresh(); w.fibre.port = {"radar": 2, "radio": 1, "ils": 2, "wx": 2}; w.fibre.good[1] = false; w.fibre._mend[1] = 600.0; w.fibre.backup = "OFF"; go(12.0); check(b.radio_sel[&"APP"] == "STANDBY", "the line to the radio site is cut: the colleague at Approach stays on the dead radio")

## The messages name the right machine and the right place
func _told() -> void:
	fresh(); toasts.clear(); b.break_part("camera"); go(1.0); check(said("rack C") > 0 or said("camera recorder") == 0, "rack c without a capital letter: " + words()); check(said("server hall") > 0 or said("level 10") > 0, "rack C is not in the equipment room: " + words())
	fresh({"machine": {"generator": "none", "worn": 0.0}}); toasts.clear(); b.fail_mains(); go(3.0); check(said("key to RUN") == 0, "an airport without a generator is told to turn its key: " + words())
	fresh(); toasts.clear(); b.fuel = 0.0; b.fail_mains(); go(12.0); check(b.gen == Building.Gen.FAILED, "it starts without fuel"); check(said("empty") > 0, "the tank is empty and the advice is to press Reset: " + words())

## Rack C off: the fire has no food, so the gas stays where it is
func _smoke() -> void:
	for d in ["AUTO", "SHUT", "OPEN"]:
		fresh(); w.fire.set_dampers(d); s.trouble.trigger("hall_smoke"); go(20.0); b.set_breaker("rack_c", false); go(120.0)
		check(w.fire.gas == "ready", "rack C was off after 20 s, air flaps %s: the gas is %s" % [d, w.fire.gas]); check(points > 0, "hall smoke: nothing for a quick hand"); go(170.0); w.fire.reset(); b.set_breaker("rack_c", true); go(30.0); check(s.trouble.running.is_empty() and w.find("smoke").state == "ok", "hall smoke %s does not end: %s" % [d, w.find("smoke").text]); check(b.running("flow"), "the flow computer stays off")

func _leak() -> void:
	fresh(); s.trouble.trigger("water_leak"); go(30.0); var bar := w.water.bar; toasts.clear(); w.water.set_filling(true); go(60.0); check(said("as fast as you fill") == 1, "no word about the open pipe"); check(w.water.bar < bar + 0.1, "\"the water runs out as fast as you fill it\", but it rose from %.1f to %.1f bar" % [bar, w.water.bar])
	var x := s.trouble.get_running("water_leak"); w.water.set_branch(x.branch, false); go(60.0); check(s.trouble.running.is_empty(), "pipe closed, valve open: it does not end, %.1f bar" % w.water.bar)

## The other dryer is promised by itself after four minutes: in time, not five seconds after the radar has switched itself off
func _dry_air() -> void:
	fresh(); s.trouble.trigger("radar_air"); go(300.0); check(w.radar.dryers.works(), "the other dryer never starts"); check(s.startup.radar_trip == "", "the radar switched itself off although the other dryer takes over by itself")

## Whoever is sent does what is written on the line, and is not sent when nothing can be done
func _sent() -> void:
	fresh(); s.startup.bad_aerial = "ROOF" if s.startup.aerial == "MAST" else "MAST"; go(2.0); check(w.find("aerials").state == "warn", "a wet plug does not show"); go(s.trouble.send_technician("aerials", "Sam") + 3.0); check(w.find("aerials").state == "ok", "Sam says it is right, the line says: " + w.find("aerials").text)
	fresh(); w.masts._stick("27L"); go(2.0); var t := s.trouble.send_technician("masts", "Sam"); if t > 0.0: go(t + 3.0); check(w.find("masts").state == "ok", "Sam says it is right, the line says: " + w.find("masts").text)
	fresh(); w.fire.pump_ok = false; w.fire.bar = 3.0; go(2.0); go(s.trouble.send_technician("fire_pump", "Sam") + 3.0); check(w.find("fire_pump").state == "ok", "Sam says it is right, the line says: " + w.find("fire_pump").text)
	fresh(); w.power.line_ok.B = false; w.power._line_t.B = 500.0; go(2.0); check(not s.trouble.technician_can("lines"), "somebody can be sent although \"%s\"" % w.find("lines").todo)
	fresh(); b.fail_mains(); go(2.0); check(not s.trouble.technician_can("lines"), "somebody can be sent to light up the whole town: " + w.find("lines").todo)
	fresh(); s.trouble.trigger("pump_stops"); go(2.0); var x := s.trouble.get_running("pump_stops"); points = 0; w._tidy("chillers", "Sam"); go(3.0); check(points == 0, "Sam repaired pump %d on the way, and the player is paid" % x.n)
	fresh(); w.fire.gas = "empty"; go(2.0); check(not s.trouble.technician_can("smoke"), "somebody can be sent although \"%s\"" % w.find("smoke").todo)

## The line of the airport is not the town: other words, another switch, and the player can do something about it
func _airport() -> void:
	fresh(); var a := AirportSystems.it; if a == null or a.f == null: check(false, "no airport beside the tower"); return
	toasts.clear(); a.f.break_part("feed_" + a.f.grid); a.advance(2.0); go(3.0); check(not b.mains, "the airport is dark, the tower has mains"); var l := w.find("lines"); check("airport" in l.text.to_lower() and "airfield desk" in l.todo.to_lower(), "the line of the airport is down, the board says: %s %s" % [l.text, l.todo]); check(not s.trouble.technician_can("lines"), "somebody can be sent although the switch is at the airfield desk")
	a.f.set_grid("south" if a.f.grid == "north" else "north"); a.advance(2.0); go(3.0); check(b.mains and w.find("lines").state == "ok", "the airport has switched over, the board says: " + w.find("lines").text)

## A shift ends in the middle of everything: the crew before you left the next one in order
func _next_shift() -> void:
	fresh(); for k in ["power_cut_gen_fails", "line_fails", "water_leak", "hall_smoke", "fibre_cut", "tx_stuck", "radar_motor", "card_fails", "door_open"]: s.trouble.trigger(k)
	b.set_transfer("MAINS"); b.set_radio(&"TWR", "STANDBY"); b.set_breaker("cooling", false); go(30.0); fresh({"seed": 4}); toasts.clear(); go(60.0)
	check(s.trouble.running.is_empty() and b.alarms.is_empty() and toasts.is_empty(), "the next shift begins with %s, alarms %s, messages %s" % [s.trouble.running.map(func(x): return x.kind), b.alarms.keys(), words()]); check(b.board.ESS and b.radio_sel[&"TWR"] == "MAIN" and b.transfer == "AUTO" and b.outages.is_empty() and b.blocked.is_empty() and b.links.values().all(func(v): return v), "switches of the last shift")
	for l in w.status(): check(l.state == "ok", "the next shift: %s is %s, %s" % [l.name, l.state, l.text])

## What runs can be heard: with a loudspeaker the computers and the generator hum, upstairs and in the machine rooms
func _sounds() -> void:
	fresh(); var was: bool = Audio.live; Audio.live = true; var x := SysSounds.new(); x.setup(s); s.add_child(x); x.reset(); x.tick(0.1); check(x.level("rack") > 0.5 and x._players.rack.playing and x._players.rack.volume_db > -30.0, "the computers run and cannot be heard"); b.set_gen_mode("RUN"); go(20.0); x.refresh()
	for i in 40: x.tick(0.1)
	check(x._players.generator.playing and x._players.generator.volume_db > -30.0, "the generator runs and cannot be heard"); s.remove_child(x); x.free(); Audio.live = was

## "if a: x; if b: y" and "else:" in the next line: the else belongs to b. The questions of the teams, the end of a landing stop and every humming machine were lost that way
func _else() -> void:
	var words := RegEx.create_from_string("\"(\\\\.|[^\"\\\\])*\""); var two := RegEx.create_from_string("^(if|elif|else|for|while)\\b.*[:;]\\s*if\\b[^;]*:"); var dirs := ["res://systems", "res://field", "res://guide"]
	while not dirs.is_empty():
		var d: String = dirs.pop_back()
		for q in DirAccess.get_directories_at(d): dirs.append(d.path_join(q))
		for q in DirAccess.get_files_at(d):
			if not q.ends_with(".gd"): continue
			var last := ""; var n := 0
			for l in FileAccess.get_file_as_string(d.path_join(q)).split("\n"):
				n += 1; var c := words.sub(l, "0", true).get_slice("#", 0).rstrip(" \t"); if c == "": continue
				var t := c.strip_edges(); check(not (t.begins_with("else:") or t.begins_with("elif ")) or c.length() - t.length() != last.length() - last.strip_edges().length() or two.search(last.strip_edges()) == null, "%s line %d: this else belongs to the second if of the line above" % [q, n]); last = c

## Every kilowatt is counted once, tanks lose what the needle says
func _sums() -> void:
	fresh({"hour": 12.0}); b.solar_kw = 12.0; b.set_gen_mode("RUN"); go(12.0); b.set_transfer("GEN"); go(5.0); var need: float = b.load_kw.MAIN + b.load_kw.ESS; var got := b.mains_kw() + b.gen_kw() + b.solar_used()
	check(absf(need - got) < 0.2, "town and generator together: %.1f kW are used, %.1f kW come from somewhere (town %.1f, generator %.1f, roof %.1f)" % [need, got, b.mains_kw(), b.gen_kw(), b.solar_used()])
	b.set_transfer("AUTO"); b.set_gen_mode("AUTO"); go(80.0); need = b.load_kw.MAIN; got = b.mains_kw() + b.solar_used(); check(absf(need - got) < 0.2, "on the town: %.1f kW used, %.1f kW delivered" % [need, got])
	b.fail_mains(); go(30.0); need = b.load_kw.ESS; got = b.gen_kw() + b.solar_used(); check(absf(need - got) < 0.2, "on the generator: %.1f kW used, %.1f kW delivered" % [need, got])
	var fuel := b.fuel + w.power.store; var rate := Building.FUEL_LPH * (0.3 + 0.7 * b.gen_kw() / Building.GEN_LIMIT); go(600.0); check(absf(fuel - b.fuel - w.power.store - rate / 6.0) < 0.3, "ten minutes of generator: %.2f litres are gone, %.2f should be" % [fuel - b.fuel - w.power.store, rate / 6.0])
	fresh({"hour": 1.0}); b.set_gen_mode("OFF"); b.fail_mains(); go(5.0); var m := b.ups_minutes(); go(300.0); check(absf(m - b.ups_minutes() - 5.0) < 0.3, "five minutes on batteries take %.1f minutes off the display" % (m - b.ups_minutes()))

## Lines that say something else than the machine does
func _words() -> void:
	fresh(); w.power.pumps.well[1] = false; w.power.pumps.set_pick("2"); go(2.0); var l := w.find("fuel_store"); check("1" in l.text and "stopped" in l.text, "fuel pump 1 has stopped, the line says: %s %s" % [l.text, l.todo])
	fresh(); b.set_main_breaker(false); go(2.0); l = w.find("supply"); check("runway" in l.cost.to_lower() or "essential" in l.cost.to_lower(), "main breaker open, runway lights dark, the line says: " + l.cost); b.set_main_breaker(true)
	fresh(); w.doors.open.hall = 1.2; w.fire.gas = "count"; w.fire.count = 0.9; for x in [w.doors.door_words("hall"), w.fire.gas_words()]: check("1 second" in x and not "1 seconds" in x, "one second: " + x)
	fresh(); s.startup._trip("Test."); go(2.0); l = w.find("radar_station"); check("on air" in l.todo.to_lower(), "the switch has no position Transmit: " + l.todo)
	fresh(); b.set_knob("cooling_on", false); go(2.0); l = w.find("cooling_unit"); check("46" in l.cost, "computers stop at 46 degrees, the line says: " + l.cost)
	for k in SystemTrouble.KINDS:
		fresh(); s.trouble.trigger(k); go(1.0)
		for i in 40:
			go(4.0, 1.0)
			for q in w.status(): for t in [q.text, q.cost, q.todo]: if RegEx.create_from_string("\\b1 (more )?(minutes|degrees|seconds|litres)").search(t) != null: check(false, "%s: \"%s\"" % [k, t])
