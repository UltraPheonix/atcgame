extends RefCounted
## Nobody is forgotten when a desk changes hands, a runway closes or an approach goes wrong: the computer controllers finish what the
## player began, every emergency ends, and nobody uses one strip of concrete from both ends.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
var out := []

func ok(c: bool, what: String) -> void: if not c: out.append(what)

func start(player := []) -> void:
	var s := {}; for p in [&"DEL", &"GND", &"TWR", &"APP"]: s[p] = "PLAYER" if p in player else "AI"
	Game.start_shift({"seed": 3, "hour": 10.0, "weather": "clear", "traffic": 0.0, "minutes": 6000.0, "flow": "WEST", "events": false, "dynamic_weather": false, "staffing": s, "empty": true})
	Sim.set_process(false); Sim._radio_steps = true; Radio.stop_all()
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)

func go(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1)

## Seconds until it is true, or -1.
func until(c: Callable, most := 600.0) -> float:
	var t := Sim.time
	while Sim.time - t < most:
		if c.call(): return Sim.time - t
		Sim.step(0.1)
	return -1.0

func on_final(cs: String, nm: float, o := {}) -> Aircraft:
	var f := Airport.final_point("27R", nm); var x := {"phase": P.FINAL, "approach_runway": "27R", "pos": Vector3(f.x, Airport.glide_y(nm * 1852.0), f.z), "controller": &"TWR", "checked_in": true, "asg_alt": 3000.0, "airline": "MBA"}
	x.merge(o, true); return Kit.arrival(cs, "A320", "KELPP", "3", x)

func at_line(cs: String, rw := "27L") -> Aircraft:
	return Kit.departure(cs, "A320", "", "SALTY", {"phase": P.HOLD_SHORT, "assigned_runway": rw, "controller": &"TWR", "has_clearance": true, "checked_in": true, "airline": "MBA"})

func from_stand(cs: String) -> Aircraft:
	return Kit.departure(cs, "A320", "7", "SALTY", {"has_clearance": true, "controller": &"GND", "airline": "MBA"})

func tell(a: Aircraft, c: Dictionary) -> bool: return Sim.execute(a, c).ok

func run() -> Array:
	for f in [_towed, _hold_position, _rejected, _gate, _break_off, _leads_away, _forgotten, _closed, _both_ends, _low_overhead, _radio_out, _gear_off, _take_over, _trucks, _on_top, _sweep]: f.call()
	Sim.running = false; return out

## The next node of its route need not be joined to the one it stands at: Ground must still find an answer.
func _towed() -> void:
	start(); var a := from_stand("TOW1"); a.phase = P.TAXI_OUT; a.gs = 0.0; a.pos = Airport.nodes["K_S18"].p; a.taxi_nodes = Airport.route("K_S20", Airport.entries("27L")[0].node); Sim.state_of(a).hold_cmd = true
	ok(not Airport.edges.has("K_S18>K_S20"), "the test needs two nodes that are not joined")
	var act: Dictionary = Sim.ai._unstick(a, Sim.ai._on_field()); ok(not act.is_empty() and act.cmds[0].t == "CONTINUE_TAXI", "Ground has no answer for one that was towed off its route: %s" % act)

## The player stops somebody and gives the desk back.
func _hold_position() -> void:
	for w in ["pushback", "taxi out", "lined up", "vacating"]:
		start(); var a: Aircraft; var desk := &"GND"
		match w:
			"pushback": a = from_stand("HLD1"); until(func(): return a.phase == P.PUSHBACK); go(15)
			"taxi out": a = from_stand("HLD2"); until(func(): return a.phase == P.TAXI_OUT and a.gs > 8.0)
			"lined up": a = at_line("HLD3"); desk = &"TWR"; until(func(): return a.phase == P.LINED_UP)
			"vacating": a = on_final("HLD4", 3.0); desk = &"TWR"; until(func(): return a.phase == P.VACATING); go(4)
		Game.set_staffing(desk, "PLAYER"); ok(tell(a, {"t": "HOLD_POSITION"}), w + ": it does not hold"); go(30); ok(a.gs < 0.5 and a.on_ground, "%s: it goes on although it was told to hold" % w)
		if w == "lined up": ok(Sim.available_commands(a, &"TWR").any(func(x): return x.t == "TAKEOFF" and x.enabled), "after hold position it cannot be cleared for takeoff again")
		var done := func(): return a.phase == P.ARRIVED or not a.on_ground
		Game.set_staffing(desk, "AI"); ok(until(done, 900.0) >= 0.0, "%s: still held 15 minutes after the desk was given back" % w)

func _rejected() -> void:
	start([&"TWR"]); var a := at_line("REJ1"); tell(a, {"t": "TAKEOFF", "runway": "27L"}); until(func(): return a.ias > 80.0); ok(tell(a, {"t": "CANCEL_TAKEOFF"}), "it does not stop at 80 knots")
	Game.set_staffing(&"TWR", "AI"); until(func(): return a.gs < 1.0); ok(until(func(): return not a.on_ground, 900.0) >= 0.0, "a rejected takeoff never gets a second try: %s with %s" % [a.phase_name(), a.controller])
	# one that stopped and is still taxiing back must not keep the others on the ground
	start([&"TWR", &"GND"]); a = at_line("REJ2"); tell(a, {"t": "TAKEOFF", "runway": "27L"}); until(func(): return a.ias > 80.0); tell(a, {"t": "CANCEL_TAKEOFF"}); until(func(): return a.gs < 1.0); tell(a, {"t": "CONTACT", "pos": &"GND"})
	var b := at_line("REJ3"); Game.set_staffing(&"TWR", "AI"); ok(until(func(): return not b.on_ground, 500.0) >= 0.0, "nobody takes off any more after a rejected takeoff")

## Tower cannot help one that is still at its gate, so the crew does not go there.
func _gate() -> void:
	start([&"GND"]); var a := from_stand("GAT1"); go(5); ok(not tell(a, {"t": "CONTACT", "pos": &"TWR"}), "it changes to Tower from the gate, where nobody can help it"); Game.set_staffing(&"GND", "AI")
	ok(until(func(): return a.phase == P.PUSHBACK, 600.0) >= 0.0, "it never pushes back"); Game.set_staffing(&"GND", "PLAYER"); ok(not tell(a, {"t": "CONTACT", "pos": &"TWR"}), "it changes to Tower while it is pushed back")

func _break_off() -> void:
	start([&"APP", &"TWR"]); var f := Airport.final_point("27R", 13.0)
	var a := Kit.arrival("BRK1", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(f.x, Units.y_from_alt(3000), f.z + 3500.0), "heading": 300.0, "track": 300.0, "asg_heading": 300.0, "asg_alt": 3000.0, "ias": 190.0})
	tell(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"}); ok(until(func(): return a.established, 200.0) >= 0.0, "it does not join"); go(40); tell(a, {"t": "CANCEL_APPROACH"}); go(30)
	ok(absf(Units.turn(a.heading, 270.0)) < 12.0, "after cancel approach it turns to %d instead of flying straight on" % a.heading)

## Cleared for the approach on a heading that leads away from it, by a player who then leaves.
func _leads_away() -> void:
	start([&"APP"]); var a := Kit.arrival("DIV1", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(12000, Units.y_from_alt(4000), -9000), "heading": 20.0, "track": 20.0, "asg_heading": 20.0, "asg_alt": 4000.0, "ias": 210.0})
	tell(a, {"t": "APPROACH", "runway": "27R", "kind": "ILS"}); go(5); Game.set_staffing(&"APP", "AI"); ok(until(func(): return a.on_ground, 2400.0) >= 0.0, "cleared on a heading that leads away it flies on for ever, now %d miles out" % Units.dist_nm(a.pos, Vector3.ZERO))

## A player's arrival on a heading nobody changes any more asks for another one.
func _forgotten() -> void:
	start([&"APP"]); var a := Kit.arrival("LOS1", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(60000, Units.y_from_alt(5000), 0), "heading": 90.0, "track": 90.0, "asg_heading": 90.0, "asg_alt": 5000.0, "ias": 230.0})
	var said := []; var f := func(m): if m.get("from", "") == "PILOT": said.append(m.get("text", ""))
	Bus.radio_message.connect(f); go(200); Bus.radio_message.disconnect(f); ok(said.any(func(x): return "heading" in x), "an arrival that flies out of the airspace never says a word: %s" % [said])

func _closed() -> void:
	start([&"TWR"]); var a := at_line("CLO1"); tell(a, {"t": "TAKEOFF", "runway": "27L"}); go(3); Game.set_staffing(&"TWR", "AI"); Sim.events.trigger("debris", {"pair": "09R/27L", "shut": true})
	ok(until(func(): return not a.on_ground or not Sim.closed_runways.has("09R/27L"), 700.0) > 60.0 and a.on_ground, "it takes off from a closed runway")
	ok(until(func(): return not a.on_ground, 700.0) >= 0.0, "it never leaves after the runway has been opened again")
	start([&"TWR"]); var b := on_final("CLO2", 4.0); Sim.closed_runways["09L/27R"] = "debris"; var pts: int = Sim.score.points; tell(b, {"t": "GO_AROUND"}); go(1)
	ok(Sim.score.points >= pts, "sending somebody around because the runway is closed costs %d points" % (pts - Sim.score.points)); Sim.closed_runways.clear()

## The wind has turned: one waits at either end of the same runway.
func _both_ends() -> void:
	start(); var a := at_line("END1", "27L"); var b := at_line("END2", "09R"); a.request = &""; b.request = &""
	ok(until(func(): return not a.on_ground and not b.on_ground, 700.0) >= 0.0, "one of the two never leaves"); for l in Sim.separation.losses: if l.kind == "runway": ok(false, "both ends at once: " + l.text)

## Somebody low over the departure end: the next departure waits until it is out of the way.
func _low_overhead() -> void:
	start([&"APP"]); var o := Kit.arrival("LOW1", "A320", "KELPP", "3", {"airline": "MBA", "controller": &"APP", "checked_in": true, "pos": Vector3(1500, Units.y_from_alt(3000), 100), "heading": 270.0, "track": 270.0, "asg_heading": 270.0, "asg_alt": 3000.0, "ias": 180.0})
	var a := at_line("LOW2"); until(func(): return a.cleared_takeoff, 400.0); ok(Units.dist_h(o.pos, Airport.RWY["27L"].end) > 8500.0, "cleared for takeoff right under %s at %d ft" % [o.callsign, o.alt()])

func _radio_out() -> void:
	start([&"TWR"]); var a := on_final("RAD1", 8.0); go(2); ok(Sim.events.trigger("radio", {"ac": a}), "no radio failure"); go(20); tell(a, {"t": "LIGHT", "signal": "flashing_red"}); Game.set_staffing(&"TWR", "AI")
	ok(until(func(): return a.on_ground, 2400.0) >= 0.0, "without a radio and sent around it never comes back, now %d miles out" % Units.dist_nm(a.pos, Vector3.ZERO)); go(120); ok(Sim.events.current.is_empty(), "the radio failure never ends")

## Tower's player takes it off the approach at once, so it cannot go around any more: the checklist still has to end.
func _gear_off() -> void:
	start([&"TWR", &"APP"]); var a := on_final("GER1", 6.0); go(2); ok(Sim.events.trigger("gear", {"ac": a, "real": false}), "no gear problem"); go(3); tell(a, {"t": "CONTACT", "pos": &"APP"}); go(6); tell(a, {"t": "HEADING", "hdg": 330}); tell(a, {"t": "ALTITUDE", "ft": 3000})
	Game.set_staffing(&"TWR", "AI"); Game.set_staffing(&"APP", "AI"); ok(until(func(): return a.on_ground, 2600.0) >= 0.0, "it never lands"); ok(a.gear > 0.9, "it lands with the gear only %d%% down" % (a.gear * 100.0)); ok(until(func(): return Sim.events.current.is_empty(), 300.0) >= 0.0, "the gear emergency never ends")

## A desk is only charged for the time the player had it.
func _take_over() -> void:
	start(); Sim.ai.holds[&"GND"] = true; var a := from_stand("WAI1"); until(func(): return a.request == &"PUSH"); go(400); var pts: int = Sim.score.points; Game.set_staffing(&"GND", "PLAYER"); go(10)
	ok(Sim.score.points == pts, "taking over Ground costs %d points for a wait that was not the player's" % (pts - Sim.score.points)); Sim.ai.holds.clear()

## A truck waits at the edge of a runway until the aircraft on it has gone by, and drives on afterwards.
func _trucks() -> void:
	start([&"TWR"]); var a := at_line("TRK1"); tell(a, {"t": "TAKEOFF", "runway": "27L"}); until(func(): return a.ias > 100.0)
	var g = Sim.modules.vehicles; var v: Dictionary = g.list.filter(func(x): return x.kind == "ops")[0]; var z: float = Airport.PAIRS["09R/27L"].z
	v.pos = Vector3(a.pos.x - 420.0, 0, z + 75.0); v.heading = 0.0; g._drive(v, [Vector3(v.pos.x, 0, z - 80.0)]); v.state = "inspect"; var near := [1e9]
	var over := func() -> bool:
		if absf(v.pos.z - z) < 23.0 and a.pos.y < 30.0: near[0] = minf(near[0], absf(a.pos.x - v.pos.x))
		return v.state == "inspecting"
	ok(until(over, 200.0) >= 0.0, "the truck never gets across"); ok(near[0] > 250.0, "a truck crosses the runway %d m in front of a departure" % near[0])

## Without a radio it still looks at the runway before it lands there.
func _on_top() -> void:
	start([&"TWR"]); var a := on_final("TOP1", 5.0); go(2); ok(Sim.events.trigger("radio", {"ac": a}), "no radio failure"); var b := at_line("TOP2"); b.phase = P.LINED_UP; b.gs = 0.0; b.taxi_nodes = []
	b.pos = Airport.RWY["27R"].thr + Units.dir(Airport.RWY["27R"].hdg) * 60.0; b.heading = Airport.RWY["27R"].hdg
	until(func(): return a.phase in [P.GO_AROUND, P.LANDING_ROLL, P.CRASHED], 300.0); ok(a.phase == P.GO_AROUND, "with its radio out it lands on top of one that stands on the runway: %s" % a.phase_name())

## A runway is not opened again while the truck is still on it.
func _sweep() -> void:
	start([&"TWR"]); ok(Sim.events.trigger("debris", {}), "no debris"); var g = Sim.modules.vehicles
	ok(until(func(): return Sim.events.current.has("reopen") and not g._inspection.is_empty() and g._inspection.state == "work", 900.0) >= 0.0, "the truck never gets to the debris")
	g._inspection.t = 1e9; var pair: String = Sim.events.current.pair; until(func(): return Sim.time > Sim.events.current.get("reopen", 0.0) + 30.0, 900.0)
	ok(Sim.closed_runways.has(pair), "runway %s opens with the truck still standing on it" % pair); ok(until(func(): return Sim.closed_runways.is_empty(), 400.0) >= 0.0, "it never opens again")
