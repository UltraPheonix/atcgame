class_name AfRamp
extends Node3D
## Gates: jet bridges that reach for the aircraft on the stand and pull back before it is pushed, plus parked ground equipment.

const A = preload("res://airfield/af_kit.gd")
const WHITE := Color(0.86, 0.86, 0.84); const GREY := Color(0.60, 0.62, 0.63); const DARK := Color(0.12, 0.125, 0.13)
const ROT_Y := 4.35                   ## floor height at the rotunda
const TUN := 11.2
const TRAVEL := 13.0                  ## seconds to drive all the way out or in
const SILL := {"A320": 3.41, "A321": 3.41, "B738": 2.74, "E190": 2.60, "CRJ9": 1.71, "A333": 4.63, "B789": 4.85, "B77W": 5.04, "B748": 4.98, "B763": 4.20}
const DOOR_X := {"A320": 5.02, "A321": 5.02, "B738": 4.7, "E190": 4.4, "CRJ9": 4.85, "A333": 6.95, "B789": 6.7, "B77W": 6.95, "B748": 9.7, "B763": 6.3}   ## door centre behind the nose, as in aircraft/aircraft_data.gd

var bridges := {}                     ## stand id -> {i, base, park, dock, ext, target}
var _mm := {}                         ## part -> MultiMesh
var _t := 0.0
var _first := true

func _init(sg: AfSigns, lt: AfLights) -> void:
	name = "Ramp"
	var k := A.new(); var i := 0
	for id in Airport.stands:
		var s: Dictionary = Airport.stands[id]
		if s.kind != "gate": continue
		var b := Vector3(s.x + 15.6, 0, 60.6) # clear of the service road at z = 56, which passes underneath
		bridges[id] = {"i": i, "base": b + Vector3(0, ROT_Y, 0), "park": Vector3(s.x + 14.6, 4.1, 46.4), "dock": Vector3(s.x + 3.6, 3.4, 44.8), "ext": 0.0, "target": 0.0, "shown": -1.0}
		i += 1
		# fixed part: link to the building, rotunda and its column, gate number board
		k.box(Vector3(b.x, 3.9, 62.6), Vector3(3.3, 3.5, 2.4), WHITE, A.PAINT, 0.0, GREY, A.ROOF, true)
		k.cyl(b + Vector3(0, 3.9, 0), 2.15, 2.15, 3.4, 16, WHITE, A.PAINT); k.cyl(b + Vector3(0, 7.3, 0), 2.3, 1.9, 0.3, 16, GREY, A.PAINT); k.cyl(b, 0.55, 0.55, 3.9, 12, GREY, A.PAINT, 0.0, false); k.cyl(b, 1.1, 1.0, 0.35, 12, Color(0.55, 0.55, 0.52))
		k.box(Vector3(b.x, 7.55, 59.6), Vector3(4.2, 2.7, 0.5), Color(0.035, 0.07, 0.12), A.PAINT); sg.text(id, Vector3(b.x, 8.9, 59.33), Vector3(0, 0, -1), 1.9, Color(1.0, 0.80, 0.16), 1.0)
		# docking guidance board facing the pilot
		k.box(Vector3(s.x, 5.0, 61.6), Vector3(1.5, 2.1, 0.5), DARK, A.PAINT); k.wall(Vector2(s.x + 0.6, 61.33), Vector2(s.x - 0.6, 61.33), 5.3, 6.8, Color(0.10, 0.06, 0.01), A.GLOW, 0.0, 0.35)
	add_child(k.node("GateFixed"))
	var parts := {"TunnelA": _tunnel(3.3, 2.95, true), "TunnelB": _tunnel(2.85, 2.55, false), "Cab": _cab(), "Drive": _drive()}
	for p in parts:
		var xf := []; xf.resize(i); xf.fill(Transform3D(Basis.IDENTITY, Vector3(0, -50, 0)))
		var mi: MultiMeshInstance3D = parts[p].multi(p, xf); mi.custom_aabb = AABB(Vector3(-620, 0, 30), Vector3(1260, 12, 36)); _mm[p] = mi.multimesh; add_child(mi)
	_equipment()
	for id in bridges: _pose(bridges[id])

func set_quality(q: int) -> void:
	for c in get_children():
		if c is MultiMeshInstance3D and not _mm.has(String(c.name)) and c.name != "Cones":
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if q >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.visibility_range_end = [450.0, 700.0, 1100.0, 1600.0][q]

func _strip(k: AfKit, a: Vector3, b: Vector3, h: float, side: float) -> void:
	if side < 0.0: k.wall(Vector2(a.x, a.z), Vector2(b.x, b.z), a.y - h * 0.5, a.y + h * 0.5, WHITE, A.SKYLIGHT, 0.0, 1.0)
	else: k.wall(Vector2(b.x, b.z), Vector2(a.x, a.z), a.y - h * 0.5, a.y + h * 0.5, WHITE, A.SKYLIGHT, 0.0, 1.0)

## Tunnel section along -Z from the origin, floor at y = 0.
func _tunnel(w: float, h: float, outer: bool) -> AfKit:
	var k := A.new(); k.box(Vector3(0, -0.45, -TUN * 0.5), Vector3(w, h + 0.45, TUN), WHITE if outer else Color(0.78, 0.79, 0.79), A.PAINT, 0.0, GREY, A.CORRUGATED, true)
	for sd in [-1.0, 1.0]:
		_strip(k, Vector3(sd * (w * 0.5 + 0.015), 1.35, -TUN + 0.5), Vector3(sd * (w * 0.5 + 0.015), 1.35, -0.5), 1.1, sd)
		k.wall(Vector2(sd * (w * 0.5 + 0.02), -TUN if sd < 0.0 else 0.0), Vector2(sd * (w * 0.5 + 0.02), 0.0 if sd < 0.0 else -TUN), -0.35, 0.15, Color(0.05, 0.24, 0.36), A.PAINT)
	if outer:
		for z in [-0.4, -TUN * 0.5, -TUN + 0.2]: k.box(Vector3(0, -0.6, z), Vector3(w + 0.22, h + 0.75, 0.22), GREY, A.PAINT)
	return k

## Cab: origin at the floor centre, bellows towards -X (the aircraft).
func _cab() -> AfKit:
	var k := A.new(); k.cyl(Vector3(0.9, -0.5, 0), 2.05, 2.05, 3.3, 14, WHITE, A.PAINT); k.box(Vector3(-0.5, -0.5, 0), Vector3(2.2, 3.25, 3.3), WHITE, A.PAINT, 0.0, GREY, A.PAINT, true)
	k.wall(Vector2(-1.62, -1.35), Vector2(-1.62, 1.35), 0.0, 2.3, Color(0.75, 0.66, 0.5), A.PLAIN, 0.0, 0.7)
	for i in 4: k.box(Vector3(-1.65 - i * 0.12, -0.35 + i * 0.03, 0), Vector3(0.10, 3.1 - i * 0.06, 3.5 - i * 0.08), DARK if i % 2 == 0 else Color(0.2, 0.2, 0.21), A.PLAIN, 0.0, Color(0, 0, 0, 0), -1, true)
	k.wall(Vector2(-0.2, -1.67), Vector2(-1.4, -1.67), 1.1, 2.1, WHITE, A.SKYLIGHT, 0.0, 1.0)
	# service stair to the ramp
	for i in 7: k.box(Vector3(1.6 + i * 0.34, -0.25 - i * 0.55, 2.5), Vector3(0.5, 0.07, 0.9), GREY)
	k.beam(Vector3(1.3, 0.8, 2.95), Vector3(4.0, -2.9, 2.95), 0.06, Color(0.80, 0.62, 0.08), A.PAINT)
	return k

## Wheeled column, 1 m tall at scale 1 (stretched to the tunnel height), bogie at the ground.
func _drive() -> AfKit:
	var k := A.new()
	for sd in [-1.9, 1.9]: k.beam(Vector3(sd, 0.12, 0), Vector3(sd, 1.0, 0), 0.42, GREY, A.PAINT)
	k.box(Vector3(0, 0.88, 0), Vector3(4.2, 0.10, 0.5), GREY, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); k.box(Vector3(0, 0.10, 0), Vector3(4.4, 0.08, 0.9), Color(0.80, 0.62, 0.08), A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true)
	for sd in [-1.5, -0.8, 0.8, 1.5]: k.box(Vector3(sd, 0, 0), Vector3(0.35, 0.24, 1.0), DARK)
	return k

func _pose(b: Dictionary) -> void:
	if absf(b.ext - b.shown) < 0.0005: return
	b.shown = b.ext
	var e: float = b.ext; var s := e * e * (3.0 - 2.0 * e)
	var c: Vector3 = b.park.lerp(b.dock, s); var r: Vector3 = b.base
	var d := c - r; var len := d.length() - 1.4; d = d.normalized()
	var right := d.cross(Vector3.UP).normalized(); var up := right.cross(d); var bs := Basis(right, up, -d)
	_mm.TunnelA.set_instance_transform(b.i, Transform3D(bs, r + d * 1.2))
	_mm.TunnelB.set_instance_transform(b.i, Transform3D(bs, r + d * (len - TUN + 0.4) + up * 0.12))
	# the cab turns so that its bellows meet the fuselage squarely
	var yaw := lerpf(-0.55, 0.0, s); _mm.Cab.set_instance_transform(b.i, Transform3D(Basis(Vector3.UP, yaw), c))
	var q := r + d * (len - 3.4); var h: float = q.y - 0.5
	_mm.Drive.set_instance_transform(b.i, Transform3D(Basis(right, Vector3(0, h, 0), Vector3(-d.x, 0, -d.z).normalized()), Vector3(q.x, 0, q.z)))

func step(dt: float) -> void:
	_t -= dt
	if _t <= 0.0: _t = 0.5; _assign()
	for id in bridges:
		var b: Dictionary = bridges[id]
		if _first: b.ext = b.target
		elif b.ext != b.target: b.ext = move_toward(b.ext, b.target, dt / TRAVEL)
		_pose(b)
	_first = false

## Which bridges should be out. They leave as soon as the crew is ready to push, well before the tug moves.
func _assign() -> void:
	var want := {}
	for ac in Sim.aircraft:
		if not bridges.has(ac.stand) or not ac.on_ground or ac.gs > 0.5: continue
		if ac.phase != Aircraft.Phase.PARKED and ac.phase != Aircraft.Phase.ARRIVED: continue
		if ac.type == "AT76": continue # boards through its own rear stair
		if absf(ac.pos.x - Airport.stands[ac.stand].x) > 2.0 or Units.dist_h(ac.pos, Airport.stand_pos(ac.stand, ac.type)) > 4.0: continue
		if ac.phase == Aircraft.Phase.PARKED and (ac.request == &"PUSH" or ac.engines_on or ac.push_face != "" or (ac.has_clearance and ac.controller == &"GND")): continue
		var nose: float = ac.pos.z + ac.perf().nose
		want[ac.stand] = Vector3(ac.pos.x + ac.perf().fus_d * 0.5 + 1.75, SILL.get(ac.type, 3.4), nose - DOOR_X.get(ac.type, 5.0))
	for q in LongStay.list:
		if q.bridge and bridges.has(q.stand) and not want.has(q.stand): var t := AircraftTypes.get_type(q.type); want[q.stand] = Vector3(q.pos.x + t.fus_d * 0.5 + 1.75, SILL.get(q.type, 3.4), q.pos.z + t.nose - DOOR_X.get(q.type, 5.0))
	for id in bridges:
		bridges[id].target = 1.0 if want.has(id) else 0.0
		if want.has(id) and bridges[id].ext < 0.02: bridges[id].dock = want[id]

## Fraction 0..1 a gate's bridge is extended (for anyone who wants to wait for it).
func extension(stand: String) -> float:
	return bridges[stand].ext if bridges.has(stand) else 0.0

# ------------------------------------------------------------------ parked equipment
func _wheels(k: AfKit, x: float, zs: Array, r := 0.34) -> void:
	for z in zs:
		for s in [-1.0, 1.0]: k.box(Vector3(s * x, 0, z), Vector3(0.22, r * 2.0, r * 1.9), Color(0.045, 0.045, 0.05))

func _equipment() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var g := {}; var W := Color(1, 1, 1)
	var cart := A.new(); cart.box(Vector3(0, 0.45, 0), Vector3(1.5, 0.12, 2.9), GREY, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); cart.box(Vector3(0, 0.57, 0), Vector3(1.42, 1.05, 2.8), Color(0.30, 0.34, 0.40)); cart.box(Vector3(0, 1.66, 0), Vector3(1.6, 0.10, 3.0), W, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); _wheels(cart, 0.62, [-1.0, 1.0], 0.22); cart.beam(Vector3(0, 0.4, -1.4), Vector3(0, 0.3, -2.3), 0.07, DARK); g.Carts = cart
	var tug := A.new(); tug.box(Vector3(0, 0.32, -0.45), Vector3(1.35, 0.62, 1.5), W, A.PAINT); tug.box(Vector3(0, 0.32, 0.75), Vector3(1.35, 0.42, 1.1), W, A.PAINT); tug.box(Vector3(0, 1.75, 0.45), Vector3(1.3, 0.08, 1.4), W, A.PAINT)
	for q in [[-0.6, -0.2], [0.6, -0.2], [-0.6, 1.1], [0.6, 1.1]]: tug.beam(Vector3(q[0], 0.8, q[1]), Vector3(q[0], 1.78, q[1]), 0.06, DARK)
	_wheels(tug, 0.6, [-0.75, 0.85], 0.32); g.Tugs = tug
	var belt := A.new(); belt.box(Vector3(0, 0.45, 0.4), Vector3(1.9, 0.5, 3.4), W, A.PAINT); belt.box(Vector3(-0.6, 0.9, 1.4), Vector3(0.6, 0.9, 0.7), DARK); belt.beam(Vector3(0.35, 1.0, 3.3), Vector3(0.35, 2.7, -3.6), 0.75, Color(0.16, 0.16, 0.17)); belt.beam(Vector3(-0.1, 1.15, 3.3), Vector3(-0.1, 2.85, -3.6), 0.10, Color(0.80, 0.62, 0.08), A.PAINT); _wheels(belt, 0.85, [-0.9, 1.7]); g.BeltLoaders = belt
	var uld := A.new(); uld.box(Vector3(0, 0.45, 0), Vector3(2.0, 0.14, 3.4), Color(0.80, 0.62, 0.08), A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); uld.quad(Vector3(-0.76, 2.2, -1.5), Vector3(-0.76, 2.2, 1.5), Vector3(-0.76, 0.6, 1.5), Vector3(-0.76, 0.6, -1.5), Color(0.74, 0.76, 0.77), A.CHROME); uld.box(Vector3(0, 0.6, 0), Vector3(1.55, 1.62, 3.0), Color(0.72, 0.74, 0.76), A.PANEL); uld.box(Vector3(0, 0.95, 0), Vector3(1.57, 0.5, 2.2), W, A.PAINT); _wheels(uld, 0.8, [-1.2, 1.2], 0.2); g.Containers = uld
	var gpu := A.new(); gpu.box(Vector3(0, 0.45, 0), Vector3(1.6, 1.35, 2.9), W, A.PAINT); gpu.wall(Vector2(-0.81, -1.2), Vector2(-0.81, 1.0), 0.7, 1.6, GREY, A.LOUVER); gpu.wall(Vector2(0.81, 1.0), Vector2(0.81, -1.2), 0.7, 1.6, GREY, A.LOUVER); _wheels(gpu, 0.7, [-1.0, 1.0], 0.28); gpu.beam(Vector3(0, 0.5, -1.4), Vector3(0, 0.3, -2.6), 0.08, DARK); g.PowerUnits = gpu
	var push := A.new(); push.box(Vector3(0, 0.42, 0), Vector3(3.0, 1.0, 7.4), W, A.PAINT); push.box(Vector3(0, 1.42, -2.5), Vector3(2.5, 0.95, 1.7), Color(0.05, 0.06, 0.07), A.CHROME, 0.0, W, A.PAINT); push.box(Vector3(0.9, 1.42, 1.6), Vector3(0.7, 0.35, 2.6), DARK); _wheels(push, 1.32, [-2.4, 2.4], 0.55); g.Pushbacks = push
	var stair := A.new(); stair.box(Vector3(0, 0.5, 0.6), Vector3(2.1, 0.55, 6.0), W, A.PAINT); stair.box(Vector3(0, 1.05, -1.8), Vector3(2.0, 1.2, 1.3), W, A.PAINT); stair.box(Vector3(0, 1.45, -2.47), Vector3(1.8, 0.6, 0.05), Color(0.05, 0.06, 0.07), A.CHROME)
	for i in 12: stair.box(Vector3(0, 0.6 + i * 0.24, 3.2 - i * 0.36), Vector3(1.6, 0.08, 0.4), GREY)
	for s in [-0.85, 0.85]: stair.beam(Vector3(s, 1.6, 3.3), Vector3(s, 4.5, -1.1), 0.07, W, A.PAINT); stair.beam(Vector3(s, 0.7, 3.3), Vector3(s, 3.4, -1.0), 0.14, GREY, A.PAINT)
	_wheels(stair, 0.95, [-1.7, 2.3], 0.4); g.Stairs = stair
	var bus := A.new(); bus.box(Vector3(0, 0.35, 0), Vector3(3.0, 0.95, 13.6), W, A.PAINT, 0.0, Color(0, 0, 0, 0), -1, true); bus.box(Vector3(0, 1.3, 0), Vector3(2.96, 1.25, 13.5), Color(0.05, 0.06, 0.07), A.CHROME); bus.box(Vector3(0, 2.55, 0), Vector3(3.0, 0.42, 13.6), W, A.PAINT); bus.box(Vector3(0, 2.97, 1.0), Vector3(1.8, 0.28, 4.0), GREY, A.LOUVER)
	for z in [-4.6, -1.6, 1.4, 4.4]: bus.box(Vector3(0, 0.7, z), Vector3(3.02, 1.8, 0.16), W, A.PAINT)
	_wheels(bus, 1.36, [-4.3, 4.3], 0.48); g.Buses = bus
	var cat := A.new(); cat.box(Vector3(0, 0.55, 0), Vector3(2.4, 0.35, 8.6), DARK, 0, 0.0, Color(0, 0, 0, 0), -1, true); cat.box(Vector3(0, 0.9, -3.4), Vector3(2.4, 1.7, 1.9), W, A.PAINT); cat.box(Vector3(0, 1.75, -4.36), Vector3(2.1, 0.75, 0.06), Color(0.05, 0.06, 0.07), A.CHROME); cat.box(Vector3(0, 1.25, 1.1), Vector3(2.5, 2.4, 6.2), Color(0.88, 0.88, 0.86), A.CORRUGATED, 0.0, GREY, A.PAINT); cat.box(Vector3(0, 1.9, 1.1), Vector3(2.52, 0.6, 5.4), W, A.PAINT); _wheels(cat, 1.1, [-3.0, 2.4], 0.48); g.Catering = cat
	var cone := A.new(); cone.box(Vector3.ZERO, Vector3(0.38, 0.05, 0.38), DARK); cone.cyl(Vector3(0, 0.05, 0), 0.15, 0.03, 0.62, 6, Color(0.85, 0.24, 0.04), A.PAINT, 0.0, false); g.Cones = cone
	var xf := {}; var cl := {}
	for n in g: xf[n] = []; cl[n] = []
	var tints := [Color(0.90, 0.90, 0.88, 0), Color(0.82, 0.62, 0.10, 0), Color(0.13, 0.28, 0.44, 0), Color(0.86, 0.86, 0.85, 0)]
	var put := func(n: String, p: Vector3, h: float, tint := -1) -> void: xf[n].append(Transform3D(Basis(Vector3.UP, Units.yaw(h)), p)); cl[n].append(tints[tint if tint >= 0 else rng.randi() % 4])
	for id in Airport.stands:
		var s: Dictionary = Airport.stands[id]; var x: float = s.x; var z: float = s.z
		match s.kind:
			"gate":
				var o := x - 16.6 # west of the nose, inside the staging box
				if rng.randf() < 0.85:
					put.call("Tugs", Vector3(o, 0, z - 5.0), 0.0)
					for i in rng.randi_range(1, 2): put.call("Carts", Vector3(o, 0, z - 1.9 + i * 3.3), 0.0, 3)
				if rng.randf() < 0.8: put.call("BeltLoaders", Vector3(o + 4.0, 0, z - 1.6), rng.randf_range(-3, 3))
				if rng.randf() < 0.7: put.call("PowerUnits", Vector3(o + 6.8, 0, z - 1.4), rng.randf_range(-6, 6))
				if rng.randf() < 0.55: put.call("Pushbacks", Vector3(x - 3.0, 0, z + 10.2), 90.0)
				if s.size == 4:
					for i in 4: put.call("Containers", Vector3(x - 24.4 + (i % 2) * 2.7, 0, z - 6.0 + (i / 2) * 4.4), 0.0)
			"remote":
				put.call("Stairs", Vector3(x + 13.5, 0, z + 9.0), 0.0)
				if rng.randf() < 0.6: put.call("Tugs", Vector3(x - 8, 0, z + 7), 90.0); put.call("Carts", Vector3(x - 11.6, 0, z + 7), 90.0, 3)
				if rng.randf() < 0.6: put.call("PowerUnits", Vector3(x + 6, 0, z + 8), 90.0)
			"cargo":
				for i in 10: put.call("Containers", Vector3(x - 30 + i * 3.2, 0, z + 14.0 + (i % 3) * 0.4), 0.0)
				put.call("Tugs", Vector3(x + 9, 0, z + 14), 90.0); put.call("Pushbacks", Vector3(x + 20, 0, z + 12), 90.0)
			"ga":
				for i in 2: put.call("Cones", Vector3(x - 9.4 + i * 18.8, 0, z - 9.0), 0.0)
		if s.kind == "gate" or s.kind == "remote":
			for i in 3: put.call("Cones", Vector3(x - 8.0 + rng.randf_range(-0.5, 0.5) - i * 0.6, 0, z + 9.6), 0.0)
	for i in 4: put.call("Buses", Vector3(-41.0 + i * 5.2, 0, 26.0), 0.0, 2 if i < 3 else 0)
	for i in 5: put.call("Catering", Vector3(16.0 + i * 5.2, 0, 24.0), 180.0, [0, 1, 2, 0, 3][i])
	for i in 5: put.call("PowerUnits", Vector3(-41.0 + i * 3.4, 0, 41.0), 0.0)
	for i in 6: put.call("Tugs", Vector3(16.0 + i * 2.7, 0, 39.0), 0.0, i % 4)
	for i in 14: put.call("Containers", Vector3(-1010.0, 0, 20.0 + i * 3.8), 90.0)
	for i in 10: put.call("Carts", Vector3(646.0, 0, 0.0 + i * 3.6), 0.0, 3)
	for i in 5: put.call("Pushbacks", Vector3(1078.0, 0, -12.0 + i * 10.5), 0.0)
	for n in g:
		if not xf[n].is_empty(): add_child(g[n].multi(n, xf[n], cl[n], 350.0 if n == "Cones" else 900.0, n != "Cones"))
