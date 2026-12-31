extends RefCounted
## Real lines of real shifts for a speech recogniser: are callsigns, runways, altitudes and frequencies understood? Not a check by itself, it only writes what is needed:
##   HALDEN_LINES=/some/folder godot --headless --path . --audio-driver Dummy --fixed-fps 60 res://tests/runner.tscn -- --suite=voices_lines [--lines=260]
## lines.json   what was said, by whom and in which mood; when it is there already the same lines are used again, so that two versions of the game can be compared
## job.txt      the same lines as orders for the helper: voice_host --model .. --out .. --words words.lst --finish < job.txt makes KEY.wav of each
## want.tsv     KEY, mood, the words
##   --all        not lines of shifts but everything that has a value: each heading, altitude, runway, frequency, taxiway, gate, code, letter, airline and type of plane
##                the game knows, in the words of a controller or a crew, spread over all speakers (--round=1 .. other values to other speakers)
##   --kokoro     as if the newer voices were not there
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

const P := preload("res://radio/phraseology.gd")
## Every value once. A line has about three of them, as on the air.
func _all(round_: int) -> Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 40 + round_; var v := {"hdg": [], "alt": [], "gate": [], "txy": [], "sq": [], "let": P.LETTERS.values(), "fix": [], "proc": [], "sel": []}
	for i in 36: v.hdg.append(P.digits("%03d" % (i * 10 + 10)))
	for i in 17: v.alt.append(P.altitude(1000.0 * (i + 1)))
	for i in 24: v.alt.append(P.altitude(18000.0 + 1000.0 * i))
	for i in [1500, 2500, 3500, 4500, 600, 1200, 1800]: v.alt.append(P.altitude(float(i)))
	for g in Airport.stands: v.gate.append(P.render("at " + P._stand(g)).spoken.trim_prefix("At ").trim_suffix("."))
	for t in Airport.PARALLELS.keys() + Airport.CONNECTORS.keys() + Airport.EXITS.keys() + Airport.CROSSINGS.keys(): v.txy.append(P.taxiway(t))
	for i in 48: v.sq.append(P.digits("%d%d%d%d" % [rng.randi() % 7 + 1 if rng.randi() % 7 < 6 else 0, rng.randi() % 8, rng.randi() % 8, rng.randi() % 8]))
	for x in P.FIX_SPOKEN: v.fix.append(P.fix(x))
	for x in Airport.ARR_FIXES.values(): v.proc.append(P.procedure(x.star) + " arrival")
	for x in Airport.DEP_FIXES.values(): v.proc.append(P.procedure(x.sid) + " departure")
	for i in 14: v.sel.append(P.digits("%d" % (2950 + i * 8)))
	var rw := ["27L", "27R", "09L", "09R"].map(func(r): return P.runway(r)); var fr := []
	for f in Airport.FREQ: if f != &"ATIS": fr.append([{&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Bay Center"}[f], P.frequency(Airport.FREQ[f])])
	var who := []
	for a in FlightPlans.airlines():
		for k in 5: var n := rng.randi_range(int(a.numbers[0]), int(a.numbers[1])); who.append(a.callsign + " " + P.group(str(n)))
	for k in 10: who.append(["Skyhawk", "Citation"][k % 2] + " " + FlightPlans.say_chars("%d%s%s" % [rng.randi_range(100, 989), "ABCDEFGHJKLMNPQRSTUVWXYZ"[rng.randi() % 24], "ABCDEFGHJKLMNPQRSTUVWXYZ"[rng.randi() % 24]]))
	var types: Array = AircraftTypes.T.values().map(func(t): return t.spoken)
	for k in v: var l: Array = v[k]; for i in l.size(): var j := rng.randi() % l.size(); var x = l[i]; l[i] = l[j]; l[j] = x
	for i in who.size(): var j := rng.randi() % who.size(); var x = who[i]; who[i] = who[j]; who[j] = x
	var at := {}; var next := func(k: String) -> String: var i: int = at.get(k, 0); at[k] = i + 1; return str(v[k][i % v[k].size()])
	var out := []; var n := 0; var speakers := []; for s in RadioVoices.FRESH: speakers.append(s)
	var need: int = maxi(v.gate.size(), 54); var forms := 12
	for i in maxi(need * 2, 54 * 8):
		var me: String = who[i % who.size()]; var r: String = rw[(i / forms + i) % 4]; var f: Array = fr[(i / forms + i / 3) % fr.size()]; var t := ""
		match i % forms:
			0: t = "%s, turn left heading %s, descend and maintain %s." % [me, next.call("hdg"), next.call("alt")]
			1: t = "Right heading %s, climb and maintain %s, %s." % [next.call("hdg"), next.call("alt"), me]
			2: t = "%s, contact %s on %s." % [me, f[0], f[1]]
			3: t = "%s on %s, %s." % [f[0], f[1], me]
			4: t = "Runway %s, taxi via %s, %s, hold short of runway %s, %s." % [r, next.call("txy"), next.call("txy"), rw[(i / forms + i + 1) % 4], me]
			5: t = "%s, runway %s, cleared to land, wind %s at %s." % [me, r, next.call("hdg"), P.digits(5 + i % 31)]
			6: t = "Cleared ILS runway %s approach, speed %s to %s mile final, %s." % [r, P.digits(160 + 10 * (i / forms % 9)), P.digits(4 + i % 3), me]
			7: t = "Cleared to %s via the %s, climb via S I D, squawk %s, %s." % [["Boston", "Chicago", "Denver"][i % 3], next.call("proc"), next.call("sq"), me]
			8: t = "%s, taxi to %s via %s, %s." % [me, next.call("gate"), next.call("txy"), next.call("txy")]
			9: t = "Halden Ground, %s, %s, ready to taxi with information %s." % [me, next.call("gate"), next.call("let")]
			10: t = "Halden Tower, %s, number two behind the %s, altimeter %s." % [me, types[i / forms % types.size()], next.call("sel")]
			11: t = "%s, proceed direct %s, cross at %s, altimeter %s." % [me, next.call("fix"), next.call("alt"), next.call("sel")]
		var sp: int = speakers[(i + round_ * 7 + i / speakers.size() * 5) % speakers.size()]; n += 1
		out.append({"text": t, "spoken": t, "pos": "TWR", "from": "PILOT", "kind": "ALL", "who": {"speaker": sp, "tempo": 1.0, "pitch": 1.0, "loudness": 0.0, "crew": i % 2 == 1, "breath": 0.3, "uh": 0.0}, "mood": [0, 0, 0, 1, 0, 0, 3, 0, 0, 2, 1, 0][(i / 5) % 12]})
	return out

func run() -> Array:
	var dir := OS.get_environment("HALDEN_LINES"); if dir == "": print("  HALDEN_LINES names no folder: nothing written"); return []
	var n := 260; for a in OS.get_cmdline_user_args(): if a.begins_with("--lines="): n = int(a.trim_prefix("--lines="))
	var all := "--all" in OS.get_cmdline_user_args(); var round_ := 0; for a in OS.get_cmdline_user_args(): if a.begins_with("--round="): round_ = int(a.trim_prefix("--round="))
	DirAccess.make_dir_recursive_absolute(dir); var file := dir.path_join("lines.json")
	if not FileAccess.file_exists(file): var w := FileAccess.open(file, FileAccess.WRITE); w.store_string(JSON.stringify(_all(round_) if all else _collect(n), " ")); w.close()
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string(file)); var had: RadioVoices = Radio.voices
	var rv := RadioVoices.new(); var pen := Pen.new(); rv.host = pen; rv.engine = RadioVoices.Synth.NATURAL; rv.ready_to_speak = true; Radio.voices = rv; var was := RadioVoices.fresh_there; RadioVoices.fresh_there = VoiceHost.find().get("phonon", "") != "" and not "--kokoro" in OS.get_cmdline_user_args(); var want := PackedStringArray()
	for x: Dictionary in lines:
		var p: Dictionary = x.who; p.speaker = int(p.speaker)
		var l := RadioSpoken.line(x.spoken, RadioSpoken.in_mood(p, int(x.mood))); var key := rv.prepare(l.text, rv.resolve(l.who), 2)
		if rv._queue.is_empty() or rv._queue.back().key != key: continue
		rv._tell(rv._queue.back()); want.append("%s\t%s\t%s\t%s" % [key, RadioSpoken.Mood.keys()[int(x.mood)], x.spoken, l.text])
	for o in [["job.txt", pen.lines], ["want.tsv", want]]: var w := FileAccess.open(dir.path_join(o[0]), FileAccess.WRITE); w.store_string("\n".join(PackedStringArray(o[1])) + "\n"); w.close()
	print("  %d lines written to %s" % [want.size(), dir]); Radio.voices = had; RadioVoices.fresh_there = was; rv.host = null; rv.free(); return []
