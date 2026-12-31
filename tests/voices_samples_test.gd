extends RefCounted
## Makes sound samples of the voices as they are heard in the game, for listening. Not a check. In real time, with the natural voices installed:
##   HALDEN_SAMPLES=/some/folder godot --path . --headless --audio-driver Dummy res://tests/runner.tscn -- --suite=voices_samples --voice [--only=tower,people]
const Ph := preload("res://tests/radio_phraseology_test.gd")
const M := RadioSpoken.Mood
var tree: SceneTree
var dir := ""
var crews := {}

## name -> aircraft fields. dist in km.
const CREWS := {
	"meridian": {"callsign": "MBA214", "airline": "MBA", "type": "A320", "voice": 0, "km": 3}, "skylark": {"callsign": "SKL1469", "airline": "SKL", "type": "B738", "voice": 1, "km": 12}, "crown": {"callsign": "PCR18", "airline": "PCR", "type": "B77W", "voice": 0, "km": 62},
	"aurelia": {"callsign": "AUR72", "airline": "AUR", "type": "A333", "voice": 3, "km": 48}, "albatross": {"callsign": "ALB41", "airline": "ALB", "type": "B789", "voice": 2, "km": 35}, "harbor": {"callsign": "HBL4120", "airline": "HBL", "type": "AT76", "voice": 5, "km": 20},
	"cessna": {"callsign": "N734KA", "airline": "", "type": "C172", "voice": 1, "km": 22}, "vertex": {"callsign": "VTX608", "airline": "VTX", "type": "B748", "voice": 8, "km": 5}, "ridgeline": {"callsign": "RDG3312", "airline": "RDG", "type": "CRJ9", "voice": 7, "km": 8}, "sunterra": {"callsign": "SNT640", "airline": "SNT", "type": "A321", "voice": 9, "km": 30},
	"preston": {"callsign": "MBA214", "airline": "MBA", "type": "A320", "voice": 0, "km": 9}, "russell": {"callsign": "SKL505", "airline": "SKL", "type": "B738", "voice": 1, "km": 3}, "luca": {"callsign": "AUR612", "airline": "AUR", "type": "A320", "voice": 3, "km": 13}, "micah": {"callsign": "NVC81", "airline": "NVC", "type": "A320", "voice": 1, "km": 6}}
## who, words, mood ("" = calm). who: a crew, "you", a co-worker (room), "phone:", "red:", "hall:", "desk:" + id
const PIECES := {
	"1_tower": [["skylark", "Halden Tower, morning, Skylark fourteen sixty niner, I L S runway two seven right, eight miles out."], ["you", "Skylark fourteen sixty niner, Halden Tower, good morning, number two behind an Airbus three twenty, wind two seven zero at eight, runway two seven right, cleared to land."],
		["skylark", "Number two, cleared to land two seven right, Skylark fourteen sixty niner."], ["meridian", "Tower, Meridian two fourteen, holding short runway two seven left, ready."], ["you", "Meridian two fourteen, runway two seven left, line up and wait."], ["meridian", "Line up and wait, two seven left, Meridian two fourteen."],
		["cessna", "Halden Tower, Cessna seven three four Kilo Alfa, one two miles north at two thousand five hundred, request to cross overhead."], ["you", "Cessna four Kilo Alfa, cross overhead at two thousand five hundred, report the bay in sight."], ["cessna", "Overhead at two thousand five hundred, will call the bay in sight, four Kilo Alfa."]],
	"2_approach_far": [["crown", "Halden Approach, good evening, Crown eighteen heavy, descending flight level one four zero, information Bravo."], ["you", "Crown eighteen heavy, Halden Approach, descend and maintain six thousand, altimeter two niner niner two."], ["crown", "Descend and maintain six thousand, two niner niner two, Crown eighteen heavy."],
		["aurelia", "Halden Approach, Aurelia seventy two heavy, level six thousand, we have Bravo."], ["harbor", "Approach, Harborlink forty one twenty, any chance of direct Kelp?"], ["albatross", "Halden Approach, good evening, Albatross forty one heavy, leaving niner thousand for six thousand."], ["sunterra", "Sunterra six forty, turning left heading two six zero, reducing one eight zero knots."]],
	"3_emergency": [["meridian", "Mayday, mayday, mayday, Halden Tower, Meridian two fourteen, we've lost an engine, we need to come straight back. One hundred forty two souls on board, sixty minutes of fuel.", "EMERGENCY"], ["you", "Meridian two fourteen, Halden Tower, mayday received, fly heading zero niner zero, climb and maintain three thousand, both runways are yours."],
		["meridian", "Heading zero niner zero, three thousand, Meridian two fourteen. We'd like the fire trucks to meet us, please.", "EMERGENCY"], ["meridian", "Tower, Meridian two fourteen has stopped on the runway, everybody is all right. Thank you for the help.", "RELIEVED"]],
	"4_rush_and_night": [["ridgeline", "Halden Ground, Ridgeline thirty three twelve, clear of two seven right at Bravo four, request taxi to gate alpha six.", "RUSH"], ["you", "Ridgeline thirty three twelve, taxi to gate alpha six via Bravo, hold short of Charlie three.", "RUSH"], ["skylark", "Ground, Skylark fourteen sixty niner, pushing back from gate alpha four, ready to taxi.", "RUSH"],
		["vertex", "Halden Ground, Vertex six zero eight heavy, cargo stand two, ready for the push.", "TIRED"], ["desk:hana", "Vertex six zero eight heavy, push and start approved, face east.", "TIRED"], ["vertex", "Push and start, facing east, Vertex six zero eight heavy.", "TIRED"]],
	"5_people": [["walter", "Good morning. The wind turns in the afternoon, so we will change runways at about 14:30."], ["ingrid", "Two heavies from the east, then a gap of six minutes. You can have it for departures."], ["samuel", "Hey, uh, gate A4 is blocked again. I'll send Meridian around the south side."], ["noor", "Your coffee is on the desk. And the plan for Seattle was wrong, I fixed it."],
		["june", "The left screen flickers because the cable is loose. Give me two minutes and it's done."], ["olav", "Pump two is running hot. I would rather change it tonight than wait for it to stop."], ["helena", "The report from last night was good. Go home on time today, please."]],
	"6_lines": [["phone:ops", "Ops here. We found a bird on 27L, two minutes, then the runway is yours again."], ["phone:fire", "Fire station. Two trucks are on the way to stand 14, we are there in 90 seconds.", "TENSE"], ["phone:terminal", "Terminal desk. There are 180 passengers waiting at gate B12, do you know when it moves?"], ["red:center", "Halden, this is Bay Center. We stop all traffic from the north for 15 minutes, there is a storm over Kelp."],
		["hall:terminal", "Meridian flight two fourteen to Seattle is now ready at gate alpha four."], ["car", "Halden Tower, Ops one, holding short of two seven left at Charlie two, request to enter for a bird check."]],
	"7_two_at_once": [["both", "Tower, Skylark fourteen sixty niner, ready for departure, two seven left.", "Halden Tower, Albatross forty one heavy, established I L S two seven right."], ["you", "Two at once. Skylark first, then Albatross, say again."]],
	"8_information": [["atis", "Halden Bay International information Bravo, time zero niner three zero. Wind two six zero at eight. Visibility one zero. Scattered clouds one two thousand. Temperature one seven, dew point niner. Altimeter two niner niner two. I L S and visual approach in use, landing runway two seven right, departing runway two seven left. Advise on initial contact you have information Bravo."]],
	# one minute of a shift with everybody in it, as the owner hears it each time the voices are changed. The number: seconds until the next one speaks
	"9_everybody": [["desk:walter", "Meridian two fourteen, wind two six zero at one two, runway two seven left, cleared to land.", "CALM", 0.38], ["preston", "Two seven left, cleared to land, Meridian two fourteen.", "CALM", 0.75],
		["russell", "Clear of two seven right at Golf four, holding short of two seven left, Ground on one two one point niner, Skylark five zero five.", "RUSH", 0.55], ["luca", "Halden Tower, good evening, Aurelia six one two, on the I L S for runway two seven right, seven mile final.", "CALM", 0.7],
		["ingrid", "Can you take Ground for a minute? I have to call the fire station about the runway check.", "CALM", 0.6], ["micah", "Mayday, mayday, mayday, Halden Tower, Novus eighty one, engine failure, right engine, turning back, request runway two seven left, one hundred forty two on board.", "EMERGENCY", 0.3],
		["desk:walter", "Novus eighty one, Halden Tower, roger mayday. Runway two seven left is yours, wind two six zero at one two.", "CALM", 0.45], ["truck", "Tower, fire chief, three trucks are at Alfa six, the foam is ready, we follow him down the runway as soon as he has passed.", "TENSE", 0.85],
		["phone:airline", "This is the Meridian office. Flight two fourteen has forty two people with a connection at eight ten. Is there any chance of gate twelve?", "CALM", 0.7]]}
## crews of that minute with the voice they always have there: [speaker, tempo, pitch]
const VOICES := {"preston": [13, 1.0, 1.0], "russell": [18, 1.03, 0.99], "luca": [36, 1.0, 1.0], "micah": [15, 1.0, 1.0]}

func _person(w: Array) -> Dictionary:
	var who: String = w[0]; var p: Dictionary; var ac: Aircraft = null
	if CREWS.has(who): ac = crews[who]; p = RadioCast.pilot(ac)
	elif who == "truck": ac = crews.truck; p = RadioCast.staff("chief")
	elif who == "car": ac = crews.car; p = RadioCast.pilot(ac)
	elif who == "you": p = RadioCast.player()
	elif who == "atis": p = RadioCast.desk(&"ATIS")
	else: p = RadioCast.staff(who.get_slice(":", 1) if ":" in who else who)
	var mood: String = w[2] if w.size() > 2 else "CALM"; var h: Array = RadioSpoken.HOW[M[mood]]; var k := 0.6 if ac == null else 1.0; var q := p.duplicate()
	q.merge({"mood": M[mood], "tempo": p.tempo * lerpf(1.0, h[0], k), "pitch": p.pitch * lerpf(1.0, h[1], k), "loudness": h[2] * k, "breath": p.get("breath", 0.0) * h[3], "uh": p.get("uh", 0.0) * h[4], "commas": h[5]}, true)
	if who == "atis": q = p
	elif ac == null and not who.begins_with("desk") and who != "you": q = RadioTalker.manner(p, StringName(who.get_slice(":", 0)) if ":" in who else &"room", mood == "TENSE")
	return {"p": q, "ac": ac}

func _spoken(w: Array, text := "") -> Dictionary:
	var a := _person(w); var t: String = text if text != "" else w[1]; if a.ac == null and w[0] != "you": t = VoiceText.say(t)
	var l := RadioSpoken.line(t, a.p); a.who = Radio.voices.resolve(l.who); a.key = Radio.voices.prepare(l.text, a.who, 2); a.pitch = l.who.pitch; a.said = l.text; return a

func run() -> Array:
	dir = OS.get_environment("HALDEN_SAMPLES"); if dir == "": print("  HALDEN_SAMPLES names no folder: nothing made"); return []
	tree = Engine.get_main_loop() as SceneTree; DirAccess.make_dir_recursive_absolute(dir); Sim.running = false; Sim.hour = 10.0; Game.state = Game.State.SHIFT; Engine.max_fps = 60
	if Radio.voices == null: return ["start it with --voice"]
	for i in 600: if not Radio.voices.ready_to_speak: await tree.create_timer(0.1).timeout
	var only := PackedStringArray(); for x in OS.get_cmdline_user_args(): if x.begins_with("--only="): only = x.trim_prefix("--only=").split(",")
	for n in CREWS:
		var d: Dictionary = CREWS[n]; var a := Ph.craft(d.duplicate().merged({"id": 10 + crews.size(), "controller": &"TWR", "engines_on": true, "on_ground": d.km < 6, "ias": 190.0, "pos": Vector3(d.km * 1000.0, 1500, 0)})); a.id = 10 + crews.size(); crews[n] = a; Sim.aircraft.append(a); RadioCast.pilot(a)
		if VOICES.has(n): a.tags.mouth = VOICES[n] + [a.callsign]
		print("  %-10s %s" % [n, RadioVoices.SPEAKERS[RadioCast.pilot(a).speaker]])
	var ear := Camera3D.new(); tree.root.add_child(ear); ear.global_position = Audio.listener; ear.make_current()
	var car := Ph.craft({"id": -101, "callsign": "Ops 1", "airline": "Ops", "type": "C172", "voice": 14}); car.id = -101; crews.car = car
	var truck := Ph.craft({"id": -102, "callsign": "Fire", "airline": "Ops", "type": "C172", "voice": 14}); truck.id = -102; crews.truck = truck
	var out := []
	for name_ in PIECES:
		if not only.is_empty() and not Array(only).any(func(o): return o in name_): continue
		var items := []
		for w: Array in PIECES[name_]:
			if w[0] == "both": items.append([w, _spoken(["skylark", w[1]]), _spoken(["albatross", w[2]])])
			else: items.append([w, _spoken(w)])
		var t0 := Time.get_ticks_msec()
		while items.any(func(i): return i.slice(1).any(func(x): return Radio.voices.clip(x.key).is_empty())) and Time.get_ticks_msec() - t0 < 900000:
			await tree.create_timer(0.5).timeout
			for i in items: for x in i.slice(1): Radio.voices.prepare(x.said, x.who, 2)          # in the game a line that waits too long is dropped
		for i in items: for s in i.slice(1): if Radio.voices.clip(s.key).is_empty(): out.append("%s: no clip for %s" % [name_, s.said])
		await _play(name_, items); print("  %s made after %d s" % [name_, (Time.get_ticks_msec() - t0) / 1000])
	for n in crews: Sim.aircraft.erase(crews[n])
	ear.queue_free()
	return out

func _play(name_: String, items: Array) -> void:
	var sp := RadioSpeaker.new(); sp.voices = Radio.voices; sp.by_itself = false; tree.root.add_child(sp)
	var r := AudioEffectRecord.new(); var b := AudioServer.get_bus_index(&"Master"); AudioServer.add_bus_effect(b, r); r.set_recording_active(true); await tree.create_timer(0.3).timeout
	for i in items:
		var w: Array = i[0]; var a: Dictionary = i[1]; var c: Dictionary = Radio.voices.clip(a.key); if c.is_empty(): continue
		var way: String = w[0].get_slice(":", 0); print("      %-12s %5.1f s  %s" % [w[0], c.length, a.said])
		if w[0] == "both": sp.clash([a.key, i[2].key], 2.6, RadioCast.scene(null)); await tree.create_timer(2.6).timeout; sp.close(); await tree.create_timer(1.0).timeout; continue
		if a.ac != null or way in ["you", "desk", "atis"]:
			var s := RadioCast.scene(a.ac, a.ac == null)
			if w.size() > 2 and w[2] == "EMERGENCY": s.alarm = true
			sp.open(a.key, a.pitch, c.length + 0.3, w[0] == "you", true, s); await tree.create_timer(0.2).timeout
			while sp._voice.playing or sp._up: await tree.process_frame
			sp.close(); await tree.create_timer(w[3] if w.size() > 3 else randf_range(0.45, 0.8)).timeout; continue
		var id: String = w[0].get_slice(":", 1) if ":" in w[0] else w[0]; var by: StringName = StringName(way) if ":" in w[0] else &"room"
		var seat: float = {"walter": -1.6, "ingrid": 1.8, "samuel": 2.6, "noor": -2.4, "june": 0.8, "olav": -0.9, "helena": 0.4}.get(id, 0.0); _direct(id, a, by, Audio.listener + Vector3(seat, 0.0, -1.2))
		await tree.create_timer(0.3).timeout
		while RadioTalker.busy(by): await tree.process_frame
		await tree.create_timer(w[3] if w.size() > 3 else 0.6).timeout
	r.set_recording_active(false); var rec := r.get_recording()
	for k in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
		if AudioServer.get_bus_effect(b, k) == r: AudioServer.remove_bus_effect(b, k)
	sp.queue_free(); if rec != null: rec.save_to_wav(dir.path_join(name_ + ".wav"))

## The clip that is ready, on its way, without waiting for the queue.
func _direct(id: String, a: Dictionary, way: StringName, at: Vector3) -> void:
	var t := RadioTalker.me(); if not t.lanes.has(way): t._open_lane(way)
	t.lanes[way].queue.append({"who": id, "id": id, "key": a.key, "at": at, "text": "", "urgent": true, "t": 0.0})
