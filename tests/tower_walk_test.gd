extends RefCounted
## Walks the whole tower with real physics: stairs down and up, door, once round the catwalk; then seats, screens and things.
var f := []
var p: Node
var t: Node3D
var tree: SceneTree
var lo := INF

func check(ok: bool, what: String) -> void:
	if not ok: f.append(what)

func wait(secs: float) -> void:
	await tree.create_timer(secs).timeout; await tree.process_frame

func loc() -> Vector3: return t.to_local(p.global_position)

func walk(x: float, z: float, secs := 12.0) -> bool:
	var stuck := 0.0; var last := loc(); var n := 0
	while n < int(secs * 60):
		var l := loc(); var d := Vector2(x - l.x, z - l.z)
		if d.length() < 0.22: p.auto_move = Vector2.ZERO; return true
		p.yaw = atan2(-d.x, -d.y); p.auto_move = Vector2(0, 1); await tree.physics_frame; n += 1
		lo = minf(lo, l.y); stuck = stuck + 1.0 if l.distance_to(last) < 0.004 else 0.0; last = l
		if stuck > 90: break
	p.auto_move = Vector2.ZERO; f.append("stuck at %s on the way to (%.1f, %.1f)" % [loc().snappedf(0.01), x, z]); return false

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	if Game.tower == null or Game.player == null: return ["tower or player did not load"]
	for m in ["hud", "composer", "menu", "world", "airfield", "aircraft"]:
		if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null
	t = Game.tower; p = Game.player; Game.start_shift({"seed": 3}); load("res://core/mock_traffic.gd").populate(); Sim.running = false
	for i in 20: await tree.physics_frame
	# the service console is the one screen that is not ours: systems/room/ hangs it into its server rack and adds it to tower.panels
	var ours := PanelRegistry.P.keys(); var room: bool = main.mods.has("systems") and is_instance_valid(t.panels.get("console"))
	if not room: ours.erase("console"); print("note: no equipment room loaded, \"console\" not expected")
	for id in ours: check(t.panels.has(id), "panel missing: " + id)
	check(t.panels.size() == ours.size(), "panel count %d, expected %d" % [t.panels.size(), ours.size()])
	check(absf(loc().y - 50.0) < 0.05, "spawn height %.2f" % loc().y)
	Input.action_press("walk_fast")
	var t0 := Time.get_ticks_msec()
	await walk(3.6, 1.9); await walk(3.7, 3.48); await walk(2.4, 3.48)
	# eye height must change smoothly on the stairs
	var ys := []; p.yaw = PI / 2.0; p.auto_move = Vector2(0, 1); var n := 0
	while loc().x > -4.6 and n < 900: await tree.physics_frame; n += 1; ys.append(loc().y)
	p.auto_move = Vector2.ZERO; check(n < 900, "never reached the foot of the stairs: %s" % loc())
	check(absf(loc().y - 45.5) < 0.06, "radar floor height %.2f" % loc().y)
	var jolt := 0.0
	var ji := 0
	for i in range(2, ys.size()):
		var j := absf(ys[i] - 2.0 * ys[i - 1] + ys[i - 2]); if j > jolt: jolt = j; ji = i
	print('jolt at height ', ys[ji], ' frame ', ji)
	print("stairs down in ", ys.size() / 60.0, " s, biggest jolt per frame ", snappedf(jolt * 1000.0, 0.1), " mm"); check(jolt < 0.05, "stairs jolt %.3f m" % jolt)
	check(t.zone_of(p.camera.global_position) == &"radar", "zone in the radar room: %s" % t.zone_of(p.camera.global_position))
	await walk(-4.9, 2.2); await walk(-2.4, 0.9); await walk(0.0, -4.2); await walk(-2.4, 0.9)
	# the way to the equipment room: open with systems/room/, a shut door without it
	await walk(4.45, 1.9)
	if not room:
		p.yaw = PI; p.auto_move = Vector2(0, 1); for i in 60: await tree.physics_frame
		p.auto_move = Vector2.ZERO; check(loc().z < 2.7 and loc().y > 45.4, "walked through the shut equipment room door: %s" % loc())
	await walk(-2.4, 0.9); await walk(-4.9, 2.2); await walk(-4.5, 3.45); await walk(3.6, 3.48)
	check(absf(loc().y - 50.0) < 0.05, "back in the cab at %.2f" % loc().y)
	await walk(3.7, 5.2); await walk(0.0, 5.6)
	# a closed door is closed
	p.yaw = PI; p.auto_move = Vector2(0, 1); for i in 60: await tree.physics_frame
	p.auto_move = Vector2.ZERO; check(loc().z < 7.2, "walked through the closed door")
	t.open_door(true); for i in 60: await tree.physics_frame
	await walk(0.0, 6.6); await walk(0.0, 8.05); check(t.zone_of(p.camera.global_position) == &"outside", "catwalk zone"); check(absf(loc().y - 50.0) < 0.06, "door platform height %.2f" % loc().y)
	await walk(2.3, 8.05); check(absf(loc().y - 49.05) < 0.06, "catwalk height %.2f" % loc().y)
	for i in range(1, 16):
		var a := PI - i * PI / 8.0; var r := 8.08 / cos(fposmod(absf(a) + PI / 8.0, PI / 4.0) - PI / 8.0)
		if not await walk(sin(a) * r, -cos(a) * r, 6.0): break
	check(absf(loc().y - 49.05) < 0.06, "height after the round %.2f" % loc().y)
	await walk(-2.2, 8.05); await walk(0.0, 8.05); if not t.door_open: t.open_door(true); for i in 50: await tree.physics_frame
	await walk(0.0, 5.6); check(absf(loc().y - 50.0) < 0.05, "back inside at %.2f" % loc().y)
	check(lo > 45.4, "fell to %.2f" % lo)
	Input.action_release("walk_fast"); print("walk took ", (Time.get_ticks_msec() - t0) / 1000.0, " s")
	# the door shuts by itself
	for i in 60 * 7: await tree.physics_frame
	check(not t.door_open, "door closer")
	# positions, chairs, screens
	for pos in Airport.POSITIONS:
		p.go_to_position(pos); for i in 110: await tree.physics_frame
		var want: Vector3 = People.beside(pos, t.seat_transform(pos)).origin; check(p.global_position.distance_to(want - Vector3(0, 1.68, 0)) < 0.1, "go_to %s ended %s" % [pos, loc()])
	check(loc().y < 46.0, "Approach is in the radar room")
	p.sit(t.chairs[&"APP"]); for i in 80: await tree.physics_frame
	check(absf(p._eye - (t.seat_transform(&"APP", true).origin.y - p.global_position.y)) < 0.02 and p._eye > 1.1 and p._eye < 1.5 and p.seated != null, "sitting, the eye is at %.2f m" % p._eye); p.stand_up(); for i in 80: await tree.physics_frame
	check(p.seated == null and absf(p._eye - 1.68) < 0.01, "standing")
	await _chairs()
	p.go_to_position(&"TWR"); for i in 110: await tree.physics_frame
	var got := []; Bus.player_focus_changed.connect(func(id): got.append(id))
	for id in t.panels:
		p.focus_panel(id); await wait(0.67)
		p._cam_t = 1.0; p._camera(0.0); check(p.focused_panel_id == id, "focus " + id)
		var pn: PanelScreen = t.panels[id]; var c: Camera3D = p.camera; var px: Vector2 = p._panel_point(pn, c.unproject_position(pn.global_position)); check(px.distance_to(Vector2(pn.res) * 0.5) < 3.0, "pointer mapping on %s: %s" % [id, px])
		# nothing solid between the eye and the screen
		var hit := c.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c.global_position, pn.global_position, 1 | 4)); check(hit.is_empty() or hit.collider.has_meta("panel") and hit.collider.get_meta("panel") == pn, "view of %s blocked by %s at %s, %.2f m before the screen" % [id, hit.get("collider"), to_local_(hit), (hit.get("position", pn.global_position) - pn.global_position).length()])
	p.unfocus(); check(got.has("radar_twr") and got[-1] == "", "focus signals")
	# looking at things from the tower position
	p.go_to_position(&"TWR"); for i in 110: await tree.physics_frame
	for ac in Sim.aircraft:
		if ac.phase != Aircraft.Phase.FINAL or ac.pos.length() > 14000.0: continue
		var v: Vector3 = ac.pos - p.camera.global_position; p.yaw = atan2(-v.x, -v.z); p.pitch = asin(v.normalized().y); for i in 4: await tree.process_frame
		check(p.aim_aircraft == ac, "sees %s on final" % ac.callsign)
	p._click(false); check(Game.selected != null, "click selects"); Game.select(null)
	var pn2: PanelScreen = t.panels.radar_twr; var v2: Vector3 = pn2.global_position - p.camera.global_position; p.yaw = atan2(-v2.x, -v2.z); p.pitch = asin(v2.normalized().y); for i in 4: await tree.process_frame
	check(p._panel == pn2 and not p._panel_far, "touches the radar from the standing position (%s)" % p.prompt_text)
	# signal lamp
	var sent := []; Bus.command_executed.connect(func(_a, c): sent.append(c))
	p.take_light_gun(); p.gun_signal = 2; var tg: Aircraft = null
	for ac in Sim.aircraft: if ac.phase == Aircraft.Phase.LINED_UP: tg = ac
	var v3: Vector3 = tg.pos + Vector3(0, 6, 0) - p.camera.global_position; p.yaw = atan2(-v3.x, -v3.z); p.pitch = asin(v3.normalized().y); p.shining = true
	await wait(2.00)
	check(p._gun._sent == tg.id, "signal lamp sent"); p.put_light_gun(); await wait(0.83)
	check(t.light_gun.get_parent() == t and t.light_gun.transform.origin.distance_to(t.light_gun.get_meta("home").origin) < 0.02, "signal lamp is back")
	p.set_binoculars(true); await wait(0.67)
	check(p.camera.fov < 12.0, "binocular field %.1f" % p.camera.fov); p.set_binoculars(false)
	p.drink_coffee(); p.crash_phone(); await wait(0.50)
	for i in 8: t._next_blind(i)
	for i in 4: t._next_lamp(); t._next_room("cab"); t._next_room("radar")
	Game.set_paused(true); for i in 3: await tree.process_frame
	Game.set_paused(false); Game.end_shift(); Game.to_menu(); for i in 5: await tree.process_frame
	check(p.focused_panel_id == "" and not p.gun_on, "everything put away in the menu")
	main.queue_free(); await tree.process_frame
	return f

## W A S D rolls the chair with the player in it, E gets up, and nobody rolls down the stairs or off the balcony.
func to_local_(hit: Dictionary) -> Vector3: return (hit.get("position", Vector3.ZERO) - Airport.TOWER_POS).snappedf(0.01)

func _chairs() -> void:
	var steps := Engine.max_physics_steps_per_frame; Engine.max_physics_steps_per_frame = 40; Engine.time_scale = 8.0     # the same physics, only faster than the clock
	for id in [&"TWR", &"GND", &"DEL", &"RAMP", &"BOSS", &"APP", &"FLOW", &"SYS", &"SPARE"]:
		if not t.chairs.has(id): check(false, "no chair %s" % id); continue
		var c: TowerChair = t.chairs[id]
		if absf(p.global_position.y - c.global_position.y) > 1.0: p.go_to_position(&"APP" if t.to_local(c.global_position).y < 49.0 else &"TWR"); for i in 110: await tree.physics_frame
		p.sit(c); for i in 110: await tree.physics_frame
		check(p.seated == c, "%s: not sitting" % id); var a: Vector3 = p.global_position; p.auto_move = Vector2(0, -1); for i in 70: await tree.physics_frame
		p.auto_move = Vector2.ZERO; for i in 60: await tree.physics_frame
		var gone: float = a.distance_to(p.global_position); check(p.seated == c, "%s: moving made the player stand up" % id); check(gone > (0.15 if id == &"BOSS" else 0.5), "%s: the chair rolled only %.2f m" % [id, gone])
		check(Vector2(c.global_position.x - p.global_position.x, c.global_position.z - p.global_position.z).length() < 0.12, "%s: the chair is not under the player" % id); check(absf(p.global_position.y - a.y) < 0.05, "%s: height changed by %.2f" % [id, p.global_position.y - a.y])
		var e := InputEventKey.new(); e.physical_keycode = KEY_E; e.keycode = KEY_E; e.pressed = true; p._key(e); for i in 80: await tree.physics_frame
		check(p.seated == null and absf(p._eye - 1.68) < 0.01, "%s: E did not get up" % id); check(not p.test_move(p.global_transform.translated(Vector3(0, 0.05, 0)), Vector3(0, 0.01, 0)), "%s: stands inside something" % id)
	# all round the cab in a chair at full speed: it stays on this floor
	var c: TowerChair = t.chairs[&"SPARE"]; p.go_to_position(&"TWR"); for i in 110: await tree.physics_frame
	p.sit(c); for i in 110: await tree.physics_frame
	for k in 16:
		p.yaw = k * 1.7; p.auto_move = Vector2(0, 1); for i in 110: await tree.physics_frame
		check(loc().y > 49.9 and loc().y < 50.25 and t.zone_of(p.global_position + Vector3.UP) == &"cab", "rolled out of the cab to %s" % loc())
	p.auto_move = Vector2.ZERO; p.stand_up(); for i in 80: await tree.physics_frame
	Engine.time_scale = 1.0; Engine.max_physics_steps_per_frame = steps
