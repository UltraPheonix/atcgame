extends RefCounted
## The natural voices for real: the helper program, its answers, bad input, a crash, look-ahead, loudness, time and memory.
## Needs vendor/voices (tools/get_voices.sh, tools/build_voice_host.sh); without it the suite says so and passes.
## This computer may be slow: times are printed, and judged only by what does not depend on it. -- --long speaks more lines.
var f := []
var tree: SceneTree

func ok(c: bool, what: String) -> void:
	if not c: f.append(what)

func wait_for(rv: RadioVoices, keys: Array, limit := 240.0) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < limit * 1000.0:
		await tree.create_timer(0.05).timeout
		if keys.all(func(k): return not rv.clip(k).is_empty() or rv.has_failed(k)): return true
	return false

## MB the program has needed at most (Linux) or needs now (Mac). Files under /proc have no length, so Godot cannot read them by itself.
func memory(pid: int) -> int:
	var out := []
	if OS.get_name() == "Linux": OS.execute("grep", ["VmHWM", "/proc/%d/status" % pid], out); return int(str(out[0]).get_slice(":", 1)) / 1024 if not out.is_empty() else 0
	OS.execute("ps", ["-o", "rss=", "-p", str(pid)], out); return int(str(out[0]).strip_edges()) / 1024 if not out.is_empty() else 0

func run() -> Array:
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame
	if VoiceHost.find().is_empty(): print("  no natural voices here (tools/get_voices.sh, tools/build_voice_host.sh): nothing tested"); return f
	for x in DirAccess.get_files_at(RadioVoices.CACHE) if DirAccess.dir_exists_absolute(RadioVoices.CACHE) else []: DirAccess.remove_absolute(RadioVoices.CACHE + "/" + x)
	var rv := RadioVoices.new(); tree.root.add_child(rv); var t0 := Time.get_ticks_msec(); rv.start(true)
	ok(Time.get_ticks_msec() - t0 < 400, "starting the helper holds the game up for %d ms" % (Time.get_ticks_msec() - t0)); ok(rv.engine == RadioVoices.Synth.NATURAL, "natural voices are first choice")
	for i in 1200:
		await tree.create_timer(0.05).timeout
		if rv.ready_to_speak: break
	ok(rv.ready_to_speak, "the helper never became ready"); print("  ready after %d ms (model %d ms), %s" % [Time.get_ticks_msec() - t0, rv.host.load_ms, rv.engine_name()])
	# --- a line, its length, level and ends; three people
	var line := "Meridian two one four, Halden Tower, runway two seven left, cleared for takeoff."
	var who := [{"speaker": 16}, {"speaker": 21}, {"speaker": 33}].map(func(p): return rv.resolve(p)); var keys := who.map(func(w): return rv.prepare(line, w))
	ok(await wait_for(rv, keys), "no clip in four minutes")
	for i in keys.size():
		var c := rv.clip(keys[i]); if c.is_empty(): f.append("speaker %d said nothing" % who[i].speaker); continue
		ok(c.length > 2.5 and c.length < 7.0, "speaker %d needs %.1f s" % [who[i].speaker, c.length]); ok(absf(c.gain_db - RadioVoices.NATURAL_GAIN) < 0.01, "gain %.1f" % c.gain_db)
		var d: PackedByteArray = c.stream.data; var pk := 0; for k in range(0, d.size() - 1, 2): pk = maxi(pk, absi(d.decode_s16(k)))
		var tail := 0; for k in range(maxi(0, d.size() - 480), d.size() - 1, 2): tail = maxi(tail, absi(d.decode_s16(k)))
		ok(pk > 4000 and pk < 32300, "peak %d" % pk); ok(tail < pk / 12, "speaker %d is cut off at the end (%d of %d)" % [who[i].speaker, tail, pk]); ok(c.stream.mix_rate == 24000, "rate")
	var more := keys.map(func(k): return rv.clip(k).get("radio_db", 0.0)); print("  dB more on the radio: %s" % [more]); ok(more.any(func(x): return absf(x) > 0.05) and more.all(func(x): return absf(x) <= 8.0), "no level for the radio: %s" % [more])
	var length: float = rv.clip(keys[0]).get("length", 0.0)
	# --- pauses, tempo, loudness
	var p0 := rv.prepare("Meridian two one four, {1.0}Halden Tower, runway two seven left, cleared for takeoff.", who[0]); var p1 := rv.prepare(line, rv.resolve({"speaker": 16, "tempo": 1.3})); var p2 := rv.prepare(line, rv.resolve({"speaker": 16, "loudness": -4.0}))
	await wait_for(rv, [p0, p1, p2])
	ok(absf(rv.clip(p0).get("length", 0.0) - length - 1.0) < 0.2, "a pause of one second: %.2f s instead of %.2f s" % [rv.clip(p0).get("length", 0.0), length]); ok(rv.clip(p1).get("length", 9.0) < length * 0.86, "a hurry: %.2f s instead of %.2f s" % [rv.clip(p1).get("length", 0.0), length]); ok(absf(rv.clip(p2).get("gain_db", 0.0) - RadioVoices.NATURAL_GAIN + 4.0) < 0.01, "quiet")
	# --- the same line again costs nothing
	var made := rv.rendered; ok(rv.prepare(line, who[0]) == keys[0] and not rv.clip(keys[0]).is_empty() and rv.rendered == made, "a line is made twice")
	# --- a long text makes way for an urgent line
	var atis := "Halden Tower information bravo. Wind two seven zero at one two. Visibility one zero. Ceiling four thousand five hundred broken. Temperature eight, dew point four. " + "Landing runway two seven right, departing runway two seven left. Taxiway Kilo is closed between Golf and Hotel. Birds near the airport. ".repeat(2) + "Advise on first contact you have information bravo."
	var ka := rv.prepare(atis, rv.resolve({"speaker": 3}), 5); while rv._sent.is_empty(): await tree.process_frame
	var ku := rv.prepare("Going around, Meridian two one four.", who[1], 0); await wait_for(rv, [ku]); ok(rv.clip(ka).is_empty() or rv.clip(ku).is_empty() == false, "order"); var first := rv.clip(ka).is_empty()
	await wait_for(rv, [ka]); ok(first, "an urgent line waits until the airport information is finished"); ok(rv.clip(ka).get("length", 0.0) > 25.0, "airport information of %.0f s" % rv.clip(ka).get("length", 0.0))
	var mb := memory(rv.host.pid); print("  memory of the helper %d MB" % mb); ok(mb > 100, "its memory could not be measured (%d MB)" % mb); ok(mb < (900 if RadioVoices.fresh_there else 700), "the helper takes %d MB" % mb)
	# --- odd input never stops it
	var odd := [rv.prepare("\t\n", who[0]), rv.prepare("??? ...", who[0]), rv.prepare("Zxqv Østby \u202e\u0007 {=} {=ˈ} {x} 🙂 [[volm 0]]", who[0]), rv.prepare("ab ".repeat(900), who[0], 9)]
	rv.host._io.store_buffer(PackedByteArray([0, 255, 254, 9, 9, 10])); rv.host._io.store_buffer("say\t../../evil\t1\t1\t1.0\t1\t1\t0\t0:0\tx\nsay\tk\t1\t99\t1.0\t1\t1\t0\t0:0\tx\nsay\tk\t1\t1\t1.0\tnan\t1\t0\t0:0\tx\nsay\tk\nnonsense\n".to_utf8_buffer())
	var good := rv.prepare("Still here.", who[0], 0); await wait_for(rv, [good]); ok(not rv.clip(good).is_empty(), "the helper does not survive odd input"); ok(not rv.clip(odd[2]).is_empty() or await wait_for(rv, [odd[2]]), "an unknown name")
	for q in rv._queue.duplicate(): rv._queue.erase(q); rv._state.erase(q.key)
	if rv._sent.has(odd[3]): rv.host.drop(odd[3])
	# --- made ahead: a wrong guess is dropped
	await wait_for(rv, [odd[3]]); var g := []; for i in 6: g.append(["Guess number %s." % RadioVoices.PLAYER_VOICE.names[0].repeat(i + 1), who[2]])
	rv.foresee(&"t", g); await tree.create_timer(0.3).timeout; var before := rv.dropped; rv.foresee(&"t", [g[0]]); ok(rv.dropped - before >= 3, "only %d wrong guesses dropped" % (rv.dropped - before)); await wait_for(rv, [rv.prepare(g[0][0], g[0][1], 0)])
	# --- the helper dies in the middle of a line: it is started again and nothing is lost; the second time Kokoro speaks for everybody, and then the system voice takes over
	var rounds := 3 if RadioVoices.fresh_there else 2
	for round in rounds:
		var k := [rv.prepare("The line that was being made, number %s." % ["one", "two", "three"][round], who[0], 0), rv.prepare("And the next one, number %s." % ["one", "two", "three"][round], who[1], 1)]
		while not rv._sent.has(k[0]): await tree.process_frame
		OS.execute("/bin/kill", ["-9", str(rv.host.pid)]); await wait_for(rv, k)
		ok(k.all(func(x): return not rv.clip(x).is_empty()), "round %d: a line is lost when the helper dies" % round); ok(rv.engine == (RadioVoices.Synth.NATURAL if round < rounds - 1 else rv._under), "round %d: engine %s" % [round, rv.engine_name()])
		ok(RadioVoices.fresh_there == (rounds == 3 and round == 0), "round %d: the newer voices are %s" % [round, "there" if RadioVoices.fresh_there else "gone"])
	# --- gone with the game
	rv.queue_free(); await tree.process_frame; await tree.process_frame
	if "--long" in OS.get_cmdline_user_args(): await _long()
	return f

## Every speaker says two lines; how loud, how long against the time the radio gives them.
func _long() -> void:
	var rv := RadioVoices.new(); tree.root.add_child(rv); rv.start(true)
	while not rv.ready_to_speak: await tree.create_timer(0.1).timeout
	var lines := ["Skyhawk seven two hotel bravo, turn left heading two six zero, descend and maintain three thousand.", "Runway two seven left, line up and wait, Meridian six eleven heavy."]; var fit := []; var work := 0
	for i in 45:
		var k := rv.prepare(lines[i % 2], rv.resolve({"speaker": i, "tempo": 1.0})); await wait_for(rv, [k]); var c := rv.clip(k); work += rv.last_ms
		if c.is_empty(): f.append("speaker %d says nothing" % i); continue
		fit.append(c.length / Phraseology.duration(lines[i % 2])); print("  %2d %-10s %.2f s, %.2f of its time" % [i, RadioVoices.SPEAKERS[i][0], c.length, fit[-1]])
	fit.sort(); print("  length against the time on the radio: middle %.2f, longest %.2f; %d ms of work for a line" % [fit[fit.size() / 2], fit[-1], work / 45]); rv.queue_free()
