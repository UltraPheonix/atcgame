extends RefCounted
## Kinds of day: picked by seed, never twice in a row, every one of them shapes weather, runways and traffic the way its briefing says, and the
## AI can work all of them. args: --only=fog,snow --minutes=30 --watch=1
const Pace := preload("res://tests/life_pace_test.gd")
const P := Aircraft.Phase
var fails := []
var s: AirportSystems

func ok(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	# ---- choosing
	var last := []; var seen := {}
	for i in 60:
		var id := Days.pick(i * 77 + 5, last, ["TWR"]); ok(id == Days.pick(i * 77 + 5, last, ["TWR"]), "the same seed gives another day")
		ok(last.is_empty() or last[0] != id, "%s twice in a row" % id); last.push_front(id); seen[id] = seen.get(id, 0) + 1
	ok(seen.size() == Days.LIST.size() and Days.LIST.size() >= 8, "some days never come: %s" % [seen])
	for d in Days.LIST:
		var c := {"day": d.id, "seed": 4, "minutes": 40.0, "hour": 12.0, "traffic": 0.45, "desks": ["TWR"], "staffing": {}}; Days.apply(c); var w := Days.words(c)
		ok(not "{" in w.brief + w.plan and w.brief.length() < 170 and w.plan.length() < 170, "%s: %s %s" % [d.id, w.brief, w.plan]); if Pace.arg("watch", "") != "": print("  %s. %s %s" % [w.name, w.brief, w.plan])
		var t := -1.0
		for x in d.story: ok(x[0] > t, d.id + ": story out of order"); t = x[0]
	# ---- working them
	var was: String = Settings.data["game/help"]; Settings.data["game/help"] = "controller"
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false); var only := Pace.arg("only", "")
	for d in Days.LIST: if only == "" or d.id in only.split(","): day(d.id, float(Pace.arg("minutes", "30")))
	Settings.data["game/help"] = was; Game.state = Game.State.MENU; Sim.running = false; s.free(); Radio.stop_all(); return fails

func day(id: String, mins: float) -> void:
	Game.start_shift({"seed": 30 + id.length(), "day": id, "minutes": mins + 1.0, "traffic": 0.45, "desks": ["TWR"], "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.set_process(false)
	var ga := []; var on_phase := func(a, _o, p): if p == P.GO_AROUND and not a.tags.has("event_go_around") and not a.vfr: ga.append("%d %s: %s" % [int(Sim.time), a.callsign, Sim.state_of(a).ga_reason])
	Bus.phase_changed.connect(on_phase); var vis := [99.0, 0.0]; var flows := {}; var closed := 0; var one := 0; var snow := false; var thunder := false; var slots := 0; var spare := 0; var heavy := 0; var closest := INF; var t0 := Time.get_ticks_msec(); var last_dep := -1.0; var n := Sim.departed
	while Sim.time < mins * 60.0 and not Sim.crashed:
		Sim.step(0.1); s.advance(0.1); vis = [minf(vis[0], Sim.wx.vis_sm), maxf(vis[1], Sim.wx.vis_sm)]; flows[Sim.rwy_config.flow] = true
		closed += int(Sim.closed_runways.get("09L/27R", "") == "repair work"); one += int(not Sim.closed_runways.is_empty()); snow = snow or Sim.wx.precip == "snow"; thunder = thunder or Sim.wx.thunder; spare += int(Life.it.spare_radar)
		if Sim.departed > n: n = Sim.departed; if Life.it.slot_gap > 0.0 and last_dep > 0.0: slots += 1; closest = minf(closest, Sim.time - last_dep)
		if Sim.departed > 0 and Sim.departed == n and last_dep < 0.0 or Life.it.slot_gap <= 0.0: last_dep = -1.0 if Life.it.slot_gap <= 0.0 else Sim.time
	Bus.phase_changed.disconnect(on_phase); var r := Sim.report()
	print("  %-8s %d landed, %d departed, wind %d, vis %.1f to %.1f, flows %s, closed %d s, go-arounds %s, lost separation %s, early for Center %d, waits %.0f s, events %s, %.0f s real" % [id, Sim.landed, Sim.departed, int(Sim.wx.wind_dir), vis[0], vis[1], flows.keys(), closed / 10, ga, Sim.separation.losses.map(func(l): return "%d %s" % [int(l.get("time", 0)), l.text]), Life.it.early, r.get("average_wait", 0.0), Sim.events.history.map(func(x): return x.kind), (Time.get_ticks_msec() - t0) / 1000.0])
	ok(not Sim.crashed, id + ": crash"); ok(Sim.landed >= (mins - one / 1200.0) * 0.16, "%s: only %d landings, %d min with one runway" % [id, Sim.landed, one / 600]);      # with one runway half as many
	ok(Sim.departed >= mins * 0.1, "%s: only %d departures" % [id, Sim.departed]); ok(ga.size() <= 4, "%s: %d go-arounds" % [id, ga.size()])
	match id:
		"fog": ok(vis[0] < 0.6 and vis[1] > 8.0, "the fog does not lift")
		"front": ok(flows.size() == 2, "the front does not turn the runways")
		"snow": ok(snow, "no snow")
		"works": ok(closed > mins * 380.0 and closed < mins * 470.0, "closed for %d s" % (closed / 10)); ok(Sim.rwy_config.arr != Sim.rwy_config.dep, "still one runway after the works")
		"storms": ok(thunder, "no thunder")
		"radar": ok(spare > mins * 240.0, "no spare radar")
		"slots": ok(Life.it.early == 0, "the AI tower ignores Center")
		"freight": ok(Sim.aircraft.filter(func(a): return a.wake() == "H").size() >= 3, "no heavies")
		"visit": ok(Sim.events.history.any(func(h): return h.kind == "vip"), "nobody visits")
