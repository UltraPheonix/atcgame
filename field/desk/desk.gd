class_name AirfieldDesk
extends Node3D
## The airfield desk: the fifth working place in the cab, for whoever stands at the east window. Left the hotline telephone, in the middle the airfield screen, right
## the real controls: landing beams, runway reminders, low visibility, electricity, fuel stop, wind dials and fire cover. Everything reads from and writes to Game.field.
## Loaded by field/airport_systems.gd. AirfieldDesk.it is the desk that stands, controls.<name> its switches and lamps (for tests and lessons).

# ================================================================== where it stands and where everything on it is. Move things here (and in make_desk.py)
const PLACE := {"at": Vector3(5.95, 0.0, -0.82), "turn": -90.0}      ## in the cab: tower metres, floor of the cab; turn 0 = its user looks north
const LONG := 2.36                       ## m
const TOP := 0.685                       ## height of the ledge in front
const LEDGE := 0.14                      ## its depth
const SLOPE := 26.0                      ## degrees
const PLATE := 0.012                     ## how far the panels stand out of the slope
## middle of each part on the slope: (to the right, up the slope)
const ON_SLOPE := {"phone": Vector2(-0.925, 0.300), "screen": Vector2(-0.268, 0.302), "panel": Vector2(0.680, 0.300)}
## on the phone plate
const ON_PHONE := {"handset": Vector3(-0.128, 0.060, 0.030), "line_screen": Vector2(0.062, 0.164), "top": PLATE, "keys": [Vector2(0.004, 0.030), Vector2(0.120, 0.030), Vector2(0.004, -0.045), Vector2(0.120, -0.045), Vector2(0.004, -0.120), Vector2(0.120, -0.120)]}
## on the control panel. The two runways lie one above the other like on the map: y = +-0.140
const BAND := 0.140
const ON_BAND := {"dial_west": Vector2(-0.405, 0.0), "dial_east": Vector2(0.105, 0.0), "knots": Vector2(0.0, -0.083), "occupied": Vector2(-0.150, 0.0), "beam": Vector2(-0.287, -0.083), "tx1": Vector2(-0.210, -0.083), "tx2": Vector2(-0.150, -0.083), "change": Vector2(-0.084, -0.083)}
const ON_PANEL := {"auto": Vector2(-0.003, -0.060), "low_vis": Vector2(0.236, 0.182), "fog_lamps": Vector2(0.296, 0.238), "fog_ready": Vector2(0.424, 0.182), "volts_north": Vector2(0.236, -0.004), "volts_south": Vector2(0.416, -0.004), "line": Vector2(0.326, -0.010), "stop": Vector2(0.262, -0.172), "drum": Vector2(0.400, -0.165)}
const OCC := Vector2(0.150, 0.046)       ## the big reminder lamps
# ==================================================================

const KIT := "res://assets/field_desk/"
const COVER := ["9", "7", "5", "0"]      ## what is painted round the drum
static var it: AirfieldDesk = null

var controls := {}                       ## name -> Hw, HwLamp or Interactable
var phone: DeskPhone
var screens := {}                        ## id -> PanelScreen
var needles := {}                        ## runway end -> Node3D
var drum: Node3D
var cover: Node3D
var cover_open := false
var cost_ms := 0.0
static var _mats := {}
var _want := {}                          ## end -> degrees
var _at := {}
var _speed := {}
var _drum_a := 0.0; var _drum_v := 0.0
var _cover_a := 0.0
var _t := 0.0
var _slow := 0.0
var _phone_out := false

# ================================================================== building
func _ready() -> void:
	name = "AirfieldDesk"; it = self; position = Airport.TOWER_POS + Vector3(0, Airport.CAB_FLOOR_Y, 0) + PLACE.at; rotation_degrees.y = PLACE.turn
	_make_mats(); add_child(piece("desk"))
	var p := on_slope("phone"); phone = DeskPhone.new(); phone.transform = p; add_child(phone); phone.setup(ON_PHONE, piece("handset"))
	_screen("airport", on_slope("screen") * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.020)))
	_screen("airport_line", p * Transform3D(Basis.IDENTITY, Vector3(ON_PHONE.line_screen.x, ON_PHONE.line_screen.y, PLATE + 0.008)))
	_panel(); _solid(); _join.call_deferred()
	if Game.tower != null and Game.tower.has_method("belongs"): Game.tower.belongs(self, "cab")

func _exit_tree() -> void:
	if it == self: it = null
	var t: Object = Game.tower
	if is_instance_valid(t) and "panels" in t: for id in screens: if t.panels.get(id) == screens[id]: t.panels.erase(id)

static func on_slope(what: String, up := 0.0) -> Transform3D:
	var q: Vector2 = ON_SLOPE[what]; var s := deg_to_rad(SLOPE); return Transform3D(Basis(Vector3.RIGHT, -(PI / 2.0 - s)), Vector3(q.x, TOP + q.y * sin(s), -(LEDGE + q.y * cos(s)))) * Transform3D(Basis.IDENTITY, Vector3(0, 0, up))

static func _make_mats() -> void:
	if not _mats.is_empty(): return
	var s := SystemMaterials.new(); _mats.body = s.get_mat("body"); _mats.glass = s.get_mat("glass"); var pr: ShaderMaterial = s.get_mat("print"); pr.set_shader_parameter("atlas", load(KIT + "atlas.png")); _mats.print = pr

## A model from make_desk.py with our materials on it
static func piece(n: String) -> Node3D:
	_make_mats(); var r := Node3D.new(); r.name = n.capitalize(); var g: Node = load(KIT + n + ".glb").instantiate()
	for m in g.find_children("*", "MeshInstance3D", true, false):
		var q := MeshInstance3D.new(); q.mesh = m.mesh; var kind := String(m.name).get_slice("__", 1); q.name = kind; q.material_override = _mats.get(kind, _mats.body)
		if kind != "body": q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == "print": q.sorting_offset = 0.01
		r.add_child(q)
	g.free(); return r

## The tower drives our materials like its own, and knows our screens, so that the player can look closely at them.
func _join() -> void:
	var t: Object = Game.tower
	if is_instance_valid(t):
		if "mats" in t and t.mats != null and "inner" in t.mats: t.mats.inner["desk_body"] = _mats.body; t.mats.inner["desk_print"] = _mats.print
		if "panels" in t: for id in screens: t.panels[id] = screens[id]
	else:
		for m in [_mats.body, _mats.print]: m.set_shader_parameter("sky_l", Vector3(0.62, 0.68, 0.76)); m.set_shader_parameter("room_l", Vector3(0.30, 0.27, 0.22)); m.set_shader_parameter("room_l2", Vector3(0.30, 0.27, 0.22))
	for m in find_children("*", "MeshInstance3D", true, false): if m.material_override in _mats.values() and m.material_override != _mats.glass: m.set_instance_shader_parameter("level", HwKit.level_at(m))
	for k in controls: if controls[k] is HwLamp and controls[k].kind == "tile": controls[k].letters.set_meta("moves", true)
	for k in phone.keys: phone.keys[k].letters.set_meta("moves", true)
	HwKit.merge_prints(self)                                             # all lettering that stands still in one go

## The box of the desk; called last, because it must know where every switch is.
func _solid() -> void:
	var d := LEDGE + 0.60 * cos(deg_to_rad(SLOPE)) + 0.06; var inside := []
	for n in find_children("*", "Interactable", true, false): inside.append(global_transform.affine_inverse() * (n as Node3D).global_position)
	var top := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, TOP + 0.10, -0.16 - d * 0.5))                # local z = up: this box ends just below the switches
	Cabinets.build(self, [[Vector3(LONG, TOP, d), Transform3D(Basis.IDENTITY, Vector3(0, TOP * 0.5, -d * 0.5))], [Vector3(LONG, d - 0.32, 0.22), top]], inside)

func _screen(id: String, at: Transform3D) -> void:
	if not PanelRegistry.P.has(id): return
	var p := PanelScreen.new().setup(id); add_child(p); p.transform = at; screens[id] = p
	var f := StaticBody3D.new(); f.collision_layer = 8; f.collision_mask = 0; f.set_meta("panel_frame", p); p.add_child(f); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(p.size_m.x + 0.05, p.size_m.y + 0.05, 0.006); c.shape = b; c.position.z = -0.005; f.add_child(c)

func put(key: String, n: Node3D, at: Vector2, up := 0.0) -> Node3D:
	n.transform = on_slope("panel") * Transform3D(Basis.IDENTITY, Vector3(at.x, at.y, PLATE + up)); add_child(n); controls[key] = n; return n

func _touch(key: String, size: Vector3, at: Vector2, run: Callable) -> Interactable:
	var t := Interactable.new(""); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = size; c.shape = b; c.position.z = size.z * 0.5; t.add_child(c); put(key, t, at); t.used.connect(func(_p): run.call()); return t

static func F() -> AirportField: return Game.field

func _panel() -> void:
	for k in 2:
		var pair: String = AirportField.PAIRS[k]; var y := BAND * (1 - 2 * k); var o := Vector2(0, y); var w: String = AirportCommon.WEST[pair]; var e: String = AirportCommon.EAST[pair]; var n: String = ["north", "south"][k]
		for j in 2:
			var end: String = [w, e][j]; var at: Vector2 = ON_BAND[["dial_west", "dial_east"][j]] + o; var q := piece("needle"); put("wind_" + end, q, at, 0.0060); needles[end] = q; _at[end] = 0.0; _speed[end] = 0.0; _want[end] = 0.0
			var t := _touch("read_" + end, Vector3(0.11, 0.11, 0.012), at, func(): Hotline.main().press("met") if F() != null and F().faults.has("wind_" + end) else null); t.set_meta("look_only", true)
			put("knots_" + end, HwLamp.make("seven", {"digits": 2, "size": 0.0135, "color": "amber"}).bind(func(): return _knots(end)), at + ON_BAND.knots)
		# the beam can stand at one end only; the middle position switches it off
		var beam := Hw.make("rotary", {"label": "Landing beam", "what": "Landing beam (ILS), runway %s" % pair, "positions": [w, "Off", e], "values": [w, "", e], "say": func(v): return "Landing beam (ILS): %s. Turn to change" % ("off" if str(v) == "" else "on for %s" % v)})
		put("beam_" + n, beam.bind(func(): return beam_of(pair), func(v): set_beam(pair, str(v))), ON_BAND.beam + o)
		for t in [1, 2]:
			put("tx%d_%s" % [t, n], HwLamp.make("pilot", {"label": str(t), "color": "green", "tell": func(): return _tx_words(pair, t)}).bind(func(): return tx_lamp(pair, t)), ON_BAND["tx%d" % t] + o)
		put("change_" + n, Hw.make("button", {"label": "Change over", "shape": "square", "color": "white", "action": "use the other transmitter", "what": "Runway " + pair}).bind(Callable(), func(_v): swap(pair)), ON_BAND.change + o)
		var lamp := HwLamp.make("tile", {"lines": ["RUNWAY", "OCCUPIED"], "w": OCC.x, "h": OCC.y, "color": "red", "seed": 70 + k}); put("lamp_" + n, lamp, ON_BAND.occupied + o); lamp.bind(func(): return occupied_lamp(pair))
		_touch("occupied_" + n, Vector3(OCC.x - 0.008, OCC.y - 0.006, 0.020), ON_BAND.occupied + o, func(): press_occupied(pair))
	put("auto", Hw.make("toggle", {"label": "Beams follow|the wind".replace("|", " "), "what": "Beams follow the runways in use", "positions": ["By hand", "Auto"], "values": [false, true]}).bind(func(): return F() != null and F().ils_auto, func(v): if F() != null: F().ils_auto = v), ON_PANEL.auto)
	put("low_vis", Hw.make("toggle_guard", {"label": "Low visibility", "what": "Low visibility rules", "color": "red", "positions": ["Off", "On"], "values": [false, true]}).bind(func(): return F() != null and F().low_vis, func(v): if F() != null: F().set_low_vis(v)), ON_PANEL.low_vis)
	var i := 0
	for q in [["beam", "Beam"], ["spare", "Spare"], ["sensors", "Sensors"], ["bars", "Stop bars"], ["lights", "Lights"]]:
		put("fog_" + q[0], HwLamp.make("led", {"label": q[1], "size": 0.0075, "color": "green", "cap_size": 0.0062, "tell": func(): return _fog_words(q[0])}).bind(func(): return fog_lamp(q[0])), ON_PANEL.fog_lamps - Vector2(0, i * 0.0245)); i += 1
	put("fog_ready", HwLamp.make("tile", {"lines": ["READY", "FOR FOG"], "w": 0.082, "h": 0.052, "color": "green", "tell": func(): return "Every lamp is lit: crews may land in thick fog (CAT III)" if ready_for_fog() else "Something is missing for landings in thick fog"}).bind(func(): return "green" if ready_for_fog() else "off"), ON_PANEL.fog_ready)
	for g in ["north", "south"]:
		put("volts_" + g, HwLamp.make("gauge", {"label": g.capitalize(), "min": 0.0, "max": 15.0, "unit": "kV", "marks": 4, "zones": [[9.5, 12.0, "green"]], "size": 0.076, "tell": func(): return "The %s line carries %d thousand volts" % [g, roundi(volts(g))]}).bind(func(): return volts(g)), ON_PANEL["volts_" + g])
	put("line", Hw.make("rotary", {"label": "Line", "what": "Electricity comes from the", "positions": ["North", "South"], "values": ["north", "south"], "say": func(v): return "The airport runs on the %s line. Turn to change" % v}).bind(func(): return F().grid if F() != null else "north", func(v): if F() != null: F().set_grid(v)), ON_PANEL.line)
	put("stop", Hw.make("mushroom", {"plate": false, "what": "Fuel stop", "color": "red", "say": func(v): return "Fuel stop: pressed. Pull it out to start the pumps" if v else "Fuel stop. Press to stop every pump"}).bind(func(): return F() != null and F().fuel_stop, func(v): if F() != null: F().set_fuel_stop(v)), ON_PANEL.stop); controls.stop.enabled = false
	cover = piece("cover"); put("cover", cover, ON_PANEL.stop + Vector2(0, 0.057), 0.002)
	_touch("lid", Vector3(0.106, 0.104, 0.062), ON_PANEL.stop, func(): lift_cover(true)); _touch("lid_edge", Vector3(0.106, 0.016, 0.090), ON_PANEL.stop + Vector2(0, 0.062), func(): lift_cover(not cover_open))
	drum = piece("drum"); put("drum", drum, ON_PANEL.drum, -0.014); var r := _touch("cover_number", Vector3(0.07, 0.09, 0.030), ON_PANEL.drum, func(): Hotline.main().press("fire") if F() != null else null); r.set_meta("look_only", true)

# ================================================================== what the controls mean
## The end of this runway that has the beam now, "" = none
static func beam_of(pair: String) -> String:
	var f := F(); if f == null: return ""
	for e in [AirportCommon.WEST[pair], AirportCommon.EAST[pair]]: if f.ils[e].on: return e
	return ""
static func set_beam(pair: String, end: String) -> void:
	var f := F(); if f == null: return
	if end != "": f.set_ils(end, true)
	else: for e in [AirportCommon.WEST[pair], AirportCommon.EAST[pair]]: if f.ils[e].on: f.set_ils(e, false)
## The end the lamps speak about: the one with the beam, or the one in use
static func beam_end(pair: String) -> String: var e := beam_of(pair); return e if e != "" or F() == null else AirportCommon.active_end(F(), pair)
static func swap(pair: String) -> void: if F() != null: F().swap_transmitter(beam_end(pair))
static func _tx_bad(e: String, t: int) -> bool: return F().faults.has("loc_%s_%d" % [e, t]) or F().faults.has("gp_%s_%d" % [e, t])
## Green: on the air. Green blinking: being checked. A faint green: ready to take over. Red: broken. Dark: no electricity
static func tx_lamp(pair: String, t: int) -> Variant:
	var f := F(); if f == null or not f.has_power(): return "off"
	var e := beam_end(pair); var s: Dictionary = f.ils[e]
	if _tx_bad(e, t): return "red"
	if s.tx != t or not s.on: return 0.22
	return "green blink" if s.check > 0.0 else "green"
static func _tx_words(pair: String, t: int) -> String:
	var f := F(); if f == null: return "Transmitter %d" % t
	var e := beam_end(pair); var s: Dictionary = f.ils[e]; var on: bool = s.on and s.tx == t
	return "%s transmitter %d: %s" % [e, t, "no electricity" if not f.has_power() else "out of order" if _tx_bad(e, t) else "being checked, %d s" % ceili(s.check) if on and s.check > 0.0 else "on the air" if on else "ready to take over"]

## Red: somebody is there. Amber: you have set the reminder yourself.
static func occupied_lamp(pair: String) -> Variant: return "red" if AirportCommon.occupied(F(), pair) else ("amber" if PanelCommon.blocked.has(pair) else "off")
func press_occupied(pair: String) -> void:
	PanelCommon.set_marker(pair, not PanelCommon.blocked.has(pair)); var n := "north" if pair == AirportField.PAIRS[0] else "south"; _dip[n] = 1.0; phone._noise("button", -4.0); controls["lamp_" + n].poll()
var _dip := {"north": 0.0, "south": 0.0}

static func fog_end() -> String:
	var f := F(); for e in f.active.get("arr", []): if AirportField.SIDE.has(e): return e
	return "27R"
static func _fog(id: String) -> Dictionary:
	if F() == null: return {}
	for q in AirportCommon.fog_list(F(), fog_end()): if q.id == id: return q
	return {}
static func fog_lamp(id: String) -> Variant: var q := _fog(id); return "off" if q.is_empty() or F() == null or not F().has_power() else ("green" if q.ok else ("amber blink" if F().low_vis else "amber"))
static func _fog_words(id: String) -> String: var q := _fog(id); return "" if q.is_empty() else "%s, runway %s: %s" % [q.name, fog_end(), AirportCommon.low(q.note)]
static func ready_for_fog() -> bool: return F() != null and F().approach(fog_end()).kind == "CAT III"
static func volts(line: String) -> float:
	var f := F(); if f == null or f.faults.has("feed_" + line): return 0.0
	return 11.0 - (0.35 if f.grid == line else 0.0) + 0.05 * sin(f.time * 0.7 + (2.0 if line == "south" else 0.0))
static func _knots(e: String) -> String: var f := F(); return "" if f == null or not f.has_power() else "%02d" % clampi(roundi(f.wind[e].kt), 0, 99)

func lift_cover(open: bool) -> void:
	if open == cover_open: return
	cover_open = open; controls.stop.enabled = open; controls.lid.enabled = not open; controls.lid.collision_layer = 0 if open else 8; phone._noise("button", -6.0)

# ================================================================== movement
func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec(); dt = minf(dt, 0.1); _t += dt; _slow -= dt; var f := F()
	if _slow <= 0.0: _slow = 0.25; _words(f)
	for e in needles: # a needle has a weight: it swings to the new wind and trembles in gusts
		var goal: float = _want[e]; if f != null and not f.faults.has("wind_" + e) and f.has_power(): goal = f.wind[e].dir + sin(_t * 1.7 + goal) * minf(f.wind[e].gust * 0.10, 3.5); _want[e] = f.wind[e].dir
		var d := wrapf(goal - _at[e], -180.0, 180.0); _speed[e] += (d * 26.0 - _speed[e] * 5.2) * dt; _at[e] = wrapf(_at[e] + _speed[e] * dt, 0.0, 360.0); needles[e].basis = on_slope("panel").basis * Basis(Vector3.BACK, -deg_to_rad(_at[e]))
	# the drum: a quarter turn for each step, heavy, with a click at the end
	var k := COVER.find(str(f.fire_category())) if f != null else 0; var goal_a := maxi(k, 0) * PI / 2.0; var da := wrapf(goal_a - _drum_a, -PI, PI)
	if absf(da) > 0.0005 or absf(_drum_v) > 0.001:
		var was := absf(da); _drum_v += (da * 60.0 - _drum_v * 11.0) * dt; _drum_a += _drum_v * dt
		if was > 0.06 and absf(wrapf(goal_a - _drum_a, -PI, PI)) <= 0.06: phone._noise("button", -8.0)
	drum.basis = on_slope("panel").basis * Basis(Vector3.RIGHT, -_drum_a)
	_cover_a = move_toward(_cover_a, 1.0 if cover_open else 0.0, dt / 0.28); cover.basis = on_slope("panel").basis * Basis(Vector3.RIGHT, -deg_to_rad(112.0) * smoothstep(0.0, 1.0, _cover_a))
	for n in _dip:
		if _dip[n] > 0.0: _dip[n] = maxf(0.0, _dip[n] - dt * 5.0); var l: Node3D = controls["lamp_" + n]; l.position = controls["occupied_" + n].position - on_slope("panel").basis.z * 0.0026 * sin(_dip[n] * PI)
	cost_ms = lerpf(cost_ms, (Time.get_ticks_usec() - t0) * 0.001, 0.05)

## While somebody looks at the airfield screen it asks the questions itself: the small card over the view stays away.
func _asks_here(f: AirportField) -> void:
	var l := AirportCommon.link(f); var p: Object = Game.player
	if l == null or not "prompt_here" in l: _quiet = false; return
	var near: bool = is_instance_valid(p) and "focused_panel_id" in p and p.focused_panel_id in screens
	if near and l.prompt_here: l.prompt_here = false; _quiet = true
	elif not near and _quiet: l.prompt_here = true; _quiet = false
var _quiet := false

func _words(f: AirportField) -> void:
	_asks_here(f)
	if f == null: return
	for e in needles:
		var bad: bool = f.faults.has("wind_" + e); var w := AirportCommon.wind_for(f, e); var s := f.shear_words(e)
		controls["read_" + e].prompt = "Wind at %s: this sensor is stuck. Use %s, %s" % [e, w.end, AirportCommon.wind_text(w)] if bad else "Wind at %s: %s knots%s" % [e, AirportCommon.wind_text(f.wind[e]), ". " + s if s != "" else ""]
	for k in 2:
		var p: String = AirportField.PAIRS[k]; var who := AirportCommon.occupant(p); var on := f.on_runway(p); if who == "" and not on.is_empty(): who = on[0].name
		var mine: bool = PanelCommon.blocked.has(p); controls["occupied_" + ["north", "south"][k]].prompt = "%s. Press to %s" % ["%s is on runway %s" % [who, p] if who != "" else ("Your reminder: runway %s is not free" % p if mine else "Runway %s is empty" % p), "take your reminder away" if mine else "set a reminder"]
	controls.lid.prompt = "Lift the cover of the fuel stop"; controls.lid_edge.prompt = "Close the cover" if cover_open else "Lift the cover of the fuel stop"
	controls.cover_number.prompt = "Fire cover: category %d, %d of 3 engines ready" % [f.fire_category(), f.trucks_ready()]
