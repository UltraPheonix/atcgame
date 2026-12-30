class_name StationDesk
extends Node3D
## The curved desk of one station: walnut, black metal and one bent wall of glass, the smaller sister of the boss desk (boss/desk_top.gd). The model comes from
## tools/make_station_desk.py, the places from tower/station_places.gd; the screens themselves are made by tower/tower.gd like all others. tower/tower.gd builds one for every
## entry of StationPlaces.DESKS. All of them share their meshes and materials; what lies on the wood differs from desk to desk.

const P := preload("res://tower/station_places.gd")
const MODEL := "res://assets/tower/station_desk.glb"
const WARM := Vector3(1.0, 0.80, 0.56)
const QUIET := ["shadow", "thread", "opal", "brass", "cable_tie", "steel"]
## colour of the mug, what lies there
const ON_IT := {"TWR": {"mug": Color(0.090, 0.165, 0.235), "things": ["mug", "phone", "headset"]}, "GND": {"mug": Color(0.42, 0.11, 0.06), "things": ["mug", "phone"]},
	"DEL": {"mug": Color(0.62, 0.58, 0.48), "things": ["mug", "phone", "headset"]}, "APP": {"mug": Color(0.08, 0.20, 0.12), "things": ["mug", "phone", "headset"]}}

static var mats: TowerMaterials = null   ## shared by the four desks
static var _parts := {}                  ## group in the model -> [[material, mesh], ...]
static var _seen := -1.0

var id := ""
var circuit := ""

func setup(station: String) -> StationDesk:
	id = station; name = "Desk" + station; transform = P.at(P.DESKS[station]); return self

func _ready() -> void:
	if mats == null: mats = TowerMaterials.new()
	if _parts.is_empty():
		var g: Node = load(MODEL).instantiate()
		for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false): _parts.get_or_add(String(m.name).get_slice("__", 0), []).append([String(m.name).get_slice("__", 1), m.mesh])
		g.free()
	_piece("desk"); for t: String in ON_IT[id].things: _piece(t)
	var solid := StaticBody3D.new(); solid.collision_layer = 1; solid.collision_mask = 0; add_child(solid)
	for q: Array in P.BOXES:
		var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(q[0][0], q[0][1], q[0][2]); c.shape = b; c.transform = P.at(q[1]); solid.add_child(c)
	light(); set_process(true)

func _exit_tree() -> void:
	if get_tree() != null and get_tree().get_nodes_in_group("station_desk").is_empty(): mats = null; _parts.clear()

func _mat(n: String) -> Material:
	var key := "station_" + n + (id if n == "mug_blue" else "")
	if mats.inner.has(key): return mats.inner[key]
	if not BossDeskTop.LOOK.has(n): return mats.get_mat(n, false)
	var d: Array = BossDeskTop.LOOK[n]; var m: ShaderMaterial = mats.get_mat(d[0], false).duplicate(); m.set_shader_parameter("tint", ON_IT[id].mug if n == "mug_blue" else d[1])
	for k in d[2]: m.set_shader_parameter(k, d[2][k])
	mats.inner[key] = m; return m

func _piece(group: String) -> void:
	for q: Array in _parts.get(group, []):
		var m := MeshInstance3D.new(); m.mesh = q[1]; m.name = group + "_" + q[0]; m.material_override = _mat(q[0]); m.layers = 2; m.visibility_range_end = 900.0; add_child(m)
		if q[0] in QUIET: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func alive() -> bool: return Game.building == null or Game.building.live("desk_" + id.to_lower())

## The light of the room on the wood and metal, and the two lines of light in the desk itself.
func light() -> void:
	var from: ShaderMaterial = null; var t: Object = Game.tower
	if is_instance_valid(t) and "mats" in t and t.mats != null: from = t.mats.inner.get("oak_dark", t.mats.inner.get("oak"))
	var day := Vector3(0.62, 0.68, 0.76); var room := Vector3(0.30, 0.27, 0.22); var fl := 0.0; var on := 0.55 if alive() else 0.0
	if from != null:                                       # null: the tower has not lit its room yet
		var s: Variant = from.get_shader_parameter("sky_l"); var r: Variant = from.get_shader_parameter("room_l"); var f: Variant = from.get_shader_parameter("flash")
		if s != null: day = s
		if r != null: room = r
		if f != null: fl = float(f)
	mats.set_in("sky_l", day); mats.set_in("room_l", room); mats.set_in("room_l2", room); mats.set_in("flash", fl); mats.set_in("lamp_l", WARM * (0.10 + 0.70 * on * on) if on > 0.0 else Vector3.ZERO); mats.lit_like(from)
	_mat("opal").set_shader_parameter("glow", WARM * 2.6 * on * on)

func _process(_d: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if absf(now - _seen) < 0.2: return                    # one of the four does it for all
	_seen = now; light()
