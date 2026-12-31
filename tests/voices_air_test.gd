extends RefCounted
## What comes out of the engine itself: how far every cockpit lies under the words, whether a softer frequency really is softer, and that nothing clips.
## Each scene is played by RadioSpeaker and recorded from the bus Radio, with two seconds of silence behind the last word while the button is still down: there one hears the noise alone
## (measured over a second and a half: a cockpit is not equally loud at every moment).
##   HALDEN_AIR_CLIPS=folder   clips of voice_host by name (pilot, mayday, heli, chief, foreign, rush, tower, tech .wav) instead of a made-up voice
##   HALDEN_AIR_OUT=folder     keeps the recordings       --air=jet,rotor   only these
const REAL_TIME := true
const Ph := preload("res://tests/radio_phraseology_test.gd")
const Ways := preload("res://tests/voices_ways_test.gd")
## scene -> least and most dB between the words and what is behind them (the warning chime of a cockpit in trouble may stand out)
const UNDER := {"jet": [14, 20], "jet_climb": [14, 20], "jet_ground": [14, 21], "heavy": [14, 20], "biz": [13, 20], "alarm": [6, 20], "prop": [11, 18], "piston": [8, 16], "rotor": [8.5, 12], "truck": [11, 18], "car": [13, 21], "far": [5, 16],
	"field": [13, 21], "ramp": [11, 18], "fire": [11, 18], "tech": [14, 25], "security": [14, 40], "guard": [8, 20]}
var f := []
var tree: SceneTree
var rv: RadioVoices

func _need(ok: bool, what: String) -> void: if not ok: f.append(what)

func _clip(name_: String) -> void:
	var dir := OS.get_environment("HALDEN_AIR_CLIPS"); var w := {}
	if dir != "": w = RadioVoices.parse_wav(FileAccess.get_file_as_bytes(dir.path_join(name_ + ".wav")))
	var c: Dictionary
	if w.is_empty(): c = Ways.Fake.RadioVoices_clip(2.6, 120.0); w = {"rate": 24000, "data": c.stream.data, "radio_db": 0.0}
	var d: PackedByteArray = w.data; var n := d.size() / 2; d = d.duplicate(); d.resize((n + w.rate * 2) * 2)
	rv._clips[name_] = {"stream": RadioVoices.to_stream({"rate": w.rate, "data": d}), "length": d.size() / 2.0 / w.rate, "gain_db": RadioVoices.NATURAL_GAIN if dir != "" else 0.0, "radio_db": w.radio_db, "words": float(n) / w.rate}; rv._state[name_] = "ready"

## {words, under: dB, peak}
static func measure(w: AudioStreamWAV, last: float) -> Dictionary:
	if w == null or w.data.size() < 8000: return {}
	var ch := 2 if w.stereo else 1; var d := w.data; var win := w.mix_rate / 100; var n := d.size() / 2 / ch / win; var e := PackedFloat32Array(); var peak := 0
	for i in n:
		var s := 0.0
		for k in win: var v := d.decode_s16((i * win + k) * 2 * ch); s += float(v * v); peak = maxi(peak, absi(v))
		e.append(s / win / 1073741824.0)
	var said := Array(e.slice(0, int(last * 100.0))); if said.size() < 20: return {}
	var by := said.duplicate(); by.sort(); var top: float = by[int(by.size() * 0.95)]; var loud := said.filter(func(x): return x > top * 0.0316); var rest := Array(e.slice(int(last * 100.0) + 35, int(last * 100.0) + 185))
	var a: float = loud.reduce(func(p, q): return p + q, 0.0) / loud.size(); var b: float = rest.reduce(func(p, q): return p + q, 0.0) / maxi(rest.size(), 1)
	return {"words": 10.0 * log(a + 1e-12) / log(10.0), "under": 10.0 * log((a + 1e-12) / (b + 1e-12)) / log(10.0), "peak": peak / 32768.0}

func _record(name_: String, clip: String, scene: Dictionary, db := 0.0) -> Dictionary:
	var sp := RadioSpeaker.new(); sp.voices = rv; sp.by_itself = false; tree.root.add_child(sp); sp.level_db = db
	var r := AudioEffectRecord.new(); var i := AudioServer.get_bus_index(&"Radio"); AudioServer.add_bus_effect(i, r); r.set_recording_active(true); await tree.create_timer(0.1).timeout
	var t0 := Time.get_ticks_msec(); var c: Dictionary = rv._clips[clip]; sp.open(clip, 1.0, c.length + 1.0, false, true, scene)
	while not sp._voice.playing and Time.get_ticks_msec() - t0 < 1500: await tree.process_frame
	var last: float = 0.1 + (Time.get_ticks_msec() - t0) / 1000.0 + c.words / sp._voice.pitch_scale; while sp._voice.playing: await tree.process_frame
	sp.close(); await tree.create_timer(0.5).timeout; r.set_recording_active(false); var w := r.get_recording(); AudioServer.remove_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1); sp.free()
	if OS.get_environment("HALDEN_AIR_OUT") != "" and w != null: w.save_to_wav(OS.get_environment("HALDEN_AIR_OUT").path_join(name_ + ".wav"))
	var m := measure(w, last)
	if m.is_empty(): f.append(name_ + ": nothing recorded")
	else: print("  %-14s words %6.1f dB   behind them %5.1f dB lower   peak %.2f" % [name_, m.words, m.under, m.peak])
	return m

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; Audio.live = true
	rv = RadioVoices.new(); tree.root.add_child(rv); for n in ["pilot", "mayday", "heli", "chief", "foreign", "rush", "tower", "tech"]: _clip(n)
	var a := Ph.craft({"id": 5, "callsign": "MBA214", "airline": "MBA", "type": "A320", "engines_on": true, "on_ground": false, "ias": 180.0, "thrust": 0.3, "pos": Vector3(9000, 900, 0)}); var s := {}
	s.jet = ["pilot", RadioCast.scene(a)]; a.thrust = 0.95; a.ias = 250.0; s.jet_climb = ["pilot", RadioCast.scene(a)]; a.thrust = 0.3; a.ias = 180.0
	a.emergency = "engine"; s.alarm = ["mayday", RadioCast.scene(a)]; a.emergency = ""; a.pos.x = 60000.0; s.far = ["foreign", RadioCast.scene(a)]; a.pos.x = 1500.0; a.on_ground = true; a.ias = 10.0; a.thrust = 0.1; s.jet_ground = ["pilot", RadioCast.scene(a)]; a.on_ground = false; a.ias = 180.0; a.thrust = 0.3; a.pos.x = 9000.0
	a.type = "B77W"; s.heavy = ["pilot", RadioCast.scene(a)]; a.type = "AT76"; s.prop = ["foreign", RadioCast.scene(a)]; a.airline = ""; a.type = "C56X"; s.biz = ["rush", RadioCast.scene(a)]; a.type = "C172"; a.ias = 100.0; s.piston = ["rush", RadioCast.scene(a)]
	a.callsign = "RESCUE2"; s.rotor = ["heli", RadioCast.scene(a)]; a.id = -101; a.callsign = "Ops 1"; s.car = ["chief", RadioCast.scene(a)]; a.callsign = "Snow team"; s.truck = ["chief", RadioCast.scene(a)]
	for id in ["field", "ramp", "fire", "tech", "security", "guard"]: var e: Array = BossEar.SET[id]; s[id] = ["tech" if id in ["tech", "field"] else "chief", {"kind": e[0], "behind": e[1], "behind_db": e[2], "far": e[3], "set": e[4]}]
	s.desk = ["tower", RadioCast.scene(null, true)]
	var only := PackedStringArray(); for x in OS.get_cmdline_user_args(): if x.begins_with("--air="): only = x.trim_prefix("--air=").split(",")
	for n in s:
		if not only.is_empty() and not n in only: continue
		if s[n][1].has("level"): s[n][1].level = 0.0
		var m := await _record(n, s[n][0], s[n][1]); if m.is_empty(): continue
		_need(m.peak < 0.99, "%s clips (%.2f)" % [n, m.peak]); if UNDER.has(n): _need(m.under >= UNDER[n][0] and m.under <= UNDER[n][1], "%s: what is behind the voice lies %.1f dB under the words, not %s" % [n, m.under, UNDER[n]])
	# a softer frequency is softer by just that, the words and what is behind them
	if only.is_empty() or "level" in only:
		var l := []; for db in [0.0, -8.0, -16.0]: l.append(await _record("level%d" % int(db), "pilot", s.jet[1], db))
		if l.all(func(m): return not m.is_empty()): for i in [1, 2]: _need(absf(l[0].words - l[i].words - 8.0 * i) < 1.0, "%d dB softer comes out %.1f dB softer" % [8 * i, l[0].words - l[i].words]); _need(absf(l[0].under - l[i].under) < 2.0, "the noise stays behind when the voice is turned down: %.1f and %.1f dB" % [l[0].under, l[i].under])
	rv.queue_free(); Audio.live = false; return f
