extends RefCounted
## What the scripts of the whole game cost per picture, part by part, without a graphics card. Three situations: the Tower desk in free play with 90 percent traffic, boss mode at "hard" after 20
## simulated minutes, and a walk through a lower floor. The engine itself calls every _process and _physics_process as always; between them stand small clocks (Clock below): the nodes keep their
## order, but each gets a place of its own in it (process_priority), and after each group of nodes of one part a clock writes down the time. So nothing is called by hand and nothing twice.
## What the engine does after them (texts and lines drawn again, movements handed on) is counted as "drawing": per page of glass through its signal draw, and as a whole.
##   --cost=desk,boss,walk,rest   which ones     --pictures=900   how many of each     --cost_out=FILE   every part as JSON     --cost_top=30   lines to print     --cost_warm=1200 (boss, s)
##   --cost=cab   standing in the cab with most of its screens in sight     --cost_turns   the pages wait for each other (core/turns.gd) as they do with a window: the peaks are then those of the real game
##   --cost=steps  takes the step of the simulation and the frame of the tower systems apart, by hand
## Every situation starts with the same dice (an airport takes its number from randi(), and how often that was asked before depends on the computer), so two versions can be compared; what other programs take from this computer is left out as far as the kernel can tell.
## Not in here, because they need a window: the wheels and people on the airfield (field/world), voices.
const Clock := preload("res://tests/frame_clock.gd")
const Turns := preload("res://core/turns.gd")
var tree: SceneTree
var main: Node3D
var a := {}
var out := {}
var fails := []

func arg(k: String, d: String) -> String: return a.get(k, d)
func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop(); await tree.process_frame; seed(5)
	Game.free.path = "user://cost_airport.json"; Settings.data["game/hints"] = true
	var t0 := Time.get_ticks_msec(); main = load("res://core/main.gd").new(); tree.root.add_child(main); await wait(10); print("built in %.1f s, %d nodes" % [(Time.get_ticks_msec() - t0) / 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	for k in arg("cost", "desk,boss,walk").split(","):
		match k:
			"desk": await desk()
			"boss": await boss()
			"walk": await walk()
			"steps": await steps()
			_: await call(k)
	if a.has("cost_out"): var f := FileAccess.open(a.cost_out, FileAccess.WRITE); f.store_string(JSON.stringify(out, "\t")); f.close()
	PanelScreen.stand_in = {}; Game.to_menu(); await tree.process_frame; main.queue_free(); await tree.process_frame; return fails

func wait(n: int) -> void: for i in n: await tree.process_frame
## Simulated time passes quickly, as it does while a saved airport is opened: everything steps, nothing is drawn.
func warp(s: float) -> void:
	var sys: Node = main.mods.get("systems"); var air: Node = main.mods.get("field")
	for i in int(s * 10.0):
		Sim.step(0.1); sys.advance(0.1); air.advance(0.1)
		if BossMode.brain != null: BossMode.brain.step(0.1)
	if BossMode.it != null: BossMode.it._t = Sim.time
	if "_sim_t" in sys: sys._sim_t = Sim.time
	if "_t" in air: air._t = Sim.time

func desk() -> void:
	seed(5); Game.free.open({"day": 20000, "hour": 9.0, "weather": "fair", "traffic": 0.9, "events": true, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await wait(5); Sim.cfg.seed = 21; warp(900.0)
	Game.player.sit(Game.tower.chairs[&"TWR"]); await wait(180); await measure("desk")
func boss() -> void:
	seed(5); BossMode.open({"level": "hard", "day": 20000, "hour": 16.5, "weather": "fair", "traffic": 0.9}); await wait(5); warp(float(arg("cost_warm", "1200")))
	if Game.player.seated == null: Game.player.sit(Game.tower.chairs[&"BOSS"])
	await wait(180); await measure("boss")
func cab() -> void:
	seed(5); Game.free.open({"day": 20000, "hour": 9.0, "weather": "fair", "traffic": 0.9, "events": true, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await wait(5); Sim.cfg.seed = 21; warp(900.0)
	if Game.player.seated != null: Game.player.stand_up()
	await wait(180); await measure("cab")
func walk() -> void:
	if Game.state != Game.State.SHIFT or BossMode.brain != null: seed(5); Game.free.open({"day": 20000, "hour": 9.0, "weather": "fair", "traffic": 0.9, "events": true, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await wait(5); warp(900.0)
	var p: Node3D = Game.player; if p.seated != null: p.stand_up()
	await wait(60); main.mods.floors.walk(&"9"); await wait(300)
	if main.mods.floors.level != &"9": fails.append("the walk is on level %s, not on 9" % main.mods.floors.level)
	p.auto_move = Vector2(0.15, 0.55); await measure("walk"); p.auto_move = Vector2.ZERO

func measure(what: String, n := 0) -> void:
	if n == 0: n = int(arg("pictures", "900"))
	Turns.on = a.has("cost_turns")
	var c := Clock.new(); tree.root.add_child(c); c.eyes(main); await wait(30); c.start()
	while c.pictures() < n: await tree.process_frame
	c.stop(); Turns.on = DisplayServer.get_name() != "headless"; var r: Dictionary = c.result(); out[what] = r; show(what, r); c.queue_free(); await tree.process_frame

func show(what: String, r: Dictionary) -> void:
	print("\n=== %s: %d pictures, %d aircraft, %d nodes run _process, %d _physics_process (of %d); %d screens in sight" % [what, r.pictures, Sim.aircraft.size(), r.nodes_process, r.nodes_physics, r.nodes, r.seen])
	print("%-42s %5s  %7s %7s %7s %7s  ms" % ["", "nodes", "mean", "median", "95 %", "worst"])
	for k in r.total: _line(k, r.total[k], 0)
	if arg("cost_peaks", "1") != "0": print("the slowest pictures: " + "\n    ".join(r.peaks))
	var l: Array = r.parts.keys(); l.sort_custom(func(x, y): return r.parts[x].mean > r.parts[y].mean)
	for k in l.slice(0, int(arg("cost_top", "30"))): _line(k, r.parts[k], r.parts[k].nodes)
func _line(k: String, v: Dictionary, n: int) -> void: print("%-42s %5s  %7.3f %7.3f %7.3f %7.3f" % [k, str(n) if n > 0 else "", v.mean, v.median, v.p95, v.worst])

# ------------------------------------------------------------------ inside the two big ones
var _by := {}
func take(k: String, f: Callable) -> void:
	var t := Time.get_ticks_usec(); f.call(); t = Time.get_ticks_usec() - t
	if not _by.has(k): _by[k] = []
	_by[k].append(t)
func steps() -> void:
	if Game.state != Game.State.SHIFT or BossMode.brain != null: seed(5); Game.free.open({"day": 20000, "hour": 9.0, "weather": "fair", "traffic": 0.9, "events": true, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await wait(5); warp(900.0); await wait(60)
	for dt: float in [1.0 / 60.0, 0.1]:
		_by.clear()
		for n in 1200:
			var sm := Sim; take("clock", sm._tick.bind(dt)); for k in ["weather", "atis_mod", "traffic", "events", "outage", "ai"]: if sm.get(k) != null: take(k, sm.get(k).step.bind(dt))
			take("radio", Radio.step.bind(dt)); sm._turn += 1
			for ac: Aircraft in sm.aircraft.duplicate():
				var st: Variant = sm._states.get(ac.id); if st == null: continue
				if ac.tags.has("driver"): take("planes moved by life/", ac.tags.driver.bind(ac, st, dt)); continue
				if ac.on_ground: take("ground, " + ("standing" if ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED] else "moving"), sm.ground.step.bind(ac, st, dt))
				elif ac.phase == Aircraft.Phase.CRASHED: sm._falling(ac, st, dt)
				else: take("flight", sm.flight.step.bind(ac, st, dt))
				st.think_t += dt
				if st.think_t >= 0.5: st.think_t -= 0.5; take("pilots think", sm.commands.think.bind(ac, st))
			take("deadlocks", sm.ground.check_deadlocks.bind(dt)); take("separation", sm.separation.step.bind(dt)); take("vehicles", sm.vehicles_mod.step.bind(dt)); take("score", sm.scoring.step.bind(dt)); take("housekeeping", sm._housekeeping.bind(dt))
		_table("one step of %.3f s, %d planes" % [dt, Sim.aircraft.size()], 1200)
	_by.clear(); var s: Node = main.mods.systems; var f: Node = main.mods.field
	for n in 600:
		if n % 6 == 0: Sim.time += 0.1; take("systems.advance", s.advance.bind(0.1)); take("field.advance", f.advance.bind(0.1))
		for k in ["screens", "lights", "field", "windows", "sounds"]: take("systems.%s.tick" % k, s.get(k).tick.bind(1.0 / 60.0))
		if n % 30 == 0: take("systems.refresh", s.refresh)
	_table("the tower systems, 60 pictures a second", 600)
	_by.clear(); var hub: Script = load("res://systems/hardware/hw_hub.gd")
	for k in 5:
		for n: Node in hub._items: take("hub: " + str(n.get("kind")), n.poll)
	_table("the hub: every switch and lamp once (it does five rounds a second), %d of them" % hub._items.size(), 5)
	_by.clear(); var l: Node = main.mods.aircraft; var dt := 1.0 / 60.0; var cp: Vector3 = l.cam.global_position if l.cam != null else Vector3(0, 52, 95)
	for n in 300:
		l.t += dt; l.glare_n = 0; l.pool_n = 0; take("puffs", l.puffs.advance.bind(dt, Vector3.ZERO)); var lit := []
		for ac in l.visuals:
			var e: RefCounted = l.visuals[ac]; take("animate", l._animate.bind(e, dt, dt, cp)); take("lamps", l._lamps.bind(e, cp)); take("effects", l._effects.bind(e, dt))
		take("spots", l._spots.bind(lit)); take("parked", l.parked.update.bind(dt, l.cam)); take("vehicles", l.vehicles.update.bind(dt, dt, cp)); take("flush", l._flush)
	_table("the aircraft layer, %d planes and %d vehicles" % [l.visuals.size(), Sim.vehicles.size()], 300)
func _table(title: String, n: int) -> void:
	print("\n--- %s" % title); var ks := _by.keys(); var sum := {}; for k in ks: sum[k] = 0; for t in _by[k]: sum[k] += t
	ks.sort_custom(func(x, y): return sum[x] > sum[y])
	for k in ks: _by[k].sort(); print("%-28s %8.4f ms each round  %7.1f us one call (middle)  %7.1f worst  %6.2f calls a round" % [k, sum[k] / 1000.0 / n, _by[k][_by[k].size() / 2], _by[k][-1], _by[k].size() / float(n)])
