class_name RadioTalker
extends Node
## Voices that do not come over the frequency: a colleague in the room, somebody on the telephone or the red line, the loudspeaker of the hall.
## The same people have the same voice here as on the radio (RadioCast.PEOPLE).
##
##   RadioTalker.say("walter", "Can you take Ground for a minute?", &"room", mouth)     who: id, name or place, see RadioCast.staff()
##       way  &"room" clear, from where the person is: at = Vector3, Node3D or a Callable that gives the place of the mouth (else beside the listener)
##            &"phone" the telephone   &"red" the red line   &"hall" loudspeaker with a gong before it
##       urgent = true: tense, and before everybody who is still waiting. One after another speaks on each way.
##   Returns false when nobody will be heard (voices switched off, fast forward, no sound): the words on the screen have to do.
##   RadioTalker.mouth("walter")   0..1, how far the mouth of that person is open now, on whatever way he talks, the radio too. For the figures.
##   RadioTalker.busy(way)  RadioTalker.hush(way)  "" = all
## Text is written as on the screen ("Runway 27L closed at 14:30"); figures become words by themselves.

const WAYS := {&"room": [&"Room", -5.0], &"phone": [&"Phone", -5.0], &"red": [&"RedLine", -4.0], &"hall": [&"Hall", -5.0]}      ## bus, dB
const PACE := {&"room": 0.78, &"phone": 0.82, &"red": 0.92, &"hall": 0.80}
const OUTSIDE := ["ops1", "electric", "ramp", "tug", "fence", "guard", "fuel"]
const TOO_LATE := 14.0               ## s: what could not be said by then is no longer said
const POLITE := 6.0                  ## s a colleague in the room waits for the frequency to be quiet

class Lane:
	var way: StringName
	var queue: Array = []             ## [{who, id, key, at, text, urgent, t}]
	var cur := {}
	var player: Node                  ## AudioStreamPlayer or AudioStreamPlayer3D
	var hum := AudioStreamPlayer.new()
	var behind := AudioStreamPlayer.new()
	var rest := 0.0                   ## s before the next one begins
	var gong := false

static var _me: RadioTalker
var lanes := {}

static func me() -> RadioTalker:
	if not is_instance_valid(_me): _me = RadioTalker.new(); _me.name = "Talker"; Radio.add_child(_me)
	return _me

static func can_speak() -> bool:
	return Radio.voices != null and Radio.voices.enabled and Radio.voices.ready_to_speak and Sim.time_scale < 3.0

static func say(who: String, text: String, way: StringName = &"room", at: Variant = null, urgent := false) -> bool:
	if text.strip_edges() == "" or not WAYS.has(way) or not can_speak(): return false
	return me()._add(who, text, way, at, urgent)

static func busy(way: StringName) -> bool:
	return is_instance_valid(_me) and _me.lanes.has(way) and not (_me.lanes[way].cur.is_empty() and _me.lanes[way].queue.is_empty())

static func hush(way: StringName = &"") -> void:
	if not is_instance_valid(_me): return
	for w in _me.lanes: if way == &"" or w == way: _me._stop(_me.lanes[w]); _me.lanes[w].queue.clear()

static func mouth(who: String) -> float:
	var id: String = RadioCast.staff(who).id
	if is_instance_valid(_me):
		for w in _me.lanes: if _me.lanes[w].cur.get("id", "") == id: return opening(_me.lanes[w].player)
	for pos in Radio.channels:
		var m: Dictionary = Radio.channels[pos].cur; var s: RadioSpeaker = Radio.channels[pos].speaker
		if s != null and not m.is_empty() and m.from == "ATC" and not m.player and RadioCast.who_at(pos) == id: return opening(s._voice)
	return 0.0

## How loud the clip is at this moment, as an opening of the mouth.
static func opening(p: Node) -> float:
	if p == null or not p.playing or not p.stream is AudioStreamWAV or p.stream.format != AudioStreamWAV.FORMAT_16_BITS: return 0.0
	var d: PackedByteArray = p.stream.data; var i := int(p.get_playback_position() * p.stream.mix_rate) * 2; var e := 0.0; var n := 0
	for k in range(i, mini(i + p.stream.mix_rate / 12, d.size() - 2), 22): e += absf(d.decode_s16(k)); n += 1
	return clampf(e / maxf(n, 1) / 3600.0, 0.0, 1.0)

## The mood of the moment, and the pace of an ordinary conversation: the radio is a good sixth faster.
static func manner(p: Dictionary, way: StringName, urgent := false) -> Dictionary:
	var f := RadioSpoken.feel(p, null)
	if urgent: var h: Array = RadioSpoken.HOW[RadioSpoken.Mood.TENSE]; f.merge({"mood": RadioSpoken.Mood.TENSE, "tempo": p.tempo * h[0], "pitch": p.pitch * h[1], "loudness": h[2], "commas": 1.0, "uh": 0.0}, true)
	if urgent: f["raise"] = 1.06
	f.melody = 0.95 if urgent else 0.82; f.rest = [0.12, 0.30] if urgent else [0.12, 0.45]; f.air = 0.05; f.tempo *= PACE[way] * (1.08 if urgent else 1.0); return f

# ------------------------------------------------------------------
func _add(who: String, text: String, way: StringName, at: Variant, urgent: bool) -> bool:
	var p := RadioCast.staff(who); var l := RadioSpoken.line(VoiceText.say(text), manner(p, way, urgent)); var key: String = Radio.voices.prepare(l.text, Radio.voices.resolve(l.who), 0 if urgent else 1)
	if key == "": return false
	if not lanes.has(way): _open_lane(way)
	var it := {"who": who, "id": p.id, "key": key, "at": at, "text": text, "urgent": urgent, "t": 0.0}; var q: Array = lanes[way].queue
	if urgent: q.push_front(it)
	else: q.append(it)
	return true

func _open_lane(way: StringName) -> void:
	var l := Lane.new(); l.way = way; lanes[way] = l
	if way == &"room":
		var p := AudioStreamPlayer3D.new(); p.unit_size = 3.2; p.max_db = 2.0; p.max_distance = 45.0; p.attenuation_filter_cutoff_hz = 7000.0; p.attenuation_filter_db = -10.0; p.panning_strength = 0.8; l.player = p
	else: l.player = AudioStreamPlayer.new()
	l.player.bus = WAYS[way][0]; l.hum.bus = l.player.bus; l.behind.bus = l.player.bus
	for n in [l.player, l.hum, l.behind]: add_child(n)

func _process(delta: float) -> void:
	var still: bool = Game.state == Game.State.PAUSED
	for w in lanes:
		var l: Lane = lanes[w]
		for n in [l.player, l.hum, l.behind]: if n.stream_paused != still: n.stream_paused = still
		if not still: _step(l, delta)

func _step(l: Lane, delta: float) -> void:
	l.rest -= delta
	for it in l.queue: it.t += delta
	if not l.cur.is_empty():
		if l.way == &"room": l.player.global_position = _place(l.cur.at)
		if l.player.playing: return
		if l.gong: l.gong = false; _begin(l); return
		_stop(l); l.rest = 0.55
	if l.rest > 0.0 or l.queue.is_empty(): return
	var it: Dictionary = l.queue[0]
	if Radio.voices == null or Radio.voices.has_failed(it.key) or it.t > TOO_LATE: l.queue.pop_front(); return
	if Radio.voices.clip(it.key).is_empty(): return
	if l.way == &"room" and not it.urgent and it.t < POLITE and Radio.busy(Game.active_position): return
	l.queue.pop_front(); l.cur = it
	if l.way == &"hall": l.gong = true; l.player.stream = Audio.sound("air_gong"); l.player.volume_db = -8.0; l.player.pitch_scale = 1.0; l.player.play(); return
	_begin(l)

func _begin(l: Lane) -> void:
	var c: Dictionary = Radio.voices.clip(l.cur.key)
	if c.is_empty(): _stop(l); return
	l.player.stream = c.stream; l.player.volume_db = float(c.gain_db) + WAYS[l.way][1] + (float(c.get("radio_db", 0.0)) if l.way in [&"phone", &"red"] else 0.0); l.player.pitch_scale = RadioCast.staff(l.cur.who).pitch
	if l.way == &"room": l.player.global_position = _place(l.cur.at)
	if l.way in [&"phone", &"red"]:
		l.hum.stream = Audio.sound("air_hum"); l.hum.volume_db = -30.0 if l.way == &"red" else -38.0; l.hum.play(randf() * 4.0)
		var b := "air_truck" if l.cur.id in ["snow", "chief"] and l.cur.urgent else ("air_yard" if l.cur.id in OUTSIDE else "air_office"); l.behind.stream = Audio.sound(b); l.behind.volume_db = -24.0; l.behind.play(randf() * 7.0)
	l.player.play()

func _stop(l: Lane) -> void:
	l.cur = {}; l.gong = false
	for n in [l.player, l.hum, l.behind]: n.stop()

func _place(at: Variant) -> Vector3:
	if at is Vector3: return at
	if at is Callable and at.is_valid(): var v: Variant = at.call(); return v if v is Vector3 else Audio.listener
	if at is Node3D and is_instance_valid(at) and at.is_inside_tree(): return at.global_position
	return Audio.listener + Vector3(0.9, 0.0, -0.9)
