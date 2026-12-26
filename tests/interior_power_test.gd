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
	for id in ["ramp_map", "ramp_list", "flow", "sys_power", "sys_net", "table", "wall_rwy", "big_air", "boss_cctv"]: ok(b.screen(id).state == "ok", id + " should work")
	b.set_breaker("desk_ramp", false); ok(b.screen("ramp_map").state == "dark" and b.screen("flow").state == "ok", "the ramp breaker"); b.set_breaker("desk_ramp", true)
	b.set_server("display", false); ok(b.screen("table").state == "no_signal" and b.screen("sys_power").state == "ok" and b.screen("radar_twr").state == "ok", "the display server"); b.set_server("display", true)
	b.set_server("camera", false); ok(b.screen("boss_cctv").state == "no_signal" and b.screen("wall_wind").state != "dark", "the camera server")

func _shots_normal(out: String) -> void:
	for id in IDS: await shot(id, id, out)

func _touch(_go: Callable) -> void: pass
func _shots_trouble(_out: String, _go: Callable) -> void: pass
