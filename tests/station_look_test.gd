extends RefCounted
## The five screens of a station with real traffic and nothing else of the game: quick to run. Finds words that overlap or are cut in several states.
##   --out=/dir (pictures)  --states=calm,rush,picked,emergency  --pos=twr  --only=asde_twr  --mock (standing traffic, for a quick look)
const Audit := preload("res://tests/panels_audit_test.gd")
const STATES := {"calm": 240.0, "rush": 1900.0, "picked": 1950.0, "emergency": 2000.0}      ## seconds into one shift
const MOCK := "res://core/mock_traffic.gd"
var tree: SceneTree; var fails := []; var au := Audit.new()

## Stands in for a screen of the tower: the audit asks for its size and what is on it.
class Glass extends PanelScreen:
	func _process(_d: float) -> void: pass

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	au.tree = tree; UiKit.spy = au._heard; var out: String = a.get("out", ""); var p: String = a.get("pos", "twr")
	var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain)
	var ids: Array = {"twr": ["bar_twr", "strips_twr", "asde_twr", "radar_twr", "command_twr"], "gnd": ["bar_gnd", "strips_gnd", "asde_gnd", "command_gnd"], "app": ["bar_app", "strips_app", "radar_app", "command_app"], "del": ["bar_del", "strips_del", "command_del"]}[p]
	if a.has("only"): ids = a.only.split(",")
	Game.building = Building.new(); var t := 0.0; var desk := StringName(p.to_upper())
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}); Sim.running = false
	if a.has("mock"): Sim.time = 900.0; load(MOCK).populate()
	for st in a.get("states", ",".join(STATES.keys())).split(","):
		var open := []; var until: float = STATES[st]; Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}; Bus.staffing_changed.emit()
		while t < until - 60.0 and not a.has("mock"): Sim.step(0.1); Radio._process(0.1); t += 0.1
		Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit(); Game.set_active_position(desk)
		while t < until and not a.has("mock"): Sim.step(0.1); Radio._process(0.1); t += 0.1
		if st == "emergency":
			for k in ["gear", "engine", "medical", "fuel"]: if Sim.events.trigger(k): print("emergency: ", k, " ", Sim.events.current.ac.callsign); break
			for i in 500: Sim.step(0.1); Radio._process(0.1); t += 0.1
		if st == "picked":
			var pick: Aircraft = null
			for x: Aircraft in Sim.aircraft: if x.request != &"" and x.controller == desk and (pick == null or x.phase == Aircraft.Phase.HOLD_SHORT): pick = x
			Game.select(pick)
		else: Game.select(null)
		for id in ids:
			var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; v.msaa_2d = Viewport.MSAA_4X; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c)
			var g := Glass.new(); g.id = id; g.res = v.size; g.size_m = PanelRegistry.P[id].size; g.content = c; open.append([id, v, c, g])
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
	UiKit.spy = Callable(); brain.queue_free(); Game.select(null); await tree.process_frame
	return fails + au.fails
