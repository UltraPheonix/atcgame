extends Node
## core/freeplay.gd: open the tower, work 20 minutes, save, continue, go home, come back, crash and reopen; damaged files; a night with joined desks,
## the change of shift, goals that renew, a break. Everything without a screen, with the tower's machines and the airport's systems running.
const FILE := "user://freeplay_test.json"
class FakeMain extends Node3D:
	var mods := {}
	var args := {}
var f := []
var fp: FreePlay
var sys: TowerSystems
var ap: AirportSystems
var said := []

func _need(ok: bool, text: String) -> void: if not ok: f.append(text)

func _go(seconds: float) -> void:
	var t := Sim.time + seconds; var next := Sim.time + 1.0
	while Sim.time < t and Game.state == Game.State.SHIFT:
		Sim.step(0.1)
		if Sim.time >= next: next += 1.0; sys._sim_t = Sim.time; sys.advance(1.0); ap._sim_t = Sim.time; ap.advance(1.0)

func _staff(mine := []) -> Dictionary: return {&"DEL": "PLAYER" if &"DEL" in mine else "AI", &"GND": "PLAYER" if &"GND" in mine else "AI", &"TWR": "PLAYER" if &"TWR" in mine else "AI", &"APP": "PLAYER" if &"APP" in mine else "AI"}
func _open(more := {}) -> void: fp.open({"day": 20728, "hour": 7.0, "weather": "fair", "traffic": 0.45, "events": false, "day_speed": 4.0, "staffing": _staff()}.merged(more, true))
func _spoken(w: String) -> bool: return said.any(func(x): return w in x)

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	fp = Game.free; fp.path = FILE; Keep.erase(FILE); var was: Node = Game.main
	var main := FakeMain.new(); tree.root.add_child(main); Game.main = main; ap = AirportSystems.new(); main.mods["field"] = ap; main.add_child(ap); sys = TowerSystems.new(); main.mods["systems"] = sys; main.add_child(sys)
	var hear := func(who, text): said.append("%s: %s" % [who, text])
	Bus.staff_said.connect(hear)
	await tree.process_frame
	_files(); _opening(); _continue(); _behind(); _home(); _crash(); _night(); _causes(); _break(); _damaged()
	Bus.staff_said.disconnect(hear); Game.to_menu(); Keep.erase(FILE); fp.path = FreePlay.PATH; Game.main = was; main.queue_free(); await tree.process_frame
	return f

# ------------------------------------------------------------------ writing and reading
func _files() -> void:
	_need(fp.saved().is_empty() and fp.resume() != "", "a missing file is not simply missing")
	var s := {"a": 1, "b": 2.5, &"c": [Vector2(1, 2), {"x": "y"}], "d": {1: true, 2: false}}
	_need(Keep.write(FILE, {"n": 1}, s) == "", "cannot write"); var r := Keep.read(FILE); _need(r.ok and r.state == s and r.state.d.has(1), "read back: %s" % r)
	_need(Keep.write(FILE, {"n": 2}, {"a": 2}) == "" and Keep.read(FILE).state.a == 2, "the second save")
	var x := FileAccess.open(FILE, FileAccess.WRITE); x.store_string("{\"head\": {\"n\": 3}, \"sum\": \"no\""); x.close()
	r = Keep.read(FILE); _need(r.ok and r.state == s and r.text != "", "the file before the damaged one was not opened: %s" % r); Keep.erase(FILE)
	_need(Keep.fit({"a": 1, "l": [1.0, 2.0], "s": "x"}, {"a": 2.0, "l": [5], "s": 7, "z": true}) == {"a": 2, "l": [1.0, 2.0], "s": "x", "z": true}, "fit: %s" % Keep.fit({"a": 1, "l": [1.0, 2.0], "s": "x"}, {"a": 2.0, "l": [5], "s": 7, "z": true}))

# ------------------------------------------------------------------ open the tower and work
func _opening() -> void:
	_open({"staffing": _staff([&"DEL"])}); _need(Game.state == Game.State.SHIFT and fp.active() and Sim.cfg.minutes == 0.0, "the tower is not open")
	_need(fp.day() == 20728 and absf(Sim.hour - 7.0) < 0.01, "date and hour: %d %.2f" % [fp.day(), Sim.hour]); var goals = preload("res://inquiry/goals.gd").new(); goals.start(Sim.cfg); Bus.phase_changed.connect(goals.on_phase); var until: float = goals.until
	_need(until >= 7.2 and goals.goals.size() >= 2 and "Until" in goals.words(), "goals: %s" % goals.words()); print("     ", goals.words())
	var t0 := Time.get_ticks_msec()
	while Sim.time < 1200.0 and Game.state == Game.State.SHIFT: _go(5.0); goals.tick()
	print("     20 minutes in %d s; %d landed, %d left; clock %s; %s" % [(Time.get_ticks_msec() - t0) / 1000, Sim.landed, Sim.departed, UiKit.clock(), fp.hours.map(func(h): return [h.h, h.landed, h.departed])])
	Bus.phase_changed.disconnect(goals.on_phase)
	_need(Game.state == Game.State.SHIFT, "free play ended by itself"); var v := DayCurve.speed(Sim)
	if v >= 4.0: _need(goals.until != until, "the goals did not renew at %s" % UiKit.clock(until)); _need(int(fp.totals.goals_of) >= 2, "the old goals were not booked: %s" % fp.totals)
	_need(fp.hours.size() == int(1200.0 / 3600.0 * v + 0.001), "%d hours written down at speed %.0f" % [fp.hours.size(), v]); var fig := fp.figures()
	_need(fig.today.landed == Sim.landed and fig.totals.departed == Sim.departed and Sim.landed >= 4, "figures: %s, landed %d" % [fig.today, Sim.landed])
	var r := Sim.report(); _need(r.grade != "" and absf(r.minutes - 20.0) < 0.2 and Game.state == Game.State.SHIFT, "a report while the shift goes on: %s" % [r.get("minutes")])

# ------------------------------------------------------------------ save and continue
func _continue() -> void:
	Game.building.fuel = 77.0; Game.building.set_breaker("glass_heat", false);
	sys.works.water.pumps.well[2] = false; Game.field.tank_l = 500000.0; Game.field.surface["09R/27L"][0].rubber = 0.66; Game.field.break_part("pump_A")
	var before := {"day": fp.day(), "hour": Sim.hour, "points": Sim.scoring.points, "clear": Sim.scoring.n.clearances, "sec": Sim.scoring.seconds, "landed": fp.figures().today.landed, "vis": Sim.wx.vis_sm, "wind": Sim.wx.wind_dir}
	_need(fp.save_now() == "", "saving failed"); print("     saved in %.1f ms, %d KB" % [fp.save_ms, FileAccess.get_file_as_bytes(FILE).size() / 1024])
	var h := fp.saved(); _need(h.get("day") == before.day and absf(h.hour - before.hour) < 0.01 and h.words != "", "what Continue shows: %s" % h)
	Game.to_menu(); _need(Game.state == Game.State.MENU and Game.building.fuel > 170.0, "the menu keeps the old machines")
	_need(fp.resume() == "", "cannot continue"); _need(Game.state == Game.State.SHIFT and fp.day() == before.day and absf(Sim.hour - before.hour) < 0.05, "continues at %d %.2f instead of %d %.2f" % [fp.day(), Sim.hour, before.day, before.hour])
	_need(absf(Game.building.fuel - 77.0) < 0.5 and Game.building.breakers.glass_heat == "off", "machines: fuel %.1f, window heating %s" % [Game.building.fuel, Game.building.breakers.glass_heat])
	_need(sys.works.water.pumps.well[2] == false and absf(Game.field.tank_l - 500000.0) < 2000.0 and absf(Game.field.surface["09R/27L"][0].rubber - 0.66) < 0.02 and Game.field.faults.has("pump_A"), "pumps %s, field %s %s" % [sys.works.water.pumps.well, Game.field.tank_l, Game.field.faults])
	_need(Sim.scoring.points == before.points and Sim.scoring.n.clearances == before.clear and absf(Sim.scoring.seconds - before.sec) < 1.0, "the visit does not go on: %d points of %d" % [Sim.scoring.points, before.points])
	_need(fp.figures().today.landed == before.landed, "statistics were lost: %s" % fp.tally); _need(absf(Sim.wx.vis_sm - before.vis) < 1.5, "the weather jumped: %.1f to %.1f miles" % [before.vis, Sim.wx.vis_sm])
	_need(Sim.aircraft.size() > 6 and Game.is_player(&"DEL"), "the airport is empty after Continue: %d" % Sim.aircraft.size()); _go(900.0); _need(Game.state == Game.State.SHIFT, "stopped after Continue"); _need(Sim.landed > 1, "nobody lands after Continue")
	_need(not Game.field.faults.has("pump_A") or Game.field.faults.pump_A.fixing, "nobody looks after what was broken: %s" % Game.field.faults); _need(sys.works.water.pumps.well[2], "the spare water pump is never repaired")

# ------------------------------------------------------------------ the save by itself, every five minutes: written in a thread, and nobody ever meets half of it
func _behind() -> void:
	var told := []; var hear := func(t: String) -> void: told.append(t)
	fp.saved_now.connect(hear); fp._real = FreePlay.EVERY + 1.0; fp._process(0.1); _need(told.is_empty(), "the save by itself holds up the picture until it is written"); _need(fp._real < 1.0, "it saves again in the next picture")
	_need(absf(fp.saved().get("hour", -1.0) - Sim.hour) < 0.001, "whoever looks for the saved airport while it is written does not find it: %s" % fp.saved()); fp._process(0.1); fp._process(0.1); _need(told == [""], "nobody hears how it went, or twice: %s" % [told])
	print("     by itself: the picture waits %.1f ms, all at once %.1f ms" % [fp.save_ms, _once()]); _need(_odd(fp.collect()) == "", "what is given to the thread is no plain copy: %s" % _odd(fp.collect()))
	# one save after the other: the newer one stays, whoever wrote it
	fp.save_behind(); fp.totals.visits = 501; fp.save_behind(); _need(Keep.read(FILE).state.totals.visits == 501, "two saves by themselves: the older one stays"); fp.totals.visits = 502
	fp.save_behind(); fp.totals.visits = 503; _need(fp.save_now() == "", "cannot save while it saves by itself"); _need(Keep.read(FILE).state.totals.visits == 503, "the save of the player is lost under the one by itself")
	# what happens in the game after the save has begun is not in it
	fp.save_behind(); fp.totals.visits = 999; Game.building.fuel -= 50.0; var s: Dictionary = Keep.read(FILE).state; _need(s.totals.visits == 503 and absf(s.machines.building.fuel - Game.building.fuel - 50.0) < 0.01, "the save changes while it is written"); Game.building.fuel += 50.0
	# save and quit at once: the file is whole when the program ends
	fp.totals.visits = 504; fp.save_behind(); fp._exit_tree(); var j := JSON.new(); _need(Keep._job < 0 and j.parse(FileAccess.get_file_as_string(FILE)) == OK and int(Keep.read(FILE).state.totals.visits) == 504 and not FileAccess.file_exists(FILE + ".tmp"), "quitting while it saves leaves half a file")
	# and nothing comes back after it has been thrown away
	fp.save_behind(); Keep.erase(FILE); OS.delay_msec(60); _need(not FileAccess.file_exists(FILE) and not FileAccess.file_exists(FILE + ".tmp") and fp.saved().is_empty(), "a deleted airport is written once more"); fp.totals.visits = 2; fp.saved_now.disconnect(hear); fp.save_now()
func _once() -> float: fp.save_now(); return fp.save_ms
## The first thing in there that is no plain value
func _odd(v: Variant, at := "state") -> String:
	if v is Dictionary:
		for k: Variant in v: var o := _odd(v[k], "%s.%s" % [at, k]); if o != "": return o
	elif v is Array:
		for i: int in v.size(): var o := _odd(v[i], "%s[%d]" % [at, i]); if o != "": return o
	elif typeof(v) in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID]: return at
	return ""

# ------------------------------------------------------------------ go home and come back
func _home() -> void:
	var r := fp.returns(); print("     ", r.map(func(o): return "%s (%s)" % [o.text, o.note])); print("     ", fp.farewell())
	_need(r.size() == 3 and r.all(func(o): return o.ahead >= 1.5 and o.ahead <= 25.5), "ways to come back: %s" % [r]); var d := fp.day(); var hours := int(fp.totals.landed); Game.building.break_part("camera"); Game.building.fuel = 20.0
	said.clear(); fp.come_back(6.5); _need(Game.state == Game.State.SHIFT and absf(Sim.hour - 6.5) < 0.01 and fp.day() == d + 1, "back at %d %.2f" % [fp.day() - d, Sim.hour])
	_need(fp.news.size() >= 2 and fp.totals.landed > hours + 10 and not fp.days.is_empty(), "nothing happened meanwhile: %s %s" % [fp.news, fp.totals]); print("     ", fp.news)
	_need(Game.building.fuel > 100.0 and Sim.scoring.seconds < 1.0, "machines or report did not move on"); _go(30.0); _need(not said.is_empty(), "nobody greets")
	_need(fp.saved().get("day") == d + 1, "coming back is not saved")

# ------------------------------------------------------------------ an accident
func _crash() -> void:
	_go(300.0); var a: Aircraft = null
	for x in Sim.aircraft: if x.phase == Aircraft.Phase.FINAL or x.is_airborne() and x.is_arrival: a = x
	if a == null: f.append("nobody to crash with"); return
	var h: float = Sim.hour; var d := fp.day(); Bus.crash.emit(a, null, Vector3(0, 0, Airport.PAIRS["09R/27L"].z)); Sim.crashed = true; Game.end_shift()
	_need(Game.state == Game.State.REPORT, "no report after an accident"); _need(fp.saved().get("closed", false) and fp.incident.pair == "09R/27L", "the accident was not written down: %s" % fp.incident)
	Game.to_menu(); _need(fp.resume() == "", "cannot open after the accident"); _need(Game.state == Game.State.SHIFT and not Sim.crashed and FreePlay.abs_hour(fp.day(), Sim.hour) > FreePlay.abs_hour(d, h) + 3.0, "the airport did not reopen later")
	_need(Sim.closed_runways.has("09R/27L") and not "27L" in Sim.rwy_config.arr + Sim.rwy_config.dep, "the runway of the accident is in use: %s %s" % [Sim.closed_runways, Sim.rwy_config]); _need(fp.traffic_factor(Sim.time) < 0.8, "as much traffic as before"); print("     ", fp.news[0])
	fp.incident.runway_until = fp.now() + 0.05; _go(3600.0 * 0.06 / DayCurve.speed(Sim) + 5.0); _need(not Sim.closed_runways.has("09R/27L"), "the runway never opens again"); _go(600.0)
	if Sim.landed == 0: _go(900.0)                   # one runway is back, the airlines come back slowly
	_need(Sim.landed > 0 and Game.state == Game.State.SHIFT, "no traffic after the accident: hour %.1f, today %s, factor %.2f, landed %d, planes %s, closed %s, runways %s" % [Sim.hour, fp.today.get("id", "-"), fp.traffic_factor(Sim.time), Sim.landed, Sim.aircraft.map(func(x): return "%s %s" % [x.callsign, Aircraft.Phase.keys()[x.phase]]), Sim.closed_runways, Sim.rwy_config])

# ------------------------------------------------------------------ night, joined desks, the crews
func _night() -> void:
	for h in 24: var r := Crew.on_duty(20728, h + 0.5); _need(r.size() == 4, "a desk without a person at %d: %s" % [h, r])
	_need(Crew.on_duty(20728, 7.0) != Crew.on_duty(20728, 15.0) and Crew.on_duty(20728, 23.0) == Crew.on_duty(20729, 5.0), "shifts: %s" % [Crew.on_duty(20728, 23.0)])
	_need(Crew.on_duty(20728, 7.0, {Crew.on_duty(20728, 7.0)[&"TWR"]: 20730})[&"TWR"] != Crew.on_duty(20728, 7.0)[&"TWR"], "somebody at home is on duty")
	var got := []; var on := func(c): got.append(c)
	Bus.crew_changed.connect(on); said.clear(); _open({"hour": 21.97}); _go(3600.0 * 0.1 / DayCurve.speed(Sim)); Bus.crew_changed.disconnect(on)
	_need(got.size() == 1 and got[0].shift == "night" and got[0].out.size() == 4, "the night shift did not come: %s" % [got]); _need(said.size() >= 2, "no hand over: %s" % [said]); print("     ", said)
	_need(fp.crew.joined.get(&"DEL") == &"GND" and fp.crew.who(&"DEL") == fp.crew.who(&"GND"), "desks at night: %s" % fp.crew.joined); _need(PanelCommon.staff_name(&"DEL") == fp.crew.short(&"GND"), "the board shows %s" % PanelCommon.staff_name(&"DEL"))
	_open({"hour": 22.1, "staffing": _staff([&"GND"])}); ap.questions.clear(); _go(4.0); _need(ap.questions.size() == 1 and "Delivery" in ap.questions[0].text, "nobody asks whether the desks can be joined: %s" % [ap.questions])
	if not ap.questions.is_empty(): ap.answer(ap.questions[0].id, true); _need(Game.is_player(&"DEL"), "yes changes nothing")
	_open({"hour": 2.0}); _need(fp.crew.joined.get(&"GND") == &"TWR", "deep night: %s" % fp.crew.joined); _go(1500.0); print("     night: %d landed, %d left in 25 minutes" % [Sim.landed, Sim.departed]); _need(Sim.landed + Sim.departed >= 1, "nothing moves at night")
	for a in Sim.aircraft: _need(a.request == &"" or Sim.time - a.request_time < 240.0, "%s waits %d s for %s at a joined desk" % [a.callsign, Sim.time - a.request_time, a.request])

## One cause for a clock day, the same one after Continue, in its own hours, never the weather, and school only on Sundays.
func _causes() -> void:
	var w := FileAccess.open("user://causes_test.gd", FileAccess.WRITE)
	w.store_string("extends RefCounted\nconst LIST := [{\"id\": \"fog\", \"name\": \"Fog\", \"hours\": [6.0, 8.0]}, {\"id\": \"works\", \"name\": \"Works\", \"hours\": [21.0, 22.0], \"mult\": 0.5, \"brief\": \"Closed until {0.7}.\"}, {\"id\": \"visit\", \"name\": \"Visit\", \"hours\": [9.0, 11.0], \"mult\": 0.9, \"brief\": \"At {0.5}.\"}, {\"id\": \"school\", \"name\": \"School\", \"hours\": [9.0, 14.0]}]\n"); w.close()
	var was := fp.causes; fp.causes = "user://causes_test.gd"; var seen := {}; var none := 0
	for d in 40:
		_open({"day": 20728 + d, "hour": 5.0}); var c := fp.today; Game.to_menu()
		if c.is_empty(): none += 1; continue
		seen[c.id] = seen.get(c.id, 0) + 1; _need(c.id != "fog" and c.to > c.from + 1.0 and not "{" in c.get("brief", ""), "a wrong cause: %s" % c); if c.id == "school": _need(Almanac.weekday(20728 + d) == 0, "school on a %s" % Almanac.DAYS[Almanac.weekday(20728 + d)])
	_need(seen.has("works") and seen.has("visit") and none > 3 and none < 25, "causes in 40 days: %s, none %d" % [seen, none])
	for d in 30:
		_open({"day": 20728 + d, "hour": 8.9}); if fp.today.get("id", "") == "visit": break
	var x := fp.today.duplicate(); var began := []; var on := func(t): began.append(t.id)
	fp.day_began.connect(on); fp.save_now(); Game.to_menu(); fp.resume(); _need(fp.today.get("id") == x.get("id") and absf(fp.today.get("from", 0.0) - x.get("from", 1.0)) < 0.001, "after Continue the day has another cause: %s, before %s" % [fp.today, x])
	if x.get("id") == "visit": Sim.hour = fposmod(x.from, 24.0) - 0.001; _go(8.0); _need(began == ["visit"] and fp.cause_passed() >= 0.0 and absf(fp.cause_length() - 4500.0) < 5.0 and absf(fp.traffic_factor(Sim.time + 60.0) - 0.9) < 0.001, "the day did not begin: %s %.0f s of %.0f" % [began, fp.cause_passed(), fp.cause_length()])
	fp.day_began.disconnect(on); fp.causes = was; DirAccess.remove_absolute(ProjectSettings.globalize_path("user://causes_test.gd"))

func _break() -> void:
	_open({"staffing": _staff([&"TWR"])}); _go(5.0); fp.start_break(); _need(not Game.is_player(&"TWR") and Sim.time_scale > 1.0, "a break changes nothing")
	_go(3.0); _need(Game.is_player(&"TWR") and Sim.time_scale == 1.0 and fp.on_break.is_empty(), "back at the desk, but it is not yours: %s" % fp.on_break)

func _damaged() -> void:
	_need(fp.save_now() == "", "saving after the break"); Game.to_menu()
	var good := Keep.read(FILE); var s: Dictionary = good.state
	for bad in [{}, {"day": "x", "hour": null, "setup": 5, "machines": [], "hours": {}, "wx": 3}, s.merged({"day": -5, "hour": 99.0, "machines": {"building": {"breakers": 3, "servers": {"nix": 1}, "fuel": "a lot"}, "field": {"surface": {}, "jobs": [{"kind": "dance", "team": "x", "id": 1, "pair": "", "target": ""}], "faults": {"moon_1": {}}}, "works": {"water": 4}}, "crew": 1, "incident": {"shut": "yes"}, "score": {"n": [], "waits": {"x": 1}}, "setup": {"staffing": {"TWR": 5}, "traffic": 1e30, "hour": INF}}, true)]:
		_need(Keep.write(FILE, {"version": 1, "day": 20728, "hour": 5.0}, bad) == "" or true, ""); _need(fp.resume() == "" and Game.state == Game.State.SHIFT, "an odd file stopped the game"); _go(5.0); Game.to_menu()
	for text in ["", "{", "[1,2]", "{\"head\": {}, \"state\": \"{}\", \"sum\": \"99914b932bd37a50b983c5e7c90ae93b\"}", "\u0000\u0001"]:
		Keep.erase(FILE); var x := FileAccess.open(FILE, FileAccess.WRITE); x.store_string(text); x.close(); fp.saved(); _need(fp.resume() != "" or Game.state == Game.State.SHIFT, "a damaged file is neither opened nor refused"); if Game.state == Game.State.SHIFT: Game.to_menu()
	Keep.erase(FILE)
