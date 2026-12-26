class_name RoomPart
extends Interactable
## A piece of the room that a hand can move: a door, a drawer, a cover, or something to take along (the torch, a spare server module).
## Where it sits and how far it goes comes from SystemPlaces.PARTS. Its meshes hang under `body`.

const HAND := {"torch": Vector3(0.235, -0.215, -0.40), "spare": Vector3(0.16, -0.30, -0.56)}

## Something that only the machine moves: a fan, the shaking engine.
class Still extends Node3D:
	var body := Node3D.new()
	var kind := "still"
	func _init() -> void: add_child(body)

var id := ""
var kind := ""
var d := {}
var room: SystemRoom
var body := Node3D.new()
var opened := false
var open_k := 0.0                    ## 0 shut .. 1 open
var taken := false                   ## in the player's hand
var spent := false                   ## a module that is in the rack now
var hides: Array[Node3D] = []        ## what one only sees while it is open
var beam: SpotLight3D
var _home := Transform3D.IDENTITY
var _back := 0.0
var _hand := Transform3D.IDENTITY
var _lens: StandardMaterial3D

func setup(id_: String, spec: Dictionary, r: SystemRoom) -> RoomPart:
	id = id_; d = spec; room = r; kind = d.kind; name = id; add_child(body); _home = SystemPlaces.xf(d.at) if not d.has("parent") else Transform3D(Basis.IDENTITY, Vector3(d.at[0], d.at[1], d.at[2]))
	if d.has("size"):
		var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(d.size[0], d.size[1], d.size[2]); cs.shape = bx; cs.position = Vector3(d.offset[0], d.offset[1], d.offset[2]); add_child(cs)
	else: enabled = false; collision_layer = 0
	if kind == "torch": _make_beam()
	return self

func _ready() -> void:
	for h in hides: h.visible = opened
	_layers(); _words(); set_process(false)

## The way it goes: a door turns round its hinge, a cover round its upper edge, a drawer slides.
func pose(k: float) -> void:
	open_k = k; var e := k * k * (3.0 - 2.0 * k)
	match kind:
		"door", "cover": transform = _home * Transform3D(Basis(Vector3.RIGHT if d.get("axis", "y") == "x" else Vector3.UP, deg_to_rad(d.open) * e), Vector3.ZERO)
		"drawer": transform = _home * Transform3D(Basis.IDENTITY, Vector3(0, 0, d.out * e))
		"lid": transform = _home * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(d.open) * e), Vector3.ZERO)
	for h in hides: h.visible = k > 0.0
	_layers()

func open(on := true) -> void:
	if opened == on or kind in ["torch", "spare"]: return
	opened = on; _back = float(d.get("back", 0.0)); set_process(true); _words()
	if d.has("key"): room.put(d.key, on)
	room.fx.part(self, on)
	if on and kind == "door" and d.get("solid", false): room._see()
	for p in room.parts.values(): if p is RoomPart and p.d.get("parent", "") == id: p.open(on)
	if not on and id.ends_with("_door"): for p in room.parts.values(): if p is RoomPart and p.d.get("behind", "") == id: p.open(false)

func use(player: Variant) -> void:
	if not enabled: return
	match kind:
		"torch", "spare":
			if taken: put_back()
			elif not spent and (kind == "torch" or room.state.carry == ""): take()
		"lid": pass
		_: open(not opened)
	used.emit(player)

func take() -> void:
	taken = true; var t := body.global_transform; body.reparent(room, false); body.global_transform = t; _hand = t; set_process(true); _words()
	if kind == "spare": room.put("carry", id)
	else: beam.visible = true; _lens.emission_energy_multiplier = 7.0; room.torch(true)
	room.fx.once("take" if kind == "spare" else "click", global_position)

func put_back() -> void:
	taken = false; body.reparent(self, false); body.transform = Transform3D.IDENTITY; _words()
	if kind == "spare":
		if room.state.carry == id: room.put("carry", "")
	else: beam.visible = false; _lens.emission_energy_multiplier = 0.0; room.torch(false)
	room.fx.once("take" if kind == "spare" else "click", global_position)

## The module goes into the rack.
func spend() -> void: put_back(); spent = true; body.visible = false; enabled = false; collision_layer = 0
func restore() -> void:
	if taken: put_back()
	spent = false; body.visible = true; enabled = true; collision_layer = 8; _words()

func _process(dt: float) -> void:
	if kind in ["torch", "spare"]:
		if not taken: set_process(false); return
		var cam := get_viewport().get_camera_3d(); if cam == null: return
		var turn := Basis.from_euler(Vector3(0.05, 0.06, 0.0)) if kind == "torch" else Basis.from_euler(Vector3(0.22, PI - 0.35, 0.10))
		var goal := cam.global_transform.orthonormalized() * Transform3D(turn, HAND[kind]); _hand = Transform3D(_hand.basis.orthonormalized().slerp(goal.basis.orthonormalized(), 1.0 - exp(-dt * 16.0)), goal.origin if _hand.origin.distance_to(goal.origin) < 0.12 else _hand.origin.lerp(goal.origin, 1.0 - exp(-dt * 14.0)))
		body.global_transform = _hand; return
	var k := move_toward(open_k, 1.0 if opened else 0.0, dt / float(d.get("time", 0.45)))
	if k != open_k: pose(k)
	if opened and _back > 0.0:
		if not room.state.crash: _back -= dt
		if _back <= 0.0: open(false)
	elif k == (1.0 if opened else 0.0): set_process(false)

## A shut door is solid; an open one does not stand in the way.
func _layers() -> void:
	if not enabled: return
	collision_layer = (9 if d.get("solid", false) and not opened and open_k < 0.03 else 8)

func _words() -> void:
	if not d.has("words"): return
	prompt = d.words[1] if (opened or taken) and d.words[1] != "" else d.words[0]
	if kind == "spare" and taken: prompt = "Put the spare module back on the shelf"

func _make_beam() -> void:
	beam = SpotLight3D.new(); beam.spot_range = 16.0; beam.spot_angle = 31.0; beam.spot_attenuation = 1.1; beam.spot_angle_attenuation = 0.55; beam.light_energy = 5.5; beam.light_color = Color(1.0, 0.965, 0.89); beam.light_size = 0.02; beam.shadow_enabled = true; beam.shadow_bias = 0.03; beam.position = Vector3(0, 0, -0.16); beam.visible = false
	# the bright core, the dark ring and the wide halo of a real reflector
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.16, 0.30, 0.44, 0.62, 0.90, 1.0]); g.colors = PackedColorArray([Color(1, 1, 1), Color(0.95, 0.95, 0.93), Color(0.45, 0.45, 0.43), Color(0.30, 0.30, 0.29), Color(0.24, 0.24, 0.23), Color(0.13, 0.13, 0.13), Color(0, 0, 0)])
	var t := GradientTexture2D.new(); t.gradient = g; t.width = 256; t.height = 256; t.fill = GradientTexture2D.FILL_RADIAL; t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); beam.light_projector = t; body.add_child(beam)
	_lens = StandardMaterial3D.new(); _lens.albedo_color = Color(0.9, 0.9, 0.88); _lens.emission_enabled = true; _lens.emission = Color(1.0, 0.96, 0.88); _lens.emission_energy_multiplier = 0.0
	var m := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = 0.006; s.height = 0.012; s.radial_segments = 12; s.rings = 6; m.mesh = s; m.material_override = _lens; m.position = Vector3(0, 0, -0.112); m.layers = 2; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; body.add_child(m)
