extends BossOpAround
## Fuel runs over the apron, and next door people climb into a plane. Everything on an apron can make a spark: a loader, a brake that is still hot, a phone, an engine that starts.
##   from   "hose" ends when the valve is shut   "vent" runs out of the wing until they stop filling   "tank" the wing itself leaks, until it has been pumped empty
##   pool 0..1   how large it is        covered 0..1   how much of it lies under foam or sand       near   what it runs towards: "drain" "next" "door"

const NEAR := {"drain": ["the drain by the light mast", "It runs towards the drain"], "next": ["the plane next door", "It runs under the plane next door"], "door": ["the terminal wall", "It runs towards the terminal"]}
func mine_too() -> Dictionary: return {
	"stop": ["ramp", "Shut the valve on the fuel truck", 45.0, "I'm pulling the big red handle myself."], "stop_all": ["ramp", "Shut off the fuel for the whole apron"], "see_it": ["ops1", "Drive there and tell me how big it is", 0.0, "", "ops1"], "camera": ["guard", "What does the camera show?"],
	"one": ["chief", "One engine to the stand, hoses out", 75.0, "That's enough fuel for me. I'm sending an engine."], "more": ["chief", "Two engines, one on each side of it"], "foam": ["chief", "Put foam over all of it", 280.0, "I don't like the smell. I'm covering it with foam."], "sand": ["ramp", "Sandbags round it, and mats over the drain"], "ours": ["chief", "Send our own ambulance along"],
	"next_stop": ["ramp", "Nobody else gets on the plane next door", 150.0, "I'm closing the door next door. Enough people out there."], "next_off": ["ramp", "Everybody off the plane next door, by the front door"], "off": ["ramp", "Everybody off this plane, through the bridge"], "still": ["ramp", "Nobody touches anything with a motor. No loaders, no phones", 200.0, "I've told them all to leave the loaders where they are."],
	"start": ["GND", "Nobody starts an engine near stand {stand}", 190.0, "I'm not letting anybody start an engine over there."], "air": ["bea", "Shut the terminal's air intake on that side"], "tug_next": ["tug", "Pull the plane next door away from it", 0.0, "", "tug"],
	"pump": ["liaison", "Get the fuel company to pump the wing empty", 240.0, "Somebody has to pump that wing empty. I'm calling the fuel company."], "water": ["liaison", "Tell the waterworks. Some of it may be in the drain", 420.0, "I'm ringing the waterworks. I don't want that on me."],
	"wash": ["snow", "Wash the stand, and suck everything up", 200.0, "I'm bringing the big machine. That has to come off the ground.", "snow"], "smell": ["chief", "Go round once more with the gas meter", 150.0, "I'm going round it with the gas meter. Then it's yours again."], "open": ["ramp", "Boarding goes on, and the stand is open", 260.0, "It's clean. I'm letting them on again."], "fuel_on": ["ramp", "Turn the fuel on again for everybody", 200.0, "I'm turning the fuel back on for the others."],
}
func say() -> Dictionary: return mine_too()
func scene() -> String: return "stand:" + str(i.ref.stand)
func words(t: String) -> String: return super(t).replace("{stand}", str(i.ref.stand)).replace("{near}", str(NEAR[str(val("near", "drain"))][0]))
func begin() -> void:
	var a := plane(); if a == null: a = b.w.at_stand(i.ref.stand); i.ref.ac_id = 0 if a == null else a.id; i.ref.callsign = "" if a == null else a.callsign
	var r: float = b.rng.randf(); put("from", "hose" if r < 0.42 else ("vent" if r < 0.74 else "tank")); put("near", one(["drain", "next", "door"])); put("pool", 0.10); put("covered", 0.0); put("on", b.rng.randi_range(18, 120)); put("next_n", b.rng.randi_range(25, 140)); put("runs"); phase("work"); i.where = "Stand %s" % i.ref.stand; put("next_cs", _next_cs()); put("hot", rnd(0.4))
	tell("ramp", one(["It smells of kerosene at stand {stand}. More than usual, I mean.", "The driver of the fuel truck is shouting something at stand {stand}. I'm going to look.", "Something's shining on the ground under {cs}. It isn't water."]) if not wet() else one(["It smells of kerosene at stand {stand}, right through the rain.", "The puddle under {cs} has got colours in it. That isn't rain."])); fact("what", "A smell of kerosene at stand {stand}", "ramp")
	later(span(45.0, 75.0), "tells"); later(span(95.0, 150.0), "next_asks"); later(span(200.0, 420.0), "phone_man"); later(span(240.0, 400.0), "driver"); if rnd(0.45): later(span(300.0, 460.0), "press")
	if b.w.f != null: b.w.close_stand(str(i.ref.stand), i.title)
func _next_cs() -> String:
	for s: String in b.w.neighbours(str(i.ref.stand)): var n := b.w.at_stand(s); if n != null: return n.callsign
	return ""
func resume() -> void: if b.w.f != null and d.phase != "after": b.w.close_stand(str(i.ref.stand), i.title)
func second() -> void:
	if on("runs"): put("pool", minf(1.0, float(val("pool")) + {"hose": 0.0028, "vent": 0.0014, "tank": 0.0011}[str(val("from"))]))
	var p := float(val("pool")); var open_: float = p * (1.0 - float(val("covered")))
	if on("burning"): _burns(); return
	if d.phase == "work":
		if on("foamed") and not on("runs") and float(val("covered")) < 0.9 and out_there() > 0 and not waits_for("foamed"): later(span(35.0, 60.0), "foamed")      # what came out from under the foam is covered again as soon as nothing runs any more
		var risk := 0.0; if not on("still"): risk += 0.00030
		if on("hot") and not on("start"): risk += 0.00018
		if on("tugging"): risk += 0.0012
		if on("truck_drives"): risk += 0.004
		if not on("asleep") and rnd(risk * smoothstep(0.12, 0.8, open_)): _lights(); return
		danger(2 if open_ > 0.42 else (1 if p > 0.18 else 0))
		if p > 0.35 and not on("reached"): put("reached"); _reaches()
		if p > 0.6 and not on("fumes") and str(val("near")) == "door" and not on("air_shut"): put("fumes"); tell("ramp", "It stinks in hall 2 now. Two people feel sick."); d.hurt += 2; cost(1.0, "Fumes got into the terminal", "people"); fact("fumes", "Fumes in hall 2", "ramp", "confirmed")
		if not on("runs") and float(val("covered")) >= 0.9 or not on("runs") and out_there() > 0 and p < 0.2: phase("clear"); danger(0); fact("runs", "Nothing runs any more", "eye", "confirmed")
	elif d.phase == "clear" and on("clean") and on("measured") and not on("shut_fuel") and on("opened"): phase("after")
func _reaches() -> void:
	fact("goes", {"drain": "It has reached the drain", "next": "It lies under the plane next door", "door": "It has reached the terminal wall"}[str(val("near"))], "eye" if out_there() > 0 or here("ops1") else "ramp", "confirmed")
	match str(val("near")):
		"drain":
			if on("sand"): tell("eye", "The mats on the drain hold. Nothing gets in.")
			else: put("in_drain"); cost(1.5, "Fuel ran into the drain"); tell("eye", one(["It's in the drain now. I can hear it running.", "It's going down the drain. That pipe ends in the bay, doesn't it?"])); later(span(420.0, 700.0), "harbour")
		"next": tell("ramp", one(["It's under the nose wheel of the plane next door now.", "They're standing in it, next door. The people on the stairs, I mean."])); danger(2)
		_: tell("ramp", "It's running along the wall, towards the door for the baggage people.")
func _lights() -> void:
	put("burning"); put("burn", 0.12 + 0.3 * float(val("pool"))); mark("fire"); phase("work"); var a := plane(); if a != null: a.on_fire = true
	fact("fire", "The fuel is burning", "ramp", "confirmed"); tell("ramp", one(["It's burning! The ground's burning! Everybody away!", "Fire! Fire at stand {stand}! One of the loaders, it just went whoosh!"])); danger(3)
	if not on("off"): d.hurt += b.rng.randi_range(1, 3); later(6.0, "jump")
	if not on("next_empty") and str(val("near")) == "next": d.hurt += b.rng.randi_range(1, 2)
	if rolling() == 0: later(12.0, "chief_comes")
func _burns() -> void:
	var v := float(val("burn")); v += (0.006 if on("runs") else 0.002) * (1.0 - 0.7 * float(val("covered"))) - 0.011 * out_there(); v = clampf(v, 0.0, 1.0); put("burn", v)
	if v > 0.75 and not on("lost_it"): put("lost_it"); cost(5.0, "{cs} burned at the stand"); tell("eye", "The left wing's gone. We keep it away from the terminal, that's all we can do."); d.hurt += b.rng.randi_range(1, 4); d.bad += 1
	if v <= 0.0 or since("fire") > 700.0: put("burning", false); put("runs", false); put("covered", 1.0); put("black"); var a := plane(); if a != null: a.on_fire = false
	if not on("burning"): fact("fire", "The fire is out", "eye", "confirmed"); tell("eye", one(["Fire's out. We're putting more foam on it, just to be sure.", "It's out. Four minutes. It felt like an hour."]) if since("fire") < 400.0 else "It's out. There isn't much left that could burn."); cost(3.0, "Fuel caught fire on the apron"); phase("clear"); danger(1)

func when(what: String, _arg: Variant) -> void:
	match what:
		"tells":
			name_it("Fuel runs over the apron"); var h := str(val("from")); fact("what", {"hose": "Fuel runs out of the hose under {cs}", "vent": "Fuel runs out of the end of the wing of {cs}", "tank": "Fuel drips out of the wing of {cs}"}[h], "ramp"); tell("ramp", {"hose": "It's the coupling of the hose. It's spraying, and the puddle's as big as a car already.", "vent": "It's coming out of the end of the wing. They've filled it too full, and it's still running.", "tank": "It isn't the hose. It's dripping out of the wing itself, a lot of drips."}[h]); danger(1)
		"next_asks":
			if on("next_shut") or on("next_empty") or not d.phase == "work": return
			ask("next", "crew", "%s here, at the next stand. We've got %d people on board and thirty on the stairs, and it smells of fuel. Go on or stop?" % [str(val("next_cs")) if str(val("next_cs")) != "" else "We're", int(val("next_n"))], [["on", "Go on, quickly, then you're away from here"], ["stop", "Stop. Everybody stays where he is"], ["off", "Everybody off again, by the front door"]], 60.0, "on")
		"phone_man": if d.phase == "work" and not on("burning") and float(val("pool")) > 0.2: tell("ramp", one(["There's one standing next to it with a cigarette. I've got it. I've got the cigarette.", "Two of the passengers are filming it from the stairs, with their feet in it.", "Someone from the catering truck nearly drove through it."]))
		"driver": if d.phase == "work" and not on("truck_gone"): ask("driver", "driver", one(["I'm the one with the fuel truck. There are eighteen thousand litres in it. Do I drive it away from here?", "It's my truck standing in the middle of that. Shall I get it out?"]), [["drive", "Yes, get it out of there"], ["stay", "Leave it. Get out and walk away from it"], ["push", "Leave the motor off. The tractor pulls it out"]], 55.0, "drive")
		"driven": put("truck_drives", false); put("truck_gone"); fact("truck", "The fuel truck is away from it", "driver", "confirmed"); if not on("burning"): tell("driver", "I'm out. My knees are shaking.")
		"still_drips": tell("ramp", "It wasn't the hose. The wing itself drips. Somebody has to pump it empty."); fact("what", "The wing of {cs} leaks", "ramp", "confirmed")
		"vent_ends": put("runs", false); tell("ramp", "It's stopped. The wing's done with it.")
		"next_gone": if on("next_on") and not on("burning"): put("next_gone"); fact("next", "The plane next door is closed and wants to leave", "crew", "confirmed"); tell("crew", "Doors are shut. Everybody's in. Can somebody push us away from here, please?")
		"jump": tell("ramp", "They're jumping off the stairs. One of them's lying there holding his leg.")
		"chief_comes": if rolling() == 0 and can("one") == "": order("one", true, "team")
		"see": var p := float(val("pool")); fact("size", "About %d metres across. %s" % [roundi(4.0 + p * 26.0), NEAR[str(val("near"))][1]], "ops1", "confirmed"); tell("ops1", "It's about %d metres across. %s.%s" % [roundi(4.0 + p * 26.0), NEAR[str(val("near"))][1], " And there's a plane with hot brakes just behind it." if on("hot") else ""]); if on("hot"): fact("hot", "The plane behind it has hot brakes", "ops1", "confirmed")
		"foamed": put("covered", 1.0); tell("eye", "It's all white here now. It can't breathe any more." if not on("foamed") else one(["We've covered it once more. Nothing comes from below now, it stays white.", "White again, and this time it stays that way."])); put("foamed"); if on("runs"): later(120.0, "again")
		"again": if on("runs"): put("covered", 0.4); tell("eye", "It goes on running out from under the foam. I can cover it, I can't stop it.")
		"sanded": put("sand"); put("covered", maxf(float(val("covered")), 0.35)); tell("ramp", "Bags all round, mats on the drain. It isn't pretty, but it isn't getting any further.")
		"next_out": put("next_empty"); fact("next", "Nobody is on the plane next door", "ramp", "confirmed"); tell("ramp", one(["The plane next door's empty. They're standing in the hall and complaining.", "Everybody's off next door. One of them left her cat on board, and I went back for it."]))
		"off_out": put("off"); fact("here", "Nobody is on {cs}", "ramp", "confirmed"); tell("ramp", "Everybody's off, through the bridge. I've counted the seats.")
		"pulled": put("tugging", false); put("next_empty"); put("next_away"); fact("next", "The plane next door stands far away from it", "tug", "confirmed"); tell("tug", "It's away. I didn't enjoy that.")
		"call:pump": tell("driver", "The fuel company here. We've got a truck with a pump. Ten minutes, if somebody lets me through the gate."); later(span(420.0, 560.0), "pump_here")
		"pump_here": put("pumping"); fact("pump", "The wing is being pumped empty", "driver", "confirmed"); tell("driver", "I'm at your plane. I'm sucking the wing out."); later(span(120.0, 170.0), "pumped")
		"pumped": put("runs", false); put("pumping", false); tell("driver", "It's empty. Not a drop comes out any more.")
		"call:water":
			if on("in_drain"): put("harbour_told"); tell("waterworks", one(["We've shut the gate at the end of that pipe. It's in the basin now, and it stays there.", "Thanks for ringing at once. Most people don't."])); win(1.5, "The waterworks were told in time")
			else: tell("waterworks", "Nothing's in the pipe, we've looked. But thank you for ringing.")
		"harbour":
			if on("harbour_told"): return
			cost(3.0, "Fuel ran into the bay", "people"); like("press", -8.0); tell("waterworks", one(["There's a film on the water at the fishing harbour, and it smells of kerosene. Is that yours?", "The harbour's calling us. There are dead fish at the end of your pipe. Did you know about that?"])); fact("bay", "There is fuel in the bay", "waterworks", "confirmed")
		"washed": put("clean"); tell("snow", one(["Four thousand litres of dirty water in my tank, and a clean stand.", "It's clean. I could eat off it. I won't."])); fact("clean", "The stand has been washed", "snow", "confirmed")
		"meter":
			if on("corner") or rnd(0.75): put("measured"); fact("clean", "The gas meter shows nothing at the stand", "chief", "confirmed"); tell("chief", one(["The meter shows nothing. It's safe.", "Not a beep, all the way round. You can have it.", "I've held it into every drain and every corner. Nothing."]))
			else: put("corner"); put("clean", false); for o: String in ["smell", "wash"]: d.used.erase(o); d.times.erase("gave:" + o)
			if not on("measured"): tell("chief", "It still beeps, in the corner by the wall. That has to be washed once more."); fact("clean", "There is still fuel in the corner by the wall", "chief", "confirmed")
		"back_on":
			put("opened"); if b.w.f != null: b.w.close_stand(str(i.ref.stand), "")
			tell("ramp", one(["They're getting on again. They ask whether it's always like this here.", "Boarding's going on. Fifty minutes late, but nobody's hurt."]) if d.hurt == 0 else "The stand's open again."); if not on("measured") and not on("clean"): later(span(120.0, 260.0), "sick")
		"sick": cost(1.5, "People got on while it still smelled of fuel", "people"); tell("ramp", "A few of them feel sick on board. It still stinks there.")
		"big": _big()
		_: super(what, _arg)
func came(u: String) -> void:
	if u in ENGINES and not on("first"): put("first"); if not d.people.has("chief"): go("chief", scene(), "leads at the stand")
	if u in ENGINES and since("said_first") < 0.0:
		mark("said_first"); if not on("burning"): tell("eye", one(["We're here, hoses are out. %s." % NEAR[str(val("near"))][1], "We're at the stand. That's a lot of kerosene."])); fact("goes", str(NEAR[str(val("near"))][1]), "eye", "confirmed"); if float(val("pool")) > 0.25: later(12.0, "ask_foam")
		if rolling() >= 2: later(span(60.0, 150.0), "big")
	if u == "amb1": note("ambulance", "We're here. We're standing upwind.")
func common(what: String, arg: Variant) -> bool:
	if what == "ask_foam":
		if on("foamed") or waits_for("foamed") or on("burning") or not d.phase == "work": return true
		ask("foam", "chief" if here("chief") else "fire2", "Foam over it, or do we only stand by? With foam nobody uses this stand for the next hour.", [["foam", "Foam. I want it covered"], ["wait", "Stand by with the hoses, no foam yet"]], 60.0, "foam"); return true
	return super(what, arg)
func answered(q: String, o: String, by: String) -> void:
	match q:
		"next":
			match o:
				"on":
					put("next_on"); note("crew", "Then we go as fast as we can."); if on("reached") and str(val("near")) == "next": cost(1.5, "People were sent through the fuel", "people")
					later(span(200.0, 280.0), "next_gone")
				"stop": put("next_shut"); note("crew", "We're stopping.")
				_: _next_off()
		"driver":
			match o:
				"drive": put("truck_drives"); later(24.0, "driven")
				"stay": put("truck_gone"); note("driver", "I'm walking. Slowly.")
				_:
					if busy("tug") == "": go("tug", scene(), "pulls the fuel truck away", "driven", 40.0)
					else: later(150.0, "driven")
		"foam":
			if o == "foam": later(span(50.0, 80.0), "foamed"); d.used.foam = b.time
			else: note("eye", "We're standing by, then.")
		_: super(q, o, by)
func _next_off() -> void: put("next_shut"); later(span(120.0, 190.0), "next_out"); note("ramp", "They're coming down the front stairs.")

func look(id: String) -> String:
	var w: bool = d.phase == "work"; var fire := on("burning")
	match id:
		"stop": return "" if on("runs") and not on("valve") else "-"
		"stop_all": return "" if w and not on("shut_fuel") else "-"
		"see_it": return "" if w and not is_sure("size") and not d.people.has("ops1") and out_there() == 0 else "-"
		"camera": return "" if w and not knows("goes") else "-"
		"one": return "" if w and rolling() == 0 and _ready() > 0 else ("No engine is ready" if w and rolling() == 0 else "-")
		"more": return "" if w and rolling() < 2 and _ready() > 0 else "-"
		"foam": return "" if w and out_there() > 0 and not on("foamed") and not waits_for("foamed") and not open_ask("foam") and not fire else "-"
		"sand": return "" if w and not fire and not on("sand") and not waits_for("sanded") else "-"
		"ours": return "" if w and b.ops.at_home("amb1") else "-"
		"next_stop": return "" if w and not on("next_shut") and not on("next_empty") and not open_ask("next") and not on("next_on") and not fire else "-"
		"next_off": return "" if w and not on("next_empty") and not waits_for("next_out") and not open_ask("next") and not on("next_gone") else "-"
		"off": return "" if w and not on("off") and not waits_for("off_out") else "-"
		"still": return "" if w and not on("still") and not fire else "-"
		"start": return "" if w and not on("start") else "-"
		"air": return "" if w and not on("air_shut") and str(val("near")) == "door" and knows("goes") else "-"
		"tug_next": return "" if w and (on("next_empty") or on("next_gone")) and not on("next_away") and not fire else "-"
		"pump": return "" if on("runs") and on("valve") and str(val("from")) != "hose" and not calling(id) and not waits_for("pump_here") and not on("pumping") else "-"
		"water": return "" if (on("in_drain") or on("foamed") or on("black")) and not calling(id) and not on("harbour_told") else "-"
		"wash": return "" if d.phase == "clear" and not on("clean") and not fire else "-"
		"smell": return "-" if d.phase != "clear" or on("measured") or waits_for("meter") else ("" if on("clean") else "The stand has to be washed first")
		"open": return "" if d.phase == "clear" and not on("opened") and not waits_for("back_on") and not (d.people.has("snow") and d.people.snow.then != "") and not waits_for("meter") else "-"
		"fuel_on": return "" if on("shut_fuel") else "-"
		"hold", "go", "stop_dep", "dep", "gate": return "-"
	return super(id)
func _ready() -> int: return ENGINES.filter(b.ops.at_home).size()
func alone_ok(id: String) -> bool: return not (id == "open" and not (on("clean") and on("measured")))
func doubt(id: String) -> String:
	match id:
		"tug_next": if float(val("pool")) * (1.0 - float(val("covered"))) > 0.3: return "You want me to drive a tractor into that? One spark from my exhaust, and we don't need to talk any more. Really?"
		"open":
			if not on("clean"): return "It's still wet there, and it stinks. Shall I really let them walk through that?"
			elif not on("measured"): return "It looks clean. Nobody's been round it with the meter yet. Do I let them on?"
		"stop_all": return "Then nobody on the whole airport gets fuel. Six of them want to leave soon. Do it anyway?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"stop":
			put("valve"); var h := str(val("from")); if h == "tank": later(30.0, "still_drips")
			if h == "hose": put("runs", false)
			elif h == "vent": later(span(40.0, 70.0), "vent_ends")
			return {"hose": "It's shut. Nothing comes out of the hose any more.", "vent": "It's shut. But it's still coming out of the wing.", "tank": "It's shut. It's still dripping."}[h]
		"stop_all":
			put("shut_fuel"); put("valve"); if b.w.f != null: b.w.f.set_fuel_stop(true)
			cost(1.0, "No fuel for the whole apron", "on_time"); if str(val("from")) == "hose": put("runs", false)
			return "The pumps are off. Nobody gets a drop now."
		"see_it": go("ops1", scene(), "looks at it", "see", 8.0); return "I'm on my way."
		"camera": fact("goes", str(NEAR[str(val("near"))][1]), "guard"); return "Something dark on the ground, about as big as a truck. I think it's going towards %s." % NEAR[str(val("near"))][0] if not night() else "It's shining in the lamps. I can't see how big it is. It seems to go towards %s." % NEAR[str(val("near"))][0]
		"one", "more": var s := _roll(1 if id == "one" else 2); return "%s. %s." % ["One engine" if rolling() == 1 else BossBrain.up("%s engines" % num(rolling())), BossBrain.up(BossBrain.span(s))]
		"foam": later(span(60.0, 95.0), "foamed"); return "All right. Everybody out of the way."
		"sand": later(span(100.0, 150.0) * (0.6 if out_there() > 0 else 1.0), "sanded"); return one(["I've got forty bags and six people. We're starting.", "The bags are behind the hangar. Everybody who's got hands is carrying."])
		"ours": unit("amb1", scene()); return "The ambulance is coming too."
		"next_stop": put("next_shut"); return one(["The door's shut. They're standing on the stairs and looking at me.", "Nobody else goes up. I've got thirty people on the stairs who want to know why."])
		"next_off": _next_off(); return "Everybody out, by the front, away from the smell. Three minutes."
		"off": later(span(130.0, 200.0), "off_out"); return "I'm telling the crew. Through the bridge, no bags."
		"still": put("still"); return "Everything with a motor stands still. I've got two loader drivers who don't believe me."
		"start": put("start"); return one(["Nobody starts anything over there.", "I'm telling the three who are parked there. One of them wanted to go right now."])
		"air": put("air_shut"); return "The flaps are shut. It'll get stuffy in hall 2."
		"tug_next": put("tugging"); go("tug", scene(), "pulls the next plane away", "pulled", span(70.0, 100.0)); return "I'm coming with the small one. It's electric."
		"pump": phone("pump", span(45.0, 70.0)); return "I'm asking for a truck with a pump."
		"water": phone("water", span(40.0, 70.0)); return "I've got their number here somewhere."
		"wash": go("snow", scene(), "washes the stand", "washed", (span(300.0, 390.0) * (1.2 if on("foamed") else 1.0) if not on("corner") else 90.0)); return one(["Six minutes, seven. Kerosene doesn't like leaving.", "It takes a while. I've got hot water and a machine that sounds like a cow.", "I'm coming with the big one. Tell them to move their feet."]) if not on("corner") else "That corner. All right, once more."
		"smell": later(span(40.0, 60.0), "meter"); return one(["I'm walking round it with the meter.", "One minute. I'm doing the corners as well."])
		"open": later(span(30.0, 60.0), "back_on"); return one(["I'm telling the gate.", "At last. The gate's been ringing me every two minutes."])
		"fuel_on":
			put("shut_fuel", false); if b.w.f != null: b.w.f.set_fuel_stop(false)
			return "The pumps are running again."
	return super(id, by)
func _roll(n: int) -> float:
	var l := ENGINES.filter(b.ops.at_home).slice(0, maxi(0, n - rolling())); BossOpWorld.engines(self, n); var s := 0.0; for u: String in l: s = maxf(s, unit(u, scene()))
	return s
func leave() -> void:
	if b.w.f != null: b.w.close_stand(str(i.ref.stand), ""); if on("shut_fuel"): b.w.f.set_fuel_stop(false)
	super()
func sees() -> String:
	if d.phase != "work": return "It's %s. Nothing's running." % ("white with foam" if on("foamed") else "wet and it stinks") if not on("clean") else "A clean, wet stand."
	if on("burning"): return "Black smoke up to the roof. We're in front of it."
	return "A puddle of about %d metres. %s." % [roundi(4.0 + float(val("pool")) * 26.0), NEAR[str(val("near"))][1]] + ("" if not on("runs") else " It's still running.")
func wise() -> Array: return ["stop", "still", "one", "next_stop", "sand", "start", "see_it", "next_off", "off", "air", "foam", "pump", "water", "wash", "smell", "open", "fuel_on", "hands", "debrief", "over"]
func best(q: String) -> String: return {"next": "off", "driver": "push" if busy("tug") == "" else "stay", "foam": "foam" if float(val("pool")) > 0.45 or on("runs") else "wait"}.get(q, super(q))
func press_seen() -> String: return "fire engines round a plane at the gate"
func press_true() -> String: return "Fuel has run out at a stand. " + ("It's been washed off, and nobody is hurt" if on("clean") and d.hurt == 0 else ("The fire's out. " if on("black") else "") + ("Nobody's on the planes beside it" if on("next_empty") and on("off") else "We're keeping everybody away from it") + ". " + more_later())
func press_guess() -> Array: return ["a plane that nearly blew up", "a fuel truck that exploded"]
func ending() -> String:
	var t: String = "Fuel ran over stand {stand}"; t += ", caught fire, and was put out." if on("black") else {"hose": ": the coupling of a hose had broken.", "vent": ": a wing had been filled too full.", "tank": ": a wing had a crack nobody knew of."}[str(val("from"))]
	if not on("black"): t += " The stand was shut for %s." % BossBrain.span(b.time - float(i.t0))
	if on("next_empty") and int(val("next_n")) > 0: t += " %d people climbed off the plane next door and on again." % int(val("next_n"))
	t += " Some of it got into the bay." if d.facts.any(func(x: Dictionary) -> bool: return x.key == "bay") else (" None of it got into the bay." if on("in_drain") else "")
	return words(t + (" %d people were hurt." % d.hurt if d.hurt > 1 else ("" if d.hurt == 0 else " One person was hurt.")))
func lessons() -> Array:
	var l := super()
	if on("in_drain"): l.append(["mats", "ramp", "The mats for the drain were in the shed behind the hangar. From tomorrow there's a set on every second light mast."])
	if on("black"): l.append(["loader", "ramp", "We should have switched off everything with a motor. At once, not when it burned."])
	return l
