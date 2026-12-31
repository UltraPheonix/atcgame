extends BossPanel
## Systems of the tower and the airport. "All": where the electricity comes from and what hangs on it, then what needs a look. The other pages: one group each, complete.
## Below: the chosen one, how it went in the last ten minutes, what goes down with it, and what one can switch from here.

const DETAIL := 196.0
const PAGES := [["all", "Now"], ["power", "Power"], ["computers", "Computers"], ["building", "Building"], ["runways", "Runways"], ["ramp", "Ramp"]]
const FIRST := ["cooling_unit", "computers", "network", "radar_computers", "runway_lights", "approach_lights", "ils_27R", "ils_27L", "radar_head", "radio_main", "fuel_farm", "bridges", "baggage", "drains", "fire_station", "lifts"]

func paint() -> void:
	if asleep("Systems", "Sit down, and the machines report."): return
	var bad: Array = b.systems.list().filter(func(r: Dictionary) -> bool: return r.state == "bad"); var watch: Array = b.systems.list().filter(func(r: Dictionary) -> bool: return r.state == "watch"); var far: String = b.w.remote_ok()
	if far != "": top("Systems", far, UiKit.WAIT)
	elif not bad.is_empty(): top("Systems", "%d %s, %d to watch" % [bad.size(), "is down" if bad.size() == 1 else "are down", watch.size()], UiKit.WAIT)
	else: top("Systems", "%d to watch, the rest is good" % watch.size() if not watch.is_empty() else "All good")
	tabs(6, TOP, PAGES, hand.systems_page, func(v: String) -> void: hand.systems_page = v; hand.chosen.emit("systems")); UiKit.hline(self, 0, size.x, TOP + 42)
	var y := TOP + 43.0; var l: Array = []; var bottom := size.y - DETAIL; var on: Dictionary = hand.row(); var now: bool = hand.systems_page == "all"; var must := 0
	if now:
		y = _power(TOP + 52.0); l = (bad + watch).map(func(r: Dictionary) -> String: return r.id); must = l.size()
		if not on.is_empty() and not l.has(on.id): l.append(on.id); must += 1
		for i in FIRST: if not l.has(i): l.append(i)
	else: l = hand.systems()
	_columns(l, y, bottom, now, must, on.get("id", "")); _detail(on, bottom)
## Two columns, every row as high as its words need. On the page Now those that are well go first when there is no room, and what does not fit is told
func _columns(l: Array, y: float, bottom: float, now: bool, must: int, on: String) -> void:
	var w := size.x * 0.5; var room := bottom - y; var rows := l.map(_row_of).filter(func(r: Dictionary) -> bool: return not r.is_empty()); var hs := rows.map(func(r: Dictionary) -> float: return _high(r, w))
	var sum := func(o: Array) -> float: return o.reduce(func(p: float, k: int) -> float: return p + hs[k], 0.0)
	var cols := [[], []]; var c := 0; var a := 0.0; var half: float = sum.call(range(rows.size())) * 0.5; var left := 0
	for k in rows.size():
		if c == 0 and a > 0.0 and (a + hs[k] > room + 0.5 or not now and a + hs[k] * 0.5 > half): c = 1; a = 0.0
		if c == 1 and a + hs[k] > room + 0.5: left = maxi(0, (must if now else rows.size()) - k); break
		cols[c].append(k); a += hs[k]
	while left > 0 and sum.call(cols[1]) + HIGH > room: cols[1].pop_back(); left += 1
	if left > 0 and not now: _lose("%d machines of this page" % rows.size(), "%d" % (rows.size() - left))
	for q in 2:
		var more := clampf((room - sum.call(cols[q]) - (HIGH if q == 1 and left > 0 else 0.0)) / maxf(1.0, cols[q].size()), 0.0, 8.0); var yy := y
		for k: int in cols[q]: _line(rows[k], Rect2(q * w, yy, w, hs[k] + more), on); yy += hs[k] + more
		if q == 1 and left > 0: put(w + 38, yy, w - 50, HIGH, "and %d more, on the other pages" % left if now else "and %d more" % left, 21, UiKit.WAIT)
	UiKit.vline(self, w, y, bottom)
const HIGH := 40.0
func _wide(r: Dictionary, w: float) -> float: return w - 40.0 - (36.0 if r.incident != 0 else 0.0)
static func _says(r: Dictionary) -> String: return "Closed: " + BossBrain.low(str(r.text).substr(8)) if str(r.text).begins_with("Closed: ") else str(r.text)
func _beside(r: Dictionary, w: float) -> bool: return UiKit.width(r.name, 23, true) + 14.0 + UiKit.width(_says(r), 21) <= _wide(r, w) - 6.0
func _high(r: Dictionary, w: float) -> float:
	if _beside(r, w): return HIGH
	var l := lay(_says(r), _wide(r, w) - 6.0, 200.0, 20); return 28.0 + (l[0] * l[1].size() if not l.is_empty() else 20) * LINE_H + 3.0
func _row_of(id: String) -> Dictionary:
	for r: Dictionary in b.systems.list(): if r.id == id: return r
	return {}
func _line(r: Dictionary, q: Rect2, on: String) -> void:
	if r.is_empty(): return
	if touch(q, func() -> void: hand.take("system", r.id)) or r.id == on: draw_rect(q, UiKit.UP2 if r.id == on else UiKit.UP)
	UiKit.hline(self, q.position.x, q.end.x, q.end.y); draw_rect(Rect2(q.position.x + 14, q.get_center().y - 6, 12, 12), good_col(r.state))
	var i: Dictionary = b.incidents.get_one(r.incident); var x := q.position.x + 38.0; var w := _wide(r, q.size.x); var col: Color = {"bad": UiKit.WAIT, "watch": UiKit.ARR}.get(r.state, UiKit.DIM); var hue := UiKit.ON if r.state != "off" else UiKit.DIM
	if not i.is_empty(): mark(Vector2(q.end.x - 22, q.get_center().y), i, 26)
	if _beside(r, q.size.x): var nm := UiKit.width(r.name, 23, true) + 14.0; put(x, q.position.y, nm, q.size.y, r.name, 23, hue, true); put(x + nm, q.position.y, w - nm, q.size.y, _says(r), 21, col)
	else: var h := _high(r, q.size.x); var y := q.get_center().y - h * 0.5 + 1.0; fit(x, y, w, 28, r.name, 23, hue, true); fit(x, y + 27, w - 6.0, h - 29.0, _says(r), 20, col)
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
		var ln: String = ["A", "B"][k]; var ok: bool = d.mains and (pw == null or pw.line_ok[ln]); var used: bool = ok and line_ == ln and src == "mains"; _box(Rect2(cx[k] - w * 0.5 + 4, y, w - 8, 56), "lines" if k == 1 else "mains", "City line %s" % ln, "in use" if used else ("ready" if ok else "dead"), UiKit.GO if used else (UiKit.M_PARKED if ok else UiKit.WAIT))
	var gens := [["gen1", "Generator 1", d.gen, "gen", d.fuel], ["gen2", "Generator 2", d.gen2, "gen2", d.fuel2]]
	for k in 2:
		var q: Array = gens[k]; var run: bool = src == q[3]; var state := "runs, %d l" % int(q[4]) if run else ("does not start" if q[2] == Building.Gen.FAILED else ("starts" if q[2] in [Building.Gen.CRANK, Building.Gen.WARM] else ("ready, %d l" % int(q[4]) if (d.gen_mode if k == 0 else d.gen2_mode) != "OFF" else "key is on Off")))
		_box(Rect2(cx[2 + k] - w * 0.5 + 4, y, w - 8, 56), q[0], q[1], state, UiKit.ARR if run else (UiKit.WAIT if q[2] == Building.Gen.FAILED else UiKit.M_PARKED))
	var bat: bool = d.on_battery(); var bs: String = _row_of("batteries").get("state", "good"); var weak: int = pw.strings.filter(func(s: Dictionary) -> bool: return not s.on or s.health < 0.6).size() if pw != null else 0      # a colour, and the word that goes with it
	_box(Rect2(cx[4] - w * 0.5 + 4, y, w - 8, 56), "batteries", "Batteries", "%d min left" % int(d.ups_minutes()) if bat else ("%d of %d work" % [pw.strings.size() - weak, pw.strings.size()] if weak > 0 else "full, %d min" % int(d.ups_minutes()) if d.ups_share() > 0.97 else "%d%%, %d min" % [int(d.ups_share() * 100.0), int(d.ups_minutes())]), UiKit.WAIT if bat else (good_col(bs) if bs != "good" else UiKit.M_PARKED))
	# the boards: three bars, and the switches between sources and bars
	var by := y + 92.0; var bars := [["board_main", "Main", 12.0, cx[1] + w * 0.42, "MAIN"], ["board_ess", "Essential", cx[1] + w * 0.5, cx[3] + w * 0.42, "ESS"], ["board_ups", "Safe", cx[3] + w * 0.5, size.x - 12.0, "UPS"]]; var lit := UiKit.TEXT
	var feed := [[cx[0], line_ == "A" and src == "mains"], [cx[1], line_ == "B" and src == "mains"], [cx[2], src == "gen"], [cx[3], src == "gen2"], [cx[4], bat]]
	for f: Array in feed: _switch(f[0], y + 56, by, f[1])
	for q: Array in bars: var alive: bool = d.board[q[4]]; draw_rect(Rect2(q[2], by - 2.5, q[3] - q[2], 5), lit if alive else UiKit.BAD); touch(Rect2(q[2], by - 12, q[3] - q[2], 24), func() -> void: hand.take("system", q[0]))
	# what hangs on them
	var use := [["lifts", "Lift", "MAIN"], ["bridges", "Bridges", ""], ["runway_lights", "Lights", "ESS"], ["cooling_unit", "Cooling", "ESS"], ["radio_main", "Radios", "ESS"], ["computers", "Servers", "UPS"], ["radar_computers", "Radar", "UPS"], ["desks", "Desks", "UPS"]]; var uw := (size.x - 24.0) / use.size(); var uy := by + 22.0
	for k in use.size():
		var r: Dictionary = _row_of(use[k][0]); var x := 12.0 + (k + 0.5) * uw; UiKit.vline(self, x, by, uy, UiKit.M_PARKED if r.get("state", "") != "bad" else UiKit.WAIT); var word: String = {"good": "good", "watch": "watch it", "bad": "down", "off": "off"}[r.get("state", "good")]
		if use[k][0] == "runway_lights" and word == "down": word = "dark"
		if use[k][0] == "cooling_unit": word = "%d °C" % int(d.rack_temp)
		if use[k][0] == "computers" and b.systems.racks() < 3: word = "%d of 3 run" % b.systems.racks()
		_box(Rect2(x - uw * 0.5 + 3, uy, uw - 6, 56), use[k][0], use[k][1], word, good_col(r.state) if r.state != "good" else UiKit.M_PARKED)
	return uy + 66.0
func _switch(x: float, y0: float, y1: float, on: bool) -> void:
	var m := (y0 + y1) * 0.5; var c := UiKit.TEXT if on else UiKit.FAINT; UiKit.vline(self, x, y0, m - 8, c); UiKit.vline(self, x, m + 8, y1, c); draw_rect(Rect2(x - 3, m - 10, 6, 6), c); draw_rect(Rect2(x - 3, m + 4, 6, 6), c)
	draw_line(Vector2(x, m + 7), Vector2(x, m - 7) if on else Vector2(x - 11, m - 6), c, 2.5, true)

# ------------------------------------------------------------------ the chosen one
func _detail(r: Dictionary, y: float) -> void:
	draw_rect(Rect2(0, y, size.x, DETAIL), UiKit.UP); UiKit.hline(self, 0, size.x, y)
	if r.is_empty(): return
	var far: String = b.systems.remote_block(r.id); put(18, y + 4, 560, 36, r.name, 27, UiKit.ON, true); fit(18, y + 38, size.x - 36, 32, _says(r), 23, {"bad": UiKit.WAIT, "watch": UiKit.ARR}.get(r.state, UiKit.TEXT))
	var way: String = {"worse": "getting worse", "better": "getting better"}.get(r.trend, ""); if way != "": put(size.x - 196, y + 6, 180, 32, way, 21, UiKit.DIM, false, UiKit.RIGHT)
	# what hangs on it, and how it was looked after: facts, no advice
	var t: String = b.systems.without(r.id)
	var m: Dictionary = b.upkeep.machine(r.id); t += {"due": " Its service is due.", "failing": " Its service is long overdue.", "broken": " It was only patched last time."}.get(m.get("state", ""), "")
	if r.get("needles", "") != "": fit(18, y + 70, size.x - 36, 50, r.needles, 22, UiKit.ON)      # nobody knows yet what is wrong: then the needles count, and not what hangs on it
	else: fit(18, y + 70, size.x - 36, 50, t, 21, UiKit.DIM)
	if far != "": fit(18, y + 124, size.x - 36, 60, far, 24, UiKit.WAIT); return
	# what one can switch from here
	var can := []; for k: String in ["start", "stop", "reset", "auto"]: if hand.way_words(k) != "": can.append(k)
	if can.is_empty(): fit(18, y + 124, size.x - 36, 60, _no_key(r), 23, UiKit.DIM); return
	var two := can.size() > 2; var bh := 33.0 if two else 52.0; var w := (size.x - 36.0 - 8.0) / 2.0
	for n in can.size(): var k: String = can[n]; button(Rect2(18 + (n % 2) * (w + 8.0), y + 124 + int(n / 2.0) * (bh + 3.0), w, bh), {"start": "Start", "stop": "Stop", "reset": "Reset", "auto": "Automatic"}[k] + ": " + hand.way_words(k), hand._switch.bind(k), {"key": k + r.id, "sz": 21, "left": true})
## Why no key helps, and who does
func _no_key(r: Dictionary) -> String:
	var i: Dictionary = b.incidents.get_one(r.incident); if r.state == "bad" and i.is_empty(): return "Nothing to switch here. Somebody has to go there."
	if i.is_empty(): return "There is nothing to switch from here. It is only watched."
	return "Nothing to switch here, and nobody is on it." if i.owner == "" else "Nothing to switch here. %s is on it." % b.clerk.name_of(i.owner)
