extends RefCounted
## Who talks when: the frequency is free as soon as he lets go of the button, nobody is cut off, and without a voice it takes about as long.
const REAL_TIME := true
const Ph := preload("res://tests/radio_phraseology_test.gd")
const Ways := preload("res://tests/voices_ways_test.gd")
class Fake extends RadioVoices:
	var sec := 2.0
	func prepare(text: String, _who: Dictionary, _prio := 1) -> String:
		var k := "%s|%.1f" % [text, sec]
		if not _clips.has(k): _clips[k] = Ways.Fake.RadioVoices_clip(sec, 120.0); _state[k] = "ready"
		return k
	func resolve(p: Dictionary, _fast := 1.0) -> Dictionary: return {"voice": "x", "wpm": 200, "pitch": 1.0, "speaker": p.get("speaker", 0), "tempo": 1.0, "loudness": 0.0}
var f := []
func _need(ok: bool, what: String) -> void: if not ok: f.append(what)

func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; Radio.stop_all(); var had := [Radio.voices, Game.state, Game.staffing, Game.active_position]
	var rv := Fake.new(); tree.root.add_child(rv); rv.enabled = true; rv.ready_to_speak = true; Radio.voices = rv; Game.state = Game.State.SHIFT; Game.staffing = {&"TWR": "PLAYER"}; Game.active_position = &"TWR"; Sim.running = false; Sim.aircraft.clear(); Sim.time_scale = 1.0
	var c: Variant = Radio.channels[&"TWR"]; var old: RadioSpeaker = c.speaker; c.speaker = RadioSpeaker.new(); c.speaker.voices = rv; c.speaker.by_itself = false; tree.root.add_child(c.speaker)
	var a := Ph.craft({"id": 1, "controller": &"TWR", "phase": Aircraft.Phase.HOLD_SHORT}); Sim.aircraft.append(a)
	var words := "Halden Tower, Meridian two fourteen, holding short of runway two seven left at Alfa one, ready for departure."; var line := {"text": words, "spoken": words, "kind": "TAKEOFF"}; var slot := Phraseology.duration(words)
	for w: Array in [["a quick voice", slot - 3.0], ["a slow voice", slot + 1.6]]:
		rv.sec = w[1]; Radio._say(c, line, "PILOT", a); var t0 := Time.get_ticks_msec(); var last := t0; var heard := 0.0; var gone := false
		while not c.cur.is_empty() and Time.get_ticks_msec() - t0 < 16000:
			await tree.process_frame; var now := Time.get_ticks_msec(); Radio._step_channel(c, (now - last) / 1000.0); last = now
			if c.speaker._words and c.speaker._voice.playing: heard = maxf(heard, c.speaker._voice.get_playback_position())
			gone = gone or c.speaker._words and not c.speaker._voice.playing
		var s := (Time.get_ticks_msec() - t0) / 1000.0; print("  %s: %.2f s of words, slot %.2f s, the frequency was taken for %.2f s" % [w[0], w[1], slot, s])
		_need(gone and heard > w[1] - 0.25, "%s is cut off after %.2f of %.2f s" % [w[0], heard, w[1]]); _need(s > w[1] / RadioSpeaker.MAX_FIT and s < w[1] + 1.1, "%s: the frequency is taken for %.2f s" % [w[0], s])
	# nobody is heard: about as long as people need, and the same on every computer
	rv.enabled = false; c.speaker.hush(); Radio._say(c, line, "PILOT", a); var t := 0.0; while not c.cur.is_empty() and t < 20.0: Radio._step_channel(c, 0.05); t += 0.05
	_need(absf(t - Radio.air_time(words)) < 0.11, "without a voice it takes %.2f s" % t); _need(Radio.air_time("Roger.") > 0.5 and Radio.air_time(words) < slot, "air_time")
	# the crew answers sooner on Tower than on Center, never at once and never late
	var mid := {}; for p: StringName in [&"TWR", &"APP", &"CTR"]:
		var l := []; var ch: Variant = Radio.channels.get(p); if ch == null: continue
		for i in 400: ch.cur = {"kind": "LAND"}; ch.item = {"type": "ATC", "ac": a}; Radio._finish(ch); l.append(ch.reply.delay); ch.reply = {}
		l.sort(); mid[p] = l[200]; _need(l[0] >= 0.15 and l[-1] <= 1.6, "%s: from %.2f to %.2f s" % [p, l[0], l[-1]])
	print("  middle of the pause before the answer: ", mid); _need(absf(mid[&"TWR"] - 0.35) < 0.08 and absf(mid[&"APP"] - 0.52) < 0.11, "%s" % [mid])
	c.speaker.free(); c.speaker = old; Radio.stop_all(); Sim.aircraft.clear(); Radio.voices = had[0]; Game.state = had[1]; Game.staffing = had[2]; Game.active_position = had[3]; rv.free(); return f
