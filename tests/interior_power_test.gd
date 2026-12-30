extends RefCounted
## The systems desk and the ramp desk: generator 2, shedding, the solar roof, the batteries, and the four screens under a real finger.
## With --out=dir (and a window) it also saves a picture of every screen in several situations.
const IDS := ["sys_power", "sys_net", "ramp_map", "ramp_list"]
var f := []
var tree: SceneTree
var scr := {}                            ## id -> [SubViewport, Control]

func ok(c: bool, t: String) -> void: if not c: f.append(t)

func open(id: String) -> void:
	var d: Dictionary = PanelRegistry.P[id]; var v := SubViewport.new(); v.size = d.res; v.disable_3d = true; v.gui_disable_input = false; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c: Control = load(d.script).new(); c.setup(d.ctx); c.size = d.res; v.add_child(c); tree.root.add_child(v); scr[id] = [v, c]

func frames(n := 2) -> void: for i in n: await tree.process_frame

## A finger on the glass: move, press, release.
func tap(id: String, p: Vector2) -> void:
	var v: SubViewport = scr[id][0]
	var m := InputEventMouseMotion.new(); m.position = p; m.global_position = p; v.push_input(m, true)
	for down in [true, false]: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = p; e.global_position = p; v.push_input(e, true)
	scr[id][1].queue_redraw(); await frames(2)

func shot(id: String, name_: String, out: String) -> void:
	if out == "": return
	scr[id][1].tick(1.0); scr[id][1].queue_redraw(); await frames(3); await RenderingServer.frame_post_draw; (scr[id][0] as SubViewport).get_texture().get_image().save_png(out + "/" + name_ + ".png")

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var out := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--out="): out = a.substr(6)
	_logic()
	Game.building = null; Game.field = null
	for id in IDS: open(id)
	await frames(3)                      # nothing there yet: must not fall over
	for id in IDS: await tap(id, Vector2(700, 400))
	Game.start_shift({"seed": 5, "hour": 15.2, "traffic": 0.9}); Sim.running = false
	var box := [Building.new()]; Game.building = box[0]; Game.field = AirportField.new(4, Airport.stands.keys())
	var go := func(s: float):
		for i in int(s * 10.0): Sim.step(0.1); box[0].hour = Sim.hour; box[0].cover = 0.25; box[0].step(0.1); if i % 10 == 0: Game.field.step(1.0)
	go.call(60.0); await frames(3)
	await _shots_normal(out); await _touch(go); await _shots_trouble(out, go)
	Game.building = null; Game.field = null; await frames(2)
	for id in scr: scr[id][0].queue_free()
	return f

func _logic() -> void:
	var b := Building.new(); var run_ := func(s: float): for i in int(s * 10.0): b.step(0.1)
	b.set_gen2_mode("AUTO"); b.break_part("gen_start"); b.fail_mains(); run_.call(30.0)
	ok(b.source() == "gen2" and b.board.ESS and not b.board.MAIN, "generator 2 does not take over: %s" % b.source()); ok(not (Building.turning(b.gen) and Building.turning(b.gen2)), "two generators at once")
	ok(b.gen2_kw() <= Building.GEN2_LIMIT, "generator 2 is overloaded: %.0f kW" % b.gen2_kw())
	b.hour = 23.0; run_.call(20.0); ok(not b.shed.is_empty() and b.live("lights_n") and b.live("radio_main") and b.live("ups_in"), "at night it should drop some lights, never a runway: %s" % b.shed); ok(b.gen2_kw() <= Building.GEN2_LIMIT + 0.5, "still overloaded: %.1f" % b.gen2_kw())
	b.restore_mains(); run_.call(5.0); ok(b.shed.is_empty() and b.source() == "mains" and b.live("lights_twy"), "circuits do not come back"); run_.call(80.0); ok(b.gen2 == Building.Gen.OFF, "generator 2 runs on")
	b.hour = 12.0; b.cover = 0.0; run_.call(30.0); var noon := b.solar_kw; var fed := b.mains_kw(); b.cover = 1.0; run_.call(30.0); ok(noon > 14.0 and b.solar_kw < noon * 0.4, "clouds do not matter: %.1f and %.1f" % [noon, b.solar_kw]); ok(b.mains_kw() > fed + 5.0, "the roof saves nothing"); b.hour = 1.0; run_.call(30.0); ok(b.solar_kw < 0.05, "sun at night")
	var m := b.ups_minutes(); ok(m > 24.0 and m < 40.0, "batteries last %.0f minutes" % m); b.set_ups2(false); ok(b.ups_minutes() < m * 0.8, "the second cabinet adds nothing"); b.set_ups2(true); ok(absf(b.ups_minutes() - m) < 1.0, "the second cabinet lost its charge")
	ok(b.history.size() > 10 and b.history.size() <= Building.HISTORY_N, "history has %d samples" % b.history.size())
	for id in ["ramp_map", "ramp_list", "flow", "sys_power", "sys_net", "table", "wall_rwy", "big_air", "boss_camera"]: ok(b.screen(id).state == "ok", id + " should work")
	b.set_breaker("desk_ramp", false); ok(b.screen("ramp_map").state == "dark" and b.screen("flow").state == "ok", "the ramp breaker"); b.set_breaker("desk_ramp", true)
	b.set_server("display", false); ok(b.screen("table").state == "no_signal" and b.screen("sys_power").state == "ok" and b.screen("radar_twr").state == "ok", "the display server"); b.set_server("display", true)
	b.set_server("camera", false); ok(b.screen("boss_camera").state == "no_signal" and b.screen("wall_wind").state != "dark", "the camera server")

func _shots_normal(out: String) -> void:
	for id in IDS: await shot(id, id, out)

## Finds a button by its words and touches it
func press(id: String, text: String) -> void:
	scr[id][1].queue_redraw(); await frames(2); var p: Vector2 = scr[id][1].touch.find(text); ok(p.x >= 0.0, "%s has no \"%s\" to touch" % [id, text])
	if p.x >= 0.0: await tap(id, p)
func looks() -> void: for id in IDS: scr[id][1].tick(0.5); scr[id][1].queue_redraw()

func _touch(go: Callable) -> void:
	var b: Building = Game.building; var fl: AirportField = Game.field
	# electricity: a harmless circuit at once, a dangerous one only the second time
	await press("sys_power", "lift"); ok(b.breakers.lift == "off", "the lift breaker"); await press("sys_power", "lift"); ok(b.breakers.lift == "on", "the lift comes back")
	await press("sys_power", "desk_twr"); ok(b.breakers.desk_twr == "on" and scr.sys_power[1].armed == "desk_twr", "the Tower desk went dark without a question"); await press("sys_power", "desk_twr"); ok(b.breakers.desk_twr == "off", "the second touch"); await press("sys_power", "desk_twr"); ok(b.breakers.desk_twr == "on", "the Tower desk again")
	await press("sys_power", "Battery 2"); ok(not b.ups2_on, "battery 2"); await press("sys_power", "Battery 2")
	# computers: the same refusals as the console
	await press("sys_net", "surface"); await press("sys_net", "Restart"); ok(b.running("surface"), "the only ground radar computer restarted without a question"); await press("sys_net", "Restart"); ok(not b.running("surface"), "restart"); go.call(25.0); ok(b.running("surface"), "ground radar is back")
	await press("sys_net", "radar_a"); await press("sys_net", "Change over"); ok(b.server_for("radar") == "radar_b", "change over: %s" % [scr.sys_net[1].reply])
	b.info.voice_b.newest = 13; await press("sys_net", "voice_b"); await press("sys_net", "Install R13"); ok(b.servers.voice_b.state == Building.Srv.UPDATE, "install"); go.call(50.0); ok(b.info.voice_b.release == 13 and b.running("voice_b"), "the update never ends")
	# gates
	var free := ""; for id in Airport.stands: if Airport.stands[id].kind == "gate" and scr.ramp_map[1].on_stand(id) == null and scr.ramp_map[1].coming(id) == null: free = id
	ok(free != "", "no free gate to try"); await press("ramp_map", "stand " + free); await press("ramp_map", "Close stand"); ok(not fl.stand_ok(free), "close stand"); await press("ramp_map", "Open stand"); ok(fl.stand_ok(free), "open stand")
	await press("ramp_map", "Emergency fuel stop"); ok(not fl.fuel_stop, "fuel stopped by one touch"); await press("ramp_map", "Touch again: stops all fuelling"); ok(fl.fuel_stop, "fuel stop"); await press("ramp_map", "Release the fuel stop"); ok(not fl.fuel_stop, "fuel release")
	var a: Aircraft = null
	for x in Sim.aircraft: if x.is_arrival and not x.on_ground and x.stand != "" and int(x.perf().size) < 4 and Airport.stands[x.stand].kind == "gate": a = x
	if a != null:
		var goal := ""; for id in Airport.stands: if scr.ramp_map[1].why_not(a, id) == "": goal = id
		if goal != "": await press("ramp_map", "stand " + a.stand); await press("ramp_map", "Other stand"); await press("ramp_map", "stand " + goal); ok(a.stand == goal, "move an arrival: %s" % scr.ramp_map[1].says)
	var l: Array = scr.ramp_list[1].departures(); ok(l.size() > 3, "no departures"); var d: Aircraft = l[0]; var was := d.sched_time; scr.ramp_list[1].hold(d); ok(d.sched_time == was + 300.0, "hold"); scr.ramp_list[1].release(d); ok(absf(d.sched_time - was) < 0.1, "release")
	await press("ramp_list", l[1].callsign); ok(Game.selected == l[1], "select a flight")
	# a minute of traffic with all four alive, and what a frame of each costs
	for i in 30: go.call(2.0); looks(); await tree.process_frame
	# an empty sky, and what a page costs
	var keep: Array = Sim.aircraft.duplicate(); Sim.aircraft.clear(); looks(); await frames(3); for id in ["ramp_map", "ramp_list"]: await tap(id, Vector2(700, 400)) 
	Sim.aircraft.assign(keep)
	for id in IDS:
		var c: Control = scr[id][1]; var cost := [0.0]; var count := 40; var t := func(): var t0 := Time.get_ticks_usec(); c.paint(); cost[0] += Time.get_ticks_usec() - t0
		c.draw.connect(t); for i in count: c.queue_redraw(); await tree.process_frame
		c.draw.disconnect(t); print("  %s: %.2f ms a page, %.2f ms a frame at 60" % [id, cost[0] / count / 1000.0, cost[0] / count / 1000.0 / (1.0 if id == "sys_power" else c.rate) / 60.0])

func _shots_trouble(out: String, go: Callable) -> void:
	var b: Building = Game.building; var fl: AirportField = Game.field
	# first generator refuses, on the batteries
	b.break_part("gen_start"); b.fail_mains(); go.call(9.0); await shot("sys_power", "sys_power_battery", out);
	b.set_gen2_mode("RUN"); go.call(40.0); b.hour = 22.0; b.cover = 1.0
	for i in 100: b.step(0.1)
	await shot("sys_power", "sys_power_gen2", out)
	b.fix_part("gen_start"); b.reset_gen(); b.restore_mains(); b.set_gen2_mode("AUTO"); go.call(60.0); await press("sys_power", "radio_main"); await shot("sys_power", "sys_power_ask", out)
	b.break_part("radar_a"); b.break_part("surface"); b.info.flight_a.newest = 13; b.info.wx.newest = 13; b.set_breaker("rack_c", false); go.call(3.0); await press("sys_net", "surface"); await press("sys_net", "Restart"); go.call(1.0); await shot("sys_net", "sys_net_trouble", out)
	# a cold day at the gates
	fl.temp_c = -3.0; fl.snow = 0.4; fl.close_stand("12", "closed from the ramp desk"); fl.break_part("bridge_14"); var l: Array = scr.ramp_list[1].departures(); for i in 4: fl.deice(l[i].id)
	go.call(30.0); scr.ramp_list[1].hold(scr.ramp_list[1].departures()[3]); scr.ramp_map[1].picked = scr.ramp_list[1].departures()[0].stand; scr.ramp_map[1].says = ""; await shot("ramp_map", "ramp_map_ice", out); await shot("ramp_list", "ramp_list_ice", out)
	for x in Sim.aircraft: if x.is_arrival and not x.on_ground and x.stand != "" and scr.ramp_map[1].moving == 0: scr.ramp_map[1].moving = x.id
	await shot("ramp_map", "ramp_map_move", out)
