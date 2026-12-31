extends RefCounted
## The cold start by hands alone: every switch in the right order, what happens in the wrong order, wrong frequency, the beam interlock, skipping,
## and that a shift without cold_start is exactly as before.
var f := []
var s: TowerSystems
var u: Startup
var bo: Node3D
var fi: AirportSystems
var tree: SceneTree
var toasts := []

func check(ok: bool, what: String) -> void:
	if not ok: f.append(what)

## `sim` also flies the aircraft and runs the radio
func go(seconds: float, sim := false) -> void:
	for i in int(round(seconds * 5.0)):
		if sim: Sim.step(0.1); Sim.step(0.1)
		else: Sim.time += 0.2; Sim.hour += 0.2 / 3600.0
		s._sim_t = Sim.time; s.advance(0.2); s.frame(0.2); fi.advance(0.2)
		for id in Game.tower.panels: if Game.tower.panels[id].machine.busy(): Game.tower.panels[id].machine._process(0.2)
	for c in s.room.controls.values() + bo.controls.values(): if c is Hw: c._grace = 0.0; c.poll(false)

func until(what: Callable, most: float) -> float:
	var t := 0.0
	while t < most and not what.call(): go(0.5); t += 0.5
	return t

func hw(id: String) -> Hw: return bo.controls[id] if bo.controls.has(id) else s.room.controls[id]
func said(part: String) -> bool: return toasts.any(func(x): return part in x)

## A hand on a switch until it stands at v; false if it will not
func put(id: String, v: Variant = true) -> bool:
	var h := hw(id); check(h.enabled, id + " cannot be used"); toasts.clear()
	if h.kind != "button": h._grace = 0.0; h.poll(false)          # a switch that was refused has sprung back by now
	if h.kind == "button":
		if h._read.is_valid() and h._read.call() == v: return true
		h.use_at(); h.release(); return true
	if h.kind == "knob":
		for i in 1000:
			if absf(float(h.value) - float(v)) < h._step * 0.5: return true
			h.scroll(float(v) > float(h.value))
		return false
	for i in 14:
		if Hw.same(h.value, h._norm(v)): return Hw.same(h._read.call(), h._out()) if h._read.is_valid() else true
		h.use_at()
	return false

func fresh(cfg := {}) -> void:
	var c := {"seed": 3, "hour": 5.2, "events": false, "dynamic_weather": false, "traffic": 0.5, "cold_start": true}; c.merge(cfg, true)
	Game.start_shift(c); Sim.running = false; toasts.clear(); u = s.startup; go(1.0)

func step_is(id: String, when: String) -> void:
	var n: Dictionary = Startup.progress().next; check(str(n.get("id", "")) == id, "%s: next step is %s, expected %s" % [when, n.get("id", "none"), id])

func power() -> void:
	put("isolator"); go(2.0); put("main_breaker", "on"); go(1.0); put("ups_switch"); put("gen_key", "RUN"); go(12.0); check(u.gen_tested, "the generator test does not count: %s" % s.b.gen); put("gen_key", "AUTO")
func computers() -> void:
	for c in Startup.LEFT_OFF: put("brk_" + c, "on")
	put("cool_switch"); go(0.5); put("srv_net_a"); put("srv_net_b"); go(11.0)
	for x in Building.SERVERS: if s.room.controls.has("srv_" + x) and not x.begins_with("net"): put("srv_" + x)
	until(func(): return u.done("servers"), 60.0)
func radios() -> void:
	for x in ["del", "gnd", "twr", "app", "emg"]: put(x + "_on")
	put("twr_swap"); put("app_mhz", 124); put("app_khz", 350); put("app_swap"); put("squelch", 4); put("tx_power", "HIGH"); go(21.0)
	if u.returned() > 20.0: put("aerial", "MAST" if u.aerial == "ROOF" else "ROOF")
	put("twr_test"); go(3.0)
func weather() -> void:
	put("sensors"); put("wind_sel", Startup.landing()); go(0.4); put("alt1_set", Startup.qnh()); put("alt2_set", Startup.qnh()); put("atis_rec"); go(5.0)
func radar() -> void:
	put("radar_turn"); put("radar_tx", "WARM"); until(func(): return u.radar_heat >= 1.0, 90.0); put("radar_tx", "AIR"); go(1.0); put("radar_gain", 6); go(0.5)
	for i in 10: if u.echo() > 65.0: put("radar_rain", u.rain_filter + 1.0)
	go(2.0)
func lights() -> void: for r in Startup.REGS: put("reg_" + r, "Tower")
func beams() -> void:
	var e := Startup.landing(); put("beam_on_" + e); until(func(): return u.monitor > 90.0, 26.0)
	if u.monitor < 80.0: put("beam_tx_" + e, 2); until(func(): return u.monitor > 90.0, 30.0)
	put("listen"); go(1.0)
func checks() -> void: put("sync"); put("recorder"); put("lamps"); put("obstruction"); go(0.5)

## The map of Approach: a picture, or the words that there is none.
func _radar() -> String: return s.screens.shows("work_app") if s.screens.shows("work_app") != "ok" else "no_signal" if Game.tower.panels.work_app.content.air.blind() else "ok"

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["hud", "composer", "menu", "world", "aircraft", "player"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; Game.player = null; s = main.mods.systems; fi = main.mods.field; Bus.toast.connect(func(x, _k): toasts.append(x))
	for i in 5: await tree.process_frame
	bo = s.boards; s.set_process(false); fi.set_process(false); Game.tower.set_process(false)
	check(bo.controls.size() >= 62 and bo.lamps.size() >= 58, "boards: %d controls, %d lamps" % [bo.controls.size(), bo.lamps.size()])
	for part in ["table", "layout", "by_hand", "first_call", "wrong_order", "frequency", "interlock", "radar_trips", "skipping", "weather_kinds", "usual"]:
		var was := f.size(); call("_" + part); print("  %-12s %s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was)])
	s.set_process(true); fi.set_process(true); Game.tower.set_process(true); await tree.process_frame
	Game.to_menu(); await tree.process_frame; check(Startup.it != null and not Startup.it.quiet(), "the menu is not dark")
	main.queue_free(); await tree.process_frame
	return f

## Every expression of the table runs, before and after, and every lamp has words.
func _table() -> void:
	fresh()
	for round_ in 2:
		for id in bo.lamps: var v: Variant = bo.lamps[id]._read.call(); check(v != null, "lamp %s reads nothing" % id)
		for id in bo.controls: if bo.controls[id] is Hw: check(bo.controls[id].describe().length() > 5, id + " has no words")
		Startup.skip(); go(1.0)

## No two controls lie on each other, and no board hangs in another one.
func _layout() -> void:
	for p in StartupPlaces.PANELS:
		var ids: Array = (bo.controls.keys() + bo.lamps.keys()).filter(func(i): return (StartupPlaces.CONTROLS.get(i, StartupPlaces.LAMPS.get(i, {})) as Dictionary).get("panel", "") == p); var boxes := {}
		for i in ids: var n: Node3D = bo.controls[i] if bo.controls.has(i) else bo.lamps[i]; var z: Vector2 = n.size; boxes[i] = [n.transform, z]
		for i in ids.size(): for j in range(i + 1, ids.size()):
			var a: Array = boxes[ids[i]]; var c: Array = boxes[ids[j]]; var d: Vector3 = (a[0] as Transform3D).affine_inverse() * (c[0] as Transform3D).origin
			if absf(d.z) < 0.02 and absf(d.x) < (a[1].x + c[1].x) * 0.5 - 0.0015 and absf(d.y) < (a[1].y + c[1].y) * 0.5 - 0.0015: f.append("%s and %s overlap (%.3f %.3f of %.3f %.3f)" % [ids[i], ids[j], absf(d.x), absf(d.y), (a[1].x + c[1].x) * 0.5, (a[1].y + c[1].y) * 0.5])

func _by_hand() -> void:
	fresh(); check(u.quiet() and not s.b.board.MAIN and not s.b.board.UPS, "it is not dark"); step_is("isolator", "start"); check(Sim.traffic.paused, "traffic does not wait")
	for id in Game.tower.panels: check(s.screens.shows(id) == "dark", "%s shows %s in the dark" % [id, s.screens.shows(id)])
	for k in s.field.KEYS: check(k == "apron" or s.field.k[k] < 0.01, "light %s is on" % k)
	for e in AirportField.ENDS: check(not Game.field.ils[e].on, "beam %s is on" % e)
	check(toasts.is_empty() and s.b.alarms.is_empty() == s.b.alarms.is_empty(), "messages in the dark: %s" % [toasts])
	power(); check(u.group_done("power"), "power is not complete: %s" % [u.missing().slice(0, 2)]); step_is("breakers", "after the power"); check(s.b.board.MAIN and s.b.board.UPS, "boards are dead")
	computers(); check(u.group_done("computers"), "computers: %s" % [u.missing().slice(0, 2)]); step_is("sets", "after the computers")
	check(s.screens.shows("work_twr") == "ok", "strips show " + s.screens.shows("work_twr")); check(_radar() == "no_signal", "the radar scope shows " + _radar()); check(Radio.out_of_order(&"TWR") != "", "radio works without being switched on")
	radios(); check(u.group_done("radios"), "radios: %s" % [u.missing().slice(0, 2)]); for p in Airport.POSITIONS: check(Radio.out_of_order(p) == "", "%s: %s" % [p, Radio.out_of_order(p)])
	step_is("sensors", "after the radios"); weather(); check(u.group_done("weather"), "weather: %s %s" % [u.missing().slice(0, 2), toasts]); step_is("turn", "after the weather")
	radar(); check(u.group_done("radar"), "radar: %s, %s" % [u.missing().slice(0, 2), u.echo_words()]); check(_radar() == "ok", "the scope shows " + _radar())
	step_is("regs", "after the radar"); lights(); go(0.4); var L: AfLights = s.field._field().lights if s.field._field() != null else null
	check(L != null, "no airfield lights"); check(s.field.row[AfLights.RWY_N] > 0.1 and s.field.row[AfLights.SEQ_27L] < 0.01, "the rows come on one after the other: %s" % [s.field.row]); go(5.0); check(s.field.row.count(1.0) == 24, "rows: %s" % [s.field.row])
	step_is("beam", "after the lights"); put("open"); check(not u.is_open and said("Not yet"), "it opens without beams: %s" % [toasts])
	beams(); check(u.group_done("beams"), "beams: %s %s" % [u.missing().slice(0, 2), u.monitor]); checks(); check(u.missing().is_empty(), "still missing: %s" % [u.missing()])
	print("    by hand, without walking: %d s" % int(u.time)); check(u.time < 330.0, "too slow: %d s" % u.time)
	var n := [0]; u.opened.connect(func(): n[0] += 1); put("open"); check(u.is_open and n[0] == 1, "it does not open: %s" % [toasts]); var p := Startup.progress(); check(p.done == p.total and p.next.is_empty(), "progress %s" % p)
	check(not Sim.traffic.paused, "traffic still waits"); check(absf(float(Sim.cfg.minutes) * 60.0 - (float(Game.DEFAULT_CONFIG.minutes) * 60.0 + Sim.time)) < 40.0, "the shift got shorter: %s" % Sim.cfg.minutes)

func _first_call() -> void:
	var t0 := Sim.time; var first := -1.0; var arr := 0
	for i in 700:
		go(1.0, true)
		if first < 0.0 and (Sim.aircraft as Array).any(func(a): return a.request != &""): first = Sim.time - t0
	for a in Sim.aircraft: if a.is_arrival: arr += 1
	print("    first request %.0f s after opening, %d arrivals after 12 minutes, %d alarms" % [first, arr, s.b.alarms.size()]); check(first > 2.0 and first < 25.0, "first call after %.0f s" % first); check(arr >= 1, "no arrivals")
	check(s.b.alarms.is_empty(), "alarms after opening: %s" % [s.b.alarms.keys()]); check(Radio.out_of_order(&"TWR") == "", "tower radio: " + Radio.out_of_order(&"TWR"))

func _wrong_order() -> void:
	fresh(); put("main_breaker", "on"); check(s.b.main_breaker, "the breaker does not close at all"); go(1.5); check(not s.b.main_breaker and said("will not hold"), "the main breaker holds without supply: %s" % [toasts])
	put("isolator"); go(2.0); put("main_breaker", "on"); go(1.0); check(s.b.board.MAIN, "no power after putting it right"); put("isolator", false); check(u.isolator and said("locked"), "the isolator opens under load")
	put("ups_switch"); for c in Startup.LEFT_OFF: put("brk_" + c, "on")
	put("srv_radar_a"); go(30.0); check(s.b.servers.radar_a.state == Building.Srv.FAULT and u._told.size() >= 0, "a server starts without network: %s" % s.b.servers.radar_a); put("srv_net_a"); go(11.0)
	s.room.controls.srv_radar_a.long_press.emit(); go(32.0); check(s.b.running("radar_a"), "holding the button does not restart it: %s" % s.b.servers.radar_a)
	put("sync"); check(u.synced, "the clock"); put("atis_rec"); check(not u.atis_done and u.recording <= 0.0 and said("nothing to record"), "ATIS without sensors: %s" % [toasts])
	put("sensors"); put("srv_voice_a"); go(14.0); put("atis_rec"); check(said("altimeters"), "ATIS with wrong altimeters: %s" % [toasts])

func _frequency() -> void:
	fresh(); Startup.skip(); u.is_open = true; go(1.0); check(Radio.out_of_order(&"TWR") == "", "fine at first"); put("twr_khz", 325); put("twr_swap"); go(0.5)
	check("118" in Radio.out_of_order(&"TWR"), "wrong frequency is not noticed: " + Radio.out_of_order(&"TWR")); check(Radio.out_of_order(&"GND") == "", "the others are touched")
	put("twr_test"); go(3.0); check(said("static"), "radio check on the wrong frequency: %s" % [toasts]); put("twr_swap"); go(0.5); check(Radio.out_of_order(&"TWR") == "", "back again: " + Radio.out_of_order(&"TWR"))
	put("twr_test"); go(3.0); check(said("five by five"), "radio check: %s" % [toasts]); put("aerial", "MAST" if u.aerial == "ROOF" else "ROOF"); check("aerial" in Radio.out_of_order(&"TWR"), "bad aerial"); u.set_aerial("MAST" if u.aerial == "ROOF" else "ROOF")
	put("squelch", 10); check("squelch" in Radio.out_of_order(&"TWR"), "squelch"); put("squelch", 1); check(u.hissing() and Radio.out_of_order(&"TWR") == "", "open squelch hisses"); put("squelch", 4)

func _interlock() -> void:
	fresh(); Startup.skip(); go(1.0); var e := Startup.landing(); var o: String = AirportField.OTHER[e]; check(Game.field.ils[e].on, "beam of the day"); put("beam_on_" + o); check(not Game.field.ils[o].on and said("Locked"), "both beams of one runway: %s" % [toasts])
	put("beam_on_" + e, false); go(0.5); put("beam_on_" + o); check(Game.field.ils[o].on, "the other beam after the first is off"); put("beam_on_" + e); check(not Game.field.ils[e].on, "interlock the other way round")
	check(hw("beam_on_" + e).value == false or not Hw.same(hw("beam_on_" + e)._read.call(), true), "the switch stands wrong")

func _radar_trips() -> void:
	fresh(); power(); put("radar_tx", "WARM"); go(10.0); put("radar_tx", "AIR"); go(0.5); check(u.radar_trip != "" and u.radar_tx == "OFF" and said("cold"), "cold transmitter: %s" % [toasts]); put("radar_tx", "WARM"); check(u.radar_tx == "OFF", "it starts without Reset")
	put("radar_reset"); put("radar_tx", "WARM"); until(func(): return u.radar_heat >= 1.0, 90.0); put("radar_tx", "AIR"); check(said("stands still"), "aerial still: %s" % [toasts]); put("radar_reset"); put("radar_turn"); go(12.0); put("radar_tx", "WARM"); go(8.0); put("radar_tx", "AIR"); go(1.0); check(u.radar_ok(), "radar after all: %s" % [toasts])

func _skipping() -> void:
	fresh(); go(20.0); Startup.skip(); go(1.0); check(u.is_open and u.missing().is_empty(), "skip leaves %s" % [u.missing()]); check(not Sim.traffic.paused, "no traffic after skip"); for id in Game.tower.panels: check(s.screens.shows(id) == "ok", "%s shows %s after skip" % [id, s.screens.shows(id)])
	for p in Airport.POSITIONS: check(Radio.out_of_order(p) == "", "%s after skip: %s" % [p, Radio.out_of_order(p)])

## The receiver can be set right in every weather, from every start.
func _weather_kinds() -> void:
	for w in ["clear", "rain", "storm", "fog", "snow"]:
		if not WeatherState.PRESETS.has(w): continue
		for seed_ in [1, 2, 5]:
			fresh({"weather": w, "seed": seed_}); u._all_on(); u.gain = 2.0; u.rain_filter = 0.0; var ok := false
			for g in range(2, 10): for r in range(0, 11): u.gain = g; u.rain_filter = r; if u.done("echo"): ok = true
			check(ok, "receiver cannot be set in " + w); u.gain = 6.0; u.rain_filter = clampf(roundf(2.0 + Startup.rain() * 5.0), 0.0, 10.0); check(u.done("echo"), "the usual setting is wrong in %s: %s" % [w, u.echo_words()])

func _usual() -> void:
	fresh({"cold_start": false}); check(not u.quiet() and u.is_open and u.missing().is_empty(), "a usual shift is not ready: %s" % [u.missing()]); check(not Sim.traffic.paused, "traffic waits in a usual shift"); check((Sim.aircraft as Array).any(func(a): return a.phase != Aircraft.Phase.PARKED), "nobody moves at the start")
	for id in Game.tower.panels: check(s.screens.shows(id) == "ok", "%s shows %s" % [id, s.screens.shows(id)])
	check(not s.field._held, "the lights are dimmed for nothing"); var p := Startup.progress(); check(p.done == p.total, "progress in a usual shift: %s" % p)
