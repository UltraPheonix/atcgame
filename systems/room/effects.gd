class_name RoomEffects
extends Node3D
## What the hand-worked things of the room do besides the simulation: bells, the boiling kettle, water, the microwave, the wall radio, the washer spray.
## Sounds are made by tools/make_plant_audio.py -> assets/plant/*.ogg|wav; without sound (headless) everything else still happens.

const LOOPS := {"bell": -10.0, "kettle": -14.0, "water": -15.0, "microwave": -20.0, "music": -17.0, "klaxon": -9.0}
const ONCE := {"panel_open": -10.0, "panel_close": -8.0, "drawer": -13.0, "fridge_open": -13.0, "fridge_close": -11.0, "cover": -14.0, "take": -12.0, "slot": -8.0, "page": -14.0, "click": -14.0, "ding": -14.0, "ping": -14.0, "spray": -14.0, "kettle_click": -13.0}
const BOIL := 38.0                       ## s from cold to boiling
var room: SystemRoom
var warm := 0.0                          ## 0 cold .. 1 the kettle boils
var wave := 0.0                          ## s left in the microwave
var made: Array = []                     ## names of the last sounds, for tests
var _loops := {}
var _streams := {}
var _steam: CPUParticles3D
var _water: MeshInstance3D
var _water_mat: ShaderMaterial
var _spray: Array[CPUParticles3D] = []
var _food: OmniLight3D
var _dial: MeshInstance3D
var _dial_mat: StandardMaterial3D
var _fridge: MeshInstance3D
var _t := 0.0

func setup(r: SystemRoom) -> void:
	room = r; name = "Effects"; r.state_changed.connect(_on_state)

func _spot(n: String) -> Transform3D: return SystemPlaces.xf(SystemPlaces.SPOTS[n])

func _ready() -> void:
	_steam = _puff(18, 1.7, Vector3(0, 0.34, 0), 0.035, 0.13, Color(1, 1, 1, 0.10), 14.0); _steam.transform = Transform3D(Basis.IDENTITY, _spot("kettle_steam").origin); add_child(_steam)
	var c := CylinderMesh.new(); c.top_radius = 0.0052; c.bottom_radius = 0.0034; c.radial_segments = 14; c.rings = 24; c.cap_top = false; c.cap_bottom = false; var a := _spot("water").origin; var e := _spot("water_end").origin; c.height = a.y - e.y
	_water = MeshInstance3D.new(); _water.mesh = c; _water_mat = ShaderMaterial.new(); _water_mat.shader = load("res://systems/room/water.gdshader"); _water.material_override = _water_mat; _water.position = (a + e) * 0.5; _water.layers = 2; _water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _water.visible = false; add_child(_water)
	_food = OmniLight3D.new(); _food.layers = 3; _food.position = _spot("microwave_light").origin; _food.omni_range = 0.9; _food.light_energy = 0.0; _food.light_color = Color(1.0, 0.84, 0.55); _food.visible = false; add_child(_food)
	_dial_mat = StandardMaterial3D.new(); _dial_mat.albedo_color = Color(0.16, 0.12, 0.05); _dial_mat.emission_enabled = true; _dial_mat.emission = Color(1.0, 0.66, 0.24); _dial_mat.emission_energy_multiplier = 0.0
	_dial = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.050, 0.010); _dial.mesh = q; _dial.material_override = _dial_mat; _dial.transform = _spot("radio_dial"); _dial.layers = 2; _dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_dial)
	_fridge = MeshInstance3D.new(); var f := QuadMesh.new(); f.size = Vector2(0.55, 0.69); _fridge.mesh = f; _fridge.material_override = room.mats_out.get_mat("fridge"); _fridge.transform = _spot("fridge_inside"); _fridge.layers = 2; _fridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _fridge.visible = false; add_child(_fridge)

static func _puff(n: int, life: float, v: Vector3, s0: float, s1: float, col: Color, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new(); p.emitting = false; p.amount = n; p.lifetime = life; p.direction = v.normalized(); p.initial_velocity_min = v.length() * 0.7; p.initial_velocity_max = v.length() * 1.2; p.spread = spread; p.gravity = Vector3(0, 0.12, 0); p.scale_amount_min = s0; p.scale_amount_max = s0 * 1.5
	var c := Curve.new(); c.max_value = 4.0; c.add_point(Vector2(0, 0.6)); c.add_point(Vector2(1, s1 / s0)); p.scale_amount_curve = c; var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.15, 1.0]); g.colors = PackedColorArray([Color(col, 0.0), col, Color(col, 0.0)]); p.color_ramp = g; p.angle_max = 360.0
	var q := QuadMesh.new(); q.size = Vector2.ONE; var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true; m.proximity_fade_enabled = true; m.proximity_fade_distance = 0.06
	var t := GradientTexture2D.new(); var h := Gradient.new(); h.offsets = PackedFloat32Array([0.0, 0.5, 1.0]); h.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)]); t.gradient = h; t.width = 64; t.height = 64; t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); m.albedo_texture = t
	q.material = m; p.mesh = q; p.layers = 2; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; return p

# ------------------------------------------------------------------ sound
func stream(n: String, loop := false) -> AudioStream:
	if not _streams.has(n):
		var s: AudioStream = null
		for e in ["ogg", "wav"]: var p := "res://assets/plant/%s.%s" % [n, e]; if s == null and ResourceLoader.exists(p): s = load(p)
		if s is AudioStreamOggVorbis: s.loop = loop
		_streams[n] = s
	return _streams[n]

func _player(n: String, db: float, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.stream = stream(n, loop); p.volume_db = db; p.unit_size = 1.8 if not n in ["bell", "klaxon"] else 3.2; p.max_db = 3.0; p.max_distance = 45.0; p.bus = &"Effects"; p.attenuation_filter_cutoff_hz = 9000.0; p.attenuation_filter_db = -10.0; add_child(p); return p

func once(n: String, at: Vector3) -> void:
	made.append(n); if made.size() > 40: made = made.slice(20)
	if not Audio.live or not ONCE.has(n) or stream(n) == null: return
	var p := _player(n, ONCE[n], false); p.global_position = at; p.pitch_scale = randf_range(0.97, 1.03); p.finished.connect(p.queue_free); p.play()

func loop(n: String, on: bool, at: Vector3, pitch := 1.0) -> void:
	if on == _loops.has(n):
		if on and _loops[n] != null: _loops[n].pitch_scale = pitch
		return
	if not on:
		if _loops[n] != null: _loops[n].queue_free()
		_loops.erase(n); return
	_loops[n] = null; made.append(n)
	if not Audio.live or stream(n, true) == null: return
	var p := _player(n, LOOPS[n], true); p.global_position = at; p.pitch_scale = pitch; _loops[n] = p; p.play()

func sounding(n: String) -> bool: return _loops.has(n)
func ding(panel: String) -> void: once("ding", room.panels[panel].global_position)
func part(p: RoomPart, on: bool) -> void:
	var n := "cover"
	match p.d.get("sound", p.kind):
		"door_open": Audio.play_at("door_open" if on else "door_close", p.global_position + Vector3(0, 1, 0)); made.append("door"); return
		"panel_door": n = "panel_open" if on else "panel_close"
		"fridge": n = "fridge_open" if on else "fridge_close"
		"drawer": n = "drawer"
		"lid": return
	once(n, p.global_position)

# ------------------------------------------------------------------ state
func _on_state(k: String, v: Variant) -> void:
	match k:
		"microwave": wave = 30.0 if v else 0.0; once("click", _spot("microwave_light").origin)
		"kettle": once("kettle_click", _spot("kettle").origin)
		"tap": _water.visible = v
		"washer": _wash(v)

func _process(dt: float) -> void:
	if room.b == null: return
	var b := room.b; var power := b.live("sockets"); _t += dt
	# kettle: heats only with electricity, clicks off when it boils and stays hot for a while
	if room.state.kettle and power:
		warm = minf(1.0, warm + dt / BOIL)
		if warm >= 1.0: room.put("kettle", false)
	else: warm = maxf(0.0, warm - dt / 300.0)
	loop("kettle", room.state.kettle and power and warm > 0.12, _at("kettle"), 0.75 + 0.35 * warm); _steam.emitting = warm > 0.72; _steam.speed_scale = 0.4 + 0.9 * (warm if room.state.kettle else warm * 0.6)
	loop("water", room.state.tap, _at("water_end")); if _water.visible: _water_mat.set_shader_parameter("clock", fmod(_t, 100.0))
	if wave > 0.0:
		if not power: wave = 0.0; room.put("microwave", false)
		else:
			wave -= dt
			if wave <= 0.0: room.put("microwave", false); once("ping", _at("microwave_light"))
	room.state.microwave_left = ceili(maxf(wave, 0.0))
	_food.visible = wave > 0.0; _food.light_energy = 0.5 + 0.02 * sin(_t * 40.0); loop("microwave", wave > 0.0, _at("microwave_light"))
	var playing: bool = room.state.music and power; loop("music", playing, _at("music")); _dial_mat.emission_energy_multiplier = move_toward(_dial_mat.emission_energy_multiplier, 1.6 if playing else 0.0, dt * 4.0)
	var fd: RoomPart = room.parts.fridge_door; _fridge.visible = fd.open_k > 0.0
	if _fridge.visible: var m: ShaderMaterial = _fridge.material_override; m.set_shader_parameter("lamp", 1.0 if power else 0.0); m.set_shader_parameter("room", _cab_light() * 0.35)
	var ring := room.bells(); loop("bell", ring, _nearest(["fire_cab", "fire_radar", "fire_equipment"])); loop("klaxon", room.state.crash, room.panels.crash_box.global_position)
	for n in _loops: if _loops[n] != null: _loops[n].stream_paused = Game.state != Game.State.SHIFT      # quiet in the pause and under the report; the music goes on where it was

func _at(spot: String) -> Vector3: return room.global_transform * _spot(spot).origin if room.is_inside_tree() else _spot(spot).origin
func _cab_light() -> Vector3:
	var m: Material = room.mats_out.inner.get("body"); var out := Vector3(0.10, 0.10, 0.10); if m == null: return out
	for k in [["sky_l", 0.35], ["room_l", 0.4]]: var v: Variant = m.get_shader_parameter(k[0]); if v is Vector3: out += v * k[1]
	return out
func _nearest(ids: Array) -> Vector3:
	var ear := Audio.listener; var best: Vector3 = room.panels[ids[0]].global_position
	for i in ids: var p: Vector3 = room.panels[i].global_position; if p.distance_squared_to(ear) < best.distance_squared_to(ear): best = p
	return best

## Six jets on the lower frame of the three windows with wipers.
func _wash(on: bool) -> void:
	if on and _spray.is_empty():
		for i in [7, 0, 1]:
			var f: Transform3D = SysWindows.glass_frame(i, 0.05)
			for x in [-1.36, 1.36]: var p := _puff(26, 0.55, Vector3(0, 4.2, 0), 0.03, 0.10, Color(0.86, 0.92, 1.0, 0.16), 24.0); p.gravity = Vector3(0, -9.8, 0); p.transform = f * Transform3D(Basis.IDENTITY, Vector3(x, 0.06, 0)); add_child(p); _spray.append(p)
	for p in _spray: p.emitting = on
	if on: once("spray", room.global_transform * Vector3(0, 51.2, -7.2))
