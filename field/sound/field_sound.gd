class_name FieldSound
extends Node3D
## What the airfield teams and the airport's machines sound like, each from its place and through the cab glass (bus "Outside", see audio/audio.gd).
## Files: tools/make_field_audio.py. Headless nothing is played, but `heard` and level() still answer.

## name: [extension, variants, loop, volume dB, distance at which it is as loud as recorded, "out" | "cab"]
const T := {
	"plough": ["ogg", 0, true, 3.0, 46.0, "out"], "brush": ["ogg", 0, true, 0.0, 34.0, "out"], "truck": ["ogg", 0, true, -4.0, 26.0, "out"], "sprayer": ["ogg", 0, true, -3.0, 26.0, "out"], "deice": ["ogg", 0, true, -4.0, 24.0, "out"],
	"bang": ["ogg", 3, false, 8.0, 150.0, "out"], "whistle": ["ogg", 0, false, 0.0, 70.0, "out"], "gull": ["ogg", 5, false, -4.0, 42.0, "out"], "goose": ["ogg", 4, false, -2.0, 60.0, "out"], "flutter": ["ogg", 0, false, -6.0, 24.0, "out"],
	"hum": ["ogg", 0, true, -8.0, 20.0, "out"], "drone": ["ogg", 0, true, -6.0, 26.0, "out"], "burst": ["ogg", 0, true, 2.0, 380.0, "out"], "hydrant": ["ogg", 0, true, -8.0, 14.0, "out"], "door": ["ogg", 0, false, -4.0, 26.0, "out"],
	"hotline": ["ogg", 0, true, -9.0, 1.6, "cab"],
}
const LOOPS_AT_ONCE := 9
const VOICES := 8
const DESK := Vector3(1.2, 50.9, 92.4)    ## where the hotline stands if nobody says otherwise

var heard: Array = []                   ## [name, place, simulated time]
var hotline_here := false                ## the red telephone (field/desk) rings by itself; true makes it ring from hotline_at
var hotline_at := DESK
var _want := {}                         ## key -> [name, position, 0..1]
var _players := {}                      ## key -> AudioStreamPlayer3D
var _gain := {}
var _shots: Array[AudioStreamPlayer3D] = []
var _streams := {}
var _later: Array = []
var _bangs := {}
var _ring := false
var _hotline: Variant = null            ## the script of field/desk/hotline.gd, if it is there

func _ready() -> void:
	name = "Sound"
	if ResourceLoader.exists("res://field/desk/hotline.gd"): var h: GDScript = load("res://field/desk/hotline.gd"); _hotline = h if h != null and h.can_instantiate() else null
	if not Audio.live: return
	for i in VOICES: var p := AudioStreamPlayer3D.new(); add_child(p); _shots.append(p)

func _exit_tree() -> void:
	for p in _players.values() + _shots: p.stop(); p.stream = null

func reset() -> void: heard.clear(); _later.clear(); _want.clear(); quiet()
func quiet() -> void:
	for k in _players: _players[k].stop()
	for p in _shots: p.stop()

static func path(n: String, i := 0) -> String: return "res://assets/audio/field_%s%s.%s" % [n, "" if T[n][1] == 0 else "_%d" % i, T[n][0]]
func stream(n: String) -> AudioStream:
	var p := path(n, randi() % maxi(1, T[n][1]) + 1)
	if not _streams.has(p):
		var s: AudioStream = load(p) if ResourceLoader.exists(p) else null
		if s is AudioStreamOggVorbis: s.loop = T[n][2]
		_streams[p] = s
	return _streams[p]

func _dress(p: AudioStreamPlayer3D, n: String) -> void:
	var d: Array = T[n]; p.volume_db = d[3]; p.unit_size = d[4]; p.max_db = 4.0; p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE; p.max_distance = 0.0 if d[5] == "out" else 40.0
	p.bus = &"Outside" if d[5] == "out" and AudioServer.get_bus_index(&"Outside") >= 0 else &"Effects"; p.attenuation_filter_cutoff_hz = 3800.0 if d[5] == "out" else 9000.0; p.attenuation_filter_db = -26.0 if d[5] == "out" else -12.0; p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED

func level(n: String) -> float:
	var v := 0.0
	for k in _want: if _want[k][0] == n: v = maxf(v, _want[k][2])
	return v

## One sound from a place; what is far away arrives later.
func play(n: String, at: Vector3, eye: Vector3, db := 0.0) -> void:
	heard.append([n, at, Sim.time])
	if heard.size() > 80: heard = heard.slice(30)
	if Audio.live: _later.append([minf(eye.distance_to(at) / 343.0, 12.0) if T[n][5] == "out" else 0.0, n, at, db])

func _shot(n: String, at: Vector3, db: float) -> void:
	var s := stream(n)
	if s == null: return
	var p := _shots[0]
	for q in _shots:
		if not q.playing: p = q; break
		if q.get_playback_position() > p.get_playback_position(): p = q
	p.stop(); _dress(p, n); p.stream = s; p.volume_db += db; p.pitch_scale = randf_range(0.94, 1.06); p.position = at; p.play()

func advance(f: AirportField, dt: float, w: FieldWorld, eye: Vector3) -> void:
	_want.clear(); var c := w.crews; var paused := dt <= 0.0
	for k in c.sounds: _want[k] = c.sounds[k]
	for t in w.ramp.trucks:
		if t.flow > 0.1: _want["deice%d" % t.side] = ["deice", t.aim, t.flow]
		elif t.way != null: _want["ramp%d" % t.side] = ["truck", t.v.pos, 0.6]
	for h in w.ramp.hoses: if h[0] != null and h[0].visible: _want.hydrant = ["hydrant", FieldProps.HYDRANT, 1.0]
	if f.has_power(): _want.hum = ["hum", FieldProps.SUBSTATION, 1.0 if not f.faults.has("feed_" + f.grid) else 0.4]
	if w.life.drone != null: _want.drone = ["drone", w.life.drone.position, 1.0]
	if w.burst.strength > 0.03 and w.burst.has_meta("b"): var b: Dictionary = w.burst.get_meta("b"); _want.burst = ["burst", Vector3(b.pos.x, 40, b.pos.y), w.burst.strength]
	for b in c.bangs:
		if not _bangs.has(b): _bangs[b] = true; play("whistle", b.from + Vector3(0, 8, 0), eye); play("bang", b.pos, eye)
	if c.bangs.is_empty(): _bangs.clear()
	for p in w.life.scared: play("flutter", p, eye)
	for id in w.life.flocks:
		var b: FieldLife.Flock = w.life.flocks[id]
		if b.cry <= 0.0: b.cry = randf_range(1.2, 4.0) if b.fear > 0.3 else randf_range(5.0, 16.0) * (1.0 if b.up > 0.4 else 2.0); play("gull" if b.kind == "gulls" else "goose", b.pos + Vector3(randf_range(-20, 20), 4.0 + 22.0 * b.up, randf_range(-20, 20)), eye, 0.0 if b.fear < 0.3 else 3.0)
	var hl: Variant = _hotline.main() if _hotline != null else null; var rings: bool = hl != null and not hl.up and hl.calls.any(func(q): return q.rings)
	if rings and hotline_here: _want.hotline = ["hotline", hotline_at, 1.0]
	if rings and not _ring: heard.append(["hotline", hotline_at, Sim.time])
	_ring = rings
	if not Audio.live or paused: if paused: for k in _players: _players[k].stream_paused = true
	if not Audio.live or paused: return
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= dt
		if _later[i][0] <= 0.0: var q: Array = _later.pop_at(i); _shot(q[1], q[2], q[3])
	# the loudest few loops at the ear get a player
	var keys := _want.keys(); keys.sort_custom(func(a, b): return _loud(a, eye) > _loud(b, eye)); keys = keys.slice(0, LOOPS_AT_ONCE)
	for k in keys:
		if not _players.has(k): var s := stream(_want[k][0]); if s == null: continue; var p := AudioStreamPlayer3D.new(); add_child(p); _dress(p, _want[k][0]); p.stream = s; _players[k] = p; _gain[k] = 0.0; p.play(randf() * s.get_length()) if s.get_length() > 1.0 else p.play()
	for k in _players.keys():
		var p: AudioStreamPlayer3D = _players[k]; p.stream_paused = false; var on: bool = k in keys; _gain[k] = move_toward(_gain[k], float(_want[k][2]) if on else 0.0, 0.03 + dt * 0.8)
		if on: p.position = _want[k][1]; p.volume_db = float(T[_want[k][0]][3]) + linear_to_db(maxf(_gain[k], 0.0003))
		elif _gain[k] <= 0.001: p.stop(); p.queue_free(); _players.erase(k); _gain.erase(k)

func _loud(k: String, eye: Vector3) -> float: var q: Array = _want[k]; return float(q[2]) * db_to_linear(T[q[0]][3]) * float(T[q[0]][4]) / maxf(eye.distance_to(q[1]), 1.0)
