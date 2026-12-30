extends RefCounted
## A dead machine in the tower must change what happens outside. Four computer controllers work an hour with and without it.

const P := Aircraft.Phase

func run() -> Array:
	var f := []; var only := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): only = a.substr(7)
	for q in [["radar", _radar], ["flight", _flight], ["surface", _surface], ["lights", _lights], ["short", _short], ["mixed", _mixed]]: if only == "" or only == q[0]: q[1].call(f)
	Game.building = null; Game.reset_lighting()
	return f

func _start(extra := {}) -> void:
	var c := {"seed": 4, "hour": 11.0, "weather": "fair", "traffic": 0.75, "minutes": 6000.0, "flow": "WEST", "events": false, "dynamic_weather": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}
	c.merge(extra, true); Game.start_shift(c); Sim.set_process(false); Game.building = Building.new(); Game.building.step(0.01)

func _run(s: float, each := Callable()) -> void:
	for i in int(s * 10.0):
		Sim.step(0.1)
		if i % 10 == 0 and each.is_valid(): each.call()

func _radar(f: Array) -> void:
	var n := []
	for broken in [false, true]:
		_start(); _run(300.0)
		if broken: for s in ["radar_a", "radar_b"]: Game.building.break_part(s)
		_run(900.0); var a := Sim.landed; _run(2400.0); n.append(Sim.landed - a)
		if Sim.crashed: f.append("radar %s: two planes collided" % broken)
		if broken:
			if not Outage.lost("radar") or Outage.spacing() < 3.9: f.append("nobody noticed that the radar is out")
			if not Sim.alerts.has("outage_radar"): f.append("no alert about the radar")
			for s in ["radar_a", "radar_b"]: Game.building.fix_part(s); Game.building.servers[s].state = Building.Srv.RUN
			_run(200.0)
			if Outage.lost("radar") or Outage.spacing() > 0.1: f.append("the radar is back, but nobody believes it")
			_run(900.0); a = Sim.landed; _run(1200.0); print("  20 minutes after the repair: %d landings" % (Sim.landed - a))
	print("  landings in 40 minutes: with radar %d, without %d" % n)
	if n[1] > n[0] * 0.7: f.append("without radar there are still %d landings instead of %d" % [n[1], n[0]])
	if n[1] < 4: f.append("without radar almost nobody lands: %d" % n[1])

func _flight(f: Array) -> void:
	var n := []
	for broken in [false, true]:
		_start({"seed": 6, "traffic": 1.0}); if broken: for s in ["flight_a", "flight_b"]: Game.building.break_part(s)
		_run(30.0); var worst := [1e9, -1e9, 0]
		var on := func(ac: Aircraft, c: Dictionary): if c.t == "CLEARANCE": worst[0] = minf(worst[0], Sim.time - worst[1]); worst[1] = Sim.time; worst[2] += 1
		Bus.command_executed.connect(on); _run(1500.0); Bus.command_executed.disconnect(on); n.append(worst)
	print("  clearances in 25 minutes: %d, closest %.0f s; by hand %d, closest %.0f s" % [n[0][2], n[0][0], n[1][2], n[1][0]])
	if n[1][0] < 140.0: f.append("clearances by hand come after %.0f s" % n[1][0])
	if n[1][2] > n[0][2] * 0.8: f.append("by hand Delivery is as fast as with the computer")
	if n[1][2] < 8: f.append("only %d clearances by hand" % n[1][2])

func _surface(f: Array) -> void:
	var mean := []
	for broken in [false, true]:
		_start({"seed": 8, "weather": "fog"}); Sim.wx.vis_sm = 0.4; if broken: Game.building.break_part("surface")
		_run(400.0); var n := [0, 0, 0]; var l0 := Sim.landed; var d0 := Sim.departed
		_run(2400.0, func():
			Sim.wx.vis_sm = 0.4; var m := Sim.aircraft.filter(func(a): return a.on_ground and (a.phase in [P.TAXI_OUT, P.TAXI_IN] and a.gs > 3.0)).size()
			n[0] += m; n[1] += 1; n[2] += int(m > 2))
		mean.append(float(n[0]) / n[1]); print("  fog %s ground radar: %.2f taxiing on average, more than two at once %d %% of the time, %d landed, %d left" % ["without" if broken else "with", mean[-1], 100 * n[2] / n[1], Sim.landed - l0, Sim.departed - d0])
		if broken:
			if not Outage.one_at_a_time(): f.append("nobody noticed that the ground radar is out")
			if 100 * n[2] / n[1] > 10: f.append("more than two planes taxi at once in the fog without ground radar for %d %% of the time" % (100 * n[2] / n[1]))
			if Sim.departed - d0 < 2: f.append("the ground stands still: %d departures in 40 minutes" % (Sim.departed - d0))
	if mean[1] > mean[0] * 0.75: f.append("without ground radar as many planes taxi as with it: %.2f, %.2f" % [mean[1], mean[0]])
	_start({"seed": 8}); Game.building.break_part("surface"); _run(60.0)
	if Outage.one_at_a_time(): f.append("on a clear day nobody needs the ground radar to taxi")

func _lights(f: Array) -> void:
	_start({"seed": 9, "hour": 1.0, "traffic": 0.5}); Game.reset_lighting(); Game.lighting.auto = false
	for p in Game.lighting.rwy: Game.lighting.rwy[p] = 0
	_run(300.0); var l0 := Sim.landed; _run(1200.0)
	if Sim.landed > l0: f.append("%d planes landed at night without runway lights" % (Sim.landed - l0))
	for p in Game.lighting.rwy: Game.lighting.rwy[p] = 3
	_run(1500.0); print("  night: %d landings after the lights came on" % (Sim.landed - l0))
	if Sim.landed - l0 < 3: f.append("nobody lands although the lights are on again")

## The second computer takes over: nothing may happen outside.
func _short(f: Array) -> void:
	_start(); _run(60.0); Game.building.break_part("radar_a"); _run(60.0)
	if Outage.lost("radar"): f.append("one of two radar computers failed, and Center already sends fewer")

## "Mixed": both runways take landings and takeoffs, and together more than one each.
func _mixed(f: Array) -> void:
	for both in [false, true]:
		_start({"seed": 12, "traffic": 1.0}); if both: Sim.set_runway_config({"flow": "WEST", "arr": ["27R", "27L"], "dep": ["27L", "27R"]})
		var n := {}; var close := [0]
		var on := func(ac: Aircraft, _o, now): if now == P.LANDING_ROLL or now == P.TAKEOFF_ROLL: var k := ("land " if now == P.LANDING_ROLL else "leave ") + Airport.pair_of(ac.pos, 60.0); n[k] = int(n.get(k, 0)) + 1
		Bus.phase_changed.connect(on); _run(4500.0); Bus.phase_changed.disconnect(on); close[0] = Sim.separation.losses.size()
		for l in Sim.separation.losses.slice(0, 5): print("    %d s: %s" % [l.time, l.text])
		print("  %s: %s, %d too close, crash %s" % ["both runways for both" if both else "one each", n, close[0], Sim.crashed])
		if Sim.crashed: f.append("%s: two planes collided" % ("mixed" if both else "one each"))
		if both:
			for k in ["land 09L/27R", "land 09R/27L", "leave 09L/27R", "leave 09R/27L"]: if int(n.get(k, 0)) < 5: f.append("mixed: only %d times '%s' in 75 minutes" % [int(n.get(k, 0)), k])
			if close[0] > 1: f.append("mixed: %d times too close" % close[0])
