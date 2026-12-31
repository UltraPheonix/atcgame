class_name AircraftVisual
extends Node3D
## One aircraft model: levels of detail, livery, and every moving part. The parent places it; `model` hangs below so that
## the nose tip lies where AircraftTypes says it is (the tables put it slightly closer to the wheels than the real aircraft).
## A level of detail is ONE mesh (one draw): the vertices carry the number of their part (AircraftData.PARTS) and the paint shader turns the parts by the
## uniform "pose", two vectors a part: rotation, then shift with the size (0 hides it). Call flush() after moving something.

const DISC := preload("res://aircraft/aircraft_disc.gdshader")
const N := 48                        ## parts the shader has room for

## What all planes of one type share: meshes, pivots, who hangs on whom.
class Rig:
	var mesh: Array[Mesh] = [null, null, null]
	var discs: Array = [[], [], []]          # per LOD: [mesh, transform]
	var rest: Array[Transform3D] = []        # pivots against their parent
	var home: Array[Transform3D] = []        # inverse of the pivots in the model
	var up := PackedInt32Array()             # parent of a part, -1 none
	var kids: Array[PackedInt32Array] = []
	var have := PackedByteArray()
	var id := {}                             # name -> number

static var _rigs := {}
static var _parked := {}             # type -> pose of a plane at rest on its wheels

var type := "A320"
var airline := ""
var d: Dictionary
var mat: ShaderMaterial
var disc: ShaderMaterial
var model: Node3D
var skin: MeshInstance3D             # what one sees
var shade: MeshInstance3D            # throws the shadow of the finest level with the vertices of the middle one
var discs: Array[MeshInstance3D] = []
var rig: Rig
var lod := -1
var casts := true
var z_off := 0.0                     # model offset along the fuselage
var fan_angle := 0.0
var wheel_angle := 0.0
var rpm := 0.0
var k := 1.0                         # size factor against a narrowbody
var _loc: Array[Transform3D] = []    # every part against its parent
var _all: Array[Transform3D] = []    # and in the model
var _on := PackedByteArray()
var _pose := PackedVector4Array()
var _new := true

static func rig_of(t: String) -> Rig:
	if _rigs.has(t): return _rigs[t]
	var s: PackedScene = load("res://assets/aircraft/%s.glb" % t)
	if s == null: push_error("missing aircraft model " + t); return null
	var r := Rig.new(); r.rest.resize(N); r.home.resize(N); r.up.resize(N); r.up.fill(-1); r.have.resize(N); r.kids.resize(N)
	for i in AircraftData.PARTS.size(): r.id[AircraftData.PARTS[i]] = i
	var top: Node = s.instantiate(); var free_ := top
	if top.get_child_count() == 1 and not top.has_node("L0"): top = top.get_child(0)
	for i in 3:
		var l: MeshInstance3D = top.get_node("L%d" % i); r.mesh[i] = l.mesh
		for c in l.get_children(): if String(c.name).begins_with("propdisc"): r.discs[i].append([(c as MeshInstance3D).mesh, (c as Node3D).transform])
	_pivots(top.get_node("L0"), -1, Transform3D(), r); free_.free(); _rigs[t] = r; return r

static func _pivots(n: Node, up_: int, at: Transform3D, r: Rig) -> void:
	for c in n.get_children():
		if not r.id.has(String(c.name)): continue
		var i: int = r.id[String(c.name)]; var g := at * (c as Node3D).transform; r.rest[i] = c.transform; r.home[i] = g.affine_inverse(); r.up[i] = up_; r.have[i] = 1
		if up_ >= 0: r.kids[up_].append(i)
		_pivots(c, i, g, r)

func has_part(n: String) -> bool: return rig.id.has(n) and rig.have[rig.id[n]] == 1

func setup(t: String, code: String, reg: String, seed_: float) -> void:
	type = t if AircraftData.D.has(t) else "A320"; airline = code; d = AircraftData.D[type]; k = d.L / 38.0
	mat = Liveries.material(type, code, reg, seed_)
	z_off = d.mlg - AircraftTypes.get_type(type).nose
	model = Node3D.new(); model.name = "Model"; add_child(model); model.position.z = z_off
	rig = rig_of(type)
	if rig == null: return
	_loc = rig.rest.duplicate(); _all.resize(N); _on.resize(N); _on.fill(1); _pose.resize(N * 2); _pose.fill(Vector4(0, 0, 0, 1))
	for i in N: if rig.have[i] and rig.up[i] < 0: _follow(i)
	skin = _mesh("Skin", mat); shade = _mesh("Shade", mat); shade.mesh = rig.mesh[1]; shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if not rig.discs[0].is_empty():
		disc = ShaderMaterial.new(); disc.shader = DISC
		for q in rig.discs[0]: var m := _mesh("Disc%d" % discs.size(), disc); m.transform = q[1]; discs.append(m)
	set_lod(1); mat.set_shader_parameter("rigged", true); flush()

func _mesh(n: String, m: Material) -> MeshInstance3D:
	var i := MeshInstance3D.new(); i.name = n; i.material_override = m; i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; i.extra_cull_margin = 2.0; model.add_child(i); return i

func setup_static(t: String, code: String, seed_ := 0.37) -> void:
	setup(t, code, "N%d%s" % [100 + int(seed_ * 811.0) % 899, ["HB", "TW", "KM", "CA"][int(seed_ * 53.0) % 4]], seed_)

func set_lod(i: int) -> void:
	if i == lod: return
	lod = i; skin.mesh = rig.mesh[i]; _shades()
	for j in discs.size(): discs[j].mesh = rig.discs[i][j][0]

## The nearest model has a simpler one that throws its shadow, the others throw their own.
func _shades() -> void:
	shade.visible = casts and lod == 0
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts and lod > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## No shadow where nobody can see it (AircraftLayer.shades).
func cast(on: bool) -> void:
	if on != casts and rig != null: casts = on; _shades()

## The pose of a part and of what hangs on it, for the shader.
func _follow(i: int) -> void:
	var u := rig.up[i]; var g: Transform3D = _loc[i] if u < 0 else _all[u] * _loc[i]; _all[i] = g; var shown := _on[i] == 1
	while u >= 0: shown = shown and _on[u] == 1; u = rig.up[u]
	var t: Transform3D = g * rig.home[i]; var q := t.basis.get_rotation_quaternion()
	_pose[i * 2] = Vector4(q.x, q.y, q.z, q.w); _pose[i * 2 + 1] = Vector4(t.origin.x, t.origin.y, t.origin.z, 1.0) if shown else Vector4(g.origin.x, g.origin.y, g.origin.z, 0.0); _new = true
	for c in rig.kids[i]: _follow(c)

## Hands the pose to the shader if anything moved.
func flush() -> void:
	if not _new: return
	_new = false; mat.set_shader_parameter("pose", _pose)

func _rot(n: String, ang: float, shift := Vector3.ZERO) -> void:
	var i: int = rig.id[n]
	if rig.have[i] == 0: return
	var t := rig.rest[i]; _loc[i] = Transform3D(t.basis * Basis(Vector3.RIGHT, ang), t.origin + t.basis * shift); _follow(i)

func _show(n: String, on: bool) -> void:
	var i: int = rig.id[n]
	if rig.have[i] == 1 and (_on[i] == 1) != on: _on[i] = int(on); _follow(i)

func flaps(f: float) -> void:
	if lod == 2: return
	var c: float = d.chord
	for i in d.flap_deg.size():
		var deg: float = d.flap_deg[i] * 50.0
		for s in ["_L", "_R"]: _rot("flap%d%s" % [i + 1, s], deg_to_rad(deg) * f, Vector3(0, -.015 * c * f, .075 * c * f))
	if lod == 0 and has_part("slat_L"):
		var e := minf(f * 2.2, 1.0)
		for s in ["_L", "_R"]: _rot("slat" + s, deg_to_rad(-16.0) * e, Vector3(0, -.055 * c * e, -.055 * c * e))

func spoilers(f: float) -> void:
	if lod == 2: return
	for s in ["_L", "_R"]: _rot("spl" + s, deg_to_rad(-52.0) * f)

func controls(ail: float, elev: float, rud: float) -> void: ## radians, right wing down / nose up / nose right positive
	if lod != 0: return
	_rot("ail_R", -ail); _rot("ail_L", ail); _rot("elev_R", -elev); _rot("elev_L", -elev); _rot("rudder", rud)

func reversers(f: float) -> void:
	if lod != 0: return
	for i in d.eng.size():
		var e: Array = d.eng[i]; _rot("rev_%d" % (i + 1), 0.0, Vector3(0, 0, f * e[3] * .50))

func gear(g: float, steer: float, droop := 0.0) -> void:
	var show_ := g > 0.02; _show("wells", g > 0.12)
	if has_part("steer_N"): var s: int = rig.id["steer_N"]; _loc[s] = Transform3D(rig.rest[s].basis * Basis(Vector3.UP, -deg_to_rad(steer)), rig.rest[s].origin); _follow(s)
	for n in ["gear_N", "gear_L", "gear_R", "gear_BL", "gear_BR"]:
		if not has_part(n): continue
		var i: int = rig.id[n]; _on[i] = int(show_); var t := rig.rest[i]
		if show_: _loc[i] = Transform3D(t.basis * Basis(Vector3.RIGHT, deg_to_rad(96.0 if n == "gear_N" else 88.0) * (1.0 - g)), t.origin - Vector3(0, droop * g, 0))
		_follow(i)

func wheels(dist: float) -> void:
	if lod != 0: return
	wheel_angle = fposmod(wheel_angle + dist, 1000.0)
	for i in range(int(rig.id["wheel_N0"]), AircraftData.PARTS.size()):
		if rig.have[i] == 0: continue
		var r: float = d.wheel_r[1 if i == rig.id["wheel_N0"] else 0]; _loc[i].basis = Basis(Vector3.RIGHT, -wheel_angle / r); _follow(i)

func spin(rpm_: float, dt: float) -> void: ## 0..1 of maximum fan or propeller speed
	rpm = rpm_; fan_angle = fposmod(fan_angle + dt * rpm * (52.0 if d.has("prop") else 90.0), TAU * 12.0)
	var blur := rpm > .16
	if lod == 0:
		for i in d.eng.size():
			_show("fan_%d" % (i + 1), not blur); _show("fanblur_%d" % (i + 1), blur)
			if not blur: _turn("fan_%d" % (i + 1))
	if d.has("prop"):
		mat.set_shader_parameter("blades", 0.0 if blur else 1.0); disc.set_shader_parameter("strength", clampf((rpm - .1) * 5.0, 0.0, 1.0)); disc.set_shader_parameter("phase", fan_angle * .13)
		for i in d.prop.size():
			if lod == 0 or not blur: _turn("prop_%d" % (i + 1))
			discs[i].visible = blur

func _turn(n: String) -> void:
	var i: int = rig.id[n]; if rig.have[i] == 0: return
	_loc[i] = Transform3D(rig.rest[i].basis * Basis(Vector3.BACK, fan_angle), rig.rest[i].origin); _follow(i)

## Fixed pose for menus and contact sheets.
func pose(g := 1.0, f := 0.0, sp := 0.0, rv := 0.0, rpm_ := 0.0, night := false) -> void:
	gear(g, 0.0); flaps(f); spoilers(sp); reversers(rv); spin(rpm_, 0.0); controls(0, 0, 0); flush()
	if night: mat.set_shader_parameter("cabin", 1.0); mat.set_shader_parameter("logo", 1.0); mat.set_shader_parameter("lens", Vector4(1, 1, 1, 0))

## The pose of a plane that stands with everything stowed, for a mesh of rig_of(type) without a node of this class.
static func parked_pose(t: String) -> PackedVector4Array:
	if not _parked.has(t): var v := AircraftVisual.new(); v.setup_static(t, ""); v.set_lod(0); v.pose(); _parked[t] = v._pose; v.free()
	return _parked[t]

## Position on the airframe (nose coordinates as in AircraftData) in world space.
func world(p: Array) -> Vector3:
	return model.global_transform * Vector3(p[0], p[1], p[2] - d.mlg)
