extends Node3D
## Everything man-made on the airport ground except the control tower: pavement, paint, lights, signs, buildings, parked equipment.
## Reads Airport, Game.lighting, Sim.wx, Sim.rwy_config and Sim.aircraft; writes the shader global g_light_level.

var layout: AfLayout
var lights: AfLights
var signs: AfSigns
var buildings: AfBuildings
var ramp: AfRamp
var landside: AfLandside
var plants: AfPlants
var _tick := 0.0
var _flood := -1.0
var _signs_now := Vector2(-1, -1)
var _reach := 0.0

func _ready() -> void:
	var t := Time.get_ticks_msec()
	layout = AfLayout.new()
	var roads := AfLandside.roads()
	add_child(AfPavement.new(layout, roads, AfLandside.paving()).root)
	var mk := AfMarkings.new(layout, roads); AfLandside.paint(mk.ln)
	var mat := ShaderMaterial.new(); mat.shader = load("res://airfield/lines.gdshader"); mat.render_priority = -20
	mat.set_shader_parameter("glyphs", load("res://assets/airfield/glyphs.png")); mat.set_shader_parameter("noise", load("res://assets/airfield/noise.png"))
	add_child(mk.ln.build(mat, "Markings"))
	signs = AfSigns.new()
	signs.airfield(layout)
	add_child(AfTerminal.new(signs).root)
	add_child(AfTowerOut.new().root)
	lights = AfLights.new(layout)
	buildings = AfBuildings.new(signs, lights); add_child(buildings.root)
	ramp = AfRamp.new(signs, lights); add_child(ramp)
	landside = AfLandside.new(lights); add_child(landside.root)
	add_child(AfNorth.new(signs, lights).root)
	plants = AfPlants.new(); plants.name = "Plants"; add_child(plants); plants.airport(layout, roads, AfLandside.paving())
	add_child(AfWind.new(layout, lights).root); add_child(AfKit.shades())
	lights.build(); add_child(lights)
	signs.build(self)
	Bus.lighting_changed.connect(func(_s): _update_lighting())
	Bus.weather_changed.connect(func(_w): _update_lighting())
	Bus.runway_config_changed.connect(func(_c): _update_lighting())
	Bus.settings_changed.connect(_apply_quality)
	_update_lighting(); lights.snap(); _apply_quality()
	if OS.get_cmdline_user_args().has("--count"): _census(self)
	print("airfield built in ", Time.get_ticks_msec() - t, " ms; paint tris ", mk.ln.count(), " lamps ", lights.mm.instance_count)

func _process(dt: float) -> void:
	_tick -= dt
	if _tick <= 0.0: _tick = 0.5; _update_lighting(); _update_stop_bars(); _shade_reach(); _light_signs()
	lights.step(dt); ramp.step(dt)
	if absf(_flood - lights.level[AfLights.APRON]) > 0.002: _flood = lights.level[AfLights.APRON]; buildings.set_floods(_flood, Settings.quality())
	buildings.dish.rotate_y(-dt * TAU / 4.8); buildings.shade_floods()

## Signs shine while the lamps of the taxiways do (switch and electricity), and by day too when it is foggy. The light under the street lamps: at night and in thick fog, otherwise it is not drawn at all.
func _light_signs() -> void:
	var fog := Sim.wx.vis_sm < 3.0; var now := Vector2(1.0 if float(lights.mat.get_shader_parameter("level")[AfLights.TWY_EDGE]) > 0.01 else 0.0, 1.0 if fog else 0.0)
	if now != _signs_now: _signs_now = now; for m in signs.mats: m.set_shader_parameter("power", now.x); m.set_shader_parameter("fog_day", now.y)
	var thick := 1.0 if Sim.wx.vis_sm < 1.5 else 0.0
	if landside.pools_node != null: landside.pools_node.visible = thick > 0.0 or night_now() > 0.35; landside.pools_node.multimesh.mesh.material.set_shader_parameter("fog_day", thick)

## What only throws a shadow is left out where the sun's shadow no longer reaches.
func _shade_reach() -> void:
	var r: float = Game.world.reach if is_instance_valid(Game.world) and "reach" in Game.world else 1800.0
	if r == _reach: return
	_reach = r
	for n: GeometryInstance3D in find_children("Shade*", "GeometryInstance3D", true, false): n.visibility_range_end = r + n.get_aabb().size.length() * 0.5 + 150.0

static func night_now() -> float:
	if is_instance_valid(Game.world) and "night" in Game.world: return Game.world.night
	return Almanac.dark(Sim.day_no, Sim.hour)

## Brightness step (0..5) a tower would choose for the light and visibility.
static func auto_step(night: float, vis_sm: float, ceiling_ft: float) -> int:
	if vis_sm < 1.0: return 5
	if vis_sm < 3.0 or ceiling_ft < 1000.0: return 4
	if night > 0.45: return 3
	if night > 0.12 or vis_sm < 5.0: return 3
	return 0

func _apply_quality() -> void:
	var q := Settings.quality(); _flood = -1.0
	landside.set_quality(q); ramp.set_quality(q); plants.set_quality(q)

func _update_lighting() -> void:
	var L: Dictionary = Game.lighting; var night := night_now(); var wx: WeatherState = Sim.wx
	var a := auto_step(night, wx.vis_sm, wx.ceiling_ft); var auto: bool = L.get("auto", true)
	var west: bool = Sim.rwy_config.get("flow", "WEST") == "WEST"
	var t := lights.target; var S := AfLights.STEP
	var pairs := ["09R/27L", "09L/27R"]; var shut := Firm.shut_pairs()      # a runway the company has not opened yet has no lamps
	for i in 2: t[AfLights.RWY_S + i] = 0.0 if pairs[i] in shut else S[clampi(a if auto else L.rwy[pairs[i]], 0, 5)]
	for i in 4:
		var id: String = AfLights.ENDS[i]; var p: String = Airport.RWY[id].pair
		var active := (id.begins_with("27")) == west and not p in shut
		var als: float = S[clampi(a if auto else L.als[p], 0, 5)] if active else 0.0
		t[AfLights.ALS_27L + i] = als
		t[AfLights.SEQ_27L + i] = als if L.get("rabbit", true) else 0.0
		t[AfLights.PAPI_27L + i] = S[clampi((4 if night < 0.4 else 3) if auto else L.papi[p], 0, 5)] if active else 0.0
	var tw: float = S[clampi((0 if a == 0 else clampi(a - 1, 2, 4)) if auto else L.twy, 0, 5)]
	t[AfLights.TWY_EDGE] = tw; t[AfLights.TWY_CL] = tw
	t[AfLights.STOPBAR] = maxf(S[3], S[a]) if L.get("stopbars", true) else 0.0
	t[AfLights.GUARD] = S[3] if not auto or night < 0.3 else S[2]
	var dark := maxf(smoothstep(0.25, 0.55, night), 1.0 if wx.vis_sm < 1.5 else 0.0)
	t[AfLights.APRON] = dark if L.get("apron", true) else 0.0
	t[AfLights.BEACON] = 1.0 if L.get("beacon", true) and (night > 0.3 or not wx.is_vmc()) else 0.0
	t[AfLights.OBSTRUCTION] = dark; t[AfLights.LANDSIDE] = dark
	RenderingServer.global_shader_parameter_set("g_light_level", maxf(t[AfLights.RWY_S], t[AfLights.RWY_N]))

## A stop bar goes out when an aircraft at that holding position has been cleared onto or across the runway and starts to move.
func _update_stop_bars() -> void:
	for id in lights.stop_bars:
		var p: Vector3 = Airport.nodes[id].p; var on := true
		for ac in Sim.aircraft:
			if not ac.on_ground or Units.dist_h(ac.pos, p) > 75.0: continue
			var tag = ac.tags.get("cross_ok", false)
			if ac.luaw or ac.cleared_takeoff or tag or (ac.gs > 3.0 and not ac.holding and Units.dist_h(ac.pos, p) < 45.0): on = false; break
		lights.set_stop_bar(id, on)

func _census(n: Node) -> void:
	for c in n.get_children():
		var m: Mesh = null; var k := 1
		if c is MeshInstance3D: m = c.mesh
		elif c is MultiMeshInstance3D: m = c.multimesh.mesh; k = c.multimesh.instance_count
		if m:
			var t := 0
			t = m.get_faces().size() / 3
			print("%-16s %7d tris x %5d = %8d  shadow %d" % [c.name, t, k, t * k, c.cast_shadow])
		_census(c)
