extends RefCounted
## Every emergency played three ways (EMERGENCIES.md): well, slowly, and nobody does anything. The endings differ, each is a story that can be told afterwards, and nothing hangs.
## --kind=engine  --way=well|slow|none   one of them, --talk prints what everybody says
const P := Aircraft.Phase
var f := []; var a := {}; var heard := []
func ok(c: bool, t: String) -> void: if not c: f.append(t)

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; Bus.staff_said.connect(_hear.bind("colleague")); Bus.toast.connect(func(t, _k): heard.append([Sim.time, "caption", t]))
	var ends := {}
	for kind: String in ["engine", "fire", "bird", "medical", "fuel", "gear", "radio", "debris"]:
		if a.has("kind") and a.kind != kind: continue
		for way: String in ["well", "slow", "none"]:
			if a.has("way") and a.way != way: continue
			var e := await _play(kind, way); ends["%s %s" % [kind, way]] = e
		if not a.has("way"):
			var w: Dictionary = ends[kind + " well"]; var n: Dictionary = ends[kind + " none"]
			ok(w.get("ok", false), "%s: handled well and still bad: %s" % [kind, w.get("text", "")]); ok(w.get("text", "") != n.get("text", "-") and (not n.get("ok", true) or n.get("points", 0) < w.get("points", 0)), "%s: doing nothing ends like doing it well: %s" % [kind, n.get("text", "")])
	Game.to_menu(); return f

func _hear(_id: String, t: String, who := "") -> void: heard.append([Sim.time, who, t])

func _start(way: String, kind := "") -> void:
	var staff := {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "PLAYER" if way == "none" and not kind in ["gear", "radio", "debris"] else "AI"}
	Game.start_shift({"seed": int(a.get("seed", 7)), "hour": 10.0, "weather": "fair", "traffic": 0.35, "minutes": 240.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": staff, "help": "controller"}); heard.clear()

func _play(kind: String, way: String) -> Dictionary:
	_start(way, kind); var real := "engine" if kind == "fire" else kind; var tree: SceneTree = Engine.get_main_loop()
	var data := {"fire": kind == "fire", "back": true, "real": true, "burst": 1.0}; var t := 0.0; var started := false
	if Game.field != null and not Game.field.line.is_connected(_line): Game.field.line.connect(_line)
	while t < 2400.0 and not started: _go(5.0, "well"); t += 5.0; started = Sim.events.trigger(real, data) if t > 30.0 else false
	ok(started, "%s never begins" % kind); if not started: return {}
	var c: Dictionary = Sim.events.current; var t0: float = Sim.time; var p0: int = Sim.scoring.points; var who: String = c.ac.callsign if c.ac != null else "-"
	while Sim.time - t0 < 3600.0 and not Sim.events.current.is_empty() and Game.state == Game.State.SHIFT:
		_act(kind, way, c, Sim.time - t0); _go(1.0, way)
		if a.has("trace") and int(Sim.time - t0) % 60 == 0 and c.ac != null: print("  t%4d %s %s %s ap=%s alt=%d d=%.1f own=%s wait=%s guided=%s pat=%d" % [Sim.time - t0, c.step, c.ac.phase_name(), c.ac.controller, c.ac.approach_runway, c.ac.alt(), Units.dist_nm(c.ac.pos, Vector3.ZERO), c.has("own"), c.has("wait"), c.has("guided"), Sim.time - float(c.get("patience", 0.0))])
		if int(Sim.time) % 60 == 0: await tree.process_frame
	var e: Dictionary = c.entry; e.points = 0; for m in Sim.scoring.moments: if m.text == e.get("text", ""): e.points = m.points
	if Sim.crashed: e.text = "%s crashed" % who; e.ok = false
	print("== %s, %s (%s): %d min. %s" % [kind, way, who, roundi((Sim.time - t0) / 60.0), e.get("text", "STILL RUNNING, step %s" % c.get("step", ""))])
	for s: Dictionary in c.get("story", []): print("     %s  %s" % [UiKit.clock(s.h), s.text])
	if a.has("talk"): for h in heard: if h[0] >= t0: print("       %5d  %-9s %s" % [int(h[0] - t0), h[1], h[2]])
	ok(e.has("text"), "%s %s never ends, step %s" % [kind, way, c.get("step", "")]); ok(kind == "radio" or c.get("story", []).size() >= 3, "%s %s leaves no story" % [kind, way])
	ok(not heard.any(func(h): return h[1] == "caption" and ("handled" in h[2] or "emergency" in h[2].to_lower())), "%s %s announces itself like a game" % [kind, way]); return e

func _line(who: String, text: String, _u: bool) -> void: heard.append([Sim.time, who, text])
func _go(s: float, way: String) -> void:
	for i in int(s * 10.0):
		Sim.step(0.1); Radio._process(0.1)
		if i % 10 == 0: _tower(way)

## The rest of the tower work, so that ordinary planes land and leave: everything but the plane in trouble, unless it is played well or slowly.
func _tower(way: String) -> void:
	var sick: Aircraft = Sim.events.current.get("ac") if not Sim.events.current.is_empty() else null
	for x: Aircraft in Sim.aircraft:
		if x == sick and way == "none": continue
		if x.controller == &"TWR" and x.phase == P.FINAL and not x.cleared_land and x.checked_in and Sim.separation.landing_blocked_by(x) == null and not Sim.closed_runways.has(Airport.RWY[x.approach_runway].pair): _tell(x, {"t": "LAND", "runway": x.approach_runway})
		elif x.controller == &"TWR" and x.phase == P.HOLD_SHORT and x.request == &"TAKEOFF" and int(Sim.time) % 20 == 0:
			if not Sim.closed_runways.has(Airport.RWY[x.assigned_runway].pair) and Sim.separation.takeoff_advice(x, x.assigned_runway).get("ok", false): _tell(x, {"t": "TAKEOFF", "runway": x.assigned_runway})
		elif x.controller == &"TWR" and x.request == &"CROSS" and int(Sim.time) % 30 == 0: _tell(x, {"t": "CROSS", "runway": ""})
		elif x.controller == &"TWR" and x.is_arrival and x.phase == P.GO_AROUND and x.alt() > 1500.0: _tell(x, {"t": "CONTACT", "pos": &"APP"})
		elif x.controller == &"TWR" and not x.is_arrival and x.phase == P.CLIMB and x.alt() > 1200.0 and x != sick: _tell(x, {"t": "CONTACT", "pos": &"APP"})
		elif x.controller == &"TWR" and x.phase == P.VACATING and Airport.pair_of(x.pos) == "" : _tell(x, {"t": "CONTACT", "pos": &"GND"})
func _tell(x: Aircraft, cmd: Dictionary) -> void: Sim.execute(x, cmd)

## What a good or a slow controller does.
var _did := {}
func _act(kind: String, way: String, c: Dictionary, t: float) -> void:
	if t < 1.0: _did = {}
	if way == "none": return
	var x: Aircraft = c.ac; var late := 0.0 if way == "well" else 260.0
	var once := func(k: String, at: float, what: Callable) -> void: if t >= at + late and not _did.has(k): _did[k] = true; what.call()
	if kind == "debris" and way == "well": once.call("close", 10.0, func(): PanelCommon.set_closed(c.pair, true)); return
	if x == null or not Sim.aircraft.has(x): return
	if kind == "radio": if way == "well" and x.phase == P.FINAL: once.call("light", 45.0, func(): Sim.execute(x, {"t": "LIGHT", "signal": "steady_green"})); return
	once.call("nature", 6.0, func(): Sim.execute(x, {"t": "ASK", "what": "nature"}))
	if c.get("declared", -1.0) >= 0.0: once.call("souls", 30.0, func(): Sim.execute(x, {"t": "ASK", "what": "souls"})); once.call("help", 40.0, func(): Sim.execute(x, {"t": "ASK", "what": "help"}))
	if x.controller == &"TWR" and x.is_airborne() and x.approach_runway == "" and c.get("declared", -1.0) >= 0.0: once.call("hand", 25.0, func(): Sim.execute(x, {"t": "CONTACT", "pos": &"APP"}))
	if kind in ["engine", "fire", "bird", "gear"] and c.get("declared", -1.0) >= 0.0: once.call("alarm", 20.0, func(): Sim.alert_rescue(x))
	if kind == "gear" and Sim.events.stories.can_see_gear(x): once.call("look", 20.0, func(): Sim.execute(x, {"t": "TELL_GEAR", "gear": "up" if (way == "well") == c.get("real", false) else "down"}))
