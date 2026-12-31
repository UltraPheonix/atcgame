extends RefCounted
## The newer voices (Phonon 31M) and who has them: every person one of his own, of the same sex, the same order as in the file tools/voice_host/phonon_voices.lst,
## and somebody of Kokoro behind each of them for the day the files are not there.
var f := []
func ok(c: bool, what: String) -> void: if not c: f.append(what)

func run() -> Array:
	var S := RadioVoices.SPEAKERS; var F := RadioVoices.FRESH; var used := {}; var was := RadioVoices.fresh_there
	for s in S.size():
		if RadioCast.ABOUT[s][0] > 0.0: ok(F.has(s), "speaker %d (%s) has no newer voice" % [s, S[s][0]])
		var k := RadioVoices.kokoro_of(s); ok(k < 54 and S[k][1] == S[s][1] and (k == s or RadioCast.ABOUT[k][0] > 0.0), "speaker %d falls back to %d" % [s, k])
	for s in F: ok(not used.has(F[s][0]), "speakers %d and %s have one voice" % [s, used.get(F[s][0])]); used[F[s][0]] = s
	var file := ProjectSettings.globalize_path("res://tools/voice_host/phonon_voices.lst")
	if FileAccess.file_exists(file):
		var v := 0
		for l in FileAccess.get_file_as_string(file).split("\n", false):
			if l[0] == "#": continue
			var p := l.split("\t"); ok(F.get(int(p[5]), [-1])[0] == v and S[int(p[5])][1] == p[3], "line %d of the list, %s, is not speaker %s" % [v, p[1], p[5]]); v += 1
		ok(v == F.size(), "%d voices in the list, %d in use" % [v, F.size()])
	# --- with and without the files: the same person, another order to the helper, another clip on the disk
	var rv := RadioVoices.new(); var pen := Pen.new(); rv.host = pen; rv.engine = RadioVoices.Synth.NATURAL; rv.ready_to_speak = true; var line := "Two seven left, cleared to land, Novus eighty one."; var keys := []
	for there in [true, false]:
		RadioVoices.fresh_there = there
		for s in [58, 13]:
			var who := rv.resolve({"speaker": s, "tempo": 1.0}); keys.append(RadioVoices.key_of(RadioVoices.Synth.NATURAL, line, who)); ok(int(who.speaker) == s, "speaker %s" % [who]); rv._tell({"key": "k", "prio": 1, "who": who, "text": line})
	var said := pen.lines.map(func(l: String) -> String: return l.split("\t")[3])
	RadioVoices.fresh_there = true; var on := RadioVoices.fresh_on; RadioVoices.fresh_on = false; ok(rv.resolve({"speaker": 13}).fresh == "" and rv.resolve({"speaker": 58}).fresh == "", "the player has switched them off"); RadioVoices.fresh_on = on; RadioVoices.fresh_there = false
	ok(said == ["25/%d/%d" % [F[58][0], F[58][1]], "13/%d/%d" % [F[13][0], F[13][1]], "25", "13"], "orders %s" % [said]); ok(keys[0] != keys[2] and keys[1] != keys[3], "one clip for two voices")
	# --- the own callsign at the end goes a little faster, and nobody reads the mark aloud
	RadioVoices.fresh_there = true; var crew := {"speaker": 13, "crew": true, "tempo": 1.0, "pitch": 1.0, "loudness": 0.0, "uh": 0.0, "breath": 0.1}
	var a := RadioSpoken.line(line, RadioSpoken.in_mood(crew, RadioSpoken.Mood.CALM)); ok("{own}Novus eighty one" in a.text, "no mark: " + a.text);
	RadioVoices.fresh_there = false; a = RadioSpoken.line("Runway " + line.to_lower().replace("novus", "Novus"), RadioSpoken.in_mood(crew, RadioSpoken.Mood.CALM)); ok(not "{own}" in a.text, "Kokoro does not know this mark")
	var args := VoiceHost.build_args("/m", "/o", "/w", "/l", 8, true, false, "/p h", "/s"); ok(args.has("/p h") and args.has("/s") and not VoiceHost.build_args("/m", "/o", "/w", "/l", 8, true).has("--phonon"), "arguments %s" % [args])
	RadioVoices.fresh_there = was; rv.host = null; rv.free(); return f

class Pen extends VoiceHost:
	var lines := []
	func alive() -> bool: return true
	func _send(line: String) -> bool: lines.append(line); return true
