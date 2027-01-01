extends BossPlaneOp
## The wheels do not come down, or a lamp says so. There is time, and that is the difficult part: how long do they stay up, which runway do we lose, is the foam worth it.
##   truth   "lamp" all three are down, a lamp lies   "nose" the nose wheel hangs   "main" one of the big legs is not there
##   heavy   0..1, how much is still in the tanks when it touches

func mine_too() -> Dictionary: return {
	"low_pass": ["TWR", "Let them fly past us, low, and tell me what you see"], "engineer": ["liaison", "Get the airline's engineer on the line for them"],
	"burn": ["APP", "Let them circle until the tanks are nearly empty"], "in": ["APP", "Bring them in now"],
	"north": ["APP", "They come in on the north runway. We'll lose that one"], "south": ["APP", "They come in on the south runway. We'll lose that one"],
	"carpet": ["chief", "Lay a carpet of foam on the runway"], "spread": ["chief", "One engine at each end, one in the middle"],
	"bags": ["tug", "Lift it with the air bags and put it on the low trailer", 200.0, "We'll lift it with the air bags. That's the only clean way.", "tug"], "drag": ["tug", "Drag it off. The runway's more important than the plane", 0.0, "", "tug"],
}
func begin() -> void:
	var a := plane(); board(a); var r: float = b.rng.randf(); put("truth", "lamp" if r < 0.34 else ("nose" if r < 0.70 else "main")); put("heavy", 1.0); put("fuel", b.rng.randi_range(38, 70)); put("parts", str(val("truth")) != "lamp"); a.fuel_min = float(val("fuel")); put("fixable", rnd(0.55))
	_stay_up(true); mayday(&"PAN", one(["{cs}, we don't have three green lights, we'd like to break off", "{cs}, one of our wheels isn't showing green, we're going round", "{cs}, the wheels, one lamp stays red. We need some time"]), "somewhere to circle")
	fact("what", "One wheel does not show green", "captain"); tell("APP", one(["{cs} has a red lamp for the wheels. I'm putting them out over the bay, they want to try a few things.", "{cs} goes round. A wheel, they say. They're quite calm."]), "desk")
	later(span(130.0, 190.0), "more"); later(span(260.0, 330.0), "ready"); if rnd(0.8): later(span(420.0, 640.0), "press")
func _stay_up(yes: bool) -> void:
	put("up", yes); var a := plane(); if a == null: return
	BossOpWorld.up(a, yes); if not yes and not b.with_cars and a.tags.has("left"): a.tags.left = minf(float(a.tags.left), span(150.0, 210.0))
func flying(_a: Aircraft) -> void:
	put("heavy", clampf(1.0 - since_phase() / 1250.0, 0.0, 1.0))
	if not on("up"): fact("eta", "Lands on runway %s at about %s" % [BossWorld.rw(lands_on()), clock(b.time + eta())], "APP")
	else: fact("eta", "Circles over the bay, fuel until %s" % clock(d.phase_t + 60.0 * float(val("fuel", 50))), "APP")
	if on("up") and since_phase() > 640.0 and not on("tired") and not on("burning_off"): put("tired"); pilot(one(["{cs}, we can't stay up here for ever. We're coming in", "{cs}, that's enough, we're turning in now"])); _stay_up(false)
	if not on("up") and eta() < 90.0 and not on("short"): put("short"); tell("TWR", "They're on final. It's very quiet up here.", "desk"); if rolling() == 0: danger(3)

func when(what: String, arg: Variant) -> void:
	match what:
		"stand_by": later(5.0, "crew_says")
		"crew_says":
			if on("crew_told") or on("down"): return
			var n: int = souls() - (int(val("babies")) if rnd(0.6) else 0); crew_told(n); pilot("{cs}, %d on board, fuel for %d minutes, %s" % [n, int(val("fuel")), one(["the cabin is getting ready for a hard landing", "we're trying it by hand now", "we've told the passengers"])])
			put("cabin"); mark("cabin")
		"more":
			if on("down") or on("solved"): return
			if not on("crew_told"): when("crew_says", "")
			pilot(one(["{cs}, we've let it fall down by its own weight. The lamp's still red", "{cs}, we've pumped it by hand, no change", "{cs}, we've tried three times, up and down. It stays red"])); fact("tried", "They have tried it by hand. No change", "captain"); danger(1)
		"passes":
			if on("down"): return
			_passes()
		"call:engineer": tell("airline", one(["I've got our engineer here. He says: pull the breaker for the wheels, wait a minute, push it in and try again.", "Our man in the workshop knows that one. They should fly a few hard curves to the left, then it sometimes falls into place."])); later(span(100.0, 150.0), "tried_it")
		"tried_it":
			if on("down"): return
			if str(val("truth")) == "nose" and on("fixable") or str(val("truth")) == "lamp":
				put("truth", "lamp"); put("solved"); put("parts", false); pilot(one(["{cs}, that did it. Three greens", "{cs}, there was a bang and now it's green"])); fact("what", "All three wheels show green now", "captain"); danger(0); if not on("asked:ready") or open_ask("ready"): withdraw("ready"); _ready()
			else: pilot(one(["{cs}, thank the man, but it didn't help", "{cs}, no luck. It stays red"])); wrong("engineer")
		"ready": _ready()
		"touch_down": _touch()
		"burnt":
			if on("up"): put("light"); pilot(one(["{cs}, the tanks are nearly empty, we're coming in now", "{cs}, we're light enough. Turning in"])); _stay_up(false)
		"slide_fire":
			put("burning"); put("burn", 0.2 + 0.25 * float(val("heavy", 0.5))); var a := plane(); if a != null: a.on_fire = true
			fact("fire", "Fire under the %s" % ("nose" if str(val("truth")) == "nose" else "wing"), "TWR"); danger(3)
		"carpet":
			put("carpet_done"); tell("chief", "The carpet's down, nine hundred metres. My tanks are nearly empty, all three of them.")
		"dragged":
			put("groove"); _towed()
		_: super(what, arg)
func _ready() -> void:
	if on("down") or not on("up"): return
	var o := [["now", "Come in now"], ["burn", "Stay up until your tanks are nearly empty"]]; if rolling() < 2: o.append(["wait", "Give us five more minutes, we're not ready down here"])
	ask("ready", "captain", one(["We've done what we can do. We're ready when you are. Now, or do you want us lighter?", "That's the end of our list. Do you want us now, or later with less fuel?"]) if not on("solved") else "Three greens, but we don't trust it. We'd like to land with the engines standing by. Can we come?", o, 85.0, "now")
func _passes() -> void:
	put("passed"); var t := str(val("truth")); var dark: bool = night() or b.w.wx().vis_sm < 3.0; var by := "chief" if here("chief") else "TWR"; var lie: bool = dark and by == "TWR" and rnd(0.4)
	pilot("{cs}, passing the tower now")
	if lie: tell("TWR", one(["Too dark. I saw a shadow under the nose, it could be a wheel.", "They were past before I had the glasses on them. I think I saw all three."])); fact("legs", "Perhaps all three wheels are down", "TWR"); return
	var s: String = {"lamp": one(["All three are down. They look straight to me.", "I count three legs, all down."]), "nose": one(["The nose wheel's hanging halfway, and it's crooked.", "Two big legs, but the nose isn't there. It's sticking out like a broken arm."]), "main": one(["The left leg's missing. The door's open and there's nothing in it.", "One of the big legs isn't down. Right side of the picture, there's just a hole."])}[t]
	tell(by, s); fact("legs", {"lamp": "All three wheels look down", "nose": "The nose wheel hangs halfway", "main": "One of the big legs is missing"}[t], by, "confirmed" if by == "chief" or not dark else "reported"); if t != "lamp": danger(2)

func landed(_a: Aircraft) -> void:
	put("brakes", false); var t := str(val("truth")); mark("touch")
	if t == "lamp":
		if rnd(0.35): pilot("{cs}, we're stopping here. Somebody has to put the pins in before we move"); stays("{cs} stands on it"); put("pins"); later(span(60.0, 90.0), "pins")
		else: pilot(one(["{cs}, all three hold. We're rolling off", "{cs}, that was the lamp. Sorry for the trouble"]) if not on("solved") else one(["{cs}, all three hold. Thank you for waiting", "{cs}, it's holding. We're rolling off, very carefully"])); aside(span(60.0, 90.0))
		return
	pilot(one(["{cs}, we're down, we're sliding", "{cs}, down, and stopping"])); stays("{cs} lies on it"); later(4.0, "touch_down")
func _touch() -> void:
	var a := plane(); if a != null: a.gear = 0.35
	var t := str(val("truth")); var risk: float = (0.14 if t == "nose" else 0.30) + 0.25 * float(val("heavy", 0.5)) - (0.16 if on("carpet_done") else 0.0)
	name_it("{cs} lies on the runway"); fact("what", "The nose lies on the runway" if t == "nose" else "It lies on one wing", "TWR", "confirmed"); tell("TWR", one(["Sparks all the way. It's stopped.", "It's lying on its nose. It stayed straight, thank God."]) if t == "nose" else one(["It tipped over at the end. The wing's on the ground.", "It turned round once and stopped. It's across the runway."]), "desk")
	d.hurt += (0 if on("cabin") and since("cabin") > 150.0 else b.rng.randi_range(2, 5)) + (b.rng.randi_range(1, 3) if t == "main" else 0); d.bad += int(d.hurt > 5)
	if rnd(risk): later(6.0, "slide_fire")
	later(span(9.0, 18.0), "evac", true); later(12.0, "pilot_out"); later(span(90.0, 200.0), "big"); later(span(330.0, 420.0), "thirsty"); later(span(240.0, 380.0), "relatives"); if rnd(0.6): later(span(200.0, 380.0), "shaken", "APP" if rnd(0.6) else "TWR")
	if on("carpet_done"): for u: String in ENGINES: if mine(u) and b.w.f != null: b.w.f.trucks[ENGINES.find(u)].water = 1500.0

func common(what: String, arg: Variant) -> bool:
	if what == "pilot_out": pilot(one(["{cs}, evacuating", "{cs}, everybody's going out"])); return true
	if what == "pins": tell("eye", "The pins are in. It can be towed, or roll on by itself, they want to roll."); var a := plane(); put("stands", false); put("aside"); mark("rolls"); if a != null: BossOpWorld.roll(a)
	if what == "pins": later(4.0, "pins_off"); return true
	if what == "pins_off":      # the runway is free when it has left it, not when it may
		var a := plane(); if a != null and since("rolls") < 420.0 and (not BossOpWorld.over_line(a) if b.with_cars else since("rolls") < 60.0): later(4.0, "pins_off"); return true
		reopen(i.ref.pair); fact("rwy", "Runway %s is open again" % rwy(), "TWR", "confirmed"); later(15.0, "aside"); return true
	return super(what, arg)
func stopped() -> void: fact("where", "It stands on runway %s" % rwy(), "TWR", "confirmed")
## Without water in the tanks foam on the runway is all there is
func _fire() -> void:
	if on("burning") and on("carpet_done") and not on("dry"): put("dry"); tell("eye", "My tanks are empty! It's all on the runway. We need the city's engine, now."); danger(3)
	if on("burning") and on("carpet_done") and not there("town"): var v := float(val("burn", 0.2)); put("burn", clampf(v + (0.0028 if v < 0.75 else 0.0) - 0.004, 0.0, 1.0)); if float(val("burn")) > 0.0 and since("touch") < 420.0: return
	super()
func aside_over() -> void: tell("eye", one(["All three stand on their own feet. It may go on.", "It was the lamp. The wheels are fine."]) if not on("solved") else "All three stand on their own feet. The pins are in, it may go on."); fact("legs", "All three wheels are down", "eye", "confirmed")

func look(id: String) -> String:
	var air: bool = d.phase == "coming"
	match id:
		"look", "hold", "stop_dep": return super(id) if not air or not on("up") or id != "look" else "-"
		"low_pass": return "-" if not air or not on("up") or on("passed") or waits_for("passes") else ("" if b.w.wx().vis_sm > 1.5 else "Nobody sees anything in this weather")
		"engineer": return "" if air and not on("solved") and not calling(id) and since_phase() > 40.0 else "-"
		"burn": return "" if air and on("up") and not on("burning_off") and not open_ask("ready") and since_phase() > 60.0 and not on("solved") else "-"
		"in": return "" if air and on("up") and not open_ask("ready") and since_phase() > 60.0 else "-"
		"north", "south": return "" if air and not on("chosen") and eta() > 150.0 and Sim.closed_runways.is_empty() else "-"
		"carpet": return "-" if not air or on("carpet_done") or waits_for("carpet") else ("" if rolling() >= 2 and here("chief") else ("-" if rolling() == 0 else "The engines have to be out there first"))
		"spread": return "" if air and rolling() >= 3 and here("chief") and not waits_for("carpet") and not on("carpet_done") else "-"
		"tow", "tow_now": return "-"
		"bags": return "" if on("stands") and d.phase == "clear" and on("released") and str(val("truth")) != "lamp" and not used("drag") else "-"
		"drag": return "" if on("stands") and d.phase == "clear" and str(val("truth")) != "lamp" and not used("bags") else "-"
	return super(id)
func doubt(id: String) -> String:
	match id:
		"carpet": return "If I lay a carpet my tanks are empty when it comes, and filling up takes ten minutes. And it helps less than people think. Do you want it anyway?"
		"drag": return "That'll cut a furrow into the runway and finish the plane off. And the investigators will go mad. Are you sure?"
	return super(id)
func done(id: String, by: String) -> String:
	match id:
		"low_pass": later(span(95.0, 150.0) if b.with_cars else span(80.0, 120.0), "passes"); return "I'm asking them. They need two minutes to come round."
		"engineer": phone("engineer", span(70.0, 120.0)); var w := _busy_line(); return w if w != "" else "The airline has somebody. I'm calling."
		"burn": put("burning_off"); later(span(420.0, 520.0), "burnt"); pilot("{cs}, we stay up and get lighter"); return "That's eight more minutes, at least."
		"in": _stay_up(false); pilot("{cs}, we're coming in"); return "They're turning in."
		"north", "south":
			put("chosen"); var p := "09L/27R" if id == "north" else "09R/27L"; i.ref.pair = p; var rw := BossWorld.rw(p); var a := plane(); if a != null: a.tags.want = rw; a.assigned_runway = rw
			fact("which", "They will use runway %s. The other one stays ours" % rw, "APP", "confirmed"); for u: String in ENGINES: if mine(u): unit(u, "runway:" + p, "", 60.0)
			return "Runway %s, then. The others get what's left." % rw
		"carpet": later(span(200.0, 260.0), "carpet"); put("foamed"); return "All right. It takes four minutes, and all I have."
		"spread": put("spread"); return "Good. Then one of us is close, wherever it stops."
		"bags": go("tug", scene(), "lifts it with air bags", "towed", span(150.0, 210.0)); return "I need the bags from the hangar and six people. It takes a while."
		"drag":
			put("illegal"); cost(2.0, "It was dragged over the runway"); like("police", -5.0); like("airlines", -6.0); go("tug", scene(), "drags it off", "dragged", span(20.0, 40.0)); return "You're the boss. I'll take the big one."
	return super(id, by)
func answered(q: String, o: String, by: String) -> void:
	if q != "ready": super(q, o, by); return
	match o:
		"burn": put("burning_off"); later(span(400.0, 480.0), "burnt"); pilot("{cs}, understood, we stay up and get lighter")
		"wait": put("burning_off"); later(300.0, "burnt"); pilot("{cs}, five minutes, not more")
		_: _stay_up(false); pilot("{cs}, we're coming in"); fact("wants", "They want the engines on both sides", "captain", "confirmed")
func sees() -> String:
	var w := str(val("where", "")); var t := "It's on fire underneath." if on("burning") else ("It lies on its nose, foam round it." if str(val("truth")) == "nose" else ("It lies on one wing. There's fuel dripping." if str(val("truth")) == "main" else "It stands there like any other plane."))
	return t + {"inside": " Nobody has come out yet.", "grass": " Everybody's on the grass.", "bus": " The buses are loading.", "room": " It's empty."}.get(w, "")
func wise() -> Array: return ["crew", "full", "standby", "gate", "low_pass", "engineer", "south" if not night() else "north", "spread", "names", "hospital", "hold", "ours", "buses", "hands", "experts", "photos", "two_home", "kin", "bags", "sweep", "foam", "open", "go", "dep", "debrief", "over"]
func best(q: String) -> String:
	if q == "ready": return "now" if on("solved") or rolling() >= 3 and since_phase() > 420.0 else ("burn" if rolling() >= 2 else "wait")
	return super(q)
func press_seen() -> String: return "a plane that has been circling over the bay again and again" if not on("down") else ("a plane lying on the runway" if on("stands") else "a plane with fire engines all round it")
func press_guess() -> Array: return ["a plane that lost its wheels", "a crash landing with hundreds on board"]
func lessons() -> Array:
	var l := super(); if on("carpet_done"): l.append(["foam", "chief", "I don't want to stand there with empty tanks again. No more foam carpets."])
	return l
