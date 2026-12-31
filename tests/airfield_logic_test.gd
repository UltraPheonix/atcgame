extends RefCounted
## The airfield without a display: it builds, stays inside its budget, and its lights, stop bars and jet bridges follow the traffic.
const P := Aircraft.Phase
var fails := []
var af

func ok(c: bool, what: String) -> void:
	if not c: fails.append(what)

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop()
	await tree.process_frame
	var had: Array = Sim.aircraft.duplicate(); var hour: float = Sim.hour; var wx0 = Sim.wx; var light: Dictionary = Game.lighting.duplicate(true)
	for a in had: Sim.remove_aircraft(a)
	Sim.hour = 11.0; Sim.wx = WeatherState.from_preset("fair"); Game.lighting.auto = true
	af = load("res://airfield/airfield.gd").new(); tree.root.add_child(af)
	await tree.process_frame
	af.set_process(false)
	_budget(); _well(); _paint(); _lights(); _stopbars(); _bridges()
	af.queue_free()
	for a in Sim.aircraft.duplicate(): Sim.remove_aircraft(a)
	for a in had: Sim.add_aircraft(a)
	Sim.hour = hour; Sim.wx = wx0; Game.lighting = light
	return fails

func _budget() -> void:
	var tris := 0; var draws := 0; var leaves := 0; var shades := 0; var stack: Array = [af]
	while not stack.is_empty():
		var n: Node = stack.pop_back(); stack.append_array(n.get_children())
		var m: Mesh = null; var k := 1
		if n is MeshInstance3D: m = n.mesh
		elif n is MultiMeshInstance3D: m = n.multimesh.mesh; k = n.multimesh.instance_count
		if m == null: continue
		ok(m.get_surface_count() > 0, "empty mesh " + n.name)
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: shades += 1; continue      # the same again for the sun's shadow, in squares (AfKit.spread): few of them at a time
		if n.get_parent() is AfPlants and n.name.begins_with("Near_"): leaves += m.get_faces().size() / 3 * k      # room for so many near trees; from the cab few of them are near
		else: tris += m.get_faces().size() / 3 * k
		draws += m.get_surface_count()
	print("  airfield: %d triangles, %d more when it is full of near trees, %d draws (one pass), %d squares that only throw shadows" % [tris, leaves, draws, shades]); ok(leaves < 500000, "near trees over their budget: %d" % leaves)
	ok(tris < 1500000, "over the triangle budget: %d" % tris); ok(draws < 200, "too many draws: %d" % draws)

## Nothing of ours may stand in the 14 x 14 m the tower shaft comes up through.
func _well() -> void:
	var hit := 0
	for n in af.find_children("*", "MeshInstance3D", true, false):
		var f: PackedVector3Array = n.mesh.get_faces()
		for i in range(0, f.size(), 3):
			var c: Vector3 = n.transform * ((f[i] + f[i + 1] + f[i + 2]) / 3.0)
			if c.y > 0.3 and absf(c.x) < 6.8 and absf(c.z - 95.0) < 6.8: hit += 1
	ok(hit == 0, "%d triangles inside the tower well" % hit)

func _paint() -> void:
	for id in Airport.nodes:
		if Airport.nodes[id].kind != "hold": continue
		var p: Vector3 = Airport.nodes[id].p; var d := AfMarkings.to_runway(id)
		var near := INF
		for q in Airport.PAIRS.values(): near = minf(near, absf(p.z - q.z))
		var after := INF
		for q in Airport.PAIRS.values(): after = minf(after, absf((p + d * 5.0).z - q.z))
		ok(after < near, "hold line %s faces away from its runway" % id)
		ok(af.lights.stop_bars.has(id), "no stop bar at " + id)

func _lights() -> void:
	var A = af
	ok(A.auto_step(0.0, 10.0, 99999.0) == 0, "lights on in clear daylight"); ok(A.auto_step(1.0, 10.0, 99999.0) >= 2, "lights off at night"); ok(A.auto_step(0.0, 0.5, 200.0) == 5, "fog must be full bright")
	Sim.hour = 23.0; af._update_lighting(); af.lights.snap()
	var L: AfLights = af.lights
	ok(L.level[AfLights.RWY_S] > 0.3 and L.level[AfLights.RWY_N] > 0.3, "runway edge lights off at night")
	ok(L.level[AfLights.ALS_27L] > 0.0 and L.level[AfLights.ALS_09R] == 0.0 or Sim.rwy_config.get("flow", "WEST") != "WEST", "approach lights on the wrong end")
	ok(L.level[AfLights.APRON] > 0.9, "apron floods off at night")
	Game.lighting.auto = false; Game.lighting.rwy["09R/27L"] = 0; af._update_lighting(); L.snap()
	ok(L.level[AfLights.RWY_S] == 0.0, "manual step 0 leaves runway lights on")
	Game.lighting.rwy["09R/27L"] = 5; af._update_lighting(); L.snap()
	ok(is_equal_approx(L.level[AfLights.RWY_S], AfLights.STEP[5]), "manual step 5 not full bright")
	Game.lighting.auto = true
	# PAPI: 4 boxes an end, settings in rising order round 3 degrees, all read from the touchdown point
	var papi := {}
	for l in L._l:
		if l[3] > 0.5: var k := "%d" % l[8]; if not papi.has(k): papi[k] = {}
		if l[3] > 0.5: papi["%d" % l[8]][snappedf(l[3], 0.01)] = true
	ok(papi.size() == 4, "PAPI ends: %d" % papi.size())
	for k in papi:
		var s: Array = papi[k].keys(); s.sort()
		ok(s.size() == 4 and s[1] < 3.0 and s[2] > 3.0, "PAPI %s settings %s" % [k, s])

func _ac(type: String, phase: int, pos: Vector3, hdg: float) -> Aircraft:
	var a := Aircraft.new(); a.id = 9900 + Sim.aircraft.size(); a.type = type; a.phase = phase; a.pos = pos; a.heading = hdg; a.on_ground = true; a.callsign = "TST%d" % a.id
	Sim.add_aircraft(a); return a

func _stopbars() -> void:
	var id: String = af.lights.stop_bars.keys()[0]; var p: Vector3 = Airport.nodes[id].p; var d := AfMarkings.to_runway(id)
	var a := _ac("A320", P.HOLD_SHORT, p - d * 22.0, Units.hdg_of(d)); a.holding = true
	af._update_stop_bars(); ok(af.lights.stop_bars[id].on, "stop bar out while the aircraft holds")
	a.cleared_takeoff = true; a.holding = false
	af._update_stop_bars(); ok(not af.lights.stop_bars[id].on, "stop bar still lit after a take-off clearance")
	Sim.remove_aircraft(a); af._update_stop_bars(); ok(af.lights.stop_bars[id].on, "stop bar did not come back on")

func _bridges() -> void:
	var r: AfRamp = af.ramp; var id := "11"
	r._first = false
	var a := _ac("B738", P.PARKED, Airport.stand_pos(id, "B738"), 180.0); a.stand = id
	r._t = 0.0
	for i in 40: r.step(0.5)
	ok(r.extension(id) == 1.0, "bridge did not reach the parked aircraft (%.2f)" % r.extension(id))
	var b: Dictionary = r.bridges[id]
	ok(absf(b.dock.x - a.pos.x - a.perf().fus_d * 0.5) < 2.5, "bridge stops away from the door")
	a.request = &"PUSH"
	for i in 40: r.step(0.5)
	ok(r.extension(id) == 0.0, "bridge still out when the aircraft asks to push (%.2f)" % r.extension(id))
	Sim.remove_aircraft(a)
	for i in 4: r.step(0.5)
	ok(r.extension("12") == 0.0, "bridge out at an empty gate")
