extends RefCounted
## What looked wrong, found by hunting: weather inside the tower, things that raced or jumped when the wind turned, lamps without electricity. Everything that can be told without a picture.
var f := []
var tree: SceneTree
var main: Node3D
var w: Node3D
var t: Node3D

func check(ok: bool, what: String) -> void: if not ok and not f.has(what): f.append(what)
func frames(n: int) -> void: for i in n: await tree.process_frame

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var began := Time.get_ticks_msec()
	main = load("res://core/main.gd").new(); tree.root.add_child(main)
	if main.mods.has("aircraft"): main.mods.aircraft.queue_free(); main.mods.erase("aircraft")
	await frames(6); w = Game.world; t = Game.tower
	Game.start_shift({"seed": 3, "events": false, "traffic": 0.0, "dynamic_weather": false}); await frames(8); print("  the game stands after %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	for part in ["shaders", "drift", "layers", "indoors", "power", "signs", "airport", "ships", "boats", "trees", "puffs", "floors", "football"]:
		var was := f.size(); var t0 := Time.get_ticks_msec(); await call("_" + part); print("  %-12s %s, %d ms" % [part, "ok" if f.size() == was else "%d problems" % (f.size() - was), Time.get_ticks_msec() - t0])
	Game.to_menu(); await frames(2); main.queue_free(); await frames(2)
	return f

func _files(dir: String, ends: String) -> Array:
	var o := []
	for n in DirAccess.get_files_at(dir): if n.ends_with(ends): o.append(dir.path_join(n))
	for n in DirAccess.get_directories_at(dir): if not n.begins_with("."): o.append_array(_files(dir.path_join(n), ends))
	return o

## The wind of now times all the time that has passed throws a pattern about whenever the wind changes. Dry zones belong to the height of the tower.
func _shaders() -> void:
	var times := RegEx.create_from_string("\\b(g_wind|wind|wind_dir|v)(\\.[xyz]+)?\\s*\\*\\s*(t|shimmer_t|TIME)\\b|\\b(t|shimmer_t|TIME)\\s*\\*\\s*(g_wind|wind|wind_dir|v)\\b"); var n := 0
	for p: String in _files("res://world", ".gdshader") + _files("res://field", ".gdshader") + _files("res://airfield", ".gdshader"):
		var s := FileAccess.get_file_as_string(p); n += 1
		for l in s.split("\n"): check(times.search(l.get_slice("//", 0)) == null or p.ends_with("puffs.gdshader"), "%s multiplies the wind of now by the time: %s" % [p, l.strip_edges().left(80)])
	check(n > 15, "only %d shaders found" % n)
	for p in ["res://world/rain.gdshader", "res://world/snow.gdshader"]: check("g_tower_y" in FileAccess.get_file_as_string(p) and "y > 42.5 && y < 60.0" in FileAccess.get_file_as_string(p), "%s does not know how high the tower stands" % p)
	check("round(cu.w * 7200.0 / len)" in FileAccess.get_file_as_string("res://world/cars.gdshaderinc"), "the cars jump when their clock starts again")

## A gale that turns round: nothing may move faster than the wind.
func _drift() -> void:
	var s: Dictionary = w.state.duplicate(); s.rain = 0.6; s.snowfall = 0.5; s.fogbank = 0.5; var had := []; var fast := 0.0
	for i in 200:
		s.wind = Vector2.from_angle(sin(i * 0.05) * 2.0) * (8.0 + 6.0 * sin(i * 0.31)); s.wind_ms = s.wind.length(); s.wind_dir = s.wind.normalized(); w.fx.update(0.1, s); w.scenery.update(0.1, s)
		var now := [w.fx._rain_way, w.fx._snow_way, w.fx._bank_way, w.scenery._sea_way]
		if not had.is_empty():
			for k in 4: var box: Vector2 = [Vector2(56, 56), Vector2(50, 50), Vector2(2600, 1700), Vector2(1e9, 1e9)][k]; var d: Vector2 = now[k] - had[k]; d -= (d / box).round() * box; fast = maxf(fast, d.length() / 0.1)
		had = now
	check(fast < 15.0 and fast > 3.0, "rain, snow, fog or the sea move with %.0f m/s in a wind of 14" % fast)
	check(is_equal_approx(w.fx._rain.material_override.get_shader_parameter("way").x, w.fx._rain_way.x), "the rain does not get its way")
	var b := Vector3(w._bx, w._bz, w._bl); await frames(3); check(w._bl > b.z, "nothing blows over the grass")

## Cloud shadows, lightning: only for what is out of doors. The box of the cloud shadow reaches over the tower.
func _layers() -> void:
	check(w.fx._flash.light_cull_mask & 2 == 0, "lightning shines through the walls")
	for d: Decal in w._decals: check(d.position.y + d.size.y * 0.5 * (1.0 - d.upper_fade) > Airport.TOWER_POS.y + 60.0, "the shadow of a cloud ends half way up the tower"); check(d.cull_mask & 2 == 0, "the shadow of a cloud falls into the rooms")
	var bad := {}; var out: Array = t.mats.outer.values()
	for v: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		if v.layers & 1 == 0 or v.material_override in out or w.is_ancestor_of(v) or not v.is_inside_tree() or Game.player.is_ancestor_of(v): continue      # what only throws a shadow counts too: the security cameras out of doors would draw it
		var box := v.global_transform * v.get_aabb(); if box.size.length() > 9.0: continue
		var c := t.to_local(box.get_center()) as Vector3; var zone: StringName = t.zone_of(box.get_center())
		if zone in [&"outside", &"roof"] or c.y < -36.0 or Vector2(c.x, c.z).length() > 9.5 or t.parts.door.is_ancestor_of(v): continue
		bad["%s/%s" % [v.get_parent().name, v.name]] = zone
	var kinds := {}; for k: String in bad: var g := RegEx.create_from_string("@\\w+@\\d+|\\d+").sub(k, "#", true); kinds[g] = kinds.get(g, 0) + 1
	if not bad.is_empty(): print("    ", kinds)
	check(bad.is_empty(), "%d things in the rooms get the shadows of clouds and the lightning: %s" % [bad.size(), str(bad).left(400)])

## Where there is no window there is no sun, on dull days neither; lightning in the top room is that of the sky.
func _indoors() -> void:
	w._soft = 0.4; var cam := tree.root.get_viewport().get_camera_3d(); var eye := cam.global_position; var top := Camera3D.new(); tree.root.add_child(top); top.make_current()
	top.global_position = t.to_global(Vector3(2, Airport.RADAR_FLOOR_Y + 1.7, -2)); for i in 40: w._corners(0.02)
	check(w.sun.shadow_opacity > 0.99, "the sun shines through the ceiling of the radar room (%.2f)" % w.sun.shadow_opacity)
	top.global_position = eye; for i in 40: w._corners(0.02)
	check(absf(w.sun.shadow_opacity - 0.4) < 0.02, "the shadows out of doors are not soft on a dull day (%.2f)" % w.sun.shadow_opacity)
	top.queue_free(); cam.make_current()
	for power: float in [0.35, 0.0]: w.flash = power; t._process(0.0); check(absf(float(t.mats.inner.values()[0].get_shader_parameter("flash")) - power * 0.8) < 0.01, "lightning in the top room is not that of the sky (%.2f)" % power)

func _power() -> void:
	var l: SysLights = Game.main.mods.systems.lights; var was: Dictionary = l._now.duplicate()
	for n in l._now: l._now[n] = 0.0
	var mat: ShaderMaterial = t.mats.inner.values()[0]; var sky: Variant = mat.get_shader_parameter("sky_l"); mat.set_shader_parameter("sky_l", Vector3.ZERO)      # at night: by day the words are lit by the window
	l._apply(true); check(t._clock[0].modulate.r < 0.05 and t._captions[0].modulate.r < 0.1, "the red clocks shine without electricity (%.2f, %.2f)" % [t._clock[0].modulate.r, t._captions[0].modulate.r])
	mat.set_shader_parameter("sky_l", sky); l._now = was; l._apply(true); check(t._clock[0].modulate.r > 1.5, "the red clocks stay dark")
	var fl: TowerFloors = TowerFloors.it; var b: Building = Game.building; var sw: String = b.breakers.lift; b.breakers.lift = "off"; fl.lift._physics_process(0.0); check(not fl.lift._show.any(func(x: Label3D) -> bool: return x.visible), "the lift shows its floor without electricity")
	b.breakers.lift = sw; fl.lift._physics_process(0.0); check(fl.lift._show.all(func(x: Label3D) -> bool: return x.visible), "the lift shows nothing")
	var had := [fl.power, fl._battery]; fl.power = 0.0; fl._battery = 0.0; fl._light(true); check((t.mats.inner.frosted.get_shader_parameter("glow") as Vector3).length() < 0.001 and (fl.mats.inner.frosted.get_shader_parameter("glow") as Vector3).length() < 0.001, "the panes of the stairs doors glow in a dark tower")
	fl.power = had[0]; fl._battery = had[1]; fl._light(true)
	var night: float = w.hour; Sim.hour = 23.0; w._snap = true; w._process(0.0); var lit: float = w.murk.x; Game.lighting["power"] = {"apron": 0.0}; w._relight(); check(w.murk.x < lit * 0.3 or lit < 1e-5, "the glow over the apron stays without electricity (%.4f, %.4f)" % [lit, w.murk.x]); Game.lighting.erase("power"); Sim.hour = night; w._snap = true

func _signs() -> void:
	var af: Node3D = Game.main.mods.airfield; var i := AfLights.TWY_EDGE; var lv: PackedFloat32Array = af.lights.mat.get_shader_parameter("level"); check(af.signs.mats.size() == 2, "%d materials for the signs beside the taxiways" % af.signs.mats.size())
	for on in [0.0, 0.6]: var q := lv.duplicate(); q[i] = on; af.lights.mat.set_shader_parameter("level", q); af._light_signs(); for m: ShaderMaterial in af.signs.mats: check(float(m.get_shader_parameter("power")) == signf(on), "the signs beside the taxiways do not follow their lamps")
	af.lights.mat.set_shader_parameter("level", lv); var vis: float = Sim.wx.vis_sm; Sim.wx.vis_sm = 0.5; af._light_signs(); check(float(af.signs.mats[0].get_shader_parameter("fog_day")) == 1.0 and af.landside.pools_node.visible, "no light on signs and streets in fog"); Sim.wx.vis_sm = vis; af._light_signs()

func _airport() -> void:
	var af: Node3D = Game.main.mods.airfield; var beacons := 0; var roof := 0
	for q: Array in af.lights._l: if q[8] == AfLights.BEACON: beacons += 1
	for q: Array in af.lights._l: if q[8] == AfLights.LANDSIDE and AfLandside.GARAGE.has_point(Vector2(q[0].x, q[0].z)) and q[0].y > 15.0: roof += 1
	check(beacons == 0, "a second beacon turns beside that on the roof of the tower"); check(roof == 8, "%d lamps on the car park" % roof)
	var socks := af.find_children("Sock*", "MeshInstance3D", true, false); check(socks.size() == 6 and socks.any(func(s: Node3D) -> bool: return s.position.distance_to(AfNorth.HELI) < 90.0) and socks.any(func(s: Node3D) -> bool: return s.position.distance_to(AfNorth.CLUB) < 110.0), "%d windsocks that turn" % socks.size())

## A ship is never somewhere else, nor turned round, from one picture to the next.
func _ships() -> void:
	var s: Dictionary = w.state.duplicate(); var had := []; var far := 0.0; var turn := 0.0; var back := {}
	for i in 9000:
		w.scenery.update(1.0, s)
		for k in w.scenery._ships.size():
			var n: Node3D = w.scenery._ships[k].n; if had.size() > k: far = maxf(far, had[k][0].distance_to(n.position)); turn = maxf(turn, absf(angle_difference(had[k][1], n.rotation.y))); if w.scenery._ships[k].d < 0.0: back[k] = true
			if had.size() <= k: had.append([]); 
			had[k] = [n.position, n.rotation.y]
	check(far < 12.0, "a ship jumps %.0f m" % far); check(turn < 0.2, "a ship turns by %.1f in a second" % turn); check(not back.is_empty(), "no ship turned round in two and a half hours")

func _boats() -> void:
	var s: Dictionary = w.state.duplicate(); s.night = 0.0; s.wind_ms = 5.0; s.vis_m = 20000.0; s.jump = true; w.scenery.update(0.1, s); s.jump = false; check(w.scenery._sail_mm.visible and w.scenery._sail.all(func(b: Array) -> bool: return b[5] == 1.0), "no sailing boats on a fine day")
	var gone := 0; var most := 0
	for i in 900:
		s.night = minf(i / 600.0, 1.0); w.scenery.update(0.1, s); var now: int = w.scenery._sail.filter(func(b: Array) -> bool: return b[5] <= 0.0).size(); most = maxi(most, now - gone); gone = now
	check(gone == w.scenery._sail.size() and not w.scenery._sail_mm.visible, "%d sailing boats left at night" % (w.scenery._sail.size() - gone)); check(most < 5, "%d sailing boats go at once" % most)
	for b: Array in w.scenery._sail: check(absf(fposmod(b[2] * 7200.0 / TAU + 0.5, 1.0) - 0.5) < 0.001, "a sailing boat jumps when the clock starts again"); check(absf(b[2] * b[3]) < 3.6, "a sailing boat does %.1f m/s" % (b[2] * b[3]))

func _trees() -> void:
	var pl: AfPlants = Game.main.mods.airfield.plants; var cp: Vector3 = Vector3(0, 82, 95); var far := []; pl.set_process(false); pl._sort(cp, 1.0)
	for id in pl.kinds: for x: Transform3D in pl.kinds[id].at: if id in ["fir", "broad"] and x.origin.distance_to(cp) > 400.0 and x.origin.distance_to(cp) < 900.0: far.append(x.origin)
	check(not far.is_empty(), "no trees to look at"); if far.is_empty(): return
	var dir: Vector3 = (far[0] - cp).normalized(); var t0 := Time.get_ticks_usec(); pl._sort(cp, 12.0, dir, cos(deg_to_rad(8.0))); var ms := (Time.get_ticks_usec() - t0) / 1000.0; var close := 0
	for id in ["fir", "broad"]: for i in pl.kinds[id].shown: close += int(pl.kinds[id].at[i].origin.distance_to(cp) > 200.0); check((pl.kinds[id].at[i].origin - cp).normalized().dot(dir) > cos(deg_to_rad(8.1)), "trees come close beside the picture of the binoculars")
	check(close > 0, "through binoculars trees stay cards")
	# he sweeps the binoculars over the airport and lowers them: every plant is either a card or a tree, never both and never nothing
	var most := 0.0
	for i in 24:
		dir = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0); t0 = Time.get_ticks_usec(); pl._sort(cp, 12.0 if i < 23 else 1.0, dir, cos(deg_to_rad(8.0))); most = maxf(most, (Time.get_ticks_usec() - t0) / 1000.0)
	var places := {}; var all := 0
	for id in pl.kinds:
		var k: AfPlants.Kind = pl.kinds[id]; all += k.at.size()
		for i in k.at.size():
			var has: bool = k.card[i] >= 0; if has: places[k.card[i]] = true; check(pl._who[k.card[i]][0] == k and pl._who[k.card[i]][2] == i, "a card of the wrong plant")
			if has == k.shown.has(i): check(false, "%s %d is %s" % [id, i, "drawn twice" if has else "not drawn"])
	check(places.size() == pl.far.multimesh.visible_instance_count and places.size() + pl.kinds.values().reduce(func(n: int, k: AfPlants.Kind) -> int: return n + k.shown.size(), 0) == all, "%d cards for %d plants" % [places.size(), all])
	print("    %d plants, sorted for the binoculars in %.1f ms, at most %.1f ms in a sweep, %d close" % [all, ms, most, close]); pl._cam = Vector3.INF; pl.set_process(true)

func _puffs() -> void:
	for p: Variant in [AircraftPuffs.new(), FieldPuffs.new()]:
		check(p.multimesh.use_custom_data, "puffs do not remember their wind"); p.advance(0.1, Vector3(5, 0, 0)); p.spawn(Vector3.ZERO, Vector3.ZERO, 5.0, 1.0, 2.0, Color.WHITE, 0); p.advance(0.1, Vector3(-9, 0, 0)); check(p._wind.x == -9.0 and p.mat.get_shader_parameter("wind") == null, "the wind of now moves old smoke"); p.free()
	for q in ["res://aircraft/puffs.gdshader", "res://field/world/puffs.gdshader"]: check("vec3 wind = INSTANCE_CUSTOM.xyz" in FileAccess.get_file_as_string(q), "%s uses the wind of now for old smoke" % q)

func _floors() -> void:
	# what only throws a shadow needs no material of a room: without tangents that fills the log
	for v: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false) + TowerFloors.it.find_children("*", "MeshInstance3D", true, false):
		if v.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: check(not v.material_override is ShaderMaterial, "%s only throws a shadow and carries the material of a room" % v.name)
	# under the door of the way out lies a sill, under the boards of the break room something dark, not the sky
	var fl: TowerFloors = TowerFloors.it
	for x: float in [-4.8, -4.1, -3.4]: for z: float in [2.15, 2.20, 2.25]: check(_top(fl.roots[&"B"], Vector2(x, z), -36.2, -35.9) > -36.05, "a gap in the floor of the basement at %.1f/%.2f" % [x, z])
	var y: float = fl.FLOOR[&"8"]; for at in [Vector2(-0.3, -1.6), Vector2(3.1, -2.2), Vector2(-4.0, 0.9)]: check(absf(_top(fl.roots[&"8"], at, y - 0.03, y + 0.002) - y + 0.005) < 0.002, "nothing lies under the boards of the break room at %s" % at)

## The highest face over this place between two heights, or -INF.
var _faces := {}
func _top(root: Node3D, at: Vector2, low: float, high: float) -> float:
	var best := -INF
	for v: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if v.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or v.mesh == null: continue
		var x: Transform3D = root.global_transform.affine_inverse() * v.global_transform; var box := x * v.get_aabb()
		if at.x < box.position.x or at.x > box.end.x or at.y < box.position.z or at.y > box.end.z or box.position.y > high or box.end.y < low: continue
		if not _faces.has(v):
			var some := PackedVector3Array(); var all: PackedVector3Array = x * v.mesh.get_faces()
			for i in range(0, all.size(), 3): if maxf(all[i].y, maxf(all[i + 1].y, all[i + 2].y)) > low and minf(all[i].y, minf(all[i + 1].y, all[i + 2].y)) < high: some.append_array(all.slice(i, i + 3))
			_faces[v] = some
		var q: PackedVector3Array = _faces[v]
		for i in range(0, q.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(at.x, high, at.y), Vector3.DOWN, q[i], q[i + 1], q[i + 2])
			if hit != null and hit.y > low: best = maxf(best, hit.y)
	return best

## The men of the table football slide and kick, and after a goal the table is free again.
func _football() -> void:
	var things: Node = null; for n in TowerFloors.it.find_children("*", "", true, false): if "goals" in n and n.has_method("_kick"): things = n
	check(things != null, "no table football"); if things == null: return
	var g: Node3D = things._football; var was: Array = things.goals.duplicate(); var slid := 0.0; var bent := 0.0; Engine.time_scale = 4.0
	things._kick(); var end := Time.get_ticks_msec() + 9000
	while things._busy.has("football") and Time.get_ticks_msec() < end:
		await tree.process_frame; for i in 8: slid = maxf(slid, absf(g.slide[i])); bent = maxf(bent, absf(g.turn[i]))
	Engine.time_scale = 1.0; check(slid > 0.02 and slid < 0.15 and bent > 0.6, "the men stand still (slid %.2f m, turned %.1f)" % [slid, bent]); check(things.goals[0] + things.goals[1] == was[0] + was[1] + 1, "no goal"); check(not things._busy.has("football"), "the table stays busy")
	check(g.get_child_count() == 7, "%d draw calls for a table football" % g.get_child_count())
