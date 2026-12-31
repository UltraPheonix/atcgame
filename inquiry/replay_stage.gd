extends Node3D
## Plays a stretch of a Record in the real 3D world, with a camera that knows where to look.
## While it is open the simulation's aircraft are swapped for stand-ins that follow the tape, so the normal aircraft layer draws them,
## and close() puts everything back exactly as it was. The replay of a collision stops just before contact.
##   stage.open(record, {t0, t1, moment, a, b, crash, hour, style}) ; stage.close()
##   play() pause() seek(t) ; rate ; mode = "guided" | "free" | "tower" | "above" ; focus = aircraft id
const Record := preload("res://inquiry/record.gd")
const Nav := preload("res://sim/nav.gd")
const P := Aircraft.Phase
const BEFORE_CONTACT := 0.12       ## the replay of a collision ends this many seconds before it
const NEAR := 9000.0               ## stand-ins further away than this are moved only four times a second

signal moved(from, to)             ## the tape ran from..to while playing (not when jumping)
signal ended

var rec: Record
var camera: Camera3D
var t := 0.0
var t0 := 0.0
var t1 := 0.0
var stop_at := 0.0                 ## where playing ends
var moment := INF                  ## contact, or the closest point
var a := -1                        ## the aircraft it is about; a is the one that was moving faster
var b := -1
var crash := false
var playing := false
var rate := 1.0
var easing := true                 ## guided camera: the last seconds run slower
var focus := -1
var mode := "guided": set = _mode_changed
var lifted := false: set = _lift  ## fog taken away
var cues: Array = []               ## [{t, id}] whom the guided camera follows from when on
var style := "inquiry"             ## or "clip": one long quiet shot
var aside := 0.0                   ## share of the screen covered on the right (below 0: on the left); the picture moves over
var ghosts := {}                   ## aircraft id -> Aircraft
var is_open := false
var ghost_ms := 0.0

var _kept := {}
var _layer: Node
var _first: Aircraft
var _slow_t := 0.0
var _yaw := 0.0; var _pitch := 0.3; var _dist := 120.0; var _pan := Vector3.ZERO
var _drag := false
var _shot := -1
var _hour := 12.0
var _spin := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 5           # before the aircraft layer draws them
	camera = Camera3D.new(); camera.near = 0.4; camera.far = 90000.0; camera.fov = 46.0; add_child(camera)

# ------------------------------------------------------------------ opening and closing
func open(record: Record, o: Dictionary) -> bool:
	close()
	rec = record; t0 = o.get("t0", rec.from); t1 = o.get("t1", rec.to); moment = o.get("moment", INF); crash = o.get("crash", false); style = o.get("style", "inquiry"); _hour = o.get("hour", Sim.hour)
	a = o.get("a", -1); b = o.get("b", -1); cues = o.get("cues", [])
	if rec.track(a) == null: a = b; b = -1
	if rec.track(a) == null: return false
	if rec.track(b) == null: b = -1
	var at := minf(moment, t1) - 1.0
	if b >= 0 and rec.track(b).velocity(at).length() > rec.track(a).velocity(at).length() + 2.0: var x := a; a = b; b = x
	stop_at = moment - BEFORE_CONTACT if crash else t1
	focus = a; t = t0; playing = false; rate = 1.0; _shot = -1; lifted = false; is_open = true
	_swap_in(); _pose(true); _reset_orbit(); mode = o.get("mode", "guided")
	_aim(0.0); camera.reset_physics_interpolation(); camera.make_current()
	return true

func _swap_in() -> void:
	_kept = {"sky": Sim.wx, "aircraft": Sim.aircraft, "states": Sim._states, "ids": Sim._ids, "vehicles": Sim.vehicles, "hour": Sim.hour, "selected": Game.selected, "camera": get_viewport().get_camera_3d()}
	var list: Array[Aircraft] = []; var states := {}; var ids := {}; ghosts = {}
	for id in rec.tracks:
		var tr: Record.Track = rec.tracks[id]
		if tr.buf.is_empty(): continue
		var g := Aircraft.new(); g.id = id; g.callsign = tr.callsign; g.spoken_callsign = tr.spoken; g.type = tr.type; g.airline = tr.airline; g.reg = tr.reg; g.is_arrival = tr.is_arrival; g.stand = tr.stand; g.pax = tr.pax
		tr.pose(g, t); _tidy(g)
		var st: Nav.AcState = Nav.AcState.new(); st.ac = g
		list.append(g); states[id] = st; ids[id] = g; ghosts[id] = g
	Game.select(null)
	Sim.wx = _sky(Sim.wx, rec.weather_at(t0)); if Game.world != null and "_snap" in Game.world: Game.world._snap = true
	Sim.aircraft = list; Sim._states = states; Sim._ids = ids; _first = list[0] if not list.is_empty() else null
	Sim.vehicles = _kept.vehicles.filter(func(v): return v is Dictionary and str(v.get("kind", "")) != "fire" and ghosts.has(v.get("ac_id", 0)) and ghosts[v.ac_id].phase == P.PARKED)
	_layer = Game.main.mods.get("aircraft") if Game.main != null and "mods" in Game.main else null
	if _layer != null and _layer.has_method("_resync"): _layer._resync(); _clear_smoke()

## Puts the simulation back. Does nothing to it when a new shift has begun in the meantime.
func close() -> void:
	if not is_open: return
	is_open = false; playing = false; lifted = false
	if _first != null and Sim.aircraft.has(_first):
		Sim.aircraft = _kept.aircraft; Sim._states = _kept.states; Sim._ids = _kept.ids; Sim.vehicles = _kept.vehicles; Sim.hour = _kept.hour; Sim.wx = _kept.sky
		if Game.world != null and "_snap" in Game.world: Game.world._snap = true
		if _kept.selected != null and Sim.aircraft.has(_kept.selected): Game.select(_kept.selected)
		if is_instance_valid(_layer) and _layer.has_method("_resync"): _layer._resync(); _clear_smoke()
	camera.current = false
	if is_instance_valid(_kept.camera): _kept.camera.make_current()
	_kept = {}; ghosts = {}; _first = null

func _exit_tree() -> void:
	close()

func _clear_smoke() -> void: ## what is left of smoke in the air belongs to another moment
	var p = _layer.get("puffs")
	if p != null and p.has_method("advance"): p.advance(90.0, Vector3.ZERO)

func _tidy(g: Aircraft) -> void:
	if g.phase == P.CRASHED: g.phase = P.FINAL if not g.on_ground else P.LANDING_ROLL
	g.on_fire = false; g.request = &""

# ------------------------------------------------------------------ running the tape
func play() -> void:
	if t >= stop_at - 0.05: seek(t0)
	playing = true
func pause() -> void:
	playing = false
func seek(x: float) -> void:
	t = clampf(x, t0, maxf(stop_at, t0)); _slow_t = 0.0
	if is_open:
		_pose(true)
		if _layer != null: _clear_smoke()

## How fast the tape runs right now.
func pace() -> float:
	if not easing or mode != "guided" or moment == INF or rate != 1.0: return rate
	var before := moment - t
	if crash: return rate * lerpf(0.32, 1.0, smoothstep(1.2, 5.0, before))
	return rate * lerpf(0.30, 1.0, smoothstep(0.8, 4.0, absf(before)))

func _process(delta: float) -> void:
	if not is_open: return
	if _first != null and not Sim.aircraft.has(_first): lifted = false; is_open = false; ghosts = {}; camera.current = false; return # somebody started something else
	var d := minf(delta, 0.1); var step := 0.0
	if playing:
		var from := t; step = d * pace(); t = minf(t + step, stop_at); moved.emit(from, t)
		if t >= stop_at: playing = false; ended.emit()
	var c0 := Time.get_ticks_usec()
	Sim.hour = fposmod(_hour + ((t - moment) if moment < INF else 0.0) * float(rec.weather_at(t).get("speed", 1.0)) / 3600.0, 24.0)
	_slow_t -= d; _pose(_slow_t <= 0.0)
	if _slow_t <= 0.0: _slow_t = 0.25
	_dress(step)
	ghost_ms = lerpf(ghost_ms, (Time.get_ticks_usec() - c0) / 1000.0, 0.05)
	_aim(d)
	if not camera.current: camera.make_current()

func _pose(everybody: bool) -> void:
	var c := rec.tracks[a].pos(t) as Vector3
	for id in ghosts:
		var g: Aircraft = ghosts[id]
		if not everybody and id != a and id != b and (g.pos.distance_squared_to(c) > NEAR * NEAR or g.phase == P.PARKED): continue
		rec.tracks[id].pose(g, t); _tidy(g)

## The aircraft layer stands still when the simulation does, so the moving parts are set here.
func _dress(step: float) -> void:
	if _layer == null or not ("visuals" in _layer): return
	if step > 0.0: _layer.puffs.advance(step, Sim.wx.wind_vec())
	for id in ghosts:
		var g: Aircraft = ghosts[id]; var e = _layer.visuals.get(g)
		if e == null: continue
		var tr: Record.Track = rec.tracks[id]
		var here := t >= tr.first_t() - 0.6 and (not tr.gone or t <= tr.last_t() + 0.6)
		if e.vis.visible != here: e.vis.visible = here
		if not here or g.phase == P.PARKED: continue
		e.gear = g.gear; e.flaps = g.flaps; e.spoil = g.spoilers; e.rev = g.reverse; e.n1 = _layer._n1_target(g); e.droop = 0.0 if g.on_ground else 1.0; e.heave_v = 0.0; e.dive_v = 0.0
		if step > 0.0 and e.dist < 3000.0:
			e.vis.spin(e.n1, step)
			if g.on_ground and e.vis.lod == 0: e.vis.wheels(g.gs * Units.MS_PER_KT * step)
			_layer._effects(e, step)

func _lift(v: bool) -> void:
	if lifted == v: return
	lifted = v
	if v:
		_kept["wx"] = Sim.wx; _kept["clear"] = _clear_copy(Sim.wx); Sim.wx = _kept.clear
	elif _kept.has("wx"):
		if Sim.wx == _kept.clear: Sim.wx = _kept.wx
		_kept.erase("wx")
	if Game.world != null and "_snap" in Game.world: Game.world._snap = true

## The weather of that moment. What the tape does not hold stays as it is now.
const TAPE := {"vis": "vis_sm", "ceiling": "ceiling_ft", "rvr": "rvr_ft", "wind_dir": "wind_dir", "wind_kt": "wind_kt", "gust": "gust_kt", "cover": "cover", "precip": "precip", "rate": "precip_rate", "thunder": "thunder", "high": "high", "wet": "wetness"}
static func _sky(wx: WeatherState, tape: Dictionary) -> WeatherState:
	var w := WeatherState.new()
	for p in wx.get_property_list(): if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: w.set(p.name, wx.get(p.name))
	for k in TAPE: if tape.has(k): w.set(TAPE[k], tape[k])
	return w

static func _clear_copy(wx: WeatherState) -> WeatherState:
	var w := WeatherState.from_preset("fair")
	for k in ["wind_dir", "wind_kt", "gust_kt", "wetness", "temp_c"]: if k in wx: w.set(k, wx.get(k))
	return w

func foggy() -> bool:
	return lifted or Sim.wx.vis_sm < 4.0

# ------------------------------------------------------------------ the camera
func _mode_changed(m: String) -> void:
	if mode == m: return
	var old := mode; mode = m
	if not is_open: return
	if m == "free" and old != "free": _orbit_from_here()
	camera.near = 0.4

func track(id: int) -> Record.Track:
	return rec.tracks.get(id) if rec != null else null

func _len(id: int) -> float:
	return float(track(id).perf().len)

func _sun() -> Vector3:
	return Game.world.sun_dir if Game.world != null and "sun_dir" in Game.world else Vector3(0.5, 0.6, 0.6)

static func _flat(v: Vector3, other := Vector3.FORWARD) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length() > 0.5 else other

func _aim(d: float) -> void:
	var s := []
	match mode:
		"free": s = _orbit(d)
		"tower": s = _from_tower()
		"above": s = _from_above()
		_: s = _guided()
	var p: Vector3 = s[0]; p.y = maxf(p.y, _floor(p)); var to: Vector3 = s[1]
	if to.distance_squared_to(p) < 0.01: to = p + Vector3.FORWARD
	camera.fov = s[2]
	var up := Vector3.UP if absf((to - p).normalized().y) < 0.98 else Vector3.FORWARD
	camera.look_at_from_position(p, to, up)
	if aside != 0.0:
		var vp := get_viewport().get_visible_rect().size; var th := tan(deg_to_rad(camera.fov) * 0.5)
		camera.rotate_object_local(Vector3.UP, -atan(aside * th * vp.x / maxf(vp.y, 1.0)))

## Lowest the camera may be: above the ground, the sea and the roofs.
func _floor(p: Vector3) -> float:
	if absf(p.x) < 620.0 and p.z > 54.0 and p.z < 190.0: return 36.0
	return 1.7 if absf(p.x) < 2350.0 and p.z > -1300.0 and p.z < 650.0 else Airport.SEA_Y + 2.5

func _guided() -> Array:
	var gap := rec.gap(a, b, t) if b >= 0 else INF
	if style == "clip": return _beside(focus, 0) if b < 0 or gap > 2500.0 else _over_shoulder()
	if b >= 0 and (t > moment - 16.0 or gap < 900.0): return _over_shoulder()
	var id := a; var n := 0
	for c in cues:
		if c.t <= t and rec.tracks.has(c.id): id = c.id; n += 1
	return _beside(id, n)

## Beside one aircraft, slowly drifting round it. A different side for every cue, always the lit one when there is light.
func _beside(id: int, n: int) -> Array:
	var tr := track(id); var L := _len(id); var p := tr.pos(t); var fwd := Units.dir(tr.val(t, Record.TRK)) if tr.val(t, Record.GS) > 8.0 else Units.dir(tr.val(t, Record.HDG))
	var right := Vector3(-fwd.z, 0, fwd.x); var sun := _sun(); var side := 1.0 if right.dot(sun) > 0.0 else -1.0
	var low := p.y < 60.0
	var angle: float = [38.0, 142.0, 60.0, 118.0][n % 4] + (t - t0) * (0.55 if style == "clip" else 0.9)
	var dir := fwd.rotated(Vector3.UP, -deg_to_rad(angle) * side)
	var dist := (1.35 if style == "clip" else 1.55) * L + 22.0
	var h := (4.5 + L * 0.06) if low else L * 0.24
	var to := p + Vector3.UP * L * 0.09 + fwd * L * 0.10
	return [p + dir * dist + Vector3.UP * h, to, 42.0 if style == "clip" else 46.0]

## Behind the one that was in the way, looking at the one that came.
func _over_shoulder() -> Array:
	var tb := track(b); var ta := track(a); var tt := minf(t, moment - 4.0) if moment < INF else t
	var p := tb.pos(t); var q := ta.pos(t); var L := _len(b)
	var dir := _flat(tb.pos(tt) - ta.pos(tt)); var right := Vector3(-dir.z, 0, dir.x); var side := 1.0 if right.dot(_sun()) > 0.0 else -1.0
	var back := 24.0 + L * 1.25
	var cam := p + dir * back + right * side * back * 0.50 + Vector3.UP * (7.0 + L * 0.17)
	var da := (q + Vector3.UP * 3.0 - cam).normalized(); var db := (p + Vector3.UP * L * 0.06 - cam).normalized()
	var ang := rad_to_deg(da.angle_to(db)); var mid := (da + db * 1.15).normalized() if ang < 120.0 else db
	return [cam, cam + mid * 100.0, clampf(34.0 + ang * 0.35, 42.0, 62.0)]

## Where the player stood, with eyes that can zoom.
func _from_tower() -> Array:
	var eye: Vector3 = Vector3(Airport.TOWER_POS.x, Airport.CAB_WORLD_Y + 1.7, Airport.TOWER_POS.z)
	if Game.player != null and "camera" in Game.player and Game.player.camera != null and Game.player.camera.global_position.y > Airport.CAB_WORLD_Y: eye = Game.player.camera.global_position
	var q := track(a).pos(t); var p := track(b).pos(t) if b >= 0 else q
	var da := (q - eye).normalized(); var db := (p - eye).normalized(); var ang := rad_to_deg(da.angle_to(db)); var far := minf(eye.distance_to(p), eye.distance_to(q))
	var own := rad_to_deg(120.0 / maxf(far, 100.0))
	return [eye, eye + (da + db).normalized() * 100.0, clampf(maxf(ang * 0.95, own) + 3.0, 5.0, 66.0)]

func _from_above() -> Array:
	var q := track(a).pos(t); var p := track(b).pos(t) if b >= 0 else q; var mid := (p + q) * 0.5; var gap := Vector2(p.x - q.x, p.z - q.z).length()
	var h := clampf(gap * 1.15, 260.0, 9000.0); mid.y = minf(p.y, q.y)
	return [mid + Vector3(0, h, h * 0.42), mid + Vector3(0, 0, h * 0.06), 46.0]

func _reset_orbit() -> void:
	_yaw = 0.6; _pitch = 0.22; _dist = 40.0 + _len(focus) * 1.8; _pan = Vector3.ZERO

## Free starts from whatever the last camera showed.
func _orbit_from_here() -> void:
	var c := track(focus).pos(t); var o := camera.global_position - c
	if o.length() > 2500.0 or o.length() < 8.0: _reset_orbit(); return
	_dist = o.length(); _yaw = atan2(o.x, o.z); _pitch = asin(clampf(o.y / _dist, -0.2, 0.99)); _pan = Vector3.ZERO

func _orbit(d: float) -> Array:
	var c := track(focus).pos(t)
	var o := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	var f := _flat(-o); var r := Vector3(-f.z, 0, f.x); var v := Vector3.ZERO
	if DisplayServer.get_name() != "headless" and is_visible_in_tree():
		v = f * (float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))) + r * (float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))) + Vector3.UP * (float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)))
	_pan += v * d * (_dist * 0.7 + 10.0); _pan = _pan.limit_length(9000.0)
	return [c + _pan + o, c + _pan + Vector3.UP * 2.0, 50.0]

func look_at_aircraft(id: int) -> void:
	if not rec.tracks.has(id): return
	focus = id; _pan = Vector3.ZERO

func _unhandled_input(e: InputEvent) -> void:
	if not is_open or style == "clip": return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_drag = e.pressed
			if e.pressed and mode != "free": mode = "free"
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if mode != "free": mode = "free"
			_dist = clampf(_dist * (0.88 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14), 12.0, 9000.0)
	elif e is InputEventPanGesture and mode == "free": _dist = clampf(_dist * (1.0 + e.delta.y * 0.04), 12.0, 9000.0)
	elif e is InputEventMagnifyGesture:
		if mode != "free": mode = "free"
		_dist = clampf(_dist / maxf(e.factor, 0.2), 12.0, 9000.0)
	elif e is InputEventMouseMotion and _drag and mode == "free":
		_yaw -= e.relative.x * 0.005; _pitch = clampf(_pitch + e.relative.y * 0.005, -0.05, 1.5)
