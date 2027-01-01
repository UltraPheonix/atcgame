class_name SmallRoom
extends Node3D
## The small tower: a square room with windows all round, and in it the one desk from which everything is done. It answers the player (tower/player.gd) like the big tower does.
## Metres of the room: x east, z south, the floor at Airport.CAB_FLOOR_Y, so that whoever asks for heights gets those he knows.

const FLOOR := 12.0                      ## above the ground, as built by tools/make_small.py
const TOP := 0.74                        ## the top of the desk above the floor
const UP := Airport.CAB_FLOOR_Y - FLOOR
const DIR := "res://assets/small/"
## name in the model -> [photo or "", colour, roughness, metal, grain the other way, relief]
const MATS := {"boards": ["oak", "c9a27a", .55, 0., 1, .5], "oak": ["oak", "d8b184", .42, 0., 0, .6], "sill": ["oak", "d8b184", .38, 0., 0, .6], "gap": ["", "3a2a1c", .9, 0., 0, 0.], "skirt": ["oak", "8a684a", .5, 0., 0, .5], "lino": ["cast", "8a9480", .36, 0., 0, .12], "ceiling": ["", "e9e6da", .92, 0., 0, 0.],
	"frame": ["coated", "e4e3dc", .45, 0., 0, .5], "steel": ["", "9a9fa2", .36, .85, 0, 0.], "dark": ["", "35383a", .5, .2, 0, 0.], "black": ["", "191a1b", .48, 0., 0, 0.], "beige": ["", "cfc5a8", .55, 0., 0, 0.], "keys": ["", "dcd5bf", .6, 0., 0, 0.], "laptop": ["", "3b3d40", .5, .1, 0, 0.], "laptop_keys": ["", "202123", .62, 0., 0, 0.],
	"grey": ["", "7f8580", .5, .1, 0, 0.], "radiator": ["", "e6e2d4", .4, 0., 0, 0.], "blind": ["tweed", "d9cda6", .95, 0., 0, .8], "fabric": ["wool", "4f7558", .97, 0., 0, 1.], "rug": ["loop", "7a3b30", 1., 0., 0, 1.], "rug2": ["loop", "97523f", 1., 0., 0, 1.], "red": ["", "b3261c", .32, 0., 0, 0.], "mug": ["", "efece2", .3, 0., 0, 0.],
	"paper": ["", "f1eee2", .9, 0., 0, 0.], "pencil": ["", "d9a520", .5, 0., 0, 0.], "book_a": ["", "35506b", .7, 0., 0, 0.], "book_b": ["", "6d2f2a", .7, 0., 0, 0.], "book_c": ["", "2f4a38", .7, 0., 0, 0.], "enamel": ["", "35553f", .3, 0., 0, 0.], "enamel_in": ["", "efe9d6", .5, 0., 0, 0.], "tea": ["", "3a1f10", .12, 0., 0, 0.], "needle": ["", "b3261c", .5, 0., 0, 0.], "lens": ["", "b9c2c4", .1, .6, 0, 0.],
	"sheet": ["tweed", "efeadd", .95, 0., 0, .35], "pillow": ["tweed", "d5dfe6", .95, 0., 0, .35], "blanket": ["wool", "2f4a63", .98, 0., 0, 1.], "plaid": ["wool", "9a4a34", .98, 0., 0, 1.2], "bulb": ["", "fff3d8", .3, 0., 0, 0.], "tumbler": ["", "cfdadd", .05, .1, 0, 0.], "safe": ["", "2e3a3c", .38, .25, 0, 0.], "banker": ["", "1f5a3c", .12, 0., 0, 0.], "brass": ["", "b08a45", .3, .9, 0, 0.], "envelope": ["", "c9a878", .85, 0., 0, 0.], "letter": ["", "dfe6ea", .85, 0., 0, 0.]}
## name -> [photo or "", colour, roughness, metal, how much the weather shows]
const OUT := {"render": ["render", "cfcabb", .9, 0., .6], "concrete": ["cast", "a7a398", .9, 0., .7], "band": ["", "2b5478", .5, 0., .3], "frame": ["coated", "dedcd4", .45, 0., .15], "steel": ["galva", "9ca1a4", .45, .6, .3], "dark": ["", "33363a", .5, .3, .2], "roof": ["felt_roof", "6a6c6c", .95, 0., .4], "pane": ["", "141c20", .05, 0., 0.], "tiles": ["", "84452f", .85, 0., .8], "brick": ["", "7d4536", .9, 0., .5],
	"galva": ["zinc", "a7adb0", .5, .5, .5], "mug": ["", "e6e4da", .5, 0., .2], "sign": ["", "d9a91c", .6, 0., .1], "white": ["", "c9c7bc", .8, 0., 0.], "yellow": ["", "cf9c1e", .8, 0., 0.], "wood": ["oak", "b08a62", .7, 0., .4], "club": ["zinc", "5d7a5c", .6, .15, .5], "red": ["", "a33a2c", .6, 0., .15]}
## name -> [kind in airfield/pavement.gdshader, the photo, where its own zero lies in the field (east, south): that is how the shader finds the middle of a road, the lanes of the apron and the ends of the runway]
const PAVED := {"rwy": [0, "tar_dark", 0.0, 0.0], "taxi": [1, "tar", 0.0, 250.0], "link_a": [1, "tar", -157.0, 900.0], "link_b": [1, "tar", 799.0, 900.0], "gate": [1, "tar", 72.0, 900.0], "apron": [2, "apron", 0.0, 220.0], "shoulder": [3, "tar_old", 0.0, 0.0], "road": [4, "tar", 0.0, 0.0], "paving": [5, "apron", 0.0, 0.0]}
const WORN := {"ceiling": 0.05, "frame": 0.06, "steel": 0.08, "laptop": 0.05, "beige": 0.10, "paper": 0.05, "mug": 0.05, "red": 0.08, "lino": 0.16, "sheet": 0.05, "pillow": 0.05, "blanket": 0.1, "plaid": 0.1, "envelope": 0.06, "letter": 0.05, "safe": 0.12}
const LAMPS := ["Runway", "Taxiway", "Apron", "Beacon"]

var panels := {}
var panel_seat := {"small_tower": &"TWR", "small_laptop": &"TWR"}
var extra_seats := {}
var parts := {}
var binoculars: Node3D
var light_gun: Node3D
var gun_reel := Vector3.ZERO
var door_open := true
var night := 0.0
var station: SmallStation
var on := [false, false, false, false]   ## the four lamp switches
signal switched(i: int, on: bool)
## The signal lamp asks its tower to light up its lens (tower/light_gun.gd).
class Glow extends RefCounted:
	var lens: StandardMaterial3D
	func set_glow(_n: String, v: Vector3) -> void: lens.emission = Color(v.x, v.y, v.z); lens.emission_enabled = v != Vector3.ZERO
var mats := Glow.new()
var node := {}                           ## the parts of the room that move
var _model: Node3D
var _pilot: Array[StandardMaterial3D] = []
var _dir := 250.0
var _kt := 0.0
var _lamp: OmniLight3D
var _beacon: StandardMaterial3D
var _cord: MeshInstance3D
var _home_of_mug: Node
var chair: TowerChair
const HOOK := Vector3(-1.05, Airport.CAB_FLOOR_Y + 2.74, -2.35)
static var _made := {}

static func seat() -> Transform3D: return Transform3D(Basis.looking_at(Vector3(0.05, -0.30, -1.0)), Vector3(-0.08, Airport.CAB_FLOOR_Y + 1.24, -1.52))
func seat_transform(_pos: StringName, seated := false) -> Transform3D: return global_transform * (seat() if seated else Transform3D(Basis.looking_at(Vector3(0.05, -0.22, -1.0)), Vector3(-0.1, Airport.CAB_FLOOR_Y + 1.68, -0.55)))
func window_transform(pos: StringName) -> Transform3D: return seat_transform(pos, true)
func spawn_transform() -> Transform3D: return global_transform * Transform3D(Basis.looking_at(Vector3(0.12, -0.16, -1.0)), Vector3(-0.35, Airport.CAB_FLOOR_Y + 1.68, 1.9))
func zone_of(p: Vector3) -> StringName: var l := to_local(p); return &"cab" if maxf(absf(l.x), absf(l.z)) < 3.3 and l.y > Airport.CAB_FLOOR_Y - 0.5 and l.y < Airport.CAB_FLOOR_Y + 2.9 else &"outside"
func closed_room(_z: StringName) -> bool: return false
func belongs(_n: Node3D, _room := "") -> void: pass
func sound(n: String, at: Vector3) -> void: Audio.play_at(n, at)
## The cord of the signal lamp: from the hook in the ceiling to wherever the lamp is, hanging a little when it has room.
func draw_gun_cable() -> void:
	if not is_inside_tree() or _cord == null: return
	gun_reel = to_global(HOOK); var a := HOOK; var b := to_local(light_gun.global_transform * Vector3(0, 0.055, 0)); var slack := maxf(0.0, 1.15 - a.distance_to(b)) * 0.35; var m := _cord.mesh as ImmediateMesh; m.clear_surfaces(); m.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 21:
		var k := i / 20.0; var p := a.lerp(b, k) + Vector3(0, -4.0 * slack * k * (1.0 - k), 0); for q in 2: m.surface_set_normal(Vector3(0, 0, 1)); m.surface_add_vertex(p + Vector3(0.003 if q == 0 else -0.003, 0, 0))
	m.surface_end()

func _init() -> void: name = "SmallRoom"

static func inside(n: String, mapped: bool) -> Material:
	var key := "in %s %s" % [n, mapped]; if _made.has(key): return _made[key]
	var d: Array = MATS.get(n, ["", "808080", .6, 0., 0, 0.]); var m := ShaderMaterial.new(); m.shader = load("res://small/inside.gdshader"); m.set_shader_parameter("tint", toned(d[0], Color(d[1]))); m.set_shader_parameter("worn", WORN.get(n, 0.22)); m.set_shader_parameter("rough", d[2]); m.set_shader_parameter("metal", d[3]); m.set_shader_parameter("turn", float(d[4])); m.set_shader_parameter("deep", d[5]); m.set_shader_parameter("mapped", 1.0 if mapped else 0.0)
	m.set_shader_parameter("noise", load("res://assets/airfield/noise.png")); m.set_shader_parameter("sky_map", load(DIR + "room_sky.png"))
	if d[0] != "": m.set_shader_parameter("blank", 0.0); m.set_shader_parameter("pic", load("res://assets/photo/%s_a.webp" % d[0])); m.set_shader_parameter("relief", load("res://assets/photo/%s_n.webp" % d[0])); var q: Vector2 = Vector2.ONE / float(Photo.SIZE.get(d[0], 1.0)); m.set_shader_parameter("per", q)
	_made[key] = m; return m
static func picture(n: String, mapped: bool) -> Material:
	var key := "pic %s %s" % [n, mapped]; if _made.has(key): return _made[key]
	var m := ShaderMaterial.new(); m.shader = load("res://small/inside.gdshader"); m.set_shader_parameter("pic", load(DIR + n + ".png")); m.set_shader_parameter("blank", 0.0); m.set_shader_parameter("deep", 0.0); m.set_shader_parameter("mapped", 1.0 if mapped else 0.0); m.set_shader_parameter("worn", 0.0); m.set_shader_parameter("sky_map", load(DIR + "room_sky.png")); _made[key] = m; return m
## The photographs of asphalt and concrete are grey, 0.216 on average; the others carry their own brightness.
static func toned(pic: String, c: Color) -> Color:
	if not pic in ["tar", "tar_old", "apron", "gravel", "cast", "zinc", "felt_roof"]: return c
	var l := c.srgb_to_linear() * 4.6; return Color(l.r, l.g, l.b).linear_to_srgb()
static func outside(n: String) -> Material:
	var key := "out " + n; if _made.has(key): return _made[key]
	var m := ShaderMaterial.new(); _made[key] = m
	if PAVED.has(n):
		var k: Array = PAVED[n]; m.shader = load("res://airfield/pavement.gdshader"); m.set_shader_parameter("kind", k[0]); m.set_shader_parameter("noise", load("res://assets/airfield/noise.png")); m.set_shader_parameter("origin", Vector2(SmallPlace.AT.x + k[2], SmallPlace.AT.z + k[3])); m.set_shader_parameter("rwy", Vector4(-SmallField.HALF, SmallField.HALF, 0, 0))
		Photo.lay(m, {"ph": k[1], "mid_": "stain" if k[0] == 2 else "tar_air"}); if k[0] == 2: m.set_shader_parameter("mid_s", 1.0 / 9.0)
		return m
	var d: Array = OUT.get(n, ["", "808080", .8, 0., 0.]); m.shader = load("res://small/outside.gdshader"); m.set_shader_parameter("noise", load("res://assets/airfield/noise.png")); m.set_shader_parameter("tint", toned(d[0], Color(d[1]))); m.set_shader_parameter("rough", d[2]); m.set_shader_parameter("metal", d[3]); m.set_shader_parameter("aged", d[4]); if n == "pane": _panes = m
	if d[0] != "": m.set_shader_parameter("blank", 0.0); m.set_shader_parameter("per", 1.0 / float(Photo.SIZE.get(d[0], 1.0))); m.set_shader_parameter("pic", load("res://assets/photo/%s_a.webp" % d[0])); if ResourceLoader.exists("res://assets/photo/%s_n.webp" % d[0]): m.set_shader_parameter("relief", load("res://assets/photo/%s_n.webp" % d[0]))
	return m
## Where the telephone rings.
func phone_at() -> Vector3: return (node.handset as Node3D).global_position
static var _panes: ShaderMaterial        ## the windows of hall and cafe: lit in the evening
static func glass() -> Material:
	if not _made.has("glass"): var m := ShaderMaterial.new(); m.shader = load("res://tower/glass.gdshader"); m.set_shader_parameter("dim", 0.04); _made["glass"] = m
	return _made["glass"]
static func glow(c: Color, e: float) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = c; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e; return m

## Gives every surface of a model its material by name. how: called with the name.
static func dress(root: Node, how: Callable) -> void:
	for g: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in g.mesh.get_surface_count(): var m := g.mesh.surface_get_material(i); g.set_surface_override_material(i, how.call(m.resource_name if m != null else "", g))

func build(s: SmallStation) -> SmallRoom:
	station = s; _model = Node3D.new(); _model.name = "Model"; _model.position.y = UP; add_child(_model); var out: Node3D = load(DIR + "tower.glb").instantiate(); _model.add_child(out)
	_beacon = glow(Color("fff0c8"), 0.2); dress(out, func(n: String, _g: Node) -> Material: return glass() if n == "glass" else _beacon if n == "beacon" else outside(n))
	var r: Node3D = load(DIR + "room.glb").instantiate(); _model.add_child(r); for i in 4: _pilot.append(glow(Color("ffb648"), 0.0))
	dress(r, func(n: String, g: Node) -> Material:
		if n == "glass": return glass()
		if n == "lens": mats.lens = glow(Color("9aa4a8"), 1.0); mats.lens.roughness = 0.1; mats.lens.emission_enabled = false; return mats.lens
		if n == "pilot": return _pilot[int(String(g.name).right(1))]
		if n in ["led", "led_amber"]: return glow(Color("5fd06a") if n == "led" else Color("f0a030"), 2.5)
		if n.begins_with("face_") or n.begins_with("label_"): return picture(n, g.name == "room")
		return inside(n, g.name == "room"))
	for g: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false): node[String(g.name)] = g; g.layers = 2; g.set_meta("home", g.transform)
	_solid(out, r); _screens(); _things(); _light_up(); return self

# ------------------------------------------------------------------ floors and walls for the feet
func _block(c: Vector3, s: Vector3, layer := 1) -> void: var b := StaticBody3D.new(); b.collision_layer = layer; b.collision_mask = 0; var q := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = s; q.shape = x; b.add_child(q); b.position = c; add_child(b)
func _solid(_out: Node3D, _r: Node3D) -> void:
	var f := Airport.CAB_FLOOR_Y; _block(Vector3(0, f - 0.15, 0), Vector3(8.8, 0.3, 8.8)); _block(Vector3(0, f + 2.9, 0), Vector3(8.6, 0.2, 8.6))
	for k in 3: var a := [Vector3(0, f + 1.4, -3.28), Vector3(-3.28, f + 1.4, 0), Vector3(3.28, f + 1.4, 0)][k] as Vector3; _block(a, Vector3(6.6, 2.8, 0.16) if k == 0 else Vector3(0.16, 2.8, 6.6))
	for s: float in [-1.0, 1.0]: _block(Vector3(s * 1.87, f + 1.4, 3.28), Vector3(2.76, 2.8, 0.16)); _block(Vector3(s * 4.34, f + 0.6, 0), Vector3(0.1, 1.2, 8.8)); _block(Vector3(0, f + 0.6, s * 4.34), Vector3(8.8, 1.2, 0.1)); _block(Vector3(-1.52 if s < 0.0 else 2.03, f + 0.5, 3.03), Vector3(1.14, 1.0, 0.34))
	for w: Array in [[Vector3(0, 0, -3.34), Vector3(6.9, 1.2, 0.22)], [Vector3(-3.34, 0, 0), Vector3(0.22, 1.2, 6.9)], [Vector3(3.34, 0, 0), Vector3(0.22, 1.2, 6.9)], [Vector3(-1.96, 0, 3.34), Vector3(2.98, 1.2, 0.22)], [Vector3(1.96, 0, 3.34), Vector3(2.98, 1.2, 0.22)]]:       # walls are thin sheets: without thick ones only for the shadow the sun crept in under them
		var g := MeshInstance3D.new(); var x := BoxMesh.new(); x.size = w[1]; g.mesh = x; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; g.position = w[0] + Vector3(0, f + 0.32, 0); add_child(g)
	_block(Vector3(0, f + 0.37, -2.70), Vector3(5.4, 0.76, 0.78)); _block(Vector3(2.85, f + 0.42, -0.5), Vector3(0.58, 0.9, 1.5)); _block(Vector3(-3.05, f + 0.4, -0.15), Vector3(0.2, 0.7, 0.85))
	_block(Vector3(-2.68, f + 0.3, 1.90), Vector3(0.92, 0.62, 2.0)); _block(Vector3(-2.93, f + 0.3, 0.60), Vector3(0.38, 0.62, 0.38))      # the bed and its table
	_block(Vector3(2.84, f + 0.4, 1.24), Vector3(0.62, 0.80, 1.52)); _block(Vector3(2.88, f + 0.45, 2.46), Vector3(0.54, 0.92, 0.64)); _block(Vector3(2.12, f + 0.25, 1.28), Vector3(0.40, 0.5, 0.40))      # the office corner: bureau, cabinet, chair

# ------------------------------------------------------------------ the live pictures
## at: place on the desk (east, north of the middle of the room), turned by rz like in the model; p: in the metres of that thing (right, back, up)
static func on_desk(x: float, y: float, rz: float, p: Vector3) -> Vector3: var q := Vector2(p.x, p.y).rotated(rz); return Vector3(x + q.x, Airport.CAB_FLOOR_Y + TOP + p.z, -(y + q.y))
func _screens() -> void:
	var t := PanelScreen.new().setup("small_tower"); t.transform = Transform3D(Basis(Vector3.UP, -0.16), on_desk(0.42, 2.70, -0.16, Vector3(0, -0.062, 0.27))); add_child(t); panels["small_tower"] = t; t.set_spec({"kind": "tube", "age": 0.35, "hz_idle": 4.0, "hz_max": 20.0})
	var l := PanelScreen.new().setup("small_laptop"); var h := Basis(Vector3.UP, 0.22) * Basis(Vector3.RIGHT, -deg_to_rad(17.0)); var foot := on_desk(-0.62, 2.62, 0.22, Vector3(0, 0.13, 0.04)); l.transform = Transform3D(h, foot + h * Vector3(0, 0.124, 0.0005)); add_child(l); panels["small_laptop"] = l; l.set_spec({"kind": "old", "age": 0.4, "hz_idle": 3.0, "hz_max": 20.0})
	var d := PanelScreen.new().setup("small_radio"); d.transform = Transform3D(Basis(Vector3.UP, -0.3), on_desk(1.0, 2.56, -0.3, Vector3(0, -0.0142, 0.135))); add_child(d); d.set_spec({"kind": "old", "age": 0.2, "hz_idle": 4.0, "brightness": 0.55})
	for q: PanelScreen in [t, l, d]: if "st" in q.content: q.content.st = station
	# paper is not a screen: every strip lies in a holder of its own, amber for those that come, blue for those that leave, and is lit by the room
	var v := SubViewport.new(); v.size = Vector2i(1280, 960); v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE; add_child(v); var s := SmallStrips.new(); s.st = station; s.size = Vector2(v.size); v.add_child(s); parts.strips = v; s.room = self
	var b := Basis(Vector3.UP, 0.03) * Basis(Vector3.RIGHT, 0.22); var m := ShaderMaterial.new(); m.shader = load("res://small/inside.gdshader"); m.set_shader_parameter("pic", v.get_texture()); m.set_shader_parameter("blank", 0.0); m.set_shader_parameter("deep", 0.0); m.set_shader_parameter("worn", 0.06); m.set_shader_parameter("rough", 0.9); m.set_shader_parameter("here", 0.28)
	for i in 8:
		var at := on_desk(-0.1, 2.56, 0.03, Vector3(0, 0, 0.0362)) + b * Vector3(0, 0, (i - 3.6) * 0.0318); var own := MeshInstance3D.new(); var x := BoxMesh.new(); x.size = Vector3(0.352, 0.007, 0.0296); own.mesh = x; own.layers = 2; own.transform = Transform3D(b, at + b * Vector3(0, 0.0035, 0)); add_child(own); parts["strip_%d" % i] = own
		var q := MeshInstance3D.new(); var a := []; a.resize(Mesh.ARRAY_MAX); var u0 := Vector2(20.0 / 640.0, (6.0 + 59.0 * i) / 480.0); var u1 := Vector2(632.0 / 640.0, (60.0 + 59.0 * i) / 480.0); var w := 0.158; var z := 0.0128; a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-w, 0, -z), Vector3(w, 0, -z), Vector3(w, 0, z), Vector3(-w, 0, z)]); a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([u0, Vector2(u1.x, u0.y), u1, Vector2(u0.x, u1.y)]); a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1]); a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3]); var k := ArrayMesh.new(); k.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); q.mesh = k; q.material_override = m; q.layers = 2; q.position.y = 0.0039; own.add_child(q)

## The account book in the office corner: two pages of paper that the day itself writes on (small/book.gd).
func _book() -> void:
	var v := SubViewport.new(); v.size = Vector2i(1344, 960); v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE; add_child(v); var b := SmallBook.new(); b.st = station; b.size = Vector2(v.size); v.add_child(b); parts.book = v
	var m := ShaderMaterial.new(); m.shader = load("res://small/inside.gdshader"); m.set_shader_parameter("pic", v.get_texture()); m.set_shader_parameter("blank", 0.0); m.set_shader_parameter("deep", 0.0); m.set_shader_parameter("worn", 0.05); m.set_shader_parameter("rough", 0.92); m.set_shader_parameter("here", 0.30)
	# each page is a sheet that rises out of the fold: x across both pages, 0.42 m; y from the top edge down, 0.30 m
	var a := []; a.resize(Mesh.ARRAY_MAX); var vs := PackedVector3Array(); var ns := PackedVector3Array(); var uv := PackedVector2Array(); var ta := PackedFloat32Array(); var ix := PackedInt32Array(); const N := 40
	var h := func(x: float) -> float: var k := clampf(absf(x) / 0.21, 0.0, 1.0); return 0.004 + 0.013 * sin(pow(k, 0.55) * PI * 0.62) * (1.0 - 0.45 * k)
	for i in N + 1:
		var x := -0.21 + 0.42 * i / N; var s: float = (h.call(x + 0.002) - h.call(x - 0.002)) / 0.004; var n := Vector3(-s, 1, 0).normalized()
		for q in 2: vs.append(Vector3(x, h.call(x), -0.15 + 0.30 * q)); ns.append(n); uv.append(Vector2(float(i) / N, q)); ta.append_array([n.y, -n.x, 0.0, 1.0])
		if i < N: var j := i * 2; ix.append_array([j, j + 2, j + 3, j, j + 3, j + 1])
	a[Mesh.ARRAY_VERTEX] = vs; a[Mesh.ARRAY_NORMAL] = ns; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TANGENT] = ta; a[Mesh.ARRAY_INDEX] = ix; var k := ArrayMesh.new(); k.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var g := MeshInstance3D.new(); g.mesh = k; g.material_override = m; g.layers = 2; g.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(2.84 - 0.09, Airport.CAB_FLOOR_Y + 0.749, 1.24 - 0.04)); add_child(g); node["pages"] = g

## kind: 0 nobody, 1 comes, 2 leaves. Called by the strips when they are written anew.
func holder(i: int, kind: int) -> void:
	var h: MeshInstance3D = parts["strip_%d" % i]; h.visible = kind > 0; if kind > 0: h.material_override = _holder_mat(kind)
func _holder_mat(kind: int) -> Material:
	var key := "holder %d" % kind
	if not _made.has(key): var m := ShaderMaterial.new(); m.shader = load("res://small/inside.gdshader"); m.set_shader_parameter("tint", Color("c98a1e") if kind == 1 else Color("23608f")); m.set_shader_parameter("rough", 0.4); m.set_shader_parameter("worn", 0.0); m.set_shader_parameter("here", 0.28); _made[key] = m
	return _made[key]

# ------------------------------------------------------------------ what one can touch
func _touch(n: String, s: Vector3, prompt: String, f: Callable, off := Vector3.ZERO) -> Interactable:
	var i := Interactable.new(prompt); i.set_meta("part", n); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = s; c.shape = b; i.add_child(c); add_child(i); var g: Node3D = node[n]; i.position = to_local(g.global_position) + off; i.used.connect(f); return i
func _things() -> void:
	binoculars = node.binoculars
	light_gun = Node3D.new(); light_gun.name = "SignalLamp"; add_child(light_gun); light_gun.transform = Transform3D(Basis(Vector3.UP, 0.5), Vector3(-1.05, Airport.CAB_FLOOR_Y + 1.9, -2.35)); node.light_gun.reparent(light_gun, true); light_gun.set_meta("home", light_gun.transform)      # it points along its own -z, as tower/light_gun.gd wants it
	_cord = MeshInstance3D.new(); _cord.mesh = ImmediateMesh.new(); var black := StandardMaterial3D.new(); black.albedo_color = Color("141414"); black.cull_mode = BaseMaterial3D.CULL_DISABLED; _cord.material_override = black; _cord.layers = 2; add_child(_cord); draw_gun_cable()
	chair = TowerChair.new(); add_child(chair); var seat_: Node3D = node.chair; seat_.get_parent().remove_child(seat_); seat_.transform = Transform3D(); var f := Airport.CAB_FLOOR_Y; chair.setup(self, &"TWR", seat_, Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.05, f, -1.15)), Transform3D(Basis(), Vector3(-0.08, f, -1.52)))
	node.stool.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.28), Vector3(2.12, f - UP, 1.28)); _book()
	parts.mug = node.mug; _home_of_mug = node.mug.get_parent(); node.handset.reparent(self, true); parts.handset = node.handset; parts.handset.set_meta("home", node.handset.transform)
	_touch("handset", Vector3(0.24, 0.16, 0.24), "Fire and rescue", func(p: Node) -> void: p.crash_phone()); _touch("mug", Vector3(0.12, 0.14, 0.12), "Drink your tea", func(p: Node) -> void: p.drink_coffee(), Vector3(0, 0.05, 0))
	_touch("binoculars", Vector3(0.16, 0.12, 0.2), "Take the binoculars", func(p: Node) -> void: p.set_binoculars(true)); _touch("light_gun", Vector3(0.2, 0.3, 0.34), "Take the signal lamp", func(p: Node) -> void: p.take_light_gun(), Vector3(0, -0.08, 0))
	var bed := Interactable.new("Sleep until tomorrow"); bed.set_meta("part", "bed"); var bc := CollisionShape3D.new(); var bb := BoxShape3D.new(); bb.size = Vector3(0.98, 0.50, 2.04); bc.shape = bb; bed.add_child(bc); bed.position = Vector3(-2.68, Airport.CAB_FLOOR_Y + 0.44, 1.90); add_child(bed); parts.bed = bed
	bed.used.connect(func(_p: Node) -> void: if Game.small != null: Game.small.lie_down())
	for i in 4: _touch("knob_%d" % i, Vector3(0.09, 0.09, 0.09), "%s lamps" % LAMPS[i] if i < 3 else "Beacon", func(_p: Node) -> void: switch(i, not on[i]))
	var w: MeshInstance3D = node.door; var g: MeshInstance3D = node.door_glass; var turn := Basis(Vector3.UP, deg_to_rad(-112.0)); w.basis = turn; g.basis = turn

func switch(i: int, k: bool) -> void:
	on[i] = k; _pilot[i].emission_energy_multiplier = 4.0 if k else 0.0; var g: Node3D = node["knob_%d" % i]; var n := Basis(Vector3.UP, -0.45) * Vector3(0, 0, 1); create_tween().tween_property(g, "basis", Basis(n, -1.3 if k else 0.0), 0.12); Audio.play_at("switch", g.global_position)
	if i == 0: station.field.lamps = k
	switched.emit(i, k)

func _light_up() -> void:
	_lamp = OmniLight3D.new(); _lamp.position = Vector3(0, Airport.CAB_FLOOR_Y + 2.33, -0.6); _lamp.light_color = Color(1.0, 0.80, 0.56); _lamp.omni_range = 5.5; _lamp.light_energy = 0.0; _lamp.shadow_enabled = true; _lamp.light_cull_mask = 3; add_child(_lamp)

func _process(d: float) -> void:
	if station == null or Game.world == null: return
	night = Game.world.night; if _panes != null: _panes.set_shader_parameter("lit", smoothstep(0.3, 0.85, night))
	_lamp.light_energy = lerpf(0.0, 0.95, smoothstep(0.25, 0.8, night)); _beacon.emission_energy_multiplier = (0.5 + 5.0 * night) if on[3] else 0.05
	if node.mug.get_parent() != _home_of_mug and Game.player != null and Game.player._mug_t < 0.0: node.mug.reparent(_home_of_mug); node.mug.transform = node.mug.get_meta("home"); node.mug.visible = true          # he has put it down again
	var tm := station.field.t / 3600.0; for c: Array in [["clock_h", 12.0], ["clock_m", 1.0]]: node[c[0]].basis = Basis(Vector3(-sin(0.95), 0.0, -cos(0.95)).normalized(), fmod(tm, c[1]) / c[1] * TAU)
	var w: Dictionary = station.field.wx; _dir = lerpf(_dir, _dir + angle_difference(deg_to_rad(_dir), deg_to_rad(w.dir)) * 57.2958, 1.0 - exp(-d * 0.8)); _kt = lerpf(_kt, w.kt + sin(Time.get_ticks_msec() * 0.0011) * 0.7, 1.0 - exp(-d * 1.2)); var n := Basis(Vector3.UP, 0.3) * Vector3(0, 0, 1)
	node.needle_dir.basis = Basis(n, -deg_to_rad(_dir)); node.needle_kt.basis = Basis(n, -deg_to_rad(-135.0 + clampf(_kt, 0.0, 41.0) * 270.0 / 40.0))
