extends RefCounted
## The machine rooms without their rooms: every trouble starts, shows itself in plain words, lights a window, can be worked round from upstairs,
## can be repaired by hand, ends by itself when nobody cares, and leaves nothing behind. Four quiet hours stay quiet, four bad hours stay playable.
var f := []
var s: TowerSystems
var w: TowerWorks
var toasts := []
var points := 0

func check(ok: bool, what: String) -> void: if not ok: f.append(what)
func go(seconds: float, step := 0.5) -> void:
	var n := int(ceil(seconds / step))
	for i in n: Sim.time += step; s._sim_t = Sim.time; s.advance(step)
func fresh(cfg := {}) -> void:
	var c := {"seed": 3, "hour": 14.0, "events": false, "dynamic_weather": false, "empty": true}; c.merge(cfg, true)
	Game.start_shift(c); Sim.running = false; w = s.works; toasts.clear(); points = 0; go(2.0)
func until(cond: Callable, most := 60.0) -> float:
	var t := 0.0
	while t < most and not cond.call(): go(0.5); t += 0.5
	return t
func shows(id: String) -> String: s.screens.refresh(); return s.startup.screen(id, s.b.screen(id)).state

## The proper repair, only with what a hand in the room can do
func by_hand(k: String, x: Dictionary) -> void:
	match k:
		"line_fails": w.power.reset_change(); w.power.set_pick("B" if x.line == "A" else "A")
		"transformer_hot": w.power.reset_fan(); s.b.set_transfer("AUTO")
		"fuel_pump": w.power.set_valve(1, false); go(1.0); w.power.set_valve(1, true); w.power.reset_pump(x.pump)
		"battery_string": w.take("battery"); w.power.set_string(x.n, false); w.power.swap_battery(x.n); w.power.set_string(x.n, true)
		"pump_stops": w.water.reset("pump", x.n)
		"chiller_trips": w.water.reset("chiller", x.n)
		"water_leak": w.water.set_branch(x.branch, false); w.water.set_filling(true)
		"water_air": w.water.set_bleeding(true)
		"water_filter": w.water.set_bypass(true); w.water.clean_filter(); w.water.set_bypass(false)
		"fibre_cut": for p in x.sites: w.fibre.move_plug(p)
		"card_fails": w.take("card"); w.cards.touch(x.card)
		"tx_stuck": w.radio.stop_sending(x.pos)
		"aerial_wet": w.radio.blow()
		"radar_motor": w.radar.reset("motor", x.n)
		"radar_channel": w.radar.reset("channel", x.n)
		"radar_air": w.radar.set_refill(true); w.radar.reset("dryer", x.n)
		"radar_ice": w.radar.set_heat("ON")
		"hall_smoke": s.b.set_breaker("rack_c", false); go(70.0); w.fire.reset(); s.b.set_breaker("rack_c", true)
		"hose_pressure": w.fire.reset_pump(); w.fire.run_pump()
		"door_open": w.doors.lock(x.door)
		"camera_dirty": w.doors.wash(x.cam)
		"mast_stuck": w.masts.free_mast(x.end)
		"cloud_dirty": w.masts.wash()

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; s = main.mods["systems"]; Bus.toast.connect(func(x, k): toasts.append([x, k])); Bus.score_event.connect(func(e): points += int(e.points))
	for i in 5: await tree.process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var only: PackedStringArray = OS.get_environment("ONLY").split(",", false)
	for part in ["book", "well", "each", "effects", "people", "typed", "together", "four_hours", "bad_hours", "cold"]:
		if not only.is_empty() and not part in only: continue
		var was := f.size(); var t0 := Time.get_ticks_msec(); call("_" + part); print("  %-10s %s  %.1f s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was), (Time.get_ticks_msec() - t0) / 1000.0]); await tree.process_frame
	main.process_mode = Node.PROCESS_MODE_INHERIT; Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame
	return f

func mine() -> Array: return SystemTrouble.KINDS.keys().filter(func(k): return SystemTrouble.KINDS[k].has("part"))

func _book() -> void:
	for k in SystemTrouble.KINDS:
		check(MachineBook.INFO.has(k), k + " is not in the book"); if not MachineBook.INFO.has(k): continue
		for key in ["level", "room", "notice", "cost", "around", "repair", "alone"]: check(str(MachineBook.INFO[k].get(key, "")) != "", "%s: the book says nothing about %s" % [k, key])
		check(TowerWorks.SPEAKS.has(k), k + " has no status line")
	for k in MachineBook.INFO: check(SystemTrouble.KINDS.has(k), "the book knows a trouble that does not exist: " + k)

func _well() -> void:
	fresh(); var ids := {}
	for l in w.status():
		check(not ids.has(l.id), "two lines are called " + l.id); ids[l.id] = true
		check(l.state == "ok", "%s is %s at the start: %s" % [l.id, l.state, l.text]); check(l.text != "" and l.level != "" and l.room != "" and l.name != "", "empty words in " + l.id)
	check(s.b.alarms.is_empty(), "alarms at the start %s" % s.b.alarms); check(w.worst().is_empty(), "a healthy tower has a worst line"); print("    load %.0f %%, oil %.0f, racks %.0f C, %d machines" % [w.power.load_share() * 100.0, w.power.oil, s.b.rack_temp, ids.size()])

func _each() -> void:
	for k in mine():
		var info: Dictionary = SystemTrouble.KINDS[k]
		# the way round, then the repair
		fresh(); check(s.trouble.trigger(k), "cannot start " + k); var x: Dictionary = s.trouble.get_running(k); if x.is_empty(): f.append(k + " does not run"); continue
		go(4.0); var l := w.find(TowerWorks.SPEAKS[k])
		check(l.state in ["warn", "fault"], "%s does not show: %s" % [k, l]); check(l.kind == k, "%s: the line belongs to \"%s\"" % [k, l.kind]); check(l.cost != "" and l.todo != "", k + ": no cost or no advice"); check(l.level == MachineBook.INFO[k].level or k == "door_open", "%s: the line says level %s, the book %s" % [k, l.level, MachineBook.INFO[k].level])
		check(l.alarm or k == "mast_stuck", k + " raises no alarm")
		check(x.solved == false, k + " counts as solved without anybody"); check(toasts.any(func(t): return t[1] == "warn") or k == "mast_stuck", k + ": nobody is told"); check(w.trouble_on(k), k + " is not active")
		w.quick(k); var t := until(func(): return x.solved, 40.0); check(x.solved, k + ": the way round does not help"); check(points > 0, k + ": no points for the way round")
		var p := points; if not s.trouble.running.has(x): check(k == "camera_dirty", k + ": the way round is already the repair"); print("    %-16s round in %4.1f s, that ends it" % [k, t]); continue
		by_hand(k, x); var t2 := until(func(): return not s.trouble.running.has(x), 120.0); check(not s.trouble.running.has(x), "%s: the repair does not help: %s" % [k, w.find(TowerWorks.SPEAKS[k]).text]); check(points > p, k + ": no points for the repair")
		go(200.0); check(w.find(TowerWorks.SPEAKS[k]).state == "ok" or w.find(TowerWorks.SPEAKS[k]).alarm == false, "%s: after the repair %s" % [k, w.find(TowerWorks.SPEAKS[k])]); check(s.b.alarms.is_empty(), "%s: alarms after the repair: %s" % [k, s.b.alarms.keys()])
		print("    %-16s round in %4.1f s, repaired in %5.1f s, %d points" % [k, t, t2, points])
		# the repair alone is enough
		fresh(); s.trouble.trigger(k); x = s.trouble.get_running(k); go(4.0); by_hand(k, x); until(func(): return not s.trouble.running.has(x), 150.0); check(not s.trouble.running.has(x), k + ": the repair alone does not end it")
		# nobody cares
		fresh(); s.trouble.trigger(k); go(info.help + 20.0); check(s.trouble.get_running(k).is_empty(), k + " never ends"); check(points <= 0, "%s: %d points for doing nothing" % [k, points]); go(300.0); check(s.b.alarms.is_empty(), "%s leaves alarms: %s" % [k, s.b.alarms.keys()])
		for l2 in w.status(): check(l2.state == "ok" or not l2.alarm, "%s leaves %s: %s" % [k, l2.id, l2.text])
		# the warning can be used
		if info.warn != "":
			fresh(); s.trouble.warn(k, 60.0); go(5.0); w.active[k] = s.trouble.get_running(k); w.quick(k); go(5.0); check(s.trouble.get_running(k).is_empty() and points > 0, k + " cannot be prevented"); check(s.trouble.history.back().how == "prevented", k + " was not prevented")

## What a trouble does somewhere else in the game
func _effects() -> void:
	fresh(); w.fibre.port = {"radar": 1, "radio": 1, "ils": 2, "wx": 2}; w.fibre.good[1] = false; w.fibre._mend[1] = 600.0; go(3.0)
	check(shows("radar_app") == "no_signal", "cable cut: the approach radar still shows a picture"); check(not s.b.radio(&"TWR").ok, "cable cut: the main radio still works"); check(shows("weather_twr") != "no_signal", "the other cable carries the weather")
	w.fibre.set_backup("radar"); go(2.0); check(shows("radar_app") == "ok", "the radio link does not bring the radar back")
	w.fibre.good = {1: true, 2: false}; w.fibre._mend[2] = 600.0; w.fibre.set_backup("OFF"); go(3.0)
	if Game.field != null: check(not Game.field.ils_ok("27R") or not Game.field.ils["27R"].on, "cable cut: the landing beam still counts")
	fresh(); s.trouble.trigger("radar_motor"); go(25.0); check(not s.startup.radar_ok() and shows("radar_app") != "ok", "motor failed: the radar still turns")
	fresh(); s.trouble.trigger("radar_channel"); go(25.0); check(shows("radar_app") != "ok", "weak channel: the radar still shows everything")
	fresh(); s.trouble.trigger("radar_air"); go(255.0); check(s.startup.radar_trip != "" or w.radar.air < 0.14, "damp air never matters: %.2f" % w.radar.air)
	fresh(); s.trouble.trigger("card_fails", {"card": "flight_1"}); go(1.0); var before := s.b.network_ms(); go(CardRacks.LASTS + 10.0); check(s.b.server_for("flight") == "" and shows("strips_twr") != "ok", "both cards broken: the strips still work"); check(before > 20.0, "one card: the network is as fast as ever")
	fresh(); s.trouble.trigger("hall_smoke"); go(75.0); check(w.fire.gas == "out" and not s.b.running("flow"), "the gas did not come"); go(150.0); check(s.b.running("flow"), "flow desk stays dark after the gas")
	fresh(); s.trouble.trigger("water_leak"); go(230.0); var hot := s.b.rack_temp; check(hot > 26.0, "a leak never gets warm: %.1f" % hot); w.water.set_fresh(true); go(240.0); check(s.b.rack_temp < 36.0, "outside air does not help: %.1f" % s.b.rack_temp)
	fresh(); s.b.outside_temp = 32.0; s.trouble.trigger("transformer_hot"); go(520.0); print("    transformer without fan after 9 minutes: %.0f degrees at %.0f %% load" % [w.power.oil, w.power.load_share() * 100.0])
	fresh(); var m0 := s.b.ups_minutes(); s.trouble.trigger("battery_string"); go(3.0); check(s.b.ups_minutes() < m0 * 0.75, "a weak battery costs nothing"); w.power.weak_off(); go(2.0); check(s.b.ups_minutes() > m0 * 0.75, "switching it off does not help")
	fresh(); s.trouble.trigger("cloud_dirty"); go(3.0); check(shows("atis") == "no_signal", "dirty cloud meter: the ATIS works"); w.masts.set_estimate(true); go(2.0); check(shows("atis") == "ok", "own cloud height: no ATIS")
	fresh(); s.trouble.trigger("tx_stuck", {"pos": "TWR"}); go(2.0); check(Radio.out_of_order(&"TWR") != "", "stuck transmitter: the tower radio works"); check(Radio.out_of_order(&"GND") == "", "stuck transmitter: ground is silent as well"); s.b.set_radio(&"TWR", "STANDBY"); go(2.0); check(Radio.out_of_order(&"TWR") == "", "standby does not help")

func _people() -> void:
	for k in SystemTrouble.KINDS:
		fresh(); check(not s.trouble.technician_can(k), k + ": a technician for nothing"); s.trouble.trigger(k); go(3.0); if s.trouble.get_running(k).is_empty(): continue
		if k in ["power_cut", "brownout"]: check(not s.trouble.technician_can(k), k + " cannot be repaired by us"); continue
		check(s.trouble.technician_can(k), k + ": nobody can go"); var slow := s.trouble.send_technician(k, "Mia", 0.0); s.trouble.get_running(k).erase("tech"); var quick := s.trouble.send_technician(k, "Mia", 1.0)
		check(slow > quick and quick > 20.0 and slow < 320.0, "%s: %.0f s and %.0f s" % [k, slow, quick]); check(not s.trouble.technician_can(k), k + ": two technicians at once"); go(quick + 3.0); check(s.trouble.get_running(k).is_empty(), k + ": Mia did not repair it")
		check(points <= 0, "%s: %d points although Mia did it" % [k, points]) ; check(toasts.any(func(t): return "Mia" in t[0]) or k in ["power_cut_gen_fails"], k + ": nobody says who did it")
	fresh(); w.water.set_branch("A", false); w.water.set_branch("B", false); go(3.0); check(s.trouble.technician_can("water"), "nobody can open a valve"); go(s.trouble.send_technician("water", "Sam", 0.5) + 3.0); check(w.water.branch.A, "Sam did not open it")

func _typed() -> void:
	for k in mine():
		if k in ["tx_stuck", "camera_dirty", "mast_stuck"]: continue
		fresh(); s.trouble.trigger(k); var x: Dictionary = s.trouble.get_running(k); go(20.0 if k in ["water_air", "water_leak"] else 3.0); var c := TowerConsole.new(s.b); check(c.works == w, "the console does not find the machine rooms"); var line: String = c.suggest()[0]
		check(c.run(line)[0].kind != "bad", "%s: \"%s\" is refused" % [k, line]); if line == "breaker rack c off": c.run(line)
		until(func(): return x.solved, 40.0); check(x.solved, "%s: \"%s\" does not help" % [k, line])
	fresh(); var c := TowerConsole.new(s.b); for m in c.MACHINES: check(c.run(m[0])[0].kind in ["ok", "dim"], "\"%s\" is refused: %s" % [m[0], c.run(m[0])])
	check(c.run("machines").size() > 15 and c.run("help machines").size() > 10 and c.complete("chil") == "chiller 2", "the console does not know the machines")

func _together() -> void:
	fresh(); check(s.trouble.trigger("water_leak"), "leak"); check(not s.trouble.trigger("fibre_cut") and not s.trouble.trigger("radar_down"), "two large ones at once"); check(s.trouble.trigger("card_fails"), "a small one beside it")

func _four_hours() -> void:
	fresh({"events": true, "trouble": 0.0, "empty": false}); var was := {}
	for i in 720:
		Sim.time += 20.0; s._sim_t = Sim.time; s.advance(20.0)
		for l in w.status(): if l.state != "ok" and not was.has(l.id): was[l.id] = true; f.append("after %d minutes without trouble: %s" % [i / 3, l.text])
		if not s.b.alarms.is_empty(): f.append("alarm in quiet hours: %s" % s.b.alarms); break
	check(toasts.is_empty(), "messages in quiet hours: %s" % [toasts.slice(0, 4)])

## Nobody touches anything for four hours of a normal and of a bad day: everything ends, never two large ones, the tower works most of the time
func _bad_hours() -> void:
	for d in [1.0, 2.0]:
		for seed_ in [5, 6]:
			fresh({"events": true, "trouble": d, "stage": 4, "seed": seed_, "empty": false}); var lost := 0.0; var n := 0; var most := 0
			for i in 7200:
				Sim.time += 2.0; s._sim_t = Sim.time; s.advance(2.0)
				var big := s.trouble.running.filter(func(x): return x.large).size(); if big > 1: f.append("two large troubles together"); break
				most = maxi(most, s.trouble.running.size()); if not s.startup.screen("radar_app", s.b.screen("radar_app")).state == "ok": lost += 2.0
			n = s.trouble.history.size(); print("    difficulty %.0f: %d troubles in 4 hours, at most %d together, radar lost for %.0f minutes, by machine rooms: %d" % [d, n, most, lost / 60.0, s.trouble.history.filter(func(h): return SystemTrouble.KINDS[h.kind].has("part")).size()])
			check(n >= 6 * d and n <= 26 * d, "difficulty %.0f: %d troubles in four hours" % [d, n]); check(most <= 3, "%d troubles together" % most); check(lost < 2400.0, "the radar was gone for %.0f minutes" % (lost / 60.0))

func _cold() -> void:
	fresh({"cold_start": true}); check(s.b.alarms.is_empty() or s.startup.quiet(), "a dark tower rings"); go(120.0); check(toasts.filter(func(t): return "Radar" in t[0] or "water" in t[0]).is_empty(), "a dark tower complains: %s" % [toasts]); check(not s.trouble.trigger("water_leak"), "a leak before the tower is open")
	Startup.skip(); go(90.0); for l in w.status(): check(l.state == "ok" or not l.alarm, "after skip: %s %s" % [l.id, l.text])
	check(s.b.alarms.is_empty(), "alarms after skip: %s" % s.b.alarms.keys())
