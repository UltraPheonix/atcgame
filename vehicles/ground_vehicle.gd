class_name GroundVehicleVisual
extends Node3D
## One drawn vehicle (or person): body plus movable parts, spinning wheels when seen close, optional train of trailers.
## With everything stowed and not seen close it is ONE mesh with coarser levels for the distance (vehicles/bake_vehicles.gd), so most of the traffic costs a draw each.

const PAINTS := {"tug": [Color(.88, .60, .05), Color(.08, .09, .10)], "tug_heavy": [Color(.84, .85, .84), Color(.02, .20, .34)], "fuel": [Color(.05, .15, .30), Color(.05, .15, .30)], "baggage": [Color(.86, .62, .06), Color(.08, .08, .09)], "cart": [Color(.55, .62, .70), Color(.1, .1, .1)], "dolly": [Color(.84, .58, .05), Color(.1, .1, .1)],
	"bus": [Color(.88, .89, .88), Color(.02, .32, .38)], "fire": [Color(.62, .035, .025), Color(.90, .82, .10)], "ops": [Color(.90, .66, .04), Color(.04, .04, .05)], "follow": [Color(.90, .66, .04), Color(.04, .04, .05)], "belt": [Color(.86, .87, .85), Color(.85, .55, .04)], "gpu": [Color(.88, .62, .06), Color(.08, .08, .09)],
	"stairs": [Color(.86, .87, .86), Color(.03, .24, .40)], "catering": [Color(.60, .06, .05), Color(.45, .05, .05)], "loader": [Color(.88, .89, .87), Color(.80, .50, .04)], "person": [Color(.8, .8, .8), Color(.1, .1, .1)]}
const WHEELBASE := {"tug": 2.84, "tug_heavy": 4.7, "fuel": 6.7, "baggage": 1.54, "bus": 6.7, "fire": 6.5, "ops": 3.44, "follow": 3.44, "belt": 2.65, "stairs": 4.35, "catering": 6.1, "loader": 5.9}

const BAKED := "res://assets/vehicles/whole/%s.res"
static var _lib := {}                # kind -> {solid: body and wheels, whole: all of it stowed, body: Mesh, parts: [[name, mesh, xform]], box: a unit cube -> its size}
static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new(); _mat.shader = load("res://vehicles/vehicle.gdshader"); var im: Image = load("res://assets/vehicles/decals.png").get_image()
		if im.is_compressed(): im.decompress()
		im.generate_mipmaps(); _mat.set_shader_parameter("decals", ImageTexture.create_from_image(im))
	return _mat

static func library(kind: String) -> Dictionary:
	if _lib.has(kind): return _lib[kind]
	var out := {"parts": [], "solid": null, "whole": null, "body": null}; var sc: PackedScene = load("res://assets/vehicles/%s.glb" % kind)
	if sc:
		var root := sc.instantiate(); var stack: Array = [[root, Transform3D()]]
		while not stack.is_empty():
			var q: Array = stack.pop_back(); var n: Node = q[0]; var xf: Transform3D = q[1]
			if n is MeshInstance3D and n.mesh:
				var nm := String(n.name)
				if nm == "body": out.body = n.mesh
				else: out.parts.append([nm, n.mesh, xf])
			for c in n.get_children(): stack.append([c, xf * (c.transform if c is Node3D else Transform3D())])
		root.free(); out.solid = load(BAKED % (kind + "_solid")); out.whole = load(BAKED % kind) if out.parts.any(func(p: Array) -> bool: return not String(p[0]).begins_with("w")) else out.solid
		var b: AABB = out.whole.get_aabb(); out.box = Transform3D(Basis.from_scale(b.size * Vector3(0.88, 0.94, 0.97)), b.get_center())      # without the mirrors
	_lib[kind] = out; return out

var kind := ""
var d: Dictionary
var solid: MeshInstance3D
var wheels := []                     # [node, steers]
var movers := {}                     # name -> [MeshInstance3D, rest transform]
var trailers: Array = []             # GroundVehicleVisual
var trail_pos := PackedVector3Array()
var trail_hdg := PackedFloat32Array()
var pos := Vector3.ZERO
var heading := 0.0
var speed := 0.0
var steer := 0.0
var roll := 0.0
var close := false
var px := 99.0                       # how long it is on the screen
var casts := true
var stowed := true                   # belts, decks and stairs are down
var lift := 0.0                      # metres by which they are not
var apart := true                    # drawn part by part
var head := 0.0
var tail := 0.0
var beacon := false
var cab := 0.0
var braking := 0.0
var seed_ := randf()
var _lamp := Vector4(-1, 0, 0, 0)

func setup(k: String, carts := 0, cart_kind := "cart") -> GroundVehicleVisual:
	kind = k; d = VehicleData.D[k]; var lib := library(k); solid = _part(lib.solid, Transform3D())
	for p in lib.parts:
		if not String(p[0]).begins_with("w"): movers[p[0]] = [_part(p[1], p[2]), p[2]]
	_split(kind == "person")
	if kind == "fire": _each(func(m): m.set_instance_shader_parameter("beacon_col", Color(1, .02, .02)))
	for i in carts:
		var c := GroundVehicleVisual.new(); c.setup(cart_kind); c.top_level = true; add_child(c); trailers.append(c)
	return self

func _part(mesh: Mesh, xf: Transform3D) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = mesh; m.transform = xf; m.material_override = material(); m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; var c: Array = PAINTS.get(kind, PAINTS.tug)
	m.set_instance_shader_parameter("paint", c[0]); m.set_instance_shader_parameter("trim", c[1]); m.set_instance_shader_parameter("wear", .25 + .5 * seed_); add_child(m); return m

func _each(f: Callable) -> void:
	f.call(solid)
	for k in movers: f.call(movers[k][0])
	for w in wheels: f.call(w[0])

func paint(c: Color) -> void: _each(func(m): m.set_instance_shader_parameter("paint", c))

## Swap between one merged mesh and separate wheels.
func set_close(on: bool) -> void:
	if on == close: return
	close = on; var lib := library(kind)
	if on and wheels.is_empty():
		for p in lib.parts: if String(p[0]).begins_with("w"): wheels.append([_part(p[1], p[2]), String(p[0]).begins_with("ws"), p[2]])
		for w in wheels: w[0].cast_shadow = solid.cast_shadow
	if wheels.is_empty(): return
	for w in wheels: w[0].visible = on
	_split(apart, true)

## A vehicle of five pixels has a shadow of one or two.
func cast(on: bool) -> void:
	if on == casts: return
	casts = on; _each(func(m): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for c in trailers: c.cast(on)

## Part by part, or as one mesh.
func _split(on: bool, force := false) -> void:
	if on == apart and not force: return
	apart = on; var lib := library(kind); solid.mesh = lib.body if close else (lib.solid if on else lib.whole); var all := on or close
	for k in movers: if k != "towbar": movers[k][0].visible = all

func place(p: Vector3, h: float, dt: float) -> void:
	var moved := (p - pos).dot(Units.dir(h)); var yaw := Units.turn(heading, h); pos = p; heading = h; position = p; rotation.y = Units.yaw(h)
	if dt > 0.0:
		var sp := moved / dt; braking = lerpf(braking, 1.0 if sp < speed - .3 * dt and sp > .2 else 0.0, 1.0 - exp(-dt * 6.0)); speed = sp if absf(sp) < 60.0 else 0.0
		if absf(moved) > .002: steer = lerpf(steer, clampf(rad_to_deg(atan(deg_to_rad(yaw) * float(WHEELBASE.get(kind, 2.8)) / moved)), -38, 38) * -1.0, 1.0 - exp(-dt * 7.0))
	if close:
		roll = fposmod(roll - moved / maxf(d.wheel_r, .1), TAU)
		for w in wheels: w[0].transform = (w[2] as Transform3D) * Transform3D(Basis(Vector3.UP, deg_to_rad(steer) if w[1] else 0.0) * Basis(Vector3.RIGHT, roll))
	_trailers()

func _trailers() -> void:
	if trailers.is_empty(): return
	var h := pos - Units.dir(heading) * float(d.hitch); h.y = 0.0
	if trail_pos.size() != trailers.size(): reset_trailers(heading)
	for i in trailers.size():
		var c: GroundVehicleVisual = trailers[i]; var bar: float = c.d.bar; var v := h - trail_pos[i]; v.y = 0.0
		if v.length() > 20.0: reset_trailers(heading); return
		var hd := Units.hdg_of(v) if v.length() > .05 else trail_hdg[i]
		if v.length() > bar * 1.001 or v.length() < bar * .999: trail_pos[i] = h - v.normalized() * bar; trail_hdg[i] = hd
		c.close = false; c.pos = trail_pos[i]; c.position = trail_pos[i]; c.rotation.y = Units.yaw(trail_hdg[i]); c.heading = trail_hdg[i]; h = trail_pos[i] - Units.dir(trail_hdg[i]) * float(c.d.hitch)

func reset_trailers(h: float) -> void:
	var p := pos - Units.dir(heading) * float(d.hitch); trail_pos.resize(trailers.size()); trail_hdg.resize(trailers.size())
	for i in trailers.size(): trail_pos[i] = p - Units.dir(h) * float(trailers[i].d.bar); trail_hdg[i] = h; p = trail_pos[i] - Units.dir(h) * float(trailers[i].d.hitch)

func lamps(h: float, t: float, b: float, c: float) -> void:
	var v := Vector4(h, t, b, c)
	if v.distance_squared_to(_lamp) < .0004: return
	_lamp = v; _each(func(m): m.set_instance_shader_parameter("lamp", v))

## Raises belts, boxes, decks and stairs to a door sill. k = 0 travelling, 1 in place.
func raise(sill: float, k: float) -> void:
	if k <= 0.0 and stowed and not apart: return
	stowed = k <= 0.0; _split(not stowed); pose(sill, k)

func pose(sill: float, k: float) -> void:
	lift = maxf(sill - 1.2, 0.0) * k if kind in ["catering", "loader"] else 0.0
	match kind:
		"belt": _turn("boom", asin(clampf((lerpf(1.75, sill + .1, k) - 1.15) / 7.0, -.1, .6)))
		"catering": _lift(["box"], "lift", maxf(sill - 1.17, 0.0) * k)
		"loader": _lift(["deck"], "lift", maxf(sill - 1.2, 0.0) * k)
		"stairs": var f: Array = movers.flight; f[0].transform = (f[1] as Transform3D) * Transform3D(Basis().scaled(Vector3(1, clampf((sill - .85) / 2.55, .15, 1.8), 1)), Vector3.ZERO)

## Where a unit cube lies that is about as big as the vehicle.
func box() -> Transform3D:
	var b: Transform3D = library(kind).box; b.basis.y.y += lift; b.origin.y += lift * 0.5; return global_transform * b

func _turn(n: String, a: float) -> void: var m: Array = movers[n]; m[0].transform = (m[1] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO)
func _lift(up: Array, arms: String, h: float) -> void:
	for n in up: var m: Array = movers[n]; m[0].transform = (m[1] as Transform3D).translated(Vector3(0, h, 0))
	var a: Array = movers[arms]; a[0].transform = (a[1] as Transform3D) * Transform3D(Basis().scaled(Vector3(1, maxf(h, .04), 1)), Vector3.ZERO)

## People too far away to see a leg.
func stand() -> void: _split(false)

## People: swing the legs while walking and hold the arms at the given angles (degrees from hanging, forward / sideways).
func stride(phase: float, amount: float, l := Vector2.ZERO, r := Vector2.ZERO) -> void:
	_split(true)
	_turn("leg_L", sin(phase) * .55 * amount); _turn("leg_R", -sin(phase) * .55 * amount)
	for q in [["arm_L", l, -1.0, -sin(phase)], ["arm_R", r, 1.0, sin(phase)]]:
		var m: Array = movers[q[0]]; m[0].transform = (m[1] as Transform3D) * Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(q[1].y) * q[2]) * Basis(Vector3.RIGHT, deg_to_rad(q[1].x) + q[3] * .4 * amount), Vector3.ZERO)
