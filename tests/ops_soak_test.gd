extends RefCounted
## All four positions on autopilot for hours of simulated time: does traffic keep flowing, and does it stay apart?
## Options (user args): --hours=2 --traffic=0.6 --seeds=1,2,3 --flow=WEST --wx=fair --events=1 --dyn=1 --verbose=1

var opt := {"hours": 0.5, "traffic": 0.6, "seeds": "1", "flow": "WEST", "wx": "fair", "events": 0, "dyn": 0, "verbose": 0, "maxloss": 0, "trace": "", "seq": 0, "why": "", "from": 0}
var alerts := []
var goar := []
var verbose := false

func run() -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			if opt.has(kv[0]): opt[kv[0]] = kv[1]
	verbose = int(opt.verbose) > 0
	var f := []
	if Sim.get_script().source_code.begins_with("extends Node\n## STUB"): print("  sim.gd is still the stub: soak skipped"); return f
	Bus.alert_raised.connect(_on_alert)
	Bus.phase_changed.connect(_on_phase)
	if opt.trace != "": Bus.command_executed.connect(_on_cmd); Bus.command_rejected.connect(func(a, c, why): _on_cmd(a, c, "REJECTED " + why))
	for s in str(opt.seeds).split(","): _one(int(s), f)
	return f

func _on_alert(al: Dictionary) -> void:
	alerts.append([Sim.time, al.get("kind", ""), al.get("level", ""), al.get("text", ""), al.get("ac", [])])
	if verbose: print("    %6.0f alert %s %s: %s" % [Sim.time, al.get("level", ""), al.get("kind", ""), al.get("text", "")])

## --trace=APP or a callsign: every command as the aircraft takes it.
func _on_cmd(ac: Aircraft, cmd: Dictionary, note := "") -> void:
	if opt.trace != String(ac.controller) and opt.trace != ac.callsign and opt.trace != ac.fix: return
	var c := cmd.duplicate(); c.erase("route"); var t: String = c.t; c.erase("t")
	print("    %6.0f %-8s %-5s (%5.1f,%5.1f) %5d ft %3d kt hdg %3d  %s %s %s" % [Sim.time, ac.callsign, ac.fix, ac.pos.x / 1852.0, -ac.pos.z / 1852.0, ac.alt(), ac.ias, ac.heading, t, c, note])

func _on_phase(ac: Aircraft, old, now) -> void:
	if now == Aircraft.Phase.GO_AROUND:
		var why: String = Sim.state_of(ac).ga_reason
		goar.append(why)
		if verbose: print("    %6.0f %s goes around: %s" % [Sim.time, ac.callsign, why])

func _one(sd: int, f: Array) -> void:
	alerts.clear(); goar.clear()
	Game.start_shift({"seed": sd, "hour": 9.0, "weather": opt.wx, "traffic": float(opt.traffic), "minutes": 6000.0, "flow": opt.flow, "events": int(opt.events) > 0, "dynamic_weather": int(opt.dyn) > 0,
		"staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	Sim.set_process(false)
	var n0: int = Sim.aircraft.size()
	var t0 := Time.get_ticks_msec(); var until: float = float(opt.hours) * 3600.0
	var own := {}; var longest := {}; var chk := 0.0; var peak := 0; var load := {&"DEL": 0.0, &"GND": 0.0, &"TWR": 0.0, &"APP": 0.0}; var samples := 0
	var spacing := []; var last_land := -1.0; var said := -1.0
	var landed0: int = Sim.landed
	while Sim.time < until:
		Sim.step(0.1); chk += 0.1
		if String(opt.why) != "" and Sim.ai.last.has(StringName(opt.why)):
			var l: Dictionary = Sim.ai.last[StringName(opt.why)]
			if l.time != said and Sim.time >= float(opt.from): said = l.time; print("    %6.0f %-8s %-5s (%5.1f,%5.1f) %5d ft hdg %3d  %s  -- %s" % [Sim.time, l.ac.callsign, l.ac.fix, l.ac.pos.x / 1852.0, -l.ac.pos.z / 1852.0, l.ac.alt(), l.ac.heading, ", ".join(l.cmds.map(func(c): return c.t + (" %d" % c.hdg if c.has("hdg") else (" %d" % c.ft if c.has("ft") else (" %d" % c.kt if c.has("kt") else ""))))), l.why])
		if Sim.landed != landed0:
			if last_land >= 0.0: spacing.append(Sim.time - last_land)
			last_land = Sim.time; landed0 = Sim.landed
		if chk < 2.0: continue
		if int(opt.seq) > 0 and Sim.time >= float(opt.from) and fmod(Sim.time, float(opt.seq)) < 2.0: _table()
		chk = 0.0; samples += 1; peak = maxi(peak, Sim.aircraft.size())
		for p in load: load[p] += float(Radio.busy(p))
		_separation(own)
		for a in Sim.aircraft:
			if a.request != &"":
				var w: float = Sim.time - a.request_time
				if w > longest.get(a.request, [0.0])[0]: longest[a.request] = [w, a.callsign, Sim.time]
	var kinds := {}
	for a in alerts:
		var k := "%s/%s" % [a[2], a[1]]; kinds[k] = kinds.get(k, 0) + 1
	var stuck := []
	for a in Sim.aircraft:
		var w: float = Sim.time - a.request_time if a.request != &"" else 0.0
		if w > 600.0: stuck.append("%s %s waits %s for %d s at %s (%s)" % [a.callsign, a.phase_name(), a.request, w, a.pos.round(), a.controller])
	var h: float = float(opt.hours); var gr := {}
	for g in goar: gr[g] = gr.get(g, 0) + 1
	spacing.sort()
	print("  seed %d: %d departed, %d landed (%.0f/h), start %d peak %d, own-check losses %d, go-arounds %s, alerts %s" % [sd, Sim.departed, Sim.landed, (Sim.departed + Sim.landed) / h, n0, peak, own.size(), gr, kinds])
	print("    longest waits ", longest, "  landing gap median ", spacing[spacing.size() / 2] if spacing.size() > 0 else -1.0)
	print("    radio busy ", load.keys().map(func(p): return "%s %.0f%%" % [p, load[p] * 100.0 / maxi(samples, 1)]), "  real time %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	for k in own: print("    LOSS ", own[k])
	for s in stuck: print("    STUCK ", s)
	if own.size() > int(opt.maxloss): f.append("seed %d: %d losses of separation" % [sd, own.size()])
	for s in stuck: f.append("seed %d: %s" % [sd, s])
	if Sim.departed + Sim.landed < h * lerpf(12.0, 60.0, float(opt.traffic)) * 0.7: f.append("seed %d: only %d movements" % [sd, Sim.departed + Sim.landed])

## --seq=30: the approach sequence every 30 s.
func _table() -> void:
	var b: ApproachBrain = Sim.ai.approach; b._stamp = -1.0; b.update()
	print("    ---- %d" % Sim.time)
	for id in b.seq:
		var x: Dictionary = b.info[id]; var a: Aircraft = x.ac
		print("      %-8s %-5s d %5.1f n %5.1f %5d ft %3d kt hdg %3d>%3d | togo %4.1f t %4d sta %4d delay %4d need %4.1f %s%s%s" % [a.callsign, a.fix, x.d, x.n, a.alt(), a.ias, a.heading, a.asg_heading, x.togo, x.t, x.sta, x.delay, ApproachGeometry.plan_dist(a.type, x.sta, b._headwind(x.rwy), x.cap), "BASE " if b._note(a).base else "", "APPR " if a.approach_runway != "" else "", a.controller])

## Independent of sim/separation.gd: 3 nm or 1000 ft, 2.5 nm in trail on final, parallel and successive departures near the field exempt.
func _separation(own: Dictionary) -> void:
	var air: Array = Sim.aircraft.filter(func(a): return a.is_airborne())
	for i in air.size():
		var a: Aircraft = air[i]
		for j in range(i + 1, air.size()):
			var b: Aircraft = air[j]
			if absf(a.alt() - b.alt()) > 930.0: continue
			var d := Units.dist_nm(a.pos, b.pos)
			if d >= 3.0: continue
			if a.established and b.established and a.approach_runway == b.approach_runway and d >= 2.5: continue
			var near := Vector2(a.pos.x, a.pos.z).length() < 7000.0 and Vector2(b.pos.x, b.pos.z).length() < 12000.0 or Vector2(b.pos.x, b.pos.z).length() < 7000.0 and Vector2(a.pos.x, a.pos.z).length() < 12000.0
			if near and (not a.is_arrival or not b.is_arrival) and minf(a.alt(), b.alt()) < 3500.0: continue
			var k := "%d-%d" % [a.id, b.id]
			if d < 2.95 and (not own.has(k) or own[k].d > d):
				own[k] = {"d": snappedf(d, 0.01), "t": roundi(Sim.time), "a": _desc(a), "b": _desc(b)}

func _desc(a: Aircraft) -> String:
	return "%s %s %s (%.1f,%.1f) %d>%d hdg %d>%d" % [a.callsign, a.phase_name(), a.controller, a.pos.x / 1852.0, -a.pos.z / 1852.0, a.alt(), a.asg_alt, a.heading, a.asg_heading]
