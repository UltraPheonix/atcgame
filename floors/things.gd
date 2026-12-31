class_name FloorThings
extends Node3D
## Everything small on the lower floors that can be touched: sliding doors, stairs and ladder, phones, coffee, darts, table football, toy planes,
## tape reels, lockers, clocks and desk lamps. Places come from floors/layout.gd.

const TIPS := ["Say the runway in every take-off and landing clearance. That one word prevents most accidents.", "Look out of the window before you say \"cleared\". The screen can be wrong, the window never is.",
	"When it gets busy, speak slower. You save the time you would lose with \"say again\".", "Behind a heavy jet the air stays rough for two minutes. Use the wake timer.", "Nobody ever got into trouble for a go-around."]
const NUM := [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
const DOOR_STAYS := 7.0

var f: TowerFloors
var doors := {}                 ## "9_big" -> {node, home, slide, open, k, idle, level}
var goals := [0, 0]
var darts: Array[Node3D] = []
var dart_sum := 0
var locker_open := false
var _reels: Array[Node3D] = []
var _hands: Array = []          ## [three hands]
var _busy := {}                 ## toy or table in use
var _locker: Node3D
var _ball: MeshInstance3D
var _players: Array[AudioStreamPlayer3D] = []
var _streams := {}
var _tip := 0

func setup(floors: TowerFloors) -> void: f = floors; name = "Things"

func _ready() -> void:
	for l in f.FILES:
		var d: Dictionary = FloorLayout.F[f.FILES[l]]; var s: Dictionary = d.SPOTS
		for id in d.DOORS: _door(l, id, d.DOORS[id])
		if s.has("stairs"): _stairs(l)
		for n in s:
			if n.begins_with("phone_"): _touch(l, n, "Pick up the phone: " + {"phone_MON_NET": "technician", "phone_MON_POWER": "electrician", "phone_MON_CAM": "the guard", "phone_MON_FIELD": "airport office", "phone_TRAIN": "the instructor"}.get(n, "reception"), Vector3(0.22, 0.07, 0.22), Vector3(0, 0.00, 0), _phone.bind(n))
			elif n.begins_with("coffee"): _touch(l, n, "Make a coffee", Vector3(0.34, 0.46, 0.40), Vector3(0, 0.1, 0), func(p: Node) -> void: if p.has_method("drink_coffee"): p.drink_coffee())
			elif n.begins_with("clock"): _clock(l, n)
			elif n.begins_with("reel_"): var r: Node3D = f.shown.reel.duplicate(); f.roots[l].add_child(r); r.transform = f.spot(l, n); f.lit(r, f.light_at(r.position)); _reels.append(r)
			elif n.begins_with("toy"): _toy(l, n)
		for p in d.LAMPS + d.SHADES:
			if absf(p[1] - f.FLOOR[l]) < 1.9: _box(l, "Desk lamps", Transform3D(Basis(), Vector3(p[0], p[1], p[2])), Vector3(0.24, 0.22, 0.24), Vector3.ZERO, func(_p: Node) -> void: _lamps())
	_touch(&"8", "darts", "Throw a dart", Vector3(0.50, 0.50, 0.08), Vector3.ZERO, func(_p: Node) -> void: _throw())
	_touch(&"8", "football", "Play table football", Vector3(1.34, 0.30, 0.80), Vector3(0, -0.02, 0), func(_p: Node) -> void: _kick())
	_ball = MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.016; sm.height = 0.032; sm.radial_segments = 16; sm.rings = 8; _ball.mesh = sm; _ball.material_override = f.mats.get_mat("plastic_white", false); _ball.layers = 2; f.roots[&"8"].add_child(_ball)
	_ball.transform = f.spot(&"8", "football") * Transform3D(Basis(), Vector3(0.10, -0.074, 0.06)); f.lit(_ball, f.light_at(_ball.position))
	_locker = f.shown.locker.duplicate(); f.roots[&"8"].add_child(_locker); _locker.transform = f.spot(&"8", "my_locker"); f.lit(_locker, f.light_at(_locker.position))
	_box(&"8", "Your locker", Transform3D.IDENTITY, Vector3(0.37, 1.73, 0.05), Vector3(0.185, 0.865, 0), func(_p: Node) -> void: _lock(), _locker)
	_box(&"Roof", "Climb up to the roof", f.spot(&"Roof", "ladder_up"), Vector3(0.6, 2.2, 0.35), Vector3.ZERO, func(_p: Node) -> void: f.climb(true))
	_box(&"Roof", "Climb down to the walkway", f.spot(&"Roof", "ladder_down"), Vector3(0.95, 1.1, 1.1), Vector3.ZERO, func(_p: Node) -> void: f.climb(false))
	reset()

func reset() -> void:
	for d in doors.values(): d.open = false; d.k = 0.0; d.node.transform = d.home
	goals = [0, 0]; _clear_darts()

# ------------------------------------------------------------------ making things
func _box(l: StringName, prompt: String, t: Transform3D, size: Vector3, off: Vector3, does: Callable, parent: Node3D = null) -> Interactable:
	var i := Interactable.new(prompt); var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = size; cs.shape = b; cs.position = off; i.add_child(cs); i.transform = t; (parent if parent != null else f.roots[l]).add_child(i); i.used.connect(does); return i

func _touch(l: StringName, at: String, prompt: String, size: Vector3, off: Vector3, does: Callable) -> Interactable:
	return _box(l, prompt, f.spot(l, at), size, off, does)

func _door(l: StringName, id: String, d: Dictionary) -> void:
	var b := AnimatableBody3D.new(); b.sync_to_physics = false; b.collision_layer = 1; b.collision_mask = 0; b.name = "Door_" + id; var home := TowerLayout.xf(d.at); b.transform = home; f.roots[l].add_child(b)
	var look: Node3D = f.shown["leafw" if d.wide else "leaf"].duplicate(); look.scale.x = d.w / (1.3 if d.wide else 1.0); b.add_child(look); f.lit(look, f.light_at(home.origin + home.basis.z * 0.5))
	var cs := CollisionShape3D.new(); var s := BoxShape3D.new(); s.size = Vector3(d.w, d.h, 0.05); cs.shape = s; cs.position.y = d.h * 0.5; b.add_child(cs)
	var key := String(l) + "_" + id; doors[key] = {"node": b, "home": home, "slide": float(d.slide), "open": false, "k": 0.0, "idle": 0.0, "level": l, "name": d.name}
	doors[key].hand = _box(l, String(d.name), Transform3D.IDENTITY, Vector3(d.w, d.h, 0.14), Vector3(0, d.h * 0.5, 0), func(_p: Node) -> void: push_door(key), b)

func push_door(key: String) -> void:
	var d: Dictionary = doors[key]; d.open = not d.open; d.idle = 0.0; play("slide", d.node.global_position + Vector3.UP); d.hand.prompt = "Close the door" if d.open else d.name

func _stairs(l: StringName) -> void:
	var up: StringName = f.UP.get(l, &""); var down: StringName = f.DOWN.get(l, &""); var t := f.spot(l, "stairs"); if l == &"11": up = &""
	var say := func(to: StringName, way: String) -> String: return "Stairs %s to %s%s" % [way, "level %s: " % to if to != &"B" else "the basement: ", f.NAMES[to].trim_prefix("the ")]
	if up != &"": _box(l, say.call(up, "up"), t, Vector3(0.90, 0.66 if down != &"" else 2.08, 0.16), Vector3(0, 1.75 if down != &"" else 1.04, 0.06), func(_p: Node) -> void: f.walk(up))
	if down != &"": _box(l, say.call(down, "down"), t, Vector3(0.90, 1.42 if up != &"" else 2.08, 0.16), Vector3(0, 0.71 if up != &"" else 1.04, 0.06), func(_p: Node) -> void: f.walk(down))

func _clock(l: StringName, n: String) -> void:
	var hands := []; var root := Node3D.new(); root.transform = f.spot(l, n); f.roots[l].add_child(root)
	for k in 3:
		var h := Node3D.new(); var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3([0.009, 0.006, 0.002][k], [0.085, 0.125, 0.14][k], 0.0015); m.mesh = b; m.material_override = f.mats.get_mat("red" if k == 2 else "rubber", false); m.layers = 2; m.position = Vector3(0, b.size.y * 0.42, 0.001 * k); h.add_child(m); root.add_child(h); hands.append(h)
	f.lit(root, f.light_at(root.position)); _hands.append(hands)

func _toy(l: StringName, n: String) -> void:
	var y: Node3D = f.shown.toy.duplicate(); f.roots[l].add_child(y); y.transform = f.spot(l, n); f.lit(y, f.light_at(y.position)); var home := y.transform
	_box(l, "Fly the toy plane", home, Vector3(0.10, 0.08, 0.10), Vector3(0, 0.02, 0), func(_p: Node) -> void: _fly(y, home, n))

# ------------------------------------------------------------------ what they do
func _fly(y: Node3D, home: Transform3D, n: String) -> void:
	if _busy.has(n): return
	_busy[n] = true; var r := 0.26; var tw := create_tween(); var c := home.origin + home.basis.x * r
	tw.tween_method(func(k: float) -> void:
		var a := k * TAU; var h := sin(k * PI) * 0.30; var out := -home.basis.x * cos(a) + -home.basis.z * sin(a)
		y.transform = Transform3D(home.basis.rotated(Vector3.UP, -a) * Basis(Vector3.BACK, -0.45 * sin(k * PI)) * Basis(Vector3.RIGHT, 0.35 * cos(k * PI) * minf(1.0, h * 12.0)), c + out * r + Vector3(0, h, 0)), 0.0, 1.0, 3.2)
	tw.tween_callback(func() -> void: y.transform = home; _busy.erase(n))

func _lamps() -> void: f.lamps_on = not f.lamps_on; f._light(true); play("click", Game.player.global_position + Vector3.UP)

func _throw() -> void:
	if darts.size() >= 3: _clear_darts(); return
	var t := f.spot(&"8", "darts"); var p := Vector2(randfn(0.0, 0.055), randfn(0.012, 0.055)).limit_length(0.215); var v := dart_points(p); dart_sum += v; var d := _dart(); f.roots[&"8"].add_child(d); darts.append(d)
	var end := t * Transform3D(Basis.from_euler(Vector3(randf_range(-0.12, 0.05), randf_range(-0.08, 0.08), randf() * TAU)), Vector3(p.x, p.y, 0.002)); var from: Vector3 = f.to_local(Game.player.camera.global_position) + Vector3(0, -0.12, 0) if Game.player != null else end.origin + t.basis.z * 2.0
	d.transform = Transform3D(end.basis, from); var tw := create_tween(); tw.tween_method(func(k: float) -> void: d.position = from.lerp(end.origin, k) + Vector3(0, sin(k * PI) * 0.10, 0), 0.0, 1.0, 0.28)
	var n := darts.size(); var sum := dart_sum
	tw.tween_callback(func() -> void: d.transform = end; play("dart", f.to_global(end.origin)); Bus.toast.emit("%s%s" % ["Bull's eye!" if v == 50 else "%d points" % v, ". Three darts: %d" % sum if n == 3 else ""], "good" if v >= 40 or n == 3 and sum >= 60 else "info"))

## Points for a hit, metres from the middle of the board (rings as printed in tools/make_floors_print.py).
static func dart_points(p: Vector2) -> int:
	var r := p.length() / 0.23; if r < 0.05: return 50
	if r < 0.11: return 25
	if r > 0.80: return 0
	var s: int = NUM[posmod(roundi(rad_to_deg(atan2(p.x, p.y)) / 18.0), 20)]
	return s * (2 if r > 0.74 else (3 if r > 0.44 and r < 0.50 else 1))

func _dart() -> Node3D:
	var d := Node3D.new()
	for q in [["steel", 0.0008, 0.0012, 0.03, 0.015], ["brass", 0.0034, 0.0030, 0.05, 0.055], ["marker_blue", 0.0022, 0.0022, 0.045, 0.10]]:
		var m := MeshInstance3D.new(); var c := CylinderMesh.new(); c.bottom_radius = q[1]; c.top_radius = q[2]; c.height = q[3]; c.radial_segments = 10; m.mesh = c; m.material_override = f.mats.get_mat(q[0], false); m.layers = 2; m.basis = Basis(Vector3.RIGHT, PI / 2.0); m.position.z = q[4]; d.add_child(m)
	for a in 2: var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.036, 0.0006, 0.034); m.mesh = b; m.material_override = f.mats.get_mat("red", false); m.layers = 2; m.rotation.z = PI / 2.0 * a; m.position.z = 0.125; d.add_child(m)
	f.lit(d, Vector3(0.15, 0.6, 0.1)); return d

func _clear_darts() -> void:
	for d in darts: d.queue_free()
	darts.clear(); dart_sum = 0

func _kick() -> void:
	if _busy.has("football"): return
	_busy["football"] = true; var t := f.spot(&"8", "football"); var tw := create_tween(); var last := Vector3(0, -0.074, 0); var mine := randf() < 0.55; tw.tween_property(_ball, "position", t * last, 0.2)
	for i in 6: last = Vector3(randf_range(-0.55, 0.55), -0.074, randf_range(-0.28, 0.28)); tw.tween_property(_ball, "position", t * last, randf_range(0.16, 0.34)); tw.tween_callback(func() -> void: play("kick", f.to_global(t.origin), randf_range(0.85, 1.2)))
	tw.tween_property(_ball, "position", t * Vector3(0.62 if mine else -0.62, -0.074, randf_range(-0.05, 0.05)), 0.14)
	tw.tween_callback(func() -> void: play("goal", f.to_global(t.origin)); goals[0 if mine else 1] += 1; Bus.toast.emit("%s  You %d : %d the rest of the shift" % ["Goal!" if mine else "They scored.", goals[0], goals[1]], "good" if mine else "info"))
	tw.tween_interval(0.7); tw.tween_property(_ball, "position", t * Vector3(0.0, -0.074, 0.0), 0.3); tw.tween_callback(func() -> void: _busy.erase("football"))

func _lock() -> void:
	locker_open = not locker_open; play("click", _locker.global_position + Vector3.UP); create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT).tween_property(_locker, "basis", f.spot(&"8", "my_locker").basis * Basis(Vector3.UP, -1.75 if locker_open else 0.0), 0.7)

func _phone(_p: Node, who: String) -> void:
	var ba: BossAround = BossAround.it              # an evening with a boss: whoever waits for him is on the line, otherwise he reaches everybody from every telephone
	if ba != null and (ba.phone_at != Vector3.INF or not ba.b.phones.waiting().is_empty() or not ba.b.talk.waiting.is_empty() or not ba.b.decisions.is_empty()): ba.phone(ba.nearest_phone()); return
	if BossMode.brain != null and BossHandRadio.phone("Telephone", _p.global_position): play("click", _p.global_position + Vector3.UP); return
	if ba != null: ba.phone(ba.nearest_phone()); return
	play("click", _p.global_position + Vector3.UP); var s: Variant = Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null; var works: Variant = s.get("works") if s != null else null; var say := ""
	match who:
		"phone_MON_NET", "phone_MON_POWER":
			var w: Dictionary = works.worst() if works != null else {}; var me := "Technician" if who == "phone_MON_NET" else "Electrician"
			if w.is_empty(): say = "%s: nothing is broken. I am having my coffee." % me
			else:
				var kind: String = w.kind if w.get("kind", "") != "" else w.id; var secs: float = s.trouble.send_technician(kind, "The " + me.to_lower(), 0.6) if s.trouble.has_method("send_technician") else -1.0
				say = "%s: on my way. %s in about %s." % [me, w.name, "%d min" % ceili(secs / 60.0)] if secs > 0.0 else "%s: I know about %s, somebody is on it." % [me, String(w.name).to_lower()]
		"phone_MON_CAM": say = "Guard: I am looking after that door." if works != null and works.quick("door_open") else "Guard: all doors are shut, the gates are quiet."
		"phone_MON_FIELD":
			var n := 0; if Game.get("field") != null and "jobs" in Game.field: n = Game.field.jobs.size()
			say = "Airport office: %s" % ("nobody is out on the airfield." if n == 0 else ("one team is out on the airfield." if n == 1 else "%d teams are out on the airfield." % n))
		"phone_TRAIN": say = "Instructor: " + TIPS[_tip]; _tip = (_tip + 1) % TIPS.size()
		_: say = "Reception: good day."
	Bus.toast.emit(say, "info")

# ------------------------------------------------------------------ every frame
func _physics_process(dt: float) -> void:
	for d in doors.values():
		if d.level != f.level: if d.open: d.open = false; d.k = 0.0; d.node.transform = d.home; d.hand.prompt = d.name
		if d.level != f.level: continue
		if d.open and Game.player != null:
			var l: Vector3 = f.to_local(Game.player.global_position); d.idle = 0.0 if Vector2(l.x - d.home.origin.x, l.z - d.home.origin.z).length() < 1.5 else d.idle + dt
			if d.idle > DOOR_STAYS: d.open = false; play("slide", d.node.global_position + Vector3.UP, 0.95); d.hand.prompt = d.name
		var goal := 1.0 if d.open else 0.0
		if d.k == goal: continue
		d.k = move_toward(d.k, goal, dt / 0.75); var t: Transform3D = d.home; t.origin += t.basis.x * d.slide * smoothstep(0.0, 1.0, d.k); d.node.transform = t

func _process(dt: float) -> void:
	if f.level == &"9" and (Game.building == null or Game.building.server_for("record") != ""): for i in _reels.size(): _reels[i].rotate_object_local(Vector3.UP, -dt * (1.1 if i % 2 == 0 else 1.35))
	if f.level in [&"8", &"9"]:
		var s := Sim.hour * 3600.0
		for h in _hands: h[0].rotation.z = -fmod(s / 43200.0, 1.0) * TAU; h[1].rotation.z = -fmod(s / 3600.0, 1.0) * TAU; h[2].rotation.z = -floorf(fmod(s, 60.0)) / 60.0 * TAU

# ------------------------------------------------------------------ sound
func sound(n: String, loop := false) -> AudioStream:
	if not _streams.has(n):
		var s: AudioStream = load("res://assets/floors/%s.wav" % n) if ResourceLoader.exists("res://assets/floors/%s.wav" % n) else null
		if s is AudioStreamWAV and loop: s = s.duplicate(); s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[n] = s
	return _streams[n]

func play(n: String, at: Vector3, pitch := 1.0, vol := -4.0) -> void:
	var s := sound(n); if s == null or not is_inside_tree(): return
	var p: AudioStreamPlayer3D = null
	for q in _players: if not q.playing: p = q; break
	if p == null:
		if _players.size() >= 6: p = _players[0]
		else: p = AudioStreamPlayer3D.new(); p.bus = &"Effects" if AudioServer.get_bus_index(&"Effects") >= 0 else &"Master"; p.unit_size = 3.0; p.max_distance = 25.0; add_child(p); _players.append(p)
	p.stream = s; p.pitch_scale = pitch; p.volume_db = vol; p.global_position = at; p.play()
