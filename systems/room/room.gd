class_name SystemRoom
extends Node3D
## The equipment room under the cab stairs and every switch panel of the tower, built from the one table in places.gd.
##
##   var room := SystemRoom.new().setup(Game.building, Game.tower); systems.add_child(room)      give it the transform of the tower (0 inside TowerSystems)
##   room.use_building(b)              after a new Building has been made (happens by itself when a TowerSystems is above it in the tree)
##   room.controls["main_breaker"]     every switch (Hw), room.lamps[...] every lamp and dial (HwLamp), room.parts[...] doors, drawers, torch (RoomPart)
##   room.state                        what the building simulation does not know: washer, shades_way, crash, fire, volume_twr, speaker_twr, kettle, lift_floor ...
##   state_changed(key, value)         something in it changed, by hand or by put(key, value)
##   room.raise(id, text) / clear(id)  an alarm of the rooms themselves ("fire", "door"); smoke("smoke_room", true) lets a detector smell smoke
##
## The table's expressions run on the Building and may call every public function below.

signal state_changed(key, value)

const FAR_FLOOR := 49.4                ## below this height one is downstairs
const DOORWAY := Vector3(4.45, 46.6, 2.87)
const STEPS := {"rwy": 5, "als": 5, "twy": 5}
const LIFT_TOP := 11                   ## number of the floor of the radar room
const DESKS := {"DEL": "Delivery", "GND": "Ground", "TWR": "Tower", "APP": "Approach"}
const ALL_FINE := {"mains": "The mains is fine", "generator": "The generator is ready", "battery": "The batteries are resting", "fuel": "There is enough fuel for the generator", "heat": "The equipment room is cool", "breaker": "No breaker has tripped",
	"server": "Every computer is running", "radio": "The main radio is fine", "runway_lights": "The runway lights have power", "network": "The network is fine", "fire": "No smoke, no fire", "door": "Every door is shut",
	"shed": "Nothing had to be switched off to save power", "machines": "Pumps, chillers and the transformer are running", "screens": "Wall screens and cameras are fine", "radar": "The radar aerial and the wind masts are fine"}
const WORDS := {"fire": "Fire alarm. Look for smoke, leave the lift alone, and pull the glass of the call point back out when it is over.", "door": "The door to the catwalk is open.", "recorder": "Nothing is being recorded. Look at the recorder in Rack B downstairs."}

var b: Building
var tower: Node3D
var systems: Node                      ## TowerSystems, when there is one
var mats := SystemMaterials.new()      ## of the room downstairs
var mats_out := SystemMaterials.new()  ## of the panels in the cab and the radar room: lit like the tower
var panels := {}
var controls := {}
var lamps := {}
var parts := {}
var things := {}
var own := {}                          ## alarms of the rooms: id -> {text, level, t, ack}
var state := {"room_light": true, "washer": false, "shades_way": 0, "crash": false, "fire": "", "kettle": false, "lift_called": false, "lift_floor": 3, "tap": false, "microwave": false, "microwave_left": 0, "music": false, "fridge": false, "door": false, "carry": "",
	"volume_del": 7, "volume_gnd": 7, "volume_twr": 7, "volume_app": 7, "speaker_del": false, "speaker_gnd": false, "speaker_twr": false, "speaker_app": false}
var all_full := false
var smelling := {}                     ## smoke detectors that smell smoke
var log_book: RoomLog
var console: PanelScreen
var fx: RoomEffects
var _ex := {}
var _lit: Array = []                   ## [control, callable] of buttons with a lamp of their own
var _room_hw: Array[Node3D] = []       ## everything that disappears with the room
var _shell: Node3D
var _talking := {}                     ## position -> true while a controller speaks
var _before_full := {}
var _fans: Array = []                  ## [node, circuit, speed, now]
var _engine: Node3D
var _poll := 0.0
var _clock := 0.0
var _light := Vector2(1.0, 0.0)        ## ceiling lamps, emergency lamps: 0..1 now
var _start := 0.0                      ## s since the tubes got electricity
var _probe: ReflectionProbe
var _probe_key := ""
var _probe_t := 0.0
var _shade := 0.0
var _lift_t := 0.0
var real_lift: Node = null             ## floors/lift.gd puts itself here: the button then calls a lift one can ride in
var _wash_t := 0.0
var _wipe_t := -1.0
var _wiped := false                      ## the washer has switched the wipers on, so it switches them off again
var _inside := false
var _filming := false                 ## the security camera takes a picture: drawn although nobody is in it
var _down := false

# ================================================================== building it
func setup(building: Building, tower_: Node3D = null, systems_: Node = null) -> SystemRoom:
	name = "Room"; b = building; tower = tower_; systems = systems_
	for id in SystemPlaces.PANELS: _panel(id, SystemPlaces.PANELS[id])
	for id in SystemPlaces.PARTS: _part(id, SystemPlaces.PARTS[id])
	for id in SystemPlaces.PANELS: _meshes(id)
	for id in SystemPlaces.CONTROLS: _control(id, SystemPlaces.CONTROLS[id])
	for id in SystemPlaces.LAMPS: _lamp(id, SystemPlaces.LAMPS[id])
	for id in SystemPlaces.THINGS: _thing(id, SystemPlaces.THINGS[id])
	_colliders(); _merge(); _room_light()
	fx = RoomEffects.new(); fx.setup(self); add_child(fx)
	return self

func _ready() -> void:
	if systems == null and get_parent() != null and get_parent().has_method("set_place"): systems = get_parent()
	if systems != null:
		for n in {"main": "switchboard", "transfer": "switchboard", "board": "distribution", "ups": "battery", "rack_a": "rack_a", "rack_b": "rack_b", "radio": "radio", "cooling": "cooling", "gen_panel": "gen_panel", "gen": "generator", "alarm": "alarm_panel"}.keys():
			systems.set_place(n, place(n))
		if systems.has_signal("rebuilt"): systems.rebuilt.connect(use_building)
		if systems.get("b") is Building: b = systems.b
	Bus.transmission_started.connect(_on_talk.bind(true)); Bus.transmission_ended.connect(_on_talk.bind(false))
	if tower != null and tower.get("mats") != null:
		for n in mats_out.inner: tower.mats.inner["plant_" + n] = mats_out.inner[n]
		if tower.get("panels") is Dictionary and console != null: tower.panels["console"] = console
	_tick_slow()

func _exit_tree() -> void:
	if HwLamp.test_all: HwLamp.test_all = false
	if tower != null and is_instance_valid(tower) and tower.get("mats") != null: for n in mats_out.inner: tower.mats.inner.erase("plant_" + n)

## A new shift has a new Building; everything on the walls looks at it from now on.
func use_building(nb: Building) -> void:
	b = nb; own.clear(); smelling.clear(); all_full = false; _before_full = {}
	for k in {"washer": false, "shades_way": 0, "crash": false, "fire": "", "kettle": false, "lift_called": false, "tap": false, "microwave": false, "music": false}.keys(): put(k, {"shades_way": 0, "fire": ""}.get(k, false))      # not only in the books: the water and the spray stop too
	_wipe_t = -1.0; _wiped = false
	for id in parts: if parts[id].kind in ["spare", "torch"]: parts[id].restore()
	for c in controls.values(): c._grace = 0.0; c.poll()
	for l in lamps.values(): l.poll()

## Where a machine stands (tower coordinates), under the names TowerSystems uses.
func place(n: String) -> Vector3:
	var id: String = {"main": "switchboard", "transfer": "switchboard", "board": "distribution", "ups": "battery", "gen": "generator", "alarm": "alarm_panel"}.get(n, n); var p := SystemPlaces.xf(SystemPlaces.PANELS[id].at)
	return p * {"switchboard": Vector3(-0.6 if n == "main" else 0.0, 1.2, 0.4), "distribution": Vector3(0, 1.2, 0.2), "battery": Vector3(0, 0.8, 0.5), "generator": Vector3(0, 0.7, 0.3), "rack_a": Vector3(0, 1.2, 0.85), "rack_b": Vector3(0, 1.2, 0.85), "radio": Vector3(0, 1.1, 0.85), "cooling": Vector3(0, 1.5, 0.5)}.get(id, Vector3(0, 0, 0.1))

static func downstairs(id: String) -> bool: return SystemPlaces.PANELS[id].floor < 49.0
## Panels that stand in the equipment room itself.
static func in_room(id: String) -> bool: return not SystemPlaces.PANELS[id].solo or id in ["door", "room_switch", "fire_equipment"]

func _panel(id: String, d: Dictionary) -> void:
	var n := Node3D.new(); n.name = id; n.transform = SystemPlaces.xf(d.at); add_child(n); panels[id] = n

func _meshes(id: String) -> void:
	var path := "res://assets/plant/%s.glb" % id
	if not ResourceLoader.exists(path): return
	var root: Node = load(path).instantiate(); var here := in_room(id); var m := mats if here else mats_out; var home := {}
	for k in SystemPlaces.PARTS: home[SystemPlaces.PARTS[k].group] = k
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var q := String(mi.name).split("__"); var g := q[0]; var kind := q[1]; var o := MeshInstance3D.new(); o.mesh = mi.mesh; o.name = kind if g == id else g.get_slice("-", 1) + "_" + kind; o.material_override = m.get_mat(kind); o.layers = 2; o.set_meta("kind", kind)
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var to: Node3D = parts[home[g]].body if home.has(g) else panels[id]; to.add_child(o)
		if kind in ["body", "print", "mimic", "ribbon"]:
			var l: Variant = SystemPlaces.PARTS[home[g]].get("level") if home.has(g) else SystemPlaces.PANELS[id].get("level")
			if (home.has(g) or "-" in g or SystemPlaces.PANELS[id].solo) and l != null and kind in ["body", "print"]: o.set_instance_shader_parameter("level", Vector3(l[0] / 2.0, l[1] / 5.0, l[2] / 3.0))
		if not here: o.visibility_range_end = 40.0
	root.free()

func _part(id: String, d: Dictionary) -> void:
	if d.kind in ["fan", "shake"]:
		var h := RoomPart.Still.new(); h.name = id; h.transform = SystemPlaces.xf(d.at); add_child(h); parts[id] = h
		if d.kind == "fan": _fans.append([h.body, d.circuit, d.speed, 0.0])
		else: _engine = h.body
		return
	var p := RoomPart.new().setup(id, d, self); parts[id] = p
	if d.has("parent"): parts[d.parent].body.add_child(p); p.position = Vector3(d.at[0], d.at[1], d.at[2])
	else: p.transform = SystemPlaces.xf(d.at); add_child(p)
	if d.has("screen"): _console(p, d.screen)

## The keyboard and screen of rack A show the service console, the same screen as everywhere (core/panel_screen.gd), a little smaller.
func _console(lid: RoomPart, s: Array) -> void:
	if not PanelRegistry.P.has("console"): return
	console = PanelScreen.new().setup("console"); var k: float = minf(s[0] / console.size_m.x, s[1] / console.size_m.y); console.size_m *= k
	for n in console.find_children("*", "MeshInstance3D", true, false): if n.mesh is QuadMesh: n.mesh.size = console.size_m
	for n in console.find_children("*", "CollisionShape3D", true, false): if n.shape is BoxShape3D: n.shape.size = Vector3(console.size_m.x, console.size_m.y, 0.006)
	console.transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, -0.0012, s[2])); lid.body.add_child(console)

func _dress(n: Node3D, id: String, d: Dictionary) -> void:
	n.name = id
	n.transform = panels[d.panel].transform.affine_inverse() * SystemPlaces.xf(d.at); panels[d.panel].add_child(n)

func _level(d: Dictionary, o: Dictionary) -> void:
	if d.has("level"): o.level = Vector3(d.level[0], d.level[1], d.level[2])
	elif in_room(d.panel): o.level = Vector3(0.02, 0.6, 0.3)

func _control(id: String, d: Dictionary) -> void:
	var o: Dictionary = d.opts.duplicate(true); o.label = d.label; _level(d, o)
	if d.has("say"): var f := expression(d.say); o.say = func(v: Variant) -> String: return str(f.call(v))
	var h := Hw.make(d.kind, o); _dress(h, id, d); controls[id] = h
	h.bind(expression(d.get) if d.get != "" else Callable(), expression(d.set))
	if d.has("hold"): var f := expression(d.hold); h.long_press.connect(func() -> void: f.call(null))
	if d.has("lit"): _lit.append([h, expression(d.lit)])
	if d.has("behind"): h.set_meta("behind", d.behind)

func _lamp(id: String, d: Dictionary) -> void:
	var o: Dictionary = d.opts.duplicate(true); o.label = d.label; _level(d, o)
	if d.has("tell"): var f := expression(d.tell); o.tell = func() -> String: return str(f.call(null))
	var l := HwLamp.make(d.kind, o); _dress(l, id, d); lamps[id] = l; l.bind(expression(d.get))

func _thing(id: String, d: Dictionary) -> void:
	var t := Interactable.new(d.words[0] if d.has("words") else d.what); t.name = "touch_" + id; var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(d.size[0], d.size[1], d.size[2]); cs.shape = bx; t.add_child(cs)
	t.transform = panels[d.panel].transform.affine_inverse() * SystemPlaces.xf(d.at); panels[d.panel].add_child(t); things[id] = t
	match d.kind:
		"touch": t.used.connect(func(_p: Variant) -> void: put(d.key, not state[d.key]))
		"module": t.used.connect(func(_p: Variant) -> void: swap_module(id.trim_prefix("bay_")))
		"logbook": log_book = RoomLog.new().setup(self); log_book.transform = panels.bench.transform.affine_inverse() * SystemPlaces.xf(SystemPlaces.SPOTS.logbook); panels.bench.add_child(log_book); t.used.connect(func(_p: Variant) -> void: log_book.turn())

## Solid things one cannot walk through. Doors bring their own.
func _colliders() -> void:
	var inside := []
	for t in [SystemPlaces.CONTROLS, SystemPlaces.LAMPS, SystemPlaces.THINGS]: for id in t: inside.append(SystemPlaces.xf(t[id].at).origin)
	var boxes := []
	for q in SystemPlaces.BOXES: boxes.append([Vector3(q[0][0], q[0][1], q[0][2]), SystemPlaces.xf(q[1])])
	Cabinets.build(self, boxes, inside)

## All lettering of a panel becomes one mesh, and the switches downstairs get the light of their own room.
func _merge() -> void:
	for id in panels:
		var p: Node3D = panels[id]; var closed := Node3D.new(); closed.name = "Behind"; p.add_child(closed); var any := false
		for c in controls.values(): if c.get_parent() == p and c.has_meta("behind") and c.get_meta("behind") == "board_door": c.reparent(closed, false) if c.is_inside_tree() else _move(c, closed); any = true
		if any: parts.board_door.hides.append(closed); HwKit.merge_prints(closed)
		else: closed.free()
		HwKit.merge_prints(p)
	var swap := {HwKit.body(): "hw_body", HwKit.printing(): "hw_print", HwKit.digits(): "hw_digits"}
	for m in swap: mats.inner[swap[m]] = m.duplicate()
	for id in panels:
		if in_room(id): for mi in panels[id].find_children("*", "MeshInstance3D", true, false): if swap.has(mi.material_override): mi.material_override = mats.inner[swap[mi.material_override]]

## A board that somebody else hangs up downstairs (systems/startup): it takes the light of this room and disappears with it.
func adopt(panel: Node3D) -> void:
	var own_light := {HwKit.body(): "hw_body", HwKit.printing(): "hw_print", HwKit.digits(): "hw_digits"}
	for mi in panel.find_children("*", "MeshInstance3D", true, false): if own_light.has(mi.material_override): mi.material_override = mats.inner[own_light[mi.material_override]]
	_room_hw.append(panel); panel.visible = _inside

static func _move(n: Node3D, to: Node3D) -> void: n.get_parent().remove_child(n); to.add_child(n)

func _room_light() -> void:
	_probe = ReflectionProbe.new(); _probe.layers = 3; _probe.position = Vector3(1.6, 47.04, 4.9); _probe.size = Vector3(10.4, 3.1, 4.2); _probe.box_projection = true; _probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED; _probe.enable_shadows = false; _probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.max_distance = 30.0; _probe.cull_mask = 0xFFFFF & ~4; _probe.blend_distance = 0.1; _probe.origin_offset = Vector3(-0.6, 0.35, 0.3); add_child(_probe)
	for id in panels: if in_room(id): _room_hw.append(panels[id])
	for id in parts: if SystemPlaces.PARTS[id].floor < 49.0 and not SystemPlaces.PARTS[id].has("parent") and id != "door": _room_hw.append(parts[id])
	_room_hw.append(_probe)
	if tower != null and tower.has_method("belongs"):      # what hangs in the two rooms outside: drawn while somebody can see them
		for id in panels: if not in_room(id): tower.belongs(panels[id])
		for id in parts: if not SystemPlaces.PARTS[id].has("parent") and not parts[id] in _room_hw: tower.belongs(parts[id])

# ================================================================== the table's small language
## Text -> something to call. Runs on the present Building; v, room and game are known.
func expression(t: String) -> Callable:
	if not _ex.has(t):
		var e := Expression.new()
		if e.parse(t, ["v", "room", "game"]) != OK: push_error("room: %s: %s" % [t, e.get_error_text()]); return Callable()
		_ex[t] = e
	var ex: Expression = _ex[t]
	return func(v: Variant = null) -> Variant:
		var r: Variant = ex.execute([v, self, Game], b, true)
		if ex.has_execute_failed(): push_error("room: %s: %s" % [t, ex.get_error_text()])
		return r

func pick(c: Variant, yes: Variant, no: Variant) -> Variant: return yes if c else no

## The torch throws real shadows downstairs; nothing else there needs them, so they are only made while it is in the hand.
func torch(on: bool) -> void:
	for id in panels:
		if not in_room(id): continue
		for mi in panels[id].find_children("*body", "MeshInstance3D", true, false): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ================================================================== every frame
func _process(dt: float) -> void:
	_clock += dt; _poll -= dt
	if _poll <= 0.0: _poll = 0.2; _tick_slow()
	_things_move(dt); _tubes(dt)
	if not _inside: return
	for m in ["mimic", "ribbon", "leds"]: (mats.get_mat(m) as ShaderMaterial).set_shader_parameter("clock", fmod(_clock, 600.0))
	for f in _fans:
		var goal := 0.0
		if f[1] == "gen": goal = b.gen_hz / 50.0
		elif b.live(f[1]): goal = 1.0 + clampf((b.rack_temp - 24.0) / 16.0, 0.0, 1.0) * 0.6
		f[3] = move_toward(f[3], goal, dt * (0.7 if goal > f[3] else 0.35)); if f[3] > 0.001: f[0].rotate_object_local(Vector3.BACK, f[2] * f[3] * dt)
	if _engine != null:
		var k := clampf(b.gen_hz / 50.0, 0.0, 1.0); var rough := 1.0 if b.gen in [Building.Gen.CRANK, Building.Gen.WARM] else 0.35
		_engine.position = Vector3(sin(_clock * 157.0), sin(_clock * 119.0 + 1.0), sin(_clock * 143.0 + 2.0)) * 0.0011 * k * rough; _engine.rotation.x = sin(_clock * 97.0) * 0.0016 * k * rough
	var air: ShaderMaterial = mats.get_mat("ribbon"); var now: float = air.get_shader_parameter("blow") if air.get_shader_parameter("blow") != null else 1.0; air.set_shader_parameter("blow", move_toward(now, 1.0 if cooling_runs() else 0.0, dt * 0.45))

func cooling_runs() -> bool: return b.live("cooling") and b.knobs.get("cooling_on", true) and not b.faults.has("cooling")

func _tick_slow() -> void:
	if b == null: return
	HwLamp.test_all = b.lamp_test > 0.0
	for q in _lit: q[0].set_lit(q[1].call(null))
	_watch(); _see(); HwKit.near_lamp(get_tree(), parts.torch.beam.visible or b.emergency_lights() or tower != null and tower.get("glow") != null and tower.glow.lamp.visible and tower.glow.lamp.shadow_enabled)
	for id in things: if SystemPlaces.THINGS[id].kind == "touch": things[id].prompt = SystemPlaces.THINGS[id].words[1 if state[SystemPlaces.THINGS[id].key] else 0]
	if not _inside: return
	_show_leds()
	for id in things: if SystemPlaces.THINGS[id].kind == "module": things[id].prompt = module_words(id.trim_prefix("bay_"))

func _show_leds() -> void:
	var on := PackedFloat32Array(); on.resize(32)
	for s in SystemPlaces.SLOTS: on[SystemPlaces.SLOTS[s]] = [0.0, 2.0, 1.0, 3.0, 0.0, 2.0][b.servers[s].state] if b.live(Building.SERVERS[s][1]) else 0.0
	for i in 5: on[12 + i] = 1.0 if b.live("radio_main") else 0.0
	mats.get_mat("leds").set_shader_parameter("on", on)
	var gen: bool = b.gen_volts > 180.0; var m := [b.mains, b.mains and b.main_breaker, b.board.MAIN, b.board.MAIN, gen, b.board.ESS, b.board.ESS, b.live("ups_in"), b.ups_on and b.ups_kwh > 0.0, b.board.UPS, b.board.MAIN, b.board.ESS, b.board.UPS, b.board.MAIN and not b.on_gen, gen and b.on_gen, false]
	mats.get_mat("mimic").set_shader_parameter("on", PackedFloat32Array(m.map(func(x: Variant) -> float: return 1.0 if x else 0.0)))

## Alarms the building does not know: smoke and the open door.
func _watch() -> void:
	if door_open(): raise("door", WORDS.door, "info")
	else: clear("door")
	var burning: bool = state.fire != "" or not smelling.is_empty()
	if burning: raise("fire", WORDS.fire, "warning")
	else: clear("fire")

## Draws only what can be seen: the room is a closed box unless its door is open or the player is in it.
func _see() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null; var p := to_local(cam.global_position) if cam != null else Vector3(0, 46, 5)
	if _filming: return
	_down = p.y < FAR_FLOOR; var into: bool = _down and (p.z > 2.88 or parts.door.open_k > 0.0 or parts.door.opened)
	if into == _inside and _room_hw[0].visible == into: return
	_inside = into
	for n in _room_hw: n.visible = into
	if into: _probe_key = ""

## For one picture of the security camera (tower/interior/cameras.gd): the room as it is now, with its lamps on or off.
func film(on: bool) -> void:
	if on == _filming: return
	_filming = on
	for n in _room_hw: if n != _probe: n.visible = on or _inside
	if on and not _inside: _shine(); _show_leds()

# ------------------------------------------------------------------ light downstairs
## Three tubes on the breaker "Radar room lights" and a switch by the door. They need a moment, and one of them needs two tries.
func _tubes(dt: float) -> void:
	var live: float = 1.0 if state.room_light and b.live("radar_lights") else 0.0
	if live > 0.0 and systems != null and systems.has_method("power") and systems.power("radar") > 0.02: live = maxf(live * systems.power("radar"), 0.02)
	_start = _start + dt if live > 0.0 else 0.0
	var goal := live
	if _start < 1.1 and live > 0.0: goal = live * ([0.0, 0.55, 0.05, 0.0, 0.7, 0.1, 0.85, 0.9, 1.0, 0.95, 1.0][mini(int(_start * 10.0), 10)] if _light.x < 1.0 or _start < 0.2 else 1.0)
	_light.x = move_toward(_light.x, goal, dt * 14.0); _light.y = move_toward(_light.y, 1.0 if b.emergency_lights() else 0.0, dt / (0.45 if b.emergency_lights() else 0.8))
	if not _inside: return
	var sky := _shine()
	var key := "%d %d %d" % [roundi(_light.x * 3.0), roundi(_light.y * 2.0), roundi(sky.y * 3.0)]
	if key != _probe_key:
		_probe_t += dt
		if _probe_t > 0.35 or _probe_key == "": _probe_key = key; _probe_t = 0.0; _probe.max_distance = 30.0 + randf()
	else: _probe_t = 0.0

## Puts the light of this moment on everything in the room; returns the daylight.
func _shine() -> Vector3:
	var sky := Vector3(0.6, 0.7, 0.8)
	if tower != null and tower.get("mats") != null: var any: Variant = tower.mats.inner.values()[0].get_shader_parameter("sky_l"); if any is Vector3: sky = any
	mats.light(sky, Vector3(0.97, 0.985, 0.94) * 0.95 * _light.x, Vector3(0.86, 0.94, 1.0) * 0.85 * _light.y)
	mats.shine("lamp", 0.02 + 2.6 * _light.x); mats.shine("emerg", 5.0 * _light.y); mats.shine("sky", clampf((sky.x + sky.y + sky.z) * 0.5, 0.0, 2.5)); mats.shine("led_green", 1.6)
	mats.get_mat("print").set_shader_parameter("shine", 0.55)
	return sky

# ------------------------------------------------------------------ things that take time
func _things_move(dt: float) -> void:
	if state.shades_way != 0:
		if not b.live("blinds"): put("shades_way", 0)
		else:
			_shade = clampf(_shade - state.shades_way * dt / 9.0, 0.0, 1.0)
			if systems != null and systems.has_method("move_shades"): systems.move_shades(_shade)
			elif tower != null and tower.has_method("set_blind"): for i in 8: tower.set_blind(i, _shade)
			if (state.shades_way > 0 and _shade <= 0.0) or (state.shades_way < 0 and _shade >= 1.0): put("shades_way", 0)
	if state.washer:
		_wash_t -= dt; if _wash_t <= 0.0: put("washer", false)
	if _wipe_t >= 0.0:
		_wipe_t -= dt
		if _wipe_t < 0.0:
			if _wiped and int(b.knobs.wipers) == 1: b.set_knob("wipers", 0)
			_wiped = false
	if real_lift != null:
		state.lift_called = real_lift.queue.has(&"11") or real_lift.to == &"11"; state.lift_floor = real_lift.number()
	elif state.lift_called:
		if b.live("lift"):
			_lift_t += dt
			if _lift_t > 1.15: _lift_t = 0.0; state.lift_floor += 1; if state.lift_floor >= LIFT_TOP: put("lift_called", false); fx.ding("lift_plate"); _toast("The lift is here. It waits until your break.")
	elif state.lift_floor >= LIFT_TOP and b.live("lift"):
		_lift_t += dt; if _lift_t > 45.0: _lift_t = 0.0; state.lift_floor = 3          # somebody else calls it

# ================================================================== what the switches do
func put(key: String, v: Variant) -> void:
	if state.get(key) == v: return
	state[key] = v
	match key:
		"kettle": if v and not b.live("sockets"): _toast("The kettle has no electricity. Look at the breaker \"Kitchen and sockets\" downstairs.")
		"microwave": if v and not b.live("sockets"): state.microwave = false; _toast("The microwave has no electricity.")
		"music": if v and not b.live("sockets"): state.music = false; _toast("The radio has no electricity.")
		"room_light": if v: _start = 0.0
	state_changed.emit(key, state[key])

func set_kettle(v: bool) -> void: put("kettle", v)
func push(key: String) -> void:
	if key != "washer": return
	if not b.board.MAIN: _toast("The washer pump has no electricity."); return
	put("washer", true); _wash_t = 2.2; _wipe_t = 7.5
	if int(b.knobs.wipers) == 0: _wiped = true; b.set_knob("wipers", 1)

## way: 1 up, -1 down, 0 stop. They keep moving until they arrive or somebody presses Stop.
func move_shades(way: int) -> void:
	if way != 0 and not b.live("blinds"): _toast("The sun shades have no electricity. Their breaker is downstairs."); return
	if way != 0 and tower != null and tower.get("blinds") is Array and not tower.blinds.is_empty():
		var sum := 0.0; var any := false
		for q in tower.blinds: if q is Dictionary and q.has("goal"): sum += float(q.goal); any = true
		if any: _shade = sum / tower.blinds.size()
	put("shades_way", way)

func cab_generator(v: bool) -> void: b.set_gen_mode("RUN" if v else "AUTO")
func reset_part(id: String) -> void:
	if id == "cooling": b.fix_part("filter")
	b.fix_part(id); b.note("Reset pressed: %s" % {"radio_main": "main transmitter", "radio_stby": "standby transmitter", "cooling": "cooling"}.get(id, id))

func release_door() -> void: if tower != null and tower.has_method("open_door"): tower.open_door(not tower.door_open)
func door_open() -> bool: return tower != null and tower.get("door_open") == true
func call_lift() -> void:
	if real_lift != null: real_lift.call_to(&"11"); return
	if not b.live("lift"): _toast("The lift has no electricity. Take the stairs."); return
	if state.lift_floor >= LIFT_TOP: _toast("The lift is already here. It waits until your break."); return
	_lift_t = 0.0; put("lift_called", true)
func lift_words() -> String:
	if real_lift != null: return real_lift.words(&"11")
	if not b.live("lift"): return "The lift has no electricity"
	if state.lift_called: return "The lift is coming: floor %d of %d" % [state.lift_floor, LIFT_TOP]
	return "The lift is here" if state.lift_floor >= LIFT_TOP else "The lift is on floor %d. Press to call it" % state.lift_floor

# ------------------------------------------------------------------ crash and fire
func set_crash(v: bool) -> void:
	if v == state.crash: return
	put("crash", v); b.note("Crash alarm %s" % ("given" if v else "switched off"))
	if not v: _toast("Crash alarm off."); return
	var em: Aircraft = null
	for ac in Sim.aircraft: if ac.emergency != "" and ac.emergency != "radio": em = ac
	_toast("Crash alarm. Fire station: " + Sim.alert_rescue(em), "warn")
func crash_words() -> String: return "Crash alarm is ON. Twist it to switch the siren off" if state.crash else "Crash alarm. Press for a crash or a fire on the airfield: siren, station doors, fire engines"

func set_fire(id: String, v: bool) -> void:
	if state.fire != "": v = false          # it rings already: every call point says "put the glass back", so each of them ends it
	put("fire", id if v else ""); b.note("Fire alarm %s" % ("pressed" if v else "reset"))
	if v: _toast("Fire alarm in the tower. The bells ring until you put the glass back.", "warn")
func fire_words() -> String: return "Fire alarm is ringing. Put the glass back to stop the bells" if state.fire != "" else "Fire alarm. Press the glass if something burns in the tower"
func smoke(id: String, on: Variant = null) -> Variant:
	if on == true: smelling[id] = true
	elif on == false: smelling.erase(id)
	return "red" if smelling.has(id) else ("red" if state.fire != "" else "off")
func bells() -> bool:
	if state.fire != "" or not smelling.is_empty(): return true
	var w: Variant = systems.get("works") if systems != null else null; return w != null and w.fire.alarm != "" and not w.fire.silent

# ------------------------------------------------------------------ alarm windows
func raise(id: String, text: String, level := "warning") -> void:
	if own.has(id): return
	own[id] = {"text": text, "level": level, "t": _clock, "ack": false}
func clear(id: String) -> void: own.erase(id)
func acknowledge() -> void:
	b.acknowledge(); for a in own.values(): a.ack = true
func _all(id: String) -> Array: return SystemPlaces.ALARM_WINDOWS[id].alarms.filter(func(a: String) -> bool: return b.alarms.has(a) or own.has(a))
func _one(a: String) -> Dictionary: return b.alarms[a] if b.alarms.has(a) else own[a]
func window(id: String) -> String:
	if not b.live("alarms"): return "off"
	var c: String = SystemPlaces.ALARM_WINDOWS[id].color; var on := false; var fresh := false
	for a in _all(id): on = true; fresh = fresh or (not _one(a).ack and _one(a).level != "info")
	return (c + " blink" if fresh else c) if on else "off"
func window_words(id: String) -> String:
	if not b.live("alarms"): return "The alarm panel has no electricity"
	var now := _all(id); if now.is_empty(): return ALL_FINE[id]
	var a: String = now[-1]; if WORDS.has(a) and not b.alarms.has(a): return WORDS[a]
	if systems != null and systems.get("works") != null and not systems.works.find(a).is_empty() and systems.works.words(a) != "": return systems.works.words(a)
	var t := TowerSystems.advice(a) if ResourceLoader.exists("res://systems/systems.gd") else ""
	return t if t != "" else WORDS.get(a, _one(a).text)
func unacknowledged() -> bool:
	if not b.live("alarms"): return false
	for a in b.alarms.values() + own.values(): if not a.ack and a.level != "info": return true
	return false

# ------------------------------------------------------------------ airfield lights by hand
func _suggested() -> Dictionary:
	if Sim.wx == null or not ResourceLoader.exists("res://panels/lighting.gd"): return {"rwy": 3, "als": 3, "papi": 4, "twy": 2, "rabbit": true, "stopbars": true, "apron": true, "beacon": true}
	return load("res://panels/lighting.gd").suggested()
func light(key: String, sub := "") -> Variant:
	var l := Game.lighting; if l.is_empty(): return true if key in ["auto", "stopbars", "rabbit", "beacon"] else 0
	if key == "auto": return l.get("auto", true)
	if l.get("auto", true): return _suggested()[key]
	return l[key][sub] if sub != "" else l[key]
## Whoever turns a knob takes over from the computer; everything else stays as it is at that moment.
func set_light(key: String, v: Variant, sub := "") -> void:
	if key == "auto":
		if all_full: all_full = false
		Game.set_lighting("auto", bool(v)); return
	_by_hand(); Game.set_lighting(key, v, sub)
func _by_hand() -> void:
	if not Game.lighting.get("auto", true): return
	var s := _suggested()
	for pair in Game.lighting.rwy: for k in ["rwy", "als", "papi"]: Game.lighting[k][pair] = s[k]
	for k in ["twy", "rabbit", "stopbars", "apron", "beacon"]: Game.lighting[k] = s[k]
	Game.set_lighting("auto", false)
func set_all_full(v: bool) -> void:
	if v == all_full: return
	all_full = v
	if v:
		_before_full = Game.lighting.duplicate(true); _by_hand()
		for pair in Game.lighting.rwy: for k in ["rwy", "als", "papi"]: Game.lighting[k][pair] = 5
		for k in ["rabbit", "apron", "beacon"]: Game.lighting[k] = true
		Game.set_lighting("twy", 5); b.note("All airfield lights full"); _toast("Every light on the airfield is at full power.")
	elif not _before_full.is_empty():
		for k in _before_full: Game.lighting[k] = _before_full[k]
		Bus.lighting_changed.emit(Game.lighting); _before_full = {}; _toast("Airfield lights are back to where they were.")
func light_words(pair: String) -> String:
	if not b.airfield_light(pair): return "no electricity, the lights are dark"
	var v := int(light("rwy", pair)); return "lights off" if v == 0 else "lights at step %d of 5" % v

# ------------------------------------------------------------------ meters and lamps
func supply_hz() -> float: return b.gen_hz if b.on_gen else (50.0 + 0.04 * sin(_clock * 0.31) if b.mains_volts > 180.0 else 0.0)
func text(id: String) -> String:
	match id:
		"mains_volts": return "%d volts" % roundi(b.mains_volts)
		"mains_amps": return "%d amps" % roundi(b.load_kw.MAIN * 1.55)
		"supply_hz": return "%.1f, it should be 50" % supply_hz()
		"load_main": return "%.0f of %.0f kilowatts" % [b.load_kw.MAIN, Building.MAINS_LIMIT]
		"load_ess": return "%.0f kilowatts, the generator can give %.0f" % [b.load_kw.ESS, Building.GEN_LIMIT]
		"load_ups": return "%.1f kilowatts" % b.load_kw.UPS
		"gen_speed": return "%d turns a minute, it runs at 1500" % roundi(b.gen_hz * 30.0)
		"gen_volts": return "%d" % roundi(b.gen_volts)
		"gen_temp": return "%d degrees" % roundi(b.gen_temp)
		"gen_fuel": return "%d litres, enough for %.0f hours" % [roundi(b.fuel), b.fuel / Building.FUEL_LPH]
		"supply_volts": return "%d volts from the %s" % [roundi(b.gen_volts if b.on_gen else b.mains_volts), "generator" if b.on_gen else "mains"]
	return ""
func gen_word() -> String: return "green" if b.gen == Building.Gen.RUN else ("green blink" if b.gen in [Building.Gen.CRANK, Building.Gen.WARM, Building.Gen.COOL] else "off")
func battery_words() -> String:
	if not b.ups_on: return "The batteries are switched off"
	return "%s %s left" % ["The computers run on the batteries." if b.on_battery() else "The batteries are ready.", HwKit.many(roundi(minf(b.ups_minutes(), 999.0)), "minute")]

# ------------------------------------------------------------------ computers
func server_light(id: String) -> String:
	if not b.live(Building.SERVERS[id][1]): return "off"
	return ["off", "amber blink", "green", "red", "red blink", "blue blink"][b.servers[id].state]
func dead(id: String) -> bool: return b.faults.has(id + "_dead")
func server_words(id: String) -> String:
	var n: String = Building.SERVERS[id][0]; var rack: String = Building.CIRCUITS[Building.SERVERS[id][1]][0]
	if not b.live(Building.SERVERS[id][1]): return "%s is dark: %s has no electricity" % [n, rack]
	match b.servers[id].state:
		Building.Srv.OFF: return "%s is switched off. Press to start it" % n
		Building.Srv.BOOT: return "%s is starting, %s left" % [n, HwKit.many(maxi(1, ceili(Building.SERVERS[id][2] - b.servers[id].t)), "second")]
		Building.Srv.RUN: return "%s is running. Press to switch it off, hold to restart it" % n
		Building.Srv.HOT: return "%s switched itself off because it is too hot here" % n
		Building.Srv.UPDATE: return "%s is installing new software. Leave it alone" % n
	return "%s is broken. Change it for a spare from the workbench" % n if dead(id) else "%s has stopped. Hold to restart it" % n
func module_words(id: String) -> String:
	var n: String = Building.SERVERS[id][0]
	if dead(id): return ("Push the spare into %s" % n) if parts.has(state.carry) else "%s is broken. Take a spare module from the workbench" % n
	return "%s works, keep the spare for later" % n if parts.has(state.carry) else "%s, %d degrees, %d%% busy" % [n, roundi(b.info[id].temp), roundi(b.info[id].load * 100.0)]
## The spare in the player's hand takes the place of a dead one.
func swap_module(id: String) -> bool:
	if not parts.has(state.carry) or not dead(id): return false
	parts[state.carry].spend(); put("carry", ""); b.faults.erase(id + "_dead"); b.fix_part(id); b.server_switch[id] = true; b.servers[id] = {"state": Building.Srv.BOOT, "t": 0.0}; b.note("Spare module fitted: %s" % Building.SERVERS[id][0]); fx.once("slot", things["bay_" + id].global_position)
	_toast("%s has a new module and is starting." % Building.SERVERS[id][0], "good"); return true

# ------------------------------------------------------------------ radios
func _on_talk(m: Dictionary, on: bool) -> void:
	if m.get("from", "") != "ATC": return
	var p := String(m.get("pos", "")); if on: _talking[p] = true
	else: _talking.erase(p)
func on_air(pos: String) -> bool: return _talking.has(pos) and b.radio(pos).ok
func on_air_words(pos: String) -> String: return ("You are transmitting: pilots hear you" if Game.is_player(pos) else "%s is talking to a pilot" % DESKS[pos]) if on_air(pos) else "Shines while this desk talks to pilots"
func radio_lamp(pos: String) -> String: return "green" if b.radio(pos).ok else ("red blink" if b.live("desk_" + pos.to_lower()) else "off")
func radio_words(pos: String) -> String:
	var r := b.radio(pos); return ("%s talks through the %s radio" % [DESKS[pos], "main" if b.radio_sel[pos] == "MAIN" else "standby"]) if r.ok else "%s cannot talk to pilots. %s" % [DESKS[pos], r.why]
func _tx(sel: String) -> Array: return ["radio_main", "MAIN"] if sel.ends_with("main") else ["radio_stby", "STANDBY"]
## The needle jumps with the voice of whoever is speaking over this transmitter.
func tx_power(sel: String) -> float:
	var q := _tx(sel); if not b.live(q[0]) or b.faults.has(q[0]): return 0.0
	for p in _talking: if String(b.radio_sel.get(p, "")) == q[1]: return 44.0 + 7.0 * sin(_clock * 9.0) * sin(_clock * 23.0 + 1.0) + 3.0 * sin(_clock * 41.0)
	return 0.0
func tx_words(sel: String) -> String:
	var q := _tx(sel); if not b.live(q[0]): return "This transmitter has no electricity"
	if b.faults.has(q[0]): return "This transmitter has failed. Press Reset"
	return "Output %d watts" % roundi(tx_power(sel)) if tx_power(sel) > 0.0 else "Silent: nobody is talking over it"
func tx_lamp(sel: String, pos: String) -> String:
	var q := _tx(sel); if String(b.radio_sel[pos]) != q[1] or not b.live(q[0]): return "off"
	return "green fast" if _talking.has(pos) else "green"
func tx_desk_words(sel: String, pos: String) -> String: return "%s %s this transmitter" % [DESKS[pos], "uses" if String(b.radio_sel[pos]) == _tx(sel)[1] else "does not use"]

func _toast(t: String, kind := "info") -> void: Bus.toast.emit(t, kind)
