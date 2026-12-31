class_name HwLook
extends Node3D
## What a switch looks like: its plate, its lettering and where its moving parts are. Hw tells it what to show. Everything fixed and moving is one mesh
## (parts move in the shader), the lettering is a second one: two draw calls, and equal switches are drawn together.

const CAP := 0.007                   ## height of the capitals on a plate: readable at arm's length and a bit more
const NAME := 0.0056                 ## of the names of the positions
const M := 0.0065                    ## margin
const TH := 0.0022                   ## thickness of a plate
## kind: [colour, pivot of part 1, pivot of part 2]
const KIND := {"breaker": ["blue", Vector3(0, 0.003, 0.030), Vector3.ZERO], "breaker_big": ["red", Vector3(0, 0, 0.034), Vector3.ZERO], "toggle": ["", Vector3(0, 0, 0.0076), Vector3.ZERO], "toggle_guard": ["red", Vector3(0, 0, 0.0076), Vector3(0, 0.022, 0.0076)],
	"button": ["green", Vector3.ZERO, Vector3.ZERO], "button_latch": ["amber", Vector3.ZERO, Vector3.ZERO], "mushroom": ["red", Vector3.ZERO, Vector3.ZERO], "rotary": ["black", Vector3.ZERO, Vector3.ZERO], "key": ["black", Vector3.ZERO, Vector3.ZERO], "knob": ["alu", Vector3.ZERO, Vector3.ZERO],
	"rocker": ["black", Vector3(0, 0, 0.001), Vector3.ZERO], "call_point": ["red", Vector3(0, 0.018, 0.0426), Vector3(0, -0.026, 0.0426)], "lever": ["black", Vector3(0, 0, -0.018), Vector3.ZERO]}
var size := Vector2.ZERO             ## the room it takes on the panel
var box := AABB()                    ## what the player can point at
var reach := 0.014                   ## up and down from the middle to the ends of the control
var seed_ := 0
var hw: Hw
var body: MeshInstance3D
var letters: MeshInstance3D
var _pivot := [Vector3.ZERO, Vector3.ZERO]
var _off := Vector3.ZERO             ## where the control stands on its plate
var _glow := Vector3.ONE
var _fixed_level := false

func setup(h: Hw) -> HwLook:
	hw = h; seed_ = int(h.opts.get("seed", absi(hash(h.label + h.what + h.kind)) % 997))
	var c: Variant = h.opts.get("color", KIND[h.kind][0]); _glow = HwKit.glow(c, Color(0.9, 0.9, 0.85))
	body = HwKit.show_mesh(null, HwKit.body()); letters = HwKit.show_mesh(null, HwKit.printing(), false); add_child(body); add_child(letters)
	if h.kind in ["mushroom", "call_point", "rocker", "button", "button_latch"]: letters.set_meta("moves", true)
	_build(h.label)
	var t := HwKit.lin(HwKit.ink(c, Color(0.4, 0.4, 0.4)), seed_ * 0.137); body.set_instance_shader_parameter("tint", t); body.set_instance_shader_parameter("age", 0.35 + 0.4 * fposmod(seed_ * 0.618, 1.0)); letters.sorting_offset = 0.01
	if h.opts.has("level"): set_level(h.opts.level)
	pose(0.0, 0.0); return self

func _ready() -> void:
	if not _fixed_level: _fixed_level = true; _level(HwKit.level_at(self))

## How much of the daylight, the ceiling lights and the desk lamps arrives here (0..1 each). Found out by itself in the big tower.
func set_level(l: Vector3) -> void: _fixed_level = true; _level(l)
func _level(l: Vector3) -> void:
	for m in [body, letters]: m.set_instance_shader_parameter("level", l)

## The small lamp in a key of a strip: "" = off, or a colour of HwKit ("amber" "green" "red" "white" "blue").
var _lamp := "-"
func lamp(c: String) -> void:
	if c == _lamp: return
	_lamp = c; var g := HwKit.glow(c if c != "" else "grey", Color(0.4, 0.4, 0.4)); body.set_instance_shader_parameter("tint", HwKit.lin(HwKit.ink(c if c != "" else "grey"), seed_ * 0.137) * (Vector4(1, 1, 1, 1) if c != "" else Vector4(0.25, 0.25, 0.25, 1)))
	body.set_instance_shader_parameter("lit", Vector4(g.x, g.y, g.z, 1.15 if c != "" else 0.0))
## Light behind the engraving, 0..1: at night, set by the brightness knob of the strip.
func backlight(v: float) -> void: letters.set_instance_shader_parameter("back", Vector4(1.0, 0.86, 0.66, v))

func set_label(t: String) -> void: if letters: _build(t); pose(_pa, _pb)
func hot(on: bool) -> void: body.set_instance_shader_parameter("hot", 1.0 if on else 0.0)
func light(on: bool) -> void:
	if hw.opts.has("strip") and hw.kind.begins_with("button"): return          # its lamp has its own mind: lamp()
	body.set_instance_shader_parameter("lit", Vector4(_glow.x, _glow.y, _glow.z, 0.95 if on else 0.0))

## Half of the angle a selector turns through.
func spread() -> float: return minf(deg_to_rad(45.0) * (hw.values.size() - 1) * 0.5, deg_to_rad(120.0)) if hw.kind != "knob" else deg_to_rad(135.0)

# ================================================================== movement
var _pa := 0.0
var _pb := 0.0
## a, b: how far the two moving parts are along their ways (see Hw._aim_parts)
func pose(a: float, b: float) -> void:
	_pa = a; _pb = b; var A := Quaternion.IDENTITY; var B := Quaternion.IDENTITY; var s := Vector3.ZERO; var u := Vector3.ZERO; var X := Vector3.RIGHT; var Z := Vector3.BACK
	match hw.kind:
		"breaker": A = Quaternion(X, -a * 0.60 + 0.03); u.y = b * 0.0058
		"breaker_big": A = Quaternion(X, -a * 0.72); u.y = b * 0.018
		"toggle", "toggle_guard": A = Quaternion(X, -a * 0.40); B = Quaternion(X, -b * 2.30)
		"button", "button_latch": s.z = -a * (0.0032 if hw.opts.has("strip") else 0.0046)
		"mushroom": A = Quaternion(Z, -b * 0.55); s.z = -a * 0.0085
		"rotary", "key", "knob": A = Quaternion(Z, -a * spread())
		"rocker": A = Quaternion(X, -a * 0.165)
		"call_point": A = Quaternion(X, b * 0.30); B = Quaternion(X, -b * 0.42); s.z = -b * 0.004; u.z = -b * 0.005; u.y = -b * 0.002
		"lever": A = Quaternion(X, -a * 0.50)
	var p: Vector3 = _pivot[0]; var q: Vector3 = _pivot[1]; s += p - A * p; u += q - B * q
	for m in ([body, letters] if letters.has_meta("moves") else [body]):
		m.set_instance_shader_parameter("q1", Vector4(A.x, A.y, A.z, A.w)); m.set_instance_shader_parameter("t1", Vector4(s.x, s.y, s.z, 0)); m.set_instance_shader_parameter("q2", Vector4(B.x, B.y, B.z, B.w)); m.set_instance_shader_parameter("t2", Vector4(u.x, u.y, u.z, 0))

# ================================================================== layout
## Works from the middle of the control outwards: names of the positions, label above, plate round everything; then all of it moves so that the plate is centred.
func _build(label: String) -> void:
	var o := hw.opts; var k := hw.kind; var pr := HwKit.Print.new(); var plated: bool = o.get("plate", true) is bool and o.get("plate", true); var printed: bool = plated or str(o.get("plate", "")) == "text"
	var color: String = o.get("plate_color", {"mushroom": "yellow", "breaker_big": "grey"}.get(k, "black")); var ink := HwKit.ink_on(color) if plated else HwKit.ink(o.get("ink", "white")); var th := TH if plated else 0.0; pr.z = th + 0.0001
	var shape := k; var half := Vector2(0.014, 0.016); var high := 0.040; var r := [Rect2()]; var names: Array = hw.positions if hw.values.size() > 0 else []; var screws := 2; var extra: Array = []
	var put := func(s: String, at: Vector2, cap: float, align: float) -> void:
		if s == "" or not printed: return
		var w := HwKit.width(s, cap); pr.text(s, at, cap, ink, align); r[0] = r[0].merge(Rect2(at.x - w * (0.5 + 0.5 * align), at.y - cap * 0.5, w, cap))
	if o.has("strip"): _build_strip(label, pr); return
	match k:
		"breaker": _build_breaker(label, pr); return
		"call_point": _build_call_point(label, pr); return
		"breaker_big": half = Vector2(0.086, 0.099); high = 0.140; reach = 0.05; screws = 4
		"toggle": shape = "toggle_tip" if o.has("color") else "toggle"; half = Vector2(0.0105, 0.0125); high = 0.036; reach = 0.011
		"toggle_guard": half = Vector2(0.0135, 0.038); extra = [Vector2(0, -0.0095)]; high = 0.044; reach = 0.014
		"button", "button_latch": shape = "button_square" if o.get("shape", "round") == "square" else "button"; half = Vector2.ONE * (0.0190 if shape == "button_square" else 0.0160); high = 0.016
		"mushroom": half = Vector2.ONE * 0.0245; high = 0.037
		"rotary": half = Vector2.ONE * 0.0190; high = 0.026; screws = 4; reach = 0.016
		"key": half = Vector2.ONE * 0.0155; high = 0.042; screws = 4; reach = 0.014
		"knob": half = Vector2.ONE * 0.0180; high = 0.023; screws = 4; reach = 0.016
		"rocker": shape = "rocker_lit" if o.has("color") else "rocker"; half = Vector2(0.0140, 0.0200); high = 0.016; reach = 0.017
		"lever": half = Vector2(0.0175, 0.0585); high = 0.100; screws = 4; reach = 0.045
	r[0] = Rect2(-half + (extra[0] if not extra.is_empty() else Vector2.ZERO), half * 2.0)
	if printed and k == "breaker_big": pr.shadow(Vector2.ZERO, Vector2(0.0635, 0.0915), 0.003, 0.7)
	elif printed and k == "toggle_guard": pr.shadow(Vector2(0, 0.0015), Vector2(0.0125, 0.022), 0.001, 0.62)
	elif printed: pr.shadow(extra[0] if not extra.is_empty() else Vector2.ZERO, half - Vector2.ONE * 0.0004, (half.x if k in ["button", "button_latch", "mushroom", "rotary", "key", "knob", "toggle"] and shape != "button_square" else 0.003), 0.62)
	# ---- names of the positions
	var c: Rect2 = r[0]; var n := names.size()
	match k:
		"breaker_big":
			put.call("On", Vector2(0.096, 0.066), 0.013, -1.0); put.call("Off", Vector2(0.096, -0.066), 0.013, -1.0); put.call("Tripped", Vector2(0.096, 0.0), 0.0075, -1.0)
			if printed: for q in [-1.0, 1.0]: pr.line(Vector2(0.104, q * 0.012), Vector2(0.104, q * 0.050), 0.0016, ink); pr.text("▲" if q > 0 else "▼", Vector2(0.104, q * 0.050), 0.0055, ink)
			pr.z = 0.0701 + th; pr.text("Halden electric", Vector2(0, 0.043), 0.0046, Color(0.75, 0.75, 0.72), 0.0, false); pr.text("400 V   50 Hz   160 A", Vector2(0, 0.034), 0.0040, Color(0.75, 0.75, 0.72), 0.0, false); pr.text("Orange: tripped", Vector2(0, -0.0525), 0.0044, Color(0.75, 0.75, 0.72), 0.0, false); pr.z = th + 0.0001
		"toggle", "toggle_guard", "rocker":
			if k != "rocker" or o.has("positions"):
				put.call(str(names[n - 1]), Vector2(0, c.end.y + 0.0030 + NAME * 0.5), NAME, 0.0); put.call(str(names[0]), Vector2(0, c.position.y - 0.0030 - NAME * 0.5), NAME, 0.0)
				if n == 3: put.call(str(names[1]), Vector2(c.end.x + 0.0035, 0), NAME, -1.0); screws = 4
			else:
				pr.part = 1; pr.z = th + 0.0084; pr.line(Vector2(0, 0.0052), Vector2(0, 0.0094), 0.0013, Color(0.86, 0.86, 0.83)); pr.z = th + 0.0084
				for i in 12: var a := TAU * i / 12.0; var b := TAU * (i + 1) / 12.0; pr.line(Vector2(0, -0.0073) + Vector2.from_angle(a) * 0.0020, Vector2(0, -0.0073) + Vector2.from_angle(b) * 0.0020, 0.0010, Color(0.86, 0.86, 0.83))
				pr.part = 0; pr.z = th + 0.0001
		"rotary", "key":
			var rr := half.x + 0.0052; var sp := minf(deg_to_rad(45.0) * (n - 1) * 0.5, deg_to_rad(120.0))
			for i in n:
				var a := lerpf(-sp, sp, float(i) / (n - 1)); var d := Vector2(sin(a), cos(a))
				if printed: pr.line(d * (half.x + 0.0008), d * (half.x + 0.0036), 0.0010, ink)
				var side := 0.0 if absf(d.x) < 0.25 else -signf(d.x); put.call(str(names[i]), d * rr + Vector2(0, NAME * 0.5 if side == 0.0 else 0.0), NAME, side)
		"knob":
			var marks := int(o.get("marks", 5)); var sp := deg_to_rad(135.0)
			for i in (marks - 1) * 4 + 1:
				var a := lerpf(-sp, sp, float(i) / ((marks - 1) * 4)); var d := Vector2(sin(a), cos(a)); var big := i % 4 == 0
				if printed: pr.line(d * (half.x + 0.0010), d * (half.x + (0.0042 if big else 0.0028)), 0.0009 if big else 0.0006, ink)
				if big and marks > 1:
					var v := lerpf(hw._lo, hw._hi, float(i) / ((marks - 1) * 4)); var side := 0.0 if absf(d.x) < 0.25 else -signf(d.x); put.call("%.*f" % [int(o.get("mark_digits", 0 if hw._hi - hw._lo >= marks - 1 else 1)), v], d * (half.x + 0.0058) + Vector2(0, 0.0026 if side == 0.0 else 0.0), 0.0050, side)
			if o.has("unit"): put.call(str(o.unit).strip_edges(), Vector2(0, -half.y - 0.0055), 0.0044, 0.0)
		"lever": for i in n: put.call(str(names[i]), Vector2(half.x + 0.0035, lerpf(-0.045, 0.045, float(i) / (n - 1))), NAME, -1.0)
		"button", "button_latch":
			if o.has("cap"):
				var ls := str(o.cap).split("|"); var cap := 0.0056 if shape == "button_square" else 0.0050; var wide := 0.0
				for l in ls: wide = maxf(wide, HwKit.width(l, cap))
				cap *= minf(1.0, (0.0250 if shape == "button_square" else 0.0165) / maxf(wide, 0.001)); pr.part = 1; pr.z = th + (0.01172 if shape == "button_square" else 0.00985); pr.lines(ls, cap * (ls.size() * 1.45 - 0.45) * 0.5, 0.0, cap, HwKit.ink(o.get("cap_ink", "black")), 0.0, false); pr.part = 0; pr.z = th + 0.0001
		"mushroom":
			pr.part = 1; pr.z = th + 0.0344
			for i in 3:
				var a := TAU * i / 3.0; pr.arc(Vector2.ZERO, 0.0098, a, a - 1.15, 0.0015, Color(0.92, 0.90, 0.86)); var e := Vector2.from_angle(a - 1.15) * 0.0098; var d := Vector2.from_angle(a - 1.15 - PI / 2.0)
				pr.line(e - d.rotated(0.75) * 0.0036 + d * 0.0010, e + d * 0.0010, 0.0014, Color(0.92, 0.90, 0.86)); pr.line(e - d.rotated(-0.75) * 0.0036 + d * 0.0010, e + d * 0.0010, 0.0014, Color(0.92, 0.90, 0.86))
			pr.part = 0; pr.z = th + 0.0001
	# ---- label above
	var cap := float(o.get("cap_size", 0.012 if k == "breaker_big" else CAP)); var top: float = r[0].end.y
	if label != "" and printed:
		var ls := HwKit.broken(label, cap, maxf(float(o.get("wrap", 0.088)), r[0].size.x)); var hh := cap * (ls.size() * 1.45 - 0.45); var wide := 0.0
		for l in ls: wide = maxf(wide, HwKit.width(l, cap))
		pr.lines(ls, top + 0.0048 + hh, 0.0, cap, ink); r[0] = r[0].merge(Rect2(-wide * 0.5, top, wide, 0.0048 + hh))
	# ---- the plate, symmetrical left and right (the main breaker has its names on one side only)
	c = r[0]; var hw_ := maxf(-c.position.x, c.end.x); var x0 := -hw_ if k != "breaker_big" else c.position.x; var x1 := hw_ if k != "breaker_big" else c.end.x
	var side := M + (0.0062 if screws == 4 else 0.0) if plated else 0.0
	if screws == 2 and plated: side = maxf(M, half.x + 0.0130 - hw_)
	var w := maxf(x1 - x0 + side * 2.0, float(o.get("plate_min", Vector2.ZERO).x)); var h := maxf(c.size.y + (M * 2.0 if plated else 0.0), float(o.get("plate_min", Vector2.ZERO).y)); w = ceilf(w * 500.0) / 500.0; h = ceilf(h * 500.0) / 500.0
	var mid := Vector2((x0 + x1) * 0.5, c.get_center().y); size = Vector2(w, h); _off = Vector3(-mid.x, -mid.y, th); pr.move(Vector3(-mid.x, -mid.y, 0))
	var bits := HwKit.plate(w, h, Vector2.ZERO, color, int(o.get("screws", screws))) if plated else []
	bits.append([shape, Transform3D(Basis(), _off), Vector2.ZERO, -1]); HwKit.wear(body, HwKit.mesh(bits)); letters.mesh = pr.commit()
	for i in 2: _pivot[i] = KIND[k][1 + i] + _off
	var pad := 0.004; var hb := half + Vector2(pad, pad); var mb: Vector2 = (extra[0] if not extra.is_empty() else Vector2.ZERO) - mid
	box = AABB(Vector3(-w * 0.5, -h * 0.5, 0), Vector3(w, h, 0.004)); if not plated: box = AABB(Vector3(mb.x - hb.x, mb.y - hb.y, 0), Vector3(hb.x * 2.0, hb.y * 2.0, 0.004))
	box = box.merge(AABB(Vector3(mb.x - hb.x, mb.y - hb.y, 0), Vector3(hb.x * 2.0, hb.y * 2.0, minf(high, 0.045 if k != "breaker_big" else high)))); reach_mid = _off.y

var reach_mid := 0.0                 ## height of the control on its plate

# ------------------------------------------------------------------ on a strip under a screen (core/control_strip.gd): no plate of its own, engraved straight into the metal
const ENGRAVED := 0.0040             ## capitals under a control
const PLACE := 0.0035                ## of the names of the positions (a dial: opts.place_size)
const ENGRAVING := Color(0.80, 0.81, 0.80)
var names := []                      ## [where, value index]: a click on a name turns the switch there
var foot := 0.0                      ## how far the control itself reaches down from its middle
## opts.strip: "s" "m" "l" for a knob, or the size of a key (Vector2 in m); drop: how far below the middle the name stands
func _build_strip(label: String, pr: HwKit.Print) -> void:
	var o := hw.opts; var k := hw.kind; var bits := []; var r := Rect2(); var z := 0.0; var ink := ENGRAVING; names = []; pr.z = 0.0001
	var put := func(s: String, at: Vector2, cap: float, align: float) -> Rect2:
		var w := HwKit.width(s, cap); pr.text(s, at, cap, ink, align); return Rect2(at.x - w * (0.5 + 0.5 * align), at.y - cap * 0.5, w, cap)
	match k:
		"knob":
			var size_: String = str(o.strip); var rad: float = {"s": 0.0125, "m": 0.0145, "l": 0.0160}.get(size_, 0.0145); var around: bool = o.get("endless", false); foot = rad; reach = rad; r = Rect2(-Vector2.ONE * (rad + 0.007), Vector2.ONE * (rad + 0.007) * 2.0)
			pr.shadow(Vector2(0, -0.0016), Vector2.ONE * rad, rad, 0.75)
			var n := 24 if around else 10
			for i in (n if around else n + 1): var a: float = TAU * i / n if around else lerpf(-deg_to_rad(135.0), deg_to_rad(135.0), float(i) / n); var d := Vector2(sin(a), cos(a)); var big: bool = i % (6 if around else 5) == 0; pr.line(d * (rad + 0.0022), d * (rad + (0.0062 if big else 0.0046)), 0.0006 if big else 0.00045, ink)
			bits.append([{"s": "s_knob_s", "l": "s_knob_l"}.get(size_, "s_knob"), Transform3D.IDENTITY, Vector2.ZERO, -1]); z = 0.019
		"rotary":
			var n := hw.values.size(); var sp := minf(deg_to_rad(45.0) * (n - 1) * 0.5, deg_to_rad(120.0)); foot = 0.0154; reach = 0.0154; r = Rect2(-0.0160, -0.0160, 0.032, 0.032); pr.shadow(Vector2(0, -0.0016), Vector2.ONE * 0.0144, 0.0144, 0.75)
			for i in n:
				var a := lerpf(-sp, sp, float(i) / (n - 1)); var d := Vector2(sin(a), cos(a)); pr.line(d * 0.0172, d * 0.0208, 0.0007, ink)
				var ph := float(o.get("place_size", PLACE)); var side := 0.0 if absf(d.x) < 0.25 else -signf(d.x); var q: Rect2 = put.call(str(hw.positions[i]), d * 0.0226 + Vector2(0, ph * 0.55 if side == 0.0 else 0.0), ph, side); names.append([q, i]); r = r.merge(q)
			bits.append(["s_rotary", Transform3D.IDENTITY, Vector2.ZERO, -1]); z = 0.0185
		"toggle":
			foot = 0.0150; reach = 0.011; r = Rect2(-0.0105, -0.0150, 0.021, 0.030); pr.shadow(Vector2.ZERO, Vector2.ONE * 0.0092, 0.0092, 0.7)
			for i in hw.values.size(): var q: Rect2 = put.call(str(hw.positions[i]), Vector2(0.0135, lerpf(-0.0085, 0.0085, float(i) / (hw.values.size() - 1))), PLACE, -1.0); names.append([q, i]); r = r.merge(q)
			bits.append(["toggle", Transform3D.IDENTITY, Vector2.ZERO, -1]); z = 0.034
		"button", "button_latch":
			var s: Vector2 = o.strip; var white: bool = str(o.get("color", "")) == "white"; foot = s.y * 0.5; reach = s.y * 0.5; r = Rect2(-s * 0.5, s); pr.shadow(Vector2(0, -0.0008), s * 0.5 - Vector2.ONE * 0.0005, 0.002, 0.8)
			var glows: bool = o.get("glows", false); var add := s - Vector2(0.0218, 0.0198); bits.append(["s_key", Transform3D.IDENTITY, add, 9 if glows else HwKit.PLATES["cream" if white else "charcoal"]])      # 9: plastic with a lamp behind it
			var lamped: bool = o.get("lamp", not white); var up := s.y * 0.5 - 0.0050
			if lamped: bits.append(["s_lamp", Transform3D(Basis(), Vector3(0, up, 0)), Vector2.ZERO, -1])
			var ls := str(o.get("cap", "")).split("|"); var cap := float(o.get("cap_size", 0.0036)); var wide := 0.0
			for l in ls: wide = maxf(wide, HwKit.width(l, cap))
			cap *= minf(1.0, (s.x - 0.0060) / maxf(wide, 0.001)); pr.part = 1; pr.z = 0.00938; var hh := cap * (ls.size() * 1.45 - 0.45); pr.lines(ls, hh * 0.5 - (0.0024 if lamped else 0.0), 0.0, cap, Color(0.06, 0.06, 0.065) if white else Color(0.88, 0.885, 0.88), 0.0, false); pr.part = 0; pr.z = 0.0001; z = 0.0095
	if label != "": var q: Rect2 = put.call(label, Vector2(0, -float(o.get("drop", foot + 0.0105))), float(o.get("cap_size", ENGRAVED)) if not k.begins_with("button") else ENGRAVED, 0.0); r = r.merge(q)
	var hw_ := maxf(-r.position.x, r.end.x); size = Vector2(hw_ * 2.0, r.size.y); set_meta("rect", r); _off = Vector3.ZERO; reach_mid = 0.0; HwKit.wear(body, HwKit.mesh(bits)); letters.mesh = pr.commit()
	for i in 2: _pivot[i] = KIND[k][1 + i]
	box = AABB(Vector3(-foot - 0.002, -foot - 0.002, 0), Vector3(foot * 2.0 + 0.004, foot * 2.0 + 0.004, z))
	if k.begins_with("button"): box = AABB(Vector3(r.position.x, r.position.y if label == "" else -foot, 0), Vector3(r.size.x, foot * 2.0, z))
	for q in names: var b: Rect2 = (q[0] as Rect2).grow(0.0020); box = box.merge(AABB(Vector3(b.position.x, b.position.y, 0), Vector3(b.size.x, b.size.y, 0.002)))

## Other words on a key of a strip, or the same ones in another colour. note: small, at the right end of a long key.
func recap(t: String, ink: Color, note := "") -> void:
	var pr := HwKit.Print.new(); var s: Vector2 = hw.opts.strip; var cap := float(hw.opts.get("cap_size", 0.0036)); pr.part = 1; pr.z = 0.00938; cap *= minf(1.0, (s.x - 0.0060) / maxf(HwKit.width(t, cap), 0.001))
	pr.text(t, Vector2.ZERO, cap, ink, 0.0, false); if note != "": pr.text(note, Vector2(s.x * 0.5 - 0.0110, 0.0), cap * 0.72, ink, 1.0, false)
	letters.mesh = pr.commit()
## Matt plastic: the letters are read under any lamp.
func matt() -> void: body.set_instance_shader_parameter("dull", 1.0)
## A long key with a lamp behind it: lit while it can be used, dark while it cannot.
func shine(c: Color, on: bool) -> void:
	var l := HwKit.lin(c, seed_ * 0.137); body.set_instance_shader_parameter("tint", l); body.set_instance_shader_parameter("lit", Vector4(l.x, l.y, l.z, 1.5 if on else 0.0))

## Which name of a position lies under this point, or -1.
func name_at(at: Vector2) -> int:
	if at == Vector2.INF: return -1
	for q in names: if (q[0] as Rect2).grow(0.0025).has_point(at): return q[1]
	return -1

## The origin is the middle of the breaker itself, so that rows line up; the label hangs beside it.
func _build_breaker(label: String, pr: HwKit.Print) -> void:
	var o := hw.opts; var poles := clampi(int(o.get("poles", 1)), 1, 3); var w := 0.018 * poles; var h := 0.092; var bits := [["breaker%d" % poles, Transform3D.IDENTITY, Vector2.ZERO, -1]]; var side: String = o.get("side", "right"); reach = 0.016; _pivot = [KIND.breaker[1], Vector3.ZERO]
	size = Vector2(w, h); box = AABB(Vector3(-w * 0.5, -h * 0.5, 0), Vector3(w, h, 0.048)); pr.z = 0.0392; pr.text("%d" % int(o.get("amps", 16)), Vector2(0, 0.0177), 0.0048 if poles > 1 else 0.0044, Color(0.07, 0.07, 0.08), 0.0, false); pr.text("230 V" if poles == 1 else "400 V", Vector2(0, -0.0192), 0.0024, Color(0.25, 0.26, 0.28), 0.0, false); pr.z = 0.0001
	pr.shadow(Vector2.ZERO, Vector2(w * 0.5, 0.0425), 0.001, 0.6)
	if side != "none" and label != "" and o.get("plate", true):
		var color: String = o.get("plate_color", "black"); var lw := float(o.get("label_w", 0.112)); var cap := float(o.get("cap_size", 0.0076)); var ls := HwKit.broken(label, cap, lw - 0.026, 2); var wide := 0.0
		for l in ls: wide = maxf(wide, HwKit.width(l, cap))
		if wide > lw - 0.024: cap *= (lw - 0.024) / wide
		var hh := cap * (ls.size() * 1.45 - 0.45); var ph := ceilf((hh + 0.0100) * 500.0) / 500.0; var x := (w * 0.5 + 0.004 + lw * 0.5) * (-1.0 if side == "left" else 1.0)
		bits.append_array(HwKit.plate(lw, ph, Vector2(x, 0.0), color, 2)); pr.z = TH + 0.0001; pr.lines(ls, hh * 0.5, x, cap, HwKit.ink_on(color)); size.x += lw + 0.004; box = box.merge(AABB(Vector3(x - lw * 0.5, -maxf(ph, 0.05) * 0.5, 0), Vector3(lw, maxf(ph, 0.05), 0.003)))
	HwKit.wear(body, HwKit.mesh(bits)); letters.mesh = pr.commit()

func _build_call_point(label: String, pr: HwKit.Print) -> void:
	var white := Color(0.93, 0.92, 0.88); var red := Color(0.60, 0.03, 0.03); _pivot = [KIND.call_point[1], KIND.call_point[2]]; size = Vector2(0.087, 0.087); reach = 0.02; box = AABB(Vector3(-0.0435, -0.0435, 0), Vector3(0.087, 0.087, 0.049))
	pr.shadow(Vector2.ZERO, Vector2(0.0432, 0.0432), 0.007, 0.7); pr.z = 0.0461; var t := label if label != "" else "Fire alarm"; pr.text(t, Vector2(-0.004, 0.0322), minf(0.0066, 0.0066 * 0.056 / HwKit.width(t, 0.0066)), white, 0.0, false)
	pr.z = 0.04345; pr.part = 1; pr.text("Break glass", Vector2(0, 0.0080), 0.0062, red, 0.0, false); pr.part = 2; pr.disc(Vector2(0, -0.0155), 0.0062, Color(0.03, 0.03, 0.03))
	for s in [-1.0, 1.0]: pr.line(Vector2(s * 0.022, -0.0155), Vector2(s * 0.0115, -0.0155), 0.0018, Color(0.03, 0.03, 0.03)); pr.line(Vector2(s * 0.0155, -0.0120), Vector2(s * 0.0112, -0.0155), 0.0018, Color(0.03, 0.03, 0.03)); pr.line(Vector2(s * 0.0155, -0.0190), Vector2(s * 0.0112, -0.0155), 0.0018, Color(0.03, 0.03, 0.03))
	HwKit.wear(body, HwKit.mesh([["call_point", Transform3D.IDENTITY, Vector2.ZERO, -1]])); letters.mesh = pr.commit()
