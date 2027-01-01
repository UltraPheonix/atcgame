class_name SmallRoom
extends Node3D
## The small tower: a square room with windows all round, and in it the one desk from which everything is done. It answers the player (tower/player.gd) like the big tower does.
## Metres of the room: x east, z south, the floor at Airport.CAB_FLOOR_Y, so that whoever asks for heights gets those he knows.

const FLOOR := 12.0                      ## above the ground, as built by tools/make_small.py
const TOP := 0.74                        ## the top of the desk above the floor
const UP := Airport.CAB_FLOOR_Y - FLOOR
const DIR := "res://assets/small/"
## name in the model -> [photo or "", colour, roughness, metal, grain the other way, relief]
const MATS := {"boards": ["oak", "c9a27a", .55, 0., 1, .5], "oak": ["oak", "d8b184", .42, 0., 0, .6], "sill": ["oak", "d8b184", .38, 0., 0, .6], "gap": ["", "3a2a1c", .9, 0., 0, 0.], "skirt": ["oak", "8a684a", .5, 0., 0, .5], "lino": ["", "7d8a74", .34, 0., 0, 0.], "ceiling": ["", "e9e6da", .92, 0., 0, 0.],
	"frame": ["coated", "e4e3dc", .45, 0., 0, .5], "steel": ["", "9a9fa2", .36, .85, 0, 0.], "dark": ["", "35383a", .5, .2, 0, 0.], "black": ["", "191a1b", .48, 0., 0, 0.], "beige": ["", "cfc5a8", .55, 0., 0, 0.], "keys": ["", "dcd5bf", .6, 0., 0, 0.], "laptop": ["", "3b3d40", .5, .1, 0, 0.], "laptop_keys": ["", "202123", .62, 0., 0, 0.],
	"grey": ["", "7f8580", .5, .1, 0, 0.], "radiator": ["", "e6e2d4", .4, 0., 0, 0.], "blind": ["tweed", "d9cda6", .95, 0., 0, .8], "fabric": ["wool", "4f7558", .97, 0., 0, 1.], "rug": ["loop", "7a3b30", 1., 0., 0, 1.], "rug2": ["loop", "97523f", 1., 0., 0, 1.], "red": ["", "b3261c", .32, 0., 0, 0.], "mug": ["", "efece2", .3, 0., 0, 0.],
	"paper": ["", "f1eee2", .9, 0., 0, 0.], "pencil": ["", "d9a520", .5, 0., 0, 0.], "book_a": ["", "35506b", .7, 0., 0, 0.], "book_b": ["", "6d2f2a", .7, 0., 0, 0.], "book_c": ["", "2f4a38", .7, 0., 0, 0.], "enamel": ["", "35553f", .3, 0., 0, 0.], "enamel_in": ["", "efe9d6", .5, 0., 0, 0.], "tea": ["", "3a1f10", .12, 0., 0, 0.], "needle": ["", "b3261c", .5, 0., 0, 0.], "lens": ["", "b9c2c4", .1, .6, 0, 0.]}
const OUT := {"render": ["render", "e4e0d4", .9, 0., .33], "concrete": ["cast", "b9b5aa", .9, 0., .33], "band": ["", "2c5f8a", .5, 0., 1.], "frame": ["coated", "e9e7e0", .45, 0., 1.], "steel": ["galva", "a9adaf", .45, .6, 1.], "dark": ["", "33363a", .5, .3, 1.], "roof": ["felt_roof", "6a6c6c", .95, 0., .5], "pane": ["", "1b2529", .06, .3, 1.], "tiles": ["", "8c4a35", .85, 0., 1.], "brick": ["", "7d4536", .9, 0., 1.],
	"galva": ["zinc", "a7adb0", .5, .5, .5], "mug": ["", "f2f1ea", .5, 0., 1.], "sign": ["", "d9a91c", .6, 0., 1.], "tar": ["tar", "55565a", .92, 0., .22], "tar_old": ["tar_old", "6c6b67", .95, 0., .22], "apron": ["apron", "918f88", .9, 0., .2], "gravel": ["gravel", "a19b8c", .95, 0., .4], "white": ["", "d9d7cc", .8, 0., 1.], "yellow": ["", "d8a520", .8, 0., 1.], "joint": ["", "4c4b47", .95, 0., 1.]}
const LAMPS := ["Runway", "Taxiway", "Apron", "Beacon"]

var panels := {}
var panel_seat := {"small_tower": &"ONE", "small_laptop": &"ONE"}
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
var node := {}                           ## the parts of the room that move
var _model: Node3D
var _pilot: Array[StandardMaterial3D] = []
var _dir := 250.0
var _kt := 0.0
var _lamp: OmniLight3D
var _beacon: StandardMaterial3D
static var _made := {}

static func seat() -> Transform3D: return Transform3D(Basis.looking_at(Vector3(0.05, -0.30, -1.0)), Vector3(-0.08, Airport.CAB_FLOOR_Y + 1.24, -1.52))
func seat_transform(_pos: StringName, seated := false) -> Transform3D: return global_transform * (seat() if seated else Transform3D(Basis.looking_at(Vector3(0.05, -0.22, -1.0)), Vector3(-0.1, Airport.CAB_FLOOR_Y + 1.68, -0.55)))
func window_transform(pos: StringName) -> Transform3D: return seat_transform(pos, true)
func spawn_transform() -> Transform3D: return global_transform * Transform3D(Basis.looking_at(Vector3(0.12, -0.16, -1.0)), Vector3(-0.35, Airport.CAB_FLOOR_Y + 1.68, 1.9))
func zone_of(p: Vector3) -> StringName: var l := to_local(p); return &"cab" if maxf(absf(l.x), absf(l.z)) < 3.3 and l.y > Airport.CAB_FLOOR_Y - 0.5 and l.y < Airport.CAB_FLOOR_Y + 2.9 else &"outside"
func closed_room(_z: StringName) -> bool: return false
func belongs(_n: Node3D, _room := "") -> void: pass
func sound(n: String, at: Vector3) -> void: Audio.play_at(n, at)
func draw_gun_cable() -> void: pass

func _init() -> void: name = "SmallRoom"

static func inside(n: String, mapped: bool) -> Material:
	var key := "in %s %s" % [n, mapped]; if _made.has(key): return _made[key]
	var d: Array = MATS.get(n, ["", "808080", .6, 0., 0, 0.]); var m := ShaderMaterial.new(); m.shader = load("res://small/inside.gdshader"); m.set_shader_parameter("tint", Color(d[1])); m.set_shader_parameter("rough", d[2]); m.set_shader_parameter("metal", d[3]); m.set_shader_parameter("turn", float(d[4])); m.set_shader_parameter("deep", d[5]); m.set_shader_parameter("mapped", 1.0 if mapped else 0.0)
	m.set_shader_parameter("noise", load("res://assets/airfield/noise.png")); m.set_shader_parameter("sky_map", load(DIR + "room_sky.png"))
	if d[0] != "": m.set_shader_parameter("blank", 0.0); m.set_shader_parameter("pic", load("res://assets/photo/%s_a.webp" % d[0])); m.set_shader_parameter("relief", load("res://assets/photo/%s_n.webp" % d[0])); var q: Vector2 = Vector2.ONE / float(Photo.SIZE.get(d[0], 1.0)); m.set_shader_parameter("per", q)
	_made[key] = m; return m
static func picture(n: String) -> Material:
	var key := "pic " + n; if _made.has(key): return _made[key]
	var m := StandardMaterial3D.new(); m.albedo_texture = load(DIR + n + ".png"); m.roughness = 0.55; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; m.ao_enabled = true; m.ao_light_affect = 0.0; _made[key] = m; return m
static func outside(n: String) -> Material:
	var key := "out " + n; if _made.has(key): return _made[key]
	var d: Array = OUT.get(n, ["", "808080", .8, 0., 1.]); var m := StandardMaterial3D.new(); m.albedo_color = Color(d[1]); m.roughness = d[2]; m.metallic = d[3]; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if d[0] != "": m.albedo_texture = load("res://assets/photo/%s_a.webp" % d[0]); if d[0] in ["tar", "tar_old", "apron", "gravel", "cast", "zinc", "felt_roof"]: var l := Color(d[1]).srgb_to_linear() * 4.6; m.albedo_color = Color(l.r, l.g, l.b).linear_to_srgb()      # grey pictures, 0.216 on average
	if d[0] != "": var q := 1.0 / float(Photo.SIZE.get(d[0], 1.0)); m.uv1_scale = Vector3(q, q, q); if ResourceLoader.exists("res://assets/photo/%s_n.webp" % d[0]): m.normal_enabled = true; m.normal_texture = load("res://assets/photo/%s_n.webp" % d[0])
	_made[key] = m; return m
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
		if n == "pilot": return _pilot[int(String(g.name).right(1))]
		if n in ["led", "led_amber"]: return glow(Color("5fd06a") if n == "led" else Color("f0a030"), 2.5)
		if n.begins_with("face_") or n.begins_with("label_"): return picture(n)
		return inside(n, g.name == "room"))
	for g: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false): node[String(g.name)] = g; g.layers = 2; g.set_meta("home", g.transform)
	_solid(out, r); _screens(); _things(); _light_up(); return self

# ------------------------------------------------------------------ floors and walls for the feet
func _block(c: Vector3, s: Vector3, layer := 1) -> void: var b := StaticBody3D.new(); b.collision_layer = layer; b.collision_mask = 0; var q := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = s; q.shape = x; b.add_child(q); b.position = c; add_child(b)
func _solid(_out: Node3D, _r: Node3D) -> void:
	var f := Airport.CAB_FLOOR_Y; _block(Vector3(0, f - 0.15, 0), Vector3(8.8, 0.3, 8.8)); _block(Vector3(0, f + 2.9, 0), Vector3(8.6, 0.2, 8.6))
	for k in 3: var a := [Vector3(0, f + 1.4, -3.28), Vector3(-3.28, f + 1.4, 0), Vector3(3.28, f + 1.4, 0)][k] as Vector3; _block(a, Vector3(6.6, 2.8, 0.16) if k == 0 else Vector3(0.16, 2.8, 6.6))
	for s: float in [-1.0, 1.0]: _block(Vector3(s * 1.87, f + 1.4, 3.28), Vector3(2.76, 2.8, 0.16)); _block(Vector3(s * 4.34, f + 0.6, 0), Vector3(0.1, 1.2, 8.8)); _block(Vector3(0, f + 0.6, s * 4.34), Vector3(8.8, 1.2, 0.1)); _block(Vector3(s * 2.03, f + 0.5, 3.03), Vector3(1.14, 1.0, 0.34))
	_block(Vector3(0, f + 0.37, -2.70), Vector3(5.4, 0.76, 0.78)); _block(Vector3(2.85, f + 0.42, -0.5), Vector3(0.58, 0.9, 1.5)); _block(Vector3(-3.05, f + 0.4, -0.15), Vector3(0.2, 0.7, 0.85))

# ------------------------------------------------------------------ the live pictures
## at: place on the desk (east, north of the middle of the room), turned by rz like in the model; p: in the metres of that thing (right, back, up)
static func on_desk(x: float, y: float, rz: float, p: Vector3) -> Vector3: var q := Vector2(p.x, p.y).rotated(rz); return Vector3(x + q.x, Airport.CAB_FLOOR_Y + TOP + p.z, -(y + q.y))
func _screens() -> void:
	var t := PanelScreen.new().setup("small_tower"); t.transform = Transform3D(Basis(Vector3.UP, -0.16), on_desk(0.42, 2.70, -0.16, Vector3(0, -0.062, 0.27))); add_child(t); panels["small_tower"] = t; t.set_spec({"kind": "tube", "age": 0.35, "hz_idle": 4.0, "hz_max": 20.0})
	var l := PanelScreen.new().setup("small_laptop"); var h := Basis(Vector3.UP, 0.22) * Basis(Vector3.RIGHT, -deg_to_rad(17.0)); var foot := on_desk(-0.62, 2.62, 0.22, Vector3(0, 0.13, 0.04)); l.transform = Transform3D(h, foot + h * Vector3(0, 0.124, 0.0005)); add_child(l); panels["small_laptop"] = l; l.set_spec({"kind": "old", "age": 0.4, "hz_idle": 3.0, "hz_max": 20.0})
	var d := PanelScreen.new().setup("small_radio"); d.transform = Transform3D(Basis(Vector3.UP, -0.3), on_desk(1.0, 2.56, -0.3, Vector3(0, -0.0142, 0.135))); add_child(d); d.set_spec({"kind": "old", "age": 0.2, "hz_idle": 4.0, "brightness": 0.55})
	for q: PanelScreen in [t, l, d]: if "st" in q.content: q.content.st = station
	# paper is not a screen: the picture of the strips lies on the board and is lit by the room
	var v := SubViewport.new(); v.size = Vector2i(1280, 960); v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(v); var s := SmallStrips.new(); s.st = station; s.size = Vector2(v.size); v.add_child(s); parts.strips = v
	var g := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(0.34, 0.255); g.mesh = qm; var m := StandardMaterial3D.new(); m.albedo_texture = v.get_texture(); m.roughness = 0.9; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; g.material_override = m; g.layers = 2
	g.transform = Transform3D(Basis(Vector3.UP, 0.03) * Basis(Vector3.RIGHT, 0.22 - PI / 2.0), on_desk(-0.1, 2.56, 0.03, Vector3(0, -0.0027, 0.0412))); add_child(g)

# ------------------------------------------------------------------ what one can touch
func _touch(n: String, s: Vector3, prompt: String, f: Callable, off := Vector3.ZERO) -> Interactable:
	var i := Interactable.new(prompt); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = s; c.shape = b; i.add_child(c); add_child(i); var g: Node3D = node[n]; i.position = Vector3(0, UP, 0) + g.position + off; i.used.connect(f); return i
func _things() -> void:
	binoculars = node.binoculars; light_gun = node.light_gun; gun_reel = global_position + Vector3(-1.05, Airport.CAB_FLOOR_Y + 2.7, -2.35); parts.mug = node.mug; parts.handset = node.handset; parts.handset.set_meta("home", Transform3D(Basis(), Vector3(0, UP, 0)) * node.handset.transform)
	_touch("binoculars", Vector3(0.16, 0.12, 0.2), "Take the binoculars", func(p: Node) -> void: p.set_binoculars(true)); _touch("light_gun", Vector3(0.2, 0.3, 0.34), "Take the signal lamp", func(p: Node) -> void: p.take_light_gun(), Vector3(0, -0.08, 0))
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
	night = Game.world.night; _lamp.light_energy = lerpf(0.0, 0.5, smoothstep(0.25, 0.8, night)); _beacon.emission_energy_multiplier = (0.5 + 5.0 * night) if on[3] else 0.05
	var w: Dictionary = station.field.wx; _dir = lerpf(_dir, _dir + angle_difference(deg_to_rad(_dir), deg_to_rad(w.dir)) * 57.2958, 1.0 - exp(-d * 0.8)); _kt = lerpf(_kt, w.kt + sin(Time.get_ticks_msec() * 0.0011) * 0.7, 1.0 - exp(-d * 1.2)); var n := Basis(Vector3.UP, 0.3) * Vector3(0, 0, 1)
	node.needle_dir.basis = Basis(n, -deg_to_rad(_dir)); node.needle_kt.basis = Basis(n, -deg_to_rad(-135.0 + clampf(_kt, 0.0, 41.0) * 270.0 / 40.0))
