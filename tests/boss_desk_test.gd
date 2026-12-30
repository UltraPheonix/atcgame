extends RefCounted
## The boss desk (boss/desk_top.gd, tools/make_boss_desk.py): everything stands where BOSS_DESK.md wants it, can be read, reached and used from the chair, hides nothing, and
## every switch really does something, with and without boss mode. First the desk alone, then in the tower with a player in the chair (skip with --alone).
## With a display also pictures of the desk alone:  xvfb-run -a godot --path . --rendering-method forward_plus --resolution 1600x900 res://tests/runner.tscn -- --suite=boss_desk --out=DIR [--shots=seat,wood] [--night]
var fails := []
var tree: SceneTree
var a := {}
func ok(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	await _alone()
	if not a.has("out") and not a.has("alone"): await _in_the_tower()
	RenderingServer.render_loop_enabled = true; return fails

# ================================================================== the desk alone
func _alone() -> void:
	var st := Node3D.new(); tree.root.add_child(st); var d := BossDeskTop.new(); st.add_child(d); d.transform = Transform3D.IDENTITY
	for i in 4: await tree.process_frame
	ok(d.screens.size() == 12, "%d screens of 12" % d.screens.size()); ok(d.phones.size() == 3, "phones"); ok(d.lids.size() == 3, "covers")
	for k in ["scene0", "dim", "evacuate", "mic_all", "mic_technicians", "volume", "close_n", "close_s", "lamp_n", "lamp_s", "crash_alarm", "quiet", "call_lamp", "fuel_stop", "lights", "gen1", "gen2", "gen_auto", "lamp", "book", "mug"]: ok(d.controls.has(k), "nothing called " + k)
	# places: exactly those of BOSS_DESK.md, in tower metres
	for q: Array in [["boss_people", Vector3(-0.961, 51.340, -2.599)], ["boss_gates", Vector3(-0.689, 51.340, -2.844)], ["boss_incidents", Vector3(-0.110, 51.340, -2.991)], ["boss_systems", Vector3(0.495, 51.340, -2.820)], ["boss_phone", Vector3(0.767, 51.340, -2.575)],
		["boss_sky", Vector3(-1.133, 51.549, -2.737)], ["boss_camera", Vector3(-0.861, 51.549, -2.982)], ["boss_airport", Vector3(-0.110, 51.549, -3.208)], ["boss_next", Vector3(0.752, 51.549, -2.881)], ["boss_bar", Vector3(-0.110, 51.659, -3.287)]]:
		var at: Vector3 = d.screens[q[0]].position + Vector3(-0.11, 50.54, -2.20); ok(at.distance_to(q[1]) < 0.004, "%s stands at %s" % [q[0], at])
	# a strip never leaves its place, the plates never touch each other
	for id in d.strips: var s: ControlStrip = d.strips[id]; var w: float = BossDeskPlaces.STRIPS[id][1]; for k in s.items: var h: Hw = s.items[k]; var r: Rect2 = h.look.get_meta("rect"); ok(absf(h.position.x + r.get_center().x) + r.size.x * 0.5 < w * 0.5 + 0.0005, "%s: %s leaves the strip" % [id, k])
	var used := {}
	for k: String in d.controls:
		var n: Node3D = d.controls[k]; if not n is Hw and not n is HwLamp: continue
		var plate := ""; for p in BossDeskPlaces.PLATES: var l: Vector3 = BossDeskTop.place(BossDeskPlaces.PLATES[p][0]).affine_inverse() * n.position; if absf(l.x) < BossDeskPlaces.PLATES[p][1] * 0.5 and absf(l.y) < BossDeskPlaces.PLATES[p][2] * 0.5: plate = p
		ok(plate != "", "%s stands on no plate" % k); if plate == "": continue
		var l: Vector3 = BossDeskTop.place(BossDeskPlaces.PLATES[plate][0]).affine_inverse() * n.position; var r := Rect2(Vector2(l.x, l.y) - n.size * n.scale.x * 0.5, n.size * n.scale.x)
		if n is Hw and n.look.has_meta("rect"): r = n.look.get_meta("rect"); r = Rect2(r.position * n.scale.x + Vector2(l.x, l.y), r.size * n.scale.x)
		ok(Rect2(-BossDeskPlaces.PLATES[plate][1] * 0.5, -BossDeskPlaces.PLATES[plate][2] * 0.5, BossDeskPlaces.PLATES[plate][1], BossDeskPlaces.PLATES[plate][2]).grow(-0.0015).encloses(r), "%s leaves its plate %s: %s" % [k, plate, r])
		for o in used.get(plate, []): ok(not (o[1] as Rect2).grow(-0.0002).intersects(r.grow(-0.0002)), "%s touches %s" % [k, o[0]])
		used.get_or_add(plate, []).append([k, r])
	if DisplayServer.get_name() != "headless" and a.has("out"): await _pictures(st, d)
	st.queue_free(); await tree.process_frame

# ================================================================== pictures
const SHOTS := {"seat": [Vector3(0, 1.36, 0), Vector3(0, 0.96, -1.04), 72.0], "wood": [Vector3(0, 1.36, 0.02), Vector3(0, 0.66, -0.56), 62.0], "left": [Vector3(0, 1.36, 0), Vector3(-0.78, 0.80, -0.36), 60.0], "right": [Vector3(0, 1.36, 0), Vector3(0.74, 0.76, -0.32), 60.0],
	"room": [Vector3(1.55, 1.75, 1.75), Vector3(-0.02, 0.72, -0.62), 46.0], "back": [Vector3(-1.9, 1.35, -2.9), Vector3(0, 0.55, -0.75), 46.0], "side": [Vector3(-2.05, 1.25, 0.95), Vector3(-0.15, 0.62, -0.55), 44.0], "phones": [Vector3(0.45, 1.05, 0.14), Vector3(0.80, 0.70, -0.20), 46.0], "keys": [Vector3(0.0, 1.12, -0.16), Vector3(0.0, 0.70, -0.535), 46.0], "mic": [Vector3(-0.30, 1.12, 0.02), Vector3(-0.56, 0.70, -0.30), 50.0]}
func _pictures(st: Node3D, d: BossDeskTop) -> void:
	var night := a.has("night"); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_SKY; var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); var f := 0.05 if night else 1.0
	pm.sky_top_color = Color(0.42, 0.50, 0.60) * f; pm.sky_horizon_color = Color(0.80, 0.82, 0.84) * f; pm.ground_bottom_color = Color(0.16, 0.13, 0.10) * f; pm.ground_horizon_color = Color(0.32, 0.29, 0.25) * f; pm.sun_angle_max = 0.0; sk.sky_material = pm; e.sky = sk
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.25; e.glow_enabled = true; e.glow_intensity = 0.25; we.environment = e; st.add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(9, 9); fl.mesh = pl; var wm := StandardMaterial3D.new(); wm.albedo_texture = load("res://assets/tower/oak_a.png"); wm.uv1_scale = Vector3(7, 7, 7); wm.albedo_color = Color(0.62, 0.52, 0.44) * f; wm.roughness = 0.6; wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fl.material_override = wm; fl.position.y = -0.002; st.add_child(fl)
	if night: d.set_meta("night", true)
	HwKit.light(Vector3(0.62, 0.68, 0.76) * f, Vector3(0.30, 0.27, 0.22) * (0.25 if night else 1.0), Vector3(0.8, 0.62, 0.42) * 0.5)
	var cam := Camera3D.new(); cam.near = 0.02; st.add_child(cam); cam.make_current(); for i in 30: await tree.process_frame
	for k: String in d.controls: if d.controls[k].has_method("poll"): d.controls[k].poll()
	for n: String in (a.get("shots", ",".join(SHOTS.keys())) as String).split(","):
		var s: Array = SHOTS[n]; cam.fov = s[2]; cam.position = s[0]; cam.look_at(s[1]); RenderingServer.render_loop_enabled = true
		for i in 5: await tree.process_frame
		await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/desk_%s%s.png" % [a.out, n, "_night" if night else ""]); print("picture ", n); RenderingServer.render_loop_enabled = false

# ================================================================== in the tower, with a person in the chair
var p: Node3D
var t: Node3D
func frames(n: int) -> void: for i in n: await tree.physics_frame
func looks_at(eye: Vector3, at: Vector3) -> Object: p.camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at); p._thing = null; p._aim(); return p._thing
func middle(n: Node3D) -> Vector3:
	for c in n.get_children(): if c is CollisionShape3D: return c.global_position
	return n.global_position
## A press by hand, long enough for everything to notice
func press(h: Hw) -> void: h.use_at(); h.release(); for i in 3: await tree.process_frame

func _in_the_tower() -> void:
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft", "hud", "composer", "menu"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null; for i in 6: await tree.process_frame
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.2, "hour": 21.0}); p = Game.player; t = Game.tower; await frames(12); Sim.running = false
	var d := BossDeskTop.it; ok(d != null, "no boss desk in the tower"); if d == null: main.queue_free(); return
	ok(d.to_global(Vector3.ZERO).distance_to(t.to_global(Vector3(-0.11, 50.54, -2.20))) < 0.002, "the desk stands at %s" % t.to_local(d.global_position)); ok(t.panels.get("boss_incidents") == d.screens.boss_incidents, "the tower does not know the screens")
	# a real person sits down, rolls out and gets up again
	p.go_to_position(&"BOSS"); await frames(110); var c: TowerChair = t.chairs[&"BOSS"]; p.sit(c); await frames(110); ok(p.seated == c, "nobody sits in the chair"); var eye: Vector3 = p.camera.global_position
	ok(absf(p.global_position.y - Airport.TOWER_POS.y - 50.54) < 0.03, "the feet are at %.2f" % (p.global_position.y - Airport.TOWER_POS.y)); ok(eye.distance_to(t.seat_transform(&"BOSS", true).origin) < 0.06, "the head is at %s" % t.to_local(eye))
	var from := p.global_position; p.auto_move = Vector2(0, -1); await frames(60); p.auto_move = Vector2.ZERO; await frames(40); print("  the chair rolls out %.2f m" % from.distance_to(p.global_position)); ok(from.distance_to(p.global_position) > 0.30, "the chair rolls out only %.2f m" % from.distance_to(p.global_position)); ok(p.seated == c, "rolling made him stand up"); p.stand_up(); await frames(110)
	# everything on the desk from the chair: aim at it, and the game's own aiming must find it
	p.set_process(false); p.set_physics_process(false); p.global_position = t.to_global(Vector3(0, 300, 0)); eye = t.seat_transform(&"BOSS", true).origin; var sit: Node = c.get_node("Sit"); c.collision_layer = 0; sit.collision_layer = 0; await frames(3)
	var all := []; for n in d.find_children("*", "StaticBody3D", true, false): if n is Interactable and n.enabled: all.append(n)
	print("  %d things to use on the desk" % all.size()); ok(all.size() >= 24, "only %d things to use" % all.size())
	for n: Interactable in all:
		var at := middle(n); var got := looks_at(eye, at); ok(eye.distance_to(at) < 2.4, "%s is %.2f m away" % [n.name, eye.distance_to(at)])
		if got != n: var hit := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (at - eye) * 1.2, 1 | 4 | 8)); ok(false, "%s cannot be reached from the chair: %s" % [n.name, "nothing there" if hit.is_empty() else "%s/%s" % [hit.collider.get_parent().name, hit.collider.name]])
	for id: String in d.screens:                                   # every screen: the middle and the corners
		var s: PanelScreen = d.screens[id]
		for q in [Vector2.ZERO, Vector2(-0.47, -0.45), Vector2(0.47, -0.45), Vector2(-0.47, 0.45), Vector2(0.47, 0.45)]:
			var at: Vector3 = s.to_global(Vector3(q.x * s.size_m.x, q.y * s.size_m.y, 0)); var hit := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (at - eye) * 1.2, 1 | 4 | 8)); ok(not hit.is_empty() and hit.collider.has_meta("panel") and hit.collider.get_meta("panel") == s, "%s %s is hidden by %s" % [id, q, "nothing" if hit.is_empty() else hit.collider.get_parent().name])
	# over the desk: both runways from end to end, as far as they lie in front
	for pair: String in Airport.PAIRS:
		var r: Dictionary = Airport.PAIRS[pair]; var free := 0; var n := 0
		for i in 25: var at := Vector3(lerpf(r.x0, r.x1, i / 24.0), 0.0, r.z); n += 1; var far := eye + (at - eye).normalized() * 3.0; if d.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, far, 4 | 8)).is_empty(): free += 1
		print("  runway %s: %d of %d points lie free over the desk" % [pair, free, n]); ok(free == n, "the desk hides %d of %d points of %s" % [n - free, n, pair])
	await _without_boss(d); await _with_boss(d)
	main.queue_free(); await tree.process_frame

# ================================================================== every switch does something
func _without_boss(d: BossDeskTop) -> void:
	ok(BossMode.brain == null, "a brain without boss mode"); var c := d.controls; var u: Building = Game.building
	await press(c.scene3); ok(t.lamp_mode == "red" and t.room_level.cab == 0.0, "scene red"); await press(c.scene0); ok(t.room_level.cab == 1.0, "scene day")
	c.dim._change(0.3); ok(absf(d.dim - 0.3) < 0.01 and absf(d.screens.boss_sky.bright - 0.3) < 0.01, "brightness of the desk"); c.dim._change(0.7)
	ok(not c.close_n.value, "27R starts closed"); c.close_n._change(true); ok(Sim.closed_runways.has("09L/27R"), "the key does not close 27R"); c.close_n._change(false); ok(not Sim.closed_runways.has("09L/27R"), "the key does not open 27R")
	c.close_s._change(true); ok(Sim.closed_runways.has("09R/27L"), "the key does not close 27L"); c.close_s._change(false); ok(Sim.closed_runways.is_empty(), "still closed: %s" % Sim.closed_runways)
	for i in 6: c.lights._change(i); ok(int(Game.lighting.rwy["09L/27R"]) == i and int(Game.lighting.rwy["09R/27L"]) == i, "lights step %d: %s" % [i, Game.lighting.rwy])
	# covers: nothing happens before they are open
	for k: String in d.lids: ok(not c[k].enabled, "%s works under its cover" % k); d.lift_lid(k, true); ok(c[k].enabled, "%s stays locked" % k)
	await press(c.fuel_stop); ok(Game.field.fuel_stop, "fuel stop"); await press(c.fuel_stop); ok(not Game.field.fuel_stop, "the pumps stay off")
	c.crash_alarm.use_at(); ok(d.crash(), "crash alarm"); c.crash_alarm.use_at(); ok(not d.crash(), "the crash alarm stays on")
	c.evacuate.use_at(); ok(not d.evacuated(), "everybody out without asking"); c.evacuate._grace = 0.0; c.evacuate.poll(false); c.evacuate.use_at(); ok(d.evacuated(), "nobody goes out"); c.evacuate.use_at(); ok(not d.evacuated(), "they stay out")
	for k: String in d.lids: d.lift_lid(k, false); ok(not c[k].enabled, "%s stays unlocked" % k)
	await press(c.gen1); ok(u.gen_mode == "RUN" and u.gen != Building.Gen.OFF, "generator 1: %s" % u.gen_mode); await press(c.gen2); ok(u.gen2_mode == "RUN" and u.gen2 != Building.Gen.OFF, "generator 2: %s" % u.gen2_mode); await press(c.gen_auto); ok(d.gens_auto(), "auto")
	await press(c.mic_fire); ok(d.channel == "fire" and c.mic_fire.lamp.call() == "green", "microphone"); await press(c.mic_fire); ok(d.channel == "", "the microphone stays on")
	await press(c.quiet); ok(d.quiet, "quiet"); await press(c.quiet); ok(not d.quiet, "quiet stays")
	var ph: BossTelephone = d.phones.phone_1; ph.toggle(); ok(ph.up, "the handset stays down"); d.phones.red_line.toggle(); ok(d.phones.red_line.up and not ph.up, "two handsets at one ear"); d.phones.red_line.toggle()
	# its own breaker: the screens go dark, the telephones stay
	u.set_breaker("desk_boss", false); u.step(0.1); ok(not d.alive() and u.screen("boss_incidents").state == "dark", "the breaker of the desk"); u.set_breaker("desk_boss", true); u.step(0.1); ok(d.alive(), "the desk stays dark")
	var on: bool = d.lamp_on; d.controls.lamp.use(null); ok(d.lamp_on != on, "reading lamp"); d.controls.lamp.use(null)

func _with_boss(d: BossDeskTop) -> void:
	Game.start_shift(BossMode.config({"seed": 5, "hour": 18.0})); await frames(6); Sim.running = false; var b := BossMode.brain; ok(b != null, "boss mode gives no brain"); if b == null: return
	for i in 4: await tree.process_frame
	var c := d.controls
	c.close_n._change(true); ok(Sim.closed_runways.has("09L/27R"), "boss: 27R stays open"); c.close_n._change(false); ok(not Sim.closed_runways.has("09L/27R"), "boss: 27R stays closed: %s" % Sim.closed_runways)
	d.lift_lid("crash_alarm", true); c.crash_alarm.use_at(); ok(b.desk.alarm_level == 2, "boss: crash alarm"); c.crash_alarm.use_at(); ok(b.desk.alarm_level == 0, "boss: stand down"); d.lift_lid("crash_alarm", false)
	d.lift_lid("evacuate", true); c.evacuate.use_at(); ok(not b.desk.evacuated, "boss: out without asking"); c.evacuate._grace = 0.0; c.evacuate.poll(false); c.evacuate.use_at(); ok(b.desk.evacuated, "boss: nobody goes"); c.evacuate.use_at(); ok(not b.desk.evacuated, "boss: they stay out"); d.lift_lid("evacuate", false)
	# somebody calls on every line: the right telephone rings, shows the name, is answered and put down again
	b.phones._wait.clear()
	for q: Array in [["center", "red_line"], ["airline", "phone_1"], ["terminal", "phone_2"]]:
		var ph: BossTelephone = d.phones[q[1]]; ok(ph.call_().is_empty(), "%s: a ghost calls" % q[1]); b.phones._wait.append({"id": 900 + ph.get_index(), "who": q[0], "about": "wants to know something", "text": "Can you hear me?", "t": b.time, "opts": []}); await tree.process_frame
		ok(not ph.call_().is_empty(), "%s does not ring" % q[1]); ok(d.controls.call_lamp._read.call() != "off", "the call lamp stays dark"); ph._state(0.2); if ph.line != "red": ok(ph.who.text != "" and ph.who.text != "OUTSIDE" and ph.who.text != "INSIDE", "%s shows no name" % q[1])
		var r := ph.lift(); ok(r.get("ok", false) or not ph.talk.is_empty(), "%s: %s" % [q[1], r]); ok(b.phones.waiting().is_empty(), "%s still waits" % q[1]); ph.put_down(); ok(not ph.up, "%s stays up" % q[1])
	for id in b.desk.channels().map(func(x: Dictionary) -> String: return x.id): ok(d.controls.has("mic_" + id), "no key for the channel " + id)
	BossMode.stop()
