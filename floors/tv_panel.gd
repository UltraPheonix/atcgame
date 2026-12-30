extends PanelCommon
## The television in the break room: the local channel. Three programmes, one after another: the weather, the news of today's shift, the plane spotters.
## Touch it to change the channel. Panel "break_tv" (1280 x 720).

const PAGE_S := 16.0
var page := 0
var _t := 0.0
var _clock := 0.0

func build() -> void: rate = 0.08
func tick(dt: float) -> void:
	_t += dt; _clock += dt; if _t > PAGE_S: _t = 0.0; page = (page + 1) % 3
	queue_redraw()
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: page = (page + 1) % 3; _t = 0.0; UiKit.click(); accept_event(); queue_redraw()

static func news() -> PackedStringArray:
	var o: PackedStringArray = []; var tr: Dictionary = Sim.score.get("traffic", {}) if Sim.score is Dictionary else {}; var landed := int(Sim.get("landed") if Sim.get("landed") != null else tr.get("landed", 0)); var left := int(Sim.get("departed") if Sim.get("departed") != null else tr.get("departed", 0))
	o.append("Halden Airport: %d %s and %d %s so far today" % [landed, "landing" if landed == 1 else "landings", left, "departure" if left == 1 else "departures"])
	for p in Sim.closed_runways: o.append("Runway %s closed: %s" % [p, Sim.closed_runways[p]])
	for a in Sim.aircraft: if a.emergency != "": o.append("Flight %s returns with a problem, fire crews are ready" % a.callsign)
	if Game.get("field") != null and not Game.field.flocks.is_empty(): o.append("Geese are back at the bay, the airport sends its bird patrol")
	if Sim.wx != null and Sim.wx.gust_kt > 25.0: o.append("Strong wind: ferry to the islands cancelled")
	o.append("Bakery on Harbour Street wins the cinnamon bun prize again"); o.append("Town council votes for more trees along the airport road")
	return o

func paint() -> void:
	match page:
		0: _sky()
		1: _news()
		2: _spot()
	var x := size.x - 210.0; UiKit.box(self, Rect2(x, 26, 184, 46), Color(0, 0, 0, 0.45), 4); UiKit.text(self, Vector2(x + 14, 58), "HB1", 26, Color("ffcf70"), true); UiKit.text(self, Vector2(x + 88, 58), UiKit.clock(), 26, Color.WHITE, true)

func _back(a: Color, b: Color) -> void: draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([a, a, b, b]))
func _sun(c: Vector2, r: float) -> void:
	for i in 12: var v := Vector2.from_angle(TAU * i / 12.0 + _clock * 0.12); draw_line(c + v * r * 1.25, c + v * r * 1.6, Color("ffd36b"), 9.0, true)
	draw_circle(c, r, Color("ffd36b"), true, -1.0, true)
func _cloud(c: Vector2, s: float, col := Color("eef3f6")) -> void: for q in [[-62, 12, 36], [-20, -12, 50], [36, -4, 42], [74, 16, 30]]: draw_circle(c + Vector2(q[0], q[1]) * s, q[2] * s, col, true, -1.0, true)
	
func _sky() -> void:
	var w: WeatherState = Sim.wx; _back(Color("1b5c93"), Color("7fb8d8")); UiKit.text(self, Vector2(60, 92), "Weather at the bay", 46, Color.WHITE, true); if w == null: return
	var c := Vector2(300, 330); if w.cover < 0.75: _sun(c + Vector2(-40, -30), 92)
	if w.cover > 0.2: _cloud(c + Vector2(30 + sin(_clock * 0.4) * 10.0, 40), 1.5, Color("eef3f6").lerp(Color("8b98a3"), clampf(w.precip_rate + float(w.thunder) * 0.4, 0, 0.9)))
	if w.precip != "none":
		for i in 14:
			var y := fposmod(_clock * (260.0 if w.precip == "rain" else 70.0) + i * 47.0, 170.0); var p := Vector2(180 + i * 21, 420 + y)
			if w.precip == "rain": draw_line(p, p + Vector2(-5, 20), Color(1, 1, 1, 0.8), 4.0, true)
			else: draw_circle(p, 6, Color.WHITE, true, -1.0, true)
	UiKit.text(self, Vector2(640, 320), "%d°" % roundi(w.temp_c), 170, Color.WHITE, true); UiKit.text(self, Vector2(648, 390), "Wind %d knots from %s" % [roundi(w.wind_kt), ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][posmod(roundi(w.wind_dir / 45.0), 8)]], 32, Color.WHITE)
	UiKit.text(self, Vector2(648, 440), "Gusts up to %d knots" % roundi(w.gust_kt) if w.gust_kt > w.wind_kt + 3.0 else ("A calm day" if w.wind_kt < 8.0 else "A fresh breeze"), 32, Color(1, 1, 1, 0.8)); _ticker()

func _news() -> void:
	_back(Color("3a1c16"), Color("7a2f1e")); UiKit.text(self, Vector2(60, 100), "Halden today", 54, Color.WHITE, true); draw_rect(Rect2(60, 124, 220, 8), Color("ffcf70")); var y := 200.0; var n := news()
	for i in mini(4, n.size()): UiKit.box(self, Rect2(60, y, size.x - 120, 88), Color(0, 0, 0, 0.28), 6); draw_rect(Rect2(60, y, 10, 88), Color("ffcf70")); UiKit.label(self, Rect2(92, y, size.x - 170, 88), n[i], 28, Color.WHITE); y += 100.0
	_ticker()

func _spot() -> void:
	_back(Color("f0a35e"), Color("5a3a5c")); draw_circle(Vector2(size.x * 0.72, 430), 90, Color("ffe2a8"), true, -1.0, true); draw_rect(Rect2(0, 520, size.x, 200), Color("2b2233")); UiKit.text(self, Vector2(60, 92), "Plane spotters' minute", 46, Color.WHITE, true)
	var l := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.airline != ""); var k := fmod(_t / PAGE_S * 1.3, 1.3); var p := Vector2(lerpf(-200, size.x + 200, k), 400 - 210 * smoothstep(0.25, 1.1, k)); var a := -0.30 * smoothstep(0.2, 0.5, k)
	draw_set_transform(p, a, Vector2.ONE * 1.3); draw_polygon(PackedVector2Array([Vector2(-110, -10), Vector2(82, -14), Vector2(112, 0), Vector2(98, 10), Vector2(-90, 10)]), [Color("241b2c")]); draw_polygon(PackedVector2Array([Vector2(-112, -8), Vector2(-128, -52), Vector2(-100, -52), Vector2(-72, -12)]), [Color("c4512f")]); draw_polygon(PackedVector2Array([Vector2(12, 4), Vector2(-46, 40), Vector2(-26, 40), Vector2(44, 6)]), [Color("1a1420")]); draw_set_transform(Vector2.ZERO)
	if not l.is_empty(): var q: Aircraft = l[int(_clock / PAGE_S) % l.size()]; UiKit.text(self, Vector2(60, 600), "%s, a %s" % [q.callsign, AircraftTypes.get_type(q.type).get("name", q.type)], 34, Color.WHITE, true); UiKit.text(self, Vector2(60, 640), "seen %s" % ("on its way to us" if q.is_arrival else "at the gates"), 25, Color(1, 1, 1, 0.75))

func _ticker() -> void:
	draw_rect(Rect2(0, size.y - 62, size.x, 62), Color(0, 0, 0, 0.55)); var s := "   +++   ".join(news()); var w := UiKit.width(s, 26) + 200.0; UiKit.text(self, Vector2(size.x - fmod(_clock * 90.0, w + size.x), size.y - 22), s, 26, Color.WHITE)
