extends Node3D
## Draws Sim.vehicles and dresses occupied stands with loaders, catering, stairs, cones, chocks and ramp crew.
## Created by aircraft/aircraft_layer.gd, which calls update() every frame. Nothing here changes the simulation.

const Vis = preload("res://vehicles/ground_vehicle.gd")
const A = preload("res://airfield/af_kit.gd")
const TERMINAL_Z := 58.0             # south of this the terminal hides vehicles from the tower
const VEST := Color(.8, .8, .8)
const ONLY := {"clean": ["catering", "stairs"], "fuel": ["fuel", "stairs"], "load": ["belt", "loader", "stairs"], "stairs": ["stairs"]}      ## who works on a plane that stays for days

class Item:                          # one dressing vehicle at a stand
	var vis: Vis
	var kind := ""
	var path := PackedVector3Array()
	var hdg := PackedFloat32Array()
	var lim := PackedFloat32Array()
	var s := 0.0
	var i := 0
	var v := 0.0
	var state := "wait"              # wait, in, work, stow, out
	var t := 0.0
	var raise_ := 0.0
	var sill := 2.2
	var lane := 0.0
	var leave := 200.0
	var still := 0.0                 # s that nothing about it has moved

class Stand:
	var id := ""
	var ac: Aircraft
	var sg := -1.0
	var nose := Vector3.ZERO
	var items: Array = []
	var people: Array = []
	var cones := PackedVector3Array()
	var chocks: Array = []
	var cones_n := 0.0
	var gone := false
	var every := 1                   # looked at in every 8th picture when everything here stands still, otherwise as often as the fastest of them needs (_pace)
	var late := 0.0
	var lit := []                    # items that drive: their lamps are written in every picture

class Person:
	var vis: Vis
	var pos := Vector3.ZERO
	var heading := 0.0
	var goal := Vector3.ZERO
	var face := 0.0
	var phase := randf() * 6.0
	var role := ""
	var sp := 0.0
	var still := 0.0

var layer: Node3D
var sim_vis := {}                    # vehicle id -> {vis, off, rev, h, model}
var dressed := {}                    # stand id -> Stand
var walkers := {}                    # Aircraft -> Person (push-back headset, marshaller)
var cones: MultiMesh                 # those near the eye
var cones_far: MultiMesh             # those a few pixels high
var chocks: MultiMesh
var boxes: MultiMesh                 # what throws the shadows of everything small in the picture
var _boxed := 0
var shady := {}                      # GroundVehicleVisual -> true: who throws the shadow of a box
var _around := AABB()
var t := 0.0
var scan := 0.0
var lanes: Array = []
var _roads_due := false
var roads: RoadLife                  ## traffic that no flight asked for
var provided := {}
var cp := Vector3.ZERO
var _n := 0                          ## pictures so far; what stands still is looked at only in every 16th (_rest)
var _jump := true                    ## the eye has jumped: everything looks again now
var _soon := 4                       ## 4 while the eye takes a step or zooms: what is in sight looks again in each of these pictures. 3, 2, 1 afterwards: the rest has its turn in these three
var _eye := Vector4.ZERO
var _rate := 60.0                    ## pictures in one simulated second
var _cone_key := 0

func _ready() -> void:
	cones = _mm("cone", 640); cones_far = _mm("cone", 640); cones_far.mesh = _coarse(cones.mesh); chocks = _mm("chock", 260); boxes = _boxes(512)
	Bus.settings_changed.connect(func(): scan = 0.0)
	Bus.shift_started.connect(func(_c): clear())
	roads = RoadLife.new(); roads.name = "Roads"; roads.boss = self; add_child(roads); clear()

func _mm(kind: String, n: int) -> MultiMesh:
	var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.mesh = Vis.library(kind).solid; m.instance_count = n; m.visible_instance_count = 0; m.custom_aabb = AABB(Vector3(-1500, -1, -900), Vector3(3500, 4, 1100))
	var i := MultiMeshInstance3D.new(); i.multimesh = m; i.material_override = Vis.material(); i.name = kind.capitalize() + "s"; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(i); i.set_instance_shader_parameter("wear", .5); return m

const BOX := 22.0                    ## pixels: a vehicle no longer than that throws the shadow of a box
const BOX_UP := 12.0                 ## the same with its deck or belt at the door

func _boxes(n: int) -> MultiMesh:
	var cube := A.new(); cube.box(Vector3(0, -0.5, 0), Vector3.ONE, Color.WHITE, 0, 0.0, Color(0, 0, 0, 0), -1, true); var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.mesh = cube.mesh(); m.instance_count = n; m.visible_instance_count = 0
	var i := MultiMeshInstance3D.new(); i.multimesh = m; i.name = "FarShadows"; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(i); return m

## The shadow of a vehicle or a person `px` pixels long: none below five pixels (it would be one or two) and none where the sun's shadow does not reach, that of a box,
## all of them in one draw, up to BOX, its own above.
func throw(v: Vis, p: Vector3, size: float, px: float) -> void:
	var seen: bool = px > 5.0 and layer.shades(p, size + 40.0); var small := px <= (BOX if v.stowed else BOX_UP) and (shady.has(v) or _boxed + v.trailers.size() + 8 < boxes.instance_count); v.cast(seen and not small)
	if seen and small: shady[v] = true
	else: shady.erase(v)

## Every picture, for all that throw a box: a vehicle that rests between two looks at it (_rest) keeps its shadow.
func _shade() -> void:
	_boxed = 0; var gone := []
	for v in shady:
		if not is_instance_valid(v) or v.is_queued_for_deletion() or not v.visible: gone.append(v); continue
		if _boxed + v.trailers.size() >= boxes.instance_count: break
		_box(v)
		for c in v.trailers: _box(c)
	for v in gone: shady.erase(v)
	boxes.visible_instance_count = _boxed; if _boxed > 0: boxes.custom_aabb = _around.grow(9.0)

func _box(v: Vis) -> void:
	var b := v.box(); boxes.set_instance_transform(_boxed, b); _around = AABB(b.origin, Vector3.ZERO) if _boxed == 0 else _around.expand(b.origin); _boxed += 1

## The coarsest level the vehicle bake made of a mesh, as a mesh of its own.
func _coarse(m: Mesh) -> ArrayMesh:
	var d: Dictionary = RenderingServer.mesh_get_surface(m.get_rid(), 0); var lods: Array = d.get("lods", []); if lods.is_empty(): return m
	var a := m.surface_get_arrays(0); var raw: PackedByteArray = lods[-1].index_data; var ix := PackedInt32Array(); var wide: bool = d.vertex_count > 65535
	for i in raw.size() / (4 if wide else 2): ix.append(raw.decode_u32(i * 4) if wide else raw.decode_u16(i * 2))
	a[Mesh.ARRAY_INDEX] = ix; var out := ArrayMesh.new(); out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return out

func clear() -> void:
	for id in sim_vis: sim_vis[id].vis.queue_free()
	for id in dressed: _free_stand(dressed[id])
	for ac in walkers: walkers[ac].vis.queue_free()
	sim_vis.clear(); dressed.clear(); walkers.clear(); scan = 0.0; lanes = []; _cone_key = 0; shady.clear()
	for id in Airport.stands: lanes.append(Airport.stands[id].x) # the career airport can grow between shifts
	_roads_due = true

func update(dt: float, sdt: float, eye: Vector3) -> void:
	t += dt; cp = eye; _n += 1; _rate = 1.0 / clampf(sdt, .004, .2); var now := Vector4(eye.x, eye.y, eye.z, layer.fov_tan * 40.0); var moved := now.distance_to(_eye) > 2.0
	_jump = moved and eye.distance_to(Vector3(_eye.x, _eye.y, _eye.z)) > 15.0; _soon = 4 if moved else maxi(_soon - 1, 0); if moved or _n % 16 == 0: _eye = now
	_sim(sdt, dt); scan -= dt
	if scan <= 0.0: scan = .5; _scan()
	for id in dressed: _stand(dressed[id], sdt)
	if _roads_due: _roads_due = false; roads.start()
	roads.update(sdt)
	_walkers(sdt); _cones(); if _soon > 0 or _n % 2 == 0: _shade()

## Something at p that stands still or is tiny: not its turn in this picture?
func _rest(who: int, p: Vector3, every := 16, size := 45.0) -> bool:
	if _soon == 0: return (_n + who) % every != 0
	return not _jump and (_n + who) % (every if _soon == 4 else mini(every, 3)) != 0 and not layer.seen(p, size)

## How many pictures something with this speed (m/s) needs to move by one point of the screen: no need to look at it more often.
func _pace(v: Vis, speed: float, most := 4) -> int: return clampi(int(_rate * float(v.d.get("len", 1.8)) / maxf(v.px * absf(speed), .01)), 1, most)

func _px(p: Vector3, size: float) -> float: return size * layer.view_h * .5 / layer.fov_tan / maxf(cp.distance_to(p), 1.0)

func _look(v: Vis, p: Vector3) -> void: ## level of detail and shadows
	var l: float = v.d.get("len", 1.8); var px := _px(p, l); v.px = px; var fog: bool = cp.distance_to(p) < layer.vis_m * 1.5; v.visible = px > 1.6 and fog
	if v.visible: throw(v, p, l, px); v.set_close(px > 42.0 and absf(v.speed) > .05 or px > 110.0)

# ------------------------------------------------------------------ vehicles of the simulation
func _sim(sdt: float, dt: float) -> void:
	provided = {}; var seen := {}
	for v in Sim.vehicles:
		provided[v.kind] = true; seen[v.id] = true; var e: Dictionary = sim_vis.get(v.id, {})
		if not e.is_empty(): # one that stands and does nothing
			e.still = e.still + sdt if not v.lights and v.get("state", "") != "ready" and v.speed < .01 and v.pos == e.at and v.ac_id == e.with else 0.0; e.at = v.pos; e.with = v.ac_id
			if e.still > 3.0 and e.vis.pos == e.rest and _rest(v.id, v.pos): continue
			e.late += sdt; var state: String = v.get("state", "")
			if state != "ready" and state != "push" and e.rest != Vector3.INF and _rest(v.id, v.pos, _pace(e.vis, maxf(v.speed, 6.5 if state != "service" and absf(float(e.get("shift", 0.0))) > .05 else 1.0), 5) if layer.seen(v.pos, 45.0) else 8): _glow(e.vis, v.lights, v.kind, v.id); continue
			e.rest = e.vis.pos
		var ac: Aircraft = _aircraft(v.ac_id); var model: String = v.kind if VehicleData.D.has(v.kind) else "ops"
		if v.kind == "tug" and ac and AircraftTypes.T[ac.type].size >= 4: model = "tug_heavy"
		if e.is_empty() or e.model != model and (v.kind != "tug" or ac):
			if not e.is_empty(): e.vis.queue_free()
			var wide: bool = ac != null and AircraftTypes.T[ac.type].size >= 4; var g := Vis.new(); g.setup(model, (3 if v.id % 3 else 2) if v.kind == "baggage" else 0, "dolly" if wide or v.id % 4 == 0 else "cart"); g.name = "V_%s_%d" % [v.kind, v.id]; add_child(g)
			e = {"vis": g, "model": model, "off": Vector3.ZERO, "h": float(v.heading), "rev": false, "still": 0.0, "at": v.pos, "with": v.ac_id, "rest": Vector3.INF, "late": sdt}; g.pos = v.pos; g.heading = v.heading; sim_vis[v.id] = e
		_draw_sim(v, e, ac, e.late); e.late = 0.0
	if sim_vis.size() > seen.size():
		for id in sim_vis.keys(): if not seen.has(id): sim_vis[id].vis.queue_free(); sim_vis.erase(id)

func _aircraft(id: int) -> Aircraft:
	if id == 0: return null
	for a in Sim.aircraft: if a.id == id: return a
	return null

func _draw_sim(v: Dictionary, e: Dictionary, ac: Aircraft, sdt: float) -> void:
	var p: Vector3 = v.pos; var h: float = v.heading; var g: Vis = e.vis; var want := Vector3.ZERO; var hitched := false; var shift := 0.0; var state: String = v.get("state", "")
	if ac and layer.visuals.has(ac):
		if v.kind == "tug" and state in ["ready", "push"]: # at the drawn nose gear, which is not exactly where the table puts it
			var q := _hitch(ac, e.model); want = q[0] - p; hitched = true; h = q[1]
		elif v.kind in ["fuel", "baggage", "bus"] and ac.gs < 1.0 and ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]:
			var dd: Dictionary = AircraftData.D[ac.type]; var side := 1.0 if v.kind == "bus" else -1.0; var lat: float = (p.x - ac.pos.x) * side; var least: float = dd.W + {"fuel": 11.2, "baggage": 9.6, "bus": 11.5}[v.kind]
			if lat < least and lat > -2.0 and p.z < minf(ac.pos.z + AircraftTypes.T[ac.type].nose + 3.0, 53.8): shift = ac.pos.x + side * least - p.x
			if state == "service" and e.has("arr"): h = e.arr
	e.shift = move_toward(e.shift, shift, sdt * 6.5) if e.has("shift") else shift
	p.x += e.shift
	if state == "to_stand": e.arr = v.heading
	elif state != "service": e.erase("arr")
	e.off = want if hitched and state == "push" and e.off.distance_to(want) < 6.0 and g.speed > .4 else e.off.move_toward(want, sdt * 1.2) if e.off.distance_to(want) < 14.0 else want
	# a truck that has to turn right round next to an aircraft backs out instead of spinning on the spot
	var rel := Units.turn(e.h, h)
	if not e.rev and absf(rel) > 128.0 and v.speed > .05 and g.trailers.is_empty() and not hitched: e.rev = true
	elif e.rev and absf(rel) < 104.0: e.rev = false
	var to := Units.turn(e.h, h + (180.0 if e.rev else 0.0)); e.h = fposmod(e.h + clampf(to * (1.0 - exp(-sdt * 5.0)), -sdt * 95.0, sdt * 95.0), 360.0)
	if hitched: e.h = h if absf(to) < 25.0 else e.h
	g.place(p + e.off, e.h, sdt); _look(g, g.pos)
	if g.movers.has("towbar"): g.movers.towbar[0].visible = hitched
	var moving := absf(g.speed) > .25; g.lamps((1.0 if layer.night > .15 or v.kind == "fire" and v.lights else 0.0) * (1.0 if v.lights or moving else 0.0), layer.night * .4 * (1.0 if v.lights or moving else 0.0) + g.braking * .8, _flash(v.kind, v.id) if v.lights or hitched else 0.0, layer.night * (1.0 if v.kind == "bus" else .3))
	_glow(g, v.lights or hitched, v.kind, v.id)

## Tug pose at the real nose gear: [position, heading].
func _hitch(ac: Aircraft, model: String) -> Array:
	var vis: AircraftVisual = layer.visuals[ac].vis; var d: Dictionary = vis.d; var st: float = clampf(layer.visuals[ac].steer, -55.0, 55.0); var nose: Vector3 = ac.pos + Units.dir(ac.heading) * (d.mlg - d.nlg - vis.z_off); var dir := Units.dir(ac.heading + st); var p: Vector3 = nose + dir * float(VehicleData.D[model].front); p.y = 0.0
	return [p, fposmod(ac.heading + st + 180.0, 360.0)]

func _flash(kind: String, id: int) -> float:
	var p := fposmod(t * (1.35 if kind == "fire" else 1.1) + id * .37, 1.0)
	if kind == "fire": return 1.0 if p < .10 or p > .18 and p < .28 else .02
	return 1.0 if p < .10 else exp(-(p - .10) * 16.0)

func _glow(g: Vis, on: bool, kind: String, id: int) -> void:
	var dist := cp.distance_to(g.pos); if not g.visible or not layer.all_lamps and not layer.seen(g.pos, 40.0 + dist * layer.fov_tan * 20.0 / layer.view_h): return      # nobody looks there (aircraft_layer.gd, _shine)
	var n: float = layer.night; var f := _flash(kind, id) if on and g.d.has("beacon") else 0.0; var heads: bool = n > .15 and g.d.has("head") and (absf(g.speed) > .25 or kind == "fire" and on)
	if on and g.px > 20.0 and g.d.has("beacon"): g.lamps(g._lamp.x, g._lamp.y, f, g._lamp.w)      # the lamp blinks between two looks at the vehicle, too
	if f <= .05 and not heads: return
	var dim: float = layer.haze_dim(dist); var xf := g.global_transform
	if f > .05:
		var col := Color(1, .06, .04) if kind == "fire" else Color(1, .50, .06)
		for b in g.d.beacon: layer.add_glare(xf * Vector3(b[0], b[1], b[2]), col, 1.4 if kind == "fire" else .8, 2.6 if kind == "fire" else 1.8, f * dim * lerpf(.35, 1.0, layer.light_dim) * (1.3 if kind == "fire" else .7))
		if n > .2 and dist < 900.0: layer.add_pool(Vector3(g.pos.x, 0, g.pos.z - 8.0), Vector3(0, 0, 1), 16.0, 16.0, col, f * .022 * n)
	if heads:
		var a: Array = g.d.head; var fwd := -xf.basis.z; var to := (cp - g.pos).normalized(); var c := maxf(fwd.dot(to), 0.0); var i := pow(c, 40.0) + pow(c, 8.0) * .15 + .03
		if fwd.dot(to) > -.1:
			for s in [-1.0, 1.0]: layer.add_glare(xf * Vector3(a[0] * s, a[1], a[2]), Color(1, .94, .82), .4 + 1.8 * i, 1.3 + 2.0 * i, (.25 + 1.2 * i) * dim * n)
		if dist < 1100.0: layer.add_pool(xf * Vector3(0, 0, a[2]), Vector3(fwd.x, 0, fwd.z).normalized(), 26.0, 9.0, Color(1, .92, .78), .05 * n * dim)

# ------------------------------------------------------------------ dressing the stands
func _rng(ac: Aircraft) -> float: return fposmod(absf(float(hash(ac.callsign + ac.stand))) * .0000917, 1.0)

func _due(ac: Aircraft) -> float: ## seconds until this aircraft wants to leave, large when unknown
	if ac.phase == Aircraft.Phase.ARRIVED: return 9999.0
	return ac.sched_time - Sim.time if ac.sched_time > 0.0 else (9999.0 if ac.request != &"PUSH" else 40.0)

func _scan() -> void:
	var here := {}
	for ac in Sim.aircraft:
		if ac.stand == "" or not Airport.stands.has(ac.stand) or not ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED] or ac.gs > .4: continue
		here[ac.stand] = ac; var s: Stand = dressed.get(ac.stand)
		if s and s.ac != ac and s.ac.type == ac.type and not s.gone: s.ac = ac # the arrival has become the next departure: keep the crew
		elif s and s.ac != ac: _free_stand(s); dressed.erase(ac.stand); s = null
		if s == null: dressed[ac.stand] = _dress(ac)
	for q in LongStay.list: # those that stay: cones and chocks for all, a crew for some
		if q.stand == "" or here.has(q.stand): continue
		here[q.stand] = q.ac; var s: Stand = dressed.get(q.stand)
		if s and s.ac != q.ac: _free_stand(s); dressed.erase(q.stand); s = null
		if s == null: dressed[q.stand] = _dress(q.ac)
	for id in dressed.keys():
		var s: Stand = dressed[id]
		if not here.has(id):
			s.gone = true
			if s.items.is_empty() and s.people.is_empty() or not Sim.aircraft.has(s.ac) and Sim.aircraft.is_empty(): _free_stand(s); dressed.erase(id)

func _free_stand(s: Stand) -> void:
	for it in s.items: it.vis.queue_free()
	for p in s.people: p.vis.queue_free()

func _lane(x: float, sg: float) -> float: ## distance from the stand centre line to the free lane on that side
	var best := 1e9
	for q in lanes: if (q - x) * sg > 1.0: best = minf(best, (q - x) * sg)
	return best * .5 if best < 100.0 else 27.0

func _dress(ac: Aircraft) -> Stand:
	var s := Stand.new(); s.id = ac.stand; s.ac = ac; var st: Dictionary = Airport.stands[ac.stand]; var T: Dictionary = AircraftTypes.T[ac.type]; var d: Dictionary = AircraftData.D[ac.type]; s.nose = Vector3(ac.pos.x, 0, ac.pos.z + T.nose); var r := _rng(ac); var due := _due(ac)
	var fresh := ac.phase == Aircraft.Phase.ARRIVED # just parked: the crew drives in; otherwise it has been here for a while
	var stay: bool = ac.tags.has("long"); var crew: String = ac.tags.long.crew if stay else ""
	var C: float = d.C; var add := func(kind: String, side: float, back: float, sill: float, gap: float, leave: float, delay: float) -> void:
		if due < leave or stay and not kind in ONLY.get(crew, []): return
		var it := Item.new(); it.kind = kind; it.sill = sill; it.leave = leave; it.lane = _lane(s.nose.x, side); it.t = delay; it.vis = Vis.new(); it.vis.setup(kind); it.vis.set_meta("side", side); it.vis.set_meta("back", back); it.vis.set_meta("lat", minf(d.W + gap, it.lane - 1.0)); add_child(it.vis); s.items.append(it)
		_make_path(s, it, true)
		if fresh: it.vis.visible = false
		else: it.state = "work"; it.raise_ = 1.0; it.s = 1e6; _pose_item(it, 0.0)
	if st.kind != "ga":
		var wide: bool = T.size >= 4
		var k := 0
		for c in d.cargo: # belly doors on the right, main deck doors on the left
			var main: bool = c.size() > 4 and ac.type in ["B748", "B763"]; var sill: float = C + c[1]
			if c.size() > 4 and not main: continue
			if k > 2 or (k == 1 and r < .25 and not wide): break
			k += 1; add.call("loader" if main or wide and c[2] > 1.5 else "belt", 1.0 if main else -1.0, c[0], sill, 3.0 if main or wide and c[2] > 1.5 else 3.7, 210.0 + 60.0 * k, 14.0 + 11.0 * k + r * 9.0)
		if T.size == 2 and d.cargo.is_empty(): pass
		var pax: Array = d.doors.filter(func(q): return q[4] < 2)
		if ac.airline != "" and st.kind == "gate" and pax.size() > 0 and T.size >= 3:
			if r > .3: add.call("catering", -1.0, pax[-1][0] - (.0 if pax.size() < 3 else .0), C + pax[-1][1], 3.95, 480.0 + 200.0 * r, 30.0 + 20.0 * r)
			if (wide or r < .4) and pax[0][0] < d.cargo[0][0] - 2.2: add.call("catering", -1.0, pax[0][0], C + pax[0][1], 3.95, 600.0, 42.0)
		if st.kind != "gate" and pax.size() > 0: add.call("stairs", 1.0, pax[0][0], C + pax[0][1], 3.45, 150.0, 12.0 + 6.0 * r)
		if stay or not provided.has("fuel") and r > .35: add.call("fuel", -1.0, d.L * (.34 if T.size < 4 else .30), 0.0, 11.2, 420.0, 60.0)
		# crew
		var lb: float = d.cargo[-1][0] if not d.cargo.is_empty() else d.L * .7
		if not stay or crew == "load": for q in [[-(d.W + 9.4), lb - .9], [-(d.W + 8.6), lb + 1.9]]: _person(s, "load", _at(s, q[0], q[1]), 90.0 + r * 30.0, fresh)
		if not stay or crew != "": _person(s, "agent", _at(s, -3.2, -1.8), 0.0, fresh)
	# cones: wing tips, engines, nose and tail
	var tx: float = d.tip[0]; var tz: float = d.tip[2]
	for sd in [-1.0, 1.0]:
		s.cones.append(_at(s, sd * (tx - .8), tz - 1.6)); s.cones.append(_at(s, sd * (tx - .6), tz + d.chord * .5 + .8))
		if T.size >= 2:
			for e in d.eng: if e[0] * sd > 0.0: s.cones.append(_at(s, e[0], e[2] - 1.8))
			if T.size >= 3: s.cones.append(_at(s, sd * (d.hstab[0] + 3.5 if d.hstab.size() > 0 else 5.0), d.L - 2.5))
	s.cones.append(_at(s, 0, -1.6)); s.cones.append(_at(s, .6, d.L + 1.6)); s.cones_n = 0.0 if fresh else float(s.cones.size())
	var zoff: float = d.mlg - T.nose; s.chocks.append([_at(s, 0, d.nlg), d.wheel_r[1]])
	for q in d.gear: s.chocks.append([_at(s, q[0], q[1]), d.wheel_r[0]])
	return s

## World point from metres right of the centre line (as seen from the tower: east) and metres behind the nose (north).
func _at(s: Stand, east: float, back: float) -> Vector3: return Vector3(s.nose.x + east, 0, s.nose.z - back)

func _person(s: Stand, role: String, p: Vector3, face: float, fresh: bool) -> void:
	var q := Person.new(); q.role = role; q.vis = Vis.new(); q.vis.setup("person"); add_child(q.vis); q.goal = p; q.face = face; q.pos = p if not fresh else Vector3(p.x + randf_range(-3, 3), 0, TERMINAL_Z); q.heading = face; s.people.append(q)

## In: up the lane from the terminal, a right-angle turn and straight to the door. Out: back into the lane, then forward to the terminal.
func _make_path(s: Stand, it: Item, inbound: bool) -> void:
	var sg: float = it.vis.get_meta("side"); var back: float = it.vis.get_meta("back"); var lat: float = it.vis.get_meta("lat"); var ln: float = maxf(it.lane, lat + .5); var r := clampf(ln - lat, .6, 7.0); var face := 90.0 if sg < 0.0 else 270.0; var pts := []; it.path.clear(); it.hdg.clear(); it.lim.clear()
	var start := s.nose.z - TERMINAL_Z
	var put := func(la: float, ba: float, h: float, l: float) -> void: it.path.append(_at(s, sg * la, ba)); it.hdg.append(h); it.lim.append(l)
	if inbound:
		var b0 := back - r
		if b0 > start: for i in range(0, int((b0 - start) / 2.0) + 1): put.call(ln, start + i * 2.0, 0.0, 5.0)
		for i in 13: var a := i / 12.0 * PI * .5; put.call(ln - r + r * cos(a), b0 + r * sin(a), rad_to_deg(a) * -sg, 2.2)
		for i in range(1, 9): put.call(lerpf(ln - r, lat, i / 8.0), back, face, 1.4 if i < 5 else .7)
	else:
		for i in 9: put.call(lerpf(lat, ln - r, i / 8.0), back, face, -1.3)
		for i in range(1, 13): var a := i / 12.0 * PI * .5; put.call(ln - r + r * sin(a), back + r - r * cos(a), face + rad_to_deg(a) * -sg, -1.5)
		var n := int((back + r - start) / 2.0) + 2
		for i in range(1, n + 1): put.call(ln, back + r - i * 2.0, 180.0, 5.0)
	it.s = 0.0; it.i = 0; it.v = 0.0

func _follow(it: Item, dt: float) -> bool: ## true at the end
	var n := it.path.size(); var rev := it.lim[it.i] < 0.0; var want := absf(it.lim[it.i]); var ahead := 0.0
	for k in range(it.i, mini(it.i + 9, n - 1)):
		ahead += it.path[k].distance_to(it.path[k + 1]); var l := absf(it.lim[k + 1]) if (it.lim[k + 1] < 0.0) == rev and k + 1 < n - 1 else 0.0; want = minf(want, sqrt(l * l + 2.0 * .8 * maxf(ahead - it.s, 0.0)) + .12)
	it.v = move_toward(it.v, want, dt * 1.6); it.s += it.v * dt
	while it.i < n - 1:
		var l := it.path[it.i].distance_to(it.path[it.i + 1])
		if it.s < l: break
		it.s -= l; it.i += 1
	if it.i >= n - 1: it.i = n - 1; it.s = 0.0; return true
	return false

func _pose_item(it: Item, dt: float) -> void:
	var n := it.path.size(); var i := mini(it.i, n - 1); var p := it.path[n - 1]; var h := it.hdg[n - 1]
	if it.state in ["in", "out"] and i < n - 1:
		var f := clampf(it.s / maxf(it.path[i].distance_to(it.path[i + 1]), .01), 0.0, 1.0); p = it.path[i].lerp(it.path[i + 1], f); h = it.hdg[i] + Units.turn(it.hdg[i], it.hdg[i + 1]) * f
	elif it.state == "stow": p = it.path[n - 1]
	if it.vis.pos == Vector3.ZERO: it.vis.pos = p; it.vis.heading = h
	it.vis.place(p, h, dt); it.vis.raise(it.sill, smoothstep(0.0, 1.0, it.raise_)); _look(it.vis, p)
	var on := it.state in ["in", "out"]; var nt: float = layer.night
	it.vis.lamps(nt * (1.0 if on else 0.0), nt * .4 * (1.0 if on else 0.0) + it.vis.braking * .8, _flash(it.kind, int(it.lane * 13.0)) if on else 0.0, nt * .3)
	if on: _glow(it.vis, true, it.kind, int(it.lane * 13.0))

func _stand(s: Stand, dt: float) -> void:
	s.late += dt
	var turn := s.every > 1; var every := s.every if layer.seen(s.nose, 80.0) else (24 if s.every == 8 and s.lit.is_empty() else 8)      # beside the picture: often enough for a security camera
	if every > 1 and _rest(s.get_instance_id(), s.nose, every, 80.0):
		for it: Item in s.lit: _glow(it.vis, true, it.kind, int(it.lane * 13.0))
		return
	dt = s.late; s.late = 0.0; s.every = 8; s.lit.clear()
	var ac := s.ac; var due := _due(ac) if not s.gone else -1.0; var push: bool = s.gone or ac.request == &"PUSH" or ac.phase == Aircraft.Phase.PUSHBACK or ac.has_clearance and due < 90.0
	for k in range(s.items.size() - 1, -1, -1):
		var it: Item = s.items[k]; var go: bool = push or due < it.leave
		match it.state:
			"wait":
				if go: it.vis.queue_free(); s.items.remove_at(k); continue
				it.t -= dt; it.vis.visible = false
				if it.t <= 0.0: it.state = "in"
			"in":
				if _follow(it, dt): it.state = "work"; it.t = 1.5
			"work":
				it.t -= dt
				if it.t <= 0.0: it.raise_ = move_toward(it.raise_, 1.0, dt * .11)
				if go: it.state = "stow"
			"stow":
				it.raise_ = move_toward(it.raise_, 0.0, dt * .16)
				if it.raise_ <= 0.0 or push and it.raise_ < .55: it.state = "out"; _make_path(s, it, false)
			"out":
				it.raise_ = move_toward(it.raise_, 0.0, dt * .16)
				if _follow(it, dt): it.vis.queue_free(); s.items.remove_at(k); continue
		if it.state == "wait": continue              # counting down
		it.still = it.still + dt if it.state == "work" and (it.raise_ >= 1.0 or it.t > 0.0) else 0.0
		if it.state in ["in", "out"]: s.lit.append(it)
		if it.still < 1.5: s.every = mini(s.every, _pace(it.vis, maxf(it.v, 1.0)))
		elif not turn and _soon == 0 and _rest(it.get_instance_id(), it.vis.pos): continue
		_pose_item(it, dt)
	# cones are put out and collected one at a time
	s.cones_n = move_toward(s.cones_n, 0.0 if push else float(s.cones.size()), dt * (.55 if push else .30)); if s.cones_n != (0.0 if push else float(s.cones.size())): s.every = mini(s.every, 4)
	for k in range(s.people.size() - 1, -1, -1):
		var p: Person = s.people[k]; var left := false
		if push or due < 160.0: p.goal = Vector3(s.nose.x + (-9.0 if p.goal.x < s.nose.x else 9.0), 0, TERMINAL_Z); p.face = 180.0; left = p.pos.distance_to(p.goal) < .6
		elif p.role == "agent" and s.cones_n < s.cones.size() - .5: p.goal = s.cones[clampi(int(s.cones_n), 0, s.cones.size() - 1)] + Vector3(.5, 0, .4)
		elif p.role == "agent" and p.pos.distance_to(p.goal) < .5 and randf() < dt * .03: p.goal = _at(s, randf_range(-6, -3), randf_range(-3, 12)); p.face = randf() * 360.0
		if left or s.gone and s.items.is_empty() and p.pos.z > TERMINAL_Z - 4.0: p.vis.queue_free(); s.people.remove_at(k); continue
		var work := p.role == "load" and not push; p.still = p.still + dt if p.sp < .01 and p.pos.distance_to(p.goal) < .12 else 0.0
		if p.still < 1.5: s.every = mini(s.every, _pace(p.vis, 2.0))
		elif work: s.every = mini(s.every, _pace(p.vis, .6, 8))
		elif not turn and _soon == 0 and _rest(p.get_instance_id(), p.pos): continue
		_walk(p, dt, 1.0 if work else 0.0)

func _walk(p: Person, dt: float, work := 0.0, l := Vector2.ZERO, r := Vector2.ZERO, run := 1.5) -> void:
	var v := p.goal - p.pos; v.y = 0.0; var dist := v.length(); var sp := minf(run, dist * 1.5) if dist > .12 else 0.0; p.sp = lerpf(p.sp, sp, 1.0 - exp(-dt * 5.0))
	if dist > .12: p.pos += v / dist * minf(p.sp * dt, dist)
	var want := Units.hdg_of(v) if dist > .4 else p.face; p.heading = fposmod(p.heading + Units.turn(p.heading, want) * (1.0 - exp(-dt * 5.0)), 360.0); p.phase += dt * (p.sp * 4.4 + (1.1 if work > 0.0 else 0.0))
	var px := _px(p.pos, 1.8); p.vis.px = px; p.vis.visible = px > 2.2 and cp.distance_to(p.pos) < layer.vis_m
	if not p.vis.visible: return
	p.vis.position = p.pos + Vector3(0, absf(sin(p.phase)) * .03 * minf(p.sp, 1.0), 0); p.vis.rotation.y = Units.yaw(p.heading); throw(p.vis, p.pos, 1.8, px)
	if work > 0.0 and p.sp < .2: var a := 35.0 + 40.0 * maxf(sin(p.phase), 0.0); l = Vector2(a, 6); r = Vector2(a, 6)
	if px > 7.0: p.vis.stride(p.phase, clampf(p.sp / 1.2, 0.0, 1.0), l, r)
	else: p.vis.stand()

# ------------------------------------------------------------------ marshaller and headset man
func _walkers(dt: float) -> void:
	var need := {}
	for ac in Sim.aircraft:
		if ac.phase == Aircraft.Phase.PUSHBACK: need[ac] = "headset"
		elif ac.phase == Aircraft.Phase.TAXI_IN and ac.stand != "" and Airport.stands.has(ac.stand) and Airport.stands[ac.stand].kind != "gate" and absf(ac.pos.z - Airport.stands[ac.stand].z) < 95.0 and absf(ac.pos.x - Airport.stands[ac.stand].x) < 60.0: need[ac] = "marshal"
	for ac in walkers.keys():
		if need.get(ac, "") != walkers[ac].role:
			var w: Person = walkers[ac]; w.goal = Vector3(w.pos.x, 0, TERMINAL_Z); w.role = "leave"; _walk(w, dt)
			if w.pos.distance_to(w.goal) < 1.0 or not Sim.aircraft.has(ac): w.vis.queue_free(); walkers.erase(ac)
	for ac in need:
		var w: Person = walkers.get(ac)
		if w == null:
			w = Person.new(); w.role = need[ac]; w.vis = Vis.new(); w.vis.setup("person"); add_child(w.vis); walkers[ac] = w; w.pos = _walker_goal(ac, w.role); w.heading = ac.heading
		if w.role == "leave": continue
		w.goal = _walker_goal(ac, w.role); w.face = fposmod(ac.heading + (180.0 if w.role == "marshal" else 0.0), 360.0)
		if w.role == "marshal": var a := 120.0 + 32.0 * sin(t * 4.2); var stop: bool = ac.pos.distance_to(Airport.stand_pos(ac.stand, ac.type)) < 5.0; _walk(w, dt, 0.0, Vector2(0, 165 if stop else a), Vector2(0, 165 if stop else a))
		else: _walk(w, dt, 0.0, Vector2.ZERO, Vector2(20, 5), 3.2)
		if layer.night > .2: for sd in [-1.0, 1.0]: if w.role == "marshal": layer.add_glare(w.vis.global_transform * Vector3(sd * .8, 1.9 + .25 * sin(t * 4.2), 0), Color(1, .35, .08), .35, 1.5, .5)

func _walker_goal(ac: Aircraft, role: String) -> Vector3:
	if role == "marshal": var st: Dictionary = Airport.stands[ac.stand]; return Vector3(st.x, 0, st.z + 9.0)
	var d: Dictionary = AircraftData.D[ac.type]; return ac.pos * Vector3(1, 0, 1) + Units.dir(ac.heading) * (AircraftTypes.T[ac.type].nose - d.nlg + 1.0) + Units.dir(ac.heading + 90.0) * (4.5 + d.W)

func _cones() -> void:
	var n := 0; var far := 0; var c := 0; var small: bool = layer.fov_tan > .9; var key := int(small) + 2
	for id in dressed: var s: Stand = dressed[id]; if cp.distance_to(s.nose) <= 1700.0: key = (key * 1000003) ^ (s.get_instance_id() + int(ceil(s.cones_n)) * 4 + int(s.cones_n > 1.0) * 2 + int(_px(s.nose, .75) > 14.0))
	if key == _cone_key: return                    # nobody has moved one, and none has come near or gone far
	_cone_key = key
	for id in dressed:
		var s: Stand = dressed[id]
		if cp.distance_to(s.nose) > 1700.0: continue
		var near := _px(s.nose, .75) > 14.0
		for i in mini(int(ceil(s.cones_n)), s.cones.size()):
			if n >= cones.instance_count or far >= cones_far.instance_count: break
			if near: cones.set_instance_transform(n, Transform3D(Basis(), s.cones[i])); n += 1
			else: cones_far.set_instance_transform(far, Transform3D(Basis(), s.cones[i])); far += 1
		if s.cones_n > 1.0 and not small:
			for q in s.chocks: if c < chocks.instance_count: chocks.set_instance_transform(c, Transform3D(Basis().scaled(Vector3(1, 1, clampf(q[1] / .5, .45, 1.3))), q[0])); c += 1
	cones.visible_instance_count = n; cones_far.visible_instance_count = far; chocks.visible_instance_count = c
