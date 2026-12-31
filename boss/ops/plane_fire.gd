extends BossPlaneOp
## An engine that burns or has stopped, or smoke in the cabin. What it really is, only the plane knows (truth): the crew see a lamp, people in the back smell something, from the tower one sees perhaps a trail of smoke.
##   truth   "out" the engine is dead and quiet   "burns" it burns   "oven" something in the galley   "wiring" it gets worse   "battery" somebody's telephone

func mine_too() -> Dictionary: return {
	"runway_end": ["TWR", "Tell them they may stop where they like. We keep the runway for them"],
	"back_up": ["chief", "Look at the engine with the heat camera, from both sides"],
}
func smoke() -> bool: return i.kind == "smoke_cabin"
func begin() -> void:
	var a := plane(); board(a); put("side", BossOpWorld.engine(a)); var r: float = b.rng.randf()
	if smoke(): put("truth", "oven" if r < 0.34 else ("battery" if r < 0.60 else "wiring"))
	else: put("truth", "burns" if a.on_fire or r < 0.45 else "out"); a.on_fire = false; put("bottle", rnd(0.4))
	if smoke(): mayday(&"PAN", one(["{cs}, there is a strange smell in the cabin", "{cs}, our crew report a smell of burning at the back", "{cs}, we have some haze in the galley"]), one(["we'd like to come straight in", "request a short way in, please"])); fact("what", one(["A smell of burning on board", "Something smells in the cabin"]), "captain")
	else: mayday(&"PAN" if rnd(0.5) else &"MAYDAY", one(["{cs}, we have a problem with an engine, stand by", "{cs}, there was a bang on the %s side and it shakes" % val("side"), "{cs}, we have a lamp for the %s engine" % val("side")]), one(["we're coming back", "we want to come back to you"])); fact("what", "Something with the %s engine" % val("side"), "captain")
	tell("APP", one(["{cs} is coming back to us. They're busy up there, I'm not asking them anything yet.", "Listen, {cs} wants to come in now. They didn't say much.", "That's {cs}. I'm turning them in. I don't know more than you do."]) if not smoke() else one(["{cs} has a smell on board. Could be a coffee machine, could be anything.", "{cs} is asking for the short way in. They sounded calm."]), "desk")
	later(span(120.0, 200.0), "more"); later(span(200.0, 300.0), "crew_self")
func flying(a: Aircraft) -> void:
	fact("eta", "Lands on runway %s at about %s" % [BossWorld.rw(lands_on()), clock(b.time + eta())], "APP")
	if not smoke() and val("truth") == "burns" and eta() < 130.0 and not a.on_fire: a.on_fire = true
	if eta() < 100.0 and not on("short"): put("short"); tell("TWR", one(["I can see their lights now.", "They're on final. Everybody's looking out of the window here."]) if b.w.clear() else "They're on final. I can't see them yet.", "desk"); if not smoke() and val("truth") == "burns" and b.w.clear(): fact("fire", "There is smoke behind the %s engine" % val("side"), "TWR"); danger(2)
func seen_from_here() -> String:
	if not smoke() and val("truth") == "burns": fact("fire", "Fire on the %s engine" % val("side"), "TWR"); danger(2); return one(["There's a trail behind the %s engine. That's smoke." % val("side"), "Something's glowing on the %s side. I don't like it." % val("side")])
	if not smoke(): fact("fire", "No smoke to be seen behind the engine", "TWR"); return one(["No smoke. It flies a bit crooked, that's all.", "Looks normal to me. No fire that I can see."])
	return "From out here it looks like any other plane."

func when(what: String, arg: Variant) -> void:
	match what:
		"stand_by": pilot(one(["{cs}, stand by, we're busy", "{cs}, one moment, we're working on it"])); note("APP", "They need their hands now. I'll try again in a minute."); later(span(45.0, 70.0), "crew_says")
		"crew_self": if not on("crew_told"): when("crew_says", "")
		"crew_says":
			if on("crew_told") or on("down"): return
			if rnd(0.25): put("told_pax")
			var n: int = souls() - (int(val("babies")) if rnd(0.6) else 0) - (int(val("crew")) if on("told_pax") else 0); crew_told(n)
			pilot("{cs}, " + ("%d passengers" if on("told_pax") else "%d on board") % n + ", fuel for %s, %s" % ["two hours" if rnd(0.5) else "an hour and a half", one(["we want the fire engines beside the runway", "please have the engines ready", "we may stop on the runway"])])
			fact("wants", "They want the fire engines at the runway", "captain", "confirmed")
		"more": _more()
		"ask_fire": _captain_asks()
		"captain_alone":
			if val("where", "") != "inside" or on("leaving"): return
			if on("burning") or rnd(0.45): pilot(one(["{cs}, nobody answers us. We're evacuating, we're evacuating", "{cs}, we're getting everybody out now"])); evac(true)
			else: when("stairs", "")
		"stairs":
			if on("leaving") or val("where", "") != "inside": return
			pilot(one(["{cs}, there's no fire. We want to leave by the stairs", "{cs}, everybody stays in their seats for now. We need stairs and buses"])); evac(false)
			if not mine("bus1") and not mine("bus2"): tell("eye", "They want stairs and buses. I've got neither here.")
		"camera": _camera()
		"again_burns":
			put("burning"); put("burn", 0.18); var a := plane(); if a != null: a.on_fire = true
			tell("eye", one(["It's burning again! Everybody back.", "There's smoke again. We're going back in with foam."])); fact("fire", "It burns again", "eye", "confirmed"); danger(2); if val("where", "") == "inside": evac(true)
		_: super(what, arg)
func _more() -> void:
	if on("down"): return
	match str(val("truth")):
		"burns":
			if on("bottle"): put("truth", "out"); pilot(one(["{cs}, the fire lamp is out, we used the bottle", "{cs}, the engine is off and the lamp has gone out"])); fact("fire", "The fire lamp has gone out", "captain"); danger(1)
			else: pilot(one(["MAYDAY, {cs}, engine fire, the lamp stays on", "{cs}, that's an engine fire, both bottles are used, the lamp is still red"]), &"MAYDAY"); fact("fire", "Engine fire, the lamp stays red", "captain"); danger(2)
		"out": pilot(one(["{cs}, the engine is off, she flies well on the other one", "{cs}, one engine shut down, no fire"])); fact("fire", "The engine is off. No fire, they say", "captain"); danger(1)
		"oven": pilot(one(["{cs}, the smell is getting less, they've switched off an oven", "{cs}, it seems to be the oven in the galley, it's off now"])); fact("fire", "Probably an oven in the galley, switched off", "captain")
		"battery": pilot(one(["{cs}, it's a passenger's phone, it was burning, it's in a bucket of water now", "{cs}, somebody's battery has caught fire, the crew have put it out"])); fact("fire", "A telephone burned in row %d, it's out" % b.rng.randi_range(8, 29), "captain"); danger(1); if rnd(0.4): put("truth", "battery_again")
		"wiring": pilot(one(["MAYDAY, {cs}, the smoke is getting thicker, we have our masks on", "{cs}, there's smoke in the cockpit now, we need the ground quickly"]), &"MAYDAY"); fact("fire", "The smoke gets thicker, nobody knows from where", "captain"); danger(2)

func landed(a: Aircraft) -> void:
	put("brakes", rnd(0.5)); put("cool", span(330.0, 520.0)); put("parts", not smoke() and rnd(0.4)); var t := str(val("truth"))
	match t:
		"burns", "wiring", "battery_again":
			put("burning"); put("burn", 0.22 if t == "burns" else 0.12); a.on_fire = t == "burns"
			pilot(one(["{cs}, we're stopping here", "{cs}, stopping on the runway"])); stays("{cs} stands on it"); later(span(14.0, 24.0), "ask_fire")
		"out":
			if rnd(0.62) or on("invited"): pilot(one(["{cs}, we're stopping here, please have a look at the engine", "{cs}, we'd rather stop here and let somebody look at it"])); stays("{cs} stands on it"); later(span(14.0, 24.0), "ask_fire")
			else: _clears()
		_:
			if rnd(0.25): pilot("{cs}, the smell is back, we're stopping here"); stays("{cs} stands on it"); later(span(14.0, 24.0), "ask_fire")
			else: _clears()
func _clears() -> void: pilot(one(["{cs}, we're rolling off the runway, please have somebody look at us", "{cs}, we can take the next exit, then we'd like the engines round us"])); aside(span(70.0, 100.0))
func stopped() -> void:
	fact("where", "It stands on runway %s" % rwy(), "TWR", "confirmed"); tell("TWR", one(["They've stopped on the runway. It's closed.", "They're standing. Nothing else lands there."]), "desk")
	later(span(150.0, 300.0), "press"); later(span(90.0, 200.0), "big"); later(span(330.0, 420.0), "thirsty"); if rnd(0.6): later(span(200.0, 380.0), "shaken", one(["APP", "TWR"]))
	later(span(260.0, 400.0), "relatives")
## The question every captain asks who cannot see his own engine
func _captain_asks() -> void:
	if val("where", "") != "inside" or on("leaving"): return
	var o := [["yes", "Yes, there is fire. Get them out"], ["no", "I can't see any fire. Stay on board for now"], ["chief", "The fire chief is beside you. Ask him, not me"]]
	ask("fire", "captain", one(["We've still got a lamp here. Can you see fire from the tower?", "Tower, what do we look like from outside? Is anything burning?"]) if not smoke() else one(["We've got smoke in here and I can't tell where it's from. Do you see anything from outside?", "Tower, it's getting hard to breathe in the back. Do you see fire anywhere?"]), o, 42.0, "none")
func answered(q: String, o: String, by: String) -> void:
	if q != "fire": super(q, o, by); return
	var burns := on("burning"); var near := here("chief") or out_there() > 0
	match o:
		"yes":
			pilot("{cs}, evacuating, evacuating"); evac(true); if not burns: put("needless"); later(80.0, "camera")
		"no":
			pilot("{cs}, thank you, we stay on board"); put("told_no"); if burns: danger(3)
			later(span(35.0, 60.0), "captain_alone" if burns else "stairs")
		"chief":
			if near and burns: tell("eye", "Captain, fire on your %s side. Out on the other side, now." % val("side", "left") if not smoke() else "Captain, there's smoke coming from under the floor. Get them out."); fact("fire", "Fire on the %s side" % val("side", "left") if not smoke() else "Smoke from under the floor", "eye", "confirmed"); evac(true)
			elif near: tell("eye", "Captain, I'm looking at it right now. Nothing's burning. Stay where you are, take the stairs."); fact("fire", "Nothing burns", "eye", "confirmed"); later(20.0, "stairs")
			else: pilot("{cs}, there's nobody beside us"); put("told_no"); later(span(18.0, 30.0), "captain_alone")
		_: note("captain", "(no answer from the tower)"); cost(1.5, "The captain asked for help and got no answer"); later(6.0, "captain_alone")
func sized() -> void:
	if not on("down") or on("sized"): return
	put("sized"); if on("burning"): fact("fire", "Fire on the %s engine" % val("side", "left") if not smoke() else "Smoke comes out of the doors", "eye", "confirmed")
	elif not on("aside"): later(span(20.0, 40.0), "camera")
func _camera() -> void:
	if on("burning") or on("cam") or not on("stands"): return
	put("cam"); if not smoke() and rnd(0.22) and not on("foamed"): when("again_burns", ""); return
	fact("fire", "Nothing burns", "eye", "confirmed"); tell("eye", one(["Heat camera says it's cooling down. No fire.", "There's a lot of oil under it, but no fire."]) if not smoke() else one(["We've been through with the camera. It's a burnt cable behind a wall. It's cold now.", "No fire inside. It stinks, that's all."])); danger(0 if val("where", "") != "inside" else 1); if on("brakes"): tell("eye", "The brakes are very hot. Nobody goes near those wheels for a while."); fact("hot", "The brakes are very hot", "eye", "confirmed")

func look(id: String) -> String:
	match id:
		"runway_end": return "" if d.phase == "coming" and on("crew_told") and not on("invited") else "-"
		"back_up": return "" if on("stands") and out_there() > 0 and not on("burning") and not on("cam") else "-"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"runway_end": put("invited"); pilot("{cs}, thank you, that helps"); return "I've told them."
		"back_up": later(span(20.0, 35.0), "camera"); return "Two minutes."
	return super(id, by)
func sees() -> String:
	if on("aside"): return "It's standing on the taxiway, engines round it. Nobody's getting out."
	var w := str(val("where", "")); var t := ""
	if on("burning"): t = "It's burning on the %s side." % val("side", "left") if not smoke() else "Smoke's coming out of the doors."
	elif on("foamed"): t = "No more fire. There's foam everywhere."
	else: t = "No fire that I can see."
	return t + {"inside": " They're all still on board.", "grass": " About %d people on the grass." % int(roundf(souls() / 10.0) * 10.0), "bus": " They're getting into the buses.", "room": " There's nobody left here but us.", "gone": ""}.get(w, "")
func best(q: String) -> String:
	if q == "fire": return "chief" if here("chief") or out_there() > 0 else ("yes" if is_sure("fire") or i.stage >= 2 else "no")
	return super(q)
func press_seen() -> String: return "a plane with fire engines all round it"
