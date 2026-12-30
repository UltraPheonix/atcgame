class_name BossTelephone
extends Node3D
## One of the three telephones on the boss desk. It rings when somebody calls on its line, the small amber display says who, and lifting the handset lets him speak at your ear.
## Who calls and what is said is decided by the brain (b.phones); without boss mode there is only the dial tone. Works without electricity.
## Local frame: middle of the top of the phone, +z out of the desk, y away from the user. Built by boss/desk_top.gd.

const EVERY := 3.6                       ## s from ring to ring
const FAR := 2.6                         ## who walks further away than this hangs up
const TONE := {"outside": 1.0, "inside": 1.13, "red": 0.86}
const NAME := {"outside": "Outside line", "inside": "Inside line", "red": "Red line to Center"}

signal lifted(line: String, on: bool)

var line := "outside"
var up := false                          ## the handset is off the hook
var talk := {}                           ## the call one is in, {} = nobody at the other end
var hushed := {}                         ## calls that may wait without ringing
var handset: Node3D
var home := Transform3D.IDENTITY
var hook: Interactable
var later: Hw
var lamp: HwLamp
var who := Label3D.new()
var what := Label3D.new()
var raised := 0.0                        ## 0 on the hook .. 1 at the ear
var _ring := 0.0
var _rings := 0
var _slow := 0.0
var _end := 0.0
var _hello := 0.0

func setup(line_: String, hand: Node3D) -> BossTelephone:
	line = line_; name = "Phone_" + line; handset = hand; add_child(handset); var red := line == "red"
	home = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.013 if red else -0.042, 0.0, 0.0095)); handset.transform = home
	hook = Interactable.new("Lift the handset"); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(0.050 if red else 0.060, 0.168, 0.050); c.shape = b; hook.add_child(c); hook.position = Vector3(home.origin.x, 0, 0.028); hook.name = "Hook"; add_child(hook); hook.used.connect(func(_p: Variant) -> void: toggle())
	if red:
		lamp = HwLamp.make("led", {"size": 0.0100, "color": "red", "label": "", "tell": func() -> String: return words()}); lamp.position = Vector3(0.0300, -0.0765, 0.0); add_child(lamp); lamp.bind(func() -> Variant: return _lamp())
		return self
	# the display: who, and what it is about
	for l: Label3D in [who, what]:
		l.font = load("res://assets/fonts/B612-Bold.ttf") if l == who else load("res://assets/fonts/B612-Regular.ttf"); l.font_size = 48; l.pixel_size = 0.00010; l.shaded = false; l.double_sided = false; l.modulate = Color(1.0, 0.62, 0.16); l.outline_size = 0; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.no_depth_test = false; l.width = 580; l.autowrap_mode = TextServer.AUTOWRAP_OFF; add_child(l)
	who.position = Vector3(0.0080, 0.0635, 0.0031); what.position = Vector3(0.0080, 0.0505, 0.0031); what.modulate = Color(0.86, 0.47, 0.10); what.pixel_size = 0.000078
	later = Hw.make("button", {"strip": Vector2(0.060, 0.024), "cap": "Later", "cap_size": 0.0062, "color": "charcoal", "lamp": true, "what": "Later", "say": func(_v: Variant) -> String: return "Later: this phone stops ringing, the caller waits" if not call_().is_empty() else "Later. Stops the ringing"}); later.position = Vector3(0.0365, 0.012, 0.0); add_child(later); later.moved.connect(func(_v: Variant) -> void: hush())
	later.lamp = func() -> String: return "amber" if hushed.has(call_().get("id", -1)) else ""
	lamp = HwLamp.make("led", {"size": 0.0085, "color": "amber", "label": "", "tell": func() -> String: return words()}); lamp.position = Vector3(0.0365, -0.030, 0.0); add_child(lamp); lamp.bind(func() -> Variant: return _lamp())
	return self

# ================================================================== what is going on
static func phones() -> BossPhones: return BossMode.brain.phones if BossMode.brain != null else null
## The first one who waits on this line, {} = nobody
func call_() -> Dictionary:
	var p := phones(); if p == null: return {}
	for c in p.waiting(): if c.line == line: return c
	return {}

func words() -> String:
	var c := call_()
	if up: return "%s: %s" % [NAME[line], str(talk.get("name", "the dial tone"))]
	return "%s: nobody calls" % NAME[line] if c.is_empty() else "%s calls: %s" % [c.name, c.about]

func _lamp() -> Variant:
	if up: return ("red" if line == "red" else "white") if not talk.is_empty() else 0.3
	var c := call_(); if c.is_empty(): return "off"
	var col := "red" if line == "red" else "amber"; return col if hushed.has(c.id) else col + " blink"

# ================================================================== doing
func toggle() -> void:
	if up: put_down()
	else: lift()

func lift() -> Dictionary:
	if up: return {"ok": true, "text": ""}
	var c := call_(); var p := phones(); up = true; _end = 0.0; _hello = 0.0; talk = {}; _noise("button", -6.0, 0.8); var r := {"ok": true, "text": "Only the dial tone."}
	if not c.is_empty(): talk = c; r = p.pick_up(c.id)
	elif line == "red" and p != null: _hello = 2.2           # Center is always there
	lifted.emit(line, true); _show(); return r

func put_down() -> void:
	if not up: return
	up = false; var p := phones(); var c := talk; talk = {}; _hello = 0.0
	if p != null and c.has("id") and int(c.id) >= 0: p.hang_up(c.id)
	lifted.emit(line, false); _show()

func hush() -> void:
	var c := call_(); if not c.is_empty(): hushed[c.id] = true
	_show()

func _noise(n: String, vol := 0.0, pitch := 1.0) -> void:
	var a := get_node_or_null("/root/Audio"); if a != null and is_inside_tree(): a.play_at(n, global_position, vol, pitch)

# ================================================================== every frame
func _process(dt: float) -> void:
	_slow -= dt
	if _slow <= 0.0: _slow = 0.15; _state(0.15)
	_hand(dt)

func _state(dt: float) -> void:
	_show(); var c := call_(); var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if up:
		if cam != null and cam.global_position.distance_to(global_position) > FAR: put_down(); return
		if _hello > 0.0:
			_hello -= dt
			if _hello <= 0.0:
				talk = {"id": -1, "who": "center", "name": "Bay Center", "about": "listens"}
				if BossDeskTop.it != null: BossDeskTop.it.say("center", "Bay Center. Go ahead, we listen.", "phone")
		if _end > 0.0:
			_end -= dt
			if _end <= 0.0: put_down()
	# it rings, and softer when nobody comes. "Later" and the key Quiet stop the bell, not the caller
	if not c.is_empty() and not up and not hushed.has(c.id) and not (BossDeskTop.it != null and BossDeskTop.it.quiet):
		_ring -= dt
		if _ring <= 0.0: _ring = EVERY + minf(_rings * 0.4, 4.0); _noise("phone_ring", -11.0 - minf(_rings * 0.8, 9.0) + (4.0 if line == "red" else 0.0), TONE[line]); _rings += 1
	else: _ring = 0.0; _rings = 0

## The other end has put down: a moment later so do we.
func gone(call_id: int, how: String) -> void:
	hushed.erase(call_id)
	if up and int(talk.get("id", -99)) == call_id and how == "done": _end = 0.8

func _show() -> void:
	var c := call_(); var t: Dictionary = talk if up else c
	hook.prompt = ("Hang up" if up else ("Lift the handset" if c.is_empty() else "Answer %s" % c.name)) + ("" if up or not c.is_empty() else ". " + NAME[line])
	if line == "red": return
	who.text = _fit(str(t.get("name", "")), 17); what.text = _fit(str(t.get("about", "")), 24)
	if t.is_empty(): what.text = "dial tone" if up else ""; who.text = "OUTSIDE" if line == "outside" else "INSIDE"
	who.modulate.a = 1.0 if not t.is_empty() or up else 0.42

static func _fit(s: String, n: int) -> String: return s if s.length() <= n else s.left(n - 1).strip_edges() + "."

func _hand(dt: float) -> void:
	var want := 1.0 if up else 0.0
	if want == raised and want == 0.0: return
	var was := raised; raised = move_toward(raised, want, dt / (0.55 if want > 0.0 else 0.45))
	if was > 0.0 and raised <= 0.0: handset.transform = home; _noise("button", -4.0, 0.8); return
	var cam := get_viewport().get_camera_3d(); if cam == null: return
	# out of the cradle first, then in a bow to the right ear, where it stays in sight at the edge of the view
	var k := smoothstep(0.0, 1.0, raised); var ear := cam.global_transform * Transform3D(Basis.from_euler(Vector3(0.28, -1.05, -0.10)), Vector3(0.150, -0.035, -0.185)); var from := global_transform * home
	var g := from.interpolate_with(ear, k); g.origin += Vector3.UP * 0.10 * sin(k * PI); handset.global_transform = g
