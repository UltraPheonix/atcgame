class_name WeatherModel
extends RefCounted
## Evolves Sim.wx. A shift gets a storyline (keyframes generated from the preset and the seed) that is interpolated
## slowly; on top of it the wind breathes from second to second. `mean_dir` / `mean_kt` are the two-minute averages.

const KEYS := ["wind_kt", "gust_kt", "vis_sm", "ceiling_ft", "cover", "precip_rate", "temp_c", "dew_c", "altimeter"]
const EMIT_STEPS := {"wind_kt": 4.0, "gust_kt": 6.0, "ceiling_ft": 400.0, "cover": 0.12, "precip_rate": 0.15, "temp_c": 2.0, "altimeter": 0.02}

var sim
var rng := RandomNumberGenerator.new()
var mean_dir := 270.0
var mean_kt := 9.0
var mean_gust := 0.0
var storm := {}                ## {pos: Vector3, vel: Vector3, radius_nm, strength 0..1} while a cell is about, else {}
var frames: Array = []         ## [{t, dir, <KEYS>..., thunder}] ascending
var dynamic := false
var story := ""
var _noise := FastNoiseLite.new()
var _gust := 0.0; var _gust_t := 5.0
var _next_flash := 9.0
var _emitted := {}
var _chk := 0.0

func setup(s) -> void:
	sim = s
	var cfg: Dictionary = sim.cfg if "cfg" in sim else {}
	rng.seed = hash("wx") + int(cfg.get("seed", 1))
	_noise.seed = rng.randi(); _noise.frequency = 1.0; _noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	dynamic = cfg.get("dynamic_weather", false)
	var wx: WeatherState = sim.wx
	var base := 270.0 if cfg.get("flow", "WEST") == "WEST" else 90.0
	wx.wind_dir = fposmod(base + rng.randf_range(-28.0, 28.0), 360.0)
	for k in cfg.get("wx_first", {}): wx.set(k, cfg.wx_first[k])
	if cfg.has("temp_c") or cfg.get("wx", {}).has("temp_c"): wx.dew_c = minf(wx.dew_c, wx.temp_c)      # somebody has chosen the temperature
	else: _diurnal(wx, float(cfg.get("hour", 9.0)))
	mean_dir = wx.wind_dir; mean_kt = wx.wind_kt; mean_gust = wx.gust_kt
	var first := _state(0.0)
	frames = [first]; storm = {}; story = "steady"
	if wx.thunder: _start_cell(0.35)
	if cfg.has("wx_story"): _told_story(cfg.wx_story, str(cfg.get("day", "")))
	elif dynamic: _storyline()
	else: frames.append(_with(first, {"t": 1e9}))
	_wetness_init(wx); _rvr(wx); _remember(wx)

func _diurnal(wx: WeatherState, hour: float) -> void:
	# coolest near 05:00, warmest near 15:00
	var d := cos((hour - 15.0) / 24.0 * TAU)
	wx.temp_c = snappedf(wx.temp_c + d * 4.0 - 1.0, 0.1)
	wx.dew_c = snappedf(minf(wx.dew_c + d * 0.8, wx.temp_c), 0.1)
	if wx.preset == "fog": wx.dew_c = wx.temp_c

func _state(t: float) -> Dictionary:
	var f := {"t": t, "dir": mean_dir, "thunder": sim.wx.thunder}
	for k in KEYS: f[k] = float(sim.wx.get(k))
	f.ceiling_ft = minf(f.ceiling_ft, 25000.0)
	return f

func _with(f: Dictionary, over: Dictionary) -> Dictionary:
	var g := f.duplicate(); g.merge(over, true); return g

func _add(dt_min: float, over: Dictionary) -> void:
	frames.append(_with(frames[-1], over.merged({"t": frames[-1].t + dt_min * 60.0}, true)))

## A wind that favours the other direction of the runways.
func _opposite(spread := 30.0) -> float:
	var west := cos(deg_to_rad(mean_dir - 270.0)) > 0.0
	return fposmod((90.0 if west else 270.0) + rng.randf_range(-spread, spread), 360.0)

## The weather of a kind of day (life/days.gd): [{t, any of KEYS, dir, thunder}]. After the last one it stays as it is.
func _told_story(l: Array, name_: String) -> void:
	story = name_
	for o in l:
		var f := _with(frames[-1], o)
		if float(o.t) <= 0.0: frames = [f]; mean_dir = f.dir; mean_kt = f.wind_kt; mean_gust = f.gust_kt; sim.wx.wind_dir = f.dir; sim.wx.wind_kt = f.wind_kt
		else: frames.append(f)
	frames.append(_with(frames[-1], {"t": 1e9}))

func _storyline() -> void:
	var p: String = sim.wx.preset
	var wait := rng.randf_range(8.0, 14.0)
	match p:
		"clear", "fair":
			var r := rng.randf()
			if r < 0.4:
				story = "wind shift"
				_add(wait, {"wind_kt": 6.0})
				_add(rng.randf_range(5.0, 8.0), {"dir": _opposite(), "wind_kt": rng.randf_range(9.0, 13.0)})
				_add(25.0, {"cover": 0.45})
			elif r < 0.75:
				story = "passing shower"
				_add(wait, {"cover": 0.6, "ceiling_ft": 5500.0})
				_add(5.0, {"cover": 0.92, "ceiling_ft": 2600.0, "vis_sm": 4.0, "precip_rate": 0.45, "wind_kt": 14.0, "gust_kt": 21.0, "dir": mean_dir + rng.randf_range(-35.0, 35.0), "altimeter": sim.wx.altimeter - 0.03})
				_add(rng.randf_range(6.0, 10.0), {"precip_rate": 0.3})
				_add(4.0, {"precip_rate": 0.0, "vis_sm": 9.0, "cover": 0.55, "ceiling_ft": 6000.0, "gust_kt": 0.0, "wind_kt": 10.0})
				_add(12.0, {"cover": 0.35, "vis_sm": 10.0, "ceiling_ft": 12000.0})
			else:
				story = "clouding over"
				_add(wait + 6.0, {"cover": 0.5})
				_add(18.0, {"cover": 0.9, "ceiling_ft": 3500.0, "vis_sm": 7.0, "wind_kt": 12.0, "altimeter": sim.wx.altimeter - 0.06})
		"overcast":
			if rng.randf() < 0.5:
				story = "rain arrives"
				_add(wait, {"ceiling_ft": 2600.0})
				_add(7.0, {"ceiling_ft": 1500.0, "vis_sm": 3.0, "precip_rate": 0.5, "wind_kt": 15.0, "gust_kt": 22.0, "altimeter": sim.wx.altimeter - 0.05})
				_add(15.0, {"precip_rate": 0.7, "vis_sm": 2.5})
				_add(12.0, {"precip_rate": 0.1, "vis_sm": 6.0, "ceiling_ft": 2400.0, "gust_kt": 0.0, "wind_kt": 11.0})
			else:
				story = "breaking up"
				_add(wait + 4.0, {})
				_add(18.0, {"cover": 0.6, "ceiling_ft": 4500.0, "vis_sm": 10.0, "dir": _opposite() if rng.randf() < 0.45 else mean_dir + 25.0, "wind_kt": 10.0})
		"rain":
			story = "bands of rain"
			_add(6.0, {"precip_rate": 0.8, "vis_sm": 2.0, "ceiling_ft": 1100.0})
			_add(rng.randf_range(7.0, 11.0), {"precip_rate": 0.35, "vis_sm": 4.0, "ceiling_ft": 1900.0})
			_add(8.0, {"precip_rate": 0.65, "vis_sm": 2.5, "ceiling_ft": 1300.0})
			_add(10.0, {"precip_rate": 0.0, "vis_sm": 7.0, "ceiling_ft": 2800.0, "gust_kt": 0.0, "wind_kt": 12.0, "dir": _opposite() if rng.randf() < 0.4 else mean_dir + 20.0})
			_add(15.0, {"cover": 0.6, "vis_sm": 10.0, "ceiling_ft": 4500.0})
		"fog":
			story = "fog lifting"
			_add(rng.randf_range(7.0, 12.0), {"vis_sm": 0.4})
			_add(8.0, {"vis_sm": 0.75, "ceiling_ft": 300.0})
			_add(9.0, {"vis_sm": 1.75, "ceiling_ft": 700.0, "wind_kt": 5.0, "temp_c": sim.wx.temp_c + 1.5})
			_add(9.0, {"vis_sm": 5.0, "ceiling_ft": 1600.0, "cover": 0.8, "temp_c": sim.wx.temp_c + 3.0, "wind_kt": 7.0})
			_add(10.0, {"vis_sm": 10.0, "ceiling_ft": 4500.0, "cover": 0.35, "temp_c": sim.wx.temp_c + 4.0})
		"storm":
			story = "storm passing"
			_add(rng.randf_range(5.0, 8.0), {"wind_kt": 24.0, "gust_kt": 38.0, "vis_sm": 1.5, "ceiling_ft": 1000.0})
			_add(6.0, {"dir": _opposite(40.0) if rng.randf() < 0.55 else mean_dir + 40.0, "wind_kt": 19.0, "gust_kt": 30.0, "precip_rate": 0.9})
			_add(6.0, {"precip_rate": 0.45, "vis_sm": 4.0, "ceiling_ft": 2200.0, "wind_kt": 14.0, "gust_kt": 21.0, "thunder": false, "temp_c": sim.wx.temp_c - 4.0, "dew_c": sim.wx.dew_c - 3.5, "altimeter": sim.wx.altimeter + 0.06})
			_add(10.0, {"precip_rate": 0.0, "vis_sm": 10.0, "ceiling_ft": 5000.0, "cover": 0.55, "gust_kt": 0.0, "wind_kt": 10.0, "altimeter": sim.wx.altimeter + 0.1})

func step(dt: float) -> void:
	var wx: WeatherState = sim.wx
	var t: float = sim.time
	# ---- slow story
	while frames.size() > 2 and t >= frames[1].t: frames.pop_front()
	if dynamic and frames.size() <= 2 and t >= frames[-1].t: _extend()
	var a: Dictionary = frames[0]; var b: Dictionary = frames[-1] if frames.size() == 1 else frames[1]
	var k := 1.0 if b.t <= a.t else smoothstep(0.0, 1.0, clampf((t - a.t) / (b.t - a.t), 0.0, 1.0))
	mean_dir = fposmod(a.dir + Units.turn(a.dir, b.dir) * k, 360.0)
	mean_kt = lerpf(a.wind_kt, b.wind_kt, k); mean_gust = lerpf(a.gust_kt, b.gust_kt, k)
	if mean_gust < mean_kt + 4.0: mean_gust = 0.0
	for q in ["cover", "precip_rate", "temp_c", "dew_c", "altimeter"]: wx.set(q, lerpf(a[q], b[q], k))
	# visibility and ceiling are perceived logarithmically
	wx.vis_sm = exp(lerpf(log(a.vis_sm), log(b.vis_sm), k))
	var ce := exp(lerpf(log(a.ceiling_ft), log(b.ceiling_ft), k))
	wx.ceiling_ft = 99999.0 if wx.cover < 0.2 or ce > 24000.0 else ce
	if wx.precip_rate < 0.04: wx.precip_rate = 0.0; wx.precip = "none"
	else: wx.precip = "snow" if wx.temp_c < 0.5 else "rain"
	var th: bool = a.thunder and (b.thunder or k < 0.5)
	if th and storm.is_empty(): _start_cell(0.35)
	wx.thunder = th
	# ---- second to second
	_gust_t -= dt
	if _gust_t <= 0.0:
		_gust_t = rng.randf_range(6.0, 22.0)
		_gust = (mean_gust - mean_kt) * rng.randf_range(0.45, 1.0) if mean_gust > 0.0 else 0.0
	var env := clampf(sin(clampf(_gust_t / 6.0, 0.0, 1.0) * PI), 0.0, 1.0)
	wx.wind_kt = maxf(0.0, mean_kt * (1.0 + 0.11 * _noise.get_noise_1d(t * 0.09)) + _gust * env)
	wx.gust_kt = mean_gust
	wx.wind_dir = fposmod(mean_dir + _noise.get_noise_1d(5000.0 + t * 0.06) * clampf(80.0 / maxf(mean_kt, 4.0), 3.0, 14.0), 360.0)
	# ---- pavement
	if wx.precip_rate > 0.0: wx.wetness = minf(1.0, wx.wetness + dt * wx.precip_rate / 150.0)
	else: wx.wetness = maxf(0.5 if wx.vis_sm < 0.8 else 0.0, wx.wetness - dt * (0.4 + mean_kt * 0.05 + maxf(wx.temp_c, 0.0) * 0.02) / 1500.0)
	_rvr(wx); _thunder(dt)
	_chk -= dt
	if _chk <= 0.0:
		_chk = 2.0
		if _meaningful(wx): _remember(wx); Bus.weather_changed.emit(wx)

## Keeps an open-ended shift interesting once its first storyline has played out.
func _extend() -> void:
	var last: Dictionary = frames[-1]
	frames = [last]
	match rng.randi() % 4:
		0: _add(15.0, {"dir": _opposite(), "wind_kt": rng.randf_range(8.0, 13.0), "gust_kt": 0.0})
		1:
			_add(12.0, {"cover": 0.9, "ceiling_ft": 2400.0, "precip_rate": 0.4, "vis_sm": 4.0, "wind_kt": 13.0})
			_add(9.0, {"precip_rate": 0.25}); _add(6.0, {"precip_rate": 0.0, "cover": 0.5, "ceiling_ft": 5000.0, "vis_sm": 10.0})
		2: _add(20.0, {"cover": rng.randf_range(0.1, 0.5), "ceiling_ft": 12000.0, "vis_sm": 10.0, "precip_rate": 0.0, "wind_kt": rng.randf_range(5.0, 11.0), "gust_kt": 0.0})
		3: _add(20.0, {})

func _wetness_init(wx: WeatherState) -> void:
	if wx.precip != "none": wx.wetness = maxf(wx.wetness, 0.8)

func _rvr(wx: WeatherState) -> void:
	if wx.vis_sm >= 1.4: wx.rvr_ft = 6000.0; return
	var v := wx.vis_sm * 4800.0 * (1.0 + 0.08 * _noise.get_noise_1d(9000.0 + float(sim.time) * 0.02))
	wx.rvr_ft = clampf(snappedf(v, 200.0 if v < 3000.0 else 500.0), 600.0, 6000.0)

# ------------------------------------------------------------------ thunderstorm cell
func _start_cell(progress: float) -> void:
	var from := Units.dir(mean_dir + rng.randf_range(-25.0, 25.0))
	var off := Units.dir(mean_dir + 90.0) * rng.randf_range(-2.5, 2.5) * Units.M_PER_NM
	var speed := rng.randf_range(16.0, 24.0) * Units.MS_PER_KT
	storm = {"pos": from * 9.0 * Units.M_PER_NM * (1.0 - progress) + off, "vel": -from * speed, "radius_nm": rng.randf_range(3.0, 5.0), "strength": 1.0}

func _thunder(dt: float) -> void:
	if storm.is_empty():
		if sim.wx.has_meta("storm"): sim.wx.remove_meta("storm")
		return
	storm.pos += storm.vel * dt
	if not sim.wx.thunder: storm.strength = maxf(0.0, storm.strength - dt / 400.0)
	var d := Vector2(storm.pos.x, storm.pos.z).length() / Units.M_PER_NM
	if storm.strength <= 0.0 or d > 26.0: storm = {}; return
	sim.wx.set_meta("storm", storm)
	_next_flash -= dt
	if _next_flash <= 0.0:
		_next_flash = -log(maxf(rng.randf(), 0.02)) * (9.0 + d * 1.2) / maxf(storm.strength, 0.15) + 1.5
		var r: float = storm.radius_nm * Units.M_PER_NM * sqrt(rng.randf())
		Bus.thunder.emit(storm.pos + Units.dir(rng.randf() * 360.0) * r + Vector3(0, 900.0, 0))

# ------------------------------------------------------------------ change reporting
func _remember(wx: WeatherState) -> void:
	_emitted = {"dir": mean_dir, "thunder": wx.thunder, "precip": wx.precip, "vis_sm": wx.vis_sm, "wind_kt": mean_kt, "gust_kt": mean_gust, "ceiling_ft": minf(wx.ceiling_ft, 25000.0), "cover": wx.cover, "precip_rate": wx.precip_rate, "temp_c": wx.temp_c, "altimeter": wx.altimeter}

func _meaningful(wx: WeatherState) -> bool:
	var was := _emitted
	if was.thunder != wx.thunder or was.precip != wx.precip: return true
	if mean_kt > 3.0 and absf(Units.turn(was.dir, mean_dir)) > 12.0: return true
	if maxf(was.vis_sm, wx.vis_sm) / maxf(0.05, minf(was.vis_sm, wx.vis_sm)) > 1.2: return true
	var now := {"wind_kt": mean_kt, "gust_kt": mean_gust, "ceiling_ft": minf(wx.ceiling_ft, 25000.0), "cover": wx.cover, "precip_rate": wx.precip_rate, "temp_c": wx.temp_c, "altimeter": wx.altimeter}
	for k in EMIT_STEPS:
		if absf(now[k] - was[k]) >= EMIT_STEPS[k]: return true
	return false

## Tailwind (+, knots) that the mean wind gives a runway; crosswind as second value.
func tailwind(rwy: String) -> Vector2:
	var a := deg_to_rad(mean_dir - Airport.RWY[rwy].hdg)
	return Vector2(-cos(a), absf(sin(a))) * mean_kt

## The flow the wind asks for ("WEST"/"EAST"); keeps `current` while the tailwind stays small.
func preferred_flow(current: String) -> String:
	var t := tailwind("27L" if current == "WEST" else "09R").x
	if t > 5.0: return "EAST" if current == "WEST" else "WEST"
	return current

func report() -> Dictionary:
	return {"story": story}
