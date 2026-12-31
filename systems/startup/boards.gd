extends Node3D
## The station console in the radar room, the isolator in the equipment room, the two checklists and the small "next step" line.
## Built from the table in places.gd (tools/make_startup.py). Child of TowerSystems, so everything is in tower coordinates.
##   controls["squelch"], lamps["radar_kv"]     every switch (Hw), every lamp and dial (HwLamp)
## The table's expressions run on the Startup of the present shift.

const DIR := "res://assets/startup/"
const SOUNDS := {"tone": ["tone", -14.0], "buzzer": ["buzzer", -9.0], "ready": ["ready", -14.0], "answer": ["answer", -8.0], "trip": ["*breaker_trip", -6.0], "relay": ["*relay_1", -13.0], "contactor": ["*contactor", -10.0], "isolator": ["*contactor", -4.0], "open": ["ready", -9.0], "static": ["*radio_static", -8.0]}
const LOOPS := {"motor": -21.0, "hv": -31.0, "hiss": -20.0}
const PLANT := Vector3(1.0 / 2.0, 1.0 / 5.0, 1.0 / 3.0)      ## baked boards store their light in other units than the switches
const SEEN := 30.0                      ## m, farther away nothing of this is drawn

var sys: Node
var room: Node3D
var mats := SystemMaterials.new()       ## for what stands in the radar room; the equipment room has its own light
var panels := {}
var controls := {}
var lamps := {}
var ticks := {}                         ## [mesh, group]
var line: Control
var layer: CanvasLayer
var _ex := {}
var _lit: Array = []
var _loops := {}
var _shot: AudioStreamPlayer3D
var _shot2: AudioStreamPlayer3D
var _poll := 0.0
var _on: Startup
var _base := Vector3(0.12, 0.45, 0.2)   ## daylight, ceiling light and lamp light at the console
var _hood := -1                         ## 1 = the strip lamp over the console is on

func setup(systems: Node, equipment_room: Node3D) -> Node3D:
	name = "Startup"; sys = systems; room = equipment_room
	mats.get_mat("body"); (mats.get_mat("print") as ShaderMaterial).set_shader_parameter("atlas", load(DIR + "atlas.png"))
	room.mats.inner["startup_print"] = room.mats.get_mat("print").duplicate(); room.mats.inner.startup_print.set_shader_parameter("atlas", load(DIR + "atlas.png"))
	for id in StartupPlaces.PANELS: _panel(id, StartupPlaces.PANELS[id])
	for id in StartupPlaces.CONTROLS: _control(id, StartupPlaces.CONTROLS[id])
	for id in StartupPlaces.LAMPS: _lamp(id, StartupPlaces.LAMPS[id])
	for id in StartupPlaces.THINGS: _thing(id, StartupPlaces.THINGS[id])
	var s := StaticBody3D.new(); s.name = "Solid"; s.collision_layer = 1; s.collision_mask = 0; add_child(s)
	for q in StartupPlaces.BOXES: var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(q[0][0], q[0][1], q[0][2]); cs.shape = bx; cs.transform = SystemPlaces.xf(q[1]); s.add_child(cs)
	for id in panels: HwKit.merge_prints(panels[id])
	for id in panels:
		if StartupPlaces.PANELS[id].room: room.adopt(panels[id])
		elif room.tower != null and room.tower.has_method("belongs"): room.tower.belongs(panels[id])
	layer = CanvasLayer.new(); layer.layer = 4; add_child(layer); line = Line.new(); line.boards = self; line.set_anchors_preset(Control.PRESET_FULL_RECT); line.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(line)
	return self

func _ready() -> void:
	var t: Node3D = Game.tower
	if t != null and t.get("mats") != null: for n in mats.inner: t.mats.inner["startup_" + n] = mats.inner[n]
	if t != null and t.has_method("light_at"): _base = HwKit.level_at(panels.console)
	if Audio.live:
		for n in LOOPS: var p := _player(n, LOOPS[n]); (p.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD; (p.stream as AudioStreamWAV).loop_end = int(p.stream.get_length() * p.stream.mix_rate); _loops[n] = p
		_shot = _player("tone", -14.0); _shot2 = _player("tone", -14.0)
	poll()

func _exit_tree() -> void:
	for p in _loops.values() + [_shot, _shot2]: if p != null: p.stop(); p.stream = null
	var t: Variant = Game.tower
	if is_instance_valid(t) and t.get("mats") != null: for n in mats.inner: t.mats.inner.erase("startup_" + n)

func _player(n: String, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.stream = _stream(n); p.volume_db = db; p.unit_size = 1.6; p.max_distance = 25.0; p.bus = &"Effects"; p.position = SystemPlaces.xf(StartupPlaces.PANELS.console.at) * Vector3(0, 1.2, 0.3); add_child(p); return p

func _stream(n: String) -> AudioStream:
	return sys.sounds.stream(n.substr(1)) if n.begins_with("*") else load(DIR + "audio/%s.wav" % n)

func _panel(id: String, d: Dictionary) -> void:
	var p := Node3D.new(); p.name = id; p.transform = SystemPlaces.xf(d.at); add_child(p); panels[id] = p
	var m: SystemMaterials = room.mats if d.room else mats; var root: Node = load(DIR + id + ".glb").instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var q := String(mi.name).split("__"); var o := MeshInstance3D.new(); o.mesh = mi.mesh; o.name = q[0].replace(id, "").trim_prefix("-") + "_" + q[1]; o.layers = 2; o.set_meta("board", true); o.set_meta("moves", true)
		o.material_override = room.mats.inner.startup_print if d.room and q[1] == "print" else m.get_mat(q[1]); o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; o.visibility_range_end = SEEN
		o.set_instance_shader_parameter("level", PLANT * (Vector3(0.02, 0.6, 0.3) if d.room else Vector3(0.12, 0.45, 0.2))); p.add_child(o)
		if "-tick_" in q[0]: ticks[id + "/" + q[0].get_slice("-tick_", 1)] = [o, q[0].get_slice("-tick_", 1)]
	root.free()

func _dress(n: Node3D, id: String, d: Dictionary) -> void:
	n.name = id; n.transform = panels[d.panel].transform.affine_inverse() * SystemPlaces.xf(d.at); panels[d.panel].add_child(n)

func _opts(d: Dictionary) -> Dictionary:
	var o: Dictionary = d.opts.duplicate(true); o.label = d.label
	if StartupPlaces.PANELS[d.panel].room: o.level = Vector3(0.02, 0.6, 0.3)
	return o

func _control(id: String, d: Dictionary) -> void:
	var h := Hw.make(d.kind, _opts(d)); _dress(h, id, d); controls[id] = h
	h.bind(expression(d.get) if d.get != "" else Callable(), expression(d.set))
	if d.has("lit"): _lit.append([h, expression(d.lit)])

func _lamp(id: String, d: Dictionary) -> void:
	var o := _opts(d)
	if d.has("tell"): var f := expression(d.tell); o.tell = func() -> String: return str(f.call(null))
	var l := HwLamp.make(d.kind, o); _dress(l, id, d); lamps[id] = l; l.bind(expression(d.get))

func _thing(id: String, d: Dictionary) -> void:
	var t := Interactable.new(d.what); t.name = "touch_" + id; var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(d.size[0], d.size[1], d.size[2]); cs.shape = bx; t.add_child(cs); _dress(t, "touch_" + id, d); controls[id] = t
	t.used.connect(func(_p: Variant) -> void: sys.startup.hints = not sys.startup.hints; poll())

func expression(t: String) -> Callable:
	if not _ex.has(t):
		var e := Expression.new()
		if e.parse(t, ["v"]) != OK: push_error("startup: %s: %s" % [t, e.get_error_text()]); return Callable()
		_ex[t] = e
	var ex: Expression = _ex[t]
	return func(v: Variant = null) -> Variant:
		var r: Variant = ex.execute([v], sys.startup, true)
		if ex.has_execute_failed(): push_error("startup: %s: %s" % [t, ex.get_error_text()])
		return r

# ================================================================== alive
func _process(dt: float) -> void:
	if _on != sys.startup: _new_shift()
	_poll -= dt
	if _poll <= 0.0: _poll = 0.2; poll()
	line.fade(dt)
	for n in _loops:
		var s: Startup = sys.startup; var k: float = {"motor": s.rpm / Startup.RPM if s.turning or s.rpm > 0.5 else 0.0, "hv": s.kv / Startup.KV, "hiss": 1.0 if s.hissing() else 0.0}[n]; var p: AudioStreamPlayer3D = _loops[n]
		if Game.state != Game.State.SHIFT or not (s.quiet() or n == "hiss"): k = 0.0          # once open, the general room tone takes over
		p.volume_db = move_toward(p.volume_db, LOOPS[n] + linear_to_db(maxf(k, 0.001)), dt * 90.0)
		if n == "motor": p.pitch_scale = 0.55 + 0.45 * k
		if k > 0.01 and not p.playing: p.play()
		elif k <= 0.01 and p.playing and p.volume_db < LOOPS[n] - 45.0: p.stop()

func _new_shift() -> void:
	_on = sys.startup; _on.changed.connect(_heard)
	for c in controls.values(): if c is Hw: c._grace = 0.0; c.poll(false)
	for l in lamps.values(): l.poll()

func poll() -> void:
	_hood_lamp()
	for q in _lit: q[0].set_lit(sys.startup.lit() and bool(q[1].call(null)))
	for t in ticks.values(): t[0].visible = sys.startup.group_done(t[1])
	for id in controls: if not controls[id] is Hw: controls[id].prompt = "Checklist. %s" % ("Hide the next step" if sys.startup.hints else "Show the next step") if sys.startup.quiet() else "Checklist. The tower is open"
	line.queue_redraw()

## The console has a strip lamp of its own under the hood: on with its electricity.
func _hood_lamp() -> void:
	var k := int(sys.startup.lit())
	if k == _hood: return
	_hood = k; var l := Vector3(_base.x, maxf(_base.y, 0.95), maxf(_base.z, 0.55)) if k == 1 else _base
	for id in panels:
		if StartupPlaces.PANELS[id].room: continue
		for mi in panels[id].find_children("*", "MeshInstance3D", true, false): if mi.get_instance_shader_parameter("level") is Vector3: mi.set_instance_shader_parameter("level", l * PLANT if mi.has_meta("board") else l)

func _heard(what: String) -> void:
	if what == "step": _poll = 0.0
	if not what.begins_with("sound:") or _shot == null or Game.state != Game.State.SHIFT: return
	var n := what.substr(6); var d: Array = SOUNDS.get(n, [n, -13.0]); var s := _stream(d[0])
	if s == null: return
	var p := _shot if not _shot.playing else _shot2
	p.stream = s; p.volume_db = d[1]; var at: String = "isolator" if n == "isolator" else "console"; p.position = SystemPlaces.xf(StartupPlaces.PANELS[at].at) * Vector3(0, 1.2 if at == "console" else 0.0, 0.3)
	if n == "trip" and not _on.b.main_breaker and _on._bounce == 0.0 and _on.radar_trip == "": p.position = sys.place("main")
	p.play()

## One quiet line at the top left: what comes next and where. Pressing a checklist hides it.
class Line extends Control:
	var boards: Node
	var _a := 0.0
	var _text := ""
	var _new := 0.0
	func want() -> bool:
		var s: Startup = boards.sys.startup
		return Game.state == Game.State.SHIFT and s.quiet() and s.hints and Settings.get_v("game/hints") and (Game.player == null or str(Game.player.get("focused_panel_id") if Game.player.get("focused_panel_id") != null else "") == "")
	func fade(dt: float) -> void:
		var g := 1.0 if want() else 0.0; _new = maxf(0.0, _new - dt)
		if not is_equal_approx(_a, g) or _new > 0.0: _a = move_toward(_a, g, dt * 3.0); queue_redraw()
	func _draw() -> void:
		if _a <= 0.0: return
		var p: Dictionary = boards.sys.startup.status()
		if p.next.is_empty(): return
		if p.next.text != _text: _text = p.next.text; _new = 0.6
		var a := _a; var at := Vector2(18, 18); var where := str(p.next.where); var w := maxf(UiKit.width(_text, 18), UiKit.width("%d of %d   %s" % [p.done, p.total, where], 14)) + 34.0
		UiKit.box(self, Rect2(at, Vector2(w, 56)), Color(UiKit.BG, 0.80 * a), 4); draw_rect(Rect2(at, Vector2(4, 56)), Color(UiKit.ACCENT.lerp(Color.WHITE, _new), a))
		UiKit.text(self, at + Vector2(18, 24), _text, 18, Color(UiKit.TEXT, a)); UiKit.text(self, at + Vector2(18, 45), "%d of %d   %s" % [p.done, p.total, where], 14, Color(UiKit.DIM, a))
