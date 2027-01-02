class_name TowerContacts
extends Node3D
## Soft dark patches where small things touch a desk, a shelf or the floor (assets/tower/contacts.json, made by tools/make_contacts.py), and under the chairs.
## The light of the rooms is baked without them, so cups and telephones looked pasted on. Only the level with the eye in it is shown.

const FLOOR := {"12": 50.0, "11": 45.5, "10": 41.2, "9": 36.9, "8": 32.6, "7": 28.3, "B": -36.0}
const THIN := 0.012                       ## m: how far a patch climbs up the thing itself
static var _tex: ImageTexture

var tower: Node3D
var level := ""
var _groups := {}
var _t := 0.0
var _chairs := 0

func _init(t: Node3D) -> void: tower = t; name = "Contacts"

func _process(d: float) -> void:
	_t -= d
	if _t > 0.0: return
	_t = 0.2; var cam := get_viewport().get_camera_3d(); if cam == null: return
	var y := tower.to_local(cam.global_position).y; var want := ""
	if Settings.quality() >= 1: for k: String in FLOOR: if y > FLOOR[k] + 0.3 and y < FLOOR[k] + 5.0: want = k; break
	if want != level: show_level(want)
	if tower.chairs.size() != _chairs:                                      # the lower floors bring theirs later
		_chairs = tower.chairs.size()
		for c: Node3D in tower.chairs.values(): if not c.has_node("Contact"): var o := patch(Vector3.ZERO, Vector2(0.78, 0.78), 0.0, 0.42); o.name = "Contact"; c.add_child(o)

func show_level(k: String) -> void:
	if _groups.has(level): _groups[level].visible = false
	level = k
	if k == "": return
	if not _groups.has(k):
		var g := Node3D.new(); g.name = "Contacts" + k; add_child(g); _groups[k] = g
		for q: Array in places().get(k, []): g.add_child(patch(Vector3(q[0], q[1], q[2]), Vector2(q[3], q[4]), -float(q[5]), q[6]))
	_groups[k].visible = true

static func places() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tower/contacts.json")); return v if v is Dictionary else {}

static func patch(at: Vector3, size: Vector2, turn: float, dark: float) -> Decal:
	var o := Decal.new(); o.layers = 3; o.texture_albedo = _soft(); o.size = Vector3(size.x, THIN * 2.0, size.y); o.transform = Transform3D(Basis(Vector3.UP, turn), at); o.modulate = Color(1, 1, 1, dark); o.cull_mask = 2
	o.upper_fade = 0.6; o.lower_fade = 0.05; o.distance_fade_enabled = true; o.distance_fade_begin = 7.0; o.distance_fade_length = 3.0; return o

## Dark in the middle, nothing at the edge, with round corners.
static func _soft() -> ImageTexture:
	if _tex != null: return _tex
	var im := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64: for x in 64:
		var p := (Vector2(x + 0.5, y + 0.5) / 32.0 - Vector2.ONE).abs(); var r := maxf(pow(pow(p.x, 3.2) + pow(p.y, 3.2), 1.0 / 3.2), 0.0); im.set_pixel(x, y, Color(0.0, 0.0, 0.0, 1.0 - smoothstep(0.42, 1.0, r)))
	im.generate_mipmaps(); _tex = ImageTexture.create_from_image(im); return _tex
