extends RefCounted
## Pictures of the pages that belong to life/: the free shift page with its Day row, the last page with the logbook, a question card, the helicopter.
## Does nothing without a screen. xvfb-run godot --rendering-method gl_compatibility --resolution 1600x900 ... --suite=life_shots --out=/tmp/x --do=menu,report,card,heli
class FakeMain extends Node:
	var mods := {}
	var args := {"menu": "setup"}
var out := ""

func snap(n: String, frames := 3) -> void:
	var tree: SceneTree = Engine.get_main_loop()
	for k in frames: await tree.process_frame
	await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("%s/%s.png" % [out, n]); print("shot ", n, " at ", Time.get_ticks_msec() / 1000, " s")

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var what := "menu,report,card,heli"
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); if kv.size() > 1: out = kv[1] if kv[0] == "out" else out; what = kv[1] if kv[0] == "do" else what
	if out == "": return []
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; var bg := ColorRect.new(); bg.color = Color("10181d"); bg.set_anchors_preset(Control.PRESET_FULL_RECT); tree.root.add_child(bg)
	if "menu" in what:
		var main := FakeMain.new(); tree.root.add_child(main); Game.main = main; var menu: Node = load("res://ui/main_menu.gd").new(); main.mods.menu = menu; main.add_child(menu); Sim.set_process(false)
		await tree.process_frame; menu.show_page("setup"); menu.set_process(false); menu.fade.color.a = 0.0; await tree.create_timer(0.5).timeout; await snap("life_menu"); main.queue_free(); Game.main = null; await tree.process_frame
	if "report" in what:
		var T: GDScript = load("res://tests/life_book_test.gd"); var r: Dictionary = T.new().sample(); var box := Control.new(); box.set_anchors_preset(Control.PRESET_FULL_RECT); box.theme = UiKit.theme(); tree.root.add_child(box)
		box.add_child(load("res://ui/debrief.gd").new().setup(r, null, {"title": "Free shift"})); await tree.create_timer(1.5).timeout; await snap("life_report"); box.queue_free(); await tree.process_frame
	if "card" in what:
		var s := AirportSystems.new(); tree.root.add_child(s); s.set_process(false); Game.state = Game.State.SHIFT
		s.ask("Skyhawk 157JK is on downwind: before or after Skylark 2060?", "Skylark 2060 lands in 1:50. The student needs 3:10 from here.", "After it", "Before it", func(_y): pass); await tree.create_timer(0.6).timeout; await snap("life_card"); s.free(); Game.state = Game.State.MENU
	if "heli" in what:
		bg.visible = false; var w := Node3D.new(); tree.root.add_child(w); var h := HeliView.make(Color("d8322a"), Color("f4f4f0")); w.add_child(h); w.add_child(HeliView.pad())
		var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-42, 40, 0); l.light_energy = 1.3; l.shadow_enabled = true; w.add_child(l); var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color("9db4c4"); e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color("a8bccb"); e.environment.ambient_light_energy = 0.7; w.add_child(e)
		var c := Camera3D.new(); w.add_child(c); c.global_position = HeliView.PAD + Vector3(11, 4.5, -13); c.look_at(HeliView.PAD + Vector3(0, 1.6, 0)); c.fov = 45.0; h.position = HeliView.PAD; c.make_current(); await snap("life_heli", 5); w.queue_free()
	return []
