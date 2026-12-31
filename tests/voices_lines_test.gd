extends RefCounted
## Real lines of real shifts for a speech recogniser: are callsigns, runways, altitudes and frequencies understood? Not a check by itself, it only writes what is needed:
##   HALDEN_LINES=/some/folder godot --headless --path . --audio-driver Dummy --fixed-fps 60 res://tests/runner.tscn -- --suite=voices_lines [--lines=260]
## lines.json   what was said, by whom and in which mood; when it is there already the same lines are used again, so that two versions of the game can be compared
## job.txt      the same lines as orders for the helper: voice_host --model .. --out .. --words words.lst --finish < job.txt makes KEY.wav of each
## want.tsv     KEY, mood, the words
class Pen extends VoiceHost:
	var lines := []
	func alive() -> bool: return true
	func _send(line: String) -> bool: lines.append(line); return true

func _collect(n: int) -> Array:
	var got := {}; var on := func(m: Dictionary) -> void:
		if m.spoken == "" or m.kind == "BLOCKED" or got.has(m.spoken) or m.spoken.split(" ").size() < 5: return
		var ac: Aircraft = Sim.find(m.callsign) if m.callsign != "" else null; var pilot: bool = m.from == "PILOT"
		if pilot and ac == null: return
		var p := RadioCast.pilot(ac) if pilot else (RadioCast.player() if m.pos == &"TWR" else RadioCast.desk(m.pos))
		got[m.spoken] = {"text": m.text, "spoken": m.spoken, "pos": str(m.pos), "from": m.from, "kind": str(m.kind), "who": p, "mood": int(RadioSpoken.mood_of(ac if pilot else null, Radio.load_of(m.pos), Radio.waiting_time(ac) if pilot else -1.0))}
	Bus.radio_message.connect(on)
	for s in [[7, 9.0, "fair", 0.8], [3, 17.0, "storm", 1.6], [11, 2.0, "fog", 0.6], [5, 12.0, "fair", 1.8]]:
		var staff := {}; for p in Airport.POSITIONS: staff[p] = "AI"
		Game.start_shift({"seed": s[0], "hour": s[1], "weather": s[2], "traffic": s[3], "minutes": 600.0, "events": true, "dynamic_weather": true, "staffing": staff}); Sim.running = false
		for i in 12000: Sim.step(0.1)
	Bus.radio_message.disconnect(on); Game.to_menu()
	# all kinds of moods: first the rare ones, then from everywhere in the shifts
	var by := {}; for x in got.values(): by.get_or_add(x.mood, []).append(x)
	print("  %d different lines, by mood %s" % [got.size(), by.keys().map(func(k): return "%s %d" % [RadioSpoken.Mood.keys()[k], by[k].size()])])
	var out := []; var moods := by.keys(); moods.sort_custom(func(a, b): return by[a].size() < by[b].size()); var left := moods.size()
	for k in moods:
		var l: Array = by[k]; var want := mini(l.size(), (n - out.size()) / left); left -= 1
		for i in want: out.append(l[i * l.size() / want])
	return out

func run() -> Array:
	var dir := OS.get_environment("HALDEN_LINES"); if dir == "": print("  HALDEN_LINES names no folder: nothing written"); return []
	var n := 260; for a in OS.get_cmdline_user_args(): if a.begins_with("--lines="): n = int(a.trim_prefix("--lines="))
	DirAccess.make_dir_recursive_absolute(dir); var file := dir.path_join("lines.json")
	if not FileAccess.file_exists(file): var w := FileAccess.open(file, FileAccess.WRITE); w.store_string(JSON.stringify(_collect(n), " ")); w.close()
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string(file)); var had: RadioVoices = Radio.voices
	var rv := RadioVoices.new(); var pen := Pen.new(); rv.host = pen; rv.engine = RadioVoices.Synth.NATURAL; rv.ready_to_speak = true; Radio.voices = rv; var want := PackedStringArray()
	for x: Dictionary in lines:
		var p: Dictionary = x.who; p.speaker = int(p.speaker)
		var l := RadioSpoken.line(x.spoken, RadioSpoken.in_mood(p, int(x.mood))); var key := rv.prepare(l.text, rv.resolve(l.who), 2)
		if rv._queue.is_empty() or rv._queue.back().key != key: continue
		rv._tell(rv._queue.back()); want.append("%s\t%s\t%s\t%s" % [key, RadioSpoken.Mood.keys()[int(x.mood)], x.spoken, l.text])
	for o in [["job.txt", pen.lines], ["want.tsv", want]]: var w := FileAccess.open(dir.path_join(o[0]), FileAccess.WRITE); w.store_string("\n".join(PackedStringArray(o[1])) + "\n"); w.close()
	print("  %d lines written to %s" % [want.size(), dir]); Radio.voices = had; rv.host = null; rv.free(); return []
