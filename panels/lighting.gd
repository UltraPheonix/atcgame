extends PanelCommon
## Airfield lighting control: a true-scale plan of the field with every circuit as it burns now, rotary brightness for each circuit,
## switches for the rest, automatic mode and presets.

const PLAN := Rect2(14, 66, 1252, 284)
const K := 0.225                  ## pixels per metre on the plan: the approach lights of both directions fit in
const PAIR_ORDER := ["09L/27R", "09R/27L"]
const PRESETS := {
	"Day": {"rwy": 0, "als": 0, "papi": 4, "twy": 0, "rabbit": false, "stopbars": true, "apron": false, "beacon": false},
	"Dusk": {"rwy": 3, "als": 3, "papi": 4, "twy": 2, "rabbit": true, "stopbars": true, "apron": true, "beacon": true},
	"Night": {"rwy": 3, "als": 3, "papi": 3, "twy": 2, "rabbit": true, "stopbars": true, "apron": true, "beacon": true},
	"Low vis": {"rwy": 5, "als": 5, "papi": 4, "twy": 4, "rabbit": true, "stopbars": true, "apron": true, "beacon": true}}

var _knobs := {}                 ## "rwy:09L/27R" -> Knob, "twy" -> Knob
var _rock := {}                  ## key -> Rocker
var _auto: PanelCommon.Rocker
var _preset := {}
var _use: UiKit.Btn
var _field: Control              ## pavement, drawn once
var _lights: Control             ## what burns steadily: hundreds of dots, drawn again only when _lit() says something new
var _flash: Control              ## the running flashers and the beacon, drawn every tick while they shine
var _shown := {}
var _holds: Array = []           ## stop bars: [node id, position on the plan]

func build() -> void:
	_field = Control.new(); _field.position = PLAN.position; _field.size = PLAN.size; _field.clip_contents = true; _field.mouse_filter = Control.MOUSE_FILTER_IGNORE; _field.draw.connect(_draw_field); add_child(_field)
	_lights = Control.new(); _flash = Control.new()
	for l: Control in [_lights, _flash]: l.position = PLAN.position; l.size = PLAN.size; l.clip_contents = true; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(l)
	_lights.draw.connect(_draw_lights); _flash.draw.connect(_draw_flash)
	for i in 2:
		var x := 14.0 + i * 402.0
		for q in [["rwy", "Edge"], ["als", "Approach"], ["papi", "PAPI"]]:
			_knob(q[0], PAIR_ORDER[i], q[1], Vector2(x + 8 + ["rwy", "als", "papi"].find(q[0]) * 126, 402))
	_knob("twy", "", "Taxiways", Vector2(826, 402))
	var y := 402.0
	for q in [["rabbit", "Approach flashers"], ["stopbars", "Stop bars"], ["apron", "Apron floodlights"], ["beacon", "Beacon"]]:
		var r := PanelCommon.Rocker.new(q[1], UiKit.ALERT.lightened(0.1) if q[0] == "stopbars" else UiKit.GOOD, Vector2(300, 42)); r.position = Vector2(954, y); r.pressed.connect(func(): Game.set_lighting(q[0], not Game.lighting.get(q[0], true)); tick(0.0)); add_child(r); _rock[q[0]] = r; y += 47.0
	_auto = PanelCommon.Rocker.new("Automatic", UiKit.ACCENT, Vector2(360, 60)); _auto.position = Vector2(30, 660); _auto.pressed.connect(_toggle_auto); add_child(_auto)
	var i := 0
	for n in PRESETS:
		var b := UiKit.Btn.new(n, UiKit.Btn.NORMAL, 24, Vector2(176, 84)); b.position = Vector2(432 + (i % 2) * 186, 660 + (i / 2) * 92); b.sound = "switch"; b.pressed.connect(apply.bind(PRESETS[n])); add_child(b); _preset[n] = b; i += 1
	_use = UiKit.Btn.new("Set these", UiKit.Btn.NORMAL, 24, Vector2(200, 54)); _use.position = Vector2(size.x - 30 - 200, size.y - 14 - 14 - 54); _use.pressed.connect(func(): apply(suggested())); add_child(_use)
	Bus.lighting_changed.connect(func(_l): tick(0.0))

func _knob(key: String, pair: String, caption: String, p: Vector2) -> void:
	var k := PanelCommon.Knob.new(caption, Vector2(122, 184)); k.position = p; k.words = ["Off", "Very low", "Low", "Medium", "High", "Full"]; k.accent = Color("ffd98a") if key != "twy" else UiKit.GOOD
	k.changed.connect(func(v): _turn(key, pair, v)); add_child(k); _knobs[key + ":" + pair] = k

# ------------------------------------------------------------------ levels
static func auto_step(night: float, vis: float, ceiling: float) -> int: # the same rule the airfield itself follows
	if vis < 1.0: return 5
	if vis < 3.0 or ceiling < 1000.0: return 4
	return 3 if night > 0.12 or vis < 5.0 else 0

## The setting that suits the light and visibility right now.
static func suggested() -> Dictionary:
	var n := PanelCommon.night(); var a := auto_step(n, Sim.wx.vis_sm, Sim.wx.ceiling_ft)
	return {"rwy": a, "als": a, "papi": 4 if n < 0.4 else 3, "twy": 0 if a == 0 else clampi(a - 1, 2, 4), "rabbit": a > 0, "stopbars": true, "apron": n > 0.25 or Sim.wx.vis_sm < 1.5, "beacon": n > 0.3 or not Sim.wx.is_vmc()}

static func level(key: String, pair := "") -> int:
	if Game.lighting.get("auto", true): return suggested()[key]
	return int(Game.lighting[key][pair] if pair != "" else Game.lighting[key])

## What really burns: nothing without power.
static func burning(key: String, pair := "") -> int:
	return level(key, pair) if PanelCommon.powered({"rwy": pair, "papi": pair, "als": "als", "twy": "twy"}[key]) else 0

## Does this switch light anything now? Flashers follow the approach lights; the field turns floodlights and beacon on only when it is dark or misty.
static func shines(k: String) -> bool:
	if not Game.lighting.get(k, true): return false
	match k:
		"rabbit": return PAIR_ORDER.any(func(p): return burning("als", p) > 0)
		"stopbars": return PanelCommon.powered("twy")
		"apron": return PanelCommon.night() > 0.25 or Sim.wx.vis_sm < 1.5
	return PanelCommon.powered("beacon") and (PanelCommon.night() > 0.3 or not Sim.wx.is_vmc())

## Going to manual keeps whatever is burning at this moment.
func _to_manual() -> void:
	if not Game.lighting.get("auto", true): return
	var s := suggested()
	for p in PAIR_ORDER:
		for k in ["rwy", "als", "papi"]: Game.lighting[k][p] = s[k]
	Game.lighting.twy = s.twy; Game.set_lighting("auto", false)

func _turn(key: String, pair: String, v: int) -> void:
	_to_manual(); Game.set_lighting(key, v, pair)

func _toggle_auto() -> void:
	if Game.lighting.get("auto", true): _to_manual()
	else: Game.set_lighting("auto", true)
	tick(0.0)

func apply(s: Dictionary) -> void:
	_to_manual()
	for p in PAIR_ORDER:
		for k in ["rwy", "als", "papi"]: Game.lighting[k][p] = s[k]
	for k in ["twy", "rabbit", "stopbars", "apron"]: Game.lighting[k] = s[k]
	Game.set_lighting("beacon", s.beacon); tick(0.0)

static func matches(s: Dictionary) -> bool:
	if Game.lighting.get("auto", true): return false
	for p in PAIR_ORDER:
		for k in ["rwy", "als", "papi"]: if int(Game.lighting[k][p]) != s[k]: return false
	return int(Game.lighting.twy) == s.twy and ["rabbit", "stopbars", "apron", "beacon"].all(func(k): return bool(Game.lighting.get(k, true)) == s[k])

## What is wrong with the current setting, "" when it is fine.
func complaint() -> String:
	var s := suggested()
	for q in [["09L/27R", "Runway 09L/27R"], ["09R/27L", "Runway 09R/27L"], ["als", "Approach lights"], ["twy", "Taxiway lights"], ["beacon", "Beacon"]]:
		if not PanelCommon.powered(q[0]): return "%s: no power, check the breakers" % q[1]
	for p in PAIR_ORDER:
		var used := StripLogic.active_end(p); var on: bool = used in Sim.rwy_config.arr or used in Sim.rwy_config.dep
		if not on: continue
		if level("rwy", p) < s.rwy - 1 or (s.rwy > 0 and level("rwy", p) == 0): return "%s edge lights are too dim" % used
		if used in Sim.rwy_config.arr and (level("als", p) < s.als - 1 or (s.als > 0 and level("als", p) == 0)): return "%s approach lights are too dim" % used
		if used in Sim.rwy_config.arr and level("papi", p) == 0: return "%s has no glidepath lights" % used
		if s.rwy == 3 and maxi(level("rwy", p), level("als", p)) == 5: return "%s is bright enough to dazzle" % used
	if s.twy > 0 and level("twy") == 0: return "The taxiways are dark"
	if not Game.lighting.get("stopbars", true) and Sim.wx.vis_sm < 3.0: return "Stop bars are off in poor visibility"
	return ""

func tick(_d: float) -> void:
	var auto: bool = Game.lighting.get("auto", true); var s := suggested()
	for k in _knobs:
		var q: PackedStringArray = k.split(":"); var n: PanelCommon.Knob = _knobs[k]
		n.value = level(q[0], q[1]); n.enabled = not auto; n.suggest = -1 if auto else s[q[0]]
	for k in _rock: _rock[k].on = Game.lighting.get(k, true); _rock[k].lit = int(shines(k))
	_auto.on = auto; _auto.text = "Automatic" if auto else "Manual"
	for n in _preset: _preset[n].on = matches(PRESETS[n])
	_use.set_disabled_soft(auto or matches(s))
	if not _out_of_sight(): _light_up()
	again()

# ------------------------------------------------------------------ the plan
func at(x: float, z: float) -> Vector2: return Vector2(PLAN.size.x * 0.5 + x * K, 36.0 + (z + 860.0) * K)

func _draw_field() -> void:
	var f := _field; f.draw_rect(Rect2(Vector2.ZERO, PLAN.size), Color("08110f"))
	var tar := Color("26313a"); f.draw_rect(Rect2(at(-1300, -20), at(1340, 62) - at(-1300, -20)), Color("1a242b"))
	var T := Airport.TERMINAL; f.draw_rect(Rect2(at(T.x0, T.z0), Vector2((T.x1 - T.x0) * K, 14)), Color("3a4a55"))
	for k in Airport.edges:
		var e: Dictionary = Airport.edges[k]
		if e.a < e.b and e.kind != "stand": f.draw_line(_p(e.a), _p(e.b), tar, 6.0, true)
	for p in PAIR_ORDER:
		var q: Dictionary = Airport.PAIRS[p]; var r := Rect2(at(q.x0, q.z) - Vector2(0, 7), Vector2((q.x1 - q.x0) * K, 14)); f.draw_rect(r, Color("323e47"))
		var x := r.position.x + 40
		while x < r.end.x - 40: f.draw_rect(Rect2(x, r.position.y + 6.5, 10, 1), Color(1, 1, 1, 0.25)); x += 20
		var ends: PackedStringArray = p.split("/")
		UiKit.label(f, Rect2(r.position.x - 4, r.position.y - 30, 60, 28), ends[0], 20, UiKit.DIM, UiKit.LEFT, true); UiKit.label(f, Rect2(r.end.x - 56, r.position.y - 30, 60, 28), ends[1], 20, UiKit.DIM, UiKit.RIGHT, true)
	_holds.clear()
	for id in Airport.nodes: if Airport.nodes[id].kind == "hold": _holds.append([id, _p(id)])

func _p(id: String) -> Vector2:
	var v: Vector3 = Airport.nodes[id].p
	return at(v.x, v.z)

static func _glow(lv: int) -> float: return [0.0, 0.25, 0.4, 0.6, 0.8, 1.0][clampi(lv, 0, 5)]

static func _dot(ci: CanvasItem, p: Vector2, c: Color, k: float, r := 1.6) -> void:
	if k <= 0.0: return
	ci.draw_circle(p, r * (1.8 + k * 2.2), Color(c, 0.12 + 0.14 * k), true, -1.0, true)
	ci.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), Color(c, 0.35 + 0.65 * k))

## Everything that burns on the plan: the two drawings below show this and ask nobody else.
func _lit() -> Dictionary:
	var o := {"apron": shines("apron"), "twy": _glow(burning("twy")), "ways": {}, "bars": [], "rabbit": Game.lighting.get("rabbit", true), "beacon": shines("beacon")}
	for p in PAIR_ORDER: o.ways[p] = {"edge": _glow(burning("rwy", p)), "als": _glow(burning("als", p)), "papi": _glow(burning("papi", p)), "west": StripLogic.active_end(p).begins_with("27")}
	if shines("stopbars"): o.bars = _holds.map(func(h: Array) -> bool: return _bar_on(h[0]))
	return o
func _light_up() -> void:
	var o := _lit(); var runs: bool = o.beacon or o.rabbit and o.ways.values().any(func(w: Dictionary) -> bool: return w.als > 0.0)
	if o != _shown: _shown = o; _lights.queue_redraw(); _flash.queue_redraw()
	elif runs: _flash.queue_redraw()

func _draw_lights() -> void:
	if _shown.is_empty(): _shown = _lit()
	var warm := Color("fff0cf"); var green := Color("46e08a"); var red := Color("ff4a3c"); var amber := Color("ffc04a"); var g: float = _shown.twy
	if _shown.apron:
		for i in 13: for q in [16.0, 11.0, 6.0]: _lights.draw_circle(at(-1200 + i * 200, 20), q, Color(1.0, 0.86, 0.6, 0.07), true, -1.0, true)
	if g > 0.0: # taxiway centreline lights
		for k in Airport.edges:
			var e: Dictionary = Airport.edges[k]
			if e.a > e.b or e.kind == "stand" or e.kind == "runway": continue
			var a := _p(e.a); var b := _p(e.b); var n := maxi(1, int(a.distance_to(b) / 9.0))
			for i in n: _lights.draw_rect(Rect2(a.lerp(b, (i + 0.5) / n) - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), Color(green, 0.4 + 0.6 * g))
	for p in PAIR_ORDER:
		var q: Dictionary = Airport.PAIRS[p]; var w: Dictionary = _shown.ways[p]; var e: float = w.edge; var west: bool = w.west
		if e > 0.0:
			var x: float = q.x0
			while x <= q.x1 + 1.0:
				var late: bool = (x - q.x0 < 600.0) if west else (q.x1 - x < 600.0) # the last 600 m burn yellow
				for s in [-8.0, 8.0]: _dot(_lights, at(x, q.z) + Vector2(0, s), amber if late else warm, e, 1.6)
				x += 60.0
			for s in [-5.0, -1.5, 2.0, 5.5]: _dot(_lights, at(q.x1 if west else q.x0, q.z) + Vector2(3 if west else -3, s), green, e, 1.5); _dot(_lights, at(q.x0 if west else q.x1, q.z) + Vector2(-3 if west else 3, s), red, e, 1.5)
		var als: float = w.als; var thr: float = q.x1 if west else q.x0; var sg := 1.0 if west else -1.0
		if als > 0.0:
			for i in 15:
				var c := at(thr + sg * (60.0 + i * 60.0), q.z); var h := 9.0 if i == 4 else (3.0 if i < 14 else 2.0)
				for s in [-h, 0.0, h]: _dot(_lights, c + Vector2(0, s), warm, als, 1.2)
		for i in 4: _dot(_lights, at(thr - sg * 320.0, q.z) + Vector2(i * 5 - 7, 15 if west else -15), Color.WHITE if i < 2 else red, w.papi, 1.7)
	for i in _shown.bars.size(): if _shown.bars[i]: var h: Vector2 = _holds[i][1]; _lights.draw_rect(Rect2(h - Vector2(5, 1.5), Vector2(10, 3)), red); _lights.draw_circle(h, 7.0, Color(red, 0.18))

func _draw_flash() -> void:
	if _shown.is_empty(): return
	var t := Time.get_ticks_msec() / 1000.0
	for p in PAIR_ORDER:
		var q: Dictionary = Airport.PAIRS[p]; var w: Dictionary = _shown.ways[p]; if not _shown.rabbit or w.als <= 0.0: continue
		var i := 14 - int(fposmod(t * 2.0, 1.0) * 20.0); var thr: float = q.x1 if w.west else q.x0
		if i >= 0: _dot(_flash, at(thr + (1.0 if w.west else -1.0) * (60.0 + i * 60.0), q.z), Color.WHITE, 1.0, 3.2)
	if _shown.beacon: var a := fposmod(t * 0.4, 1.0); _dot(_flash, at(-20, 110), Color("46e08a") if a < 0.5 else Color.WHITE, absf(sin(a * TAU)), 3.5)

func _bar_on(id: String) -> bool:
	var p: Vector3 = Airport.nodes[id].p
	for ac in Sim.aircraft:
		if ac.on_ground and Units.dist_h(ac.pos, p) < 75.0 and (ac.luaw or ac.cleared_takeoff or ac.tags.get("cross_ok", false) or (ac.gs > 3.0 and not ac.holding and Units.dist_h(ac.pos, p) < 45.0)): return false
	return true

# ------------------------------------------------------------------ the rest of the panel
## Everything the page shows, put together once; what is below draws only from it.
func find() -> Variant:
	var n := PanelCommon.night(); var ends := []
	for p in PAIR_ORDER: var e := StripLogic.active_end(p); ends.append([not PanelCommon.powered(p), PanelCommon.closed_reason(p) != "", e, e in Sim.rwy_config.arr or e in Sim.rwy_config.dep])
	return {"clock": UiKit.clock(), "auto": bool(Game.lighting.get("auto", true)), "bad": complaint(), "day": "night" if n > 0.6 else ("dusk" if n > 0.12 else "day"), "sight": "10+ miles" if Sim.wx.vis_sm >= 9.5 else PanelCommon.miles(Sim.wx.vis_sm), "best": suggested(), "ends": ends}
func look() -> Variant: return found()
func paint() -> void:
	var f: Dictionary = found(); var auto: bool = f.auto; var bad: String = f.bad
	title_bar("Airfield lighting", "Automatic" if auto else "Manual", UiKit.ACCENT if auto else UiKit.WARN)
	UiKit.box(self, PLAN.grow(1), Color.TRANSPARENT, 4, UiKit.LINE2, 1)
	for i in 2:
		var r := Rect2(14 + i * 402, 362, 392, 236); var dead: bool = f.ends[i][0]; var shut: bool = f.ends[i][1]; UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.LINE, 1)
		UiKit.label(self, Rect2(r.position + Vector2(16, 5), Vector2(200, 32)), "Runway " + PAIR_ORDER[i], 22, UiKit.TEXT, UiKit.LEFT, true)
		UiKit.label(self, Rect2(r.position + Vector2(230, 5), Vector2(146, 32)), "no power" if dead else ("closed" if shut else (f.ends[i][2] + " in use" if f.ends[i][3] else "not in use")), 20, UiKit.ALERT if dead or shut else UiKit.DIM, UiKit.RIGHT)
	var c := Rect2(818, 362, 448, 236); UiKit.box(self, c, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(c.position + Vector2(16, 5), Vector2(400, 32)), "Taxiways and field", 22, UiKit.TEXT, UiKit.LEFT, true)
	var a := Rect2(14, 610, 392, 236); UiKit.box(self, a, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(a.position + Vector2(16, 6), Vector2(300, 34)), "Brightness", 22, UiKit.TEXT, UiKit.LEFT, true)
	para(Vector2(30, 730), 360, "It follows daylight and visibility. Turn a knob to take over. A switch with a dark lamp waits for night or fog." if auto else "The knobs decide. An amber dot marks the best step. A switch with a dark lamp waits for night or fog.", 21, UiKit.DIM, 1.3, 4)
	var b := Rect2(416, 610, 392, 236); UiKit.box(self, b, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(b.position + Vector2(16, 6), Vector2(300, 34)), "Presets", 22, UiKit.TEXT, UiKit.LEFT, true)
	var d := Rect2(818, 610, 448, 236); UiKit.box(self, d, PanelCommon.CARD, 6, UiKit.WARN if bad != "" else UiKit.LINE, 1); var s: Dictionary = f.best
	UiKit.label(self, Rect2(d.position + Vector2(16, 6), Vector2(416, 34)), ("%s, visibility %s" if auto else "Best for %s, %s") % [f.day.capitalize() if auto else f.day, f.sight], 22, UiKit.TEXT, UiKit.LEFT, true)
	var y := d.position.y + 44
	for q in [["Edge", s.rwy], ["Approach", s.als], ["PAPI", s.papi], ["Taxiways", s.twy]]:
		var ix: int = ["Edge", "Approach", "PAPI", "Taxiways"].find(q[0]); var p := Vector2(d.position.x + 16 + (ix % 2) * 212, y + (ix / 2) * 36)
		UiKit.label(self, Rect2(p, Vector2(120, 34)), q[0], 22, UiKit.DIM); UiKit.label(self, Rect2(p + Vector2(120, 0), Vector2(60, 34)), str(q[1]) if q[1] > 0 else "off", 24, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(d.position.x + 16, y + 78, 420, 34), bad if bad != "" else "Suits the conditions" if not auto else "Set automatically", 21, UiKit.WARN if bad != "" else UiKit.GOOD)
