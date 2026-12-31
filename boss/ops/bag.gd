extends BossOpAround
## A bag that belongs to nobody, or a voice on the telephone. Nine times out of ten it is somebody's washing. One has to decide before one knows, and every answer has a price: a hall full of people out in the rain, or a hall full of people beside it.
##   truth   "lost" the owner is in the bakery   "gone" the owner has flown away without it   "work" a plumber's tools   "gift" somebody brought it for a passenger   "fire" fireworks from a holiday
##   empty   0 nobody has moved   1 people stand back   2 the hall is empty   3 everybody is out of the building

const INSIDE := {"lost": ["dirty washing and a jar of honey", "Lena"], "gone": ["a beach towel and three books", ""], "work": ["pipes, tape and an alarm clock", "Peder"], "gift": ["a birthday cake in a tin", "Oskar"], "fire": ["fireworks, a whole bag of them", ""]}
const WHERE := ["next to the bench in front of the bakery", "under the last chair at gate four", "between the two lifts", "beside the check-in for Oslo"]
func mine_too() -> Dictionary: return {
	"call_out": ["ramp", "Call it out: whose bag is it?", 120.0, "I'm calling it out over the loudspeakers."], "cams": ["guard", "Look through the camera pictures. Who put it there?"], "ask_people": ["ramp", "Ask the people who sit near it"],
	"back": ["guard", "Get the people away from it, fifty metres", 100.0, "I'm moving them back. I don't like the look of it.", "guard"], "hall": ["ramp", "Clear the hall. Everybody out through the front"], "all_out": ["ramp", "Everybody out of the terminal"], "planes": ["ramp", "Close the gates on that side. Nobody gets on or off there"],
	"police": ["liaison", "Call the police", 160.0, "I'm calling the police. That's what the book says."], "squad": ["liaison", "Ask for the bomb squad"], "gate": ["guard", "Go to the west gate and lead them in", 0.0, "", "guard"], "trace": ["liaison", "Which plane do they mean? Ask the airline about the bags on it"],
	"open_it": ["guard", "Have a look inside", 0.0, "", "guard"], "lost_desk": ["guard", "Take it to lost property", 0.0, "", "guard"], "xray": ["guard", "Put it through the machine for the bags", 0.0, "", "guard"],
	"tell": ["ramp", "Tell them the truth: there's a bag that belongs to nobody"], "drinks": ["ramp", "Water and blankets for the people outside", 420.0, "There are old people standing out there. I'm bringing them blankets."], "slow": ["APP", "Fewer landings. The gates are closed", 260.0, "I'm slowing them down. There's nowhere to put them."],
	"search": ["guard", "Walk through every room, once", 200.0, "I'm walking through every room now. Then we know.", "guard"], "let_in": ["ramp", "Let them in again", 200.0, "They can come back in."], "check_all": ["ramp", "Everybody goes through security again"],
}
func say() -> Dictionary: return mine_too()
func scene() -> String: return "terminal"
func has_kin() -> bool: return false
func thing() -> String: return "bag" if str(val("look")).contains("bag") else str(val("look")).get_slice(" ", 1)
func begin() -> void:
	var r: float = b.rng.randf(); put("truth", "lost" if r < 0.34 else ("gone" if r < 0.54 else ("work" if r < 0.72 else ("gift" if r < 0.88 else "fire")))); put("spot", one(WHERE)); put("empty", 0); put("look", one(["black", "grey", "blue", "red"]) + " " + str(one(["rucksack", "suitcase", "sports bag", "suitcase with tape round it"]))); phase("signs"); i.where = "Terminal, hall 2"; put("people", b.rng.randi_range(180, 420))
	if rnd(0.42): name_it("A threat by telephone"); put("call"); put("mins", b.rng.randi_range(20, 35)); put("hoax", true); tell("ramp", one(["Somebody's just rung the information desk. He said there's something in our terminal, and we've got %d minutes. Then he hung up." % int(val("mins")), "The girl at the information desk is crying. A man rang and said: %d minutes, then it goes off. He had a calm voice." % int(val("mins"))]), "phone"); fact("call", "A man rang: something in the terminal, %d minutes" % int(val("mins")), "ramp"); later(span(60.0, 120.0), "found"); later(60.0 * float(val("mins")), "time_up"); danger(1); mark("rang")
	else: _seen()
	later(span(260.0, 420.0), "press"); later(span(200.0, 330.0), "airline"); if rnd(0.5): later(span(180.0, 300.0), "medicine")
func _seen() -> void:
	name_it("A threat, and a bag that belongs to nobody" if on("call") else "A bag that belongs to nobody"); put("bag"); mark("bag"); tell("guard" if rnd(0.5) or on("call") else "ramp", one(["There's a %s %s. It's been there for twenty minutes, says the baker." % [val("look"), val("spot")], "I've got a %s here, %s, and nobody belongs to it." % [val("look"), val("spot")]]), "radio"); fact("bag", "A %s %s, alone" % [val("look"), val("spot")], "guard"); later(span(70.0, 100.0), "tag")
func second() -> void:
	if d.phase == "after" or on("safe"): return
	var e := int(val("empty")); var bad: bool = on("call") or on("odd")
	danger(2 if bad and e < 2 and on("bag") else (1 if on("bag") or on("call") else 0))
	if e >= 2 and int(b.time) % 60 == 0: cost(0.12, "The hall was empty and nothing moved", "on_time")
	if bad and e < 2: put("beside", float(val("beside")) + 1.0); if int(val("beside")) in [270, 540]: cost(3.5, "Hundreds of people stood beside it", "people"); if int(val("beside")) == 270: tell("ramp", one(["There's a school class sitting twenty metres from that thing. Shouldn't they be somewhere else?", "People are asking me whether they should go or stay. I don't know what to say."]))
	if on("bag") and since("bag") > (700.0 if str(val("truth")) == "lost" else 900.0) and not on("moving") and not mine("squad"): _harmless("The owner's come back. She thought we were all looking at her hair." if str(val("truth")) == "lost" else "I've had enough of looking at it. I've looked inside. It's %s." % INSIDE[str(val("truth"))][0], 0.0 if str(val("truth")) == "lost" else 2.5)

func when(what: String, arg: Variant) -> void:
	match what:
		"found":
			if rnd(0.8): _seen()
			else: tell("guard", "I've been through both halls and all the toilets. I can't find anything. That doesn't mean there's nothing."); put("nothing"); fact("nothing", "Nothing found in the halls so far", "guard")
		"tag":
			if on("safe") or on("open_box"): return
			var tr := str(val("truth")); if tr in ["lost", "gone"] and rnd(0.6): put("tagged"); ask("tag", "guard", "There's a label on it with a name: %s, and a telephone number. Shall I ring it, or stay away?" % str(INSIDE[tr][1] if INSIDE[tr][1] != "" else "Agnes H."), [["ring", "Ring it. But from over there"], ["away", "Stay away from it"], ["open", "Open it and have a look"]], 60.0, "ring"); fact("tag", "There is a label with a name on it", "guard", "confirmed")
			elif tr in ["work", "fire"]: put("odd"); tell("guard", {"work": "I can see something in the side pocket. There's a wire, and it's ticking. I'm serious, it's ticking.", "fire": "It smells of something. Like New Year's Eve."}[tr]); fact("odd", {"work": "Something in it ticks", "fire": "It smells of gunpowder"}[tr], "guard"); danger(2)
			else: tell("guard", "It's heavy. I pushed it with my foot. Yes, I know. I won't do it again.")
		"rang":
			if str(val("truth")) == "lost": _harmless("She picked up at once. She's in the bakery, buying buns. She's coming, and she's very red.")
			else: tell("guard", "It goes to an answering machine. Holiday until Sunday."); fact("tag", "The owner does not answer", "guard")
		"owner":
			if on("safe"): return
			var tr := str(val("truth")); if tr == "lost": _harmless(one(["A woman's come running. It's hers. She'd only gone to buy a coffee.", "An old man says it's his. He'd forgotten that he had it with him."]))
			elif tr == "work" and rnd(0.7): _harmless("It's the plumber's. He was in the cellar the whole time. The thing that ticks is his alarm clock.")
			else: tell("ramp", one(["I've called it out three times. Everybody looks at everybody.", "Nobody. Two people asked me whether they could have it."])); fact("owner", "Nobody has come for it", "ramp")
		"cams":
			var tr := str(val("truth")); put("seen_who")
			match tr:
				"lost": tell("guard", "I've got her: a woman with a red scarf puts it down and walks into the bakery."); fact("who", "A woman in a red scarf put it there and went to the bakery", "guard", "confirmed")
				"gone": tell("guard", "A young couple. They stand there and kiss for ten minutes, then they run to gate seven without it. That plane left half an hour ago."); fact("who", "A couple forgot it and flew away", "guard", "confirmed"); put("calm")
				"work": tell("guard", "A man in overalls puts it down, takes a wrench out of it and walks off."); fact("who", "A man in overalls put it there", "guard", "confirmed")
				"gift": tell("guard", "An old woman puts it down, looks at the board and waves at everybody. She's still here, by the window. I think."); fact("who", "An old woman put it there", "guard", "confirmed")
				_: tell("guard", "Three boys with sunburn. They look round, put it down, and walk to the bus very fast."); fact("who", "Three boys left it and walked away fast", "guard", "confirmed"); danger(2)
		"asked":
			if str(val("truth")) in ["lost", "gift"] and rnd(0.6): _harmless("A man says it belongs to the lady over there. And she says yes, of course it does." if str(val("truth")) == "lost" else "It's a birthday cake for the pilot of the next flight. From his mother.")
			else: tell("ramp", "Five people, six stories. One says a man in black, one says it was always there."); fact("owner", "Nobody nearby knows whose it is", "ramp")
		"moved_back": put("empty", maxi(1, int(val("empty")))); fact("people", "People stand fifty metres back", "guard", "confirmed"); tell("guard", one(["They're all behind the tape. Half of them are holding up their phones.", "Fifty metres. One man wanted to go back for his coffee."]))
		"hall_out": put("empty", maxi(2, int(val("empty")))); mark("empty"); fact("people", "The hall is empty", "ramp", "confirmed"); tell("ramp", one(["The hall's empty. You can hear the escalator.", "They're all out in front, about %d of them%s." % [int(val("people")), ", in the rain" if wet() else ""], "Everybody's outside%s. One man's still arguing with me." % (" and getting wet" if wet() else "")])); later(span(200.0, 330.0), "cold")
		"all_empty": put("empty", 3); mark("empty"); fact("people", "Nobody is in the terminal", "ramp", "confirmed"); tell("ramp", "Everybody's out. The baker as well, he locked his door twice."); later(span(180.0, 300.0), "cold")
		"cold": if int(val("empty")) >= 2 and not on("warm"): cost(1.2, "People stood outside without anything", "people"); tell("ramp", one(["There's a woman with a baby out here, and an old man who can't stand any more.", "They're asking me how long. I don't know what to tell them."])); if rnd(0.4): d.hurt += 1; tell("ramp", "One of them has fainted out here."); later(5.0, "fainted")
		"fainted": if b.ops.at_home("amb1"): unit("amb1", "terminal"); note("ambulance", "We're with her. She's only cold.")
		"medicine": if on("bag") and not on("safe") and int(val("empty")) >= 1: ask("medicine", "woman", "My handbag's still in there, on the chair. My insulin's in it. I need it in the next half hour.", [["guard", "The guard goes in and fetches it"], ["ambulance", "Our ambulance has some. They come to you"], ["wait", "You have to wait, I'm sorry"]], 80.0, "wait", "phone")
		"airline": if not on("safe") and int(val("empty")) >= 1: ask("airline", "airline", "Three of my flights are standing there with nobody in them. When do you open? If you don't know, I'll cancel two of them now.", [["hour", "Reckon with an hour"], ["soon", "Ten minutes, I promise"], ["dont", "I don't know, and I won't pretend"]], 80.0, "dont", "phone")
		"promise": if not on("safe"): like("airlines", -8.0); cost(1.0, "The airlines were promised ten minutes", "on_time"); tell("airline", "That was a long ten minutes. My people are sitting in their planes and I've got nothing for them.")
		"call:trace": put("traced"); fact("trace", "Nobody is missing on any flight", "airline", "confirmed"); tell("airline", "Every bag on our flights has a passenger who's really on board. All but one, and that's in the wrong city, as always." if str(val("truth")) != "gone" else "Seat 14 on the flight to Palma has just asked the crew whether somebody has seen their %s. Does that help?" % val("look")); if str(val("truth")) == "gone": put("calm"); fact("who", "It belongs to seat 14 on a flight that has left", "airline", "confirmed")
		"looked":
			var x: Array = INSIDE[str(val("truth"))]; put("opened_it")
			if str(val("truth")) == "fire":
				put("odd"); put("burnt"); d.hurt += 1; cost(4.0, "The guard opened it and was burnt", "people"); tell("guard", "It's f... it's fireworks! One's gone off in my hand!"); fact("bag", "It was full of fireworks", "guard", "confirmed"); if b.ops.at_home("amb1"): unit("amb1", "terminal"); unit("eng1", "terminal")
				put("safe"); _cleared(); return
			like("police", -3.0); cost(1.0, "Somebody opened a bag that nobody knew", "people"); _harmless("I've opened it. It's %s." % x[0])
		"xrayed":
			if str(val("truth")) == "fire": put("odd"); tell("guard", "I don't like that picture. Lots of little tubes, all in a row. I've left it in the machine and shut the door."); fact("bag", "Rows of small tubes in the picture", "guard", "confirmed"); danger(2); put("known_fire")
			else: _harmless("I can see it on the screen. It's %s." % INSIDE[str(val("truth"))][0])
		"squad_goes": put("shot"); tell("squad", one(["Our robot's driving in. Everybody stay behind the glass.", "I'm putting on the suit. Twenty kilos. Nobody talks to me for a while."])); later(span(100.0, 170.0), "bang")
		"bang":
			var x: Array = INSIDE[str(val("truth"))]; var o := str(val("truth")); tell("squad", {"fire": "It was fireworks. If somebody had opened that next to a lighter, you'd have a very different evening.", "work": "Pipes, tape and an alarm clock. It looked exactly like the wrong thing. We've shot a plumber's bag."}.get(o, "It's open. It was %s. You'll have to clean the ceiling." % x[0])); fact("bag", "It was %s" % x[0], "squad", "confirmed"); put("safe"); if o != "fire" and not on("call") and not on("odd"): cost(1.0, "The bomb squad shot somebody's luggage", "people")
			else: win(1.5, "The bomb squad looked at it, and nobody was near")
			_cleared()
		"time_up":
			if on("safe") or d.phase == "after": return
			if int(val("empty")) >= 2:
				tell("guard", one(["It's time. Nothing. You could hear a pin drop.", "That was the minute he said. Nothing's happened."])); fact("call", "The time has passed. Nothing happened", "guard", "confirmed"); if not on("bag"): put("safe"); _cleared()
			else: cost(4.0, "A threat was not taken seriously", "people"); like("police", -8.0); tell("police", "Your time's up, and you still had people in there. It was nothing, this time. We'll talk about that."); fact("call", "The time has passed. Nothing happened", "guard", "confirmed"); if not on("bag"): put("safe"); _cleared()
		"at_desk": _harmless("It's at lost property. The woman there opened it before I could say anything. It's %s." % INSIDE[str(val("truth"))][0])
		"police_asks": if not on("safe") and int(val("empty")) < 2 and not waits_for("hall_out") and not waits_for("all_empty"): ask("empty", "police", "We'd want the hall empty, or better the whole building. But it's your airport. What do you say?", [["hall", "The hall, now"], ["all", "The whole building"], ["no", "Neither. Tape round it is enough"]], 60.0, "hall")
		"voice": tell("police", one(["We know who rang. A boy of fifteen, he didn't want to fly to his father.", "We've got the caller. He'd missed his flight, and he wanted the plane to miss it too.", "It came from a telephone box in town. We've got a picture, he's wearing a cap."])); fact("call", "The police know who rang", "police", "confirmed")
		"in_again":
			put("in"); put("empty", 0); fact("people", "People are back in the hall", "ramp", "confirmed"); tell("ramp", one(["They're coming back in. Somebody's clapping.", "The hall's filling up. The baker's giving coffee away."])); if not on("walked") and rnd(0.3): later(span(20.0, 60.0), "second")
			phase("after"); danger(0)
		"checked": put("in"); put("empty", 0); cost(1.4, "Everybody had to go through security again", "on_time"); fact("people", "Everybody goes through security again", "ramp", "confirmed"); tell("ramp", "The queue goes twice round the hall. But nobody's in there who hasn't been looked at."); phase("after"); danger(0)
		"second": cost(1.2, "A second bag was overlooked", "people"); tell("guard", "There's another one. Behind the bakery. I hadn't been there. No, wait. It's the baker's own.")
		"walked":
			put("walked"); tell("guard", one(["I've been in every room. The toilets too. Nothing.", "It's empty, every room, and I've got a lost glove and two umbrellas."])); fact("rooms", "Every room has been walked through", "guard", "confirmed"); if on("bag") and not on("safe"): tell("guard", "Only that bag's still there.")
			elif not on("bag") and d.phase != "clear": put("nothing"); if not on("call") or since("rang") > 60.0 * float(val("mins")): put("safe"); _cleared()
		_: super(what, arg)
## It turns out to be nothing
func _harmless(t: String, price := 0.0) -> void:
	if on("safe"): return
	if price > 0.0: put("opened_it"); cost(price, "The guard opened it by himself", "people")
	put("safe"); tell("guard", t); fact("bag", "It is %s" % INSIDE[str(val("truth"))][0], "guard", "confirmed"); for q: Dictionary in i.asks.duplicate(): if q.id == "tag": withdraw("tag")
	if on("call") and not on("timed") and since("rang") < 60.0 * float(val("mins")): tell("guard", "But that doesn't explain the man on the telephone."); put("safe", false); put("bag", false); put("timed"); return
	_cleared()
func _cleared() -> void:
	danger(0); never("medicine"); if int(val("empty")) >= 1 or on("gates"): phase("clear")
	else: phase("after")
	if mine("police") and on("call"): later(span(30.0, 90.0), "voice")
	for u: String in ["squad", "town"]: if mine(u) and b.ops.units[u].state == "way": b.ops.home(u)
func common(what: String, arg: Variant) -> bool:
	if what == "press" and on("safe"): return true
	return super(what, arg)
func came(u: String) -> void:
	match u:
		"police":
			tell("police", one(["We're here, six of us. Who's in charge, you or me?", "Police. We've closed the road in front of the building."])); if not on("safe"): later(14.0, "police_asks")
			like("police", 2.0)
		"squad":
			note("squad", "Where is it, who has touched it, and is anybody still in there?"); if on("safe"): b.ops.home("squad")
			elif on("bag"):
				if int(val("empty")) < 2: tell("squad", "I'm not doing anything while there are people in this hall."); hall_now()
				later(60.0 if int(val("empty")) >= 2 else 130.0, "squad_goes")
			else: tell("squad", "Then there's nothing for us to do. We'll wait outside until your half hour is over.")
func hall_now() -> void: if not waits_for("hall_out") and int(val("empty")) < 2: later(110.0, "hall_out")
func answered(q: String, o: String, by: String) -> void:
	match q:
		"tag":
			match o:
				"ring": later(span(30.0, 55.0), "rang"); note("guard", "I'm ringing.")
				"away": note("guard", "I'm staying away from it.")
				_: go("guard", "terminal", "opens the bag", "looked", 15.0)
		"empty":
			match o:
				"hall": hall_now()
				"all": if not waits_for("all_empty"): later(span(150.0, 210.0), "all_empty")
				_: put("held_open"); note("police", "It's your airport. I'll write down that I asked.")
		"medicine":
			match o:
				"guard":
					if on("odd"): cost(1.0, "The guard was sent back in", "people")
					note("guard", "I'm going in. Quickly."); win(0.6, "The woman got her medicine", "people")
				"ambulance":
					if b.ops.at_home("amb1") or there("amb1"): win(1.0, "The woman got her medicine", "people"); note("woman", "Oh, thank you. Thank you.")
					else: note("ambulance", "We're not here. Somebody else has us."); cost(1.0, "A woman waited for her medicine", "people")
				_: cost(1.5, "A woman waited for her medicine", "people"); note("woman", "But I told you I need it!")
		"airline":
			match o:
				"hour": cost(0.5, "Two flights were cancelled", "on_time"); like("airlines", 2.0); note("airline", "Thanks for being honest. Then I'll cancel two.")
				"soon": later(660.0, "promise"); note("airline", "I'll hold you to that.")
				_: like("airlines", -1.0); note("airline", "All right. Then I'll wait and curse.")
		_: super(q, o, by)

func look(id: String) -> String:
	var bag := on("bag") and not on("safe"); var e := int(val("empty")); var up: bool = d.phase in ["signs", "scene"] and not on("safe")
	match id:
		"call_out": return "" if bag and not waits_for("owner") else "-"
		"cams": return "" if bag and not on("seen_who") and not waits_for("cams") else "-"
		"ask_people": return "" if bag and e == 0 else "-"
		"back": return "" if bag and e == 0 and not waits_for("hall_out") else "-"
		"hall": return "" if up and e < 2 and not waits_for("hall_out") and not waits_for("all_empty") else "-"
		"all_out": return "" if up and e < 3 and not waits_for("all_empty") else "-"
		"planes": return "" if up and not on("gates") else "-"
		"police": return "" if up and not mine("police") and b.ops.units.police.state == "home" and not calling(id) else "-"
		"squad": return "" if up and (on("odd") or on("call") or since("bag") > 240.0) and not mine("squad") and not calling(id) and b.ops.units.squad.state == "home" else "-"
		"trace": return "" if up and not on("traced") and not calling(id) else "-"
		"open_it", "xray", "lost_desk": return "" if bag and not on("moving") and not on("known_fire") and not mine("squad") and since("bag") > 30.0 else "-"
		"tell": return "" if up and e >= 1 and not on("told_truth") else "-"
		"drinks": return "" if e >= 2 and not on("warm") else "-"
		"slow": return "" if e >= 2 and not on("slowed") else "-"
		"search": return "" if (d.phase == "clear" or up and not on("bag") and not waits_for("found")) and not on("walked") and not d.people.has("guard") else "-"
		"let_in", "check_all": return "" if d.phase == "clear" and not waits_for("in_again") and not waits_for("checked") and not on("in") else ("" if id == "let_in" and up and not on("bag") and e >= 1 and since("empty") > 120.0 else "-")
		"hold", "go", "stop_dep", "dep", "see": return "-" if id != "see" else ("" if bag and here("guard") else "-")
	return super(id)
func alone_ok(id: String) -> bool: return id != "let_in" or on("safe")
func doubt(id: String) -> String:
	match id:
		"open_it": return "You know what the book says about that. Nobody opens a bag that isn't his. Shall I do it anyway?"
		"lost_desk": return "You mean I should pick it up and carry it through the whole building? If you say so."
		"all_out": if not on("odd") and not on("call"): return "Everybody? For one suitcase? Then nothing leaves here for an hour."
		"let_in": if d.phase != "clear": return "Nobody knows yet whether there's something in there. Really let them in?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"call_out": later(span(40.0, 80.0), "owner"); return "I'm calling it out: a %s, would the owner please come to the information desk." % val("look")
		"cams": later(span(80.0, 130.0), "cams"); return "Give me two minutes. I have to wind back."
		"ask_people": later(span(30.0, 50.0), "asked"); return "I'm asking them."
		"back": later(span(45.0, 70.0) + go("guard", "terminal", "keeps people away from it"), "moved_back"); phase("scene"); return "I'm putting tape up. Fifty metres."
		"hall": later(span(110.0, 160.0), "hall_out"); phase("scene"); cost(0.5, "The hall was cleared", "on_time"); return one(["Hall 2, everybody out through the front. Three minutes.", "I'm calling it out now. Three minutes, if nobody goes back for his coffee."])
		"all_out": later(span(170.0, 230.0), "all_empty"); phase("scene"); cost(1.6, "The whole terminal was cleared", "on_time"); return "The whole building. All right. I'm pressing the button."
		"planes": put("gates"); cost(0.3, "The gates were closed", "on_time"); return "Doors shut, gates two to nine. Whoever's on board stays on board."
		"police": call_city(["police"]); return one(["They're coming, seven minutes.", "They ask whether anybody has touched it. They're on their way."])
		"squad": call_city(["squad"]); return one(["They come from the city. A quarter of an hour at best. Nobody touches it until then, they say.", "I've got a very calm man on the line. A quarter of an hour. He says: leave it alone, and he says it three times."])
		"trace": phone("trace", span(60.0, 110.0)); return "I'm asking every airline which of them has a bag without a passenger."
		"open_it": put("moving"); go("guard", "terminal", "opens the bag", "looked", 15.0); return "All right. Tell my wife I wasn't the one who wanted it."
		"xray": put("moving"); cost(0.4, "The bag was carried through the hall", "people"); go("guard", "terminal", "puts it through the machine", "xrayed", span(60.0, 90.0)); return "I'm wheeling it over, at arm's length."
		"lost_desk":
			put("moving"); if str(val("truth")) == "fire": later(70.0, "looked")
			else: later(span(60.0, 100.0), "at_desk")
			return "I'm carrying it over."
		"tell": put("told_truth"); win(0.6, "People were told the truth", "people"); return one(["They've gone very quiet. But nobody's shouting any more.", "I've told them. One of them said: at least somebody says it."])
		"drinks": put("warm"); win(0.8, "Blankets and water for the people outside", "people"); return "Two trolleys from the bakery and all the blankets from the airline."
		"slow": put("slowed"); b.runways.hold(16); return "Sixteen an hour, then. I'll tell Center."
		"search": go("guard", "terminal", "walks through every room", "walked", span(100.0, 150.0)); return "Every room, every toilet. It takes me a few minutes."
		"let_in": later(span(40.0, 70.0), "in_again"); return "I'm opening the doors."
		"check_all": later(span(150.0, 220.0), "checked"); return "They'll hate me. But yes, that's how it should be done."
	return super(id, by)
func leave() -> void:
	if on("slowed"): b.runways.again()
	super()
func sees() -> String: return "It's just standing there. A %s." % val("look")
func wise() -> Array:
	var l := ["back", "cams", "call_out", "ask_people"]; if on("call") or on("odd"): l = ["police", "hall", "back", "squad", "gate", "planes", "cams", "call_out", "trace"]
	return l + ["police", "tell", "drinks", "trace", "xray" if on("calm") or on("seen_who") and on("traced") and not on("call") and not on("odd") else "hall", "gate", "slow", "search", "let_in", "hands", "debrief", "over"]
func best(q: String) -> String:
	match q:
		"tag": return "ring"
		"empty": return "hall"
		"medicine": return "ambulance" if b.ops.at_home("amb1") else "guard"
		"airline": return "hour" if on("call") or on("odd") else "dont"
	return super(q)
func press_seen() -> String: return "hundreds of people standing outside your terminal" if int(val("empty")) >= 2 else ("tape right across your hall" if int(val("empty")) == 1 else "a guard standing beside a %s for ten minutes" % thing())
func press_true() -> String: return "We've found a bag that belongs to nobody. " + ("Nobody's near it. " if int(val("empty")) >= 1 else "") + more_later() if on("bag") else "Somebody has rung us and said something nasty. We're looking through the whole house. " + more_later()
func press_guess() -> Array: return ["a bomb at the airport", "an attack"]
func ending() -> String:
	var x: Array = INSIDE[str(val("truth"))]; var t := "The %s held %s." % [thing(), x[0]] if d.facts.any(func(f: Dictionary) -> bool: return f.key == "bag" and f.sure == "confirmed") else "Nothing was found."
	if on("call"): t += " The man on the telephone " + ("has been found." if knows("call") and d.facts.any(func(f: Dictionary) -> bool: return f.key == "call" and f.who == "police") else "was never found.")
	return t + (" The hall was empty for %s." % BossBrain.span(since("empty")) if d.times.has("empty") else " The hall stayed open.")
func lessons() -> Array:
	var l := super()
	if on("opened_it"): l.append(["open", "guard", "I opened it. I shouldn't have, whatever anybody says."])
	if d.times.has("empty") and not on("warm"): l.append(["blankets", "ramp", "Next time the blankets go out with the people, not half an hour later."])
	return l
