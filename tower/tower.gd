extends Node3D
## The control tower: building, cab, radar room, every PanelScreen and everything the player can touch.
## Geometry, light bake and positions come from tools/make_tower.py (assets/tower/tower.glb, tower/layout.gd).
##
##   panels: id -> PanelScreen            seat_transform(pos, seated := false), spawn_transform(): global eye points
##   zone_of(p: Vector3) -> StringName    "cab" | "radar" | "outside" for a global position; with floors/ also "level10", "level9", "level8", "level7", "basement", "lift", "roof"
##   add_panel(id, where, parent)         hangs a screen of core/panel_registry.gd anywhere; extra_seats, panel_seat: where one works at it (floors/)
##   show_rooms(bool)                     cab and radar room with everything in them; hidden while the player is on another floor
##   belongs(node, room := "")            a thing that stands in the "cab" or down in the "radar" and equipment room (found by its height): drawn only while that room can be seen from the eye
##   lend(bool)                           both rooms for one picture of another camera
##   set_room_light(level 0..1 or -1 auto), set_lamps("auto"|"off"|"warm"|"red"), set_blind(face 0..7, amount 0..1), open_door(bool)

const GLASS_LAYER := 32                     ## physics layer 6: windows and railings (the player collides, sight rays pass)
const LIFT_CAR := Rect2(-5.80, 4.24, 1.29, 1.40)      ## x, z of the lift cabin, the same on every floor
const LAMP_MODES := ["auto", "off", "warm", "red"]
const ROOM_NAMES := {-1.0: "automatic", 0.0: "off", 0.25: "low", 1.0: "full"}

var panels := {}
var chairs := {}                            ## position -> TowerChair
var parts := {}                             ## movable meshes: door, gun, bino, handset...
var mats: TowerMaterials
var night := 0.0
var lamp_mode := "auto"
var room_level := {"cab": -1.0, "radar": -1.0}
var door_open := false:
	set(v): door_open = v; if _door_touch: _door_touch.prompt = "Close the catwalk door" if v else "Open the catwalk door"
var blinds: Array[Dictionary] = []
var light_gun: Node3D                       ## hangs from its reel; the player borrows it
var binoculars: Node3D
var gun_reel := Vector3.ZERO                ## global position of the cable outlet
var floors: Node3D = null                   ## floors/floors.gd, when the other levels are loaded
var extra_seats := {}                       ## id -> {stand, sit}: seats on the other floors, tower space
var panel_seat := {}                        ## panel id -> seat id, for screens on the other floors
var chair_model: Node3D                     ## one office chair, for whoever wants more of them
var in_room := {"cab": [], "radar": [], "both": []}      ## what show_rooms() hides, by room; both: the stair between them and the shadows of the cab
var room_seen := {"cab": true, "radar": true, "both": true}
var _lent := false
var _rooms_shown := true

var _light_t := 0.0
var _light_key := ""
var _probes: Array[ReflectionProbe] = []
var glow: TowerGlow                         ## screens and lamps near the player as real light
var _clock: Array[Label3D] = []
var _hands: Array[Node3D] = []
var _door: Node3D
var _door_touch: Interactable
var _door_body: AnimatableBody3D
var _door_shape: CollisionShape3D
var _door_a := 0.0
var _door_idle := 0.0
var _flash := 0.0                            ## lightning, as the world has it
const LED := Color(1.7, 0.42, 0.20)          ## the digits of the clocks, and the words under them
const PRINT := Color(0.55, 0.58, 0.60)
var _captions: Array[Label3D] = []
var _sec := -1
var _clock_t := 0.0
var _spin := 0.0
var _beams: Array[MeshInstance3D] = []
var _obst: Array[Node3D] = []
var _obst_t := 0.0
var _cable: MeshInstance3D
var _rain: Array[MeshInstance3D] = []
var _plant_shape: CollisionShape3D
var _wet := 0.0                              ## how wet the windows still are
var _has_edge: bool = (TowerLayout as Script).get_script_constant_map().get("FOUR", false)      ## the model carries a fourth baked light: hidden strips
var _floor_v := PackedVector3Array()
var _floor_c := PackedColorArray()

func _ready() -> void:
	name = "Tower"; position = Airport.TOWER_POS; RenderingServer.global_shader_parameter_set("g_tower_y", Airport.TOWER_POS.y)
	mats = TowerMaterials.new()
	if Game.world == null: _fallback_world()
	_load_model(); mats.wear(["DEL", "GND", "TWR", "SPARE"].map(func(p: String) -> Vector4: var o := xf(TowerLayout.SEATS[p].sit).origin; o *= 6.22 / maxf(Vector2(o.x, o.z).length(), 1.0); return Vector4(o.x, o.z, 0.62, 1.0 if p != "SPARE" else 0.5)), 6.15)
	_make_rain(); _make_panels(); _make_colliders(); _make_things(); _make_lights()
	_update_light(true)
	Bus.settings_changed.connect(_quality); _quality(); add_child(TowerContacts.new(self))
	RenderingServer.frame_pre_draw.connect(_look)      # when everybody has moved: no picture misses a room

static func xf(a: Array) -> Transform3D:
	return TowerLayout.xf(a)

# ------------------------------------------------------------------ public
func seat_transform(pos: StringName, seated := false) -> Transform3D:
	var s: Dictionary = extra_seats[String(pos)] if extra_seats.has(String(pos)) else TowerLayout.SEATS.get(String(pos), TowerLayout.SEATS["TWR"])
	return global_transform * xf(s["sit" if seated else "stand"])
## Straight ahead out of the window, from the chair: what the picture is measured with (core/best.gd, core/bench.gd).
func window_transform(pos: StringName) -> Transform3D: return global_transform * xf(TowerLayout.SEATS[String(pos)].out) if TowerLayout.SEATS.get(String(pos), {}).has("out") else seat_transform(pos, true)

## Where a shift begins: at the top of the stairs, looking across the cab at the runways.
func spawn_transform() -> Transform3D:
	var e := Vector3(3.72, Airport.CAB_FLOOR_Y + 1.68, 2.38)
	return global_transform * Transform3D(Basis.looking_at(Vector3(-0.68, -0.12, -1.0)), e)

func zone_of(p: Vector3) -> StringName:
	var l := to_local(p); var d := 0.0
	for i in 8: d = maxf(d, l.x * sin(i * PI / 4.0) - l.z * cos(i * PI / 4.0))
	if l.y < 49.1 and LIFT_CAR.has_point(Vector2(l.x, l.z)): return &"lift"
	if l.y < 45.2: return &"basement" if l.y < -30.5 else (&"outside" if d > 7.32 else (&"level10" if l.y > 41.0 else (&"level9" if l.y > 36.7 else (&"level8" if l.y > 32.4 else &"level7"))))
	if l.y > 54.3: return &"roof"
	if l.y < Airport.CAB_FLOOR_Y - 0.9 and d < 7.2: return &"radar"
	return &"cab" if d < 7.32 else &"outside"

## Rooms without a view of the sky: no aircraft to look at, no outside noise.
static func closed_room(zone: StringName) -> bool: return zone in [&"radar", &"level10", &"basement", &"lift"]

func show_rooms(on: bool) -> void:
	if on == _rooms_shown: return
	_rooms_shown = on; _look(true)

func belongs(n: Node3D, room := "") -> void:
	if room == "": room = "cab" if n.position.y > Airport.CAB_FLOOR_Y - 0.6 else "radar"
	in_room[room].append(n); n.visible = _rooms_shown and room_seen[room]; TowerShade.tidy(n)

func lend(on: bool) -> void:
	if on: PanelScreen.lent_at = Engine.get_process_frames()
	_lent = on; _look()

## Which of the two rooms an eye can see (tower space). They meet only in the stair hole: from most of the cab one sees the steps at best, from the consoles of the
## radar room not even those. Found with rays through the hole from every place where one can stand or sit (tests/rooms_seen_test.gd does it again).
static func seen_from(p: Vector3) -> Dictionary:
	var o := {"cab": true, "radar": true, "both": true}; var d := 0.0
	for i in 4: d = maxf(d, absf(p.x * sin(i * PI / 4.0) - p.z * cos(i * PI / 4.0)))
	if d > 7.2: return o                                                       # from outside, through the windows
	if p.y > Airport.CAB_FLOOR_Y + 0.95 and p.y < 54.3: o.radar = p.x > 1.0 and p.z > 1.2 and p.z < 5.8 or p.x > -2.6 and p.z > 4.1 and p.z < 4.4
	elif p.y > Airport.RADAR_FLOOR_Y - 0.3 and p.y < Airport.RADAR_FLOOR_Y + 2.1: o.cab = p.z > 1.0 and p.z < 4.4
	return o

func _look(force := false) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null; var now := {"cab": true, "radar": true, "both": true}
	if not _lent and cam != null: now = seen_from(to_local(cam.global_position))
	if now == room_seen and not force: return
	room_seen = now
	for r: String in in_room: for n: Variant in in_room[r]: if is_instance_valid(n): n.visible = _rooms_shown and now[r]

func set_room_light(v: float, room := "cab") -> void:
	room_level[room] = v; _update_light(true)

func set_lamps(m: String) -> void:
	lamp_mode = m; _update_light(true)

func set_blind(i: int, amount: float) -> void:
	var b := blinds[i]; b.goal = clampf(amount, 0.0, 1.0); set_process(true)

func open_door(o: bool) -> void:
	if o == door_open: return
	door_open = o; _door_idle = 0.0
	sound("door_open" if o else "door_close", _door.global_position + Vector3(0, 1, 0))

func sound(n: String, at: Vector3, vol := 0.0) -> void:
	if Audio.has_method("play_at"): Audio.play_at(n, at, vol)

## How much of each baked light reaches a point (for movable objects), read from the nearest bit of carpet.
func light_at(local: Vector3) -> Vector3:
	if local.y < 45.0 and floors != null: return floors.light_at(local)
	var best := INF; var c := Color(0.3, 0.3, 0.2)
	for i in _floor_v.size():
		var d := _floor_v[i].distance_squared_to(Vector3(local.x, Airport.CAB_FLOOR_Y if local.y > Airport.CAB_FLOOR_Y - 0.5 else Airport.RADAR_FLOOR_Y, local.z))
		if d < best and _floor_c[i].r + _floor_c[i].g > 0.16: best = d; c = _floor_c[i]
	return Vector3(pow(c.r, 1.5), 1.1 * c.g * c.g / (1.0 + 0.8 * c.g * c.g), c.b * c.b) * 1.5 + Vector3(0.12, 0.05, 0.01)

# ------------------------------------------------------------------ building
var _stars: MeshInstance3D
func _load_model() -> void:
	var root: Node = load("res://assets/tower/tower.glb").instantiate(); var one := {}
	for mi in root.find_children("*__shade", "MeshInstance3D", true, false): one[String(mi.name).get_slice("__", 0)] = true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var bits: PackedStringArray = String(mi.name).split("__"); if bits.size() < 2: continue
		var grp := bits[0]; var mat := bits[1]
		if mat == "cove": mat = "downlight"; mi.name = grp + "__downlight_cove"   # the light strip shines with the ceiling lights
		mi.owner = null; mi.get_parent().remove_child(mi); mi.transform = Transform3D.IDENTITY
		if grp == "glass": _glass(mi, mat); continue
		var outside := grp == "ext" or grp in ["dyn_radar", "dyn_beacon", "dyn_anemo", "dyn_vane"]
		if mat == "shade" and not grp.begins_with("dyn_"): _shade(mi, grp); continue
		mi.material_override = TowerShade.grey() if mat == "shade" else mats.get_mat(mat, outside)
		if mat in ["clear_glass", "case_glass", "sky_ceiling", "star", "water", "print", "print_gloss", "print_glow", "print_cab", "engraved", "engraved_floor", "downlight", "lamp_glow"] or mat.begins_with("led_"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if grp.begins_with("dyn_"):
			var k := grp.substr(4)
			if not parts.has(k): parts[k] = Node3D.new(); parts[k].name = k
			parts[k].add_child(mi)
			if not outside: mi.layers = 3 if k == "door" else 2      # the leaf of the balcony door is seen from both sides
		else:
			mi.lod_bias = 4.0      # in pieces (tools/make_lean.py) the eye is no longer inside every box: plainer only where that stays under a third of a dot
			if grp == "ext" and mat.begins_with("concrete"): mi.layers |= TowerCameras.SHELL      # its inner side closes the equipment room
			if grp != "ext":
				mi.visibility_range_end = 900.0 if grp == "cab" else 250.0
				mi.layers = 2 # interiors: no cloud-shadow decals (layer 1) in here
			if one.has(grp) and not mat in TowerMaterials.LEAVES: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # its shadow comes from the "shade" of the room
			if mat in ["carpet", "carpet_walk"]:
				for s in mi.mesh.get_surface_count():
					var a: Array = mi.mesh.surface_get_arrays(s); if a[Mesh.ARRAY_COLOR] != null: _floor_v.append_array(a[Mesh.ARRAY_VERTEX]); _floor_c.append_array(a[Mesh.ARRAY_COLOR])
			if mat == "star": _stars = mi
			add_child(mi)
			if grp != "ext": belongs(mi, {"cab": "cab", "radar": "radar"}.get(grp, "both"))
	root.queue_free()

## One mesh throws the shadows of a whole room (tools/make_merge.py). That of the cab stays while one is downstairs: it keeps the sun off the stairs.
func _shade(mi: MeshInstance3D, grp: String) -> void:
	if grp == "ext": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; mi.material_override = TowerShade.grey(); add_child(mi); return      # the outside throws its shadow over the airfield, from everywhere
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; mi.layers = 2; mi.material_override = TowerShade.grey(); mi.visibility_range_end = 900.0 if grp == "cab" else 250.0; add_child(mi); belongs(mi, "radar" if grp == "radar" else "both")

func _glass(mi: MeshInstance3D, kind: String) -> void:
	var m := ShaderMaterial.new(); m.shader = preload("res://tower/glass.gdshader")
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.layers = 4
	mi.sorting_offset = -5.0 if kind.begins_with("glass_out") else 0.0
	m.set_shader_parameter("glint", 6.0 if kind.begins_with("glass_out") else 0.0); mats.glaze(m, mi.mesh); add_child(mi)

## Rain on the cab windows: drops that bend the view (world/rain_glass.gdshader). Without that shader the glass draws its own simple drops.
func _make_rain() -> void:
	if not ResourceLoader.exists("res://world/rain_glass.gdshader"): return
	var sh: Shader = load("res://world/rain_glass.gdshader"); var t := tan(PI / 8.0); var y0 := 0.75; var y1 := 3.85; var d0 := 7.28 + 0.02; var d1 := d0 + (y1 - y0) * tan(deg_to_rad(15.0)); var wide := d1 * t * 2.0
	for i in 8:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var parts_x := [[-1.0, 1.0, y0]] if i != 4 else [[-1.0, -0.575, y0], [0.575, 1.0, y0], [-0.575, 0.575, 2.18]]
		for q in parts_x:
			var c := []
			for k in [[q[2], 0], [q[2], 1], [y1, 1], [y1, 0]]:
				var dd := lerpf(d0, d1, (k[0] - y0) / (y1 - y0)); var x: float = q[k[1]]; if absf(x) == 1.0: x *= dd * t
				c.append([Vector3(x, Airport.CAB_FLOOR_Y + k[0], -dd), Vector2(x / wide + 0.5, (y1 - k[0]) / (y1 - y0))])
			for k in [0, 1, 2, 0, 2, 3]: st.set_normal(Vector3.BACK); st.set_uv(c[k][1]); st.add_vertex(c[k][0])
		var m := ShaderMaterial.new(); m.shader = sh; m.render_priority = 2; m.set_shader_parameter("size_m", Vector2(wide, (y1 - y0) / cos(deg_to_rad(15.0)))); m.set_shader_parameter("seed", float(i) * 1.7)
		var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.layers = 4; mi.basis = Basis(Vector3.UP, -i * PI / 4.0); mi.visible = false; add_child(mi); _rain.append(mi)

func _make_panels() -> void:
	for st: String in StationPlaces.DESKS: var d := StationDesk.new().setup(st); d.add_to_group("station_desk"); add_child(d); belongs(d)
	for id in TowerLayout.PANELS: belongs(add_panel(id, xf(TowerLayout.PANELS[id]), self))

func add_panel(id: String, where: Transform3D, parent: Node) -> PanelScreen:
	var p := PanelScreen.new().setup(id); parent.add_child(p); p.transform = where; panels[id] = p
	p.tree_exiting.connect(func() -> void: if panels.get(id) == p: panels.erase(id))      # a floor that is taken away takes its screens along
	# the bezel is a separate target: clicking it brings the panel close
	var f := StaticBody3D.new(); f.collision_layer = 8; f.collision_mask = 0; f.set_meta("panel_frame", p); p.add_child(f)
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(p.size_m.x + 0.05, p.size_m.y + 0.05, 0.006); cs.shape = b; cs.position.z = -0.005; f.add_child(cs)
	return p

func _make_colliders() -> void:
	var solid := StaticBody3D.new(); solid.name = "Solid"; solid.collision_layer = 1; solid.collision_mask = 0; add_child(solid)
	var glass := StaticBody3D.new(); glass.name = "Glass"; glass.collision_layer = GLASS_LAYER; glass.collision_mask = 0; glass.set_meta("glass", true); add_child(glass)
	for b in TowerLayout.BOXES:
		var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(b[1][0], b[1][1], b[1][2]); cs.shape = s; cs.transform = xf(b[2])
		(glass if b[0] == "glass" else solid).add_child(cs)
	for h in TowerLayout.HULLS:
		var cs := CollisionShape3D.new(); var s := ConvexPolygonShape3D.new(); var pts := PackedVector3Array()
		for q in h: pts.append(Vector3(q[0], q[1], q[2]))
		s.points = pts; cs.shape = s; solid.add_child(cs)

func _spot(n: String) -> Transform3D:
	return xf(TowerLayout.SPOTS[n][0])

func _thing(prompt: String, t: Transform3D, size: Vector3, cb: Callable, offset := Vector3.ZERO, parent: Node = null) -> Interactable:
	var i := Interactable.new(prompt); var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = size; cs.shape = b; cs.position = offset
	i.add_child(cs); i.transform = t; (parent if parent else self).add_child(i); i.used.connect(cb); return i

func _lit(n: Node, level: Vector3) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false): mi.set_instance_shader_parameter("level", level)

func _make_things() -> void:
	for k in ["chair", "gun", "bino", "door", "radar", "beacon", "anemo", "vane"]: TowerShade.brought(parts[k].get_children()); TowerShade.join(parts[k])
	# chairs
	for c in TowerLayout.CHAIRS:
		var ch := TowerChair.new(); ch.setup(self, StringName(c[0]), parts.chair.duplicate(), xf(c[1]), xf(c[2])); add_child(ch); chairs[StringName(c[0])] = ch; belongs(ch)
		if c[0] == "BOSS": _reupholster(ch)
		_lit(ch, light_at(ch.position))
	chair_model = parts.chair; parts.erase("chair")
	# door to the catwalk
	var d := _spot("door"); _door = Node3D.new(); _door.transform = d; add_child(_door); _door.add_child(parts.door); _lit(parts.door, Vector3(0.35, 0.10, 0.03))
	_door_body = AnimatableBody3D.new(); _door_body.collision_layer = 1; _door_body.collision_mask = 0; _door_body.sync_to_physics = false; parts.door.add_child(_door_body)
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(0.99, 2.08, 0.06); cs.shape = bx; cs.position = Vector3(-0.495, 1.04, 0); _door_body.add_child(cs); _door_shape = cs
	var di := _thing("Open the catwalk door", Transform3D.IDENTITY, Vector3(1.0, 2.08, 0.16), func(_p): open_door(not door_open), Vector3(-0.5, 1.04, 0), parts.door); di.set_meta("door", true); _door_touch = di
	# coffee
	_thing("Pour a coffee", _spot("coffee"), Vector3(0.30, 0.40, 0.30), func(p): if p.has_method("drink_coffee"): p.drink_coffee())
	# signal lamp on its reel
	light_gun = parts.gun; add_child(light_gun); var gt := _spot("light_gun"); light_gun.transform = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -0.25), gt.origin - Vector3(0, 0.15, 0)); light_gun.set_meta("home", light_gun.transform)
	_lit(light_gun, Vector3(0.45, 0.30, 0.08)); gun_reel = to_global(_spot("gun_reel").origin)
	_thing("Take the signal lamp", light_gun.transform, Vector3(0.24, 0.32, 0.42), func(p): if p.has_method("take_light_gun"): p.take_light_gun()).set_meta("gun", true)
	_cable = MeshInstance3D.new(); _cable.mesh = ImmediateMesh.new(); _cable.material_override = mats.get_mat("rubber", false); add_child(_cable); draw_gun_cable()
	# binoculars
	binoculars = parts.bino; add_child(binoculars); binoculars.transform = _spot("binoculars") * Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0, 0.034, 0)); _lit(binoculars, Vector3(0.55, 0.15, 0.15))
	_thing("Use the binoculars", binoculars.transform, Vector3(0.24, 0.14, 0.26), func(p): if p.has_method("set_binoculars"): p.set_binoculars(true))
	# crash phone
	var hs: Node3D = parts.handset; add_child(hs); hs.transform = _spot("handset"); hs.set_meta("home", hs.transform); _lit(hs, Vector3(0.5, 0.2, 0.25))
	_thing("Crash phone: alert Rescue and Fire", _spot("crash_phone"), Vector3(0.21, 0.24, 0.12), func(p): if p.has_method("crash_phone"): p.crash_phone())
	# light switches and desk lamps
	_thing("Room lights", _spot("dimmer"), Vector3(0.14, 0.14, 0.08), func(_p): _next_room("cab"))
	_thing("Room lights", _spot("dimmer_radar"), Vector3(0.14, 0.14, 0.08), func(_p): _next_room("radar"))
	for p in TowerLayout.LAMPS: _thing("Desk lamps", Transform3D(Basis(), Vector3(p[0], p[1] - 0.02, p[2])), Vector3(0.12, 0.10, 0.16), func(_p): _next_lamp())
	for p in TowerLayout.SHADES: _thing("Lamps", Transform3D(Basis(), Vector3(p[0], p[1], p[2])), Vector3(0.36, 0.34, 0.36), func(_p): _next_lamp())
	# roller shades with a bead chain at the right of each window
	var bm := ShaderMaterial.new(); bm.shader = preload("res://tower/blind.gdshader"); var bars := {}      # one mesh for equal ones: they are drawn together
	var cm := CylinderMesh.new(); cm.top_radius = 0.0035; cm.bottom_radius = 0.0035; cm.height = 1.5; cm.radial_segments = 6; cm.rings = 1
	for i in 8:
		var h := i * 45.0; var f := Basis(Vector3.UP, -deg_to_rad(h)); var lean := deg_to_rad(15.0); var n := Node3D.new(); n.transform = Transform3D(f * Basis(Vector3.RIGHT, lean), f * Vector3(0, Airport.CAB_FLOOR_Y + 3.66, -7.86)); add_child(n)
		var film := MeshInstance3D.new(); var q := PlaneMesh.new(); q.orientation = PlaneMesh.FACE_Z; q.size = Vector2(5.70 if i != 4 else 2.2, 1.0); film.mesh = q; film.material_override = bm; film.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(film)
		if i == 4: film.position.x = -1.75
		if not bars.has(q.size.x): var cy := BoxMesh.new(); cy.size = Vector3(q.size.x + 0.02, 0.03, 0.016); bars[q.size.x] = cy
		var bar := MeshInstance3D.new(); bar.mesh = bars[q.size.x]; bar.material_override = mats.get_mat("alu", false); bar.position.x = film.position.x; n.add_child(bar); _lit(n, Vector3(0.5, 0.2, 0.05))
		var chain := MeshInstance3D.new(); chain.mesh = cm; chain.material_override = mats.get_mat("steel", false); add_child(chain)
		var ct := Transform3D(f, f * Vector3(2.90, Airport.CAB_FLOOR_Y + 2.72, -7.50)); chain.transform = ct * Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3.ZERO); _lit(chain, Vector3(0.5, 0.2, 0.05))
		var b := {"film": film, "bar": bar, "now": -1.0, "goal": 0.0, "mat": bm}; blinds.append(b); belongs(n, "cab"); belongs(chain, "cab")
		_thing("Sun shade", ct, Vector3(0.16, 1.5, 0.16), func(_p): _next_blind(i))
	# working clocks
	var cb := _spot("clock_bar")
	for k in 2:
		var x := -0.24 + 0.48 * k
		for w in 2:
			var lb := Label3D.new(); lb.font = load("res://assets/fonts/B612Mono-Bold.ttf") if w == 0 else load("res://assets/fonts/B612-Regular.ttf"); lb.font_size = 96 if w == 0 else 48; lb.pixel_size = 0.00092 if w == 0 else 0.0007; lb.outline_size = 0; lb.shaded = false; lb.double_sided = false
			lb.modulate = LED if w == 0 else PRINT; lb.layers = 2; lb.text = "00:00:00" if w == 0 else ["UTC", "LOCAL"][k]; add_child(lb); lb.transform = cb * Transform3D(Basis(), Vector3(x, -0.012 if w == 0 else 0.078, 0.0015)); lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			(_clock if w == 0 else _captions).append(lb)
	for k in 3:
		var hnd := Node3D.new(); hnd.transform = _spot("wall_clock"); add_child(hnd); var m := MeshInstance3D.new(); var bxm := BoxMesh.new(); bxm.size = Vector3([0.009, 0.006, 0.002][k], [0.085, 0.125, 0.14][k], 0.0015); m.mesh = bxm; m.material_override = mats.get_mat("red" if k == 2 else "rubber", false); m.position = Vector3(0, bxm.size.y * 0.42, 0.003 * k); hnd.add_child(m); _lit(hnd, Vector3(0.05, 0.25, 0.05)); _hands.append(hnd)
	add_child((load("res://tower/cab_life.gd").new() as Node3D).setup(self))
	# on the roof
	for n in [["radar", "radar_bar"], ["beacon", "beacon"], ["anemo", "anemometer"], ["vane", "vane"]]:
		add_child(parts[n[0]]); parts[n[0]].transform = _spot(n[1])
	parts.mug.visible = false; add_child(parts.mug)

## The owner's chair is tan leather.
func _reupholster(ch: Node3D) -> void:
	for mi in ch.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override in [mats.inner.get("leather"), mats.inner.get("fabric_blue"), mats.inner.get("fabric_petrol"), mats.inner.get("fabric_dark")]: mi.material_override = mats.get_mat("leather_tan", false)

func _next_room(room: String) -> void:
	var o := [-1.0, 0.0, 0.25, 1.0]; var v: float = o[(o.find(room_level[room]) + 1) % 4]; set_room_light(v, room); sound("switch", to_global(_spot("dimmer" if room == "cab" else "dimmer_radar").origin)); Bus.toast.emit("Room lights: " + ROOM_NAMES[v], "info")

func _next_lamp() -> void:
	set_lamps(LAMP_MODES[(LAMP_MODES.find(lamp_mode) + 1) % 4]); sound("switch", to_global(Vector3(0, 51, -6))); Bus.toast.emit("Desk lamps: " + {"auto": "automatic", "off": "off", "warm": "warm white", "red": "red"}[lamp_mode], "info")

func _next_blind(i: int) -> void:
	var g: float = blinds[i].goal; set_blind(i, 0.32 if g < 0.1 else (0.62 if g < 0.5 else 0.0)); sound("switch", blinds[i].film.global_position)

# ------------------------------------------------------------------ light
func _make_lights() -> void:
	for r in [[Vector3(0, 52.05, 0), Vector3(16.6, 4.14, 16.6)], [Vector3(0, 47.05, -1.5), Vector3(14.6, 3.08, 11.2)]]:
		var p := ReflectionProbe.new(); p.layers = 3; p.position = r[0]; p.size = r[1]; p.box_projection = true; p.interior = false; p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED; p.enable_shadows = false; p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.max_distance = 400.0; p.cull_mask = 0xFFFFF & ~4; p.blend_distance = 0.25; p.origin_offset = Vector3(0, 0.3, 0.5); add_child(p); _probes.append(p); belongs(p, "cab" if _probes.size() == 1 else "radar")      # one that waits is drawn as soon as its room is seen again
	glow = TowerGlow.new(self); add_child(glow)
	# rotating beacon beams, seen only at night
	for k in 2:
		var m := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 9.0; c.bottom_radius = 0.18; c.height = 260.0; c.cap_top = false; c.cap_bottom = false; c.radial_segments = 20; c.rings = 6; m.mesh = c
		var bm := ShaderMaterial.new(); bm.shader = preload("res://tower/beam.gdshader"); bm.set_shader_parameter("color", Color(1, 0.98, 0.92) if k == 0 else Color(0.25, 1.0, 0.5)); m.material_override = bm; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.transform = Transform3D(Basis(Vector3.UP, PI * k) * Basis(Vector3.RIGHT, -PI / 2.0 + 0.03), Vector3.ZERO); m.position = m.transform.basis.y * 130.3 + Vector3(0, 0.38, 0); parts.beacon.add_child(m); _beams.append(m)
	for i in 4: # halo sprites on the obstruction lights
		var s := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(1.5, 1.5); s.mesh = q; var gm := ShaderMaterial.new(); gm.shader = preload("res://tower/halo.gdshader"); gm.set_shader_parameter("color", Color(1.0, 0.10, 0.05)); s.material_override = gm; s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; s.position = _spot("obstruction%d" % i).origin; add_child(s); _obst.append(s)

func _quality() -> void:
	var q := Settings.quality()
	for p in _probes: p.intensity = 1.0

## Mixes the three baked light layers for the time of day, the weather and the switches.
func _update_light(force := false) -> void:
	var hour: float = Sim.hour; var cover := 0.3; var vis := 10.0
	if Sim.wx: cover = Sim.wx.cover; vis = Sim.wx.vis_sm
	var n := _night_from_hour(hour)
	if Game.world and Game.world.get("night") != null: n = Game.world.night
	if Game.world and Game.world.get("hour") != null: hour = Game.world.hour # the menu has its own time of day
	night = n
	var day := 1.0 - n
	var dusk := clampf(1.0 - absf(n - 0.5) * 2.0, 0.0, 1.0)
	var sky_l := _daylight(n, cover, vis) * lerpf(1.35, 1.0, n)      # by day the eye is used to a bright room, not to the runway
	var rc: float = room_level.cab; var rr: float = room_level.radar
	var four := float(_has_edge); var hid := 1.0 if rc < 0.0 else rc * 1.1                        # the hidden strips under the ceiling edge: they carry the evening
	if rc < 0.0: rc = lerpf(0.30, lerpf(0.17, 0.06, four), n) + 0.05 * dusk + 0.20 * cover * day      # the ceiling lamps step back at dusk; where the model has no strips they stay on a little, warm
	if rr < 0.0: rr = 0.75
	var room := Vector3(1.0, 0.94, 0.86).lerp(Vector3(1.0, 0.80, 0.57), smoothstep(0.15, 0.75, n)); var edge := Vector3(1.0, 0.74, 0.47) * hid * lerpf(0.40, 1.0, smoothstep(0.10, 0.60, n))
	var sun_ := _sun_inside(); mats.set_in("fill", sky_l * 0.10 + sun_ * 0.15)      # the lamps' share is added in the shader, so that it goes out with them
	var lamp := Vector3(1.0, 0.76, 0.50); var gloom := maxf(0.7 * smoothstep(1.5, 0.5, sky_l.dot(Vector3(0.2126, 0.7152, 0.0722))), smoothstep(0.02, 0.6, n))
	var lv := lerpf(lerpf(0.22, 0.66, gloom), 0.42, smoothstep(0.75, 1.0, n))      # ring, strips and desk lamps burn by day too, most at dusk and on a dull day; late at night the eye needs less
	match lamp_mode:
		"off": lv = 0.0
		"warm": lv = 0.8
		"red": lamp = Vector3(1.0, 0.10, 0.045); lv = 0.6
	mats.set_in("sky_l", sky_l); mats.set_in("lamp_l", lamp * lv * 1.6); mats.set_in("edge_l", edge); mats.set_in("four", four)
	mats.set_glow("edge_glow", edge * 4.0); mats.set_glow("spot_warm", edge * 5.0); mats.set_glow("task_glow", lamp * lv * 3.2)
	mats.set_glow("lamp_glow", lamp * lv * 6.0); mats.set_glow("star", Vector3(0.9, 1.0, 1.25) * smoothstep(0.6, 1.0, n)); if _stars: _stars.visible = n > 0.6
	if mats.special.has("sky_ceiling"):
		var sc: ShaderMaterial = mats.special.sky_ceiling
		for q in [["sky_l", sky_l], ["night", n], ["dusk", dusk * (1.0 - cover * 0.6)], ["side", 1.0 if hour < 12.0 else -1.0], ["room", room * maxf(rc, 0.0)]]: sc.set_shader_parameter(q[0], q[1])
	# both rooms share materials, so their ceiling lights are mixed by height in the shader
	mats.set_in("room_l", room * rc); mats.set_in("room_l2", Vector3(0.80, 0.90, 1.0) * rr)
	mats.set_glow("downlight", room * (0.5 + rc * 6.5))
	mats.set_glow("slit", Vector3(0.9, 0.72, 0.45) * n * 0.55); mats.set_glow("obstruction", Vector3(3.0, 0.12, 0.06) * maxf(n, 0.12)); mats.set_glow("beacon_white", Vector3(6, 5.8, 5.2) * n); mats.set_glow("beacon_green", Vector3(0.8, 6.0, 2.2) * n)
	for k in mats.clear: mats.clear[k].set_shader_parameter("light", sky_l * 0.5 + room * rc * 0.4)
	var rain := 0.0
	if Sim.wx and Sim.wx.precip == "rain": rain = Sim.wx.precip_rate
	_wet = maxf(rain, move_toward(_wet, 0.0, 0.4 / 240.0)); var fine := not _rain.is_empty() and Settings.quality() > 0
	for r in _rain:
		r.visible = fine and _wet > 0.004
		if r.visible: var a := r.basis.x; var wv: Vector3 = Sim.wx.wind_vec() if Sim.wx and Sim.wx.has_method("wind_vec") else Vector3.ZERO; r.material_override.set_shader_parameter("rain", rain); r.material_override.set_shader_parameter("wetness", _wet); r.material_override.set_shader_parameter("slant", clampf(a.dot(wv) * 0.03, -0.35, 0.35))
	for g in mats.glass: g.set_shader_parameter("rain", 0.0 if fine else rain); g.set_shader_parameter("lamp", room * rc + lamp * lv * 0.4)
	if not blinds.is_empty(): blinds[0].mat.set_shader_parameter("sky_l", sky_l)
	if glow: glow.night = n
	for b in _beams: b.visible = n > 0.25 and Game.lighting.get("beacon", true); b.material_override.set_shader_parameter("power", n * lerpf(0.35, 1.0, clampf(1.0 - vis / 8.0, 0.0, 1.0)))
	for s in _obst: s.material_override.set_shader_parameter("power", clampf(n * 1.4, 0.08, 1.0))
	var key := "%d %d %s %s %s" % [roundi(n * 12.0), roundi(hour * 1.5), cover > 0.6, lamp_mode, room_level]
	if key != _light_key or force:
		_light_key = key
		for p in _probes: p.max_distance = 400.0 + randf() # any change makes a once-only probe draw again

## Sunlight on the floor lights the room a second time from below: warm in the evening, and where it lies.
func _sun_inside() -> Vector3:
	var st: Variant = Game.world.get("state") if Game.world else null; var k := Vector3.ZERO; var to := Vector2.ZERO
	if st is Dictionary and st.has("sun_col") and st.has("sun_dir"):
		var d: Vector3 = st.sun_dir; var flat := Vector2(d.x, d.z); k = st.sun_col * 0.22 * flat.length() * smoothstep(-0.01, 0.05, d.y)
		to = flat.normalized() * clampf((7.2 - 2.4 * flat.length() / maxf(d.y, 0.02)) / 7.0, -1.0, 1.0)      # low sun crosses the room and lands on the far side
	mats.set_in("sun_in", k); mats.set_in("sun_to", to); return k

## Light that comes in through the windows. With world/ loaded it follows the real colour of the horizon; the eye gets used to dim light, so the room fades more slowly than the sky.
func _daylight(n: float, cover: float, vis: float) -> Vector3:
	var st: Variant = Game.world.get("state") if Game.world else null
	if st is Dictionary and st.has("haze") and st.has("deck"):
		var c: Vector3 = st.haze * 0.8 + st.deck * 0.25 + st.get("sun_col", Vector3.ZERO) * 0.10; var l := maxf(c.dot(Vector3(0.2126, 0.7152, 0.0722)), 0.0005)
		return (c / l).lerp(Vector3(1.03, 1.0, 0.95).lerp(Vector3(0.76, 0.93, 1.22), smoothstep(0.30, 0.75, n)), 0.35) * minf(1.45 * pow(l / 0.95, 0.72), 1.9)
	var dusk := clampf(1.0 - absf(n - 0.5) * 2.0, 0.0, 1.0); var sky := Color(0.86, 0.92, 0.98).lerp(Color(0.84, 0.87, 0.90), cover * 0.85).lerp(Color(0.95, 0.62, 0.46), dusk * (1.0 - cover * 0.7) * 0.65)
	return Vector3(sky.r, sky.g, sky.b) * lerpf(1.0, 0.62, cover) * pow(1.0 - n, 1.1) * lerpf(0.8, 1.0, clampf(vis / 6.0, 0.0, 1.0)) * 1.45 + Vector3(0.03, 0.04, 0.06)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(chair_model) and not chair_model.is_inside_tree(): chair_model.free()

static func _night_from_hour(h: float) -> float:
	return clampf(maxf(smoothstep(19.3, 21.4, h), 1.0 - smoothstep(4.6, 6.4, h)), 0.0, 1.0)

# ------------------------------------------------------------------ moving parts
## The equipment room behind the radar room belongs to systems/room/ and brings its own door (and the "console" panel). Without it the opening stays shut.
func _shut_plant_door() -> void:
	var shut := not is_instance_valid(panels.get("console"))
	if _plant_shape == null:
		var b := StaticBody3D.new(); b.name = "PlantDoor"; b.collision_layer = 1; b.collision_mask = 0; _plant_shape = CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(0.96, 2.12, 0.06); _plant_shape.shape = bx; _plant_shape.position = Vector3(4.45, Airport.RADAR_FLOOR_Y + 1.06, 2.87); b.add_child(_plant_shape); add_child(b)
	_plant_shape.disabled = not shut
	if parts.has("plantdoor"): parts.plantdoor.visible = shut

func _process(delta: float) -> void:
	_light_t -= delta
	if _light_t <= 0.0: _light_t = 0.4; _update_light(); _shut_plant_door()
	_clock_t -= delta; var sec := int(Sim.hour * 3600.0)
	if sec != _sec and _clock_t <= 0.0: _sec = sec; _clock_t = 0.2; _tick_clock()      # on the second; when time runs fast not more than five times a second
	var fl: float = Game.world.flash * 0.8 if Game.world != null and "flash" in Game.world else 0.0      # near or far, and the silent kind too
	if fl != _flash: _flash = fl; mats.set_in("flash", fl)
	_spin += delta
	parts.radar.rotation.y = -_spin * TAU / 1.0 if Settings.quality() > 0 else -_spin * 3.0
	parts.beacon.rotation.y = -_spin * TAU / 6.0
	var wk: float = Sim.wx.wind_kt if Sim.wx else 8.0
	parts.anemo.rotation.y = fposmod(parts.anemo.rotation.y - delta * wk * 0.9, TAU)
	var vane_goal: float = deg_to_rad(180.0 - (Sim.wx.wind_dir if Sim.wx else 270.0)) + sin(_spin * 0.7) * 0.08 + sin(_spin * 1.9) * 0.04
	parts.vane.rotation.y = lerp_angle(parts.vane.rotation.y, vane_goal + PI, delta * 1.5)
	# door with a closer: shuts by itself when nobody stands in it
	var pl := Game.player as Node3D; var pp := to_local(pl.global_position) if pl and pl.is_inside_tree() else Vector3(0, 0, 99)
	if not door_open and _door_a > 0.05 and absf(pp.x) < 0.8 and absf(pp.z - 7.35) < 0.62 and pp.y > 48.0: door_open = true; _door_idle = 0.0 # somebody stands in the way
	var goal := 1.0 if door_open else 0.0
	if absf(goal - _door_a) > 0.001:
		_door_a = move_toward(_door_a, goal, delta * (1.5 if door_open else 1.0)); parts.door.rotation.y = -smoothstep(0.0, 1.0, _door_a) * 1.75
		_door_shape.disabled = _door_a > 0.12 # an open leaf must never trap anybody against the railing
	if door_open:
		var near := Vector2(pp.x, pp.z - 7.35).length() < 1.7 and pp.y > 48.0
		_door_idle = 0.0 if near else _door_idle + delta
		if _door_idle > 5.0: open_door(false)
	for b in blinds:
		if absf(b.now - b.goal) > 0.0005:
			b.now = b.goal if b.now < 0.0 else move_toward(b.now, b.goal, delta * 0.22)
			var ln: float = maxf(b.now * 2.85, 0.012); b.film.visible = b.now > 0.004; b.film.scale.y = ln; b.film.position.y = -ln * 0.5; b.bar.position.y = -ln      # rolled up nothing hangs into the view

func _tick_clock() -> void:
	var s := int(Sim.hour * 3600.0) # local time, and UTC as the ATIS counts it
	for k in 2:
		var t := (s + (AtisBuilder.UTC_OFFSET * 3600 if k == 0 else 0)) % 86400; _clock[k].text = "%02d:%02d:%02d" % [t / 3600, t / 60 % 60, t % 60]
	var h := Sim.hour as float
	for k in 3: _hands[k].basis = _spot("wall_clock").basis * Basis(Vector3.BACK, -TAU * [fposmod(h, 12.0) / 12.0, fposmod(h, 1.0), fposmod(h * 60.0, 1.0)][k])

## Cable from the ceiling reel to the signal lamp, straight when it hangs and slack while it is carried.
func draw_gun_cable() -> void:
	var im: ImmediateMesh = _cable.mesh; im.clear_surfaces()
	var a := to_local(gun_reel) if is_inside_tree() else _spot("gun_reel").origin; var b := to_local(light_gun.global_transform * Vector3(0, 0.15, 0.10)) if light_gun.is_inside_tree() else a
	var d := b - a; var sag := clampf(d.length() * 0.10, 0.0, 0.35) * (0.0 if Vector2(d.x, d.z).length() < 0.2 else 1.0)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var pts := []
	for i in 13: var t := i / 12.0; pts.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	for side in 4:
		for i in 13:
			var dir: Vector3 = (pts[mini(i + 1, 12)] - pts[maxi(i - 1, 0)]).normalized(); var x := dir.cross(Vector3(0.3, 0.1, 1)).normalized(); var y := x.cross(dir)
			for s in 2: var an := (side + s) * PI / 2.0; var o := x * cos(an) + y * sin(an); im.surface_set_color(Color(0.6, 0.5, 0.3)); im.surface_set_normal(o); im.surface_set_uv(Vector2(s, i)); im.surface_add_vertex(pts[i] + o * 0.004)
	im.surface_end()

# ------------------------------------------------------------------ stand-in surroundings when world/ is not loaded (tests, previews)
func _fallback_world() -> void:
	var n := _night_from_hour(Sim.hour)
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); sk.sky_material = pm; e.background_mode = Environment.BG_SKY; e.sky = sk
	pm.sky_top_color = Color(0.20, 0.38, 0.66).lerp(Color(0.006, 0.010, 0.022), n); pm.sky_horizon_color = Color(0.68, 0.76, 0.82).lerp(Color(0.035, 0.045, 0.065), n); pm.ground_bottom_color = Color(0.16, 0.19, 0.13).lerp(Color(0.004, 0.005, 0.006), n); pm.ground_horizon_color = pm.sky_horizon_color
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = WorldTone.EXPOSURE; e.tonemap_agx_contrast = WorldTone.CONTRAST; e.tonemap_agx_white = WorldTone.WHITE; e.adjustment_enabled = true; e.adjustment_saturation = WorldTone.SATURATION
	e.ssao_radius = 0.45; e.ssao_intensity = 2.2; e.glow_enabled = true; e.glow_intensity = 0.3; we.environment = e; add_child(we)
	var d := WorldAtmos.sun(Sim.hour); var c := WorldAtmos.transmittance(60.0, maxf(d.y, 0.0), 1.6); var top := maxf(c.x, maxf(c.y, c.z)); var sun := DirectionalLight3D.new(); sun.basis = Basis.looking_at(-d); sun.light_energy = 3.0 * minf(top * 1.7, 1.0); sun.light_color = Color(c.x / top, c.y / top, c.z / top).linear_to_srgb(); sun.visible = d.y > 0.0; add_child(sun)
	var moon := DirectionalLight3D.new(); moon.visible = false; add_child(moon); WorldGraphics.apply(get_viewport(), e, sun, moon); WorldGraphics.soft(sun)      # the same shadows as in the whole game
	var flat := func(c: Vector3, s: Vector2, col: Color):
		var m := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = s; m.mesh = p; var sm := StandardMaterial3D.new(); sm.albedo_color = col; sm.roughness = 0.95; m.material_override = sm; m.position = c - Airport.TOWER_POS; add_child(m)
	flat.call(Vector3(0, -0.5, 0), Vector2(30000, 30000), Color(0.26, 0.33, 0.18))
	for k in Airport.PAIRS: var r: Dictionary = Airport.PAIRS[k]; flat.call(Vector3((r.x0 + r.x1) / 2.0, 0.0, r.z), Vector2(r.x1 - r.x0, 45), Color(0.16, 0.16, 0.17)); flat.call(Vector3((r.x0 + r.x1) / 2.0, 0.05, r.z), Vector2(r.x1 - r.x0 - 200, 0.9), Color(0.9, 0.9, 0.9))
	for k in Airport.PARALLELS: var t: Array = Airport.PARALLELS[k]; flat.call(Vector3((t[1] + t[2]) / 2.0, -0.02, t[0]), Vector2(t[2] - t[1], 23), Color(0.30, 0.30, 0.31)); flat.call(Vector3((t[1] + t[2]) / 2.0, 0.03, t[0]), Vector2(t[2] - t[1], 0.3), Color(0.9, 0.7, 0.1))
	flat.call(Vector3(0, -0.03, 0), Vector2(2700, 120), Color(0.42, 0.42, 0.41))
