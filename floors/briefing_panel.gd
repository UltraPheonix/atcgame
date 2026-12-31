extends PanelCommon
## The wall of the briefing room: weather, runways in use, the traffic of the next half hour, what is being worked on, and what to look out for today.
## Everything is live, so it is as true at the end of the shift as at the beginning. Panel "brief_wall" (1920 x 1080).

const Flow := preload("res://tower/interior/flow.gd")

func build() -> void: rate = 1.0

## Up to four sentences: what today asks of the people upstairs.
static func watch_for() -> PackedStringArray:
	var o: PackedStringArray = []; var w: WeatherState = Sim.wx
	if w != null:
		if w.thunder: o.append("Thunderstorms near the airport. Expect go-arounds and sudden wind changes.")
		if w.gust_kt - w.wind_kt >= 8.0: o.append("Gusts up to %d knots. Give arrivals the wind every time." % roundi(w.gust_kt))
		if w.vis_sm < 3.0 or w.ceiling_ft < 1000.0: o.append("Low cloud or fog. You will not see the runway: trust the ground radar, read back everything.")
		if w.precip == "snow" or w.temp_c <= 1.0: o.append("Frost. Runways may be slippery, aircraft need de-icing and more time.")
		elif w.wetness > 0.4: o.append("Wet runways. Landing aircraft need longer to stop, so leave a bigger gap.")
	for p in Airport.PAIRS: if closed_reason(p) != "": o.append("Runway %s is closed: %s." % [p, closed_reason(p)])
	var heavy := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.is_arrival and AircraftTypes.get_type(a.type).get("wake", "") in ["H", "J"]).size()
	if heavy > 0: o.append("%d heavy %s on the way in. Keep the distance behind %s." % [heavy, "jet is" if heavy == 1 else "jets are", "it" if heavy == 1 else "them"])
	if o.is_empty(): o.append("A calm day. A good moment to speak slowly and do everything by the book.")
	return o.slice(0, 4)

static func demand() -> Array:                ## six times five minutes: [arrivals, departures]
	var o := []; for i in 6: o.append([0, 0])
	for a in Sim.aircraft:
		var t: float = Flow.landing_eta(a) if a.is_arrival else Flow.takeoff_eta(a)
		if t >= 0.0 and t < 1800.0 and is_finite(t): o[int(t / 300.0)][0 if a.is_arrival else 1] += 1
	return o

func paint() -> void:
	draw_rect(Rect2(0, 0, size.x, 110), Color("0a151e")); draw_rect(Rect2(0, 106, size.x, 4), Color("b98a4a"))
	UiKit.label(self, Rect2(48, 0, 900, 106), "Shift briefing", 58, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(size.x - 348, 0, 300, 106), UiKit.clock(), 58, UiKit.TEXT, UiKit.RIGHT)
	_weather(Rect2(40, 140, 600, 440)); _runways(Rect2(660, 140, 720, 440)); _traffic(Rect2(1400, 140, 480, 440)); _look_out(Rect2(40, 600, 980, 440)); _works(Rect2(1040, 600, 840, 440))

func _head(r: Rect2, t: String) -> void: UiKit.box(self, r, CARD, 8, UiKit.LINE, 1); UiKit.label(self, Rect2(r.position + Vector2(24, 12), Vector2(r.size.x - 48, 44)), t, 28, UiKit.DIM)

func _weather(r: Rect2) -> void:
	_head(r, "Weather"); var w: WeatherState = Sim.wx; if w == null: return
	var c := r.position + Vector2(150, 200); draw_arc(c, 100, 0, TAU, 64, UiKit.LINE2, 3.0, true)
	for i in 12: var a := TAU * i / 12.0; draw_line(c + Vector2.from_angle(a) * 100, c + Vector2.from_angle(a) * (84 if i % 3 == 0 else 92), UiKit.DIM, 3.0, true)
	var d := deg_to_rad(w.wind_dir - 90.0); var v := Vector2.from_angle(d); draw_line(c + v * 96, c - v * 58, UiKit.ACCENT, 7.0, true); UiKit.tri(self, c - v * 66, 20, w.wind_dir + 180.0, UiKit.ACCENT)
	UiKit.label(self, Rect2(c.x - 40, c.y - 134, 80, 30), "N", 22, UiKit.DIM, UiKit.CENTER, true)
	var x := r.position.x + 290.0; var y := r.position.y + 78.0
	UiKit.text(self, Vector2(x, y + 44), "%03d° %d kt" % [roundi(w.wind_dir), roundi(w.wind_kt)], 46, UiKit.TEXT, true); UiKit.text(self, Vector2(x, y + 84), "gusts %d kt" % roundi(w.gust_kt) if w.gust_kt > w.wind_kt + 2.0 else "steady wind", 26, UiKit.WARN if w.gust_kt - w.wind_kt >= 8.0 else UiKit.DIM)
	var rows := [["Sight", "over 10 miles" if w.vis_sm >= 9.9 else "%.1f miles" % w.vis_sm, w.vis_sm < 3.0], ["Clouds", "none" if w.ceiling_ft > 25000.0 else "%d ft" % (roundi(w.ceiling_ft / 100.0) * 100), w.ceiling_ft < 1000.0], ["Rain or snow", {"none": "none"}.get(w.precip, ("light " if w.precip_rate < 0.4 else "heavy ") + w.precip), w.precip != "none"], ["Temperature", "%d °C" % roundi(w.temp_c), w.temp_c <= 1.0], ["Air pressure", "%.2f" % w.altimeter, false]]
	y = r.position.y + 318.0
	for i in rows.size(): var p := Vector2(r.position.x + 28 + (i % 2) * 304, y + (i / 2) * 40); UiKit.text(self, p, rows[i][0], 21, UiKit.DIM); UiKit.text(self, p + Vector2(144 if i % 2 == 0 else 132, 0), rows[i][1], 22, UiKit.WARN if rows[i][2] else UiKit.TEXT, true)

func _runways(r: Rect2) -> void:
	_head(r, "Runways: planes land and leave towards the %s" % str(Sim.rwy_config.flow).to_lower()); var s := (r.size.x - 90.0) / 3600.0; var o := Vector2(r.position.x + 45.0 + 1800.0 * s, r.position.y + 250.0)
	for k in Airport.edges: var e: Dictionary = Airport.edges[k]; var a: Vector3 = Airport.nodes[e.a].p; var b: Vector3 = Airport.nodes[e.b].p; if e.kind != "runway": draw_line(o + Vector2(a.x, a.z + 400.0) * s, o + Vector2(b.x, b.z + 400.0) * s, Color(UiKit.LINE2, 0.55), 3.0, true)
	var west: bool = Sim.rwy_config.flow == "WEST"
	for p in Airport.PAIRS:
		var q: Dictionary = Airport.PAIRS[p]; var y: float = o.y + (q.z + 400.0) * s; var shut := closed_reason(p) != ""; var a := o.x + float(q.x0) * s; var b := o.x + float(q.x1) * s
		draw_line(Vector2(a, y), Vector2(b, y), Color("33424d") if not shut else Color(UiKit.ALERT, 0.55), 18.0); draw_dashed_line(Vector2(a + 10, y), Vector2(b - 10, y), Color(1, 1, 1, 0.6), 2.0, 12.0)
		if shut: UiKit.cross(self, Vector2((a + b) * 0.5, y), 20, UiKit.ALERT, 6.0); continue
		var end: String = ""; for n in Airport.RWY: if Airport.RWY[n].pair == p and (Airport.RWY[n].hdg > 180.0) == west: end = n
		var arr: bool = end in Sim.rwy_config.arr; var dep: bool = end in Sim.rwy_config.dep; var words: PackedStringArray = []
		if arr: words.append("landing")
		if dep: words.append("take-off")
		var x := b - 8 if west else a + 8; var dir := -1.0 if west else 1.0
		for i in 3: UiKit.tri(self, Vector2(x + dir * (40 + i * 26), y), 9, -90.0 if west else 90.0, UiKit.ARR if arr else UiKit.DEP)
		UiKit.label(self, Rect2(a, y - 52, b - a, 34), "%s  %s" % [end, " and ".join(words) if not words.is_empty() else "not in use"], 25, UiKit.TEXT if arr or dep else UiKit.DIM, UiKit.RIGHT if west else UiKit.LEFT, true)
	UiKit.label(self, Rect2(r.position.x + 24, r.end.y - 54, r.size.x - 48, 40), "Information %s, %s" % [Sim.atis.get("letter", "A"), "out of date" if Sim.atis.get("stale", false) else "current"], 23, UiKit.WARN if Sim.atis.get("stale", false) else UiKit.DIM)

func _traffic(r: Rect2) -> void:
	_head(r, "The next 30 minutes"); var d := demand(); var most := 3; var sum := [0, 0]
	for q in d: most = maxi(most, maxi(q[0], q[1])); sum[0] += q[0]; sum[1] += q[1]
	var base := r.end.y - 96.0; var h := 210.0; var w := (r.size.x - 60.0) / 6.0
	for i in 6:
		var x := r.position.x + 30.0 + i * w
		for k in 2: var v: float = h * d[i][k] / most; UiKit.box(self, Rect2(x + 6 + k * (w * 0.5 - 4), base - maxf(v, 2.0), w * 0.5 - 10, maxf(v, 2.0)), UiKit.ARR if k == 0 else UiKit.DEP, 3)
		UiKit.label(self, Rect2(x, base + 4, w, 26), "%d" % (i * 5), 19, UiKit.DIM, UiKit.CENTER)
	draw_line(Vector2(r.position.x + 24, base), Vector2(r.end.x - 24, base), UiKit.LINE2, 2.0)
	UiKit.text(self, Vector2(r.position.x + 30, r.end.y - 26), "%d landings" % sum[0], 25, UiKit.ARR, true); UiKit.text(self, Vector2(r.position.x + 240, r.end.y - 26), "%d take-offs" % sum[1], 25, UiKit.DEP, true)

func _look_out(r: Rect2) -> void:
	if BossBoard.on(): _head(r, "Open now"); BossBoard.open_card(self, r); return
	_head(r, "Look out for this today"); var y := r.position.y + 74.0
	for s in watch_for(): draw_circle(Vector2(r.position.x + 44, y + 18), 7, UiKit.ACCENT, true, -1.0, true); y = para(Vector2(r.position.x + 72, y), r.size.x - 110, s, 28, UiKit.TEXT, 1.3, 2) + 16.0

func _works(r: Rect2) -> void:
	if BossBoard.on(): _head(r, "Who is where"); BossBoard.people_card(self, r); return
	_head(r, "Works and repairs"); var y := r.position.y + 72.0; var rows := []
	for p in Airport.PAIRS: if closed_reason(p) != "": rows.append([UiKit.ALERT, "Runway %s closed" % p, closed_reason(p)])
	if Game.get("field") != null: for j in Game.field.jobs: rows.append([UiKit.ACCENT, str(j.name), "%s %s" % [{"driving": "on the way to", "asks": "asks to enter", "working": "working on", "leaving": "leaving", "queued": "comes later to"}.get(j.state, j.state), j.pair if str(j.pair) != "" else "the airfield"]])
	for l in preload("res://floors/status_panel.gd").lines(): if l.state in ["warn", "fault"]: rows.append([UiKit.ALERT if l.state == "fault" else UiKit.WARN, l.name, l.text])
	if rows.is_empty(): UiKit.label(self, Rect2(r.position + Vector2(24, 130), Vector2(r.size.x - 48, 60)), "Nothing. Everything is open and works.", 28, UiKit.GOOD, UiKit.CENTER); return
	for q in rows.slice(0, 5): draw_rect(Rect2(r.position.x + 24, y + 4, 6, 52), q[0]); UiKit.text(self, Vector2(r.position.x + 48, y + 26), q[1], 26, UiKit.TEXT, true); UiKit.label(self, Rect2(r.position.x + 48, y + 28, r.size.x - 80, 32), q[2], 21, UiKit.DIM); y += 68.0
	if rows.size() > 5: UiKit.text(self, Vector2(r.position.x + 48, y + 20), "and %d more" % (rows.size() - 5), 21, UiKit.DIM)
