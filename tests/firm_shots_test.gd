extends RefCounted
## Real pictures of his company at the big airport (needs a display): the manager at the boss table, his people at the desks, the office with its three screens on.
##   --suite=firm_shots --out=DIR --hour=17.3 --cash=46000 --shots=boss,boss2,twr,room,office,wall,money,people
##   --start=gates_west,stands_remote: is being built   --built=gates_west,second_runway: stands there already
##   a shot is a name of VIEWS, "focus:PANEL", or from>to@fov in the frame of the tower node
const VIEWS := {
	"boss": [Vector3(1.9, 51.75, -0.9), Vector3(-0.2, 51.25, -2.6), 55], "boss2": [Vector3(-2.0, 51.9, -3.4), Vector3(-0.1, 51.2, -2.2), 55], "boss3": [Vector3(-0.95, 51.75, -1.35), Vector3(-0.05, 51.2, -2.55), 62],
	"room": [Vector3(3.72, 51.68, 2.38), Vector3(-3.0, 50.6, -7.0), 75], "twr": [Vector3(1.05, 51.35, -4.4), Vector3(-1.6, 50.9, -5.5), 62],
	"office": [Vector3(1.4, 29.98, 0.9), Vector3(-4.2, 29.2, -4.2), 72], "office2": [Vector3(-0.9, 29.9, -2.9), Vector3(-4.2, 29.5, -3.3), 62], "desk7": [Vector3(-2.2, 29.75, -2.2), Vector3(-3.9, 29.45, -3.9), 74],
}
func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var T = load("res://tests/firm_test.gd"); var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame; if a.has("preset"): Settings.data["gfx/preset"] = a.preset
	RenderingServer.render_loop_enabled = false; T.wipe(); var co: Node = T.company(int(a.get("cash", "46000"))); tree.root.add_child(co); co.people.refresh_pool(); var n := 0
	for p: Dictionary in co.s.pool.duplicate(): if n < 4 and co.people.hire(p.id).get("ok", false): n += 1
	Manager.hire(co, str(a.get("who", "grace"))); for id: String in str(a.get("start", "gates_west")).split(",", false): co.growth.start(id)
	for id: String in str(a.get("built", "")).split(",", false): (co.s.projects_active as Array).clear(); co.s.projects_done.append(id)
	co.save(); co.queue_free(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main); for i in 5: await tree.process_frame
	Firm.go_on(T.DIR, T.BAY); var g := 0
	while not Firm.live() and g < 900: await tree.process_frame; g += 1
	if not Firm.live(): return ["the company did not begin"]
	for i in 30: await tree.process_frame
	Sim.hour = float(a.get("hour", "17.3")); var s := 0; while s < int(a.get("run", "240")): Sim.step(0.5); s += 1; if s % 2 == 0: Firm.it._second(1.0); Firm.it.chief.tick(1.0)
	for i in 1100: await tree.process_frame      # everybody walks to his desk and sits down
	if Game.player.seated != null: Game.player.stand_up() if Game.player.has_method("stand_up") else Game.player.stand()
	for i in 200: await tree.process_frame
	var cam := Camera3D.new(); cam.near = 0.04; cam.far = 90000.0; main.add_child(cam); var t: Node3D = Game.tower; var hud: Node = main.mods.get("hud")
	if hud is CanvasLayer: hud.visible = false
	for v: String in str(a.get("shots", "boss,boss2,room,office,desk7")).split(",", false):
		if v.begins_with("focus:"): cam.fov = 60.0; cam.global_transform = t.panels[v.trim_prefix("focus:")].focus_transform(60.0, 16.0 / 9.0)
		else:
			var w: Array = VIEWS.get(v, [])
			if w.is_empty(): var q := v.replace("@", ">").split(">"); var x := q[0].split_floats("/"); var y := q[1].split_floats("/"); w = [Vector3(x[0], x[1], x[2]), Vector3(y[0], y[1], y[2]), float(q[2])]
			cam.fov = w[2]; cam.global_position = t.to_global(w[0]); cam.look_at(t.to_global(w[1]))
		var fl: Node = main.mods.get("floors"); if fl != null: fl.go(People.level_of(t.to_local(cam.global_position)))
		Game.player.set_physics_process(false); Game.player.visible = false; Game.player.global_position = cam.global_position - Vector3(0, 1.68, 0); cam.make_current()
		for i in 90: await tree.process_frame; cam.make_current()
		RenderingServer.render_loop_enabled = true; for i in int(a.get("frames", "40")): await tree.process_frame; cam.make_current()
		await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/%s.png" % [a.get("out", "user://"), v.replace("/", "_").replace(":", "_").replace(">", "-")]); print("SHOT ", v); RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true; T.wipe(); return []
