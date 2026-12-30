class_name MachineFx
extends Node3D
## What the machine rooms sound and look like besides their switches: running pumps, the hiss of gas, smoke in the server hall, a leaking pipe and its puddle,
## diesel in the sight glass. Sounds: tools/make_machines_audio.py -> assets/machines/audio. Only the level the player is on is heard: the floors are concrete.

const DIR := "res://assets/machines/audio/"
## noise name of the works -> [file, dB]. "sys:" = assets/audio/sys_*, "plant:" = assets/plant/*
const ONCE := {"relay": ["sys:relay_1.wav", -13.0], "relay_big": ["sys:contactor.wav", -5.0], "contactor": ["sys:contactor.wav", -9.0], "breaker_trip": ["sys:breaker_trip.wav", -6.0], "fan_up": ["sys:fan_up.ogg", -14.0], "fan_down": ["sys:fan_down.ogg", -14.0],
	"server_beep": ["sys:server_beep.wav", -17.0], "door": ["door_close.ogg", -8.0], "valve": ["valve.wav", -11.0], "motor_start": ["motor_start.ogg", -8.0], "motor_stop": ["motor_stop.ogg", -10.0], "buzzer": ["buzzer.wav", -13.0], "hiss": ["hiss.ogg", -13.0],
	"drip": ["drip.wav", -20.0], "hum": ["hum.ogg", -13.0], "plug": ["plug.wav", -10.0], "static": ["static.ogg", -15.0], "gas": ["gas.ogg", -3.0]}
## where a noise comes from: panel and a point on it
const PLACES := {"lines": ["transformer", Vector3(0.9, 1.4, 0.4)], "transformer": ["transformer", Vector3(-0.4, 0.8, 0.9)], "fuel": ["fuel", Vector3(-0.2, 0.5, 1.7)], "strings": ["strings", Vector3(0, 1.4, 0.2)], "water": ["water", Vector3(-1.2, 0.8, 0.4)],
	"patch": ["patch_field", Vector3(0.1, 1.4, 0.4)], "racks": ["rack_d", Vector3(0, 1.2, 0.8)], "radios": ["tx", Vector3(0, 1.2, 0.8)], "radar": ["radar_cab", Vector3(0, 1.3, 0.5)], "fire": ["fire_panel", Vector3(0, 0, 0.1)], "fire_pump": ["fire_pump", Vector3(-0.3, 0.5, 0.5)],
	"doors": ["doors_cab", Vector3(0, 1.4, 0.2)], "weather": ["weather_cab", Vector3(0, 1.4, 0.2)], "cooling": ["hall_air1", Vector3(0, 0.6, 0.7)]}
## loop -> [file, dB, unit size, place, level, how loud (runs on the works), pitch or ""]
const LOOPS := {"hall": ["hall_air.ogg", -13.0, 5.0, "racks", "10", "pick(b.board.UPS, 1.0, 0.0)"], "hall2": ["hall_air.ogg", -17.0, 4.0, "cooling", "10", "pick(water.power(), 1.0, 0.0)"], "bell10": ["plant:bell.ogg", -11.0, 4.0, "fire", "10", "pick(fire.alarm != \"\" and not fire.silent, 1.0, 0.0)"],
	"pump": ["pumps.ogg", -13.0, 2.6, "water", "B", "pick(water.power() and water.pumps.works(), 0.4 + 0.6 * water.flow, 0.0)"], "chiller": ["chiller.ogg", -11.0, 4.0, "chillers", "B", "pick(water.chilling(), 1.0, 0.0)"], "trafo": ["sys:transformer.ogg", -16.0, 2.6, "transformer", "B", "pick(power.fed(), 0.5 + 0.5 * power.load_share(), 0.0)"],
	"gen2": ["sys:generator.ogg", -7.0, 5.0, "generator", "B", "pick(house.gen2_word() == \"green\", 1.0, 0.0)"], "fire_pump": ["pumps.ogg", -6.0, 4.0, "fire_pump", "B", "pick(fire.pump_run > 0.0, 1.0, 0.0)"], "bellB": ["plant:bell.ogg", -11.0, 4.0, "fire_pump", "B", "pick(fire.alarm != \"\" and not fire.silent, 1.0, 0.0)"]}

var made: Array = []                     ## the last noises: [name, place], for tests
var rooms: MachineRooms
var _streams := {}
var _loops := {}                         ## name -> [player or null, loudness 0..1, Callable]
var _smoke: CPUParticles3D
var _fog: CPUParticles3D
var _drops := {}
var _puddle: MeshInstance3D
var _glass: MeshInstance3D
var _t := 0.0
var _drip_t := 0.0

func setup(r: MachineRooms) -> void:
	rooms = r; name = "Fx"
	for n in LOOPS: _loops[n] = [null, 0.0, r.expression(LOOPS[n][5])]
	_smoke = RoomEffects._puff(46, 7.0, Vector3(0, 0.22, 0.10), 0.30, 1.5, Color(0.20, 0.20, 0.21, 0.34), 40.0); _smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; _smoke.emission_box_extents = Vector3(0.25, 0.5, 0.05)
	_smoke.transform = _at("rack_c", Vector3(0, 1.4, 0.85)); _smoke.gravity = Vector3(0, 0.03, 0); r.halls["10"].add_child(_smoke)
	_fog = RoomEffects._puff(110, 6.0, Vector3(0, -2.4, 0), 0.5, 2.6, Color(0.86, 0.90, 0.94, 0.20), 82.0); _fog.gravity = Vector3(0, -0.25, 0); _fog.damping_min = 0.6; _fog.damping_max = 1.2; _fog.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; _fog.emission_box_extents = Vector3(3.6, 0.05, 1.8); _fog.position = Vector3(0, 43.9, -3.4); r.halls["10"].add_child(_fog)
	for l in ["A", "B"]:
		var p := RoomEffects._puff(7, 0.55, Vector3(0, -0.3, 0), 0.020, 0.024, Color(0.75, 0.85, 0.92, 0.75), 4.0); p.gravity = Vector3(0, -9.8, 0); p.transform = Transform3D(Basis.IDENTITY, MachineRooms.xf(MachinePlaces.SPOTS["drip_" + l]).origin); _drops[l] = p; r.halls["B"].add_child(p)
	_puddle = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(2.6, 2.0); q.orientation = PlaneMesh.FACE_Y; _puddle.mesh = q; var m := ShaderMaterial.new(); m.shader = load("res://systems/machines/puddle.gdshader"); _puddle.material_override = m
	_puddle.position = MachineRooms.xf(MachinePlaces.SPOTS.puddle).origin + Vector3(0, 0.002, 0); _puddle.layers = 2; _puddle.visible = false; r.halls["B"].add_child(_puddle)
	_glass = MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 0.0108; c.bottom_radius = 0.0108; c.height = 1.0; c.radial_segments = 14; _glass.mesh = c; var a := StandardMaterial3D.new(); a.albedo_color = Color(0.72, 0.40, 0.10); a.roughness = 0.15; a.emission_enabled = true; a.emission = Color(0.55, 0.26, 0.05); a.emission_energy_multiplier = 0.25
	_glass.material_override = a; _glass.layers = 2; _glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; r.halls["B"].add_child(_glass)

func _at(panel: String, p: Vector3) -> Transform3D: return MachineRooms.xf(MachinePlaces.PANELS[panel].at) * Transform3D(Basis.IDENTITY, p)
func spot(where: String) -> Vector3:
	if where in ["chillers", "generator"]: return _at(where, Vector3(0, 0.9, 0.5)).origin
	var p: Array = PLACES.get(where, PLACES.racks); return _at(p[0], p[1]).origin

# ------------------------------------------------------------------ sound
func stream(n: String, loop := false) -> AudioStream:
	if not _streams.has(n):
		var path := "res://assets/audio/sys_" + n.substr(4) if n.begins_with("sys:") else ("res://assets/plant/" + n.substr(6) if n.begins_with("plant:") else ("res://assets/audio/" + n if n.begins_with("door_") else DIR + n))
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if s is AudioStreamOggVorbis: s = s.duplicate(); s.loop = loop
		_streams[n] = s
	return _streams[n]

func _player(n: String, db: float, unit: float, at: Vector3, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.stream = stream(n, loop); p.volume_db = db; p.unit_size = unit; p.max_db = 3.0; p.max_distance = 28.0; p.bus = &"Effects"; p.attenuation_filter_cutoff_hz = 9000.0; p.attenuation_filter_db = -10.0; p.position = at; add_child(p); return p

func heard(n: String, where: String) -> void:
	if n == "hiss" and where == "fire": n = "gas"
	made.append([n, where]); if made.size() > 60: made = made.slice(20)
	var s := rooms.sys
	if s != null and n == "relay_big" and is_instance_valid(s.screens): s.screens.flicker(0.4, 0.2); s.lights.dip(0.3, 0.2)
	if not Audio.live or Game.state != Game.State.SHIFT or not ONCE.has(n) or MachinePlaces.PANELS[PLACES.get(where, PLACES.racks)[0]].level != rooms.level: return
	var p := _player(ONCE[n][0], ONCE[n][1], 2.4, spot(where), false); p.pitch_scale = randf_range(0.97, 1.03); p.finished.connect(p.queue_free); p.play()

func level_changed() -> void:
	for n in _loops: if LOOPS[n][4] != rooms.level: _hush(n)
func new_shift() -> void:
	made.clear()
	for n in _loops: _hush(n)
func _hush(n: String) -> void:
	_loops[n][1] = 0.0
	if _loops[n][0] != null: _loops[n][0].queue_free(); _loops[n][0] = null

func tick(dt: float) -> void:
	_t += dt
	if not rooms.here(): return
	for n in LOOPS:
		var l: Array = LOOPS[n]; if l[4] != rooms.level: continue
		var want: float = float(_loops[n][2].call(null)) if Game.state == Game.State.SHIFT else 0.0; var k := move_toward(float(_loops[n][1]), want, dt / (0.1 if "bell" in n else 1.8)); _loops[n][1] = k
		if k < 0.004:
			if _loops[n][0] != null: _loops[n][0].queue_free(); _loops[n][0] = null
		elif Audio.live and stream(l[0], true) != null:
			if _loops[n][0] == null: _loops[n][0] = _player(l[0], -60.0, l[2], spot(l[3]), true); _loops[n][0].play(randf() * 2.0 if not "bell" in n else 0.0)
			_loops[n][0].volume_db = l[1] + linear_to_db(k); if not "bell" in n: _loops[n][0].pitch_scale = lerpf(0.6, 1.0, k)
	if rooms.level == "B":
		var w := rooms.works.water; var m: ShaderMaterial = _puddle.material_override
		m.set_shader_parameter("clock", fmod(_t, 600.0))
		if _wet(w): _drip_t -= dt; if _drip_t <= 0.0: _drip_t = randf_range(0.5, 0.9); heard("drip", "water")

func _wet(w: ColdWater) -> bool: return w.leak != "" and w.branch[w.leak] and w.bar > 0.15

## Five times a second, with the lamps.
func look() -> void:
	var w := rooms.works
	if rooms.level == "10": _smoke.emitting = w.fire.smoke.hall > 0.07; _smoke.speed_scale = 0.6 + 0.7 * minf(w.fire.smoke.hall, 1.0); _fog.emitting = w.fire.gas == "out"; return
	for l in _drops: _drops[l].emitting = w.water.leak == l and _wet(w.water)
	var m: ShaderMaterial = _puddle.material_override; _puddle.visible = w.water.puddle > 0.005; m.set_shader_parameter("amount", w.water.puddle); m.set_shader_parameter("dripping", 1.0 if _wet(w.water) else 0.0); var l: Variant = rooms.mats.get_mat("body").get_shader_parameter("room_l"); m.set_shader_parameter("light", (l if l is Vector3 else Vector3.ONE) * 0.5)
	var h := 0.88 * clampf(w.power.store / 2000.0, 0.0, 1.0); var foot := MachineRooms.xf(MachinePlaces.SPOTS.sight_glass).origin; _glass.scale.y = maxf(h, 0.001); _glass.position = foot + Vector3(0, h * 0.5, 0)

func _exit_tree() -> void:
	for c in get_children(): if c is AudioStreamPlayer3D: c.stop(); c.stream = null
