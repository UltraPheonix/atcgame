extends RefCounted
## How a line is said: the words stay what they are, breath, "uh" and groups fit into the time the radio gives, and the mood follows the situation.
const Ph := preload("res://tests/radio_phraseology_test.gd")
const M := RadioSpoken.Mood
var f := []
func _need(ok: bool, what: String) -> void: if not ok: f.append(what)

## Only the words: no marks, no commas, no "uh", letters of a word together.
static func bare(s: String) -> String:
	var r := RegEx.create_from_string("\\{[^}]*\\}"); s = r.sub(s, "", true).replace("uh, ", "").replace("uh ", "").replace(",", "").replace("!", "").replace(".", "")
	return RadioSpoken.join_letters(s).strip_edges()

func run() -> Array:
	var hour: Variant = Sim.hour; Sim.hour = 14.0; RadioSpoken.forget()
	_need(RadioSpoken.join_letters("on the I L S for two seven right, I F R") == "on the ILS for two seven right, IFR", "letters: " + RadioSpoken.join_letters("on the I L S for two seven right, I F R"))
	_need(RadioSpoken.group_figures("squawk four five two one, Meridian two fourteen") == "squawk four five, two one, Meridian two fourteen", "groups: " + RadioSpoken.group_figures("squawk four five two one, Meridian two fourteen"))
	for s in ["contact Tower one one eight point three", "heading two six zero", "wind two seven zero at eight, runway two seven left", "descend one two thousand"]: _need(RadioSpoken.group_figures(s) == s, "torn apart: " + RadioSpoken.group_figures(s))
	for q in [["right heading zero six zero, one eight zero knots", ""], ["heading one two, three four", ""], ["expect flight level three four zero one zero minutes after departure", "expect flight level three four zero, one zero minutes after departure"], ["squawk four five two one.", "squawk four five, two one."]]:
		_need(RadioSpoken.group_figures(q[0]) == (q[1] if q[1] != "" else q[0]), "two values run together: " + RadioSpoken.group_figures(q[0]))
	for q in [["Halden Tower, good evening, Meridian two ninety, eight mile final, runway two seven left", "Halden Tower, good evening, Meridian two ninety, eight mile final runway two seven left"], ["Runway two seven left, cleared for takeoff, Skyhawk one seven two hotel bravo", ""],
		["Harborlink forty five, right heading zero six zero, one eight zero knots, cheers", "Harborlink forty five, right heading zero six zero, one eight zero knots cheers"]]:
		_need(RadioSpoken.fewer_commas(q[0], "k", 0.0) == (q[1] if q[1] != "" else q[0]), "in a hurry: " + RadioSpoken.fewer_commas(q[0], "k", 0.0))
	for q in ["Runway two seven left, cleared for takeoff, Meridian two fourteen", "Mayday, mayday, mayday, we have a fire"]: _need(RadioSpoken.look_for_word(q, "k") == q, "looks for nothing: " + RadioSpoken.look_for_word(q, "k"))
	_need("uh" in RadioSpoken.look_for_word("Halden Delivery, Meridian two fourteen, stand twelve, ready to copy", "k"), "nobody looks for his stand")
	var halves := RadioSpoken.breathe_between("Cleared to Boston via the Kelp One departure squawk four five, two one"); _need(not halves.contains(", {breath}two one"), "a breath inside a squawk: " + halves)
	var kinds := [&"CLEARANCE", &"PUSH", &"TAXI", &"TAKEOFF", &"CROSS", &"LANDING", &"TAXI_IN", &"CHECKIN", &"HANDOFF", &"MAYDAY", &"PAN", &"GOING_AROUND"]
	var n := 0; var uhs := 0; var breaths := 0; var long := 0
	for v in 23:
		for kind in kinds:
			var a := Ph.craft({"id": 5 + v, "callsign": "SKL%d" % (1400 + v), "flight_no": "1469", "spoken_callsign": "Skylark fourteen sixty niner", "airline": "SKL", "voice": v, "assigned_runway": "27L", "squawk": "4521", "stand": "A4", "fix": "KELP"})
			if kind in [&"LANDING", &"CHECKIN", &"HANDOFF"]: a.on_ground = false; a.is_arrival = true; a.approach_runway = "27R"; a.pos.y = 900.0
			if kind in [&"MAYDAY", &"PAN"]: a.emergency = "engine"; a.on_ground = false
			var text: String = Phraseology.pilot(a, kind, &"TWR", {}, {"seed": v, "first": v % 2 == 0, "repeat": 0, "waited": 0.0}).spoken
			for load_ in [0.1, 0.8]:
				var p := RadioSpoken.feel(RadioCast.pilot(a), a, load_); var l := RadioSpoken.line(text, p); RadioSpoken.forget(); n += 1
				_need(bare(l.text) == bare(text), "words changed: %s -> %s" % [text, l.text]); _need(l.text == RadioSpoken.line(text, p).text, "said in two ways"); RadioSpoken.forget()
				if "uh" in l.text.split(" ") or "uh," in l.text.split(" ") or l.text.contains("uh{"): uhs += 1; _need(not kind in [&"MAYDAY", &"PAN"], "somebody looks for words in an emergency")
				if "{breath}" in l.text: breaths += 1; _need(p.mood != M.RUSH, "a breath in a hurry: " + l.text)
				_need(l.text.count("{") <= 3, "too many marks: " + l.text); _need(l.who.rest[0] < l.who.rest[1] and l.who.air <= 0.08, "pauses and breath of " + l.text)
				var sec: float = text.split(" ", false).size() / (RadioSpoken.WPS * RadioVoices.NATURAL_TEMPO * float(p.tempo)) + 0.42 * l.text.count("{breath}") + 0.45 * int("uh" in l.text)
				if sec > Phraseology.duration(text) + 0.4: long += 1
			if v < 3 and kind in [&"CLEARANCE", &"MAYDAY"]: print("  ", RadioSpoken.line(text, RadioSpoken.feel(RadioCast.pilot(a), a, 0.1)).text)
	print("  %d lines: %d with an uh, %d with a breath, %d longer than the radio gives them" % [n, uhs, breaths, long])
	_need(uhs > n * 0.008 and uhs < n * 0.08, "uh in %d of %d lines" % [uhs, n]); _need(breaths > n * 0.12 and breaths < n * 0.75, "breath in %d of %d" % [breaths, n]); _need(long < n * 0.02, "%d lines are too long" % long)
	# the mood of the moment
	var a := Ph.craft({"id": 1, "callsign": "MBA214", "airline": "MBA", "on_ground": false, "gs": 180.0}); var calm := RadioSpoken.feel(RadioCast.pilot(a), a, 0.1)
	_need(calm.mood == M.CALM and RadioSpoken.mood_of(a, 0.9) == M.RUSH and RadioSpoken.mood_of(a, 0.1, 400.0) == M.TENSE, "calm, rush, waiting"); a.phase = Aircraft.Phase.GO_AROUND; _need(RadioSpoken.mood_of(a, 0.1) == M.TENSE, "go-around"); a.phase = Aircraft.Phase.FINAL
	a.emergency = "engine"; var bad := RadioSpoken.feel(RadioCast.pilot(a), a, 0.1); _need(bad.mood == M.EMERGENCY and bad.tempo > calm.tempo and bad.loudness > calm.loudness and bad.raise > 1.2 and not calm.has("raise") and bad.pitch == calm.pitch and bad.speaker == calm.speaker, "an emergency is not heard")
	a.on_ground = true; a.gs = 10.0; a.phase = Aircraft.Phase.TAXI_IN; var after := RadioSpoken.feel(RadioCast.pilot(a), a, 0.1); _need(after.mood == M.RELIEVED and after.tempo < bad.tempo, "nobody is relieved"); a.emergency = ""
	Sim.hour = 3.0; var night := 0; for i in 40: a.callsign = "MBA%d" % i; night += int(RadioSpoken.mood_of(a, 0.1) == M.TIRED)
	_need(night > 10 and night < 38 and RadioSpoken.mood_of(null, 0.1) == M.TIRED, "nobody is tired at three in the morning (%d of 40)" % night)
	# a line made ahead is the line that is played, also when the mood has changed in between
	Sim.hour = 14.0; RadioSpoken.forget(); a.callsign = "MBA214"; var t := "Meridian two fourteen, ready for departure."; var one := RadioSpoken.line(t, RadioSpoken.feel(RadioCast.pilot(a), a, 0.1)); var two := RadioSpoken.line(t, RadioSpoken.feel(RadioCast.pilot(a), a, 0.95)); _need(one == two, "the clip made ahead is thrown away")
	_need(not RadioSpoken.line(t, RadioSpoken.feel(RadioCast.pilot(a), a, 0.1), true).text.contains("{"), "marks at double speed")
	Sim.hour = hour; RadioSpoken.forget(); return f
