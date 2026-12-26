class_name FieldLife
extends Node3D
## Birds, the drone and whatever lies on a runway. A flock is one row of numbers for the shader: where it is, how much of it is in the air, how
## frightened it is. birds.gdshader flies every single bird, so three hundred of them cost one draw and no script time.

const MAX_FLOCKS := 8
const PER := 60
const PATROL_M := 230.0

class Flock extends RefCounted:
	var id := 0; var slot := 0; var pos := Vector3.ZERO; var kind := "gulls"; var n := 0; var up := 0.0; var fear := 0.0; var want_up := true; var t := 0.0; var rest := 20.0; var from := Vector3.ZERO; var dir := Vector3(0, 0, -1); var gone := 0.0; var phase := randf() * TAU; var cry := randf() * 6.0

var flocks := {}                        ## id -> Flock
var gulls: MultiMeshInstance3D
var geese: MultiMeshInstance3D
var drone: Node3D
var debris := {}                        ## pair -> MeshInstance3D
var scared: Array = []                  ## positions where birds took fright this frame
var _free: Array = range(MAX_FLOCKS)
var _a := PackedVector4Array()          ## x, height factor, z, spread
var _b := PackedVector4Array()          ## up 0..1, fear, count, heading of flight
var _t := 0.0
var _dice := PackedVector2Array()
var _seated := ""

func _init() -> void:
	name = "Life"; _a.resize(MAX_FLOCKS); _b.resize(MAX_FLOCKS)
	gulls = _birds("gull", 0.0); geese = _birds("goose", 1.0)

func _birds(kind: String, goose: float) -> MultiMeshInstance3D:
	var mesh: Mesh = FieldKit.parts(kind)["body"][0]; var mi := FieldKit.multi(mesh, MAX_FLOCKS * PER, true); var rng := RandomNumberGenerator.new(); rng.seed = 7; mi.multimesh.custom_aabb = AABB(Vector3(-3000, -2, -4000), Vector3(6000, 260, 5000))
	for i in MAX_FLOCKS * PER: mi.multimesh.set_instance_transform(i, Transform3D()); _dice.append(Vector2(rng.randf(), rng.randf()))
	mi.material_override = FieldKit.shader("birds.gdshader", {"goose": goose}); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.visible = false; add_child(mi); return mi

func reset() -> void:
	flocks.clear(); _free = range(MAX_FLOCKS); gulls.visible = false; geese.visible = false
	if drone != null: drone.queue_free(); drone = null
	for p in debris: debris[p].queue_free()
	debris.clear()

func advance(f: AirportField, dt: float, crews: FieldCrews, lights: FieldLights, sky: Dictionary, cam: Camera3D) -> void:
	_t += dt; scared.clear(); var seen := {}; var threats := _threats(crews)
	for q in f.flocks:
		seen[q.id] = true
		if not flocks.has(q.id):
			if _free.is_empty(): continue
			var n := Flock.new(); n.id = q.id; n.slot = _free.pop_front(); n.pos = Vector3(q.pos.x, 0, q.pos.y); n.kind = q.kind; n.want_up = randf() < 0.45; n.up = 1.0 if n.want_up else 0.0; n.rest = randf_range(12, 40); flocks[q.id] = n
		_one(flocks[q.id], q, f, dt, threats, sky)
	for id in flocks.keys():                       # the field forgets them: they fly out of sight first
		if seen.has(id): continue
		var b: Flock = flocks[id]; b.gone += dt; b.want_up = true; b.up = move_toward(b.up, 1.0, dt / 3.0); b.pos += b.dir * 15.0 * dt; _write(b)
		if b.gone > 40.0: _free.append(b.slot); _b[b.slot] = Vector4.ZERO; flocks.erase(id)
	var any_g := flocks.values().any(func(b): return b.kind == "gulls"); var any_e := flocks.values().any(func(b): return b.kind != "gulls")
	_seat()
	for m in [[gulls, any_g], [geese, any_e]]:
		m[0].visible = m[1]
		if m[1]: var s: ShaderMaterial = m[0].material_override; s.set_shader_parameter("t", fposmod(_t, 3600.0)); s.set_shader_parameter("fa", _a); s.set_shader_parameter("fb", _b)
	_drone(f, dt, lights, sky, cam); _bits(f, cam, crews)

## Hands the birds that exist to the shader, so that nothing is drawn for those that do not.
func _seat() -> void:
	var key := ""
	for id in flocks: key += "%d:%d:%d " % [id, flocks[id].slot, flocks[id].n]
	if key == _seated: return
	_seated = key
	for m in [[gulls, true], [geese, false]]:
		var i := 0; var mm: MultiMesh = m[0].multimesh
		for b in flocks.values():
			if (b.kind == "gulls") != m[1]: continue
			for k in mini(b.n, PER): var r: Vector2 = _dice[b.slot * PER + k]; mm.set_instance_custom_data(i, Color(r.x, r.y, float(k), float(b.slot))); i += 1
		mm.visible_instance_count = i

## [position, radius, how bad]: aircraft that move fast or low, the patrol, its bangs.
func _threats(crews: FieldCrews) -> Array:
	var out := []
	for ac in Sim.aircraft:
		if ac.pos.y < 130.0 and ac.gs > 35.0: out.append([ac.pos + Units.dir(ac.track if not ac.on_ground else ac.heading) * minf(ac.gs * 1.2, 160.0), 170.0 + ac.gs * 0.5, 1.0])
	for t in crews.teams:
		if t.kind == "birds" and t.mode == "run": out.append([t.units[0].v.pos, PATROL_M, 0.75])
	for b in crews.bangs: if b.t < 1.0: out.append([b.pos, 420.0, 1.0])
	return out

func _one(b: Flock, q: Dictionary, f: AirportField, dt: float, threats: Array, sky: Dictionary) -> void:
	b.n = q.n; b.t += dt; b.cry -= dt; var goal := Vector3(q.pos.x, 0, q.pos.y); var rz := -800.0 if absf(goal.z + 800.0) < absf(goal.z + 400.0) else -400.0
	if absf(goal.z - rz) < 44.0 and not q.away: goal.z = rz + (44.0 if goal.z > rz else -44.0)          # they sit in the grass, not on the asphalt
	var d := goal - b.pos; b.pos += d * (1.0 - exp(-dt * 0.8)) if d.length() < 400.0 else d
	if d.length() > 0.5 and q.away: b.dir = b.dir.lerp(d.normalized(), 1.0 - exp(-dt)).normalized()
	var fright := 0.0
	for t in threats:
		var flat: Vector3 = t[0] - b.pos; flat.y = 0.0
		if flat.length() < t[1]: fright = maxf(fright, float(t[2]) * (1.0 - 0.6 * flat.length() / t[1])); b.from = t[0]
	if fright > 0.05:
		if b.fear < 0.15: scared.append(b.pos); b.cry = 0.0
		b.fear = move_toward(b.fear, 1.0, dt * 3.0 * fright); b.want_up = true; b.rest = randf_range(14, 30); b.dir = (b.pos - b.from) * Vector3(1, 0, 1); b.dir = b.dir.normalized() if b.dir.length() > 1.0 else Vector3.FORWARD
	else: b.fear = move_toward(b.fear, 0.0, dt / 9.0)
	b.rest -= dt
	if b.rest <= 0.0 and not q.away: b.want_up = not b.want_up; b.rest = randf_range(18, 40) if b.want_up else randf_range(35, 90) * (1.5 if f.rain > 0.0 or float(sky.wet) > 0.3 else 1.0)
	if q.away: b.want_up = true
	b.up = move_toward(b.up, 1.0 if b.want_up else 0.0, dt / (2.2 if b.fear > 0.3 else (4.5 if b.want_up else 9.0))); _write(b)

func _write(b: Flock) -> void:
	_a[b.slot] = Vector4(b.pos.x, 1.0, b.pos.z, clampf(5.0 + b.n * 0.42, 8.0, 30.0)); _b[b.slot] = Vector4(b.up, b.fear, float(b.n) * (1.0 if b.kind == "gulls" else -1.0), atan2(b.dir.x, -b.dir.z))

func _drone(f: AirportField, dt: float, lights: FieldLights, sky: Dictionary, cam: Camera3D) -> void:
	if f.drone.is_empty():
		if drone != null: drone.position += Vector3(16, 10, 6) * dt; if drone.position.y > 260.0: drone.queue_free(); drone = null
		return
	if drone == null: drone = Node3D.new(); drone.name = "Drone"; var v := FieldVehicle.new().setup("drone"); drone.add_child(v); add_child(drone); drone.position = Vector3(f.drone.pos.x, 70, f.drone.pos.y)
	var goal := Vector3(f.drone.pos.x, 62.0 + 14.0 * sin(_t * 0.21) + 4.0 * sin(_t * 0.9), f.drone.pos.y); var was := drone.position; drone.position = was.lerp(goal, 1.0 - exp(-dt * 1.2))
	var eye := cam.global_position if cam != null else Vector3.ZERO; var dist := eye.distance_to(drone.position); var s := maxf(1.6, 2.6 / maxf(FieldKit.pixels(cam, drone.position, 0.7), 0.01)); drone.scale = Vector3.ONE * minf(s, 6.0)
	if dt > 0.0: var tilt := (drone.position - was) / dt * 0.035; drone.rotation = Vector3(clampf(tilt.z, -.3, .3), _t * 0.12, clampf(-tilt.x, -.3, .3))
	var dm := lights.dim(dist); var blink := 1.0 if fposmod(_t, 1.0) < 0.12 else 0.0
	for q in [[Vector3(.3, .05, 0), Color(.1, 1, .25), .8], [Vector3(-.3, .05, 0), Color(1, .08, .04), .8], [Vector3(0, -.1, .2), Color(1, 1, 1), 2.2 * blink]]: lights.add(drone.position + drone.basis * q[0], q[1], .16, 1.4, dm * q[2] * lerpf(0.6, 1.0, sky.night))

## The tire tread or panel that somebody reported, or that nobody has noticed yet: seen only by those who look with binoculars.
func _bits(f: AirportField, cam: Camera3D, crews: FieldCrews) -> void:
	for pair in Airport.PAIRS:
		if f.debris.has(pair) != debris.has(pair):
			if debris.has(pair): debris[pair].queue_free(); debris.erase(pair); continue
			var q: Dictionary = f.debris[pair]; var v := FieldVehicle.new().setup("panel" if "panel" in String(q.text) or "metal" in String(q.text) else "tread"); var r: Dictionary = Airport.PAIRS[pair]; add_child(v); debris[pair] = v
			v.position = Vector3(lerpf(r.x0, r.x1, q.x), 0.012, r.z + 6.0 * sin(q.x * 90.0)); v.rotation.y = q.x * 50.0
		if debris.has(pair): var v: Node3D = debris[pair]; v.visible = FieldKit.pixels(cam, v.position, 1.7) > 0.9 and not crews.teams.any(func(t): return t.kind == "debris" and t.pair == pair and t.mode == "run" and t.x > v.position.x)      # they have it on board
