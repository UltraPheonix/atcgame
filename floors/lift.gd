class_name TowerLift
extends Node3D
## The lift: one cabin, six stops. Doors stay open for whoever stands in them; without electricity the cabin waits, then lets itself down to the
## nearest floor on its own battery and opens, so nobody is ever trapped. With the fire alarm on it finishes its journey, opens and stays there: a real
## lift does the same, and people take the stairs.
## The cabin really stands on the floor it shows. While it travels its doors are shut and nothing can be seen, so cabin and passenger change
## floors at the start of the journey; hum, display and a little trembling do the rest.
##
##   call_to(level)   from a landing or a button inside          carries()   the player is in it and it moves
##   state: "shut" | "opening" | "open" | "closing" | "moving" | "stuck"      at, to: levels      k: 0..1 of the journey

signal arrived(level: StringName)

const STOPS: Array[StringName] = [&"11", &"10", &"9", &"8", &"7", &"B"]
const NUMBER := {&"11": 11, &"10": 10, &"9": 9, &"8": 8, &"7": 7, &"B": 0}
const DOORS_S := 1.4
const STAYS := 9.0              ## s with open doors before an empty cabin shuts them
const RESCUE := 5.0             ## s without electricity until the battery takes over
const CAR := Rect2(-5.80, 4.24, 1.29, 1.40)
const DOORWAY := Rect2(-5.62, 3.66, 0.94, 0.95)

var f: TowerFloors
var car := Node3D.new()
var at: StringName = &"11"
var to: StringName = &""
var state := "shut"
var doors := 0.0                ## 0 shut .. 1 open
var k := 0.0
var secs := 7.0
var queue: Array[StringName] = []
var rides := 0
var buttons := {}               ## level -> Hw
var calls := {}                 ## level -> Hw
var _from: StringName = &"11"
var _wait := 0.0
var _with := false              ## the player is inside
var _leaves: Array = []         ## [node, closed place, slides by, landing?]
var _show: Array[Label3D] = []
var _way: Array[MeshInstance3D] = []
var _hum: AudioStreamPlayer3D
var _burns := false             ## the fire alarm rang a moment ago
var _was_live := true

func setup(floors: TowerFloors) -> void: f = floors; name = "Lift"

static func _at(n: String) -> Transform3D: return TowerLayout.xf(FloorLayout.F.lift.SPOTS[n][0])

func _ready() -> void:
	car.name = "Car"; add_child(car); car.add_child(f.shown.car); f.lit(f.shown.car, Vector3.ONE); f.colliders(FloorLayout.F.lift.BOXES, "car", car)
	var half: float = 0.46
	for q in [["door", "door_l", -half], ["door", "door_r", half], ["land", "land_l", half], ["land", "land_r", -half]]:
		var b := AnimatableBody3D.new(); b.sync_to_physics = false; b.collision_layer = 1; b.collision_mask = 0; b.transform = _at(q[1]); var look: Node3D = f.shown[q[0]].duplicate(); b.add_child(look); f.lit(look, Vector3(0.05, 0.55, 0.05))
		var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(0.46, 2.1, 0.03); cs.shape = s; cs.position = Vector3(0.23, 1.05, 0); b.add_child(cs)
		(car if q[0] == "door" else self as Node3D).add_child(b); _leaves.append([b, b.transform, float(q[2]), q[0] == "land"])
	for l in STOPS: buttons[l] = _button("btn_" + l, l, "white", "Level %s: %s" % [l, f.NAMES[l].trim_prefix("the ")] if l != &"B" else "Basement: plant hall", "go there", func() -> void: call_to(l))
	_button("btn_open", "<>", "green", "Doors", "open them", open)
	_button("btn_bell", "!", "amber", "Bell", "call for help", _bell)
	_display(car, _at("car_display"), 0.052); _display(car, _at("car_over"), 0.052)
	for l in STOPS:
		if FloorLayout.F[f.FILES[l]].SPOTS.has("lift_over"): _display(f.roots[l], f.spot(l, "lift_over"), 0.060)
		if FloorLayout.F[f.FILES[l]].SPOTS.has("call"):
			var h := Hw.make("button", {"label": "", "cap": "", "color": "white", "plate": false, "what": "The lift", "action": "call it", "say": func(_v: Variant) -> String: return words(l)}); h.name = "call_" + l; f.roots[l].add_child(h); h.transform = f.spot(l, "call"); h.bind(Callable(), func(v: Variant) -> void: if v: call_to(l)); calls[l] = h
	_hum = AudioStreamPlayer3D.new(); _hum.stream = f.things.sound("lift_hum", true); _hum.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"; _hum.volume_db = -60.0; _hum.unit_size = 2.0; _hum.max_distance = 14.0; car.add_child(_hum); _hum.position = Vector3(-5.15, 2.2, 4.9)
	reset()

func _button(n: String, cap: String, color: String, what: String, action: String, does: Callable) -> Hw:
	var h := Hw.make("button", {"label": "", "cap": cap, "color": color, "plate": false, "what": what, "action": action}); h.name = n; car.add_child(h); h.transform = _at(n); h.scale = Vector3.ONE * 0.92
	h.bind(Callable(), func(v: Variant) -> void: if v: does.call()); return h

func _display(parent: Node3D, where: Transform3D, tall: float) -> void:
	var l := Label3D.new(); l.font = load("res://assets/fonts/B612Mono-Bold.ttf"); l.font_size = 96; l.pixel_size = tall / 70.0; l.outline_size = 0; l.shaded = false; l.double_sided = false; l.modulate = Color(1.9, 0.62, 0.16); l.text = "11"; l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.layers = 2; parent.add_child(l); l.transform = where * Transform3D(Basis(), Vector3(0.022, 0, 0.002)); _show.append(l)
	var m := MeshInstance3D.new(); var p := PrismMesh.new(); p.size = Vector3(0.026, 0.026, 0.001); m.mesh = p; var u := StandardMaterial3D.new(); u.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; u.albedo_color = Color(1.9, 0.62, 0.16); m.material_override = u; m.layers = 2
	parent.add_child(m); m.transform = where * Transform3D(Basis(), Vector3(-0.052, 0, 0.002)); m.visible = false; _way.append(m)

func reset() -> void:
	if _with and state in ["moving", "stuck"]: _with = false
	at = &"11"; to = &""; _from = &"11"; state = "shut"; doors = 0.0; k = 0.0; queue.clear(); _wait = 0.0; car.position = Vector3(0, f.FLOOR[at], 0); _burns = false; _place_leaves(); _tell()

# ------------------------------------------------------------------ questions
static func live() -> bool: return Game.building == null or Game.building.live("lift")
## Fire alarm somewhere in the tower, also while the bells are silenced.
static func fire() -> bool:
	var q := _room(); if q == null: return false
	if q.state.get("fire", "") != "" or not q.smelling.is_empty(): return true
	var w: Variant = q.systems.get("works") if q.systems != null else null; return w != null and w.fire.alarm != ""
static func _room() -> Node3D:
	var q: Variant = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null
	return q.room if q != null and q.get("room") is Node3D and is_instance_valid(q.room) else null
## What is written at the call button.
func words(l: StringName) -> String:
	if not live(): return "The lift has no electricity. Take the stairs"
	if fire(): return "Fire alarm: the lift stays where it is. Take the stairs"
	if at == l and state in ["open", "opening"]: return "The lift is here. Walk in"
	if queue.has(l) or to == l or at == l and state == "closing": return "The lift is coming"
	return "The lift. Press to call it"
func carries() -> bool: return _with and state in ["moving", "stuck"]
func inside() -> bool: return _feet(CAR, at)
## Somebody stands in the doorway of the floor where the cabin is.
func blocked() -> bool: return _feet(DOORWAY, at)
func _feet(r: Rect2, l: StringName) -> bool:
	if Game.player == null: return false
	var p: Vector3 = f.to_local(Game.player.global_position); return absf(p.y - f.FLOOR[l]) < 1.2 and r.has_point(Vector2(p.x, p.z))
static func seconds(a: StringName, b: StringName) -> float: return clampf(5.4 + 0.65 * absf(NUMBER[a] - NUMBER[b]), 6.0, 10.0)
## The number it shows: the floor it passes now.
func number() -> int: return NUMBER[at] if state not in ["moving", "stuck"] else roundi(lerpf(NUMBER[_from], NUMBER[to], smoothstep(0.0, 1.0, k)))

# ------------------------------------------------------------------ orders
func call_to(l: StringName) -> void:
	if not live():
		if l == at and state == "shut" and inside(): open(); return
		_toast("The lift has no electricity. Take the stairs."); return
	if fire():
		if l == at and state in ["shut", "closing"]: open()
		_toast("Fire alarm: the lift stays where it is. Take the stairs."); return
	if l == at and state in ["shut", "open", "opening", "closing"]: open(); return
	if not queue.has(l) and l != to: queue.append(l)
	if state == "open": _wait = maxf(_wait, STAYS - 1.2)
	_tell()

func open() -> void:
	if state in ["shut", "closing"]: state = "opening"; _noise("lift_door")
	elif state == "open": _wait = 0.0

func _bell() -> void:
	_noise("ding"); f.get_tree().create_timer(0.35).timeout.connect(_noise.bind("ding"))
	_toast("Reception: we hear you. %s" % ("The lift lowers itself in a moment, then the doors open." if state == "stuck" else "The lift is fine, press a floor."))

func _toast(t: String) -> void: Bus.toast.emit(t, "info")
func _noise(n: String) -> void: f.things.play(n, car.to_global(Vector3(-5.15, 1.6, 4.4)))

# ------------------------------------------------------------------ moving
func _physics_process(dt: float) -> void:
	if _with and state in ["moving", "stuck"] and not inside(): _with = false      # he went to a desk with a key
	if live() != _was_live: _was_live = live(); _tell()
	var burns := fire()
	if burns != _burns:
		_burns = burns; _wait = 0.0
		if burns: queue.clear()
		_tell()
	if state in ["open", "opening", "closing"]: _sill()
	match state:
		"shut":
			if inside() or burns and live(): open()
			elif not queue.is_empty() and live(): _next()
		"opening":
			doors = move_toward(doors, 1.0, dt / DOORS_S)
			if doors >= 1.0: state = "open"; _wait = 0.0
		"open":
			if live(): _wait += dt
			if live() and not burns and not blocked() and (_wait > STAYS and not inside() or not queue.is_empty() and _wait > 1.6): state = "closing"; _noise("lift_door")
		"closing":
			if blocked() or burns: state = "opening"; _wait = 0.0; return
			doors = move_toward(doors, 0.0, dt / DOORS_S)
			if doors <= 0.0:
				state = "shut"
				if not queue.is_empty() and live(): _next()
		"moving":
			k = minf(1.0, k + dt / secs)
			if not live(): state = "stuck"; _wait = 0.0; _noise("lift_stop")
			elif k >= 1.0: _arrive()
			_tell()
		"stuck":
			_wait += dt
			if live(): state = "moving"
			elif _wait > RESCUE: _rescue()
	var run := state == "moving"; var up: float = smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.90, 1.0, k)) if run else 0.0
	_hum.volume_db = linear_to_db(maxf(up * 0.55, 0.0001)); _hum.pitch_scale = 0.75 + 0.3 * up
	if run != _hum.playing: _hum.playing = run
	if Game.player != null and "shake" in Game.player: Game.player.shake = up * 0.8 if _with else 0.0
	_place_leaves()

func _next() -> void:
	to = queue.pop_front(); if to == at: open(); return
	_from = at; k = 0.0; secs = seconds(_from, to); state = "moving"; _with = inside(); rides += int(_with); _move(to); _tell()

## Cabin and passenger are on the other floor from now on.
func _move(l: StringName) -> void:
	var d := Vector3(0, f.FLOOR[l] - f.FLOOR[at], 0); at = l; car.position.y = f.FLOOR[l]
	if _with: Game.player.shift(d); f._show(l)

func _arrive() -> void:
	k = 1.0; to = &""; state = "opening"; _noise("ding"); _noise("lift_door"); _tell(); _with = false; arrived.emit(at)

## The battery only reaches the nearest floor.
func _rescue() -> void:
	if k < 0.5: _move(_from)
	queue.clear(); _toast("The battery has let the lift down to level %s. Take the stairs." % at if at != &"B" else "The battery has let the lift down to the basement. Take the stairs."); _arrive()

func _place_leaves() -> void:
	var l: StringName = f.level if f.level in STOPS else &"11"
	for q in _leaves:
		var t: Transform3D = q[1]; var o := doors
		if q[3]: t.origin.y += f.FLOOR[l]; o = doors if l == at else 0.0
		t.origin.x += q[2] * smoothstep(0.0, 1.0, o); q[0].transform = t

func _tell() -> void:
	var n := number(); var w := "B" if n < 7 and at == &"B" and state not in ["moving", "stuck"] else ("B" if n <= 0 else str(n)); var way := 0
	if state in ["moving", "stuck"]: way = signi(NUMBER[to] - NUMBER[_from])
	var on := live()      # the numbers glow with the electricity of the lift
	for x in _show: x.text = w; x.visible = on
	for m in _way: m.visible = way != 0 and on; m.rotation.z = 0.0 if way > 0 else PI
	for b in buttons: buttons[b].set_lit(queue.has(b) or to == b)
	for c in calls: calls[c].set_lit(queue.has(c) or to == c)

## Chairs do not roll over the sill: a chair in the shaft would be gone, and one in the doorway would keep the doors open for ever.
func _sill() -> void:
	for c in f.tower.chairs.values():
		if c.position.z > 3.55 and c.position.z < 5.8 and c.position.x > -5.85 and c.position.x < -4.45 and absf(c.position.y - f.FLOOR[at]) < 0.5 and not c.occupied: c.position.z = 3.55; c.velocity.z = minf(c.velocity.z, 0.0)
