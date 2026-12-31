extends BossOpAround
## Something burns in our own house. Nobody knows on which floor, the desks are above it, and there are planes in the air. Who goes and looks, who stays, when do we give the sky to Bay Center, and where do we work afterwards.
##   zone  where it burns (one of systems/machines/fire_site.gd, or "kitchen")     fire 0..1     haze 0..1 the smoke up here
##   sky   "ours" "ready" (Center waits for the word) "center" "spare" (from the spare room at the fire station)

const ZONE := {"equipment": ["the equipment room, right under us", "level:11", 0.0021, 0.0021], "battery": ["the battery room", "level:10", 0.0016, 0.0010], "workshop": ["the workshop", "workshop", 0.0018, 0.0005], "plant": ["the plant hall", "level:B", 0.0017, 0.0006], "kitchen": ["the kitchen", "break", 0.0006, 0.0009], "duct": ["the air duct above the kitchen", "break", 0.0019, 0.0015]}
const WHY := {"equipment": "a bundle of cables", "battery": "a battery that got hot", "workshop": "the charger for the drill", "plant": "an oily rag on the generator's exhaust", "kitchen": "a tea towel on the stove", "duct": "a tea towel on the stove, and twenty years of fat in the duct above it"}
const SAY := {
	"nose": ["olav", "Go down and find out where it comes from. Don't open a hot door", 95.0, "I'm going to have a look myself.", "olav"], "panel": ["bea", "What does the fire panel say?"], "ask_all": ["liaison", "Ring every floor. Who smells it, and who's missing?"],
	"engine": ["chief", "One engine to the tower", 170.0, "I can see smoke at your building from here. We're coming over."], "engines": ["chief", "Everything you have to the tower. It's burning here"], "city": ["liaison", "Call the city's fire crew"], "gate": ["guard", "Go to the west gate and lead the city in", 0.0, "", "guard"],
	"fans": ["bea", "Stop the fans. They blow it up here"], "power": ["olav", "Switch off the electricity on that floor"],
	"tell_center": ["APP", "Tell Bay Center to get ready to take our planes"], "give": ["APP", "Bay Center takes them all, now"], "fewer": ["liaison", "Delivery and Ground go down. Tower and Approach stay"], "out": ["liaison", "Everybody out. Down the stairs, not the lift"],
	"spare": ["samuel", "Drive to the spare room at the fire station and switch it on", 0.0, "", "samuel"], "spare2": ["jonas", "Drive to the spare room at the fire station and switch it on", 0.0, "", "jonas"], "spare_on": ["TWR", "Work from the spare room. Ten landings an hour, not more"],
	"air": ["olav", "Open the hatch on the roof and get the smoke out", 190.0, "I'm opening the hatch. Nobody can breathe in here.", "olav"], "test": ["bea", "Try every radio and every screen, one after the other", 210.0, "Before anybody works here again I want to try every radio.", "bea"],
	"up": ["liaison", "Everybody back to the desks", 240.0, "The chief says we may go up again. I'm sending them."], "back": ["APP", "Take the sky back from Bay Center", 260.0, "I'm asking Center to give us our planes back."],
}
func say() -> Dictionary: return SAY
func scene() -> String: return "terminal"
func begin() -> void:
	var r: float = b.rng.randf(); put("zone", "equipment" if r < 0.30 else ("battery" if r < 0.50 else ("workshop" if r < 0.68 else ("plant" if r < 0.85 else "kitchen")))); put("fire", 0.10); put("haze", 0.04); put("sky", "ours"); phase("work"); i.where = "In our tower"; i.place = "level:12"; i.pos = b.place_pos(i.place)
	var w: String = str(one(["elif", "noor", "bea"])); w = w if b.staff.p[w].state != "away" else "liaison"; put("smelt", w)
	tell(w, one(["Can you smell that? Something's burning.", "It smells of burnt plastic on the stairs. Is somebody cooking?", "There's a funny smell in the lift. Sweet, like hot wire."]), "desk"); fact("what", "A smell of burning somewhere in the tower", w)
	later(span(80.0, 130.0), "alarm"); later(span(150.0, 230.0), "haze_ask"); if rnd(0.5): later(span(260.0, 400.0), "press")
func _z() -> Array: return ZONE[str(val("zone"))]
func burns() -> bool: return float(val("fire")) > 0.0
func masks() -> bool: return on("inside")
func second() -> void:
	var f := float(val("fire")); var h := float(val("haze")); var z := _z(); var fire: Variant = b.w.works.fire if b.w.works != null else null
	if f > 0.0:
		var g: float = z[2]; if on("cut"): g *= 0.45
		if masks(): g = -0.0075 * (1.6 if on("water") else 1.0)
		elif on("small"): g *= 0.3
		if str(val("zone")) == "kitchen" and f > 0.4 and not masks(): g = 0.0
		f = clampf(f + g, 0.0, 1.0); if f <= 0.0: _is_out()
		put("fire", f)
	var up: float = float(z[3]) * f * 3.2 * (0.35 if on("fans") else 1.0) - (0.0006 + (0.006 if on("aired") else 0.0) if f <= 0.0 else 0.0); h = clampf(h + up, 0.0, 1.0); put("haze", h)
	if fire != null and not str(val("zone")) in ["kitchen", "duct"] and (f > 0.0 or h > 0.05): fire.smoke[str(val("zone"))] = clampf(f * 1.6, 0.0, 1.0); fire.smoke.cab = clampf(h, 0.0, 0.9)
	danger(3 if h > 0.7 or f > 0.8 else (2 if h > 0.35 or f > 0.45 else (1 if on("sure") else 0)))
	if h > 0.35 and not on("haze1"): put("haze1"); tell("TWR", one(["I can see it now. There's a grey veil under the ceiling.", "My eyes are running. It's coming up through the floor."]), "desk"); fact("haze", "There is smoke in the tower room", "TWR", "confirmed")
	if h > 0.62 and not on("out") and not on("haze2"): put("haze2"); ask("leave", "TWR", one(["I can't read the far screens any more. Do we go or do we stay?", "Everybody's coughing up here. Say something. Do we get out?"]), [["go", "Out, all of you, by the stairs"], ["stay", "Windows open, wet towels, and stay at the radios"], ["two", "Two stay at the radios. The others go"]], 50.0, "go", "desk")
	if h > 0.35 and not on("out") and int(b.time) % 20 == 0: for dk: String in DESKS: var s := desk(dk); if s != "": b.staff.p[s].tired = minf(100.0, b.staff.p[s].tired + 1.2)
	if h > 0.85 and not on("out") and since_phase() > 200.0: put("fled"); tell("TWR", "That's it. We can't breathe. We're going.", "desk"); _leave()
	if on("out") and str(val("sky")) == "ours" and not on("silence"): put("silence"); cost(6.0, "The planes heard nobody any more"); fact("sky", "Nobody talks to the planes", "center", "confirmed"); later(150.0, "center_takes"); tell("center", "Bay Center. Halden, nobody's answering our planes. What's going on with you? Halden?")
	if d.phase == "clear" and str(val("sky")) in ["ours", "ready"] and not on("out") and on("aired") and i.asks.is_empty():
		if str(val("sky")) == "ready": put("sky", "ours"); note("center", one(["Good, then we keep our coffee break. Call if it starts again.", "Understood, you keep them. Our man goes home again."]))
		phase("after"); danger(0)

func when(what: String, arg: Variant) -> void:
	match what:
		"alarm":
			if burns() and str(val("zone")) != "kitchen": put("sure"); fact("where", "The fire panel shows %s" % _z()[0], "bea"); tell("bea" if b.staff.p.bea.state != "away" else "olav", "The fire panel has just come on. It says %s. Those sensors have been wrong before." % _z()[0])
			elif burns(): tell("liaison", "The fire panel's quiet. But I can smell it too now.")
		"smelt_it": _nose()
		"choke": if burns() and not on("out"): tell("TWR", "It's no use. We're going now.", "desk"); _leave()
		"engine_in": put("inside"); mark("inside"); tell("eye", one(["We're going up with masks on. The stairs are full of smoke.", "Two men are at the door. It's hot.", "We're in. I can't see my own hands."])); fact("crew", "Two firemen with masks are inside", "eye", "confirmed"); if str(val("zone")) in ["equipment", "battery"]: later(12.0, "water_ask")
		"water_ask": if burns(): ask("water", "chief" if d.people.has("chief") else "fire2", "I can put water on it, then it's over quickly, and everything in that room is dead. Or gas bottles, that takes longer. Which?", [["water", "Water. I want it out"], ["gas", "Gas. We need that room"]], 45.0, "water")
		"haze_ask": if burns() and not on("out"): var n: String = desk("DEL") if desk("DEL") != "" else "elif"; ask("afraid", n, one(["I don't like this. I've got a little one at home. Can I go down?", "I can smell it at my desk now. Do we have to sit here?"]), [["yes", "Go. Down the stairs, and call me from outside"], ["no", "Stay with me. We're all right up here for now"]], 70.0, "yes", "desk")
		"lift": ask("lift", "olav", "I want to switch off that floor. But the lift hangs on the same line, and somebody's in it. I can hear knocking.", [["wait", "Get them out first"], ["cut", "Switch it off. The lift can wait"]], 50.0, "wait")
		"lift_out": put("cut"); tell("olav", "She's out, white as a sheet. The power's off on that floor now.")
		"cut": put("cut"); tell("olav", "That floor's dark now. If it was the wiring, it's got nothing to eat any more.")
		"stuck": cost(2.0, "Somebody sat in a dark lift while it burned", "people"); tell("liaison", "It was one of the cleaners in that lift. The firemen got her out. She isn't speaking to anybody.")
		"floors": var m := rnd(0.4); fact("all", "Everybody has answered" if not m else "Nobody has seen the man who repairs the coffee machine", "liaison", "confirmed" if not m else "reported"); tell("liaison", "I've rung every floor. Everybody's there." if not m else "I've rung every floor. One's missing, the man who came for the coffee machine."); if m: later(span(70.0, 130.0), "coffee")
		"coffee": tell("liaison", "Forget the coffee man. He's been sitting in his van for half an hour."); fact("all", "Everybody is accounted for", "liaison", "confirmed")
		"ready": if str(val("sky")) == "ours": put("sky", "ready"); fact("sky", "Bay Center is ready to take our planes", "center", "confirmed"); tell("center", one(["Bay Center. We've got your list, %s planes. Say when." % num(flying_now()), "Bay Center, we've pulled a second man in. We can take them whenever you like."]))
		"center_takes": if str(val("sky")) in ["ours", "ready"]: _given("center"); tell("center", "Bay Center. We've got all of them now. One of them was in your clouds for four minutes without a word from anybody.")
		"spare": put("spare"); tell(str(arg), one(["I'm in the spare room. The radios work, and there's one window with a view of the runway.", "The spare room's running. It's cold in here, and there's a dead plant, but the radios work."])); fact("spare", "The spare room at the fire station is ready", str(arg), "confirmed")
		"aired": put("aired"); tell("olav", "The hatch is open. You can breathe again up there, more or less.")
		"tested": put("tested"); var bad := on("water") or on("gassed") or rnd(0.3); tell("bea", one(["Two radios needed a kick, now everything talks to me.", "One radar screen's dead for good. The rest works."]) if bad else "Everything works. It stinks, but it works."); fact("machines", "Radios and screens have been tried", "bea", "confirmed")
		"up_there": put("out", false); b.desk.use("evacuate", false); tell("TWR", one(["We're back. It smells like a campsite.", "I'm at my desk again. Everything's sticky."]), "desk"); fact("desks", "Everybody is back at the desks", "TWR", "confirmed")
		"sky_back": put("sky", "ours"); b.w.stop_until = 0.0; b.runways.again(); tell("center", "Bay Center. They're yours again. Glad you're back."); fact("sky", "We talk to the planes ourselves again", "APP", "confirmed"); if d.phase == "clear" and not on("out"): phase("after")
		_: super(what, arg)
func _nose() -> void:
	if not burns(): return
	put("sure"); var z := _z(); name_it("Fire in the tower"); fact("where", "It comes from %s" % z[0], "olav", "confirmed")
	if str(val("zone")) == "kitchen": tell("olav", "It's the kitchen. Somebody left a tea towel on the stove."); put("small"); later(5.0, "door"); ask("door", "olav", "It's burning up to the hood now. I've got an extinguisher here. Shall I?", [["in", "Yes. But keep the door behind you"], ["wait", "No. Close the door and wait for the firemen"]], 35.0, "in"); return
	tell("olav", one(["It comes from %s. The door's warm." % z[0], "Found it. There's smoke coming from under the door, that's %s." % z[0]])); ask("door", "olav", one(["Do I open it and have a look?", "I've got an extinguisher in my hand. Do I go in?"]), [["in", "Go in, quickly, and keep low"], ["wait", "Leave it shut and get away from there"]], 40.0, "wait")
func _is_out() -> void:
	put("fire", 0.0); put("fire_out"); d.flags.fire = 0.0; tell("eye" if masks() else "olav", one(["It's out. It was %s." % WHY[str(val("zone"))], "Fire's out. %s, that's all it was." % BossBrain.up(WHY[str(val("zone"))])])); fact("what", "It was %s. The fire is out" % WHY[str(val("zone"))], "eye" if masks() else "olav", "confirmed"); phase("clear")
	var bld: Building = b.w.bld; if bld != null and on("water") and str(val("zone")) == "equipment": bld.break_part("radar_a"); cost(1.5, "Water in the equipment room", "machines"); if rnd(0.4): b.incidents.later("radar_down", span(300.0, 700.0), [i.id])
func _given(to: String) -> void:
	put("sky", "center"); mark("given"); b.w.stop_until = maxf(b.w.stop_until, Sim.time + 1500.0); if not on("silence"): win(1.5, "Bay Center took our planes in time")
	fact("sky", "Bay Center talks to our planes", to, "confirmed"); if not on("no_dep"): b.talk.force.no_takeoff = b.time; b.talk._obey(); put("no_dep")
func _leave() -> void: put("out"); mark("out"); b.desk.use("evacuate", true, true); fact("desks", "Nobody is at the desks", "liaison", "confirmed"); tell("liaison", one(["We're all down. I've counted: everybody's here.", "Everybody's outside. Somebody's brought the guest book, don't ask me why."]) if burns() else "We're all outside.")

func came(u: String) -> void:
	if u in ENGINES:
		if not on("first"): put("first"); tell("eye", one(["We're at your door. Which floor?", "Engine's here. Where does it burn?"])); later(span(55.0, 90.0) if on("sure") else span(100.0, 150.0), "engine_in")
	elif u == "town": note("town", "We're here. That's a tall building you've got.")
func common(what: String, arg: Variant) -> bool:
	if what == "chief": note("chief", "I'm at the tower. I have the scene."); return true
	return super(what, arg)
func answered(q: String, o: String, by: String) -> void:
	match q:
		"door":
			if o == "wait": note("olav", "Shut it stays."); return
			if str(val("zone")) == "kitchen" and rnd(0.55):
				put("zone", "duct"); put("fire", 0.22); put("small", false); tell("olav", "The stove's out. But it's gone up into the hood. The duct's roaring like an oven, and it goes right through the building."); fact("where", "It burns in the air duct above the kitchen", "olav", "confirmed"); fact("what", "A tea towel, and now the duct above it", "olav", "confirmed"); danger(2); return
			var f := float(val("fire")); if f < 0.36 and rnd(0.72) or str(val("zone")) == "kitchen": put("fire", 0.001); put("small"); win(2.0, "Olav put it out with an extinguisher"); put("aired", str(val("zone")) == "kitchen")
			else: d.hurt += 1; cost(3.0, "Olav breathed smoke", "people"); put("fire", minf(1.0, f + 0.10)); put("haze", float(val("haze")) + 0.12); tell("olav", "(coughs) I'm out. I opened the door and it came at me. My eyebrows are gone."); b.staff.p.olav.tired = minf(100.0, b.staff.p.olav.tired + 30.0)
		"afraid":
			var n: String = desk("DEL") if desk("DEL") != "" else "elif"; var x: Dictionary = b.staff.p[n]
			if o == "yes": x.bond = minf(100.0, x.bond + 5.0); b.w.desk_empty("DEL", true); put("del_empty"); cost(0.4, "Nobody at the Delivery desk", "on_time")
			else: x.bond = maxf(0.0, x.bond - 5.0); x.mood = maxf(0.0, x.mood - 8.0); note(n, "All right. I'm staying.")
		"lift":
			if o == "wait": later(span(40.0, 70.0), "lift_out")
			else: put("cut"); later(span(90.0, 160.0), "stuck")
		"water": put("water" if o == "water" else "gassed"); note("eye", "Water it is." if o == "water" else "All right, gas. Give us some minutes.")
		"leave":
			match o:
				"go": _leave()
				"stay": put("stayed"); cost(1.5, "People worked in the smoke", "people"); note("TWR", "We're staying. God help us."); d.flags.haze = float(val("haze")) - 0.06; later(span(120.0, 170.0), "choke")
				_:
					put("two"); for dk: String in ["DEL", "GND"]: b.w.desk_empty(dk, true)
					note("TWR", "Approach and I stay. Everybody else, out.")
		_: super(q, o, by)

func look(id: String) -> String:
	var f := burns(); var sky := str(val("sky")); var u := not on("out")
	match id:
		"nose": return "" if f and not on("sure") or f and not is_sure("where") and not masks() else "-"
		"panel": return "" if f and not on("sure") else "-"
		"ask_all": return "" if f or on("out") else "-"
		"engine": return "" if (f or not on("aired")) and rolling() == 0 else "-"
		"engines": return "" if f and is_sure("where") and rolling() < 3 else "-"
		"city": return "" if f and on("sure") and not mine("town") else "-"
		"fans": return "" if f and not on("fans") else "-"
		"power": return "" if f and is_sure("where") and not on("cut") and not open_ask("lift") and not waits_for("lift_out") and not str(val("zone")) in ["kitchen", "duct"] else "-"
		"tell_center": return "" if sky == "ours" and f and not calling("center") and u else "-"
		"give": return "" if sky in ["ours", "ready"] and (f or on("out")) else "-"
		"fewer": return "" if f and u and not on("two") else "-"
		"out": return "" if u and (f or d.phase == "clear" and not on("aired")) else "-"
		"spare": return "" if (f or on("out")) and not on("spare") and not used("spare2") and b.staff.p.samuel.desk == "" else "-"
		"spare2": return "" if (f or on("out")) and not on("spare") and not used("spare") and b.staff.p.samuel.desk != "" else "-"
		"spare_on": return "" if on("spare") and on("out") and sky != "spare" else "-"
		"air": return "" if not f and not on("aired") else "-"
		"test": return "" if not f and on("aired") and not on("tested") and (str(val("zone")) in ["equipment", "battery"] or on("out")) else "-"
		"up": return "" if on("out") and not f and on("aired") else "-"
		"back": return "" if sky in ["center", "spare"] and not on("out") and not f else "-"
		"see": return "" if out_there() > 0 or d.people.has("olav") else "-"
		"stop_dep", "hold", "go", "dep": return super(id) if f else ("-" if sky != "ours" else super(id))
	return super(id)
func alone_ok(id: String) -> bool: return super(id) and (id != "up" or since("out") > 100.0)
func doubt(id: String) -> String:
	match id:
		"out": if str(val("sky")) in ["ours", "ready"]: return "There are planes up there who talk to us. If we go now, nobody answers them. Go anyway?"
		"back": if not on("tested") and str(val("zone")) in ["equipment", "battery"]: return "Nobody's tried the radios after the fire. Take them back all the same?"
		"give": if str(val("sky")) == "ours": return "Center doesn't know anything yet. If I throw all of them at Center now, it'll be ugly. Do it?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"nose": var s := go("olav", str(_z()[1]), "looks for the smoke", "smelt_it"); return "I'm following my nose. %s." % BossBrain.up(BossBrain.span(s + 40.0))
		"panel": put("sure", str(val("zone")) != "kitchen"); fact("where", "The fire panel shows %s" % _z()[0] if str(val("zone")) != "kitchen" else "The fire panel shows nothing", "bea"); never("alarm"); return "It shows %s." % _z()[0] if str(val("zone")) != "kitchen" else "Nothing. Not one lamp. But it doesn't watch every room."
		"ask_all": later(span(60.0, 90.0), "floors"); return "I'm ringing all of them."
		"engine", "engines":
			var n := 1 if id == "engine" else 3; var l := ENGINES.filter(b.ops.at_home).slice(0, maxi(0, n - rolling())); BossOpWorld.engines(self, n); var s := 0.0; for u: String in l: s = maxf(s, unit(u, "terminal"))
			if not d.people.has("chief") and busy("chief") == "": go("chief", "terminal", "leads at the tower", "chief")
			return "We're coming. %s." % BossBrain.up(BossBrain.span(s)) if not l.is_empty() else "I haven't got an engine that's full. Give me five minutes."
		"city": call_city(["town", "amb2"]); return "They're coming, with a long ladder. Nine minutes."
		"fans":
			put("fans"); if b.w.works != null: b.w.works.fire.set_dampers("SHUT")
			return "Fans are off, flaps are shut. It'll get warm in the server hall."
		"power":
			if b.w.bld != null and b.w.bld.live("lift") and rnd(0.4) and not on("asked:lift"): d.used.erase("power"); later(1.0, "lift"); return "Wait. There's something."
			later(span(20.0, 40.0), "cut"); return "I'm at the board. One moment."
		"tell_center": later(span(80.0, 130.0), "ready"); put("center_told"); return "I'm reading them our list: who's where, how high, how much fuel."
		"give":
			if str(val("sky")) == "ours": cost(2.0, "Center got all our planes without a warning"); later(60.0, "center_takes"); return "They're swearing. But they're taking them, one by one."
			_given("APP"); return "All %s of them are with Center now. It's strange, how quiet it is." % num(flying_now())
		"fewer":
			put("two"); for dk: String in ["DEL", "GND"]: b.w.desk_empty(dk, true)
			cost(0.5, "Two desks were empty", "on_time"); return "They're on the stairs."
		"out": _leave(); return ""
		"spare", "spare2": var w := "samuel" if id == "spare" else "jonas"; var s := go(w, "station", "switches the spare room on", "spare", span(70.0, 110.0)); return "I've got the key. %s." % BossBrain.up(BossBrain.span(s + 90.0))
		"spare_on":
			put("sky", "spare"); for dk: String in DESKS: b.w.desk_empty(dk, false)
			b.w.stop_until = 0.0; b.runways.hold(12); if on("no_dep"): done_base("dep")
			win(1.5, "The airport went on from the spare room", "on_time"); fact("sky", "We work from the spare room, twelve landings an hour", "TWR", "confirmed"); return "It's like the old days. Two radios and a window. Send them, but slowly."
		"air": return "I'm going up on the roof. %s." % BossBrain.up(BossBrain.span(go("olav", "level:12", "airs the tower", "aired", span(80.0, 120.0)) + 90.0))
		"test": return "One after the other, then. %s." % BossBrain.up(BossBrain.span(go("bea", "level:10", "tries the radios", "tested", span(90.0, 130.0)) + 100.0))
		"up": later(span(50.0, 80.0), "up_there"); return "They're coming up. The lift isn't running yet, so it takes a moment."
		"back": later(span(50.0, 90.0), "sky_back"); return "I'm asking them, one at a time."
	return super(id, by)
func leave() -> void:
	b.runways.again()
	if b.desk.evacuated: b.desk.use("evacuate", false)
	for dk: String in DESKS: b.w.desk_empty(dk, false)
	if b.w.works != null: b.w.works.fire.set_dampers("AUTO"); for z: String in b.w.works.fire.smoke: b.w.works.fire.smoke[z] = 0.0
	super()
func sees() -> String:
	if masks(): return "Smoke down to my knees. We're nearly at it." if burns() else "Black walls, wet floor. It's out."
	return "Smoke's coming from under the door. I'm not touching it." if burns() else "It's out. It stinks."
func wise() -> Array: return ["nose", "engine", "panel", "tell_center", "fans", "power", "spare", "spare2", "engines", "city", "gate", "ask_all"] + (["give", "out"] if float(val("haze")) > 0.45 and burns() else []) + ["spare_on", "air", "test", "up", "back", "dep", "go", "debrief", "over"]
func best(q: String) -> String:
	match q:
		"door": return "in" if float(val("fire")) < 0.3 else "wait"
		"afraid": return "yes"
		"lift": return "wait"
		"water": return "water" if float(val("haze")) > 0.4 else "gas"
		"leave": return "go" if str(val("sky")) in ["center", "ready"] else "two"
	return super(q)
func press_seen() -> String: return "smoke coming out of the control tower"
func press_true() -> String: return "There's a small fire in our building. The planes are safe, and nobody is hurt"
func press_guess() -> Array: return ["a burning control tower", "planes without anybody to guide them"]
func ending() -> String:
	var t := "It was %s in %s." % [WHY[str(val("zone"))], str(_z()[0]).trim_suffix(", right under us")]
	if on("silence"): return t + " For some minutes nobody talked to the planes."
	if d.times.has("given"): return t + " Bay Center had our planes for %s." % BossBrain.span(since("given"))
	return t + (" We never left the desks." if not d.times.has("out") else "")
func lessons() -> Array:
	var l := super()
	if on("silence"): l.append(["handover", "ingrid", "We left without giving the planes away. There has to be one sentence for that, and everybody has to know it."])
	elif on("center_told"): l.append(["handover", "ingrid", "The list for Center took me too long. I'll keep one ready from now on."])
	if d.hurt > 0: l.append(["door", "olav", "I should have left that door shut."])
	return l
