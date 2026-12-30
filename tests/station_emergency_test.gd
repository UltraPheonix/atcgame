extends RefCounted
## A plane in trouble is seen at once at every desk, whoever talks to it: in the bar, in the list of planes, on the radars and on the radio screen, in red and with the reason.
var tree: SceneTree; var fails := []; var said := []; var n_ok := 0
const SCREENS := {&"DEL": ["bar_del_r", "strips_del", "command_del"], &"GND": ["bar_gnd_r", "strips_gnd", "asde_gnd", "command_gnd"], &"TWR": ["bar_twr_r", "strips_twr", "asde_twr", "radar_twr", "command_twr"], &"APP": ["bar_app_r", "strips_app", "radar_app", "command_app"]}

func _again(n: Node) -> void:
	if n is CanvasItem: n.queue_redraw()
	for c in n.get_children(): _again(c)
func _spy(_ci: Variant, _at: Variant, _w: Variant, _fs: Variant, s: Variant, _full: Variant) -> void: said.append(str(s))
func _step(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); UiKit.spy = _spy
	Game.building = Building.new()
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "fair", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	_step(1500.0); Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit(); _step(60.0); Game.select(null)
	var open := {}
	for p: StringName in SCREENS:
		for id: String in SCREENS[p]:
			var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); open[id] = [v, c]
	for with: StringName in [&"DEL", &"GND", &"TWR", &"APP"]:
		var a: Aircraft = null
		for x in Sim.aircraft: if a == null and x.controller == with and not x.phase in [Aircraft.Phase.CRASHED, Aircraft.Phase.ARRIVED]: a = x
		if a == null: fails.append("nobody talks to %s" % with); continue
		a.emergency = "engine"; var words := PanelCommon.trouble(a).to_lower()
		for i in 90: await tree.process_frame # a second and a half: at once
		for p: StringName in SCREENS:
			Game.set_active_position(p)
			for id: String in SCREENS[p]:
				if id.begins_with("asde") and not a.on_ground and a.pos.y > 400.0 and false: continue
				said.clear(); _again(open[id][1])
				for i in 2: await tree.process_frame
				var hit := said.any(func(t): return t.contains(a.callsign)); var why := said.any(func(t): return t.to_lower().contains(words)); var both: String = " | ".join(said.filter(func(t): return t.contains(a.callsign)))
				if hit and why: n_ok += 1
				else: fails.append("%s with %s in trouble at %s: %s" % [id, a.callsign, with, "the plane is there, the reason is not (%s)" % both if hit else "nothing"])
		a.emergency = ""
		for i in 40: await tree.process_frame
	for id in open: open[id][0].queue_free()
	UiKit.spy = Callable(); brain.queue_free(); Game.select(null); await tree.process_frame; print("seen: ", n_ok); return fails
