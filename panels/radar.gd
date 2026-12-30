extends Control
## Terminal radar for Approach and Tower. Targets update once per antenna turn (4.8 s) like the real thing, the spare radar every 12 s (life/life.gd).
## Click a target to select it. Drag: empty scope pans, a data block moves, another target measures;
## at Approach, dragging out from the selected aircraft proposes a heading to the composer.

const RANGES := [6.0, 8.0, 10.0, 15.0, 20.0, 25.0, 30.0, 40.0, 50.0, 60.0]
const PTL := [0.0, 0.5, 1.0, 2.0]
const HIST := 5
const C_OWN := Color("eef6f2")
const C_OTHER := Color("49b974")
const C_BLIP := Color("3f7fb8")
const C_ALERT := Color("ff5347")
const C_SEL := Color("58c7e8")
const Tags := preload("res://panels/radar_tags.gd")
const MapLayer := preload("res://panels/radar_map.gd")

var position_id: StringName = &"APP"
var u := 1.0
var map: MapLayer
var wx_rect: ColorRect
var tl: Control            ## targets layer
var top: Control
var bottom: HBoxContainer
var brite: Control
var tags := Tags.new()
var tracks := {}           ## aircraft id -> what the radar last saw
var blocks := {}           ## aircraft id -> Rect2 of its data block
var ptl := 1.0
var show_wx := true
var show_sep := true
var b_blocks := 1.0
var b_wx := 0.5
var ruler_mode := false
var ruler := {}            ## {a: end, b: end}; an end is {id} or {nm}
var hover: Aircraft = null
var _sweep := 0.0
var _last_time := -1.0
var _t := 0.0
var _slow := 0.0
var _press := {}           ## {p, kind: target|block|empty, id, button, moved, off}
var _mouse := Vector2.ZERO
var _btn := {}
var _wx_drift := Vector2.ZERO
var _sep := []             ## spacing on final [{front, back, d, req, runway}]
var _alert_of := {}        ## aircraft id -> "CA" | "LA" | "!"
var _screen: Node = null

func setup(ctx: Dictionary) -> void:
	position_id = ctx.get("position", &"APP")

func _ready() -> void:
	u = size.x / 1100.0; clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var bg := ColorRect.new(); bg.color = Color("04090a"); bg.size = size; bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	var top_h := 50.0 * u; var bot_h := 58.0 * u
	wx_rect = ColorRect.new(); wx_rect.position = Vector2(0, top_h); wx_rect.size = Vector2(size.x, size.y - top_h - bot_h); wx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new(); m.shader = preload("res://panels/radar_wx.gdshader"); m.set_shader_parameter("noise", _noise_tex()); m.set_shader_parameter("px", 3.0 * u); wx_rect.material = m; add_child(wx_rect)
	map = MapLayer.new(); map.position = Vector2(0, top_h); map.size = wx_rect.size; map.u = u; map.mid = map.size * 0.5; add_child(map)
	tl = Control.new(); tl.position = map.position; tl.size = map.size; tl.clip_contents = true; tl.mouse_filter = Control.MOUSE_FILTER_IGNORE; tl.draw.connect(_draw_targets); add_child(tl)
	top = Control.new(); top.size = Vector2(size.x, top_h); top.mouse_filter = Control.MOUSE_FILTER_STOP; top.draw.connect(_draw_top); add_child(top)
	var bb := ColorRect.new(); bb.color = UiKit.BG; bb.position = Vector2(0, size.y - bot_h); bb.size = Vector2(size.x, bot_h); bb.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(bb)
	bottom = HBoxContainer.new(); bottom.position = Vector2(8 * u, size.y - bot_h + 7 * u); bottom.size = Vector2(size.x - 16 * u, bot_h - 14 * u); bottom.add_theme_constant_override("separation", int(6 * u)); add_child(bottom)
	_build_buttons()
	_set_view(Vector2.ZERO if position_id == &"TWR" else Vector2(0, 0), 10.0 if position_id == &"TWR" else 30.0)
	mouse_exited.connect(func(): _set_hover(null))
	Bus.runway_config_changed.connect(func(_c): map.queue_redraw()); Bus.selection_changed.connect(func(_a): tl.queue_redraw())
	Bus.shift_started.connect(func(_c): tracks.clear(); ruler = {}; _last_time = -1.0; tags.state.clear(); map._mva.clear(); map._mva_lbl.clear())
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()

static var _ntex: ImageTexture
static func _noise_tex() -> ImageTexture:
	if _ntex: return _ntex
	var n := FastNoiseLite.new(); n.seed = 11; n.frequency = 0.022; n.fractal_octaves = 4
	var img := n.get_seamless_image(256, 256); _ntex = ImageTexture.create_from_image(img)
	return _ntex

# ------------------------------------------------------------------ view
func _set_view(c: Vector2, r: float) -> void:
	map.range_nm = clampf(r, 4.0, 60.0); map.ppn = minf(map.size.x, map.size.y) * 0.5 / map.range_nm
	map.ctr = c.limit_length(55.0); map.queue_redraw(); _wx_params(); tl.queue_redraw(); top.queue_redraw()

func _wx_params() -> void:
	var m: ShaderMaterial = wx_rect.material
	m.set_shader_parameter("centre_nm", map.ctr); m.set_shader_parameter("half_nm", map.size * 0.5 / map.ppn)
	var rate: float = Sim.wx.precip_rate # it rains everywhere at once: the wide rain stays in the lower colours, so that the core of a storm stands out
	m.set_shader_parameter("drift", _wx_drift); m.set_shader_parameter("rate", rate - 0.42 * rate * rate); m.set_shader_parameter("bright", b_wx * 0.72)
	var cell := Vector4.ZERO; var st: Variant = Sim.wx.get_meta("storm", {}) # the thunderstorm the simulation moves about, if any
	var l := PackedVector4Array(); var plan: bool = Sim.weather != null and Sim.weather.has_method("cells") and Sim.weather.climate != null
	if plan: for c in Sim.weather.cells().slice(0, 24): l.append(Vector4(c.pos.x / Units.M_PER_NM, -c.pos.z / Units.M_PER_NM, c.radius_nm * 1.2, minf(c.strength * (1.0 if c.kind != "wide" else 0.62), 1.0)))
	var some := l.size(); while l.size() < 24: l.append(Vector4.ZERO)
	m.set_shader_parameter("cells", l); m.set_shader_parameter("cell_count", some); m.set_shader_parameter("around", 17.0 if plan else 0.0)
	if not plan and st is Dictionary and st.has("pos"): cell = Vector4(st.pos.x / Units.M_PER_NM, -st.pos.z / Units.M_PER_NM, float(st.get("radius_nm", 4.0)) * 1.25, float(st.get("strength", 0.8)))
	m.set_shader_parameter("cell", cell); wx_rect.visible = show_wx and (Sim.wx.precip_rate > 0.04 or cell.w > 0.0 or some > 0)

func zoom(step: int, at := Vector2.INF) -> void:
	var i := 0
	for k in RANGES.size():
		if absf(RANGES[k] - map.range_nm) < absf(RANGES[i] - map.range_nm): i = k
	var before := to_nm(at) if at != Vector2.INF else Vector2.ZERO
	_set_view(map.ctr, RANGES[clampi(i + step, 0, RANGES.size() - 1)])
	if at != Vector2.INF: _set_view(map.ctr + before - to_nm(at), map.range_nm)

## Scope pixel -> nm east/north of the tower.
func to_nm(p: Vector2) -> Vector2:
	var q := (p - map.mid) / map.ppn; return map.ctr + Vector2(q.x, -q.y)

func _px(w: Vector3) -> Vector2: return map.px(Vector2(w.x, -w.z) / Units.M_PER_NM)

# ------------------------------------------------------------------ antenna
func _seen(ac: Aircraft) -> bool:
	return (ac.is_airborne() or (ac.phase == Aircraft.Phase.TAKEOFF_ROLL and ac.gs > 60.0)) and ac.phase != Aircraft.Phase.CRASHED

func _update_track(ac: Aircraft) -> void:
	var t: Dictionary = tracks.get(ac.id, {})
	if t.is_empty():
		t = {"ac": ac, "hist": []}
		# it was flying before we first looked: give it a tail
		if ac.is_airborne() and ac.pos.y > 150.0: for i in range(HIST, 0, -1): t.hist.append(ac.pos - Units.dir(ac.track) * ac.gs * Units.MS_PER_KT * Life.scan_s() * i)
		tracks[ac.id] = t
	elif t.pos.distance_squared_to(ac.pos) > 1.0:
		t.hist.append(t.pos)
		while t.hist.size() > HIST: t.hist.pop_front()
	t.pos = ac.pos; t.alt = ac.alt(); t.gs = ac.gs; t.track = ac.track; t.hdg = ac.heading; t.vs = ac.vs; t.seen = Sim.time

func _sweep_step() -> void:
	var alive := {}
	for ac in Sim.aircraft:
		if _seen(ac): alive[ac.id] = ac
	for id in tracks.keys():
		if not alive.has(id): tracks.erase(id); blocks.erase(id)
	var dt := Sim.time - _last_time
	if _last_time < 0.0 or dt < 0.0 or dt >= Life.scan_s():
		for id in alive: _update_track(alive[id])
	else:
		var a0 := _sweep; var a1 := _sweep + dt / Life.scan_s() * 360.0
		for id in alive:
			if not tracks.has(id): _update_track(alive[id]); continue
			var brg := Units.hdg_of(alive[id].pos)
			if (brg > a0 and brg <= a1) or (brg + 360.0 > a0 and brg + 360.0 <= a1): _update_track(alive[id])
		_sweep = fposmod(a1, 360.0)
	_last_time = Sim.time
	tags.forget(alive)

func _process(d: float) -> void:
	_t -= d; _slow -= d
	if _screen and not _screen.on_screen.is_on_screen() and _t > -1.5: return # nobody can see it: only keep the tracks alive
	var live := not _press.is_empty()
	if _t > 0.0 and not live: return
	var step := maxf(d, 0.09 - _t); _t = 0.09
	_sweep_step()
	if _slow <= 0.0:
		_slow = 0.5; _alerts(); _spacing(); top.queue_redraw(); _sync_buttons()
		var w := Sim.wx.wind_vec() * 1.6 / Units.M_PER_NM * 0.5 * (Sim.time_scale if Sim.running else 0.0)
		_wx_drift += Vector2(w.x, -w.z); _wx_params()
	_layout_blocks(step); tl.queue_redraw()

# ------------------------------------------------------------------ alerts and spacing
func _alerts() -> void:
	_alert_of.clear()
	for a in Sim.alerts.values():
		var k := (str(a.get("kind", "")) + " " + str(a.get("text", ""))).to_upper(); var c := "!"
		if k.contains("SEP") or k.contains("CONFLICT") or k.contains("TRAFFIC") or k.contains("WAKE") or k.contains("CA ") or k.begins_with("CA"): c = "CA"
		elif k.contains("ALT") or k.contains("TERRAIN") or k.contains("LOW") or k.begins_with("LA") or k.contains("MSAW"): c = "LA"
		elif k.contains("RUNWAY") or k.contains("INCURSION"): c = "RI"
		for q in a.get("ac", []):
			var ac := _as_aircraft(q)
			if ac: _alert_of[ac.id] = c

static func _as_aircraft(q: Variant) -> Aircraft:
	if q is Aircraft: return q
	for a in Sim.aircraft:
		if (q is int and a.id == q) or ((q is String or q is StringName) and a.callsign == String(q)): return a
	return null

## Required spacing behind another aircraft on final, nm.
static func wake_nm(front: String, back: String) -> float:
	if front == "H" or front == "J": return {"H": 4.0, "M": 5.0, "L": 6.0}.get(back, 5.0)
	if front == "M" and back == "L": return 4.0
	return 2.5

func _spacing() -> void:
	_sep.clear(); var by := {}
	for id in tracks:
		var t: Dictionary = tracks[id]; var ac: Aircraft = t.ac
		if ac.approach_runway == "" or not ac.is_arrival or ac.phase == Aircraft.Phase.GO_AROUND: continue
		var l := Airport.rwy_local(ac.approach_runway, t.pos)
		if l.x > -300.0 or absf(l.y) > 1600.0 or -l.x > 24.0 * Units.M_PER_NM: continue
		if not by.has(ac.approach_runway): by[ac.approach_runway] = []
		by[ac.approach_runway].append([-l.x, t])
	for r in by:
		by[r].sort_custom(func(a, b): return a[0] < b[0])
		for i in range(1, by[r].size()):
			var f: Dictionary = by[r][i - 1][1]; var b: Dictionary = by[r][i][1]
			_sep.append({"front": f, "back": b, "d": Units.dist_nm(f.pos, b.pos), "req": wake_nm(f.ac.wake(), b.ac.wake()), "runway": r})

# ------------------------------------------------------------------ data blocks
func _own(ac: Aircraft) -> bool: return ac.controller == position_id
func _full(ac: Aircraft) -> bool:
	return _own(ac) or ac == Game.selected or ac == hover or _alert_of.has(ac.id)

func _lines(t: Dictionary) -> Array: # [[text, colour, bold]]; "^" and "v" become arrows
	var ac: Aircraft = t.ac; var full := _full(ac); var c := C_OWN if _own(ac) else C_OTHER
	if ac.emergency != "": c = C_ALERT
	if _alert_of.has(ac.id): c = C_ALERT
	c = Color(c, b_blocks)
	var alt := "%03d" % maxi(0, roundi(t.alt / 100.0)); var ar := " " if absf(t.vs) < 200.0 else ("^" if t.vs > 0.0 else "v")
	if not full: return [[ac.callsign, c, false], [alt + ar + "%02d" % roundi(t.gs / 10.0), c, false]]
	var l1 := ac.callsign + (" " + ac.wake() if ac.wake() != "M" else "")
	if ac.emergency != "": l1 += " EM"
	var down := StripLogic.gliding(ac); var kt := ac.asg_speed if not down or PanelCommon.final_nm(ac) > 5.2 else -1.0 # the beam leads it down: the height it was given before means nothing any more, and it slows down by itself over the last five miles
	var l2 := alt + ar + ("%03d" % roundi(ac.asg_alt / 100.0) if ac.asg_alt > 0.0 and not down and absf(ac.asg_alt - t.alt) > 150.0 else "") + " %d" % roundi(t.gs)
	var asg := ""
	if ac.direct_fix != "" and ac.asg_heading < 0.0: asg += ac.direct_fix + " "
	elif ac.asg_heading >= 0.0: asg += "H" + Units.hdg3(ac.asg_heading) + " "
	if kt > 0.0: asg += "S%d " % int(kt)
	if ac.approach_runway != "": asg = ("I" if ac.approach_kind != "VIS" else "V") + ac.approach_runway + (" S%d" % int(kt) if kt > 0.0 else "") + (" LAND" if ac.cleared_land else "")
	var info := ac.type + " " + (ac.assigned_runway if ac.is_arrival else ac.fix)
	t.w3 = maxi(info.length(), asg.strip_edges().length())
	var l3 := info if asg == "" or fposmod(Time.get_ticks_msec() * 0.001, 5.0) < 2.2 else asg
	for s in _sep:
		if s.back.ac == ac and show_sep and not (asg != "" and l3 == asg): l3 = "%.1f/%s" % [s.d, _n(s.req)]
	return [[l1, c, true], [l2, c, false], [l3.strip_edges(), Color(c, c.a * 0.72), false]]

static func _n(v: float) -> String: return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v

func _fs() -> int: return int(21 * u)

func _layout_blocks(dt: float) -> void:
	var items := []; var fs := _fs(); var cw := UiKit.width("0", fs, false, true); var box := Rect2(Vector2.ZERO, map.size).grow(-4.0 * u)
	for id in tracks:
		var t: Dictionary = tracks[id]; var p := _px(t.pos); t.px = p
		if not box.has_point(p): blocks.erase(id); t.vis = false; continue # no block without its plane
		t.vis = true; t.lines = _lines(t); var n := 0
		for l in t.lines: n = maxi(n, l[0].length())
		if t.lines.size() > 2: n = maxi(n, t.get("w3", 0)) # keeps the size steady while the third line alternates
		var ac: Aircraft = t.ac; t.head = fs * 1.3 if _alert_of.has(id) else 0.0 # room for the word CA or LA above the callsign
		var it := {"key": id, "p": p, "size": Vector2(n * cw + 6.0 * u, t.lines.size() * fs * 1.12 + 4.0 * u + t.head), "prio": 3.0 if ac == Game.selected else (2.0 if _own(ac) else 1.0), "pref": 0 if t.track > 180.0 else 1}
		if ptl > 0.0 and t.gs > 40.0 and (_own(ac) or ac == Game.selected): it.line = _px(t.pos + Units.dir(t.track) * t.gs * Units.MS_PER_KT * 60.0 * ptl)
		items.append(it)
	var solid := []; var under: Array[Rect2] = []
	for w in map.words: solid.append([w.r, w.w])
	if map.opt.fixes: for f in Airport.FIXES: solid.append([Rect2(map.px(Airport.FIXES[f]), Vector2.ZERO).grow(9.0 * u), 5.0])
	for id in Sim.rwy_config.arr: solid.append([map.final_course(id).grow(5.0 * u), 16.0])
	blocks = tags.place(items, box, [26.0 * u, 52.0 * u, 84.0 * u, 120.0 * u], dt, 26.0 * u, solid)
	for id in blocks: under.append(blocks[id].grow(3.0 * u)); under.append(Rect2(tracks[id].px, Vector2.ZERO).grow(11.0 * u))
	map.give_way(under)

# ------------------------------------------------------------------ drawing
func _draw_targets() -> void:
	var fs := _fs(); var blink := UiKit.blink(1.4); var sel := Game.selected
	# antenna beam, barely there
	if Sim.running:
		var o: Vector2 = map.px(Vector2.ZERO); var d := Vector2(0, -1).rotated(deg_to_rad(_sweep)); tl.draw_line(o, o + d * map.size.x * 1.5, Color(0.35, 0.8, 0.6, 0.05), 2.0 * u, true)
	_draw_spacing()
	for id in tracks:
		var t: Dictionary = tracks[id]
		if not t.get("vis", false): continue
		var ac: Aircraft = t.ac; var p: Vector2 = t.px; var own := _own(ac); var c := C_OWN if own else C_OTHER
		for i in t.hist.size():
			var a := 0.12 + 0.4 * float(i) / HIST; tl.draw_circle(_px(t.hist[i]), 2.6 * u, Color(C_BLIP, a * b_blocks), true, -1.0, true)
		if ptl > 0.0 and t.gs > 40.0 and (own or ac == sel):
			var e := _px(t.pos + Units.dir(t.track) * t.gs * Units.MS_PER_KT * 60.0 * ptl); tl.draw_line(p, e, Color(c, 0.5 * b_blocks), 1.4 * u, true)
		tl.draw_circle(p, 8.5 * u, Color(C_BLIP, 0.55 * b_blocks), true, -1.0, true)
	var shown := blocks.keys().filter(func(id): return tracks.get(id, {}).get("vis", false)); var paint := func(id) -> Color: return C_ALERT if _alert_of.get(id, "") != "" or tracks[id].ac.emergency != "" else (C_OWN if _own(tracks[id].ac) else C_OTHER)
	for id in shown: # leader lines from the symbol's edge to the block, all of them before the first text
		var p: Vector2 = tracks[id].px; var q := Tags.attach(p, blocks[id]); var dl := q - p
		if dl.length() > 12.0 * u: tl.draw_line(p + dl.normalized() * 10.0 * u, q, Color(paint.call(id), 0.65 * b_blocks), 1.3 * u, true)
	for id in shown:
		var t: Dictionary = tracks[id]; var ac: Aircraft = t.ac; var p: Vector2 = t.px; var r: Rect2 = blocks[id]; var al: String = _alert_of.get(id, ""); var c: Color = paint.call(id)
		# symbol: the letter of the position that has it
		var letter: String = {&"APP": "A", &"TWR": "T", &"CTR": "C", &"GND": "G"}.get(ac.controller, "+")
		var w := UiKit.width(letter, int(20 * u), true, true); UiKit.text(tl, p + Vector2(-w * 0.5, 7.2 * u), letter, int(20 * u), Color(c, b_blocks), true, true)
		if ac == sel: tl.draw_arc(p, 16.0 * u, 0, TAU, 40, C_SEL, 2.2 * u, true)
		elif ac == hover: tl.draw_arc(p, 16.0 * u, 0, TAU, 40, Color(C_SEL, 0.45), 1.6 * u, true)
		var call := ac.request != &"" and _own(ac)
		r = r.grow_individual(0, -t.get("head", 0.0), 0, 0)
		UiKit.box(tl, r.grow(3.0 * u), Color(0.05, 0.14, 0.17, 0.88) if ac == sel else Color(0.015, 0.035, 0.04, 0.8), int(3 * u), Color(C_SEL, 0.6) if ac == sel else Color.TRANSPARENT, 1 if ac == sel else 0)
		var y := r.position.y + fs * 0.95; var x := r.position.x + 3.0 * u
		for i in t.lines.size():
			var l: Array = t.lines[i]; var col: Color = l[1]
			if i == 0 and call and not blink: col = Color(C_ALERT.lightened(0.65) if c == C_ALERT else UiKit.WARN, b_blocks) # it calls: two bright colours, so that the callsign can always be read
			_mono(x, y, l[0], fs, col, l[2]); y += fs * 1.12
		if ac.is_arrival or not ac.vfr: tl.draw_rect(Rect2(r.position.x - 3.0 * u, r.position.y + 3 * u, 2.4 * u, fs * 0.9), Color(UiKit.ac_color(ac), 0.85 * b_blocks))
		if al != "" and UiKit.blink(2.2):
			var tag := Rect2(r.position.x, r.position.y - fs * 1.25, UiKit.width(al, fs, true, true) + 12.0 * u, fs * 1.2); UiKit.box(tl, tag, C_ALERT, int(2 * u)); UiKit.label(tl, tag, al, fs, Color.WHITE, UiKit.CENTER, true, true)
	_draw_vector(); _draw_ruler()

func _mono(x: float, y: float, s: String, fs: int, col: Color, bold: bool) -> void:
	var cw := UiKit.width("0", fs, bold, true); var run := ""; var x0 := x
	for i in s.length() + 1:
		var ch := s[i] if i < s.length() else ""
		if ch == "^" or ch == "v" or ch == "":
			if run != "": UiKit.text(tl, Vector2(x0, y), run, fs, col, bold, true)
			if ch != "": UiKit.tri(tl, Vector2(x + cw * 0.5, y - fs * 0.36), fs * 0.3, 0.0 if ch == "^" else 180.0, col)
			run = ""; x0 = x + cw
		else: run += ch
		x += cw

## Spacing cones on final: the tip should touch, not pass, the aircraft ahead.
func _draw_spacing() -> void:
	if not show_sep: return
	for s in _sep:
		if not s.back.get("vis", false) and not s.front.get("vis", false): continue
		var p := _px(s.back.pos); var f := _px(s.front.pos); var d := (f - p).normalized(); var n := Vector2(-d.y, d.x); var l: float = s.req * map.ppn
		var closing: float = s.back.gs - s.front.gs; var c := C_ALERT if s.d < s.req else (UiKit.WARN if s.d - maxf(0.0, closing) / 60.0 * 1.2 < s.req else Color("4f9fc4"))
		var w := l * 0.09; c = Color(c, 0.75 * b_blocks)
		tl.draw_line(p, p + d * l - n * w, c, 1.5 * u, true); tl.draw_line(p, p + d * l + n * w, c, 1.5 * u, true); tl.draw_line(p + d * l - n * w, p + d * l + n * w, c, 1.5 * u, true)

func _flash_box(p: Vector2, lines: Array, col: Color) -> void:
	var fs := int(21 * u); var w := 0.0
	for l in lines: w = maxf(w, UiKit.width(l, fs, l == lines[0]))
	var r := Rect2(p + Vector2(18, -18) * u, Vector2(w + 18 * u, lines.size() * fs * 1.2 + 10 * u))
	if r.end.x > map.size.x - 6: r.position.x = p.x - r.size.x - 18 * u
	if r.end.y > map.size.y - 6: r.position.y = p.y - r.size.y - 10 * u
	UiKit.box(tl, r, Color(0.02, 0.07, 0.09, 0.92), int(4 * u), col, maxi(1, int(1.4 * u)))
	for i in lines.size(): UiKit.text(tl, r.position + Vector2(9 * u, 5 * u + fs * (0.95 + i * 1.2)), lines[i], fs, UiKit.TEXT, i == 0)

## Proposed heading of the selected aircraft: live while dragging, then as long as it waits in the composer.
func _draw_vector() -> void:
	var ac := Game.selected
	if ac == null or not tracks.has(ac.id): return
	var t: Dictionary = tracks[ac.id]; var p := _px(t.pos); var drag: bool = _press.get("kind") == "vector" and _press.moved
	var h := -1.0; var turn := ""
	if drag: h = _drag_heading()
	else:
		var c := UiKit.composer()
		if c == null: return
		var q: Dictionary = c.pending_cmd("HEADING")
		if not q.is_empty(): h = float(q.hdg); turn = str(q.get("turn", ""))
		elif not c.pending_cmd("DIRECT").is_empty() and Airport.FIXES.has(c.pending_cmd("DIRECT").fix):
			tl.draw_dashed_line(p, map.px(Airport.FIXES[c.pending_cmd("DIRECT").fix]), Color(C_SEL, 0.8), 1.8 * u, 10.0 * u); return
	if h < 0.0: return
	# the turn itself, at a standard rate, then straight on
	var v: float = t.gs * Units.MS_PER_KT; var hd: float = t.hdg; var w := t.pos as Vector3; var left := Units.turn(hd, h)
	if turn == "R" and left < 0.0: left += 360.0
	elif turn == "L" and left > 0.0: left -= 360.0
	var pts := PackedVector2Array([p]); var n := int(absf(left) / 6.0)
	for i in n: hd += signf(left) * 6.0; w += Units.dir(hd) * v * 2.0; pts.append(_px(w))
	pts.append(_px(w + Units.dir(h) * maxf(v * 60.0, 1852.0 * (_mouse.distance_to(p) / map.ppn if drag else 3.0))))
	tl.draw_polyline(pts, Color(C_SEL, 0.9), 2.2 * u, true); UiKit.tri(tl, pts[-1], 9.0 * u, h, C_SEL)
	if drag: tl.draw_dashed_line(p, _mouse, Color(C_SEL, 0.35), 1.2 * u, 7.0 * u); _flash_box(_mouse, ["HDG %s" % Units.hdg3(h), "%.1f nm" % (_mouse.distance_to(p) / map.ppn)], C_SEL)

func _drag_heading() -> float:
	var t: Dictionary = tracks.get(_press.id, {})
	if t.is_empty(): return -1.0
	var v := _mouse - _px(t.pos); var h := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)
	h = fposmod(snappedf(h, 5.0), 360.0); return 360.0 if h == 0.0 else h

func _end_nm(e: Dictionary) -> Variant:
	if e.has("id"):
		if not tracks.has(e.id): return null
		var w: Vector3 = tracks[e.id].pos; return Vector2(w.x, -w.z) / Units.M_PER_NM
	return e.nm

func _draw_ruler() -> void:
	if ruler.is_empty(): return
	var a: Variant = _end_nm(ruler.a); var b: Variant = _end_nm(ruler.b)
	if a == null or b == null: ruler = {}; return
	var d: Vector2 = b - a; var pa: Vector2 = map.px(a); var pb: Vector2 = map.px(b); var c := Color("e8d47a")
	tl.draw_line(pa, pb, c, 1.6 * u, true); tl.draw_circle(pa, 3.5 * u, c); tl.draw_circle(pb, 3.5 * u, c)
	if d.length() < 0.05: return
	var lines := ["%.1f nm  %s" % [d.length(), Units.hdg3(rad_to_deg(atan2(d.x, d.y)))]]
	if ruler.a.has("id"):
		var gs: float = tracks[ruler.a.id].gs
		if gs > 40.0: lines.append(UiKit.mmss(d.length() / gs * 3600.0) + " at %d kt" % int(gs))
	_flash_box(pb, lines, c)

func _draw_top() -> void:
	top.draw_rect(Rect2(Vector2.ZERO, top.size), UiKit.BG); top.draw_line(Vector2(0, top.size.y - 1), Vector2(top.size.x, top.size.y - 1), UiKit.LINE, 2.0)
	var wx := Sim.wx; var fs := int(21 * u); var s := int(fposmod(Sim.hour * 3600.0, 60.0)); var x := 14.0 * u
	var warn: bool = Sim.atis.get("stale", false)
	var items := [["", "%s:%02d" % [UiKit.clock(), s], UiKit.TEXT], ["Altim", "%.2f" % wx.altimeter, UiKit.TEXT], ["Wind", PanelCommon.mean_wind(), UiKit.TEXT], ["Info", str(Sim.atis.get("letter", "A")), UiKit.WARN if warn else UiKit.TEXT],
		["Land", " ".join(Sim.rwy_config.arr), UiKit.ARR], ["Depart", " ".join(Sim.rwy_config.dep), UiKit.DEP]]
	var need := 0.0
	for i in items: need += UiKit.width(i[0], int(20 * u)) + UiKit.width(i[1], fs, true) + 8.0 * u
	var gap := clampf((top.size.x - 28.0 * u - need - UiKit.width("60 nm", fs, true)) / items.size(), 8.0 * u, 40.0 * u); var y := top.size.y * 0.5 + fs * 0.36
	for i in items:
		if i[0] != "": UiKit.text(top, Vector2(x, y), i[0], int(20 * u), UiKit.DIM); x += UiKit.width(i[0], int(20 * u)) + 8.0 * u
		UiKit.text(top, Vector2(x, y), i[1], fs, i[2], true); x += UiKit.width(i[1], fs, true) + gap
	var rt := "%d nm" % int(map.range_nm); UiKit.text(top, Vector2(top.size.x - 14.0 * u - UiKit.width(rt, fs, true), y), rt, fs, C_OTHER, true)

# ------------------------------------------------------------------ buttons
func _build_buttons() -> void:
	var fs := int(20 * u)
	var add := func(id: String, t: String, f: Callable, w := 0.0, grow := true) -> UiKit.Btn:
		var b := UiKit.Btn.new(t, UiKit.Btn.NORMAL, fs, Vector2(w * u if w > 0.0 else UiKit.width(t, fs) + 18 * u, bottom.size.y)); b.pressed.connect(func(): f.call(); _sync_buttons(); tl.queue_redraw())
		if grow: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_btn[id] = b; bottom.add_child(b); return b
	add.call("out", "-", func(): zoom(1), 46.0, false); add.call("in", "+", func(): zoom(-1), 46.0, false)
	add.call("ctr", "Centre", func(): _set_view(Vector2.ZERO, map.range_nm))
	add.call("ptl", "Track 1 min", func(): ptl = PTL[(PTL.find(ptl) + 1) % PTL.size()], 142.0)
	add.call("fixes", "Fixes", func(): _toggle("fixes")); add.call("routes", "Routes", func(): _toggle("routes")); add.call("mva", "Min alt", func(): _toggle("mva"))
	add.call("wx", "Rain", func(): show_wx = not show_wx; _wx_params())
	add.call("sep", "Spacing", func(): show_sep = not show_sep)
	add.call("ruler", "Ruler", func(): ruler_mode = not ruler_mode; ruler = {} if not ruler_mode else ruler)
	add.call("brite", "Bright", func(): _toggle_brite())
	_sync_buttons()

func _toggle(k: String) -> void: map.opt[k] = not map.opt[k]; map.queue_redraw()

func _sync_buttons() -> void:
	if _btn.is_empty(): return
	_btn.ptl.text = "Track off" if ptl == 0.0 else "Track %s min" % _n(ptl); _btn.ptl.on = ptl > 0.0
	for k in ["fixes", "routes", "mva"]: _btn[k].on = map.opt[k]
	_btn.wx.on = show_wx; _btn.sep.on = show_sep; _btn.ruler.on = ruler_mode; _btn.brite.on = brite != null

func _toggle_brite() -> void:
	if brite: brite.queue_free(); brite = null; return
	brite = Control.new(); brite.size = Vector2(330, 214) * u; brite.position = Vector2(size.x - brite.size.x - 10 * u, size.y - 66 * u - brite.size.y); brite.mouse_filter = Control.MOUSE_FILTER_STOP
	brite.draw.connect(func(): UiKit.box(brite, Rect2(Vector2.ZERO, brite.size), Color(UiKit.BG, 0.97), int(6 * u), UiKit.LINE2, maxi(1, int(u))))
	var y := 10.0 * u
	for d in [["Map", map.bright, func(v): map.bright = v; map.queue_redraw()], ["Data blocks", b_blocks, func(v): b_blocks = v], ["Rain", b_wx, func(v): b_wx = v; _wx_params()]]:
		var s := UiKit.Slide.new(d[0], d[1], int(21 * u)); s.position = Vector2(14 * u, y); s.size = Vector2(brite.size.x - 28 * u, 58 * u); s.lo = 0.2; s.changed.connect(d[2]); brite.add_child(s); y += 65 * u
	add_child(brite)

# ------------------------------------------------------------------ pointer
func _pick(p: Vector2) -> Dictionary:
	var best := 24.0 * u; var id := -1
	for k in tracks:
		if not tracks[k].get("vis", false): continue
		var d := p.distance_to(tracks[k].get("px", Vector2.INF))
		if d < best: best = d; id = k
	if id >= 0: return {"kind": "target", "id": id}
	for k in blocks:
		if blocks[k].grow(2.0 * u).has_point(p): return {"kind": "block", "id": k}
	return {"kind": "empty", "id": -1}

func _set_hover(ac: Aircraft) -> void:
	if hover == ac: return
	if Game.hovered == hover: Game.hovered = ac
	elif ac != null: Game.hovered = ac
	hover = ac; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if ac else Control.CURSOR_ARROW; tl.queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouse): return
	var p: Vector2 = e.position - tl.position
	_mouse = p
	if e is InputEventMouseButton:
		if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom(-1, p)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom(1, p)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed: _press_down(p, e.button_index)
			elif not _press.is_empty() and _press.button == e.button_index: _release(p)
	elif e is InputEventMouseMotion:
		if _press.is_empty():
			var k := _pick(p); _set_hover(tracks[k.id].ac if k.id >= 0 else null)
		else: _drag(p)
	accept_event()

func _press_down(p: Vector2, button: int) -> void:
	var k := _pick(p); var ac: Aircraft = tracks[k.id].ac if k.id >= 0 else null
	_press = {"p": p, "kind": k.kind, "id": k.id, "button": button, "moved": false, "ctr": map.ctr}
	if button == MOUSE_BUTTON_MIDDLE: _press.kind = "empty"
	elif button == MOUSE_BUTTON_RIGHT or ruler_mode: _press.kind = "ruler"
	elif k.kind == "target": _press.kind = "vector" if ac == Game.selected and position_id == &"APP" and ac.controller == &"APP" and Game.is_player(&"APP") else "ruler"
	elif k.kind == "block": _press.off = blocks[k.id].get_center() - p

func _drag(p: Vector2) -> void:
	if not _press.moved and p.distance_to(_press.p) < 9.0 * u: return
	_press.moved = true
	match _press.kind:
		"empty": var d: Vector2 = (p - _press.p) / map.ppn; _set_view(_press.ctr + Vector2(-d.x, d.y), map.range_nm)
		"block":
			var c: Vector2 = p + _press.off - tracks[_press.id].px if tracks.has(_press.id) else Vector2.ZERO
			tags.set_manual(_press.id, c.limit_length(190.0 * u))
		"ruler":
			var k := _pick(p)
			ruler = {"a": {"id": _press.id} if _press.id >= 0 else {"nm": to_nm(_press.p)}, "b": {"id": k.id} if k.id >= 0 and k.id != _press.id else {"nm": to_nm(p)}}
	tl.queue_redraw()

func _release(p: Vector2) -> void:
	var q := _press; _press = {}
	if q.moved:
		if q.kind == "vector" and tracks.has(q.id):
			_press = q; var h := _drag_heading(); _press = {}
			var c := UiKit.composer()
			if h >= 0.0 and c: c.propose({"t": "HEADING", "hdg": int(h), "turn": ""}); UiKit.click()
		return
	if q.button == MOUSE_BUTTON_RIGHT:
		if q.id >= 0: tags.set_manual(q.id, null) # back to automatic
		ruler = {}; return
	if q.id >= 0: Game.select(tracks[q.id].ac); UiKit.click()
	elif q.kind == "ruler": ruler = {}
	else: Game.select(null)
	_set_hover(tracks[_pick(p).id].ac if _pick(p).id >= 0 else null)
