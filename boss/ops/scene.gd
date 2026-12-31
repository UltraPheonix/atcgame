class_name BossOpScene
extends Node3D
## What one sees of a serious emergency from the window: the ambulances, the police and the city's fire crew at the gate, on the road and at the scene, the buses, the crowd on the grass,
## foam, and the dark puddle under a wing. The airport's own engines and the plane are drawn by the simulation itself. It lives as long as there is something to see.

## model, paint, trim, colour of its lamps
const LOOK := {"amb1": ["van", Color(.90, .90, .88), Color(.80, .10, .06), Color(.10, .25, 1.0)], "amb2": ["van", Color(.88, .80, .10), Color(.10, .38, .20), Color(.10, .25, 1.0)], "police": ["van", Color(.86, .88, .90), Color(.05, .12, .45), Color(.10, .25, 1.0)],
	"squad": ["van", Color(.10, .12, .14), Color(.25, .27, .30), Color(.10, .25, 1.0)], "town": ["fire", Color(.62, .05, .04), Color(.90, .90, .88), Color(.10, .25, 1.0)], "bus1": ["bus", Color.TRANSPARENT, Color.TRANSPARENT, Color(1, .50, .06)], "bus2": ["bus", Color.TRANSPARENT, Color.TRANSPARENT, Color(1, .50, .06)]}
const CROWD := 60
const DISCS := 90

var b: BossBrain
var cars := {}                           ## unit -> FieldVehicle
var lights := FieldLights.new()
var crowd: MultiMeshInstance3D
var foam: MultiMeshInstance3D
var _discs := {"key": "", "n": 0}
var _t := 0.0
var _idle := 0.0
static var _soft: GradientTexture2D

static func open(brain: BossBrain) -> BossOpScene:
	var fw := (Engine.get_main_loop() as SceneTree).root.find_child("FieldWorld", true, false); if fw == null: return null
	var s := BossOpScene.new(); s.b = brain; fw.get_parent().add_child(s); return s
func _init() -> void: name = "BossOpScene"; add_child(lights)

func _process(dt: float) -> void:
	if BossMode.brain != b or b == null: queue_free(); return
	_t += dt; var cam := get_viewport().get_camera_3d(); var eye := cam.global_position if cam != null else Vector3(0, 82, 92); var fw := (get_parent() as Node).find_child("FieldWorld", false, false) as FieldWorld; var sky: Dictionary = fw.sky if fw != null else {}
	var night: float = sky.get("night", 0.0); lights.begin(night, sky.get("vis", 30000.0)); var any := false
	for u: String in LOOK:
		var x: Dictionary = b.ops.units[u]; var out: bool = x.state != "home" and not (float(BossOps.UNIT[u][2]) > 0.0 and (x.state == "way" and x.place == BossOps.MEET or x.state == "back"))
		if not out: if cars.has(u): cars[u].visible = false
		if out: any = true; _car(u, x, dt, eye, cam, night)
	lights.flush(); _people(); _ground(); _idle = 0.0 if any or b.ops.any() else _idle + dt
	if _idle > 20.0: b.ops.scene = null; queue_free()

func _car(u: String, x: Dictionary, dt: float, eye: Vector3, cam: Camera3D, night: float) -> void:
	if not cars.has(u): var n := FieldVehicle.new().setup(LOOK[u][0], LOOK[u][1], LOOK[u][2]); add_child(n); n.blinker(LOOK[u][3]); cars[u] = n; n.place(b.ops.at(u), 0.0, 0.0)
	var v: FieldVehicle = cars[u]; v.visible = true; var p: Vector3; var h := v.heading
	if x.state in ["way", "back"]: var w: FieldKit.Way = b.ops.way(u); var s := w.len * b.ops.gone(u); p = w.pos(s); h = w.hdg(s)
	else: var k: Array = LOOK.keys(); var a := 0.9 + 0.62 * k.find(u); var o: BossOp = b.ops.live.get(x.op); var far := 15.0 if x.place == BossOps.MEET else (46.0 if o != null and o.i.ref.pair != "" else 30.0); p = b.ops.goal(u) + (Vector3(-14.0 - 11.0 * (k.find(u) % 4), 0, 0) if x.place == BossOps.MEET else Vector3(sin(a), 0, cos(a)) * far); h = 90.0 if x.place == BossOps.MEET else fposmod(180.0 - rad_to_deg(a) + 70.0, 360.0)
	p.y = 0.0; if v.pos.distance_to(p) < 60.0 and dt > 0.0: p = v.pos.lerp(p, 1.0 - exp(-dt * 3.0)); h = v.heading + Units.turn(v.heading, h) * (1.0 - exp(-dt * 3.0))
	v.place(p, fposmod(h, 360.0), dt); v.px = FieldKit.pixels(cam, p, 6.0) if cam != null else 20.0; v.detail(v.px > 60.0); v.shine(lights, eye, 1.0 if not u.begins_with("bus") or x.state == "way" else 0.0, night, _t)

## The people who came out of the plane stand together on the grass until a bus takes them
func _people() -> void:
	var o: BossOp = null; for q: BossOp in b.ops.live.values(): if str(q.val("where", "")) == "grass": o = q
	if o == null: if crowd != null: crowd.visible = false
	if o == null: return
	if crowd == null: crowd = MultiMeshInstance3D.new(); var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.mesh = GroundVehicleVisual.library("person").solid; m.instance_count = CROWD; crowd.multimesh = m; crowd.material_override = GroundVehicleVisual.material(); crowd.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 4, 120)); add_child(crowd)
	if crowd.visible and crowd.get_meta("op", 0) == o.i.id: return
	crowd.visible = true; crowd.set_meta("op", o.i.id); var r := RandomNumberGenerator.new(); r.seed = o.i.id; var a := o.plane(); var hdg := a.heading if a != null else 270.0; crowd.position = o.i.pos + Units.dir(hdg + 70.0) * 85.0; crowd.position.y = 0.0
	for k in CROWD: var g := Vector3(r.randfn(0.0, 9.0), 0, r.randfn(0.0, 6.0)); crowd.multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.UP, r.randf() * TAU), g))
	crowd.multimesh.visible_instance_count = clampi(int(o.val("souls", 40)), 8, CROWD)

## Foam is white and lies in heaps, fuel is dark and wet
func _ground() -> void:
	var o: BossOp = null; var kind := ""; var wide := 0.0
	for q: BossOp in b.ops.live.values():
		var pool: float = float(q.val("pool", 0.0)) if q.d.phase != "after" else 0.0
		if q.on("foamed") and not q.on("washed") and not q.on("clean"): o = q; kind = "foam"; wide = 17.0 if not q.waits_for("carpet") and not q.on("carpet_done") or q.on("down") else -1.0
		elif pool > 0.03 and o == null and not q.on("clean"): o = q; kind = "fuel"; wide = 3.0 + 14.0 * pool
	if o == null: if foam != null: foam.visible = false; _discs.key = ""
	if o == null: return
	var key := "%d %s %d" % [o.i.id, kind, int(wide)]; if _discs.key == key: return
	_discs.key = key
	if foam == null:
		foam = MultiMeshInstance3D.new(); var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.use_colors = true; var pm := PlaneMesh.new(); pm.size = Vector2(2, 2); m.mesh = pm; m.instance_count = DISCS; foam.multimesh = m; foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(foam)
		if _soft == null: _soft = GradientTexture2D.new(); _soft.fill = GradientTexture2D.FILL_RADIAL; _soft.fill_from = Vector2(0.5, 0.5); _soft.fill_to = Vector2(1.0, 0.5); var g := Gradient.new(); g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)]); g.offsets = PackedFloat32Array([0.0, 0.62, 1.0]); _soft.gradient = g
	var mat := StandardMaterial3D.new(); mat.albedo_texture = _soft; mat.vertex_color_use_as_albedo = true; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.render_priority = 2; mat.roughness = 0.95 if kind == "foam" else 0.06; foam.material_override = mat
	foam.visible = true; foam.position = Vector3(o.i.pos.x, 0.07, o.i.pos.z); var r := RandomNumberGenerator.new(); r.seed = o.i.id * 7; var pair: String = o.i.ref.pair
	if wide < 0.0 and Airport.PAIRS.has(pair): foam.position = Vector3(0, 0.07, Airport.PAIRS[pair].z)
	for k in DISCS:
		var p: Vector3; var s := r.randf_range(2.0, 5.5)
		if wide < 0.0: p = Vector3(-420.0 + 840.0 * k / DISCS + r.randf_range(-3, 3), 0, r.randf_range(-7, 7)); s = r.randf_range(5.0, 9.0)
		else: p = Vector3(r.randfn(0.0, 0.5), 0, r.randfn(0.0, 0.5)) * wide; if kind == "fuel": s = r.randf_range(1.0, 2.6)
		foam.multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, 1, s * r.randf_range(0.6, 1.0))), p + Vector3(0, 0.0004 * k, 0)))
		foam.multimesh.set_instance_color(k, Color(0.93, 0.95, 0.96, r.randf_range(0.55, 0.95)) if kind == "foam" else Color(0.015, 0.017, 0.02, 0.6))
	foam.custom_aabb = AABB(Vector3(-450, -1, -60), Vector3(900, 4, 120)) if wide < 0.0 else AABB(Vector3(-70, -1, -70), Vector3(140, 4, 140))
