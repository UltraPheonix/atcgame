extends RefCounted
## What the player found broken at the desks, and what the bug hunt of 31 December found: each check fails without its repair.
## --only=radio,delivery,book,words,panels,exits,stuck,vector
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
const Nav := preload("res://sim/nav.gd")
var fails := []
var tree: SceneTree
var dead := ""                           ## why no desk has a radio, "" = all work

func ok(c: bool, what: String) -> void: if not c and not what in fails: fails.append(what)
func wait(n := 3) -> void: for i in n: await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await wait(2)
	var only := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7)
	var old_console: Callable = Radio.console; var errors: bool = Settings.get_v("game/readback_errors"); var help: String = Settings.get_v("game/help"); var clean: Dictionary = Settings.get_v("game/clean_calls")
	Settings.set_v("game/readback_errors", false); Settings.set_v("game/help", "controller")
	for f in [_delivery, _radio, _book, _words, _panels, _exits, _stuck, _vector]:
		var nm: String = f.get_method().trim_prefix("_"); if only != "" and not nm in only.split(","): continue
		var n := fails.size(); var t0 := Time.get_ticks_msec(); dead = ""; Radio.console = func(_p): return dead
		await f.call(); print("  %-10s %s  %.1f s" % [nm, "ok" if fails.size() == n else "FAILED", (Time.get_ticks_msec() - t0) / 1000.0])
	Radio.console = old_console; Settings.set_v("game/readback_errors", errors); Settings.set_v("game/help", help); Settings.set_v("game/clean_calls", clean); Game.building = null
	return fails

func start(o := {}) -> void:
	Game.building = Building.new(); var c := {"seed": 7, "hour": 10.0, "weather": "fair", "traffic": 0.0, "minutes": 600.0, "flow": "WEST", "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}}
	c.merge(o, true); Game.start_shift(c); Sim.running = false
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	# the lambda reads the member of this object, so a radio can be broken in the middle of a sentence
func go(sec: float, until := func(): return false) -> void:
	var t := 0.0
	while t < sec and not until.call(): Sim.step(0.1); Radio._process(0.1); t += 0.1

func panel(id: String) -> Array:
	var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); await wait(4); return [c, v]

func gate(cs: String, o := {}) -> Aircraft:
	var a := Kit.departure(cs, "A320", "5", "SALTY", {"destination": "KBOS", "dest_name": "Boston", "sid": "SALTY2", "squawk": "4271", "cruise_fl": 340, "assigned_runway": "27L"}.merged(o, true))
	a.tags.plan = {"sid": "SALTY2", "alt": 5000, "cruise": 340, "squawk": "4271"}; return a
func inbound(cs: String, type: String, p: Vector3, hdg: float, o := {}) -> Aircraft:
	return Kit.arrival(cs, type, "HARBR", "", {"pos": p, "heading": hdg, "track": hdg, "ias": 220.0, "gs": 220.0, "checked_in": true, "assigned_runway": "27R", "asg_alt": 6000.0}.merged(o, true))
func on_final(cs: String, type: String, rw: String, nm: float) -> Aircraft:
	var p: Vector3 = Airport.final_point(rw, nm); p.y = Airport.glide_y(nm * Units.M_PER_NM); var h: float = Airport.RWY[rw].hdg
	var a := inbound(cs, type, p, h, {"phase": P.FINAL, "controller": &"TWR", "approach_runway": rw, "approach_kind": "ILS", "assigned_runway": rw, "established": true}); var st: Nav.AcState = Sim.state_of(a)
	st.loc = true; st.gs = true; st.lat = Nav.Lat.LOC; a.ias = st.vref + 8.0; a.gs = a.ias; st.said["landing"] = 0.0; return a

# ------------------------------------------------------------------ Delivery's page
func _delivery() -> void:
	start(); var q := await panel("delivery"); var c = q[0]; var a := gate("DEL1"); a.request = &"CLEARANCE"; Game.select(a); c.tick(0.0)
	var fill := func(alt: int) -> void: for k in [["sid", "SALTY2"], ["alt", alt], ["cruise", 340], ["squawk", "4271"]]: c._set_value(k[0], k[1])
	fill.call(5000); dead = "The transmitter is broken"; c.read(); go(3.0); ok(c._stage() == "draft", "a clearance spoken on a dead radio leaves the page at '%s'" % c._stage()); ok(c.next_step().begins_with("Say it to"), "after a dead radio the white key says '%s'" % c.next_step())
	dead = ""; go(3.0); c.read(); go(20.0, func(): return Radio.speaking(&"DEL").get("from", "") == "ATC"); ok(c._stage() == "sent", "the page does not wait while the player speaks"); dead = "No power"; go(4.0); ok(c._stage() == "draft" and not a.has_clearance, "the radio died in the middle of the clearance and the page stays at '%s'" % c._stage())
	dead = ""; fill.call(6000); c.read(); go(60.0, func(): return c._stage() == "heard"); ok(c._stage() == "heard", "no readback: %s" % c._stage())
	var said: Dictionary = c.job().cmd.duplicate(); dead = "No power"; c.correct(); ok(c._stage() == "heard", "correcting on a dead radio ends at '%s'" % c._stage()); dead = ""; go(12.0); c.accept(); go(20.0, func(): return a.has_clearance)
	ok(c._stage() == "done" and a.initial_alt == 6000 and said.alt == 6000, "the wrong clearance was not given: %s, %d" % [c._stage(), a.initial_alt])
	c.correct(); ok(c._stage() == "draft", "a wrong clearance cannot be put right: %s" % c._stage()); ok(Sim.available_commands(a, &"DEL").any(func(d): return d.t == "CLEARANCE" and d.enabled), "the order for a second clearance is grey")
	fill.call(5000); c.read(); go(60.0, func(): return a.initial_alt == 5000); go(12.0); c.accept(); ok(a.initial_alt == 5000 and c._stage() == "done", "the corrected clearance does not reach the crew: %d, %s" % [a.initial_alt, c._stage()])
	var sc = Sim.scoring; ok(sc.n.clearances == 1 and sc.n.wrong_clearances == 1, "one flight counts as %d clearances, %d wrong" % [sc.n.clearances, sc.n.wrong_clearances]); var pts: int = sc.points; Sim.execute(a, c.command()); ok(sc.points == pts, "the same right clearance is paid again")
	Radio.transmit(&"DEL", a, [c.job().cmd.merged({"alt": 6000}, true)]); go(60.0, func(): return c._stage() == "heard"); ok(c._stage() == "heard" and c.job().heard.alt == 6000, "a second clearance from the order screen does not show on the page: %s" % c._stage()); go(12.0); c.accept()
	dead = "No power"; c.hand_over(); go(3.0); ok(c._stage() == "done" and a.controller == &"DEL", "sent to Ground on a dead radio: the page says '%s', the plane is with %s" % [c._stage(), a.controller]); dead = ""; go(2.0)
	c.hand_over(); go(20.0, func(): return Radio.speaking(&"DEL").get("from", "") == "ATC"); dead = "No power"; go(4.0); ok(c._stage() == "done", "cut off in the middle, and the page still says '%s'" % c._stage())
	dead = ""; c.hand_over(); go(30.0, func(): return a.controller == &"GND"); ok(a.controller == &"GND" and c._stage() == "handed", "it cannot be sent to Ground any more"); q[1].queue_free(); await wait()

# ------------------------------------------------------------------ the general order screen on a dead radio
func _radio() -> void:
	start(); var b: Node = load("res://ui/composer.gd").new(); tree.root.add_child(b); await wait(2); var a := gate("COM1", {"phase": P.TAXI_OUT, "stand": "", "controller": &"GND", "checked_in": true, "has_clearance": true, "pos": Vector3(0, 0, -220), "heading": 90.0}); Game.select(a); await wait(2)
	var write := func() -> void: b.propose({"t": "CONTACT", "pos": &"TWR", "freq": Airport.FREQ[&"TWR"]})
	var pts: int = Sim.scoring.points; write.call(); dead = "No power"; b.transmit(); ok(b.streak == 0 and Sim.scoring.points == pts, "static earns %d points, row %d" % [Sim.scoring.points - pts, b.streak]); ok(b.stack.size() == 1, "the sentence is gone after talking into a dead radio")
	dead = ""; go(1.0); b.transmit(); go(10.0, func(): return Radio.speaking(&"GND").get("from", "") == "ATC"); ok(b.stack.is_empty() and b.streak == 1, "the call does not go out: %s, row %d" % [b.stack, b.streak]); dead = "No power"; go(1.0)
	ok(b.streak == 0 and Sim.scoring.points == pts, "cut off in the middle, it still counts: %d points, row %d" % [Sim.scoring.points - pts, b.streak]); ok(b.stack.size() == 1, "cut off in the middle, and the sentence is gone"); ok(a.controller == &"GND", "the plane heard it after all")
	dead = ""; go(2.0); b.transmit(); go(15.0, func(): return a.controller == &"TWR"); ok(a.controller == &"TWR" and b.streak == 1, "said again it does not work")
	# faster and slower on the landing order
	Sim.remove_aircraft(a); var i := inbound("SPD1", "A320", Vector3(18000, 1500, -14000), 270.0, {"asg_heading": 270.0}); Game.select(i); await wait(2); b.refresh(); var q := await panel("order_app"); var c = q[0]; c.tick(0.0)
	c.speed(-1); ok(not b.pending_cmd("SPEED").is_empty(), "slower on the landing order: '%s'" % c.says); b.stack = []; q[1].queue_free()
	Game.select(gate("ALT1")); await wait(2); b.refresh(); b.propose({"t": "CLEARANCE"}); var s: Dictionary = b.slot(b.cmd_of("CLEARANCE"), "alt"); ok(s.get("options", []).any(func(o): return int(o.value) == 5000 and o.note == "Standard"), "the first height does not say which one is usual"); b.queue_free(); await wait()

# ------------------------------------------------------------------ what counts as right
func _book() -> void:
	start({"weather": "storm"}); var lv := func(c: Dictionary, a: Aircraft, p: StringName) -> Array: return InstructionBook.check(c, a, p).map(func(i): return "%s:%s" % [i.key, i.level])
	var d := gate("RWY1", {"phase": P.TAXI_OUT, "stand": "", "controller": &"GND", "has_clearance": true, "pos": Vector3(0, 0, -220), "heading": 90.0}); var i := inbound("RWY2", "A320", Vector3(18000, 1500, -14000), 270.0); var e := inbound("RWY3", "A320", Vector3(24000, 1500, -800), 270.0, {"approach_runway": "27R", "approach_kind": "ILS"})
	i.assigned_runway = "27R"; Sim.rwy_config = {"flow": "EAST", "arr": ["09L"], "dep": ["09R"]}
	ok(not "runway:danger" in lv.call({"t": "TAXI", "runway": "09R", "route": []}, d, &"GND"), "after the turn the new runway is dangerous for a plane that taxis"); ok(InstructionBook.known({"t": "TAXI"}, d, &"GND").get("runway") == "09R", "the computer fills in the old runway"); ok(InstructionBook.truth({"t": "TAKEOFF"}, d, &"TWR").runway == "27L", "who stands at the old runway starts there")
	ok(not "runway:danger" in lv.call({"t": "APPROACH", "kind": "ILS", "runway": "09L"}, i, &"APP"), "after the turn the new runway is dangerous for an approach"); ok("runway:danger" in lv.call({"t": "APPROACH", "kind": "ILS", "runway": "09R"}, i, &"APP"), "a runway nobody lands on is right"); ok(InstructionBook.truth({"t": "APPROACH"}, e, &"APP").runway == "27R", "who has an approach to the old runway loses it")
	Sim.rwy_config = {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
	# the wind on the top bar is the right answer, at any second of a storm
	var w: WeatherModel = Sim.weather; var bad := 0; var n := 0; var t := on_final("WND1", "A320", "27R", 6.0); Sim.wx.gust_kt = 24.0; var book: Variant = load("res://core/instruction_book.gd"); var live: bool = book.get_script_method_list().any(func(m): return m.name == "wind_live")
	for k in 300:
		Sim.time += 1.0; w.mean_dir = 262.0; w.mean_kt = 15.0; w.mean_gust = 24.0 if k % 2 == 0 else 19.6; w._breathe(1.0) if w.has_method("_breathe") else _breathe(w, k)
		var bar := {"dir": 260, "kt": 15, "gust": 24 if k % 2 == 0 else 20}; n += 1; if "wind:wrong" in lv.call({"t": "LAND", "runway": "27R", "wind": bar}, t, &"TWR"): bad += 1
		if live and "wind:wrong" in lv.call({"t": "LAND", "runway": "27R", "wind": book.wind_live()}, t, &"TWR"): bad += 1
	ok(bad == 0, "the wind read from the bar or the needles is wrong %d times in %d" % [bad, n]); ok("wind:wrong" in lv.call({"t": "LAND", "runway": "27R", "wind": {"dir": 100, "kt": 15, "gust": 24}}, t, &"TWR"), "any wind is right")
	# the long way round, away from somebody
	Sim.remove_aircraft(e); Sim.remove_aircraft(t); ok("turn:wrong" in lv.call({"t": "HEADING", "hdg": 300, "turn": "L"}, i, &"APP"), "the long way round is always right"); var o := inbound("TRN2", "B738", i.pos + Units.dir(330.0) * 6000.0, 270.0); ok(o != null and not "turn:wrong" in lv.call({"t": "HEADING", "hdg": 300, "turn": "L"}, i, &"APP"), "turning away from traffic is a mistake")

func _breathe(_w: WeatherModel, k: int) -> void: Sim.wx.wind_dir = 262.0 + sin(k * 0.7) * 13.0; Sim.wx.wind_kt = 15.0 + 8.0 * absf(sin(k * 0.31)); Sim.wx.gust_kt = 24.0

# ------------------------------------------------------------------ what crews say
func _words() -> void:
	start(); var a := gate("MBA214"); a.airline = "MBA"
	for k in 40:
		var s: String = Phraseology.readback(a, [{"t": "CLEARANCE", "sid": "SALTY2", "alt": 5000, "cruise": 340, "squawk": "4271", "after": 5}], {"seed": k}).spoken; ok(not s.contains("ten"), "told five minutes, read back: " + s); a.airline = ["MBA", "BAW", "NVC", "ALB"][k % 4]; a.callsign = a.airline + str(200 + k)
	a.phase = P.TAXI_OUT; a.on_ground = true; a.pos = Vector3(0, 0, -220); a.stand = ""; var front := 0
	for k in 60:
		a.callsign = "MBA%d" % (100 + k); var s: String = Phraseology.pilot(a, &"TAKEOFF", &"TWR", {"runway": "27L", "first": false}, {"seed": k}).text.to_lower(); ok(not s.contains("number one") and not s.contains("holding short") and not s.contains(", short of"), "second in the line says: " + s); front += int(Phraseology.pilot(a, &"TAKEOFF", &"TWR", {"runway": "27L"}, {"seed": k}).text.to_lower().contains("number one"))
	ok(front > 0, "nobody is number one any more")
	var f := on_final("MBA9", "A320", "27R", 6.0); var seen := 0
	for k in 60: f.callsign = "MBA%d" % (300 + k); var s: String = Phraseology.readback(f, [{"t": "CONTINUE"}], {"seed": k}).text; ok(not s.contains("looking for"), "no traffic was named: " + s); seen += int(Phraseology.readback(f, [{"t": "CONTINUE", "follow": "MBA1", "sequence": 2}], {"seed": k}).text.contains("looking for"))
	ok(seen > 0, "nobody looks for the traffic that was named")
	for cs in ["Rescue 2", "Coastguard 7"]: var h := Aircraft.new(); h.callsign = cs; h.type = "C172"; ok(RadioCast.scene(h).behind == "air_rotor", "%s sounds like %s" % [cs, RadioCast.scene(h).behind]); ok(RadioCast.KNOWN.has(cs), cs + " has no voice of its own")
	# the queue at the line: only the first one is at the line
	for x in Sim.aircraft.duplicate(): Sim.remove_aircraft(x)
	var l := [taxi("QUE1", 1100.0), taxi("QUE2", 1050.0)]; var calls := {}; var hear := func(m: Dictionary) -> void: if m.from == "PILOT": calls.get_or_add(m.callsign, []).append(m.text)
	for x: Aircraft in l: x.controller = &"TWR"
	Bus.radio_message.connect(hear); go(150.0, func(): return calls.size() == 2); Bus.radio_message.disconnect(hear); ok(calls.size() == 2, "the queue does not call: %s" % [calls]); for s in calls.get("QUE2", []): ok(s.contains("in the line") or s.contains("behind the one"), "the second one says: " + s)

func taxi(cs: String, x: float, z := -220.0, hdg := 90.0, rw := "27L") -> Aircraft:
	var a := Kit.departure(cs, "A320", "", "SALTY", {"phase": P.TAXI_OUT, "assigned_runway": rw, "controller": &"GND", "has_clearance": true, "checked_in": true, "pos": Vector3(x, 0, z), "heading": hdg}); var r: Dictionary = Sim.execute(a, {"t": "TAXI", "runway": rw}); ok(r.ok, "%s cannot taxi: %s" % [cs, r.reason]); return a

# ------------------------------------------------------------------ small things on the screens
func _panels() -> void:
	start(); var toasts := []; var hear := func(t, _k): toasts.append(t)
	Bus.toast.connect(hear); var q := await panel("asde_gnd"); var c = q[0]; var keys := {}
	for d in c.controls(): for k in d.get("keys", [d]): if k.has("id"): keys[k.id] = k
	for id in ["use", "undo", "clear"]: toasts.clear(); keys[id].press.call(); ok(toasts.size() == 1, "the key '%s' without a drawn way says nothing" % id)
	Bus.toast.disconnect(hear); var a := on_final("BAN1", "A320", "27R", 1.0); var b := on_final("BAN2", "A320", "27R", 3.0); b.phase = P.LINED_UP; b.on_ground = true; b.pos = Vector3(0, 0, Airport.PAIRS["09L/27R"].z); c._scan()
	var far: String = c.banner.get("text", ""); a.pos = Airport.final_point("27R", 0.04); a.pos.y = 6.0; c._scan(); ok(c.banner.get("text", "").ends_with("is about to land"), "the banner says '%s', before that '%s'" % [c.banner.get("text", ""), far]); q[1].queue_free()
	q = await panel("voice_twr"); c = q[0]; var notes: int = c._notes.size(); c.hotline(&"TWR"); ok(c.says == "That is your own desk" and c._notes.size() == notes, "the line to the own desk: '%s'" % c.says); q[1].queue_free(); await wait()

# ------------------------------------------------------------------ turning off after the landing
func _exits() -> void:
	for wet in [0.0, 1.0]:
		for type in ["A320", "B738", "A321", "B763", "A333", "B789", "B77W", "B748"]:
			for rw in ["27R", "27L"]:
				Kit.fresh({"flow": "WEST"}); Sim.wx.wetness = wet; var a := on_final("EXT1", type, rw, 4.0); a.stand = "10" if type.begins_with("B7") else "5"; var d: Array = Sim.available_commands(a, &"TWR").filter(func(x): return x.t == "EXIT")
				var r: Dictionary = Sim.execute(a, d[0].cmd); ok(r.ok, "%s, %s, wet %.0f: the exit the computer suggests (%s) is refused" % [type, rw, wet, d[0].cmd.name])
				if rw != "27R" or not type in ["A320", "B738", "B77W"]: continue
				var said := []; var hear := func(m): if m.from == "PILOT": said.append(m.text)
				Bus.radio_message.connect(hear); Sim.execute(a, {"t": "LAND", "runway": rw}); var t := 0.0; while t < 240.0 and a.phase != P.VACATING: Sim.step(0.1); t += 0.1
				Bus.radio_message.disconnect(hear); ok(a.phase == P.VACATING and Sim.state_of(a).exit.name == d[0].cmd.name, "%s, wet %.0f: %s was suggested, it left at %s" % [type, wet, d[0].cmd.name, Sim.state_of(a).exit.get("name", "?")])
	# a runway that turns wet after the exit was agreed: the crew says so
	Kit.fresh(); var b := on_final("EXT2", "A320", "27R", 3.0); var st: Nav.AcState = Sim.state_of(b); st.exit_pref = Airport.exits("27R").filter(func(e): return e.hs)[0].name; var want: String = st.exit_pref; Sim.wx.wetness = 1.0; Sim.execute(b, {"t": "LAND", "runway": "27R"})
	var t2 := 0.0; while t2 < 200.0 and b.phase != P.LANDING_ROLL: Sim.step(0.1); t2 += 0.1
	ok(st.exit.get("name", "") != want and Radio.channels[&"TWR"].queue.any(func(x): return x.ac == b and str(x.get("data", {}).get("text", "")).contains(want)), "it rolls past %s without a word" % want)

# ------------------------------------------------------------------ nose to nose
func _stuck() -> void:
	Kit.fresh(); var a := taxi("NOS1", -300.0); var b := taxi("NOS2", 500.0, -220.0, 270.0, "09R"); var t := 0.0
	var on := func() -> Array: return Sim.alerts.keys().filter(func(k): return str(k).begins_with("stuck"))
	while t < 400.0 and a.request != &"STUCK" and b.request != &"STUCK": Sim.step(0.1); t += 0.1
	var s := a if a.request == &"STUCK" else b; ok(s.request == &"STUCK", "they never get stuck"); var tug := func() -> bool: return Sim.available_commands(s, &"GND").any(func(d): return d.label == "Pull back with a tug")
	Sim.execute(s, {"t": "ROGER"}); ok(s.request == &"STUCK" and tug.call(), "a polite Roger takes the tug away")
	Sim.execute(s, {"t": "HOLD_POSITION"}); for i in 15: Sim.step(0.1)
	ok(not "stuck%d" % s.id in on.call(), "told to hold, and the caution stays: %s" % [on.call()]); Sim.execute(s, {"t": "CONTINUE_TAXI"}); t = 0.0
	while t < 60.0 and s.request != &"STUCK": Sim.step(0.1); t += 0.1
	ok(s.request == &"STUCK" and tug.call(), "it still cannot move after Continue, and never calls again")

# ------------------------------------------------------------------ Approach
func _vector() -> void:
	Kit.fresh(); var a := inbound("VEC1", "A320", Vector3(18000, 1500, -14000), 90.0, {"ias": 210.0}); var st: Nav.AcState = Sim.state_of(a); st.lat = Nav.Lat.HEADING; st.hdg_after = 90.0; st.nag_t = 1.0; st.legs = []; a.request = &""; a.asg_heading = -1.0; st.never_vectored = true
	for i in 60: Sim.step(0.1)
	ok(a.request == &"VECTOR", "a crew asks for a heading and nobody sees it: '%s'" % a.request); ok(UiKit.request_text(a) == "Wants a heading to fly", "the words for it: " + UiKit.request_text(a)); st.nag_t = 1.0; Radio.channels[&"APP"].queue.clear(); st.last_call = 0.0
	for i in 60: Sim.step(0.1)
	ok(Radio.channels[&"APP"].queue.any(func(x): return x.ac == a), "it does not ask a second time"); Sim.execute(a, {"t": "HEADING", "hdg": 270.0, "turn": ""}); ok(a.request == &"", "it has its heading and still waits")
	var f := Airport.fix_pos("HARBR"); var via: String = Airport.ARR_FIXES.HARBR.via; var h := Units.bearing(f, Airport.fix_pos(via)); var b := inbound("DIR1", "A320", f - Units.dir(h) * 5000.0 + Vector3(0, 3000, 0), h); st = Sim.state_of(b)
	Sim.execute(b, {"t": "DIRECT", "fix": "HARBR", "then": "arrival"}); for i in 900: Sim.step(0.1)
	ok(st.lat == Nav.Lat.STAR and st.legs == [via] and b.direct_fix == "", "told to resume the arrival after HARBR it flies on with %s %s" % [st.lat, st.legs]); var c := inbound("DIR2", "A320", f - Units.dir(h) * 5000.0 + Vector3(0, 3000, 0), h); st = Sim.state_of(c)
	Sim.execute(c, {"t": "DIRECT", "fix": "HARBR", "then": "vectors"}); for i in 900: Sim.step(0.1)
	ok(st.lat == Nav.Lat.HEADING, "told to expect vectors it resumes the arrival")
