class_name AircraftSound
extends Node3D
## Engine sound of one aircraft, created by Audio.attach_aircraft(). Thrust, speed and distance drive the mix.
## What the player hears left the aircraft a moment ago: thrust is delayed by the travel time of sound, and pitch shifts with closing speed.

const HISTORY := 48                    ## samples of thrust, one every 0.25 s
var ac: Aircraft
var active := false
var loudness := -80.0                  ## estimate in dB at the listener
var _p := {}                           ## layer -> AudioStreamPlayer3D
var _gain := {}                        ## layer -> smoothed dB
var _hist: PackedFloat32Array = []
var _rev: PackedFloat32Array = []
var _ht := 0.0
var _dop := 1.0
var _db := 0.0                         ## size of the engines
var _kind := "jet"

func _ready() -> void:
	var t := ac.perf(); _kind = t.eng
	_db = {"L": -6.0, "M": 0.0, "H": 3.5}.get(t.wake, 0.0) - (2.5 if _kind == "jet_tail" else 0.0)
	position = Vector3(0, 2, 0); set_process(active)

func _layers() -> Array:
	match _kind:
		"prop": return ["turboprop"]
		"piston": return ["piston"]
	return ["jet_idle", "jet_takeoff", "jet_flyby", "reverse_thrust"]

func estimate(ear: Vector3) -> void:
	if not ac.engines_on: loudness = -80.0; return
	var d := maxf(ear.distance_to(global_position), 5.0)
	var src := -26.0 + 28.0 * pow(clampf(ac.thrust, 0.0, 1.0), 0.7) + (10.0 * ac.reverse) + _db
	if _kind == "piston": src -= 8.0
	if not ac.on_ground: src = maxf(src, -10.0 + _db)
	loudness = src - 20.0 * log(maxf(d / 280.0, 1.0)) / log(10.0)

func set_active(on: bool) -> void:
	if on == active: return
	active = on; set_process(on or _heard())
	if on:
		_hist.clear(); _rev.clear()
		for n in _layers():
			if not _p.has(n): _p[n] = Audio.loop_at(n, self); _p[n].autoplay = false
			_gain[n] = -60.0; _p[n].volume_db = -60.0
			if _p[n].stream != null: _p[n].play(randf() * _p[n].stream.get_length() * 0.9)

## A loop of this aircraft still runs.
func _heard() -> bool:
	for n in _p: if _p[n].playing: return true
	return false

func _process(delta: float) -> void:
	if not active and not _heard(): set_process(false); return      # out of earshot and faded out: nothing to do until it is chosen again
	var d := Audio.listener.distance_to(global_position)
	_ht -= delta
	if _ht <= 0.0 or _hist.is_empty():
		_ht = 0.25; _hist.append(ac.thrust); _rev.append(ac.reverse)
		if _hist.size() > HISTORY: _hist = _hist.slice(1); _rev = _rev.slice(1)
	var back := clampi(_hist.size() - 1 - int(d / Audio.SOUND_SPEED / 0.25), 0, _hist.size() - 1)
	var th := clampf(_hist[back], 0.0, 1.0); var rv := _rev[back]
	var vel := Units.dir(ac.track) * ac.gs * Units.MS_PER_KT + Vector3.UP * ac.vs * 0.00508
	var away := vel.dot((global_position - Audio.listener) / maxf(d, 1.0))
	_dop = lerpf(_dop, clampf(Audio.SOUND_SPEED / (Audio.SOUND_SPEED + away), 0.7, 1.45), minf(1.0, delta * 3.0))
	var quiet := -70.0 if not active or not ac.engines_on or Game.state != Game.State.SHIFT else 0.0
	var fast := clampf(ac.ias / 160.0, 0.0, 1.0) if not ac.on_ground else 0.0
	match _kind:
		"prop": _drive("turboprop", quiet + _db - 13.0 + 13.0 * th, (0.72 + 0.28 * th) * _dop, delta)
		"piston": _drive("piston", quiet + _db - 12.0 + 12.0 * th, (0.45 + 0.55 * th) * _dop, delta)
		_:
			_drive("jet_idle", quiet + _db - 9.0 + 5.0 * th - 8.0 * fast, (0.92 + 0.42 * th) * _dop, delta)
			_drive("jet_takeoff", quiet + _db - 34.0 + 35.0 * pow(maxf(th - 0.15, 0.0) / 0.85, 0.5), (0.86 + 0.14 * th) * _dop, delta)
			_drive("jet_flyby", quiet + _db - 40.0 + 34.0 * fast, (0.9 + 0.1 * th) * _dop, delta)
			_drive("reverse_thrust", quiet + _db - 40.0 + 40.0 * pow(clampf(rv * th * 1.6, 0.0, 1.0), 0.4) if rv > 0.02 else -70.0, _dop, delta)

func _drive(n: String, db: float, pitch: float, delta: float) -> void:
	if not _p.has(n): return
	var p: AudioStreamPlayer3D = _p[n]
	_gain[n] = lerpf(_gain[n], maxf(db, -70.0), minf(1.0, delta * 2.5))
	p.volume_db = _gain[n]; p.pitch_scale = clampf(pitch, 0.3, 2.0)
	if _gain[n] < -62.0 and db <= -60.0:
		if p.playing and not active: p.stop()
	elif not p.playing and p.stream != null and active: p.play(randf() * p.stream.get_length() * 0.9)
