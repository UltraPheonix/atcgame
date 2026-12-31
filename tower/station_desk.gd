class_name StationDesk
extends Node3D
## The curved desk of one station: walnut, black metal and one bent wall of glass, the smaller sister of the boss desk (boss/desk_top.gd). The model comes from
## tools/make_station_desk.py, the places from tower/station_places.gd; the screens themselves are made by tower/tower.gd like all others. tower/tower.gd builds one for every
## entry of StationPlaces.DESKS. All of them share their meshes and materials; what lies on the wood differs from desk to desk.

const P := preload("res://tower/station_places.gd")
const MODEL := "res://assets/tower/station_desk_two.glb"
const SHORT := preload("res://tower/station_places_short.gd")      ## and its model: the desks that still have five screens
const MODEL_SHORT := "res://assets/tower/station_desk.glb"
const WARM := Vector3(1.0, 0.80, 0.56)
const QUIET := ["shadow", "thread", "opal", "brass", "cable_tie", "steel"]
## colour of the mug, what lies there
const ON_IT := {"TWR": {"mug": Color(0.090, 0.165, 0.235), "things": ["mug", "phone", "headset"]}, "GND": {"mug": Color(0.42, 0.11, 0.06), "things": ["mug", "phone"]},
	"DEL": {"mug": Color(0.62, 0.58, 0.48), "things": ["mug", "phone", "headset"]}, "APP": {"mug": Color(0.08, 0.20, 0.12), "things": ["mug", "phone", "headset"]}}

static var mats: TowerMaterials = null   ## shared by the four desks
static var _parts := {}                  ## places -> {group in the model -> [[material, mesh], ...]}
static var _seen := -1.0

var id := ""
var at: Script = P                       ## where everything stands
var circuit := ""

static func all() -> Array: return P.DESKS.keys() + SHORT.DESKS.keys()
static func places(station: String) -> Script: return P if P.DESKS.has(station) else SHORT
func setup(station: String) -> StationDesk:
	id = station; at = places(id); name = "Desk" + station; transform = P.at(at.DESKS[station]); return self

func _ready() -> void:
	if mats == null: mats = TowerMaterials.new()
	if not _parts.has(at):
		var g: Node = load(MODEL if at == P else MODEL_SHORT).instantiate(); _parts[at] = {}
		for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false): _parts[at].get_or_add(String(m.name).get_slice("__", 0), []).append([String(m.name).get_slice("__", 1), m.mesh])
		g.free()
	_piece("desk"); for t: String in ON_IT[id].things: _piece(t)
	TowerShade.join(self, [], "station" + ("" if at == P else "short") + "".join(ON_IT[id].things))
	var solid := StaticBody3D.new(); solid.collision_layer = 1; solid.collision_mask = 0; add_child(solid)
	for q: Array in at.BOXES:
		var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(q[0][0], q[0][1], q[0][2]); c.shape = b; c.transform = P.at(q[1]); solid.add_child(c)
	_corners(); light(); set_process(true)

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
	for q: Array in _parts[at].get(group, []):
		var m := MeshInstance3D.new(); m.mesh = q[1]; m.name = group + "_" + q[0]; m.material_override = _mat(q[0]); m.layers = 2; m.visibility_range_end = 900.0; add_child(m)
		if q[0] in QUIET: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Between the faces: a clock with hands on the left, three lamps on the right that are seen out of the corner of an eye.
const CASE := 0.0415
var hands: Array[MeshInstance3D] = []    ## hour, minute, second
var lamps := {}                          ## north, south, call -> HwLamp
func _corners() -> void:
	var c := Node3D.new(); c.name = "Clock"; c.transform = P.at(at.CORNERS.L); add_child(c); var white := Color(0.86, 0.87, 0.85); var p := HwKit.Print.new()
	p.z = 0.0003; p.disc(Vector2.ZERO, CASE, Color(0.016, 0.018, 0.021)); p.z = 0.0005
	for i in 60: var d := Vector2.from_angle(TAU * i / 60.0); var five := i % 5 == 0; p.line(d * (CASE - 0.0020), d * (CASE - (0.0060 if five else 0.0042)), 0.0011 if five else 0.0005, white if five else white.darkened(0.45))
	for h in range(1, 13): p.text(str(h), Vector2.from_angle(PI * 0.5 - TAU * h / 12.0) * (CASE - 0.0112), 0.0056, white, 0.0, false)
	c.add_child(HwKit.show_mesh(p.commit(), HwKit.printing(), false))
	for q: Array in [[0.0195, 0.0024, white, 0.0010], [0.0310, 0.0016, white, 0.0014], [0.0335, 0.0007, Color(0.95, 0.42, 0.10), 0.0018]]:
		var m := HwKit.Print.new(); m.z = q[3]; m.line(Vector2(0, -0.0060), Vector2(0, q[0]), q[1], q[2]); m.disc(Vector2.ZERO, 0.0026 if q[1] > 0.001 else 0.0016, q[2])
		var n := HwKit.show_mesh(m.commit(), HwKit.printing(), false); n.sorting_offset = 0.01 * (hands.size() + 1); c.add_child(n); hands.append(n)
	c.set_meta("size", Vector2.ONE * CASE * 2.0); HwKit.set_level(c, HwKit.level_at(self))
	var r := Node3D.new(); r.name = "Lamps"; r.transform = P.at(at.CORNERS.R); add_child(r); var pairs := AirportField.PAIRS
	for q: Array in [["north", [pairs[0].replace("/", " "), "IN USE"], "red", 0.0455], ["south", [pairs[1].replace("/", " "), "IN USE"], "red", 0.0], ["call", ["SOMEBODY", "CALLS YOU"], "amber", -0.0455]]:
		var k: String = q[0]; var l := HwLamp.make("tile", {"lines": q[1], "w": 0.070, "h": 0.041, "color": q[2], "seed": 30 + lamps.size(), "dark": true, "tell": func() -> String: return _tell(k)}); l.name = k.capitalize(); l.position = Vector3(0, q[3], 0.0004)
		r.add_child(l); lamps[k] = l; l.bind(func() -> Variant: return lamp(k))

## Red: something is on this runway. Amber: you closed it, or somebody waits for an answer on your radio.
func lamp(k: String) -> Variant:
	if not alive(): return "off"
	if k == "call": return "amber blink" if callers() > 0 else "off"
	var pair: String = AirportField.PAIRS[0 if k == "north" else 1]; return "red" if AirportCommon.occupied(Game.field, pair) else ("amber" if PanelCommon.blocked.has(pair) or PanelCommon.closed_reason(pair) != "" else "off")
func callers() -> int: return Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.controller == StringName(id) and a.request != &"").size()
func _tell(k: String) -> String:
	if k == "call": var n := callers(); return "Nobody waits for your answer" if n == 0 else ("One plane waits for your answer" if n == 1 else "%d planes wait for your answer" % n)
	var pair: String = AirportField.PAIRS[0 if k == "north" else 1]; return "Runway %s: %s" % [pair.replace("/", " "), {"red": "something is on it", "amber": "closed"}.get(str(lamp(k)), "clear")]

func _hands() -> void:
	var s := floorf(fposmod(Sim.hour, 24.0) * 3600.0)
	for q: Array in [[0, 43200.0], [1, 3600.0], [2, 60.0]]: hands[q[0]].rotation.z = -TAU * fposmod(s, q[1]) / q[1]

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
	var now := Time.get_ticks_msec() * 0.001; if not hands.is_empty(): _hands()
	if absf(now - _seen) < 0.2: return                    # one of the four does it for all
	_seen = now; light()
