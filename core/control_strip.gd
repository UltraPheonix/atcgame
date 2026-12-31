class_name ControlStrip
extends Node3D
## The metal strip with real controls under a screen. The screen says what it wants in func controls() -> Array, this builds it from systems/hardware (Hw),
## screws it on under the glass and joins both ways: the control shows what is true (it follows when the screen changes by itself) and moving it tells the screen.
## tower/tower.gd makes one for every PanelScreen whose content has controls(). Everything about it, with examples: docs/screens/KIT.md.
##
## One control is a Dictionary:
##   kind    "knob"   an amount: min, max, step, read, write(value). size "s" "m" "l"
##           "list"   a big knob without ends that walks through a list: write(+1 or -1), press() when it is pushed in (or Return)
##           "turn"   one of several: values [value, ...], text for each in names ["10", "20"], read, write(value)
##           "switch" a metal toggle: read -> bool, write(bool). names ["Off", "On"]
##           "key"    press(), lamp() -> "" | "amber" | "green" | "red" | "white". A bool is understood too: true = green
##           "wide"   the long white key at the foot of the strip: press()
##           "bar"    the long key of the radio that sends: text() and ready() are asked all the time, it is lit while it can be used. note: small at its right end, press().
##                    A strip with a bar has another order: one row of short words on top ("keys" with one row), the bar below them, the one knob at the right (_make_call)
##           "bright" the brightness knob of this screen, ready made
##   id      name in the program: strip.control("range")
##   text    engraved on it or under it
##   say     what the hand reads beside the crosshair, if it is not the same as the text
##   dim     a key of such a row: () -> bool, true = its letters are faint because it cannot be used now
##   wide    m, a wider key.   gap  m, more room before it.   n  1..6, the number key that presses it (keys without n are counted through)
##   row     "keys" only: several keys in a block: {kind = "keys", cols = 3, keys = [{id, text, press, lamp}, ...]}

const H := 0.100                     ## m, height of the plate
const GAP := 0.013                   ## between the bezel and the strip
const TILT := 14.0                   ## degrees: the strip lies flatter than the glass
const KEY_H := 0.020
const LAMPS := {"on": "green", "true": "green", "false": "", "wait": "amber", "bad": "red"}

var panel: PanelScreen
var width := 0.27
var high := H
## o: width (m), x (m to the right of the middle of the glass), high, tilt, gap: "strip" of a screen in core/panel_registry.gd
var framed := true                   ## leaning into the screen shows the strip too (false: it lies elsewhere, as on the console of the boss)
var items := {}                      ## id -> Hw
var info := {}                       ## id -> its Dictionary
var keys: Array[String] = []         ## what the number keys press, in order
var main_id := ""                    ## what Return presses when the pointer is on nothing: the white key, or the list knob
var list_id := ""
var bright := 0.72:                  ## the brightness knob: the glass and, at night, the light behind the engraving
	set(v):
		var w := clampf(v, 0.0, 1.0); bright = w      # w and not bright: reading it here asks the glass, which still has the old value
		if is_instance_valid(panel): panel.bright = w
	get: return panel.bright if is_instance_valid(panel) else bright
var _back := -1.0
var _ask := 0.0
var _t := 0.0
var _letters: Array[MeshInstance3D] = []

## null when this screen wants no controls.
static func for_panel(p: PanelScreen, o := {}) -> ControlStrip:
	if p.content == null or not p.content.has_method("controls"): return null
	var l: Array = p.content.controls(); if l.is_empty(): return null
	var s := ControlStrip.new(); s.panel = p; s.width = float(o.get("width", p.size_m.x + 0.014)); s.high = float(o.get("high", H)); s._make(l)
	s.place(float(o.get("tilt", TILT)), float(o.get("gap", GAP)), float(o.get("x", 0.0)))
	return s

## Under the glass, its upper edge just in front of the bezel.
func place(tilt := TILT, gap := GAP, x := 0.0) -> void:
	transform = Transform3D(Basis(), Vector3(x, -panel.size_m.y * 0.5 - gap, 0.006)) * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(tilt)), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -high * 0.5, 0))

func control(id: String) -> Hw: return items.get(id)

## A number key, 1 to 6. True when there was something to press.
func press_key(n: int) -> bool:
	if n < 1 or n > keys.size(): return false
	items[keys[n - 1]].push(); return true

# ================================================================== building
func _make(l: Array) -> void:
	name = "Strip"
	# the metal: a housing, a plate on it with bevelled edges, four screws
	var s := Vector2(width - 0.060, high - 0.060)
	var bits := [["s_house", Transform3D.IDENTITY, s, -1], ["s_plate", Transform3D(Basis(), Vector3(0, 0, 0.0003)), s - Vector2.ONE * 0.007, HwKit.PLATES.charcoal], ["s_screws", Transform3D(Basis(), Vector3(0, 0, 0.0003)), s - Vector2.ONE * 0.007, -1]]
	var metal := HwKit.show_mesh(HwKit.mesh(bits), HwKit.body()); metal.name = "Metal"; metal.set_instance_shader_parameter("age", 0.45); metal.set_instance_shader_parameter("tint", Vector4(0.05, 0.05, 0.05, float(hash(panel.id) % 97) * 0.137)); add_child(metal)
	# looking at the metal means the screen above it; its own body lies behind the controls
	var f := StaticBody3D.new(); f.collision_layer = 8; f.collision_mask = 0; f.set_meta("panel_frame", panel); f.set_meta("strip", self); add_child(f)
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(width, high, 0.020); cs.shape = b; cs.position.z = -0.012; f.add_child(cs)
	if l.any(func(d): return d.kind == "bar"): _make_call(l); return
	# what stands where: the wide key takes the foot of the strip, everything else shares the rest evenly
	var foot: Array = []; var top: Array = []
	for d: Dictionary in l:
		if d.kind == "wide": foot.append(d)
		elif d.kind == "keys": top.append(_block(d))
		else: top.append(d)
	var y0 := -high * 0.5; var base := 0.0
	if not foot.is_empty():
		var w: float = (width - 0.030 - 0.006 * (foot.size() - 1)) / foot.size(); base = 0.030
		for i in foot.size(): var d: Dictionary = foot[i]; var h := _build(d, {"strip": Vector2(w, 0.022), "cap_size": 0.0050}); h.position = Vector3(-width * 0.5 + 0.015 + w * 0.5 + i * (w + 0.006), y0 + 0.008 + 0.011, _top()); main_id = str(d.id)
	var room := Rect2(-width * 0.5 + 0.009, y0 + base, width - 0.018, high - base); var small := base > 0.0
	var made := []; var sum := 0.0
	for d: Dictionary in top:
		var g: Array = _group(d, small); made.append(g); sum += g[1] + float(d.get("gap", 0.0))
	var free := (room.size.x - sum) / (made.size() + 1); var x := room.position.x + free
	if free < 0.0005: push_warning("ControlStrip %s: %d mm too much for one strip" % [panel.id, roundi(-free * (made.size() + 1) * 1000.0)])
	for i in made.size():
		var g: Array = made[i]; x += float(top[i].get("gap", 0.0))
		for q in g[0]: var h: Hw = q[0]; var at: Vector2 = q[1]; h.position = Vector3(x + g[2] + at.x, room.position.y + room.size.y * 0.5 + at.y, _top())
		x += g[1] + free
	for id in items:
		var d: Dictionary = info[id]
		if d.kind in ["key", "wide"] and not d.has("n") and d.kind == "key": keys.append(id)
		if d.kind == "list" and list_id == "": list_id = id
	for id in items: if info[id].has("n"): keys.insert(clampi(int(info[id].n) - 1, 0, keys.size()), id)
	if main_id == "": main_id = list_id

func _top() -> float: return 0.0025

## The metal of the radio: large letters, because everything here is a word one says.
const CALL_KEY := 0.027
const CALL_BAR := 0.0324
const CALL_INK := [Color(0.90, 0.88, 0.83), Color(0.60, 0.58, 0.54)]
const BAR := [[Color(0.84, 0.80, 0.70), Color(0.105, 0.098, 0.094)], [Color(0.40, 0.375, 0.34), Color(0.66, 0.635, 0.585)]]      ## the plastic and its letters: lit, and dark
func _make_call(l: Array) -> void:
	var side := 0.0145; var knob := 0.062; var x0 := -width * 0.5 + side; var w := width - side * 2.0 - knob; var y := (CALL_KEY + 0.009 + CALL_BAR) * 0.5
	for d: Dictionary in l:
		match str(d.kind):
			"keys":
				var ws := []; var sum := 0.0; for q: Dictionary in d.keys: ws.append(HwKit.width(str(q.text), 0.0066) + 0.016); sum += ws[-1]
				var gap := 0.0036; var more: float = (w - gap * (ws.size() - 1) - sum) / ws.size(); var x := x0
				for i in ws.size(): var q: Dictionary = d.keys[i]; q.kind = "key"; var kw: float = ws[i] + more; var h := _build(q, {"strip": Vector2(kw, CALL_KEY), "cap_size": 0.0066}); h.position = Vector3(x + kw * 0.5, y - CALL_KEY * 0.5, _top()); x += kw + gap
			"bar": var h := _build(d, {"strip": Vector2(w, CALL_BAR), "cap_size": 0.0092, "glows": true}); h.position = Vector3(x0 + w * 0.5, -y + CALL_BAR * 0.5, _top()); main_id = str(d.id)
			_: var h := _build(d, {"strip": "l", "drop": 0.0290, "cap_size": 0.0062}); h.position = Vector3(width * 0.5 - side - knob * 0.5 + 0.006, 0.0085, _top())
	for id in items:
		if info[id].kind == "key": keys.append(id)
		if info[id].kind in ["key", "bar"]: items[id].look.matt()
	_say_states()

## What the words and the bar say now. Only what has changed is printed again.
var _said := {}
func _say_states() -> void:
	for id: String in items:
		var d: Dictionary = info[id]; if not d.has("dim") and d.kind != "bar": continue
		var now: Array = [bool(d.dim.call())] if d.has("dim") else [bool(d.ready.call()), str(d.text.call())]; if _said.get(id) == now: continue
		_said[id] = now; var k: HwLook = items[id].look
		if d.kind == "bar": var c: Array = BAR[0 if now[0] else 1]; k.shine(c[0], now[0]); k.recap(now[1], c[1], str(d.get("note", "")))
		else: k.recap(str(d.text), CALL_INK[1 if now[0] else 0])

func _block(d: Dictionary) -> Dictionary: return d

## Builds one control or a block of keys: [[ [Hw, where from the middle of the group], ...], width, distance from its left edge to its middle]
func _group(d: Dictionary, small: bool) -> Array:
	if d.kind == "keys":
		var cols: int = d.get("cols", 3); var l: Array = d.keys; var rows := ceili(float(l.size()) / cols); var w := float(d.get("wide", 0.0)); var out := []
		for q in l: w = maxf(w, _key_w(str(q.text)))
		for i in l.size():
			var q: Dictionary = l[i]; q.kind = "key"; var h := _build(q, {"strip": Vector2(w, KEY_H)}); out.append([h, Vector2((i % cols - (cols - 1) * 0.5) * (w + 0.0035), ((rows - 1) * 0.5 - i / cols) * (KEY_H + 0.0035) - (0.001 if small else 0.0))])
		var all := cols * w + (cols - 1) * 0.0035; return [out, all, all * 0.5]
	var o := {"drop": 0.0275 if not small else 0.0240}; var up := 0.0095 if not small else 0.0070
	match d.kind:
		"key": o = {"strip": Vector2(float(d.get("wide", _key_w(str(d.text)))), KEY_H + 0.004)}; up = 0.002
		"knob", "bright", "list": o.strip = str(d.get("size", "s" if small else ("l" if d.kind == "list" else "m")))
		_: o.strip = "m"
	var h := _build(d, o); var r: Rect2 = h.look.get_meta("rect"); return [[[h, Vector2(0, up)]], r.size.x, -r.position.x]

static func _key_w(t: String) -> float:
	var w := 0.0
	for l in t.split("|"): w = maxf(w, HwKit.width(l, 0.0036))
	return maxf(0.022, ceilf((w + 0.0090) * 1000.0) / 1000.0)

func _build(d: Dictionary, o: Dictionary) -> Hw:
	var id: String = str(d.get("id", str(d.get("text", d.kind)).to_lower())); d.id = id; var text := str(d.get("text", "")) if not d.get("text") is Callable else str(d.text.call()); o.what = str(d.get("say", text.replace("|", " "))) if not d.get("say") is Callable else text; o.level = Vector3(0.45, 0.45, 0.2); o.seed = absi(hash(panel.id + id)) % 997
	if d.get("say") is Callable: o.say = func(_v: Variant) -> String: return str((d.say as Callable).call())
	var h: Hw
	match d.kind:
		"bright":
			o.merge({"label": text if text != "" else "Bright", "min": 0.0, "max": 1.0, "step": 0.04}); o.what = "Brightness"; h = Hw.make("knob", o); h.bind(func() -> float: return bright, func(v: float) -> void: bright = v)
		"knob":
			o.merge({"label": text, "min": d.get("min", 0.0), "max": d.get("max", 1.0), "step": d.get("step", 0.05), "unit": d.get("unit", ""), "digits": d.get("digits", 0 if float(d.get("step", 0.05)) >= 1.0 else 1), "endless": d.get("endless", false)}); h = Hw.make("knob", o); h.bind(d.get("read", Callable()), d.get("write", Callable()))
		"list":
			var was := [0.0]; o.merge({"label": text, "min": 0.0, "max": 24.0, "step": 1.0, "endless": true, "digits": 0}); if d.has("press"): o.press = func() -> void: if _alive(): d.press.call()
			if not o.has("say"): o.say = func(_v: Variant) -> String: return str(o.what)
			h = Hw.make("knob", o); h.bind(Callable(), func(v: float) -> void: var by := roundi(v - was[0]); was[0] = v; if by != 0 and _alive(): for i in absi(by): d.write.call(signi(by)))
		"turn":
			var vals: Array = d.get("values", []); var nm: Array = d.get("names", vals.map(func(v: Variant) -> String: return str(v))); o.merge({"label": text, "positions": nm, "values": vals}); h = Hw.make("rotary", o); h.bind(d.get("read", Callable()), d.get("write", Callable()))
		"switch":
			o.merge({"label": text, "positions": d.get("names", ["Off", "On"]), "values": [false, true]}); h = Hw.make("toggle", o); h.bind(d.get("read", Callable()), d.get("write", Callable()))
		_:
			o.merge({"cap": text, "color": "white" if d.kind == "wide" else "charcoal", "lamp": d.has("lamp")}); if d.kind == "bar" and not o.has("say"): o.say = func(_v: Variant) -> String: return "%s, or press Space" % str(d.text.call()) if d.ready.call() else "Something is still missing"
			if not o.has("say"): o.say = func(_v: Variant) -> String: return "%s. Press the key" % o.what
			h = Hw.make("button", o); h.moved.connect(func(_v: Variant) -> void: if d.has("press") and _alive(): d.press.call())
			if d.kind != "bar": h.lamp = func() -> String: return _lamp(d)      # the bar has its own light: _say_states
	add_child(h); items[id] = h; info[id] = d; h.name = id.to_pascal_case() if id != "" else "Control"; return h

## A key does nothing while its screen is dark or busy; knobs and switches still turn.
func _alive() -> bool: return is_instance_valid(panel) and not panel.machine.dark() and not panel.machine.busy()

func _lamp(d: Dictionary) -> String:
	if not d.has("lamp") or not is_instance_valid(panel) or panel.machine.dark(): return ""
	var v: Variant = d.lamp.call(); return LAMPS.get(str(v), "" if v == null else str(v))

# ================================================================== light
func _ready() -> void:
	var m := HwKit.merge_prints(self); if m: _letters.append(m)
	for id in items: if items[id].look.letters.has_meta("moves"): _letters.append(items[id].look.letters)
	relight(HwKit.level_at(self))

## How much daylight, ceiling light and lamp light arrives here (0..1); found out by itself in the tower.
func relight(l: Vector3) -> void:
	for id in items: items[id].set_level(l)
	for m in get_children(): if m is MeshInstance3D: m.set_instance_shader_parameter("level", l)

## 0..1: the engraving glows from behind when it gets dark, as bright as the knob says.
func _process(d: float) -> void:
	if not _said.is_empty(): _ask -= d; if _ask <= 0.0 and panel.seen(): _ask = 0.1; _say_states()
	_t -= d; if _t > 0.0: return
	_t = 0.5; var n: float = Game.tower.night if is_instance_valid(Game.tower) and "night" in Game.tower else 0.0
	var v := 0.0 if panel.machine.dark() else snappedf(n * lerpf(0.05, 0.9, bright), 0.01)
	if v != _back: _back = v; for m in _letters: m.set_instance_shader_parameter("back", Vector4(1.0, 0.88, 0.70, v))
