class_name TowerFloors
extends Node3D
## The floors below the radar room and the roof: lift, stairs, server hall, monitoring centre, break room, office, plant hall ...
## Geometry, light bake and places come from tools/make_floors.py (assets/floors/*.glb, floors/layout.gd).
##
##   level                 where the player is: &"12" cab, &"11" radar room, &"10", &"9", &"8", &"7", &"B", &"Roof"
##   go(level)             puts the player there at once, in front of the stairs door (tests, maps, "go to" buttons)
##   lift                  floors/lift.gd        things       floors/things.gd: everything small that can be touched
##   machines              systems/machines/machines.gd, when it exists: the equipment on level 10 and in the basement
## Only the level the player is on is drawn. Inside the lift nothing is seen of any level, so that is where they change.

signal level_changed(id: StringName)

const FLOOR := {&"Roof": 54.66, &"12": 50.0, &"11": 45.5, &"10": 41.2, &"9": 36.9, &"8": 32.6, &"7": 28.3, &"B": -36.0}
const FILES := {&"11": "land11", &"10": "l10", &"9": "l9", &"8": "l8", &"7": "l7", &"B": "lb", &"Roof": "roof"}
const NAMES := {&"Roof": "the roof", &"12": "the cab", &"11": "the radar room", &"10": "the server hall", &"9": "the monitoring centre", &"8": "the break room", &"7": "the office", &"B": "the plant hall"}
const UP := {&"B": &"7", &"7": &"8", &"8": &"9", &"9": &"10", &"10": &"11"}
const DOWN := {&"11": &"10", &"10": &"9", &"9": &"8", &"8": &"7", &"7": &"B"}
## ceiling light: colour, strength; desk lamps by day. Every floor has its own temper.
const LIGHT := {&"11": [Color(1.0, 0.94, 0.86), 0.70], &"10": [Color(0.88, 0.95, 1.0), 0.80], &"9": [Color(1.0, 0.94, 0.86), 1.00], &"8": [Color(1.0, 0.87, 0.70), 0.78], &"7": [Color(1.0, 0.86, 0.68), 0.80], &"B": [Color(1.0, 0.93, 0.80), 0.80]}
const FLOORS_OF := ["carpet", "carpet_walk", "lino", "laminate", "epoxy", "rug", "rug_dark", "tile", "concrete"]     ## what one walks on, for the light on loose things
## battery lights: level -> [position above the floor, faces (degrees from north), fixed to]
const EMERGENCY := {
	&"10": [[Vector3(-3.2, 2.55, 4.03), 0.0, "wall"], [Vector3(0, 2.95, -3.0), 0.0, "ceiling"], [Vector3(4.0, 2.95, 4.3), 90.0, "ceiling"]], &"9": [[Vector3(-3.2, 2.55, 4.03), 0.0, "wall"], [Vector3(0.6, 2.95, -4.4), 0.0, "ceiling"], [Vector3(4.0, 2.95, 4.6), 90.0, "ceiling"]],
	&"8": [[Vector3(-3.2, 2.55, 4.03), 0.0, "wall"], [Vector3(-0.4, 2.95, -4.2), 0.0, "ceiling"], [Vector3(4.0, 2.95, 5.4), 90.0, "ceiling"]], &"7": [[Vector3(-3.2, 2.55, 4.03), 0.0, "wall"], [Vector3(0.9, 2.95, -1.0), 0.0, "ceiling"], [Vector3(2.6, 2.95, 4.2), 90.0, "ceiling"]], &"B": [[Vector3(-3.2, 2.7, 4.03), 0.0, "wall"], [Vector3(-2.0, 4.1, -1.2), 0.0, "ceiling"], [Vector3(5.6, 4.1, 4.0), 90.0, "ceiling"]],
}
static var it: TowerFloors

var level: StringName = &"12"
var tower: Node3D
var roots := {}                 ## level -> Node3D
var mats: TowerMaterials
var lift: TowerLift
var things: FloorThings
var machines: Node = null
var shown := {}                 ## level -> dyn meshes: "leaf", "leafw", "toy", "reel", "locker", "land", "door"
var power := 1.0                ## 0..1: the ceiling lights now
var lamps_on := true            ## the desk lamps down here
var _battery := 0.0
var _flash := 0.0               ## lightning on the levels with windows
var veils := {}                 ## level -> the windows of a floor nobody is on
var _units := {}                ## level -> [SysEmergencyLight]
var _floor := {}                ## level -> [positions, colours]
var _probes: Array[ReflectionProbe] = []
var _away: Array[Node3D] = []   ## what other parts hung into the upper rooms: hidden with them
var _t := 0.0
var _veil_t := 0.0
var _look := ""

static func xf(a: Array) -> Transform3D: return TowerLayout.xf(a)
static func spot(l: StringName, n: String) -> Transform3D: return xf(FloorLayout.F[FILES[l]].SPOTS[n][0])

func _ready() -> void:
	name = "Floors"; tower = Game.tower
	if tower == null: set_process(false); return
	it = self; tower.floors = self; transform = tower.global_transform
	mats = TowerMaterials.new(); mats.alias["laminate"] = "raised"; _own_materials()
	for l in FILES: _load(l)
	for f in ["lift", "move"]: _parts(f)
	things = FloorThings.new(); things.setup(self); add_child(things)
	lift = TowerLift.new(); lift.setup(self); add_child(lift)
	for i in 2:
		var p := ReflectionProbe.new(); p.layers = 3; p.box_projection = true; p.interior = false; p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED; p.enable_shadows = false; p.update_mode = ReflectionProbe.UPDATE_ONCE; p.max_distance = 60.0
		p.cull_mask = 0xFFFFF & ~4; p.blend_distance = 0.2; p.visible = false; add_child(p); _probes.append(p)
	Bus.shift_started.connect(func(_c: Dictionary) -> void: lift.reset(); things.reset(); _hook.call_deferred())
	_show(&"12"); _hook.call_deferred()

func _exit_tree() -> void:
	if it == self: it = null
	if is_instance_valid(tower) and tower.floors == self: tower.floors = null

## The machine rooms (systems/machines/machines.gd) build themselves into the empty halls.
func _hook() -> void:
	const FILE := "res://systems/machines/machines.gd"
	if machines == null and ResourceLoader.exists(FILE):
		var k: GDScript = load(FILE)
		if k != null and k.can_instantiate(): machines = k.new(); machines.setup(Game.building, tower); if machines.get_parent() == null: add_child(machines)
	if machines != null: machines.show_level(level)
	var q := TowerLift._room()
	if q != null and "real_lift" in q: q.real_lift = lift          # the call button on level 11 stands on the plate of the equipment room

# ------------------------------------------------------------------ building it
func _own_materials() -> void:
	var p: ShaderMaterial = mats.get_mat("print2", false).duplicate(); p.set_shader_parameter("tex_a", load("res://assets/floors/print.png")); mats.inner["print3"] = p
	var fr: ShaderMaterial = mats.get_mat("plaster", false).duplicate(); fr.set_shader_parameter("tint", Color(0.50, 0.56, 0.54)); fr.set_shader_parameter("rough", 0.3); fr.set_shader_parameter("bump", 0.0); fr.set_shader_parameter("used", 0.0); fr.set_shader_parameter("glow", Vector3(0.13, 0.145, 0.13)); mats.inner["frosted"] = fr; tower.mats.inner["frosted"] = fr
	var up: ShaderMaterial = tower.mats.get_mat("print2", false).duplicate(); up.set_shader_parameter("tex_a", load("res://assets/floors/print.png")); tower.mats.inner["print3"] = up      # the landing on 11 is lit like the radar room
	mats.inner["laminate"] = mats.get_mat("raised", false)      # down here "laminate" is the raised floor of the server hall, not a desk

func _meshes(file: String) -> Array:
	var o := []; var scn: Node = load("res://assets/floors/%s.glb" % file).instantiate()
	for mi in scn.find_children("*", "MeshInstance3D", true, false):
		var bits: PackedStringArray = String(mi.name).split("__"); if bits.size() < 2: continue
		mi.owner = null; mi.get_parent().remove_child(mi); mi.transform = Transform3D.IDENTITY; o.append([bits[0], bits[1], mi])
	scn.free(); return o

func _dress(mi: MeshInstance3D, mat: String, by: TowerMaterials, outside := false) -> void:
	mi.material_override = by.get_mat(mat, outside); mi.layers = 1 if outside else 2; mi.lod_bias = 4.0      # see tower/tower.gd
	if mat in ["clear_glass", "print3", "print", "print_gloss", "print_glow", "downlight", "lamp_glow"] or mat.begins_with("led_"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _load(l: StringName) -> void:
	var root := Node3D.new(); root.name = "Level" + String(l); add_child(root); roots[l] = root
	var by: TowerMaterials = tower.mats if l in [&"11", &"Roof"] else mats; var vs := PackedVector3Array(); var cs := PackedColorArray()
	var all := _meshes(FILES[l]); var one: bool = all.any(func(q: Array) -> bool: return q[1] == "shade")
	for q in all:
		var mi: MeshInstance3D = q[2]; root.add_child(mi)
		if q[1] == "shade": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; mi.layers = 2; mi.material_override = TowerShade.grey(); continue      # throws the shadows of the whole floor (tools/make_merge.py)
		if q[0] == "glass": _glass(mi, q[1]); continue
		if q[0] == "veil": _veil(mi, StringName(String(q[1]).trim_prefix("veil_"))); continue
		_dress(mi, q[1], by, q[0] == "ext"); if one and q[0] != "ext" and not q[1] in TowerMaterials.LEAVES: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if l == &"11": mi.set_instance_shader_parameter("level", Vector3(1, 1, 1))
		if q[1] in FLOORS_OF:
			for s in mi.mesh.get_surface_count(): var a: Array = mi.mesh.surface_get_arrays(s); if a[Mesh.ARRAY_COLOR] != null: vs.append_array(a[Mesh.ARRAY_VERTEX]); cs.append_array(a[Mesh.ARRAY_COLOR])
	# the floors above and below are not drawn while somebody is here: a lid that only throws a shadow keeps their sunlight out
	if l not in [&"11", &"Roof"]:
		var lid := MeshInstance3D.new(); lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; lid.layers = 3
		if l == &"B": var bm := BoxMesh.new(); bm.size = Vector3(18.9, 5.0, 14.9); lid.mesh = bm; lid.position.y = FLOOR[l] + 2.05
		else: var cm := CylinderMesh.new(); cm.radial_segments = 8; cm.rings = 0; cm.top_radius = 7.44 / cos(PI / 8.0); cm.bottom_radius = cm.top_radius; cm.height = 0.08; lid.mesh = cm; lid.position.y = FLOOR[l] + 3.20; lid.rotation.y = PI / 8.0
		root.add_child(lid)
	_floor[l] = [vs, cs]; var d: Dictionary = FloorLayout.F[FILES[l]]
	colliders(d.BOXES, "", self)
	for id in d.SEATS: tower.extra_seats[id] = d.SEATS[id]
	for id in d.PANELS: if PanelRegistry.P.has(id): tower.add_panel(id, xf(d.PANELS[id]), root); tower.panel_seat[id] = _view_of(id, xf(d.PANELS[id]), d.SEATS, l)
	for id in d.SITS:
		tower.extra_seats[id] = {"sit": d.SITS[id].sit, "stand": d.SITS[id].stand}; var f := FixedSeat.new(); f.place(tower, StringName(id), d.SITS[id].words, xf(d.SITS[id].at)); root.add_child(f)
	for c in d.CHAIRS:
		var ch := FloorChair.new(); var look: Node3D = tower.chair_model.duplicate(); ch.floor_y = FLOOR[l]; ch.setup(tower, StringName(c[0]), look, xf(c[1]), xf(c[2])); root.add_child(ch); tower.chairs[StringName(c[0])] = ch
		for mi in look.find_children("*", "MeshInstance3D", true, false): if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: _dress(mi, String(mi.name).split("__")[1] if "__" in String(mi.name) else "leather", mats)
		lit(ch, light_at(ch.position))
	if l == &"11": tower.belongs(root, "radar")
	_units[l] = []
	for e in EMERGENCY.get(l, []): var u := SysEmergencyLight.new(); u.setup(e[0] + Vector3(0, FLOOR[l], 0), e[1], e[2]); root.add_child(u); u.shine(0.0); _units[l].append(u)

## Where one works at a screen: the desk it stands on, or a good place in front of the big ones.
func _view_of(id: String, at: Transform3D, seats: Dictionary, l: StringName) -> StringName:
	var best := ""; var far := 1.6
	for s in seats: var d: float = xf(seats[s].sit).origin.distance_to(at.origin); if d < far: far = d; best = s
	if best != "": return StringName(best)
	var w: float = PanelRegistry.P[id].size.x; var eye := at.origin + at.basis.z * clampf(w * 1.15, 1.5, 2.6); eye.y = FLOOR[l] + 1.68; var k := Transform3D(Basis(), eye).looking_at(at.origin, Vector3.UP); var a := []
	for v: Vector3 in [k.origin, k.basis.x, k.basis.y, k.basis.z]: a.append_array([v.x, v.y, v.z])
	tower.extra_seats["VIEW_" + id] = {"stand": a, "sit": a}; return StringName("VIEW_" + id)

## A window as people on the airfield see it while the player is somewhere else.
func _veil(mi: MeshInstance3D, l: StringName) -> void:
	var m := ShaderMaterial.new(); m.shader = load("res://floors/window.gdshader"); m.set_shader_parameter("seed", {&"9": 0.37, &"7": 0.62}.get(l, 0.11)); m.set_shader_parameter("floor_y", FLOOR[l]); mi.material_override = m; mi.layers = 1; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; veils[l] = mi

func _glass(mi: MeshInstance3D, kind: String) -> void:
	var m := ShaderMaterial.new(); m.shader = load("res://tower/glass.gdshader"); mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.layers = 4
	mi.sorting_offset = -5.0 if kind.begins_with("glass_out") else 0.0; m.set_shader_parameter("glint", 6.0 if kind.begins_with("glass_out") else 0.0); mats.glaze(m, mi.mesh)

## Loose parts: every group becomes a Node3D that things.gd and lift.gd copy.
func _parts(file: String) -> void:
	for q in _meshes(file):
		var k := String(q[0]).trim_prefix("dyn_"); if not shown.has(k): shown[k] = Node3D.new(); shown[k].name = k
		_dress(q[2], q[1], mats); shown[k].add_child(q[2])

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: for k in shown: if is_instance_valid(shown[k]) and not shown[k].is_inside_tree() and shown[k].get_parent() == null: shown[k].free()

static func lit(n: Node, l: Vector3) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false): mi.set_instance_shader_parameter("level", l)

## Boxes of one tag ("" = everything else than glass and "car") as solid bodies; glass lets sight rays through.
func colliders(boxes: Array, tag: String, parent: Node) -> void:
	var solid := StaticBody3D.new(); solid.name = "Solid"; solid.collision_layer = 1; solid.collision_mask = 0; var glass := StaticBody3D.new(); glass.name = "Glass"; glass.collision_layer = 32; glass.collision_mask = 0; glass.set_meta("glass", true)
	for b in boxes:
		var t: String = b[0] if b[0] is String else ""; if t != "glass" and (t == "car") != (tag == "car"): continue
		var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(b[1][0], b[1][1], b[1][2]); cs.shape = s; cs.transform = xf(b[2]); (glass if t == "glass" else solid).add_child(cs)
	for n in [solid, glass]:
		if n.get_child_count() > 0: parent.add_child(n)
		else: n.free()

## How much of each baked light reaches a loose thing here, from the nearest bit of floor.
func light_at(local: Vector3) -> Vector3:
	var l := level_at(local); if not _floor.has(l) or _floor[l][0].is_empty(): return Vector3(0.1, 0.55, 0.05)
	var vs: PackedVector3Array = _floor[l][0]; var cs: PackedColorArray = _floor[l][1]; var best := INF; var c := Color(0.2, 0.5, 0.2); var at := Vector3(local.x, FLOOR[l], local.z)
	for i in vs.size():
		var d := vs[i].distance_squared_to(at)
		if d < best and cs[i].r + cs[i].g > 0.14: best = d; c = cs[i]
	return Vector3(pow(c.r, 1.5), 1.1 * c.g * c.g / (1.0 + 0.8 * c.g * c.g), c.b * c.b) * 1.5 + Vector3(0.05, 0.05, 0.01)

# ------------------------------------------------------------------ which floor
static func level_at(p: Vector3) -> StringName:
	if p.y < -20.0: return &"B"
	if p.y > 54.3: return &"Roof"
	for l: StringName in [&"12", &"11", &"10", &"9", &"8"]: if p.y > FLOOR[l] - 0.9: return l
	return &"7"

func _show(l: StringName) -> void:
	level = l; var up := l in [&"12", &"11", &"Roof"]
	for k in roots: if k != &"11": roots[k].visible = k == l or k == &"Roof"      # the landing on 11 belongs to the radar room, the tower shows it
	for k in veils: veils[k].visible = k != l
	tower.show_rooms(up)
	if up:
		for n in _away: if is_instance_valid(n): n.visible = true
		_away.clear()
	elif _away.is_empty():
		for n in _guests(): if n.visible: n.visible = false; _away.append(n)
	if machines != null: machines.show_level(l)
	var y: float = FLOOR[l]; var rooms := [[Vector3(0, y + 1.5, -2.9), Vector3(14.9, 3.5, 8.95)], [Vector3(0, y + 1.5, 4.32), Vector3(14.9, 3.5, 6.1)]] if l != &"B" else [[Vector3(0, y + 2.1, 0), Vector3(18.6, 4.8, 14.6)]]
	for i in 2: _probes[i].visible = not up and i < rooms.size(); if _probes[i].visible: _probes[i].position = rooms[i][0]; _probes[i].size = rooms[i][1]; _probes[i].origin_offset = Vector3(0.2, 0.2, 0.3)
	_light(true); level_changed.emit(l)

## Things of other modules that stand in the cab or the radar room.
func _guests() -> Array:
	var o: Array = []; var m: Dictionary = Game.main.mods if Game.main != null and "mods" in Game.main else {}
	if m.has("interior"): o.append(m.interior)
	if m.has("systems"): for k in ["room", "boards"]: if m.systems.get(k) is Node3D: o.append(m.systems.get(k))
	if m.has("field") and m.field.get("desk") is Node3D: o.append(m.field.desk)
	for k in ["people", "guide", "boss"]: if m.get(k) is Node3D: o.append(m[k])
	return o.filter(func(n: Variant) -> bool: return is_instance_valid(n))

func go(l: StringName) -> void:
	var p: Node3D = Game.player; if p == null: return
	if l == &"12": p._place(tower.spawn_transform())
	elif l == &"Roof": p._place(global_transform * spot(&"Roof", "roof_stand") * Transform3D(Basis(), Vector3(0, 1.68, 0)))
	else: p._place(global_transform * _at_stairs(l))
	p._cam_t = 1.0; _show(l)

## Out of the bed on level 7: between it and the window, with the morning in front of him
func wake() -> void:
	var p: Node3D = Game.player; if p == null: return
	if p.seated != null: p.seated.occupied = false; p.seated = null
	p._place(global_transform * Transform3D(Basis(Vector3.UP, -2.25), Vector3(5.75, FLOOR[&"7"] + 1.68, 2.95))); p._cam_t = 1.0; _show(&"7")

func _at_stairs(l: StringName) -> Transform3D:
	return spot(l, "stairs") * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.68, 0.85))

## Through a stairs door. The further, the longer it stays dark.
func walk(to: StringName) -> void:
	var p: Node3D = Game.player; if p == null or p._gliding: return
	var far := 13 if &"B" in [to, level] else 1; var secs := 1.5 + 0.22 * far; tower.sound("door_open", p.global_position + Vector3.UP); _steps(secs + 0.3)
	p.take_stairs(global_transform * _at_stairs(to), secs, func() -> void: _show(to); tower.sound("door_close", p.global_position + Vector3.UP, -4.0))

func _steps(secs: float) -> void:
	var tw := create_tween(); var n := int(secs / 0.33)
	for i in n: tw.tween_interval(0.33); tw.tween_callback(func() -> void: if Game.player != null: tower.sound("footstep_metal", Game.player.global_position, -9.0 - 3.0 * absf(i - n * 0.5) / n))

func climb(up: bool) -> void:
	var p: Node3D = Game.player; if p == null or p._gliding: return
	var at := global_transform * spot(&"Roof", "roof_stand" if up else "walk_stand") * Transform3D(Basis(), Vector3(0, 1.68, 0)); _steps(1.6)
	p.take_stairs(at, 1.5)

# ------------------------------------------------------------------ every frame
func _process(dt: float) -> void:
	if Game.player != null and Game.player.camera != null and not lift.carries():
		var l := level_at(to_local(Game.player.camera.global_position - Vector3(0, 0.6, 0)))
		if l != level: _show(l)
	lift.visible = lift.carries() or (tower.room_seen.radar if level in [&"12", &"Roof"] else absf(lift.car.position.y - FLOOR[level]) < 4.6)      # its cabin and the doors before it stand on one floor only
	_veil_t -= dt
	if _veil_t <= 0.0:
		_veil_t = 0.5; var on2: bool = Game.building == null or Game.building.board.MAIN
		for k in veils: var c: Color = LIGHT[k][0]; veils[k].material_override.set_shader_parameter("room", Vector3(c.r, c.g, c.b) * LIGHT[k][1] * (1.0 if on2 else 0.05)); veils[k].material_override.set_shader_parameter("day", 1.0 - tower.night)
	if level in [&"12", &"Roof"]: return
	var b: Building = Game.building; var on: float = 1.0 if b == null or b.board.MAIN else 0.0; var bat: float = 1.0 if b != null and b.emergency_lights() else 0.0; var was := Vector2(power, _battery)
	var fl: float = tower._flash if level in [&"7", &"8", &"9"] else 0.0      # these have windows
	if fl != _flash: _flash = fl; mats.set_in("flash", fl)
	power = move_toward(power, on, dt / (0.4 if on > power else 0.12)); _battery = move_toward(_battery, bat, dt / 0.5)
	for u in _units.get(level, []): u.shine(_battery)
	_t -= dt
	if was != Vector2(power, _battery): _light(false)
	elif _t <= 0.0: _t = 0.25; _light(false)

func room_color() -> Vector3:
	var l: Array = LIGHT.get(level, LIGHT[&"11"]); var v: float = 1.0
	var s: Variant = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null
	if s != null and s.get("volts") is float: v = pow(s.volts, 1.6)
	return Vector3(l[0].r, l[0].g, l[0].b) * l[1] * power * v + Vector3(0.7, 0.8, 1.0) * 0.035 * _battery

func _light(force: bool) -> void:
	if level in [&"12", &"Roof"] and not force: return
	var wx: WeatherState = Sim.wx; var sky: Vector3 = tower._daylight(tower.night, wx.cover if wx else 0.3, wx.vis_sm if wx else 10.0); var room := room_color()
	var b: Building = Game.building; var lv: float = (lerpf(0.42, 0.80, tower.night) if lamps_on else 0.0) * (1.0 if b == null or b.board.UPS else 0.0); var lamp := Vector3(1.0, 0.76, 0.50) * lv
	mats.set_in("sky_l", sky); mats.set_in("room_l", room); mats.set_in("room_l2", room); mats.set_in("lamp_l", lamp * 1.6); mats.set_in("fill", sky * 0.02); mats.set_in("every_room", 1.0)
	var stair := Vector3(0.13, 0.145, 0.13) * clampf(power + 0.15 * _battery, 0.0, 1.0); mats.set_glow("frosted", stair); tower.mats.set_glow("frosted", stair)      # the panes in the stairs doors: the light behind them hangs on the same mains
	mats.set_glow("downlight", room * 5.5); mats.set_glow("lamp_glow", lamp * 4.2)
	for k in mats.clear: mats.clear[k].set_shader_parameter("light", sky * 0.4 + room * 0.4)
	for g in mats.glass: g.set_shader_parameter("lamp", room + lamp * 0.4); g.set_shader_parameter("rain", wx.precip_rate if wx and wx.precip == "rain" else 0.0)
	var key := "%s %d %d %d %d" % [level, roundi(power * 3.0), roundi(tower.night * 10.0), roundi(_battery), roundi(lv * 4.0)]
	if key != _look or force: _look = key; for p in _probes: p.max_distance = 60.0 + randf()
