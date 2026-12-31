extends Control
## Flow desk: the next 20 minutes as one time ladder per runway in use. Now is at the bottom. Arrivals stand on the left of a ladder, departures on the right,
## the brackets between neighbours show the gap in minutes against what the pair needs. Below: one sentence of advice. Touch a flight to select it.
## The static functions (landing_eta, takeoff_eta, final_need_s ...) are also what the wall screens and the live table use, so every screen tells the same time.

const Separation := preload("res://sim/separation.gd")
const SPAN := 1200.0           ## s shown on a ladder
const STEP := 300.0            ## s per demand bar
const BARS := 6
const TAG_H := 34.0
const HEAD := 74.0
const FOOT := 96.0
const SIDE := 452.0            ## width of the column on the right
const SPINE := 82.0            ## width of the time scale: a time needs 61, so it never touches the lines
const GAP := 50.0              ## between the scale and the tags: the brackets with the minutes
const P := Aircraft.Phase

var plan := {}                 ## runway end -> {arr: [{ac, t}], dep: [{ac, t}], gaps: [{side, a, b, s, need}], best: {a, b, ac, after}}
var bars := []                 ## [{arr, dep, room}] per STEP
var advice := {"text": "", "level": "good", "ac": null}
var hits := []                 ## [[Rect2, Aircraft]]
var hover: Aircraft = null
var _t := 0.0
var _screen: Node = null

func setup(_ctx: Dictionary) -> void: pass

func _ready() -> void:
	clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; theme = UiKit.theme()
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	Bus.selection_changed.connect(func(_a): queue_redraw())
	think()

const Turns := preload("res://core/turns.gd")
var _cost := 400.0               ## µs one turn takes (core/turns.gd)
var _waits := 0.0

func _process(d: float) -> void:
	_t -= d
	if _t > 0.0 or (_screen and not _screen.seen()): return
	if not Turns.may(_cost, _waits): _waits += d; return
	_waits = 0.0; _t = 0.4; think(); queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _at(e.position)
		if h != hover: hover = h; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h else Control.CURSOR_ARROW; queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var ac := _at(e.position); Game.select(ac)
		if ac: UiKit.click()
		queue_redraw(); accept_event()

func _at(p: Vector2) -> Aircraft:
	for h in hits: if h[0].has_point(p): return h[1]
	return null

# ================================================================== when will it happen (shared with the other screens)
static func arr_end(ac: Aircraft) -> String:
	if ac.approach_runway != "": return ac.approach_runway
	if ac.assigned_runway != "" and Airport.RWY.has(ac.assigned_runway): return ac.assigned_runway
	return Sim.rwy_config.arr[0] if not Sim.rwy_config.arr.is_empty() else "27R"

static func dep_end(ac: Aircraft) -> String:
	if ac.assigned_runway != "" and Airport.RWY.has(ac.assigned_runway): return ac.assigned_runway
	return Sim.rwy_config.dep[0] if not Sim.rwy_config.dep.is_empty() else "27L"

## Miles still to fly to the runway, along the way it will most likely take.
static func togo_nm(ac: Aircraft) -> float:
	var r := arr_end(ac); var dn := ApproachGeometry.to_dn(ac.pos, r)
	if ac.phase == P.FINAL or ac.established or (absf(dn.y) < 0.4 and dn.x > 0.0): return maxf(dn.x, 0.0)
	var s := signf(dn.y) if dn.y != 0.0 else 1.0
	if dn.x > 9.0: return Vector2(dn.x - 9.0, dn.y).length() + 9.0
	return Vector2(dn.x - 9.0, absf(dn.y) - 4.0).length() + 4.0 + 9.0 * (1.0 if s != 0.0 else 1.0)

## Seconds until an arrival crosses the threshold, -1 when it is already down or not coming.
static func landing_eta(ac: Aircraft) -> float:
	if not ac.is_arrival or ac.on_ground: return -1.0
	if ac.phase == P.GO_AROUND: return 660.0
	var r := arr_end(ac); var head := Sim.wx.components(Airport.RWY[r].hdg).x
	return ApproachGeometry.plan_time(ac.type, togo_nm(ac), head)

## Seconds until a departure leaves the ground (without the queue in front of it), -1 when it has left.
static func takeoff_eta(ac: Aircraft) -> float:
	if ac.is_arrival or not ac.on_ground: return -1.0
	match ac.phase:
		P.TAKEOFF_ROLL: return 12.0
		P.LINED_UP: return 25.0
		P.HOLD_SHORT: return 45.0
		P.TAXI_OUT:
			var l := 0.0
			for i in range(1, ac.taxi_path.size()): l += ac.taxi_path[i].distance_to(ac.taxi_path[i - 1])
			if l < 1.0: l = absf(ac.pos.x - Airport.RWY[dep_end(ac)].thr.x) + absf(ac.pos.z - Airport.RWY[dep_end(ac)].thr.z)
			else: l = minf(l, ac.pos.distance_to(ac.taxi_path[-1]) * 1.35 + 60.0)
			return 50.0 + l / 7.5
		P.PUSHBACK: return 420.0
		P.PARKED: return maxf(ac.sched_time - Sim.time, 0.0) + 540.0
	return -1.0

## Seconds a follower needs behind the one in front of it on final.
static func final_need_s(lead: Aircraft, trail: Aircraft) -> float:
	return maxf(2.5, Separation.wake_need(lead, trail)) * 3600.0 / clampf(float(trail.perf().vref) + 5.0, 90.0, 170.0)

static func departure_need_s(lead: Aircraft, trail: Aircraft) -> float:
	return Separation.DEP_WAKE_S if Separation.WAKE_NM.has(lead.wake() + trail.wake()) else 60.0

# ================================================================== the plan
func think() -> void:
	plan.clear(); hits.clear()
	var ends := []
	for e in Sim.rwy_config.arr + Sim.rwy_config.dep: if not ends.has(e): ends.append(e)
	for ac in Sim.aircraft:
		if ac.phase == P.CRASHED: continue
		var t := landing_eta(ac); var side := "arr"; var e := ""
		if t >= 0.0: e = arr_end(ac)
		else:
			t = takeoff_eta(ac); side = "dep"
			if t >= 0.0: e = dep_end(ac)
		if e == "": continue
		if not ends.has(e): ends.append(e)
		_row(e)[side].append({"ac": ac, "t": t})
	for e in ends: _row(e)
	for e in plan: _settle(plan[e])
	_demand(ends); _advise()

func _row(e: String) -> Dictionary:
	if not plan.has(e): plan[e] = {"arr": [], "dep": [], "gaps": [], "best": {}}
	return plan[e]

## Orders both sides, keeps departures behind one another, measures the gaps and looks for the best moment for the next departure.
func _settle(q: Dictionary) -> void:
	var by := func(a, b): return a.t < b.t
	q.arr.sort_custom(by); q.dep.sort_custom(by)
	for i in range(1, q.dep.size()): q.dep[i].t = maxf(q.dep[i].t, q.dep[i - 1].t + departure_need_s(q.dep[i - 1].ac, q.dep[i].ac))
	for i in range(1, q.arr.size()): q.gaps.append({"side": "arr", "a": q.arr[i - 1], "b": q.arr[i], "s": q.arr[i].t - q.arr[i - 1].t, "need": final_need_s(q.arr[i - 1].ac, q.arr[i].ac)})
	for i in range(1, q.dep.size()): q.gaps.append({"side": "dep", "a": q.dep[i - 1], "b": q.dep[i], "s": q.dep[i].t - q.dep[i - 1].t, "need": departure_need_s(q.dep[i - 1].ac, q.dep[i].ac)})
	var next: Dictionary = {}
	for d in q.dep: if d.ac.phase in [P.HOLD_SHORT, P.TAXI_OUT, P.LINED_UP]: next = d; break
	if next.is_empty() or q.arr.is_empty(): return
	# the runway is free from 55 s after a landing until 70 s before the next one
	var from := 0.0; var after: Aircraft = null
	for a in q.arr + [{"ac": null, "t": 9999.0}]:
		var lo := maxf(from, next.t - 20.0); var hi: float = a.t - 70.0
		if hi - lo > 15.0: q.best = {"a": lo, "b": minf(hi, SPAN), "ac": next.ac, "after": after}; next.t = maxf(next.t, lo + 10.0); return
		from = a.t + 55.0; after = a.ac

func _demand(ends: Array) -> void:
	bars.clear(); var n := maxi(1, ends.size()); var shared: bool = Sim.rwy_config.arr.any(func(e): return Sim.rwy_config.dep.has(e))
	var room := STEP / 105.0 * n * (1.2 if shared else 1.0)
	if Sim.wx.vis_sm < 1.5 or Sim.wx.ceiling_ft < 500.0: room *= 0.7
	if not Sim.closed_runways.is_empty(): room *= 0.5
	for i in BARS: bars.append({"arr": 0, "dep": 0, "room": maxi(2, roundi(room))})
	for e in plan:
		for side in ["arr", "dep"]:
			for f in plan[e][side]:
				var i := int(f.t / STEP)
				if i < BARS: bars[i][side] += 1
	if Sim.traffic != null and "pending" in Sim.traffic:
		for p in Sim.traffic.pending:
			var i := int((float(p.get("slot", 1e9)) - Sim.time) / STEP)
			if i >= 0 and i < BARS: bars[i].arr += 1

func _advise() -> void:
	advice = {"text": "Everything fits. Nothing to change.", "level": "good", "ac": null}
	for a in Sim.aircraft:
		if a.emergency != "" and a.is_arrival and not a.on_ground:
			advice = {"text": "%s comes first: keep runway %s free for it" % [a.callsign, arr_end(a)], "level": "bad", "ac": a}; return
	var worst := {}
	if Sim.separation != null:
		for g in Sim.separation.final_gaps:
			if g.nm < g.need - 0.15 and (worst.is_empty() or g.need - g.nm > worst.need - worst.nm): worst = g
	if not worst.is_empty() and worst.trail is Aircraft:
		var short: float = worst.need - worst.nm; var t: Aircraft = worst.trail; var left := maxf(landing_eta(t), 30.0) / 3600.0; var dv := snappedf(short / left, 10.0); var wake: bool = Separation.wake_need(worst.lead, t) > 0.0
		var why := "%.1f miles short of %s spacing" % [short, "wake" if wake else "radar"]
		if dv <= 40.0: advice = {"text": "Slow %s by %d knots: %s" % [t.callsign, int(maxf(dv, 10.0)), why], "level": "watch", "ac": t}
		else: advice = {"text": "Send %s around again: %s behind %s" % [t.callsign, why, worst.lead.callsign], "level": "bad", "ac": t}
		return
	for e in plan:
		if Sim.closed_runways.has(Airport.RWY[e].pair) and not (plan[e].arr.is_empty() and plan[e].dep.is_empty()):
			var n := 0; for k in plan: if k == e or Sim.closed_runways.size() > 1: n += plan[k].arr.size() + plan[k].dep.size()
			var who := "1 flight" if n == 1 else "%d flights" % n
			advice = {"text": "Both runways are closed: %s must wait" % who if Sim.closed_runways.size() > 1 else "Runway %s is closed: move %s to the other runway" % [e, who], "level": "bad", "ac": null}; return
	for e in plan: # two arrivals that will meet in front of the runway, while there is still time to do something about it
		for g in plan[e].gaps:
			if g.side == "arr" and g.s < g.need * 0.92 and g.b.t > 60.0 and g.a.t < SPAN:
				advice = {"text": "Slow %s: it comes %d seconds too close behind %s" % [g.b.ac.callsign, int(snappedf(maxf(g.need - g.s, 5.0), 5.0)), g.a.ac.callsign], "level": "watch", "ac": g.b.ac}; return
	for i in bars.size():
		var b: Dictionary = bars[i]
		if b.arr + b.dep > b.room + 1:
			advice = {"text": "Too full from %s: %d flights, room for %d" % [UiKit.clock(Sim.clock_at(Sim.time + i * STEP)), b.arr + b.dep, b.room], "level": "watch", "ac": null}; return
	for e in plan:
		var w: Array = plan[e].dep.filter(func(d): return d.ac.phase == P.HOLD_SHORT)
		if w.size() >= 4: advice = {"text": "%d flights wait for runway %s. Hold the next pushbacks for five minutes" % [w.size(), e], "level": "watch", "ac": w[0].ac}; return
	for e in plan:
		var b: Dictionary = plan[e].best
		if b.is_empty(): continue
		if b.after == null: advice = {"text": "%s can go now: runway %s is free for %s" % [b.ac.callsign, e, UiKit.mmss(b.b - b.a)], "level": "good", "ac": b.ac}
		else: advice = {"text": "Send %s right behind %s: the gap is %s" % [b.ac.callsign, b.after.callsign, UiKit.mmss(b.b - b.a)], "level": "good", "ac": b.ac}
		return

# ================================================================== drawing
static func level_color(l: String) -> Color: return {"good": UiKit.GOOD, "watch": UiKit.WARN, "bad": UiKit.ALERT}.get(l, UiKit.TEXT)

func _draw() -> void:
	var t0 := Time.get_ticks_usec(); _page(); _cost = lerpf(_cost, Time.get_ticks_usec() - t0, 0.3)
func _page() -> void:
	hits.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color("060d14"))
	UiKit.label(self, Rect2(28, 0, 420, HEAD), "Traffic flow", 34, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(size.x - 220, 0, 192, HEAD), UiKit.clock(), 34, UiKit.TEXT, UiKit.RIGHT, true)
	var x := 300.0
	for i in [["Landing", UiKit.ARR], ["Taking off", UiKit.DEP]]:
		draw_circle(Vector2(x, HEAD * 0.5), 8.0, i[1], true, -1.0, true); UiKit.label(self, Rect2(x + 18, 0, 160, HEAD), i[0], 24, UiKit.DIM); x += 46.0 + UiKit.width(i[0], 24)
	var area := Rect2(24, HEAD, size.x - SIDE - 48, size.y - HEAD - FOOT - 8); var ends := plan.keys(); ends.sort_custom(func(a, b): return Airport.PAIRS[Airport.RWY[a].pair].z < Airport.PAIRS[Airport.RWY[b].pair].z)
	var n := maxi(1, mini(ends.size(), 3)); var w := (area.size.x - 16.0 * (n - 1)) / n
	for i in n: if i < ends.size(): _ladder(Rect2(area.position.x + i * (w + 16.0), area.position.y, w, area.size.y), ends[i], plan[ends[i]])
	_side(Rect2(size.x - SIDE - 8, HEAD, SIDE - 16, area.size.y))
	# advice
	var c := level_color(advice.level); var r := Rect2(24, size.y - FOOT + 4, size.x - 48, FOOT - 24)
	UiKit.box(self, r, UiKit.mix(Color("0c1822"), c, 0.125), 10, Color(c, 0.75), 2)
	var m := r.position + Vector2(42, r.size.y * 0.5)
	if advice.level == "good": UiKit.tick(self, m, 13, c, 5.0)
	else: UiKit.tri(self, m + Vector2(0, 2), 19, 0, c); UiKit.label(self, Rect2(m.x - 10, m.y - 12, 20, 32), "!", 24, Color("14100a"), UiKit.CENTER, true)
	UiKit.label(self, Rect2(r.position + Vector2(84, 0), Vector2(r.size.x - 104, r.size.y)), advice.text, 34, UiKit.TEXT, UiKit.LEFT, true)
	if advice.ac: hits.append([r, advice.ac])

func _ladder(r: Rect2, end: String, q: Dictionary) -> void:
	var arr: bool = Sim.rwy_config.arr.has(end); var dep: bool = Sim.rwy_config.dep.has(end); var closed: bool = Sim.closed_runways.has(Airport.RWY[end].pair)
	UiKit.box(self, r, Color("0b1620"), 10, UiKit.ALERT if closed else Color("16293a"), 2 if closed else 1)
	var lean := 0.0 if r.size.x > 480.0 or q.arr.is_empty() == q.dep.is_empty() else (r.size.x - SPINE) * 0.5 - 12.0      # in a narrow ladder with one kind of traffic the tags get the whole width
	var cx := r.get_center().x + (lean if q.dep.is_empty() else -lean); var top := r.position.y + 72.0; var y0 := r.end.y - 44.0; var ppm := (y0 - top) / (SPAN / 60.0)
	var mid := r.get_center().x; UiKit.label(self, Rect2(mid - 60, r.position.y + 8, 120, 48), end, 40, UiKit.ALERT if closed else UiKit.TEXT, UiKit.CENTER, true)
	if closed: # nothing lands or leaves here now, whatever the plan says
		for side in [UiKit.LEFT, UiKit.RIGHT]: UiKit.label(self, Rect2(r.position.x + 18, r.position.y + 8, r.size.x - 36, 48), "Closed", 26, UiKit.ALERT, side, true)
	else:
		UiKit.label(self, Rect2(r.position.x + 18, r.position.y + 8, 180, 48), "Landing" if arr else "", 24, UiKit.ARR)
		UiKit.label(self, Rect2(r.end.x - 198, r.position.y + 8, 180, 48), "Taking off" if dep else "", 24, UiKit.DEP, UiKit.RIGHT)
	# the spine
	var sp := Rect2(cx - SPINE * 0.5, top, SPINE, y0 - top); draw_rect(sp, Color("2c1416") if closed else Color("10202c")); draw_line(sp.position, Vector2(sp.position.x, y0), UiKit.LINE2, 2.0); draw_line(Vector2(sp.end.x, top), Vector2(sp.end.x, y0), UiKit.LINE2, 2.0)
	var pace: float = Sim.day_speed; var off := fposmod(Sim.hour * 60.0 / pace, 1.0)      # the steps are real minutes, the names beside them are clock times
	for i in range(1, 21):
		var mn := i - off; var y := y0 - mn * ppm
		if y < top + 2.0: continue
		var abs_m := int(floorf(Sim.hour * 60.0 / pace)) + i; var big := abs_m % 5 == 0
		if big: draw_line(Vector2(r.position.x + 10, y), Vector2(sp.position.x, y), Color("1a2f3f"), 1.0); draw_line(Vector2(sp.end.x, y), Vector2(r.end.x - 10, y), Color("1a2f3f"), 1.0)
		if big and y > top + 14.0: UiKit.label(self, Rect2(sp.position.x, y - 13, SPINE, 26), UiKit.clock(abs_m * pace / 60.0 + 0.001), 21, UiKit.DIM, UiKit.CENTER)
		else: draw_line(Vector2(sp.position.x, y), Vector2(sp.position.x + 9, y), UiKit.LINE2, 2.0); draw_line(Vector2(sp.end.x - 9, y), Vector2(sp.end.x, y), UiKit.LINE2, 2.0)
	# the best moment for the next departure
	if not closed and not q.best.is_empty() and q.best.a < SPAN:
		var ya: float = y0 - q.best.a / 60.0 * ppm; var yb: float = maxf(top, y0 - q.best.b / 60.0 * ppm); var g := Rect2(sp.end.x + 2, yb, GAP - 4, ya - yb)
		draw_rect(g, Color(UiKit.GOOD, 0.20)); draw_line(Vector2(g.position.x, ya), Vector2(g.end.x, ya), UiKit.GOOD, 2.5); draw_line(Vector2(g.position.x, yb), Vector2(g.end.x, yb), UiKit.GOOD, 2.5)
		if g.size.y > 26.0: UiKit.label(self, Rect2(g.position.x, ya - 28, g.size.x, 26), "GO", 22, UiKit.GOOD, UiKit.CENTER, true)
	# gaps, over the thin lines of the tags so that no line crosses a number
	_tags(q.arr, true, r, sp, y0, top, ppm, true); _tags(q.dep, false, r, sp, y0, top, ppm, true)
	for g in q.gaps:
		if g.a.t > SPAN: continue
		var gx: float = sp.position.x - GAP * 0.5 if g.side == "arr" else sp.end.x + GAP * 0.5; var ya: float = y0 - g.a.t / 60.0 * ppm; var yb: float = maxf(top, y0 - g.b.t / 60.0 * ppm); var c := UiKit.GOOD if g.s >= g.need - 1.0 else (UiKit.WARN if g.s > g.need * 0.85 else UiKit.ALERT)
		if g.side == "dep" and not q.best.is_empty(): continue
		if ya - yb < 6.0: continue
		draw_line(Vector2(gx, ya - 3), Vector2(gx, yb + 3), Color(c, 0.75), 3.0)
		for y in [ya - 3, yb + 3]: draw_line(Vector2(gx - 7, y), Vector2(gx + 7, y), Color(c, 0.75), 3.0)
		if ya - yb > 34.0:
			var m := (ya + yb) * 0.5; var mn: float = g.s / 60.0; draw_rect(Rect2(gx - 21, m - 13, 42, 26), Color("0b1620")); UiKit.label(self, Rect2(gx - 23, m - 13, 46, 26), "%.1f" % mn if mn < 9.95 else str(roundi(mn)), 21, c, UiKit.CENTER, true)
	# flights
	_tags(q.arr, true, r, sp, y0, top, ppm); _tags(q.dep, false, r, sp, y0, top, ppm)
	# now
	draw_line(Vector2(r.position.x + 10, y0), Vector2(r.end.x - 10, y0), UiKit.TEXT, 3.0)
	UiKit.label(self, Rect2(cx - 33, y0 + 4, 66, 32), "now", 22, UiKit.TEXT, UiKit.CENTER, true)
	var more := [q.arr.filter(func(f): return f.t > SPAN).size(), q.dep.filter(func(f): return f.t > SPAN).size()]
	if more[0] > 0: UiKit.label(self, Rect2(r.position.x + 18, y0 + 4, 200, 32), "%d more later" % more[0], 20, UiKit.FAINT)
	if more[1] > 0: UiKit.label(self, Rect2(r.end.x - 218, y0 + 4, 200, 32), "%d more later" % more[1], 20, UiKit.FAINT, UiKit.RIGHT)

func _tags(list: Array, left: bool, r: Rect2, sp: Rect2, y0: float, top: float, ppm: float, lines := false) -> void:
	var w := minf((sp.position.x - r.position.x if left else r.end.x - sp.end.x) - GAP - 10.0, 210.0); var prev := y0 + TAG_H * 0.5; var x := sp.position.x - GAP - w if left else sp.end.x + GAP
	for f in list:
		if f.t > SPAN: break
		var ac: Aircraft = f.ac; var y: float = y0 - f.t / 60.0 * ppm; var ty := minf(y, prev - TAG_H - 3.0)
		if ty < top + TAG_H * 0.5: break
		prev = ty
		var c := UiKit.ALERT if ac.emergency != "" else UiKit.ac_color(ac); var sel: bool = ac == Game.selected; var b := Rect2(x, ty - TAG_H * 0.5, w, TAG_H)
		var e0 := Vector2(b.end.x if left else b.position.x, ty); var e1 := Vector2(sp.position.x if left else sp.end.x, y)
		if lines:
			var bend := Vector2(e0.x + (8.0 if left else -8.0), ty); draw_line(e0, bend, Color(c, 0.55), 1.6, true); draw_line(bend, e1, Color(c, 0.55), 1.6, true); draw_circle(e1, 5.0, c, true, -1.0, true); continue
		UiKit.box(self, b, Color("1d4255") if sel else (Color("172b3a") if ac == hover else Color("122230")), 6, UiKit.ACCENT if sel else Color(c, 0.6), 2 if sel else 1)
		draw_rect(Rect2(b.position.x if left else b.end.x - 5, b.position.y + 5, 5, TAG_H - 10), c)
		var tx := b.position.x + 13.0; var wk := ac.wake(); var room := w - 22.0
		if wk != "M" or w > 176.0: # medium is the usual case: say it only when there is room
			var hc := UiKit.ALERT if wk == "H" else (UiKit.ACCENT if wk == "L" else UiKit.FAINT); var h := Rect2(b.end.x - 35, b.position.y + 5, 24, TAG_H - 10); UiKit.box(self, h, Color(hc, 0.2), 4); UiKit.label(self, h, wk, 19, hc if wk != "M" else UiKit.DIM, UiKit.CENTER, true); room -= 28.0
		UiKit.label(self, Rect2(tx, b.position.y, minf(99.0, room), TAG_H), ac.callsign, 21, UiKit.TEXT, UiKit.LEFT, true)
		if room > 140.0: UiKit.label(self, Rect2(tx + 100, b.position.y, room - 98, TAG_H), ac.type, 18, UiKit.DIM)
		hits.append([b.grow_individual(0, 2, 0, 2), ac])

func _side(r: Rect2) -> void:
	# demand
	var h := 356.0; var a := Rect2(r.position, Vector2(r.size.x, h)); UiKit.box(self, a, Color("0b1620"), 10, Color("16293a"), 1)
	UiKit.label(self, Rect2(a.position + Vector2(20, 8), Vector2(a.size.x - 40, 48)), "Next 30 minutes", 26, UiKit.TEXT, UiKit.LEFT, true)
	var base := a.end.y - 46.0; var full := base - a.position.y - 92.0; var top := 1.0
	for b in bars: top = maxf(top, maxf(b.arr + b.dep, b.room) + 1.0)
	var bw := (a.size.x - 40.0) / BARS; var tops := []
	for i in bars.size():
		var b: Dictionary = bars[i]; var x := a.position.x + 20.0 + i * bw; var y := base; var over: bool = b.arr + b.dep > b.room
		for s in [["arr", UiKit.ARR], ["dep", UiKit.DEP]]:
			var sh: float = full * b[s[0]] / top
			if sh > 0.0: draw_rect(Rect2(x + 9, y - sh + 1.5, bw - 18, sh - 3.0), Color(s[1], 0.88)); y -= sh
		if b.arr + b.dep > 0: tops.append([Rect2(x, y - 32, bw, 28), str(b.arr + b.dep), UiKit.ALERT if over else UiKit.TEXT])
		if i % 2 == 0: UiKit.label(self, Rect2(x - 6, base + 6, bw + 12, 30), UiKit.clock(Sim.clock_at(Sim.time + i * STEP)), 20, UiKit.DIM, UiKit.CENTER)
	draw_line(Vector2(a.position.x + 20, base), Vector2(a.end.x - 20, base), UiKit.LINE2, 2.0)
	if not bars.is_empty():
		var ry: float = base - full * bars[0].room / top
		draw_dashed_line(Vector2(a.position.x + 20, ry), Vector2(a.end.x - 20, ry), UiKit.TEXT, 2.0, 9.0); UiKit.label(self, Rect2(a.end.x - 180, a.position.y + 8, 160, 48), "room for %d" % bars[0].room, 20, UiKit.DIM, UiKit.RIGHT)
	for q in tops: # the numbers last, with a gap in the dashed line where one stands on it
		var nw := UiKit.width(q[1], 24, true) + 14.0; draw_rect(Rect2(q[0].get_center().x - nw * 0.5, q[0].position.y + 1, nw, 26), Color("0b1620")); UiKit.label(self, q[0], q[1], 24, q[2], UiKit.CENTER, true)
	# next of each kind
	var y := a.end.y + 14.0; var nh := (r.end.y - y - 14.0) * 0.5
	for k in [["arr", "Lands next", UiKit.ARR, "Nobody is on the way in"], ["dep", "Leaves next", UiKit.DEP, "Nobody is ready"]]:
		var best := {}
		for e in plan:
			if not plan[e][k[0]].is_empty() and (best.is_empty() or plan[e][k[0]][0].t < best.t): best = plan[e][k[0]][0].merged({"end": e})
		var b := Rect2(r.position.x, y, r.size.x, nh); y += nh + 14.0
		UiKit.box(self, b, Color("0b1620"), 10, UiKit.ACCENT if not best.is_empty() and best.ac == Game.selected else Color("16293a"), 1); draw_rect(Rect2(b.position.x, b.position.y + 14, 6, nh - 28), k[2])
		UiKit.label(self, Rect2(b.position + Vector2(26, 8), Vector2(220, 34)), k[1], 23, UiKit.DIM)
		if best.is_empty(): UiKit.label(self, Rect2(b.position + Vector2(26, 46), Vector2(b.size.x - 50, 50)), k[3], 28, UiKit.FAINT); continue
		var ac: Aircraft = best.ac; hits.append([b, ac])
		UiKit.label(self, Rect2(b.position + Vector2(26, nh * 0.5 - 22), Vector2(230, 50)), ac.callsign, 40, UiKit.TEXT, UiKit.LEFT, true)
		var shut: bool = Sim.closed_runways.has(Airport.RWY[best.end].pair)      # a departure has no time then, an arrival still gets there
		UiKit.label(self, Rect2(b.end.x - 176, b.position.y + nh * 0.5 - 22, 150, 50), "waits" if shut and k[0] == "dep" else UiKit.mmss(best.t), 40, k[2], UiKit.RIGHT, true)
		UiKit.label(self, Rect2(b.position + Vector2(26, nh - 46), Vector2(b.size.x - 50, 34)), "Runway %s is closed" % best.end if shut else "%s, runway %s, wake %s" % [ac.type, best.end, UiKit.wake_name(ac.wake()).to_lower()], 22, UiKit.ALERT if shut else UiKit.DIM)
