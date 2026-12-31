extends RefCounted
## Shared tools of the boss tests. "real": the whole Sim, the airfield with its links and the tower's machines. "light": the same, but every plane is only a clock with a place, about ten times as fast. For whole evenings of bots.
## Its own suite plays ten minutes of each and checks that what the brain says is really so.
const Kit := preload("res://tests/flight_kit_test.gd")
const P := Aircraft.Phase
const DESK := {"DEL": &"DEL", "GND": &"GND", "TWR": &"TWR", "APP": &"APP"}

var b: BossBrain
var bld: Building
var works: TowerWorks
var up: Startup
var f: AirportField
var air: AirportSystems
var light := true
var brain_us := 0
var steps := 0
var _last_op := {}                       ## pair -> t
var _field := 0.0
var _said := 0
var made_of: GDScript = null             ## another brain than the usual one (tests/boss_machines_test.gd: one that talks more)

static func cfg(over := {}) -> Dictionary:
	return {"seed": 7, "hour": 16.5, "weather": "fair", "traffic": 0.7, "minutes": 0.0, "events": false, "dynamic_weather": true, "modules": true, "boss": true, "boss_level": "normal", "boss_save": false, "boss_first": false}.merged(over, true)

func start(over := {}, is_light := true) -> BossBrain:
	light = is_light; var c := cfg(over); c.radio = not light; Radio.stop_all()
	for p in Game.staffing: Game.staffing[p] = "AI"
	Kit.fresh(c); for p in Game.staffing: Game.staffing[p] = "AI"
	Game.config = c.duplicate(); Game.state = Game.State.SHIFT
	bld = Building.new(); Game.building = bld; up = Startup.new(bld, {}); works = TowerWorks.new(bld, up, null, int(c.seed)); air = null
	if light: f = AirportField.new(int(c.seed), Airport.stands.keys()); Game.field = f
	else:
		var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
		air = AirportSystems.new(); air.set_process(false); tree.root.add_child(air); air.set_process(false); air.rebuild(Game.config); f = air.f
	b = (made_of if made_of != null else BossBrain).new(c, {"air": air, "building": bld, "works": works, "field": f, "sys": null}); b.with_cars = not light; return b
func stop() -> void:
	b.release(); b = null; Game.state = Game.State.MENU; Radio.stop_all(); Game.building = null
	if air != null: air.free(); air = null
	else: Game.field = null
	works.release() if works.has_method("release") else null; works = null; up = null; bld = null; f = null; Sim.closed_runways.clear()

func step() -> void:
	var dt := 1.0 if light else 0.1
	if light: _planes(dt)
	else: Sim.step(dt); air.advance(dt)
	works.step(dt); bld.step(dt); up.step(dt)
	var t0 := Time.get_ticks_usec(); b.step(dt); brain_us += Time.get_ticks_usec() - t0; steps += int(dt * 10.0)
func go(s: float) -> void: var t := Sim.time + s; while Sim.time < t - 0.01: step()
func until(c: Callable, most := 600.0) -> float:
	var t0 := Sim.time
	while Sim.time - t0 < most:
		if c.call(): return Sim.time - t0
		step()
	return -1.0

# ------------------------------------------------------------------ planes that are only clocks
func _planes(dt: float) -> void:
	Sim.time += dt; Sim.hour = fposmod(Sim.hour + dt / 3600.0, 24.0); Sim.weather.step(dt); Sim.traffic.step(dt)
	_field += dt
	if _field >= 1.0:
		_field -= 1.0; var wx := Sim.wx; f.hour = Sim.hour; f.temp_c = wx.temp_c; f.dew_c = wx.dew_c; f.thunder = wx.thunder; f.rain = wx.precip_rate if wx.precip == "rain" else 0.0; f.snow = wx.precip_rate if wx.precip == "snow" else 0.0
		f.wind_dir = wx.wind_dir; f.wind_kt = wx.wind_kt; f.gust_kt = wx.gust_kt; f.rvr_ft = wx.rvr_ft; f.vis_sm = wx.vis_sm; f.ceiling_ft = wx.ceiling_ft; f.active = {"arr": Sim.rwy_config.arr.duplicate(), "dep": Sim.rwy_config.dep.duplicate()}; f.step(1.0)
		for j in f.asking(): j.ask = j.get("ask", 0) + 1; if j.ask > 15 and _manned("TWR"): f.permit(j.id)
	for a: Aircraft in Sim.aircraft.duplicate(): _plane(a, dt)
func _manned(d: String) -> bool: return not Sim.ai.holds.get(StringName(d), false)
func _to(a: Aircraft, p: P, s: float) -> void: a.tags.left = s; Sim.set_phase(a, p)
func _runway_free(rw: String, gap: float) -> bool: var pr := b.w.pair_of(rw); return not Sim.closed_runways.has(pr) and f.on_runway(pr).is_empty() and Sim.time - _last_op.get(pr, -999.0) > gap
func _use(rw: String) -> String:         ## one runway is closed: everything goes to the other one
	if not Sim.closed_runways.has(b.w.pair_of(rw)): return rw
	var o: String = {"27R": "27L", "27L": "27R", "09L": "09R", "09R": "09L"}[rw]; return o if not Sim.closed_runways.has(b.w.pair_of(o)) else rw
func _plane(a: Aircraft, dt: float) -> void:
	if a.phase == P.CRASHED or a.phase == P.ARRIVED or a.tags.has("excursion"): return
	var t: float = a.tags.get("left", -1.0) - dt; a.tags.left = t; var arr := _use(str(a.tags.get("want", Sim.rwy_config.arr[0]))); var dep := _use(Sim.rwy_config.dep[0])
	match a.phase:
		P.ARRIVAL, P.GO_AROUND, P.FINAL:
			if not a.tags.has("total"): t = maxf(60.0, a.sched_time - Sim.time); a.tags.left = t; a.tags.total = t; a.tags.from = a.pos
			if not _manned("APP") and a.phase == P.ARRIVAL: a.tags.left += dt * 0.8
			if a.emergency != "": a.tags.left -= dt * 0.5       # they come in the short way
			a.fuel_min = a.fuel_min - dt / 60.0 if a.fuel_min > 0.0 else a.fuel_min; a.controller = &"TWR" if t < 120.0 else &"APP"; a.assigned_runway = arr; a.pos = (a.tags.from as Vector3).lerp(Vector3(Airport.RWY[arr].thr.x if Airport.RWY[arr].has("thr") else 0.0, 15.0, 0.0), clampf(1.0 - t / a.tags.total, 0.0, 1.0))
			if t < 100.0 and a.phase != P.FINAL: Sim.set_phase(a, P.FINAL); a.approach_runway = arr; a.established = true
			if t > 0.0: return
			if a.tags.has("event_go_around"): pass
			elif _runway_free(arr, 75.0) and _manned("TWR") or a.emergency != "" and not Sim.closed_runways.has(b.w.pair_of(arr)): _last_op[b.w.pair_of(arr)] = Sim.time; a.on_ground = true; a.gs = 0.0; a.pos.y = 0.0; f.landed(arr, 40.0); Sim.landed += 1; _to(a, P.LANDING_ROLL, 45.0); a.emergency = a.emergency
			else: a.tags.total = 420.0; a.tags.from = a.pos + Vector3(0, 600, 9000); _to(a, P.ARRIVAL, 420.0)
		P.LANDING_ROLL: if t <= 0.0: _to(a, P.TAXI_IN, 200.0); a.controller = &"GND"
		P.TAXI_IN:
			if not _manned("GND"): a.tags.left += dt
			if t <= 0.0:
				var o := b.w.at_stand(a.stand)
				if (o != null and o != a) or a.stand == "": 
					a.tags.left = 5.0; if o == null or Sim.time - a.tags.get("wait0", a.tags.get_or_add("wait0", Sim.time)) > 600.0: Sim.traffic.reassign_stand(a)
				else: a.pos = Airport.stand_pos(a.stand, a.type); a.controller = &""; Sim.set_phase(a, P.ARRIVED)
		P.PARKED:
			if a.is_arrival: return
			var at: float = maxf(a.sched_time - 60.0, a.tags.get("call_at", 0.0)); if Sim.time < at: a.controller = &"DEL"; return
			if a.request == &"" and not a.has_clearance: a.request = &"CLEARANCE"; a.request_time = Sim.time; a.controller = &"DEL"
			var n := 0; for o: Aircraft in Sim.aircraft: if o.phase in [P.TAXI_OUT, P.HOLD_SHORT]: n += 1
			if a.request != &"" and _manned("DEL") and _manned("GND") and Sim.time - a.request_time > 25.0 and n < 7: a.request = &""; a.has_clearance = true; a.controller = &"GND"; a.is_arrival = false; _to(a, P.PUSHBACK, 110.0)
		P.PUSHBACK: if t <= 0.0: _to(a, P.TAXI_OUT, 220.0)
		P.TAXI_OUT: if t <= 0.0: a.controller = &"TWR"; a.request = &"TAKEOFF"; a.request_time = Sim.time; _to(a, P.HOLD_SHORT, 0.0)
		P.HOLD_SHORT: if _manned("TWR") and _runway_free(dep, 80.0): _last_op[b.w.pair_of(dep)] = Sim.time; a.request = &""; a.stand = ""; _to(a, P.TAKEOFF_ROLL, 40.0)
		P.TAKEOFF_ROLL: if t <= 0.0: a.on_ground = false; Sim.departed += 1; _to(a, P.CLIMB, 200.0)
		P.CLIMB, P.LINED_UP, P.VACATING: a.controller = &"APP" if t > 0.0 else &"CTR"; a.pos.x += 100.0 * dt; if t < -60.0: Sim.traffic.plans.release(a); Sim.remove_aircraft(a)

## A line of numbers as a curve of letters
static func curve(v: Array, top := 0.0) -> String:
	var m: float = top if top > 0.0 else maxf(1.0, v.max()); return "".join(PackedStringArray(v.map(func(x): return " .:-=+*#%@"[clampi(int(round(x / m * 9.0)), 0, 9)])))

func run() -> Array:
	var fails := []; var args := OS.get_cmdline_user_args(); var only := ""; for a in args: if a.begins_with("--boss_only="): only = a.get_slice("=", 1)
	for mode in ["light", "real"]:
		if only != "" and only != mode: continue
		await start({}, mode == "light"); var t0 := Time.get_ticks_msec(); go(600.0)
		print("%s: 10 minutes in %d ms, brain %.3f ms a step, open %d, done %d, planes %d, landed %d, departed %d" % [mode, Time.get_ticks_msec() - t0, brain_us / 1000.0 / steps, b.incidents.list.size(), b.incidents.done.size(), Sim.aircraft.size(), Sim.landed, Sim.departed])
		for i in b.incidents.list: print("   ", b.clock(i.t0), " ", i.title, " | ", i.where, " | ", i.status, " | ", i.level, " stage ", i.stage)
		if b.incidents.list.is_empty() and b.incidents.done.is_empty(): fails.append(mode + ": nothing happens at all")
		if brain_us / 1000.0 / steps > 1.0: fails.append(mode + ": the brain costs %.2f ms a step" % (brain_us / 1000.0 / steps))
		stop(); brain_us = 0; steps = 0
	return fails
