extends RefCounted
## Twenty minutes each of storm, snow, fog and a clear dawn with every position worked by the AI controllers: traffic keeps flowing, nobody
## goes around without a reason, and no team is ever on a runway that somebody lands on.
## args: --link_only=storm,snow --link_minutes=20 --link_watch=1
const LinkKit := preload("res://tests/field_link_kit_test.gd")
const P := Aircraft.Phase
const DAYS := {
	"storm": {"weather": "storm", "hour": 16.0, "traffic": 0.7, "seed": 41, "flow": "WEST"}, "snow": {"weather": "snow", "hour": 9.0, "traffic": 0.6, "seed": 42, "flow": "WEST"},
	"fog": {"weather": "fog", "hour": 7.5, "traffic": 0.6, "seed": 43, "flow": "EAST"}, "dawn": {"weather": "clear", "hour": 6.2, "traffic": 0.8, "seed": 44, "flow": "WEST"}}

static func arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.get_slice("=", 1)
	return d

func run() -> Array:
	var out := []; var only := arg("link_only", "storm,snow,fog,dawn").split(",")
	var lk := LinkKit.new()
	for d in only: out.append_array(await day(lk, d, float(arg("link_minutes", "20"))))
	lk.stop(); return out

func day(lk: LinkKit, name: String, minutes: float) -> Array:
	var c: Dictionary = DAYS[name].duplicate(); c.merge({"modules": true, "events": true, "dynamic_weather": true})
	if arg("link_seed", "") != "": c.seed = int(arg("link_seed", "1"))
	var fake_snow: bool = name == "snow" and not WeatherState.PRESETS.has("snow"); if fake_snow: c.weather = "overcast"
	var s := await lk.start(c, "AI"); var bad := []; var ga := []; var no := {}; var t0 := Time.get_ticks_msec(); var on := {}; var watch := arg("link_watch", "") == "1"; var low := [6]; var off := arg("link_off", "") == "1"     # the same shift without the airport, to compare
	var on_phase := func(a, _o, p):
		if p == P.GO_AROUND: ga.append("%d %s: %s" % [int(Sim.time), a.callsign, Sim.state_of(a).ga_reason]); if Sim.state_of(a).ga_reason == "" and s.aids.hazard(a.approach_runway if a.approach_runway != "" else a.assigned_runway) == "": ga[-1] += "(sent by a controller, no hazard)"
		if p == P.CRASHED: bad.append("%s crashed at t=%d" % [a.callsign, int(Sim.time)])
		if p == P.LANDING_ROLL and not s.f.on_runway(AirportField.SIDE[a.approach_runway]).is_empty(): bad.append("%s landed with %s on the runway, t=%d" % [a.callsign, s.f.on_runway(AirportField.SIDE[a.approach_runway])[0].name, int(Sim.time)])
		if p == P.TAKEOFF_ROLL and not s.f.on_runway(AirportField.SIDE[a.assigned_runway]).is_empty(): bad.append("%s took off with a team on the runway, t=%d" % [a.callsign, int(Sim.time)])
	var on_no := func(_a, cm, why): var x := "%s: %s" % [cm.get("t", ""), why]; no[x] = no.get(x, 0) + 1
	Bus.phase_changed.connect(on_phase); Bus.command_rejected.connect(on_no)
	while Sim.time < minutes * 60.0 and not Sim.crashed:
		if fake_snow: Sim.wx.temp_c = -3.0; Sim.wx.dew_c = -4.0; Sim.wx.precip = "snow"; Sim.wx.precip_rate = 0.6; Sim.wx.vis_sm = 1.5; Sim.wx.rvr_ft = 5000.0
		if off: lk.k.step()
		else: lk.step()
		if int(Sim.time * 10.0) % 10 == 0: for p in AirportField.PAIRS: low[0] = mini(low[0], s.f.worst(p)); for j in s.f.on_runway(p): on[p] = on.get(p, 0) + 1
	Bus.phase_changed.disconnect(on_phase); Bus.command_rejected.disconnect(on_no)
	print("  %s: %.0f min, %d departed, %d landed, %d diverted, worst code %d, %d trips onto a runway %s, close calls %d, %.0f s real" % [name, Sim.time / 60.0, Sim.departed, Sim.landed, s.aids.diverted.size(), low[0], s.teams.trips, on, s.teams.close_calls, (Time.get_ticks_msec() - t0) / 1000.0])
	print("    go-arounds: ", ga); print("    refused: ", no); print("    trouble: ", s.trouble.history.map(func(h): return "%s %s %ds" % [h.kind, h.how, int(h.seconds)]), " now ", s.trouble.running.map(func(x): return x.kind), " event ", Sim.events.history.map(func(h): return h.kind))
	if watch: for r in s.record: print("      %5d %-8s %s" % [int(r.t), r.who, r.text])
	if watch: for r in lk.radio: if r.cs in ["Ops 1", "Snow team", "Electrician"]: print("      radio %5d %s: %s" % [int(r.t), r.from, r.text])
	if s.teams.close_calls > 0: bad.append("%d close calls with a team" % s.teams.close_calls)
	for g in ga: if g.ends_with(": ") or "no hazard" in g or "vehicle" in g: bad.append("unexplained go-around: " + g)
	var flying := minutes - (10.0 if Sim.rwy_config.flow != c.flow else 0.0)      # runways turned round: whoever was on the way in has to fly to the other end, 25 miles and more
	if Sim.landed < flying * 0.25: bad.append("only %d landings" % Sim.landed)
	if Sim.departed < minutes * 0.2: bad.append("only %d departures" % Sim.departed)
	for l in Sim.separation.losses: if l.kind == "runway": bad.append("incursion: " + l.text)
	bad.append_array(lk.k.fails); return bad.map(func(x): return name + ": " + x)
