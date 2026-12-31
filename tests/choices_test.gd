extends RefCounted
## Questions that need a plan (life/choices.gd): take-off slots, the fog rules in three steps, a quiet night. Each one is played both ways, stands on a
## screen that exists, and there are never too many. args: --only=gate,slots,computer,fog,late,quiet,refuse,off,screens
const P := Aircraft.Phase
const Rwy := preload("res://panels/runway_config.gd")
var fails: Array = []
var s: AirportSystems
var toasts: Array = []

func ok(c: bool, text: String) -> void: if not c: fails.append(text)
func said(part: String) -> bool: return toasts.any(func(t: String) -> bool: return part.to_lower() in t.to_lower())

func shift(desks: Array, more := {}) -> Choices:
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "PLAYER" if String(p) in desks else "AI"
	var c := {"seed": 7, "hour": 9.0, "weather": "fair", "traffic": 0.6, "minutes": 60.0, "flow": "WEST", "events": false, "dynamic_weather": false, "staffing": staff, "living": true, "title": "Test"}; c.merge(more, true)
	toasts.clear(); Game.start_shift(c); Sim.set_process(false); Life.it.director.close(); Life.it.parts.erase(Life.it.director); return Life.it.choices
func go(seconds: float, until := Callable()) -> bool:
	var end: float = Sim.time + seconds
	while Sim.time < end and not Sim.crashed:
		Sim.step(0.1); s.advance(0.1)
		if until.is_valid() and until.call(): return true
	return false
func answer(kind: String, yes: bool) -> bool:
	for id: int in Life.it.calls.open: if Life.it.calls.open[id].kind == kind: Life.it.calls._done(id, yes, true); return true
	return false
func wind(from: float, kt: float) -> void: var w: Variant = Sim.weather; for k in ["mean_dir", "mean_kt", "mean_gust"]: w.set(k, {"mean_dir": from, "mean_kt": kt, "mean_gust": 0.0}[k])

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var was: String = Settings.data["game/help"]; Settings.data["game/help"] = "controller"
	s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false)
	var note := func(t: Variant, _k: Variant) -> void: toasts.append(str(t))
	Bus.toast.connect(note)
	var only := "gate,slots,computer,fog,late,quiet,refuse,off,screens"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7)
	for part in only.split(","): var t0 := Time.get_ticks_msec(); call(part); print("  %s: %.1f s" % [part, (Time.get_ticks_msec() - t0) / 1000.0])
	Bus.toast.disconnect(note); Settings.data["game/help"] = was; Game.state = Game.State.MENU; Sim.running = false; s.free(); Radio.stop_all(); return fails

# ------------------------------------------------------------------ never too many
func gate() -> void:
	var c := shift(["TWR"]); ok(not c.may("slot"), "a question in the first seconds"); go(Choices.FIRST + 5.0); ok(c.may("slot"), "no question after the start")
	c.begin("slot", "A"); ok(not c.may("quiet"), "two questions at once"); ok(not c.may("fog"), "fog in the same second"); go(Choices.FOG_AHEAD + 2.0); ok(c.may("fog") and not c.may("quiet"), "fog has to wait its turn")
	c.times[-1] = -999.0; c.begin("fog", "B"); c.times[-1] = -999.0; c.begin("quiet", "C"); c.times[-1] = -999.0; ok(not c.may("slot"), "a fourth one"); c.end("fog"); ok(c.may("slot"), "none after one is over")
	var a: Aircraft = Sim.aircraft.filter(func(x: Aircraft) -> bool: return not x.on_ground)[0]; a.emergency = "engine"; ok(not c.may("slot"), "a question during an emergency"); a.emergency = ""; ok(c.may("slot"), "none after the emergency")

# ------------------------------------------------------------------ slots
func leaver() -> Aircraft:
	for a: Aircraft in Sim.aircraft: if not a.is_arrival and a.on_ground and a.airline != "" and a.phase == P.PARKED: return a
	return null
func slots() -> void:
	var c := shift(["TWR"]); ok(go(1500.0, func() -> bool: return c.is_open("slot")), "no flight ever gets a slot"); if not c.is_open("slot"): return
	var a: Aircraft = Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.tags.has("slot"))[0]; var q := TakeoffSlots.of(a)
	ok(a.phase == P.PARKED and q.from - Sim.time > 300.0 and q.to - q.from == TakeoffSlots.LONG, "the slot of %s comes too late to plan" % a.callsign); ok(c.book.words("", "open").any(func(w: Dictionary) -> bool: return a.callsign in str(w.text)), "the slot is not in the book")
	ok(said(a.callsign), "nobody says that %s has a slot" % a.callsign); ok(TakeoffSlots.why_not(a).begins_with("Its slot opens"), "Center takes it at once")
	var cell: Array = StripLogic.cells(a, StripLogic.fields(a, &"TWR"), &"TWR"); ok(cell.any(func(x: Dictionary) -> bool: return x.cap == "Slot opens"), "the strip does not show the slot: %s" % [cell])
	# in its window: the word is kept
	Sim.time = q.from + 20.0; ok(TakeoffSlots.why_not(a) == "", "Center does not take it inside the slot"); var had := c.slots.kept; Sim.set_phase(a, P.CLIMB); ok(c.slots.kept == had + 1 and not a.tags.has("slot") and not c.is_open("slot"), "leaving in the slot does not count")
	# too early, and too late twice
	var b := leaver(); if b == null: ok(false, "nobody left to try"); return
	c.slots.give(b, Sim.time + 600.0); Sim.set_phase(b, P.CLIMB); ok(c.slots.early == 1 and said("before its slot"), "leaving too early is not noticed")
	var d := leaver(); if d == null: return
	c.slots.give(d, Sim.time - TakeoffSlots.LONG - 100.0); c.slots.second(); ok(c.slots.missed == 1 and int(TakeoffSlots.of(d).get("n", 0)) == 2 and TakeoffSlots.of(d).from > Sim.time + 120.0, "no second window after a missed one")
	d.tags.slot.to = Sim.time - 100.0; c.slots.second(); ok(TakeoffSlots.of(d).is_empty() and TakeoffSlots.why_not(d) == "", "it never gets away"); ok(c.book.words("", "open").filter(func(w: Dictionary) -> bool: return d.callsign in str(w.text)).is_empty(), "a word stays open for ever")

## The computers at Ground and Tower work with slots: most are kept, nobody stands for ever because of one. The person sits at Delivery.
func computer() -> void:
	var c := shift(["DEL"], {"traffic": 0.7}); var hint := func() -> bool:
		for a: Aircraft in Sim.aircraft: if a.controller == &"DEL" and a.request == &"CLEARANCE" and Sim.time - a.request_time > 6.0 and Sim.ai.available(a): var k := FlightPlans.correct(a); Sim.command(a, {"t": "CLEARANCE", "sid": k.sid, "alt": k.alt, "cruise": k.cruise, "squawk": k.squawk}, &"DEL")
		for a: Aircraft in Sim.aircraft: if a.controller == &"DEL" and a.has_clearance and Sim.ai.available(a): Sim.command(a, {"t": "CONTACT", "pos": &"GND"}, &"DEL")
		return false
	go(3000.0, hint); print("    slots: %d given, %d kept, %d missed, %d too early, most open %d, departed %d" % [c.asked.get("slot", 0), c.slots.kept, c.slots.missed, c.slots.early, c.most, Sim.departed])
	ok(int(c.asked.get("slot", 0)) >= 3, "only %d slots in 50 minutes" % int(c.asked.get("slot", 0))); ok(c.slots.early == 0, "Tower sends %d off before the slot" % c.slots.early); ok(c.slots.kept > c.slots.missed, "the computers miss more slots than they keep"); ok(c.most <= Choices.MOST, "%d open at once" % c.most); ok(Sim.departed >= 12, "slots hold up the airport: %d departures" % Sim.departed)
	for i in range(1, c.times.size()): ok(c.times[i] - c.times[i - 1] >= Choices.FOG_AHEAD, "two questions within %d s" % int(c.times[i] - c.times[i - 1]))

# ------------------------------------------------------------------ fog
func thick(ft: float) -> void: Sim.wx.rvr_ft = ft; Sim.wx.vis_sm = ft / 5280.0; s.f.rvr_ft = ft; s.f.vis_sm = ft / 5280.0
func fog() -> void:
	var c := shift(["TWR"]); go(5.0); var f := s.f; var r := FogSteps.row(f); ok(r.label == "Prepare" and not f.low_vis, "the first step is %s" % r.label)
	var free := HourPlan.room({}, false).x; var strict := HourPlan.room({}, true).x; ok(strict < free * 0.75 and strict > free * 0.55, "the rules cost %d of %d landings" % [int(free - strict), int(free)])
	r.run.call(); ok(c.fog.step == FogSteps.PREPARING and FogSteps.row(f).label == "", "nothing is prepared"); go(FogSteps.NEEDS + 3.0); r = FogSteps.row(f); ok(c.fog.step == FogSteps.READY and r.label == "Put in force", "not ready after four minutes: " + r.label)
	var room: float = Sim.ai.final_spacing(); r.run.call(); go(2.0); ok(f.low_vis and f.fog_wait == 0.0 and f.approach("27R").kind == "CAT III", "prepared, but no landings in thick fog: %s" % [f.approach("27R").missing]); ok(Sim.ai.final_spacing() > room * 1.4, "the computer at Approach keeps no more room")
	r = FogSteps.row(f); ok(r.label == "End them" and "not" in r.name, "the cost of the rules is not on the screen: %s" % r.name); r.run.call(); go(2.0); ok(not f.low_vis and c.fog.step == FogSteps.NONE, "the rules do not end")
	# prepared and never needed: Ops goes home
	c.fog.prepare(); go(FogSteps.NEEDS + 3.0); c.fog.ready_t = Sim.time - FogSteps.HOLDS; go(2.0); ok(c.fog.step == FogSteps.NONE and said("back to our rounds"), "Ops stays at the beams for ever")

func late() -> void:
	var c := shift(["TWR"]); go(130.0); c.fog._asked_t = -9999.0; c.fog.yours = true; var f := s.f; f.set_low_vis(true); go(2.0)
	ok(f.fog_wait > 200.0 and f.approach("27R").kind == "CAT I", "nobody prepared it, and still they land in thick fog"); ok(FogSteps.player_decides(), "the staff decides although the player said he would"); go(FogSteps.NEEDS); ok(f.approach("27R").kind == "CAT III", "the ground is never clear")
	# the staff does not start them by itself while the player decides, only when it is really late
	c = shift(["TWR"]); go(130.0); c.fog.yours = true; f = s.f; Sim.weather.set("hold", true); for i in 40: thick(2300.0); s.staff.second()
	ok(not f.low_vis, "the staff takes the decision away"); c.fog.yours = false; for i in 3: thick(2300.0); s.staff.second()
	ok(f.low_vis, "without a word of the player nobody starts the rules")

# ------------------------------------------------------------------ the night
func quiet() -> void:
	var c := shift(["TWR"], {"hour": 22.5, "flow": "EAST"}); wind(90.0, 5.0); ok(go(400.0, func() -> bool: return c.is_open("quiet")), "the town never phones"); ok(answer("quiet", true), "no question to answer"); ok(QuietNight.promised() and QuietNight.wakes("EAST") and not QuietNight.wakes("WEST"), "the promise does not count")
	var a: Aircraft = Sim.aircraft.filter(func(x: Aircraft) -> bool: return not x.on_ground)[0]
	for i in QuietNight.BREAKS: ok(c.quiet._word != 0, "broken after %d" % i); a.approach_runway = "09L"; c.quiet._on_phase(a, P.FINAL, P.LANDING_ROLL)
	ok(c.quiet._word == 0 and said("gave us your word") and not c.is_open("quiet"), "three landings over the town and nobody minds")
	c = shift(["TWR"], {"hour": 22.5, "flow": "WEST"}); wind(90.0, 5.0); go(400.0, func() -> bool: return c.is_open("quiet")); answer("quiet", true); a = Sim.aircraft.filter(func(x: Aircraft) -> bool: return not x.on_ground)[0]; a.approach_runway = "27R"; c.quiet._on_phase(a, P.FINAL, P.LANDING_ROLL); Sim.hour = 6.1; go(6.0); ok(said("thank you for the quiet night"), "no thanks in the morning: %s %s at %.1f" % [c.quiet._asked, c.quiet._word, Sim.hour])
func refuse() -> void:
	var c := shift(["TWR"], {"hour": 23.0, "flow": "EAST"}); wind(90.0, 6.0); go(400.0, func() -> bool: return c.is_open("quiet")); answer("quiet", false); ok(not QuietNight.promised(), "no is a promise too"); var a: Aircraft = Sim.aircraft.filter(func(x: Aircraft) -> bool: return not x.on_ground)[0]; a.approach_runway = "09L"
	for i in QuietNight.ANGRY: c.quiet._on_phase(a, P.FINAL, P.LANDING_ROLL)
	ok(said("over our roofs tonight"), "the town never complains")
	c = shift(["TWR"], {"hour": 23.0, "flow": "WEST"}); wind(270.0, 12.0); go(400.0); ok(not c.asked.has("quiet"), "a question although the wind and the town want the same")
	c = shift(["TWR"], {"hour": 13.0, "flow": "EAST"}); wind(90.0, 5.0); go(400.0); ok(not c.asked.has("quiet") and QuietNight.words("EAST") == "", "a quiet night at noon")

# ------------------------------------------------------------------ switched off, and the screens
func off() -> void:
	var c := shift(["TWR"], {"hour": 22.5, "flow": "EAST", "choices": false}); wind(90.0, 5.0); go(900.0); ok(c.times.is_empty(), "questions although they are switched off"); ok(FogSteps.it() == null and FogSteps.row(s.f).label == "Switch on", "the fog rules still have three steps"); s.f.set_low_vis(true); go(2.0); ok(s.f.approach("27R").kind == "CAT III", "the plain switch does not work any more: %s, %d s" % [s.f.approach("27R").missing, int(s.f.fog_wait)])
	shift(["DEL"]); go(130.0); ok(not Life.it.choices.at([&"TWR"]), "Delivery is asked about the runways")

func screens() -> void:
	shift(["TWR"], {"hour": 22.5}); go(5.0); var w := HourPlan.words(); ok(w.begins_with("Next hour:") and HourPlan.quarters().size() == 4, "no plan of the hour: " + w)
	var h: Vector2 = HourPlan.room(); ok(h.x >= 20.0 and h.x <= 34.0 and h.y > 0.0, "room for %s" % h); ok(QuietNight.words("WEST") == "over the sea" and QuietNight.words("EAST") == "over the town", "which way is the sea?")
