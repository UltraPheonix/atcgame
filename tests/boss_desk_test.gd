extends RefCounted
## The boss desk (boss/desk_top.gd, tools/make_boss_desk.py): everything stands where BOSS_DESK.md wants it, can be read, reached and used from the chair, hides nothing, and
## every switch really does something, with and without boss mode. First the desk alone, then in the tower with a player in the chair (skip with --alone).
## In the real cab with a running evening of boss mode: --cab --out=DIR [--hour=16.5] [--wait=400] [--shots=seat,down,room]
## With a display also pictures of the desk alone:  xvfb-run -a godot --path . --rendering-method forward_plus --resolution 1600x900 res://tests/runner.tscn -- --suite=boss_desk --out=DIR [--shots=seat,wood] [--night]
var fails := []
var tree: SceneTree
var a := {}
func ok(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop() as SceneTree; await tree.process_frame; RenderingServer.render_loop_enabled = false
	if a.has("cab"): await _cab(); RenderingServer.render_loop_enabled = true; return fails
	await _alone()
	if not a.has("out") and not a.has("alone"): await _in_the_tower()
	RenderingServer.render_loop_enabled = true; return fails

# ================================================================== the desk alone
func _alone() -> void:
	var st := Node3D.new(); tree.root.add_child(st); var d := BossDeskTop.new(); st.add_child(d); d.transform = Transform3D.IDENTITY
	for i in 4: await tree.process_frame
	ok(d.screens.size() == 12, "%d screens of 12" % d.screens.size()); ok(d.phones.size() == 3, "phones"); ok(d.lids.size() == 3, "covers")
	for k in ["scene", "dim", "evacuate", "mic_all", "mic_technicians", "report", "volume", "close_n", "close_s", "lamp_n", "lamp_s", "crash_alarm", "quiet", "call_lamp", "fuel_stop", "lights", "gen1", "gen2", "gen_auto", "lamp", "book", "mug"]: ok(d.controls.has(k), "nothing called " + k)
	for id: String in d.screens: var z: Array = BossDeskPlaces.SIZES[id]; ok(d.screens[id].size_m.is_equal_approx(Vector2(z[0], z[1])), "%s: the glass is %s, its place is %s" % [id, d.screens[id].size_m, z])
	# every control stands inside the frame of its group and none touches another; nothing reaches a screen
	var used := {}; var count := 0
	for q: Array in everything(d):
		count += 1 if q[1] is Hw else 0; if q[0] == "bright": continue
		var g: String = q[0]; var n: Node3D = q[1]; var r := room_of(d, g, n); var f := Rect2(-BossDeskPlaces.GROUPS[g][1] * 0.5, -BossDeskPlaces.GROUPS[g][2] * 0.5, BossDeskPlaces.GROUPS[g][1], BossDeskPlaces.GROUPS[g][2]).grow(-BossConsole.FRAME - 0.0010)
		ok(f.encloses(r), "%s: %s leaves the frame: %s in %s" % [g, n.name, r, f])
		for o in used.get(g, []): ok(not (o[1] as Rect2).grow(0.0012).intersects(r.grow(0.0012)), "%s: %s touches %s" % [g, n.name, o[0]])
		used.get_or_add(g, []).append([n.name, r])
	print("  %d controls on the console, and %d telephones" % [count, d.phones.size()]); ok(count >= 60 and count <= 78, "%d controls" % count)
	for id: String in d.screens: ok(d.screens[id].strip is BossConsole.Group or d.screens[id].strip is BossConsole.Link, "%s still has a metal strip" % id)
	if DisplayServer.get_name() != "headless" and a.has("out"): await _pictures(st, d)
	st.queue_free(); await tree.process_frame

## [group, control] of the whole console
func everything(d: BossDeskTop) -> Array:
	var out := []
	for g: String in d.console.groups: for k in d.console.groups[g].items: out.append([g, d.console.groups[g].items[k]])
	for k: String in d.controls:
		var n: Node3D = d.controls[k]; if not n is Hw and not n is HwLamp: continue
		var best := ""; for g: String in BossDeskPlaces.GROUPS: var l: Vector3 = d.console.place(g).affine_inverse() * n.position; if absf(l.z) < 0.01 and absf(l.x) < BossDeskPlaces.GROUPS[g][1] * 0.5 and absf(l.y) < BossDeskPlaces.GROUPS[g][2] * 0.5: best = g
		out.append([best if best != "" else "bright", n])
	return out
## The room it takes on its plate, lettering included
func room_of(d: BossDeskTop, g: String, n: Node3D) -> Rect2:
	var l: Vector3 = d.console.place(g).affine_inverse() * n.position if n.get_parent() == d.console else n.position; var k := n.scale.x
	if n is Hw and n.look.has_meta("rect"): var r: Rect2 = n.look.get_meta("rect"); return Rect2(r.position * k + Vector2(l.x, l.y), r.size * k)
	return Rect2(Vector2(l.x, l.y) - n.size * k * 0.5, n.size * k)

# ================================================================== pictures
const SHOTS := {"seat": [Vector3(0, 1.41, 0), Vector3(0, 0.9437, -1.0), 72.0], "down": [Vector3(0, 1.25, -0.10), Vector3(0, 0.735, -0.60), 60.0], "front": [Vector3(0, 1.36, 0.10), Vector3(0, 0.76, -0.62), 50.0], "left": [Vector3(0, 1.36, 0), Vector3(-0.70, 0.74, -0.26), 52.0], "right": [Vector3(0, 1.36, 0), Vector3(0.70, 0.74, -0.26), 52.0],
	"close": [Vector3(-0.02, 1.02, -0.22), Vector3(-0.08, 0.745, -0.60), 44.0], "close_l": [Vector3(-0.36, 1.04, -0.02), Vector3(-0.62, 0.735, -0.28), 48.0], "close_r": [Vector3(0.36, 1.04, -0.02), Vector3(0.62, 0.735, -0.28), 48.0], "phones": [Vector3(0.45, 1.05, 0.14), Vector3(0.82, 0.75, -0.18), 46.0],
	"room": [Vector3(1.55, 1.75, 1.75), Vector3(-0.02, 0.72, -0.62), 46.0], "back": [Vector3(-1.9, 1.35, -2.9), Vector3(0, 0.55, -0.75), 46.0], "side": [Vector3(-2.05, 1.25, 0.95), Vector3(-0.15, 0.62, -0.55), 44.0]}
func _pictures(st: Node3D, d: BossDeskTop) -> void:
	var night := a.has("night"); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_SKY; var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); var f := 0.05 if night else 1.0
	pm.sky_top_color = Color(0.42, 0.50, 0.60) * f; pm.sky_horizon_color = Color(0.80, 0.82, 0.84) * f; pm.ground_bottom_color = Color(0.16, 0.13, 0.10) * f; pm.ground_horizon_color = Color(0.32, 0.29, 0.25) * f; pm.sun_angle_max = 0.0; sk.sky_material = pm; e.sky = sk
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.25; e.glow_enabled = true; e.glow_intensity = 0.25; we.environment = e; st.add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(9, 9); fl.mesh = pl; var wm := StandardMaterial3D.new(); wm.albedo_texture = load("res://assets/tower/oak_a.png"); wm.uv1_scale = Vector3(7, 7, 7); wm.albedo_color = Color(0.62, 0.52, 0.44) * f; wm.roughness = 0.6; wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fl.material_override = wm; fl.position.y = -0.002; st.add_child(fl)
	if night: d.set_meta("night", true)
	HwKit.light(Vector3(0.62, 0.68, 0.76) * f, Vector3(0.30, 0.27, 0.22) * (0.25 if night else 1.0), Vector3(0.8, 0.62, 0.42) * 0.5)
	var cam := Camera3D.new(); cam.near = 0.02; st.add_child(cam); cam.make_current(); for i in 30: await tree.process_frame
	for q: Array in everything(d): q[1].poll()
	for n: String in (a.get("shots", ",".join(SHOTS.keys())) as String).split(","):
		var s: Array = SHOTS[n]; cam.fov = s[2]; cam.position = s[0]; cam.look_at(s[1]); RenderingServer.render_loop_enabled = true
		for i in 5: await tree.process_frame
		await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/desk_%s%s.png" % [a.out, n, "_night" if night else ""]); print("picture ", n); RenderingServer.render_loop_enabled = false

## The real cab, day or night, with real light: from the chair, bowed over the console, from behind the chair
func _cab() -> void:
	if DisplayServer.get_name() == "headless": return
	if a.has("q"): Settings.data["gfx/preset"] = a.q
	var main: Node3D = load("res://core/main.gd").new(); main.args = {"mods": a.get("mods", "world,airfield,aircraft,tower,systems,field,interior,player,boss")}; tree.root.add_child(main); for i in 6: await tree.process_frame
	BossMode.demo(float(a.get("wait", "400")), {"seed": 3, "boss_bot": a.get("bot", "trust"), "hour": float(a.get("hour", "16.5"))}); Sim.running = false; p = Game.player; t = Game.tower; for i in 60: await tree.process_frame
	p.go_to_position(&"BOSS"); for i in 90: await tree.process_frame
	var c: TowerChair = t.chairs[&"BOSS"]; p.sit(c); for i in 90: await tree.process_frame
	print("in the chair: ", p.seated == c, ", open: ", BossMode.brain.incidents.open().size())
	var cam := Camera3D.new(); cam.near = 0.03; cam.far = 90000.0; main.add_child(cam)
	for n: String in (a.get("shots", "seat,down,room") as String).split(","):
		p.set_bow(n == "down"); for i in 60: await tree.process_frame
		if n == "room": cam.fov = 60.0; cam.global_position = t.to_global(Vector3(-0.11 + 1.45, 50.54 + 1.85, -2.20 + 1.55)); cam.look_at(t.to_global(Vector3(-0.21, 50.54 + 0.80, -2.20 - 0.80)))
		elif n == "whole": cam.fov = 74.0; cam.global_position = t.to_global(Vector3(-0.11, 50.54 + 1.72, -2.20 + 1.45)); cam.look_at(t.to_global(Vector3(-0.11, 50.54 + 0.86, -2.20 - 0.80)))      # straight from behind the chair, the whole desk
		else: cam.fov = p.camera.fov; cam.global_transform = p.camera.global_transform
		cam.make_current(); RenderingServer.render_loop_enabled = true; for i in int(a.get("frames", "5")): await tree.process_frame; cam.make_current()
		await RenderingServer.frame_post_draw; tree.root.get_texture().get_image().save_png("%s/cab_%s_%s.png" % [a.out, n, a.get("hour", "16.5")]); print("picture cab ", n, " fov ", cam.fov); RenderingServer.render_loop_enabled = false
	main.queue_free(); await tree.process_frame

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
	print("  %d things to use on the desk" % all.size()); ok(all.size() >= 70, "only %d things to use" % all.size())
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
	await _looks_down(d, eye); await _without_boss(d); await _with_boss(d); await _leans_in(d)
	main.queue_free(); await tree.process_frame

# ================================================================== the look down at the desk (C), E, Q, 1 to 6
func on_screen(at: Vector3) -> Vector2:
	if p.camera.is_position_behind(at): return Vector2.INF
	return p.camera.unproject_position(at) / Vector2(p.get_viewport().get_visible_rect().size)
func key(code: int) -> void: var e := InputEventKey.new(); e.physical_keycode = code; e.keycode = code; e.pressed = true; p._key(e); var u := e.duplicate(); u.pressed = false; p._key(u)

func _looks_down(d: BossDeskTop, eye: Vector3) -> void:
	# from the chair: how much of the picture the console takes, and how large its letters are at 1080 lines
	var seat: Transform3D = t.seat_transform(&"BOSS", true); var fov := float(Settings.get_v("gfx/fov")); var far := d.to_global(d.console.at("people", -0.18, 0.07).origin).distance_to(eye); var near := d.to_global(d.console.at("incidents", 0, 0).origin).distance_to(eye)
	print("  names of the groups from the chair: %.1f to %.1f pixels of 1080 at %d degrees" % [BossConsole.TITLE / far * 540.0 / tan(deg_to_rad(fov * 0.5)), BossConsole.TITLE / near * 540.0 / tan(deg_to_rad(fov * 0.5)), int(fov)])
	p.seated = t.chairs[&"BOSS"]; p.yaw = 0.0; key(KEY_C); ok(p.bow, "C does not look down"); if not p.bow: p.seated = null; return
	var seen := {}; var all := everything(d); var low := 9.0; var top := 9.0
	for at in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		p.bow_at = at; p._bow_now = at; p._cam_t = 1.0; p._camera(0.0); await tree.physics_frame
		if at == 0.0:
			var g := on_screen(d.screens.boss_incidents.to_global(Vector3(0, -d.screens.boss_incidents.size_m.y * 0.5, 0))); var f := on_screen(d.to_global(d.console.at("runways", 0, -0.068).origin)); low = g.y; top = f.y; print("  looking down: the glass ends at %d %%, the console reaches down to %d %% of the picture" % [roundi(g.y * 100.0), roundi(f.y * 100.0)])
			print("  names of the groups: %.1f pixels of 1080" % (BossConsole.TITLE / d.to_global(d.console.at("incidents", 0, 0.078).origin).distance_to(p.camera.global_position) * 540.0 / tan(deg_to_rad(p.camera.fov * 0.5))))
		for q: Array in all:
			var n: Node3D = q[1]; var c := middle(n); var s := on_screen(c); if s == Vector2.INF or not Rect2(0.02, 0.02, 0.96, 0.96).has_point(s): continue
			var from: Vector3 = p.camera.global_position; var hit := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (c - from) * 1.2, 1 | 4 | 8)); if not hit.is_empty() and (hit.collider == n or n.is_ancestor_of(hit.collider)): seen[n] = true
			for dx: float in [-0.006, 0.006]:             # and not only its very middle: whoever aims at its edge must not press the neighbour
				var c2 := c + n.global_basis.x.normalized() * dx; var h2 := t.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (c2 - from) * 1.2, 1 | 4 | 8)); if not h2.is_empty() and h2.collider is Hw and h2.collider != n and not n.is_ancestor_of(h2.collider): seen["%d %s" % [n.get_instance_id(), dx]] = str(h2.collider.name)
				else: seen["%d %s ok" % [n.get_instance_id(), dx]] = true
			if not seen.has(n): seen[str(n.get_instance_id())] = "%.1f %s %s" % [at, s, "nothing" if hit.is_empty() else str(hit.collider.name)]
	for q: Array in all: for dx: float in [-0.006, 0.006]: var k := "%d %s" % [q[1].get_instance_id(), dx]; ok(not seen.has(k) or seen.has(k + " ok"), "%s/%s: a click %+d mm beside its middle goes to %s" % [q[0], q[1].name, roundi(dx * 1000.0), seen.get(k, "")])
	for q: Array in all: if not d.lids.has(d.controls.find_key(q[1])): ok(seen.has(q[1]), "%s/%s is not to be had while looking down: %s" % [q[0], q[1].name, seen.get(str(q[1].get_instance_id()), "out of sight")])
	ok(low < 0.36, "the screens reach down to %.2f of the picture" % low); ok(top - low > 0.36, "the console is only %.2f of the picture" % (top - low))
	p.bow_at = 0.0; p._bow_now = 0.0; p._camera(0.0); await tree.physics_frame
	var h: Hw = d.console.control("incidents", "pick"); p._thing = h; var was: float = h.value; key(KEY_E); ok(h.value > was, "E does not turn the big knob"); key(KEY_Q); key(KEY_Q); ok(h.value < was, "Q does not turn it back")
	key(KEY_S); ok(not p.bow, "S does not look up again"); key(KEY_C); p.step_back(); ok(not p.bow and p.seated != null, "Escape does not look up"); p.seated = null

## Leaning into a screen: E, Q and the wheel turn the knob of its group, 1 to 6 press its keys
func _leans_in(d: BossDeskTop) -> void:
	for g: String in d.console.groups:
		var q: BossConsole.Group = d.console.groups[g]; p.focused_panel_id = q.panel.id; p._cam_t = 1.0; p._thing = null
		if q.hint != "":
			var h: Hw = q.control(q.hint); var v: Variant = h.value; key(KEY_E); if Hw.same(v, h.value): key(KEY_Q)
			ok(not Hw.same(v, h.value), "%s: E and Q do not turn %s" % [g, q.hint]); ok(p.focused_panel_id == q.panel.id, "%s: E left the screen" % g); ok(p._prompt() != "", "%s: nothing says what E and Q do" % g)
			v = h.value; var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_WHEEL_DOWN; e.pressed = true; e.position = p.get_viewport().get_visible_rect().size * 0.5; p._camera(0.0); p._focus_button(e); if Hw.same(v, h.value): e.button_index = MOUSE_BUTTON_WHEEL_UP; p._focus_button(e)
			ok(not Hw.same(v, h.value) or p.takes_wheel(q.panel), "%s: the wheel does not turn %s" % [g, q.hint])
		for i in q.keys.size(): var k: Hw = q.control(q.keys[i]); HwHub.heard.clear(); key(KEY_1 + i); ok(not HwHub.heard.is_empty(), "%s: key %d does not press %s" % [g, i + 1, q.keys[i]]); if k.pressed: k.release()
		var x: Transform3D = q.panel.focus_transform(46.0, 16.0 / 9.0, 0.93); print("  leaning into %s: one pixel of the glass is %.2f pixels of 1080" % [g, q.panel.size_m.y / q.panel.res.y / x.origin.distance_to(q.panel.global_position) * 540.0 / tan(deg_to_rad(23.0))])
	p.focused_panel_id = ""

# ================================================================== every control does something, or says why not
var told := []
func world(d: BossDeskTop) -> String:
	var h := d.hand; var u: Building = Game.building; var m: Dictionary = h.camera.duplicate()
	var o := [h.row().get("controls", []), h.question().get("id", -1), h.incident().get("id", 0), h.person, h.plane, h.stand, h.system, h.bar, h.shift_min, h.people_page, h.gates_page, h.systems_page, h.hours, h.sky, h.airport, m, d.channel, d.quiet, d.dim, d.volume, d.crash(), d.evacuated(), Sim.closed_runways.keys(), Game.lighting, Game.field.fuel_stop, u.gen_mode, u.gen2_mode, BossDeskTop.interior().scene if BossDeskTop.interior() != null else ""]
	return var_to_str(o)
func work(d: BossDeskTop, q: Array) -> void:
	var n: Hw = q[1]; var k: Variant = d.controls.find_key(n); if d.lids.has(k): d.lift_lid(k, true)
	var was := world(d); told.clear(); n._grace = 0.0; n.poll(false); HwHub.heard.clear()
	if n is DeskStick: n.lean(Vector2(1, 0.5)); for i in 12: n._process(0.05)
	elif n.dial():
		if not n.turn(1): n.turn(-1)
	else:
		n.use_at(); if n.pressed: n.release()
	ok(not HwHub.heard.is_empty(), "%s/%s makes no sound" % [q[0], n.name]); ok(world(d) != was or not told.is_empty(), "%s/%s does nothing and says nothing" % [q[0], n.name]); ok(n.prompt != "" and n.describe() != "", "%s/%s has no words" % [q[0], n.name])
	for x: String in told: ok(x.length() < 140 and x != "", "%s/%s says too much: %s" % [q[0], n.name, x])
	if n.kind == "mushroom" and n.value: n._grace = 0.0; n.use_at()
	if n.kind in ["key", "button_latch"] and n.value: n._grace = 0.0; n.use_at(); if n.pressed: n.release()          # as it was
	if d.lids.has(k): d.lift_lid(k, false)
func _all_work(d: BossDeskTop, when: String) -> void:
	var hear := func(x: String, _k: String) -> void: told.append(x)
	var talk := func(_w: String, x: String, _h: String) -> void: told.append(x)
	Bus.toast.connect(hear); d.spoken.connect(talk); var n := 0
	for q: Array in everything(d): if q[1] is Hw: await work(d, q); n += 1
	Bus.toast.disconnect(hear); d.spoken.disconnect(talk); print("  %d controls worked %s" % [n, when]); d.channel = ""; d.quiet = false; d._sure.clear(); Sim.closed_runways.clear(); if Game.field.fuel_stop: Game.field.set_fuel_stop(false)

func _without_boss(d: BossDeskTop) -> void:
	ok(BossMode.brain == null, "a brain without boss mode"); await _all_work(d, "without boss mode"); var c := d.controls; var u: Building = Game.building
	c.scene._change(3); await tree.process_frame; ok(t.lamp_mode == "red" and t.room_level.cab == 0.0, "scene red"); c.scene._change(0); await tree.process_frame; ok(t.room_level.cab == 1.0, "scene day")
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
	var c := d.controls; await _console_with_boss(d, b)
	c.close_n._change(true); ok(Sim.closed_runways.has("09L/27R"), "boss: 27R stays open"); c.close_n._change(false); ok(not Sim.closed_runways.has("09L/27R"), "boss: 27R stays closed: %s" % Sim.closed_runways)
	d.lift_lid("crash_alarm", true); c.crash_alarm.use_at(); ok(b.desk.alarm_level == 2, "boss: crash alarm"); c.crash_alarm.use_at(); ok(b.desk.alarm_level == 0, "boss: stand down"); d.lift_lid("crash_alarm", false)
	d.lift_lid("evacuate", true); c.evacuate.use_at(); ok(not b.desk.evacuated, "boss: out without asking"); c.evacuate._grace = 0.0; c.evacuate.poll(false); c.evacuate.use_at(); ok(b.desk.evacuated, "boss: nobody goes"); c.evacuate.use_at(); ok(not b.desk.evacuated, "boss: they stay out"); d.lift_lid("evacuate", false)
	# somebody calls on every line: the right telephone rings, shows the name, is answered and put down again
	b.phones._wait.clear()
	for q: Array in [["center", "red_line"], ["airline", "phone_1"], ["terminal", "phone_2"]]:
		var ph: BossTelephone = d.phones[q[1]]; ok(ph.call_().is_empty(), "%s: a ghost calls" % q[1]); b.phones._wait.append({"id": 900 + ph.get_index(), "who": q[0], "about": "wants to know something", "text": "Can you hear me?", "t": b.time, "opts": []}); await tree.process_frame
		ok(not ph.call_().is_empty(), "%s does not ring" % q[1]); ok(d.controls.call_lamp._read.call() != "off", "the call lamp stays dark"); ph._state(0.2); if ph.line != "red": ok(ph.who.text != "" and ph.who.text != "OUTSIDE" and ph.who.text != "INSIDE", "%s shows no name" % q[1])
		var r := ph.lift(); ok(r.get("ok", false) or not ph.talk.is_empty(), "%s: %s" % [q[1], r]); ok(b.phones.waiting().is_empty(), "%s still waits" % q[1]); ph.put_down(); ok(not ph.up, "%s stays up" % q[1])
	await _all_work(d, "with boss mode")
	for id in b.desk.channels().map(func(x: Dictionary) -> String: return x.id): ok(d.controls.has("mic_" + id), "no key for the channel " + id)
	BossMode.stop()

## A real case through the knobs and keys of the console: pick it, see the lamp, press the key, somebody goes.
func _console_with_boss(d: BossDeskTop, b: BossBrain) -> void:
	var g := d.console; var kinds := BossKinds.K.keys().filter(func(k: String) -> bool: return b.incidents.can(k)); var made := []
	for k: String in kinds: if made.size() < 3: var i: Dictionary = b.incidents.start(k); if not i.is_empty() and not b.incidents.orders(i.id).filter(func(o: Dictionary) -> bool: return o.ok).is_empty(): made.append(i)
	ok(made.size() == 3, "only %d cases to try" % made.size()); if made.is_empty(): return
	var pick: Hw = g.control("incidents", "pick"); var first: int = d.hand.incident().id; pick.turn(1); ok(d.hand.incident().id != first, "the big knob picks no other incident"); pick.turn(-1); ok(d.hand.incident().id == first, "and not back again")
	var i: Dictionary = d.hand.incident(); var l := d.hand.orders(); i.level = "worse"; i.waits = "you"; ok(not l.is_empty() and l[0].ok, "nothing to order"); if l.is_empty(): return
	for h: Hw in g.of("incidents").items.values(): h.poll()
	g._t = 0.0; g._process(0.01); ok(g.urgent != null, "no lamp asks for the eye"); print("  the lamp that pulses: %s, %s" % [g.urgent.name if g.urgent != null else "none", d.hand.order_words(0)])
	var orders := d.hand.orders(); var key1: Hw = g.control("incidents", "order1"); var before := var_to_str([i.owner, i.tasks.size(), i.story.size(), i.state]); key1.use_at(); key1.release(); var how := d.hand.said
	if before == var_to_str([i.owner, i.tasks.size(), i.story.size(), i.state]): key1.use_at(); key1.release()          # "Do you mean it?"
	ok(before != var_to_str([i.owner, i.tasks.size(), i.story.size(), i.state]), "key 1 (%s) changes nothing: %s" % [orders[0].label, how])
	# somebody asks something: the knob finds the question, the keys are its answers
	b.decisions.clear(); b.ask({"kind": "test", "team": "liaison", "who": "liaison", "via": "desk", "title": "Shall I?", "text": "Shall I?", "options": [{"id": "yes", "label": "Yes", "ok": true}, {"id": "no", "label": "No", "ok": true}], "by_itself": ""})
	for x in 12: if d.hand.question().is_empty(): pick.turn(1)
	ok(d.hand.question().get("title", "") == "Shall I?", "the knob does not find the question"); ok(d.hand.orders().size() == 2, "%d answers" % d.hand.orders().size()); g.control("incidents", "order2").use_at(); g.control("incidents", "order2").release(); ok(b.decisions.is_empty(), "key 2 does not answer"); ok(d.hand.question().is_empty() and not d.hand.incident().is_empty(), "the question stays in the hand")
	# an order stays on its key even when it cannot be given any more
	var ids := d.hand.orders().map(func(o: Dictionary) -> String: return o.id); d.hand._kept.clear(); await tree.process_frame; ok(ids == d.hand.orders().map(func(o: Dictionary) -> String: return o.id), "the orders wander from key to key")
	# one lamp pulses, never two
	var n := 0; for q: Array in everything(d): if q[1] is Hw and q[1] == g.urgent: n += 1
	ok(n <= 1, "%d lamps pulse" % n)
	# a plane to another stand, a system on auto, a job pushed ten minutes
	var visit := d.hand.visit(); if not visit.is_empty() and d.hand.stand != "": var st: String = visit.stand; for x in 2: if b.gates.visit(d.hand.plane).get("stand", "") == st: await press(g.control("gates", "confirm"))
	for x in 3: g.control("systems", "pick").turn(1)
	ok(d.hand.system != "", "no system in the hand"); g.control("next", "pick").turn(1)
	if not d.hand.bar_now().is_empty(): var t0: float = d.hand.bar_now().t0; await press(g.control("next", "later")); ok(absf(d.hand.bar_now().t0 - t0 - 600.0) < 5.0, "Later does not push the bar"); await press(g.control("next", "confirm")); await press(g.control("next", "confirm")); ok(b.upkeep.slots.any(func(q: Dictionary) -> bool: return absf(q.t0 - t0 - 600.0) < 40.0), "Confirm plans nothing: %s" % d.hand.said)
