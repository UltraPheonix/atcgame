extends BossPanel
## Systems of the tower and the airport. "All": where the electricity comes from and what hangs on it, then what needs a look. The other pages: one group each, complete.
## Below: the chosen one, how it went in the last ten minutes, what goes down with it, and what one can switch from here.

const DETAIL := 184.0
const PAGES := [["all", "Now"], ["power", "Power"], ["building", "Building"], ["runways", "Runways"], ["ramp", "Ramp"]]
const FIRST := ["cooling_unit", "computers", "network", "radar_computers", "runway_lights", "approach_lights", "ils_27R", "ils_27L", "radar_head", "radio_main", "fuel_farm", "bridges", "baggage", "drains", "fire_station", "lifts"]

func paint() -> void:
	if asleep("Systems", "Sit down, and the machines report."): return
	var bad: Array = b.systems.list().filter(func(r: Dictionary) -> bool: return r.state == "bad"); var watch: Array = b.systems.list().filter(func(r: Dictionary) -> bool: return r.state == "watch"); var far: String = b.w.remote_ok()
	if far != "": top("Systems", far, UiKit.WAIT)
	elif not bad.is_empty(): top("Systems", "%d %s, %d to watch" % [bad.size(), "is down" if bad.size() == 1 else "are down", watch.size()], UiKit.WAIT)
	else: top("Systems", "%d to watch, the rest is good" % watch.size() if not watch.is_empty() else "All good")
	tabs(6, TOP, PAGES, hand.systems_page, func(v: String) -> void: hand.systems_page = v; hand.chosen.emit("systems")); UiKit.hline(self, 0, size.x, TOP + 42)
	var y := TOP + 43.0; var l: Array = []; var bottom := size.y - DETAIL; var on: Dictionary = hand.row()
	if hand.systems_page == "all":
		y = _power(TOP + 52.0); var ids: Array = (bad + watch).map(func(r: Dictionary) -> String: return r.id)
		for i in FIRST: if not ids.has(i): ids.append(i)
		if not on.is_empty() and not ids.slice(0, 12).has(on.id): ids.erase(on.id); ids.insert(11, on.id)
		l = ids.slice(0, 12)
	else: l = hand.systems()
	var n := ceili(l.size() / 2.0); var h := minf(46.0, (bottom - y) / maxi(1, n)); var w := size.x * 0.5
	for k in l.size(): _line(_row_of(l[k]), Rect2(int(k / float(n)) * w, y + (k % n) * h, w, h), on.get("id", ""))
	UiKit.vline(self, w, y, y + n * h); _detail(on, bottom)
func _row_of(id: String) -> Dictionary:
	for r: Dictionary in b.systems.list(): if r.id == id: return r
	return {}
## Only a whole statement: half of one says something else than what is so
func _short(t: String, w: float) -> String:
	if UiKit.width(t, 21) <= w: return t
	for x: String in [". ", ", "]:
		var h := t.get_slice(x, 0); if UiKit.width(h, 21) <= w: return h
	return ""
func _line(r: Dictionary, q: Rect2, on: String) -> void:
	if r.is_empty(): return
	if touch(q, func() -> void: hand.take("system", r.id)) or r.id == on: draw_rect(q, UiKit.UP2 if r.id == on else UiKit.UP)
	UiKit.hline(self, q.position.x, q.end.x, q.end.y); draw_rect(Rect2(q.position.x + 14, q.get_center().y - 6, 12, 12), good_col(r.state))
	var i: Dictionary = b.incidents.get_one(r.incident); var w := q.size.x - 40.0; var nm := minf(UiKit.width(r.name, 23, true) + 16.0, w * 0.62); if not i.is_empty(): square(Vector2(q.end.x - 22, q.get_center().y), i, 26); w -= 36.0
	fit(q.position.x + 38, q.position.y, nm, q.size.y, r.name, 23, UiKit.ON if r.state != "off" else UiKit.DIM, true); fit(q.position.x + 38 + nm, q.position.y, w - nm - 6, q.size.y, _short(r.text, w - nm - 10), 21, {"bad": UiKit.WAIT, "watch": UiKit.ARR}.get(r.state, UiKit.DIM))
	if r.id == on: draw_rect(q.grow(-1.5), UiKit.ON, false, 3.0)

# ------------------------------------------------------------------ where the electricity comes from
func _box(r: Rect2, id: String, name_: String, fact: String, col: Color, k := 1.0) -> void:
	var on: bool = id == hand.system; var hot := touch(r, func() -> void: hand.take("system", id)); draw_rect(r, UiKit.UP2 if on or hot else UiKit.UP); draw_rect(r.grow(-1), UiKit.ON if on else col, false, 3.0 if on else 1.5)
	fit(r.position.x + 9, r.position.y + 3 * k, r.size.x - 14, 28 * k, name_, int(22 * k), UiKit.ON, true); fit(r.position.x + 9, r.position.y + 28 * k, r.size.x - 14, 24 * k, fact, int(20 * k), col if col in [UiKit.WAIT, UiKit.ARR, UiKit.BAD] else UiKit.DIM)
func _power(y: float) -> float:
	var d := b.w.bld; if d == null: return y
	var pw: Object = b.w.works.power if b.w.works != null else null; var src: String = d.source(); var w := (size.x - 24.0) / 5.0; var line_: String = pw.now if pw != null else "A"
	var cx := []; for k in 5: cx.append(12.0 + (k + 0.5) * w)
	for k in 2:
		var ln: String = ["A", "B"][k]; var ok: bool = d.mains and (pw == null or pw.line_ok[ln]); var used: bool = ok and line_ == ln and src == "mains"; _box(Rect2(cx[k] - w * 0.5 + 4, y, w - 8, 56), "lines" if k == 1 else "mains", "City line %s" % ln, "carries the tower" if used else ("ready" if ok else "dead"), UiKit.GO if used else (UiKit.M_PARKED if ok else UiKit.WAIT))
	var gens := [["gen1", "Generator 1", d.gen, "gen", d.fuel], ["gen2", "Generator 2", d.gen2, "gen2", d.fuel2]]
	for k in 2:
		var q: Array = gens[k]; var run: bool = src == q[3]; var state := "runs, %d l" % int(q[4]) if run else ("does not start" if q[2] == Building.Gen.FAILED else ("starts" if q[2] in [Building.Gen.CRANK, Building.Gen.WARM] else ("ready, %d l" % int(q[4]) if (d.gen_mode if k == 0 else d.gen2_mode) != "OFF" else "key is on Off")))
		_box(Rect2(cx[2 + k] - w * 0.5 + 4, y, w - 8, 56), q[0], q[1], state, UiKit.ARR if run else (UiKit.WAIT if q[2] == Building.Gen.FAILED else UiKit.M_PARKED))
	var bat: bool = d.on_battery(); _box(Rect2(cx[4] - w * 0.5 + 4, y, w - 8, 56), "batteries", "Batteries", "%d %%, %d min" % [int(d.ups_share() * 100.0), int(d.ups_minutes())], UiKit.WAIT if bat else good_col(_row_of("batteries").get("state", "good")))
	# the boards: three bars, and the switches between sources and bars
	var by := y + 92.0; var bars := [["board_main", "Main", 12.0, cx[1] + w * 0.42, "MAIN"], ["board_ess", "Essential", cx[1] + w * 0.5, cx[3] + w * 0.42, "ESS"], ["board_ups", "Safe", cx[3] + w * 0.5, size.x - 12.0, "UPS"]]; var lit := UiKit.TEXT
	var feed := [[cx[0], line_ == "A" and src == "mains"], [cx[1], line_ == "B" and src == "mains"], [cx[2], src == "gen"], [cx[3], src == "gen2"], [cx[4], bat]]
	for f: Array in feed: _switch(f[0], y + 56, by, f[1])
	for q: Array in bars: var alive: bool = d.board[q[4]]; draw_rect(Rect2(q[2], by - 2.5, q[3] - q[2], 5), lit if alive else UiKit.BAD); touch(Rect2(q[2], by - 12, q[3] - q[2], 24), func() -> void: hand.take("system", q[0]))
	# what hangs on them
	var use := [["lifts", "Lift", "MAIN"], ["bridges", "Bridges", ""], ["runway_lights", "Lights", "ESS"], ["cooling_unit", "Cooling", "ESS"], ["radio_main", "Radios", "ESS"], ["computers", "Servers", "UPS"], ["radar_computers", "Radar", "UPS"], ["desks", "Desks", "UPS"]]; var uw := (size.x - 24.0) / use.size(); var uy := by + 22.0
	for k in use.size():
		var r: Dictionary = _row_of(use[k][0]); var x := 12.0 + (k + 0.5) * uw; UiKit.vline(self, x, by, uy, UiKit.M_PARKED if r.get("state", "") != "bad" else UiKit.WAIT); var word: String = {"good": "good", "watch": "watch it", "bad": "down", "off": "off"}[r.get("state", "good")]
		if use[k][0] == "cooling_unit": word = "%d °C" % int(d.rack_temp)
		_box(Rect2(x - uw * 0.5 + 3, uy, uw - 6, 56), use[k][0], use[k][1], word, good_col(r.state) if r.state != "good" else UiKit.M_PARKED)
	return uy + 66.0
func _switch(x: float, y0: float, y1: float, on: bool) -> void:
	var m := (y0 + y1) * 0.5; var c := UiKit.TEXT if on else UiKit.FAINT; UiKit.vline(self, x, y0, m - 8, c); UiKit.vline(self, x, m + 8, y1, c); draw_rect(Rect2(x - 3, m - 10, 6, 6), c); draw_rect(Rect2(x - 3, m + 4, 6, 6), c)
	draw_line(Vector2(x, m + 7), Vector2(x, m - 7) if on else Vector2(x - 11, m - 6), c, 2.5, true)

# ------------------------------------------------------------------ the chosen one
func _detail(r: Dictionary, y: float) -> void:
	draw_rect(Rect2(0, y, size.x, DETAIL), UiKit.UP); UiKit.hline(self, 0, size.x, y)
	if r.is_empty(): return
	var far: String = b.systems.remote_block(r.id); put(18, y + 4, 330, 38, r.name, 28, UiKit.ON, true); var nx := 18.0 + minf(330.0, UiKit.width(r.name, 28, true)) + 16.0; fit(nx, y + 4, size.x - nx - 210, 38, r.text, 25, {"bad": UiKit.WAIT, "watch": UiKit.ARR}.get(r.state, UiKit.TEXT))
	# the last ten minutes
	var h: Array = r.history; if h.size() > 2:
		var q := Rect2(size.x - 192, y + 10, 176, 28); var pts := PackedVector2Array(); for k in h.size(): pts.append(Vector2(q.position.x + q.size.x * k / (h.size() - 1.0), q.end.y - q.size.y * clampf(h[k], 0.0, 1.0)))
		UiKit.hline(self, q.position.x, q.end.x, q.end.y + 3, UiKit.LINE2); draw_polyline(pts, good_col(r.state), 2.5, true)
	var ch: Array = b.systems.chain(r.id); var t := "Nothing else hangs on it."
	if not ch.is_empty(): t = ("With it goes: " if r.state in ["bad", "watch"] else "It carries: ") + ", ".join(PackedStringArray(ch.slice(0, 3).map(func(c: Dictionary) -> String: return BossBrain.low(c.name) + (" " + c.after if r.state in ["bad", "watch"] else ""))))
	var m: Dictionary = b.upkeep.machine(r.id)
	if r.id in ["gen1", "chillers"] or not m.is_empty() and m.state in ["due", "failing", "broken"]: t = {"due": "Its service is due.", "failing": "It will fail soon if nobody looks after it.", "broken": "Only patched. It needs a real repair."}.get(m.state, t) if m.state in ["due", "failing", "broken"] else t
	fit(18, y + 40, size.x - 36, 34, t, 24, UiKit.DIM)
	if far != "": put(18, y + 74, size.x - 36, 38, far, 25, UiKit.WAIT); return
	# what one can switch from here
	var can := []; for k: String in ["start", "stop", "reset", "auto"]: if hand.way_words(k) != "": can.append(k)
	if can.is_empty(): put(18, y + 92, size.x - 36, 38, _no_key(r), 24, UiKit.DIM); return
	var w := minf(230.0, (size.x - 36.0 - 8.0 * can.size()) / can.size())
	for n in can.size(): var k: String = can[n]; button(Rect2(18 + n * (w + 8.0), y + 104, w, 64), {"start": "Start", "stop": "Stop", "reset": "Reset", "auto": "Automatic"}[k], hand._switch.bind(k), {"sub": hand.way_words(k), "key": k + r.id})
## Why no key helps, and who does
func _no_key(r: Dictionary) -> String:
	var i: Dictionary = b.incidents.get_one(r.incident); if r.state == "bad" and i.is_empty(): return "Nothing to switch here. Somebody has to go there."
	if i.is_empty(): return "There is nothing to switch from here. It is only watched."
	return "Nothing to switch here%s." % [", and nobody is on it" if i.owner == "" else ", %s is on it" % BossBrain.low(name_of(i.owner)) if not b.staff.p.has(i.owner) else ", %s is on it" % name_of(i.owner)]
