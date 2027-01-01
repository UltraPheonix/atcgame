extends Node3D
## The environment module: light, sky, weather, land and sea. Follows Sim.hour and Sim.wx during a shift; behind the menu it runs its own slow golden hour.
## Public: night (0..1), sun_dir, env, sun, moon, reach (metres to the last shadow), to_light (towards what throws them), state (smoothed weather, see _state), haze_color, flash (0..1 lightning right now), environment_changed().

signal relit                              ## light colours were recomputed (about twice a second, more often when time runs fast, or at once after a jump)

const BACKDROP_HOUR := 17.15
const BACKDROP_SPAN := 0.75               ## hours the menu light drifts through, there and back
const E_SUN := 3.0                        ## DirectionalLight energy of an unobstructed high sun

var night := 0.0
var sun_dir := Vector3(0.3, 0.6, 0.7)
var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var haze_color := Color(0.6, 0.65, 0.7)
var haze_away := Vector3.ONE * 0.6; var haze_sun := Vector3.ONE * 0.6      ## the two ends of the haze, opposite the sun and beneath it
var flash := 0.0
var murk := Vector4.ZERO                 ## light in the air above the apron at night (g_murk)
var hour := 9.0
var state := {}                           ## smoothed: cover stratus base thick vis_m rain snow wetness storm wind(Vector2) wind_ms wind_dir snow_ground ...

var sky_mat: ShaderMaterial
var scenery: WorldScenery
var fx: WorldWeatherFx
var reach: float:
	get: return sun.directional_shadow_max_distance
var to_light: Vector3:
	get: return (sun if sun.visible or not moon.visible else moon).global_basis.z
var _we: WorldEnvironment
var _sky: Sky
var _cloud_off := Vector2(3100, 5200)
var _cirrus_off := Vector2.ZERO
var _cloud_t := 0.0
var _acc := 99.0
var _acc_light := 99.0                    ## seconds of the day since the last _relight
var _backdrop_t := 0.0
var _gust_t := 0.0
var _bx := 0.0                              ## g_blown: how far the wind has carried things (x, z) and how far along itself, in metres
var _bz := 0.0
var _bl := 0.0
var _soft := 1.0                            ## how dark the shadow of the sun is out of doors
var _decals: Array[Decal] = []
var _decal_cover := -1.0
var _backdrop_wx: WeatherState
var _flash_dir := Vector3.FORWARD
var _flashes: Array = []                  ## [delay, strength] pulses still to come
var _slant := Vector2.ZERO                ## how far the sun throws the shadow of a cloud sideways
var _snap := true
var _last_hour := -1.0
var _flicker_in := 4.0
var _rise := 6.8                          ## sunrise of this day, clock hours

func _ready() -> void:
	process_priority = -50                # globals are fresh before anybody draws
	_backdrop_wx = WeatherState.from_preset("fair"); _backdrop_wx.wind_dir = 250.0
	_we = WorldEnvironment.new(); env = Environment.new(); _we.environment = env; add_child(_we)
	_sky = Sky.new(); sky_mat = ShaderMaterial.new(); _sky.sky_material = sky_mat
	_setup_env()
	sun = _light("Sun"); moon = _light("Moon")
	scenery = WorldScenery.new(); scenery.name = "Scenery"; add_child(scenery); scenery.build()
	for c in scenery.get_children():
		if c is VisualInstance3D: c.layers = 1 << 10       # own layer: cloud shadows here come from the shaders, elsewhere from decals
	fx = WorldWeatherFx.new(); fx.name = "Weather"; add_child(fx); fx.setup(self)
	for i in 4:
		var d := Decal.new(); d.size = Vector3(26000, 600, 26000); d.cull_mask = 1; d.normal_fade = 0.0; d.upper_fade = 0.3; d.lower_fade = 0.01; d.visible = false; add_child(d); _decals.append(d)
	Bus.settings_changed.connect(_on_settings)
	Bus.thunder.connect(_on_thunder)
	Bus.shift_started.connect(func(_c): _snap = true)
	Bus.game_state_changed.connect(func(s): if s == Game.State.MENU: _snap = true)
	_on_settings(); WorldGraphics.apply_window()
	_process(0.0)

func _light(n: String) -> DirectionalLight3D:
	var l := DirectionalLight3D.new(); l.name = n; l.shadow_enabled = true; l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	WorldGraphics.soft(l); l.light_specular = 1.0; add_child(l); return l

func _setup_env() -> void:
	env.background_mode = Environment.BG_SKY; env.sky = _sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; env.ambient_light_sky_contribution = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_exposure = WorldTone.EXPOSURE; env.tonemap_agx_contrast = WorldTone.CONTRAST; env.tonemap_agx_white = WorldTone.WHITE      # core/tone.gdshaderinc undoes this curve for the screens
	env.fog_enabled = true; env.fog_mode = Environment.FOG_MODE_EXPONENTIAL; env.fog_sky_affect = 0.0; env.fog_height_density = 0.0
	env.ssao_radius = 1.6; env.ssao_intensity = 1.8; env.ssao_power = 1.5; env.ssao_light_affect = 0.08
	env.ssil_radius = 4.0; env.ssil_intensity = 0.9
	env.ssr_fade_in = 0.1; env.ssr_fade_out = 1.8; env.ssr_depth_tolerance = 0.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; env.glow_intensity = 0.26; env.glow_strength = 0.90; env.glow_bloom = 0.0; env.glow_hdr_threshold = 1.9; env.glow_hdr_scale = 1.6; env.glow_hdr_luminance_cap = 9.0
	for i in 7: env.set_glow_level(i, [0.0, 0.7, 1.0, 0.7, 0.35, 0.0, 0.0][i])
	env.adjustment_enabled = true; env.adjustment_saturation = WorldTone.SATURATION; env.adjustment_contrast = 1.0

## Most of what is saved has nothing to do with the picture: a counted call, a volume, the field of view. Then nothing is set up again. It took 10 ms each time, and on Windows the chain of
## pictures to the screen was made anew. again: also if all is as it was the last time (core/bench.gd switches things off behind the back of the settings).
const NOT_HERE := ["gfx/fov", "gfx/show_fps", "gfx/auto", "gfx/steps", "gfx/found", "gfx/known"]      ## the others under gfx/ are for world/graphics.gd
var _applied := {}
func _on_settings(again := false) -> void:
	var now := {}; for k: String in Settings.data: if k.begins_with("gfx/") and not k in NOT_HERE: now[k] = Settings.data[k]
	if now == _applied and not again: return
	_applied = now; var q := Settings.quality()
	WorldGraphics.apply(get_viewport(), env, sun, moon); WorldGraphics.apply_window()
	var sky: Shader = load("res://world/sky_half.gdshader" if q >= 1 else "res://world/sky_quarter.gdshader"); if sky_mat.shader != sky: sky_mat.shader = sky      # the engine does not compare: the same one again means a new sky
	sky_mat.set_shader_parameter("cloud_map", load("res://assets/world/cloudmap.png")); sky_mat.set_shader_parameter("cumulus_map", load("res://assets/world/cumulus.png")); sky_mat.set_shader_parameter("cloud_vol", load("res://assets/world/cloud3d.png")); sky_mat.set_shader_parameter("moon_tex", load("res://assets/world/moon.png"))
	sky_mat.set_shader_parameter("steps", [18, 30, 46, 68][q])
	_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL; _sky.radiance_size = Sky.RADIANCE_SIZE_128 if q < 3 else Sky.RADIANCE_SIZE_256
	if fx: fx.set_quality(q)
	_acc = 99.0; _acc_light = 99.0

# ------------------------------------------------------------------ per frame
func _process(delta: float) -> void:
	var in_shift: bool = Game.state != Game.State.MENU
	var wx: WeatherState = Sim.wx if in_shift and Sim.wx else _backdrop_wx
	var speed: float = float(Sim.time_scale) if in_shift and Sim.running else 1.0
	var dated: bool = in_shift and Sim.cfg.get("endless", false); WorldAtmos.set_day(Sim.now_h() / 24.0 if dated else NAN); _rise = Almanac.sunrise(Sim.day_no) if dated else 6.8
	if in_shift: hour = Sim.hour
	else:
		_backdrop_t += delta; hour = BACKDROP_HOUR + BACKDROP_SPAN * (0.5 - 0.5 * cos(_backdrop_t * TAU / 1500.0))
	var jump := _snap or absf(hour - _last_hour) > 0.2
	_blend_weather(wx, delta * speed, _snap); _snap = false; _last_hour = hour
	# drift
	var wv: Vector2 = state.wind; var aloft := wv * 1.7 + (wv.normalized() if wv.length() > 0.1 else Vector2.RIGHT) * 3.0
	_cloud_off -= aloft * delta * speed; _cloud_off = Vector2(fposmod(_cloud_off.x, 26000.0 * 34.0), fposmod(_cloud_off.y, 26000.0 * 34.0)); _cirrus_off -= aloft.rotated(0.35) * 1.6 * delta * speed; _cloud_t = fposmod(_cloud_t + delta * speed, 9000.0)
	_run_flashes(delta)
	_corners(delta)
	_acc += delta; _acc_light += delta * speed
	if jump or flash > 0.0 or _acc > 0.12 and _acc_light > 0.5: _acc = 0.0; _acc_light = 0.0; _relight()
	elif _acc > 0.12: _acc = 0.0; _drift()
	_gust_t += delta
	var gust := 1.0 + 0.16 * sin(_gust_t * 0.7) * sin(_gust_t * 0.23 + 1.0) + (0.22 * maxf(0.0, sin(_gust_t * 0.41) * sin(_gust_t * 0.13)) if state.gust > 0.0 else 0.0)
	RenderingServer.global_shader_parameter_set("g_night", night); RenderingServer.global_shader_parameter_set("g_wetness", state.wetness)
	_bx = fposmod(_bx + wv.x * gust * delta * speed, 1e6); _bz = fposmod(_bz + wv.y * gust * delta * speed, 1e6); _bl = fposmod(_bl + wv.length() * gust * delta * speed, 1e6); RenderingServer.global_shader_parameter_set("g_blown", Vector3(_bx, _bz, _bl))
	RenderingServer.global_shader_parameter_set("g_wind", wv * gust); RenderingServer.global_shader_parameter_set("g_visibility_m", state.vis_m)
	state.night = night; state.hour = hour; state.rise = _rise; state.jump = jump
	scenery.update(delta * speed, state); fx.update(delta * speed, state)

## The soft shade where things touch: in a room it lies close to them (a cup on a desk), outside it is as wide as a truck.
func _corners(d: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c == null: return
	var tw: bool = is_instance_valid(Game.tower) and Game.tower.has_method("zone_of"); var zone: StringName = Game.tower.zone_of(c.global_position) if tw else &"outside"; var room := not zone in [&"outside", &"roof"]
	# on dull days the shadows are half transparent (_relight), roofs too: where there is no window that would be sunlight through the ceiling
	var shut: bool = tw and Game.tower.closed_room(zone); sun.shadow_opacity = move_toward(sun.shadow_opacity, 1.0 if shut else _soft, d * 3.0); moon.shadow_opacity = move_toward(moon.shadow_opacity, 1.0 if shut else 0.9, d * 3.0)
	env.ssao_radius = move_toward(env.ssao_radius, 0.45 if room else 1.6, d * 2.5); env.ssao_intensity = move_toward(env.ssao_intensity, 2.2 if room else 1.8, d)

## Haze has a direction: blue opposite the sun, where the light of the open sky fills it, golden beneath the sun. Wet air and a closed deck make it one colour again.
## haze: the average that everybody else uses; clear 0..1: how much of the difference shows.
func _haze_sides(haze: Vector3, sky_h: Vector3, az: Vector3, turb: float, gain: float, clear: float) -> void:
	var to := WorldAtmos.scatter(az + Vector3(0, 0.035, 0), sun_dir, turb, 8) * gain; var off := Vector3.ZERO
	for a in [PI * 0.5, PI, PI * 1.5]: off += WorldAtmos.scatter(az.rotated(Vector3.UP, a) + Vector3(0, 0.035, 0), sun_dir, turb, 8) * gain / 3.0
	var rest := (sky_h - to * 0.25 - off * 0.75).max(Vector3.ZERO)                          # moon, blue hour and towns come from everywhere
	var open := WorldAtmos.scatter(Vector3(az.x * -0.88, 0.42, az.z * -0.88), sun_dir, turb, 8) * gain; open *= _lum(off) / maxf(_lum(open), 1e-6)
	var share := haze / sky_h.max(Vector3.ONE * 1e-5)                                       # what weather and towns have made of the average stays in
	haze_away = haze.lerp((off.lerp(open, 0.36) + rest) * share, clear); haze_sun = haze.lerp((to + rest) * share, clear)
	sky_mat.set_shader_parameter("haze_away", haze_away); sky_mat.set_shader_parameter("haze_sun", haze_sun)

static func _vis_metres(wx: WeatherState) -> float:
	# "10 miles or more" is a reporting limit; clean air between the clouds goes on to the mountains
	if wx.vis_sm < 9.5: return maxf(wx.vis_sm * 1609.0, 120.0)
	return lerpf(105000.0, 62000.0, clampf(wx.cover * 1.2, 0.0, 1.0))

func _blend_weather(wx: WeatherState, dt: float, snap: bool) -> void:
	var st := smoothstep(0.60, 0.86, wx.cover); var ceil_m := clampf(wx.ceiling_ft * 0.3048, 70.0, 3600.0); var storm := 1.0 if wx.thunder else clampf((wx.precip_rate - 0.6) * 1.5, 0.0, 0.6)
	var raining := wx.precip_rate if wx.precip == "rain" else 0.0; var snowing := wx.precip_rate if wx.precip == "snow" else 0.0
	var tgt := {"cover": wx.cover, "stratus": st, "base": lerpf(1250.0, minf(ceil_m, 2200.0), st), "thick": lerpf(1180.0, lerpf(650.0, 2600.0, storm), st), "vis": 1.0 / _vis_metres(wx), "rain": raining, "snowfall": snowing, "wetness": wx.wetness, "storm": storm,
		"snow": smoothstep(0.3, 8.0, wx.snow_mm) if wx.snow_mm >= 0.0 else (1.0 if wx.precip == "snow" or wx.temp_c < -1.0 else 0.0), "high": wx.high, "damp": 1.0 if wx.snow_mm < 0.0 else smoothstep(3.5, 1.0, wx.temp_c - wx.dew_c), "wx_x": wx.wind_vec().x, "wx_z": wx.wind_vec().z, "gust": maxf(0.0, wx.gust_kt - wx.wind_kt), "cirrus": lerpf(0.55, 0.2, st) if wx.cover > 0.2 else 0.42, "alto": 0.55 * smoothstep(0.2, 0.35, wx.cover) * (1.0 - st), "fogbank": 1.0 if wx.vis_sm < 1.5 and wx.precip == "none" else 0.0, "ceil": ceil_m if st > 0.5 else 9000.0}
	var fast := {"rain": 5.0, "snowfall": 5.0, "wetness": 3.0, "wx_x": 8.0, "wx_z": 8.0}
	for k in tgt:
		if snap or not state.has(k): state[k] = float(tgt[k])
		else: state[k] = lerpf(state[k], tgt[k], 1.0 - exp(-dt / float(fast.get(k, 28.0))))
	state.vis_m = 1.0 / state.vis; state.wind = Vector2(state.wx_x, state.wx_z); state.wind_ms = state.wind.length(); state.wind_dir = state.wind / state.wind_ms if state.wind_ms > 0.05 else Vector2.RIGHT

## Eye adaptation, baked into the light instead of the exposure so that screens and lamps in the cab keep their own brightness.
static func _adapt(alt: float) -> float:
	const P := [[-18.0, 120.0], [-12.0, 100.0], [-9.0, 70.0], [-7.0, 45.0], [-5.0, 22.0], [-3.0, 9.0], [0.0, 2.8], [4.0, 1.6], [10.0, 1.15], [20.0, 1.0]]
	if alt <= P[0][0]: return P[0][1]
	for i in range(1, P.size()):
		if alt < P[i][0]: return exp(lerpf(log(P[i - 1][1]), log(P[i][1]), (alt - P[i - 1][0]) / (P[i][0] - P[i - 1][0])))
	return 1.0

static func _c(v: Vector3) -> Color: return Color(v.x, v.y, v.z)
static func _lum(v: Vector3) -> float: return v.dot(Vector3(0.2126, 0.7152, 0.0722))

## Between two times of _relight only the clouds and their shadows move on.
func _drift() -> void:
	sky_mat.set_shader_parameter("cloud_offset", _cloud_off); sky_mat.set_shader_parameter("cirrus_offset", _cirrus_off); sky_mat.set_shader_parameter("cloud_time", _cloud_t)
	var sh := _cloud_off + _slant; state.cloud_shadow.x = fposmod(sh.x, 26000.0); state.cloud_shadow.y = fposmod(sh.y, 26000.0); _place_decals()

func _relight() -> void:
	sun_dir = WorldAtmos.sun(hour); var moon_dir := WorldAtmos.moon(hour)
	var alt := rad_to_deg(asin(sun_dir.y)); var s := state; var st: float = s.stratus
	var turb := clampf(1.0 + 26000.0 / s.vis_m * 0.9, 1.0, 4.5) * 1.15
	night = clampf(smoothstep(3.0, -8.0, alt) + 0.18 * s.storm + 0.10 * smoothstep(4000.0, 900.0, s.vis_m), 0.0, 1.0)
	var g := _adapt(alt)
	# ---- sun and moon light at the ground
	var direct: float = (1.0 - 0.97 * smoothstep(0.58, 0.93, s.cover)) * (1.0 - 0.55 * s.high); direct *= exp(-1.2 * maxf(0.0, 9000.0 / s.vis_m - 0.4))
	var ts := WorldAtmos.transmittance(60.0, maxf(sun_dir.y, -0.015), turb); var tm := maxf(ts.x, maxf(ts.y, ts.z))
	var gs := minf(g, 1.7) * smoothstep(-0.9, 0.7, alt)
	var se := E_SUN * tm * gs; sun.visible = se * direct > 0.002
	if sun.visible: _aim(sun, sun_dir, ts / tm, se * direct)
	_soft = lerpf(0.35, 1.0, smoothstep(0.05, 0.6, direct)); sun.shadow_blur = lerpf(3.0, 1.0, direct)
	var phase := 0.5 - 0.5 * sun_dir.dot(moon_dir); var mup := smoothstep(-0.02, 0.22, moon_dir.y); var dark := smoothstep(-4.0, -9.0, alt)
	var me := 0.18 * phase * mup * dark; moon.visible = me * direct > 0.002 and not sun.visible
	if moon.visible: _aim(moon, moon_dir, Vector3(0.58, 0.75, 1.0), me * direct)
	# ---- what the sky looks like from here, in four directions
	var gain := E_SUN * PI * 1.12 * g; var sky_h := Vector3.ZERO; var az := Vector3(sun_dir.x, 0, sun_dir.z).normalized()
	for i in 4: sky_h += WorldAtmos.scatter((az.rotated(Vector3.UP, i * PI * 0.5) + Vector3(0, 0.035, 0)).normalized(), sun_dir, turb, 8) * 0.25
	var sky_z := (WorldAtmos.scatter(Vector3(az.x * -0.5, 0.86, az.z * -0.5).normalized(), sun_dir, turb, 8)) * gain; sky_h *= gain
	var mg := 0.42 * phase * mup * dark; var mz := WorldAtmos.scatter(Vector3(0.2, 0.9, -0.4).normalized(), moon_dir, turb, 6) * mg; var mh := WorldAtmos.scatter(Vector3(0.0, 0.05, -1.0).normalized(), moon_dir, turb, 6) * mg
	sky_z += mz; sky_h += mh
	var dusk := smoothstep(-0.5, -5.0, alt) * exp(-pow(maxf(0.0, -5.0 - alt) / 4.6, 2.0))      # blue hour: light scattered many times, which single scattering misses
	var air := Vector3(0.0026, 0.0036, 0.0058) * dark + Vector3(0.020, 0.034, 0.068) * dusk; sky_z += air; sky_h += air * 1.4
	var town := Vector3(1.0, 0.70, 0.46) * 0.020 * smoothstep(0.35, 1.0, night) * dark; var paper := se * maxf(sun_dir.y, 0.0)   # luminance of a white sheet on the ground
	# ---- clouds
	var tc := WorldAtmos.transmittance(s.base * 0.6 + 1400.0, sun_dir.y + 0.018, turb)      # the clouds see over the hill, their light is less red
	var cs := tc.lerp(Vector3.ONE * _lum(tc), 0.18) * E_SUN * minf(g, 2.1) * smoothstep(-3.0, 0.3, alt); var cdir := sun_dir
	if alt < -3.0 or not sun.visible and dark > 0.0: cdir = moon_dir; cs = Vector3(0.70, 0.82, 1.0) * me * 0.50
	cdir = Vector3(cdir.x, maxf(cdir.y, 0.035), cdir.z).normalized()
	var deck_l := paper * lerpf(0.30, 0.12, s.storm) + _lum(sky_z) * lerpf(0.85, 0.45, s.storm) + 0.011 * dark; var deck := Vector3(0.93, 0.98, 1.06) * deck_l + town * lerpf(0.55, 0.30, st)
	var bounce := Vector3(0.10, 0.12, 0.08) * paper; var amb_t := sky_z * 0.75 + sky_h * 0.45; var amb_b := sky_h * 0.42 + bounce + sky_z * 0.2 + town * 0.8
	amb_t = amb_t.lerp(deck * 1.35, st); amb_b = amb_b.lerp(deck * 0.92, st)
	# ---- haze
	var hz := sky_h.lerp(deck * lerpf(1.02, 1.12, smoothstep(4000.0, 900.0, s.vis_m)), clampf(st * 1.1, 0.0, 1.0)); hz = hz.lerp(Vector3.ONE * _lum(hz) * 1.02, 0.35 * smoothstep(20000.0, 3000.0, s.vis_m)); hz += town * lerpf(0.35, 0.12, st)
	hz += ts * se * 0.05 * smoothstep(9000.0, 1500.0, s.vis_m) * maxf(0.0, 1.0 - st * 0.7)
	haze_color = _c(hz); state.fog_top = lerpf(lerpf(520.0, 170.0, s.fogbank), 190.0, s.storm)      # clearer air under a thundercloud: the dark base shows above a pale horizon
	# light of the apron and the town caught by low cloud, drizzle and fog (world/murk.gdshaderinc)
	var lit := dark * lerpf(0.12, 1.0, (1.0 if Game.lighting.get("apron", true) else 0.0) * float(Game.lighting.get("power", {}).get("apron", 1.0))); var thick_air := smoothstep(16000.0, 3000.0, s.vis_m)
	var mk := Vector3(1.0, 0.90, 0.75) * lit * thick_air * lerpf(0.075, 0.13, smoothstep(3000.0, 700.0, s.vis_m)); murk = Vector4(mk.x, mk.y, mk.z, 3.0 / s.vis_m)
	RenderingServer.global_shader_parameter_set("g_murk", murk); hz += mk * 0.28; haze_color = _c(hz); var dg := Vector3(1.0, 0.80, 0.58) * 0.17 * lit * st
	var fl := flash * 0.9; var m := sky_mat
	m.set_shader_parameter("deck_glow", Vector4(dg.x, dg.y, dg.z, 4.5 * st))
	m.set_shader_parameter("sun_dir", sun_dir); m.set_shader_parameter("moon_dir", moon_dir); m.set_shader_parameter("sun_gain", gain if alt > -17.0 else 0.0); m.set_shader_parameter("moon_gain", mg if mg > 0.001 else 0.0)
	m.set_shader_parameter("sun_disc", ts * minf(26.0 * g, 60.0)); m.set_shader_parameter("cloud_sun", cs); m.set_shader_parameter("cloud_dir", cdir); m.set_shader_parameter("amb_top", amb_t); m.set_shader_parameter("amb_bottom", amb_b)
	m.set_shader_parameter("haze_color", hz); m.set_shader_parameter("ground_color", bounce * 0.8 + sky_h * 0.10 + deck * 0.08 * st + town * 0.3); m.set_shader_parameter("night_glow", air); m.set_shader_parameter("city_glow", town)
	m.set_shader_parameter("turbidity", turb); m.set_shader_parameter("cover", s.cover); m.set_shader_parameter("stratus", st); m.set_shader_parameter("cloud_base", s.base); m.set_shader_parameter("cloud_top", s.base + s.thick); m.set_shader_parameter("cloud_density", lerpf(1.7, lerpf(0.9, 1.5, s.storm), st)); m.set_shader_parameter("storm", s.storm)
	_haze_sides(hz, sky_h, az, turb, gain, clampf(1.0 - st * 1.3, 0.0, 1.0) * smoothstep(3000.0, 30000.0, s.vis_m))
	m.set_shader_parameter("cirrus", s.cirrus); m.set_shader_parameter("alto", s.alto); m.set_shader_parameter("fog_beta", 3.0 / s.vis_m); m.set_shader_parameter("fog_top", state.fog_top); m.set_shader_parameter("cloud_offset", _cloud_off); m.set_shader_parameter("cirrus_offset", _cirrus_off); m.set_shader_parameter("cloud_time", _cloud_t)
	m.set_shader_parameter("star_vis", smoothstep(-6.0, -13.0, alt) * smoothstep(3000.0, 20000.0, s.vis_m)); m.set_shader_parameter("celestial", WorldAtmos.celestial(hour)); m.set_shader_parameter("flash", Vector4(_flash_dir.x, _flash_dir.y, _flash_dir.z, fl))
	_signs(m, direct, ts)
	# ---- engine fog matches the sky's haze layer
	env.fog_density = 3.0 / s.vis_m; env.fog_light_color = _c(_srgb(haze_away)); env.fog_light_energy = 1.0 + fl * 0.5; env.fog_aerial_perspective = lerpf(0.85, 0.0, clampf(st * 1.3 + smoothstep(20000.0, 6000.0, s.vis_m), 0.0, 1.0)); env.fog_sun_scatter = 0.25 * direct
	env.ambient_light_energy = lerpf(1.25, 1.5, dark)      # by day the sky fills the shadows (asphalt 6 to 8 : 1), at night eyes that have got used to the dark still make out the field
	# a drop-shadow map of the cloud field for everything on the ground
	var cy := maxf(cdir.y, 0.10); _slant = Vector2(cdir.x, cdir.z) / cy * (s.base + 150.0); var k := 0.80 * (1.0 - smoothstep(0.55, 0.85, s.cover)) * smoothstep(0.04, 0.10, s.cover) * smoothstep(0.02, 0.12, cdir.y)
	var sh := _cloud_off + _slant; state.cloud_shadow = Vector4(fposmod(sh.x, 26000.0), fposmod(sh.y, 26000.0), s.cover, k); state.haze = hz; state.window_light = lerpf(lerpf(1.0, 0.30, smoothstep(21.0, 24.5, hour if hour > 12.0 else hour + 24.0) * smoothstep(7.5, 5.0, hour if hour <= 12.0 else 0.0)), 0.55, smoothstep(4.7, 6.2, hour) * (1.0 - smoothstep(11.0, 12.0, hour)))
	state.deck = deck; state.sun_col = ts * se * direct; state.day = 1.0 - night; state.sun_dir = sun_dir; state.amb = sky_h; state.fill = bounce * 1.6 + sky_h * 0.16 * (1.0 - night)
	_place_decals()
	relit.emit()

## Showers and the line of a cold front that are still miles away: a dark wall over the horizon, nearest first. And the bow when the sun shines into one.
func _signs(m: ShaderMaterial, direct: float, ts: Vector3) -> void:
	var w := PackedVector4Array(); var more := PackedVector4Array(); var bow := 0.0
	if Game.state != Game.State.MENU and Sim.weather != null and Sim.weather.has_method("cells"):
		var anti := Vector2(-sun_dir.x, -sun_dir.z).normalized(); var low := smoothstep(0.66, 0.50, sun_dir.y) * smoothstep(0.02, 0.07, sun_dir.y) * _lum(ts); var l := []
		for c in Sim.weather.cells():
			if c.kind == "wide": continue
			var p := Vector2(c.pos.x, c.pos.z); var d := p.length(); var r: float = c.radius_nm * Units.M_PER_NM; var dir := p / maxf(d, 1.0)
			bow = maxf(bow, low * direct * c.strength * smoothstep(0.75, 0.96, dir.dot(anti)) * smoothstep(r * 3.2, r * 1.6, d))
			var seen: float = c.strength * smoothstep(r * 0.75, r * 1.5, d) * exp(-0.6 * maxf(d - r, 0.0) / state.vis_m) * smoothstep(85000.0, 45000.0, d); var base: float = minf(state.base, 1500.0); var wide_ := clampf(atan(r / maxf(d, r)), 0.03, 0.8)
			if seen > 0.002: l.append([seen * wide_, Vector4(dir.x, dir.y, wide_, clampf(seen, 0.0, 1.0)), Vector4(base / maxf(d - r * 0.6, 2500.0), (base + (3200.0 if c.thunder else 1500.0)) / maxf(d - r * 0.6, 2500.0), fposmod(_cloud_t * 0.0006 + r * 0.00731, 1.0), 1.0 if state.snowfall > 0.05 or Sim.wx.temp_c < 0.0 else 0.0)])
		l.sort_custom(func(a, b): return a[0] > b[0]); var sixth: float = l[5][0] if l.size() > 5 else 0.0      # only five fit into the shader: one that makes room for a bigger one has faded before
		for x in l.slice(0, 5): x[1].w *= smoothstep(0.0, 0.03, x[0] - sixth); w.append(x[1]); more.append(x[2])
	while w.size() < 5: w.append(Vector4.ZERO); more.append(Vector4(0.1, 0.2, 0, 0))
	m.set_shader_parameter("walls", w); m.set_shader_parameter("wall_more", more); m.set_shader_parameter("veil", state.high); m.set_shader_parameter("bow", bow); state.bow = bow

static func _srgb(v: Vector3) -> Vector3: # Environment colours are given in sRGB
	var c := Color(v.x, v.y, v.z).linear_to_srgb(); return Vector3(c.r, c.g, c.b)

func _aim(l: DirectionalLight3D, d: Vector3, col: Vector3, e: float) -> void:
	l.basis = Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT); l.light_color = Color(col.x, col.y, col.z).linear_to_srgb(); l.light_energy = e

# ------------------------------------------------------------------ cloud shadows on other modules' geometry
func _place_decals() -> void:
	var cs: Vector4 = state.cloud_shadow; var on := cs.w > 0.03 and night < 0.9 and Settings.quality() >= 1
	if on and absf(_decal_cover - state.cover) > 0.04: _decal_cover = state.cover; var t := _shadow_texture(state.cover); for d in _decals: d.texture_albedo = t
	for i in 4:
		var d := _decals[i]; var c := Vector2(13000.0 - cs.x + (i % 2) * 26000.0, 13000.0 - cs.y + (i / 2) * 26000.0)
		d.position = Vector3(c.x, 0.0, c.y); d.visible = on and absf(c.x) < 15400.0 and absf(c.y) < 15400.0; d.modulate = Color(1, 1, 1, 1); d.albedo_mix = cs.w * 0.72

var _shadow_src := PackedByteArray()       ## the cloud map once, small and unpacked: rebuilding the decal must not cost a frame
func _shadow_texture(cover: float) -> Texture2D:
	const N := 128
	if _shadow_src.is_empty():
		var img: Image = load("res://assets/world/cumulus.png").get_image()
		if img == null: return null
		img = img.duplicate()
		if img.is_compressed(): img.decompress()
		img.clear_mipmaps(); img.convert(Image.FORMAT_RGBA8); img.resize(N, N, Image.INTERPOLATE_BILINEAR); var d := img.get_data(); _shadow_src = d
	var b := PackedByteArray(); b.resize(N * N * 4)            # black, alpha = shade
	for i in N * N:
		var k := i * 4; var up := maxf(_shadow_src[k] * 1900.0 * smoothstep(0.0, 0.16, cover * 1.95 - _shadow_src[k + 1] / 255.0), _shadow_src[k + 2] * 700.0 * smoothstep(0.0, 0.16, cover * 1.95 - _shadow_src[k + 3] / 255.0)) / 255.0
		b[k + 3] = int(255.0 * smoothstep(25.0, 330.0, up))
	var out := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, b); out.generate_mipmaps(); return ImageTexture.create_from_image(out)

# ------------------------------------------------------------------ lightning
func _on_thunder(pos: Variant) -> void:
	var p: Vector3 = pos if pos is Vector3 else Vector3(randf_range(-9000, 9000), 0, randf_range(-14000, -2000))
	_flash_dir = (Vector3(p.x, maxf(state.base, 400.0), p.z)).normalized(); fx.strike(p, state.base)
	var close := clampf(6000.0 / maxf(Vector2(p.x, p.z).length(), 1500.0), 0.35, 1.6)
	_flashes = [[0.0, close], [0.07, close * 0.25], [0.12, close * 0.9], [0.24, close * 0.45], [0.38, close * 0.15]]

func _run_flashes(delta: float) -> void:
	# distant sheet lightning inside a storm, silent
	if state.storm > 0.8 and _flashes.is_empty() and delta > 0.0:
		_flicker_in -= delta
		if _flicker_in <= 0.0: _flicker_in = randf_range(5.0, 16.0); _flash_dir = Vector3(randf_range(-1, 1), 0.25, randf_range(-1, 1)).normalized(); _flashes = [[0.0, 0.16], [0.09, 0.05], [0.15, 0.12]]
	for f in _flashes: f[0] -= delta
	while not _flashes.is_empty() and _flashes[0][0] <= 0.0: flash = maxf(flash, _flashes[0][1]); _flashes.pop_front()
	flash *= exp(-delta * 11.0)
	if flash < 0.004: flash = 0.0
	fx.flash_light(flash, _flash_dir)
