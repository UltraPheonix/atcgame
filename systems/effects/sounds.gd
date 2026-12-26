class_name SysSounds
extends Node3D
## What the tower's machinery sounds like, each thing from where it stands. The hum of the building is the sum of what runs: pull a breaker
## and that part of it goes quiet. Walls and floors are one filtered bus: open in the equipment room, dull in the radar room, faint in the cab.
## Files: tools/make_system_audio.py. In headless runs nothing is played, but level() still answers.

## name: [extension, volume dB, distance at which it is as loud as recorded, "plant" | "cab" | "both"]
const T := {
	"rack": ["ogg", -15.0, 2.6, "plant"], "cooling": ["ogg", -12.0, 2.6, "plant"], "transformer": ["ogg", -25.0, 2.4, "plant"], "ups": ["ogg", -22.0, 1.6, "plant"], "generator": ["ogg", -9.0, 5.0, "both"], "rattle": ["ogg", -13.0, 2.2, "plant"], "whine": ["ogg", -23.0, 1.6, "plant"],
	"vent": ["ogg", -27.0, 4.0, "cab"], "alarm": ["ogg", -17.0, 2.0, "cab"],
	"relay_1": ["wav", -13.0, 2.0, "plant"], "relay_2": ["wav", -13.0, 2.0, "plant"], "contactor": ["wav", -6.0, 3.0, "both"], "breaker_trip": ["wav", -5.0, 3.0, "both"], "power_down": ["ogg", -3.0, 6.0, "both"], "power_up": ["ogg", -8.0, 5.0, "both"], "flicker": ["wav", -15.0, 4.0, "cab"],
	"fan_down": ["ogg", -13.0, 2.4, "plant"], "fan_up": ["ogg", -13.0, 2.4, "plant"], "server_beep": ["wav", -21.0, 2.0, "plant"], "ups_beep": ["wav", -19.0, 2.6, "both"],
	"gen_crank": ["ogg", -8.0, 4.0, "both"], "gen_start": ["ogg", -8.0, 5.0, "both"], "gen_fail": ["ogg", -8.0, 4.0, "both"], "gen_stop": ["ogg", -9.0, 5.0, "both"], "wiper": ["wav", -21.0, 3.0, "cab"], "radio_static": ["wav", -12.0, 1.5, "cab"],
}
const LOOPS := {"rack": "rack_a", "cooling": "cooling", "transformer": "main", "ups": "ups", "generator": "gen", "rattle": "cooling", "whine": "rack_a", "vent": "vent", "alarm": "alarm"}
const UP := {"rack": 3.0, "cooling": 4.0, "transformer": 0.3, "ups": 0.3, "generator": 2.6, "rattle": 5.0, "whine": 6.0, "vent": 5.0, "alarm": 0.02}      ## s to full
const DOWN := {"rack": 3.6, "cooling": 2.5, "transformer": 0.12, "ups": 0.15, "generator": 0.5, "rattle": 0.8, "whine": 0.8, "vent": 6.0, "alarm": 0.05}
const ALARM_S := 25.0                    ## the sounder gives up after this; the windows keep blinking
const VOICES := 7

var sys: TowerSystems
var heard: Array = []                    ## the last sounds made: [name, place, simulated time]
var _level := {}                         ## loop -> 0..1 now
var _want := {}
var _players := {}
var _shots: Array[AudioStreamPlayer3D] = []
var _streams := {}
var _filter: AudioEffectLowPassFilter
var _bus := -1
var _was := {"MAIN": true, "ESS": true}
var _alarm_t := 0.0
var _beep_t := 0.0
var _recent := {}

func setup(s: TowerSystems) -> void:
	sys = s; name = "Sounds"
	for n in LOOPS: _level[n] = 0.0; _want[n] = 0.0

func _ready() -> void:
	if not Audio.live: return
	_bus = AudioServer.get_bus_index(&"Plant")
	if _bus < 0:
		AudioServer.add_bus(); _bus = AudioServer.bus_count - 1; AudioServer.set_bus_name(_bus, &"Plant"); AudioServer.set_bus_send(_bus, &"Effects")
		_filter = AudioEffectLowPassFilter.new(); _filter.db = AudioEffectFilter.FILTER_12DB; _filter.resonance = 0.3; AudioServer.add_bus_effect(_bus, _filter)
	else: _filter = AudioServer.get_bus_effect(_bus, 0)
	for n in LOOPS: var p := AudioStreamPlayer3D.new(); _dress(p, n); p.position = sys.place(LOOPS[n]); add_child(p); _players[n] = p
	for i in VOICES: var p := AudioStreamPlayer3D.new(); add_child(p); _shots.append(p)

func _exit_tree() -> void:
	for p in _players.values() + _shots: p.stop(); p.stream = null

func stream(n: String) -> AudioStream:
	if not _streams.has(n):
		var path := "res://assets/audio/sys_%s.%s" % [n, T[n][0]]; var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s is AudioStreamOggVorbis and LOOPS.has(n): s.loop = true
		_streams[n] = s
	return _streams[n]

func _dress(p: AudioStreamPlayer3D, n: String) -> void:
	var d: Array = T[n]; p.stream = stream(n); p.volume_db = d[1]; p.unit_size = d[2]; p.max_db = 3.0; p.max_distance = 60.0; p.bus = &"Effects" if d[3] == "cab" else &"Plant"
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE; p.attenuation_filter_cutoff_hz = 9000.0; p.attenuation_filter_db = -10.0

func moved(n: String) -> void:
	for l in LOOPS: if LOOPS[l] == n and _players.has(l): _players[l].position = sys.place(n)

func level(n: String) -> float: return _level.get(n, 0.0)

func reset() -> void:
	heard.clear(); _was = {"MAIN": true, "ESS": true}; _alarm_t = 0.0; refresh()
	for n in LOOPS: _level[n] = _want[n]
	for p in _shots: p.stop()

func play(n: String, where: String, db := 0.0, pitch := 1.0) -> void:
	heard.append([n, where, Sim.time])
	if heard.size() > 60: heard = heard.slice(20)
	var key := n + str(sys._places.get(where, Building.SERVERS.get(where, [0, where])[1])); var ms := Time.get_ticks_msec()
	if ms - int(_recent.get(key, -1000)) < 260: return          # six fans that stop together sound like one
	_recent[key] = ms
	if _shots.is_empty() or Game.state != Game.State.SHIFT or stream(n) == null: return
	var p := _shots[0]
	for q in _shots:
		if not q.playing: p = q; break
		if q.get_playback_position() > p.get_playback_position(): p = q
	_dress(p, n); p.volume_db += db; p.pitch_scale = pitch * randf_range(0.97, 1.03); p.position = _where(where); p.play()

func _where(w: String) -> Vector3:
	if Building.SERVERS.has(w): return sys.place(Building.SERVERS[w][1])
	if Building.CIRCUITS.has(w): return sys.place("board")
	return {"building": sys.place("main"), "front": Vector3(0.0, 51.6, -7.4)}.get(w, sys.place(w))

## What the simulation reports. Switches that a hand moves have their own click in systems/hardware, so those stay silent here.
func event(n: String, where: String) -> void:
	match n:
		"power_down": play("power_down", "building")
		"breaker_trip": play("breaker_trip", where)
		"relay": play("relay_%d" % randi_range(1, 2), where)
		"relay_big": play("contactor", "transfer")
		"gen_crank": play("gen_crank", "gen")
		"gen_run": play("gen_start", "gen")
		"gen_stop": play("gen_fail" if sys.b.gen == Building.Gen.FAILED else "gen_stop", "gen")
		"fan_down", "fan_up": play(n, where, -2.0, 1.0 + 0.05 * sin(hash(where) % 10))
		"server_beep", "wiper", "flicker": play(n, where)

func refresh() -> void:
	var b := sys.b; var run := 0.0; var heat := 0.0
	for s in Building.SERVERS: if b.servers[s].state != Building.Srv.OFF and b.servers[s].state != Building.Srv.HOT: run += 1.0 / Building.SERVERS.size()
	heat = clampf((b.rack_temp - 24.0) / 16.0, 0.0, 1.0)
	_want.rack = run * (1.0 + 0.5 * heat)                                     # hot computers blow harder
	_want.cooling = 1.0 if b.live("cooling") and not b.faults.has("cooling") else 0.0
	_want.transformer = clampf(0.35 + b.load_kw.MAIN / 130.0, 0.0, 1.2) * (1.5 - 0.5 * sys.volts) if b.board.MAIN else 0.0
	_want.ups = (0.6 + 0.4 * float(b.on_battery())) if b.board.UPS else 0.0
	_want.generator = 1.0 if b.gen in [Building.Gen.WARM, Building.Gen.RUN, Building.Gen.COOL] else 0.0
	_want.vent = clampf(0.45 + absf(b.cab_temp - b.knobs.cab_temp) * 0.12, 0.0, 1.0) if b.live("hvac_cab") else 0.0
	_want.rattle = sys.trouble.rattle if _want.cooling > 0.0 else 0.0
	_want.whine = sys.trouble.whine if run > 0.0 else 0.0
	_want.alarm = 1.0 if _sounding() else 0.0
	for x in ["MAIN", "ESS"]:
		if b.board[x] and not _was[x] and (x == "MAIN" or not b.board.MAIN): play("power_up", "main")
		if _was[x] and not b.board[x] and x == "MAIN" and b.mains: play("power_down", "main")           # somebody pulled the big lever
		_was[x] = b.board[x]

func _sounding() -> bool:
	if sys.b.silenced or not sys.b.live("alarms"): return false
	for a in sys.b.alarms.values(): if not a.ack and a.level != "info" and Sim.time - _since(a) < ALARM_S: return true
	return false

func _since(a: Dictionary) -> float: return Sim.time - (sys.b._time - a.t)

## 0..1: how much machinery can be heard from the rooms upstairs, for the general room tone of audio/
func room_tone() -> float: return clampf(0.10 + 0.55 * _level.vent + 0.35 * minf(_level.rack, 1.0), 0.0, 1.0)

func tick(delta: float) -> void:
	var on := Game.state == Game.State.SHIFT
	for n in LOOPS:
		var w: float = _want[n]
		if _level[n] != w: _level[n] = move_toward(_level[n], w, delta / (UP[n] if w > _level[n] else DOWN[n]))
	if sys.b.on_battery() and on:
		_beep_t -= delta
		if _beep_t <= 0.0: _beep_t = 6.0 if sys.b.ups_minutes() < 6.0 else 20.0; play("ups_beep", "ups")
	else: _beep_t = 2.5
	if _players.is_empty(): return
	var show := 1.0 if on else (0.3 if Game.state == Game.State.PAUSED else 0.0); var ear := to_local(Audio.listener); var deep := ear.y < 49.2; var inroom := deep and ear.z > 4.1
	var cut := 15000.0 if inroom else (1500.0 if deep else 620.0); _filter.cutoff_hz = lerpf(_filter.cutoff_hz, cut, minf(1.0, delta * 5.0))
	AudioServer.set_bus_volume_db(_bus, lerpf(AudioServer.get_bus_volume_db(_bus), 0.0 if inroom else (-5.0 if deep else -9.0), minf(1.0, delta * 5.0)))
	for n in _players:
		var p: AudioStreamPlayer3D = _players[n]; var l: float = _level[n] * show
		if l < 0.004: if p.playing: p.stop()
		else:
			p.volume_db = T[n][1] + linear_to_db(l)
			if n in ["rack", "cooling", "generator"]: p.pitch_scale = lerpf(0.55, 1.0, clampf(_level[n], 0.0, 1.0)) + 0.06 * maxf(0.0, _level[n] - 1.0)
			if not p.playing and p.stream != null: p.play(randf() * p.stream.get_length() * 0.9 if n != "alarm" else 0.0)
	# the ordinary room tone of audio/ is mostly ventilation and computers: it fades with them
	var tone := linear_to_db(room_tone())
	for n in ["room_tower", "room_radar"]: if Audio._layers.has(n) and Audio._layers[n].player.playing: Audio._layers[n].player.volume_db += tone
