extends RefCounted
## How a shift feels, in numbers: a test player works the desks with human reaction times, answers questions and catches most wrong readbacks.
## Prints decisions a minute, the longest time without a decision and the longest time without anything to do or listen to.
## --life=0 plays the free shift as it was before life/ existed; --shifts=1,2,8 --minutes=40 --day=fog --pace_check=1 (fails outside the targets of FUN.md)
const DESKS := [["TWR"], ["GND"], ["APP"], ["TWR"], ["DEL", "GND"], ["TWR", "GND"], ["APP"], ["TWR"]]
var s: AirportSystems
var rng := RandomNumberGenerator.new()
var desks: Array = []
var acts: Array = []                     ## times of decisions
var heard: Array = []                    ## times of anything that asks for the player: a call at a desk, a question, a decision
var kinds := {}
var _seen := {}                          ## desk -> {key, t}: what the player is about to say
var _open := {}                          ## question id -> time it was read
var _err := {}
var _flow_t := -1.0

static func arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.get_slice("=", 1)
	return d

func run() -> Array:
	var fails := []; var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Sim.set_process(false)
	Bus.radio_message.connect(_on_msg); var all := []; var was: String = Settings.data["game/help"]; Settings.data["game/help"] = arg("help", "controller"); Settings.data["game/readback_errors"] = true
	for n in arg("shifts", "1,2,3,4,5,6,7,8").split(","): all.append(play(int(n)))
	var q: Array = all.map(func(r): return r.dpm); var g: Array = all.map(func(r): return r.gap); var h: Array = all.map(func(r): return r.quiet)
	print("PACE all: decisions a minute %.1f (lowest %.1f, highest %.1f); longest gap between decisions %s, middle %d s; longest quiet %s, middle %d s" % [q.reduce(func(a, b): return a + b) / q.size(), q.min(), q.max(), g, _mid(g), h, _mid(h)])
	if arg("pace_check", "0") == "1": for r in all: if r.gap > 60 or r.quiet > 45 or r.drown > 0: fails.append("shift %d: gap %d, quiet %d, minutes drowned %d" % [r.n, r.gap, r.quiet, r.drown])
	Settings.data["game/help"] = was; Bus.radio_message.disconnect(_on_msg); Game.state = Game.State.MENU; Sim.running = false; s.free(); Radio.stop_all()
	return fails

static func _mid(a: Array) -> int:
	var b := a.duplicate(); b.sort(); return b[b.size() / 2]

func _on_msg(m: Dictionary) -> void:
	if m.get("from") == "PILOT" and StringName(m.pos) in desks: heard.append(Sim.time)

func did(what: String) -> void: acts.append(Sim.time); heard.append(Sim.time); kinds[what] = kinds.get(what, 0) + 1

func play(n: int) -> Dictionary:
	desks = DESKS[(n - 1) % 8].map(func(d): return StringName(d)); var mins := float(arg("minutes", "40")); var staff := {}
	for p in Airport.POSITIONS: staff[p] = "PLAYER" if p in desks else "AI"
	var c := {"seed": 100 + n, "hour": 8.5, "weather": "fair", "traffic": 0.45, "minutes": mins + 1.0, "flow": "WEST", "events": true, "dynamic_weather": true, "staffing": staff, "title": "Free shift"}
	if arg("life", "1") == "1": c["living"] = true; c["day"] = arg("day", "auto")
	acts.clear(); heard.clear(); kinds.clear(); _seen.clear(); _open.clear(); _err.clear(); _flow_t = -1.0; rng.seed = n
	var why := [0, 0, 0, 0, 0, 0.0]; var watch := float(arg("watch", "0"))
	Game.start_shift(c); Sim.set_process(false); var t0 := Time.get_ticks_msec(); var next := 0.0
	while Sim.time < mins * 60.0 and not Sim.crashed:
		Sim.step(0.1); s.advance(0.1)
		if Sim.time >= next: next += 0.5; _think()
		if fmod(Sim.time, 1.0) < 0.09: var tr: TrafficManager = Sim.modules.traffic; why[0] += int(tr.flow_stop); why[1] += int(tr._inbound() > 12); why[2] += int(tr._backlog() > 100.0); why[3] += 1; why[4] += tr._inbound(); why[5] += tr._backlog()
		if watch > 0.0 and Sim.time >= watch: watch += 60.0; _show()
	var r := {"n": n, "dpm": acts.size() / (Sim.time / 60.0), "gap": _gap(acts), "quiet": _gap(heard), "drown": 0}; var per := []
	for i in int(mins / 2.0): per.append(acts.filter(func(t): return t >= i * 120.0 and t < (i + 1) * 120.0).size() * 0.5)
	for i in per.size() - 1: r.drown += int(per[i] > 5.0 and per[i + 1] > 5.0)
	var rep := Sim.report(); var o45 := 0; var last := 0.0
	for t in acts + [Sim.time]: o45 += int(t - last > 45.0); last = t
	print("PACE %d %-8s %-9s: %.1f decisions a minute, longest gap %d s (%d over 45 s), longest quiet %d s, landed %d, departed %d, grade %s, waits %.0f s, by 2 minutes %s %s, events %s, %.0f s real%s" % [n, "+".join(PackedStringArray(desks)), str(Game.config.get("day", "-")), r.dpm, r.gap, o45, r.quiet, Sim.landed, Sim.departed, rep.get("grade", "?"), rep.get("average_wait", 0.0), per, kinds, Sim.events.history.map(func(x): return x.kind), (Time.get_ticks_msec() - t0) / 1000.0, " CRASHED" if Sim.crashed else ""])
	print("     arrivals held: runway ", why[0], " s, too many ", why[1], " s, sequence full ", why[2], " s; on average inbound %.1f, delay %.0f s; rate %.0f" % [float(why[4]) / why[3], why[5] / why[3], Sim.modules.traffic.rate])
	var dl: Dictionary = rep.get("delays", {}); print("     waits: ", dl.keys().map(func(k): return "%s %dx %d/%d s" % [k, dl[k].count, dl[k].average, dl[k].longest]))
	if Life.it != null: print("     ", Life.it.director.moves, " ", Life.it.pilots.report(), " ", Life.it.wishes.report(), " losses ", Sim.separation.losses.map(func(l): return l.text))
	return r

## --watch=1400: what everybody is doing, once a minute from then on
func _show() -> void:
	print("  -- ", int(Sim.time), " questions ", s.questions.map(func(q): return q.text), " closed ", Sim.closed_runways.keys())
	for p in Airport.POSITIONS: print("     ", p, " busy ", Radio.busy(p), " queue ", Radio.channels[p].q.slice(0, 6).map(func(x): return [x.type, x.get("kind", ""), x.ac.callsign]) if "q" in Radio.channels[p] else Radio.queue_len(p), " holds ", Sim.ai.holds.get(p), " next ", Sim.ai.think(p).get("why", "-"))
	print("      parked and due: ", Sim.aircraft.filter(func(a): return a.phase == Aircraft.Phase.PARKED and not a.is_arrival).map(func(a): return [a.callsign, a.controller, a.request, int(a.sched_time - Sim.time)]), " turning ", Sim.modules.traffic.turnarounds.map(func(x): return int(x.sched - Sim.time)), " coming ", Sim.modules.traffic.pending.map(func(x): return int(x.slot - Sim.time)))
	for a in Sim.aircraft:
		if a.phase == Aircraft.Phase.HOLD_SHORT: print("      advice ", a.callsign, " ", Sim.separation.takeoff_advice(a, a.assigned_runway), " next ", Sim.ai.think(&"TWR").get("why", "-"), " events ", Sim.events.current.map(func(e): return [e.kind, e.get("stage", e.get("step", ""))]) if "current" in Sim.events and Sim.events.current is Array else Sim.events.current)
		var st: Variant = Sim.state_of(a)
		if a.on_ground and a.phase != Aircraft.Phase.PARKED or a.request != &"": print("     %-9s %-12s at %s %-8s v%.0f stand %s %s nodes %s %s hold %s why %s tags %s" % [a.callsign, Aircraft.Phase.keys()[a.phase], a.controller, a.request, a.gs, a.stand, a.assigned_runway, Airport.nearest_node(a.pos), a.taxi_nodes.slice(0, 3), st.hold_cmd if st != null else "-", st.get("why") if st != null else "", a.tags.keys().filter(func(k): return k in ["was_lost", "wish", "tug", "event_disabled"])])

func _gap(l: Array) -> int:
	var last := 0.0; var g := 0.0
	for t in l + [Sim.time]: g = maxf(g, t - last); last = t
	return roundi(g)

func _think() -> void:
	for p in desks:
		if Radio.busy(p) or Radio.queue_len(p) > 0: _seen.erase(p); continue
		var act: Dictionary = Sim.ai.think(p)
		if act.is_empty(): _seen.erase(p); continue
		var key := "%d %s" % [act.ac.id, act.cmds.map(func(x): return x.t)]
		if _seen.get(p, {}).get("key", "") != key: _seen[p] = {"key": key, "t": Sim.time + rng.randf_range(1.5, 4.5)}; continue
		if Sim.time < _seen[p].t: continue
		_seen.erase(p); did(String(act.cmds[0].t)); Sim.ai._send(p, act)
	for a in Sim.aircraft:                                                   # nine wrong readbacks out of ten are noticed
		var e := Radio.pending_error(a)
		if e.is_empty() or e.left < 0.0: continue
		if not _err.has(a.id): _err[a.id] = Sim.time + rng.randf_range(1.5, 4.0) if rng.randf() < 0.9 else INF
		elif Sim.time > _err[a.id]: _err.erase(a.id); did("correct"); Radio.correct(a)
	for q in s.questions.duplicate():
		if not _open.has(q.id): _open[q.id] = Sim.time + rng.randf_range(4.0, 9.0); heard.append(Sim.time)
		elif Sim.time > _open[q.id]:
			var free: bool = not q.text.contains("enter runway") or not q.note.contains("in use")
			if not free and Sim.time < _open[q.id] + 25.0: continue
			did("question"); s.answer(q.id, free)
	if &"TWR" in desks and Sim.weather != null:
		if Sim.weather.preferred_flow(Sim.rwy_config.flow) == Sim.rwy_config.flow: _flow_t = -1.0
		elif _flow_t < 0.0: _flow_t = Sim.time + 60.0
		elif Sim.time > _flow_t: _flow_t = -1.0; did("runways"); Sim.set_runway_config(AIControllers.config_for("EAST" if Sim.rwy_config.flow == "WEST" else "WEST"))
	if &"DEL" in desks and Sim.atis.get("stale", false) and not Radio.busy(&"DEL"): did("atis"); Sim.publish_atis()
