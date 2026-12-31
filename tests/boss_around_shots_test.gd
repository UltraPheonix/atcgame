extends RefCounted
## Pictures of an evening as the boss, away from the desk, through his own eyes (needs a display). Everything on them is made by the brain: a machine is broken, somebody is sent, the picture follows.
##   --shots=pump,hall,walk,break,wall9,wall11,briefing,dark,talk,station,phone,find --hour=19 --out=DIR
var tree: SceneTree
var P: People
var t: Node3D
var pl: Node3D
var b: BossBrain
var A: BossAround
var a := {}

func wait(s: float) -> void: for i in ceili(s * 60.0): await tree.process_frame
func until(c: Callable, s: float) -> bool:
	for i in ceili(s * 60.0):
		if c.call(): return true
		await tree.process_frame
	return c.call()

func run() -> Array:
	if DisplayServer.get_name() == "headless": return []
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop(); await tree.process_frame; if a.has("q"): Settings.data["gfx/preset"] = a.q
	var hour := float(a.get("hour", "19")); RenderingServer.render_loop_enabled = false
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,tower,systems,interior,floors,player,panels,hud,field,boss,people")}; Sim.hour = hour; tree.root.add_child(main); for i in 5: await tree.process_frame
	if a.has("light"): RenderingServer.directional_shadow_atlas_set_size(2048, true); tree.root.positional_shadow_atlas_size = 1024; tree.root.msaa_3d = Viewport.MSAA_DISABLED; tree.root.use_taa = false; tree.root.scaling_3d_scale = 1.0
	Game.start_shift(BossMode.config({"seed": 7, "hour": hour, "weather": a.get("wx", "fair"), "dynamic_weather": false, "traffic": 0.4, "boss_save": false})); P = People.it; t = Game.tower; pl = Game.player; b = BossMode.brain; pl.set_process_input(false); pl.set_process_unhandled_input(false)      # somebody who moves the mouse must not turn the picture away

	A = BossAround.it; b.director.left = 1e9; b.director._next = 1e9; b.phones._next = 1e9; b.upkeep.slots.clear(); await until(func() -> bool: return A.crew != null and A.crew._maps.is_empty(), 90.0); await wait(3.0); var bad := []
	for n: String in a.get("shots", "talk").split(",", false):
		if not has_method("_" + n): bad.append("no shot " + n); continue
		await call("_" + n); await _snap(n)
	RenderingServer.render_loop_enabled = true; main.queue_free(); return bad

func stand(at: Vector3, look: Vector3, fov := 70.0) -> void:
	if pl.seated != null: pl.stand_up(); await wait(0.6)
	var lv := People.level_of(at + Vector3(0, 0.5, 0)); if t.floors.level != lv: t.floors.go(lv); await wait(0.5)
	pl.global_position = t.to_global(at); pl.velocity = Vector3.ZERO; await wait(0.2); face(look, fov); await wait(0.25); face(look, fov); await wait(0.1)
func face(look: Vector3, fov := 70.0) -> void:
	var v: Vector3 = look - t.to_local(pl.camera.global_position); pl.yaw = atan2(-v.x, -v.z); pl.pitch = atan2(v.y, Vector2(v.x, v.z).length()); if "base_fov" in pl: pl.base_fov = fov
func eye_to(id: String, off: Vector3, look := Vector3(0, 0.9, 0)) -> void:
	var p: Coworker = P.all[id]; var c := Basis(Vector3.UP, p.yaw); await stand(p.at + c * Vector3(off.x, 0, -off.z), p.at + c * Vector3(look.x, look.y, -look.z))
func mend(i: Dictionary) -> void: if not i.is_empty(): b.incidents.real.mend(i, 0); b.incidents._close(i, "")

func _snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true; Engine.time_scale = 0.03
	for i in int(a.get("frames", "5")): await tree.process_frame
	await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/%s.png" % [a.get("out", "user://"), n]); print("SHOT ", n, " eye ", t.to_local(pl.camera.global_position)); RenderingServer.render_loop_enabled = false; Engine.time_scale = 1.0

func _pump() -> void:
	var i := b.incidents.start("pump_stops"); i.bogus = false; var q: Array = A.crew.at("water"); await stand(q[1] + Vector3(-1.8, 0, 1.0), q[2]); b.staff.send("bea", i.id); await until(func() -> bool: return P.all.bea._knelt and P.all.bea.act == "fix", 45.0); await wait(2.0); await eye_to("bea", Vector3(1.75, 0, -0.35), Vector3(0, 0.62, 0.2)); await wait(1.0)
func _hall() -> void:
	var i := b.incidents.start("server_hang"); i.bogus = false; b.staff.send("olav", i.id); await stand(Vector3(0.0, 41.2, -0.6), Vector3(-5.0, 42.6, 1.0)); await until(func() -> bool: return P.all.olav.act == "fix", 60.0); await wait(2.5); await eye_to("olav", Vector3(1.9, 0, -1.1), Vector3(0, 1.05, 0.2)); await wait(1.0)
func _walk() -> void:
	var i := b.incidents.start("tx_stuck"); i.bogus = false; b.staff.send("olav", i.id); await stand(Vector3(1.5, 41.2, 2.6), Vector3(-4.0, 42.2, 3.4)); await until(func() -> bool: return P.level_of(P.all.olav.at) == &"10" and P.all.olav.state != Coworker.AWAY and P.all.olav.at.x > -3.4 and not P.all.olav.path.is_empty(), 60.0); face(P.all.olav.at + Vector3(0, 0.95, 0)); await wait(0.35); face(P.all.olav.at + Vector3(0, 0.95, 0))
func _break() -> void: await stand(Vector3(0.9, 32.6, 1.2), Vector3(3.6, 33.2, -1.4)); await wait(9.0); await eye_to("elif", Vector3(-1.0, 0, 2.1), Vector3(0.3, 0.75, 0)); await wait(1.0)
func _wall9() -> void: b.incidents.start("card_fails"); var i := b.incidents.start("tx_stuck"); b.staff.send("olav", i.id); await wait(3.0); await stand(Vector3(0.2, 36.9, 0.6), Vector3(-0.4, 38.6, -6.0)); await wait(2.0)
func _wall11() -> void: await stand(Vector3(1.4, 45.5, -0.4), Vector3(-0.6, 47.6, -7.0)); await wait(2.0)
func _briefing() -> void: await stand(Vector3(0.0, 32.6, 0.2), Vector3(-5.5, 34.1, -1.0)); await wait(2.0)
func _dark() -> void: var i := b.incidents.start("power_cut"); Game.building.gen_mode = "OFF"; await stand(Vector3(0.7, 32.6, 1.6), Vector3(3.6, 33.4, -2.0)); await wait(8.0); await eye_to("elif", Vector3(-1.3, 0, 2.6), Vector3(0.4, 0.9, 0)); await wait(1.5)
func _talk() -> void: await eye_to("samuel", Vector3(1.05, 0, 0.1), Vector3(-0.35, 1.1, 0.1)); P._used(P.all.samuel); await until(func() -> bool: return A.words.on(), 8.0); await wait(1.2)
func _station() -> void: A.ask_chair(&"GND"); await until(func() -> bool: return pl.seated == t.chairs[&"GND"], 14.0); await wait(4.0); face(P.all.samuel.at + Vector3(0, 1.2, 0)); await wait(0.5)
func _phone() -> void: await stand(Vector3(-1.0, 36.9, -0.4), Vector3(-1.54, 37.9, -2.2)); b.phones.call_in(0); await wait(1.0); t.floors.things._phone(pl, "phone_MON_POWER"); await until(func() -> bool: return A.words.on(), 8.0); await wait(1.0)
func _find() -> void: await stand(Vector3(0.5, 36.9, 1.0), Vector3(0, 38, -4)); var i := b.incidents.start("fuel_spill"); i.waits = "you"; A.crew.fetch(); await until(func() -> bool: return A.crew.arrived_at.has("elif") and P.level_of(P.all.elif.at) == &"9", 60.0); await wait(1.4); face(P.all.elif.eyes() + Vector3(0, -0.15, 0)); await wait(1.0)
