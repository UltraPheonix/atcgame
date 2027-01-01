extends Node3D
## The guidebook as a thing: a blue ring binder that lies on a desk. "Read the guidebook" lifts it in front of the eyes and opens guide_view.gd;
## E or Escape puts it back. The game goes on while you read.
##   const Binder := preload("res://guide/binder.gd")
##   Binder.place_all(Game.tower)                    one at every place in SPOTS
##   Binder.new() then .start = "c_machines"         the page it opens at the first time; origin = middle of its underside, spine to the left
##   binder.read(player), binder.shut(), binder.is_open()

const View := preload("res://guide/guide_view.gd")
const Book := preload("res://guide/book.gd")
const SIZE := Vector3(0.262, 0.046, 0.318)
## where binders lie, in tower metres: [position, turn in degrees, first page]
const SPOTS := {
	"tower": [Vector3(4.397, 50.681, -4.467), 45.0, "c_stations"],         ## on the ledge of the desk beside the Tower console, spine to the room
	"radar": [Vector3(0.700, 46.3965, 0.017), 166.0, "c_stations"],          ## planning table behind the Approach chair, on the corner near it
	"equipment": [Vector3(3.375, 46.412, 5.785), -135.0, "c_machines"],       ## workbench, left of the logbook
}
const FLY := 0.32

static var all := {}

var start := "c_start"
var _body := Node3D.new()
var _thing: Interactable
var _player: Node = null
var _cursor := false
var _k := 0.0                      ## 0 on the desk .. 1 in front of the eyes
var _want := 0.0
var _sheet: Sheet = null
var _met := false

## Everything on top of the picture while the book is open. It sits last in the tree, so it hears every key first.
class Sheet extends CanvasLayer:
	var view: Control
	var dark := ColorRect.new()
	var book: Node
	func _init(b: Node) -> void:
		book = b; layer = 15; dark.color = Color(0.02, 0.04, 0.06, 0.55); dark.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(dark)
		view = View.new(); view.own_keys = false; view.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(view); view.closed.connect(b.shut); fade(0.0)
	func fade(a: float) -> void:
		visible = a > 0.01; dark.modulate.a = a; view.modulate.a = a
	func _input(e: InputEvent) -> void:
		if not (e is InputEventKey): return
		if e.pressed and not view.key(e) and e.keycode == KEY_E and not e.echo: book.shut()
		get_viewport().set_input_as_handled()

static func place_all(tower: Node3D) -> void:
	for id in SPOTS:
		var b: Node3D = new(); var s: Array = SPOTS[id]; b.name = "Guidebook_" + id; b.start = s[2]; b.position = s[0]; b.rotation_degrees.y = s[1]; tower.add_child(b); all[id] = b; if tower.has_method("belongs"): tower.belongs(b)

func _ready() -> void:
	add_child(_body); _build(); _thing = Interactable.new("Read the guidebook"); var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = SIZE + Vector3(0.02, 0.03, 0.02); cs.shape = b; cs.position.y = SIZE.y * 0.5
	_thing.add_child(cs); add_child(_thing); _thing.used.connect(read); set_process(false); TowerShade.join(_body, [], "guidebook").layers = 2      # in the rooms: the cameras out of doors need not draw it

func is_open() -> bool: return _want > 0.0

# ------------------------------------------------------------------ the object
func _build() -> void:
	var t := SIZE.y; var w := SIZE.x; var d := SIZE.z
	_box(Vector3(w, 0.0035, d), Vector3(0, 0.00175, 0), "marker_blue"); _box(Vector3(w, 0.0035, d), Vector3(0, t - 0.00175, 0), "marker_blue"); _box(Vector3(0.0035, t, d), Vector3(-w * 0.5 + 0.00175, t * 0.5, 0), "marker_blue")
	_box(Vector3(w - 0.026, t - 0.014, d - 0.018), Vector3(0.002, t * 0.5, 0), "print_white")
	var tabs := ["strip_blue", "book_green", "strip_amber", "ball_blue", "red", "strip_blue", "book_green"]
	for i in tabs.size(): _box(Vector3(0.012, 0.0012, 0.032), Vector3(w * 0.5 - 0.009, t * (0.74 - i * 0.075), -d * 0.5 + 0.034 + i * 0.041), tabs[i])
	_box(Vector3(0.0022, 0.0012, d * 0.86), Vector3(-w * 0.5 + 0.022, t + 0.0002, 0), "plastic_black")       # the crease of the cover
	_box(Vector3(0.150, 0.0008, 0.088), Vector3(0.010, t + 0.0003, -0.050), "print_white"); _box(Vector3(0.0008, 0.030, 0.190), Vector3(-w * 0.5 - 0.0003, t * 0.5, -0.02), "print_white")
	var up := Basis(Vector3.RIGHT, -PI * 0.5); var left := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
	_text("TOWER", 0.026, Transform3D(up, Vector3(0.010, t + 0.0009, -0.068)), "marker_blue"); _text("GUIDEBOOK", 0.0195, Transform3D(up, Vector3(0.010, t + 0.0009, -0.036)), "marker_blue")
	_text("Halden Bay International", 0.0105, Transform3D(up, Vector3(0.010, t + 0.0003, 0.110)), "print_white"); _text("TOWER GUIDEBOOK", 0.0155, Transform3D(left, Vector3(-w * 0.5 - 0.0009, t * 0.5, -0.02)), "marker_blue")

func _mat(n: String) -> Material:
	var m: Variant = Game.tower.get("mats") if Game.tower != null and is_instance_valid(Game.tower) else null
	if m != null: return m.get_mat(n, false)
	var s := StandardMaterial3D.new(); s.albedo_color = {"marker_blue": Color(0.13, 0.28, 0.5), "print_white": Color(0.93, 0.92, 0.9), "red": Color(0.74, 0.09, 0.07), "strip_amber": Color(0.86, 0.66, 0.22), "book_green": Color(0.27, 0.42, 0.33)}.get(n, Color(0.28, 0.48, 0.7)); return s

func _add(m: Mesh, t: Transform3D, mat: String) -> void:
	var i := MeshInstance3D.new(); i.mesh = m; i.transform = t; i.material_override = _mat(mat); _body.add_child(i)
	if Game.tower != null and is_instance_valid(Game.tower) and Game.tower.has_method("light_at"): i.set_instance_shader_parameter("level", Game.tower.light_at(position))
func _box(s: Vector3, p: Vector3, mat: String) -> void: var m := BoxMesh.new(); m.size = s; _add(m, Transform3D(Basis(), p), mat)
func _text(s: String, h: float, t: Transform3D, mat: String) -> void:
	var m := TextMesh.new(); m.text = s; m.font = UiKit.font(true); m.font_size = 32; m.pixel_size = h / 32.0; m.depth = 0.0004; m.curve_step = 2.0; _add(m, t, mat)

# ------------------------------------------------------------------ reading
func read(player: Node) -> void:
	if is_open() or _sheet != null or player == null: return
	_player = player; _want = 1.0; _cursor = player.cursor_mode; _thing.enabled = false
	player.set_physics_process(false); player.set_process_input(false); player.set_process_unhandled_input(false); player.set_cursor_mode(true)
	_sheet = Sheet.new(self); get_tree().root.add_child(_sheet)
	var bad := Book.now(); _sheet.view.open("now" if not bad.is_empty() and bad[0].level == 0 else start if not _met else ""); _met = true
	Bus.ui_sound.emit("page"); set_process(true)

func shut() -> void:
	if _want == 0.0: return
	_want = 0.0; Bus.ui_sound.emit("page")

func _done() -> void:
	set_process(false); _body.transform = Transform3D.IDENTITY; _thing.enabled = true; _k = 0.0; _want = 0.0
	if _sheet != null: _sheet.queue_free(); _sheet = null
	if _player != null and is_instance_valid(_player): _player.set_physics_process(true); _player.set_process_input(true); _player.set_process_unhandled_input(true); _player.set_cursor_mode(_cursor)
	_player = null

func _exit_tree() -> void:
	if _sheet != null: _done()

func _process(d: float) -> void:
	if _player == null or not is_instance_valid(_player) or Game.state != Game.State.SHIFT: _done(); return
	_k = move_toward(_k, _want, d / FLY); if _k == 0.0 and _want == 0.0: _done(); return
	var cam: Node3D = _player.camera; var k := smoothstep(0.0, 1.0, _k)
	var held := cam.global_transform * Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - 0.15), Vector3(0, -0.02, -0.42)); _body.global_transform = global_transform.interpolate_with(held, k); _sheet.fade(clampf((_k - 0.55) / 0.45, 0.0, 1.0))
