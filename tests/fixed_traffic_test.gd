extends RefCounted
## What the bug hunt of 31 December found in the traffic, on the apron, in the report after an accident and in saved airports: each check fails without its repair.
## --only=closed,tugs,cars,engines,glide,tow,pull,speed,tape,heli,student,saved,land,cover,round
const Kit := preload("res://tests/flight_kit_test.gd")
const Recorder := preload("res://inquiry/recorder.gd")
const Finding := preload("res://inquiry/finding.gd")
const Stage := preload("res://inquiry/replay_stage.gd")
const P := Aircraft.Phase
const SOUTH := "09R/27L"
class FakeMain extends Node3D:
	var mods := {}
	var args := {}
var fails := []
var tree: SceneTree

func ok(c: bool, what: String) -> void: if not c and not what in fails: fails.append(what)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var only := ""; for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.substr(7)
	for f in [_closed, _tugs, _cars, _engines, _glide, _tow, _pull, _speed, _tape, _heli, _student, _saved, _land, _cover, _round]:
		var nm: String = f.get_method().trim_prefix("_"); if only != "" and not nm in only.split(","): continue
		var n := fails.size(); var t0 := Time.get_ticks_msec(); await f.call(); print("  %-10s %s  %.1f s" % [nm, "ok" if fails.size() == n else "FAILED", (Time.get_ticks_msec() - t0) / 1000.0])
	return fails

## An airport with all its modules and no traffic of its own.
func world(mine := [], more := {}) -> void:
	var c := {"seed": 7, "hour": 10.0, "weather": "clear", "traffic": 0.0, "minutes": 100000.0, "flow": "WEST", "events": false, "dynamic_weather": false, "modules": true}; c.merge(more, true)
	Game.config = Game.DEFAULT_CONFIG.duplicate(true); Game.config.merge(c, true); Game.staffing = {}
	for p in Airport.POSITIONS: Game.staffing[p] = "PLAYER" if String(p) in mine else "AI"
	Sim.reset(c); Sim.set_process(false); Sim._radio_steps = Radio.has_method("step")
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
func go(sec: float, until := func(): return false) -> bool:
	var t := 0.0
	while t < sec: Sim.step(0.1); t += 0.1; if until.call(): return true
	return false
## The planes of this suite have numbers far away from those of the traffic (sim/flight_plans.gd counts by itself): two with the same number would share one state.
var number := 9000
func arr(cs: String, type: String, fix: String, stand := "", o := {}) -> Aircraft: number += 1; o["id"] = number; return Kit.arrival(cs, type, fix, stand, o)
func dep(cs: String, type: String, stand: String, fix := "SALTY", o := {}) -> Aircraft: number += 1; o["id"] = number; return Kit.departure(cs, type, stand, fix, o)
func taxi(cs: String, x: float, hdg := 90.0, rw := "27L") -> Aircraft:
	var a := dep(cs, "A320", "", "SALTY", {"phase": P.TAXI_OUT, "assigned_runway": rw, "controller": &"GND", "has_clearance": true, "checked_in": true, "pos": Vector3(x, 0, -220), "heading": hdg}); var r: Dictionary = Sim.execute(a, {"t": "TAXI", "runway": rw}); ok(r.ok, "%s cannot taxi: %s" % [cs, r.reason]); return a
func order(a: Aircraft, p: StringName, t: String) -> Dictionary: var l: Array = Sim.available_commands(a, p).filter(func(d): return d.t == t); return l[0] if not l.is_empty() else {}
func shut(pair: String) -> void: Sim.closed_runways[pair] = "works"; Sim.ai.closed[pair] = "works"; Sim.set_runway_config({"arr": ["27R"], "dep": ["27R"]})

# ------------------------------------------------------------------ a runway closes while planes are on their way to it
func _closed() -> void:
	world(); var a := taxi("SHU1", 1100.0); var b := taxi("SHU2", -300.0); go(300.0, func(): return a.phase == P.HOLD_SHORT); a.controller = &"TWR"; shut(SOUTH)
	go(300.0, func(): return a.assigned_runway == "27R" and b.assigned_runway == "27R"); ok(a.assigned_runway == "27R", "the one at the line of the closed runway waits there"); ok(b.assigned_runway == "27R", "the one on its way drives on to the closed runway")
	go(1500.0, func(): return not a.on_ground and not b.on_ground); ok(not a.on_ground and not b.on_ground, "with colleagues they never take off: %s, %s" % [a.phase_name(), b.phase_name()])
	world(["GND", "TWR"]); a = taxi("SHU3", 1100.0); go(300.0, func(): return a.phase == P.HOLD_SHORT); Sim.execute(a, {"t": "CONTACT", "pos": &"TWR"}); go(30.0); var said := []; var hear := func(m): if m.from == "PILOT": said.append(m.text)
	Bus.radio_message.connect(hear); shut(SOUTH); go(40.0); ok(a.request == &"HANDOFF" and order(a, &"TWR", "CONTACT").get("primary", false), "Tower does not see that it needs a new way: '%s'" % a.request); ok(said.any(func(t): return "closed" in t), "the crew does not say why it calls: %s" % [said])
	Sim.execute(a, {"t": "CONTACT", "pos": &"GND"}); go(40.0); Bus.radio_message.disconnect(hear); ok(a.request == &"TAXI", "Ground does not hear that it needs a new way: '%s'" % a.request)
	var d := order(a, &"GND", "TAXI"); ok(d.get("enabled", false) and d.get("primary", false), "Ground cannot give it a new way: %s" % d.get("reason", "")); if not d.is_empty(): var r: Dictionary = Sim.execute(a, d.cmd); ok(r.ok and a.assigned_runway == "27R", "the new way is refused: %s" % r.reason); ok(a.request == &"", "it asks again although it has its way")
	ok(go(900.0, func(): return a.phase == P.HOLD_SHORT or a.request == &"CROSS"), "it does not reach the other runway: %s" % a.phase_name())

# ------------------------------------------------------------------ tugs at the gate
func _tugs() -> void:
	world(["GND"]); var l := []; var n := 0
	for s in ["5", "7", "9", "12"]: n += 1; l.append(dep("TUG%d" % n, "A320", s, "SALTY", {"controller": &"GND", "has_clearance": true, "checked_in": true, "assigned_runway": "27L", "sched_time": 5000.0}))
	go(2.0); for a in l: Sim.execute(a, order(a, &"GND", "PUSHBACK").get("cmd", {"t": "PUSHBACK", "face": "E"}))
	var jump := 0.0; var over := 0; var was := {}; var hooked := {}; var t := 0.0
	while t < 700.0:
		Sim.step(0.1); t += 0.1
		for v in Sim.vehicles_mod.list:
			if v.kind != "tug": continue
			if was.has(v.id): jump = maxf(jump, was[v.id].distance_to(v.pos))
			was[v.id] = v.pos
			for a: Aircraft in l:
				if a.phase == P.PUSHBACK and v.ac_id == a.id and v.state == "push": hooked[a.id] = true
				if a.phase in [P.TAXI_OUT, P.HOLD_SHORT] and a.gs > 1.0 and inside(v, a): over += 1
		for a: Aircraft in l: if a.phase == P.PUSHBACK and a.request == &"TAXI": Sim.execute(a, order(a, &"GND", "TAXI").cmd)
	ok(hooked.size() == 4, "%d of 4 planes were pushed by a tug" % hooked.size()); ok(jump < 6.0, "a tug jumps %.0f m" % jump); ok(over == 0, "a plane drives over its tug for %.1f s" % (over * 0.1)); ok(l.all(func(a): return a.phase in [P.TAXI_OUT, P.HOLD_SHORT]), "not all got away: %s" % [l.map(func(a): return a.phase_name())])

## Is this car inside the body of the plane?
func inside(v: Dictionary, a: Aircraft) -> bool:
	var f := Units.dir(a.heading); var q: Vector3 = v.pos - a.pos; var t: Dictionary = a.perf(); var along := q.dot(f); return along < t.nose - 1.0 and along > t.nose - t.len + 1.0 and absf(q.x * -f.z + q.z * f.x) < t.fus_d * 0.5 + 0.8

## Cars that are sent on from a stand do not drive through the plane next door.
func _cars() -> void:
	world([], {"traffic": 0.7}); var hit := {}; var most := 0.0; var who := ""; var t := 0.0
	while t < 1500.0:
		Sim.step(0.1); t += 0.1
		for v in Sim.vehicles_mod.list:
			if not v.kind in ["baggage", "fuel", "bus"] or v.path.is_empty(): continue
			for a in Sim.aircraft: if a.phase == P.PARKED and a.id != v.ac_id and inside(v, a): hit[v.id] = hit.get(v.id, 0.0) + 0.1; if hit[v.id] > most: most = hit[v.id]; who = "%s at %s, stand %s" % [v.kind, v.pos.round(), a.stand]
	var v: GroundVehicles = Sim.vehicles_mod; for l: float in v._lanes: for dx in [-3.0, 3.0]: var pts: Array = v._to_road(Vector3(l + dx, 0, -66.0)); ok(absf(pts[0].x - l) < 1.0, "a car beside its lane at %d drives to the one behind the neighbour" % l)
	print("    cars inside parked planes: %.1f s, %s" % [most, who])
	ok(most < 0.25, "cars drive through parked planes for %.1f s: %s" % [most, who])

func _engines() -> void:
	world(["GND", "TWR"]); var l := [taxi("WAY1", -500.0), taxi("WAY2", 100.0), taxi("WAY3", 500.0)]; go(6.0); for a in l: Sim.execute(a, {"t": "HOLD_POSITION"})
	go(20.0); var hit := 0; var there := false; Sim.vehicles_mod.alert(null, 3); var t := 0.0
	while t < 600.0:
		Sim.step(0.1); t += 0.1; there = there or Sim.vehicles_mod.trucks_ready(); if absf(t - 300.0) < 0.05: Sim.vehicles_mod.recall()
		for v in Sim.vehicles_mod.list: if v.kind == "fire": for a in l: hit += int(inside(v, a))
	ok(there, "the engines do not arrive"); ok(hit < 10, "engines are inside waiting planes for %.1f s" % (hit * 0.1)); ok(Sim.vehicles_mod.list.all(func(v): return v.kind != "fire" or v.state == "idle"), "not all engines came home")

# ------------------------------------------------------------------ no engine any more
func _glide() -> void:
	for x in [["C172", 3000.0, 4.5], ["AT76", 6000.0, 4.5], ["B738", 8000.0, 8.5]]:
		world(["APP"]); var a := arr("GLI1", x[0], "HARBR", "", {"pos": Vector3(20.0 * 1852.0, Units.y_from_alt(x[1]), -16.0 * 1852.0), "heading": 60.0, "track": 60.0, "ias": 110.0 if x[0] == "C172" else 210.0, "gs": 200.0, "checked_in": true, "asg_heading": 60.0, "asg_alt": x[1]}); a.fuel_min = 12.0
		go(2.0); ok(Sim.events.trigger("fuel", {"ac": a}), "no story about fuel"); go(30.0); a.fuel_min = 0.0; var at := []; var crash := func(c, _b, p): if c == a: at.append(p)
		Bus.crash.connect(crash); var calls := []; var hear := func(m): if m.from == "PILOT": calls.append(m.text)
		Bus.radio_message.connect(hear); go(45.0); var low := a.vs; ok(at.is_empty(), "%s: it is lost after 45 s at %d feet" % [x[0], a.alt()]); go(1500.0, func(): return not at.is_empty()); Bus.crash.disconnect(crash); Bus.radio_message.disconnect(hear)
		ok(not at.is_empty() and at[0].y < 12.0, "%s: it is lost in the air, at %s" % [x[0], at]); ok(absf(absf(low) - x[2] * 196.85) < 260.0, "%s: it goes down with %d feet a minute" % [x[0], low]); ok(calls.any(func(t): return "going down" in t), "%s: nobody says where it goes down" % x[0]); Sim.crashed = false
	# close to the runway it still arrives
	world(["TWR"]); var f := Airport.final_point("27R", 4.5); f.y = Units.y_from_alt(1500.0); var b := arr("GLI2", "A320", "HARBR", "5", {"phase": P.FINAL, "pos": f, "heading": 270.0, "track": 270.0, "ias": 150.0, "gs": 150.0, "controller": &"TWR", "checked_in": true, "approach_runway": "27R", "approach_kind": "ILS", "assigned_runway": "27R", "established": true}); b.fuel_min = 12.0
	go(1.0); Sim.events.trigger("fuel", {"ac": b}); go(4.0); b.fuel_min = 0.0; b.cleared_land = true; go(400.0, func(): return b.phase == P.LANDING_ROLL or b.phase == P.CRASHED); ok(b.phase == P.LANDING_ROLL, "four miles out on the glide path it does not reach the runway: %s" % b.phase_name()); Sim.crashed = false

# ------------------------------------------------------------------ a plane that cannot move is pulled away
func _tow() -> void:
	world([], {"traffic": 0.25}); go(1.0); var f := Airport.final_point("27R", 6.0); f.y = Airport.glide_y(6.0 * 1852.0); var a := arr("TOW1", "A320", "HARBR", Sim.traffic.pick_stand("A320"), {"phase": P.FINAL, "pos": f, "heading": 270.0, "track": 270.0, "ias": 145.0, "gs": 145.0, "controller": &"TWR", "checked_in": true, "approach_runway": "27R", "approach_kind": "ILS", "assigned_runway": "27R", "established": true, "airline": "MBA", "reg": "N214MB"})
	go(1.0); ok(Sim.events.trigger("gear", {"ac": a, "real": true}), "no story about the wheels"); var c: Dictionary = Sim.events.current; ok(go(2500.0, func(): return a.on_ground), "it never lands"); var was := a.pos; var jump := 0.0; var gone := ""; var alone := 0.0; var pulled := 0.0; var t := 0.0; var opened := -1.0
	while t < 5400.0 and Sim.aircraft.has(a):
		Sim.step(0.1); t += 0.1; if not Sim.aircraft.has(a): break
		jump = maxf(jump, was.distance_to(a.pos) if a.gs < 40.0 else 0.0)
		if c.step == "tow" and a.gs > 0.5:
			pulled += 0.1; if not Sim.vehicles_mod.list.any(func(v): return v.kind == "tug" and v.pos.distance_to(a.pos) < 30.0 and v.ac_id == a.id): alone += 0.1
		if opened < 0.0 and pulled > 0.0 and not Sim.closed_runways.has("09L/27R"): opened = t
		was = a.pos; gone = "%s at %s, on the runway: %s" % [a.phase_name(), a.pos, Airport.pair_of(a.pos)]
	ok(pulled > 5.0, "nothing pulls it: %s, step %s" % [gone, c.step]); ok(alone < 1.0, "it rolls %.0f s without a tug" % alone); ok(jump < 3.0, "it jumps %.0f m" % jump); ok(Airport.pair_of(was) == "", "it is gone from the runway in one moment: " + gone); ok(opened > 0.0, "the runway never opens again")
	ok(not Sim.aircraft.has(a) and LongStay.on(a.stand).get("reg", "") == "N214MB", "it does not stay on its stand: %s, %s, %s" % [gone, a.stand, LongStay.on(a.stand)])

## Nose to nose: the one that is pulled back has a tug.
func _pull() -> void:
	world(["GND"]); var a := taxi("NOS1", -300.0); var b := taxi("NOS2", 500.0, 270.0, "09R"); go(400.0, func(): return a.request == &"STUCK" or b.request == &"STUCK"); var s := a if a.request == &"STUCK" else b; var p := s.pos
	var r: Dictionary = Sim.execute(s, {"t": "PUSHBACK", "face": ""}); ok(r.ok, "no tug for it: %s" % r.reason); var t := 0.0; var without := 0; var moved := 0
	while t < 400.0 and Sim.state_of(s).pull_to >= 0.0:
		var q := s.pos; Sim.step(0.1); t += 0.1; if q.distance_to(s.pos) < 0.01: continue
		moved += 1; if not Sim.vehicles_mod.list.any(func(v): return v.kind == "tug" and v.pos.distance_to(s.pos) < 25.0 and v.state == "push"): without += 1
	ok(moved > 20 and s.pos.distance_to(p) > 15.0, "it is not pulled back: %.0f m" % s.pos.distance_to(p)); ok(without < 3, "it rolls back by itself for %.1f s of %.1f, after %.0f s" % [without * 0.1, moved * 0.1, t])

# ------------------------------------------------------------------ 250 knots below 10,000 feet
func _speed() -> void:
	world(["APP"]); var l := []; var i := 0; var most := 0.0; var who := ""
	for ty in ["A320", "B738", "B77W", "A333", "C56X", "E75L"]:
		if not AircraftTypes.T.has(ty): continue
		for fx in ["HARBR", "KELPP"]: i += 1; var h := 60.0 * i; l.append(arr("SPD%d" % i, ty, fx, "", {"pos": Units.dir(h) * 34.0 * 1852.0 + Vector3(0, Units.y_from_alt(11000.0 + 600.0 * (i % 5)), 0), "heading": h + 180.0, "track": h + 180.0, "ias": 280.0 if i % 2 == 0 else 250.0, "gs": 300.0, "checked_in": true, "asg_alt": 5000.0, "asg_heading": fposmod(h + 180.0, 360.0)}))
	for k in 4000:
		Sim.step(0.1)
		for a: Aircraft in l: if a.is_airborne() and a.alt() < 9990.0 and a.ias > most: most = a.ias; who = "%s at %d feet" % [a.type, a.alt()]
	ok(most > 200.0 and most < 261.0, "%d knots below 10,000 feet: %s" % [most, who])

# ------------------------------------------------------------------ the tape, the report and the film of an accident
func _tape() -> void:
	Kit.fresh({"hour": 17.7, "date": {"year": 2027, "month": 1, "day": 12}}); var r := Recorder.new(); r.attach(); var a := arr("TAP1", "A320", "HARBR", "", {"pos": Vector3(-20000, 2500, 30000), "heading": 180.0, "track": 180.0, "ias": 220.0, "gs": 220.0, "checked_in": true, "asg_heading": 180.0, "asg_alt": 8000.0})
	Sim.wx.ceiling_ft = 3000.0; Sim.wx.cover = 0.25; Sim.wx.vis_sm = 10.0; Sim.wx.precip_rate = 0.7
	for i in 50: Sim.step(0.1); r.tick()
	a.emergency = "fuel"; Bus.emergency_started.emit(a, "fuel"); var t0: float = Sim.time
	for i in 7000: Sim.step(0.1); if i % 2 == 0: r.tick(); if i % 600 == 0: a.asg_heading = fposmod(a.asg_heading + 90.0, 360.0)
	var hit := {"kind": "crash", "a": a.id, "b": -1, "t": Sim.time, "pos": a.pos, "d": 0.0, "h": 0.0, "v": 0.0, "staffing": Game.staffing.duplicate()}; r.finish(); r.detach(); var f: Dictionary = Finding.make(r.snapshot(), hit)
	ok(not "No controller caused" in f.headline, "700 s after its call for fuel nobody is to blame: " + f.headline); ok(f.shares.you > 0.2, "kept waiting by the player, and he has no part in it: %s" % [f.shares]); var call: Array = f.chain.filter(func(c): return "declared an emergency" in c.text); ok(call.size() == 1 and absf(call[0].t - t0) < 5.0, "the hour of its call is wrong: %s" % [call])
	var eyes: String = " ".join(f.saw.map(func(s): return s.text)); ok(not "In cloud" in eyes, "in cloud under a few clouds: " + eyes); ok("ark" in eyes, "an hour after sunset it is not dark: " + eyes)
	# a clip has the weather of its own hour
	var tape: Dictionary = r.rec.weather_at(Sim.time); if not (Stage as GDScript).get_script_method_list().any(func(m): return m.name == "_sky"): ok(false, "a film shows the weather of now"); return
	var now := WeatherState.from_preset("fog"); var stage: Variant = Stage; var w: WeatherState = stage._sky(now, tape); ok(w != now and w.vis_sm == 10.0 and absf(w.precip_rate - 0.7) < 0.01 and w.temp_c == now.temp_c and now.vis_sm < 5.0, "the weather of the film: vis %.1f rain %.1f" % [w.vis_sm, w.precip_rate])

# ------------------------------------------------------------------ the helicopter and its pad
func _heli() -> void:
	for e in LongStay.EXTRA: ok(Vector2(e[1] - HeliView.PAD.x, e[2] - HeliView.PAD.z).length() > 11.0 + AircraftTypes.get_type(e[0]).span * 0.5 + 8.0, "%s stands with its wing over the pad" % e[0])
	var v: Variant = HeliView.make(Color.RED, Color.WHITE); tree.root.add_child(v); if not v.has_method("move_to"): ok(false, "the helicopter jumps once a second"); v.queue_free(); return
	Kit.fresh(); v.move_to(Vector3(0, 100, 0), Vector3.ZERO); var most := 0.0; var was: Vector3 = v.position
	for s in range(1, 6):
		v.move_to(Vector3(60.0 * s, 100, 0), Vector3(0, 0.1 * s, 0))
		for i in 10: Sim.step(0.1); v._process(0.1); most = maxf(most, was.distance_to(v.position)); was = v.position
	ok(most < 7.0 and v.position.x > 290.0, "the helicopter moves %.0f m in a tenth of a second, to %s" % [most, v.position]); v.queue_free()

func _student() -> void:
	var s := AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false)
	for x in [[1, 18.5, false], [1, 7.2, false], [1, 12.0, true], [6, 18.5, true]]:
		Game.start_shift({"seed": 11, "hour": x[1], "date": {"year": 2027, "month": x[0], "day": 12}, "weather": "clear", "traffic": 0.2, "minutes": 90.0, "flow": "WEST", "events": false, "dynamic_weather": false, "living": true, "title": "Test", "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}); Sim.set_process(false); Life.it.director.close(); Life.it.parts.erase(Life.it.director); Sim.step(0.1); s.advance(0.1)
		var fine: bool = Sim.wx.is_vmc(); ok(Life.it.others.start_student() == x[2] or not fine, "month %d, %.1f o'clock: a student %s" % [x[0], x[1], "stays at home by day" if x[2] else "flies by eye in the dark"])
	Game.to_menu(); s.queue_free(); await tree.process_frame

# ------------------------------------------------------------------ a saved airport, and a clock that runs at another speed
func _saved() -> void:
	var fp: FreePlay = Game.free; var path := fp.path; fp.path = "user://fixed_traffic.json"; Keep.erase(fp.path); var was: Node = Game.main; var main := FakeMain.new(); tree.root.add_child(main); Game.main = main
	var ap := AirportSystems.new(); main.mods["field"] = ap; main.add_child(ap); var sys := TowerSystems.new(); main.mods["systems"] = sys; main.add_child(sys); await tree.process_frame
	var open := func(o: Dictionary) -> void: fp.open({"day": 20728, "hour": 7.0, "weather": "fair", "traffic": 0.45, "events": false, "day_speed": 4.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}.merged(o, true))
	# planes that sleep until the morning
	open.call({"hour": 0.5}); go(20.0); var sleep := Sim.aircraft.filter(func(a): return a.phase == P.PARKED and not a.is_arrival and a.sched_time > Sim.time + 3600.0 and Sim.clock_at(a.sched_time) > 5.0 and Sim.clock_at(a.sched_time) < 9.0); var at := {}
	for a in sleep: at[a] = Sim.clock_at(a.sched_time)
	ok(sleep.size() > 2, "nobody sleeps here: %d" % sleep.size()); Sim.set_day_speed(1.0); var worst := 0.0; for a in sleep: worst = maxf(worst, absf(Sim.clock_at(a.sched_time) - at[a]))
	ok(worst < 0.05, "at another speed of the clock the first planes leave %.1f hours too early" % worst); Sim.set_day_speed(8.0); worst = 0.0; for a in sleep: worst = maxf(worst, absf(Sim.clock_at(a.sched_time) - at[a])); ok(worst < 0.05, "at speed 8 the first planes are %.1f hours late" % worst)
	# the event of the day, the lights and the letter come back
	for d in 60: # a day with a cause of some hours
		open.call({"day": 20728 + d, "hour": 5.0}); if fp.today.get("from", 0.0) > 0.0 and fposmod(fp.today.from, 24.0) > 8.0 and fposmod(fp.today.from, 24.0) < 18.0: break
	var x: Dictionary = fp.today.duplicate(true); ok(not x.is_empty(), "sixty days without a cause")
	if not x.is_empty(): open.call({"day": int((x.from - 0.3) / 24.0), "hour": fposmod(x.from - 0.3, 24.0)}); Sim.day_no = int(lerpf(x.from, x.to, 0.75) / 24.0); Sim.hour = fposmod(lerpf(x.from, x.to, 0.75), 24.0)
	Game.lighting.rwy[SOUTH] = 1 if Game.lighting.rwy[SOUTH] != 1 else 4; Game.lighting.auto = false; var lamp: int = Game.lighting.rwy[SOUTH]; Sim.publish_atis("K"); var id := str(fp.today.get("id", "")); ok(id == x.get("id"), "the day has another cause at another hour")
	ok(fp.save_now() == "", "cannot save"); Game.to_menu(); ok(fp.resume() == "", "cannot open it again"); ok(str(fp.today.get("id", "")) == id, "the cause of the day '%s' is gone in its second half: '%s'" % [id, fp.today.get("id", "")])
	ok(Game.lighting.rwy[SOUTH] == lamp and not Game.lighting.get("auto", false), "the lights are on step %s again, not %d" % [Game.lighting.rwy[SOUTH], lamp]); ok(Sim.atis.letter == "K", "information Kilo has become %s" % Sim.atis.letter)
	Game.to_menu(); Keep.erase(fp.path); fp.path = path; Game.main = was; main.queue_free(); await tree.process_frame

# ------------------------------------------------------------------ the ground under the least heights
var sky := {}      # two degrees of direction -> how high the range stands there, seen from the top room
func skyline(p: Vector3) -> void:
	var q := floori(rad_to_deg(atan2(p.x, -p.z)) / 2.0) * 2; sky[q] = maxf(sky.get(q, -9.0), rad_to_deg(atan2(p.y - 81.5, Vector2(p.x, p.z).length())))
func _land() -> void:
	Kit.fresh(); var cells := {}; var d: WorldData = load("res://assets/world/world.res"); var worst := {}; var top := 0.0; var where := Vector3.ZERO
	for k: String in d.meshes:
		if not k.begins_with("terrain_") and not k.begins_with("range_"): continue      # the land, and the snowy range behind it
		var ring := k.begins_with("range_")
		for p: Vector3 in d.meshes[k].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var ft := Units.alt_ft(p.y + maxf(Vector2(p.x, p.z).length() - 2500.0, 0.0) ** 2 / (2.0 * 6371000.0)); if ft > top: top = ft; where = p
			var q := Vector2i(floori(p.x / 1000.0), floori(p.z / 1000.0)); cells[q] = maxf(cells.get(q, 0.0), ft)
			if not ring and maxf(absf(p.x), absf(p.z)) > 31000.0: continue
			if ring: skyline(p)
			var m: float = Sim.nav.min_altitude(p); if ft > worst.get(m, [0.0])[0]: worst[m] = [ft, p]
	print("    highest ground %d feet at %.1f, %.1f miles; under each least height: %s" % [top, where.x / 1852.0, -where.z / 1852.0, worst]); for m in worst: ok(worst[m][0] < m - 400.0, "least height %d: the ground reaches %d feet at %.1f east, %.1f north" % [m, worst[m][0], worst[m][1].x / 1852.0, -worst[m][1].z / 1852.0])
	# it closes the horizon as seen from the tower: no hole between west and north, one part that stands high, and it falls away without a step
	var line := []
	for q in range(-72, 7, 2): line.append(sky.get(q, 0.0))
	print("    the range above the horizon from 72 degrees west to 6 east, in degrees: ", line.map(func(v): return snappedf(v, 0.1))); ok(line.min() > 1.2 and line.max() > 3.6, "the range on the horizon: lowest %.1f, highest %.1f degrees" % [line.min(), line.max()]); var step := 0.0
	for i in line.size() - 1: step = maxf(step, absf(line[i + 1] - line[i]))
	ok(step < 1.3, "a step of %.1f degrees in the range" % step)
	# and with landings from the west nobody comes near it
	world([], {"traffic": 1.0, "flow": "EAST"}); var least := 1e9; var who := ""
	for i in 1500:
		for k in 8: Sim.step(0.1)
		for a: Aircraft in Sim.aircraft:
			if a.on_ground or a.pos.length() < 9000.0: continue
			var room: float = a.alt() - cells.get(Vector2i(floori(a.pos.x / 1000.0), floori(a.pos.z / 1000.0)), 0.0); if room < least: least = room; who = "%s at %d feet, %.1f east, %.1f north, %s" % [a.callsign, a.alt(), a.pos.x / 1852.0, -a.pos.z / 1852.0, a.phase_name()]
	print("    least room over the ground: %d feet, %s" % [least, who]); ok(least > 350.0, "%d feet over the ground: %s" % [least, who])

# ------------------------------------------------------------------ two emergencies have used the fire engines: large planes wait with a time, or go elsewhere before their fuel gets short
func _cover() -> void:
	var s := AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); var was: int = Game.state; var said := []
	var hear := func(m): said.append("%s %s" % [m.get("from", ""), m.get("text", "")])
	Bus.radio_message.connect(hear)
	var open := func(mine: Array, refill: float) -> void: world(mine); s.rebuild(Game.config); Game.state = Game.State.SHIFT; said.clear(); for i in 2: s.f.trucks[i].state = "refill"; s.f.trucks[i].t = refill
	var fly := func(sec: float, until: Callable) -> bool:
		for i in int(sec * 10.0): Sim.step(0.1); s.advance(0.1); if until.call(): return true
		return false
	# full tanks: it hears how long, small ones land meanwhile, and it lands soon after the engines are back without going around
	open.call([], 1500.0); var big := arr("BIG1", "B789", "WINDR", "", {"fuel_min": 88.0}); var small := arr("SML1", "A320", "MOSSI", "", {"fuel_min": 88.0}); var around := [0]
	var count := func(a, _o, n): if n == P.GO_AROUND: around[0] += 1; print("    around: %s after %d s, %s" % [a.callsign, Sim.time, Sim.state_of(a).ga_reason])
	Bus.phase_changed.connect(count); ok(fly.call(1300.0, func(): return small.on_ground), "a small plane does not land while the engines are away"); ok(not big.on_ground, "it lands without fire cover"); ok(said.any(func(t): return t.begins_with("ATC") and "too few fire engines" in t and "minutes" in t), "nobody tells it that it has to wait, and how long")
	ok(fly.call(1000.0, func(): return big.on_ground) and big.is_arrival, "it does not land after the engines are back: %s" % big.phase_name()); print("    full tanks: down %d s after the engines are back, %d minutes of fuel" % [Sim.time - 1500, big.fuel_min]); ok(Sim.time < 2100.0, "it lands %d s after the engines are back" % (Sim.time - 1500)); ok(around[0] == 0, "%d times somebody goes around for it" % around[0]); Bus.phase_changed.disconnect(count)
	# little fuel, or no end in sight: it goes elsewhere at once, with enough in the tanks
	for o in [["little fuel", 50.0, 1500.0], ["no end in sight", 88.0, 9000.0]]: open.call([], o[2]); big = arr("BIG2", "B789", "WINDR", "", {"fuel_min": o[1]}); ok(fly.call(300.0, func(): return not big.is_arrival), o[0] + ": it circles on"); ok(big.fuel_min > 40.0, "%s: it leaves with %d minutes" % [o[0], big.fuel_min])
	# the player reads both times on the card
	open.call(["APP"], 1500.0); big = arr("BIG3", "B789", "WINDR", "", {"fuel_min": 88.0}); fly.call(90.0, func(): return not s.questions.is_empty()); big.checked_in = true; big.request = &""; fly.call(20.0, func(): return not s.questions.is_empty()); ok(s.questions.size() == 1 and "fuel to wait" in s.questions[0].note and "ready in" in s.questions[0].note, "the card says nothing about the time: %s" % [s.questions])
	# nobody circles until the tanks are dry
	open.call([], 0.0); var low := arr("LOW1", "A320", "MOSSI", "", {"fuel_min": 30.0}); fly.call(60.0, func(): return low.tags.has("min_fuel")); ok(low.tags.has("min_fuel") and ApproachBrain.urgent(low), "with fuel for 30 minutes it waits its turn like everybody"); fly.call(30.0, func(): return said.any(func(t): return "minimum fuel" in t)); ok(said.any(func(t): return "minimum fuel" in t), "it does not say that it has no fuel for a delay")
	# a gap for a car on the runway is there for the vectors too, and one who turns in early is taken out again; who goes around comes behind it
	open.call([], 0.0); var a := arr("GAP1", "A320", "MOSSI", "", {"fuel_min": 80.0}); fly.call(30.0, func(): return false); var b: LinkBrain = Sim.ai.approach; b.update(); var pair: String = AirportField.SIDE[b.info[a.id].rwy]; b.window = {"pair": pair, "t0": Sim.time + 60.0, "t1": Sim.time + 1500.0, "first": []}
	b._stamp = -1.0; b.update(); ok(b.info[a.id].slot > 1400.0, "Approach plans the vectors without the gap: slot in %.0f s" % b.info[a.id].slot); b._note(a).base = true; b._stamp = -1.0; b.update(); ok(b.info[a.id].slot > 1400.0, "on the base leg it does not count any more"); b.window.first.append(a.id); a.phase = P.GO_AROUND; b._stamp = -1.0; b.update(); ok(b.window.first.is_empty(), "after a go-around it flies into the gap")
	Bus.radio_message.disconnect(hear); Game.state = was; s.queue_free(); await tree.process_frame

## A plane that has gone round keeps the one on the runway waiting only while it is ahead of it: else each one that waits sends the next one round, and that one keeps it waiting for the one after.
func _round() -> void:
	world(); await tree.process_frame
	for rw: String in Airport.RWY:
		var h: float = Airport.RWY[rw].hdg; var on := Units.dir(h); var right := Units.dir(h + 90.0); var o := Aircraft.new(); var at := func(x: float, y: float, turned: float) -> bool: o.pos = Airport.RWY[rw].thr + on * x + right * y; o.heading = fposmod(h + turned, 360.0); return Sim.ai._ahead_of(o, rw)
		ok(at.call(4000.0, 0.0, 0.0), rw + ": straight ahead does not count"); ok(at.call(6500.0, 2000.0, 10.0), rw + ": hardly turned does not count"); ok(at.call(6500.0, 3000.0, -90.0), rw + ": one that comes back across does not count")
		for side in [-1.0, 1.0]: ok(not at.call(6900.0, side * 1600.0, side * 77.0), rw + ": one that has turned off still counts"); ok(not at.call(900.0, side * 6500.0, side * 149.0), rw + ": one on its way round still counts")
