extends RefCounted
## All screens of a station with real traffic and nothing else of the game: quick to run. Finds words that overlap or are cut in several states.
##   --out=/dir (pictures)  --states=calm,rush,picked,emergency,storm,fault  --pos=twr  --only=asde_twr  --help_level=trainee|controller|expert  --scale=2 (twice as sharp, to show around)  --mock (standing traffic, for a quick look)
## mixed = both runways for landing and takeoff; blind = no radar, no flight data and fog. storm = bad weather and the southern runway closed; fault = no electricity from outside and a broken main radio.
const Audit := preload("res://tests/panels_audit_test.gd")
const STATES := {"calm": 240.0, "rush": 1900.0, "picked": 1950.0, "emergency": 2000.0, "storm": 1500.0, "fault": 1500.0, "mixed": 1700.0, "blind": 1500.0}      ## seconds into the shift; the last four are shifts of their own
## The bar in its three parts, the radio panel, and the four screens, as they stand on the desk from left to right.
const IDS := {"twr": ["bar_twr_l", "bar_twr", "bar_twr_r", "voice_twr", "strips_twr", "asde_twr", "radar_twr", "command_twr"], "gnd": ["bar_gnd_l", "bar_gnd", "bar_gnd_r", "voice_gnd", "strips_gnd", "asde_gnd", "gates_gnd", "command_gnd"], "app": ["bar_app_l", "bar_app", "bar_app_r", "voice_app", "strips_app", "radar_app", "order_app", "command_app"], "del": ["bar_del_l", "bar_del", "bar_del_r", "voice_del", "strips_del", "delivery", "departures_del", "command_del"]}
const WX := {"storm": "storm", "fault": "rain", "mixed": "fair", "blind": "fog"}
const MOCK := "res://core/mock_traffic.gd"
var tree: SceneTree; var _field: AirportSystems; var fails := []; var au := Audit.new()

## Stands in for a screen of the tower: the audit asks for its size and what is on it.
class Glass extends PanelScreen:
	func _process(_d: float) -> void: pass

func _begin(weather: String, hour: float) -> void:
	Game.building = Building.new()
	if AirportSystems.it == null or not is_instance_valid(AirportSystems.it): _field = AirportSystems.new(); tree.root.add_child(_field)      # lamps, beams, gates, ice trucks: the screens show them
	Game.start_shift({"seed": 21, "hour": hour, "weather": weather, "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	au.tree = tree; UiKit.spy = au._heard; var out: String = a.get("out", ""); var p: String = a.get("pos", "twr")
	var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain)
	var ids: Array = IDS[p]
	if a.has("only"): ids = a.only.split(",")
	if a.has("help_level"): Settings.set_v("game/help", a.help_level, false)
	var big := int(a.get("scale", "1")); var t := 0.0; var desk := StringName(p.to_upper())
	_begin("fair", 17.0)
	if a.has("mock"): Sim.time = 900.0; load(MOCK).populate()
	for st in a.get("states", ",".join(STATES.keys())).split(","):
		if st in WX: _begin(WX[st], 16.0); t = 0.0
		if st == "mixed": Sim.set_runway_config({"flow": "WEST", "arr": ["27R", "27L"], "dep": ["27R", "27L"]})
		var open := []; var until: float = STATES[st]; Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}; Bus.staffing_changed.emit()
		while t < until - 60.0 and not a.has("mock"): Sim.step(0.1); Radio._process(0.1); t += 0.1
		Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit(); Game.set_active_position(desk)
		while t < until and not a.has("mock"): Sim.step(0.1); Radio._process(0.1); t += 0.1
		if st == "emergency":
			for k in ["gear", "engine", "medical", "fuel"]: if Sim.events.trigger(k): print("emergency: ", k, " ", Sim.events.current.ac.callsign); break
			load("res://tests/station_console_test.gd").trouble_called(Sim.events.current.ac, func(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)); t = Sim.time
		if st == "storm": PanelCommon.set_closed("09R/27L", true, "lightning damage"); for i in 300: Sim.step(0.1); Radio._process(0.1); t += 0.1
		if st == "blind":
			for k in ["radar_a", "radar_b", "surface", "flight_a", "flight_b"]: Game.building.break_part(k)
			for i in 900: Game.building.step(0.1); Sim.step(0.1); Radio._process(0.1); t += 0.1
		if st == "fault":
			Game.building.break_part("radio_main"); Game.building.fail_mains()
			for i in 40: Game.building.step(0.1)
		if st == "picked":
			var pick: Aircraft = null
			for n in 40: # until somebody calls this desk
				for x: Aircraft in Sim.aircraft: if x.request != &"" and x.controller == desk and (pick == null or x.phase == Aircraft.Phase.HOLD_SHORT): pick = x
				if pick != null or a.has("mock"): break
				for i in 100: Sim.step(0.1); Radio._process(0.1); t += 0.1
			Game.select(pick)
		else: Game.select(null)
		for id in ids:
			var v := SubViewport.new(); v.size = PanelRegistry.P[id].res * big; if big > 1: v.size_2d_override = PanelRegistry.P[id].res; v.size_2d_override_stretch = true
			v.disable_3d = true; v.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c)
			var g := Glass.new(); g.id = id; g.res = PanelRegistry.P[id].res; g.size_m = PanelRegistry.P[id].size; g.content = c; open.append([id, v, c, g])
		for i in 12: await tree.process_frame; for k in (0 if a.has("mock") else 5): Sim.step(0.1); Radio._process(0.1); t += 0.1
		for i in 40: await tree.process_frame
		for o in open: au._redraw(o[2])
		for i in 2: await tree.process_frame
		for o in open: au._check(st, o[0], o[3])
		if out != "" and DisplayServer.get_name() != "headless":
			for o in open: o[1].render_target_update_mode = SubViewport.UPDATE_ALWAYS
			for i in 3: await tree.process_frame
			await RenderingServer.frame_post_draw
			for o in open: o[1].get_texture().get_image().save_png("%s/%s_%s.png" % [out, o[0], st])
		for o in open: o[1].queue_free(); o[3].free()
		await tree.process_frame
	if a.has("help_level"): Settings.set_v("game/help", "trainee", false)
	UiKit.spy = Callable(); brain.queue_free(); if _field: _field.queue_free()
	Game.select(null); await tree.process_frame
	return fails + au.fails
