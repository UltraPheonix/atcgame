extends RefCounted
## Light and lens: the tone curve and its way back for the screens, shadows, haze, lamps on the apron, the angle of view, the look at an aircraft,
## and the crash alarm that sends the engines.
var f := []
var tree: SceneTree
func ok(c: bool, what: String) -> void: if not c: f.append(what)

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	_tone(); _shadows(); await _haze(); _lamps()
	var main: Node3D = load("res://core/main.gd").new(); tree.root.add_child(main)
	for m in ["world", "airfield", "aircraft"]: if main.mods.has(m): main.mods[m].queue_free(); main.mods.erase(m)
	Game.world = null
	for i in 6: await tree.process_frame
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.5}); await _wait(10)
	_contacts(); await _lens(); await _alarm()
	main.queue_free(); await tree.process_frame
	return f

func _wait(n: int) -> void: for i in n: await tree.physics_frame

# ------------------------------------------------------------------ the curve
func _tone() -> void:
	var s := FileAccess.get_file_as_string("res://core/tone.gdshaderinc"); var num := RegEx.create_from_string("const float tone_(\\w+) = ([0-9.]+)"); var seen := {}
	for m in num.search_all(s): seen[m.get_string(1)] = float(m.get_string(2))
	for q in [["exposure", WorldTone.EXPOSURE], ["contrast", WorldTone.CONTRAST], ["saturation", WorldTone.SATURATION], ["paper", WorldTone.PAPER]]: ok(is_equal_approx(seen.get(q[0], -1.0), q[1]), "the screens use another %s: %s and %s" % [q[0], seen.get(q[0]), q[1]])
	var mats := []; var n := RegEx.create_from_string("-?\\d+\\.\\d+")
	for m in RegEx.create_from_string("mat3\\((vec3\\([^)]*\\), vec3\\([^)]*\\), vec3\\([^)]*\\))\\)").search_all(s): mats.append(n.search_all(m.get_string(1)).map(func(x: RegExMatch) -> float: return float(x.get_string())))
	ok(mats.size() == 2, "%d matrices in tone.gdshaderinc" % mats.size())
	for i in mini(2, mats.size()):
		var t: Array = [WorldTone.OUT, WorldTone.IN][i]; var b := Basis(t[0], t[1], t[2]) * Basis(Vector3(mats[i][0], mats[i][1], mats[i][2]), Vector3(mats[i][3], mats[i][4], mats[i][5]), Vector3(mats[i][6], mats[i][7], mats[i][8]))
		ok(b.is_equal_approx(Basis.IDENTITY) or (b.x - Vector3.RIGHT).length() + (b.y - Vector3.UP).length() + (b.z - Vector3.BACK).length() < 0.001, "matrix %d of the screens does not undo the picture's: %s" % [i, b])
	for c in [[6, 7, 8], [16, 18, 20], [26, 29, 32], [60, 64, 70], [120, 120, 120], [160, 160, 160]]:
		var got := WorldTone.shown(WorldTone.light_for(Color8(c[0], c[1], c[2]))); ok(maxf(absf(got.r8 - c[0]), maxf(absf(got.g8 - c[1]), absf(got.b8 - c[2]))) <= 6 and (c[0] > 70 or absi(got.r8 - c[0]) <= 1), "grey %s arrives as %d,%d,%d" % [c, got.r8, got.g8, got.b8])
	var w := WorldTone.light_for(Color.WHITE); ok(w.r < 1.9 and WorldTone.shown(w).r8 in range(215, 232), "white: light %.2f arrives as %d" % [w.r, WorldTone.shown(w).r8])
	print("  tone: 16,18,20 arrives as ", WorldTone.shown(WorldTone.light_for(Color8(16, 18, 20))).to_html(false), ", white needs light ", snappedf(w.r, 0.01))

func _shadows() -> void:
	var vp := SubViewport.new(); var env := Environment.new(); var a := DirectionalLight3D.new(); var b := DirectionalLight3D.new(); tree.root.add_child(vp); var was: Variant = Settings.data["gfx/preset"]
	for q in 4:
		Settings.data["gfx/preset"] = ["low", "medium", "high", "ultra"][q]; WorldGraphics.apply(vp, env, a, b); ok(env.ssil_enabled == (q >= 2), "bounce light at quality %d" % q)
		var m := a.directional_shadow_max_distance; ok(absf(a.directional_shadow_split_1 * m - (170.0 if q == 0 else 14.0)) < 0.1 and absf(a.directional_shadow_split_2 * m - 230.0) < 0.1 and absf(a.directional_shadow_split_3 * m - 600.0) < 0.1 and m > 700.0, "shadow steps at quality %d: %s of %d m" % [q, [a.directional_shadow_split_1, a.directional_shadow_split_2, a.directional_shadow_split_3], m])
	Settings.data["gfx/preset"] = was; vp.queue_free(); a.free(); b.free()

# ------------------------------------------------------------------ air
func _haze() -> void:
	var h0 := Sim.hour; var wx0 := Sim.wx; var s0 := Game.state; var w: Node3D = load("res://world/world.gd").new(); tree.root.add_child(w); await tree.process_frame
	ok(w.sun.directional_shadow_blend_splits, "shadows are hard as nails beyond 14 m: blend_splits is off")
	ok(is_equal_approx(w.env.tonemap_agx_contrast, WorldTone.CONTRAST) and is_equal_approx(w.env.tonemap_exposure, WorldTone.EXPOSURE) and is_equal_approx(w.env.adjustment_contrast, 1.0) and is_equal_approx(w.env.adjustment_saturation, WorldTone.SATURATION), "the picture has another tone curve than WorldTone")
	Game.state = Game.State.SHIFT; Sim.wx = WeatherState.from_preset("clear")
	for h in [8.0, 10.0, 12.0, 15.0, 17.5, 18.6, 19.0, 23.0]:
		Sim.hour = h; w._snap = true; w._process(0.2); var a: Vector3 = w.haze_away; var s: Vector3 = w.haze_sun; print("  haze %5.1f h  away %.3v  b/r %.2f   to the sun %.3v  b/r %.2f   sun energy %.2f" % [h, a, a.z / a.x, s, s.z / s.x, w.sun.light_energy])
		ok(a.is_finite() and s.is_finite() and a.x >= 0.0 and s.x >= 0.0, "haze at %.1f h is broken: %s %s" % [h, a, s]); if h < 18.3: ok(a.z >= a.x, "haze opposite the sun is brown at %.1f h: %s" % [h, a])
	Sim.wx = WeatherState.from_preset("fog"); Sim.hour = 9.0; w._snap = true; w._process(0.2); ok(w.haze_away.distance_to(w.haze_sun) < 0.02 * w.haze_sun.length(), "fog has two colours: %s %s" % [w.haze_away, w.haze_sun])
	Game.state = s0; Sim.hour = h0; Sim.wx = wx0; w.queue_free(); await tree.process_frame

# ------------------------------------------------------------------ lamps on the apron
func _light_at(b: AfBuildings, p: Vector3) -> float:
	var o := 0.0
	for s: SpotLight3D in b.floods:
		if not s.visible: continue
		var v := p - s.position; var r := v.length(); if r > s.spot_range: continue
		var c := cos(deg_to_rad(s.spot_angle)); var sc := maxf(-s.basis.z.dot(v / r), c); var nd := pow(r / s.spot_range, 4.0)
		o += s.light_energy * pow(maxf(0.0, 1.0 - nd), 2.0) * pow(r, -s.spot_attenuation) * (1.0 - pow(maxf(0.0001, (1.0 - sc) / (1.0 - c)), s.spot_angle_attenuation)) * maxf(0.0, -v.y / r)
	return o

func _lamps() -> void:
	var sg := AfSigns.new(); var lt := AfLights.new(AfLayout.new())
	var b := AfBuildings.new(sg, lt); tree.root.add_child(b.root); b.set_floods(1.0, 2)
	var at := {"aircraft": Vector3(-495, 0, 32), "between": Vector3(-516, 0, 32), "lane": Vector3(-495, 0, -60), "roof": Vector3(-495, 14, 66), "runway": Vector3(-495, 0, -400)}; var v := {}
	for k in at: v[k] = _light_at(b, at[k])
	print("  lamps ", v, "  shadows ", b.floods.filter(func(s: SpotLight3D) -> bool: return s.shadow_enabled).size())
	ok(v.aircraft > 0.45 and v.aircraft < 0.8, "light on an aircraft %.2f" % v.aircraft); ok(v.between / v.aircraft > 0.3 and v.between / v.aircraft < 0.6, "between two stands %.2f" % (v.between / v.aircraft))
	ok(v.lane / v.aircraft > 0.08 and v.lane / v.aircraft < 0.22, "on the taxi lane %.2f" % (v.lane / v.aircraft)); ok(v.roof < 0.02 * v.aircraft and v.runway < 0.01, "lamps light the roof (%.3f) or the runway (%.3f)" % [v.roof, v.runway])
	ok(b.floods.filter(func(s: SpotLight3D) -> bool: return s.shadow_enabled).size() == AfBuildings.SHADED, "masts with shadows at high"); b.set_floods(1.0, 1); ok(not b.floods.any(func(s: SpotLight3D) -> bool: return s.shadow_enabled), "shadows at medium")
	b.root.queue_free()

## Cups, telephones and bins: a patch under each, on the right level, and flat on what it stands on.
func _contacts() -> void:
	var all := TowerContacts.places(); var c: TowerContacts = Game.tower.get_node_or_null("Contacts"); ok(c != null and all.size() == 6, "contact patches are missing: %s" % [all.keys()]); if c == null: return
	for k: String in TowerContacts.FLOOR:
		var l: Array = all.get(k, []); ok(l.size() >= 25 and l.size() <= 70, "%d patches on level %s" % [l.size(), k])
		for q: Array in l: ok(q[1] > TowerContacts.FLOOR[k] - 0.05 and q[1] < TowerContacts.FLOOR[k] + 2.2 and q[3] < 0.85 and q[4] < 0.85 and absf(q[0]) < 9.0 and absf(q[2]) < 9.0, "a patch on level %s lies at %s" % [k, q])
	c._t = 0.0; c._process(0.1); ok(c.level == "12", "in the cab the patches of level '%s' show" % c.level)
	for id in Game.tower.chairs:
		var h: Node3D = Game.tower.chairs[id]; var fl: float = h.floor_y if h is FloorChair else 45.5 if Game.tower.to_local(h.global_position).y < 49.0 else 50.54 if id == &"BOSS" else 50.0
		ok(h.has_node("Contact") and absf(Game.tower.to_local(h.get_node("Contact").global_position).y - fl) < 0.03, "%s: no patch under the chair, or %.3f m off the floor" % [id, Game.tower.to_local(h.global_position).y - fl])

# ------------------------------------------------------------------ the eyes
func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e); Input.flush_buffered_events()

func _lens() -> void:
	var p := Game.player; var t := Game.tower; var set_: float = Settings.get_v("gfx/fov"); ok(set_ == 60.0 or Settings.data.has("gfx/fov"), "no lens")
	Settings.set_v("gfx/fov", 60.0); p.go_to_position(&"TWR"); await _wait(110); ok(absf(p.camera.fov - 60.0) < 0.1, "standing: lens %.1f" % p.camera.fov)
	p.sit(t.chairs[&"TWR"]); await _wait(100); var yaw0: float = p.yaw; p.pitch = -0.05; await _wait(40); ok(absf(p.camera.fov - 50.1) < 0.2, "in the chair, looking out: lens %.1f" % p.camera.fov)
	p.pitch = -0.45; await _wait(40); var win := p.get_viewport().get_visible_rect().size; ok(absf(p.camera.fov - rad_to_deg(2.0 * atan(tan(deg_to_rad(30.0)) * clampf(16.0 / 9.0 * win.y / win.x, 1.0, 1.2)))) < 0.1, "in the chair, looking at the screens: lens %.1f" % p.camera.fov); p.pitch = -0.05
	await _wait(480); var thr: Vector3 = Airport.RWY[Sim.rwy_config.arr[0]].thr; ok(absf(absf(rad_to_deg(wrapf(p.yaw, -PI, PI))) - 38.0) < 6.0, "a quiet head turned to %.0f degrees" % rad_to_deg(p.yaw))
	ok((p.camera.global_transform.affine_inverse() * thr).x * sin(yaw0 - p.yaw) >= 0.0, "it turned to the wrong side")
	var on_screen: bool = p.camera.is_position_in_frustum(thr); print("  chair: turned %.0f degrees, threshold in view: %s" % [rad_to_deg(p.yaw - yaw0), on_screen])
	# hold the key: the chosen aircraft is in the middle, let go: back again. Also from a screen
	Game.select(Sim.aircraft[0]); var ac: Aircraft = Sim.aircraft[0]; var b0: Basis = p.camera.global_basis
	for from in ["", "work_twr"]:
		if from != "": p.focus_panel(from); await _wait(60); b0 = p.camera.global_basis
		_key(KEY_V if from == "" else KEY_ALT, true); await _wait(60); var to: Vector3 = (ac.pos + Vector3(0, 3, 0) - p.camera.global_position).normalized(); ok(-p.camera.global_basis.z.dot(to) > 0.9995, "the look at the aircraft%s misses it by %.1f degrees" % [" from a screen" if from != "" else "", rad_to_deg(acos(clampf(-p.camera.global_basis.z.dot(to), -1, 1)))])
		_key(KEY_V if from == "" else KEY_ALT, false); await _wait(60); ok(p.camera.global_basis.is_equal_approx(b0) or (-p.camera.global_basis.z).dot(-b0.z) > 0.9999, "the head does not come back%s" % (" to the screen" if from != "" else ""))
	p.unfocus(); p.stand_up(); Settings.set_v("gfx/fov", set_); await _wait(40)

# ------------------------------------------------------------------ the alarm
func _alarm() -> void:
	var fire := func() -> Array: return Sim.vehicles_mod.list.filter(func(x): return x.kind == "fire")
	var from: Array = fire.call().map(func(x): return x.pos)
	var said := []
	var fl: AirportField = Game.field; ok(fl != null, "no airport"); if fl == null: return
	var hear := func(who: String, text: String, _u: bool) -> void: if who == "fire": said.append(text)
	fl.line.connect(hear)
	var cat := fl.fire_category(); var answer: String = Sim.alert_rescue(null, 2); ok(answer.begins_with("Two engines are rolling"), "answer: " + answer); ok(said.size() == 1, "the fire station said %s" % [said]); ok(fl.fire_category() < cat, "the cover does not drop: %d" % fl.fire_category())
	for i in 300: Sim.step(0.1)
	var way: Array = range(3).map(func(i: int) -> float: return fire.call()[i].pos.distance_to(from[i])); print("  engines after 30 s: ", way.map(func(x): return roundi(x)), "   ", answer); ok(way.filter(func(x): return x > 100.0).size() == 2 and way.filter(func(x): return x < 1.0).size() == 1, "engines moved %s m" % [way])
	answer = Sim.alert_rescue(Sim.aircraft[0]); ok(answer.contains(Sim.aircraft[0].callsign) and answer.begins_with("Three"), "for an aircraft: " + answer); for i in 100: Sim.step(0.1)
	ok(fire.call().all(func(x): return x.state in ["respond", "standby"]), "not all three are out"); ok(fl.trucks_ready() == 0, "%d engines still count as ready" % fl.trucks_ready()); Sim.recall_rescue(); ok(fire.call().all(func(x): return x.state == "return"), "they do not go home")
	# turned round on the way home; and nobody to help: they go home themselves, but only when they have arrived and waited
	answer = Sim.alert_rescue(null, 3); ok(answer.begins_with("Three"), "called back on the way home: " + answer)
	for i in 6000 + 3000:
		Sim.step(0.1)
		if said[-1].contains("going home"): break
	ok(said[-1].contains("going home"), "engines wait for ever beside the runway: %s" % [said]); fl.line.disconnect(hear)
