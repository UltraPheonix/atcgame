extends Node3D
## Everything that flies or drives: one AircraftVisual per Sim.aircraft with lights, smoke and picking body, plus ground vehicles (vehicles/ground_vehicles.gd).
## Public: visual_of(ac) -> Node3D, make_static(type, airline) -> Node3D.

const PICK_LAYER := 1 << 4
const NIGHT_LAMP := Color(1.0, 0.93, 0.80)
const LED := Color(0.90, 0.96, 1.0)
const RED := Color(1.0, 0.10, 0.06)
const GREEN := Color(0.12, 1.0, 0.36)

class Entry:
	var ac: Aircraft
	var vis: AircraftVisual
	var body: StaticBody3D
	var fus: BoxShape3D
	var wing: BoxShape3D
	var fus_cs: CollisionShape3D
	var wing_cs: CollisionShape3D
	var seed_ := 0.0
	var dt := 0.0              ## s since its last full look
	var looked := 0            ## the picture of that look
	var sdt := 0.0
	var gear := 1.0
	var flaps := 0.0
	var spoil := 0.0
	var rev := 0.0
	var rpm := 0.0
	var n1 := 0.0
	var steer := 0.0
	var heave := 0.0
	var heave_v := 0.0
	var dive := 0.0
	var dive_v := 0.0
	var droop := 0.0
	var last_gs := 0.0
	var last_vs := 0.0
	var last_head := 0.0
	var last_pitch := 0.0
	var last_bank := 0.0
	var on_ground := true
	var ail := 0.0
	var elev := 0.0
	var rud := 0.0
	var fade := 1.0
	var px := 0.0
	var dist := 1e6
	var smoke_acc := 0.0
	var spray_acc := 0.0
	var fire_acc := 0.0
	var tyre := 0.0              # seconds of touchdown smoke left
	var vapour: MeshInstance3D
	var vapour_a := 0.0
	var haze: MeshInstance3D
	var wrecked := false
	var glowing := false
	var trail := 0.0
	var pick_t := 0.0
	var pose_sig := PackedFloat32Array()
	var lamp_sig := Vector4(-1, -1, -1, -1)
	var calm := 0.0              # s that nothing about it has moved: it stands with its engines off
	var at := Vector3.INF
	var pad := 0.0

var visuals := {}                    # Aircraft -> Entry
var puffs: AircraftPuffs
var vehicles: Node3D
var overflights: Node3D
var parked: AircraftParked            ## the planes that stay for days (sim/long_stay.gd)
var glare: MultiMeshInstance3D
var glare_buf := PackedFloat32Array()
var glare_n := 0
var pools: MultiMeshInstance3D
var pool_buf := PackedFloat32Array()
var pool_n := 0
var shafts: AircraftShafts            ## beams that show in haze and fog
var spots: Array[SpotLight3D] = []
var night := 0.0
var t := 0.0
var cam: Camera3D
var fov_tan := 0.7
var view_h := 900.0
var vis_m := 30000.0
var light_dim := 1.0
var eye := Vector3.ZERO
var _sides: Array[Plane] = []          # the sides of what the player sees, turned outwards
var reach := 1300.0                  ## metres from the eye to the last shadow
var to_light := Vector3.UP
const MAX_GLARE := 640
const MAX_POOL := 48
var _n := 0
var _jump := true                    ## the eye has jumped: everything looks again now
var _since := 0                      ## the picture in which the eye last took a step or zoomed: whatever is in sight looks again in that one, the rest within three when it is over
var _eye := Vector4.ZERO
var all_lamps := true                ## in this picture lamps are made for more than the player sees: a security camera films (TowerCameras.filming), a mirror is renewed, or nobody is at work yet
var _mirrors := {}                   ## ReflectionProbe -> [what it was like, pictures in which it may still take its own, has it been in sight since]

func _ready() -> void:
	process_priority = 10 # after Sim and the player camera
	puffs = AircraftPuffs.new(); puffs.name = "Puffs"; add_child(puffs)
	glare = _multimesh(MAX_GLARE, QuadMesh.new(), preload("res://aircraft/glare.gdshader")); glare.name = "Glare"; glare.sorting_offset = 50.0
	glare_buf.resize(MAX_GLARE * 20)
	var pm := PlaneMesh.new(); pm.size = Vector2(1, 1)
	pools = _multimesh(MAX_POOL, pm, preload("res://aircraft/pool.gdshader")); pools.name = "LightPools"
	pool_buf.resize(MAX_POOL * 20); shafts = AircraftShafts.new(); add_child(shafts)
	if ResourceLoader.exists("res://vehicles/ground_vehicles.gd"):
		var s = load("res://vehicles/ground_vehicles.gd")
		if s and s.can_instantiate(): vehicles = s.new(); vehicles.name = "GroundVehicles"; vehicles.set("layer", self); add_child(vehicles)
	overflights = AircraftOverflights.new(); overflights.name = "Overflights"; add_child(overflights)
	parked = AircraftParked.new(); parked.name = "Parked"; parked.layer = self; add_child(parked)
	Bus.aircraft_added.connect(_add); Bus.aircraft_removed.connect(_remove); Bus.crash.connect(_on_crash)
	Bus.shift_started.connect(func(_c): _resync(); _find_mirrors()); Bus.settings_changed.connect(_quality)
	_quality(); _resync()

func _multimesh(n: int, mesh: Mesh, sh: Shader) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = n; mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-90000, -5000, -90000), Vector3(180000, 40000, 180000))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; var m := ShaderMaterial.new(); m.shader = sh; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(mi); return mi

func _quality() -> void:
	var want: int = [1, 2, 4, 6][clampi(Settings.quality(), 0, 3)]
	while spots.size() > want: spots.pop_back().queue_free()
	while spots.size() < want:
		var l := SpotLight3D.new(); l.spot_range = 170.0; l.spot_angle = 17.0; l.spot_angle_attenuation = 0.7; l.spot_attenuation = 0.9; l.light_color = NIGHT_LAMP; l.light_energy = 0.0; l.visible = false; l.light_specular = 0.6; add_child(l); spots.append(l)

# ------------------------------------------------------------------ life cycle
func visual_of(ac) -> Node3D:
	var e: Entry = visuals.get(ac)
	return e.vis if e else null

## A posed aircraft for menus and test sheets, nose at -Z, wheels on y = 0.
static func make_static(type: String, airline: String) -> Node3D:
	var v := AircraftVisual.new(); v.setup_static(type, airline, fposmod(absf(float(hash(type + airline))) * 0.0001373, 1.0)); v.set_lod(0); v.pose(); return v

## The models of all types are read in the background once a shift runs, one after the other: the first plane of a type must not hold up a picture.
var _models: Array = AircraftTypes.T.keys()
var _reading := ""
func _read_ahead() -> void:
	if _reading != "":
		var path := "res://assets/aircraft/%s.glb" % _reading; var at := ResourceLoader.load_threaded_get_status(path)
		if at == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		if at == ResourceLoader.THREAD_LOAD_LOADED: var s: Resource = ResourceLoader.load_threaded_get(path); if s != null: AircraftVisual.rig_of(_reading)      # takes the file that has just been read
		_reading = ""
	while _reading == "" and not _models.is_empty():
		var q: String = _models.pop_front(); var path := "res://assets/aircraft/%s.glb" % q
		if not AircraftVisual._rigs.has(q) and ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK: _reading = q

func _resync() -> void:
	for ac in visuals.keys():
		if not Sim.aircraft.has(ac): _remove(ac)
	for ac in Sim.aircraft: _add(ac)

func _add(ac) -> void:
	if ac == null or visuals.has(ac): return
	var e := Entry.new(); e.ac = ac; e.seed_ = fposmod(absf(float(hash(ac.callsign + str(ac.id)))) * 0.0001373, 1.0)
	var v := AircraftVisual.new(); v.name = "AC_%s_%d" % [ac.callsign, ac.id]; e.vis = v
	v.setup(ac.type, ac.airline, ac.reg if ac.reg != "" else (ac.callsign if ac.airline == "" else "N%d%s" % [100 + int(e.seed_ * 811.0), String(ac.airline).substr(0, 2)]), e.seed_)
	add_child(v); v.transform = ac.transform()
	var b := StaticBody3D.new(); b.collision_layer = PICK_LAYER; b.collision_mask = 0; b.set_meta("aircraft", ac); b.input_ray_pickable = false
	e.fus = BoxShape3D.new(); e.wing = BoxShape3D.new(); e.fus_cs = CollisionShape3D.new(); e.fus_cs.shape = e.fus; e.wing_cs = CollisionShape3D.new(); e.wing_cs.shape = e.wing; b.add_child(e.fus_cs); b.add_child(e.wing_cs); v.add_child(b); e.body = b
	e.gear = ac.gear; e.flaps = ac.flaps; e.spoil = ac.spoilers; e.rev = ac.reverse; e.n1 = _n1_target(ac); e.rpm = e.n1; e.on_ground = ac.on_ground; e.last_gs = ac.gs; e.last_head = ac.heading; e.last_pitch = ac.pitch; e.last_bank = ac.bank; e.droop = 0.0 if ac.on_ground else 1.0
	visuals[ac] = e; _update_pick(e)
	if Audio.has_method("attach_aircraft"): Audio.attach_aircraft(ac, v)

func _remove(ac) -> void:
	var e: Entry = visuals.get(ac)
	if e == null: return
	visuals.erase(ac)
	if Audio.has_method("detach_aircraft"): Audio.detach_aircraft(ac)
	e.vis.queue_free()

func _update_pick(e: Entry) -> void:
	var d: Dictionary = e.vis.d; var pad := clampf(e.dist * fov_tan * 0.022, 0.4, 700.0); var zc: float = d.L * 0.5 - d.mlg + e.vis.z_off
	if absf(pad - e.pad) < pad * 0.04: return
	e.pad = pad
	e.fus.size = Vector3(d.W * 2.0 + 2.0 * pad, d.R * 2.6 + 2.0 * pad, d.L + 2.0 * pad); e.fus_cs.position = Vector3(0, d.C + d.R * 0.3, zc)
	e.wing.size = Vector3(d.tip[0] * 2.0 + pad, 1.6 + pad, d.chord * 1.6 + pad); e.wing_cs.position = Vector3(0, d.wing[1], d.wing[2] - d.mlg + e.vis.z_off)

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	var dt := minf(delta, 0.1); var sdt: float = dt * float(Sim.time_scale) if Sim.running else 0.0
	if Game.state == Game.State.MENU: sdt = dt
	t += dt
	if visuals.size() != Sim.aircraft.size(): _resync()
	night = _night(); cam = get_viewport().get_camera_3d(); view_h = maxf(get_viewport().get_visible_rect().size.y * get_viewport().scaling_3d_scale, 200.0)
	var cp := Vector3(0, 52, 95); _sides.clear()
	if cam: cp = cam.global_position; fov_tan = tan(deg_to_rad(cam.fov) * 0.5); _sides = cam.get_frustum(); _sides.remove_at(1)      # all but the far end
	vis_m = maxf(Sim.wx.vis_sm, 0.05) * 1609.0; light_dim = lerpf(0.10, 1.0, clampf(night * 1.15 + (0.35 if Sim.wx.vis_sm < 3.0 else 0.0), 0.0, 1.0))
	eye = cp; var w: Node = Game.world if is_instance_valid(Game.world) else null
	if w and "reach" in w: reach = w.reach; to_light = w.to_light
	glare_n = 0; pool_n = 0; all_lamps = TowerCameras.filming or Game.state == Game.State.MENU; if _renewed(): all_lamps = true      # the mirrors are known from the first shift on: in the menu and behind the loading picture all lamps are made
	puffs.advance(sdt, Sim.wx.wind_vec())
	var lit := []
	if Game.state == Game.State.SHIFT and _n > 120 and (_reading != "" or not _models.is_empty()): _read_ahead()
	_n += 1; var now := Vector4(cp.x, cp.y, cp.z, fov_tan * 40.0); var moved := now.distance_to(_eye) > 2.0
	_jump = moved and cp.distance_to(Vector3(_eye.x, _eye.y, _eye.z)) > 15.0; if moved: _since = _n      # binoculars zoom for six or seven pictures on end: not every plane in each of them
	if moved or _n % 8 == 0: _eye = now
	for ac in visuals:
		var e: Entry = visuals[ac]; var late: bool = e.looked < _since; var must: bool = _jump or late and seen(ac.pos, 60.0)
		if e.calm > 2.0 and not must and ac.pos == e.at and not ac.engines_on and (_n + ac.id) % (3 if late and not moved else 8) != 0: _lamps(e, cp); continue            # a parked plane needs a look only now and then
		e.dt += dt; e.sdt += sdt
		var every: int = 4 if e.px < 60.0 else (2 if e.px < 210.0 else 1); if every < 4 and not seen(ac.pos, 60.0): every = 6
		if late and not moved: every = mini(every, 3)
		if e.px > 0.0 and every > 1 and not must and not e.wrecked and (_n + ac.id) % every != 0: e.vis.transform = _stands(e)      # small on the screen, or beside it: it moves in every picture, its flaps, lamps and springs in every second, fourth or sixth one
		else: _animate(e, e.dt, e.sdt, cp); e.dt = 0.0; e.sdt = 0.0; e.looked = _n
		_lamps(e, cp)
		_effects(e, sdt)
		if (ac.lights.get("landing", false) or ac.lights.get("taxi", false)) and ac.pos.y < 90.0 and night > 0.25: lit.append(e)
	_spots(lit)
	parked.update(sdt, cam)
	if vehicles: vehicles.update(dt, sdt, cp)
	_flush()

## The mirrors of the rooms photograph the airfield as well, once, when the light has changed or their room comes into sight: one after the other, and only while their room is in the picture.
func _find_mirrors() -> void:
	if not is_inside_tree(): return
	var old := _mirrors; _mirrors = {}
	for p: ReflectionProbe in get_tree().root.find_children("*", "ReflectionProbe", true, false): _mirrors[p] = old.get(p, [0.0, 0, false])

func _renewed() -> bool:
	var any := false
	for p: Variant in _mirrors:
		if not is_instance_valid(p): _find_mirrors.call_deferred(); continue
		var m: Array = _mirrors[p]; var on: bool = p.is_visible_in_tree(); var key: float = p.max_distance + p.position.y * 1000.0 if on else 0.0
		if key != m[0]: m[0] = key; m[2] = false; if on: m[1] = 8 * _mirrors.size()      # one needs up to eight pictures, and the others wait for it
		if m[1] > 0 and not m[2] and on: m[2] = _in_sight(p)      # once it has been in sight the engine goes through with it, wherever the player looks by then
		if m[1] > 0 and m[2]: m[1] -= 1; any = true
	return any

## Does the box of a mirror touch what the player sees? The same question as the engine asks before it takes the picture: a round guess says yes too early, and the lamps would be out again when it does.
func _in_sight(p: ReflectionProbe) -> bool:
	var h := p.size * 0.5; var c := p.global_position
	for q in _sides: if q.distance_to(c) > absf(q.normal.x) * h.x + absf(q.normal.y) * h.y + absf(q.normal.z) * h.z: return false
	return true

## Could the player see something at p that is r metres big? A screen of the security cameras may show it all the same: what is not seen here still moves, only its
## details are looked after less often. Lamps are made for everybody in the pictures in which a camera films (all_lamps).
func seen(p: Vector3, r: float) -> bool:
	for q in _sides: if q.distance_to(p) > r: return false
	return true

## Whether the shadow of something at p (size metres long) can be seen: shadows end `reach` metres from the eye, and high up the thing is far from its shadow.
func shades(p: Vector3, size: float) -> bool:
	return eye.distance_to(p) < reach + size or p.y > 5.0 and eye.distance_to(p - to_light * (p.y / maxf(to_light.y, 0.03))) < reach + size

func _night() -> float:
	var w = Game.world
	if w and "night" in w: return clampf(float(w.night), 0.0, 1.0)
	return Almanac.dark(Sim.day_no, Sim.hour)

func _n1_target(ac: Aircraft) -> float:
	if not ac.engines_on: return clampf(Sim.wx.wind_kt * 0.0011, 0.0, 0.05) if ac.phase != Aircraft.Phase.CRASHED else 0.0 # windmilling
	return 0.26 + 0.74 * clampf(maxf(ac.thrust, ac.reverse * 0.7), 0.0, 1.0)

## Where the model stands. It hangs a little behind `pos`, so it turns about the real main wheels while it is on the runway
func _stands(e: Entry) -> Transform3D:
	var ac := e.ac; var xf := ac.transform(); if ac.pos.y < 6.0: xf.origin.y += e.vis.z_off * sin(deg_to_rad(ac.pitch)) * (1.0 - clampf(ac.pos.y / 6.0, 0.0, 1.0))
	return xf

func _animate(e: Entry, dt: float, sdt: float, cp: Vector3) -> void:
	var ac := e.ac; var v := e.vis; var d: Dictionary = v.d; var xf := _stands(e)
	e.dist = maxf(cp.distance_to(xf.origin), 1.0); var focal := view_h * 0.5 / fov_tan; e.px = d.L * focal / e.dist
	# cloud and visibility
	var f := 1.0; var wx := Sim.wx
	if wx.cover > 0.55 and wx.ceiling_ft < 30000.0:
		var base := wx.ceiling_ft / Units.FT_PER_M; f = 1.0 - smoothstep(base - 25.0, base + 70.0, ac.pos.y)
		if cp.y < base: f = minf(f, 1.0)
	if e.dist > vis_m * 1.6 or e.px < 0.9: f = 0.0
	if absf(f - e.fade) > 0.002 or f == 0.0: e.fade = f; v.mat.set_shader_parameter("fade", f)
	v.model.visible = f > 0.01
	# suspension: a damped spring excited by braking, thrust and the touchdown
	var acc := (ac.gs - e.last_gs) * Units.MS_PER_KT / maxf(sdt, 0.004) if sdt > 0.0 else 0.0; acc = clampf(acc, -4.0, 4.0)
	if ac.on_ground and not e.on_ground:
		var hit := clampf(absf(minf(e.last_vs, -90.0)) / 600.0, 0.15, 1.2); e.heave_v = -1.3 * hit; e.dive_v = 0.02 * hit; e.tyre = 0.55
	if sdt > 0.0:
		var h := minf(sdt, 0.05); var bump := 0.0
		if ac.on_ground and ac.gs > 4.0: bump = sin(t * 7.3 + e.seed_ * 40.0) * sin(t * 3.1 + e.seed_ * 9.0) * minf(ac.gs, 40.0) * 0.0035
		e.heave_v += (-e.heave * 42.0 - e.heave_v * 6.5 + bump * 9.0) * h; e.heave += e.heave_v * h; e.heave = clampf(e.heave, -0.30, 0.14)
		var want := acc * 0.0042 if ac.on_ground else 0.0; e.dive_v += ((want - e.dive) * 16.0 - e.dive_v * 5.0) * h; e.dive += e.dive_v * h
	e.droop = move_toward(e.droop, 0.0 if ac.on_ground else 1.0, sdt * (7.0 if ac.on_ground else 1.4))
	if not e.wrecked: v.transform = xf
	e.pick_t -= dt
	if e.pick_t <= 0.0: e.pick_t = 0.15 + e.seed_ * 0.1; _update_pick(e)
	# states follow the simulation at mechanical speeds
	e.gear = move_toward(e.gear, ac.gear, sdt * 0.14); e.flaps = move_toward(e.flaps, ac.flaps, sdt * 0.07); e.spoil = move_toward(e.spoil, ac.spoilers, sdt * 1.6); e.rev = move_toward(e.rev, ac.reverse, sdt * 0.9)
	var n1 := _n1_target(ac); e.n1 += (n1 - e.n1) * (1.0 - exp(-sdt * (0.9 if n1 > e.n1 else 0.45))); e.steer = move_toward(e.steer, clampf(ac.steer, -70.0, 70.0), sdt * 40.0)
	var lod := 0 if e.px > 210.0 else (1 if e.px > 46.0 else 2)
	if Settings.quality() == 0: lod = mini(lod + (1 if e.px < 420.0 else 0), 2)
	v.set_lod(lod); v.cast(shades(ac.pos, d.L))
	if f > 0.01 and not e.wrecked:
		var k: float = v.k; v.model.position = Vector3(0, e.heave * minf(k, 1.6) if ac.on_ground else 0.0, v.z_off); v.model.rotation.x = e.dive
		v.spin(e.n1, sdt)
		var dr: float = 0.26 * minf(k, 1.5) * e.droop + (snappedf(e.heave * minf(k, 1.6), 0.002) if ac.on_ground else 0.0); var sig := PackedFloat32Array([e.gear, e.steer, dr, e.flaps, e.spoil, e.rev, lod])
		if sig != e.pose_sig: e.pose_sig = sig; v.gear(e.gear, e.steer, dr); v.flaps(e.flaps); v.spoilers(e.spoil); v.reversers(e.rev)
		if lod == 0:
			if ac.on_ground: v.wheels(ac.gs * Units.MS_PER_KT * sdt * (-1.0 if absf(Units.turn(ac.track, ac.heading)) > 100.0 else 1.0))
			_surfaces(e, sdt)
		v.flush()
	var still: bool = not ac.engines_on and ac.on_ground and ac.gs < 0.01 and ac.pos == e.at and (lod > 0 or e.n1 < 0.004) and not d.has("prop") and e.flaps == ac.flaps and e.spoil == ac.spoilers and e.rev == ac.reverse and absf(e.heave_v) < 0.002 and not ac.lights.get("beacon", false) and not ac.on_fire and ac.phase != Aircraft.Phase.CRASHED
	e.calm = e.calm + dt if still else 0.0; e.at = ac.pos
	e.last_gs = ac.gs; e.last_vs = ac.vs; e.on_ground = ac.on_ground; e.last_head = ac.heading; e.last_pitch = ac.pitch; e.last_bank = ac.bank
	# lamps and cabin on the airframe itself
	if v.model.visible:
		var cruise := ac.phase in [Aircraft.Phase.LINED_UP, Aircraft.Phase.TAKEOFF_ROLL, Aircraft.Phase.CLIMB, Aircraft.Phase.FINAL, Aircraft.Phase.LANDING_ROLL, Aircraft.Phase.GO_AROUND]
		var cab := night * (0.30 if cruise else 0.95); if ac.phase == Aircraft.Phase.CRASHED or (ac.airline == "" and not ac.engines_on): cab = 0.0
		var nav := 1.0 if ac.lights.get("nav", false) else 0.0; cab *= 1.0 if nav > 0.0 or ac.engines_on or ac.phase == Aircraft.Phase.PARKED else 0.0; var bc := snappedf(_beacon(e), 0.02); var ls := Vector4(cab, nav, bc, 0.0)
		if ls.distance_squared_to(e.lamp_sig) > 0.00002: e.lamp_sig = ls; v.mat.set_shader_parameter("cabin", cab); v.mat.set_shader_parameter("logo", nav * (1.0 if ac.airline != "" else 0.0)); v.mat.set_shader_parameter("lens", Vector4(nav, nav, nav, bc))

func _surfaces(e: Entry, sdt: float) -> void:
	if sdt <= 0.0: return
	var ac := e.ac; var gust := sin(t * 2.3 + e.seed_ * 30.0) * 0.5 + sin(t * 5.1 + e.seed_ * 11.0) * 0.3; var air := clampf((ac.ias - 40.0) / 80.0, 0.0, 1.0)
	var roll_rate := (ac.bank - e.last_bank) / sdt; var pitch_rate := (ac.pitch - e.last_pitch) / sdt; var yaw_rate := Units.turn(e.last_head, ac.heading) / sdt; var turb := 0.03 + Sim.wx.gust_kt * 0.004
	var w := 1.0 - exp(-sdt * 6.0); e.ail = lerpf(e.ail, clampf(roll_rate * 0.05, -0.35, 0.35) * air + gust * turb * air, w); e.elev = lerpf(e.elev, clampf(pitch_rate * 0.09, -0.35, 0.4) * air + (0.05 + gust * turb * 0.7) * air - 0.10 * (1.0 - air) * (0.0 if ac.engines_on else 1.0), w); e.rud = lerpf(e.rud, clampf(yaw_rate * 0.04, -0.3, 0.3) + gust * turb * 0.6 * air, w)
	e.vis.controls(e.ail, e.elev, e.rud)

# ------------------------------------------------------------------ lamps
func _beacon(e: Entry) -> float:
	if not e.ac.lights.get("beacon", false): return 0.0
	var p := fposmod(t * (0.86 if e.seed_ < 0.5 else 0.80) + e.seed_ * 7.0, 1.0); return 1.0 if p < 0.13 else exp(-(p - 0.13) * 30.0)

## Strobes: Airbus types flash twice about 0.15 s apart, the others once, a little under once a second.
func _strobe(e: Entry) -> float:
	var p := fposmod(t + e.seed_ * 5.0, 1.12)
	if p < 0.045: return 1.0
	if e.ac.type.begins_with("A3") and p > 0.15 and p < 0.195: return 1.0
	return 0.0

func add_glare(p: Vector3, col: Color, size: float, min_px: float, power: float, streak := 0.0) -> void:
	if glare_n >= MAX_GLARE or power < 0.004: return
	var i := glare_n * 20; glare_buf[i] = 1.0; glare_buf[i + 5] = 1.0; glare_buf[i + 10] = 1.0; glare_buf[i + 1] = 0.0; glare_buf[i + 2] = 0.0; glare_buf[i + 4] = 0.0; glare_buf[i + 6] = 0.0; glare_buf[i + 8] = 0.0; glare_buf[i + 9] = 0.0
	glare_buf[i + 3] = p.x; glare_buf[i + 7] = p.y; glare_buf[i + 11] = p.z; glare_buf[i + 12] = col.r; glare_buf[i + 13] = col.g; glare_buf[i + 14] = col.b; glare_buf[i + 15] = 1.0
	glare_buf[i + 16] = size; glare_buf[i + 17] = min_px; glare_buf[i + 18] = power; glare_buf[i + 19] = streak; glare_n += 1

## Pool on the ground, starting at p, `length` metres along `dir` and `width` wide at the far end.
func add_pool(p: Vector3, dir: Vector3, length: float, width: float, col: Color, power: float) -> void:
	if pool_n >= MAX_POOL or power < 0.002: return
	var i := pool_n * 20; var r := Vector3(-dir.z, 0, dir.x) * width; var z := dir * length; var c := p + dir * length * 0.5
	pool_buf[i] = r.x; pool_buf[i + 1] = 0.0; pool_buf[i + 2] = z.x; pool_buf[i + 3] = c.x; pool_buf[i + 4] = 0.0; pool_buf[i + 5] = 1.0; pool_buf[i + 6] = 0.0; pool_buf[i + 7] = 0.045; pool_buf[i + 8] = r.z; pool_buf[i + 9] = 0.0; pool_buf[i + 10] = z.z; pool_buf[i + 11] = c.z
	pool_buf[i + 12] = col.r; pool_buf[i + 13] = col.g; pool_buf[i + 14] = col.b; pool_buf[i + 15] = 1.0; pool_buf[i + 16] = power; pool_buf[i + 17] = 0.0; pool_buf[i + 18] = 0.0; pool_buf[i + 19] = 0.0; pool_n += 1

func haze_dim(dist: float) -> float: ## what fog leaves of a lamp
	return exp(-1.7 * dist / vis_m * lerpf(1.35, 1.0, night))

## How far from a plane, in metres, its lamps can still show in the picture. That of a distant one glares over up to 17 points of the screen (glare.gdshader), and landing and taxi lights
## run ahead of the plane: as beams, and at night as a pool on the ground, the farther the higher it flies (at the end of _lamps).
func _shine(ac: Aircraft, cp: Vector3) -> float:
	var r := 60.0 + cp.distance_to(ac.pos) * fov_tan * 40.0 / view_h
	if ac.lights.get("landing", false) or ac.lights.get("taxi", false): r += 110.0 + (12.5 * ac.pos.y if night > 0.05 and ac.pos.y < 90.0 else 0.0)
	return r

func _lamps(e: Entry, cp: Vector3) -> void:
	var ac := e.ac; var l: Dictionary = ac.lights
	if not (l.get("nav", false) or l.get("beacon", false) or l.get("strobe", false) or l.get("landing", false) or l.get("taxi", false)): return
	if ac.phase == Aircraft.Phase.CRASHED or not all_lamps and not seen(ac.pos, _shine(ac, cp)): return      # nobody looks there
	var v := e.vis; var d: Dictionary = v.d; var g := v.model.global_transform; var o := Vector3(0, 0, -d.mlg); var b := g.basis; var dim := haze_dim(e.dist) * (e.fade if e.dist < vis_m * 1.6 and e.px >= 0.9 else _cloud(ac.pos.y))
	if dim < 0.004: return
	var small := 0.55 if d.L < 20.0 else 1.0
	if l.get("nav", false):
		var to := (cp - ac.pos).normalized(); var ahead := to.dot(-b.z); var side := to.dot(b.x) # sectors: 110 degrees each side, tail light behind
		if ahead > -0.36:
			var tip := _v(d.nav)
			if side > -0.05: add_glare(g * (tip + o), GREEN, 0.55 * small, 2.2, 0.85 * light_dim * dim * smoothstep(-0.05, 0.03, side))
			if side < 0.05: add_glare(g * (tip * Vector3(-1, 1, 1) + o), RED, 0.55 * small, 2.2, 0.95 * light_dim * dim * smoothstep(0.05, -0.03, side))
		if ahead < 0.36: add_glare(g * (_v(d.tail) + o), LED, 0.5 * small, 2.0, 0.65 * light_dim * dim)
	var bc := _beacon(e)
	if bc > 0.01:
		for p in d.beacon:
			var q := g * (_v(p) + o); var up_side: float = 1.0 if p[1] > d.C else -1.0; var vis_ := smoothstep(-0.25, 0.05, ((cp - q).normalized().dot(b.y)) * up_side)
			add_glare(q, RED, 1.3 * small, 3.2, bc * vis_ * dim * lerpf(0.55, 1.35, light_dim))
			if ac.on_ground and night > 0.2 and up_side < 0.0: add_pool(Vector3(q.x, 0, q.z) - Vector3(0, 0, 9), Vector3(0, 0, 1), 18.0, 18.0, RED, bc * 0.02 * night)
	if l.get("strobe", false):
		var s := _strobe(e)
		if s > 0.0:
			var tip := _v(d.nav); var pw := dim * lerpf(0.9, 2.4, light_dim)
			for sd in [1.0, -1.0]: add_glare(g * (tip * Vector3(sd, 1, 1) + o), LED, 1.9 * small, 4.6, pw)
			add_glare(g * (_v(d.tail) + o), LED, 1.4 * small, 3.6, pw * 0.7)
	# landing and taxi lamps: narrow beams that swell as they swing towards the eye
	var land: bool = l.get("landing", false); var taxi: bool = l.get("taxi", false) and e.gear > 0.7
	if land or taxi:
		var fwd := (-b.z - b.y * 0.045).normalized(); var day := lerpf(0.55, 1.0, light_dim)
		if land:
			for p in d.land: shafts.add(g * (_v(p) + o), fwd, NIGHT_LAMP, 1.0 * small, vis_m, night); _beam(g * (_v(p) + o), fwd, cp, NIGHT_LAMP.lerp(LED, 0.35 if e.seed_ > 0.4 else 0.0), 1.0 * small, dim * day, d.L * 0.55)
		if taxi: shafts.add(g * (_v(d.taxi) + o), fwd, NIGHT_LAMP, 0.45, vis_m, night, 60.0)
		if taxi: _beam(g * (_v(d.taxi) + o), fwd, cp, NIGHT_LAMP, 0.45, dim * day, 2.0)
		if night > 0.05 and ac.pos.y < 90.0:
			var low := 1.0 - ac.pos.y / 90.0; var nose := g * (Vector3(0, 0, -d.mlg) + Vector3(0, 0, d.nlg)); var hd := Units.dir(ac.heading); var pw := (0.055 if land else 0.0) + (0.030 if taxi else 0.0)
			if not e.vis.has_meta("spot"): add_pool(Vector3(nose.x, 0, nose.z) + hd * (2.0 + ac.pos.y * 9.0), hd, (95.0 if land else 45.0) * (1.0 + ac.pos.y * 0.03), (30.0 if land else 17.0) * (1.0 + ac.pos.y * 0.03), NIGHT_LAMP, pw * night * low * low * dim)

func _cloud(y: float) -> float:
	if Sim.wx.cover <= 0.55 or Sim.wx.ceiling_ft > 30000.0: return 1.0
	var base := Sim.wx.ceiling_ft / Units.FT_PER_M; return 1.0 - smoothstep(base - 25.0, base + 160.0, y)

func _beam(p: Vector3, fwd: Vector3, cp: Vector3, col: Color, k: float, power: float, clear: float) -> void:
	var c := fwd.dot((cp - p).normalized())
	if c < -0.1: return
	p += (cp - p).normalized() * minf(p.distance_to(cp) * 0.3, clear * smoothstep(0.35, 0.8, c)) # glare spills over the nose and engines in front of the lamp
	c = maxf(c, 0.0); var i := pow(c, 70.0) * 1.0 + pow(c, 10.0) * 0.30 + c * 0.05
	var far := pow(clampf(5000.0 / maxf(p.distance_to(cp), 1.0), 0.02, 1.0), 0.55)
	add_glare(p, col, (0.7 + 6.5 * i) * k, 1.6 + 6.5 * i * k * far, (0.35 + 2.6 * i) * power * far, 0.0)

func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])

func _spots(lit: Array) -> void:
	if lit.is_empty() and not spots.any(func(s: SpotLight3D) -> bool: return s.visible): return
	lit.sort_custom(func(a, b): return a.dist < b.dist)
	for ac in visuals: if visuals[ac].vis.has_meta("spot"): visuals[ac].vis.remove_meta("spot")
	for i in spots.size():
		var s := spots[i]
		if i >= lit.size() or lit[i].dist > 1500.0 or lit[i].fade < 0.3: s.visible = false; continue
		var e: Entry = lit[i]; var ac := e.ac; var d: Dictionary = e.vis.d; var g := e.vis.model.global_transform; var land: bool = ac.lights.get("landing", false)
		var p := g * Vector3(0, maxf(d.taxi[1], 1.2) + (0.8 if land else 0.0), d.nlg - d.mlg - 1.5); s.visible = true; s.global_transform = Transform3D(Basis(Vector3.UP, Units.yaw(ac.heading)) * Basis(Vector3.RIGHT, deg_to_rad(-4.2 if land else -6.5)), p)
		s.spot_angle = 15.0 if land else 26.0; s.spot_range = 240.0 if land else 90.0; s.light_energy = (26.0 if land else 7.0) * night; e.vis.set_meta("spot", true)

func _flush() -> void:
	glare.multimesh.visible_instance_count = glare_n; pools.multimesh.visible_instance_count = pool_n
	if glare_n > 0: glare.multimesh.buffer = glare_buf
	if pool_n > 0: pools.multimesh.buffer = pool_buf
	shafts.flush()

# ------------------------------------------------------------------ smoke, spray, vapour, fire
func _effects(e: Entry, sdt: float) -> void:
	var ac := e.ac; var v := e.vis; var d: Dictionary = v.d
	if sdt <= 0.0 or e.dist > 7000.0: return
	var g := v.model.global_transform; var fwd := Units.dir(ac.track); var gs := ac.gs * Units.MS_PER_KT; var k: float = clampf(v.k, 0.3, 1.8); var near := e.px > 14.0
	if e.tyre > 0.0 and near: # rubber smoke where the wheels spin up
		e.smoke_acc += sdt * 26.0
		while e.smoke_acc > 1.0:
			e.smoke_acc -= 1.0
			for q in d.gear:
				var p := g * Vector3(q[0], 0, q[1] - d.mlg); p.y = 0.35; puffs.spawn(p + Vector3(randf_range(-.6, .6), 0, randf_range(-.6, .6)) - fwd * randf() * gs * sdt, fwd * gs * 0.32 + Vector3(randf_range(-1, 1), randf_range(.4, 1.5), randf_range(-1, 1)), randf_range(1.4, 2.6), 0.9 * k, randf_range(5.0, 8.5) * k, Color(.82, .84, .87, .50 * minf(1.0, k + .2)), 0)
		e.tyre -= sdt
	var wet := Sim.wx.wetness
	if ac.on_ground and wet > 0.25 and gs > 18.0 and near:
		e.spray_acc += sdt * clampf(gs * 0.5, 8.0, 34.0)
		while e.spray_acc > 1.0:
			e.spray_acc -= 1.0; var q: Array = d.gear[randi() % d.gear.size()]; var p := g * Vector3(q[0] + randf_range(-.5, .5), 0, q[1] - d.mlg + randf() * 2.0); p.y = 0.4; var a := clampf((gs - 15.0) / 50.0, 0.0, 1.0) * wet
			puffs.spawn(p - fwd * randf() * gs * sdt, fwd * gs * 0.55 + Vector3(randf_range(-2, 2), randf_range(1.5, 4.5) * a, randf_range(-2, 2)), randf_range(0.8, 1.5), 1.0 * k, randf_range(5.0, 9.0) * k, Color(.84, .87, .90, .20 * a), 1)
			if e.rev > 0.4 and d.eng.size() > 0:
				var en: Array = d.eng[randi() % d.eng.size()]; puffs.spawn(g * Vector3(en[0], 0.6, en[2] - d.mlg + 1.5), fwd * (gs + 9.0) + Vector3(randf_range(-5, 5), randf_range(1, 5), randf_range(-3, 3)), randf_range(0.9, 1.6), 1.5, 10.0 * k, Color(.84, .87, .90, .22 * wet), 1)
	_vapour(e, sdt); _haze(e)
	if ac.phase == Aircraft.Phase.CRASHED and ac.on_ground: _wreck(e, sdt); return     # until then it falls, burning
	if e.glowing and not ac.on_fire: e.glowing = false; v.mat.set_shader_parameter("glow", 0.0)
	if ac.on_fire:
		e.glowing = true; e.fire_acc += sdt * (16.0 + gs * 0.30); v.mat.set_shader_parameter("glow", 0.10 + 0.06 * sin(t * 17.0) * sin(t * 11.3)); var src := Vector3(d.eng[1][0], d.eng[1][1], d.eng[1][2] + d.eng[1][4] * 0.8 - d.mlg) if d.eng.size() > 1 else Vector3(0, d.C, d.nlg - d.mlg)
		while e.fire_acc > 1.0:
			e.fire_acc -= 1.0; var p := g * src; var vel := fwd * gs * (0.62 if not ac.on_ground else 0.8)
			puffs.spawn(p - fwd * randf() * gs * sdt, vel, randf_range(.22, .45), 0.9 * k, 2.2 * k, Color(1, 1, 1, .85), 2)
			if randf() < .7: puffs.spawn(p - fwd * (3.0 + randf() * gs * maxf(sdt, .03)), vel * .55 + Vector3(randf_range(-1, 1), randf_range(0, 2), randf_range(-1, 1)), randf_range(3.5, 7.0), 3.0 * k, randf_range(8.0, 12.0) * k, Color(.075, .070, .068, .45), 0)
	elif ac.emergency == "engine" and ac.engines_on and d.eng.size() > 1 and not ac.on_ground:
		e.fire_acc += sdt * (6.0 + gs * 0.16)
		while e.fire_acc > 1.0: e.fire_acc -= 1.0; puffs.spawn(g * Vector3(d.eng[1][0], d.eng[1][1], d.eng[1][2] + d.eng[1][4] - d.mlg) - fwd * randf() * gs * sdt, fwd * gs * .5, randf_range(1.5, 3.0), .9 * k, 5.0 * k, Color(.22, .21, .20, .30), 0)

## Moist air: vapour over the wings and streaming off the flap ends.
func _vapour(e: Entry, sdt: float) -> void:
	var ac := e.ac; var hum := clampf(1.0 - (Sim.wx.temp_c - Sim.wx.dew_c - 1.0) / 2.6, 0.0, 1.0); var want := 0.0
	if not ac.on_ground and e.flaps > 0.25 and ac.ias > 95.0 and e.dist < 3500.0 and e.vis.d.L > 20.0: want = hum * clampf(0.35 + e.flaps * 0.5 + absf(ac.bank) * 0.012, 0.0, 1.0) * clampf(1.0 - ac.pos.y / 1400.0, 0.0, 1.0)
	e.vapour_a = move_toward(e.vapour_a, want, sdt * 0.5)
	if e.vapour_a < 0.02:
		if e.vapour: e.vapour.visible = false
		return
	if e.vapour == null:
		e.vapour = MeshInstance3D.new(); e.vapour.mesh = AircraftPuffs.vapour_mesh(e.vis.d); var m := ShaderMaterial.new(); m.shader = preload("res://aircraft/vapour.gdshader"); e.vapour.material_override = m; e.vapour.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; e.vis.model.add_child(e.vapour)
	e.vapour.visible = true; (e.vapour.material_override as ShaderMaterial).set_shader_parameter("amount", e.vapour_a * e.fade)

func _haze(e: Entry) -> void:
	var on: bool = Settings.quality() >= 2 and e.n1 > 0.15 and e.px > 95.0 and e.vis.d.eng.size() > 0 and not e.wrecked and e.fade > 0.5
	if not on:
		if e.haze: e.haze.visible = false
		return
	if e.haze == null:
		e.haze = MeshInstance3D.new(); e.haze.mesh = AircraftPuffs.haze_mesh(e.vis.d); var m := ShaderMaterial.new(); m.shader = preload("res://aircraft/haze.gdshader"); e.haze.material_override = m; e.haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; e.haze.sorting_offset = -20.0; e.vis.model.add_child(e.haze)
	e.haze.visible = true; (e.haze.material_override as ShaderMaterial).set_shader_parameter("amount", clampf(0.35 + e.n1 * 0.9, 0.0, 1.0))

func _on_crash(a, b, pos) -> void:
	var p: Vector3 = pos if pos is Vector3 else Vector3.ZERO
	for i in 46: puffs.spawn(p + Vector3(randf_range(-9, 9), randf_range(1, 6), randf_range(-9, 9)), Vector3(randf_range(-14, 14), randf_range(4, 18), randf_range(-14, 14)), randf_range(1.0, 2.6), 4.0, randf_range(11, 20), Color(1, 1, 1, .95), 2)
	for i in 40: puffs.spawn(p + Vector3(randf_range(-10, 10), randf_range(2, 9), randf_range(-10, 10)), Vector3(randf_range(-8, 8), randf_range(5, 15), randf_range(-8, 8)), randf_range(8, 16), 6.0, randf_range(24, 40), Color(.045, .042, .040, .72), 0)
	for ac in [a, b]:
		if ac != null and visuals.has(ac): visuals[ac].fire_acc = 0.0

func _wreck(e: Entry, sdt: float) -> void:
	var v := e.vis; var d: Dictionary = v.d; var ac := e.ac
	if not e.wrecked:
		e.wrecked = true; var side := 1.0 if e.seed_ > 0.5 else -1.0; var xf := Transform3D(Basis(Vector3.UP, Units.yaw(ac.heading + (e.seed_ - .5) * 50.0)), ac.pos); v.transform = xf
		v.set_lod(mini(v.lod, 1)); v.model.rotation = Vector3(deg_to_rad(-1.6), 0, deg_to_rad(5.5 * side)); v.model.position.y = -(d.C - d.R) * 0.80; v.gear(0.0, 0.0); v.flaps(0.6); v.spin(0.0, 0.0); v.flush(); v.mat.set_shader_parameter("soot", 0.85); v.mat.set_shader_parameter("cabin", 0.0)
		v.add_child(AircraftPuffs.debris(d, e.seed_, v.mat))
	v.position = ac.pos      # it slides on until it stops
	v.mat.set_shader_parameter("glow", 0.22 + 0.10 * sin(t * 13.0) * sin(t * 7.7)); e.fire_acc += sdt * 22.0; var k: float = clampf(v.k, .3, 1.8)
	while e.fire_acc > 1.0:
		e.fire_acc -= 1.0; var p := v.global_transform * Vector3(randf_range(-7, 7) * k, d.C * .5, randf_range(-6, 5) * k)
		puffs.spawn(p, Vector3(0, randf_range(1, 3), 0), randf_range(.7, 1.5), 2.2 * k, 5.5 * k, Color(1, 1, 1, .9), 2)
		if randf() < .5: puffs.spawn(p + Vector3(0, 3, 0), Vector3(randf_range(-1, 1), randf_range(4, 7), randf_range(-1, 1)), randf_range(14, 26), 4.0 * k, randf_range(20, 34) * k, Color(.05, .047, .045, .62), 0)
	add_glare(v.global_position + Vector3(0, 4, 0), Color(1, .5, .18), 34.0 * k, 0.0, (0.10 + 0.05 * sin(t * 9.0)) * lerpf(.4, 1.6, night) * haze_dim(e.dist))
	if night > 0.05: add_pool(v.global_position - Vector3(0, 0, 45), Vector3(0, 0, 1), 90, 90, Color(1, .45, .15), .10 * night)
