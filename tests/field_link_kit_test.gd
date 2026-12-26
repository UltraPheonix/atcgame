extends RefCounted
## Shared tools of the airport link tests: a real Sim shift with the AirportSystems node beside it, stepped together.
## Its own suite checks that every shift gets its own airport, fed with the weather and the runways in use, and what a frame costs.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase

var k := Kit.new()
var s: AirportSystems
var fails: Array = []
var radio: Array = []                    ## [{t, from, cs, text}]

func ok(c: bool, t: String) -> void: if not c: fails.append(t)

## staff: "AI" or "PLAYER" for all, or {pos: who}
func start(cfg := {}, staff: Variant = "PLAYER") -> AirportSystems:
	var c := {"events": false, "radio": true}; c.merge(cfg, true); Radio.stop_all()
	Kit.fresh(c); Game.state = Game.State.SHIFT
	for p in Game.staffing: Game.staffing[p] = staff.get(p, "AI") if staff is Dictionary else staff
	if s == null:
		var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
		s = AirportSystems.new(); s.set_process(false); tree.root.add_child(s); s.set_process(false); Bus.radio_message.connect(_heard)
	s.rebuild(Game.config); k = Kit.new(); radio.clear(); return s

func _heard(m: Dictionary) -> void: radio.append({"t": Sim.time, "from": m.get("from", ""), "cs": m.get("callsign", ""), "text": str(m.get("text", ""))})
func said(part: String, cs := "") -> bool: return radio.any(func(m): return part.to_lower() in m.text.to_lower() and (cs == "" or m.cs == cs))
func words(n := 12) -> String: return " | ".join(PackedStringArray(radio.slice(-n).map(func(m): return "%d %s: %s" % [int(m.t), m.from, m.text])))

func stop() -> void:
	Bus.radio_message.disconnect(_heard); Game.state = Game.State.MENU; s.free(); s = null; Radio.stop_all()

func step(dt := 0.1) -> void: k.step(dt); s.advance(dt)
func go(seconds: float) -> void: for i in int(seconds * 10.0): step()
## Runs until the condition holds. Returns the seconds it took, or -1.
func until(c: Callable, most := 600.0) -> float:
	var t0 := Sim.time
	while Sim.time - t0 < most:
		if c.call(): return Sim.time - t0
		step()
	return -1.0

## An arrival already on the final, d miles out, cleared for the approach (and to land).
func on_final(cs: String, type: String, rw: String, d: float, land := true, o := {}) -> Aircraft:
	var r: Dictionary = Airport.RWY[rw]; var a := Kit.arrival(cs, type, "SALTY", "", {"phase": P.FINAL, "assigned_runway": rw})
	a.pos = r.thr - Units.dir(r.hdg) * d * Units.M_PER_NM; a.pos.y = Airport.glide_y(d * Units.M_PER_NM); a.heading = r.hdg; a.track = r.hdg; a.ias = 145.0 if type != "C172" else 70.0; a.gs = a.ias; a.on_ground = false; a.vs = -700.0
	a.approach_runway = rw; a.approach_kind = "ILS"; a.established = true; a.controller = &"TWR"; a.checked_in = true; a.cleared_land = land; a.asg_alt = 3000.0
	var st: Variant = Sim.state_of(a); st.loc = true; st.gs = true; st.v = a.gs * 0.5144
	for x in o: a.set(x, o[x])
	return a

func run() -> Array:
	await start({"seed": 5, "weather": "rain", "flow": "EAST"})
	ok(Game.field == s.f and s.f.active.arr == Array(Sim.rwy_config.arr) and s.f.rain > 0.0, "the airport is not fed: %s %s" % [s.f.active, s.f.rain])
	ok(s.f.worst("09R/27L") == 5 and s.f.told_codes("09R").min() == 5, "a rainy shift should begin on a wet, reported runway: %s" % [s.f.reported])
	ok(s.f.stands.size() == Airport.stands.size() and s.f.wind["09R"].kt > 0.0, "stands or wind missing")
	var t0 := s.f.time; go(30.0); ok(absf(s.f.time - t0 - 30.0) < 1.1, "not one step a second: %.1f" % (s.f.time - t0))
	var old := s.f; var got := [null]; s.rebuilt.connect(func(x): got[0] = x, CONNECT_ONE_SHOT); await start({"seed": 6}); ok(s.f != old and got[0] == s.f and Game.field == s.f, "the next shift needs a new airport")
	# ---- the tower hangs on the airport's electricity
	var b := Building.new(); Game.building = b; s.f.break_part("feed_north"); go(2.0); ok(not b.mains, "the tower keeps its mains when the airport has none"); s.f.set_grid("south"); go(2.0); ok(b.mains, "the mains do not come back"); Game.building = null
	# ---- cost
	var c0 := Time.get_ticks_usec()
	for i in 600: s.advance(0.1)
	print("  link: %.0f us for each tenth of a second with an empty sky" % ((Time.get_ticks_usec() - c0) / 600.0))
	s.close_runway("09L/27R", "x", "a test", false); ok(Sim.closed_runways.has("09L/27R"), "closing does nothing"); s.open_runway("09L/27R", "x"); ok(Sim.closed_runways.is_empty(), "opening does nothing")
	Sim.closed_runways["09L/27R"] = "somebody else"; s.close_runway("09L/27R", "x", "a test"); s.open_runway("09L/27R", "x"); ok(Sim.closed_runways.get("09L/27R") == "somebody else", "it opens what others closed"); Sim.closed_runways.clear()
	stop(); ok(Game.field == null, "the airport outlives the module"); return fails
