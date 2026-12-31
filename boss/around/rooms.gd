class_name BossRooms
extends Node3D
## The rooms answer to the brain: a turning amber lamp in the room where a machine is in trouble, and a thermometer at the door of the server hall that shows the real heat of the racks.
## Only the room the boss is in is drawn, and nothing here decides anything: BossRooms reads incidents and the building.

const LAMPS := {&"10": [Vector3(-2.05, 43.72, 1.30), "Server hall"], &"B": [Vector3(2.6, -32.6, 6.98), "Plant hall"], &"11": [Vector3(2.45, 47.98, 4.10), "Equipment room"]}      ## level -> [on which wall, room]; the wall is behind it at +z
const COOL := ["cooling_unit", "chillers", "water"]
const AMBER := Color(1.0, 0.52, 0.10)

var a: BossAround
var _lamps := {}                         ## level -> {root, dome, spot, on, k}
var _temp: Label3D
var _temp_root: Node3D
var _t := 0.0
var _turn := 0.0

func _init(around: BossAround) -> void: a = around; name = "Rooms"
func _ready() -> void:
	if Game.tower == null or Game.tower.floors == null: set_process(false); return
	global_transform = Game.tower.global_transform
	for l: StringName in LAMPS: _lamp(l)
	_thermometer()
func release() -> void: a = null; set_process(false)

func _mesh(m: Mesh, mat: Material, at: Transform3D, to: Node3D, level := Vector3.INF) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = m; n.material_override = mat; n.transform = at; n.layers = 2; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; to.add_child(n); if level != Vector3.INF: n.set_instance_shader_parameter("level", level)
	return n
static func _cyl(r: float, h: float, top := -1.0) -> CylinderMesh: var c := CylinderMesh.new(); c.bottom_radius = r; c.top_radius = r if top < 0.0 else top; c.height = h; c.radial_segments = 28; c.rings = 1; return c

## A beacon as on a machine: foot, lens with ribs, and a reflector that turns behind it
func _lamp(l: StringName) -> void:
	var root := Node3D.new(); add_child(root); root.position = LAMPS[l][0]; var mats: TowerMaterials = Game.tower.floors.mats; var lv: Vector3 = Game.tower.floors.light_at(root.position + Vector3(0, 0, -0.6)); var metal := mats.get_mat("metal_dark", false)
	var arm := BoxMesh.new(); arm.size = Vector3(0.10, 0.018, 0.14); _mesh(arm, metal, Transform3D(Basis(), Vector3(0, -0.045, 0.0)), root, lv); var plate := BoxMesh.new(); plate.size = Vector3(0.13, 0.13, 0.012); _mesh(plate, metal, Transform3D(Basis(), Vector3(0, -0.075, 0.072)), root, lv)
	_mesh(_cyl(0.056, 0.03), metal, Transform3D(Basis(), Vector3(0, -0.021, -0.01)), root, lv)
	var g := StandardMaterial3D.new(); g.albedo_color = Color(0.55, 0.20, 0.02); g.roughness = 0.25; g.emission_enabled = true; g.emission = AMBER; g.emission_energy_multiplier = 0.02; _mesh(_cyl(0.050, 0.085, 0.045), g, Transform3D(Basis(), Vector3(0, 0.036, -0.01)), root); var cap := SphereMesh.new(); cap.radius = 0.045; cap.height = 0.036; cap.is_hemisphere = true; _mesh(cap, g, Transform3D(Basis(), Vector3(0, 0.078, -0.01)), root)
	var hot := StandardMaterial3D.new(); hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; hot.albedo_color = Color(1.0, 0.74, 0.34); var turn := Node3D.new(); turn.position = Vector3(0, 0.04, -0.01); root.add_child(turn)
	var beam := BoxMesh.new(); beam.size = Vector3(0.03, 0.055, 0.004); var face := _mesh(beam, hot, Transform3D(Basis(), Vector3(0, 0, -0.0475)), turn); face.visible = false
	var s := SpotLight3D.new(); s.light_color = AMBER; s.spot_range = 11.0; s.spot_angle = 34.0; s.spot_angle_attenuation = 0.6; s.spot_attenuation = 0.9; s.light_energy = 0.0; s.light_cull_mask = 3; s.shadow_enabled = false; s.visible = false; s.rotation.x = -0.12; turn.add_child(s)
	var glow := OmniLight3D.new(); glow.light_color = AMBER; glow.omni_range = 2.2; glow.light_energy = 0.0; glow.light_cull_mask = 3; glow.visible = false; root.add_child(glow); root.visible = false
	_lamps[l] = {"root": root, "turn": turn, "spot": s, "glow": glow, "glass": g, "face": face, "on": false, "k": 0.0}

## A small display beside the door of the hall, black glass and four digits
func _thermometer() -> void:
	_temp_root = Node3D.new(); add_child(_temp_root); _temp_root.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-2.05, 42.85, 1.335)); var mats: TowerMaterials = Game.tower.floors.mats; var lv: Vector3 = Game.tower.floors.light_at(Vector3(-2.05, 42.8, 0.9))
	var box := BoxMesh.new(); box.size = Vector3(0.26, 0.15, 0.024); _mesh(box, mats.get_mat("metal_dark", false), Transform3D(Basis(), Vector3(0, 0, 0.0)), _temp_root, lv); var glass := BoxMesh.new(); glass.size = Vector3(0.235, 0.125, 0.004); var m := StandardMaterial3D.new(); m.albedo_color = Color(0.01, 0.012, 0.014); m.roughness = 0.12; _mesh(glass, m, Transform3D(Basis(), Vector3(0, 0, 0.0135)), _temp_root)
	for q: Array in [["SERVER HALL", Vector3(-0.105, 0.044, 0.0165), 0.00021, Color(0.55, 0.62, 0.66)], ["", Vector3(-0.105, -0.014, 0.0165), 0.00088, Color(0.62, 0.86, 1.0)]]:
		var t := Label3D.new(); t.text = q[0]; t.font = load("res://assets/fonts/B612-Bold.ttf"); t.font_size = 72; t.outline_size = 0; t.pixel_size = q[2]; t.modulate = q[3]; t.shaded = false; t.double_sided = false; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; t.position = q[1]; t.layers = 2; _temp_root.add_child(t); _temp = t
	_temp_root.visible = false

## Is something wrong with a machine in this room that nobody has mended yet?
func trouble(l: StringName) -> bool:
	for i: Dictionary in a.b.incidents.list:
		if i.state == "after" or i.bogus or i.get("system", "") == "": continue
		if BossCrew.floor_of(i.place) == l: return true
		if l == &"10" and i.system in COOL and Game.building != null and Game.building.rack_temp > 27.0: return true
	return false

func _process(d: float) -> void:
	if a == null or a.b == null: return
	var here := a.level(); _t -= d
	if _t <= 0.0:
		_t = 0.5; for l: StringName in _lamps: _lamps[l].on = l == here and trouble(l); _lamps[l].root.visible = l == here
		_temp_root.visible = here == &"10"
		if _temp_root.visible and Game.building != null: var c: float = Game.building.rack_temp; _temp.text = "%d °C" % roundi(c); _temp.modulate = Color(0.62, 0.86, 1.0) if c < 27.0 else (Color(1.0, 0.68, 0.24) if c < 34.0 else Color(1.0, 0.32, 0.22))
	if not _lamps.has(here): return
	var q: Dictionary = _lamps[here]; q.k = move_toward(q.k, 1.0 if q.on else 0.0, d * 3.0); var lit: bool = q.k > 0.01; q.spot.visible = lit; q.glow.visible = lit; q.face.visible = lit
	if not lit: q.glass.emission_energy_multiplier = 0.02; return
	_turn = fposmod(_turn + d * 5.6, TAU); q.turn.rotation.y = _turn; q.spot.light_energy = 3.4 * q.k; q.glow.light_energy = 0.55 * q.k; q.glass.emission_energy_multiplier = (0.9 + 0.7 * maxf(0.0, cos(_turn))) * q.k
