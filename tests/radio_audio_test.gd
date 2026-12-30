extends RefCounted
## Sound: every catalogued file loads, loops loop, buses exist, limits hold, and what comes out of the buses reacts to distance, glass and thrust.
const Ph := preload("res://tests/radio_phraseology_test.gd")
const REAL_TIME := true
var f := []
var tree: SceneTree

func ok(c: bool, what: String) -> void:
	if not c: f.append(what)

func rms(b: PackedByteArray) -> float:
	var s := 0.0; var n := 0
	for i in range(0, b.size() - 2, 12): var v := float(b.decode_s16(i)); s += v * v; n += 1
	return linear_to_db(sqrt(s / maxi(n, 1)) / 32768.0 + 1e-7)

func listen(bus: String, secs: float) -> float:
	var i := AudioServer.get_bus_index(bus); var e := AudioEffectRecord.new(); AudioServer.add_bus_effect(i, e); e.set_recording_active(true)
	await tree.create_timer(secs).timeout
	e.set_recording_active(false); var r := e.get_recording()
	AudioServer.remove_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1)
	return rms(r.data) if r != null else -140.0

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	Audio.live = true
	for n in Sounds.T:
		var d: Array = Sounds.T[n]
		for v in maxi(1, d[1]):
			var path: String = Audio.DIR + (n if d[1] == 0 else "%s_%d" % [n, v + 1]) + "." + d[0]
			if not ResourceLoader.exists(path): f.append("missing " + path); continue
			var s: AudioStream = load(path); ok(s != null and s.get_length() > 0.04, "cannot load " + path)
			if d[2]: ok(s is AudioStreamOggVorbis and s.get_length() > 3.5, "loop " + path)
		var st := Audio.sound(n); ok(st != null, "sound() " + n)
		if d[2] and st is AudioStreamOggVorbis: ok(st.loop, n + " does not loop")
	for a in Sounds.ALIAS: ok(Sounds.T.has(Sounds.ALIAS[a]), "alias " + a)
	for b in ["Master", "Radio", "Ambience", "Effects", "UI", "RadioRx", "RadioTx", "Outside", "OutsideAmb", "Music"]: ok(AudioServer.get_bus_index(b) >= 0, "bus " + b)
	ok(AudioServer.get_bus_send(AudioServer.get_bus_index("RadioRx")) == &"Radio" and AudioServer.get_bus_send(AudioServer.get_bus_index("Radio")) == &"Master", "bus routing")
	for n in ["click", "hover", "confirm", "error", "page", "strip"]: ok(Audio._resolve(n, true) == "ui_" + n, "ui sound " + n)
	ok(Audio.play_at("no_such_sound", Vector3.ZERO) == null, "unknown names are harmless")

	# settings
	var keep := {}; for k in ["audio/master", "audio/effects"]: keep[k] = Settings.get_v(k)
	Settings.data["audio/effects"] = 0.0; Bus.settings_changed.emit(); ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Effects")), "volume 0 does not mute")
	Settings.data["audio/effects"] = 1.0; Settings.data["audio/master"] = 1.0; Bus.settings_changed.emit(); ok(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects"))) < 0.1, "volume 1 is not 0 dB")

	# limits
	for i in 80: Audio._last_played.clear(); Audio.play_at("footstep_metal", Vector3(i, 0, 0))
	ok(Audio._world.size() == Audio.MAX_WORLD and Audio._world.filter(func(p): return p.playing).size() <= Audio.MAX_WORLD, "too many world sounds")
	for p in Audio._world: p.stop()

	# listener in the cab, looking at the runway
	var cam := Camera3D.new(); tree.root.add_child(cam); cam.global_position = Vector3(0, 52, 95); cam.make_current()
	Sim.running = false; Sim.aircraft.clear(); Game.state = Game.State.SHIFT; Sim.wx = WeatherState.from_preset("clear")
	var ac := Ph.craft({"id": 7, "type": "B738", "engines_on": true, "thrust": 0.95, "pos": Vector3(200, 0, -400), "track": 270.0, "heading": 270.0, "gs": 80.0, "phase": Aircraft.Phase.TAKEOFF_ROLL})
	var node := Node3D.new(); tree.root.add_child(node); node.position = ac.pos; var snd: Node3D = Audio.attach_aircraft(ac, node)
	Audio.set_inside(0.0); await tree.create_timer(2.6).timeout; var open: float = await listen("Outside", 0.7)
	Audio.set_inside(0.7); await tree.create_timer(0.2).timeout; var glass: float = await listen("Outside", 0.7)
	ac.thrust = 0.12; await tree.create_timer(3.2).timeout; var idle: float = await listen("Outside", 0.7)
	node.position = Vector3(9000, 300, -9000); await tree.create_timer(1.5).timeout; ok(not snd.active, "a quiet aircraft 13 km away still has voices")
	print("  takeoff at 530 m: open air %.1f dB, behind glass %.1f dB (the glass itself takes another 3.5 dB), idle %.1f dB" % [open, glass, idle])
	ok(open > -36.0 and open < -12.0, "takeoff level %.1f" % open); ok(glass < open - 1.5, "glass does not muffle"); ok(idle < glass - 8.0, "idle is as loud as takeoff")
	node.position = Vector3(500, 60, 0); ac.on_ground = false; ac.gs = 150.0; ac.thrust = 0.5; ac.track = 90.0; await tree.create_timer(2.0).timeout; ok(snd._dop < 0.9, "receding pitch %.2f" % snd._dop); ac.track = 270.0; await tree.create_timer(1.5).timeout; ok(snd._dop > 1.1, "approaching pitch %.2f" % snd._dop)
	for t in ["AT76", "C172", "B77W", "C56X"]:
		var n2 := Node3D.new(); tree.root.add_child(n2); n2.position = Vector3(80, 0, 0); var s2 = Audio.attach_aircraft(Ph.craft({"type": t, "engines_on": true, "thrust": 0.6}), n2); await tree.create_timer(0.4).timeout; ok(s2.active and s2._p.values().any(func(p): return p.playing), "no engine sound for " + t); n2.free()
	node.free(); ok(Audio._craft.is_empty(), "aircraft sounds outlive their visuals")
	# many aircraft: only a few get voices
	var many := []; for i in 30: var n3 := Node3D.new(); tree.root.add_child(n3); n3.position = Vector3(-300 + i * 20, 0, -100); Audio.attach_aircraft(Ph.craft({"engines_on": true, "thrust": 0.2}), n3); many.append(n3)
	await tree.create_timer(0.6).timeout; var act := Audio._craft.filter(func(s): return s.active).size(); print("  voices for 30 aircraft: ", act); ok(act <= 14 and act >= 5, "active %d" % act)
	var us := Time.get_ticks_usec(); for i in 200: Audio._process(0.016)
	print("  Audio._process with 30 aircraft: %.0f us" % ((Time.get_ticks_usec() - us) / 200.0))
	for n4 in many: n4.free()

	# ambience follows the weather and the room
	var lv := func(n: String) -> float: return Audio._layers[n].level
	await tree.create_timer(1.6).timeout; ok(lv.call("room_tower") > 0.8 and lv.call("rain_heavy") < 0.01 and lv.call("rain_light") < 0.01, "clear day: %s" % [Audio._layers]); var calm: float = lv.call("wind_glass")
	Sim.wx = WeatherState.from_preset("storm"); await tree.create_timer(1.8).timeout; ok(lv.call("rain_heavy") > 0.7 and lv.call("wind_glass") > calm + 0.1, "storm is not heard"); var amb: float = await listen("Ambience", 0.6); print("  storm in the cab: %.1f dB" % amb)
	Audio.set_inside(1.0); await tree.create_timer(1.8).timeout; ok(lv.call("room_radar") > 0.8 and lv.call("room_tower") < 0.05 and lv.call("rain_heavy") < 0.1, "radar room"); Audio.set_inside(0.7)
	Game.state = Game.State.MENU; await tree.create_timer(1.5).timeout; ok(lv.call("menu_music") > 0.3 and Audio._layers["menu_music"].player.playing, "no menu music"); Game.state = Game.State.SHIFT

	# alarms, thunder, touchdown, siren
	Bus.alert_raised.emit({"id": 1, "level": "alert", "kind": "conflict", "text": "MBA214 / NTC310", "ac": [], "time": 0.0}); await tree.create_timer(0.1).timeout; ok(Audio._alarm.playing and Audio._alarm.stream == Audio.sound("conflict_alert"), "conflict alert is silent")
	Bus.alert_cleared.emit(1); ok(Audio._alarms.is_empty(), "alarm not cleared"); Audio._alarm.stop()
	Bus.alert_raised.emit({"id": 2, "level": "alert", "kind": "runway_incursion", "text": "", "ac": [], "time": 0.0}); await tree.create_timer(0.1).timeout; ok(Audio._alarm.stream == Audio.sound("incursion_alarm"), "incursion alarm"); Bus.alert_cleared.emit(2); Audio._alarm.stop()
	Bus.thunder.emit(Vector3(2000, 500, 0)); ok(Audio._later.size() == 1 and Audio._later[0].t > 5.0 and Audio._later[0].t < 7.0, "thunder arrives with the flash"); Audio._later[0].t = 0.0; await tree.create_timer(0.1).timeout; ok(Audio._world.any(func(p): return p.playing), "thunder is silent")
	ac.pos = Vector3(700, 0, -800); Bus.phase_changed.emit(ac, Aircraft.Phase.FINAL, Aircraft.Phase.LANDING_ROLL); ok(Audio._later.size() == 1 and absf(Audio._later[0].t - 3.3) < 0.4, "touchdown delay %s" % [Audio._later]); Audio._later.clear()
	Sim.vehicles = [{"id": 1, "kind": "fire", "pos": Vector3(50, 0, 0), "heading": 0.0, "speed": 20.0, "ac_id": -1, "lights": true}]; await tree.create_timer(0.4).timeout; ok(Audio._siren != null and Audio._siren.playing, "no siren"); Sim.vehicles = []; await tree.create_timer(0.4).timeout; ok(not Audio._siren.playing, "siren does not stop")
	cam.free(); Game.state = Game.State.MENU; Sim.wx = WeatherState.new()
	for k in keep: Settings.data[k] = keep[k]
	Bus.settings_changed.emit(); Audio.live = false
	return f
