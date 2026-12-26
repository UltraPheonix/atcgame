class_name FieldRamp
extends Node3D
## De-icing trucks at the aircraft and the fire engines' water. Two trucks take one aircraft from both sides, or one each when two are waiting.
## Hot orange fluid melts first, thick green fluid protects afterwards, as on a real ramp.

const DEPOT := [Vector3(-650, 0, 52), Vector3(-664, 0, 52)]
const ROAD_Z := -30.5                   ## the service road behind the stands
const CYCLE := 230.0

class Truck extends RefCounted:
	var v: FieldVehicle; var way: FieldKit.Way = null; var s := 0.0; var sp := 0.0; var ac := 0; var side := 1.0; var spot := -1; var yaw := 0.0; var lift := 0.16; var ext := 0.0; var aim := Vector3.ZERO; var flow := 0.0; var parked := true; var a := 0.0; var jet: MeshInstance3D; var cone := Vector2.ZERO

var trucks: Array = []
var hoses: Array = []                   ## per engine: [MeshInstance3D, person]
var hydrant: FieldVehicle
var puffs: FieldPuffs
var lights: FieldLights
var wet := {}                           ## aircraft id -> 0 orange .. 1 green, for other builders who want to tint the wings
var _left := {}
var _t := 0.0
static var _jet_mesh: ArrayMesh; static var _jet_mat: ShaderMaterial

func _init(l: FieldLights, p: FieldPuffs) -> void:
	name = "Ramp"; lights = l; puffs = p
	for i in 2:
		var t := Truck.new(); t.v = FieldVehicle.new().setup("deicer"); add_child(t.v); t.side = 1.0 if i == 0 else -1.0; t.v.place(DEPOT[i], 0.0, 0.0); t.v.position = DEPOT[i]; trucks.append(t); t.v.visible = false
		if _jet_mesh == null: _jet_mesh = FieldKit.grid(6, 12, 3); _jet_mat = FieldKit.shader("plume.gdshader", {"noise": FieldKit.noise()}, 4)
		t.jet = MeshInstance3D.new(); t.jet.mesh = _jet_mesh; t.jet.material_override = _jet_mat; t.jet.custom_aabb = AABB(Vector3(-3, -4, -12), Vector3(6, 6, 13)); t.jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; t.jet.visible = false; add_child(t.jet)
	hydrant = FieldVehicle.new().setup("hydrant"); add_child(hydrant); hydrant.position = FieldProps.HYDRANT; hydrant.visible = false
	for i in 3: hoses.append([null, null])

func reset() -> void:
	_left.clear(); wet.clear()
	for i in 2: var t: Truck = trucks[i]; t.way = null; t.ac = 0; t.spot = -1; t.parked = true; t.flow = 0.0; t.v.place(DEPOT[i], 0.0, 0.0); t.jet.visible = false; t.lift = 0.16; t.ext = 0.0; t.yaw = 0.0
	for h in hoses: for n in h: if n != null: n.visible = false

static func _aircraft(id: int) -> Aircraft:
	for a in Sim.aircraft: if a.id == id: return a
	return null

func advance(f: AirportField, dt: float, cam: Camera3D, sky: Dictionary) -> void:
	_t += dt; var busy: Array = f.deicing.busy.keys(); wet.clear()
	for id in busy: _left[id] = move_toward(float(_left.get(id, f.deicing.busy[id])), float(f.deicing.busy[id]), dt * 1.5) if absf(float(_left.get(id, 0.0)) - float(f.deicing.busy[id])) < 3.0 else float(f.deicing.busy[id]); wet[id] = smoothstep(0.52, 0.58, 1.0 - _left[id] / CYCLE)
	for id in _left.keys(): if not id in busy: _left.erase(id)
	if _jet_mat != null: _jet_mat.set_shader_parameter("t", fposmod(_t, 3600.0))
	var any: bool = not busy.is_empty() or not f.deicing.queue.is_empty()
	for i in 2:
		var t: Truck = trucks[i]; var want: int = 0
		if busy.size() == 1: want = busy[0]
		elif busy.size() >= 2: want = busy[i] if not t.ac in busy or trucks[0].ac == trucks[1].ac else t.ac
		_truck(t, i, want, dt, cam, sky, any or f.needs_deicing())
	_water(f, dt, cam, sky)

## Two places on each side: behind the wing, then beside the tail.
func _spots(ac: Aircraft, side: float) -> Array:
	var p := ac.perf(); var L: float = p.get("len", 38.0); var W: float = p.get("span", 35.0); var g := Transform3D(Basis(Vector3.UP, Units.yaw(ac.heading)), ac.pos); var h := fposmod(ac.heading + side * 24.0, 360.0)
	return [{"p": g * Vector3(side * W * 0.29, 0, L * 0.16 + 7.0), "h": h, "a": g * Vector3(side * W * 0.10, L * 0.075, L * 0.03), "b": g * Vector3(side * W * 0.47, L * 0.10, L * 0.10)},
		{"p": g * Vector3(side * (L * 0.17 + 4.0), 0, L * 0.45 + 3.0), "h": fposmod(ac.heading + side * -14.0, 360.0), "a": g * Vector3(side * 1.0, L * 0.145, L * 0.43), "b": g * Vector3(side * W * 0.17, L * 0.155, L * 0.46)}]

func _truck(t: Truck, i: int, want: int, dt: float, cam: Camera3D, sky: Dictionary, duty: bool) -> void:
	var v := t.v; var ac := _aircraft(want) if want != 0 else null; var eye := cam.global_position if cam != null else Vector3.ZERO
	v.px = FieldKit.pixels(cam, v.pos, 9.5); v.visible = (duty or not t.parked) and v.px > 1.2 and eye.distance_to(v.pos) < float(sky.vis) * 1.6; v.detail(v.px > 60.0 or t.flow > 0.01 and v.px > 14.0)
	var prog: float = clampf(1.0 - float(_left.get(want, 0.0)) / CYCLE, 0.0, 1.0) if ac != null else 0.0; var spot := 0 if fmod(prog * 2.0, 1.0) < 0.62 else 1; var flow := 0.0
	if ac != null:
		var sp := _spots(ac, t.side)
		if t.ac != want or t.spot != spot: t.ac = want; t.spot = spot; t.way = _way(v.pos, v.heading, sp[spot], ac, t.side, t.parked); t.s = 0.0; t.parked = false
	elif t.ac != 0: t.ac = 0; t.spot = -1; t.way = _back(v.pos, v.heading, i); t.s = 0.0
	if t.way != null:
		var left := t.way.len - t.s; var bend := absf(Units.turn(t.way.hdg(t.s), t.way.hdg(t.s + 9.0))); var goal := minf(9.0 if left > 40.0 else 4.0, sqrt(2.0 * 0.9 * maxf(left, 0.0)) + 0.15) * lerpf(1.0, 0.45, clampf(bend / 40.0, 0.0, 1.0))
		if left > 160.0: goal = 16.0
		if t.lift > 0.45 and ac == null or t.ext > 1.5 and left > 12.0: goal = minf(goal, 1.2)
		t.sp = move_toward(t.sp, goal, dt * 1.8); t.s = minf(t.s + t.sp * dt, t.way.len); v.place(t.way.pos(t.s), t.way.hdg(t.s), dt)
		if left < 0.3:
			t.way = null; t.sp = 0.0
			if ac == null: t.parked = true
	# ---- the boom: the basket goes to within a few metres of the part of the wing that gets its fluid
	var yaw := 0.0; var lift := 0.16; var ext := 0.0; var o := v.global_transform; var b: Array = v.d.boom
	if ac != null and t.way == null:
		var sp: Dictionary = _spots(ac, t.side)[spot]; var sweep := 0.5 - 0.5 * cos(_t * 0.16 + i); t.aim = t.aim.lerp((sp.a as Vector3).lerp(sp.b, sweep), 1.0 - exp(-dt * 1.5)) if t.aim != Vector3.ZERO else sp.a
		var from: Vector3 = o.affine_inverse() * (t.aim + Vector3(0, 3.3, 0)); var r := from - Vector3(0, b[0], b[1]); var flat := Vector2(r.x, r.z); var reach := maxf(flat.length() - 5.0, 3.0); yaw = atan2(-r.x, -r.z); lift = atan2(r.y, reach); ext = clampf(Vector2(reach, r.y).length() - float(b[2]), 0.0, float(b[3])); flow = 1.0 if absf(angle_difference(t.yaw, yaw)) < 0.12 and absf(t.lift - lift) < 0.12 else 0.0
	else: t.aim = Vector3.ZERO
	var k := 1.0 if v.speed < 2.0 else 0.6
	if absf(angle_difference(t.yaw, yaw)) > 0.25 and t.lift < 0.42: lift = maxf(lift, 0.5)                 # over the cab first, then round
	t.yaw += clampf(angle_difference(t.yaw, yaw), -0.42 * dt, 0.42 * dt) * float(t.lift > 0.36 or absf(angle_difference(t.yaw, yaw)) < 0.25); t.lift = move_toward(t.lift, lift, 0.16 * dt * k); t.ext = move_toward(t.ext, ext, 0.8 * dt); t.flow = move_toward(t.flow, flow, dt * 1.8)
	v.shine(lights, eye, 0.0 if t.parked and ac == null else 1.0, sky.night, sky.t); _boom(t, ac, prog, dt, cam, sky)

func _boom(t: Truck, ac: Aircraft, prog: float, dt: float, cam: Camera3D, sky: Dictionary) -> void:
	var v := t.v; var b: Array = v.d.boom; var ry := Transform3D(Basis(Vector3.UP, t.yaw), Vector3.ZERO); var pv := Vector3(0, b[0], b[1]); var axis := Vector3(0, 0, b[1]); var turret := Transform3D(Basis(), axis) * ry * Transform3D(Basis(), -axis) * v.rest("turret"); v.put("turret", turret)
	var tilt := Transform3D(ry.basis * Basis(Vector3.RIGHT, t.lift), pv); v.put("arm", tilt); var tele := tilt * Transform3D(Basis(), Vector3(0, 0, -t.ext)); v.put("tele", tele); var end: Vector3 = tilt * Vector3(0, 0, -float(b[2]) - t.ext); var bk := Transform3D(ry.basis, end); v.put("basket", bk)
	var nrest: Vector3 = v.rest("nozzle").origin - v.rest("basket").origin; var npos := bk * nrest; var o := v.global_transform; var world_n := o * npos; var dir := Vector3(0, -0.5, -1) if t.aim == Vector3.ZERO else (t.aim - world_n).normalized(); var nb := Basis.looking_at(o.basis.inverse() * dir if t.aim != Vector3.ZERO else ry.basis * Vector3(0, -0.4, -1).normalized(), Vector3.UP); v.put("nozzle", Transform3D(nb, npos))
	v.pose("travel", {"turret": v.rest("turret"), "arm": Transform3D(Basis(Vector3.RIGHT, 0.16), pv), "tele": Transform3D(Basis(Vector3.RIGHT, 0.16), pv), "basket": Transform3D(Basis(), Transform3D(Basis(Vector3.RIGHT, 0.16), pv) * Vector3(0, 0, -float(b[2]))), "nozzle": Transform3D(Basis(), Transform3D(Basis(Vector3.RIGHT, 0.16), pv) * Vector3(0, 0, -float(b[2])) + nrest)})
	t.jet.visible = t.flow > 0.02 and v.visible and ac != null
	if not t.jet.visible: return
	var tip := world_n + dir * 1.5; var L := clampf(tip.distance_to(t.aim), 1.5, 9.0); var green := prog > 0.55; var col := Color(.95, .42, .06) if not green else Color(.22, .72, .16); var night: float = sky.night
	t.jet.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), tip); t.jet.set_instance_shader_parameter("kind", Vector4(2.0, t.flow * (1.0 if not green else 0.8), 10.0, t.side)); t.jet.set_instance_shader_parameter("from", Vector4(L, 0.10 if not green else 0.06, 0.25, 0.0)); t.jet.set_instance_shader_parameter("tint", Vector4(col.r, col.g, col.b, 0.10 * night))
	t.a += dt * (16.0 if not green else 6.0) * t.flow; var seen := FieldKit.pixels(cam, t.aim, 6.0) > 5.0
	while t.a >= 1.0:
		t.a -= 1.0
		if not seen: continue
		var p := t.aim + Vector3(randf_range(-1.3, 1.3), 0.15, randf_range(-1.3, 1.3))
		if not green or randf() < 0.3: puffs.spawn(p, dir * 1.5 + Vector3(randf_range(-1, 1), randf_range(0.6, 1.8), randf_range(-1, 1)), randf_range(2.4, 5.0), 0.9, randf_range(4.0, 7.5), Color(.93, .92, .90, .26 if not green else .10), FieldPuffs.STEAM)
		if randf() < 0.5: puffs.spawn(p, dir * 2.0 + Vector3(randf_range(-2, 2), randf_range(0.5, 2.0), randf_range(-2, 2)), randf_range(0.5, 1.0), 0.4, 1.6, Color(col.lerp(Color.WHITE, .35), .5), FieldPuffs.DROPS)
	if night > 0.2: lights.add(o * (bk * (Vector3(0.42, 3.74, -4.95) - v.rest("basket").origin)), Color(1, .95, .85), .2, 1.4, 0.9 * lights.dim(world_n.distance_to(cam.global_position) if cam != null else 100.0))

## From where the truck stands, along the service road, in behind the aircraft and up to the place.
func _way(p: Vector3, h: float, sp: Dictionary, ac: Aircraft, side: float, far: bool) -> FieldKit.Way:
	var back := -Units.dir(sp.h); var e: Vector3 = sp.p; var pts: Array = [p]
	if far or p.distance_to(e) > 70.0:
		pts.append(p + Units.dir(h) * 8.0); pts.append(Vector3(p.x, 0, 22.0) if p.z > 20.0 else p + Units.dir(h) * 14.0)
		if absf(e.z - ROAD_Z) < 260.0: pts.append(Vector3(p.x + signf(e.x - p.x) * 6.0, 0, ROAD_Z)); pts.append(Vector3((e + back * 16.0).x - signf(e.x - p.x) * 14.0, 0, ROAD_Z))
	else:                                        # wing to tail or back: a small loop behind the aircraft
		var g := Transform3D(Basis(Vector3.UP, Units.yaw(ac.heading)), ac.pos); var L: float = ac.perf().get("len", 38.0); pts.append(p + Units.dir(h) * 3.0); pts.append(g * Vector3(side * (L * 0.36 + 9.0), 0, L * 0.36)); pts.append(g * Vector3(side * (L * 0.36 + 9.0), 0, L * 0.50 + 6.0))
	pts.append(e + back * 14.0); pts.append(e + back * 5.0); pts.append(e); return FieldKit.Way.new(Airport.smooth_path(pts, 6.0))

func _back(p: Vector3, h: float, i: int) -> FieldKit.Way:
	var d := Units.dir(h); var r := Vector3(-d.z, 0, d.x) * float(trucks[i].side); var home: Vector3 = DEPOT[i]
	return FieldKit.Way.new(Airport.smooth_path([p, p + d * 3.0 + r * 6.0, p - d * 10.0 + r * 15.0, Vector3(p.x + r.x * 20.0, 0, ROAD_Z), Vector3(home.x + 34.0 * signf(p.x - home.x), 0, ROAD_Z), Vector3(home.x + 12.0, 0, 10.0), Vector3(home.x + 10.0, 0, 66.0), Vector3(home.x, 0, 70.0), home], 9.0))

# ------------------------------------------------------------------ water for the fire engines
## sim/vehicles.gd parks the engines in front of the station; the hose goes to the one that AirportField is filling.
func _water(f: AirportField, dt: float, cam: Camera3D, sky: Dictionary) -> void:
	var any := false; var n := 0; var engines := Sim.vehicles.filter(func(v): return v.kind == "fire"); var eye := cam.global_position if cam != null else Vector3.ZERO
	for i in 3:
		var home: Vector3 = engines[i].home if i < engines.size() else Vector3(-820 + (i - 1) * 9.0, 0, 46); var here: bool = i >= engines.size() or engines[i].pos.distance_to(engines[i].home) < 1.5; var on: bool = f.trucks[i].state == "refill" and here; var h: Array = hoses[i]
		if on: any = true
		if on and h[0] == null:
			var a := FieldProps.HYDRANT + Vector3(-0.42 if i > 0 else 0.0, 0.78, 0.0 if i > 0 else -0.42); var e := home + Vector3(1.55, 1.15, 1.4); var pts := FieldKit.curve([a, a + Vector3(-0.5, -0.35, -0.2), a + Vector3(-1.2, -0.71, -0.9 - i), (a + e) * 0.5 * Vector3(1, 0, 1) + Vector3(0, 0.07, -2.0 - i * 1.4), e * Vector3(1, 0, 1) + Vector3(1.8, 0.07, 0.8), e + Vector3(0.7, -0.75, 0.1), e], 8)
			var m := MeshInstance3D.new(); m.mesh = FieldKit.tube(pts, 0.062, 16); m.material_override = FieldKit.material("van"); m.set_instance_shader_parameter("paint", Color(.95, .80, .30)); add_child(m); h[0] = m
			var p := FieldVehicle.new().setup("person"); add_child(p); p.place(e * Vector3(1, 0, 1) + Vector3(1.0, 0, -0.9), 292.0, 0.0); h[1] = p
		for q in h: if q != null: q.visible = on and FieldKit.pixels(cam, home, 1.8) > 1.2
		if on and h[1] != null and h[1].visible: h[1].detail(true); h[1].put("arm_L", h[1].rest("arm_L") * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(62.0 + 3.0 * sin(_t * 0.7 + i))), Vector3.ZERO)); h[1].put("arm_R", h[1].rest("arm_R") * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(48.0)), Vector3.ZERO))
		if on and float(sky.night) > 0.2: lights.add(home + Vector3(1.6, 2.4, 1.4), Color(1, .9, .7), .25, 1.4, .8 * lights.dim(eye.distance_to(home))); lights.pool(home + Vector3(1.6, 0, 1.4), Vector3(1, 0, 0), 7.0, 8.0, Color(1, .9, .7), .35)
	hydrant.visible = FieldKit.pixels(cam, hydrant.position, 1.3) > 1.0; hydrant.detail(false)
