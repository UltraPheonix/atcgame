extends RefCounted
## Planes and vehicles cost only what a picture can show. This suite is there so that nobody ever notices it:
## a zoom does not wake every plane in the same picture, but what is in sight is never drawn as it was before the zoom; a jump of the eye wakes all of them.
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
	Sim.running = false; _zoom(); _jump()
	Sim.aircraft.clear(); L.queue_free(); cam.queue_free(); await tree.process_frame; return out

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
