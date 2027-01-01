class_name BossPlaneOp
extends BossOpAround
## A plane in trouble: it comes, it lands, it stands. Then the people have to be got off, counted, brought in and named, the plane has to be towed, the runway cleaned, looked at and opened.
## plane_fire.gd, gear.gd, off_runway.gd and medical.gd say what is wrong with it and decide what happens in the air and in the first minute on the ground.
##   where    "inside" "grass" "bus" "room" "gone"      the people
##   stands   it blocks the runway        aside  it has rolled off and stands on the taxiway

const PLANE := {
	"standby": ["chief", "Two engines out to the runway, just in case", 80.0, "I'm not waiting for that one. Two engines are going out."], "names": ["liaison", "Get the list of names from the airline", 200.0, "The airline's on the other line. I'm asking for the list."],
	"crew": ["APP", "Ask them what they need, and how many they are"], "look": ["TWR", "Take the binoculars. What do you see?"], "talk": ["chief", "Speak to the captain yourself, on the rescue channel"],
	"buses": ["ramp", "Both buses out to them, and a warm room in the terminal", 215.0, "There are people standing in the wind out there. I'm sending the buses now."],
	"experts": ["liaison", "Call the investigators. When may we move it?", 90.0, "I'm calling the investigators, before somebody moves it."], "photos": ["ops1", "Take pictures of everything: the wheels, the marks, the parts", 80.0, "They want pictures. I'm taking the camera out there.", "ops1"],
	"tow": ["tug", "Tow it off the runway", 100.0, "It may go now. I'm getting the tow bar.", "tug"], "tow_now": ["tug", "Tow it off now. We don't wait for the investigators", 0.0, "", "tug"],
	"foam": ["snow", "Wash the foam off the runway", 90.0, "All that foam won't go away by itself. I'm bringing the big brush.", "snow"], "sweep": ["ops1", "Drive down the runway and look at every metre of it", 110.0, "Somebody has to look at it before we open. I'm going.", "ops1"],
	"open": ["TWR", "Open the runway again", 80.0, "It's empty and it's been looked at. I'm opening it."],
}
func say() -> Dictionary: return PLANE.merged(mine_too(), true)
func mine_too() -> Dictionary: return {}
func has_kin() -> bool: return int(val("pax", 0)) > 0
func lands_on() -> String: var a := plane(); return b.w.pair_of(a.assigned_runway) if a != null and a.assigned_runway != "" else (i.ref.pair if i.ref.pair != "" else b.w.pair_of(b.w.landing()))
func scene() -> String: return "runway:" + (i.ref.pair if on("down") and i.ref.pair != "" else lands_on())
func rwy() -> String: return BossWorld.rw(i.ref.pair)

## Who is on board. The captain counts everybody, the airline sells seats: the two numbers are seldom the same
func board(a: Aircraft) -> void:
	a.tags.engines_wait = true      # our engines are out for this one: it does not fly to another airport because the fire station is empty
	var size: int = AircraftTypes.get_type(a.type).size; put("pax", a.pax); put("crew", 6 if size >= 3 else 4); put("babies", b.rng.randi_range(1, 2) if a.pax > 40 and rnd(0.45) else 0); put("souls", a.pax + int(val("crew")) + int(val("babies")))
static func people(n: int) -> String: return "One person" if n == 1 else "%s people" % Num(n)
func souls() -> int: return int(val("souls", 0))
func names_text() -> String:
	var k := int(val("babies")); return "I've got the list. %d passengers and %d crew." % [int(val("pax")), int(val("crew"))] + (" And %s on somebody's knees, they aren't on it." % ("a baby" if k == 1 else "two babies") if k > 0 and rnd(0.7) else (" It says nothing about babies." if k > 0 else ""))
func names_known() -> void: fact("list", "%d passengers and %d crew on the airline's list" % [int(val("pax")), int(val("crew"))], "airline", "confirmed")

# ================================================================== in the air
## The first call. more: what the pilot wants
func mayday(kind: StringName, t: String, wants := "") -> void:
	phase("coming"); i.ref.pair = lands_on(); put("where", "inside"); var a := plane(); if a != null: Bus.emergency_started.emit(a, a.emergency)
	pilot(t + (", " + wants if wants != "" else ""), kind if b.with_radio else &"MAYDAY", {"text": words(t), "intentions": wants} if wants != "" else {})
func _able() -> int: return ENGINES.filter(b.ops.at_home).size()
func eta() -> float: var a := plane(); return BossOpWorld.eta(a) if a != null else 60.0
## Engines to where it lands. n more than are on the way already. Returns the seconds of the last one
func roll_out(n: int) -> float:
	var l := ENGINES.filter(b.ops.at_home).slice(0, maxi(0, n - rolling())); if l.is_empty(): return 0.0
	BossOpWorld.engines(self, n); var s := 0.0; for u: String in l: s = maxf(s, unit(u, scene()) + 6.0 * ENGINES.find(u))
	if not d.people.has("chief") and busy("chief") == "": go("chief", scene(), "leads at the scene", "chief")
	return s
func full() -> String:
	put("full"); var had := rolling(); var s := roll_out(3); if b.ops.at_home("amb1"): unit("amb1", scene())
	call_city(["town", "amb2", "police"]); var n := rolling()
	if n < 3: return "%s. The others aren't ready. The city's cars are coming to the west gate." % ("%s engines are out" % Num(n) if n > 0 else "I haven't got one engine that's full")
	return "All three are out. %s. The city's coming to the west gate, somebody has to let them in." % BossBrain.up(BossBrain.span(maxf(30.0, s))) if had == 0 else "The third one's rolling too. The city's cars come to the west gate."

func second() -> void:
	if not on("down"): _air(); return
	if on("stands") and not on("rolls") and plane() != null: i.pos = plane().pos
	_tow()
	_fire(); _wait_outside(); _after_landing()
func _air() -> void:
	var a := plane()
	if a == null:
		if on("lost"): return
		put("lost"); later(5.0, "elsewhere"); return
	if on("lost"): return
	i.pos = a.pos; i._eta = eta(); if a.phase == P.CRASHED: put("down"); mark("down"); put("crash"); cost(16.0, "{cs} crashed"); d.low = 3; d.bad = 9; d.hurt = maxi(12, souls() / 4); fact("what", "It has crashed", "TWR", "confirmed"); phase("scene"); later(20.0, "evac", true); return
	if a.on_ground and a.gs < 75.0: touched(a); return
	flying(a)
	if since_phase() > 1500.0 and d.phase == "coming": put("lost"); later(2.0, "elsewhere")
## A story says what happens on the way in
func flying(_a: Aircraft) -> void: pass
## It is on the ground: does it stop on the runway? landed() of the story decides
func touched(a: Aircraft) -> void:
	put("down"); mark("down"); i.ref.pair = Airport.pair_of(a.pos) if b.with_cars and Airport.pair_of(a.pos) != "" else lands_on(); i.place = "runway:" + i.ref.pair; i.where = "Runway " + rwy(); i.pos = a.pos; i._landed = true; phase("scene"); BossOpWorld.up(a, false)
	fact("eta", "It landed at %s on runway %s" % [clock(b.time), rwy()], "TWR", "confirmed"); if out_there() == 0: cost(2.5, "{cs} landed and nobody was there", "safety")
	landed(a)
func landed(_a: Aircraft) -> void: pass
## It stands on the runway and stays there
func stays(why: String) -> void:
	put("stands"); mark("stopped"); var a := plane(); if a != null: BossOpWorld.halt(a)
	shut(i.ref.pair, why); for u: String in ENGINES: if there(u): unit(u, scene(), "", span(22.0, 45.0))
	later(3.0, "halt")
func aside(s := 70.0) -> void: put("aside"); mark("stopped"); later(s, "aside")
func shut(pair: String, why: String) -> void: if not d.shut.has(pair): d.shut.append(pair); b.w.close_runway(pair, key(), words(why)); mark("shut"); fact("rwy", "Runway %s is closed" % BossWorld.rw(pair), "TWR", "confirmed")
func reopen(pair: String) -> void: if d.shut.has(pair): d.shut.erase(pair); b.w.open_runway(pair, key())

# ================================================================== on the ground
## Fire: it grows as long as nobody is there with water
func _fire() -> void:
	if not on("burning"): return
	var v := float(val("burn", 0.2)); var n := out_there(); v += 1.0 / 230.0 if n == 0 else -0.011 * n
	if n > 0 and not on("foamed"): put("foamed"); tell("eye", one(["We're there. Foam's going on now.", "We see it. Water and foam from both sides."])); sure("fire", eye())
	if v > 0.5 and val("where", "") == "inside" and int(b.time) % 14 == 0: d.hurt += 1; d.bad += int(v > 0.8)
	put("burn", clampf(v, 0.0, 1.0)); danger(3 if v > 0.75 else 2)
	if v <= 0.0: put("burning", false); var a := plane(); if a != null: a.on_fire = false
	if v <= 0.0: tell("eye", one(["The fire's out.", "It's out. We stay beside it, it could start again."])); fact("fire", "The fire is out", "eye", "confirmed"); danger(1)
## Stairs or slides. Slides are quick, and somebody always twists an ankle
func evac(slides: bool) -> void:
	if val("where", "") != "inside" or on("leaving"): return
	put("leaving"); put("slides", slides); if slides: d.hurt += b.rng.randi_range(1, 3) + int(night()) + int(wet()); later(span(62.0, 95.0), "out")
	elif b.ops.units.bus1.state == "there" or b.ops.units.bus2.state == "there": later(span(120.0, 170.0), "stairs_out")
	else: put("wants_stairs")
func _wait_outside() -> void:
	if val("where", "") != "grass": return
	var t := since("out"); var cold: bool = b.w.wx().temp_c < 8.0 or wet()
	if t > (190.0 if cold else 330.0) and not on("froze"): put("froze"); cost(1.8, "%d people stood outside for minutes" % souls(), "people"); tell("eye", one(["They're standing here in their shirts, and it's %s." % ("raining" if wet() else ("%d degrees" % int(b.w.wx().temp_c) if cold else "windy")), "People are asking me where they should go. Some of them have no shoes on."]))
func _after_landing() -> void:
	if on("aside") or d.phase != "scene" and d.phase != "people": return
	if not on("burning") and val("where", "") in ["room", "gone"] and on("stands"):
		phase("clear"); danger(0); if out_there() > 1: fact("cat", "With the engines out here we are category %d" % (b.w.f.fire_category() if b.w.f != null else 9), "chief", "confirmed")
	elif val("where", "") != "inside" and d.phase == "scene" and not on("burning"): phase("people")

func came(u: String) -> void:
	match u:
		"eng1", "eng2", "eng3":
			if not on("first"): put("first"); mark("first")
			else: return
			if not on("down"): tell("fire2", one(["We're beside the runway, engines running.", "We're in position. Where does it stop, do you think?", "Standing by at the runway."]))
			elif on("stands") and since("stopped") > 60.0: tell("eye", "We're at the plane. %s after it stopped." % BossBrain.up(BossBrain.span(since("stopped"))))
			sized()
		"amb1", "amb2": if on("down") and d.hurt > 0 and not waits_for("carried") and not on("carried"): later(span(60.0, 100.0), "carried")
		"town": note("town", one(["We're here. Tell us where you want us.", "City crew at the scene. Who's in charge?"])); note("eye", "I am. Stay behind my engines, please.")
		"bus1", "bus2":
			if on("wants_stairs"): put("wants_stairs", false); later(span(110.0, 160.0), "stairs_out")
			elif val("where", "") == "grass" and not waits_for("room"): put("where", "bus"); later(_shuttle(), "room")
## The first look of whoever arrives
func sized() -> void: pass
func _shuttle() -> float: var k := maxi(1, ["bus1", "bus2"].filter(func(u: String) -> bool: return mine(u)).size()); return 70.0 + 95.0 * ceili(souls() / (95.0 * k))

func common(what: String, arg: Variant) -> bool:
	if super(what, arg): return true
	var a := plane()
	match what:
		"chief": note("chief", "I'm there. I have the scene."); sized()
		"halt":
			if a != null and b.with_cars and a.gs > 1.0 and since("stopped") < 60.0: later(1.0, "halt")
			elif a != null: BossOpWorld.hold(a); i.pos = a.pos; stopped()
			else: stopped()
		"elsewhere": _elsewhere()
		"evac": evac(bool(arg))
		"out":
			put("where", "grass"); put("leaving", false); mark("out"); fact("people", "Everybody seems to be out. They are standing on the grass", "eye"); tell("eye", one(["They're out. I've got a crowd on the grass here.", "The slides are empty now. People everywhere, some of them filming.", "Everybody's out, I think. We're pulling them away from the plane."]))
			later(span(45.0, 80.0), "count")
			if there("bus1") or there("bus2"): put("where", "bus"); later(_shuttle(), "room")
			if d.hurt > 0:
				fact("hurt", "%s hurt, ankles and arms" % people(d.hurt) if d.bad == 0 else "%s hurt, %s badly" % [people(d.hurt), num(d.bad)], "eye")
				if there("amb1") or there("amb2"): later(span(60.0, 100.0), "carried")
				else: later(170.0, "no_ambulance")
		"stairs_out": put("where", "bus"); put("leaving", false); note("ramp", "They're coming down the stairs, one after the other."); later(span(40.0, 60.0), "count"); later(_shuttle(), "room")
		"count": _count()
		"cabin_twice": _found()
		"room":
			put("where", "room"); for u: String in ["bus1", "bus2"]: if mine(u): b.ops.home(u)
			sure("people"); fact("people", "Everybody is in the terminal, in a warm room", "ramp", "confirmed"); tell("ramp", one(["The last bus is in. They're getting tea and blankets.", "They're all inside. Some want to fly on tonight, some never again."]), "phone")
			if not on("counted"): later(5.0, "count")
		"carried":
			put("carried"); _to_hospital()
			for u: String in ["amb1", "amb2"]: if there(u): b.ops.home(u)
		"no_ambulance":
			if on("carried") or waits_for("carried"): return true
			cost(2.0, "The hurt waited for an ambulance", "people"); tell("eye", one(["I've got %s hurt here and no ambulance. Where is it?" % people(d.hurt).to_lower(), "My people are doing first aid with a box from the engine. We need an ambulance."]))
			if not mine("amb1") and b.ops.at_home("amb1"): unit("amb1", scene())
			elif not mine("amb1") and not mine("amb2"): call_city(["amb2"])
		"beds_none": if not on("beds") and not on("no_beds"): put("no_beds"); tell("hospital", "Your people are standing in our corridor. Next time call us first, please."); cost(1.0, "The hospital was not told", "people")
		"walker": _walker()
		"walker_home": tell("guard", one(["I've got him. He wanted to call his wife, he says. He's sitting in my car now.", "Found her. She just walked off. She's shaking, I'm bringing her in."])); put("counted"); fact("count", "All %d are found" % souls(), "guard", "confirmed")
		"walker_late": cost(2.5, "A passenger walked across the airfield alone"); put("counted"); fact("count", "All %d are found" % souls(), "guard", "confirmed"); tell("guard", one(["A man in socks has just knocked at the west gate, from the inside. He's one of yours.", "I've got a woman here at the guard's house, with a life jacket on. She's walked the whole way.", "There's a boy of about sixteen sitting on the fence. He says he's from the plane, and he wants to go home."]))
		"cab_late": cost(1.2, "One passenger was forgotten"); put("counted"); fact("count", "All %d are found" % souls(), "eye", "confirmed"); tell("eye", one(["There's somebody asleep in the back of my engine. Did anybody miss him?", "We've just been through once more, and there was one left in the toilet. She heard nothing at all."]))
		"call:experts": _experts()
		"expert_here": put("released"); tell("experts", one(["I've seen what I need. You can have your runway back.", "Thank you for waiting. You may move it."])); fact("free", "The investigators let us move it", "experts", "confirmed")
		"photos":
			put("photos")
			if on("wants_photos"): put("released"); tell("ops1", one(["I've got it all: forty pictures and a drawing. They say we may move it.", "Pictures are done and sent. They're happy with them."])); fact("free", "The investigators let us move it", "experts", "confirmed")
			else: tell("ops1", one(["I've got pictures of everything. Has anybody asked whether we may move it?", "Forty pictures, from every side. Do we know whether it may go?"]))
		"towed": _towed()
		"burst": d.hurt += 1; put("flat"); cost(3.0, "A hot wheel burst beside the tow team"); tell("tug", "One of the wheels has just blown up beside us. My colleague's hit in the arm. We need other gear now."); go("tug", scene(), "lifts it on two dollies", "towed", span(130.0, 190.0))
		"foam": put("washed"); tell("snow", one(["The foam's gone. It's only wet now.", "It's washed off. My people smell like soap.", "No more white. You can have it."]))
		"sweep":
			put("swept"); var x: String = "" if not on("parts") else str(one(["a piece of metal as long as my arm", "two pieces of a tyre", "a cover from the engine, and some bolts"])); tell("ops1", "I've been down the whole runway%s." % (". I found %s" % x if x != "" else one([" twice, nothing on it", ". It's clean", ", nothing there"])))
		"aside": _aside()
		"after": phase("after"); danger(0)
		_: return false
	return true
func stopped() -> void: pass

# ------------------------------------------------------------------ how many are they
func _count() -> void:
	if on("counted") or on("asked:count"): return
	if not on("miss"): var r: float = b.rng.randf(); put("miss", "walk" if r < 0.24 and val("where", "") != "inside" and on("slides") else ("cab" if r < 0.42 else ("one_more" if int(val("babies")) > 0 else ("counted" if r < 0.6 else "none"))))
	var m := str(val("miss")); var n := souls() - (1 if m in ["walk", "cab", "counted"] else 0); put("seen", n)
	var o := []; if on("names"): o.append(["list", "%d passengers and %d crew. That's on the list" % [int(val("pax")), int(val("crew"))]])
	if on("crew_told"): o.append(["captain", ("The captain said %d passengers, and there's the crew" if on("told_pax") else "The captain said %d") % int(val("told_n", souls()))])
	o += [["again", "I don't know yet. Go through the cabin once more"], ["enough", "That will be all of them"]]
	ask("count", "eye", one(["I count %d people here. How many should there be?" % n, "We've got %d. Is that everybody?" % n, "%d people off the plane. What does your list say?" % n]), o, 85.0, "again")
func _counted(o: String) -> void:
	var m := str(val("miss", "none"))
	match o:
		"list", "captain":
			var should: int = int(val("pax")) + int(val("crew")) if o == "list" else int(val("told_n", souls())) + (int(val("crew")) if on("told_pax") else 0); var n := int(val("seen"))
			if n == should:
				put("counted"); note("eye", "Then that's all of them. Good."); fact("count", "All %d are off" % souls(), "eye", "confirmed"); if m == "walk" or m == "cab": later(90.0, "walker_late" if m == "walk" else "cab_late")
			elif n < should:
				note("eye", "Then %s missing. We go in again." % ("one is" if should - n == 1 else "%s are" % num(should - n))); later(span(70.0, 110.0), "cabin_twice"); if m == "walk": later(span(35.0, 60.0), "walker")
			else: note("eye", "I've got %s more than that. Then I count again. There's a baby here, is that on your list?" % num(n - should)); later(25.0, "cabin_twice")
		"again": later(span(110.0, 150.0), "cabin_twice"); note("eye", "All right, two of us go in."); if m == "walk": later(span(50.0, 80.0), "walker")
		"enough": put("counted"); put("guessed"); note("eye", "If you say so."); if m == "walk" or m == "cab": later(span(140.0, 260.0), "walker_late" if m == "walk" else "cab_late")
func _found() -> void:
	if on("counted"): return
	match str(val("miss", "none")):
		"cab": tell("eye", one(["Found the last one. She's been sitting in my engine the whole time, with a blanket.", "One was in the toilet, with the door locked. He's all right.", "One of them was in his seat, with headphones on. I'm not joking.", "The last one's an old man. He didn't want to jump, so he sat down again."]))
		"walk": tell("eye", "There's nobody in there. One's missing, and it's not in the plane."); return
		"counted": tell("eye", "I counted wrong. They don't stand still. It's all of them.")
		"one_more": tell("eye", "It was the baby. Now the numbers fit.")
		_: tell("eye", "The cabin's empty. We've looked under every seat.")
	put("counted"); fact("count", "All %d are off" % souls(), "eye", "confirmed")
func _walker() -> void:
	if on("counted"): return
	fact("walker", "Somebody is walking along the taxiway towards the terminal", "TWR"); var o := [["guard", "The guard drives out and gets him"], ["stop", "Nobody moves on the ground until we have him"], ["light", "Shine the lamp at him and keep an eye on him"]].filter(func(x: Array) -> bool: return x[0] != "guard" or busy("guard") == "")
	ask("walker", "TWR", one(["There's somebody walking on taxiway Alpha. No vest, no shoes, I think.", "I've got a person on the taxiway, on foot, heading for the terminal. Is that one of ours?"]), o, 60.0, "light")
func _to_hospital() -> void:
	if d.hurt <= 0: return
	fact("hurt", "%s on the way to the hospital%s" % [people(d.hurt), ", %s of them badly hurt" % num(d.bad) if d.bad > 0 else ""], "ambulance", "confirmed"); tell("ambulance", one(["We're taking %s to the hospital. Mostly ankles." % num(d.hurt) if d.bad == 0 else "We're going with %s, %s." % [num(d.hurt), "one of them is bad" if d.bad == 1 else "%s of them are bad" % num(d.bad)], "First car's on its way. %s people altogether." % Num(d.hurt)]))
	if not on("beds") and not calling("hospital") and d.hurt > 2: later(span(120.0, 240.0), "beds_none")

# ------------------------------------------------------------------ away with it, and open again
func _experts() -> void:
	if on("released") or on("towed"): return
	if (d.hurt > 2 or on("crash")) and rnd(0.6) or rnd(0.2): var s := span(420.0, 620.0); put("expert_comes"); later(s, "expert_here"); tell("experts", "Leave it exactly as it is. One of us lives in town. He's with you in %s." % BossBrain.span(s)); fact("free", "Nobody moves it until an investigator has seen it, about %s" % clock(b.time + s), "experts", "confirmed")
	else: put("wants_photos"); tell("experts", one(["If nobody's badly hurt, take pictures of everything first. The wheels, the marks on the runway, every part that's lying there. Then you may move it.", "We can't be there before tomorrow. Take good pictures, write down where everything is, and then move it."])); fact("free", "We may move it once everything is on pictures", "experts", "confirmed"); if on("photos"): later(15.0, "photos")
func tow_work() -> float: return span(25.0, 45.0)      # until it is on the hook. How long it rolls is seen from the window
func tow_gear() -> String: return "%s. The tow bar's on the hook." % BossBrain.up(BossBrain.span(b.staff.eta("tug", scene())))
func hot() -> bool: return on("brakes") and since("stopped") < float(val("cool", 540.0))
## It is on the hook and rolls. The runway is free when its tail is over the line (_over), not now
func _towed() -> void:
	if not d.times.has("hook"): mark("hook")
	var a := plane(); if a != null and not BossOpWorld.hooked(self, a) and since("hook") < 240.0: later(2.0, "towed"); return      # the big tug is still on the road
	if a == null: _over(); return
	put("rolls"); mark("rolls"); put("roll_s", BossOpWorld.pull(self, a, back())); go("tug", scene(), "pulls it off the runway"); note("tug", one(["It's rolling. %s to the line.", "We're moving. %s, and it's over the line.", "There it goes. %s from here to the line."]) % BossBrain.up(BossBrain.span(float(val("roll_s")))))
## m/s, when it first has to come back onto the runway
func back() -> float: return 0.0
func _tow() -> void:
	var a := plane(); if not on("rolls"): if on("stands") and d.people.has("tug"): BossOpWorld.tug_out(self, a)
	if not on("rolls") or on("towed"): return
	if a != null and not a.tags.has("towed"): mark("rolls"); put("roll_s", BossOpWorld.pull(self, a, 0.0 if on("paved") else back())); return      # out of a file: it goes on from here
	if a != null and b.with_cars and not a.tags.has("driver"): put("paved")      # it stands on its wheels on the runway again
	if a == null or (BossOpWorld.over_line(a) if b.with_cars else since("rolls") >= float(val("roll_s"))): _over()
	elif since("rolls") > float(val("roll_s")) + 420.0: BossOpWorld.gone(a); _over()      # something holds it there: the runway has to open some day
func _over() -> void:
	var a := plane(); put("towed"); put("stands", false); put("rolls", false); let_go("tug"); var to := BossBrain.low(BossGates.place(a.stand)) if a != null and a.stand != "" else ""
	var l := ["It's off the runway.", "The tail's over the line."]; if not on("leg") and not on("flat"): l.append("Off the runway. She rolls like nothing had happened.")
	tell("tug", "It's off. It's left a scratch you can put your arm in." if on("groove") else str(one(l)) + ("" if to == "" else " We're taking it to %s." % to)); fact("where", "The plane is off the runway" + ("" if to == "" else ". It will stand at %s" % to), "tug", "confirmed")
func _elsewhere() -> void:
	var a := plane(); if a != null: BossOpWorld.well(a); b.w.leave(a, "we can't wait any longer")
	put("alder"); d.low = 2; cost(5.0, "{cs} had to go to Port Alder"); cost(2.0, "{cs} had to go to Port Alder", "on_time"); tell("APP", one(["They've stopped waiting for us. They're going to Port Alder.", "That was too long for them. They're off to Port Alder."])); fact("eta", "It goes to Port Alder", "APP", "confirmed"); later(20.0, "after")
## It has rolled off by itself and stands on the taxiway: the engines look at it
func _aside() -> void:
	if out_there() == 0 and since("stopped") < 240.0: later(20.0, "aside"); return
	var a := plane(); if a != null: BossOpWorld.well(a)
	put("where", "gone"); put("aside", false); put("counted"); aside_over(); later(8.0, "after")
func aside_over() -> void: tell("eye", one(["We've been round it twice. It can go on to its gate.", "Nothing's hot, nothing's leaking. It may go on."])); fact("fire", "Checked from outside, it rolls to its gate", "eye", "confirmed")

func look(id: String) -> String:
	if d.phase == "coming" or d.phase == "signs":
		match id:
			"crew": return "" if not on("crew_told") else "-"
			"look": return "-" if eta() > 330.0 or eta() < 25.0 else ("" if b.w.wx().vis_sm > 3.0 else "Nobody sees that far in this weather")
			"standby": return "" if rolling() == 0 and not on("full") else "-"
			"names": return "" if on("crew_told") and has_kin() and not calling(id) else "-"
			"buses": return "" if on("crew_told") and rolling() > 0 and has_kin() and not mine("bus1") and not mine("bus2") and (b.ops.at_home("bus1") or b.ops.at_home("bus2")) else "-"
	match id:
		"full": return "" if not on("full") and not on("alder") and d.phase in ["coming", "scene"] else "-"
		"ours": return "" if rolling() > 0 and b.ops.at_home("amb1") and not on("carried") and d.phase in ["coming", "scene", "people"] else "-"
		"names", "hospital": return "" if d.phase in ["scene", "people", "clear"] and (id == "names" and has_kin() and on("stands") or id == "hospital" and d.hurt > 0 and not on("beds")) and not calling(id) else ("" if id == "hospital" and on("full") and d.phase == "coming" else "-")
		"kin": return "" if has_kin() and (on("names") or on("kin_there")) and on("down") and not on("aside") and (on("kin_there") or on("stands") or on("towed")) else "-"
		"two_home": return "" if on("down") and not on("burning") and out_there() > 1 and d.phase in ["people", "clear"] else "-"
		"buses":
			if not val("where", "") in ["inside", "grass"] or not on("down") or not on("stands") or mine("bus1") or mine("bus2"): return "-"
			return "" if b.ops.at_home("bus1") or b.ops.at_home("bus2") else "Both buses are out"
		"experts": return "" if on("stands") and d.phase in ["people", "clear"] else "-"
		"photos": return "" if on("stands") and not on("burning") and d.phase in ["people", "clear"] else "-"
		"tow": return "-" if not on("stands") or d.phase != "clear" or not on("released") or used("tow_now") else ("" if not hot() else "The brakes are still too hot to go near")
		"tow_now": return "" if on("stands") and d.phase == "clear" and not on("released") and not used("tow") else "-"
		"foam": return "" if on("foamed") and on("towed") and not on("washed") else "-"
		"sweep": return "" if on("towed") and not on("swept") else "-"
		"open": return "" if on("towed") and not d.shut.is_empty() else "-"
	return super(id)
func doubt(id: String) -> String:
	if id == "tow_now" and hot(): return "The wheels are glowing. If one bursts, it takes somebody's leg off. Do you really want me to go near it?"
	if id == "tow_now": return "The investigators haven't said anything yet. If I move it now, that's on you. Yes?"
	if id == "open" and not on("swept"): return "Nobody's looked at it yet. There could be anything lying there. Open it all the same?"
	if id == "open" and on("foamed") and not on("washed"): return "It's still full of foam. They'll slide on that. Open it all the same?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"crew": return _asks_crew()
		"look": return seen_from_here()
		"standby": var s := roll_out(2); return "Two engines are out. %s." % BossBrain.up(BossBrain.span(s)) if rolling() > 1 else ("Only one is ready. It's on the way." if rolling() == 1 else "I haven't got a single one that's ready.")
		"full": return full()
		"ours": return "The ambulance is coming too. %s." % BossBrain.up(BossBrain.span(unit("amb1", scene())))
		"talk": put("direct"); return "I've got him on my radio."
		"names", "hospital": var w := _busy_line(); phone(id, span(70.0, 130.0)); return w if w != "" else ("I'm calling the airline." if id == "names" else "I've got their number here.")
		"kin": var s := go("liaison", "terminal", "talks to the relatives", "kin", span(150.0, 210.0)); return "I'm going down. Somebody else has to answer the phones for five minutes." if s > 0.0 else "I'll call the terminal."
		"buses":
			var s := 0.0; for u: String in ["bus1", "bus2"]: if b.ops.at_home(u): s = maxf(s, unit(u, scene()))
			return "%s on the way. %s. I'm clearing a room for them." % ["Both buses are" if mine("bus1") and mine("bus2") else "One bus is", BossBrain.up(BossBrain.span(s))]
		"experts": var w := _busy_line(); phone(id, span(60.0, 120.0)); return w if w != "" else "I'm calling them."
		"photos": return "I'm on my way with the camera. %s." % BossBrain.up(BossBrain.span(go("ops1", scene(), "takes pictures", "photos", span(80.0, 120.0))))
		"tow": go("tug", scene(), "tows it off the runway", "towed", tow_work()); return tow_gear()
		"tow_now":
			put("illegal"); cost(1.0, "It was moved before the investigators had seen it"); like("police", -6.0); if hot() and rnd(0.5): go("tug", scene(), "hooks it up", "burst", span(40.0, 80.0))
			else: go("tug", scene(), "tows it off the runway", "towed", tow_work())
			return tow_gear()
		"foam": return "With water, and slowly. %s." % BossBrain.up(BossBrain.span(go("snow", scene(), "washes the foam away", "foam", span(130.0, 170.0)) + 150.0))
		"sweep": return "Going. %s." % BossBrain.up(BossBrain.span(go("ops1", scene(), "looks at the runway", "sweep", span(80.0, 120.0)) + 100.0))
		"open":
			reopen(i.ref.pair); put("opened"); fact("rwy", "Runway %s is open again" % rwy(), "TWR", "confirmed"); if on("held"): done_base("go")
			if not on("swept") and rnd(0.75 if on("parts") else 0.35): b.incidents.later("tyre_burst", span(150.0, 480.0), [i.id], {"pair": i.ref.pair, "end": b.w.landing()})
			if on("foamed") and not on("washed") and rnd(0.5): b.incidents.later("long_landing", span(100.0, 300.0), [i.id], {"pair": i.ref.pair, "end": b.w.landing()})
			later(20.0, "after"); return one(["Runway %s is open." % rwy(), "It's open. I'm telling everybody."])
		"two_home":
			var l := ENGINES.filter(there); for u: String in l.slice(1): b.ops.home(u, 3500.0 if on("foamed") else 0.0)
			for u: String in CITY: if mine(u): b.ops.home(u)
			return one(["They're going home.", "Good. They have to fill up anyway."])
	return super(id, by)
func answered(q: String, o: String, by: String) -> void:
	match q:
		"count": _counted(o)
		"walker":
			match o:
				"guard": go("guard", "field", "gets the passenger", "walker_home", 30.0); note("guard", "I'm going. Tell the planes about me.")
				"stop": b.w.stop_until = maxf(b.w.stop_until, Sim.time + 150.0); cost(0.5, "Everything stood still for one passenger", "on_time"); later(140.0, "walker_home")
				_: later(span(120.0, 200.0), "walker_late" if rnd(0.4) else "walker_home")
		_: super(q, o, by)
## They answer when they have time: right after the call they fly
## What they do not do by themselves before it is time for it
func alone_ok(id: String) -> bool:
	match id:
		"buses": return val("where", "") == "grass" or on("wants_stairs")
		"photos": return on("wants_photos")
		"open": return on("swept") and (on("washed") or not on("foamed"))
	return super(id)
func _asks_crew() -> String:
	if since_phase() < 55.0 and not on("busy"): put("busy"); d.used.erase("crew"); later(6.0, "stand_by"); return "I'll ask."
	later(5.0, "crew_says"); return "I'm asking them."
func seen_from_here() -> String: return "I can see the lights. Nothing else yet."
func crew_told(n: int) -> void: put("crew_told"); put("told_n", n); fact("souls", ("%d passengers, and the crew" if on("told_pax") else "%d people on board") % n, "captain")

# ================================================================== for bots and for people who lead it
func wise() -> Array: return ["crew", "full", "standby", "gate", "hold", "look", "names", "hospital", "ours", "buses", "hands", "experts", "photos", "two_home", "kin", "tow", "sweep", "foam", "open", "go", "dep", "debrief", "over"]
func best(q: String) -> String:
	match q:
		"count": return "list" if on("names") else ("captain" if on("crew_told") else "again")
		"walker": return "guard" if busy("guard") == "" else "stop"
	return super(q)
func press_seen() -> String: return "a plane with fire engines all round it"
func press_true() -> String: return str(one(["A plane has landed with a problem", "A plane has come back to us with a problem, and it's on the ground"])) + (". Everybody's off it. " if on("counted") else ". We're looking after the people. ") + more_later()
func press_guess() -> Array: return ["a crash", "a crash at our airport, with dead people", "a fire on a plane, and hundreds in danger"]

# ================================================================== how it went, in a few sentences
func ending() -> String:
	if on("alder"): return "%s went to Port Alder. We were not ready for it here." % i.ref.callsign
	var t := []; var n := souls(); if on("towed") or on("stands"): t.append("All %d people are off %s%s." % [n, i.ref.callsign, "" if d.hurt == 0 else (", %s of them in hospital" % num(d.hurt) if d.bad == 0 else ", %s in hospital, %s badly hurt" % [num(d.hurt), num(d.bad)])])
	else: t.append("%s is at its gate, and nobody is hurt." % i.ref.callsign)
	if d.times.has("shut"): t.append("Runway %s was closed for %s." % [rwy(), BossBrain.span(since("shut"))])
	if on("press_wrong"): t.append("We told the newspaper something that wasn't true.")
	elif on("illegal"): t.append("The investigators want to know why it was moved.")
	elif on("froze"): t.append("They stood outside far too long.")
	elif on("kin_told") and d.hurt <= 3: t.append("The families heard it from us.")
	return " ".join(t)
func lessons() -> Array:
	var l := super()
	if on("froze"): l.append(["buses", "ramp", "Next time I send the buses when the plane lands, not when somebody's freezing."])
	if on("guessed"): l.append(["count", "chief", "Nobody could tell me how many were on board. I want that number before it lands."])
	if d.hurt > 2 and not on("beds"): l.append(["beds", "liaison", "The hospital heard about it from the ambulance driver. I'll call them first next time."])
	return l
func resume() -> void:
	if on("stands") and plane() == null: put("no_plane")
	if not on("down") and plane() == null: put("lost", false)
