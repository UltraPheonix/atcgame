extends RefCounted
## The whole tower without the world: every trouble has exactly the promised effects on screens, radios and lights, can always be put right,
## leaves nothing behind in the next shift, and a shift without trouble stays quiet. Also measures what a frame costs.
var f := []
var s: TowerSystems
var t: Node3D
var tree: SceneTree
var toasts := []
var points := 0

class FakeLights:
	var level := PackedFloat32Array()
	var mat := ShaderMaterial.new()
	func _init() -> void: level.resize(24); level.fill(1.0); mat.shader = Shader.new(); mat.shader.code = "shader_type spatial; uniform float level[24];"
class FakeHouses:
	var floods := 1.0
	func set_floods(v: float, _q: int) -> void: floods = v
class FakeField extends Node:
	var lights := FakeLights.new()
	var buildings := FakeHouses.new()

func check(ok: bool, what: String) -> void:
	if not ok: f.append(what)

## Simulated seconds, with everything that can be seen, in steps of a quarter of a second.
func go(seconds: float, radio := false) -> void:
	var n := int(round(seconds * 4.0))
	for i in n:
		Sim.time += 0.25; s._sim_t = Sim.time; s.advance(0.25); s.frame(0.25)
		for id in t.panels: if t.panels[id].machine.busy(): t.panels[id].machine._process(0.25)
		if radio: Radio._sim_time = Sim.time; Radio.now += 0.25; for p in Radio.channels: Radio._step_channel(Radio.channels[p], 0.25)

func fresh(cfg := {}) -> void:
	var c := {"seed": 3, "hour": 23.0, "events": false, "dynamic_weather": false, "empty": true}; c.merge(cfg, true)
	Game.start_shift(c); Sim.running = false; toasts.clear(); points = 0; go(1.0)

## Panels that do not show their normal picture: id -> what they show
func odd() -> Dictionary:
	var o := {}
	for id in t.panels: var x := s.screens.shows(id); if x != "ok": o[id] = x
	return o

func odd_are(want: Dictionary, when: String) -> void:
	var o := odd(); var a := o.keys(); var b := want.keys(); a.sort(); b.sort()
	check(a == b, "%s: screens not normal are %s, expected %s" % [when, o, want]); if a != b: return
	for id in a: check(o[id] == want[id], "%s: %s shows %s, expected %s" % [when, id, o[id], want[id]])

func radios(want: bool, when: String) -> void:
	for p in Airport.POSITIONS: check((Radio.out_of_order(p) == "") == want, "%s: radio of %s is %s" % [when, p, Radio.out_of_order(p)])

func rooms(want: Dictionary, when: String) -> void:
	for n in want: check(absf(s.power(n) - want[n]) < 0.06, "%s: %s light is %.2f, expected %.2f" % [when, n, s.power(n), want[n]])

func runway(want: Dictionary, when: String) -> void:
	for n in want: check(absf(s.field.k[n] - want[n]) < 0.06, "%s: field %s is %.2f, expected %.2f" % [when, n, s.field.k[n], want[n]])

func all_well(when: String) -> void:
	odd_are({}, when); radios(true, when); rooms({"cab": 1, "radar": 1, "lamps": 1, "roof": 1, "leds": 1}, when); runway({"09L/27R": 1, "09R/27L": 1, "als": 1, "twy": 1, "beacon": 1}, when)
	check(s.lights.emergency < 0.01, when + ": emergency lights still on"); check(s.trouble.running.is_empty(), when + ": trouble still running: %s" % [s.trouble.running])

func room_l(p := "room_l") -> Vector3: return t.mats.inner["carpet"].get_shader_parameter(p)
func of(prefix: String, what: String) -> Dictionary:
	var o := {}
	for id in t.panels: if id.begins_with(prefix): o[id] = what
	return o

## The screens of the deck, the ramp desk and the operations centre that belong to the same fault
const ALSO := {"walls": ["brief_wall", "vid_air", "vid_status", "vid_cctv", "vid_rwy", "vid_arr", "vid_wind", "table", "big_air", "wall_wind", "wall_rwy", "wall_arr", "wall_dep", "wall_field", "wall_sys", "wall_cctv"], "asde": ["table", "wall_rwy", "ramp_map", "vid_rwy", "mon_airport", "boss_airport"], "radar": ["order_app", "flow", "big_air", "vid_air", "boss_sky"], "weather": ["flow_wx", "wall_wind"]}
func also(want: Dictionary, group: String, what: String) -> Dictionary:
	for id in ALSO[group]: if t.panels.has(id): want[id] = what
	return want

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	if Game.tower == null or not main.mods.has("systems"): return ["tower or systems did not load"]
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft", "field"]:
		if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; t = Game.tower; s = main.mods["systems"]; Bus.toast.connect(func(x, k): toasts.append([x, k])); Bus.score_event.connect(func(e): points += int(e.points))
	for i in 5: await tree.process_frame
	s.set_process(false); t.set_process(false)
	for part in ["quiet", "power_cut", "gen_fails", "battery", "server", "radar", "radio", "talk", "cooling", "breakers", "brownout", "rules", "storm", "career", "leaks", "field", "windows", "hands", "cost"]:
		if OS.get_environment("ONLY") != "" and not part in OS.get_environment("ONLY").split(","): continue
		var was := f.size(); call("_" + part); print("  %-10s %s" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was)])
	s.set_process(true); t.set_process(true)
	await tree.process_frame
	Game.to_menu(); await tree.process_frame
	check(Game.building != null and Game.building.alarms.is_empty(), "the menu has a fresh tower")
	main.queue_free(); await tree.process_frame
	return f

func _quiet() -> void:
	fresh(); all_well("start"); check(s.b == Game.building, "Game.building is ours"); check(s.b.alarms.is_empty(), "alarms at the start: %s" % s.b.alarms)
	s.sounds.heard.clear()
	for i in 1800: Sim.time += 1.0; s.advance(1.0); if i % 10 == 0: s.frame(0.1); if not s.b.alarms.is_empty(): f.append("alarm after %d s of a quiet shift: %s" % [i, s.b.alarms]); break
	all_well("after 30 quiet minutes"); check(toasts.is_empty(), "messages in a quiet shift: %s" % [toasts]); check(s.sounds.heard.is_empty(), "sounds in a quiet shift: %s" % [s.sounds.heard]); check(points == 0, "points for nothing")
	for n in ["rack", "cooling", "transformer", "ups", "vent"]: check(s.sounds.level(n) > 0.2, "the hum lacks " + n)
	for n in ["generator", "alarm", "rattle", "whine"]: check(s.sounds.level(n) < 0.01, n + " can be heard in a quiet shift")

func _power_cut() -> void:
	fresh(); Game.set_lighting("auto", false); Game.set_lighting("rwy", 5, "09R/27L"); t.set_room_light(1.0); t._update_light(true); s.frame(0.1); var bright := room_l(); check(bright.x > 0.9, "room light at full: %s" % bright)
	check(s.trouble.trigger("power_cut", {"seconds": 60.0}), "power cut did not start"); go(2.0)
	rooms({"cab": 0, "radar": 0, "lamps": 0, "roof": 0, "leds": 1}, "just dark"); runway({"09L/27R": 0, "09R/27L": 0, "als": 0, "twy": 0, "beacon": 0, "apron": 0}, "just dark"); odd_are(also({}, "walls", "dark"), "on battery"); radios(false, "just dark")
	check(s.lights.emergency > 0.95, "emergency lights did not come on"); check(room_l().length() < 0.001, "the room is not dark: %s" % room_l()); t._update_light(true); s.frame(0.02); check(room_l().length() < 0.001, "tower/ switched the light on without power")
	check(t.room_level.cab == 1.0, "the dimmer moved by itself"); check(Game.lighting.rwy["09R/27L"] == 5 and Game.lighting.auto == false, "the lighting settings changed"); check(Game.lighting.power["09R/27L"] == 0.0, "Game.lighting.power")
	check(toasts.size() == 1 and "electricity" in toasts[0][0], "one message about the cut: %s" % [toasts]); check(s.sounds.level("vent") < 0.7 and s.sounds.heard.any(func(h): return h[0] == "power_down"), "thump")
	var order := {}
	for i in 100: go(0.25); for c in s.field.KEYS: if s.field.k[c] > 0.5 and not order.has(c): order[c] = i * 0.25 + 2.0
	check(order.has("twy") and order["09R/27L"] < order["09L/27R"] and order["09L/27R"] < order.als and order.als < order.twy, "lights return in groups: %s" % order); check(order["09R/27L"] > 8.0 and order["09R/27L"] < 16.0, "runway lights back after %s s" % order["09R/27L"])
	radios(true, "on the generator"); rooms({"cab": 0, "radar": 0, "lamps": 1, "roof": 1}, "on the generator"); check(s.lights.emergency > 0.95, "emergency lights went out too early"); check(s.sounds.level("generator") > 0.9, "generator cannot be heard"); check(points > 0, "no points for a generator that was ready")
	go(45.0); all_well("mains back"); check(room_l().is_equal_approx(bright), "the room light did not come back: %s" % room_l()); check(s.trouble.history.size() == 1 and s.trouble.history[0].how == "solved", "history %s" % [s.trouble.history]); t.set_room_light(-1.0)

func _gen_fails() -> void:
	fresh(); s.trouble.trigger("power_cut_gen_fails"); go(25.0)
	check(s.b.gen == Building.Gen.FAILED and s.b.alarms.has("gen_fail"), "generator should have failed"); check(not s.radio_works("MAIN") and s.radio_works("STANDBY"), "no generator: the main radio needs it, the standby radio lives on the batteries"); odd_are(also({}, "walls", "dark"), "no generator, on battery"); runway({"09L/27R": 0, "09R/27L": 0, "als": 0}, "no generator"); rooms({"cab": 0, "lamps": 0}, "no generator"); check(toasts.any(func(x): return "Reset" in x[0]), "nobody says what to do: %s" % [toasts]); check(s.b.ups_minutes() > 15.0, "battery minutes %.0f" % s.b.ups_minutes())
	s.b.reset_gen(); go(25.0); radios(true, "after Reset"); runway({"09L/27R": 1, "09R/27L": 1, "als": 1, "twy": 1}, "after Reset"); check(points >= 30, "points for starting it: %d" % points)
	# or with the key
	fresh(); s.trouble.trigger("power_cut_gen_fails"); go(20.0); s.b.set_gen_mode("OFF"); go(1.0); s.b.set_gen_mode("RUN"); go(25.0); radios(true, "after the key")
	# or not at all: the technician comes
	fresh(); s.trouble.trigger("power_cut_gen_fails", {"seconds": 5000.0}); go(620.0); check(points == 0, "points for doing nothing: %d" % points); go(30.0); all_well("after the technician"); check(s.trouble.history[0].how == "technician", "how: %s" % s.trouble.history[0].how)

func _battery() -> void:
	fresh(); s.trouble.trigger("power_cut_gen_fails", {"seconds": 40.0}); s.b.ups_kwh = 0.02; go(20.0)
	var all := {}; for id in t.panels: all[id] = "dark"
	odd_are(all, "battery empty"); rooms({"leds": 0}, "battery empty"); check(s.sounds.level("rack") < 0.05, "fans still turn")
	go(23.0); var o := odd(); check(o.values().has("starting"), "screens start the slow way: %s" % o); go(60.0); all_well("everything started again")

func _server() -> void:
	fresh(); s.trouble.trigger("server_hang"); go(2.0); odd_are(also(of("asde", "no_signal"), "asde", "no_signal"), "ground radar hangs"); radios(true, "ground radar hangs"); rooms({"cab": 1, "lamps": 1}, "ground radar hangs"); runway({"09L/27R": 1}, "ground radar hangs")
	check(t.panels.work_gnd.content.field.blind() and t.panels.work_gnd.machine.state == Machine.S.RUN, "the map of Ground does not say that its radar is gone"); check(toasts.size() == 1 and "Ground radar" in toasts[0][0], "message: %s" % [toasts])
	s.b.restart_server("surface"); go(24.0); all_well("ground radar restarted"); check(points > 0, "points"); check(not t.panels.work_gnd.content.field.blind(), "no picture after the restart")
	fresh(); s.trouble.trigger("server_hang", {"id": "wx"}); go(1.0); s.b.set_server("wx", false); go(1.0); s.b.set_server("wx", true); go(18.0); all_well("weather server switched off and on")

func _radar() -> void:
	fresh(); s.trouble.trigger("radar_down"); go(2.0); odd_are(also(of("radar", "no_signal"), "radar", "no_signal"), "radar down"); radios(true, "radar down"); s.b.restart_server("radar_b"); go(26.0); odd_are({}, "one radar computer is enough"); check(points > 0, "points"); s.b.restart_server("radar_a"); go(26.0); all_well("radar back")

func _radio() -> void:
	fresh(); s.trouble.trigger("radio_down"); go(2.0); radios(false, "radio down"); odd_are({}, "radio down"); rooms({"cab": 1}, "radio down"); runway({"09L/27R": 1}, "radio down")
	go(6.0); check(s.b.radio_sel[&"GND"] == "STANDBY" and s.b.radio(&"GND").ok, "colleagues did not switch"); check(s.b.radio_sel[&"TWR"] == "MAIN", "somebody switched the player's radio")
	s.b.set_radio(&"TWR", "STANDBY"); go(1.0); radios(true, "all on standby"); check(points > 0, "points"); check(Radio.on_standby(&"TWR"), "on standby"); go(365.0); check(not s.b.faults.has("radio_main"), "never repaired"); go(35.0); check(s.b.radio_sel[&"GND"] == "MAIN", "colleagues stay on standby"); s.b.set_radio(&"TWR", "MAIN"); go(1.0); all_well("radio repaired")
	# switching the breaker off and on also brings a locked transmitter back
	fresh(); s.trouble.trigger("radio_down"); go(1.0); s.b.set_breaker("radio_main", false); go(1.0); s.b.set_breaker("radio_main", true); go(1.0); all_well("radio breaker off and on")

func _talk() -> void:
	fresh(); load("res://core/mock_traffic.gd").populate(); Radio.stop_all(); var ac: Aircraft = Sim.aircraft[0]; ac.controller = &"TWR"; var done := []; var refused := []; var keep := Radio.execute; Radio.execute = func(_a, c): done.append(c.t); return {"ok": true}
	var no := func(_a, _c, why): refused.append(why)
	Bus.command_rejected.connect(no); s.b.set_breaker("radio_main", false); go(0.5, true); toasts.clear(); Radio.transmit(&"TWR", ac, [{"t": "ROGER"}]); go(8.0, true)
	check(done.is_empty() and Radio.log.is_empty(), "a dead radio was heard: %s" % [done]); check(refused.size() == 1 and refused[0].begins_with("No answer"), "refusal %s" % [refused]); check(toasts.size() == 1 and "static" in toasts[0][0] and "standby" in toasts[0][0], "one plain sentence: %s" % [toasts])
	Radio.pilot_call(ac, &"RADIO_CHECK"); go(8.0, true); check(Radio.log.is_empty() and Radio.queue_len(&"TWR") == 1, "calls wait while nobody can hear them")
	s.b.set_radio(&"TWR", "STANDBY"); go(8.0, true); check(Radio.log.size() == 1, "the pilot calls again: %d" % Radio.log.size()); Radio.stop_all(); Radio.transmit(&"TWR", ac, [{"t": "ROGER"}]); go(12.0, true); check(done == ["ROGER"], "standby radio works: %s" % [done])
	# the radio dies while the pilot is being told: nothing is obeyed. It dies before the answer: the order counts, nobody hears the readback
	done.clear(); Radio.stop_all(); Radio.transmit(&"TWR", ac, [{"t": "ROGER"}]); go(0.5, true); check(not Radio.speaking(&"TWR").is_empty(), "on the air"); s.b.set_radio(&"TWR", "MAIN"); go(6.0, true); check(done.is_empty() and Radio.speaking(&"TWR").is_empty(), "cut off but obeyed")
	s.b.set_radio(&"TWR", "STANDBY"); go(3.0, true); Radio.stop_all(); Radio.transmit(&"TWR", ac, [{"t": "ROGER"}]); var n := 0
	while Radio.channels[&"TWR"].reply.is_empty() and n < 80: go(0.25, true); n += 1
	s.b.set_radio(&"TWR", "MAIN"); go(4.0, true); check(done == ["ROGER"], "an order that got through is followed: %s" % [done]); check(Radio.log.size() == 1, "the answer cannot be heard: %d" % Radio.log.size())
	Radio.execute = keep; Bus.command_rejected.disconnect(no); Radio.stop_all()

func _cooling() -> void:
	fresh(); s.trouble.trigger("cooling_fails"); go(5.0); check(s.sounds.level("cooling") < 0.05, "cooling still hums"); odd_are({}, "cooling just failed"); go(240.0); odd_are({}, "four minutes later"); check(s.b.alarms.has("rack_hot"), "no heat alarm after four minutes: %.0f" % s.b.rack_temp)
	go(200.0); check(odd().size() > 15, "overheated computers should have stopped: %.1f degrees, %s" % [s.b.rack_temp, odd()]); s.b.set_breaker("cooling", false); go(1.0); s.b.set_breaker("cooling", true); go(150.0); all_well("cooled down")
	fresh(); s.trouble.trigger("cooling_fails"); go(30.0); s.b.set_breaker("cooling", false); go(1.0); s.b.set_breaker("cooling", true); go(3.0); check(points >= 35, "quick cooling points %d" % points); go(400.0); all_well("cooling reset at once")
	fresh(); s.trouble.trigger("cooling_fails"); go(30.0); s.b.set_knob("cooling_on", false); go(1.0); s.b.set_knob("cooling_on", true); go(3.0); check(points >= 35 and s.cooling_runs(), "the switch on the cooling unit does not help: %d" % points)
	fresh(); s.b.set_knob("cooling_on", false); go(240.0); check(s.b.rack_temp > 32.0 and s.sounds.level("cooling") < 0.05 and not s.b.faults.has("cooling"), "cooling switched off by hand: %.1f degrees" % s.b.rack_temp); s.b.set_knob("cooling_on", true); go(200.0); all_well("cooling switched on again")
	fresh(); s.trouble.trigger("cooling_fails"); go(485.0); check(points == 0, "points for nothing"); go(200.0); all_well("the technician fixed the cooling")

func _breakers() -> void:
	var gnd := {}; for id in ["work_gnd", "talk_gnd", "voice_gnd"]: gnd[id] = "dark"
	for c in [["desk_gnd", gnd, {}, {}], ["lights_s", {}, {"09R/27L": 0.0, "09L/27R": 1.0, "als": 1.0, "twy": 1.0}, {}], ["cab_lights", {}, {}, {"cab": 0.0, "radar": 1.0, "lamps": 1.0}], ["lamps", {}, {}, {"cab": 1.0, "lamps": 0.0}], ["lights_twy", {}, {"twy": 0.0, "09R/27L": 1.0}, {}], ["beacon", {}, {"beacon": 0.0, "09R/27L": 1.0}, {"roof": 0.0}], ["sensors", also(of("weather", "no_signal"), "weather", "no_signal"), {}, {}]]:
		fresh(); check(s.trouble.trigger("breaker_trips", {"id": c[0]}), "did not trip"); go(3.0); odd_are(c[1], c[0] + " tripped"); runway(c[2], c[0] + " tripped"); rooms(c[3], c[0] + " tripped"); radios(true, c[0] + " tripped"); check(s.lights.emergency < 0.01, "emergency lights for one breaker"); check(toasts.size() >= 1 and Building.CIRCUITS[c[0]][0] in toasts[0][0], "message %s" % [toasts])
		s.b.set_breaker(c[0], false); go(0.5); s.b.set_breaker(c[0], true); go(40.0); all_well(c[0] + " reset"); check(points > 0, "points for the breaker")
	fresh(); s.trouble.trigger("breaker_trips"); var id: String = s.trouble.running[0].id; go(425.0); all_well("technician reset " + id); check(points == 0, "points for waiting")

func _brownout() -> void:
	fresh(); s.trouble.trigger("brownout", {"seconds": 60.0, "volts": 315.0}); go(5.0); check(s.power("cab") > 0.15 and s.power("cab") < 0.75, "dim, not dark: %.2f" % s.power("cab")); odd_are({}, "low voltage"); radios(true, "low voltage"); check(s.lights.emergency < 0.01, "no emergency lights"); check(s.b.mains_volts < 330.0, "the needle shows it: %.0f V" % s.b.mains_volts)
	go(60.0); all_well("voltage back"); fresh(); s.b.set_gen_mode("RUN"); go(12.0); s.trouble.trigger("brownout", {"seconds": 80.0, "volts": 315.0}); go(3.0); s.b.set_transfer("GEN"); go(6.0); check(points > 0, "points for moving to the generator"); rooms({"lamps": 1}, "on the generator"); s.b.set_transfer("AUTO"); go(80.0); s.b.set_gen_mode("AUTO"); go(80.0); all_well("generator resting")

func _rules() -> void:
	fresh(); check(not s.trouble.trigger("nonsense"), "unknown trouble started"); s.trouble.trigger("radio_down"); check(not s.trouble.trigger("radar_down"), "two large troubles at once"); check(s.trouble.trigger("breaker_trips", {"id": "lamps"}), "a small one may join"); check(not s.trouble.trigger("radio_down"), "the same trouble twice")
	for k in SystemTrouble.KINDS: fresh(); check(s.trouble.trigger(k), "cannot start " + k); go(760.0); go(200.0); check(s.trouble.running.is_empty(), k + " never ends"); check(odd().is_empty(), k + " leaves dead screens: %s" % odd()); check(points <= 15, k + ": %d points for doing nothing" % points)
	# warnings can be acted on
	fresh(); s.trouble.warn("server_hang", 60.0); go(8.0); check(s.sounds.level("whine") > 0.5 and odd().is_empty(), "the fan should whine first"); s.b.restart_server("surface"); go(25.0); all_well("prevented"); check(s.trouble.history[0].how == "prevented" and points > 0, "prevented: %s" % [s.trouble.history])
	fresh(); s.trouble.warn("cooling_fails", 60.0); go(8.0); check(s.sounds.level("rattle") > 0.5, "the cooling should rattle first"); s.b.set_breaker("cooling", false); go(1.0); s.b.set_breaker("cooling", true); go(70.0); all_well("cooling saved")
	# by itself: always announced, never two large ones, more of it on a bad day
	var count := [0, 0]
	for day in 2:
		for seed in 6:
			fresh({"events": true, "empty": false, "seed": 50 + seed, "trouble": [0.5, 2.5][day], "stage": 4}); s.trouble.started.connect(func(_k): count[day] += 1)
			for i in 3600:
				Sim.time += 0.5; s.advance(0.5)
				if s.trouble.running.filter(func(x): return x.large).size() > 1: f.append("two large troubles by themselves"); break
			for c in s.trouble.started.get_connections(): s.trouble.started.disconnect(c.callable)
	print("  troubles in six half hours: %d on a good day, %d on a bad one" % count); check(count[1] > count[0] and count[1] >= 4 and count[0] <= 6, "trouble does not follow the difficulty: %s" % [count])
	for k in [{"tutorial": "tower"}, {"events": false}, {"trouble": 0.0}]: var c := {"events": true, "empty": false}; c.merge(k, true); fresh(c); check(not s.trouble.enabled, "trouble during %s" % k)

func _storm() -> void:
	fresh({"events": true, "empty": false, "trouble": 2.0, "weather": "storm"}); s.trouble._calm = 0.0; var near := Airport.TOWER_POS + Vector3(900, 900, 0)
	s.trouble.on_thunder(near); check(s.lights._dip_t > 0.0, "lightning does not touch the lights"); go(2.0); s.trouble.on_thunder(near); check(toasts.any(func(x): return "Lightning" in x[0]), "no warning in a storm: %s" % [toasts]); check(s.trouble.running.is_empty(), "mains lost without a warning")
	var n := 0
	while s.trouble.running.is_empty() and n < 200: go(1.0); s.trouble.on_thunder(near); n += 1
	check(n < 200 and s.trouble.running[0].kind.begins_with("power_cut"), "lightning never takes the mains"); fresh(); s.trouble.on_thunder(near + Vector3(30000, 0, 0)); check(s.lights._dip_t <= 0.0, "far thunder shakes the tower")

func _career() -> void:
	fresh({"machine": {"generator": "manual", "batteries": false, "spare_servers": false, "standby_radio": false, "worn": 0.0}, "faults": [{"at_s": 20.0, "lasts_s": 30.0, "parts": ["surface"], "mains_off_s": 0.0}, {"at_s": 90.0, "lasts_s": 30.0, "parts": [], "mains_off_s": 30.0}]})
	check(s.b.alarms.size() <= 0, "alarms in a small tower: %s" % s.b.alarms); odd_are({}, "small tower"); go(24.0); odd_are(also(of("asde", "no_signal"), "asde", "no_signal"), "planned fault"); go(60.0); odd_are({}, "planned fault over"); go(10.0); check(odd().size() == t.panels.size(), "without batteries every screen goes dark: %d" % odd().size()); go(120.0); odd_are({}, "planned power cut over")

func _leaks() -> void:
	fresh(); t.panels.work_twr.set_fault(0.0); var old := s.b; s.trouble.trigger("power_cut_gen_fails"); s.b.ups_kwh = 0.01; s.b.set_knob("wipers", 2); s.b.set_knob("emergency_lights", "ON"); go(30.0); check(odd().size() == t.panels.size(), "all dark")
	fresh(); check(s.b != old and Game.building == s.b, "a new building"); all_well("next shift"); check(s.b.alarms.is_empty() and s.b.knobs.wipers == 0 and s.windows.parked, "old switches"); check(room_l().length() > 0.01, "next shift is dark"); old.trip("cab_lights"); go(1.0); all_well("the old building is forgotten")
	check(old.changed.get_connections().is_empty() and old.sound.get_connections().is_empty(), "still listening to the old building"); go(120.0); check(s.trouble.history.is_empty(), "old trouble continues"); Radio.stop_all(); check(Radio.channels[&"TWR"].dead == "", "radio still dead")

func _field() -> void:
	var ff := FakeField.new(); t.add_child(ff); Game.main.mods["airfield"] = ff; fresh(); s.b.set_breaker("lights_s", false); go(1.0); var l: PackedFloat32Array = ff.lights.mat.get_shader_parameter("level")
	check(l[AfLights.RWY_S] == 0.0 and l[AfLights.PAPI_27L] == 0.0 and l[AfLights.RWY_N] == 1.0 and l[AfLights.PAPI_27R] == 1.0 and l[AfLights.LANDSIDE] == 1.0, "only the south runway goes dark: %s" % l); check(ff.lights.level[AfLights.RWY_S] == 1.0, "the airfield's own numbers were changed")
	s.b.set_breaker("lights_s", true); go(5.0); l = ff.lights.mat.get_shader_parameter("level"); check(l == ff.lights.level, "lights did not return"); s.b.set_breaker("outside", false); go(1.0); check(ff.buildings.floods == 0.0, "apron floodlights"); s.b.set_breaker("outside", true); go(9.0); check(ff.buildings.floods > 0.02 and ff.buildings.floods < 0.9, "floodlights warm up slowly: %.2f" % ff.buildings.floods); go(20.0); check(ff.buildings.floods == 1.0, "floodlights full")
	Game.main.mods.erase("airfield"); ff.queue_free()

func _windows() -> void:
	fresh(); s.b.set_knob("glass_heat", false); s.b.damp = 1.0; for i in 100: s.b.step(1.0)
	s.b.damp = 1.0; s.advance(0.1); s.frame(0.1); check(s.windows.fog > 0.5 and s.windows._fog[0].visible, "no fog on a wet night: %.2f" % s.windows.fog); s.b.set_knob("glass_heat", true); go(60.0); check(s.windows.fog < 0.01 and not s.windows._fog[0].visible, "heating does not clear the glass: %.2f" % s.windows.fog)
	s.b.set_knob("wipers", 1); go(8.0); check(s.windows.passes >= 3 and s.sounds.heard.any(func(h): return h[0] == "wiper"), "wipers do not wipe: %d" % s.windows.passes); s.b.set_knob("wipers", 2); go(6.0); var n := s.windows.passes; go(9.5); check(s.windows.passes - n >= 8, "fast is not fast: %d" % (s.windows.passes - n)); s.b.set_main_breaker(false); go(0.25); n = s.windows.passes; go(5.0); check(s.windows.passes == n, "wipers without electricity"); s.b.set_main_breaker(true); s.b.set_knob("wipers", 0); go(4.0); check(s.windows.parked, "wipers did not park"); check(s.windows._rain_mats.size() == 3, "the rain shader was not extended"); check(s.windows._arms.size() == 6, "wiper arms: %d" % s.windows._arms.size())

## The same again with the real switches on the walls: whatever goes wrong, a person who only has two hands can put it right.
func _hands() -> void:
	if s.room == null: f.append("the equipment room is not there"); return
	fresh(); var r: Node3D = s.room; var c: Dictionary = r.controls; check(r.b == s.b, "the switches still belong to the last shift")
	var press := func(id: String): c[id]._grace = 0.0; c[id].poll(); c[id].use(null); c[id].release(); c[id]._grace = 0.0
	s.trouble.trigger("power_cut_gen_fails"); go(22.0); check(not s.radio_works("MAIN"), "generator refused: the main radio works"); press.call("gen_reset"); go(25.0); radios(true, "Reset pressed"); check(points >= 30, "points for Reset: %d" % points); go(700.0); all_well("mains back after Reset")
	fresh(); s.trouble.trigger("radio_down"); go(1.0); press.call("radio_twr"); press.call("radio_twr"); go(1.0); check(s.b.radio_sel[&"TWR"] == "STANDBY" and Radio.out_of_order(&"TWR") == "" and Radio.on_standby(&"TWR"), "the standby switch at the desk"); press.call("tx_main_reset"); go(2.0); check(s.radio_works("MAIN"), "Reset on the transmitter"); s.b.set_radio(&"TWR", "MAIN"); go(40.0); all_well("radio reset")
	fresh(); s.trouble.trigger("cooling_fails"); go(20.0); press.call("cool_reset"); go(3.0); check(s.cooling_runs() and points >= 35, "Reset on the cooling: %d" % points)
	fresh(); s.trouble.warn("cooling_fails", 40.0); go(5.0); check(s.b.faults.has("filter") and s.trouble.rattle > 0.5, "no sign on the cooling unit before it stops"); press.call("cool_reset"); go(1.0); check(s.trouble.running.is_empty() and s.trouble.history[-1].how == "prevented" and points > 0, "Reset in time prevents it"); go(5.0); all_well("cooling saved")
	fresh(); s.trouble.trigger("breaker_trips", {"id": "desk_gnd"}); go(2.0); press.call("brk_desk_gnd"); press.call("brk_desk_gnd"); go(45.0); all_well("breaker pushed off, then on"); check(points > 0, "points for the breaker")
	fresh(); s.trouble.trigger("server_hang"); go(3.0); check(odd().size() > 0, "no screen misses the computer"); c.srv_surface.long_press.emit(); go(60.0); all_well("button held")
	fresh(); s.trouble.trigger("radar_down"); go(3.0); c.srv_radar_b.long_press.emit(); go(60.0); odd_are({}, "one radar computer restarted"); c.srv_radar_a.long_press.emit(); go(60.0); all_well("both radar computers restarted")
	fresh(); press.call("main_breaker"); go(2.0); rooms({"cab": 0, "radar": 0}, "main breaker off"); go(40.0); press.call("main_breaker"); go(60.0); all_well("main breaker back on")
	r.put("volume_twr", 0); check(Radio.trim_db(&"TWR") <= -79.0, "volume at zero can be heard"); r.put("volume_twr", 7); check(absf(Radio.trim_db(&"TWR")) < 0.01, "normal volume"); r.put("speaker_twr", true); check(Radio.trim_db(&"TWR") < -2.0 and Radio.channels[&"TWR"].loud, "loudspeaker"); r.put("speaker_twr", false)
	for id in ["fire_radar", "crash_alarm"]: press.call(id)
	fresh(); check(r.state.fire == "" and not r.state.crash and r.b == s.b, "alarms of the last shift are still ringing"); all_well("next shift")

## The machine that runs this is busy with other things, so the quietest second counts, not the average.
func _cost() -> void:
	fresh()
	for part in 2:
		if part == 1: s.trouble.trigger("power_cut"); s.b.set_knob("wipers", 2)
		var best := INF; var total := 0.0; var secs := 30
		for sec in secs:
			var sum := 0.0
			for i in 60: Sim.time += 1.0 / 60.0; s._sim_t = Sim.time; var a := Time.get_ticks_usec(); s.advance(1.0 / 60.0); s.frame(1.0 / 60.0); sum += (Time.get_ticks_usec() - a) / 1000.0; if i % 24 == 0: t._update_light()
			best = minf(best, sum / 60.0); total += sum / 60.0
		print("  %s: %.3f ms a frame in the quietest second, %.3f on average" % [["quiet shift", "during a power cut"][part], best, total / secs]); check(best < 0.3, "costs %.2f ms a frame" % best)
	if s.room != null:
		var a := Time.get_ticks_usec(); for i in 600: s.room._process(1.0 / 60.0); s.room.fx._process(1.0 / 60.0)
		print("  the room and its switches: %.3f ms a frame" % ((Time.get_ticks_usec() - a) / 600000.0))
