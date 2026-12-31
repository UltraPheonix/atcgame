extends BossOpAround
## The house goes dark, or it goes deaf and blind. The machines are the real ones (systems/building.gd): when the batteries are empty the screens are black, whatever is written here.
##   blackout   why  "digger" "town" "marten" "water"      gen  "filter" runs for some minutes and dies   "battery" does not start   "broken" never starts tonight      back  when the electricity company is ready
##   deaf       why  "update" last night's new version   "drip" water runs into the racks   "fibre" the cable to the radar is cut
##   sky        "ours" "few" "ready" "center"

const SAY := {
	"town": ["liaison", "Ask the electricity company what has happened, and how long", 120.0, "I'm calling the electricity company. Somebody has to know something."], "gen": ["olav", "Go to the generator. Why isn't it running?", 60.0, "I'm going down to the generator.", "olav"], "shed": ["bea", "Start the old generator in the shed, by hand", 0.0, "", "bea"], "trafo": ["electric", "Look at our own transformer", 150.0, "I'm having a look at our transformer. You never know.", "electric"],
	"save": ["bea", "Switch off everything we can do without"], "station": ["chief", "Bring us the generator from the fire station"], "lift": ["chief", "Get the people out of the lift", 330.0, "I'm sending two people to that lift. I can hear it from down here."], "hall": ["ramp", "Torches in the hall, doors open by hand, and nobody on the stairs", 230.0, "It's pitch dark in here. I'm opening the doors by hand."], "lamps": ["ops1", "Put the battery lamps along the runway", 0.0, "", "ops1"],
	"racks": ["bea", "Go to the server hall and look", 55.0, "I'm running down to the racks.", "bea"], "paper": ["APP", "Write every plane down on paper. Where, how high, how much fuel", 45.0, "I'm writing them all down, by hand."], "apart": ["APP", "Keep them far apart, and nobody comes lower"], "gun": ["TWR", "Take the light gun and talk to them with light", 160.0, "I've got the lamp out. Red, green, like in the old days."], "company": ["liaison", "Ask the airlines to write to their planes: call Bay Center"],
	"old": ["bea", "Go back to last week's version", 200.0, "I'm putting the old version back. That one worked.", "bea"], "sheet": ["olav", "Find the pipe, shut the water, and put a sheet over the racks", 110.0, "There's water coming through the ceiling. I'm shutting the pipe.", "olav"], "other": ["electric", "Drive to the radar mast and switch to the other cable", 200.0, "There's a second cable. I have to switch it over out at the mast.", "electric"], "restart": ["bea", "Start both computers again"],
	"radios": ["samuel", "Get the handheld radios from the cupboard, one for each desk", 0.0, "", "samuel"], "radios2": ["jonas", "Get the handheld radios from the cupboard, one for each desk", 0.0, "", "jonas"],
	"tell_center": ["APP", "Tell Bay Center how it looks here", 150.0, "I'm telling Center what's going on. They ought to know."], "few": ["APP", "Only the ones who are short of fuel. The others go round"], "give": ["APP", "Bay Center takes them all, now"],
	"slowly": ["bea", "Switch it all on again, one thing after the other", 170.0, "I'm switching things on again, slowly, one by one."], "at_once": ["bea", "Switch it all on again, at once"], "test": ["APP", "Ask the next one whether he is where your screen says he is", 160.0, "Before I believe this picture I'm asking one of them."], "back": ["APP", "Take our planes back from Bay Center", 240.0, "I'm asking Center for our planes back."], "again": ["ramp", "Lights are on. Everybody back to work", 200.0, "The lights are on again. We're going on."],
}
## Some of it depends on what is broken, and on whether the generator is humming or not
func say() -> Dictionary:
	var s := SAY.duplicate()
	if power() and str(val("gen", "")) == "filter" and not on("choked"): s.gen = ["olav", "Go down to the generator and look at it while it runs", 90.0, "I'm going down to the generator. I want to hear it for myself.", "olav"]
	if not power(): s.slowly = ["bea", "Bring the second computer up as well", 170.0, "I'm bringing the second one up as well. One is none, my teacher said."]
	return s
func power() -> bool: return i.kind == "blackout"
func scene() -> String: return "level:B" if power() else "level:10"
func has_kin() -> bool: return false
func bld() -> Building: return b.w.bld
func begin() -> void:
	put("sky", "ours"); phase("work"); i.pos = b.place_pos(scene()); i.place = scene()
	if power():
		var r: float = b.rng.randf(); var stormy: bool = b.w.wx().thunder or b.w.wx().gust_kt > 28.0; put("why", "town" if stormy and r < 0.6 else ("digger" if r < 0.35 and not night() else ("marten" if r < 0.62 else ("water" if wet() else "town")))); r = b.rng.randf(); put("gen", "filter" if r < 0.42 else ("battery" if r < 0.78 else "broken")); put("back", b.rng.randf_range(840.0, 1240.0)); i.where = "The whole house"
		if bld() != null: bld().set_gen2_mode("OFF"); if str(val("gen")) != "filter": bld().break_part("gen_start")
		if bld() != null: bld().fail_mains(-1.0, "town")
		tell("TWR", one(["The lights have gone. The screens are still on.", "It's dark. Everything's humming down, listen."]), "desk"); fact("mains", "No electricity from outside", "bea", "confirmed"); danger(1); later(8.0, "gen_word"); later(float(val("back")), "town_back"); later(span(40.0, 80.0), "hall_dark"); if rnd(0.6): later(span(30.0, 60.0), "lift_bell")
		if str(val("gen")) == "filter": later(span(200.0, 380.0), "chokes")
		if night() and b.w.f != null and rnd(0.55): put("black"); later(6.0, "field_dark")
		if rnd(0.7): later(span(420.0, 640.0), "hospital_first")
		var mid := ["diesel", "cold", "water_off", "till"]; mid.shuffle(); later(span(300.0, 420.0), mid[0]); later(span(560.0, 700.0), mid[1]); if rnd(0.5): later(span(820.0, 960.0), mid[2])
	else:
		var r: float = b.rng.randf(); put("why", "update" if r < 0.40 else ("drip" if r < 0.72 else "fibre")); i.where = "Every radar screen"; put("radio_too")
		tell("APP", one(["My picture's standing still. Is yours standing still too?", "Every plane on my screen has stopped moving. They can't have stopped."]), "desk"); fact("what", "The radar picture stands still", "APP"); later(span(25.0, 45.0), "gone_black"); later(span(80.0, 140.0), "radio_gone"); later(span(220.0, 340.0), "silent_one"); put("planes", maxi(4, Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == P.ARRIVAL and not a.on_ground).size()))
	_words(); later(span(100.0, 160.0), "take_more"); if rnd(0.5): later(span(400.0, 600.0), "press"); if rnd(0.6): later(span(420.0, 700.0), "shaken", "APP")
func resume() -> void:
	_words()
	if bld() == null or on("solved"): return
	if power():
		bld().fail_mains(-1.0, "town"); if (str(val("gen")) != "filter" or on("choked")) and not on("gen_fixed"): bld().break_part("gen_start")
	elif on("blind"): bld().break_part("radar_a"); bld().break_part("radar_b"); if on("deaf"): bld().break_part("radio_main")

# ------------------------------------------------------------------ every second
func carried() -> bool: return on("solved") or bld() != null and bld().source() != ""
func minutes() -> float: return bld().ups_minutes() if bld() != null else maxf(0.0, 24.0 - since_phase() / 60.0)
func second() -> void:
	if d.phase == "after": return
	var talks: bool = not on("deaf") or on("handheld")
	if power() and not on("solved"):
		var m := minutes(); if carried():
			if not on("carried"): put("carried"); fact("power", "The %s generator feeds the desks" % ("old" if bld() != null and bld().on_gen2 else "big"), "olav" if here("olav") else "bea", "confirmed"); danger(1 if on("black") else 0)
		else:
			if on("carried"): put("carried", false); fact("power", "The desks live on the batteries", "bea", "confirmed"); danger(1)
			elif since_phase() > 14.0 and not knows("power"): fact("power", "The desks live on the batteries", "bea", "confirmed")
			if m < 12.0 and not on("m12"): put("m12"); tell("bea", "Batteries for about %s now." % BossBrain.span(m * 60.0)); danger(2)
			if m < 5.0 and not on("m5"): put("m5"); tell("bea", "Five minutes of battery. After that it's dark in every corner. The radios too."); danger(3)
			if m < 0.4 and not on("dead"): put("dead"); fact("power", "The batteries are empty. Every screen is black", "TWR", "confirmed"); tell("TWR", "That's it. Everything's off. I can hear the wind."); talks = on("handheld")
			if m < 0.4: talks = on("handheld")
	if on("blind") and not on("solved"): danger(3 if not talks and str(val("sky")) in ["ours", "few"] else 2)
	if not talks and str(val("sky")) in ["ours", "few", "ready"]:
		put("mute", float(val("mute")) + 1.0); if int(val("mute")) == 50 and not on("gun"): _silence()
		if int(val("mute")) == 170: _given("center"); tell("center", "Bay Center. We've got all of yours now. Nobody asked us. We heard them calling and nobody answered.")
	if on("sky_given") and int(b.time) % 90 == 0: cost(0.25, "Bay Center did our work", "on_time")
	if on("solved") and on("tidy") and str(val("sky")) == "ours" and not on("no_dep"): phase("after"); danger(0)
func _silence() -> void:
	put("silence"); cost(5.0, "The planes heard nobody"); fact("mute", "Nobody can talk to the planes", "TWR", "confirmed"); tell("TWR", one(["I'm talking and nobody hears me. There are %s of them up there.", "Nobody answers. I've got %s of them up there and not one of them can hear me."]) % num(int(val("planes", flying_now())))); if rnd(0.5): b.incidents.later("close_call", span(20.0, 60.0), [i.id], {"desk": "APP", "person": b.staff.seat.get("APP", "")})
func _given(who_: String) -> void: put("sky", "center"); put("sky_given"); mark("given"); b.w.stop_until = maxf(b.w.stop_until, Sim.time + 1800.0); fact("sky", "Bay Center talks to our planes", who_, "confirmed")
func _solved(t: String, by: String) -> void:
	if on("solved"): return
	put("solved"); mark("solved"); never("silent_one")
	if bld() != null:
		if power(): bld().restore_mains("town"); bld().fix_part("gen_start")
		else: for s: String in ["radar_a", "radar_b"]: bld().fix_part(s)
		if not power(): bld().fix_part("radio_main")
	if on("black") and b.w.f != null: for k: String in ["feed_north", "feed_south"]: b.w.f.fix_part(k)
	put("black", false); put("blind", false); put("deaf", false); tell(by, t); danger(0); phase("clear"); put("tidy", false)
	if str(val("sky")) in ["ready", "few"]:                                       # they were never given away: nobody has to give them back
		put("sky", "ours"); b.w.stop_until = 0.0; if knows("sky"): fact("sky", "We keep our planes, Bay Center is not needed", "APP", "confirmed"); note("APP", one(["I've told Center that we can manage again.", "I'm ringing Center: thank you, we don't need you tonight."]))
		if not power() and rnd(0.5): later(150.0, "never_checked")

func when(what: String, arg: Variant) -> void:
	super(what, arg); if power(): _when_power(what, arg)
	else: _when_deaf(what, arg)
	match what:
		"handheld": put("handheld"); fact("hand", "There is a handheld radio on every desk", "samuel", "confirmed"); tell(str(arg) if b.staff.p.has(str(arg)) else "samuel", one(["Four radios, one for each desk. They crackle, but they work.", "I've got them. One of the batteries was flat, I took the one from the guard's."]))
		"take_more": if str(val("sky")) == "ours" and not on("solved"): ask("sky", "APP", one(["I've still got %d of them coming in. Do I go on, or do I give them away while I still can?", "%d planes are on their way to me. What do I tell them?"]) % int(val("planes", 6)), [["on", "Go on as long as it works"], ["few", "Take the ones who are short of fuel. The others go round"], ["give", "Give them all to Bay Center"]], 80.0, "few", "desk")
		"call:center": put("sky", "ready" if str(val("sky")) in ["ours", "few"] else val("sky")); fact("sky", "Bay Center is ready to take our planes", "center", "confirmed"); tell("center", one(["Bay Center. We know. We've got another man at the screen for you. Just say it.", "Bay Center. How bad is it? We can take them, but not all in the same minute."]))
		"tested": put("tested"); tell("APP", one(["He says he's exactly where my screen says he is. I believe it now.", "I asked three of them. The picture's right."])); fact("test", "The picture is right, three pilots have checked it", "APP", "confirmed")
		"sky_back": put("sky", "ours"); put("sky_given", false); b.w.stop_until = 0.0; fact("sky", "We talk to our planes ourselves again", "APP", "confirmed"); tell("center", "Bay Center. All yours again. You owe us a crate of something."); if not on("tested") and not power() and rnd(0.4): later(40.0, "wrong_picture")
		"never_checked": if not on("tested") and not waits_for("tested") and d.phase != "after": when("wrong_picture", "")
		"wrong_picture": cost(3.0, "Planes were taken back with a wrong picture"); tell("APP", "The picture's shifted! It shows them all a mile too far north! I'm turning them away!"); b.incidents.later("close_call", 20.0, [i.id], {"desk": "APP", "person": b.staff.seat.get("APP", "")})
		"tidied": put("tidy"); fact("tidy", "Everything runs from the town's electricity again" if power() else "Both computers run", "bea", "confirmed"); tell("bea", one(["Everything's on. The kettle too.", "All green. I'm sitting down for a minute."]) if power() else one(["Both of them are up. I'm sitting down for a minute.", "Two green lamps. I'd forgotten what they look like."]))
		"bang": put("tidy", false); d.used.erase("slowly"); cost(1.5, "Everything was switched on at once and went off again", "machines"); tell("bea", "It's tripped. All at once was too much. We're back on the batteries for a moment. Now slowly, please."); if bld() != null: bld().trip("hvac_cab")

# ------------------------------------------------------------------ no electricity
func _when_power(what: String, arg: Variant) -> void:
	match what:
		"gen_word":
			name_it("No electricity from outside")
			if str(val("gen")) == "filter": fact("gen", "The generator runs", "bea"); tell("bea", "The generator's started. Everybody breathe.")
			else: fact("gen", "The generator does not start", "bea", "confirmed"); tell("bea", one(["That's the generator, trying. Trying again. No.", "The generator hasn't started. We're on the batteries, for about %s." % BossBrain.span(minutes() * 60.0)])); danger(2)
		"field_dark":
			for k: String in ["feed_north", "feed_south"]: b.w.f.break_part(k)
			fact("field", "The runway lights are out", "TWR", "confirmed"); tell("TWR", "The runways are black. Both of them. Nobody can land on that."); danger(2)
		"chokes":
			if on("solved") or on("filter_clean"): return
			put("choked"); if bld() != null: bld().break_part("gen_start"); bld()._gen_stop()
			fact("gen", "The generator coughed and died", "bea", "confirmed"); tell("bea", one(["The generator's coughing. It's... it's off. It's off!", "It ran for a few minutes, and now it's quiet down there. That's not good."])); danger(2); _words(); if not d.people.has("olav"): d.used.erase("gen"); d.times.erase("gave:gen")
		"at_gen": _at_gen()
		"gen_ok":
			put("gen_fixed"); put("filter_clean"); put("choked", false); if bld() != null and not on("solved"): bld().fix_part("gen_start"); bld().reset_gen(); bld().set_gen_mode("RUN"); bld().set_gen_mode("AUTO")
			fact("gen", "The generator runs", "olav", "confirmed"); tell("olav", one(["Listen. That's what it should sound like.", "It's running. I've got diesel in my shoes, but it's running."])); let_go("olav")
		"seized":
			put("choked"); cost(2.5, "The generator ran without a filter and seized", "machines"); if bld() != null: bld().break_part("gen_start"); bld()._gen_stop()
			put("gen", "broken"); tell("olav", "There was a bang. That's it for this one. It won't run again this year."); fact("gen", "The generator is broken", "olav", "confirmed")
		"old_runs":
			if on("solved"): return
			if bld() != null: bld().set_gen2_mode("RUN")
			put("old_runs"); fact("old", "The old generator in the shed runs", "bea", "confirmed"); tell("bea", one(["It started at the fourth try. It smokes like a train, but the desks have power.", "The old lady's running. She can't do everything, so no coffee."])); if rnd(0.3): later(span(240.0, 420.0), "old_dies")
		"old_dies":
			if on("solved") or on("gen_fixed"): return
			if bld() != null: bld().set_gen2_mode("OFF")
			put("old_runs", false); d.used.erase("shed"); fact("old", "The old generator is out of diesel", "bea", "confirmed"); tell("bea", "The old one's stopped. There's nothing in the tank. Who fills that thing?")
		"station_there":
			if on("solved"): return
			put("old_runs"); if bld() != null: bld().set_gen2_mode("RUN")
			fact("old", "The fire station's generator feeds the desks", "chief", "confirmed"); tell("chief", "It's standing at your door, and the cable's through the window. You've got light.")
		"trafo_seen":
			match str(val("why")):
				"marten": fact("why", "A marten got into our transformer", "electric", "confirmed"); tell("electric", "It's ours! There was a marten in the transformer. Was. The town has power, only we haven't."); ask("marten", "electric", "I can put it back in, but I haven't tested it. Do I test it first, ten minutes, or do I just switch it on?", [["test", "Test it first"], ["on", "Switch it on"]], 70.0, "test")
				"water": fact("why", "There is water in the transformer room", "electric", "confirmed"); tell("electric", "There's water in here up to my ankles. The switch did what it should. I'm pumping it out, that's ten minutes at least."); later(span(420.0, 600.0), "dry")
				_: fact("own", "Our transformer is all right", "electric", "confirmed"); tell("electric", "Nothing wrong with ours. It's outside.")
		"car_no": tell("olav", "Your car's battery turns it over twice and then goes to sleep. And now your car won't start either."); let_go("olav"); d.used.erase("gen"); d.flags.erase("asked:battery")
		"dry": if not on("solved"): _solved("It's dry, and I've put the switch back in. Light!", "electric")
		"marten_on":
			if on("solved"): return
			if rnd(0.45): cost(2.0, "The transformer burned when it was switched on", "machines"); tell("electric", "It's bl... it's blown. There are sparks. I'm out of here. Now it really has to be the generator."); fact("why", "The transformer is burnt", "electric", "confirmed"); put("why", "burnt"); d.due.append({"t": b.time + 1100.0, "what": "town_back", "arg": ""})
			else: _solved("It's on. Everything's on. The marten had a wife, by the way, she's looking at me.", "electric")
		"marten_ok": if not on("solved"): _solved("Tested, dry, and switched on. There you are.", "electric")
		"call:town":
			var w := str(val("why")); put("town_told"); match w:
				"digger": fact("why", "A digger has cut the cable to the airport", "townpower"); tell("townpower", "Somebody's put a digger through your cable, by the new road. We'll have you back in twenty minutes."); later(span(300.0, 420.0), "longer")
				"town": fact("why", "The whole town is dark", "townpower", "confirmed"); tell("townpower", "It isn't you, it's everybody. The whole west side. We're bringing them back one street at a time. Half an hour, I'd say.")
				_: fact("why", "The electricity company says: nothing wrong on their side", "townpower"); tell("townpower", "Everything's fine here. You've got power up to your own door. It has to be on your side of it."); if not used("trafo"): put("hint")
		"longer": if not on("solved"): tell("townpower", "It's me again. It's two cables, not one. Forget the twenty minutes."); fact("back", "They need longer than they said", "townpower")
		"on_it":
			var left := 0.0; for x: Dictionary in d.due: if x.what == "town_back": left = maxf(left, x.t - b.time)
			if left > 90.0 and not on("solved"): tell("townpower", one(["The hospital's got light. Now it's your cable. %s, if nothing else goes.", "We're at your side of it now. %s."]) % BossBrain.up(BossBrain.span(left))); fact("back", "They work on our cable now", "townpower", "confirmed")
		"town_back":
			if on("solved"): return
			if str(val("why")) in ["marten", "water"]:
				if b.time - float(d.phase_t) < 1900.0: later(120.0, "town_back"); if not d.people.has("electric") and can("trafo") == "": order("trafo", true, "team")
				return
			_solved(str(one(["It's back. All the lamps, all at once.", "There. We've got the town again."])), "bea")
		"hospital_first":
			if on("solved") or not on("town_told") or not str(val("why")) in ["town", "digger"]: return
			ask("first", "townpower", "I can give one line back now, yours or the hospital's. They've got a generator running, and so have you, haven't you?", [["them", "The hospital first"], ["us", "We've got planes in the air. Us first"], ["who", "Ask the hospital how long theirs lasts. Then decide without me"]], 70.0, "who", "phone")
		"hosp_dark": cost(4.0, "The hospital stood in the dark because we came first", "people"); tell("hospital", "City hospital. Our generator's just stopped. We've got two on machines. We're pumping by hand. Thank you very much."); like("press", -6.0)
		"hall_dark":
			if on("solved"): return
			tell("ramp", one(["It's pitch dark in the hall. About six hundred people, and they're all holding up their phones.", "The belts are standing still, and the machines at security are off."])); if not on("hall_ok"): ask("security", "ramp", "The machines at security are dead, and four flights want to leave. What do we do with the people?", [["stop", "Nobody goes through"], ["hand", "Search them by hand, one by one"], ["through", "Let the ones with tickets through"]], 90.0, "stop", "phone")
			later(span(150.0, 260.0), "fall")
		"fall": if not on("hall_ok") and not on("solved"): d.hurt += 1; cost(1.5, "Somebody fell in the dark hall", "people"); tell("ramp", "Somebody's fallen down the escalator in the dark. Broken wrist, I think."); b.incidents.later("crowd", span(60.0, 180.0), [i.id])
		"searched": cost(3.0, "People got on planes without being searched"); tell("police", "One of the ones you let through had a knife in his bag. He says it's for fishing. We've taken him off the plane.")
		"diesel":
			if on("solved"): return
			if not carried() or on("old_runs"): later(120.0, "diesel" if since_phase() < 700.0 else "nothing"); return
			ask("diesel", "olav" if b.staff.p.olav.state != "away" else "bea", one(["The tank down here is a quarter full. That's forty minutes, if nobody makes tea. Who brings me more?", "I've knocked on the tank. It sounds very empty. Half an hour, perhaps less."]), [["truck", "The fuel company brings some"], ["snow", "Take it out of the snow ploughs"], ["last", "It'll last until the town is back"]], 80.0, "snow")
		"dry_tank":
			if on("solved"): return
			put("choked"); put("gen_fixed", false); _words(); if bld() != null: bld().break_part("gen_start"); bld()._gen_stop()
			cost(2.0, "The generator ran dry", "machines"); fact("gen", "The generator is out of diesel", "bea", "confirmed"); tell("bea", "It's stopped. It's not broken, it's thirsty. We're back on the batteries."); danger(2); later(span(200.0, 280.0), "filled")
		"filled":
			put("filled"); if on("solved"): return
			if on("choked") or not carried(): when("gen_ok", "")
			else: note("snow", one(["Two hundred litres, out of four ploughs. I hope it doesn't snow in the next hour.", "It's in the tank. I've got half of it on my trousers."]))
		"cold":
			if on("solved"): return
			ask("cold", "ramp", one(["There are two pallets of vaccine in the cold room of the freight hall. It's getting warm in there. What do I do with them?", "The freight people are ringing. They've got medicine for three hospitals in a fridge that isn't a fridge any more."]), [["truck", "Into a cooled truck, with the motor on"], ["hall", "Keep the door shut and hope"], ["send", "The city hospital fetches it"]], 90.0, "hall", "phone")
		"spoilt": cost(2.5, "Two pallets of medicine got warm", "people"); like("airlines", -4.0); tell("ramp", "That medicine's gone. Somebody opened the door to see whether it was still cold.")
		"water_off": if not on("solved"): tell("ramp", one(["The toilets don't flush without electricity. I'm only telling you. Six hundred people, and it's been a while.", "There's no water on the upper floor. The pumps are electric. The queue for the ground floor goes round the corner."])); cost(0.4, "No water in the terminal", "people")
		"till": if not on("solved"): tell("liaison", one(["The baker can't open his till, so he's giving everything away. I've put it down as good will.", "My phone's got nine per cent. After that I have to shout.", "The big door to the car park's stuck. There are forty cars in there, and one of them's hooting."]))
		"nothing": pass
		"lift_bell":
			if on("solved"): return
			put("lift"); fact("lift", "Two people sit in the lift", "liaison", "confirmed"); tell("liaison", one(["The lift's ringing. It's stuck between nine and ten, and there are two in it.", "Somebody's knocking in the lift. They sound cross, not frightened."])); later(span(300.0, 420.0), "lift_bad")
		"lift_bad": if on("lift") and not on("lift_out") and not on("solved"): cost(1.5, "Two people sat in a dark lift for a long time", "people"); tell("liaison", "One of the two in the lift isn't getting enough air, she says. She's shouting now.")
		"lift_out": put("lift_out"); fact("lift", "Nobody is in the lift any more", "chief", "confirmed"); tell("fire2", "They're out. They climbed over my shoulders. One of them's your new trainee.")
		"lamps":
			put("lamps"); put("black", false); if b.w.f != null: for k: String in ["feed_north", "feed_south"]: b.w.f.fix_part(k)
			fact("field", "Battery lamps stand along runway %s" % BossWorld.rw(b.w.pair_of(b.w.landing())), "ops1", "confirmed"); tell("ops1", "Sixty lamps, both sides. From up there it'll look like a birthday cake, but they'll see it.")
func _at_gen() -> void:
	match str(val("gen")):
		"filter":
			if on("choked"): fact("gen", "The generator's filter is full of dirt", "olav", "confirmed"); ask("filter", "olav", "The filter's full of dirt. I can clean it, that's five minutes. Or I take it out and it runs at once, without. For a while.", [["clean", "Clean it"], ["without", "Take it out. We need it now"]], 45.0, "clean")
			else: put("filter_clean"); never("chokes"); fact("gen", "The generator runs, with a new filter", "olav", "confirmed"); tell("olav", one(["It's running, but it sounded wrong. The filter was almost shut. I've changed it while it ran.", "Good that I came down. Another five minutes and it would have choked."])); win(1.5, "The generator was looked at in time", "machines"); let_go("olav")
		"battery": fact("gen", "The generator's starter battery is flat", "olav", "confirmed"); ask("battery", "olav", "It's only the starter battery, it's flat. I could take the one out of a fire engine. Then that engine stands still until tomorrow.", [["take", "Take it"], ["car", "Take the one out of my car, and hope"], ["no", "Leave the engine alone"]], 50.0, "take")
		"broken": fact("gen", "The generator is broken for tonight", "olav", "confirmed"); tell("olav", one(["There's a hole in the side of it that shouldn't be there. Forget it for tonight.", "The shaft's gone. I can write that down for the insurance, that's all I can do."])); let_go("olav")

# ------------------------------------------------------------------ no radar, no radio
func _when_deaf(what: String, arg: Variant) -> void:
	match what:
		"gone_black":
			name_it("The radar is down")
			put("blind"); if bld() != null: bld().break_part("radar_a"); bld().break_part("radar_b")
			fact("what", "Both radar computers are down", "APP", "confirmed"); tell("APP", one(["Now it's black. I've got %d of them in my head and nowhere else." % int(val("planes")), "Gone. I know where they were a minute ago. That's all I know."]), "desk"); danger(2)
		"radio_gone":
			if on("solved"): return
			name_it("No radar and no radio"); put("deaf"); if bld() != null: bld().break_part("radio_main")
			fact("radio", "The main radios are silent too", "TWR", "confirmed"); tell("TWR", one(["Now the radio's gone as well. I press the button and nothing happens.", "They can't hear us any more. This can't be two different things."]), "desk"); danger(3)
		"racks": _racks()
		"papers": put("paper"); fact("paper", "All of them are on paper: where, how high, how much fuel", "APP", "confirmed"); tell("APP", "I've got %d strips of paper in front of me. As long as nobody opens a window." % int(val("planes")))
		"old_back": _solved(one(["The old version's running. The picture's back. I'm not touching anything ever again.", "It's back. Somebody will hear from me about last night."]), "bea")
		"sheeted":
			put("sheet"); fact("water", "The water is shut off, and there is a sheet over the racks", "olav", "confirmed"); tell("olav", "The pipe's shut. It was the one from the kitchen upstairs. Everything's under a sheet now."); if on("why_known"): later(span(150.0, 240.0), "dried")
			else: later(span(200.0, 300.0), "dried")
		"dried": if not on("solved"): _solved("I've dried them with a hair dryer. Don't laugh. Both of them are running.", "bea")
		"other_way": _solved(one(["I've switched it over to the other cable. Have you got a picture?", "Second cable's on. Tell me that you can see something."]), "electric")
		"rebooted":
			if on("solved"): return
			if str(val("why")) == "update" and on("updated_off"): return
			match str(val("why")):
				"update": put("blink"); fact("try", "They ran for two minutes and stopped again", "bea", "confirmed"); tell("bea", one(["They're up. No. No, they're down again. It's not the machines, it's what's on them.", "It ran for a minute and a half, then it fell over at the same place."])); put("why_known"); fact("why", "Last night's new version falls over", "bea")
				"drip": cost(1.5, "The wet computers were started again", "machines"); tell("bea", "There was a flash. One of them was wet inside. Now I'll look first and press later."); put("burnt_one"); if not on("why_known"): put("why_known"); fact("why", "Water drips into the racks", "bea", "confirmed")
				_: fact("try", "They run, but there is nothing to show", "bea", "confirmed"); tell("bea", "They're both up and happy. They just don't get anything. It's the line to the radar."); put("why_known"); fact("why", "Nothing comes from the radar mast", "bea")
		"own_end": if not on("solved"): _solved("I've got it. I took both machines apart and put them together again. Please don't ask.", "bea")
		"call:company": put("company"); win(1.0, "The planes got a message by another way"); fact("company", "The airlines have written to their planes: call Bay Center", "airline", "confirmed"); tell("airline", "I've written to every one of ours: call Bay Center. Two have answered already.")
		"silent_one":
			if on("solved") or str(val("sky")) == "center" and rnd(0.5): return
			var car: bool = here("ops1") or here("electric"); ask("silent", "TWR", one(["There's one on final, with lights on, and I can't talk to him. He'll do what's in his book: he'll land. Do we let him?", "I can see one coming in. He doesn't know that we can't hear him. What do I do?"]), [["green", "Give him a green light"], ["red", "Give him a red light. He goes round"], ["none", "Leave him alone. Just keep the runway free"]], 40.0, "none", "desk"); put("car_out", car)
func _racks() -> void:
	put("why_known"); match str(val("why")):
		"update": fact("why", "Last night's new version falls over", "bea"); tell("bea", "Both of them stopped at the same second, at the same line. There was a new version last night. I don't believe in chance."); if not on("solved"): later(20.0, "ask_restart")
		"drip": fact("why", "Water drips into the racks", "bea", "confirmed"); tell("bea", "There's water dripping out of the ceiling. Right into both of them. Who has a kitchen above a server hall?")
		_: fact("why", "Nothing comes from the radar mast", "bea"); tell("bea", "The machines are fine. There's nothing coming in. Somebody's cut the cable to the mast, or bitten it.")
func common(what: String, arg: Variant) -> bool:
	if what == "ask_restart":
		ask("boot", "bea", "I can start both at once, then you have nothing at all for two minutes. Or one after the other, that's five minutes, and you keep the frozen picture so long.", [["both", "Both at once"], ["one", "One after the other"], ["old", "Neither. Go back to the old version first"]], 60.0, "both"); return true
	return super(what, arg)

func answered(q: String, o: String, by: String) -> void:
	match q:
		"filter":
			if o == "clean": go("olav", scene(), "cleans the filter", "gen_ok", span(210.0, 280.0)); note("olav", "Five minutes. Give me five minutes.")
			else:
				go("olav", scene(), "takes the filter out", "gen_ok", 40.0); if rnd(0.6): later(span(280.0, 460.0), "seized")
				note("olav", "It's your generator.")
		"battery":
			if o == "take" and b.ops.engines() > 0: put("engine_dead"); if b.w.f != null: b.w.f.trucks[2].state = "refill"; b.w.f.trucks[2].t = 1500.0
			if o == "take": go("olav", scene(), "puts another battery in", "gen_ok", span(130.0, 180.0)); note("olav", "The chief will kill me. I'm on my way."); like("fire", -2.0)
			elif o == "car":
				if rnd(0.45): go("olav", scene(), "tries your car's battery", "gen_ok", span(150.0, 200.0))
				else: later(170.0, "car_no"); note("olav", "What do you drive? Never mind. I'm trying.")
			else: note("olav", "Then we need something else that makes light."); let_go("olav")
		"marten":
			if o == "test": go("electric", scene(), "tests the transformer", "marten_ok", span(330.0, 450.0)); note("electric", "Ten minutes. Then it's certain.")
			else: later(15.0, "marten_on"); note("electric", "Stand back, everybody.")
		"first":
			match o:
				"them":
					win(2.0, "The hospital got its electricity before us", "people"); like("press", 5.0); for x: Dictionary in d.due: if x.what == "town_back": x.t += 420.0
					later(span(240.0, 330.0), "on_it")
					note("townpower", "They'll be glad to hear that. You'll have to wait another seven minutes, then.")
				"us":
					for x: Dictionary in d.due: if x.what == "town_back": x.t = minf(x.t, b.time + 60.0)
					note("townpower", "All right. You first."); if rnd(0.45): later(span(150.0, 280.0), "hosp_dark")
				_: note("townpower", "I'll ask them."); for x: Dictionary in d.due: if x.what == "town_back": x.t += 200.0
		"security":
			match o:
				"stop": put("sec_stop"); cost(1.2, "Nobody got through security", "on_time")
				"hand": cost(0.5, "People were searched by hand", "on_time"); note("ramp", "It takes for ever, but they're patient. It's dark, they think it's an adventure.")
				_:
					put("sec_open"); if rnd(0.45): later(span(200.0, 420.0), "searched")
					note("ramp", "If you say so.")
		"diesel":
			match o:
				"truck": later(span(300.0, 420.0), "filled"); note("liaison", "I'm ringing them. They want to know who pays."); cost(0.3, "Diesel was brought at night prices", "machines")
				"snow":
					if busy("snow") == "": go("snow", scene(), "carries diesel to the generator", "filled", span(120.0, 180.0))
					else: later(300.0, "filled")
					note("snow", "Out of my ploughs? You'll want them back full.")
				_: put("hopes"); if float(val("back")) - since_phase() > 420.0 or rnd(0.35): later(span(420.0, 620.0), "dry_tank")
		"cold":
			match o:
				"truck": win(1.0, "The medicine stayed cold", "people"); note("ramp", "The fish man's lending us his. It'll smell a bit.")
				"send": cost(0.3, "The hospital had to fetch its medicine", "people"); note("ramp", "They're sending a car. They weren't pleased, but they're coming.")
				_: note("ramp", "All right, I've put tape across the door."); if rnd(0.55): later(span(240.0, 420.0), "spoilt")
		"sky":
			match o:
				"on": if on("blind") or on("deaf"): cost(1.5, "Planes were taken in blind"); if rnd(0.4): b.incidents.later("close_call", span(60.0, 160.0), [i.id], {"desk": "APP", "person": b.staff.seat.get("APP", "")})
				"few": put("sky", "few"); d.used.few = b.time; b.w.stop_until = maxf(b.w.stop_until, Sim.time + 420.0); note("APP", "The two who are short first. The others stay up.")
				_: _hand_over()
		"boot":
			match o:
				"both": later(130.0, "rebooted"); note("bea", "Two minutes. Now.")
				"one": later(300.0, "rebooted"); note("bea", "Slowly, then.")
				_: if can("old") == "": order("old", true, by)
		"silent":
			match o:
				"green":
					if on("car_out") and not on("said_clear"): cost(2.5, "A plane landed while a car was near the runway"); tell("ops1" if here("ops1") else "TWR", "Something very large has just gone past me!" if here("ops1") else "He's down. That was close to the car out there.")
					else: win(1.5, "A plane without radio was brought down with light"); tell("TWR", "He's blinking his lights. He's understood. He's down.")
				"red":
					if rnd(0.5): tell("TWR", "He's going round. And there he comes again. He's low on fuel, I bet."); cost(0.6, "A plane without radio was sent round")
					else: tell("TWR", "He hasn't seen it, or he doesn't want to. He's landing. The runway's free, thank God.")
				_: tell("TWR", "He's landed. All by himself. I've never been so quiet.")
		_: super(q, o, by)
func _hand_over() -> void:
	if str(val("sky")) != "ready": cost(1.2, "Center got our planes without a warning")
	_given("APP"); note("APP", "They're all with Center now.")

func look(id: String) -> String:
	var up := not on("solved"); var p := power(); var sky := str(val("sky"))
	match id:
		"town": return "" if p and up and not calling(id) else "-"
		"gen": return "" if p and up and not carried() and not d.people.has("olav") and str(val("gen")) != "" and not is_sure("gen_done") and not (str(val("gen")) == "broken" and is_sure("gen") and used("gen")) or p and up and on("carried") and str(val("gen")) == "filter" and not on("filter_clean") and not d.people.has("olav") else "-"
		"shed": return "" if p and up and not on("old_runs") and not d.people.has("bea") and since_phase() > 20.0 else "-"
		"trafo": return "" if p and up and not is_sure("own") else "-"
		"save": return "" if p and up and not on("saving") and not carried() else "-"
		"station": return "" if p and up and not carried() and not waits_for("station_there") and since_phase() > 60.0 else "-"
		"lift": return "" if p and on("lift") and not on("lift_out") and up and not waits_for("lift_out") else "-"
		"hall": return "" if p and up and not on("hall_ok") else "-"
		"lamps": return "" if p and up and on("black") else "-"
		"racks": return "" if not p and up and on("blind") and not on("why_known") and not d.people.has("bea") else "-"
		"paper", "apart": return "" if not p and up else "-"
		"gun": return "" if up and (on("deaf") or on("m5") or on("dead")) and not on("gun") else "-"
		"company": return "" if up and (on("deaf") or on("dead")) and not on("company") and not calling(id) else "-"
		"old": return "" if not p and up and on("why_known") and str(val("why")) == "update" and not d.people.has("bea") else "-"
		"sheet": return "" if not p and up and on("why_known") and str(val("why")) == "drip" else "-"
		"other": return "" if not p and up and on("why_known") and str(val("why")) == "fibre" else "-"
		"restart": return "" if not p and up and on("blind") and not waits_for("rebooted") and not open_ask("boot") and not on("sheet") else "-"
		"radios": return "" if up and not on("handheld") and not used("radios2") and b.staff.p.samuel.desk == "" else "-"
		"radios2": return "" if up and not on("handheld") and not used("radios") and b.staff.p.samuel.desk != "" else "-"
		"tell_center": return "" if up and sky in ["ours", "few"] and not calling("center") else "-"
		"few": return "" if up and sky in ["ours", "ready"] and not open_ask("sky") else "-"
		"give": return "" if up and sky != "center" and not open_ask("sky") and since_phase() > 40.0 else "-"
		"slowly", "at_once": return "" if on("solved") and not on("tidy") and not waits_for("tidied") and not waits_for("bang") and (p or id == "slowly" and since("solved") > 25.0) else "-"
		"test": return "" if on("solved") and not p and not on("tested") and not waits_for("tested") else "-"
		"back": return "" if on("solved") and sky == "center" and not waits_for("sky_back") else "-"
		"again": return "" if on("solved") and p and (on("hall_ok") or on("sec_stop")) else "-"
	return super(id)
func alone_ok(id: String) -> bool: return super(id) and not (id == "back" and not power() and not on("tested")) and not (id == "gen" and here("olav"))
func doubt(id: String) -> String:
	match id:
		"at_once": return "Everything at the same moment? Last time that took the big switch out. Really?"
		"back": if not power() and not on("tested"): return "I've got a picture, but nobody's checked it. Do I take them back anyway?"
		"give": if str(val("sky")) == "ours": return "Nobody's told Center anything yet. Shall I throw them all over at once?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"town": phone("town", span(40.0, 80.0)); return "I've got a recorded voice. I'm number four in the queue. Wait. I know somebody there."
		"gen":
			go("olav", scene(), "looks at the generator", "at_gen", 25.0); var x: Dictionary = b.staff.p.olav; x.left_s = maxf(x.left_s, 105.0); x.way_s = maxf(x.way_s, x.left_s); return "%s. %s." % ["Eleven floors down, and no lift" if by != "team" else "On the stairs", BossBrain.up(BossBrain.span(x.left_s + 25.0))]
		"shed": return "The one with the crank? All right. %s." % BossBrain.up(BossBrain.span(go("bea", "level:B", "starts the old generator", "old_runs", span(110.0, 170.0)) + 140.0))
		"trafo": go("electric", scene(), "looks at the transformer", "trafo_seen", 40.0); return "I'm going to look at it."
		"save": put("saving"); b.w.save_power(true); win(0.5, "The batteries lasted longer", "machines"); return "Heating, kettle, office lights, all off. That gives us a few minutes more."
		"station": later(span(330.0, 440.0), "station_there"); cost(0.4, "A crew carried a generator", "safety"); return "It's on a trailer. My people pull it over. Seven minutes, and that crew isn't at the station so long."
		"lift": later(span(150.0, 220.0), "lift_out"); return "Two of mine are on the stairs with a crowbar."
		"hall": put("hall_ok"); win(0.8, "Nobody fell in the dark hall", "people"); return "We've got eleven torches and a lot of phones. The doors are open."
		"lamps": go("ops1", "runway:" + b.w.pair_of(b.w.landing()), "puts battery lamps along the runway", "lamps", span(230.0, 320.0)); return "Sixty lamps, thirty on each side. It takes me five or six minutes."
		"racks": go("bea", scene(), "looks at the racks", "racks", 20.0); return "I'm on the stairs."
		"paper": later(span(40.0, 60.0), "papers"); return "I'm writing. Don't talk to me."
		"apart": put("apart"); win(1.0, "They were kept far apart"); return "Ten miles and a thousand feet between each of them. It'll be a long queue."
		"gun": put("gun"); return "Green light, red light. I learned that thirty years ago."
		"company": phone("company", span(40.0, 70.0)); return "Every airline can write to its planes. I'm asking them."
		"old": go("bea", scene(), "puts the old version back", "old_back", span(190.0, 260.0)); return "Four minutes, if nobody talks to me."
		"sheet": go("olav", scene(), "shuts the water", "sheeted", span(60.0, 100.0)); return "Coming. I've got a sheet from the workshop."
		"other": return "It's out at the mast. %s." % BossBrain.up(BossBrain.span(go("electric", "field", "switches to the other cable", "other_way", span(100.0, 150.0)) + 120.0))
		"restart": later(130.0, "rebooted"); return "Both off, both on. Two minutes."
		"radios", "radios2": var w := "samuel" if id == "radios" else "jonas"; go(w, "level:11", "fetches the handheld radios", "handheld", span(25.0, 45.0)); return "They're one floor down, next to the printer paper."
		"tell_center": phone("center", 45.0); put("center_told"); return "I'm telling them."
		"few": put("sky", "few"); b.w.stop_until = maxf(b.w.stop_until, Sim.time + 420.0); return "Two of them are short. They come first. The others go round."
		"give": _hand_over(); return ""
		"slowly":
			later(span(120.0, 170.0), "tidied"); if on("saving"): b.w.save_power(false); put("saving", false)
			return "One after the other. Heating last." if power() else one(["It's coming up. Two or three minutes.", "I'm pressing the button, and I'm not taking my eyes off it."])
		"at_once":
			if on("saving"): b.w.save_power(false); put("saving", false)
			if rnd(0.6): later(12.0, "bang")
			else: later(20.0, "tidied")
			return "Everything. Now."
		"test": later(span(40.0, 70.0), "tested"); return "I'm asking the next one."
		"back": later(span(50.0, 90.0), "sky_back"); return "I'm asking for them, one by one."
		"again": return "The belts are running. Four hundred people are looking for the end of their queue."
	return super(id, by)
func leave() -> void:
	if bld() != null:
		if power(): bld().restore_mains("town"); bld().fix_part("gen_start"); bld().set_gen2_mode("OFF")
		else: for s: String in ["radar_a", "radar_b", "radio_main"]: bld().fix_part(s)
	if on("saving"): b.w.save_power(false)
	if on("black") and b.w.f != null: for k: String in ["feed_north", "feed_south"]: b.w.f.fix_part(k)
	b.w.stop_until = 0.0; super()
func sees() -> String:
	if here("olav") and power(): return "I'm standing in front of it with a torch in my mouth." if not on("solved") else "It's quiet down here."
	if here("bea") and not power(): return "Red lamps, both of them." if not on("solved") else "All green."
	return ""
func wise() -> Array:
	if power(): return ["town", "gen", "save", "hall", "tell_center", "lift", "trafo", "radios", "radios2", "shed", "lamps", "station", "few", "gun"] + (["give"] if on("m5") else []) + ["slowly", "back", "again", "go", "dep", "hands", "debrief", "over"]
	return ["paper", "racks", "apart", "radios", "radios2", "tell_center", "old", "sheet", "other", "give" if str(val("sky")) == "ready" else "gun", "gun", "company", "test", "slowly", "back", "dep", "go", "hands", "debrief", "over"]
func best(q: String) -> String: return {"filter": "clean" if minutes() > 8.0 else "without", "battery": "take", "marten": "test", "first": "them" if carried() else "who", "security": "hand", "diesel": "snow", "cold": "truck", "sky": "give" if on("blind") else "few", "boot": "old", "silent": "green"}.get(q, super(q))
func press_seen() -> String: return "a dark airport" if power() else "planes going round and round over the town"
func press_true() -> String: return ("We've got no electricity, and the generator is running" if carried() else "We've got no electricity, and we're working on it") + ". " + more_later() if power() else "Our radar has failed. " + ("Bay Center is helping us, and the planes are far apart" if str(val("sky")) in ["ready", "center"] else "The planes are far apart, and nobody new comes in")
func press_guess() -> Array: return ["an airport in the dark", "somebody who has broken into our computers"]
func ending() -> String:
	var t: String = {"digger": "A digger had cut the cable.", "town": "The whole town had been dark.", "marten": "It was a marten.", "burnt": "It was a marten, and then the transformer burned.", "water": "Water had got into the transformer room.", "update": "It was last night's new version.", "drip": "It was water from the kitchen upstairs.", "fibre": "Somebody had cut the cable to the radar."}[str(val("why"))]
	return t + (" For a while nobody talked to the planes." if on("silence") else (" Bay Center had our planes for %s." % BossBrain.span(since("given")) if d.times.has("given") else " We kept our planes the whole time."))
func lessons() -> Array:
	var l := super()
	if power() and str(val("gen")) != "broken": l.append(["generator", "olav", "I haven't started that generator since spring. From now on it runs for ten minutes, every Monday."])
	if on("hopes"): l.append(["diesel", "olav", "That tank was full the last time somebody looked. That was a year ago. Now I look every Friday."])
	if on("silence"): l.append(["radios", "samuel", "The handheld radios are in a drawer next to the printer paper. Now they stand on the desk, charged."])
	if not power() and str(val("why")) == "update": l.append(["update", "bea", "No new versions on both computers in the same night. One, then a week, then the other."])
	return l
