extends RefCounted
## Parameter controls used by the composer. Each edits one command Dictionary in place and emits `edited`.

# ================================================================== heading
class HeadingDial extends Control:
	signal edited
	var ac: Aircraft; var cmd: Dictionary
	var auto_turn := true
	var _drag := false; var _seg: UiKit.Seg; var _shown := 0.0
	func _init(a: Aircraft, c: Dictionary) -> void:
		ac = a; cmd = c
		if not c.has("hdg") or float(c.hdg) < 0.0: c.hdg = _snap(ac.heading)
		auto_turn = str(c.get("turn", "")) == "" ; _shown = float(c.hdg)
	func _ready() -> void:
		var x := size.x - 92.0
		_seg = UiKit.Seg.new([{"value": "L", "label": "Left"}, {"value": "", "label": "Short"}, {"value": "R", "label": "Right"}], "" if auto_turn else cmd.turn, 14, 34)
		_seg.position = Vector2(0, size.y - 34); _seg.size = Vector2(size.x, 34); add_child(_seg)
		_seg.picked.connect(func(v): auto_turn = v == ""; cmd.turn = v; _apply(float(cmd.hdg)))
		var y := 8.0
		for o in [["+10", 10], ["+5", 5], ["-5", -5], ["-10", -10]]:
			var b := UiKit.Btn.new(o[0], UiKit.Btn.NORMAL, 15, Vector2(84, 34)); b.position = Vector2(x + 8, y); y += 40.0; add_child(b)
			b.size = b.custom_minimum_size
			b.pressed.connect(func(): _apply(_snap(float(cmd.hdg)) + o[1]))
		var p := UiKit.Btn.new("Present", UiKit.Btn.GHOST, 14, Vector2(84, 32)); p.note = ""; p.position = Vector2(x + 8, y + 4); add_child(p); p.size = p.custom_minimum_size
		p.pressed.connect(func(): _apply(ac.heading))
		_apply(float(cmd.hdg), false)
	static func _snap(h: float) -> int:
		var i := int(fposmod(snappedf(h, 5.0), 360.0)); return 360 if i == 0 else i
	func _apply(h: float, tell := true) -> void:
		var i := int(fposmod(roundf(h), 360.0)); cmd.hdg = 360 if i == 0 else i
		var t := Units.turn(ac.heading, h)
		if auto_turn: cmd.turn = "" if absf(t) < 2.0 else ("R" if t > 0.0 else "L")
		queue_redraw(); set_process(true)
		if tell: edited.emit()
	func _process(d: float) -> void:
		var t := Units.turn(_shown, float(cmd.hdg))
		_shown = fposmod(_shown + t * minf(1.0, d * 18.0), 360.0)
		if absf(t) < 0.3: _shown = float(cmd.hdg)
		queue_redraw()
	func _c() -> Vector2: return Vector2((size.x - 92.0) * 0.5, (size.y - 40.0) * 0.5 + 2)
	func _r() -> float: return minf(size.x - 96.0, size.y - 44.0) * 0.5 - 2.0
	func _has_point(p: Vector2) -> bool: return Rect2(Vector2.ZERO, size).has_point(p)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.button_index == MOUSE_BUTTON_LEFT:
				_drag = e.pressed and e.position.distance_to(_c()) < _r() + 12.0
				if _drag: _from(e.position, e.shift_pressed)
				elif not e.pressed: UiKit.click()
			elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: _apply(_snap(float(cmd.hdg)) + 5)
			elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _apply(_snap(float(cmd.hdg)) - 5)
			accept_event()
		elif e is InputEventMouseMotion and _drag: _from(e.position, e.shift_pressed); accept_event()
	func _from(p: Vector2, fine: bool) -> void:
		var v := p - _c()
		if v.length() < 14.0: return
		var h := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)
		_apply(h if fine else float(_snap(h)))
	func _draw() -> void:
		var c := _c(); var r := _r()
		draw_circle(c, r, Color("0b161f"), true, -1.0, true); draw_arc(c, r, 0, TAU, 96, UiKit.LINE2, 1.5, true)
		draw_circle(c, r * 0.56, Color("101f2b"), true, -1.0, true)
		for i in range(0, 360, 10):
			var d := Vector2(0, -1).rotated(deg_to_rad(i)); var big := i % 30 == 0
			draw_line(c + d * r * (0.88 if big else 0.93), c + d * (r - 2.0), UiKit.DIM if big else UiKit.FAINT, 2.0 if big else 1.0, true)
			if big:
				var s: String = {0: "N", 90: "E", 180: "S", 270: "W"}.get(i, "%02d" % (i / 10)); var p := c + d * r * 0.74
				UiKit.label(self, Rect2(p - Vector2(16, 9), Vector2(32, 18)), s, 14, UiKit.TEXT if i % 90 == 0 else UiKit.DIM, UiKit.CENTER, i % 90 == 0)
		# wind, from the direction it blows
		if Sim.wx.wind_kt >= 2.5:
			var w := Vector2(0, -1).rotated(deg_to_rad(Sim.wx.wind_dir))
			UiKit.tri(self, c + w * (r + 3.0), 6.0, Sim.wx.wind_dir + 180.0, Color("9fc3d6"))
		# present heading, turn arc, selected heading
		var h0 := ac.heading; var t := Units.turn(h0, _shown)
		if cmd.get("turn", "") == "R" and t < -0.5: t += 360.0
		elif cmd.get("turn", "") == "L" and t > 0.5: t -= 360.0
		if absf(t) > 1.0:
			draw_arc(c, r * 0.61, deg_to_rad(h0 - 90.0), deg_to_rad(h0 + t - 90.0), maxi(8, int(absf(t) / 4.0)), Color(UiKit.ACCENT, 0.55), 5.0, true)
		var pd := Vector2(0, -1).rotated(deg_to_rad(h0))
		draw_line(c + pd * r * 0.58, c + pd * r * 0.98, Color(UiKit.TEXT, 0.55), 2.0, true)
		var sd := Vector2(0, -1).rotated(deg_to_rad(_shown))
		draw_line(c + sd * r * 0.58, c + sd * r * 0.84, UiKit.ACCENT, 3.0, true)
		draw_circle(c + sd * r * 0.92, 10.0, UiKit.ACCENT, true, -1.0, true); draw_circle(c + sd * r * 0.92, 4.0, Color("0b161f"), true, -1.0, true)
		UiKit.label(self, Rect2(c.x - 50, c.y - 32, 100, 40), "%03d" % int(cmd.hdg), 38, UiKit.TEXT, UiKit.CENTER, true, true)
		var tt := Units.turn(h0, float(cmd.hdg)); var td := absf(t if absf(t) > 1.0 else tt)
		UiKit.label(self, Rect2(c.x - 52, c.y + 8, 104, 18), "no turn" if td < 2.0 else "%s %d°" % ["right" if t > 0.0 else "left", int(round(td))], 14, UiKit.ACCENT, UiKit.CENTER)
		UiKit.label(self, Rect2(c.x - 52, c.y + 27, 104, 16), "now %s" % Units.hdg3(h0), 13, UiKit.DIM, UiKit.CENTER)

# ================================================================== altitude / speed
class Tape extends Control:
	signal edited
	var ac: Aircraft; var cmd: Dictionary; var key := "ft"
	var lo := 1000.0; var hi := 11000.0; var step := 500.0; var major := 1000.0; var px := 0.055 ## pixels per unit
	var quick := []; var unit := "ft"
	var _drag := false; var _shown := 0.0; var _acc := 0.0; var _btns := []
	func _init(a: Aircraft, c: Dictionary, k: String, options: Array, last := NAN) -> void:
		ac = a; cmd = c; key = k; clip_contents = true
		if k == "kt":
			lo = maxf(80.0, floorf((a.perf().vref - 5.0) / 10.0) * 10.0); hi = 320.0; step = 10.0; major = 20.0; px = 1.5; unit = "knots"
			quick = [-1, 250, 210, 180, 160]
		else: quick = [2000, 3000, 4000, 6000, 8000]
		if not options.is_empty():
			var q := []
			for o in options: q.append(int(o.value))
			quick = q
			var top := 0.0
			for v in q: top = maxf(top, v)
			hi = maxf(hi, top)
		if not is_nan(last) and not quick.has(int(last)) and last >= lo: quick.append(int(last))
		if not cmd.has(key): cmd[key] = clampf(snappedf(_now(), step), lo, hi)
		_shown = maxf(float(cmd[key]), 0.0) if float(cmd[key]) >= 0.0 else _now()
	func _now() -> float: return ac.ias if key == "kt" else ac.alt()
	func _asg() -> float: return ac.asg_speed if key == "kt" else ac.asg_alt
	func _ready() -> void:
		var x := 176.0; var n := mini(quick.size(), 7); var two := n > 5; var w := (size.x - x - (8.0 if two else 0.0)) / (2.0 if two else 1.0)
		for i in n:
			var v: int = quick[i]
			var b := UiKit.Btn.new("Normal speed" if v < 0 else fmt(v), UiKit.Btn.NORMAL, 15 if two or v >= 0 else 14, Vector2(w, 38))
			b.position = Vector2(x + (i % 2) * (w + 8.0) if two else x, 46.0 + (i / 2 if two else i) * 43.0); b.size = Vector2(w, 38); b.set_meta("v", v)
			b.pressed.connect(func(): set_v(v)); add_child(b); _btns.append(b)
		_mark()
	static func fmt(v: float) -> String:
		return "%d,%03d" % [int(v) / 1000, int(v) % 1000] if v >= 1000.0 else str(int(v))
	func set_v(v: float) -> void:
		cmd[key] = int(v if v < 0.0 else clampf(snappedf(v, step), lo, hi)); _mark(); set_process(true); edited.emit()
	func _mark() -> void:
		for b in _btns: b.on = int(b.get_meta("v")) == int(cmd[key])
		queue_redraw()
	func _process(d: float) -> void:
		var tgt := float(cmd[key]) if float(cmd[key]) >= 0.0 else _now()
		if not _drag: _shown = lerpf(_shown, tgt, minf(1.0, d * 14.0))
		queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed and e.position.x < 166.0: _drag = true; _acc = 0.0
				elif not e.pressed and _drag:
					_drag = false
					if _acc < 5.0: set_v(_shown - (e.position.y - _mid()) / px)
					UiKit.click()
			elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var b := float(cmd[key]) if float(cmd[key]) >= 0.0 else snappedf(_now(), step)
				set_v(b + (step if e.button_index == MOUSE_BUTTON_WHEEL_UP else -step))
			accept_event()
		elif e is InputEventMouseMotion and _drag:
			_acc += absf(e.relative.y)
			if _acc >= 5.0:
				_shown = clampf(_shown + e.relative.y / px, lo, hi)
				var s := int(clampf(snappedf(_shown, step), lo, hi))
				if s != int(cmd[key]): cmd[key] = s; _mark(); edited.emit()
			accept_event()
	func _mid() -> float: return size.y * 0.5
	func _draw() -> void:
		var tw := 160.0; var m := _mid()
		UiKit.box(self, Rect2(0, 0, tw, size.y), Color("0b161f"), 5, UiKit.LINE, 1)
		var v := ceilf((_shown - m / px) / step) * step
		while v <= _shown + m / px:
			if v >= lo - 0.1 and v <= hi + 0.1:
				var y := m - (v - _shown) * px; var big := is_zero_approx(fposmod(v, major))
				draw_line(Vector2(tw - (26 if big else 14), y), Vector2(tw - 4, y), UiKit.DIM if big else UiKit.FAINT, 2.0 if big else 1.0)
				if big and absf(y - m) > 24.0 and y > 10.0 and y < size.y - 10.0: UiKit.label(self, Rect2(8, y - 10, tw - 44, 20), fmt(v), 16, UiKit.DIM, UiKit.RIGHT)
			v += step
		var now := _now(); var ny := clampf(m - (now - _shown) * px, 7.0, size.y - 7.0)
		draw_line(Vector2(tw - 3, m), Vector2(tw - 3, ny), Color(UiKit.ACCENT, 0.5), 4.0)
		var a := _asg()
		if a > 0.0:
			var ay := m - (a - _shown) * px
			if ay > 4.0 and ay < size.y - 4.0: draw_rect(Rect2(tw - 12, ay - 5, 10, 10), UiKit.WARN, false, 2.0)
		UiKit.tri(self, Vector2(tw - 8, ny), 7.0, 270.0, UiKit.GOOD)
		UiKit.box(self, Rect2(6, m - 21, tw - 30, 42), Color("123243"), 5, UiKit.ACCENT, 2)
		var sel := float(cmd[key])
		UiKit.label(self, Rect2(12, m - 21, tw - 42, 42), "normal" if sel < 0.0 else fmt(sel), 26 if sel >= 0.0 else 20, UiKit.TEXT, UiKit.CENTER, true)
		var x := tw + 16.0; var w := size.x - x; var s1 := ""; var s2 := "now %s %s" % [fmt(snappedf(now, 100.0 if key == "ft" else 1.0)), unit]
		if key == "ft":
			var d := sel - now
			if absf(d) < 150.0: s1 = "Maintain"
			else: s1 = ("Climb %s" if d > 0.0 else "Descend %s") % fmt(absf(snappedf(d, 100.0)))
			if absf(d) >= 500.0: s2 += ", " + UiKit.mmss(absf(d) / (minf(float(ac.perf().climb), 2200.0) if d > 0.0 else 1700.0) * 60.0)
		else: s1 = "Pilot's choice" if sel < 0.0 else ("Hold speed" if absf(sel - now) < 5.0 else ("Faster by %d" if sel > now else "Slower by %d") % int(absf(sel - now)))
		UiKit.label(self, Rect2(x, 0, w, 20), s1, 16, UiKit.ACCENT, UiKit.LEFT, true)
		UiKit.label(self, Rect2(x, 20, w, 18), s2, 13, UiKit.DIM)

# ================================================================== approach
class ApproachPicker extends Control:
	signal edited
	var ac: Aircraft; var cmd: Dictionary; var _cards := []; var _seg: UiKit.Seg
	func _init(a: Aircraft, c: Dictionary) -> void:
		ac = a; cmd = c
		if str(c.get("runway", "")) == "": c.runway = Sim.rwy_config.arr[0]
		if not c.has("kind"): c.kind = "ILS"
	func _ready() -> void:
		var ids := Airport.RWY.keys(); var use: Array = Sim.rwy_config.arr + Sim.rwy_config.dep
		ids.sort_custom(func(a, b): return _rank(a, use) < _rank(b, use))
		var w := (size.x - 24.0) / 4.0; var i := 0
		for id in ids:
			var b := UiKit.Btn.new(id, UiKit.Btn.NORMAL, 20, Vector2(w, 58)); b.position = Vector2(i * (w + 8.0), 0); b.size = Vector2(w, 58); b.bold = true; b.note_fs = 13
			var comp := Sim.wx.components(Airport.RWY[id].hdg); b.note = "%s %d kt" % ["head" if comp.x >= -0.5 else "tail", absi(roundi(comp.x))]
			b.set_meta("v", id); b.pressed.connect(func(): cmd.runway = id; _mark(); edited.emit()); add_child(b); _cards.append(b); i += 1
		_seg = UiKit.Seg.new([{"value": "ILS", "label": "ILS"}, {"value": "VIS", "label": "Visual"}], cmd.kind, 15, 36)
		_seg.position = Vector2(0, size.y - 36); _seg.size = Vector2(size.x, 36); _seg.picked.connect(func(v): cmd.kind = v; queue_redraw(); edited.emit()); add_child(_seg)
		_mark()
	func _rank(id: String, use: Array) -> int:
		var k := use.find(id); return k if k >= 0 else 9
	func _mark() -> void:
		for b in _cards: b.on = b.get_meta("v") == cmd.runway
		queue_redraw()
	func _process(_d: float) -> void: queue_redraw()
	## Plain facts about the intercept, for the hint line: {text, ok}
	static func advice(ac: Aircraft, rw: String) -> Dictionary:
		var r: Dictionary = Airport.RWY[rw]; var l := Airport.rwy_local(rw, ac.pos); var d := -l.x / Units.M_PER_NM; var off := l.y / Units.M_PER_NM
		var h := ac.asg_heading if ac.asg_heading >= 0.0 else ac.heading
		var ang := Units.turn(r.hdg, h) # + = pointing right of the runway heading
		var above := ac.pos.y - Airport.glide_y(-l.x)
		if d < 1.0: return {"text": "Behind or abeam the threshold", "ok": false}
		if absf(off) > 0.25 and signf(ang) == signf(off) and absf(ang) > 1.0: return {"text": "Flying away from the centreline", "ok": false}
		if absf(ang) > 35.0: return {"text": "Intercept angle %d°, needs 35° or less" % int(absf(ang)), "ok": false}
		if above > 90.0: return {"text": "%s ft above the glidepath" % Tape.fmt(snappedf(above * Units.FT_PER_M, 100.0)), "ok": false}
		if absf(off) <= 0.25: return {"text": "On the centreline, %.1f nm out" % d, "ok": true}
		return {"text": "Intercept %d°, %.1f nm out, below the glidepath" % [int(absf(ang)), d], "ok": true}
	func _draw() -> void:
		var r := Rect2(0, 68, size.x, size.y - 68 - 46); UiKit.box(self, r, Color("0b161f"), 5, UiKit.LINE, 1)
		var rw: Dictionary = Airport.RWY[cmd.runway]; var right := float(rw.hdg) > 180.0 # draw north up, runway at the side it lies on
		var l := Airport.rwy_local(cmd.runway, ac.pos); var dn := -l.x / Units.M_PER_NM
		var span := clampf(maxf(absf(dn) + 3.0, 10.0), 10.0, 45.0); var sc := (r.size.x - 40.0) / span
		var ty := r.position.y + r.size.y * 0.5; var tx := r.position.x + 24.0 if right else r.end.x - 24.0; var s := 1.0 if right else -1.0
		draw_line(Vector2(tx, ty), Vector2(tx + s * (r.size.x - 40.0), ty), Color(UiKit.DIM, 0.5), 1.0)
		for i in range(1, int(span) + 1):
			var h := 6.0 if i % 5 == 0 else 3.0; var x := tx + s * i * sc
			draw_line(Vector2(x, ty - h), Vector2(x, ty + h), Color(UiKit.DIM, 0.7), 1.0)
			if i % 5 == 0: UiKit.label(self, Rect2(x - 14, ty + 8, 28, 14), str(i), 12, UiKit.FAINT, UiKit.CENTER)
		draw_rect(Rect2(tx - (12.0 if right else 0.0), ty - 2.5, 12, 5), UiKit.TEXT)
		var p := Vector2(tx, ty) + Vector2((ac.pos.x - rw.thr.x), (ac.pos.z - rw.thr.z)) / Units.M_PER_NM * sc
		var a := advice(ac, cmd.runway); var col := UiKit.GOOD if a.ok else UiKit.WARN
		var q := Vector2(clampf(p.x, r.position.x + 8, r.end.x - 8), clampf(p.y, r.position.y + 8, r.end.y - 28))
		var hd := Vector2(0, -1).rotated(deg_to_rad(ac.asg_heading if ac.asg_heading >= 0.0 else ac.heading))
		var e := q
		for k in 60:
			if r.grow(-6).has_point(e + hd * 4.0) and not (absf(e.y - ty) < 2.5 and k > 1): e += hd * 4.0
			else: break
		draw_dashed_line(q, e, Color(col, 0.8), 1.5, 5.0)
		UiKit.tri(self, q, 7.0, ac.heading, UiKit.TEXT)
		UiKit.label(self, Rect2(r.position.x + 10, r.end.y - 24, r.size.x - 20, 18), a.text, 14, col)

# ================================================================== taxi route
class RouteEditor extends Control:
	signal edited
	var ac: Aircraft; var cmd: Dictionary; var via: Array = []; var custom := false
	var _chips := {}; var _entry: UiKit.Seg; var _rwy: UiKit.Seg; var _map: MiniMap; var _runways := []
	var _stands := []; var _stand: UiKit.Btn; var _auto: UiKit.Btn; var _way := 0
	func _init(a: Aircraft, c: Dictionary, desc: Dictionary) -> void:
		ac = a; cmd = c
		if c.t == "TAXI":
			for p in desc.get("params", []):
				if p.key == "runway":
					for o in p.options: _runways.append(str(o.value))
			if _runways.is_empty(): _runways = Sim.rwy_config.dep.duplicate()
			if str(c.get("runway", "")) == "": c.runway = a.assigned_runway if a.assigned_runway != "" else _runways[0]
			if not _runways.has(c.runway): _runways.push_front(c.runway)
			if str(c.get("entry", "")) == "": c.entry = Airport.entries(c.runway)[0].name
		else:
			for p in desc.get("params", []):
				if p.key == "stand": _stands = p.get("options", [])
		custom = bool(c.get("_custom", false))
		if custom: via = c.get("via", []).duplicate()
		if c.get("route", []).is_empty(): SurfaceRoute.fill(ac, cmd, via)
	func _ready() -> void:
		var y := 0.0
		if cmd.t == "TAXI":
			if _runways.size() > 1:
				_rwy = UiKit.Seg.new(_runways.map(func(r): return {"value": r, "label": r}), cmd.runway, 15, 38); add_child(_rwy); _rwy.position = Vector2(0, 0); _rwy.size = Vector2(118, 38)
				_rwy.picked.connect(func(v): cmd.runway = v; cmd.entry = Airport.entries(v)[0].name; _entries(); _refill())
			_entry = UiKit.Seg.new(); _entry.fs = 15; add_child(_entry); _entries(); y = 45.0
		elif _stands.size() > 1:
			for d in [-1, 1]:
				var b := UiKit.Btn.new("", UiKit.Btn.NORMAL, 15, Vector2(40, 34)); b.position = Vector2(0.0 if d < 0 else size.x - 40.0, 0); b.size = Vector2(40, 34); add_child(b); b.tooltip_text = "Previous free stand" if d < 0 else "Next free stand"
				b.deco = func(q): UiKit.tri(q, Vector2(20, 17), 6.0, 270.0 if d < 0 else 90.0, UiKit.TEXT)
				b.pressed.connect(_step_stand.bind(d))
			_stand = UiKit.Btn.new("", UiKit.Btn.NORMAL, 16, Vector2(size.x - 92, 34)); _stand.position = Vector2(46, 0); _stand.size = Vector2(size.x - 92, 34); _stand.bold = true; _stand.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_stand); y = 42.0
		_map = MiniMap.new(ac, cmd); _map.position = Vector2(0, y); _map.size = Vector2(size.x, size.y - y - 116.0); add_child(_map); _map.picked.connect(toggle)
		y = size.y - 108.0
		var names := SurfaceRoute.names(); var cw := (size.x - 7 * 5.0) / 8.0; var i := 0
		for n in names:
			var b := UiKit.Btn.new(n, UiKit.Btn.NORMAL, 15, Vector2(cw, 31)); b.position = Vector2((i % 8) * (cw + 5.0), y + (i / 8) * 36.0); b.size = Vector2(cw, 31); b.bold = true
			b.pressed.connect(toggle.bind(n)); add_child(b); _chips[n] = b; i += 1
		var rb := UiKit.Btn.new("Auto", UiKit.Btn.GHOST, 14, Vector2(cw, 31)); rb.position = Vector2(7 * (cw + 5.0), y + 36.0); rb.size = Vector2(cw, 31); add_child(rb)
		rb.tooltip_text = "Suggested ways. Click again for another one."; rb.pressed.connect(_suggest); _auto = rb
		_mark()
	func _entries() -> void:
		_entry.set_options(Airport.entries(cmd.runway).map(func(e): return {"value": e.name, "label": e.name, "note": "%d m" % int(e.remaining)}), cmd.entry, 38)
		_entry.position = Vector2(128.0 if _rwy else 0.0, 0); _entry.size = Vector2(size.x - _entry.position.x, 38)
		if not _entry.picked.is_connected(_pick_entry): _entry.picked.connect(_pick_entry)
	func _pick_entry(v) -> void: cmd.entry = v; _way = 0; _refill()
	func _step_stand(d: int) -> void:
		var i := -1
		for k in _stands.size():
			if str(_stands[k].value) == str(cmd.get("stand", "")): i = k
		cmd.stand = _stands[posmod(i + d, _stands.size())].value; _way = 0; _refill()
	## Goes round the simulation's suggestions; the first press after own choices returns to the best one.
	func _suggest() -> void:
		var o := SurfaceRoute.suggestions(ac, SurfaceRoute.goal_of(cmd))
		_way = 0 if custom or o.is_empty() else (_way + 1) % o.size()
		custom = false; via = []; _refill()
		if _way > 0: cmd.route = o[_way].value; cmd.via = SurfaceRoute.say_names(o[_way].value); _mark(); edited.emit()
	func toggle(n: String) -> void:
		if not custom: custom = true; via = [n]; _way = 0
		elif via.has(n): via.erase(n)
		else: via.append(n)
		if via.is_empty(): custom = false
		_refill()
	func _refill() -> void:
		cmd._custom = custom
		SurfaceRoute.fill(ac, cmd, via if custom else [])
		_mark(); edited.emit()
	## Called when the surface display changed the command.
	func reload() -> void:
		custom = bool(cmd.get("_custom", false)); via = cmd.get("via", []).duplicate() if custom else []
		if _entry: _entries()
		if _rwy: _rwy.value = cmd.runway
		_mark()
	func _mark() -> void:
		var used: Array = cmd.get("via", [])
		for n in _chips: _chips[n].on = used.has(n)
		if _auto: _auto.on = not custom; _auto.kind = UiKit.Btn.GHOST if custom else UiKit.Btn.NORMAL
		if _stand:
			var note := ""
			for o in _stands: if str(o.value) == str(cmd.get("stand", "")): note = str(o.get("note", ""))
			_stand.text = "Stand %s%s" % [cmd.get("stand", ""), ", " + note.to_lower() if note != "" else ""]
		_map.queue_redraw(); queue_redraw()
	func _draw() -> void:
		var r := Rect2(0, size.y - 34, size.x, 30); var x := 0.0
		var v: Array = cmd.get("via", [])
		UiKit.label(self, Rect2(0, r.position.y, 34, 30), "via", 14, UiKit.DIM); x = 30.0
		for i in v.size():
			var w := maxf(24.0, UiKit.width(v[i], 16, true) + 12.0)
			UiKit.box(self, Rect2(x, r.position.y + 2, w, 26), Color("123243"), 4, Color(UiKit.ACCENT, 0.6), 1); UiKit.label(self, Rect2(x, r.position.y + 2, w, 26), v[i], 16, UiKit.TEXT, UiKit.CENTER, true)
			x += w
			if i < v.size() - 1: UiKit.tri(self, Vector2(x + 8, r.position.y + 15), 4.0, 90.0, UiKit.FAINT); x += 16.0
			if x > size.x - 130.0: break
		UiKit.label(self, Rect2(x + 10, r.position.y, size.x - x - 10, 30), SurfaceRoute.describe(cmd.get("route", [])), 13, UiKit.DIM, UiKit.RIGHT)

class MiniMap extends Control:
	signal picked(name: String)
	var ac: Aircraft; var cmd: Dictionary; var _hover := ""
	var _o := Vector2.ZERO; var _s := 0.1
	func _init(a: Aircraft, c: Dictionary) -> void: ac = a; cmd = c; clip_contents = true; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _fit() -> void:
		var bb := Rect2(ac.pos.x, ac.pos.z, 0, 0)
		for n in cmd.get("route", []): var p: Vector3 = Airport.nodes[n].p; bb = bb.expand(Vector2(p.x, p.z))
		bb = bb.grow(160.0)
		_s = minf(size.x / bb.size.x, size.y / bb.size.y); _o = size * 0.5 - bb.get_center() * _s
	func m(p: Vector3) -> Vector2: return Vector2(p.x, p.z) * _s + _o
	func _process(_d: float) -> void: queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion: _hover = _at(e.position)
		elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			var n := _at(e.position)
			if n != "": UiKit.click(); picked.emit(n)
			accept_event()
	func _notification(w: int) -> void:
		if w == NOTIFICATION_MOUSE_EXIT: _hover = ""
	func _at(px: Vector2) -> String:
		var q := (px - _o) / _s; var n: String = SurfaceRoute.taxiway_at(Vector3(q.x, 0, q.y), 14.0 / _s).name
		return n if SurfaceRoute.names().has(n) else ""
	func _draw() -> void:
		_fit()
		UiKit.box(self, Rect2(Vector2.ZERO, size), Color("0b161f"), 5, UiKit.LINE, 1)
		for k in Airport.PAIRS:
			var q: Dictionary = Airport.PAIRS[k]; draw_line(m(Vector3(q.x0, 0, q.z)), m(Vector3(q.x1, 0, q.z)), Color("3b4a55"), maxf(4.0, 45.0 * _s))
		var seen := {}; var via: Array = cmd.get("via", [])
		for k in Airport.edges:
			var e: Dictionary = Airport.edges[k]
			if e.a > e.b or e.kind == "runway": continue
			var hot: bool = e.name != "" and e.name == _hover
			draw_line(m(Airport.nodes[e.a].p), m(Airport.nodes[e.b].p), Color("4a6a7d") if hot else Color("243441"), maxf(2.0, 23.0 * _s) if e.name != "" else 1.5)
			if e.name != "" and e.kind == "taxi": seen[e.name] = seen.get(e.name, []) + [(Airport.nodes[e.a].p + Airport.nodes[e.b].p) * 0.5]
		var r: Array = cmd.get("route", [])
		if r.size() > 1:
			var pts := PackedVector2Array()
			for p in Airport.smooth_path(Airport.node_points(r), 45.0): pts.append(m(p))
			draw_polyline(pts, UiKit.ACCENT, 3.0, true)
			for i in range(1, r.size()):
				var e: Dictionary = Airport.edges[r[i - 1] + ">" + r[i]]
				if e.kind == "cross" and Airport.nodes[r[i]].kind == "runway": var c := m(Airport.nodes[r[i]].p); draw_circle(c, 5.0, UiKit.WARN, true, -1.0, true)
			var n := pts.size(); UiKit.tri(self, pts[n - 1], 7.0, rad_to_deg((pts[n - 1] - pts[maxi(0, n - 3)]).angle()) + 90.0, UiKit.ACCENT)
		# letters near the middle of what is visible
		var vis := Rect2(Vector2(10, 10), size - Vector2(20, 20)); var placed := []
		for nme in seen:
			var best := Vector2.INF
			for p in seen[nme]:
				var c := m(p)
				if vis.has_point(c) and (best == Vector2.INF or c.distance_to(size * 0.5) < best.distance_to(size * 0.5)): best = c
			if best == Vector2.INF or placed.any(func(q): return q.distance_to(best) < 17.0): continue
			placed.append(best); var on: bool = via.has(nme) or nme == _hover
			UiKit.box(self, Rect2(best - Vector2(9, 9), Vector2(18, 18)), Color("f2c94c") if on else Color("1a2833"), 3, Color.TRANSPARENT, 0)
			UiKit.label(self, Rect2(best - Vector2(9, 9), Vector2(18, 18)), nme, 13, Color("101010") if on else UiKit.DIM, UiKit.CENTER, true)
		UiKit.tri(self, m(ac.pos), 8.0, ac.heading, UiKit.ac_color(ac))

# ================================================================== generic lists and forms
class ChoiceList extends ScrollContainer:
	signal edited
	func _init(cmd: Dictionary, p: Dictionary, w: float) -> void:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var opts: Array = p.get("options", []); var g := GridContainer.new(); g.columns = 1 if opts.size() <= 5 else 2
		g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 7); add_child(g)
		if opts.is_empty():
			var l := Label.new(); l.text = "Nothing to choose from right now."; l.add_theme_color_override("font_color", UiKit.DIM); g.add_child(l)
		if not cmd.has(p.key) or (cmd[p.key] is String and cmd[p.key] == "") or not opts.any(func(o): return str(o.value) == str(cmd[p.key])):
			if not opts.is_empty(): cmd[p.key] = opts[0].value
		var bs := []
		for o in opts:
			var b := UiKit.Btn.new(str(o.label), UiKit.Btn.NORMAL, 16, Vector2((w - 10.0 - 8.0 * (g.columns - 1)) / g.columns, 46)); b.note = str(o.get("note", "")); b.on = str(o.value) == str(cmd[p.key]); g.add_child(b); bs.append(b)
			b.pressed.connect(func():
				cmd[p.key] = o.value
				for q in bs: q.on = q == b
				edited.emit())

## Several small parameters under each other: IFR clearance, and anything else without its own control.
class Form extends ScrollContainer:
	signal edited
	var cmd: Dictionary
	func _init(ac: Aircraft, c: Dictionary, params: Array, w: float) -> void:
		cmd = c; horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 4); v.custom_minimum_size.x = w - 10.0; add_child(v)
		if c.t == "CLEARANCE":
			var f := UiKit.wrap("Filed: %s, %s, FL%d%s" % [ac.type, ac.destination, ac.cruise_fl, ", exit " + ac.fix if ac.fix != "" else ""], w - 14.0, 14)
			for s in f: _cap(v, s, UiKit.TEXT)
		var pair: HBoxContainer = null
		for p in params:
			var home: Control = v
			if c.t == "CLEARANCE" and p.key in ["cruise", "squawk"]: # side by side, so the whole form is in view
				if pair == null: pair = HBoxContainer.new(); pair.add_theme_constant_override("separation", 14); v.add_child(pair)
				home = VBoxContainer.new(); home.add_theme_constant_override("separation", 4); pair.add_child(home)
			_field(home, p, w)
	func _field(v: Control, p: Dictionary, w: float) -> void:
			var c := cmd
			_cap(v, str(p.label), UiKit.DIM)
			var k: String = p.key; var opts: Array = p.get("options", [])
			if not c.has(k): c[k] = p.get("value", opts[0].value if not opts.is_empty() else "")
			if k == "squawk": v.add_child(_squawk(k, opts))
			elif k == "cruise": v.add_child(_levels(k, opts))
			elif opts.size() in range(1, 6):
				var s := UiKit.Seg.new(opts, c[k], 14, 38 if opts.any(func(o): return str(o.get("note", "")) != "") else 34); v.add_child(s); s.picked.connect(func(x): c[k] = x; edited.emit())
			elif opts.size() >= 5:
				var g := GridContainer.new(); g.columns = 4; g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6); v.add_child(g); var bs := []
				for o in opts:
					var b := UiKit.Btn.new(str(o.label), UiKit.Btn.NORMAL, 14, Vector2((w - 28.0) / 4.0, 34)); b.on = str(o.value) == str(c[k]); g.add_child(b); bs.append(b)
					b.pressed.connect(func():
						c[k] = o.value
						for q in bs: q.on = q == b
						edited.emit())
			else: v.add_child(_stepper(k, 1000 if float(c[k]) >= 1000.0 else 10))
	func _cap(v: Node, s: String, col: Color) -> void:
		var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", 13 if col == UiKit.DIM else 14); l.add_theme_color_override("font_color", col); v.add_child(l)
	func _stepper(k: String, st: int) -> Control:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6)
		var val := UiKit.Btn.new("", UiKit.Btn.NORMAL, 16, Vector2(120, 34)); val.bold = true; val.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var show := func(): val.text = ("FL%d" % int(cmd[k])) if k == "cruise" else str(int(cmd[k]))
		show.call()
		for d in [-st, st]:
			var b := UiKit.Btn.new(("+%d" if d > 0 else "%d") % d, UiKit.Btn.NORMAL, 15, Vector2(70, 34))
			b.pressed.connect(func(): cmd[k] = maxi(st, int(cmd[k]) + d); show.call(); edited.emit())
			if d > 0: h.add_child(val)
			h.add_child(b)
		return h
	## Cruise level: one step at a time through what is on offer, with the note (filed, odd, even) beside it.
	func _levels(k: String, opts: Array) -> Control:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 5)
		var val := UiKit.Btn.new("", UiKit.Btn.NORMAL, 16, Vector2(82, 38)); val.bold = true; val.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var show := func():
			val.text = "FL%d" % int(cmd[k]) if int(cmd[k]) >= 180 else "%d,000" % (int(cmd[k]) / 10); val.note = ""
			for o in opts: if int(o.value) == int(cmd[k]): val.note = str(o.get("note", ""))
		show.call()
		for d in [-10, 10]:
			var b := UiKit.Btn.new("+" if d > 0 else "-", UiKit.Btn.NORMAL, 18, Vector2(38, 38)); b.tooltip_text = "Higher" if d > 0 else "Lower"
			b.pressed.connect(func():
				var n: int = int(cmd[k]) + d
				if not opts.is_empty() and not opts.any(func(o): return int(o.value) == n): return
				cmd[k] = clampi(n, 30, 430); show.call(); edited.emit())
			if d > 0: h.add_child(val)
			h.add_child(b)
		return h
	func _squawk(k: String, opts: Array) -> Control:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 6); cmd[k] = str(cmd[k]).pad_zeros(4).substr(0, 4)
		for i in 4:
			var b := UiKit.Btn.new(cmd[k][i], UiKit.Btn.NORMAL, 20, Vector2(36, 38)); b.bold = true; b.set_meta("digit", i); b.tooltip_text = "Click to count up, wheel for either way"
			var turn := func(d: int): var s := str(cmd[k]); s[i] = str(posmod(int(s[i]) + d, 8)); cmd[k] = s; b.text = s[i]; edited.emit()
			b.pressed.connect(func(): turn.call(1))
			b.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: turn.call(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1); b.accept_event())
			h.add_child(b)
		if opts.size() < 2: return h
		var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 4); col.add_child(h) # another code is on offer, for example when the strip's is taken
		var nb := UiKit.Btn.new("%s %s" % [opts[1].get("note", "Use"), opts[1].value], UiKit.Btn.NORMAL, 14, Vector2(0, 30)); col.add_child(nb)
		nb.pressed.connect(func():
			cmd[k] = str(opts[1].value); edited.emit()
			for q in h.get_children(): q.text = str(cmd[k])[q.get_meta("digit")])
		return col
