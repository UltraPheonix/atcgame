class_name Hw
extends Interactable
## A switch, button, dial or breaker you can really use. One class for every kind, so that a panel is a list of Hw.make(...) calls.
##
##   var s := Hw.make("breaker", {"label": "Cab lights"}); s.position = ...; panel.add_child(s)
##   s.bind(func(): return b.breakers.cab_lights, func(v): b.set_breaker("cab_lights", v == "on"))
##
## It mounts on a surface: local z = 0 is the panel, the front looks along +z, y is up, the origin is the middle of the plate. `size` is the room it takes (m).
## Values: breaker, breaker_big "on" | "off" | "tripped" (true / false are understood too). toggle, toggle_guard, rocker, lever, rotary, key: false / true, or one of
## opts.values, or the name of the position. buttons, mushroom, call_point: false / true. knob: a number.
## write.call(v) gets the same type that read.call() returns: a bool for a bool, a position number for an int, otherwise the value itself.
##
## opts (all optional):
##   label     printed on the plate beside it, "" = none         what     the name used in sentences (default: the label)
##   positions names of the positions, e.g. ["Off", "Auto", "Run"]   values   what they mean in the simulation, e.g. ["OFF", "AUTO", "RUN"]
##   value     where it starts                                   color    of the cap, cover, handle: a Color or "red" "green" "amber" "blue" "white" "yellow" "black" "grey"
##   plate     false = no backplate, no printing                 seed     which scratches it has (default: from the label)
##   action    for buttons: "silence the alarm" -> "Acknowledge. Press to silence the alarm"
##   say       {value: "whole sentence"} or a Callable(value) -> String: replaces the sentence
##   hold      seconds; a longer press sends long_press instead of a click ("hold_action": "restart it")
##   breaker:  poles 1..3 (width 18 mm each), amps 16, side "right" | "left" | "none": where its label goes
##   level     Vector3 daylight, ceiling light, lamp light that arrives here (0..1); found out by itself in the big tower
##   plate_color "black" "charcoal" "grey" "white" "alu" "red" "yellow" "cream" "steel", plate_min Vector2 (to make a row equal), screws 0 | 2 | 4, wrap (m), cap_size (m)
##             plate "text" = lettering straight on the panel (ink: colour)
##   breaker:  its origin is the middle of the breaker itself; label_w 0.112
##   button:   shape "round" | "square", cap: text on the cap ("Two|lines")
##   knob:     min, max, step, unit, digits, marks: how many numbers are printed on the scale
##   endless:  a knob without ends that walks through a list; press: Callable, a push on its middle
##   strip:    it stands on the metal strip under a screen (core/control_strip.gd): no plate, engraved into the metal, see HwLook._build_strip

signal moved(value)              ## a person moved it (not sent when the simulation did)
signal long_press                ## held longer than opts.hold
signal cover_moved(open)         ## toggle_guard

const KINDS := ["breaker", "breaker_big", "toggle", "toggle_guard", "button", "button_latch", "mushroom", "rotary", "key", "knob", "rocker", "call_point", "lever"]
const STEPPED := ["toggle", "toggle_guard", "rocker", "lever", "rotary", "key"]
const GRACE := 0.45              ## s after a touch during which the simulation may still be catching up

var kind := ""
var opts := {}
var value: Variant = false
var label := "":
	set(v): label = v; if look: look.set_label(v); _refresh()
var what := "":
	set(v): what = v; _refresh()
var blocked := "":               ## a reason why it will not move just now ("Locked by the fire panel"); "" = free
	set(v): blocked = v; _refresh()
var positions: Array = []
var values: Array = []
var size := Vector2(0.04, 0.06)
var cover_open := false
var pressed := false
var look: HwLook                 ## what it looks like; other scripts leave it alone
var _read := Callable()
var _write := Callable()
var _read_type := TYPE_NIL
var _a := Axis.new()             ## the main part
var _b := Axis.new()             ## the second part: cover, trip flag, twist, glass
var _grace := 0.0
var _down_t := 0.0
var _auto := 0.0                 ## a press without a release (tests, scripts) lets go by itself
var _long := false
var _idle := 0.0
var _lo := 0.0
var _hi := 1.0
var _step := 0.05
var _lit: Variant = null
var _ready_yet := false
var lamp := Callable()           ## the lamp in a key of a strip: () -> "" | "amber" | "green" | "red" | "white"

## One moving part: always travels from where it is now to an exact goal, so nothing can stop half way.
class Axis:
	var v := 0.0
	var from := 0.0
	var to := 0.0
	var t := 1.0
	var dur := 0.0
	var curve := ""
	func go(goal: float, secs: float, how := "ease") -> void:
		if is_equal_approx(goal, to) and t >= 1.0: v = goal; return
		if is_equal_approx(goal, to) and how == curve: return
		from = v; to = goal; dur = secs; curve = how; t = 0.0
		if secs <= 0.0: t = 1.0; v = goal
	func step(dt: float) -> bool:
		if t >= 1.0: return false
		t = minf(1.0, t + dt / maxf(dur, 0.001)); v = to if t >= 1.0 else lerpf(from, to, shape(t)); return t < 1.0
	func shape(k: float) -> float:
		match curve:
			"snap":                                              # spring over the dead centre: slow, then gone, with a tiny bounce
				return 1.0 - 0.10 * sin((k - 0.62) / 0.38 * PI) if k > 0.62 else pow(k / 0.62, 2.6)
			"two_stage":                                         # charge the spring by hand (a third of the way), then it slams over
				if k < 0.55: return 0.34 * smoothstep(0.0, 1.0, k / 0.55)
				return 0.34 + 0.66 * pow((k - 0.55) / 0.27, 2.0) if k < 0.82 else 1.0 - 0.045 * sin((k - 0.82) / 0.18 * PI)
			"fall": return minf(1.0, k * k * 1.25)
			"spring": return 1.0 - exp(-5.5 * k) * cos(k * 9.0) if k < 1.0 else 1.0
			"line": return k
		return k * k * (3.0 - 2.0 * k)

# ================================================================== making and wiring
static func make(kind_: String, opts_ := {}) -> Hw:
	assert(kind_ in KINDS, "Hw: no such kind: " + kind_)
	return Hw.new()._setup(kind_, opts_)

func _setup(k: String, o: Dictionary) -> Hw:
	kind = k; opts = o.duplicate(); name = "Hw_" + k
	what = str(o.get("what", "")); label = str(o.get("label", ""))
	if kind in STEPPED:
		positions = o.get("positions", ["Off", "On"]); values = o.get("values", positions if o.has("positions") else [false, true])
		assert(values.size() == positions.size() and positions.size() >= 2, "Hw: positions and values must match")
		value = values[0]
	elif kind.begins_with("breaker"): value = "on"
	elif kind == "knob":
		_lo = float(o.get("min", 0.0)); _hi = float(o.get("max", 1.0)); _step = float(o.get("step", (_hi - _lo) / 20.0)); value = _lo
	look = HwLook.new().setup(self); size = look.size
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = look.box.size; cs.shape = b; cs.position = look.box.get_center(); add_child(cs)
	add_child(look)
	if o.has("value"): value = _norm(o.value)
	_ready_yet = true; _aim_parts(false); _refresh(); set_process(false)
	return self

## read.call() is asked 5 times a second (what is true), write.call(new_value) tells the simulation what a person did.
func bind(read := Callable(), write := Callable()) -> Hw:
	_read = read; _write = write
	if _read.is_valid(): poll(false)
	return self

func set_value(v: Variant, animate := true) -> void:
	v = _norm(v)
	if same(v, value) and animate: return
	value = v; _aim_parts(animate); _refresh()

## Buttons and rockers with a lamp inside: lit follows the value unless told otherwise. null = follow again.
## How much daylight, ceiling light and lamp light (x, y, z) reaches it; normally it knows by itself (HwKit.level_at).
func set_level(l: Vector3) -> void: look.set_level(l)

func set_lit(v: Variant) -> void:
	_lit = v; _refresh()

func lit() -> bool:
	if kind == "rocker" and _lit == null and not _read.is_valid() and not opts.has("color"): return false
	return bool(_lit) if _lit != null else (value if value is bool else (index() > 0 if kind in STEPPED else value is String and value == "on"))

## Asks the simulation where this switch really is.
func poll(animate := true) -> void:
	if lamp.is_valid(): look.lamp(str(lamp.call()))
	if not _read.is_valid() or _grace > 0.0: return
	var v: Variant = _read.call(); _read_type = typeof(v)
	if v != null: set_value(v, animate)

static func same(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]: return is_equal_approx(float(a), float(b))
	if typeof(a) in [TYPE_STRING, TYPE_STRING_NAME] and typeof(b) in [TYPE_STRING, TYPE_STRING_NAME]: return String(a) == String(b)
	return typeof(a) == typeof(b) and a == b

func index() -> int:
	for i in values.size(): if same(values[i], value): return i
	return 0

func _norm(v: Variant) -> Variant:
	if kind.begins_with("breaker"):
		if v is bool or v is int or v is float: return "on" if v else "off"
		var s := String(v).to_lower(); return s if s in ["on", "off", "tripped"] else value
	if kind == "knob": return float(v) if opts.get("endless", false) else clampf(float(v), _lo, _hi)
	if kind not in STEPPED: return bool(v)
	for x in values: if same(x, v): return x
	if v is bool or v is int or v is float: return values[clampi(int(v), 0, values.size() - 1)]
	for i in positions.size(): if String(positions[i]).to_lower() == String(v).to_lower(): return values[i]
	push_warning("Hw %s: no position called %s" % [label, v]); return value

## The value in the type the simulation speaks.
func _out() -> Variant:
	if kind.begins_with("breaker") and _read_type == TYPE_BOOL: return value == "on"
	if kind in STEPPED and typeof(value) != _read_type:
		if _read_type == TYPE_BOOL: return index() > 0
		if _read_type in [TYPE_INT, TYPE_FLOAT] and value is String: return index()
	return value

# ================================================================== a person uses it
func use(player) -> void:
	use_at(_aimed(player), player)

## at: where on the thing (local x, y in metres); INF = anywhere
func use_at(at := Vector2.INF, player = null) -> void:
	if not enabled: return
	if blocked != "": _sound("off", -8.0); return
	_idle = 0.0
	match kind:
		"breaker", "breaker_big": _change({"on": "off", "off": "on", "tripped": "off"}[value])
		"button": _press(player)
		"button_latch": _press(player)
		"mushroom", "call_point": _change(not value)
		"knob":
			if player != null and HwHub.holds(self): set_meta("click", at); return      # wait and see: a click or the start of turning it
			if opts.has("press") and at != Vector2.INF and at.length() < look.foot * 0.6: push(); return
			turn(1 if at == Vector2.INF or at.x >= 0.0 else -1)
		"toggle_guard":
			if not cover_open: _cover(true)
			else: _change(values[_next(at)])
		_:
			var i := look.name_at(at)
			if i >= 0: _change(values[i]); used.emit(player); return
			if dial() and at != Vector2.INF: turn(1 if at.x >= 0.0 else -1); used.emit(player); return
			_change(values[_next(at)])
	used.emit(player)

## Pushing a knob in, or a key: what Return does while leaning into a screen.
func push() -> void:
	if not enabled: return
	if kind != "knob": use_at(); return
	if opts.has("press"): _sound("on", 6.0, 0.7); (opts.press as Callable).call(); _refresh()

## A dial with more than two positions, or a knob: it can be turned to the left and to the right.
func dial() -> bool: return kind == "knob" or kind in ["rotary", "key"] and values.size() > 2

## One step to the right (1) or to the left (-1), like the fingers do it. False at the end of the travel.
func turn(way: int) -> bool:
	if not enabled: return false
	if blocked != "": _sound("off", -8.0); return false
	_idle = 0.0; var v: Variant = _side(way)
	if v == null: _sound("off", -9.0, 0.8); return false
	_change(v); return true

## What is one step to that side; null = the end.
func _side(way: int) -> Variant:
	if kind == "knob": var v := _snap(float(value) + _step * way); return null if same(v, value) else v
	var i := index() + way; return values[i] if i >= 0 and i < values.size() else null

## What stands to the left and to the right of the present position, "" at the end. For the hint on the screen.
func sides() -> Array:
	var r := []
	for way in [-1, 1]:
		var v: Variant = _side(way)
		r.append("" if v == null else (text_of(index() + way) if kind != "knob" else "%.*f" % [int(opts.get("digits", 0 if _step >= 1.0 else 1)), float(v)]))
	return r

## Which position comes next: levers with a middle go the way you push them, the rest step on and start again after the last. (Dials: see turn.)
func _next(at: Vector2) -> int:
	var i := index(); var n := values.size()
	if n > 2 and kind in ["toggle", "toggle_guard", "rocker", "lever"] and at != Vector2.INF:
		var to := clampi(roundi(((at.y - look.reach_mid) / maxf(look.reach, 0.001) * 0.5 + 0.5) * (n - 1)), 0, n - 1)
		return to if to != i else posmod(i + 1, n)
	return posmod(i + 1, n)

## The mouse wheel (HwHub sends it): up = on, higher, clockwise.
func scroll(up: bool) -> void:
	if not enabled or blocked != "": return
	_idle = 0.0
	if kind == "knob": _change(_snap(float(value) + (_step if up else -_step)))
	elif kind == "toggle_guard" and not cover_open:
		if up: _cover(true)
	elif kind in STEPPED:
		var i := clampi(index() + (1 if up else -1), 0, values.size() - 1)
		if i != index(): _change(values[i])

func wants_scroll() -> bool: return enabled and (kind in STEPPED or kind == "knob")
func wants_drag() -> bool: return enabled and kind == "knob"

## Turning by hand: k is a part of the whole travel (HwHub sends it while the button is held on a knob).
func drag(k: float) -> void:
	if not wants_drag() or blocked != "": return
	var v := float(get_meta("drag", value)) + k * (_hi - _lo)
	if not opts.get("endless", false): v = clampf(v, _lo, _hi)
	set_meta("drag", v)
	var w := _snap(v); if not same(w, value): _change(w)

## meant = false: the button was not let go but taken away (another window in front), so it is no click.
func release(meant := true) -> void:
	if meant and has_meta("click") and not has_meta("drag"): var at: Vector2 = get_meta("click"); remove_meta("click"); use_at(at)
	for m in ["drag", "click"]: if has_meta(m): remove_meta(m)
	if not pressed: return
	pressed = false; _auto = 0.0; _aim_parts(true); _sound("off", -5.0)
	if meant and _hold_s() > 0.0 and not _long: _fire()

func _hold_s() -> float: return float(opts.get("hold", 0.0))
func _snap(v: float) -> float: return roundf(v / _step) * _step if opts.get("endless", false) else clampf(_lo + roundf((v - _lo) / _step) * _step, _lo, _hi)

func _press(player) -> void:
	if pressed: return
	pressed = true; _long = false; _down_t = 0.0; _auto = 0.0 if player != null and HwHub.hold(self) else 0.12
	_aim_parts(true); _sound("on")
	if _hold_s() <= 0.0: _fire()

func _fire() -> void:
	if kind == "button_latch": _change(not value, false); return
	var v: bool = not value if _read.is_valid() else true
	moved.emit(v)
	if _write.is_valid(): _write.call(v)
	poll(); _refresh()

func _cover(open: bool) -> void:
	if open == cover_open: return
	cover_open = open; _idle = 0.0; _aim_parts(true); _sound("on" if open else "off", 0.0, 1.0, "cover"); _refresh(); cover_moved.emit(open)

func _change(v: Variant, noisy := true) -> void:
	v = _norm(v)
	var up: bool = float(v) > float(value) if kind == "knob" else (v == "on" if v is String and kind.begins_with("breaker") else (index_of(v) > 0 if kind in STEPPED else v == true))
	if same(v, value): return
	value = v; _grace = GRACE; _aim_parts(true); _refresh()
	if noisy: _sound("on" if up else "off")
	moved.emit(_out())
	if _write.is_valid(): _write.call(_out())
	_refresh()

func index_of(v: Variant) -> int:
	for i in values.size(): if same(values[i], v): return i
	return -1

## Where on the front the player points, in local metres.
func _aimed(player) -> Vector2:
	if player == null or not (player is Node) or not is_inside_tree() or not ("camera" in player) or player.camera == null: return Vector2.INF
	var cam: Camera3D = player.camera; var at: Vector2 = player._pointer() if player.has_method("_pointer") else cam.get_viewport().get_visible_rect().size * 0.5
	var t := global_transform.affine_inverse(); var o := t * cam.project_ray_origin(at); var d := t.basis * cam.project_ray_normal(at); var z := look.box.end.z
	if absf(d.z) < 0.001: return Vector2.INF
	var p := o + d * ((z - o.z) / d.z); return Vector2(p.x, p.y)

## What the hand hears. `part` = another name than the kind (the red cover sounds different from the switch under it).
func _sound(way: String, vol := 0.0, pitch := 1.0, part := "") -> void:
	if is_inside_tree(): HwHub.click(kind if part == "" else part, way, global_position, vol, pitch * (1.0 + 0.03 * sin(float(look.seed_) * 7.0)))

# ================================================================== movement
## Sends the parts to where the present state wants them.
func _aim_parts(animate: bool) -> void:
	if not _ready_yet: return
	var a := 0.0; var b := 0.0; var s: Array = {"breaker": [0.040, "snap", 0.03, "fall"], "breaker_big": [0.350, "two_stage", 0.06, "fall"], "toggle": [0.045, "snap", 0.0, ""], "toggle_guard": [0.045, "snap", 0.20, "ease"], "button": [0.045, "ease", 0.0, ""],
		"button_latch": [0.055, "ease", 0.0, ""], "mushroom": [0.070, "snap", 0.26, "ease"], "rotary": [0.085, "snap", 0.0, ""], "key": [0.170, "ease", 0.0, ""], "knob": [0.060, "ease", 0.0, ""], "rocker": [0.050, "snap", 0.0, ""], "call_point": [0.10, "ease", 0.32, "fall"], "lever": [0.240, "ease", 0.0, ""]}[kind]
	var da: float = s[0]; var ca: String = s[1]
	match kind:
		"breaker", "breaker_big":
			a = {"on": 1.0, "off": -1.0, "tripped": 0.0}[value]; b = 1.0 if value == "tripped" else 0.0
			if value == "tripped": da = 0.028; ca = "fall"
			elif kind == "breaker_big" and value == "off": da = 0.28
		"toggle", "toggle_guard", "rocker", "lever", "rotary", "key":
			var n := values.size(); a = float(index()) / (n - 1) * 2.0 - 1.0; b = 1.0 if cover_open else 0.0
		"button": a = 1.0 if pressed else 0.0
		"button_latch": a = 1.0 if pressed else (0.55 if value else 0.0)
		"mushroom": a = 1.0 if value else 0.0; b = 0.0; if not value and animate and _a.v > 0.5: da = 0.24; ca = "late"
		"knob" when opts.get("endless", false): a = float(value) * _step_angle() / look.spread()
		"knob": a = (float(value) - _lo) / maxf(_hi - _lo, 0.0001) * 2.0 - 1.0
		"call_point": a = 1.0 if value else 0.0; b = a
	_a.go(a, da if animate else 0.0, ca); _b.go(b, float(s[2]) if animate else 0.0, s[3])
	if kind == "mushroom" and ca == "late": _b.v = 0.0; _b.to = 0.0; _b.t = 1.0; _b.go(1.0, 0.24, "twist")
	_show()
	if animate: set_process(true)

## How far an endless knob turns for one step.
func _step_angle() -> float: return deg_to_rad(float(opts.get("step_deg", 24.0)))

func _show() -> void:
	look.pose(_a.v, (sin(_b.t * PI) if _b.t < 1.0 and _b.curve == "twist" else (0.0 if _b.curve == "twist" else _b.v)))

func _process(dt: float) -> void:
	var busy := _a.step(dt); busy = _b.step(dt) or busy
	_show(); _grace = maxf(0.0, _grace - dt); busy = busy or _grace > 0.0
	if pressed:
		busy = true; _down_t += dt
		if _hold_s() > 0.0 and _down_t >= _hold_s() and not _long: _long = true; _sound("on", 0.0, 0.8); long_press.emit(); _refresh()
		if _auto > 0.0 and _down_t >= _auto: release()
	if cover_open:
		busy = true; _idle += dt
		if _idle > float(opts.get("cover_s", 7.0)) and not HwHub.aimed_at(self): _cover(false)
	if not busy: set_process(false)

# ================================================================== words
func noun() -> String:
	if what != "": return what
	var n: String = label if label != "" else {"breaker": "Breaker", "breaker_big": "Main breaker", "toggle": "Switch", "toggle_guard": "Switch", "button": "Button", "button_latch": "Button", "mushroom": "Emergency stop", "rotary": "Selector", "key": "Key switch", "knob": "Knob", "rocker": "Switch", "call_point": "Fire alarm point", "lever": "Lever"}[kind]
	return n + " breaker" if kind.begins_with("breaker") and not n.to_lower().contains("breaker") else n

## A board's own sentence. On a dial "Turn to change" is left out: left and right are written beside it.
func _said(t: String) -> String: return t.trim_suffix(". Turn to change").trim_suffix(". Scroll to turn it") if dial() else t

func text_of(i: int) -> String: return String(positions[i])

## The present state and what a click does, in one plain sentence pair.
func describe() -> String:
	var n := noun(); var say: Variant = opts.get("say")
	if blocked != "": return "%s: %s" % [n, blocked]
	if say is Callable and say.is_valid(): return _said(str(say.call(value)))
	if say is Dictionary and say.has(value): return _said(str(say[value]))
	match kind:
		"breaker", "breaker_big": return {"on": "%s is ON. Switch it off", "off": "%s is OFF. Switch it on", "tripped": "%s has TRIPPED. Push it to off first"}[value] % n
		"button", "button_latch":
			var s := ""
			if opts.has("action"): s = "%s. Press to %s" % [n, opts.action]
			elif kind == "button" and not _read.is_valid() and _hold_s() > 0.0: return "%s. Hold to %s" % [n, opts.get("hold_action", "restart it")]      # a short press does nothing
			elif kind == "button" and not _read.is_valid(): s = "%s. Press the button" % n
			else: s = ("%s is ON. Press to switch it off" if value else "%s is OFF. Press to switch it on") % n
			return s + (", hold to %s" % opts.get("hold_action", "restart it") if _hold_s() > 0.0 else "")
		"mushroom": return "%s is PUSHED IN. Twist it to release" % n if value else "%s. Push to %s" % [n, opts.get("action", "stop at once")]
		"call_point": return "%s is SET OFF. Fit a new glass" % n if value else "%s. Break the glass to %s" % [n, opts.get("action", "sound the fire alarm")]
		"knob": return "%s is at %s" % [n, amount()]
	var i := index(); var to := posmod(i + 1, values.size()); var plain: bool = positions.size() == 2 and String(positions[0]).to_lower() == "off" and String(positions[1]).to_lower() == "on"
	var verb: String = {"rotary": "Turn", "key": "Turn the key", "lever": "Move it"}.get(kind, "Switch")
	var s := "%s is %s. " % [n, text_of(i).to_upper()] if plain else "%s is at %s. " % [n, text_of(i)]
	if kind == "toggle_guard" and not cover_open: return s + "Lift the cover first"
	if plain: return s + ("Switch it off" if i == 1 else "Switch it on")
	if dial(): return s.trim_suffix(". ")
	return s + ("%s to %s" % [verb, text_of(to)] if kind != "rocker" or values.size() == 2 else "Press the end you want")

## The number a knob shows, with its unit.
func amount() -> String:
	return "%.*f%s" % [int(opts.get("digits", 0 if _step >= 1.0 else 1)), float(value), opts.get("unit", "")] if kind == "knob" else str(value)

func _refresh() -> void:
	if not _ready_yet: return
	prompt = describe(); look.light(lit())

func _enter_tree() -> void: HwHub.join(self)
func _exit_tree() -> void: HwHub.leave(self)
