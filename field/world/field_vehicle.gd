class_name FieldVehicle
extends Node3D
## One vehicle of an airfield team. Far away it is a single mesh in the right pose; close up its wheels turn and its tools move.

var kind := ""
var d: Dictionary
var pos := Vector3.ZERO
var heading := 0.0
var speed := 0.0
var beacon_col := Color(1.0, 0.45, 0.04)
var cab_glow := 0.0
var work := 0.0                       ## 0 tools up .. 1 tools down
var px := 0.0                         ## size on the screen, set by the crews
var trailer: FieldVehicle = null
var plume: MeshInstance3D = null
var _far: MeshInstance3D
var _parts := {}                      ## name -> MeshInstance3D
var _wheels := []
var _key := ""
var _roll := 0.0
var _steer := 0.0
var _spin := 0.0
var _lamp := Vector4(-1, 0, 0, 0)
var _phase := randf() * 2.0
static var _plume_mesh: ArrayMesh
static var _plume_mat: ShaderMaterial

func setup(k: String, paint := Color.TRANSPARENT, trim := Color.TRANSPARENT) -> FieldVehicle:
	kind = k; d = FieldKit.data(k); name = k.capitalize(); _far = _mesh(null)
	var c: Array = {"plough": [Color(.86, .44, .02), Color(.07, .08, .09)], "sweeper": [Color(.86, .44, .02), Color(.10, .11, .12)], "sprayer": [Color(.86, .44, .02), Color(.02, .20, .34)], "van": [Color(.88, .60, .03), Color(.06, .07, .08)], "deicer": [Color(.03, .24, .40), Color(.03, .24, .40)], "hydrant": [Color(.62, .035, .025), Color(.62, .035, .025)]}.get(k, GroundVehicleVisual.PAINTS.get(k, [Color(.8, .8, .8), Color(.03, .03, .035)]))
	if paint.a > 0.0: c = [paint, trim]
	_far.set_instance_shader_parameter("paint", c[0]); _far.set_instance_shader_parameter("trim", c[1]); set_meta("c", c); _use(false); return self

func _mesh(m: Mesh) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = m; n.material_override = FieldKit.material(kind); n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(n); return n

var _pose_key := "travel"
var _pose := {}
var _near := false

## The pose for the one-mesh version. Moving parts keep going with part().
func pose(key: String, p := {}) -> void:
	if key == _pose_key and not _pose.is_empty(): return
	_pose_key = key; _pose = p
	if not _near: _far.mesh = FieldKit.merged(kind, key, p)

func _use(near: bool) -> void:
	_near = near
	if near and _parts.is_empty():
		var c: Array = get_meta("c")
		for n in FieldKit.parts(kind):
			var q: Array = FieldKit.parts(kind)[n]; var m := _mesh(q[0]); m.transform = q[1]; m.set_instance_shader_parameter("paint", c[0]); m.set_instance_shader_parameter("trim", c[1]); m.set_instance_shader_parameter("beacon_col", beacon_col); m.set_instance_shader_parameter("lamp", _lamp); _parts[n] = m
			if n.begins_with("w"): _wheels.append([m, n.begins_with("ws"), q[1]])
	_far.visible = not near; _far.mesh = FieldKit.merged(kind, _pose_key, _pose)
	for n in _parts: _parts[n].visible = near

func detail(on: bool) -> void:
	if on != _near: _use(on)

func rest(part: String) -> Transform3D: return FieldKit.parts(kind)[part][1]
func put(part: String, xf: Transform3D) -> void:
	if _near and _parts.has(part): _parts[part].transform = xf
func blinker(c: Color) -> void:
	beacon_col = c
	for m in [_far] + _parts.values(): m.set_instance_shader_parameter("beacon_col", c)

func lamps(head: float, tail: float, beacon: float, cab := 0.0) -> void:
	var v := Vector4(head, tail, beacon, cab)
	if v.distance_squared_to(_lamp) < 0.0004: return
	_lamp = v; _far.set_instance_shader_parameter("lamp", v)
	for m in _parts.values(): m.set_instance_shader_parameter("lamp", v)
	if trailer != null: trailer.lamps(0.0, tail, beacon, 0.0)

func place(p: Vector3, h: float, dt: float) -> void:
	var moved := (p - pos).dot(Units.dir(h)); var turn := Units.turn(heading, h); pos = p; heading = h; position = p; rotation.y = Units.yaw(h)
	if dt > 0.0:
		speed = moved / dt if absf(moved / dt) < 60.0 else 0.0
		if absf(moved) > 0.002: _steer = lerpf(_steer, clampf(-rad_to_deg(atan(deg_to_rad(turn) * float(d.get("wb", 3.4)) / moved)), -36.0, 36.0), 1.0 - exp(-dt * 6.0))
	if _near and d.has("wheel_r"):
		_roll = fposmod(_roll - moved / maxf(d.wheel_r, 0.1), TAU)
		for w in _wheels: w[0].transform = (w[2] as Transform3D) * Transform3D(Basis(Vector3.UP, deg_to_rad(_steer) if w[1] else 0.0) * Basis(Vector3.RIGHT, _roll))
	if trailer != null:
		var hook := pos - Units.dir(heading) * float(d.hitch); var bar: float = trailer.d.bar; var v := hook - trailer.pos; v.y = 0.0
		if v.length() > 25.0 or v.length() < 0.1: v = Units.dir(heading)
		var th := Units.hdg_of(v)
		if absf(Units.turn(heading, th)) > 75.0: th = heading
		trailer.place(hook - Units.dir(th) * bar, th, dt)

## Tools: plough blade and brush, spray booms. k = 0 up .. 1 at work.
func tools(k: float, dt: float) -> void:
	work = k; _spin = fposmod(_spin + dt * 11.0 * k, TAU)
	match kind:
		"plough":
			var up := Transform3D(Basis(Vector3.RIGHT, 0.10 * (1.0 - k)), Vector3(0, 0.42 * (1.0 - k), 0)); put("blade", rest("blade") * up)
			if k > 0.5: pose("work", {})
			else: pose("travel", {"blade": rest("blade") * Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 0.42, 0))})
		"sweeper":
			var a: Array = d.axis; put("brush", rest("brush") * Transform3D(Basis(Vector3(a[0], a[1], a[2]).normalized(), -_spin), Vector3(0, 0.10 * (1.0 - k), 0))); pose("work", {"brush": rest("brush")})
		"sprayer":
			var q := boom(k)
			for n in q: put(n, q[n])
			if k > 0.98: pose("work", boom(1.0))
			elif k < 0.02: pose("travel", boom(0.0))
			else: detail(true)

func boom(k: float) -> Dictionary:
	var out := {}; var a := smoothstep(0.0, 0.62, k); var b := smoothstep(0.45, 1.0, k)
	for s in [["L", -1.0], ["R", 1.0]]:
		var i := rest("in" + s[0]); var o := rest("out" + s[0]); var g := i * Transform3D(Basis(Vector3.UP, float(s[1]) * deg_to_rad(89.0) * (1.0 - a)), Vector3(float(s[1]) * 0.62 * (1.0 - a), 0.30 * (1.0 - a), 0.0))
		out["in" + s[0]] = g; out["out" + s[0]] = g * i.affine_inverse() * o * Transform3D(Basis(Vector3.UP, -float(s[1]) * deg_to_rad(178.0) * (1.0 - b)), Vector3(0, 0.0, 0.34 * (1.0 - b)))
	return out

## Sheet of thrown snow or spray that belongs to this vehicle. mode as in plume.gdshader.
func sheet(mode: float, amount: float, sp: float, from: Vector4, tint: Color, own_light := 0.0) -> void:
	if plume == null:
		if amount < 0.004: return
		if _plume_mesh == null: _plume_mesh = FieldKit.grid(14, 12, 4); _plume_mat = FieldKit.shader("plume.gdshader", {"noise": FieldKit.noise()}, 3)
		plume = MeshInstance3D.new(); plume.mesh = _plume_mesh; plume.material_override = _plume_mat; plume.custom_aabb = AABB(Vector3(-20, -1, -20), Vector3(40, 12, 60)); plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; plume.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(plume)
	plume.visible = amount > 0.004
	if plume.visible: plume.set_instance_shader_parameter("kind", Vector4(mode, amount, sp, _phase)); plume.set_instance_shader_parameter("from", from); plume.set_instance_shader_parameter("tint", Vector4(tint.r, tint.g, tint.b, own_light))

static func plume_time(t: float) -> void:
	if _plume_mat != null: _plume_mat.set_shader_parameter("t", t)

## Glow and light pools. night 0..1, flash: beacon on now?
func shine(l: FieldLights, eye: Vector3, on: float, night: float, t: float) -> void:
	var dist := eye.distance_to(pos); var dm := l.dim(dist)
	if on <= 0.01: lamps(0.0, 0.0, 0.0, 0.0); return
	var ph := fposmod(t * 1.35 + _phase, 1.0); var f1 := exp(-pow((ph - 0.06) / 0.035, 2.0)) + exp(-pow((ph - 0.18) / 0.035, 2.0)); var f2 := exp(-pow((ph - 0.56) / 0.035, 2.0)) + exp(-pow((ph - 0.68) / 0.035, 2.0)); var dark := clampf(night * 1.6, 0.0, 1.0); var hl := on * lerpf(0.35, 1.0, dark)
	lamps(hl, on * 0.4, on * maxf(f1, f2), on * 0.25 * dark)
	if dm < 0.004: return
	var b := global_transform.basis; var o := global_position; var fwd := Units.dir(heading); var toward := (eye - pos).normalized().dot(fwd)
	if d.has("beacon"):
		var i := 0; var every := 1 if px > 40.0 else maxi(1, int(d.beacon.size() / 2))
		for q in d.beacon:
			if i % every == 0: l.add(o + b * Vector3(q[0], q[1], q[2]), beacon_col, 0.55, 2.2, dm * on * (f1 if i % 2 == 0 else f2) * lerpf(0.55, 1.5, night))
			i += 1
		if dark > 0.05 and maxf(f1, f2) > 0.02 and px > 6.0: l.pool(o - fwd * 9.0, fwd, 22.0, 20.0, beacon_col, dm * dark * maxf(f1, f2) * 0.16)
	if d.has("head"):
		if toward > -0.1:
			for s in [-1.0, 1.0]: l.add(o + b * Vector3(d.head[0] * s, d.head[1], d.head[2]), Color(1.0, 0.93, 0.80), 0.42, 1.6, dm * hl * (0.12 + 2.4 * pow(maxf(toward, 0.0), 5.0)) * lerpf(0.5, 1.0, dark))
		elif dark > 0.05:
			for s in [-1.0, 1.0]: l.add(o + b * Vector3(d.tail[0] * s, d.tail[1], d.tail[2]), Color(1.0, 0.05, 0.03), 0.25, 1.2, dm * on * 0.35)
		if dark > 0.05: l.pool(o + fwd * float(-d.head[2]), fwd, 34.0, 15.0, Color(1.0, 0.90, 0.74), dm * hl * dark * 0.34)
	if trailer != null and trailer.d.has("beacon") and px > 8.0:
		for q in trailer.d.beacon: l.add(trailer.global_transform * Vector3(q[0], q[1], q[2]), beacon_col, 0.5, 1.8, dm * on * f2 * lerpf(0.5, 1.3, night))
