class_name AircraftVisual
extends Node3D
## One aircraft model: levels of detail, livery, and every moving part. The parent places it; `model` hangs below so that
## the nose tip lies where AircraftTypes says it is (the tables put it slightly closer to the wheels than the real aircraft).

const DISC := preload("res://aircraft/aircraft_disc.gdshader")
static var _scenes := {}
static var _parts := {}

var type := "A320"
var airline := ""
var d: Dictionary
var mat: ShaderMaterial
var disc: ShaderMaterial
var model: Node3D
var lod := -1
var roots: Array[Node3D] = []
var P: Array[Dictionary] = []        # per LOD: name -> node
var rest: Array[Dictionary] = []     # per LOD: name -> Transform3D
var z_off := 0.0                     # model offset along the fuselage
var fan_angle := 0.0
var wheel_angle := 0.0
var rpm := 0.0
var k := 1.0                         # size factor against a narrowbody

static func scene(t: String) -> PackedScene:
	if not _scenes.has(t): _scenes[t] = load("res://assets/aircraft/%s.glb" % t)
	return _scenes[t]

func setup(t: String, code: String, reg: String, seed_: float) -> void:
	type = t if AircraftData.D.has(t) else "A320"; airline = code; d = AircraftData.D[type]; k = d.L / 38.0
	mat = Liveries.material(type, code, reg, seed_)
	disc = ShaderMaterial.new(); disc.shader = DISC
	z_off = d.mlg - AircraftTypes.get_type(type).nose
	model = Node3D.new(); model.name = "Model"; add_child(model); model.position.z = z_off
	var s := scene(type)
	if s == null: push_error("missing aircraft model " + type); return
	var inst := s.instantiate(); var top: Node = inst
	if top.get_child_count() == 1 and not top.has_node("L0"): top = top.get_child(0)
	for i in 3:
		var r: Node3D = top.get_node("L%d" % i); top.remove_child(r); r.owner = null; model.add_child(r); r.visible = false; roots.append(r)
		var pd := {}; var rd := {}; _collect(r, pd, rd); P.append(pd); rest.append(rd)
	inst.free()
	set_lod(1)

func setup_static(t: String, code: String, seed_ := 0.37) -> void:
	setup(t, code, "N%d%s" % [100 + int(seed_ * 811.0) % 899, ["HB", "TW", "KM", "CA"][int(seed_ * 53.0) % 4]], seed_)

func _collect(n: Node, pd: Dictionary, rd: Dictionary) -> void:
	for c in n.get_children():
		if c is Node3D:
			pd[String(c.name)] = c; rd[String(c.name)] = c.transform; c.owner = null
			if c is MeshInstance3D: c.material_override = disc if String(c.name).begins_with("propdisc") else mat; c.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			_collect(c, pd, rd)

func set_lod(i: int) -> void:
	if i == lod: return
	lod = i
	for j in roots.size(): roots[j].visible = j == i

func _rot(n: String, ang: float, shift := Vector3.ZERO) -> void:
	var node: Node3D = P[lod].get(n)
	if node == null: return
	var t: Transform3D = rest[lod][n]
	node.transform = Transform3D(t.basis * Basis(Vector3.RIGHT, ang), t.origin + t.basis * shift)

func flaps(f: float) -> void:
	if lod == 2: return
	var c: float = d.chord
	for i in d.flap_deg.size():
		var deg: float = d.flap_deg[i] * 50.0
		for s in ["_L", "_R"]: _rot("flap%d%s" % [i + 1, s], deg_to_rad(deg) * f, Vector3(0, -.015 * c * f, .075 * c * f))
	if lod == 0 and P[0].has("slat_L"):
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
	var show_ := g > 0.02
	for n in ["gear_N", "gear_L", "gear_R", "gear_BL", "gear_BR"]:
		var node: Node3D = P[lod].get(n)
		if node == null: continue
		node.visible = show_
		if show_: _rot(n, deg_to_rad(96.0 if n == "gear_N" else 88.0) * (1.0 - g), Vector3.ZERO); node.position.y -= droop * g
	var w: Node3D = P[lod].get("wells")
	if w: w.visible = g > 0.12
	var st: Node3D = P[lod].get("steer_N")
	if st: st.basis = (rest[lod]["steer_N"] as Transform3D).basis * Basis(Vector3.UP, -deg_to_rad(steer))

func wheels(dist: float) -> void:
	if lod != 0: return
	wheel_angle = fposmod(wheel_angle + dist, 1000.0)
	for n in P[0]:
		if (n as String).begins_with("wheel_"): var r: float = d.wheel_r[1 if n == "wheel_N0" else 0]; P[0][n].basis = Basis(Vector3.RIGHT, -wheel_angle / r)

func spin(rpm_: float, dt: float) -> void: ## 0..1 of maximum fan or propeller speed
	rpm = rpm_; fan_angle = fposmod(fan_angle + dt * rpm * (52.0 if d.has("prop") else 90.0), TAU * 12.0)
	var blur := rpm > .16
	if lod == 0:
		for i in d.eng.size():
			var f: Node3D = P[0].get("fan_%d" % (i + 1)); var b: Node3D = P[0].get("fanblur_%d" % (i + 1))
			if f: f.visible = not blur; f.basis = rest[0]["fan_%d" % (i + 1)].basis * Basis(Vector3.BACK, fan_angle)
			if b: b.visible = blur
	if d.has("prop"):
		mat.set_shader_parameter("blades", 0.0 if blur else 1.0); disc.set_shader_parameter("strength", clampf((rpm - .1) * 5.0, 0.0, 1.0)); disc.set_shader_parameter("phase", fan_angle * .13)
		for i in d.prop.size():
			var f: Node3D = P[lod].get("prop_%d" % (i + 1)); var b: Node3D = P[lod].get("propdisc_%d" % (i + 1))
			if f: f.basis = Basis(Vector3.BACK, fan_angle)
			if b: b.visible = blur

## Fixed pose for menus and contact sheets.
func pose(g := 1.0, f := 0.0, sp := 0.0, rv := 0.0, rpm_ := 0.0, night := false) -> void:
	gear(g, 0.0); flaps(f); spoilers(sp); reversers(rv); spin(rpm_, 0.0); controls(0, 0, 0)
	if night: mat.set_shader_parameter("cabin", 1.0); mat.set_shader_parameter("logo", 1.0); mat.set_shader_parameter("lens", Vector4(1, 1, 1, 0))

## Position on the airframe (nose coordinates as in AircraftData) in world space.
func world(p: Array) -> Vector3:
	return model.global_transform * Vector3(p[0], p[1], p[2] - d.mlg)
