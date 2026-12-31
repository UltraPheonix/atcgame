extends Control
## Air radar for Approach and Tower. Targets update once per antenna turn (4.8 s) like the real thing, the spare radar every 12 s (life/life.gd).
## Click a target to select it. Drag: empty scope moves the map, a label moves away, another target measures;
## at Approach, dragging out from the selected aircraft proposes a heading to the radio screen. The metal under it: range, rain, labels, brightness.

const RANGES := [6.0, 8.0, 10.0, 15.0, 20.0, 25.0, 30.0, 40.0, 50.0, 60.0]
const HIST := 5
const Tags := preload("res://panels/radar_tags.gd")
const MapLayer := preload("res://panels/radar_map.gd")
const LEVEL := {"CA": "Too close", "LA": "Too low", "RI": "Runway taken", "!": "Watch it"}

var position_id: StringName = &"APP"
const u := 1.0
var inside := false       ## the map of the long glass of a desk (panels/work.gd): no title line, the warnings stand in the title of the glass
var keep: Array[Rect2] = []      ## places of it that belong to the glass around it
var map: MapLayer = MapLayer.new()
var wx_rect: ColorRect
var tl: Control            ## targets layer
var top: Control
var labels := KitLabels.new(1.12)      # a little larger than the kit: read from the chair
var tags: Tags = labels.tags
var tracks := {}           ## aircraft id -> what the radar last saw
var blocks := {}           ## aircraft id -> Rect2 of its data block
var ptl := 1.0
var show_wx := true
var show_tags := true
var b_wx := 0.5
var ruler := {}            ## {a: end, b: end}; an end is {id} or {nm}
var hover: Aircraft = null
var _sweep := 0.0
var _last_time := -1.0
var _t := 0.0
var _due := 0.0                    ## what _t was set to: the pictures keep their own rhythm, several screens do not work in the same one
var _slow := 0.0
var _press := {}           ## {p, kind: target|block|empty, id, button, moved, off}
var _mouse := Vector2.ZERO
var _alarm := {}           ## the worst thing the radar warns of: {text, bad}
var _wx_drift := Vector2.ZERO
var _sep := []             ## spacing on final [{front, back, d, req, runway}]
var _alert_of := {}        ## aircraft id -> "CA" | "LA" | "!"
var _screen: Node = null

func setup(ctx: Dictionary) -> void:
	position_id = ctx.get("position", &"APP")

func _ready() -> void:
	if size.x > 1000.0: labels = KitLabels.new(1.25); tags = labels.tags
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var bg := ColorRect.new(); bg.color = UiKit.BG; bg.size = size; bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	var top_h := UiKit.TOP_H if not inside else 0.0
	wx_rect = ColorRect.new(); wx_rect.position = Vector2(0, top_h); wx_rect.size = Vector2(size.x, size.y - top_h); wx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new(); m.shader = preload("res://panels/radar_wx.gdshader"); m.set_shader_parameter("noise", _noise_tex()); m.set_shader_parameter("px", 3.0 * u); wx_rect.material = m; add_child(wx_rect)
	map.big = inside; map.name = "Still"; map.position = Vector2(0, top_h); map.size = wx_rect.size; map.mid = map.size * 0.5; add_child(map)
	tl = Control.new(); tl.position = map.position; tl.size = map.size; tl.clip_contents = true; tl.mouse_filter = Control.MOUSE_FILTER_IGNORE; tl.draw.connect(_draw_targets); add_child(tl)
	top = Control.new(); top.size = Vector2(size.x, top_h); top.mouse_filter = Control.MOUSE_FILTER_STOP; top.draw.connect(_draw_top); top.visible = not inside; add_child(top)
	home()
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

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	var near := position_id == &"TWR"; var l := [5.0, 10.0, 20.0, 40.0] if near else [10.0, 20.0, 30.0, 40.0, 60.0]
	var out := [{"kind": "turn", "id": "range", "text": "Range, miles", "names": l.map(func(v): return str(int(v))), "values": l, "read": func(): return nearest(l, map.range_nm), "write": func(v): _set_view(Vector2.ZERO, v)}]
	if not near: out.append({"kind": "turn", "id": "ahead", "text": "Line, minutes", "names": ["Off", "1", "2"], "values": [0.0, 1.0, 2.0], "read": func(): return ptl, "write": func(v): ptl = v; map.ahead = v; map.queue_redraw()})
	out.append({"kind": "switch", "id": "rain", "text": "Rain", "read": func(): return show_wx, "write": func(v): show_wx = v; _wx_params()})
	out.append({"kind": "switch", "id": "labels", "text": "Labels", "read": func(): return show_tags, "write": func(v): show_tags = v})
	if not near:
		out.append({"kind": "switch", "id": "routes", "text": "Routes", "read": func(): return map.opt.routes, "write": func(v): map.opt.routes = v; map.queue_redraw()})
		out.append({"kind": "switch", "id": "mva", "text": "Low limits", "read": func(): return map.opt.mva, "write": func(v): map.opt.mva = v; map.queue_redraw()})
	out.append({"kind": "bright"}); return out

static func nearest(l: Array, v: float) -> float:
	var best: float = l[0]
	for q: float in l: if absf(q - v) < absf(best - v): best = q
	return best

# ------------------------------------------------------------------ view
func home() -> void: _set_view(Vector2.ZERO, 10.0 if position_id == &"TWR" else 30.0)
func _set_view(c: Vector2, r: float) -> void:
	map.range_nm = clampf(r, 5.0, 60.0); map.ppn = (minf(map.size.x, map.size.y) * 0.5 - 14.0) / map.range_nm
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
	if (_screen and not _screen.seen() or not is_visible_in_tree()) and _t > -1.5: return # nobody can see it: only keep the tracks alive
	var live := not _press.is_empty()
	if _t > 0.0 and not live: return
	var step := maxf(d, _due - _t); _due = PanelCommon.next_turn(_due, _t, 0.09); _t = _due
	_sweep_step()
	if _slow <= 0.0:
		_slow = 0.5; _alerts(); _spacing(); top.queue_redraw()
		var w := Sim.wx.wind_vec() * 1.6 / Units.M_PER_NM * 0.5 * (Sim.time_scale if Sim.running else 0.0)
		_wx_drift += Vector2(w.x, -w.z); _wx_params()
	_layout_blocks(step); var sig := _shown_now()
	if sig != _drawn: _drawn = sig; tl.queue_redraw()

## Everything the target layer shows, as one number: it is drawn again only when this changes.
var _drawn := 0
func _shown_now() -> int:
	var l := [Game.selected, hover, _alarm, ruler, ptl, show_tags, map.ctr, map.range_nm, _press, _mouse if not _press.is_empty() else Vector2.ZERO]; var c := UiKit.composer()
	if c != null and Game.selected != null: l.append(c.pending_cmd("HEADING")); l.append(c.pending_cmd("DIRECT"))
	for id in tracks: var t: Dictionary = tracks[id]; l.append([t.get("px", Vector2.ZERO), t.hist.size(), t.ac.controller, _alert_of.get(id, ""), _bad(t.ac)])
	for it in labels.items: l.append([it.key, it.call, it.text, it.o.get("col2", 0), Vector2i(labels.rects[it.key].position * 2.0) if labels.rects.has(it.key) else 0])
	for q in _sep: l.append(snappedf(q.d, 0.1))
	return hash(l)

# ------------------------------------------------------------------ alerts and spacing
func _alerts() -> void:
	_alert_of.clear(); _alarm = {}
	for a in Sim.alerts.values():
		var k := (str(a.get("kind", "")) + " " + str(a.get("text", ""))).to_upper(); var c := "!"; var air := false
		if k.contains("SEP") or k.contains("CONFLICT") or k.contains("TRAFFIC") or k.contains("WAKE") or k.contains("CA ") or k.begins_with("CA"): c = "CA"
		elif k.contains("ALT") or k.contains("TERRAIN") or k.contains("LOW") or k.begins_with("LA") or k.contains("MSAW"): c = "LA"
		elif k.contains("RUNWAY") or k.contains("INCURSION"): c = "RI"
		for q in a.get("ac", []):
			var ac := _as_aircraft(q)
			if ac: _alert_of[ac.id] = c; air = air or tracks.has(ac.id)
		if air and a.get("level", "") in ["alert", "warning", "caution"]:
			var bad: bool = a.level == "alert"
			if _alarm.is_empty() or bad and not _alarm.bad: _alarm = {"text": str(a.text), "bad": bad}
	if _alarm.is_empty() or not _alarm.bad: var t := PanelCommon.sos_line(position_id, map.size.x - 40.0, 23); if t != "": _alarm = {"text": t, "bad": true}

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

## Name, then height with an arrow and speed, then what it was told or what it is.
func _lines(t: Dictionary) -> Array:
	var ac: Aircraft = t.ac; var arrow := "" if absf(t.vs) < 200.0 else ("\u2191" if t.vs > 0.0 else "\u2193")
	var l2 := "%s%s %d" % [UiKit.thousands(snappedi(roundi(t.alt), 100)), arrow, roundi(t.gs)]
	if PanelCommon.sos(ac): return [ac.callsign, l2 + "\n" + PanelCommon.trouble(ac)]
	if _alert_of.has(ac.id): return [ac.callsign, l2 + "\n" + LEVEL[_alert_of[ac.id]]]
	if not _full(ac): return [ac.callsign, l2]
	for q in _sep: if q.back.ac == ac and q.d < q.req * 1.6: return [ac.callsign, l2 + "\n%.1f mi behind" % q.d]
	if position_id == &"APP":
		var down := StripLogic.gliding(ac); var told := []
		if ac.approach_runway != "": told.append(("Beam " if ac.approach_kind != "VIS" else "Visual ") + ac.approach_runway)
		elif ac.direct_fix != "" and ac.asg_heading < 0.0: told.append("to " + ac.direct_fix)
		elif ac.asg_heading >= 0.0: told.append(Units.hdg3(ac.asg_heading) + "\u00b0")
		if ac.asg_alt > 0.0 and not down and absf(ac.asg_alt - t.alt) > 150.0: told.append("to " + UiKit.thousands(int(ac.asg_alt)))
		elif ac.asg_speed > 0.0 and not down: told.append("%d kt" % int(ac.asg_speed))
		if not told.is_empty(): return [ac.callsign, l2 + "\n" + ", ".join(told)]
	if ac.cleared_land: return [ac.callsign, l2 + "\nCleared to land"]
	return [ac.callsign, l2 + "\n" + ac.type]

func _bad(ac: Aircraft) -> bool: return _alert_of.has(ac.id) or PanelCommon.sos(ac)

func _layout_blocks(dt: float) -> void:
	var box := Rect2(Vector2.ZERO, map.size).grow(-6.0); labels.begin()
	if not _alarm.is_empty() and not inside: box = box.grow_individual(0, -44, 0, 0)
	for id in tracks:
		var t: Dictionary = tracks[id]; var p := _px(t.pos); t.px = p; t.vis = box.has_point(p)
		if not t.vis: continue # no label without its plane
		var ac: Aircraft = t.ac; if not show_tags and not (ac == Game.selected or ac == hover or _bad(ac)): continue
		var l := _lines(t); var o := {"on": ac == Game.selected, "r": 9.0, "prio": 3.0 if ac == Game.selected else (2.0 if _own(ac) else 1.0), "pref": 0 if t.track > 180.0 else 1, "dim": 0.0 if _full(ac) or _bad(ac) else 0.35}
		if _bad(ac): o.col2 = UiKit.BAD
		elif ac.request != &"" and _own(ac): o.col2 = UiKit.WAIT # it calls
		if ptl > 0.0 and t.gs > 40.0: o.to = _px(t.pos + Units.dir(t.track) * t.gs * Units.MS_PER_KT * 60.0 * ptl)
		labels.add(id, p, l[0], l[1], UiKit.ac_color(ac), o)
	var solid := [[Rect2(8, map.size.y - 40, 380, 36), 60.0]]; for q in keep: solid.append([q, 90.0])
	var under: Array[Rect2] = []
	for w in map.words: solid.append([w.r, w.w])
	for f in Airport.FIXES: solid.append([Rect2(map.px(Airport.FIXES[f]), Vector2.ZERO).grow(9.0), 5.0])
	for id in Sim.rwy_config.arr: solid.append([map.final_course(id).grow(5.0), 16.0])
	for k in Airport.PAIRS: solid.append([map.runway(k).grow(4.0), 34.0])
	labels.solve(box, dt, solid, [26.0, 52.0, 84.0, 120.0]); blocks = labels.rects
	for id in blocks: under.append(blocks[id].grow(3.0)); under.append(Rect2(tracks[id].px, Vector2.ZERO).grow(11.0))
	map.give_way(under)

# ------------------------------------------------------------------ drawing
func _draw_targets() -> void:
	var sel := Game.selected
	_draw_spacing()
	for id in tracks:
		var t: Dictionary = tracks[id]
		if not t.get("vis", false): continue
		var ac: Aircraft = t.ac; var p: Vector2 = t.px; var c := UiKit.BAD if _bad(ac) else UiKit.ac_color(ac)
		if not _full(ac) and not _bad(ac): c = c.lerp(UiKit.BG, 0.4)
		var old := []; for i in range(t.hist.size() - 1, -1, -1): old.append(_px(t.hist[i]))
		UiKit.trail(tl, old, c)
		if ptl > 0.0 and t.gs > 40.0: tl.draw_line(p, _px(t.pos + Units.dir(t.track) * t.gs * Units.MS_PER_KT * 60.0 * ptl), Color(c, 0.8), 1.6, true)
		UiKit.target(tl, p, c, 1.0, ac == sel)
		if ac == hover and ac != sel: tl.draw_arc(p, 14.0, 0, TAU, 32, UiKit.DIM, 1.5, true)
	labels.draw(tl)
	_draw_vector(); _draw_ruler()
	if not _alarm.is_empty() and not inside:
		var r := Rect2(0, 0, map.size.x, 42); var c := UiKit.BAD if _alarm.bad else UiKit.WAIT; tl.draw_rect(r, UiKit.BAD_BG if _alarm.bad else UiKit.WAIT_BG); UiKit.hline(tl, 0, map.size.x, 42); tl.draw_rect(Rect2(0, 0, 6, 42), c)
		UiKit.label(tl, Rect2(UiKit.SIDE, 0, map.size.x - 36, 42), _alarm.text, 23, c, UiKit.LEFT, true)

## Spacing cones on final: the tip should touch, not pass, the aircraft ahead.
func _draw_spacing() -> void:
	if position_id != &"APP": return
	for s in _sep:
		if not s.back.get("vis", false) and not s.front.get("vis", false): continue
		var p := _px(s.back.pos); var f := _px(s.front.pos); var d := (f - p).normalized(); var n := Vector2(-d.y, d.x); var l: float = s.req * map.ppn
		var closing: float = s.back.gs - s.front.gs; var c := UiKit.BAD if s.d < s.req else (UiKit.WAIT if s.d - maxf(0.0, closing) / 60.0 * 1.2 < s.req else UiKit.LINE2.lightened(0.2))
		var w := l * 0.09; c = Color(c, 0.75)
		tl.draw_line(p, p + d * l - n * w, c, 1.5 * u, true); tl.draw_line(p, p + d * l + n * w, c, 1.5 * u, true); tl.draw_line(p + d * l - n * w, p + d * l + n * w, c, 1.5 * u, true)

func _flash_box(p: Vector2, lines: Array, col: Color) -> void:
	var fs := int(21 * u); var w := 0.0
	for l in lines: w = maxf(w, UiKit.width(l, fs, l == lines[0]))
	var r := Rect2(p + Vector2(18, -18) * u, Vector2(w + 18 * u, lines.size() * fs * 1.2 + 10 * u))
	if r.end.x > map.size.x - 6: r.position.x = p.x - r.size.x - 18 * u
	if r.end.y > map.size.y - 6: r.position.y = p.y - r.size.y - 10 * u
	tl.draw_rect(r, Color(UiKit.UP2, 0.96)); tl.draw_rect(r, UiKit.LINE2, false, 1.5)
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
			tl.draw_dashed_line(p, map.px(Airport.FIXES[c.pending_cmd("DIRECT").fix]), Color(UiKit.ON, 0.8), 1.8 * u, 10.0 * u); return
	if h < 0.0: return
	# the turn itself, at a standard rate, then straight on
	var v: float = t.gs * Units.MS_PER_KT; var hd: float = t.hdg; var w := t.pos as Vector3; var left := Units.turn(hd, h)
	if turn == "R" and left < 0.0: left += 360.0
	elif turn == "L" and left > 0.0: left -= 360.0
	var pts := PackedVector2Array([p]); var n := int(absf(left) / 6.0)
	for i in n: hd += signf(left) * 6.0; w += Units.dir(hd) * v * 2.0; pts.append(_px(w))
	pts.append(_px(w + Units.dir(h) * maxf(v * 60.0, 1852.0 * (_mouse.distance_to(p) / map.ppn if drag else 3.0))))
	tl.draw_polyline(pts, Color(UiKit.ON, 0.9), 2.2 * u, true); UiKit.tri(tl, pts[-1], 9.0 * u, h, UiKit.ON)
	if drag: tl.draw_dashed_line(p, _mouse, Color(UiKit.ON, 0.35), 1.2 * u, 7.0 * u); _flash_box(_mouse, ["Heading %s" % Units.hdg3(h), "%.1f miles" % (_mouse.distance_to(p) / map.ppn)], UiKit.ON)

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
	var d: Vector2 = b - a; var pa: Vector2 = map.px(a); var pb: Vector2 = map.px(b); var c := UiKit.TEXT
	tl.draw_line(pa, pb, c, 1.6 * u, true); tl.draw_circle(pa, 3.5 * u, c); tl.draw_circle(pb, 3.5 * u, c)
	if d.length() < 0.05: return
	var lines := ["%.1f miles, %s" % [d.length(), Units.hdg3(rad_to_deg(atan2(d.x, d.y)))]]
	if ruler.a.has("id"):
		var gs: float = tracks[ruler.a.id].gs
		if gs > 40.0: lines.append(UiKit.mmss(d.length() / gs * 3600.0) + " at %d kt" % int(gs))
	_flash_box(pb, lines, c)

func _draw_top() -> void:
	var fact := "%d miles" % roundi(map.range_nm); var n := tracks.values().filter(func(t): return t.get("vis", false)).size()
	UiKit.top(top, size.x, "Air radar", "%s, %d %s" % [fact, n, "plane" if n == 1 else "planes"])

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
	elif button == MOUSE_BUTTON_RIGHT: _press.kind = "ruler"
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
