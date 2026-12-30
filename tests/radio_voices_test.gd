extends RefCounted
## Speech pipeline: voice discovery, exact macOS command line, WAV parsing; on Linux also a real render through the radio bus.
## Listing lines are copied from `say -v ?` on macOS 27 and older systems.
const LISTING := """Albert              en_US    # Hello! My name is Albert.
Alice               it_IT    # Ciao! Mi chiamo Alice.
Aman                en_IN    # Hello! My name is Aman.
Amélie              fr_CA    # Bonjour! Je m’appelle Amélie.
Bad News            en_US    # Hello! My name is Bad News.
Daniel              en_GB    # Hello! My name is Daniel.
Eddy (German (Germany)) de_DE    # Hallo! Ich heiße Eddy.
Eddy (English (UK)) en_GB    # Hello! My name is Eddy.
Eddy (English (US)) en_US    # Hello! My name is Eddy.
Flo (English (UK))  en_GB    # Hello! My name is Flo.
Flo (English (US))  en_US    # Hello! My name is Flo.
Fred                en_US    # Hello! My name is Fred.
Good News           en_US    # Hello! My name is Good News.
Grandma (English (US)) en_US    # Hello! My name is Grandma.
Junior              en_US    # Hello! My name is Junior.
Karen               en_AU    # Hello! My name is Karen.
Majed               ar_001   # مرحبًا! اسمي ماجد.
Moira               en_IE    # Hello! My name is Moira.
Reed (English (UK)) en_GB    # Hello! My name is Reed.
Reed (English (US)) en_US    # Hello! My name is Reed.
Rishi               en_IN    # Hello! My name is Rishi.
Rocko (English (US)) en_US    # Hello! My name is Rocko.
Samantha (English (US)) en_US    # Hello! My name is Samantha.
Samantha (English (US)) en_US    # Hello! My name is Samantha.
Sandy (English (US)) en_US    # Hello! My name is Sandy.
Shelley (English (UK)) en_GB    # Hello! My name is Shelley.
Shelley (English (US)) en_US    # Hello! My name is Shelley.
Superstar           en_US    # Hello! My name is Superstar.
Tara                en_IN    # Hello! My name is Tara.
Tessa               en_ZA    # Hello! My name is Tessa.
Whisper             en_US    # Hello! My name is Whisper.
Zarvox              en_US    # Hello! My name is Zarvox.
"""
const REAL_TIME := true
var f := []

func ok(c: bool, what: String) -> void:
	if not c: f.append(what)

## Same chunk layout as a file written by `say`: RIFF, JUNK, fmt, FLLR padding up to 4 KB, data.
static func say_like(samples: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray(); var chunk := func(id: String, d: PackedByteArray): b.append_array(id.to_ascii_buffer()); var n := PackedByteArray(); n.resize(4); n.encode_u32(0, d.size()); b.append_array(n); b.append_array(d)
	b.append_array("RIFF....WAVE".to_ascii_buffer())
	var z := PackedByteArray(); z.resize(28); chunk.call("JUNK", z)
	var fm := PackedByteArray(); fm.resize(16); fm.encode_u16(0, 1); fm.encode_u16(2, 1); fm.encode_u32(4, 22050); fm.encode_u32(8, 44100); fm.encode_u16(12, 2); fm.encode_u16(14, 16); chunk.call("fmt ", fm)
	var pad := PackedByteArray(); pad.resize(0xfa8); chunk.call("FLLR", pad); chunk.call("data", samples)
	return b

func run() -> Array:
	var v := RadioVoices.parse_voices(LISTING); var names := v.map(func(x): return x.name)
	print("  ", names)
	for n in ["Samantha (English (US))", "Eddy (English (UK))", "Eddy (English (US))", "Daniel", "Karen", "Moira", "Rishi", "Tessa", "Aman", "Tara", "Fred", "Reed (English (US))"]: ok(names.has(n), "missing voice " + n)
	for n in ["Albert", "Bad News", "Good News", "Junior", "Superstar", "Whisper", "Zarvox", "Grandma (English (US))", "Eddy (German (Germany))", "Alice"]: ok(not names.has(n), "should not use " + n)
	ok(names.count("Samantha (English (US))") == 1, "duplicate voice")
	var by := {}; for x in v: by[x.name] = x
	ok(by["Eddy (English (UK))"].loc == "en_GB" and by["Eddy (English (UK))"].base == "Eddy", "locale %s" % [by["Eddy (English (UK))"]])
	ok(RadioVoices.parse_voices("Samantha            en_US    # Hi\nAva (Premium)       en_US    # Hi\nZoe (Enhanced)      en-US    # Hi\n").map(func(x): return [x.base, x.quality]) == [["Samantha", 0], ["Ava", 2], ["Zoe", 1]], "older listing")
	ok(RadioVoices.parse_voices("").is_empty(), "empty listing")

	var me := RadioVoices.pick_voice(v, RadioVoices.PLAYER_VOICE, ""); ok(me == "Samantha (English (US))", "player voice " + me)
	var used := {}; var fred := 0
	for i in 230:
		var pr := RadioVoices.profile(i); var nm := RadioVoices.pick_voice(v, pr, me); used[nm] = used.get(nm, 0) + 1
		ok(nm != me and nm != "", "pilot %d speaks with the player's voice" % i); ok(by[nm].loc == pr.loc, "accent of %d: %s" % [i, nm]); ok(pr.pitch > 0.85 and pr.pitch < 1.12 and pr.rate > 0.85 and pr.rate < 1.2, "profile %s" % [pr])
		ok(RadioVoices.profile(i) == pr, "unstable"); if nm == "Fred": fred += 1
	print("  used ", used); ok(used.size() >= 14, "only %d pilot voices" % used.size()); ok(fred <= 12, "too much Fred")
	ok(RadioVoices.pick_voice([{"name": "Kyoko", "base": "Kyoko", "loc": "ja_JP", "quality": 0}], RadioVoices.profile(2), "") == "Kyoko", "falls back to anything"); ok(RadioVoices.pick_voice([], RadioVoices.profile(2), "") == "", "no voices")

	# the exact process on a Mac: every part its own argument, the text last and after "--", nothing for a shell to interpret
	var c := RadioVoices.build_command(RadioVoices.Synth.SAY, RadioVoices.SAY, "Meridian two fourteen, taxi; $(rm -rf ~) `x` \"quoted\" [[volm 0]]\nnow", "Eddy (English (US))", 210, "/Users/x/Library/voice/a b.part.wav")
	ok(c.exe == "/usr/bin/say", "exe " + c.exe)
	ok(Array(c.args) == ["-v", "Eddy (English (US))", "-r", "210", "-o", "/Users/x/Library/voice/a b.part.wav", "--data-format=LEI16@22050", "--", "Meridian two fourteen, taxi; $(rm -rf ~) `x` \"quoted\"   volm 0   now"], "args %s" % [c.args])
	ok(Array(RadioVoices.build_command(RadioVoices.Synth.SAY, RadioVoices.SAY, "-v x", "Daniel", 200, "/a.wav").args).slice(-2) == ["--", "-v x"], "text that looks like an option")

	# WAV files as `say` writes them
	var pcm := PackedByteArray(); var n := 22050; pcm.resize(n * 2)
	for i in n: pcm.encode_s16(i * 2, int(9000.0 * sin(i * 0.12)) if i > 4410 and i < 15435 else 0)
	var w := RadioVoices.parse_wav(say_like(pcm)); ok(w.get("rate", 0) == 22050 and w.get("data", PackedByteArray()).size() == n * 2, "say WAV: %s" % [w.keys()])
	var pw := RadioVoices.process_wav(say_like(pcm)); ok(absf(pw.length - 0.55) < 0.05, "silence trimmed to %.2f s" % pw.length); ok(absf(pw.gain_db) < 9.1, "gain")
	ok(RadioVoices.parse_wav(PackedByteArray([1, 2, 3])).is_empty() and RadioVoices.process_wav(say_like(PackedByteArray())).is_empty(), "broken files are refused")
	var cut := say_like(pcm).slice(0, 9000); ok(not RadioVoices.parse_wav(cut).is_empty(), "truncated file should still parse")

	if OS.get_name() == "Linux" and FileAccess.file_exists("/usr/bin/espeak-ng"): await _live()
	return f

## End to end with espeak-ng: a shift conversation is rendered by child processes and played through the radio bus.
func _live() -> void:
	const Ph := preload("res://tests/radio_phraseology_test.gd")
	var tree := Engine.get_main_loop() as SceneTree
	OS.set_environment("HALDEN_VOICES", "off")      # this suite is about the system synthesiser; voices_natural_test is about the other
	RadioVoices.clear_cache(); Radio.start_voices(true); var rv: RadioVoices = Radio.voices
	for i in 200:
		await tree.process_frame
		if rv.ready_to_speak: break
	ok(rv.ready_to_speak, "espeak-ng not found by the pipeline")
	Sim.running = false; Sim.aircraft.clear(); Sim.time = 0.0; Sim.time_scale = 1.0; Radio.stop_all(); Game.state = Game.State.SHIFT
	Game.staffing = {&"DEL": "AI", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "AI"}; Game.active_position = &"TWR"
	var keep: Callable = Radio.execute; Radio.execute = func(_a, _c): return {"ok": true, "reason": ""}
	var had: bool = Settings.get_v("game/readback_errors"); Settings.data["game/readback_errors"] = false
	# whatever each bus plays is recorded, to look at the spectrum afterwards
	var rec := {}
	for b in ["RadioRx", "RadioTx", "Radio"]:
		var e := AudioEffectRecord.new(); AudioServer.add_bus_effect(AudioServer.get_bus_index(b), e); e.set_recording_active(true); rec[b] = e
	var a := Ph.craft({"id": 1, "controller": &"TWR", "voice": 2, "request": &"TAKEOFF", "phase": Aircraft.Phase.HOLD_SHORT}); a.pos = Airport.nodes["H_A1"].p; Sim.aircraft.append(a)
	var b2 := Ph.craft({"id": 2, "controller": &"GND", "voice": 5, "callsign": "MBA99", "flight_no": "99", "spoken_callsign": "Meridian ninety nine"}); Sim.aircraft.append(b2)
	Radio.pilot_call(a, &"TAKEOFF"); Radio.pilot_call(b2, &"TAXI")
	var sp: RadioSpeaker = Radio.channels[&"TWR"].speaker; var spoke := {}; var both := 0; var worst := 0.0; var t := 0.0; var sent := false; var last := Time.get_ticks_usec(); var hang := 0.0
	while t < 26.0:
		await tree.process_frame
		var now := Time.get_ticks_usec(); var dt := (now - last) / 1e6; last = now
		if t > 1.0: worst = maxf(worst, dt)
		dt = minf(dt, 0.25); t += dt; Sim.time = t
		var left := dt
		while left > 0.0: Radio.step(minf(left, 0.1)); left -= 0.1
		if sp.is_speaking():
			var m := Radio.speaking(&"TWR")
			if m.is_empty(): hang += dt
			else: spoke[m.text] = true
		if not sent and t > 0.8: sent = true; Radio.preview(&"TWR", a, [{"t": "TAKEOFF", "runway": "27L", "heading": 250}])
		if sent and spoke.size() == 1 and not Radio.busy(&"TWR") and Radio.queue_len(&"TWR") == 0 and Radio.log.filter(func(m): return m.from == "ATC").is_empty(): Radio.transmit(&"TWR", a, [{"t": "TAKEOFF", "runway": "27L", "heading": 250}])
	print("  spoken on Tower: ", spoke.keys(), "  rendered ", rv.rendered, " failed ", rv.failed, "  longest frame %.0f ms" % (worst * 1000.0), "  tail after the message %.2f s" % hang)
	ok(spoke.size() >= 3, "only %d of 3 tower lines were heard" % spoke.size()); ok(rv.failed == 0 and rv.rendered >= 4, "renders %d failures %d" % [rv.rendered, rv.failed])
	ok(rv._jobs.is_empty(), "synthesiser processes left running"); for x in DirAccess.get_files_at(RadioVoices.CACHE): ok(not x.ends_with(".part.wav"), "partial file left: " + x)
	for b in rec:
		rec[b].set_recording_active(false); var s: AudioStreamWAV = rec[b].get_recording()
		if s == null: f.append("nothing recorded on " + b); continue
		if OS.get_cmdline_user_args().has("--keep"): s.save_to_wav("user://bus_%s.wav" % b)
		var bytes := s.data; var pk := 0
		for i in range(0, bytes.size() - 2, 200): pk = maxi(pk, absi(bytes.decode_s16(i)))
		print("  bus %s: %.1f s, peak %.2f" % [b, s.get_length(), pk / 32768.0]); ok(pk > 6000, b + " is too quiet"); ok(pk < 32700, b + " clips")
	# cached lines come back without a new process; 4x stays silent
	var before := rv.rendered; var who := rv.resolve(RadioVoices.profile(2)); var key := Radio._prepare(Radio.channels[&"TWR"], Radio.log.filter(func(m): return m.from == "PILOT" and m.ac_id == 1)[0].spoken, Radio._voice_for(&"TWR", false, a, true), 1); ok(not rv.clip(key).is_empty() and rv.rendered == before, "cache miss")
	Sim.time_scale = 4.0; ok(not Radio._speech_on(&"TWR"), "speech at 4x"); Sim.time_scale = 2.0; ok(rv.resolve(RadioVoices.profile(2), Radio._fast()).wpm > who.wpm * 1.5, "not faster at 2x"); Sim.time_scale = 1.0
	ok(not Radio._speech_on(&"APP"), "an unstaffed position is heard"); Radio.set_monitor(&"APP", true); ok(Radio._speech_on(&"APP"), "monitoring"); Radio.set_monitor(&"APP", false)
	ok(Radio.play_atis(), "ATIS"); for i in 400:
		await tree.process_frame
		if Radio._atis_speaker.is_speaking(): break
	ok(Radio._atis_speaker.is_speaking(), "ATIS is not spoken"); Radio.stop_atis()
	Radio.stop_all(); Radio.execute = keep; Settings.data["game/readback_errors"] = had; Game.state = Game.State.MENU; Sim.aircraft.clear()
