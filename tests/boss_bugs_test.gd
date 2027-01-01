extends RefCounted
## One short test for every bug that a review found in boss mode, so that none comes back. The names say what went wrong.
##   the first part works in the light rig (tests/boss_rig_test.gd), the second in the whole simulation, the third in the real game with the real desk and the real file:  --only=name  runs one of them
const Rig := preload("res://tests/boss_rig_test.gd")
const RIG := ["empty_chair", "missing_part", "tow_twice", "stopped_service", "key_and_check", "wrong_house", "helper_stays", "nobody_ill", "towed_by_the_clock", "nothing_to_load", "two_in_the_grass", "same_numbers"]
const REAL := ["towed_in_sight", "crossing_a_tow", "drone_sides", "own_plane", "gone_in_sight", "stops_on_it"]      # the whole simulation, every plane and every car in it
const GAME := ["continue_everything", "continue_long_job", "continue_at_a_station", "continue_other_part", "continue_runway", "continue_debt", "continue_tow", "stands_next_day", "start_in_the_dark", "flat_tyre_drives", "real_button", "leave_it_broken"]
const P := Aircraft.Phase
const TOW := "A plane is being towed here"
var fails := []; var now_ := ""; var tree: SceneTree; var main: Node3D
func ok(c: bool, t: String) -> void: if not c: fails.append("%s: %s" % [now_, t])
static func arg(n: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return ""

func run() -> Array:
	var only := arg("only"); tree = Engine.get_main_loop() as SceneTree; await tree.process_frame
	for t: String in RIG + REAL: if only == "" or only == t: now_ = t; await call(t); print("  ", t, ": looked at")
	if only == "" or GAME.has(only):
		RenderingServer.render_loop_enabled = false; var had: Dictionary = Settings.data.duplicate(true); Settings.set_v("boss/taught", true); _wipe()
		main = load("res://core/main.gd").new(); tree.root.add_child(main); for m in ["world", "airfield", "aircraft", "hud", "composer"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
		Game.world = null; await frames(6)
		for t: String in GAME: if only == "" or only == t: now_ = t; await call(t); Game.to_menu(); await frames(4); _wipe(); print("  ", t, ": looked at")
		Settings.set_v("boss/taught", had["boss/taught"]); main.queue_free(); await tree.process_frame; RenderingServer.render_loop_enabled = true
	return fails
func _wipe() -> void: Keep.erase(BossMode.PATH); Keep.erase(FreePlay.PATH)
func frames(n: int) -> void: for i in n: await tree.physics_frame
## Nothing new comes by itself: what is open is what the test has opened
func hush(b: BossBrain) -> void: b.director._next = 1e12; b.director._large = 1e12; b.director.left = 1e12; b.incidents._soon.clear(); b.phones.set("_next", 1e12)

# ================================================================== the whole simulation
func sim(over := {}) -> Array: var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "nothing"}.merged(over, true), false); hush(b); return [r, b]
## A plane in the grass beside the runway, everybody out, the experts are content: now it can be pulled away. In the whole simulation it has just landed
func in_the_grass(r: RefCounted, b: BossBrain) -> Dictionary:
	var l := []; r.until(func() -> bool: l.assign(Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.is_arrival and x.on_ground and x.phase == P.LANDING_ROLL and x.gs < 75.0)); return not l.is_empty(), 1500.0)
	if l.is_empty(): ok(false, "nobody lands in 25 minutes"); return {}
	var a: Aircraft = l[0]; var i := b.incidents.start("skid", {"ac_id": a.id, "how": "side"}); ok(not i.is_empty(), "the story does not begin"); if i.is_empty(): return {}
	var run: Dictionary = Airport.RWY[a.approach_runway if Airport.RWY.has(a.approach_runway) else b.w.landing()]; a.pos = (run.thr as Vector3) + Units.dir(run.hdg) * float(run.len) * 0.5 + Units.dir(run.hdg + 90.0) * 46.0; a.pos.y = 0.0; a.heading = run.hdg + 24.0
	a.gs = 0.0; if not r.light: Sim.state_of(a).v = 0.0; a.tags.driver = func(_a: Aircraft, _s: Variant, _d: float) -> void: pass      # as BossOpWorld.slide leaves it
	BossOpWorld.hold(a); r.go(4.0); var o: BossOp = b.ops.of(i); ok(o.on("stands"), "it is not off the runway"); o.d.low = 0; o.d.hurt = 0; for w: String in ["answered", "found", "sized", "counted", "released", "photos", "wants_photos"]: o.put(w)
	o.d.due = []; o.put("where", "room"); r.go(3.0); ok(o.d.phase == "clear", "it cannot be pulled away yet: %s" % o.d.phase)
	return {"i": i, "a": a, "o": o, "pair": str(i.ref.pair)}

## "We're taking it to stand 11", and it was gone in front of the window. Now it comes out of the grass behind the tug, along the taxiway, and stays where they said
func towed_in_sight() -> void:
	var q := await sim(); var r = q[0]; var b: BossBrain = q[1]; var x := in_the_grass(r, b); if x.is_empty(): r.stop(); return
	var a: Aircraft = x.a; var o: BossOp = x.o; ok(b.incidents.order(x.i.id, "boards", true).get("ok", false), "nobody may pull it out"); var t0 := Sim.time; var s := {"jump": 0.0, "fast": 0.0, "rolled": 0.0, "alone": 0.0, "early": false, "line": 0.0, "gone": false}; var was := a.pos; var back := a.pos.z
	while Sim.time - t0 < 2400.0 and a.phase != P.ARRIVED and not s.gone:
		r.step(); s.gone = Sim.by_id(a.id) == null; s.jump = maxf(s.jump, was.distance_to(a.pos)); was = a.pos
		if a.gs > 0.5: s.rolled += 0.1; s.fast = maxf(s.fast, a.gs * Units.MS_PER_KT); s.alone += 0.1 * float(not Sim.vehicles_mod.list.any(func(v: Dictionary) -> bool: return v.kind == "tug" and v.ac_id == a.id and v.pos.distance_to(a.pos) < 45.0))
		if (a.pos.z == back or Airport.pair_of(a.pos, 30.0) == x.pair) and not Sim.closed_runways.has(x.pair): s.early = true
		if o.on("towed") and s.line == 0.0: s.line = Sim.time - t0
	ok(not s.gone, "it vanishes at %s" % was.round()); ok(a.phase == P.ARRIVED, "it never comes to a stand: %s, %s" % [a.phase_name(), a.pos.round()]); ok(s.jump < 0.6, "it jumps %.0f m" % s.jump); ok(s.fast < 3.7, "%.1f m/s behind a tug" % s.fast)
	ok(s.rolled > 150.0 and s.alone < s.rolled * 0.1, "it rolls for %.0f s, and for %.0f s of them without a tug" % [s.rolled, s.alone]); ok(not s.early, "the runway is open while it still stands on it"); ok(s.line > 0.0, "nobody says that it is off the runway")
	var at := BossBrain.low(BossGates.place(a.stand)); var said := ""; for w: Dictionary in o.d.facts: if w.key == "where": said = w.text
	ok(said.contains(at), "they say '%s', and it stands at %s" % [said, at]); var id := a.id; r.go(90.0); ok(Sim.by_id(id) == null and LongStay.on(a.stand).get("reg", "") == a.reg, "the plane does not stay at %s" % at); r.stop()

## Somebody crossed the closed runway just there where the tug came along. Nose to nose, and no way back for either of them
func crossing_a_tow() -> void:
	var q := await sim(); var r = q[0]; var l := Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.phase == P.PARKED); var a: Aircraft = l[0]; var o: Aircraft = l[1]; var z: float = Airport.PAIRS["09R/27L"].z; Sim.closed_runways["09R/27L"] = "test"
	a.pos = Vector3(-1120.0, 0.0, z + 90.0); o.pos = Vector3(-930.0, 0.0, z); Sim.set_phase(a, P.HOLD_SHORT); Sim.set_phase(o, P.VACATING); ok(Sim.separation.crossing_advice(a, "09R/27L").ok, "nobody crosses a closed runway any more")
	o.tags.towed = true; ok(not Sim.separation.crossing_advice(a, "09R/27L").ok, "it may cross in front of the tug"); o.pos.x = 400.0; ok(Sim.separation.crossing_advice(a, "09R/27L").ok, "it waits for a tug that is a mile away"); Sim.closed_runways.clear(); r.stop()

## With the runway beside the drone closed everything went to the other one. Then there was no drone at the runway in use, and it opened again. A second later it was there again: 1500 times in an evening
func drone_sides() -> void:
	var q := await sim(); var r = q[0]; r.go(30.0); var arr: String = Sim.rwy_config.arr[0]; var d := Units.dir(Airport.RWY[arr].hdg); var p: Vector3 = Airport.RWY[arr].thr - d * 1500.0; r.f.start_drone(Vector2(p.x, p.z + 120.0 * signf(p.z - 1.0))); var n := 0; var was := str(Sim.rwy_config)
	for k in 90: r.go(1.0); if str(Sim.rwy_config) != was: n += 1; was = str(Sim.rwy_config)
	ok(Sim.closed_runways.has(Airport.RWY[arr].pair), "a drone in front of runway %s closes nothing" % arr); ok(n <= 2, "the runways change %d times in a minute and a half" % n); r.stop()

## The engines were on the road because of this plane, and it flew to another airport because the fire station was empty. Or it landed on the runway that nobody had prepared
func own_plane() -> void:
	var q := await sim(); var r = q[0]; var b: BossBrain = q[1]; var i := {}; r.until(func() -> bool: i.merge(b.incidents.start("skid"), true) if b.incidents.can("skid") else null; return not i.is_empty(), 900.0)
	ok(not i.is_empty(), "no plane can slide off"); if i.is_empty(): r.stop(); return
	var a: Aircraft = b.ops.of(i).plane(); a.emergency = ""; for t: Dictionary in r.f.trucks: t.state = "out"
	var ai: Variant = Sim.modules.ai_controllers; r.f.standing_by = 0; ok(not r.f.fire_cover_ok(a.perf().len), "the engines are all at home")
	ok(ai.covered(a), "there are not enough engines for the plane that they are out for"); a.approach_runway = ""; var w: String = "27L" if Sim.rwy_config.arr[0] in ["27R", "09L"] else "27R"; a.tags.want = w; ok(ai.approach.rwy_for(a) == w, "Approach brings it to %s, and everybody waits at %s" % [ai.approach.rwy_for(a), w]); r.stop()

## "They're going to Port Alder", and the plane was gone in front of the window
func gone_in_sight() -> void:
	var q := await sim(); var r = q[0]; var b: BossBrain = q[1]; var l := []; r.until(func() -> bool: l.assign(Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.phase == P.ARRIVAL and x.emergency == "")); return not l.is_empty(), 300.0); var a: Aircraft = l[0]; var was := a.pos
	b.w.leave(a, "we can't wait any longer"); r.go(5.0); ok(Sim.by_id(a.id) == a and a.pos.distance_to(was) < 900.0, "it vanishes"); ok(a.dest_name == "Port Alder", "everybody says Port Alder, and it flies to %s" % a.dest_name)
	var m: Array = Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.phase == P.ARRIVAL and x.emergency == "" and x != a); if m.size() > 1: m.sort_custom(func(x: Aircraft, y: Aircraft) -> bool: return x.pos.length() < y.pos.length()); b.w.divert(1, "test", m[0].callsign); ok(m[0].dest_name == "Port Alder", "they talk about %s, and another one leaves" % m[0].callsign)
	r.stop()

## "It's lying on its nose, across the runway", and it had taken the fast exit first and lay on the taxiway
func stops_on_it() -> void:
	var q := await sim(); var r = q[0]; var l := []; r.until(func() -> bool: l.assign(Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.is_arrival and x.phase == P.LANDING_ROLL and x.gs < 75.0)); return not l.is_empty(), 1500.0); ok(not l.is_empty(), "nobody lands"); if l.is_empty(): r.stop(); return
	var a: Aircraft = l[0]; BossOpWorld.halt(a); r.go(45.0); var at := a.pos; ok(a.gs < 0.1 and Airport.pair_of(a.pos, 14.0) != "", "it stands at %s with %.0f knots" % [at.round(), a.gs]); BossOpWorld.hold(a); r.go(60.0); ok(a.pos.distance_to(at) < 0.5, "it creeps on by %.0f m" % a.pos.distance_to(at))
	BossOpWorld.roll(a); ok(r.until(func() -> bool: return BossOpWorld.over_line(a), 300.0) > 0.0, "it never gets off the runway by itself: %s" % a.pos.round()); r.stop()

# ================================================================== the light rig
## One trouble led to two planes in the grass at once: the first one was a large story with another name
func two_in_the_grass() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var i := b.incidents.start("bridge"); var k := {}; for n in 90: if k.is_empty(): r.go(10.0); if b.ops.may("skid"): k = b.incidents.start("tyre_burst", {}, [i.id])
	ok(k.get("kind", "") == "skid", "a burst tire does not become the large story: %s" % k.get("kind", "nothing")); ok(not b.incidents.can("tyre_burst") and not b.incidents.can("long_landing"), "a second one can slide off while the first is still there"); r.stop()

## The small number of an incident stays what it was after loading: a large story came back with another one and took it away from its neighbor
func same_numbers() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for k: String in ["bridge", "bags", "drain", "lone_bag"]: if b.incidents.can(k): b.incidents.start(k)
	ok(b.incidents.list.size() == 4, "only %d are open" % b.incidents.list.size()); var n := 9
	for i: Dictionary in b.incidents.list: i.n = n; n -= 2
	b.incidents.list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.large and not y.large); for i: Dictionary in b.incidents.list: if i.large: i.n = 4
	b.incidents.list[1].n = 1
	var was: Dictionary = _numbers(b); var s: Dictionary = bytes_to_var(var_to_bytes(BossMemory.of(b))); r.stop(); q = await rig(); r = q[0]; b = q[1]; BossMemory.into(b, s); var now: Dictionary = _numbers(b)
	for k: String in was: ok(was[k] == now.get(k, 0), "%s was number %d and is number %d" % [k, was[k], now.get(k, 0)])
	r.stop()

func _numbers(b: BossBrain) -> Dictionary:
	var d := {}
	for i: Dictionary in b.incidents.list: d[i.kind] = i.n
	return d

## A crew that runs out of hours sits in a plane that the ramp has nothing to do with any more: whoever was told to hurry it stopped half way (the runner counts script errors)
func nothing_to_load() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; r.go(5.0); var l: Array = b.w.parked(); var a: Aircraft = l[0]; b.ramp.turns.erase(a.id)
	ok(not b.phones.requests.kinds.hours.act({"ref": {"cs": a.callsign}, "due": b.time + 600.0, "x": {}}, "ramp"), "the ramp hurries a plane it has nothing to do with"); r.stop()

## The same in the light rig: it is there until it stands at its stand, and the runway is shut until the tail is over the line
func towed_by_the_clock() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var x := in_the_grass(r, b); if x.is_empty(): r.stop(); return
	var a: Aircraft = x.a; var o: BossOp = x.o; ok(b.incidents.order(x.i.id, "boards", true).get("ok", false), "nobody may pull it out"); var t := r.until(func() -> bool: return o.on("rolls"), 900.0) as float; ok(t > 0.0, "it never rolls"); ok(Sim.by_id(a.id) == a and Sim.closed_runways.has(x.pair), "it is gone as soon as somebody pulls")
	t = r.until(func() -> bool: return o.on("towed"), 900.0); ok(t > 60.0, "it is over the line after %.0f s" % t); ok(Sim.by_id(a.id) == a, "it is over the line and gone"); ok(r.until(func() -> bool: return a.phase == P.ARRIVED, 1500.0) > 0.0, "it never comes to its stand"); r.stop()

func rig(over := {}) -> Array: var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "nothing"}.merged(over, true)); hush(b); return [r, b]

## Ingrid came back from her break and stood beside her empty chair for good
func empty_chair() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for id: String in ["elif", "jonas"]: b.staff.p[id].state = "away"
	ok(b.staff.rest("ingrid").get("sure", false), "nobody warns that Approach is empty then"); b.staff.rest("ingrid", 8.0, true); r.go(120.0); ok(b.staff.seat.APP == "", "her chair is not empty: %s" % b.staff.seat.APP)
	r.go(840.0); ok(b.staff.seat.APP == "ingrid", "Approach is '%s' a quarter of an hour later" % b.staff.seat.APP); ok(b.staff.p.ingrid.desk == "APP" and b.runways.possible() > 12, "possible %d an hour" % b.runways.possible())
	# and somebody who has sat down there while another was on his way gets up again
	b.staff.p.elif.state = "free"; b.staff.p.elif.place = "break"; b.staff.seat.APP = ""; b.staff.p.ingrid.desk = ""; b.staff.p.ingrid.state = "free"; b.staff.assign("elif", "APP", true); b.staff._sit("ingrid", "APP"); r.go(400.0)
	ok(b.staff.seat.APP == "elif" and b.staff.p.ingrid.desk == "" and b.staff.p.ingrid.state != "work", "two at one desk: %s, Ingrid %s" % [b.staff.seat.APP, b.staff.p.ingrid.state]); r.stop()

## A part that has run out could not be ordered from the desk, and it blocked every repair behind it
func missing_part() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for p: String in b.upkeep.stock: b.upkeep.stock[p] = 2
	b.upkeep.stock.oil = 0; b.upkeep.coming.clear(); var a := b.upkeep.plan("gen1", b.time); ok(not a.ok and a.get("sure", false), "he is not asked: %s" % a.text); ok(b.upkeep.coming.is_empty(), "it is ordered before he has said yes")
	a = b.upkeep.plan("gen1", b.time, "", true); ok(a.ok and b.upkeep.coming.size() == 1 and b.upkeep.coming[0].part == "oil", "the second press orders nothing: %s" % a.text)
	r.go(2400.0); ok(b.upkeep.stock.oil == 1, "it never arrives"); a = b.upkeep.plan("gen1", b.time, "", true); ok(a.ok and b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == "gen1"), "with the part there it still cannot be planned: %s" % a.text)
	b.upkeep.slots.clear(); b.upkeep.stock.oil = 0; b.upkeep.coming.clear(); var i := {"kind": "gen_stops", "_k": BossKinds.K.gen_stops, "_x": {}, "ref": {"pair": "", "end": "", "stand": "", "desk": ""}, "system": "gen1"}; b.upkeep.owe("gen1", "gen_stops", "Patched", i); var i2 := i.duplicate(); i2.kind = "deer"; i2._k = BossKinds.K.deer; b.upkeep.owe("lifts", "deer", "Patched", i2)
	r.go(1500.0); ok(not b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == "lifts").is_empty(), "the repair without a part blocks the next one"); r.stop()

## The second tow replaced the first, and its stand stayed closed for ever
func tow_twice() -> void:
	var q := await rig({"traffic": 0.9}); var r = q[0]; var b: BossBrain = q[1]; var l: Array = b.w.parked(["gate"]); l.sort_custom(func(x: Aircraft, y: Aircraft) -> bool: return x.sched_time > y.sched_time); var got := []
	for a: Aircraft in l:
		var c := b.gates.best("ac%d" % a.id, 6).filter(func(x: Dictionary) -> bool: return not got.any(func(g: Array) -> bool: return g[1] == x.stand)); if not c.is_empty() and got.size() < 3: got.append([a, c[0].stand])
	ok(got.size() == 3, "there are not three planes to tow"); if got.size() < 3: r.stop(); return
	ok(b.gates.tow("ac%d" % got[0][0].id, got[0][1]).ok, "the first tow is refused"); r.go(3.0); var a := b.gates.tow("ac%d" % got[1][0].id, got[1][1]); ok(not a.ok and a.get("sure", false), "nobody says that they are on their way to another one: %s" % a.text)
	ok(b.gates.tow("ac%d" % got[1][0].id, got[1][1], true).ok, "the second tow is refused"); ok(b.w.f.stands[got[0][1]].closed == "", "the stand of the first one is closed for nobody"); ok(b.w.f.stands[got[1][1]].closed != "", "the stand of the second one is not kept free")
	got[1][0].sched_time = Sim.time + 9000.0; got[1][0].tags.left = 9000.0; r.go(900.0); ok(got[1][0].stand == got[1][1], "the second one was not towed: %s, not %s" % [got[1][0].stand, got[1][1]])
	b.gates.tow("ac%d" % got[2][0].id, got[2][1], true); r.go(3.0); b.staff.go("tug", "break", Callable(), "sent away"); r.go(10.0)          # an incident takes the team away
	ok(not b.w.f.stands.values().any(func(s: Dictionary) -> bool: return s.closed == TOW), "a stand waits for a plane that nobody brings"); r.stop()

## Whoever was sent on a break took his service with him: "working" for the rest of the evening
func stopped_service() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; for p: String in b.upkeep.stock: b.upkeep.stock[p] = 3
	b.upkeep.plan("lines", b.time, "bea", true); var s: Dictionary = b.upkeep.slots[-1]; r.until(func() -> bool: return s.state == "working", 900.0); ok(s.state == "working", "the service does not begin: %s" % s.state)
	b.staff.rest("bea"); b.staff.rest("bea", 8.0, true); ok(s.state == "planned", "the bar stands on '%s' while she drinks coffee" % s.state); r.go(4200.0); ok(s.state == "done", "nobody has done it an hour later: %s" % s.state)
	# the other way: a job in an incident is given to somebody who is on a service
	for id: String in ["olav", "electric"]: b.staff.p[id].state = "away"
	b.upkeep.plan("chillers", b.time, "bea", true); var s2: Dictionary = b.upkeep.slots[-1]; r.until(func() -> bool: return s2.state == "working", 900.0); hush(b); var i := b.incidents.start("power_cut"); ok(not i.is_empty(), "no power cut"); if i.is_empty(): r.stop(); return
	var a := b.incidents.order(i.id, "send:gen", true); if not a.ok: a = b.incidents.order(i.id, "send:gen", true)
	ok(a.ok and b.staff.p.bea.task.get("way", "") == "send:gen", "she is not sent: %s" % a.text); ok(b.staff.p.bea.queue.any(func(t: Dictionary) -> bool: return t.has("slot") and t.slot == s2), "her service is forgotten"); r.go(3000.0); ok(s2.state == "done", "she does not go on with it: %s" % s2.state); r.stop()

## "Runway 27L is open again", and it stayed closed; and a check that ended opened what an accident had closed
func key_and_check() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var pair := "09R/27L"; var i := b.incidents.start("debris", {"pair": pair}); ok(i.stage == 0 and b.incidents.order(i.id, "close:rwy", true).ok and Sim.closed_runways.has(pair), "it cannot be closed")
	var a := b.runways.open(pair); ok(not a.ok and a.get("sure", false), "the key says '%s'" % a.text); ok(Sim.closed_runways.has(pair), "it is open before he has said yes")
	b.runways.close(pair, 1, "a check", true); r.go(90.0); ok(i.state == "closed" or Sim.closed_runways.has(pair), "the check is over, and planes land on what lies there"); ok(not b.runways.until.has(pair), "the check never ends")
	if i.state != "closed": ok(b.runways.open(pair, true).ok and not Sim.closed_runways.has(pair), "he has said yes twice, and it is closed")
	r.stop()

## The ambulance drove to the pump, again and again, and the hurt people waited
func wrong_house() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var pump := b.incidents.start("pump_stops"); var hurt := b.incidents.start("stand_fire"); pump.heat = 0.9; b.incidents.list.erase(pump); b.incidents.list.push_front(pump); var m := b.upkeep.spent
	var a := b.incidents.call_to("ambulance"); ok(a.ok, "nobody comes: %s" % a.text); ok(pump.services.is_empty(), "it drives to the pump"); ok(hurt.services.any(func(s: Dictionary) -> bool: return s.id == "ambulance"), "it does not drive to the hurt people"); a = b.incidents.call_to("ambulance"); ok(not a.ok, "a second one comes for nobody"); m = b.upkeep.spent
	for k in 3: b.incidents.call_to("town_fire")
	ok(pump.services.is_empty() and hurt.services.filter(func(s: Dictionary) -> bool: return s.id == "town_fire").size() <= 1 and b.upkeep.spent - m < 8.0, "three fire engines of the town, %.0f thousand" % (b.upkeep.spent - m)); r.stop()

## She helped at an empty desk until she fell off the chair, and one person kept two desks for good
func helper_stays() -> void:
	var q := await rig({"traffic": 0.2}); var r = q[0]; var b: BossBrain = q[1]; b.staff.help("TWR", "elif", true); r.go(200.0); ok(b.staff.helper.TWR == "elif", "she does not come"); b.staff.rest("elif", 8.0, true); ok(b.staff.helper.TWR == "", "she helps from the break room")
	r.go(700.0); b.staff.help("TWR", "elif", true); r.go(150.0); ok(b.staff.helper.TWR == "elif", "she leaves at once"); b.staff._load.TWR = 0.1; r.go(1200.0); ok(b.staff.helper.TWR == "", "she still helps where nothing happens")
	b.staff.join("DEL", "GND"); var who: String = b.staff.seat.GND; ok(b.staff.seat.DEL == who, "he does not take both"); var other: String = b.staff.reserves("GND").filter(func(c: Dictionary) -> bool: return c.desk == "")[0].id
	b.staff.assign(other, "GND", true, true); r.go(400.0); ok(b.staff.seat.GND == other and b.staff.seat.DEL == other, "the relief gets one of the two desks: %s" % b.staff.seat); r.go(3000.0); ok(b.staff.joined.DEL == "" and b.staff.seat.DEL != b.staff.seat.GND and b.staff.seat.DEL != "" and b.staff.seat.GND != "", "an hour later: %s, shared %s" % [b.staff.seat, b.staff.joined]); r.stop()

## "I feel ill", said by nobody: the person was never ill, and the desk never worse
func nobody_ill() -> void:
	var q := await rig(); var r = q[0]; var b: BossBrain = q[1]; var was := b.staff.error("TWR"); var i := b.incidents.start("desk_ill", {"desk": "TWR"}); var who: String = b.staff.seat.TWR
	ok(i.ref.person == who and b.staff.p[who].ill, "%s is not ill" % who); ok(b.staff.error("TWR") > was * 3.0, "he makes no more mistakes than before"); ok(b.incidents.start("desk_ill", {"desk": "TWR"}).is_empty(), "he falls ill twice"); b.staff.rest(who); r.go(5400.0); ok(not b.staff.p[who].ill, "he is never well again"); r.stop()

# ================================================================== the real game
func go(s: float) -> void:
	var sys: TowerSystems = main.mods.get("systems"); var air := AirportSystems.it; Sim.running = false
	for i in int(s * 10.0):
		Sim.step(0.1); if sys != null and i % 10 == 0: sys._sim_t = Sim.time; sys.advance(1.0)
		if air != null and i % 10 == 0: air._sim_t = Sim.time; air.advance(1.0)
		if BossMode.brain != null: BossMode.it.advance()
func desk(over := {}) -> BossBrain:
	_wipe(); BossMode.open({"day": Almanac.start_day("autumn"), "hour": 16.5, "weather": "fair", "traffic": 0.7, "day_speed": 1.0, "level": "normal", "first": false}.merged(over, true)); await frames(30); Sim.running = false; hush(BossMode.brain); go(4.0); return BossMode.brain
## Leave to the menu, and Continue
func again() -> BossBrain:
	ok(Game.free.save_now() == "", "it cannot be saved"); Game.to_menu(); await frames(4); ok(BossMode.resume() == "", "it cannot be continued"); await frames(30); Sim.running = false; hush(BossMode.brain); return BossMode.brain
func broken() -> Array: var l: Array = Game.building.faults.keys(); l.append_array(Game.field.faults.keys()); l.sort(); return l
func one(b: BossBrain, kind: String) -> Dictionary:
	for i: Dictionary in b.incidents.list: if i.kind == kind: return i
	return {}

## An incident that is not possible in a sound building was left out at Continue, without a word: the generator that has stopped, everything behind a power cut. And when somebody was ill, a second one fell ill.
## So every kind there is goes through the file once, six at a time. Planes are not kept; what was about a plane is settled
func continue_everything() -> void:
	var todo: Array = BossKinds.K.keys().filter(func(k: String) -> bool: return BossKinds.K[k].src != "plane" and k != "flat_tyre"); var all := todo.size(); var seen := 0; var weather := ["fair", "storm", "fog", "snow"]; var ill := func() -> Array: var l: Array = BossMode.brain.staff.p.keys().filter(func(id: String) -> bool: return BossMode.brain.staff.p[id].ill); l.sort(); return l
	todo.erase("power_cut"); todo.erase("gen_stops"); todo = ["power_cut", "gen_stops"] + todo
	for scene in 4:
		for part in 20:
			if todo.is_empty(): break
			var b: BossBrain = await desk({"weather": weather[scene]}.merged({"day": Almanac.start_day("winter")} if weather[scene] == "snow" else {})); var open := []
			for k: String in todo.duplicate():
				if open.size() >= 6: break
				if k == "gen_stops": go(60.0)                          # the generator has to run before it can stop
				if b.incidents.can(k) and not b.incidents.start(k).is_empty(): open.append(k); todo.erase(k)
			if open.is_empty(): break
			go(2.0); hush(b); var was := {}; for i: Dictionary in b.incidents.list: was[i.kind] = [i.stage, i.ref.stand, i.ref.desk, i.ref.machine]
			var sick: Array = ill.call(); b = await again(); var now := {}; for i: Dictionary in b.incidents.list: now[i.kind] = [i.stage, i.ref.stand, i.ref.desk, i.ref.machine]
			for k: String in was: seen += 1; ok(now.has(k), "%s is not open any more" % k); if now.has(k): ok(now[k] == was[k], "%s was %s and is %s" % [k, was[k], now[k]])
			ok(ill.call() == sick, "ill were %s and are %s" % [sick, ill.call()])
	print("  through the file: %d of %d kinds; never possible in the test: %s" % [seen, all, todo]); ok(seen >= all - 4, "only %d of %d kinds were tried" % [seen, all])

## A repair that had begun more than ten minutes before was forgotten at Continue
func continue_long_job() -> void:
	var b: BossBrain = await desk(); for p: String in b.upkeep.stock: b.upkeep.stock[p] = 3
	b.upkeep.plan("lines", b.time, "bea", true); for k in 40: if b.upkeep.slots[-1].state != "working": go(20.0)
	ok(b.upkeep.slots[-1].state == "working", "it does not begin"); b.upkeep.slots[-1].t0 = b.time - 1500.0; b = await again(); var l := b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == "lines"); ok(l.size() == 1 and l[0].state in ["planned", "walking", "working"], "it is forgotten: %s" % [l]); if l.is_empty(): return
	for k in 90: if l[0].state != "done": go(60.0); hush(b)
	ok(l[0].state == "done", "nobody goes on with it: %s" % l[0].state)

## Saved while the boss himself worked at a station: somebody has to sit there after Continue, and nobody who is ill
func continue_at_a_station() -> void:
	var b: BossBrain = await desk(); b.staff.p.elif.ill = true; b.staff.p.elif.desk = ""; b.staff.seat.TWR = "boss"; b = await again(); var who: String = b.staff.seat.TWR; ok(b.staff.p.has(who) and not b.staff.p[who].ill, "at Tower sits '%s'" % who); ok(b.staff.seat.values().all(func(w: String) -> bool: return w != ""), "an empty desk: %s" % b.staff.seat)

## After Continue the incident was about another server than the one that hung, and that one stayed broken for ever
func continue_other_part() -> void:
	for kind: String in ["server_hang", "bags", "ils", "lights", "server_hang"]:
		var b: BossBrain = await desk(); var before := broken(); var i := b.incidents.start(kind); if i.is_empty(): ok(false, kind + " does not begin"); continue
		var part: String = i._x.get("id", i._x.get("fault", "")); var was := broken(); b = await again(); var j := one(b, kind); ok(not j.is_empty(), "%s is not open any more" % kind); if j.is_empty(): continue
		ok(str(j._x.get("id", j._x.get("fault", ""))) == part, "%s was about %s and is about %s" % [kind, part, j._x]); ok(broken() == was, "%s: broken was %s and is %s" % [kind, was, broken()]); if kind == "server_hang": ok(j.ref.machine == part, "it speaks of %s" % j.ref.machine)
		go(8.0); b.incidents.real.mend(j, 0); go(90.0); ok(j.state == "closed", "%s: repaired, and still open" % kind); ok(not broken().has(part) or before.has(part), "%s: closed, and %s is still broken" % [kind, part])

## The runway that an incident had closed was open after Continue, with the thing still on it
func continue_runway() -> void:
	var b: BossBrain = await desk(); var i := b.incidents.start("debris"); var pair: String = i.ref.pair; b.incidents.order(i.id, "close:rwy", true); ok(Sim.closed_runways.has(pair), "it is not closed"); b = await again(); var j := one(b, "debris"); ok(not j.is_empty() and Game.field.debris.has(pair), "nothing lies there any more"); ok(Sim.closed_runways.has(pair), "it is open, and something lies on it")
	b.incidents.real.mend(j, 0); go(20.0); ok(j.state == "closed" and not Sim.closed_runways.has(pair), "it is swept, and stays closed")
	b = await desk(); i = b.incidents.start("long_landing"); if i.is_empty(): ok(false, "nobody lands too long"); return
	pair = i.ref.pair; b.incidents._stage(i, 1); b.incidents._stage(i, 2); i.heat = 0.6; ok(Sim.closed_runways.has(pair), "a plane stands beyond its end and it is open"); b = await again(); ok(Sim.closed_runways.has(pair), "a plane stands beyond its end, and after Continue it is open")

## The repair that was owed was only a sentence after Continue: "in good order again", and still broken
func continue_debt() -> void:
	var b: BossBrain = await desk(); var i := b.incidents.start("ils"); var part: String = i._x.fault; for k in 2: if i.state != "closed": b.incidents.order(i.id, "switch:tx", true)
	go(30.0); ok(b.upkeep.debts.size() == 1, "nothing is owed"); b = await again(); ok(b.upkeep.debts.size() == 1, "%d repairs are owed after Continue" % b.upkeep.debts.size()); ok(Game.field.faults.has(part), "%s is whole by itself" % part); if b.upkeep.debts.is_empty(): return
	for p: String in b.upkeep.stock: b.upkeep.stock[p] = 3
	var id: String = b.upkeep.debts[0].sys; b.upkeep.plan(id, b.time, "", true)
	for k in 60: if not b.upkeep.debts.is_empty(): go(60.0)
	ok(b.upkeep.debts.is_empty() and not Game.field.faults.has(part), "%s is serviced, and %s is still broken" % [id, part])

## The tow was not saved, its closed stand was
func continue_tow() -> void:
	var b: BossBrain = await desk({"traffic": 0.9}); var done := false
	for a: Aircraft in b.w.parked(["gate"]):
		var c := b.gates.best("ac%d" % a.id, 1); if not c.is_empty() and b.gates.tow("ac%d" % a.id, c[0].stand, true).ok: done = true; break
	ok(done, "nothing to tow"); go(2.0); var shut := func() -> Array: return Game.field.stands.keys().filter(func(s: String) -> bool: return Game.field.stands[s].closed == TOW)
	ok(shut.call().size() == 1, "its stand is not kept free"); b = await again(); ok(shut.call().is_empty(), "stand %s waits for a plane that nobody tows" % [shut.call()])

## Every evening that ended with fuel on the apron cost the airport a stand for ever
func stands_next_day() -> void:
	var b: BossBrain = await desk(); var i := b.incidents.start("fuel_spill"); b.incidents._stage(i, 1); b.incidents._stage(i, 2); b.incidents.order(i.id, "switch:fuel_stop", true); ok(Game.field.fuel_stop and Game.field.stands[i.ref.stand].closed != "", "it is not closed at all"); Game.free.come_back(22.0); await frames(30); Sim.running = false; hush(BossMode.brain); go(60.0)
	var l: Array = Game.field.stands.keys().filter(func(s: String) -> bool: return Game.field.stands[s].closed != "" and not BossMode.brain.gates.closed_until.has(s) and not BossMode.brain.incidents.list.any(func(x: Dictionary) -> bool: return x.ref.stand == s)); ok(l.is_empty(), "still closed the next time: %s" % [l]); ok(not Game.field.fuel_stop, "nobody gets fuel the next time")

## In a power cut the green key Start put the tower onto the dead line
func start_in_the_dark() -> void:
	var b: BossBrain = await desk(); b.incidents.start("power_cut"); go(60.0); var h := BossDeskTop.it.hand; var u: Building = Game.building; ok(not u.mains and Building.turning(u.gen), "the generator does not run"); var row := ""
	for r: Dictionary in b.systems.list(): if b.systems.controls(r.id).any(func(c: Dictionary) -> bool: return c.id == "transfer"): row = r.id
	ok(row != "", "no machine has the change-over"); h.system = row; h._switch("start"); go(10.0); ok(str(u.transfer) != "MAINS", "Start puts it onto the dead line"); ok(Building.turning(u.gen), "the generator is off")
	u.set_transfer("MAINS"); h._switch("start"); ok(str(u.transfer) == "GEN", "it stands on the dead line, and Start leaves it there: %s" % u.transfer)

## "A plane stands on the taxiway": no plane had a name, and none stood
func flat_tyre_drives() -> void:
	var b: BossBrain = await desk({"traffic": 0.9}); var i := {}
	for k in 60:
		if Sim.aircraft.any(func(a: Aircraft) -> bool: return a.phase in [Aircraft.Phase.TAXI_IN, Aircraft.Phase.TAXI_OUT] and a.gs > 6.0): i = b.incidents.start("flat_tyre"); if not i.is_empty(): break
		go(20.0); hush(b)
	ok(not i.is_empty(), "nobody taxies for twenty minutes"); if i.is_empty(): return
	var a: Aircraft = Sim.by_id(i.ref.ac_id); ok(a != null and i.ref.callsign == a.callsign, "it is about nobody: %s" % i.ref); if a == null: return
	var said := []; var ear := func(m: Dictionary) -> void: if m.get("callsign") == a.callsign: said.append(m.text)
	Bus.radio_message.connect(ear); go(25.0); var at := a.pos; go(60.0); Bus.radio_message.disconnect(ear); ok(not said.any(func(x: String) -> bool: return "continue taxi" in x.to_lower()), "with a flat tyre it is told to go on: %s" % [said])
	ok(a.pos.distance_to(at) < 1.0, "it rolls on, %.0f metres in a minute" % a.pos.distance_to(at)); var st: Variant = Sim.state_of(a); b.incidents._close(i, "Done"); ok(st != null and not st.hold_cmd, "the wheel is changed, and it may not go"); go(240.0); ok(Sim.by_id(a.id) == null or a.pos.distance_to(at) > 5.0 or a.phase != Aircraft.Phase.TAXI_OUT and a.phase != Aircraft.Phase.TAXI_IN, "it never moves again")

## He pressed the real button, and the incident asked him to press the button
func real_button() -> void:
	var b: BossBrain = await desk(); var d := BossDeskTop.it; var l := [b.incidents.start("fuel_spill"), b.incidents.start("stand_fire"), b.incidents.start("truck_crash")].filter(func(i: Dictionary) -> bool: return not i.is_empty()); ok(l.size() > 0, "nothing burns"); var was := l.map(func(i: Dictionary) -> float: return i._hold)
	d.lift_lid("fuel_stop", true); var c: Hw = d.controls.fuel_stop
	for k in 2:
		if Game.field.fuel_stop: break
		d.hand._kept.clear(); c._grace = 0.0; c.poll(false); c.use_at(); if c.pressed: c.release()
	ok(Game.field.fuel_stop, "the button does nothing"); go(3.0)
	for k in l.size(): if l[k]._ways.any(func(w: Dictionary) -> bool: return w.id == "switch:fuel_stop"): ok(l[k]._used.get("switch:fuel_stop", "") == "yes" and l[k]._hold < was[k], "%s does not notice it: %s, %.2f" % [l[k].kind, l[k]._used, l[k]._hold])
	var i := b.incidents.start("gen_stops"); if i.is_empty(): return
	Game.building.set_gen2_mode("RUN"); go(40.0); ok(i.state == "closed" or i._used.get("switch:gen2", "") == "yes", "the second generator runs, and it asks for the second generator")

## "Give the desk to Grace": the town stayed dark, the runway closed, and nothing ever happened again
func leave_it_broken() -> void:
	Game.free.open({"day": Almanac.start_day("autumn"), "hour": 9.0, "weather": "fair", "traffic": 0.5, "events": true, "day_speed": 1.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); await frames(20); Sim.running = false; var sys: TowerSystems = main.mods.get("systems"); var air := AirportSystems.it
	var state := func() -> Array: return [sys.trouble.enabled, air.trouble.enabled, air.hazards, Sim.events.enabled, bool(Sim.cfg.events)]
	var was: Array = state.call(); ok(was == [true, true, true, true, true], "before: %s" % [was]); BossMode.it.begin_here(); ok(BossMode.brain != null, "he is not the boss"); if BossMode.brain == null: return
	var b := BossMode.brain; hush(b); go(5.0); ok(state.call() != was, "his desk does not take over"); b.incidents.start("power_cut"); var i := b.incidents.start("debris"); b.incidents.order(i.id, "close:rwy", true); b.runways.close(Airport.PAIRS.keys().filter(func(p: String) -> bool: return p != i.ref.pair)[0], 0, "Closed by the boss", true); b.gates.close(Airport.stands.keys()[3], 30, "Out of use"); go(20.0); ok(not Game.building.mains and Sim.closed_runways.size() == 2, "nothing is broken to begin with")
	BossMode.it.leave(); await frames(3); ok(BossMode.brain == null, "he is still the boss"); ok(state.call() == was, "tower, airport, hazards, events, plan: %s" % [state.call()]); go(600.0); ok(Game.building.mains, "the town is dark"); ok(Sim.closed_runways.is_empty() or str(Sim.events.current.get("kind", "")) == "debris" and Sim.closed_runways.values() == ["debris"], "closed for ever: %s, %s" % [Sim.closed_runways, Sim.events.current])      # something new may have fallen on a runway in those ten minutes; ok(Game.field.stands[Airport.stands.keys()[3]].closed == "", "the stand stays closed")
