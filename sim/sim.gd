extends Node
## The simulation (autoload `Sim`): owns the clock, the traffic list, the runway configuration and the alerts, and steps every
## simulation module in a fixed order. It never looks at real time or rendering, so it can be fast-forwarded headless.

const Nav := preload("res://sim/nav.gd")
const Flight := preload("res://sim/flight.gd")
const Ground := preload("res://sim/ground.gd")
const Commands := preload("res://sim/commands.gd")
const Separation := preload("res://sim/separation.gd")
const P := Aircraft.Phase
const SLICE := 0.1
const LEAVE_NM := 55.0            ## departures are dropped here if nobody else has done it
## Operations modules, built in this order when their files exist: property, file
const MODULES := [["weather", "weather"], ["atis_mod", "atis"], ["traffic", "traffic"], ["ai", "ai_controllers"], ["scoring", "score"], ["events", "events"], ["vehicles_mod", "vehicles"], ["outage", "outage"]]

var running := false
var time := 0.0
var time_scale := 1.0
var hour := 9.0                  ## clock of the world, 0..24. Runs day_speed times as fast as `time`
var day_speed := 1.0              ## 1, or in endless play 4 (a day in six hours) or 8
var day_no := Almanac.FIRST_DAY   ## days since 1970 (sim/almanac.gd)
var date := {}                    ## the same as {year, month, day, weekday}
var aircraft: Array[Aircraft] = []
var wx := WeatherState.new()
var atis := {"letter": "A", "text": "", "spoken": "", "stale": false}
var rwy_config := {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
var vehicles: Array = []
var alerts := {}
var score := {"points": 0}
var departed := 0
var landed := 0
var go_arounds := 0
var cfg := {}
var closed_runways := {}          ## pair -> reason, written by events
var crashed := false
var step_ms := 0.0                ## smoothed cost of one step, milliseconds

# the flight simulation itself
var nav: Nav
var flight: Flight
var ground: Ground
var commands: Commands
var separation: Separation
# operations modules, null when missing
var weather: RefCounted
var atis_mod: RefCounted
var traffic: RefCounted
var ai: RefCounted
var scoring: RefCounted
var events: RefCounted
var vehicles_mod: RefCounted
var outage: Outage = null         ## dead machines in the tower and what they do to the traffic
var modules := {}                 ## file name -> module ("score" and "ai_controllers" included)

var _states := {}                 ## aircraft id -> Nav.AcState
var _ids := {}                    ## aircraft id -> Aircraft
var _next_id := 1
var _acc := 0.0
var _turn := 0
var _alert_ttl := {}
var _crash_time := -1.0
var _ended := false
var _seen_wx: Dictionary = {}
var _radio_steps := false
var _turns: Array = []            ## where the clock changed its speed or was set: [[time, abs hour until then, speed until then]]
var _clock := 0.0                 ## the abs hour this clock expects: somebody else may set `hour`

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_core()
	_radio_steps = Radio.has_method("step")

func _build_core() -> void:
	nav = Nav.new(); flight = Flight.new(); ground = Ground.new(); commands = Commands.new(); separation = Separation.new()
	nav.setup(self); flight.setup(self); ground.setup(self); commands.setup(self); separation.setup(self)

# ================================================================== a new shift
func reset(config: Dictionary) -> void:
	running = false
	for a in aircraft.duplicate(): remove_aircraft(a)
	for id in alerts.keys(): clear_alert(id)
	for m in modules.values():
		if m != null and m.has_method("detach"): m.detach()
	cfg = Game.DEFAULT_CONFIG.duplicate(true); cfg.merge(config, true)
	time = 0.0; time_scale = 1.0; _set_clock(cfg); _acc = 0.0; _turn = 0; _next_id = 1; _crash_time = -1.0; _ended = false; crashed = false
	aircraft.clear(); _states.clear(); _ids.clear(); vehicles.clear(); alerts.clear(); _alert_ttl.clear(); closed_runways.clear()
	departed = 0; landed = 0; go_arounds = 0; score.clear(); score.points = 0
	atis = {"letter": "A", "text": "", "spoken": "", "stale": false}
	wx = WeatherState.from_preset(str(cfg.weather))
	var day: Dictionary = cfg.get("wx", {})      # the career sends the temperature and the snow of the day
	for k in day: if k in wx: wx.set(k, day[k])
	for k in ["wind_dir", "wind_kt", "gust_kt", "vis_sm", "ceiling_ft", "temp_c", "dew_c"]:
		if cfg.has(k): wx.set(k, float(cfg[k]))
	var flow := str(cfg.flow)
	if flow == "EAST" and not cfg.has("wind_dir"): wx.wind_dir = 90.0
	rwy_config = _config_for(flow)
	Radio.stop_all()
	_build_core()
	for k in modules: if modules[k] != null and modules[k].has_method("close"): modules[k].close() # the parts of the last shift stop listening
	modules.clear()
	for m in MODULES: set(m[0], null)
	if cfg.get("modules", true):
		for m in MODULES:
			var path := "res://sim/%s.gd" % m[1]
			if not ResourceLoader.exists(path): continue
			var s: Script = load(path)
			if s == null or not s.can_instantiate(): push_warning("Sim: %s cannot be loaded, going on without it" % path); continue
			var o: RefCounted = s.new()
			set(m[0], o); modules[m[1]] = o
		for m in MODULES:
			if modules.has(m[1]) and modules[m[1]].has_method("setup"): modules[m[1]].setup(self)
	if atis.text == "": publish_atis("A" if not atis.has("letter") else str(atis.letter))
	_seen_wx = {}
	running = true
	Bus.runway_config_changed.emit(rwy_config); Bus.weather_changed.emit(wx)

static func _config_for(flow: String) -> Dictionary:
	return Firm.one({"flow": "WEST", "arr": ["27R"], "dep": ["27L"]} if flow != "EAST" else {"flow": "EAST", "arr": ["09L"], "dep": ["09R"]})

## Wake-up call for modules that want to know which one is which.
func module(file: String) -> RefCounted:
	return modules.get(file)

# ================================================================== the clock
## time counts real seconds of play: aircraft, radio, crews and waiting live by it. hour, date and everything that is planned (sun, weather, schedule of the day)
## live by the clock of the world. clock_at() is the only way from one to the other.
func _set_clock(c: Dictionary) -> void:
	hour = fposmod(float(c.hour), 24.0); day_speed = maxf(float(c.get("day_speed", 4.0 if c.get("endless", false) else 1.0)), 0.1) if c.get("endless", false) else 1.0
	var d: Variant = c.get("date", {}); day_no = Almanac.start_day(d if d is Dictionary and d.has("year") else str(c.get("season", ""))); date = Almanac.date(day_no); _turns = []; _clock = now_h()

## Hours since 1970: day_no * 24 + hour.
func now_h() -> float: return day_no * 24.0 + hour
## The same at any moment of the simulation, also in the past and in the future.
func abs_at(t: float) -> float:
	for m in _turns: if t < m[0]: return m[1] - (m[0] - t) * m[2] / 3600.0
	return now_h() + (t - time) * day_speed / 3600.0
## Clock time, 0..24, at a moment of the simulation.
func clock_at(t: float) -> float: return fposmod(abs_at(t), 24.0)
## The moment at which the clock shows abs hour h, if nobody changes its speed.
func time_at(h: float) -> float: return time + (h - now_h()) * 3600.0 / day_speed

func set_day_speed(v: float) -> void:
	v = maxf(v, 0.1); if v == day_speed: return
	var sleep := {}      # who sleeps here until the dawn wave leaves by the clock, not by the seconds
	if DayCurve.on(cfg) and DayCurve.is_night(hour):
		for a in aircraft: if a.phase == Aircraft.Phase.PARKED and not a.is_arrival and not a.has_clearance and a.request == &"" and is_finite(a.sched_time) and a.sched_time > time and not DayCurve.is_night(clock_at(a.sched_time)): sleep[a] = abs_at(a.sched_time)
	_turns.append([time, now_h(), day_speed]); if _turns.size() > 40: _turns.pop_front()
	day_speed = v; cfg.day_speed = v
	for a in sleep: var s := time_at(sleep[a]); a.tags.call_at = maxf(time + 2.0, float(a.tags.get("call_at", a.sched_time)) + s - a.sched_time); a.sched_time = s

func _tick(dt: float) -> void:
	if absf(_clock - now_h()) > 0.001 and _clock > 0.0: _turns.append([time, _clock, day_speed]); if _turns.size() > 40: _turns.pop_front()      # a test or a replay has set the hour
	time += dt; hour += dt * day_speed / 3600.0
	if hour >= 24.0: hour = fposmod(hour, 24.0); day_no += 1; date = Almanac.date(day_no)
	_clock = now_h()

# ================================================================== time
func _process(delta: float) -> void:
	if not running: return
	_acc = minf(_acc + delta * time_scale, 1.2) # never try to catch up more than a second
	while _acc > 0.0005 and running:
		var dt := minf(_acc, SLICE)
		_acc -= dt
		step(dt)

func step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	if weather: weather.step(dt)
	if atis_mod: atis_mod.step(dt)
	if traffic: traffic.step(dt)
	if events: events.step(dt)
	if outage: outage.step(dt)
	if ai: ai.step(dt)
	if _radio_steps: Radio.step(dt)
	_turn += 1
	var i := 0
	for ac: Aircraft in aircraft.duplicate():
		var st: Nav.AcState = _states.get(ac.id)
		if st == null: continue
		if ac.tags.has("driver"): ac.tags.driver.call(ac, st, dt); continue                 # moves itself for a while (life/others.gd)
		if ac.on_ground: ground.step(ac, st, dt)
		elif ac.phase == P.CRASHED: _falling(ac, st, dt)
		else: flight.step(ac, st, dt)
		i += 1
		st.think_t += dt
		if st.think_t >= 0.5: st.think_t -= 0.5; commands.think(ac, st)
	ground.check_deadlocks(dt)
	separation.step(dt)
	if vehicles_mod: vehicles_mod.step(dt)
	if scoring: scoring.step(dt)
	_housekeeping(dt)
	step_ms = lerpf(step_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.02)

func _falling(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	st.vs = move_toward(st.vs, -70.0, 9.8 * dt)
	ac.pos += Units.dir(ac.track) * ac.gs * 0.514444 * dt + Vector3(0, st.vs * dt, 0)
	ac.pitch = move_toward(ac.pitch, -35.0, 9.0 * dt); ac.bank += 14.0 * dt * (1.0 if ac.id % 2 == 0 else -1.0)
	ac.thrust = 0.0; ac.vs = st.vs * 196.85
	var floor_y := 0.0 if absf(ac.pos.x) < 2350.0 and ac.pos.z > -1300.0 and ac.pos.z < 650.0 else Airport.SEA_Y
	if ac.pos.y <= floor_y: ac.pos.y = floor_y; ac.on_ground = true; ac.gs *= 0.3; ac.pitch = -4.0

func _housekeeping(_dt: float) -> void:
	for id in _alert_ttl.keys():
		if time > _alert_ttl[id]: clear_alert(id)
	if _turn % 20 == 0:
		if traffic == null:
			for ac: Aircraft in aircraft.duplicate():
				if not ac.on_ground and not ac.is_arrival and (Units.dist_nm(ac.pos, Vector3.ZERO) > LEAVE_NM or ac.controller == &"CTR" and Units.dist_nm(ac.pos, Vector3.ZERO) > 38.0): remove_aircraft(ac)
		if not _ended and Game.state == Game.State.SHIFT and (time > float(cfg.get("minutes", 30.0)) * 60.0 and float(cfg.get("minutes", 30.0)) > 0.0 or _crash_time >= 0.0 and time > _crash_time + 9.0):
			_ended = true; Game.end_shift.call_deferred()

# ================================================================== the traffic list
func add_aircraft(a: Aircraft) -> void:
	if a in aircraft: return
	if a.id == 0: a.id = _next_id
	_next_id = maxi(_next_id, a.id) + 1
	var st: Nav.AcState = Nav.AcState.new().setup(a)
	st.think_t = fmod(a.id * 0.17, 0.5)
	a.tags.added = time
	if a.squawk == "" and not a.vfr: a.squawk = "%d%d%d%d" % [1 + a.id % 6, (a.id / 6) % 8, (a.id * 3) % 8, (a.id * 5) % 8]
	aircraft.append(a); _states[a.id] = st; _ids[a.id] = a
	if a.sid == "" and not a.is_arrival and Airport.DEP_FIXES.has(a.fix): a.sid = Airport.DEP_FIXES[a.fix].sid
	if a.phase in [P.CLIMB, P.ARRIVAL, P.FINAL, P.GO_AROUND]: flight.init_airborne(a, st)
	else: ground.init_ground(a, st)
	Bus.aircraft_added.emit(a)

func remove_aircraft(a: Aircraft) -> void:
	if a == null or not a in aircraft: return
	aircraft.erase(a); separation.forget(a); _states.erase(a.id); _ids.erase(a.id)
	clear_alert("stuck%d" % a.id); clear_alert("loc%d" % a.id)
	if Game.selected == a: Game.select(null)
	if Game.hovered == a: Game.hovered = null
	Bus.aircraft_removed.emit(a)

func state_of(ac: Aircraft) -> Nav.AcState:
	return _states.get(ac.id) if ac != null else null

func by_id(id: int) -> Aircraft:
	return _ids.get(id)

func find(callsign: String) -> Aircraft:
	if callsign == "": return null
	for a in aircraft:
		if a.callsign == callsign: return a
	return null

func set_phase(ac: Aircraft, phase: Aircraft.Phase) -> void:
	if ac.phase == phase: return
	var old := ac.phase
	ac.phase = phase
	if old == P.TAKEOFF_ROLL and phase == P.CLIMB: separation.airborne(ac)
	Bus.phase_changed.emit(ac, old, phase)

## Moves an aircraft to another frequency without anybody saying so (radio failure, tutorials).
func set_controller(ac: Aircraft, pos: StringName) -> void:
	var st := state_of(ac)
	if st != null and ac.controller != pos: commands._set_controller(ac, st, pos)

# ================================================================== commands
func available_commands(ac: Aircraft, pos: StringName) -> Array:
	return commands.available(ac, pos) if ac != null else []

func execute(ac: Aircraft, cmd: Dictionary) -> Dictionary:
	if ac == null or not _states.has(ac.id): return {"ok": false, "reason": "No longer on frequency"}
	var r := commands.execute(ac, cmd)
	if r.ok: Bus.command_executed.emit(ac, cmd)
	else: Bus.command_rejected.emit(ac, cmd, r.reason)
	return r

# ================================================================== runways and ATIS
func set_runway_config(c: Dictionary) -> void:
	var old: Dictionary = rwy_config
	rwy_config = {"flow": str(c.get("flow", old.flow)), "arr": Array(c.get("arr", old.arr)).duplicate(), "dep": Array(c.get("dep", old.dep)).duplicate()}
	if rwy_config == old: return
	atis.stale = true
	var out := []; var home := []              # crews still at the gate, or not yet on an approach, plan for the new runways; with two of a kind they are shared out again
	for a in aircraft:
		if not a.is_arrival and a.phase in [P.PARKED, P.PUSHBACK] and not rwy_config.dep.is_empty() and (not rwy_config.dep.has(a.assigned_runway) or rwy_config.dep.size() > 1 and a.phase == P.PARKED): out.append(a)
		elif a.is_arrival and a.phase == P.ARRIVAL and a.approach_runway == "" and not rwy_config.arr.is_empty() and not rwy_config.arr.has(a.assigned_runway): home.append(a)
	for a in out + home: a.assigned_runway = ""
	for a in out: a.assigned_runway = traffic.dep_rwy(a.fix) if traffic is TrafficManager else rwy_config.dep[0]
	for a in home: a.assigned_runway = traffic.arr_rwy() if traffic is TrafficManager else rwy_config.arr[0]
	Bus.runway_config_changed.emit(rwy_config)

func publish_atis(letter := "") -> void:
	if atis_mod != null and atis_mod.has_method("publish"): atis_mod.publish(letter); return
	if letter == "": letter = char(65 + (String(atis.letter).unicode_at(0) - 64) % 26) if atis.text != "" else str(atis.letter)
	var t := "%s information %s. Wind %s. Visibility %s. Altimeter %.2f. Landing runway %s, departing runway %s." % [Airport.NAME, letter, wx.wind_text(), "ten miles" if wx.vis_sm >= 10.0 else "%s miles" % str(wx.vis_sm), wx.altimeter, " and ".join(rwy_config.arr), " and ".join(rwy_config.dep)]
	atis = {"letter": letter, "text": t, "spoken": t, "stale": false}
	Bus.atis_changed.emit(letter, t)

# ================================================================== alerts
## level: info | caution | warning | alert. The same key updates the alert that is already showing; ttl > 0 removes it by itself.
func raise_alert(level: String, kind: String, text: String, acs := [], key := "", ttl := -1.0) -> String:
	if key == "": key = "%s_%d" % [kind, int(time * 10.0)]
	if ttl > 0.0: _alert_ttl[key] = time + ttl
	if alerts.has(key):
		var old: Dictionary = alerts[key]
		var same: bool = old.level == level and old.kind == kind
		old.text = text; old.level = level; old.kind = kind; old.ac = acs
		if same: return key
	else: alerts[key] = {"id": key, "level": level, "kind": kind, "text": text, "ac": acs, "time": time}
	Bus.alert_raised.emit(alerts[key])
	return key

func clear_alert(id: String) -> void:
	_alert_ttl.erase(id)
	if not alerts.has(id): return
	alerts.erase(id); Bus.alert_cleared.emit(id)

## The crash alarm: fire engines that are ready leave the station and drive, to the aircraft in trouble or to the runway in use.
## Returns what the fire station answers.
func alert_rescue(ac: Aircraft = null, n := 3) -> String:
	if vehicles_mod != null: return vehicles_mod.alert(ac, n)
	var k: int = Game.field.call_fire(n) if Game.field != null else 0      # no airport on wheels (tests, menu)
	return "%s to the runway." % ["No engine is ready to go", "One engine is rolling", "Two engines are rolling", "Three engines are rolling"][k]
func recall_rescue() -> void:
	if vehicles_mod != null: vehicles_mod.recall()

func crash(a: Aircraft, b: Aircraft = null) -> void:
	for x in [a, b]:
		if x == null: continue
		x.tags.wreck_seen = true
		x.on_fire = true; x.request = &""; x.holding = false; x.engines_on = false; x.reverse = 0.0
		x.lights = {"nav": false, "beacon": false, "strobe": false, "landing": false, "taxi": false}
		set_phase(x, P.CRASHED)
	var where := (a.pos + b.pos) * 0.5 if b != null else a.pos
	raise_alert("alert", "crash", "%s and %s have collided" % [a.callsign, b.callsign] if b != null else "%s has crashed" % a.callsign, [a] + ([b] if b != null else []), "crash%d" % a.id)
	Bus.crash.emit(a, b, where)
	crashed = true
	if _crash_time < 0.0: _crash_time = time

# ================================================================== the end of the shift
func report() -> Dictionary:
	var r := {"minutes": time / 60.0, "clock_from": clock_at(0.0), "clock_to": hour, "departed": departed, "landed": landed, "go_arounds": go_arounds, "losses": separation.losses.duplicate(true), "crashed": crashed, "points": score.get("points", 0), "title": cfg.get("title", ""), "config": cfg.duplicate(true)}
	for k in modules:
		if modules[k].has_method("report"):
			var x: Dictionary = modules[k].report()
			if k == "score": r.merge(x, true)
			else: r.merge(x, false)
	if Life.it != null and Game.state == Game.State.REPORT: r["logbook"] = Logbook.add(r, Life.it.desks(), str(r.get("day", "")))
	return r
