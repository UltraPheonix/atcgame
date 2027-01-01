extends RefCounted
## Planes, vehicles and their lamps cost only what a picture can show. This suite is there so that nobody ever notices it:
## a zoom does not wake every plane in the same picture, but what is in sight is never drawn as it was before the zoom; a jump of the eye wakes all of them;
## no lamp, beam or pool of light is missing at the edge of the picture; a security camera films every lamp, also of what the player does not see, and the mirrors of the rooms show them.
const Kit := preload("res://tests/flight_kit_test.gd")
const D := 1.0 / 60.0
var out := []
var tree: SceneTree
var L: Node3D
var cam: Camera3D

func ok(b: bool, what: String) -> void: if not b and out.size() < 30: out.append(what)
func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame
	cam = Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; cam.fov = 50.0; tree.root.add_child(cam); cam.global_position = Vector3(0, 82, 95); cam.make_current()
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "AI"
	Game.start_shift({"seed": 11, "hour": 21.0, "weather": "rain", "traffic": 0.9, "minutes": 60.0, "flow": "WEST", "staffing": staff, "events": false}); Sim.set_process(false); Sim.set_physics_process(false)
	L = load("res://aircraft/aircraft_layer.gd").new(); tree.root.add_child(L); L.set_process(false); Sim.running = true
	for i in 9000: Sim.step(0.1); if i % 5 == 0: L._process(0.1)
	Sim.running = false; _zoom(); _jump(); _lamps("traffic at night"); _mirrored(); await _filmed()
	Sim.aircraft.clear(); L._process(0.0); _beams(); Sim.aircraft.clear(); L.queue_free(); cam.queue_free(); TowerCameras.filming = false; await tree.process_frame; return out

func _look(yaw: float, pitch: float) -> void: cam.rotation_degrees = Vector3(pitch, yaw, 0.0); cam.force_update_transform()
## One picture. A change of the lens too small to wake anything counts only together with the next ones, so a plane may be as large as it was in any picture since the last that did.
var _lenses := []
func _step() -> void:
	var b4: float = L.fov_tan; L._process(D); var t := tan(deg_to_rad(cam.fov) * 0.5); if L._since == L._n: _lenses.clear()
	else: ok(absf(t - b4) * 40.0 < 2.0, "the lens has changed a lot and nothing wakes")
	_lenses.append(t)
## How long a plane must be on the screen now, at a lens of 1
func _px(ac: Aircraft) -> float: return L.visuals[ac].vis.d.L * L.view_h * 0.5 / maxf(cam.global_position.distance_to(L._stands(L.visuals[ac]).origin), 1.0)
func _right(a: float, b: float) -> bool: return _lenses.any(func(t: float) -> bool: return absf(a * t - b) < b * 0.01 + 0.01)
## Planes and vehicles whose size on the screen is not the one they have now: [those in sight, all planes]
func _old(what: String) -> Array:
	var o := [0, 0]; var G: Node3D = L.vehicles
	for ac: Aircraft in L.visuals:
		if not _right(L.visuals[ac].px, _px(ac)): o[1] += 1; if L.seen(ac.pos, 20.0): o[0] += 1; ok(false, "%s: %s is in sight and still drawn for the old picture" % [what, ac.callsign])
	var l: Array = G.sim_vis.values().map(func(e: Dictionary) -> Node3D: return e.vis); l.append_array(G.roads.cars.map(func(c: Object) -> Node3D: return c.vis))
	for s: Object in G.dressed.values(): for it: Object in s.items: if it.state != "wait": l.append(it.vis)
	for v: GroundVehicleVisual in l: if L.seen(v.pos, 2.0) and not _right(v.px, G._px(v.pos, v.d.get("len", 1.8)) * L.fov_tan): o[0] += 1; ok(false, "%s: a vehicle (%s) is in sight and still drawn for the old picture" % [what, v.kind])
	return o

func _zoom() -> void:
	var all := 0; var looks := 0; var most := 0; var near := 0; var seven := rad_to_deg(2.0 * atan(tan(deg_to_rad(28.0)) / 7.0))
	for yaw in [0.0, 50.0, -60.0, 180.0]:
		_look(yaw, -9.0)
		for up: bool in [true, false]:
			for i in 40: _step()
			for i in range(8, 16):      # the lens of the binoculars, as tower/player.gd moves it
				var k := smoothstep(0.55, 1.0, clampf(i * 4.0 / 60.0, 0.0, 1.0)); cam.fov = lerpf(50.0, seven, k if up else 1.0 - k); var was := {}; for ac in L.visuals: was[ac] = L.visuals[ac].looked
				_step(); _old("zoom at %d degrees, picture %d" % [yaw, i]); var n := 0; for ac in L.visuals: if L.visuals[ac].looked != was[ac]: n += 1
				looks += n; most = maxi(most, n); all += L.visuals.size(); near += L.visuals.keys().filter(func(ac: Aircraft) -> bool: return L.seen(ac.pos, 60.0)).size()
			if up: _look(yaw + 90.0, -9.0); _step(); _old("the head turns right after the zoom"); _look(yaw, -9.0); _step(); _old("and back")
			for i in 3: _step()
			ok(_old("after the zoom")[1] == 0, "three pictures after the zoom some planes are still drawn for the old one")
	print("  zoom: %d planes, %.1f of them looked at in a picture, %d at most, %.1f in sight" % [L.visuals.size(), looks * L.visuals.size() / float(all), most, near * L.visuals.size() / float(all)])
	ok(looks < near + all * 0.35, "a zoom wakes %d of %d planes in the same picture" % [looks, all]); cam.fov = 50.0

func _jump() -> void:
	_look(0.0, -9.0)
	for i in 40: _step()
	cam.global_position += Vector3(30, -28, 12); cam.force_update_transform(); _step(); ok(_old("a jump of the eye")[1] == 0, "the eye has jumped and some planes are still drawn for the old place")
	cam.global_position = Vector3(0, 82, 95); cam.force_update_transform(); _step(); ok(_old("a jump back")[1] == 0, "the eye has jumped back and some planes are still drawn for the old place")

# ------------------------------------------------------------------ lamps
## Every glare and pool of this picture that touches what the camera sees: place -> what
func _shown() -> Dictionary:
	var o := {}; var side := cam.get_frustum(); side.remove_at(1); var tan_ := tan(deg_to_rad(cam.fov) * 0.5)
	for i in L.glare_n:
		var b: PackedFloat32Array = L.glare_buf.slice(i * 20, i * 20 + 20); var p := Vector3(b[3], b[7], b[11]); var r := maxf(b[16] * 1.6, b[17] * 3.2 * 2.0 * p.distance_to(cam.global_position) * tan_ / L.view_h) * 0.5      # glare.gdshader
		if side.all(func(q: Plane) -> bool: return q.distance_to(p) < r): o[Vector4(snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(b[12], 0.01))] = "glare"
	for i in L.pool_n:
		var b: PackedFloat32Array = L.pool_buf.slice(i * 20, i * 20 + 20); var x := Vector3(b[0], 0, b[8]); var z := Vector3(b[2], 0, b[10]); var c := Vector3(b[3], b[7], b[11]); var in_ := false
		for u in 7: for w in 25: in_ = in_ or side.all(func(q: Plane) -> bool: return q.distance_to(c + x * (u / 6.0 - 0.5) + z * (w / 24.0 - 0.5)) < 0.0)
		if in_: o[Vector4(snappedf(c.x, 0.01), -1.0, snappedf(c.z, 0.01), snappedf(b[12], 0.01))] = "pool of light"
	return o

func _lamps(what: String) -> void:
	var n := [0, 0]; var found := 0; var views := 0
	for fov in [50.0, 9.0]:
		cam.fov = fov
		for k in (48 if fov > 20.0 else 180):
			_look(k * (7.5 if fov > 20.0 else 2.0), -7.0 if k % 2 == 0 else -1.0); L._process(0.0); views += 1
			TowerCameras.filming = true; L._process(0.0); var all := _shown(); n[0] += L.glare_n + L.pool_n
			TowerCameras.filming = false; L._process(0.0); var now := _shown(); n[1] += L.glare_n + L.pool_n; found += all.size()
			for p: Vector4 in all: ok(now.has(p), "%s: a %s at %s is missing in the picture towards %.0f degrees" % [what, all[p], p, cam.rotation_degrees.y])
	cam.fov = 50.0; print("  %s, lamps and pools in %d pictures: %d if all are made, %d made, %d of them touch the picture" % [what, views, n[0], n[1], found])
	ok(found > 100, what + ": hardly any lamp to be seen, this proves nothing"); ok(n[1] < n[0] * 0.5, "%s: %d of %d lamps are made although most of them are out of sight" % [what, n[1], n[0]])

## Planes with their landing lights on, near and far, low and high: the light on the ground runs far ahead of them, the glare of a distant one is wider than its wings.
func _beams() -> void:
	Kit.fresh({"hour": 23.0}); Sim.running = false; var i := 0
	for far in [300.0, 900.0, 2500.0, 6000.0, 12000.0]:
		for high in [0.0, 12.0, 45.0, 85.0]:
			var h: float = i * 73.0; var at: Vector3 = Units.dir(i * 47.0) * far + Vector3(0, high, 0); i += 1
			Kit.arrival("BEAM%d" % i, ["A320", "B748", "C172", "B77W"][i % 4], "KELPP", "", {"pos": at, "heading": h, "track": h, "gear": 1.0, "on_ground": high == 0.0, "engines_on": true, "lights": {"nav": true, "beacon": true, "strobe": true, "landing": true, "taxi": true}})
	for k in 60: L.t += 0.02; L._process(0.1)
	while L._strobe(L.visuals.values()[0]) < 0.5: L.t += 0.01
	_lamps("landing lights")
	for ac: Aircraft in L.visuals:      # the beams that haze shows
		var fwd := (Units.dir(ac.heading) + Vector3.DOWN * 0.045).normalized()
		for k in 72: _look(k * 5.0, -7.0); L._process(0.0); for m in 12: if L.seen(ac.pos + fwd * 110.0 * m / 11.0, 0.0): ok(L.seen(ac.pos, L._shine(ac, cam.global_position)), "the beam of %s ends at the edge of the picture" % ac.callsign)

## A mirror of a room (a reflection probe) takes its picture of the airfield when something about it changes, as soon as its room is in the picture.
func _mirrored() -> void:
	_look(0.0, 60.0); var p := ReflectionProbe.new(); p.size = Vector3(4, 4, 4); p.position = Vector3(0, 82, 110); p.max_distance = 400.0; p.visible = false; tree.root.add_child(p); L._find_mirrors()
	var lit := func(n: int) -> int:
		var k := 0
		for i in n: L._process(0.0); k += int(L.all_lamps)
		return k
	lit.call(20); ok(lit.call(60) == 0, "all lamps are made although no mirror is renewed")
	var st: int = Game.state; Game.state = Game.State.MENU; ok(lit.call(9) == 9, "the layer does not know the mirrors before the first shift, and lamps are missing"); Game.state = st
	p.visible = true; ok(lit.call(30) == 0, "a mirror behind the player takes no picture"); _look(180.0, 0.0); L._process(0.0); ok(L.all_lamps, "a mirror comes into sight and misses the lamps"); ok(lit.call(99) < 60, "and there is no end to it")
	for i in 3: p.max_distance = 401.0 + i; L._process(0.0); ok(L.all_lamps and lit.call(7) == 7, "a mirror is renewed and misses the lamps")
	ok(lit.call(99) < 60, "and there is no end to it")
	# the engine has begun as soon as the mirror was in sight, and takes the picture also when the player looks away at once
	p.max_distance = 410.0; L._process(0.0); _look(0.0, 60.0); ok(lit.call(7) == 7, "the player has looked at a mirror and away, and it misses the lamps"); lit.call(99)
	# a flat room below the feet: near enough for a round guess, but the engine waits until its box is in the picture
	p.size = Vector3(15, 3, 11); p.position = Vector3(0, 77, 95); _look(0.0, 0.0); p.max_distance = 420.0; ok(lit.call(99) == 0, "a mirror below the picture takes none"); _look(0.0, -50.0); ok(lit.call(7) == 7, "a mirror comes into sight late and misses the lamps")
	tree.root.remove_child(p); p.free(); L._find_mirrors()

# ------------------------------------------------------------------ the security cameras
func _filmed() -> void:
	_look(180.0, 60.0); L.set_process(true); var c := TowerCameras.new(); tree.root.add_child(c); var was := 0; var films := 0; var few := 0
	for two: bool in [false, true]:
		for k in c.filmed: c.filmed[k] = 0
		was = 0; films = 0
		for i in 240:
			c.view("follow"); if two: c.view("roof")
			await tree.process_frame
			var n := 0; for k in c.filmed: n += c.filmed[k]
			var made: int = L.glare_n; var say := TowerCameras.filming; L.set_process(false); TowerCameras.filming = true; L._process(0.0); var full: int = L.glare_n; TowerCameras.filming = say; L.set_process(true)
			if n > was: films += 1; ok(made == full, "a security camera films %d of %d lamps" % [made, full])
			elif made < full: few += 1
			was = n
		print("  %d pictures of %s in 4 s" % [films, "two cameras" if two else "one camera"]); ok(absi(films - (46 if two else 30)) <= 3, "%d pictures in 4 s, not about %d" % [films, 46 if two else 30])
	ok(few > 200, "all lamps are made although no camera films"); L.set_process(false); c.queue_free(); await tree.process_frame; ok(not TowerCameras.filming, "the cameras are gone and still announce a picture")
