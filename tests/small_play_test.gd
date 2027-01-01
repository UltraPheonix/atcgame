extends RefCounted
## The whole game with the small airport in it, as the player meets it: the start page, the room, the chair, both computers. --out= takes pictures (--frames= how many to wait before each).
var tree: SceneTree
var bad: Array[String] = []
var out := ""
var still := 60
func ok(c: bool, what: String) -> void: if not c: bad.append(what)
func _wait(s: float) -> void: var t := Time.get_ticks_msec(); while Time.get_ticks_msec() - t < s * 1000.0: await tree.process_frame
func _shot(name: String) -> void:
	if out == "": return
	for i in still: await tree.process_frame
	await RenderingServer.frame_post_draw; var im := tree.root.get_texture().get_image(); if im != null: im.save_png(out.path_join(name + ".png")); print("SHOT ", name)

func _fps() -> float:
	var n := Engine.get_process_frames(); var at := Time.get_ticks_usec(); while Time.get_ticks_usec() - at < 2000000: await tree.process_frame
	return (Engine.get_process_frames() - n) * 1000000.0 / (Time.get_ticks_usec() - at)

func run() -> Array:
	tree = Engine.get_main_loop(); var a := {}
	for q in OS.get_cmdline_user_args(): if q.begins_with("--"): a[q.trim_prefix("--").get_slice("=", 0)] = q.get_slice("=", 1)
	out = str(a.get("out", "")); still = int(a.get("frames", "60")); if out != "": DirAccess.make_dir_recursive_absolute(out)
	if a.has("preset"): Settings.data["gfx/preset"] = a.preset
	await tree.process_frame; var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.mods} if a.has("mods") else {}; tree.root.add_child(main)
	var t := Time.get_ticks_msec(); while (not main.mods.has("menu") or not main.mods.has("player")) and Time.get_ticks_msec() - t < 90000: await tree.process_frame
	await _wait(3.0); await _shot("1_menu"); var big: Node3D = Game.tower; var p: Node = Game.player; var menu: Node = main.mods.menu
	t = Time.get_ticks_msec(); var m := SmallMode.open(3, float(a.get("hour", "8.0"))); print("opened in %d ms" % (Time.get_ticks_msec() - t)); var f := m.station.field; ok(menu.page == null, "the start page is gone"); ok(not big.visible, "the big tower sleeps")
	await _wait(2.0); await _shot("2_in_the_door"); p.sit(m.place.room.chair); await _wait(2.0)
	t = Time.get_ticks_msec(); while f.waiting().is_empty() and Time.get_ticks_msec() - t < 30000:
		for i in 20: f.step(0.1)
		await tree.process_frame
	await _wait(1.0); print("at the desk %.0f pictures a second" % await _fps()); await _shot("3_at_the_desk")
	var w := f.waiting(); if not w.is_empty(): (m.place.room.panels["small_tower"].content as TowerPc).choose(w[0].id)
	p.focus_panel("small_tower"); await _wait(1.2); await _shot("4_tower_computer"); p.focus_panel("small_laptop"); await _wait(1.2); await _shot("5_laptop"); p.unfocus(); await _wait(0.8); p.stand_up(); await _wait(1.0)
	ok(f.log.size() > 0, "somebody has spoken"); print("said aloud: ", m.talk.said.size())
	Game.end_shift(); await _wait(2.0); ok(Game.state == Game.State.MENU and Game.tower == big and big.visible, "back on the start page with the big tower"); await _shot("6_back"); main.queue_free(); await _wait(0.3); return bad
