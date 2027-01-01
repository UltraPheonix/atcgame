class_name HwLamp
extends Node3D
## Everything that shows something but cannot be moved.
##
##   var l := HwLamp.make("pilot", {"label": "Mains", "color": "green"}).bind(func(): return b.mains)
##
## kinds:  led    small light in a bezel            value: bool | 0..1 | "green" "amber" "red" "blue" "white" "off", plus " blink", " fast" (blinks fast), " busy" (network traffic)
##         pilot  22 mm domed lamp                  value: the same
##         tile   alarm window with two lines       value: the same, or "on", "on blink"          opts: lines ["Mains", "lost"], w 0.090, h 0.056, dark: true = a black window, only its letters light up
##         gauge  needle instrument                 value: a number     opts: min, max, unit, marks (numbers on the scale), zones [[from, to, "red"], ...], size (0.096), damping, round: true = needle in the middle
##         seven  segment digits                    value: a number or a text of digits, "-" and "."     opts: digits 4, decimals 0, size (digit height 0.020)
##         bar    row of light segments             value: 0..1         opts: segments 10, w 0.10, h 0.018 (taller than wide = stands up), low (below this it is red)
## opts for all: label, color, seed, value, level, plate (false = no plate), plate_color, plate_min, light: true = it also lights the things around it,
##               tell: a sentence (or Callable -> String) shown when the player looks at it. led: size 0.005 (lens), bezel, side "right" | "left" | "above" | "below", ink, cap_size
## Mounts like Hw: local z = 0 is the panel, front along +z, origin in the middle (led: middle of the lens), `size` = the room it takes.

static var test_all := false         ## the lamp test: every lamp shines
const KINDS := ["led", "pilot", "tile", "gauge", "seven", "bar"]
const SEG := {"0": 63, "1": 6, "2": 91, "3": 79, "4": 102, "5": 109, "6": 125, "7": 7, "8": 127, "9": 111, "-": 64, " ": 0, "E": 121, "F": 113, "L": 56, "P": 115, "H": 118, "C": 57, "A": 119, "r": 80, "o": 92, "b": 124, "d": 94, "n": 84, "t": 120, "_": 8}
var kind := ""
var opts := {}
var value: Variant = null
var label := ""
var size := Vector2(0.01, 0.01)
var body: MeshInstance3D
var letters: MeshInstance3D
var window: MeshInstance3D           ## digits and bars
var _read := Callable()
var _tell: Interactable
var _omni: OmniLight3D
var _t := 0.0
var _now := 0.0                      ## brightness now, or where the needle stands (0..1)
var _speed := 0.0
var _shown := -9.0                   ## what the mesh shows of _now: a blinking lamp is written when it changes, not in every picture
var _want := 0.0
var _way := ""                       ## "" steady, "blink", "fast", "busy"
var _color := Vector3.ONE
var _own := Vector3.ONE
var _pivot := Vector3.ZERO
var _sweep := [PI / 2.0, 0.0]        ## needle angle at min and max
var _fixed_level := false
var _tested := false

static func make(kind_: String, opts_ := {}) -> HwLamp:
	assert(kind_ in KINDS, "HwLamp: no such kind: " + kind_)
	return HwLamp.new()._setup(kind_, opts_)

func _setup(k: String, o: Dictionary) -> HwLamp:
	kind = k; opts = o.duplicate(); name = "Lamp_" + k; label = str(o.get("label", "")); _t = float(absi(hash(label + str(o.get("seed", "")))) % 100) * 0.01 if k == "led" else 0.0
	var c: Variant = o.get("color", {"led": "green", "pilot": "green", "tile": "amber", "seven": "red", "bar": "green"}.get(k, "white")); _own = HwKit.glow(c, Color(0.9, 0.9, 0.85)); _color = _own
	body = HwKit.show_mesh(null, HwKit.body()); letters = HwKit.show_mesh(null, HwKit.printing(), false); add_child(body); add_child(letters); letters.sorting_offset = 0.01
	_build(); var seed_ := int(o.get("seed", absi(hash(label + k)) % 997)); body.set_instance_shader_parameter("tint", HwKit.lin(HwKit.ink(c, Color(0.7, 0.7, 0.66)), seed_ * 0.137)); body.set_instance_shader_parameter("age", 0.35 + 0.4 * fposmod(seed_ * 0.618, 1.0))
	if o.has("level"): set_level(o.level)
	if o.get("light", false): _omni = OmniLight3D.new(); _omni.layers = 3; _omni.omni_range = float(o.get("light_range", 1.2)); _omni.omni_attenuation = 1.6; _omni.light_color = Color(_own.x, _own.y, _own.z); _omni.light_energy = 0.0; _omni.position = Vector3(0, 0, 0.06); _omni.light_cull_mask = 3; add_child(_omni)
	if o.has("tell"):
		_tell = Interactable.new(""); _tell.set_meta("look_only", true); _tell.name = "Tell"; var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(size.x, size.y, 0.016); cs.shape = bx; cs.position.z = 0.008; _tell.add_child(cs); add_child(_tell); _tell.prompt = _told()
	set_value(o.get("value", 0.0 if k in ["gauge", "seven", "bar"] else "off")); _now = _want if k != "gauge" else _goal(); _show(); return self

func _ready() -> void:
	if not _fixed_level: set_level(HwKit.level_at(self))

func set_level(l: Vector3) -> void:
	_fixed_level = true
	for m in [body, letters, window]: if m: m.set_instance_shader_parameter("level", l)

func bind(read: Callable) -> HwLamp: _read = read; poll(); return self

func poll() -> void:
	if _read.is_valid(): set_value(_read.call())
	if _tell: _tell.prompt = _told()
	if test_all != _tested: _tested = test_all; _digits_now(); set_process(true)

func _told() -> String:
	var t: Variant = opts.get("tell", ""); return str(t.call()) if t is Callable else str(t)

## One sentence about it, for prompts and tests.
func describe() -> String:
	if opts.has("tell"): return _told()
	if kind in ["gauge", "seven", "bar"]: return "%s: %s%s" % [label if label != "" else kind.capitalize(), ("%d%%" % roundi(float(value) * 100.0)) if kind == "bar" else (value if value is String else "%.*f" % [int(opts.get("decimals", 0)), float(value)]), str(opts.get("unit", "")) if kind != "bar" else ""]
	return "%s is %s" % [label if label != "" else "Lamp", "on" if _want > 0.0 else "off"]

func set_value(v: Variant) -> void:
	if v == null or (typeof(v) == typeof(value) and v == value): return
	value = v
	match kind:
		"gauge": pass
		"bar": _want = clampf(float(v), 0.0, 1.0)
		"seven": _digits_now()
		_:
			if v is String or v is StringName:
				var b := String(v).split(" "); _way = b[1] if b.size() > 1 else ""; _want = 0.0 if b[0] == "off" else 1.0
				if HwKit.GLOW.has(b[0]): _color = HwKit.glow(b[0])
				elif b[0] == "on": _color = _own
				if kind == "led" or kind == "pilot": if HwKit.COLORS.has(b[0]) and opts.get("seed", null) != -1: _lens(b[0])
			else: _want = clampf(float(v), 0.0, 1.0); _way = ""; _color = _own
	_shown = -9.0; set_process(true)

## A light of several colours has a clear lens in the colour it shows; when dark it is a milky grey.
func _lens(c: String) -> void:
	if not opts.has("color"): body.set_instance_shader_parameter("tint", HwKit.lin(HwKit.ink(c), 1.0))

func _goal() -> float:
	var lo := float(opts.get("min", 0.0)); return clampf((float(value) - lo) / maxf(float(opts.get("max", 1.0)) - lo, 0.0001), -0.03, 1.05)

func _process(dt: float) -> void:
	_t += dt; var busy := false; _tested = test_all
	match kind:
		"gauge":                                          # a needle on a hair spring: it swings over a little and comes to rest
			var k := _goal() if not test_all else 1.0; var w := float(opts.get("speed", 11.0)); var h := minf(dt, 0.05) / 4.0
			for i in 4: _speed += ((k - _now) * w * w - 2.0 * float(opts.get("damping", 0.62)) * w * _speed) * h; _now += _speed * h
			busy = absf(k - _now) > 0.0004 or absf(_speed) > 0.002
			if not busy: _now = k; _speed = 0.0
		"bar": _now = move_toward(_now, 1.0 if test_all else _want, dt * 3.0); busy = _now != (1.0 if test_all else _want)
		"seven": pass
		_:
			var goal := _want
			match _way:
				"blink": goal *= 1.0 if fmod(_t, 1.0) < 0.55 else 0.0
				"fast": goal *= 1.0 if fmod(_t, 0.32) < 0.17 else 0.0
				"busy": goal *= 1.0 if fposmod(sin(floorf(_t * 13.0) * 12.9898) * 43758.5453, 1.0) > 0.42 else 0.12
			if test_all: goal = 1.0
			_now = move_toward(_now, goal, dt * (30.0 if kind == "led" else 9.0)); busy = _way != "" or _now != goal
	if _now != _shown: _show()
	if not busy: set_process(false)

func _show() -> void:
	_shown = _now
	match kind:
		"gauge":
			var q := Quaternion(Vector3.BACK, lerpf(_sweep[0], _sweep[1], _now)); var t := _pivot - q * _pivot; body.set_instance_shader_parameter("q1", Vector4(q.x, q.y, q.z, q.w)); body.set_instance_shader_parameter("t1", Vector4(t.x, t.y, t.z, 0))
		"bar": window.set_instance_shader_parameter("form", Vector4(1.0, float(opts.get("segments", 10)), window.get_meta("aspect"), _now + 0.0001))
		"seven": pass
		"tile" when opts.get("dark", false): letters.set_instance_shader_parameter("back", Vector4(_color.x, _color.y, _color.z, _now * 5.0))
		_:
			body.set_instance_shader_parameter("lit", Vector4(_color.x, _color.y, _color.z, _now * float(opts.get("bright", {"led": 2.0, "pilot": 1.25, "tile": 0.60}[kind]))))
			if _omni: _omni.light_energy = _now * float(opts.get("light_energy", 0.35)); _omni.visible = _now > 0.01; _omni.light_color = Color(_color.x, _color.y, _color.z)

func _digits_now() -> void:
	if kind != "seven": return
	var n := clampi(int(opts.get("digits", 4)), 1, 8); var s: String = value if value is String else "%.*f" % [int(opts.get("decimals", 0)), float(value)]; var bits := PackedInt32Array()
	if test_all: s = "8.".repeat(n)
	for ch in s:
		if ch == "." and not bits.is_empty(): bits[bits.size() - 1] |= 128
		else: bits.append(SEG.get(ch, SEG.get(ch.to_upper(), SEG.get(ch.to_lower(), 0))))
	while bits.size() < n: bits.insert(0, 0)
	if bits.size() > n: bits = bits.slice(0, n)
	while bits.size() < 8: bits.append(0)
	window.set_instance_shader_parameter("d0", Vector4(bits[0], bits[1], bits[2], bits[3])); window.set_instance_shader_parameter("d1", Vector4(bits[4], bits[5], bits[6], bits[7]))

# ================================================================== shapes
func _build() -> void:
	var o := opts; var pr := HwKit.Print.new(); var bits := []; var white := Color(0.90, 0.89, 0.85); var th := 0.0
	match kind:
		"led":
			var k := float(o.get("size", 0.005)) / 0.0055; var m: String = "led" if o.get("bezel", true) else "led_small"; var f := Transform3D(Basis.from_scale(Vector3.ONE * (k if m == "led" else k * 1.4)), Vector3.ZERO); bits = [[m, f, Vector2.ZERO, -1]]; size = Vector2.ONE * 0.0092 * k; pr.z = 0.00012
			if label != "":
				var cap := float(o.get("cap_size", 0.0056)); var ink := HwKit.ink(o.get("ink", "white")); var g := size.x * 0.5 + 0.004; var w := HwKit.width(label, cap)
				match o.get("side", "right"):
					"left": pr.text(label, Vector2(-g, 0), cap, ink, 1.0); size.x += w + 0.004
					"above": pr.text(label, Vector2(0, g + cap * 0.3), cap, ink); size.y += cap + 0.004
					"below": pr.text(label, Vector2(0, -g - cap * 0.3), cap, ink); size.y += cap + 0.004
					_: pr.text(label, Vector2(g, 0), cap, ink, -1.0); size.x += w + 0.004
		"pilot": var y := _plated(Vector2.ONE * 0.0155, 0.0155, bits, pr, 2); bits.append(["pilot", Transform3D(Basis(), Vector3(0, y, HwLook.TH if bits.size() > 0 else 0.0)), Vector2.ZERO, -1])
		"tile":
			size = Vector2(float(o.get("w", 0.090)), float(o.get("h", 0.056))); var black: bool = o.get("dark", false); bits = [["tile", Transform3D.IDENTITY, size - Vector2(0.060, 0.060), -1]] if not black else [HwKit.plate(size.x, size.y, Vector2.ZERO, "black", 0)[0]]; pr.shadow(Vector2.ZERO, size * 0.5, 0.0016, 0.5); pr.z = 0.0066 if not black else 0.0024
			var ls: PackedStringArray = PackedStringArray(o.lines) if o.has("lines") else HwKit.broken(label, 0.009, size.x - 0.014, 2); var cap := float(o.get("cap_size", minf(0.0100, (size.y - 0.012) / (ls.size() * 1.45)))); var wide := 0.001
			for l in ls: wide = maxf(wide, HwKit.width(l, cap))
			cap *= minf(1.0, (size.x - 0.013) / wide); pr.lines(ls, cap * (ls.size() * 1.45 - 0.45) * 0.5, 0.0, cap, Color(0.045, 0.045, 0.05) if not black else Color(0.50, 0.51, 0.52), 0.0, false)
			if label == "": label = " ".join(ls)
		"gauge": _build_gauge(bits, pr, white)
		"seven", "bar":
			var n := int(o.get("digits", 4)); var dh := float(o.get("size", 0.020)); var win := Vector2(n * dh * 0.74 + dh * 0.20, dh * 1.55) if kind == "seven" else Vector2(float(o.get("w", 0.10)), float(o.get("h", 0.018)))
			var outer := win * 0.5 + Vector2.ONE * 0.004; var y := _plated(outer, 0.003, bits, pr, 0 if label == "" else 2); th = HwLook.TH if bits.size() > 0 else 0.0
			bits.append(["display", Transform3D(Basis(), Vector3(0, y, th)), win - Vector2(0.052, 0.022), -1]); window = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = win; window = HwKit.show_mesh(q, HwKit.digits(), false); window.position = Vector3(0, y, th + 0.0060); add_child(window); window.set_meta("aspect", win.x / win.y)
			window.set_instance_shader_parameter("form", Vector4(0.0 if kind == "seven" else 1.0, n if kind == "seven" else int(o.get("segments", 10)), win.x / win.y, 0.0)); window.set_instance_shader_parameter("lit", Vector4(_own.x, _own.y, _own.z, float(o.get("bright", 1.9)))); var r := HwKit.glow("red"); window.set_instance_shader_parameter("low", Vector4(r.x, r.y, r.z, float(o.get("low", 0.0))))
	HwKit.wear(body, HwKit.mesh(bits)); letters.mesh = pr.commit()

## A plate with the label above something with half size h; returns how high that thing sits on the plate.
func _plated(h: Vector2, corner: float, bits: Array, pr: HwKit.Print, screws: int) -> float:
	var o := opts
	if not o.get("plate", true) or (label == "" and kind != "pilot"): size = h * 2.0; pr.z = 0.0001; pr.shadow(Vector2.ZERO, h, corner, 0.6); return 0.0
	var color: String = o.get("plate_color", "black"); var cap := float(o.get("cap_size", HwLook.CAP)); var ls := HwKit.broken(label, cap, maxf(float(o.get("wrap", 0.088)), h.x * 2.0)) if label != "" else PackedStringArray(); var wide := 0.0; var lh := 0.0
	if not ls.is_empty(): lh = cap * (ls.size() * 1.45 - 0.45) + 0.0048
	for l in ls: wide = maxf(wide, HwKit.width(l, cap))
	var least: Vector2 = o.get("plate_min", Vector2.ZERO); var w := ceilf(maxf(maxf(wide + HwLook.M * 2.0, h.x * 2.0 + 0.026), least.x) * 500.0) / 500.0; var hh := ceilf(maxf(h.y * 2.0 + lh + HwLook.M * 2.0, least.y) * 500.0) / 500.0; var y := -lh * 0.5
	size = Vector2(w, hh); bits.append_array(HwKit.plate(w, hh, Vector2.ZERO, color, screws)); pr.z = HwLook.TH + 0.0001; pr.shadow(Vector2(0, y), h, corner, 0.62); pr.lines(ls, y + h.y + lh, 0.0, cap, HwKit.ink_on(color)); return y

func _build_gauge(bits: Array, pr: HwKit.Print, _w: Color) -> void:
	var o := opts; var s := float(o.get("size", 0.096)); var k := s / 0.096; size = Vector2(s, s); var ring: bool = o.get("round", false); var ink := Color(0.05, 0.05, 0.055)
	bits.append(["gauge_round" if ring else "gauge", Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO), Vector2.ZERO, -1]); _pivot = (Vector3.ZERO if ring else Vector3(0.031, -0.031, 0.0)) * k; _sweep = [deg_to_rad(125.0), deg_to_rad(-125.0)] if ring else [PI / 2.0, 0.0]
	var r := (0.0350 if ring else 0.0535) * k; var c := Vector2(_pivot.x, _pivot.y); var lo := float(o.get("min", 0.0)); var hi := float(o.get("max", 1.0)); var marks := maxi(2, int(o.get("marks", 6))); var sub := int(o.get("sub", 5)); var a0: float = _sweep[0] + PI / 2.0; var a1: float = _sweep[1] + PI / 2.0
	pr.shadow(Vector2.ZERO, Vector2(s, s) * 0.5, 0.004 * k, 0.6); pr.z = 0.0062 * k
	for z in o.get("zones", []): pr.arc(c, r + (0.0014 if not ring else -0.0012) * k, lerpf(a0, a1, clampf((z[0] - lo) / (hi - lo), 0, 1)), lerpf(a0, a1, clampf((z[1] - lo) / (hi - lo), 0, 1)), 0.0030 * k, HwKit.ink(z[2]))
	pr.arc(c, r, a0, a1, 0.0005 * k, ink); var out := 1.0 if not ring else -1.0
	for i in (marks - 1) * sub + 1:
		var f := float(i) / ((marks - 1) * sub); var d := Vector2.from_angle(lerpf(a0, a1, f)); var big := i % sub == 0; var l := (0.0044 if big else 0.0026) * k * out; pr.line(c + d * r, c + d * (r + l), (0.0010 if big else 0.0005) * k, ink)
		if big: var v := lerpf(lo, hi, f); var t := "%.*f" % [int(o.get("mark_digits", 0 if hi - lo >= marks - 1 else 1)), v]; var cap := float(o.get("cap_size", 0.0047 if not ring else 0.0046)) * k; pr.text(t, c + d * (r + out * (0.0044 * k + cap * 0.55 + HwKit.width(t, cap) * 0.42 * absf(d.x) + cap * 0.25 * absf(d.y))), cap, ink, 0.0, false)
	var unit := str(o.get("unit", "")).strip_edges()
	if ring: pr.text(unit, Vector2(0, -0.0165) * k, 0.0060 * k, ink, 0.0, false); pr.text(label, Vector2(0, -0.0335) * k, minf(0.0046, 0.0046 * 0.050 / maxf(HwKit.width(label, 0.0046), 0.001)) * k, ink, 0.0, false)
	else: pr.text(unit, Vector2(0.0075, -0.0075) * k, 0.0088 * k, ink, 0.0, false); pr.text(label, Vector2(-0.0355, 0.0337) * k, minf(0.0046, 0.0046 * 0.050 / maxf(HwKit.width(label, 0.0046), 0.001)) * k, ink, -1.0, false)
	pr.z = 0.0128 * k; pr.glass(Vector2(0.0405, 0.0405) * k)

func _enter_tree() -> void: HwHub.join(self)
func _exit_tree() -> void: HwHub.leave(self)
