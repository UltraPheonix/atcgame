class_name DeskPhone
extends Node3D
## The hotline telephone in the cab: a handset you can pick up, six lit line buttons, a ring, and a voice at your ear. What is said is decided by Hotline.main(); this shows and plays it.
## Local frame: the middle of the phone plate on the slope of the desk, +z out of the plate. Parts and places: see the table in desk.gd.

const LINES := [["ops", ["Ops"]], ["fire", ["Fire"]], ["electric", ["Electrician"]], ["fuel", ["Fuel"]], ["terminal", ["Terminal"]], ["met", ["Weather", "office"]]]
const KEY := Vector2(0.112, 0.060)       ## a line button (m)
const RING_EVERY := 3.4                  ## s from ring to ring
const FAR := 3.0                         ## who walks further away than this hangs up

var keys := {}                           ## line -> HwLamp
var handset: Node3D
var home := Transform3D.IDENTITY
var zoom := true                         ## lifting the handset brings the little screen close
var lifted := 0.0                        ## 0 on the hook .. 1 at the ear
var voice := AudioStreamPlayer.new()
var _touch := {}                         ## line -> Interactable
var _hook: Interactable
var _press := {}                         ## line -> 0..1
var _ring := 0.0
var _rings := 0
var _line: Hotline
var _key := ""                           ## the voice clip we are waiting for
var _pitch := 1.0
var _slow := 0.0

func setup(places: Dictionary, hand: Node3D) -> DeskPhone:
	handset = hand; add_child(handset); home = Transform3D(Basis.IDENTITY, places.handset); handset.transform = home
	for i in 6:
		var id: String = LINES[i][0]; var at: Vector2 = places.keys[i]
		var l := HwLamp.make("tile", {"lines": LINES[i][1], "w": KEY.x, "h": KEY.y, "color": "red" if id == "fire" else "amber", "seed": i + 40}); l.position = Vector3(at.x, at.y, places.top); add_child(l); keys[id] = l; _press[id] = 0.0
		var t := _box(Vector3(KEY.x - 0.006, KEY.y - 0.006, 0.022), Vector3(at.x, at.y, places.top + 0.012)); t.used.connect(func(_p): press(id)); _touch[id] = t
	_hook = _box(Vector3(0.080, 0.250, 0.060), places.handset); _hook.used.connect(func(_p): toggle())
	voice.bus = &"Phone" if AudioServer.get_bus_index("Phone") >= 0 else &"Master"; voice.volume_db = -4.0; add_child(voice)
	return self

func _box(size: Vector3, at: Vector3) -> Interactable:
	var t := Interactable.new(""); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = size; c.shape = b; t.add_child(c); t.position = at; add_child(t); return t

# ================================================================== doing
## A line button
func press(line: String) -> void:
	var h := Hotline.main(); _press[line] = 1.0; _noise("button", -8.0)
	if h == null: return
	h.press(line); _look()

## The handset itself: answers whoever rings, or hangs up
func toggle() -> void:
	var h := Hotline.main()
	if h == null: return
	if h.up: h.hang_up()
	else: h.lift()
	_look()

func _look() -> void:
	var h := Hotline.main(); var p: Object = Game.player
	if not zoom or not is_instance_valid(p) or not p.has_method("focus_panel"): return
	if h != null and h.up: p.focus_panel.call_deferred("airport_line")

func _noise(n: String, vol := 0.0) -> void:
	var a := get_node_or_null("/root/Audio"); if a != null and is_inside_tree(): a.play_at(n, global_position, vol)

# ================================================================== every frame
func _process(dt: float) -> void:
	var h := Hotline.main()
	if h != _line:
		if _line != null and _line.spoken.is_connected(_say): _line.spoken.disconnect(_say)
		_line = h; if h != null: h.spoken.connect(_say)
	_slow -= dt
	if _slow <= 0.0: _slow = 0.15; _state(h, 0.15)
	for id in _press: if _press[id] > 0.0: _press[id] = maxf(0.0, _press[id] - dt * 5.0); keys[id].position.z = _z(id)
	_hand(h, dt); _wait_for_voice()

func _z(id: String) -> float: return keys[id].get_meta("z", 0.0) - 0.0028 * sin(_press[id] * PI)

func _state(h: Hotline, dt: float) -> void:
	for id in keys:
		var l: HwLamp = keys[id]; if not l.has_meta("z"): l.set_meta("z", l.position.z)
		var s := h.state(id) if h != null else ""; l.set_value({"talk": "white", "ring": "%s blink" % ("red" if id == "fire" else "amber"), "message": 0.32, "": "off"}[s])
		_touch[id].prompt = {"talk": "Hang up", "ring": "%s is calling. Press to answer" % AirportCommon.who(id, true), "message": "%s left a message. Press to hear it" % AirportCommon.who(id, true), "": "Call " + ("Ops" if id == "ops" else "the " + AirportCommon.low(AirportCommon.LINE_NAME[id]))}[s]
	if h == null: _hook.prompt = "Hotline"; return
	h.tick(dt); var c := h.first(); _hook.prompt = "Hang up" if h.up else ("Lift the handset" if c.is_empty() else "Answer %s" % AirportCommon.who(c.line))
	# it rings softly, and softer still when nobody comes
	if Game.state != Game.State.SHIFT: pass          # silent in the pause and under the report; afterwards it goes on where it was
	elif h.anybody_rings() and not h.up:
		_ring -= dt
		var enough: bool = _rings >= 2 and not c.get("urgent", false) and AirportCommon.link(h.field) != null      # they have asked on the radio too: two rings are plenty
		if _ring <= 0.0 and not enough: _ring = RING_EVERY + minf(_rings * 0.5, 4.0); _noise("phone_ring", -13.0 - minf(_rings * 1.2, 9.0) + (4.0 if c.get("urgent", false) else 0.0)); _rings += 1
	else: _ring = 0.0; _rings = 0
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if h.up and cam != null and cam.global_position.distance_to(global_position) > FAR: h.hang_up()

func _hand(h: Hotline, dt: float) -> void:
	var want := 1.0 if h != null and h.up else 0.0
	if want == lifted and want == 0.0: return
	var was := lifted; lifted = move_toward(lifted, want, dt / (0.55 if want > 0.0 else 0.45)); var cam := get_viewport().get_camera_3d()
	if was > 0.0 and lifted <= 0.0:
		handset.transform = home; _noise("button", -4.0); var p: Object = Game.player
		if zoom and is_instance_valid(p) and "focused_panel_id" in p and p.focused_panel_id == "airport_line": p.unfocus()
		return
	if was <= 0.0 and lifted > 0.0: _noise("button", -6.0)
	if cam == null: return
	# out of the cradle first, then in a bow to the left ear, where it stays in sight at the edge of the view
	var k := smoothstep(0.0, 1.0, lifted); var ear := cam.global_transform * Transform3D(Basis.from_euler(Vector3(0.28, 1.05, 0.10)), Vector3(-0.150, -0.035, -0.185)); var from := global_transform * home
	var g := from.interpolate_with(ear, k); g.origin += global_transform.basis.z.normalized() * 0.10 * sin(k * PI); handset.global_transform = g

# ================================================================== the voice at the ear
func _say(who: String, text: String, urgent: bool) -> void:
	_key = ""; voice.stop(); var v: Object = Radio.voices
	if v != null and v.has_method("prepare"):
		var l := RadioSpoken.line(VoiceText.say(text), RadioTalker.manner(RadioCast.staff(who), &"phone", urgent)); _pitch = l.who.pitch; _key = str(v.prepare(l.text, v.resolve(l.who), 1))
	if _key == "": _noise("radio_blip", -10.0)

func _wait_for_voice() -> void:
	if _key == "": return
	var v: Object = Radio.voices
	if v == null or v.has_failed(_key): _key = ""; _noise("radio_blip", -10.0); return
	var c: Dictionary = v.clip(_key)
	if not c.is_empty() and c.get("stream") != null: _key = ""; voice.stream = c.stream; voice.volume_db = -4.0 + float(c.get("gain_db", 0.0)); voice.pitch_scale = _pitch; voice.play()

## Runways and codes the way people say them: "09L" becomes "zero nine left".
static func spoken(t: String) -> String:
	const D := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner"]
	var re := RegEx.create_from_string("\\b(\\d)(\\d)([LR])\\b"); var out := ""; var at := 0; t = t.replace("09L/27R", "27R").replace("09R/27L", "27L").replace("°", " degrees")
	for m in re.search_all(t): out += t.substr(at, m.get_start() - at) + "%s %s %s" % [D[int(m.get_string(1))], D[int(m.get_string(2))], "left" if m.get_string(3) == "L" else "right"]; at = m.get_end()
	return out + t.substr(at)
