extends RefCounted
## Every way sounds different and equally loud, nothing clips, last words are kept, and people without a radio take turns.
## Needs the audio to run in real time: start it without --fixed-fps (otherwise only the logic is checked).
class Fake extends RadioVoices:
	var asked := []
	func prepare(text: String, who: Dictionary, prio := 1) -> String:
		var k := "%s|%s" % [text, who.speaker]; asked.append([text, who, prio])
		if not _clips.has(k): _clips[k] = RadioVoices_clip(1.2 + text.length() * 0.012, 95.0 + who.speaker * 3.0); _state[k] = "ready"
		return k
	func resolve(p: Dictionary, _fast := 1.0) -> Dictionary: return {"voice": "x", "wpm": 200, "pitch": p.get("pitch", 1.0), "speaker": p.get("speaker", 0), "tempo": 1.0, "loudness": 0.0}
	## Something with the pitch, the overtones and the syllables of a voice.
	static func RadioVoices_clip(sec: float, hz: float) -> Dictionary:
		var n := int(24000 * sec); var b := PackedByteArray(); b.resize(n * 2)
		for i in n:
			var t := i / 24000.0; var syl := maxf(0.0, sin(TAU * 2.2 * t)); var x := 0.0
			for h in [1, 2, 4, 6, 9, 14, 20, 27, 40]: x += sin(TAU * hz * h * t + h) / pow(h, 0.55)
			b.encode_s16(i * 2, int(clampf(x * syl * 2600.0, -32000.0, 32000.0)))
		return {"stream": RadioVoices.to_stream({"rate": 24000, "data": b}), "length": sec, "gain_db": 0.0}

var f := []
var tree: SceneTree
func _need(ok: bool, what: String) -> void: if not ok: f.append(what)

## {rms dB while something is heard, peak, share of the energy below 300 Hz and above 4 kHz, last = s of the last sound}
static func measure(w: AudioStreamWAV) -> Dictionary:
	if w == null or w.data.size() < 8000: return {}
	var ch := 2 if w.stereo else 1; var d := w.data; var n := d.size() / 2 / ch; var peak := 0.0; var win := w.mix_rate / 20; var e := []; var lo := 0.0; var l := 0.0; var h := 0.0; var hp := 0.0; var all := 0.0; var a1 := 1.0 - exp(-TAU * 200.0 / w.mix_rate); var a2 := 1.0 - exp(-TAU * 5000.0 / w.mix_rate); var acc := 0.0
	for i in n:
		var x := d.decode_s16(i * 2 * ch) / 32768.0; peak = maxf(peak, absf(x)); l += a1 * (x - l); lo += l * l; h += a2 * (x - h); hp += (x - h) * (x - h); all += x * x; acc += x * x
		if i % win == win - 1: e.append(acc / win); acc = 0.0
	if peak == 0.0: return {}
	var top: float = e.max(); var act := e.filter(func(v): return v > top * 0.02); var last := 0.0
	for i in e.size(): if e[i] > top * 0.01: last = (i + 1) * 0.05
	return {"db": linear_to_db(sqrt(act.reduce(func(p, q): return p + q) / act.size()) + 1e-9), "peak": peak, "low": lo / all, "high": hp / all, "last": last}

func _record(bus: StringName, play: Callable, sec: float) -> Dictionary:
	var r := AudioEffectRecord.new(); var i := AudioServer.get_bus_index(bus); AudioServer.add_bus_effect(i, r); r.set_recording_active(true); play.call(); await tree.create_timer(sec).timeout; r.set_recording_active(false)
	var w := r.get_recording()
	for k in range(AudioServer.get_bus_effect_count(i) - 1, -1, -1):
		if AudioServer.get_bus_effect(i, k) == r: AudioServer.remove_bus_effect(i, k)
	return measure(w)

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame
	var had: RadioVoices = Radio.voices; var st: int = Game.state; var rv := Fake.new(); tree.root.add_child(rv); rv.enabled = true; rv.ready_to_speak = true; Radio.voices = rv; Game.state = Game.State.SHIFT
	for b in ["Phone", "RedLine", "Hall", "Room", "RadioRx", "RadioTx"]: _need(AudioServer.get_bus_index(b) > 0, "no bus " + b)
	# buses of the speakers are given back
	var n := AudioServer.bus_count; for i in 5: var s := RadioSpeaker.new(); s.voices = rv; tree.root.add_child(s); s.free()
	_need(AudioServer.bus_count <= n + 2, "every speaker leaves a bus behind: %d -> %d" % [n, AudioServer.bus_count])
	var sp := RadioSpeaker.new(); sp.voices = rv; sp.by_itself = false; tree.root.add_child(sp); var real := not "--fixed-fps" in OS.get_cmdline_args()
	var a := Aircraft.new(); a.callsign = "MBA214"; a.airline = "MBA"; a.type = "A320"; a.engines_on = true; a.on_ground = false; a.pos = Vector3(9000, 900, 0); a.ias = 180.0
	var got := {}; var text := "Halden Tower, Meridian two fourteen, runway two seven left."; var key := rv.prepare(text, {"speaker": 12}); var len_: float = rv.clip(key).length
	var scenes := {"near": RadioCast.scene(a), "desk": RadioCast.scene(null, true)}; a.type = "C172"; a.airline = ""; a.pos = Vector3(60000, 900, 0); scenes["far"] = RadioCast.scene(a); a.type = "B77W"; a.emergency = "engine"; scenes["alarm"] = RadioCast.scene(a); a.id = -101; a.callsign = "Ops 1"; a.type = "C172"; a.emergency = ""; scenes["car"] = RadioCast.scene(a)
	if real:
		for s in scenes: got[s] = await _record(&"Radio", func(): sp.open(key, 1.0, len_ + 0.4, false, true, scenes[s]), len_ + 0.4); sp.close(); await tree.create_timer(0.35).timeout
		got["own"] = await _record(&"Radio", func(): sp.open(key, 1.0, len_ + 0.4, true, true), len_ + 0.4); sp.hush()
		got["two at once"] = await _record(&"Radio", func(): sp.clash([key, rv.prepare(text, {"speaker": 3})], 1.5), 1.4); sp.hush(); await tree.create_timer(0.2).timeout
		for s in got:
			_need(not got[s].is_empty(), "nothing recorded: " + s)
			if not got[s].is_empty(): print("  %-12s %6.1f dB  peak %.2f  low %.4f  high %.4f  ends %.2f of %.2f" % [s, got[s].db, got[s].peak, got[s].low, got[s].high, got[s].last, len_])
		var dbs := []
		for s in ["near", "desk", "far", "alarm", "car"]:
			if got[s].is_empty(): continue
			dbs.append(got[s].db - float(scenes[s].get("level", 0.0))); _need(got[s].peak < 0.99, s + " clips"); _need(got[s].last > len_ * 0.92, s + ": the last words are missing"); _need(got[s].low < 0.12, s + " has too much bass for a radio")
		if not dbs.is_empty(): _need(dbs.max() - dbs.min() < 3.0, "not equally loud: %s" % [dbs])
	# two crews at once, both voices play, and the end takes everything with it
	sp.clash([key, rv.prepare(text, {"speaker": 3})], 1.5); await tree.create_timer(0.4).timeout; _need(sp._voice.playing and sp._second.playing and sp._behind.playing, "one of two crews is missing"); sp.hush(); _need(not sp._second.playing and not sp._behind.playing, "the squeal goes on")
	# no open microphone after the last word although the radio gives more time
	sp.open(key, 1.0, len_ + 4.0, false, true, scenes.near); await tree.create_timer(len_ + 0.9).timeout; _need(not sp._noise.playing and not sp._behind.playing, "somebody holds the button in silence"); sp.close(); sp.free()
	# --- people without a radio
	var spot := Vector3(3, 1, 2); _need(RadioTalker.say("walter", "Can you take Ground for a minute?", &"room", spot) and RadioTalker.say("noor", "Runway 27L is closed at 14:30.", &"room"), "nobody speaks"); _need(RadioTalker.say("fire", "We are on the way.", &"red", null, true), "red line")
	await tree.create_timer(0.7).timeout; var t := RadioTalker.me(); var room: RadioTalker.Lane = t.lanes[&"room"]
	_need(room.cur.get("id", "") == "walter" and room.player.playing and room.player is AudioStreamPlayer3D and room.player.global_position.is_equal_approx(spot), "Walter speaks from where he sits"); _need(room.queue.size() == 1, "two people talk at once"); _need(t.lanes[&"red"].player.bus == &"RedLine" and t.lanes[&"red"].hum.playing, "the red line is not its own wire")
	var open := 0.0; for i in 30: await tree.create_timer(0.03).timeout; open = maxf(open, RadioTalker.mouth("walter"))
	_need(open > 0.15 and RadioTalker.mouth("ingrid") == 0.0, "the mouth does not move (%.2f)" % open); await tree.create_timer(2.2).timeout; _need(room.cur.get("id", "") == "noor", "the next one never speaks: %s" % [room.cur])
	if real:
		RadioTalker.hush(); var ear := Camera3D.new(); tree.root.add_child(ear); ear.make_current()
		for w in [[&"room", &"Room"], [&"phone", &"Phone"], [&"red", &"RedLine"]]:
			var m := await _record(&"Radio", func(): RadioTalker.say("noor", "One moment, please, I have it here.", w[0], Vector3(1, 0, -1), true), 2.4); _need(not m.is_empty() and m.db > -32.0 and m.peak < 0.99, "%s: %s" % [w[0], m])
			if not m.is_empty(): print("  %-12s %6.1f dB  peak %.2f  low %.4f  high %.4f" % [w[0], m.db, m.peak, m.low, m.high])
			RadioTalker.hush()
		ear.free()
	_need(rv.asked.any(func(q): return q[0].to_lower().contains("two seven left") and q[0].contains("thirty")), "figures are not words: %s" % [rv.asked.map(func(q): return q[0])])
	_need(rv.asked.any(func(q): return q[1].speaker == RadioCast.staff("walter").speaker), "Walter has another voice in the room"); RadioTalker.hush(); _need(not RadioTalker.busy(&"room"), "hush")
	RadioTalker.say("terminal", "Would the passengers for Seattle please go to gate B 4.", &"hall"); await tree.create_timer(0.3).timeout; var hall: RadioTalker.Lane = t.lanes[&"hall"]; _need(hall.gong and hall.player.stream == Audio.sound("air_gong"), "no gong before an announcement"); await tree.create_timer(1.9).timeout; _need(not hall.gong and hall.player.playing, "after the gong nobody speaks"); RadioTalker.hush()
	rv.enabled = false; _need(not RadioTalker.say("walter", "Hello.", &"room"), "voices are switched off and somebody speaks")
	t.free(); Radio.voices = had; Game.state = st; rv.free(); return f
