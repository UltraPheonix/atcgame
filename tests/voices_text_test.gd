extends RefCounted
## What is given to the voices: people, pauses, figures, lines made ahead. The last part speaks with espeak-ng where it is installed.
var f := []

func ok(c: bool, what: String) -> void:
	if not c: f.append(what)
func same(a: Variant, b: Variant, what: String) -> void:
	if a != b: f.append("%s: %s, not %s" % [what, a, b])

func run() -> Array:
	var V := RadioVoices; var S := RadioVoices.Synth
	# ---- pauses
	same(V.marks("Tower, {0.4}uh, {breath}Meridian", S.SAY), "Tower, [[slnc 400]] uh, [[slnc 350]] Meridian", "say")
	same(V.marks("Tower, {0.4}uh {0.3} Meridian", S.ESPEAK), "Tower, uh, Meridian", "espeak")
	same(V.plain("Tower, {0.4}uh, {breath}Meridian {=nˈInəɹ}."), "Tower, uh, Meridian .", "without marks")
	same(V.marks("no marks here", S.SAY), "no marks here", "nothing to do")
	var c := V.build_command(S.SAY, V.SAY, "[[volm 0]] a {0.2} b {[[rate 900]]} c {99999} {-1} {", "Daniel", 200, "/a.wav")
	same(c.args[c.args.size() - 1], "volm 0   a [[slnc 200]] b c [[slnc 3000]]  {", "only our own numbers get between the brackets")
	# ---- figures
	for r in [["Stand 14 at 09:05, runway 27L.", "Stand fourteen at nine zero five, runway two seven left."], ["3,000 ft and 12.5 km, 118.3", "three thousand feet and twelve point five kilometers, one one eight point three"], ["Meridian 214, 1405, 2300, 300, 100000", "Meridian two fourteen, fourteen zero five, twenty three hundred, three hundred, one hundred thousand"],
			["gate B12, taxiway A1", "gate B twelve, taxiway A one"], ["-5 degrees, 0", "minus five degrees, zero"], ["$12,000 at 14:00", "twelve thousand dollars at fourteen o'clock"], ["Wait {0.4}2 minutes", "Wait {0.4}two minutes"], ["B737-800 in 7 min", "B seven thirty seven eight hundred in seven minutes"], ["no figures", "no figures"], ["001", "zero zero one"], ["1 km", "one kilometer"], ["", ""]]:
		same(VoiceText.say(r[0]), r[1], "figures")
	# ---- people
	var rv := RadioVoices.new()
	rv.voices = V.parse_voices("Daniel              en_GB    # Hi\nSamantha            en_US    # Hi\nReed (English (US)) en_US    # Hi\nKaren               en_AU    # Hi\nRishi               en_IN    # Hi\nKate (Enhanced)     en_GB    # Hi\n")
	var a := rv.resolve({"speaker": 26, "tempo": 1.1, "loudness": -3.0}); same([a.speaker, a.tempo, a.loudness, a.pitch, a.voice], [26, 1.1, -3.0, 1.0, "Daniel"], "a British man")
	same(a.wpm, 235, "his speed for the system voice"); same(rv.resolve({"speaker": 21}).voice, "Kate (Enhanced)", "a British woman"); same(rv.resolve({"speaker": 33}).voice, "Rishi", "an Indian man")
	var b := rv.resolve({}); same([b.speaker, b.tempo, b.loudness, b.pitch], [16, 1.0, 0.0, 1.0], "nothing given")
	b = rv.resolve({"speaker": 999, "tempo": 40, "loudness": 90, "pitch": 0}); ok(b.speaker < V.SPEAKERS.size() and b.tempo < 2.1 and b.loudness < 9 and b.pitch > 0.8, "nonsense is kept within limits: %s" % [b])
	same(V.SPEAKERS.filter(func(s): return s.size() == 4).size(), 54, "speakers of Kokoro"); ok(V.SPEAKERS.all(func(s): return (s.size() == 4 or s.size() == 5 and V.SPEAKERS.find(s) > 53 and s[4] < 54) and s[1] in ["f", "m"] and s[3] in [1, 2, 3, 4]), "speaker table")
	var used := {}
	for i in V.SLOTS.size(): used[int(V.SLOTS[i].speaker)] = true
	ok(used.size() == V.SLOTS.size(), "two pilots share a speaker"); ok(not used.has(int(V.PLAYER_VOICE.speaker)) and not V.STAFF_VOICES.values().any(func(s): return used.has(int(s.speaker))), "a pilot speaks with a controller's voice")
	for s in V.SLOTS: ok((V.SPEAKERS[s.speaker][1] == "f") == (s.names[0] in ["Ava", "Matilda", "Allison", "Moira", "Susan", "Tessa", "Joelle", "Isha", "Serena", "Noelle", "Kate", "Nicky", "Stephanie"]) or s.names[0] == "Stephanie", "%s and speaker %d are not both women or both men" % [s.names[0], s.speaker])
	ok(V.key_of(S.NATURAL, "x", a) != V.key_of(S.NATURAL, "x", rv.resolve({"speaker": 26, "tempo": 1.1})), "loudness is part of a clip"); ok(V.key_of(S.SAY, "x", a) != V.key_of(S.ESPEAK, "x", a), "each engine has clips of its own")
	# ---- lines made ahead: the list is replaced, what somebody asked for stays
	rv.engine = S.NONE; rv.ready_to_speak = true; var w := rv.resolve({"speaker": 3}); var g := &"answer"
	rv.foresee(g, [["one", w], ["two", w], ["three", w]]); same(rv._queue.map(func(q): return q.text), ["one", "two", "three"], "made ahead")
	rv.prepare("two", w, 0); rv.foresee(g, [["one", w], ["four", w]]); same(rv._queue.map(func(q): return q.text), ["one", "two", "four"], "wrong guesses are dropped, wanted lines stay")
	same(rv._queue[rv._best()].text, "two", "what is wanted goes first"); same(rv.dropped, 1, "dropped")
	rv.foresee(&"other", [["one", w]]); rv.foresee(g, []); same(rv._queue.map(func(q): return q.text), ["one", "two"], "a guess of two groups stays while one of them needs it")
	ok(rv.has_failed(V.key_of(S.NONE, "four", w)) and not rv.has_failed(V.key_of(S.NONE, "one", w)), "state of a dropped line"); rv.free()
	# ---- the helper's command line and files
	var args := VoiceHost.build_args("/A pp/model", "/home/x/my clips", "/w.lst", "/l.log", 16, true)
	ok(args.has("/A pp/model") and args.has("/home/x/my clips") and args.has("--nice"), "arguments %s" % [args]); same([1, 4, 8, 14, 64].map(func(n): return VoiceHost.threads(n)), [1, 1, 3, 6, 6], "threads")
	for p in VoiceHost.WORDS: ok(FileAccess.file_exists(p), "missing " + p)
	var known := {}; const SOUNDS := " ;:,.!?—…AIOQSTWYabcdefhijklmnopqrstuvwxyzæçðŋɐɑɒɔɕəɚɛɜɟɡɥɨɪɹɾʁʃʈʊʋʌʎʒʔʤʧʣʦβθχˈˌːᵊᵻ"
	for p in VoiceHost.WORDS:
		for l in FileAccess.get_file_as_string(p).split("\n", false):
			if l.begins_with("#"): continue
			var t := l.split("\t"); ok(t.size() in [2, 3] and not t[0].contains(" "), "%s: %s" % [p, l]); known[t[0].to_lower()] = true
			for i in range(1, t.size()): for ch in t[i]: ok(SOUNDS.contains(ch), "%s: the voices have no sound %s in %s" % [p, ch, t[0]])
	for x in ["niner", "juliett", "halden", "aurelia", "atis", "close_the"]: ok(known.has(x), "no pronunciation for " + x)
	if OS.get_name() == "Linux" and FileAccess.file_exists("/usr/bin/espeak-ng"): await _espeak()
	return f

func _espeak() -> void:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var rv := RadioVoices.new(); tree.root.add_child(rv); rv.start(true, false)
	for i in 300:
		await tree.create_timer(0.05).timeout
		if rv.ready_to_speak: break
	same(rv.engine, RadioVoices.Synth.ESPEAK, "without the natural voices espeak-ng speaks")
	var calm := rv.resolve({"speaker": 24}); var loud := rv.resolve({"speaker": 24, "loudness": 4.0}); var t := "Tower, {0.4}uh, Meridian two one four %d." % Time.get_ticks_msec()
	var k := [rv.prepare(t, calm), rv.prepare(t, loud)]
	var t0 := Time.get_ticks_msec()      # the clock on the wall: espeak-ng does not run as fast as the clock of the tests
	while rv.pending() > 0 and Time.get_ticks_msec() - t0 < 30000: await tree.process_frame
	var c0 := rv.clip(k[0]); var c1 := rv.clip(k[1]); ok(not c0.is_empty() and not c1.is_empty(), "espeak-ng gave nothing (%d failed)" % rv.failed)
	if not c0.is_empty() and not c1.is_empty(): ok(absf(c1.gain_db - c0.gain_db - 4.0) < 0.1, "4 dB louder: %.1f and %.1f" % [c0.gain_db, c1.gain_db])
	# old clips are thrown away while the game goes on
	for i in RadioVoices.KEEP_FILES + 30: FileAccess.open(RadioVoices.CACHE + "/old%d.wav" % i, FileAccess.WRITE).store_8(0)
	rv.rendered = 99; rv._count(); t0 = Time.get_ticks_msec(); var left := DirAccess.get_files_at(RadioVoices.CACHE)
	while left.size() > RadioVoices.KEEP_FILES + 5 and Time.get_ticks_msec() - t0 < 10000: await tree.process_frame; left = DirAccess.get_files_at(RadioVoices.CACHE)
	ok(left.size() <= RadioVoices.KEEP_FILES + 5, "%d clips on the disk" % left.size())
	for x in left: if x.begins_with("old"): DirAccess.remove_absolute(RadioVoices.CACHE + "/" + x)
	rv.queue_free(); await tree.process_frame
