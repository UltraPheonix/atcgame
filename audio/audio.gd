extends Node
## Autoload `Audio`: buses, volumes, one-shot and looping sounds, automatic ambience, aircraft engines and alarms.
## All sounds are listed in audio/sounds.gd (made offline by tools/make_audio.py).
##
##   play_ui("click")                       flat sound on the UI bus: click hover confirm error page strip open close notice success tick ...
##   play_at("door_open", pos, vol_db)      one-shot in the world; names with variants (footstep_carpet, touchdown, strip) pick one at random
##   loop_at("siren", node)                 looping AudioStreamPlayer3D as a child of the node (free it or stop() it yourself)
##   set_inside(m)                          0 = open air on the catwalk, about 0.7 = behind the cab glass (default), 1 = the windowless radar room
##   attach_aircraft(ac, visual)            engine sound that follows the aircraft; removed together with the visual
##   take_way() tune_way() free_way()       a radio of its own for one voice (radio/speaker.gd), set_of() level_way() its receiver; buses Ear, Phone, RedLine, Hall and Room for the other ways to an ear
## Alarms (Bus.alert_raised), thunder, touchdowns, crash phone, sirens, ui_sound, wind, rain, room tone and menu music need no calls.

const DIR := "res://assets/audio/"
const SOUND_SPEED := 343.0
const MAX_WORLD := 24                 ## one-shot 3D sounds at once
const LAYERS := ["room_tower", "room_radar", "wind_glass", "wind_outside", "rain_light", "rain_heavy", "apron", "menu_music"]

var live := true                      ## false in headless runs: nothing is played (add --sound to hear it anyway)
var inside := 0.7
var listener := Vector3(0, 52, 95)    ## where the player's ears are, updated every frame
var _streams := {}
var _missing := {}
var _ui: Array[AudioStreamPlayer] = []
var _world: Array[AudioStreamPlayer3D] = []
var _layers := {}                     ## name -> {player, level (0..1 now), target}
var _last_played := {}
var _later: Array = []                ## [{t, do}] sounds still travelling through the air
var _craft: Array[AircraftSound] = []
var _craft_t := 0.0
var _alarms := {}                     ## alert id -> {sound, t, n}
var _alarm := AudioStreamPlayer.new()
var _siren: AudioStreamPlayer3D
var _lp: Array[AudioEffectLowPassFilter] = []
var _free_ways: Array[StringName] = []
var _way_count := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	live = DisplayServer.get_name() != "headless" or "--sound" in OS.get_cmdline_user_args()
	_make_buses()
	for i in 6:
		var p := AudioStreamPlayer.new(); p.bus = &"UI"; add_child(p); _ui.append(p)
	for i in MAX_WORLD:
		var p := AudioStreamPlayer3D.new(); p.top_level = true; add_child(p); _world.append(p)
	for n in LAYERS:
		var p := AudioStreamPlayer.new(); p.bus = &"Music" if n == "menu_music" else (&"OutsideAmb" if Sounds.T[n][5] else &"Ambience"); add_child(p)
		_layers[n] = {"player": p, "level": 0.0, "target": 0.0}
	_alarm.bus = &"UI"; add_child(_alarm)
	set_inside(inside); _volumes()
	Bus.settings_changed.connect(_volumes)
	Bus.ui_sound.connect(play_ui)
	Bus.toast.connect(func(_t, kind): if kind == "good": play_ui("notice") elif kind == "bad": play_ui("error"))
	Bus.alert_raised.connect(_on_alert)
	Bus.alert_cleared.connect(func(id): _alarms.erase(id))
	Bus.thunder.connect(_on_thunder)
	Bus.phase_changed.connect(_on_phase)
	Bus.crash.connect(_on_crash)
	Bus.emergency_started.connect(func(_ac, _k): play_ui("phone_ring"))
	Bus.game_state_changed.connect(func(s): if s != Game.State.SHIFT and s != Game.State.PAUSED: _alarms.clear(); _later.clear())

func _exit_tree() -> void:
	for p in find_children("*", "AudioStreamPlayer", true, false) + find_children("*", "AudioStreamPlayer3D", true, false): p.stop(); p.stream = null
	_streams.clear()

# ------------------------------------------------------------------ buses
func _bus(n: StringName, send: StringName) -> int:
	var i := AudioServer.get_bus_index(n)
	if i < 0:
		AudioServer.add_bus(); i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, n); AudioServer.set_bus_send(i, send)
	return i

func _make_buses() -> void:
	for n in [&"Radio", &"Ambience", &"Effects", &"UI"]: _bus(n, &"Master")
	if AudioServer.get_bus_index(&"RadioRx") >= 0: return
	var lim := AudioEffectHardLimiter.new(); lim.ceiling_db = -1.0; lim.release = 0.15; AudioServer.add_bus_effect(0, lim)
	# the receivers in the tower: nothing below or above what a radio carries. Each voice has an automatic level of its own in front of this (take_way): one for
	# all of them made every frequency equally loud, whatever its volume knob said, and pulled up the noise in every pause
	var rx := _bus(&"RadioRx", &"Radio")
	_band(rx, 200.0, 3700.0, false)
	_receiver(&"Ear")                    # for clips that are played without a RadioSpeaker (boss/around, boss/desk_top.gd)
	# the player's own voice in the headset: same microphone, no radio path
	var tx := _bus(&"RadioTx", &"Radio")
	_band(tx, 150.0, 6200.0, false); _squeeze(tx, -20.0, 2.5, 6.0)
	AudioServer.set_bus_volume_db(tx, -3.0)
	# other ways to an ear: the telephone, the red line (an old set on its own wire), the loudspeaker of the hall, somebody beside you
	var ph := _bus(&"Phone", &"Radio"); _band(ph, 300.0, 3300.0, true); _squeeze(ph, -24.0, 3.0, 8.5); _bite(ph, 0.26)
	var red := _bus(&"RedLine", &"Radio"); _band(red, 430.0, 2550.0, true); _squeeze(red, -26.0, 4.0, 10.0); _bite(red, 0.42)
	var hall := _bus(&"Hall", &"Radio"); _band(hall, 330.0, 4600.0, false); _squeeze(hall, -24.0, 3.0, 8.0); _bite(hall, 0.24)
	var slap := AudioEffectDelay.new(); slap.dry = 1.0; slap.tap1_delay_ms = 62.0; slap.tap1_level_db = -11.0; slap.tap1_pan = 0.5; slap.tap2_delay_ms = 118.0; slap.tap2_level_db = -15.0; slap.tap2_pan = -0.5; slap.feedback_active = false; AudioServer.add_bus_effect(hall, slap)
	var big := AudioEffectReverb.new(); big.room_size = 0.78; big.damping = 0.55; big.wet = 0.20; big.dry = 0.85; big.predelay_msec = 45.0; big.hipass = 0.15; AudioServer.add_bus_effect(hall, big)
	var room := _bus(&"Room", &"Radio"); _band(room, 85.0, 11000.0, false); _squeeze(room, -18.0, 1.8, 3.0)
	var near := AudioEffectReverb.new(); near.room_size = 0.24; near.damping = 0.72; near.wet = 0.075; near.dry = 0.97; near.predelay_msec = 9.0; AudioServer.add_bus_effect(room, near)
	for b in [[&"Outside", &"Effects"], [&"OutsideAmb", &"Ambience"]]:
		var i := _bus(b[0], b[1]); var f := AudioEffectLowPassFilter.new(); f.db = AudioEffectFilter.FILTER_12DB; f.resonance = 0.4
		AudioServer.add_bus_effect(i, f); _lp.append(f)
	_bus(&"Music", &"Ambience")

func _band(bus: int, lo: float, hi: float, steep: bool) -> void:
	var h := AudioEffectHighPassFilter.new(); h.cutoff_hz = lo; h.resonance = 0.8; var l := AudioEffectLowPassFilter.new(); l.cutoff_hz = hi; l.resonance = 0.8
	h.db = AudioEffectFilter.FILTER_24DB if steep else AudioEffectFilter.FILTER_12DB; l.db = h.db
	AudioServer.add_bus_effect(bus, h); AudioServer.add_bus_effect(bus, l)

## Evens out the level. ratio is the true one: the engine counts every decibel over the threshold 2.08 times, so its own number has to be smaller
## (its 5:1 would make loud words softer than quiet ones).
func _squeeze(bus: int, from_db: float, ratio: float, gain: float, attack_ms := 3.0, release_ms := 95.0) -> void:
	var c := AudioEffectCompressor.new(); c.threshold = from_db; c.ratio = 1.0 / (1.0 - (1.0 - 1.0 / ratio) / 2.08136898); c.gain = gain; c.attack_us = attack_ms * 1000.0; c.release_ms = release_ms; AudioServer.add_bus_effect(bus, c)

## Overdrive, 0.1 barely .. 0.5 a microphone that is shouted into; louder peaks are bent, the level stays.
func _bite(bus: int, drive: float) -> void:
	var d := AudioEffectDistortion.new(); d.mode = AudioEffectDistortion.MODE_ATAN; d.keep_hf_hz = 16000.0; AudioServer.add_bus_effect(bus, d); _set_bite(d, drive)
static func _set_bite(d: AudioEffectDistortion, drive: float) -> void:
	var m := pow(10.0, drive * drive * 3.0) - 0.999; d.drive = drive; d.pre_gain = 0.0; d.post_gain = clampf(linear_to_db(atan(m) * (1.0 + drive * 8.0) / atan(m * 0.5) * 0.5), 0.0, 60.0)

# ------------------------------------------------------------------ ways: one for every voice that can be on the air at the same time
## Microphone and transmitter of one speaker, a bus of its own: band, presence, automatic level, overdrive, band again. Returns its name.
## tune_way() makes it the set of whoever talks now; free_way() gives it back. Behind it stands the receiver of this one voice, another bus (set_of):
## hiss and clicks join there, it evens out the level, and level_way() says how loud this frequency is, words and noise alike.
func take_way() -> StringName:
	if not _free_ways.is_empty(): return _free_ways.pop_back()
	_way_count += 1
	var n := StringName("Way%d" % _way_count); _receiver(set_of(n)); var i := _bus(n, set_of(n))       # the receiver first: a bus can only send to an older one
	var h := AudioEffectHighPassFilter.new(); h.db = AudioEffectFilter.FILTER_6DB; h.resonance = 0.5
	var eq := AudioEffectEQ10.new()
	var l := AudioEffectLowPassFilter.new(); l.db = AudioEffectFilter.FILTER_24DB; l.resonance = 0.8
	var h2 := AudioEffectHighPassFilter.new(); h2.db = AudioEffectFilter.FILTER_12DB; h2.resonance = 0.8
	for e in [h, eq]: AudioServer.add_bus_effect(i, e)
	_squeeze(i, -24.0, 3.0, 9.0, 2.0, 160.0); _bite(i, 0.41)          # harder than this and the cockpit is as loud as the words
	for e in [h2, l]: AudioServer.add_bus_effect(i, e)
	tune_way(n, {}); return n

func free_way(n: StringName) -> void:
	if AudioServer.get_bus_index(n) >= 0 and not _free_ways.has(n): send_way(n, &"RadioRx"); level_way(n, 0.0); _free_ways.append(n)

static func set_of(way: StringName) -> StringName: return StringName("Set" + String(way).trim_prefix("Way"))
func _receiver(n: StringName) -> void: _squeeze(_bus(n, &"RadioRx"), -19.0, 2.6, 2.0, 5.0, 220.0)

func level_way(n: StringName, db: float) -> void:
	var i := AudioServer.get_bus_index(set_of(n))
	if i >= 0 and absf(AudioServer.get_bus_volume_db(i) - db) > 0.05: AudioServer.set_bus_volume_db(i, db)

## set: lo, hi (Hz), presence (dB around 2 kHz), box (dB around 500 Hz: a hollow mask is above 0), drive (0.1..0.5)
func tune_way(n: StringName, set_: Dictionary) -> void:
	var i := AudioServer.get_bus_index(n)
	if i < 0: return
	var lo: float = set_.get("lo", 255.0); var hi: float = set_.get("hi", 3050.0); var pres: float = set_.get("presence", 2.5); var box: float = set_.get("box", 0.0)
	AudioServer.get_bus_effect(i, 0).cutoff_hz = lo * 0.6
	var eq: AudioEffectEQ10 = AudioServer.get_bus_effect(i, 1)
	for b in [[4, box], [5, pres * 0.4], [6, pres], [7, pres * 0.5]]: eq.set_band_gain_db(b[0], b[1])
	_set_bite(AudioServer.get_bus_effect(i, 3), set_.get("drive", 0.41))
	AudioServer.get_bus_effect(i, 4).cutoff_hz = lo; AudioServer.get_bus_effect(i, 5).cutoff_hz = hi

## Which receiver of the tower the voice comes out of: RadioRx, or the spare set or the loudspeaker of the desk
func send_way(n: StringName, to: StringName) -> void:
	var i := AudioServer.get_bus_index(set_of(n))
	if i >= 0 and AudioServer.get_bus_send(i) != to: AudioServer.set_bus_send(i, to)

func _volumes() -> void:
	for b in [[&"Master", "audio/master"], [&"Radio", "audio/radio"], [&"Ambience", "audio/ambience"], [&"Effects", "audio/effects"]]:
		var i := AudioServer.get_bus_index(b[0]); var v := clampf(float(Settings.get_v(b[1])), 0.0, 1.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.00001))); AudioServer.set_bus_mute(i, v <= 0.001) # squared: even steps to the ear

## How much building there is between the player and the airfield.
func set_inside(muffled: float) -> void:
	inside = clampf(muffled, 0.0, 1.0)
	for f in _lp: f.cutoff_hz = 18000.0 * pow(0.022, inside) # 18 kHz open, 1.2 kHz behind glass, 400 Hz in the radar room
	for n in [&"Outside", &"OutsideAmb"]: AudioServer.set_bus_volume_db(AudioServer.get_bus_index(n), -5.0 * inside - 20.0 * smoothstep(0.8, 1.0, inside))

# ------------------------------------------------------------------ sounds
func _resolve(n: String, ui := false) -> String:
	if ui and Sounds.T.has("ui_" + n): return "ui_" + n
	if Sounds.T.has(n): return n
	if Sounds.ALIAS.has(n): return Sounds.ALIAS[n]
	if Sounds.T.has("ui_" + n): return "ui_" + n
	if not _missing.has(n): _missing[n] = true; push_warning("Audio: no sound called '%s' (see audio/sounds.gd)" % n)
	return ""

## The stream for a sound name (a random variant where there are several), null when it does not exist.
func sound(name_: String) -> AudioStream:
	var n := _resolve(name_)
	if n == "": return null
	var d: Array = Sounds.T[n]
	var f: String = n if d[1] == 0 else "%s_%d" % [n, randi() % int(d[1]) + 1]
	if not _streams.has(f):
		var path: String = DIR + f + "." + d[0]
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s == null and not _missing.has(f): _missing[f] = true; push_warning("Audio: missing file " + path)
		_keep(f, s, d[2])
	return _streams[f]
func _keep(f: String, s: AudioStream, loop: bool) -> void:
	if s is AudioStreamOggVorbis: s.loop = loop
	_streams[f] = s

## Every sound is read from the disk in the background when the first shift has begun, one after the other: the first engine that starts must not hold up a picture.
var _ahead: Variant = null               ## [[file, extension, loop], ...] still to read
var _reading := []
func _read_ahead() -> void:
	if _ahead == null:
		_ahead = []
		for n: String in Sounds.T:
			for i in maxi(1, int(Sounds.T[n][1])): _ahead.append([n if Sounds.T[n][1] == 0 else "%s_%d" % [n, i + 1], Sounds.T[n][0], Sounds.T[n][2]])
	if not _reading.is_empty():
		var path: String = DIR + _reading[0] + "." + _reading[1]; var at := ResourceLoader.load_threaded_get_status(path)
		if at == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		if at == ResourceLoader.THREAD_LOAD_LOADED: var s: AudioStream = ResourceLoader.load_threaded_get(path); if not _streams.has(_reading[0]): _keep(_reading[0], s, _reading[2])
		_reading = []
	while _reading.is_empty() and not _ahead.is_empty():
		var q: Array = _ahead.pop_front(); var path: String = DIR + q[0] + "." + q[1]
		if not _streams.has(q[0]) and ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK: _reading = q

func _too_soon(n: String, ms: int) -> bool:
	var t := Time.get_ticks_msec()
	if t - int(_last_played.get(n, -1000)) < ms: return true
	_last_played[n] = t
	return false

func play_ui(name_: String, vol_db := 0.0) -> void:
	var n := _resolve(name_, true)
	if not live or n == "" or _too_soon(n, 90 if n == "ui_hover" else 35): return
	var s := sound(n)
	if s == null: return
	var p := _ui[0]
	for q in _ui:
		if not q.playing: p = q; break
		if q.get_playback_position() > p.get_playback_position(): p = q
	p.stream = s; p.volume_db = Sounds.T[n][3] + vol_db; p.pitch_scale = randf_range(0.985, 1.015) if n in ["ui_click", "ui_hover", "ui_strip"] else 1.0
	p.play()

func play_at(name_: String, pos: Vector3, vol_db := 0.0, pitch := 1.0) -> AudioStreamPlayer3D:
	var n := _resolve(name_)
	if not live or n == "" or _too_soon(n, 30): return null
	var s := sound(n)
	if s == null: return null
	var p: AudioStreamPlayer3D = null
	for q in _world:
		if not q.playing: p = q; break
	if p == null: # full: the one closest to its end gives way
		p = _world[0]
		for q in _world:
			if q.stream.get_length() - q.get_playback_position() < p.stream.get_length() - p.get_playback_position(): p = q
	_setup(p, n); p.stream = s; p.volume_db += vol_db
	p.pitch_scale = pitch * (randf_range(0.95, 1.05) if Sounds.T[n][1] > 0 else 1.0)
	p.global_position = pos; p.play()
	return p

func loop_at(name_: String, node: Node3D) -> AudioStreamPlayer3D:
	var n := _resolve(name_)
	var p := AudioStreamPlayer3D.new()
	if n != "": _setup(p, n); p.stream = sound(n); p.autoplay = live
	node.add_child(p)
	return p

func _setup(p: AudioStreamPlayer3D, n: String) -> void:
	var d: Array = Sounds.T[n]
	p.volume_db = d[3]; p.unit_size = d[4]; p.max_db = 3.0; p.bus = &"Outside" if d[5] else &"Effects"
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = 3800.0 if d[5] else 9000.0; p.attenuation_filter_db = -26.0 if d[5] else -12.0
	p.max_distance = 0.0 if d[5] else 45.0

## Plays a world sound after the time it needs to reach the player.
func play_far(name_: String, pos: Vector3, vol_db := 0.0, pitch := 1.0) -> void:
	if not live: return
	_later.append({"t": minf(listener.distance_to(pos) / SOUND_SPEED, 14.0), "do": play_at.bind(name_, pos, vol_db, pitch)})

func attach_aircraft(ac: Aircraft, node: Node3D) -> Node3D:
	var s := AircraftSound.new(); s.name = "EngineSound"; s.ac = ac
	node.add_child(s); _craft.append(s)
	s.tree_exiting.connect(func(): _craft.erase(s))
	return s

func detach_aircraft(ac: Aircraft) -> void:
	for s in _craft.duplicate():
		if s.ac == ac: s.queue_free()

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if not live: return
	var cam := get_viewport().get_camera_3d()
	if cam != null: listener = cam.global_position
	for i in range(_later.size() - 1, -1, -1):
		_later[i].t -= delta
		if _later[i].t <= 0.0: var f: Callable = _later[i].do; _later.remove_at(i); f.call()
	_ambience(delta); _run_alarms(delta)
	if Game.state == Game.State.SHIFT and (_ahead == null or not _reading.is_empty() or not _ahead.is_empty()): _read_ahead()
	_craft_t -= delta
	if _craft_t <= 0.0: _craft_t = 0.25; _choose_craft(); _find_siren()

func _ambience(delta: float) -> void:
	var on := Game.state == Game.State.SHIFT or Game.state == Game.State.PAUSED
	var wx: WeatherState = Sim.wx
	var duck := 0.35 if Game.state == Game.State.PAUSED else (1.0 if on else 0.0)
	var radar := smoothstep(0.82, 0.95, inside); var cab := smoothstep(0.2, 0.5, inside) * (1.0 - radar); var out := 1.0 - smoothstep(0.1, 0.6, inside)
	var blow := clampf(wx.wind_kt / 28.0, 0.0, 1.0)
	var gust := 1.0 if wx.gust_kt < wx.wind_kt + 4.0 else 0.85 + 0.3 * sin(Time.get_ticks_msec() * 0.00071) * sin(Time.get_ticks_msec() * 0.00023)
	var rain := wx.precip_rate if wx.precip == "rain" else 0.0
	_aim("room_tower", cab * duck); _aim("room_radar", radar * duck)
	_aim("wind_glass", cab * pow(blow, 1.3) * gust * duck)
	_aim("wind_outside", (0.25 + 0.9 * blow) * gust * (duck if on else 0.35))
	_aim("rain_light", (cab + 0.35 * out) * smoothstep(0.0, 0.3, rain) * (1.0 - 0.6 * smoothstep(0.5, 1.0, rain)) * duck)
	_aim("rain_heavy", (cab + 0.6 * out + 0.06 * radar) * smoothstep(0.35, 1.0, rain) * duck)
	_aim("apron", duck if on else 0.4)
	_aim("menu_music", 0.0 if on else (1.0 if Game.state == Game.State.MENU else 0.6))
	for n in _layers:
		var l: Dictionary = _layers[n]; var p: AudioStreamPlayer = l.player
		l.level = move_toward(l.level, l.target, delta * (0.35 if n == "menu_music" else 0.8))
		if l.level < 0.003:
			if p.playing: p.stop()
			continue
		p.volume_db = Sounds.T[n][3] + linear_to_db(l.level)
		if not p.playing:
			if p.stream == null: p.stream = sound(n)
			if p.stream != null: p.play(0.0 if n == "menu_music" else randf() * p.stream.get_length() * 0.9)

func _aim(n: String, v: float) -> void:
	_layers[n].target = clampf(v, 0.0, 1.2)

## Only the aircraft that matter to the ear get voices.
func _choose_craft() -> void:
	var most: int = [5, 8, 10, 14][clampi(Settings.quality(), 0, 3)]
	for s in _craft: s.estimate(listener)
	var l := _craft.duplicate(); l.sort_custom(func(a, b): return a.loudness > b.loudness)
	for i in l.size(): l[i].set_active(i < most and l[i].loudness > -52.0)

func _find_siren() -> void:
	var best = null; var bd := INF
	for v in Sim.vehicles if Game.state == Game.State.SHIFT else []: # they stand where they are after the shift, and while the game is paused
		if not v is Dictionary or str(v.get("kind", "")) != "fire" or not v.get("lights", false): continue
		var d := listener.distance_squared_to(v.pos)
		if d < bd: bd = d; best = v
	if best == null:
		if _siren != null and _siren.playing: _siren.stop()
		return
	if _siren == null: _siren = AudioStreamPlayer3D.new(); _siren.top_level = true; add_child(_siren); _setup(_siren, "siren"); _siren.stream = sound("siren")
	_siren.global_position = best.pos + Vector3.UP * 3.0
	if not _siren.playing: _siren.play()

# ------------------------------------------------------------------ events
func _on_phase(ac: Aircraft, _old: int, new: int) -> void:
	if new != Aircraft.Phase.LANDING_ROLL: return
	var sz: float = ac.perf().size
	play_far("touchdown", ac.pos, lerpf(-9.0, 2.0, (sz - 1.0) / 3.0), lerpf(1.25, 0.88, (sz - 1.0) / 3.0))

func _on_thunder(pos: Variant) -> void:
	if not live: return
	var p: Vector3 = pos if pos is Vector3 else listener + Vector3(4000, 800, -3000)
	var d := listener.distance_to(p)
	_later.append({"t": minf(d / SOUND_SPEED, 14.0), "do": func(): play_at("thunder", p, clampf(4.0 - d / 1500.0, -14.0, 4.0) + 20.0 * log(maxf(d, 800.0) / 800.0) / log(10.0), clampf(1.1 - d / 20000.0, 0.75, 1.1))})

func _on_crash(_a: Variant, _b: Variant, pos: Variant) -> void:
	if not live: return
	if pos is Vector3: play_far("crash_boom", pos)
	_later.append({"t": 3.5, "do": play_ui.bind("phone_ring")})

## Alarm sounds by alert kind; "info" alerts are silent and emergencies already ring the crash phone.
func _on_alert(a: Dictionary) -> void:
	var k := str(a.get("kind", "")).to_lower(); var level := str(a.get("level", "")).to_lower(); var id: Variant = a.get("id", k)
	if level == "info" or k in ["emergency", "crash"]: return
	var s := "caution_chime"
	if k.contains("incursion"): s = "incursion_alarm"
	elif level != "caution" and ["conflict", "separation", "altitude", "terrain", "wake", "collision"].any(func(w): return k.contains(w)): s = "conflict_alert"
	if _alarms.get(id, {}).get("sound", "") == s: return
	_alarms[id] = {"sound": s, "t": 0.0, "n": 0}

## Alarms sound three times, then remind now and then until the alert clears.
func _run_alarms(delta: float) -> void:
	if Game.state != Game.State.SHIFT: return
	for id in _alarms:
		var a: Dictionary = _alarms[id]; a.t -= delta
		if a.t > 0.0 or _alarm.playing: continue
		var chime: bool = a.sound == "caution_chime"
		if chime and a.n >= 1: a.t = INF; continue
		_alarm.stream = sound(a.sound); a.n += 1; a.t = 1.0 if a.n < 3 else 12.0
		if _alarm.stream == null: continue
		_alarm.volume_db = Sounds.T[a.sound][3] - (0.0 if a.n <= 3 else 5.0); _alarm.play()
