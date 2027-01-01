extends BossPlaneOp
## A plane slides off a wet runway. First nobody knows where it stands: it is raining, and it does not answer. Then the ground is soft, the engines sink in, and there is a long way to walk for people without shoes.
##   side    "left" "right"      near   the exit it stands beside      how  "side" beside the runway, "end" beyond the end of it

const EXITS := ["the second exit", "the third exit", "the last exit", "the fire station's road"]
func mine_too() -> Dictionary: return {
	"warn": ["TWR", "Tell the next one how wet it is, and that it may go round"], "camera": ["ops1", "Drive to the edge of the runway and tell me where it is", 0.0, "", "ops1"], "call_it": ["TWR", "Keep calling them, on both frequencies"],
	"mats": ["snow", "Bring the steel boards. The engines sink in", 230.0, "Those engines are stuck in the mud. I'm bringing the boards.", "snow"], "lamps": ["electric", "Repair the lamps at the edge", 190.0, "It's knocked over four of my lamps. I'll put new ones in.", "electric"],
	"boards": ["tug", "Unload it, lay boards, and pull it out slowly", 210.0, "I'm laying boards and pulling it out slowly. It'll take a while.", "tug"], "ropes": ["tug", "Two ropes round the legs, and pull it out backwards", 0.0, "", "tug"],
}
func begin() -> void:
	var a := plane(); board(a); put("side", one(["left", "right"])); put("near", one(EXITS)); put("how", str(i.ref.get("how", "end" if rnd(0.3) else "side"))); put("parts", true); put("mute", span(35.0, 75.0)); put("where", "inside"); phase("signs"); i.ref.pair = lands_on()
	var w := wet(); tell("TWR", one(["The last one says the runway's like glass where the puddles are.", "Braking's getting worse. %s is next." % a.callsign, "There's water standing on %s. The next one's %s." % [rwy(), a.callsign]]) if w else one(["%s is a bit fast, isn't it?" % a.callsign, "%s is coming in with the wind behind it." % a.callsign]), "desk")
	fact("wet", "Water is standing on runway %s" % rwy() if w else "The runway is slippery in places", "TWR")
	if a.on_ground: later(2.0, "off")
func _air() -> void:
	var a := plane(); if a == null: never("off"); super(); return      # it has gone somewhere else
	i.pos = a.pos; i._eta = eta()
	if on("round"): if a.phase == P.GO_AROUND or since("round") > 60.0: _went_round()
	if a.on_ground and not waits_for("off") and not on("down"):
		put("rolling"); later(4.0 if b.with_cars else 1.0, "off"); if b.with_cars: BossOpWorld.slide(self, a, str(val("side")), str(val("how")))
	elif since_phase() > 1200.0 and not on("down") and not waits_for("off"): put("never"); note("TWR", "{cs} hasn't come in at all. The worst of the water has run off by now."); _nothing()      # the radio is out, or nobody lands
	elif since_phase() > 420.0 and not on("down") and not waits_for("off"): BossOpWorld.up(a, false)
func _nothing() -> void:
	put("down"); put("alder"); put("saved"); put("answered"); put("sized"); d.due = []; phase("after"); if plane() != null: BossOpWorld.well(plane())
func _went_round() -> void:
	_nothing()
	tell("TWR", one(["It went round and landed on the other side, nice and slow. I don't want to think about it.", "He's down on the second try, with the runway half dry. That was a good call."])); win(2.0, "{cs} went round in time"); fact("eta", "It went round, and landed slowly the second time", "TWR", "confirmed")

func when(what: String, arg: Variant) -> void:
	match what:
		"off": if not on("down") and plane() != null: _off()
		"answers":
			if on("answered") or on("leaving"): return
			put("answered"); fact("place", "It says: %s, near %s" % [_where_words(), val("near")], "captain"); pilot(one(["{cs}, we're off the runway, on the %s side, near %s. Everybody's shaken" % [val("side"), val("near")], "{cs}, we're in the grass, left the runway on the %s. The nose is deep in it" % val("side")]) if str(val("how")) == "side" else "{cs}, we've gone over the end. We're standing in the mud, %s of the lights" % val("side")); crew_told(souls() - int(val("babies")))
			if val("where", "") == "inside": pilot(one(["{cs}, it smells of fuel in here. We're getting them out", "{cs}, one engine doesn't want to stop. We're evacuating on the other side"])); later(6.0, "evac", true)
		"found": put("found"); fact("place", "It stands %s, near %s" % [_where_words(), val("near")], str(arg) if str(arg) != "" else "ops1", "confirmed")
		"camera": when("found", "ops1"); tell("ops1", "Found it. %s, near %s. I can see their torches." % [BossBrain.up(_where_words()), val("near")]); _reach(12.0)
		"reach": _reached()
		"stuck": put("sunk"); b.ops.units.eng2.state = "there"; fact("mud", "The ground is so soft that the engines sink in", "eye", "confirmed"); tell("eye", one(["My second engine's stuck up to the axles. We carry the hoses from here.", "It's a swamp. We can't get closer than eighty metres with the big ones."]))
		"mats": put("mats"); put("sunk", false); tell("snow", "The boards are down. They can drive on them now.")
		"lamps": put("lamps"); tell("electric", "Four new lamps, and I've straightened the sign.")
		"leg": put("leg"); cost(3.0, "A leg broke when it was pulled out", "machines"); tell("tug", one(["The left leg's just folded up. Now it lies there on its belly.", "Stop, stop! The leg's gone. Now I need the crane."])); go("tug", scene(), "lifts it with the crane", "towed", span(130.0, 190.0))
		"leak": fact("fuel", "Fuel runs into the wet ground under the wing", "eye", "confirmed"); tell("eye", "There's fuel coming out of the wing. I'm covering it with foam. Keep everybody away from here who smokes."); put("foamed")
		_: super(what, arg)
func _where_words() -> String: return "%s of the runway" % val("side") if str(val("how")) == "side" else "beyond the end, %s of the lights" % val("side")
func _off() -> void:
	name_it("{cs} is in the grass" if str(val("how")) == "side" else "{cs} has run off the end of the runway"); put("down"); mark("down"); put("stands"); mark("stopped"); var a := plane(); if a != null: i.ref.pair = Airport.pair_of(a.pos, 60.0) if b.with_cars and Airport.pair_of(a.pos, 60.0) != "" else lands_on()
	i.place = "runway:" + i.ref.pair; i.where = "Runway " + rwy(); i._landed = true; phase("scene"); danger(2); if a != null: a.emergency = "gear"; Bus.emergency_started.emit(a, a.emergency); BossOpWorld.set_off(self, a, str(val("side")), str(val("how"))); i.pos = a.pos
	shut(i.ref.pair, "{cs} has left it"); tell("TWR", one(["It's off! It's gone off the runway!", "He's lost it. He's in the grass. Everything stops.", "It didn't stop. It just didn't stop."]) + (" I can't see it any more in this rain." if not b.w.clear() else ""), "desk"); fact("place", "Somewhere beside runway %s" % rwy() if str(val("how")) == "side" else "Beyond the end of runway %s" % rwy(), "TWR"); if out_there() > 0: _reach(span(60.0, 90.0))
	d.hurt = b.rng.randi_range(2, 6) + int(night()); d.bad = 1 if d.hurt > 4 else 0; put("fire_risk", 0.10 + (0.0 if wet() else 0.15)); later(float(val("mute")), "answers"); later(span(20.0, 32.0), "ask_where")
	if rnd(0.45): later(span(130.0, 220.0), "leak")
	if wet() and rnd(0.6): later(span(150.0, 210.0), "stuck")
	if rnd(float(val("fire_risk"))): later(span(60.0, 120.0), "burns")
	later(span(150.0, 280.0), "press"); later(span(90.0, 180.0), "big"); later(span(330.0, 420.0), "thirsty"); later(span(240.0, 360.0), "relatives"); if rnd(0.7): later(span(200.0, 380.0), "shaken", "TWR")
func common(what: String, arg: Variant) -> bool:
	match what:
		"ask_where":
			if on("found") or on("sized"): return true
			var o := [["left", "On the left side of the runway"], ["right", "On the right side"], ["along", "I don't know. Drive along the edge until you see it"]]
			ask("where", "chief" if d.people.has("chief") else "fire2", one(["I can't see a thing in this rain. Which side is it on?", "We're coming, but where to? Left or right of the runway?"]) if not b.w.clear() else "Which side of the runway? The bushes are in the way from here.", o, 50.0, "along"); return true
		"burns":
			if on("foamed") or out_there() > 1 and rnd(0.5): return true
			put("burning"); put("burn", 0.15); var a := plane(); if a != null: a.on_fire = true
			tell("TWR", "I see fire. There, behind the rain, that's fire."); fact("fire", "Something burns under it", "TWR"); danger(3); return true
	return super(what, arg)
func _reach(s: float) -> void: never("reach"); if not on("sized"): later(s, "reach")
func _reached() -> void:
	if on("sized"): return
	if rolling() == 0: later(20.0, "reach"); return
	put("found"); put("sized"); mark("sized"); fact("place", "It stands %s, near %s" % [_where_words(), val("near")], "eye", "confirmed"); tell("eye", one(["We're there. The nose is in the ground and one engine's lying beside it.", "I've got it. It's still in one piece, and people are coming out on the high side.", "We're with them. The slides hang crooked, but they work."]))
	if d.hurt > 0: fact("hurt", "Perhaps %s hurt" % people(d.hurt + b.rng.randi_range(-1, 2)).to_lower(), "eye")
func came(u: String) -> void:
	if u in ENGINES:
		if on("down") and not on("sized") and not waits_for("reach"): _reach(8.0 if on("found") else (span(20.0, 40.0) if b.w.clear() else span(60.0, 100.0)))
		return
	super(u)
func sized() -> void: pass
func out_there() -> int: var n := super(); return n if on("sized") or not on("down") else 0
func answered(q: String, o: String, by: String) -> void:
	if q != "where": super(q, o, by); return
	if o == str(val("side")):
		note("chief" if d.people.has("chief") else "fire2", "Good, then we take that side."); if rolling() > 0: _reach(span(12.0, 25.0))
	elif o == "along":
		if rolling() > 0: _reach(span(50.0, 80.0))
	else: put("sent_wrong"); cost(1.5, "The engines were sent to the wrong side"); later(span(45.0, 60.0), "wrong_side")
func second() -> void:
	super()
	if on("sunk") and on("burning") and int(b.time) % 3 == 0: put("burn", minf(1.0, float(val("burn")) + 0.006))
func stopped() -> void: pass
func back() -> float: return 2.4 if used("ropes") and not on("leg") else 1.6

func look(id: String) -> String:
	if on("saved") and not id in ["over", "debrief", "go", "dep"]: return "-"
	match id:
		"warn": return "" if d.phase == "signs" and not on("round") and eta() > 12.0 else "-"
		"crew", "names", "buses", "look", "standby": if d.phase == "signs": return "-" if id != "standby" else super(id)
		"standby", "talk": return "" if id == "standby" and on("down") and rolling() == 0 else "-"
		"camera": return "" if on("down") and not on("found") and not on("sized") else "-"
		"call_it": return "" if on("down") and not on("answered") and not on("leaving") else "-"
		"mats": return "" if on("sunk") else "-"
		"tow", "tow_now": return "-"
		"boards": return "" if on("stands") and d.phase == "clear" and on("released") and not used("ropes") else "-"
		"ropes": return "" if on("stands") and d.phase == "clear" and not used("boards") else "-"
		"lamps": return "" if on("towed") and not on("lamps") and str(val("how")) == "side" else "-"
	return super(id)
func doubt(id: String) -> String:
	if id == "ropes": return ("Nobody's said that we may move it. And " if not on("released") else "") + "%sf I pull like that, a leg can break. Then it lies there for the rest of the night. Do it?" % ("i" if not on("released") else "I")
	if id == "open" and str(val("how")) == "side" and not on("lamps") and night() and on("swept"): return "There are four lamps missing, and it's dark. They'll look for the edge. Open it all the same?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"warn":
			if rnd(0.26 if eta() > 30.0 else 0.12): put("round"); mark("round"); var a := plane(); if a != null: BossOpWorld.up(a, true)
			pilot("{cs}, thank you, we'd rather go round" if on("round") else "{cs}, understood, we're landing"); return "I've told them. It's their decision."
		"standby":
			var s := roll_out(2); if s > 0.0: _reach(s + (10.0 if on("found") else span(30.0, 60.0)))
			return "Two engines. %s. Where do we have to go?" % BossBrain.up(BossBrain.span(s)) if s > 0.0 else "I haven't got a single one that's ready."
		"camera": go("ops1", scene(), "looks for the plane", "camera", 6.0); return "I'm driving along the edge."
		"call_it": never("answers"); later(span(3.0, 25.0), "answers"); return "%s, tower, do you hear me?" % i.ref.callsign
		"mats": return "The boards are on the truck. %s." % BossBrain.up(BossBrain.span(go("snow", scene(), "lays the steel boards", "mats", 50.0) + 50.0))
		"boards": go("tug", scene(), "lays boards under it", "towed", span(70.0, 110.0)); return "Bags off, boards down, and then slowly. It's a long job."
		"ropes":
			if not on("released"): put("illegal"); like("police", -5.0)
			go("tug", scene(), "puts ropes round it", "leg" if rnd(0.5) else "towed", span(25.0, 45.0)); return "Ropes it is. Everybody stand back."
		"lamps": return "Four of them. %s." % BossBrain.up(BossBrain.span(go("electric", scene(), "puts new lamps in", "lamps", span(90.0, 130.0)) + 110.0))
		"open":
			if str(val("how")) == "side" and not on("lamps") and night() and rnd(0.4): b.incidents.later("lights", span(60.0, 200.0), [i.id], {"pair": i.ref.pair})
	return super(id, by)
func sees() -> String:
	var w := str(val("where", "")); if not on("sized") and eye() == at_desk("TWR"): return "I can't see it from here, only lights moving about." if not b.w.clear() else "It's standing crooked in the grass, %s, and one wing's low." % _where_words()
	if not on("sized"): return "I'm still looking for it."
	return ("It's burning. We're on it." if on("burning") else ("Mud, foam and suitcases." if on("foamed") else "No fire. It smells of fuel.")) + {"inside": " They're still climbing out.", "grass": " They're all standing in the rain." if wet() else " They're all standing in the grass.", "bus": " They walk to the buses, over there on the runway.", "room": " It's quiet now."}.get(w, "")
func wise() -> Array: return ["warn", "full", "standby", "gate", "stop_dep", "camera", "call_it", "buses", "mats", "hospital", "names", "hold", "ours", "hands", "experts", "photos", "two_home", "kin", "dep", "boards", "sweep", "lamps", "foam", "open", "go", "debrief", "over"]
func best(q: String) -> String:
	if q == "where": return str(val("side")) if on("answered") or on("found") else "along"
	return super(q)
func press_seen() -> String: return "a plane standing in the grass"
func press_true() -> String: return "A plane has left the runway. " + ("Everybody's out of it, and we're looking after them. " if on("counted") else "We're bringing the people to the terminal. ") + more_later()
func ending() -> String:
	if on("never"): return "%s never landed here in all that water. Nothing happened." % i.ref.callsign
	if on("saved"): return "%s went round and landed safely. Nothing happened, because somebody spoke in time." % i.ref.callsign
	return super()
func lessons() -> Array:
	var l := super(); if on("sent_wrong"): l.append(["where", "chief", "We drove to the wrong side of the runway. If nobody knows, tell me that nobody knows."])
	if on("asked:where") and not on("sent_wrong"): l.append(["lamp", "ops1", "The edge of that runway needs numbers you can read in the rain. I'll paint them."])
	return l
