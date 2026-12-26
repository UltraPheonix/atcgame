extends RefCounted
## Pictures of the service console. Needs a window: --out=dir
func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var out := "user://"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--out="): out = a.substr(6) + "/"
	var b := Building.new(); Game.building = b; Game.field = AirportField.new(3)
	var c: Control = load("res://systems/console_screen.gd").new(); c.size = Vector2(1100, 760); tree.root.add_child(c); await tree.process_frame
	var go := func(s: float): for i in int(s * 10.0): b.step(0.1)
	go.call(20.0); c._on_focus("console"); c.submit("status"); c._at = 99.0; await _shot(tree, out + "console_status.png")
	b.info.voice_a.newest = 13; b.fail_mains(); go.call(6.0); b.break_part("radar_b"); go.call(30.0); c.submit("clear"); c.submit("power"); c.submit("server radar b"); c.submit("log 6"); c.line = "restart rad"; c._at = 99.0; await _shot(tree, out + "console_trouble.png")
	c.submit("clear"); c.submit("help"); c._at = 99.0; await _shot(tree, out + "console_help.png")
	Game.building = null; Game.field = null; return []
func _shot(tree: SceneTree, path: String) -> void:
	for i in 3: await tree.process_frame
	await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png(path)
