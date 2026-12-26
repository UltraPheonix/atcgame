extends "res://tests/command_touch_test.gd"
## Pictures of the command screens in many states, for looking at (needs a display; skipped when headless).
##   --out=/dir --only=land,pickers,desks,idle,flow --level=trainee|controller|expert
var out := ""

func snap(p: StringName, n: String) -> void:
	var s: PanelScreen = screens[p]
	brain._process(1.0); s.content.refresh(); s.content._fade = 1.0; s.content.work.modulate.a = 1.0; await wait(2)
	s.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE; await wait(2); await RenderingServer.frame_post_draw
	s.viewport.get_texture().get_image().save_png("%s/%s.png" % [out, n]); print("  ", n)

func want(n: String) -> bool: var l := arg("only", ""); return l == "" or n in l.split(",")

func run() -> Array:
	if DisplayServer.get_name() == "headless": print("skipped, no display"); return []
	out = arg("out", "/tmp"); var was: String = Settings.data["game/help"]; Settings.data["game/help"] = arg("level", "trainee"); Settings.data["game/readback_errors"] = false
	shift(); await open_desks([&"DEL", &"GND", &"TWR", &"APP"]); Bus.settings_changed.emit()
	Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "AI", &"APP": "AI"}
	for i in 700: Sim.step(0.1)
	Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit()
	for i in 900: Sim.step(0.1); if i % 50 == 0: _help_out()
	await wait(3)
	if want("idle"): Game.select(null); await wait(2); await snap(&"TWR", "idle_twr"); await snap(&"GND", "idle_gnd")
	if want("desks"):
		for q in [[&"DEL", "CLEARANCE"], [&"GND", "TAXI"], [&"APP", "HEADING"], [&"GND", "PUSHBACK"], [&"APP", "APPROACH"], [&"TWR", "TAKEOFF"]]:
			var a := await _who(q[0], q[1])
			if a == null: print("  nobody for ", q); continue
			Game.select(null); Game.select(a); await wait(2)
			if q[1] in ["CLEARANCE", "HEADING", "TAKEOFF"]: await snap(q[0], "list_%s" % String(q[0]).to_lower())
			await tap(q[0], "work", "say_" + q[1]); await snap(q[0], "said_%s" % q[1].to_lower())
			if q[1] == "TAXI": brain.open_blank("TAXI", "route"); await snap(q[0], "pick_route"); await tap(&"GND", "work", "twy_K"); await snap(q[0], "pick_route2")
			if q[1] == "CLEARANCE": brain.open_blank("CLEARANCE", "squawk"); await snap(q[0], "pick_code"); brain.overview(); await snap(q[0], "form_clearance")
			if q[1] == "HEADING": brain.open_blank("HEADING", "hdg"); await snap(q[0], "pick_heading"); brain.close_editor(); await tap(q[0], "work", "say_ALTITUDE"); brain.open_blank("ALTITUDE", "ft"); await snap(q[0], "pick_altitude")
	if want("pickers") or want("land"):
		var a := await _who(&"TWR", "LAND")
		if a != null:
			Game.select(null); Game.select(a); await wait(2); await snap(&"TWR", "list_land"); await tap(&"TWR", "work", "say_LAND"); await snap(&"TWR", "said_land")
			for k in ["sequence", "approach", "runway", "wind", "traffic", "exit", "altimeter"]: if not brain.slot(brain.cmd_of("LAND"), k).is_empty(): brain.open_blank("LAND", k); await snap(&"TWR", "pick_" + k)
			brain.open_blank("LAND", "sequence"); brain.set_value("sequence", 2); brain.open_blank("LAND", "follow"); await snap(&"TWR", "pick_follow")
			brain.set_value("sequence", 1); await tap(&"TWR", "foot", "more"); await tap(&"TWR", "work", "say_TRAFFIC")
			if not brain.cmd_of("TRAFFIC").is_empty(): for k in ["clock", "nm"]: brain.open_blank("TRAFFIC", k); await snap(&"TWR", "pick_" + k)
			brain.remove("TRAFFIC"); await tap(&"TWR", "foot", "transmit")
			for i in 200: Sim.step(0.1); if brain.can_correct(): break
			await snap(&"TWR", "after_land")
	if want("flow"):
		var a := await _who(&"TWR", "LAND")
		if a != null:
			Settings.data["game/help"] = "expert"; Bus.settings_changed.emit(); Game.select(null); Game.select(a); await wait(2); await tap(&"TWR", "work", "say_LAND"); await snap(&"TWR", "expert_land"); await tap(&"TWR", "foot", "transmit")
			for i in 400: Sim.step(0.1); if not Radio.pending_question(a).is_empty() and not Radio.in_conversation(a): break
			await snap(&"TWR", "asked")
			brain.pick("SAY_AGAIN"); brain.flash("Not possible for %s right now" % a.callsign); await snap(&"TWR", "hint")
	Settings.data["game/help"] = was; await close_desks()
	return []

func _who(p: StringName, t: String) -> Aircraft:
	for i in 6000:
		for a: Aircraft in Sim.aircraft:
			if a.controller != p or Radio.in_conversation(a): continue
			for d in Sim.available_commands(a, p): if d.t == t and d.enabled and (d.primary or t in ["HEADING"]) and (t != "LAND" or PanelCommon.final_nm(a) > 5.0): return a
		Sim.step(0.1); if i % 40 == 0: _help_out()
	return null

## Keeps traffic moving, but leaves the callers of the moment on the screen.
func _help_out() -> void:
	for a: Aircraft in Sim.aircraft.duplicate():
		if not Game.is_player(a.controller) or Radio.in_conversation(a) or a.request != &"" and Sim.time - a.request_time < 45.0: continue
		for d in Sim.available_commands(a, a.controller): if d.enabled and d.primary: Radio.transmit(a.controller, a, [d.cmd]); break
