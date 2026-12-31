extends RefCounted
## How close the computer at Approach brings one landing behind the other, measured with every desk run by the computer and more planes waiting outside than
## the runway can take. A gap that is far longer than the rules ask for is an empty runway, and a promise of so many landings an hour that nobody can keep.
## args: --gaps_minutes=60 --gaps_seeds=11,23 --gaps_wx=clear,rain --gaps_rate=80 (0 = the usual traffic) --gaps_trace=1 (every landing) --gaps_air=1 (where the time on the frequency goes)
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
var trace := false

static func arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="): return a.get_slice("=", 1)
	return d

func run() -> Array:
	var out := []; var minutes := float(arg("gaps_minutes", "45")); var rate := float(arg("gaps_rate", "80")); trace = arg("gaps_trace", "") == "1"
	for wx in arg("gaps_wx", "clear,rain").split(","):
		var all := []; var around := 0; var lost := 0; var landed := 0; var departed := 0; var secs := 0.0; var later := 0
		for seed_ in arg("gaps_seeds", "11,23").split(","):
			var r := shift(wx, int(seed_), minutes, rate); all.append_array(r.gaps); around += r.around.size(); lost += r.lost; landed += r.landed; later += r.later; departed += r.departed; secs += minutes * 60.0; out.append_array(r.bad)
		all.sort()
		var mean := 0.0; for g in all: mean += g / maxf(all.size(), 1.0)
		print("  %s, rate %d: %.1f landings and %.1f departures an hour; %d gaps, mean %d s, median %d s; %d go-arounds, %d losses; once the line runs (after 30 minutes) %.1f landings an hour" % [wx, rate, landed * 3600.0 / secs, departed * 3600.0 / secs, all.size(), mean, all[all.size() / 2] if not all.is_empty() else 0, around, lost, later * 3600.0 / maxf(secs - 1800.0 * arg("gaps_seeds", "11,23").split(",").size(), 1.0)])
	return out

func shift(wx: String, seed_: int, minutes: float, rate: float) -> Dictionary:
	var k := Kit.new()
	Kit.fresh({"modules": true, "radio": true, "weather": wx, "seed": seed_, "traffic": 1.0 if rate > 0.0 else 0.7, "flow": arg("gaps_flow", "WEST")})
	for p in Game.staffing: Game.staffing[p] = "AI"
	if rate > 0.0: Sim.traffic.rate = rate; Sim.traffic.least = 60.0
	var t0 := Time.get_ticks_msec(); var gaps := []; var around := []; var downs := {}; var notes := {}; var late := {}; var brain: ApproachBrain = Sim.ai.approach
	var steady := [0]
	var on_phase := func(a: Aircraft, _o, p):
		if p == P.GO_AROUND: around.append("%d %s: %s" % [int(Sim.time), a.callsign, Sim.state_of(a).ga_reason])
		if p == P.CRASHED: k.bad("%s crashed at %d s" % [a.callsign, int(Sim.time)])
		if p == P.LANDING_ROLL:
			var rw := a.approach_runway if a.approach_runway != "" else a.assigned_runway
			var l: Array = downs.get(rw, []); downs[rw] = [Sim.time, a]; steady[0] += int(Sim.time > 1800.0)
			var nt: Dictionary = notes.get(a.id, {})
			for mark in [30, 25, 20, 15, 10, 5]: if nt.has("t%d" % mark): late.get_or_add(mark, []).append(Sim.time - nt["t%d" % mark])
			if not l.is_empty() and Sim.time > 600.0:
				if nt.get("lead", "") == l[1].callsign: gaps.append(Sim.time - l[0])
				if trace: print("   %5d %s %s %s behind %s %s: %d s (wanted %d), slack at 20/15/10/5 miles %s %s" % [int(Sim.time), rw, a.callsign, a.type, l[1].callsign, l[1].type, int(Sim.time - l[0]), int(brain.gap_s(l[1], a, rw)), [nt.get(20), nt.get(15), nt.get(10), nt.get(5)], nt.get("d", {})])
	var lags := []
	var on_cmd := func(a: Aircraft, _c): var l: Dictionary = Sim.ai.last.get(&"APP", {}); if not l.is_empty() and l.ac == a and a.is_arrival and not l.has("done"): l["done"] = true; lags.append(Sim.time - l.time)
	var air := {}      # where the time on the frequency of Approach goes
	var on_air := func(q: Dictionary):
		if str(q.pos) != "APP": return
		var a: Aircraft = Sim.aircraft_by_id(q.ac_id) if Sim.has_method("aircraft_by_id") else null; if a == null: for o in Sim.aircraft: if o.id == q.ac_id: a = o
		var kind := "%s %s %s" % [q.from, "?" if a == null else ("in" if a.is_arrival else "out"), q.kind]; if q.kind == "VECTORS" and arg("gaps_air", "") == "2": print("      ", int(Sim.time), " ", q.text, " ", brain.info.get(q.ac_id, {}).get("d", 0), " h", a.asg_heading, " legs ", Sim.state_of(a).legs, " ", Sim.ai.last[&"APP"].why, " t-", int(Sim.time - Sim.ai.last[&"APP"].time))
		var s: Array = air.get_or_add(kind, [0, 0.0]); s[0] += 1; s[1] += float(q.dur)
	Bus.transmission_started.connect(on_air)
	Bus.phase_changed.connect(on_phase); Bus.command_executed.connect(on_cmd)
	var plain := arg("gaps_plain", "") == "1"; var outs := 0; var watch := arg("gaps_watch", ""); var seen := -1.0; var load_ := 0.0; var n := 0; var held := 0
	while Sim.time < minutes * 60.0 and not Sim.crashed:
		if plain: Sim.step(0.1)
		else: k.step()
		var l: Dictionary = Sim.ai.last.get(&"APP", {})
		if not l.is_empty() and l.time != seen:       # what Approach has just decided, and how the plane stands to the one ahead at that moment
			seen = l.time; var off: bool = l.why.contains("another turn") or l.why.contains("round again"); outs += int(off); if off and arg("gaps_trace", "") == "1": print("      out: ", int(Sim.time), " ", l.ac.callsign, " ", l.why)
			var x: Dictionary = brain.info.get(l.ac.id, {})
			if not x.is_empty(): notes.get_or_add(l.ac.id, {"d": []}).d.append("%s@%d d%.1f n%.1f to%.1f slk%+d" % ["+".join(l.cmds.map(func(c): return "%s%s" % [c.t.left(3), str(int(c.get("hdg", c.get("kt", c.get("ft", 0))))) if c.t in ["HEADING", "SPEED", "ALTITUDE"] else ""])), int(Sim.time), x.d, x.n, x.togo, int(_slack(brain, x))])
		if watch != "" and int(Sim.time * 10.0 + 0.5) % 100 == 0:
			for id in brain.info:
				var x: Dictionary = brain.info[id]; var a: Aircraft = x.ac
				if a.callsign in watch.split(","): print("      %5d %s d%.1f n%.1f to%.1f lands %d wanted %d behind %s; %d kt (%d) h%d (%d) %d ft, %s %s" % [int(Sim.time), a.callsign, x.d, x.n, x.togo, int(Sim.time + x.t), int(Sim.time + x.sta), x.lead.callsign if x.has("lead") else "-", int(a.ias), int(a.asg_speed), int(a.heading), int(a.asg_heading), int(a.alt()), a.approach_runway, "base" if brain._note(a).base else ""])
		if int(Sim.time * 10.0 + 0.5) % 50 != 0: continue
		load_ += Sim.ai.load_of(&"APP"); n += 1; held += int(Sim.traffic._backlog() > Sim.traffic.MAX_BACKLOG or Sim.traffic._inbound() > 12)
		for id in brain.info:
			var x: Dictionary = brain.info[id]; if not x.has("lead"): continue
			var nt: Dictionary = notes.get_or_add(id, {"d": []}); nt.lead = x.lead.callsign
			for mark in [30, 25, 20, 15, 10, 5]: if x.togo < mark and not nt.has(mark): nt[mark] = int(_slack(brain, x)); nt["t%d" % mark] = Sim.time + x.t
	Bus.transmission_started.disconnect(on_air); if arg("gaps_air", "") == "1": for q in air: print("      air: %s %d times, %d s" % [q, air[q][0], air[q][1]])
	Bus.phase_changed.disconnect(on_phase); Bus.command_executed.disconnect(on_cmd); lags.sort()
	print("  %s seed %d: %d landed, %d departed, go-arounds %s, losses %s, frequency in use %d%%, planes kept outside %d%%, %d taken out of the line (%.0f s real)" % [wx, seed_, Sim.landed, Sim.departed, around, Sim.separation.losses.map(func(l): return "%d %s" % [int(l.time), l.text]), 100 * load_ / n, 100 * held / n, outs, (Time.get_ticks_msec() - t0) / 1000.0])
	var words := []
	for mark in late: late[mark].sort(); words.append("%d miles %+d s (%+d to %+d)" % [mark, late[mark][late[mark].size() / 2], late[mark][late[mark].size() / 5], late[mark][late[mark].size() * 4 / 5]])
	print("    lands later than foreseen, from ", ", ".join(words), "; from the decision to the turn %.0f s, one in ten more than %.0f s; %d orders to arrivals" % [lags[lags.size() / 2], lags[lags.size() * 9 / 10], lags.size()])
	return {"gaps": gaps, "around": around, "lost": Sim.separation.losses.size(), "landed": Sim.landed, "later": steady[0], "departed": Sim.departed, "bad": k.fails.map(func(q): return "%s %d: %s" % [wx, seed_, q])}

## Seconds by which it comes later than it could behind the one ahead: the empty runway this gap has in it.
func _slack(brain: ApproachBrain, x: Dictionary) -> float:
	if not x.has("lead") or not brain.info.has(x.lead.id): return 0.0
	var y: Dictionary = brain.info[x.lead.id]
	return x.t - y.t - brain.gap_s(x.lead, x.ac, x.rwy)
