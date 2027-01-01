class_name MachineRooms
extends Node3D
## The machines of the server hall, telecom room and battery room (level 10), of the plant hall and the workshop (basement), and the remote board in
## the radar room (level 11). Built from places.gd (tools/make_machines.py); what the switches do runs on systems/machines/works.gd.
##
##   setup(building, tower)            once, by floors/floors.gd. It finds TowerSystems by itself and follows every new shift
##   show_level(id)                    "10" | "B" | "11" | ...: only the machines of that level are in the world, the rest costs nothing
##   status()                          one line for every machine, see TowerWorks.status()
##   technician_can(kind)              can somebody be sent for this trouble (or for this status id)?
##   send_technician(kind, who, skill) sends them, skill 0..1. Seconds until it is repaired, -1 when nobody can go
##   controls["r_line"], lamps["oil"], things["spare_card"]
## Something to carry (a spare card, a new battery) shares SystemRoom's rule: one thing at a time. TowerWorks.hand says what it is.

const DIR := "res://assets/machines/"
const PLANT := Vector3(1.0 / 2.0, 1.0 / 5.0, 1.0 / 3.0)      ## baked boards store their light in other units than the switches
const HAND := Vector3(0.17, -0.27, -0.52)
const CARRY := "works"
const LEVELS := {"10": 41.2, "B": -36.0, "11": 45.5}
const COOL := Vector3(0.88, 0.95, 1.0) * 0.80
const WARM := Vector3(1.0, 0.93, 0.80) * 0.80

static var it: MachineRooms

var sys: Node                            ## TowerSystems
var works: TowerWorks
var tower: Node3D
var level := "12"
var halls := {}                          ## level -> Node3D; only the one the player is on is in the tree
var panels := {}
var controls := {}
var lamps := {}
var things := {}
var parts := {}                          ## id -> {node, home, kind, ...}
var mats := SystemMaterials.new()        ## lit by the ceiling lamps of the lower floors
var mats_up := SystemMaterials.new()     ## lit like the radar room, by the tower
var held := {}                           ## "card" | "battery" -> Node3D
var fx: MachineFx
var _ex := {}
var _lit: Array = []                     ## [Hw, Callable, level]
var _fans: Array = []                    ## [node, Callable, axis, speed, now, level]
var _moves: Array = []                   ## [part, way, 0..1]: cards and drawers on their way
var _poll := 0.0
var _hand := Transform3D.IDENTITY
var _clock := 0.0

func setup(_building: Building, tower_: Node3D, systems: Node = null) -> MachineRooms:
	name = "Machines"; tower = tower_; sys = systems; it = self
	for m in [mats, mats_up]: m.get_mat("body"); (m.get_mat("print") as ShaderMaterial).set_shader_parameter("atlas", load(DIR + "atlas.png")); (m.get_mat("print_gloss") as ShaderMaterial).set_shader_parameter("atlas", load(DIR + "atlas.png")) if m.inner.has("print_gloss") else null
	for m in [HwKit.body(), HwKit.printing(), HwKit.digits()]: mats.inner["hw_%d" % mats.inner.size()] = m.duplicate(); mats.inner.values()[-1].set_meta("of", m)
	for l in LEVELS: var h := Node3D.new(); h.name = "Level" + l; halls[l] = h
	for id in MachinePlaces.PANELS: _panel(id, MachinePlaces.PANELS[id])
	for id in MachinePlaces.CONTROLS: _control(id, MachinePlaces.CONTROLS[id])
	for id in MachinePlaces.LAMPS: _lamp(id, MachinePlaces.LAMPS[id])
	for id in MachinePlaces.THINGS: _thing(id, MachinePlaces.THINGS[id])
	_many(); _solids()
	for id in panels: HwKit.merge_prints(panels[id]); if MachinePlaces.PANELS[id].level != "11": _own_light(panels[id])
	fx = MachineFx.new(); fx.setup(self); add_child(fx)
	return self

func _ready() -> void:
	if tower != null and tower.get("mats") != null: for n in mats_up.inner: tower.mats.inner["machines_" + n] = mats_up.inner[n]
	if tower != null and tower.has_method("belongs"): tower.belongs(halls["11"], "radar")
	_follow(); show_level(level)

func _exit_tree() -> void:
	if it == self: it = null
	if is_instance_valid(tower) and tower.get("mats") != null: for n in mats_up.inner: tower.mats.inner.erase("machines_" + n)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: for h in halls.values(): if is_instance_valid(h) and h.get_parent() == null: h.free()

# ================================================================== building it
static func xf(a: Array) -> Transform3D: return SystemPlaces.xf(a)
func _skins(l: String) -> SystemMaterials: return mats_up if l == "11" else mats
func hall(panel: String) -> Node3D: return halls[MachinePlaces.PANELS[panel].level]

func _panel(id: String, d: Dictionary) -> void:
	var n := Node3D.new(); n.name = id; var carried := id.begins_with("held_"); panels[id] = n; n.transform = Transform3D.IDENTITY if carried else xf(d.at)
	if carried: held[id.trim_prefix("held_")] = n; n.visible = false; add_child(n)
	else: halls[d.level].add_child(n)
	var home := {}
	for k in MachinePlaces.PARTS: if MachinePlaces.PARTS[k].panel == id: home[MachinePlaces.PARTS[k].group] = k
	var root: Node = load(DIR + id + ".glb").instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var q := String(mi.name).split("__"); var g := q[0]; var o := MeshInstance3D.new(); o.mesh = mi.mesh; o.name = "%s_%s" % [g.get_slice("-", 1) if "-" in g else "still", q[1]]; o.layers = 2
		o.material_override = _skins(d.level).get_mat(q[1]); o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; o.set_meta("board", true); o.set_meta("moves", true)
		if d.level == "11": o.set_instance_shader_parameter("level", PLANT * Vector3(0.12, 0.45, 0.2)); o.visibility_range_end = 30.0
		elif carried: o.set_instance_shader_parameter("level", PLANT * Vector3(0.0, 0.62, 0.35))
		if home.has(g): _part(home[g], id).node.add_child(o)
		else: n.add_child(o)
	root.free()

func _part(id: String, panel: String) -> Dictionary:
	if parts.has(id): return parts[id]
	var d: Dictionary = MachinePlaces.PARTS[id]; var n := Node3D.new(); n.name = id; n.transform = panels[panel].transform.affine_inverse() * xf(d.at); panels[panel].add_child(n)
	parts[id] = d.duplicate(); parts[id].node = n; parts[id].home = n.transform; parts[id].k = 0.0
	if d.kind in ["fan", "shake"]: _fans.append([n, expression(d.get("on", "house.gen2_word() == \"green\"")), Vector3.UP if d.get("axis", "y") == "y" else (Vector3.RIGHT if d.axis == "x" else Vector3(0, 0, 1)), float(d.get("speed", 20.0)), 0.0, MachinePlaces.PANELS[panel].level, d.kind == "shake"])
	return parts[id]

func _dress(n: Node3D, id: String, d: Dictionary) -> void:
	n.name = id; n.transform = panels[d.panel].transform.affine_inverse() * xf(d.at); panels[d.panel].add_child(n)

func _opts(d: Dictionary) -> Dictionary:
	var o: Dictionary = d.opts.duplicate(true); o.label = d.label
	if MachinePlaces.PANELS[d.panel].level != "11": var l: Array = d.get("level", [0.0, 0.6, 0.3]); o.level = Vector3(l[0], l[1], l[2])
	return o

func _control(id: String, d: Dictionary) -> void:
	var o := _opts(d)
	if d.has("say"): var t := expression(d.say); o.say = func(v: Variant) -> String: return str(t.call(v))
	var h := Hw.make(d.kind, o); _dress(h, id, d); controls[id] = h; h.bind(expression(d.get) if d.get != "" else Callable(), expression(d.set))
	if d.has("hold"): var f := expression(d.hold); h.long_press.connect(func() -> void: f.call(null))
	if d.has("lit"): _lit.append([h, expression(d.lit), MachinePlaces.PANELS[d.panel].level])

func _lamp(id: String, d: Dictionary) -> void:
	var o := _opts(d)
	if d.has("tell"): var f := expression(d.tell); o.tell = func() -> String: return str(f.call(null))
	var l := HwLamp.make(d.kind, o); _dress(l, id, d); lamps[id] = l; l.bind(expression(d.get))

func _thing(id: String, d: Dictionary) -> void:
	var t := Interactable.new(d.what); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(d.size[0], d.size[1], d.size[2]); cs.shape = bx; t.add_child(cs); _dress(t, "touch_" + id, d); things[id] = t
	t.used.connect(func(_p: Variant) -> void: touch(id))

func _many() -> void:
	for id in MachinePlaces.MANY:
		var src: Node3D = panels[id]; var places: Array = MachinePlaces.MANY[id]
		for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", false, false):
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mi.mesh; mm.instance_count = places.size()
			for i in places.size(): mm.set_instance_transform(i, xf(places[i]))
			var o := MultiMeshInstance3D.new(); o.multimesh = mm; o.material_override = mi.material_override; o.layers = 2; o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; o.name = "%s_more_%s" % [id, mi.name]; hall(id).add_child(o)

func _solids() -> void:
	var s := {}
	for l in LEVELS: s[l] = StaticBody3D.new(); s[l].name = "Solid"; s[l].collision_layer = 1; s[l].collision_mask = 0; halls[l].add_child(s[l])
	for q in MachinePlaces.BOXES:
		var l: String = MachinePlaces.PANELS[q[2]].level if MachinePlaces.PANELS.has(q[2]) else "10"
		if String(q[2]).begins_with("held_"): continue
		var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(q[0][0], q[0][1], q[0][2]); cs.shape = bx; cs.transform = xf(q[1]); s[l].add_child(cs)

## The switches of the lower rooms take the light of those rooms and not of the cab.
func _own_light(p: Node3D) -> void:
	var swap := {}
	for m in mats.inner.values(): if m.has_meta("of"): swap[m.get_meta("of")] = m
	for mi in p.find_children("*", "MeshInstance3D", true, false): if swap.has(mi.material_override): mi.material_override = swap[mi.material_override]

## Text -> something to call. Runs on the works of the present shift.
func expression(t: String) -> Callable:
	if not _ex.has(t):
		var e := Expression.new()
		if e.parse(t, ["v", "b", "st", "room"]) != OK: push_error("machines: %s: %s" % [t, e.get_error_text()]); return Callable()
		_ex[t] = e
	var ex: Expression = _ex[t]
	return func(v: Variant = null) -> Variant:
		if works == null or works.b == null: return null
		var r: Variant = ex.execute([v, works.b, works.st, room()], works, true)
		if ex.has_execute_failed(): push_error("machines: %s: %s" % [t, ex.get_error_text()])
		return r

# ================================================================== which shift, which level
func _find() -> Node:
	if is_instance_valid(sys): return sys
	if Game.main != null and "mods" in Game.main: sys = Game.main.mods.get("systems")
	return sys
func room() -> Node: var s := _find(); return s.room if s != null and is_instance_valid(s.room) else null

func _follow() -> void:
	var s := _find(); var w: TowerWorks = s.works if s != null else null
	if w == works or w == null: return
	if works != null and works.sound.is_connected(fx.heard): works.sound.disconnect(fx.heard)
	works = w; works.sound.connect(fx.heard); s.machines = self; _moves.clear()
	for id in parts: parts[id].k = 0.0; parts[id].node.transform = parts[id].home; parts[id].node.visible = true
	for c in controls.values():
		c._grace = 0.0; c.poll(false)
		if c.kind == "mushroom" and not c._read.is_valid(): c.set_value(false, false)      # pulled out again before the shift
	for l in lamps.values(): l.poll()
	for n in held.values(): n.visible = false
	fx.new_shift(); poll()

func show_level(l: Variant) -> void:
	level = str(l)
	if not is_inside_tree(): return
	for k in halls:
		var on: bool = k == level or (k == "11" and level == "12")          # one looks down the stairs from the cab
		if on and halls[k].get_parent() == null: add_child(halls[k]); HwKit.came_back(halls[k])
		elif not on and halls[k].get_parent() == self: remove_child(halls[k])
	light(); fx.level_changed(); _poll = 0.0

func here() -> bool: return level in ["10", "B"]
func status() -> Array: _follow(); return works.status() if works != null else []
func technician_can(kind: String) -> bool: var s := _find(); return s != null and s.trouble.technician_can(kind)
func send_technician(kind: String, who_name := "The technician", skill := 0.6) -> float: var s := _find(); return s.trouble.send_technician(kind, who_name, skill) if s != null else -1.0

# ================================================================== hands
func full_hands() -> bool: var r := room(); return works.hand != "" or (r != null and r.state.carry != "")

func touch(id: String) -> void:
	var d: Dictionary = MachinePlaces.THINGS[id]
	match d.kind:
		"take": _take(d.key, id)
		"card":
			var fresh: bool = works.cards.cards[d.key] == "bad" and works.hand == "card"; works.cards.touch(d.key)
			if fresh: _go("card_" + d.key, 1.4)
		"plug": works.fibre.move_plug(d.key)
		"cells": works.power.swap_battery(int(d.key))
	poll()

func _take(what: String, at: String) -> void:
	if works.hand == what: works.take(""); works.noise("plug", "racks" if what == "card" else "strings")
	elif full_hands(): Bus.toast.emit("Your hands are full. Put the other thing back first.", "info"); return
	else: works.take(what); works.noise("plug", "racks" if what == "card" else "strings"); _hand = things[at].global_transform if things[at].is_inside_tree() else Transform3D.IDENTITY
	if at == "spare_card": _go("card_drawer", 2.6)

func _go(id: String, seconds: float) -> void:
	for m in _moves: if m[0] == id: m[1] = 0.0; return
	_moves.append([id, 0.0, seconds])

func _pose(id: String, t: float) -> void:
	var p: Dictionary = parts[id]; var k := smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(0.62, 1.0, t))
	p.node.transform = p.home * Transform3D(Basis.IDENTITY, Vector3(0, 0, k * float(p.get("out", 0.26))))

func _carried(dt: float) -> void:
	var r := room(); var h: String = works.hand if works != null else ""
	if r != null:
		if h != "" and r.state.carry == "": r.put("carry", CARRY)
		elif h == "" and r.state.carry == CARRY: r.put("carry", "")
	for k in held:
		var n: Node3D = held[k]; var on: bool = k == h; if not on: n.visible = false; continue
		var cam := get_viewport().get_camera_3d(); if cam == null: continue
		var goal := cam.global_transform.orthonormalized() * Transform3D(Basis.from_euler(Vector3(0.18, 0.55 if k == "card" else 0.25, 0.05)), HAND + (Vector3(0.03, -0.17, -0.06) if k == "battery" else Vector3.ZERO))
		if not n.visible or _hand.origin.distance_to(goal.origin) > 1.2: _hand = goal if n.visible or _hand.origin.distance_to(goal.origin) > 1.2 else _hand
		n.visible = true; var e := 1.0 - exp(-dt * 16.0); _hand = Transform3D(_hand.basis.orthonormalized().slerp(goal.basis.orthonormalized(), e), _hand.origin.lerp(goal.origin, e)); n.global_transform = _hand

# ================================================================== alive
func _process(dt: float) -> void:
	_clock += dt; _follow()
	if works == null or works.b == null: return
	_carried(dt); fx.tick(dt)
	if not here() and level != "11": return
	_poll -= dt
	if _poll <= 0.0: _poll = 0.2; poll()
	if not here(): return
	light(); mats.get_mat("leds").set_shader_parameter("clock", _clock)
	for f in _fans:
		if f[5] != level: continue
		f[4] = move_toward(f[4], 1.0 if f[1].call(null) else 0.0, dt / 2.5)
		if f[4] <= 0.0: continue
		if f[6]: f[0].position = parts[String(f[0].name)].home.origin + Vector3(sin(_clock * 91.0), cos(_clock * 83.0), sin(_clock * 71.0)) * 0.0006 * f[4]
		else: f[0].rotate_object_local(f[2], f[3] * f[4] * dt)
	for m in _moves.duplicate():
		m[1] += dt / m[2]; _pose(m[0], minf(m[1], 1.0))
		if m[1] >= 1.0: _moves.erase(m)

## Ceiling light of the floor, the battery lamps when it fails, and never quite black.
func light() -> void:
	if not here(): return
	var r := COOL if level == "10" else WARM; var e := 0.0; var f: Variant = tower.get("floors") if is_instance_valid(tower) else null
	if f != null: r = f.room_color(); e = float(f.get("_battery"))
	elif works != null and works.b != null and not works.b.board.ESS: r = Vector3.ZERO; e = 1.0
	mats.light(Vector3.ZERO, r + Vector3(0.7, 0.8, 1.0) * 0.012, Vector3(0.72, 0.82, 1.0) * e)

func poll() -> void:
	if works == null or works.b == null: return
	for q in _lit: if q[2] == level or (q[2] == "11" and not here()): q[0].set_lit(bool(q[1].call(null)))
	if not here(): return
	var b := works.b
	if level == "10":
		for s in works.fibre.port: for n in [1, 2]: parts["cable_%s_%d" % [s, n]].node.visible = works.fibre.port[s] == n
		var on := PackedFloat32Array(); on.resize(32); on.fill(1.0 if b.board.UPS else 0.0)
		var i := 0
		for s in ["flow", "display", "camera"]: var st: int = b.servers[s].state; on[i] = {Building.Srv.RUN: 1.0, Building.Srv.UPDATE: 1.0, Building.Srv.BOOT: 2.0, Building.Srv.FAULT: 3.0, Building.Srv.HOT: 3.0}.get(st, 0.0); i += 1
		for j in [["radar", 3], ["flight", 4], ["voice", 6], ["display", 7]]: on[j[1]] = 0.0 if not b.live("rack_c") else (3.0 if works.cards.good(j[0]) == 0 else 1.0)
		mats.get_mat("leds").set_shader_parameter("on", on)
	for id in things: if MachinePlaces.PANELS[MachinePlaces.THINGS[id].panel].level == level: things[id].prompt = _prompt(MachinePlaces.THINGS[id])
	fx.look()

func _prompt(d: Dictionary) -> String:
	match d.kind:
		"card": return works.cards.words(d.key)
		"plug": return "%s. Move the plug to the other socket" % works.fibre.words(d.key) if works.fibre.plugged(d.key) else works.fibre.words(d.key)
		"cells": return works.power.string_words(int(d.key)) + (". Fit the new battery" if works.hand == "battery" and works.power.strings[int(d.key)].health <= 0.6 else "")
		"take":
			var n := "card" if d.key == "card" else "battery"
			return "Put the %s back" % n if works.hand == d.key else ("Take a %s %s" % ["spare" if n == "card" else "new", n] if not full_hands() else "Your hands are full")
	return d.what
