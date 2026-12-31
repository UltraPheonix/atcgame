extends BossOpAround
## Somebody is inside the fence. It is dark or it is a big field, and nobody knows who, how many, or what for. A plane that lands does 250 kilometres an hour.
##   truth  "drunk" walks home from a party   "spotter" wants a picture   "glue" three of them sit down on the runway   "runs" the police are looking for him   "child" a boy whose dog has run away
##   at     where he really is, "grass" "taxi" "runway" "planes" "hangar"      seen   where somebody last saw him

const PLACE := {"grass": "in the high grass by the west fence", "taxi": "on the taxiway", "runway": "beside the runway", "planes": "between the parked planes", "hangar": "behind the hangar"}
const POS := {"grass": "gate:west", "taxi": "field", "runway": "runway", "planes": "terminal", "hangar": "station"}
func mine_too() -> Dictionary: return {
	"cams": ["bea", "Turn all the cameras that way. What do you see?"], "windows": ["TWR", "Take the binoculars. Can you see anybody?"], "ask_pilots": ["GND", "Ask the planes out there whether they see somebody"], "light": ["electric", "All the floodlights on that side, now"],
	"hold": ["APP", "Nobody lands until I say so"], "one_side": ["TWR", "Close the runway he is near. Use the other one"], "all_stop": ["GND", "Everything on the ground stays where it is", 200.0, "I'm stopping them. I don't want to run somebody over."], "move": ["GND", "The planes on the ground can move again", 260.0, "I'm letting them roll again."],
	"guard": ["guard", "Drive out and find him", 80.0, "I'm driving out. Somebody has to look.", "guard"], "ops1": ["ops1", "Help the guard look. You take the other side", 0.0, "", "ops1"], "police": ["liaison", "Call the police, with a dog if they've got one", 170.0, "I've called the police. He might not be alone."], "gate": ["ramp", "Send somebody to the west gate to let the police in"],
	"voice": ["guard", "Talk to him through the loudspeaker on the car"], "grab": ["guard", "Get out and hold him"], "wait_him": ["guard", "Keep your distance and keep the light on him"], "glue": ["snow", "Bring warm water and oil. They have to come off the ground", 200.0, "I've got warm soapy water. Glue doesn't like that.", "snow"],
	"doors": ["guard", "Lock every door to the field", 260.0, "I'm locking the doors to the field, all of them."], "planes_look": ["ramp", "Look at every parked plane before it leaves"], "fence": ["electric", "Close the hole in the fence", 190.0, "I'm closing the hole in the fence.", "electric"],
	"sweep": ["ops1", "Drive down both runways and look", 170.0, "Before anybody lands I'm driving along the runways once.", "ops1"], "open": ["TWR", "Open the runway again", 160.0, "It's been looked at. I'm opening it."], "home": ["guard", "Bring him into the warm and give him something hot"], "charge": ["liaison", "The police can have him"],
}
func say() -> Dictionary: return mine_too()
## Whoever is out there and can really see him. From the tower nobody can run after anybody
func finder() -> String:
	for id: String in ["guard", "ops1"]: if here(id) and d.people[id].then == "": return id
	return "police" if there("police") else ""
func eye() -> String: return finder() if finder() != "" else at_desk("TWR")
func scene() -> String: return "runway:" + i.ref.pair if str(val("at")) == "runway" else str(POS[str(val("at", "grass"))])
func begin() -> void:
	var r: float = b.rng.randf(); put("truth", "drunk" if r < 0.27 else ("spotter" if r < 0.46 else ("glue" if r < 0.66 and Sim.hour > 5.0 else ("runs" if r < 0.84 else "child")))); put("at", "grass"); put("n", b.rng.randi_range(2, 4) if str(val("truth")) == "glue" else 1); i.ref.pair = b.w.pair_of(b.w.landing() if rnd(0.6) else b.w.departing()); phase("signs"); i.where = "West side of the field"; put("hole", rnd(0.7)); put("pulse", 0.0)
	match b.rng.randi() % 3:
		0: tell("bea", one(["Camera seven moved by itself. There was something at the west fence. It's gone now.", "The fence says it's been touched, on the west side. It says that every time it's windy."])); fact("sign", "Something moved at the west fence", "bea")
		1: tell("GND", one(["One of them says he's seen a light in the grass. On the west side.", "A pilot asks whether we've got people out in the grass. Have we?"]), "desk"); fact("sign", "A pilot saw a light in the grass", "GND")
		_: tell("guard", one(["There's a bicycle leaning against the fence out here. On the outside. Nobody's with it.", "I've got footprints here that go under the fence."])); fact("sign", "Traces at the west fence", "guard", "confirmed"); put("knows_hole")
	later(span(55.0, 90.0), "step"); later(span(420.0, 520.0), "thirsty"); later(span(150.0, 240.0), "big_gate"); if rnd(0.4): later(span(220.0, 380.0), "press")
func resume() -> void: pass
func _seen_by(who_: String, t: String, sure_ := "reported") -> void:
	name_it("Somebody is inside the fence"); put("seen", val("at")); mark("seen"); fact("where", "Somebody is %s" % PLACE[str(val("at"))], who_, sure_); tell(who_, t); if d.phase == "signs": phase("scene")
	danger(3 if str(val("at")) == "runway" and not on("held") and not on("closed") else (2 if str(val("at")) in ["runway", "planes"] else 1))
func second() -> void:
	if on("caught"):
		if d.phase == "clear" and i.asks.is_empty() and not waits_for("what_now") and not on("hands_over") and since_phase() > 50.0 and not on("closed") and not on("stopped") and (not on("hole") or on("mended") or since_phase() > 420.0) and d.people.is_empty(): phase("after")
		return
	if str(val("at")) == "runway" and not on("held") and not on("closed"):
		put("near_t", float(val("near_t")) + 1.0); if int(val("near_t")) in [70, 200, 330] and rnd(0.65): _near_miss()
	if here("guard") or here("ops1"):
		var s := 0.0; for w: String in ["guard", "ops1"]: if here(w) and d.people[w].then == "": s += 1.0
		if s > 0.0: var k: float = 0.010 * s * (1.0 if not night() or on("light") else 0.45) * (2.2 if on("seen") and since("seen") < 90.0 else 1.0) * (1.5 if there("police") else 1.0); if not on("found") and rnd(k): _found()
	if there("police") and not on("found") and not waits_for("police_got") and rnd(0.012): _found()
	if since_phase() > 1200.0 and not on("found") and d.phase == "scene" and rnd(0.01): put("caught"); put("vanished"); fact("where", "He has gone, nobody knows how", "guard"); tell("guard", "I've lost him. The bicycle's gone too."); _caught()
func _near_miss() -> void:
	put("near", int(val("near", 0)) + 1); if finder() == "": put("found", false)
	cost(4.0, "A plane landed with somebody beside the runway"); danger(3); tell("TWR", one(["There's somebody standing at the edge of the runway! The last one missed him by thirty metres!", "The one that's just landed has seen him. The captain's shouting at me."]), "desk"); fact("where", "Somebody is %s" % PLACE.runway, "TWR", "confirmed"); put("seen", "runway"); mark("seen")
	for a: Aircraft in Sim.aircraft: if a.phase == P.ARRIVAL and not a.on_ground and BossOpWorld.eta(a) < 70.0: BossOpWorld.up(a, true); later(80.0, "let_land", a.id); break
	if d.phase == "signs": phase("scene")

func when(what: String, arg: Variant) -> void:
	match what:
		"missed": put("at", "runway"); _near_miss()
		"let_land": var a := Sim.by_id(int(arg)); if a != null: BossOpWorld.up(a, false)
		"step": _step()
		"cams":
			if on("caught"): return
			if not on("found") and rnd(0.75 if not night() or on("light") else 0.4): _seen_by("bea", {"grass": "There. A dot in the grass, and it moves. That's a person.", "taxi": "I've got him. He's walking down the taxiway as if it were a street.", "runway": "Oh no. Beside the runway. I can see him in the runway lights.", "planes": "There's a shadow under the parked planes. Second one from the left.", "hangar": "Something went round the corner of the hangar. That was a person."}[str(val("at"))], "confirmed")
			elif on("found"): tell("bea", "I've got your car on camera seven now, and somebody standing in front of it.")
			else: tell("bea", one(["Nothing but grass and rabbits. The pictures are bad out there at night.", "I've got eleven cameras, and not one of them looks where I want it to."]) if night() else "Nothing on any of them. That doesn't mean much.")
		"pilots":
			if rnd(0.5): _seen_by("GND", "One of them has him in his lights: %s." % PLACE[str(val("at"))])
			else: tell("GND", "Nobody sees anything. Two of them see deer.")
		"lights": put("light"); tell("electric", "Everything's on, the whole west side. You could read a newspaper out there."); if not on("found") and rnd(0.6): _seen_by("TWR", "Now I see something: %s." % PLACE[str(val("at"))], "confirmed")
		"glued":
			if on("caught") or on("glued"): return
			put("at", "runway"); put("glued"); put("found"); _seen_by("TWR", "%s of them are sitting on the runway. They're not moving. I think they've stuck themselves to it." % Num(int(val("n"))), "confirmed"); if not on("closed") and not on("held"): _near_miss()
			fact("who", "%s people sit on runway %s, stuck to it with glue" % [Num(int(val("n"))), rwy()], "TWR", "confirmed"); later(span(30.0, 60.0), "want")
		"want": tell("guard" if here("guard") else "press", "They've got a banner. They want the airport to close at night, and they want the television." if here("guard") else "We've just had a message: people are sitting on your runway, and they want to talk to us. Is that true?"); if not waits_for("press"): later(60.0, "press")
		"loose": put("glued", false); tell("snow", one(["They're loose. One of them said thank you. His hands look bad.", "It's off. Soap, oil and a lot of patience."])); put("caught"); d.hurt += 1; _caught()
		"grabbed":
			if on("caught"): return
			var tr := str(val("truth")); if tr == "runs" and not there("police") and rnd(0.6): d.hurt += 1; cost(2.5, "The guard was knocked down", "people"); put("found", false); put("at", one(["hangar", "planes"])); tell("guard", "He's hit me. He's gone, towards %s. I'm all right. My nose isn't." % ("the hangar" if str(val("at")) == "hangar" else "the parked planes")); let_go("guard"); d.used.erase("guard"); d.times.erase("gave:guard"); _lost()
			else: put("caught"); tell("guard", {"drunk": "I've got him. He asks me where the bus stop is.", "spotter": "I've got him. He's showing me his pictures. They're good, I have to say.", "runs": "We've got him. He's stopped fighting.", "child": "I've got him in my arms. He's eight, and he's freezing. The dog's called Pepper."}.get(tr, "I've got him.")); _caught()
		"came_along": if not on("caught"): put("caught"); tell("guard", {"drunk": "He's sitting in my car and singing.", "spotter": "He's coming along. He only wanted the sunset with the big one in it.", "runs": "He's put his hands up. I didn't think that would work.", "child": "It's a boy. He was crying because of his dog. They're both in my car now."}.get(str(val("truth")), "He's coming along.")); _caught()
		"ran_off": put("found", false); put("at", one(["hangar", "planes", "taxi"])); tell("guard", ("He's off again! He didn't like the loudspeaker. Towards %s." if str(arg) != "car" else one(["He's gone round the back of my car and off again! Towards %s.", "He's off again, through the ditch. I can't get through there. Towards %s."])) % {"hangar": "the hangar", "planes": "the parked planes", "taxi": "the taxiway"}[str(val("at"))]); _lost()
		"police_got":
			if not on("caught"): put("caught"); tell("police", one(["We've got him. The dog did it, he only had to look at him.", "That's him, he's in our car. He says he's sorry."])); if str(val("truth")) == "runs": like("police", 5.0)
			if not on("home_ask"): put("asked:now"); _caught(); fact("where", "He sits in the police car", "police", "confirmed"); if d.people.has("guard") and str(d.people.guard.then) == "": let_go("guard")      # they have him, nobody needs the guard here any more
		"locked": put("doors"); fact("doors", "All the doors to the field are locked", "guard", "confirmed")
		"looked":
			put("looked_at"); fact("planes", "Every parked plane has been looked at", "ramp", "confirmed"); if str(val("truth")) == "runs" and rnd(0.4): tell("ramp", "There was a jacket in the wheel bay of one of them, with a phone in it. The police have it."); win(1.0, "A plane was looked at before it left")
			else: tell("ramp", "We've looked into every wheel bay with a lamp. Nothing.")
		"mended": put("mended"); fact("fence", "The hole in the fence is closed", "electric", "confirmed"); tell("electric", "The hole's closed. Two metres new, and I've put a lamp there.")
		"driven": put("swept"); fact("rwy", "Both runways are clear", "ops1", "confirmed"); tell("ops1", one(["Both runways are clear. I've got a shoe here. Only one.", "Nothing left out there. I've driven both of them twice."]))
		"opened":
			put("closed", false); for p: String in d.shut.duplicate(): b.w.open_runway(p, key()); d.shut.erase(p)
			fact("rwy2", "Runway %s is open again" % rwy(), "TWR", "confirmed"); if not on("swept") and rnd(0.35): b.incidents.later("debris", span(60.0, 180.0), [i.id], {"pair": i.ref.pair}); tell("TWR", "It's open.", "desk")
		"big_gate": if not on("caught") and int(val("near", 0)) == 0 and on("seen"): ask("land", "APP", one(["I've got one on final with a hundred and sixty on board. Ninety seconds. Does he land or not?", "The next one's at two miles. Do I let him land while that person's running about?"]), [["land", "Let him land. Keep looking"], ["round", "Send him round"]], 30.0, "round", "desk")
		"handed": put("hands_over", false); note("guard", "They're putting him in their car."); let_go("guard")
		"mother": tell("police", "His mother's at the police station. She thought he was asleep in his bed.")
		_: super(what, arg)
func _step() -> void:
	if on("caught") or on("found"): return
	var tr := str(val("truth")); var n := int(val("steps", 0)) + 1; put("steps", n)
	if tr == "glue": if n >= 2: when("glued", ""); return
	var way_: Array = {"drunk": ["taxi", "runway", "taxi", "hangar"], "spotter": ["grass", "runway", "runway", "grass"], "runs": ["taxi", "planes", "hangar", "grass"], "child": ["grass", "runway", "taxi", "runway"], "glue": ["taxi", "runway"]}[tr]; put("at", way_[(n - 1) % way_.size()])
	if rnd(0.45 if not night() or on("light") else 0.25) and (str(val("seen", "")) != str(val("at")) or since("seen") > 200.0):
		var w: String = {"runway": "TWR", "taxi": "GND", "planes": "ramp", "hangar": "bea", "grass": "bea"}[str(val("at"))]; var k := int(val("sights", 0)); put("sights", k + 1)
		_seen_by(w, (one(["There's somebody %s.", "I've just seen somebody %s. He's gone again.", "Is that one of ours, %s? He hasn't got a vest."]) if k == 0 else one(["Now he's %s. I only see him when he moves.", "There he was again, %s.", "He's %s now. How did he get there?"])) % PLACE[str(val("at"))])
	later(span(70.0, 130.0), "step")
## He is gone again: somebody has to find him once more. After the second time he has had enough
func _lost() -> void:
	put("found", false); put("runs_n", int(val("runs_n", 0)) + 1); put("asked:catch", false); fact("where", "He ran on, %s" % PLACE[str(val("at"))], "guard"); mark("seen"); put("seen", val("at")); never("step"); later(70.0, "step")
func _found() -> void:
	if finder() == "": return
	var tr := str(val("truth"))
	if tr == "glue":
		if not on("group"): put("group"); _seen_by("eye", "There are %s of them, %s. They're carrying a bucket, and they're running towards the runway." % [num(int(val("n"))), PLACE[str(val("at"))]], "confirmed"); never("step"); later(span(25.0, 50.0), "glued")
		return
	put("found"); mark("found")
	if finder() == "police": _seen_by("police", one(["There he is, %s. Stay where you are, everybody." % PLACE[str(val("at"))], "The dog's got him, %s." % PLACE[str(val("at"))]]), "confirmed"); later(span(15.0, 40.0), "police_got"); return
	if int(val("runs_n", 0)) >= 2: _seen_by("eye", one(["He's sitting on the ground, %s. He can't run any more." % PLACE[str(val("at"))], "Found him again, %s. He's put his hands up this time." % PLACE[str(val("at"))]]), "confirmed"); later(20.0, "came_along"); return
	_seen_by("eye", {"drunk": "There he is, %s. He's waving at me. I think he's had a few." % PLACE[str(val("at"))], "spotter": "I've got him, %s. He's got a camera as long as my arm." % PLACE[str(val("at"))], "runs": "I see him, %s. He's seen me too. He's running." % PLACE[str(val("at"))], "child": "It's a child. %s. All alone." % BossBrain.up(PLACE[str(val("at"))])}[tr], "confirmed")
	fact("who", {"drunk": "A man who has had too much to drink", "spotter": "A man with a big camera", "runs": "A man who runs from the lights", "child": "A child, about eight years old"}[tr], "eye", "confirmed")
	ask("catch", eye(), {"drunk": "He's two hundred metres away and he's talking to himself. What do I do?", "spotter": "He's lying in the grass and taking pictures. What do I do?", "runs": "He's running. Do I run after him, or cut him off with the car?", "child": "If I drive any closer he'll run. What do I do?"}[tr],
		[["voice", "Speak to him, quietly, through the loudspeaker"], ["grab", "Get out and hold him"], ["car", "Drive the car between him and the runway, and wait"]], 55.0, "grab")
func _caught() -> void:
	never("step"); never("glued"); danger(0); phase("clear"); if not on("vanished"): fact("where", "He sits in the guard's car" if str(val("truth")) != "glue" else "They are off the runway", "guard", "confirmed")
	if str(val("truth")) == "child": later(span(50.0, 100.0), "mother")
	if on("vanished"): cost(1.5, "Nobody ever found him")
	let_go("ops1"); if on("vanished") or str(val("truth")) == "glue": let_go("guard")
	put("home_ask"); later(span(20.0, 45.0), "what_now")
func common(what: String, arg: Variant) -> bool:
	if what == "what_now":
		if on("vanished") or on("asked:now") or str(val("truth")) == "glue": return true
		ask("now", "guard", {"drunk": "What do I do with him? He's asleep on my back seat.", "spotter": "What do I do with him? He says he'll never do it again. He said that last year too.", "runs": "What do I do with him? He won't say his name.", "child": "What do I do with him?"}[str(val("truth"))], [["warm", "Bring him in, give him something hot, and somebody comes for him"], ["police", "The police take him"], ["go", "Open the gate and let him walk"]], 80.0, "police"); return true
	return super(what, arg)
func came(u: String) -> void:
	if u != "police": return
	if not on("caught"): tell("police", one(["We're on your field now, two cars and a dog. Keep your planes away from us.", "Police here, two cars. Where was he last seen?"]))
	elif on("hands_over"): later(8.0, "handed")
	else: note("police", one(["We hear you've got him already. Then we'll have a look at the fence.", "Police. You were quicker than us, it seems."]))
func answered(q: String, o: String, by: String) -> void:
	match q:
		"catch":
			var tr := str(val("truth")); match o:
				"voice": later(span(25.0, 50.0), "came_along" if tr in ["drunk", "spotter", "child"] or there("police") or rnd(0.35) else "ran_off")
				"grab":
					if tr == "child" and rnd(0.5): later(12.0, "ran_off")
					else: later(span(20.0, 40.0), "grabbed")
				_:
					put("car_between"); if str(val("at")) == "runway": put("at", "taxi")
					later(span(60.0, 100.0), "came_along" if tr != "runs" or there("police") else ("grabbed" if rnd(0.5) else "ran_off"), "car")
			note(eye(), one(["All right.", "I'll try."]))
		"land":
			if o == "land":
				if str(val("at")) == "runway": later(25.0, "missed")
				else: note("APP", "He's landing. I'm not breathing until he's down.")
			else:
				note("APP", "He's going round. He isn't happy."); cost(0.4, "A plane was sent round", "on_time"); for a: Aircraft in Sim.aircraft: if a.phase == P.ARRIVAL and not a.on_ground and BossOpWorld.eta(a) < 130.0: BossOpWorld.up(a, true); later(110.0, "let_land", a.id); break
		"now":
			match o:
				"warm": win(1.2 if str(val("truth")) == "child" else 0.4, "He was brought into the warm", "people"); note("guard", "I've got tea here. And a blanket."); let_go("guard"); if str(val("truth")) == "runs": cost(2.0, "The man walked out of the warm room"); tell("guard", "He's gone out of the toilet window. I'm sorry.")
				"police":
					if str(val("truth")) == "child": cost(0.8, "A child was handed to the police", "people")
					elif str(val("truth")) == "runs": win(1.5, "The police got the man they were looking for"); like("police", 6.0)
					if there("police"): note("guard", "They're putting him in their car."); let_go("guard")
					else:
						put("hands_over"); note("guard", "Then he waits with me until they're here."); if not mine("police"): call_city(["police"]); d.used.police = b.time
				_:
					if str(val("truth")) in ["runs", "child"]: cost(2.5, "Somebody was let go who should not have been alone", "people")
					note("guard", "He's walking down the road."); let_go("guard")
		_: super(q, o, by)
func _shut_it() -> void: if not i.ref.pair in d.shut: d.shut.append(i.ref.pair); b.w.close_runway(i.ref.pair, key(), i.title); put("closed")
func rwy() -> String: return BossWorld.rw(i.ref.pair)

func look(id: String) -> String:
	var up := not on("caught")
	match id:
		"cams": return "" if up and not waits_for("cams") and not on("glued") else "-"
		"windows": return "" if up and not on("found") else "-"
		"ask_pilots": return "" if up and not on("found") and not waits_for("pilots") else "-"
		"light": return "" if up and night() and not on("light") and not waits_for("lights") else "-"
		"one_side": return "" if up and not on("closed") else "-"
		"all_stop": return "" if up and not on("stopped") else "-"
		"move": return "" if on("stopped") else "-"
		"guard", "ops1": return "" if up and not d.people.has(id) and not on("glued") else "-"
		"police": return "" if up and not mine("police") and b.ops.units.police.state == "home" and not calling(id) else "-"
		"voice", "grab", "wait_him": return "-" if not on("found") or not up or open_ask("catch") or on("glued") or not here("guard") or waits_for("came_along") or waits_for("grabbed") else ""
		"glue": return "" if on("glued") and not d.people.has("snow") else "-"
		"doors": return "" if up and not on("doors") and not waits_for("locked") else "-"
		"planes_look": return "" if (on("seen") and str(val("seen", "")) in ["planes", "hangar"] or d.phase == "clear") and not on("looked_at") and not waits_for("looked") else "-"
		"fence": return "" if (d.phase == "clear" or on("knows_hole")) and on("hole") and not on("mended") else "-"
		"sweep": return "" if d.phase == "clear" and not on("swept") and not d.people.has("ops1") else "-"
		"open": return "" if on("closed") and not waits_for("opened") and not on("glued") else "-"
		"home", "charge": return "-"
	return super(id)
func alone_ok(id: String) -> bool: return super(id) and not (id in ["open", "go", "dep", "move"] and not on("caught"))
func doubt(id: String) -> String:
	if id in ["open", "go"] and not on("caught"): return "He's still out there somewhere. Do it all the same?"
	if id == "open" and not on("swept"): return "Nobody's driven along it yet. He may have dropped something. Open it?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"cams": later(span(20.0, 45.0), "cams"); return "I'm turning them. One moment."
		"windows":
			if rnd(0.55 if b.w.clear() and (not night() or on("light")) else 0.2): _seen_by("TWR", "There. %s." % BossBrain.up(PLACE[str(val("at"))])); return ""
			return one(["I can't see anybody. It's a big field.", "Nothing. That's my third time looking at the same post."])
		"ask_pilots": later(span(20.0, 40.0), "pilots"); return "I'm asking the ones that are rolling."
		"light": later(span(25.0, 60.0), "lights"); return "I'm at the switch in a minute."
		"one_side": _shut_it(); return "Runway %s is closed. The others get the other one." % rwy()
		"all_stop": put("stopped"); d.used.erase("move"); b.w.desk_empty("GND", true); cost(0.4, "Everything on the ground stood still", "on_time"); return "Everybody's standing. They're all asking why."
		"move": put("stopped", false); d.used.erase("all_stop"); b.w.desk_empty("GND", false); return "They're rolling again."
		"guard": var s := go("guard", scene(), "looks for somebody", ""); return "I'm driving. %s." % BossBrain.up(BossBrain.span(s))
		"ops1": go("ops1", scene(), "looks for somebody", ""); return "I'll take the north side."
		"police": call_city(["police"]); return "They're sending two cars. Seven minutes, and somebody has to let them in."
		"voice", "wait_him": answered("catch", "voice" if id == "voice" else "car", by); return ""
		"grab": answered("catch", "grab", by); return ""
		"gate": later(span(60.0, 100.0), "gate"); return "I'm sending one of mine over with the key."
		"glue": go("snow", scene(), "gets them off the ground", "loose", span(200.0, 300.0)); return "Warm water, soap, cooking oil. It's not the first time I've done that. It takes a while, or it takes the skin."
		"doors": later(span(70.0, 110.0), "locked"); return "I can do that from here. All of them."
		"planes_look": later(span(150.0, 230.0), "looked"); cost(0.6, "Every parked plane was looked at", "on_time"); return "Every wheel bay, every hatch. It takes a few minutes, and some of them will leave late."
		"fence": go("electric", "gate:west", "closes the fence", "mended", span(90.0, 130.0)); return "I'm taking wire and pliers."
		"sweep": go("ops1", "runway:" + i.ref.pair, "drives along the runways", "driven", span(90.0, 130.0)); return "Both of them, slowly."
		"open": later(20.0, "opened"); return "I'm telling them."
	return super(id, by)
func leave() -> void:
	if on("stopped"): b.w.desk_empty("GND", false)
	super()
func sees() -> String:
	if on("glued"): return "They're sitting there holding hands. One of them's reading a book."
	return "He's right in front of me." if on("found") and not on("caught") else ("I'm driving along with the lamp. Grass, grass and more grass." if not on("caught") else "He's sitting in my car.")
func wise() -> Array: return ["cams", "one_side" if str(val("seen", "")) == "runway" or str(val("at")) == "runway" and on("seen") else "guard", "guard", "light", "ops1", "all_stop", "police", "gate", "doors", "windows", "glue", "planes_look", "fence", "sweep", "open", "go", "move", "dep", "debrief", "over"]
func best(q: String) -> String:
	match q:
		"catch": return "voice" if str(val("truth")) != "runs" else "car"
		"land": return "round"
		"now": return "warm" if str(val("truth")) in ["child", "drunk", "spotter"] else "police"
	return super(q)
func press_seen() -> String: return "cars driving about in the grass with their lamps on"
func press_true() -> String: return "Somebody is on our airfield. We're looking for him, and no plane goes near him" if not on("caught") else ("Somebody was on our airfield. We've found him" + (", and nobody is hurt" if d.hurt == 0 else ". " + more_later()))
func press_guess() -> Array: return ["an attack on a plane", "a man under a plane"]
func ending() -> String:
	if on("vanished"): return "Somebody was inside the fence, and nobody knows who."
	var t: String = {"drunk": "A man had walked home from a party, straight across the field.", "spotter": "A man had wanted the best picture of his life.", "glue": "%s people had glued themselves to the runway." % Num(int(val("n"))), "runs": "It was a man the police were looking for.", "child": "It was a boy of eight, looking for his dog."}[str(val("truth"))]
	return t + (" A plane came very close to him." if int(val("near", 0)) > 0 else "")
func lessons() -> Array:
	var l := super(); if int(val("near", 0)) > 0: l.append(["stop", "walter", "Next time I stop the landings first and ask afterwards. Even if it's only a deer."])
	if d.hurt > 0 and str(val("truth")) == "runs": l.append(["two", "guard", "Nobody drives out there alone any more. Two in the car, always. My nose agrees."])
	if on("hole"): l.append(["fence", "guard", "That corner of the fence has been loose since March. I wrote it down, and nobody read it."])
	return l
