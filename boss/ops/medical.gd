extends BossPlaneOp
## Somebody is ill in a plane, and a few minutes later somebody falls down in the hall. We have one ambulance, the city's second one is seven minutes away, and the firemen know first aid too.
##   a    the one on board: strength 1..0, loses a_rate a second until somebody helps      b   the one in the hall
##   what "heart" "faint" "sugar" "birth" "nuts"      care  "" "someone" "crew" "doctor"

const SICK := {"heart": [0.0011, "pain in the chest", "Perhaps the heart"], "faint": [0.0002, "he has fainted, he's awake again", "Fainted, awake again"], "sugar": [0.0005, "a girl who doesn't answer any more", "Does not answer, perhaps sugar"], "birth": [0.0004, "a woman who is having her baby, now", "A baby is on its way"], "nuts": [0.0012, "a man who can't breathe, he ate something", "Cannot breathe, ate something"]}
func mine_too() -> Dictionary: return {
	"ask_them": ["APP", "Ask how the passenger is. Awake? Breathing?"], "first": ["APP", "They're number one. Everybody makes room"], "gate": ["guard", "Go to the west gate and lead the city's ambulance in", 0.0, "", "guard"],
	"near": ["ramp", "Keep a gate free for them, close to the road"], "to_plane": ["liaison", "Our ambulance goes to the gate and waits for the plane", 260.0, "The plane's nearly here. I'm sending our ambulance to the gate."], "to_hall": ["liaison", "Our ambulance goes to the hall", 150.0, "The ambulance asks me where to go. I'm sending it to the hall."],
	"city": ["liaison", "Call the city's ambulance too", 170.0, "I've called the city. One ambulance isn't enough."], "crew_in": ["chief", "Send one of your crews to the hall. They know first aid"], "box": ["guard", "Take the heart starter off the wall and run", 0.0, "", "guard"],
	"doctor": ["liaison", "Call through the loudspeakers for a doctor"], "crowd": ["ramp", "Keep the people away from him, and put up a screen"], "hospital": ["liaison", "Tell the hospital that two are coming"],
}
func begin() -> void:
	var a := plane(); board(a); var r: float = b.rng.randf(); var w: String = "heart" if r < 0.30 else ("faint" if r < 0.48 else ("sugar" if r < 0.66 else ("nuts" if r < 0.82 else "birth"))); put("what", w); put("a", 1.0); put("b", 1.0); put("a_rate", float(SICK[w][0])); put("b_what", "fall" if rnd(0.3) else "heart"); put("row", b.rng.randi_range(3, 31))
	mayday(&"PAN", one(["{cs}, we have a passenger who isn't well", "{cs}, there's somebody ill in the cabin, row %d" % int(val("row")), "{cs}, a passenger needs a doctor, we don't know how bad it is"]), one(["could we have an ambulance at the gate", "we'd like to be on the ground soon"])); fact("a", "Somebody on board is ill", "captain")
	tell("APP", one(["{cs} has somebody ill on board. They ask for an ambulance at the gate.", "Somebody's ill on {cs}. They don't sound worried yet."]), "desk"); later(span(70.0, 170.0), "hall"); later(span(120.0, 200.0), "crew_says")
	if rnd(0.7): b.incidents.later(str(one(["lift_stuck", "bags", "gate_blocked", "crowd", "quarrel"])), span(180.0, 420.0), [i.id])
func flying(_a: Aircraft) -> void: fact("eta", "Lands on runway %s at about %s" % [BossWorld.rw(lands_on()), clock(b.time + eta())], "APP")
func second() -> void:
	super()
	if on("over"): return
	for k: String in ["a", "b"]:
		if k == "b" and not on("hall") or on(k + "_safe") or on(k + "_dead"): continue
		var rate: float = float(val("a_rate")) if k == "a" else (0.0042 if str(val("b_what")) == "heart" and float(val("b")) > 0.0 else 0.0003); var care := str(val(k + "_care", ""))
		rate *= {"": 1.0, "someone": 0.33, "crew": 0.12, "doctor": 0.10, "box": -0.4}.get(care, 1.0); put(k, clampf(float(val(k)) - rate, 0.0, 1.0))
		if float(val(k)) <= 0.0: put(k + "_dead"); d.dead += 1; cost(6.0, "Help came too late" if k == "b" else "Help came too late for a passenger", "people"); tell(_by(k), one(["He's gone. We've stopped.", "It's no use any more. I'm sorry."]) if k == "b" or str(val("what")) != "birth" else "The baby isn't breathing."); fact(k, "Died before help came" if k == "b" else "Died on board", _by(k), "confirmed"); danger(3)
	if (on("a_safe") or on("a_dead")) and (on("b_safe") or on("b_dead")): put("over"); later(span(60.0, 110.0), "calls_back"); phase("after"); danger(0)
	elif since_phase() > 1300.0 and not on("over"): for k: String in ["a", "b"]: if not on(k + "_dead"): put(k + "_safe")
func _by(k: String) -> String: return "captain" if k == "a" and not on("at_gate") else ("ambulance" if on(k + "_amb") else ("fire2" if str(val(k + "_care", "")) == "crew" else ("guard" if here("guard") else "ramp")))

func when(what: String, arg: Variant) -> void:
	match what:
		"stand_by": later(4.0, "crew_says")
		"crew_says":
			if on("crew_told") or on("down"): return
			crew_told(souls()); var s: Array = SICK[str(val("what"))]; pilot("{cs}, it's %s" % s[1]); fact("a", "Row %d: %s" % [int(val("row")), str(s[2]).to_lower()], "captain"); if float(s[0]) > 0.0008: danger(2)
			if str(val("a_care", "")) == "" and rnd(0.4): put("a_care", "doctor"); later(15.0, "on_board")
		"on_board": pilot(one(["{cs}, there's a doctor on board, she's with %s now" % ("her" if str(val("what")) in ["sugar", "birth"] else "him"), "{cs}, a nurse from row nine is helping"])); fact("a_help", "Somebody on board knows what to do", "captain")
		"hall": _hall()
		"dont": if on("hall") and str(val("b_care", "")) == "": tell("ramp", one(["He isn't moving, and he's going grey.", "People are standing round him. Nobody's doing anything."]), "phone")
		"someone": if str(val("b_care", "")) == "": put("b_care", "someone"); fact("b_help", "A woman from the queue is pressing on his chest", "ramp")
		"crew_there": put("b_care", "crew" if str(val("b_care", "")) != "box" else "box"); fact("b_help", "Two firemen are with him", "fire2", "confirmed"); tell("fire2", one(["We're with him. We've taken over.", "We've got him. Tell people to stop filming."]))
		"box": put("b_care", "box"); fact("b_help", "The heart starter is on him", "guard", "confirmed"); tell("guard", one(["It's given him one shock. It says: go on pressing.", "The machine talks to me. He's got a pulse again, I think."]) if str(val("b_what")) == "heart" else "The machine says no shock. His heart's fine. He's hit his head."); if str(val("b_what")) == "heart": sure("b")
		"called":
			if rnd(0.62): put("b_care", "doctor" if str(val("b_care", "")) != "box" else "box"); tell("ramp", one(["There's a doctor here, a children's doctor, but she knows what she's doing.", "Two people came running. One's a surgeon, on his way to his holiday."]), "phone"); fact("b_help", "A doctor from the hall is with him", "ramp", "confirmed")
			else: tell("ramp", one(["Nobody. They all look at each other.", "A dentist and a vet. The vet's helping."]), "phone")
		"child":
			ask("child", "ramp", str(one(["There's a boy of seven here. That was his grandfather, he was alone with him. What do I do with him?", "His daughter's standing here, nine years old, and she's asking me where they've taken her dad."])) if str(arg) == "b" else ("There's a boy of four at the door of the plane. His mum's in the ambulance, and he wants to know whether the baby can play football." if str(val("what")) == "birth" else "The man from the plane had his grandson with him. He's six, he's standing at the gate with two rucksacks, and he won't let go of my hand."),
				[["go", "Somebody drives after them with the child"], ["stay", "Stay with the child until somebody from the family comes"], ["police", "Give the child to the police"]], 80.0, "stay", "phone")
		"calls_back": _calls_back()
		"docked": _docked()
		"take": _take(str(arg))
		_: super(what, arg)
func _hall() -> void:
	put("hall"); name_it("Somebody ill on {cs}, and somebody in the hall"); danger(2); fact("b", "Somebody has fallen down in the hall", "ramp"); tell("ramp", one(["Somebody's fallen down in the hall, by the security queue. An old man, I think.", "There's a man lying on the floor in front of the bakery. His wife's screaming.", "We've got somebody down at the check-in. He's not getting up."]), "phone")
	later(span(12.0, 22.0), "talks"); later(110.0, "dont"); later(span(170.0, 260.0), "someone")
func common(what: String, arg: Variant) -> bool:
	if what == "talks":
		ask("b_do", "ramp", one(["He's not answering, and I don't think he's breathing. What do I do?", "I'm kneeling beside him. His lips are blue. What now?"]) if str(val("b_what")) == "heart" else one(["There's a lot of blood on the floor. He's breathing. Do I turn him over?", "He's groaning and holding his head. What do I do?"]), [["press", "Press on his chest, hard and fast. Don't stop"], ["side", "Turn him on his side and talk to him"], ["wait", "Don't touch him. The ambulance is coming"]], 45.0, "wait", "phone"); return true
	return super(what, arg)

func landed(_a: Aircraft) -> void: put("rolls"); later(span(110.0, 160.0) - (50.0 if on("near") else 0.0), "docked")
func touched(a: Aircraft) -> void:
	put("down"); mark("down"); i.ref.pair = lands_on(); fact("eta", "It landed at %s on runway %s" % [clock(b.time), rwy()], "TWR", "confirmed"); phase("scene"); BossOpWorld.up(a, false); landed(a)
func answered(q: String, o: String, by: String) -> void:
	match q:
		"b_do":
			var heart := str(val("b_what")) == "heart"
			match o:
				"press":
					if heart: put("b_care", "someone"); note("ramp", "I'm doing it. I'm doing it."); fact("b_help", "Tomas is pressing on his chest", "ramp", "confirmed")
					else: note("ramp", "He's shouting at me to stop!"); cost(0.6, "First aid for somebody who did not need it", "people")
				"side":
					if heart: put("b", float(val("b")) - 0.2); note("ramp", "He's on his side. He isn't doing anything.")
					else: put("b_care", "someone"); note("ramp", "He's talking to me. He says he slipped."); fact("b", "He slipped and hit his head. He is awake", "ramp", "confirmed"); danger(1)
				_: note("ramp", "All right. I'm waiting." if by == "boss" else "I don't dare touch him.")
		"child":
			match o:
				"go": win(0.8, "Somebody drove the child to the hospital", "people"); note("ramp", "I've got my own car here. I'll drive.")
				"stay": win(0.5, "Somebody stayed with the child", "people"); note("ramp", one(["I'll get a hot chocolate, and I'll sit here.", "I'm staying. We're looking at planes together."]))
				_: cost(0.6, "A child had to wait with the police", "people"); note("ramp", "Not very nice, in a police car. But all right.")
		"two": _amb("a" if o == "a" else "b")
		_: super(q, o, by)
func scene() -> String: return "terminal"
func city_goes(u: String) -> String: return "terminal" if u == "amb2" else super(u)
## An ambulance takes one of the two. The other one waits for the next
func _amb(k: String) -> void:
	if on(k + "_safe") or on(k + "_dead") or on(k + "_amb"): return
	put(k + "_amb"); put(k + "_care", "doctor"); fact(k + "_help", "The ambulance is there", "ambulance", "confirmed"); later(span(70.0, 110.0), "take", k)
func came(u: String) -> void:
	if u == "eng2" and not on("b_safe"): _crew_there(); return
	if not u in ["amb1", "amb2"]: return
	var want: String = str(b.ops.units[u].what); if u == "amb2" or want == "": want = "b" if on("hall") and not on("b_amb") and not on("b_dead") else "a"
	if want == "a" and not on("at_gate"):
		put("waits_" + u); note("ambulance", "We're at the gate. Where's the plane?"); if on("hall") and not on("b_amb") and not on("b_dead"): ask("two", "ambulance", "We're standing at an empty gate, and people tell us there's somebody lying in the hall. Stay here, or go there?", [["b", "Go to the hall. The plane still needs some minutes"], ["a", "Stay at the gate"]], 45.0, "a")
		return
	_amb(want)
func _docked() -> void:
	put("at_gate"); put("where", "gone"); var a := plane(); if a != null: a.emergency = ""
	note("ramp", one(["{cs} is at the gate, and the door's open.", "{cs} is in. The crew's waving from the door."]))
	if on("waits_amb1") or on("waits_amb2"): _amb("a"); return
	if ["amb1", "amb2"].any(there) and not on("b_amb"): _amb("a"); return
	if str(val("a_care", "")) == "": tell("ramp", one(["They're at the gate and the door's open. There's nobody here for the passenger.", "The crew's asking me where the ambulance is. I don't know what to say."]), "phone"); cost(1.5, "Nobody was waiting for the passenger", "people")
func _take(k: String) -> void:
	put(k + "_safe"); if float(val(k)) < 0.35: put(k + "_late")
	for u: String in ["amb1", "amb2"]: if there(u): b.ops.away(u, span(420.0, 600.0) if u == "amb1" else 300.0); break
	fact(k, "On the way to the hospital", "ambulance", "confirmed"); tell("ambulance", one(["He's got a bump like an egg. We're taking him along, just to be sure.", "He's walked to the car himself. He's telling us how it's done."] if str(val("b_what")) == "fall" else ["We're leaving. He's holding on.", "On our way, blue light. He's got a pulse and he's cursing."]) if k == "b" else one(["We've got the one from the plane. We're off.", "Passenger's in the car. We're driving."])); danger(maxi(0, i.stage - 1)); if k == "b" and mine("eng2"): b.ops.home("eng2")
	if not on("beds") and not calling("hospital") and not waits_for("beds_none"): later(span(120.0, 200.0), "beds_none")
	if not on("asked:child") and rnd(0.45) and (k == "b" or str(val("what")) in ["heart", "nuts", "birth"]): later(span(25.0, 60.0), "child", k)
	if k == "a" and on("hall") and not on("b_amb") and not on("b_dead") and not mine("amb2"): tell("liaison", "That was our only ambulance, and there's still a man lying in the hall.", "desk")
func _crew_there() -> void: when("crew_there", "")

func look(id: String) -> String:
	var hall := on("hall") and not on("b_safe") and not on("b_dead"); var ours := not mine("amb1") and b.ops.at_home("amb1")
	match id:
		"ask_them": return "" if not on("down") and not on("crew_told") else "-"
		"crew", "look", "standby", "full", "ours", "buses", "names", "kin", "photos", "experts", "tow", "tow_now", "foam", "sweep", "open", "two_home", "talk", "see": return "-"
		"first": return "" if d.phase == "coming" and not on("first_in") else "-"
		"near": return "" if not on("at_gate") and not on("near") else "-"
		"to_plane": return "" if ours and not on("a_safe") and not on("a_dead") else "-"
		"to_hall": return "" if ours and hall else "-"
		"city": return "" if not mine("amb2") and b.ops.units.amb2.state == "home" and (on("hall") or on("crew_told")) and not on("over") else "-"
		"crew_in": return "-" if not hall or mine("eng2") or str(val("b_care", "")) in ["doctor", "crew"] else ("" if b.ops.at_home("eng2") else "No engine is ready")
		"box": return "" if hall and str(val("b_care", "")) != "box" and not on("b_amb") else "-"
		"doctor": return "" if hall and not on("b_amb") else "-"
		"crowd": return "" if hall and on("asked:b_do") and not open_ask("b_do") else "-"
		"hospital": return "" if (mine("amb1") or mine("amb2")) and not on("beds") and not calling(id) and not on("over") else "-"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"ask_them": later(8.0, "crew_says"); return "I'm asking."
		"first":
			put("first_in"); var a := plane(); if a != null: a.sched_time = minf(a.sched_time, Sim.time + 240.0); if a.tags.has("left"): a.tags.left = minf(float(a.tags.left), 230.0)
			b.w.stop_until = maxf(b.w.stop_until, Sim.time + 200.0); cost(0.5, "Everybody made room for {cs}", "on_time"); return "Everybody's making room."
		"near": put("near"); return one(["Gate %d's free. I'm holding it." % b.rng.randi_range(2, 9), "I'll throw somebody out, then. They'll live."])
		"to_plane": unit("amb1", "terminal", "a"); return "It's going to the gate."
		"to_hall": unit("amb1", "terminal", "b", 55.0); return "They're on their way to the hall."
		"city": call_city(["amb2"]); return "Seven minutes, they say. Somebody has to let them in at the west gate."
		"crew_in":
			unit("eng2", "terminal", "b", 75.0); if b.w.f != null: b.w.f.changed.emit("fire")
			return "Engine two's crew is driving over. They'll be there in a good minute."
		"box": return "It's on the wall by gate six. I'm running." if go("guard", "terminal", "brings the heart starter", "box") < 60.0 else "I'm at the other end of the airport. I'm coming, but it takes a while."
		"doctor": later(span(35.0, 80.0), "called"); return "I'm saying it in four languages."
		"crowd": win(0.4, "He was not left lying in front of everybody", "people"); return "We're holding coats up round him."
	return super(id, by)
func _calls_back() -> void:
	var l := []
	if on("a_safe"): l.append({"birth": one(["It's a girl. Three thousand two hundred grams. They want to name her after the airport.", "Mother and child are fine. She was born in row %d." % int(val("row"))]), "faint": "The one from the plane is going home already.", "sugar": "The girl's awake and wants chips.", "nuts": "The one with the allergy can breathe again.", "heart": "The passenger from {cs} is in surgery. They think he'll make it."}[str(val("what"))] if not on("a_late") else "The passenger from {cs} is alive. They don't know more yet.")
	if on("b_safe"): l.append("The man from the hall has a stitched head and a bad temper." if str(val("b_what")) == "fall" else one(["The man from the hall has opened his eyes. His wife says thank you.", "The man from the hall is awake. He asked whether he'd missed his flight."]))
	if d.dead > 0: l.append(one(["The other one didn't make it. The family knows.", "They did what they could for the other one. It wasn't enough."]) if d.dead == 1 else "Neither of them made it.")
	for t: String in l: tell("hospital", t)
	if d.dead > 0: later(span(30.0, 60.0), "shaken", "APP")
	put("told_end")
func sees() -> String: return ""
func wise() -> Array: return ["to_hall", "first", "crew_in", "box", "city", "gate", "to_plane", "near", "doctor", "ask_them", "crowd", "hospital", "hands", "debrief", "over"]
func best(q: String) -> String:
	match q:
		"b_do": return "press" if str(val("b_what")) == "heart" else "side"
		"two": return "b" if float(val("b")) < float(val("a")) or on("b_safe") == false and eta() > 90.0 and not on("down") else "a"
		"child": return "stay"
	return super(q)
func ending() -> String:
	var t: String = {"birth": "A child was born on %s", "faint": "A passenger of %s fainted", "sugar": "A girl fell ill on %s", "nuts": "A man on %s could not breathe", "heart": "A passenger of %s had a heart attack"}[str(val("what"))] % i.ref.callsign
	return "%s, and a man fell down in the hall. %s" % [t, "Both are alive." if d.dead == 0 else ("One of them died." if d.dead == 1 else "Both died.")]
func lessons() -> Array:
	var l := super(); if str(val("b_what")) == "heart" and not used("box"): l.append(["box", "guard", "There's a heart starter on the wall by gate six, and nobody took it. I'm going to show everybody where it hangs."])
	return l
func has_kin() -> bool: return false
