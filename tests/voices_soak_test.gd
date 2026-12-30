extends RefCounted
## A busy airport in real time: does every line that is heard get its voice, and how soon after the button? Which lines were only a tone?
##   --minutes=40  how long (default half a minute)   --work=0.2  seconds of work for one second of speech (an ordinary Mac needs less)
##   --real        the real helper instead of tests/voice_stand_in.py    --play=TWR  that desk belongs to a silent player
const DIR := "user://voice_stand_in"

func run() -> Array:
	var f := []; var arg := {}; var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	for a in OS.get_cmdline_user_args(): if a.begins_with("--"): arg[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	if OS.get_name() == "Windows" or OS.execute("/usr/bin/env", ["python3", "--version"]) != 0: print("  no python3 here, skipped"); return f
	var env := OS.get_environment("HALDEN_VOICES"); var old := Radio.voices; var fps := Engine.max_fps
	if not arg.has("real"):
		var to := ProjectSettings.globalize_path(DIR); var side := "mac" if OS.get_name() == "macOS" else "linux"; var exe := "%s/%s/voice_host%s" % [to, side, ".bin" if side == "mac" else ""]
		DirAccess.make_dir_recursive_absolute(to + "/" + side); DirAccess.make_dir_recursive_absolute(to + "/model")
		for n in VoiceHost.MODEL + ["model.onnx"]: FileAccess.open(to + "/model/" + n, FileAccess.WRITE).store_8(10)
		FileAccess.open(exe, FileAccess.WRITE).store_buffer(FileAccess.get_file_as_bytes("res://tests/voice_stand_in.py")); FileAccess.set_unix_permissions(exe, 493)
		OS.set_environment("HALDEN_VOICES", to); OS.set_environment("HALDEN_WORK", arg.get("work", "0.2"))
	Engine.max_fps = 60; var built := old == null; var rv: RadioVoices
	if built: Radio.start_voices(true); rv = Radio.voices
	else: rv = RadioVoices.new(); tree.root.add_child(rv); rv.start(true); Radio.voices = rv
	for i in 600: if not rv.ready_to_speak: await tree.create_timer(0.1).timeout
	if not rv.ready_to_speak or rv.engine != RadioVoices.Synth.NATURAL: f.append("the helper does not start (%s)" % rv.engine_name())
	for c in Radio.channels.values(): c.speaker.voices = rv
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "PLAYER" if arg.get("play", "") == String(p) else "AI"
	Game.start_shift({"seed": int(arg.get("seed", "7")), "hour": 9.0, "weather": "fair", "traffic": 1.4, "minutes": 600.0, "events": true, "dynamic_weather": true, "staffing": staff})
	Sim.running = false; rv.enabled = false
	for i in 6000: Sim.step(0.1)                       # ten minutes later the airport is full
	rv.enabled = true; var desks: Array = [&"TWR", &"GND", &"APP"]; var heard := [0, 0.0]
	for d in desks: Radio.set_monitor(d, true)         # three frequencies at once: far more than anybody listens to
	var on := func(m): if m.spoken != "" and Radio.is_audible(m.pos) and m.kind != "BLOCKED": heard[0] += 1; heard[1] += m.dur
	Bus.transmission_started.connect(on)
	var mins := float(arg.get("minutes", "0.5")); var t0 := Time.get_ticks_msec(); var made := rv.rendered; var worst_queue := 0; var next := 0.0; var slow := 0.0; var last := t0
	RadioSpeaker.tally = {"said": 0, "tone": 0, "wait": 0.0, "worst": 0.0}
	while Time.get_ticks_msec() - t0 < mins * 60000.0:
		var min_: float = (Time.get_ticks_msec() - t0) / 60000.0
		Game.active_position = desks[int(min_ / maxf(mins / 6.0, 0.2)) % 3]
		var now := Time.get_ticks_msec(); var steps := mini(int((now - last) / 100), 10); last += steps * 100
		for i in steps: Sim.step(0.1)
		if now - last > 1000: last = now
		worst_queue = maxi(worst_queue, rv._queue.size()); await tree.process_frame
		if min_ > next:
			next += 5.0; print("  %2d min: %d lines, %s, waiting %d, clips on disk %d" % [roundi(min_), heard[0], RadioSpeaker.tally, rv._queue.size(), DirAccess.get_files_at(RadioVoices.CACHE).size()])
	for i in 300: await tree.process_frame
	var t := RadioSpeaker.tally
	print("  %.1f min, %d lines heard (%d %% of the time, three frequencies together), %d spoken, %d only a tone, sound after %.2f s on average, at worst %.2f s; made %d, dropped %d, longest queue %d, failed %d; sound memory %d MB" % [
		mins, heard[0], roundi(heard[1] / (mins * 60.0) * 100.0), t.said, t.tone, t.wait / maxf(t.said, 1.0), t.worst, rv.rendered - made, rv.dropped, worst_queue, rv.failed, _size(rv) / 1048576])
	if heard[0] == 0: f.append("nobody said anything")
	if t.tone > 0: f.append("%d lines without a voice" % t.tone)
	if t.said > 0 and t.wait / t.said > 0.3: f.append("voices come %.2f s after the button" % (t.wait / t.said))
	Bus.transmission_started.disconnect(on); for d in desks: Radio.set_monitor(d, false)
	Game.to_menu()
	if not built: Radio.voices = old; for c in Radio.channels.values(): c.speaker.voices = old
	if not built: rv.queue_free()
	else: rv._exit_tree(); rv.engine = rv._under
	OS.set_environment("HALDEN_VOICES", env); Engine.max_fps = fps; await tree.process_frame; return f

func _size(rv: RadioVoices) -> int:
	var n := 0; for c in rv._clips.values(): n += c.stream.data.size()
	return n
