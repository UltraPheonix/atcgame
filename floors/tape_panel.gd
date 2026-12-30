extends PanelCommon
## The desk of the recording archive: plays the last five minutes of the whole airport again, as a map with the words that were spoken. The black box is
## inquiry/recorder.gd. Drag the line, change the speed, jump from warning to warning, touch a plane to follow it. Panel "arch_tape" (1280 x 800).

const Touch := preload("res://tower/interior/power_screen.gd").Touch
const MAP := Rect2(16, 72, 800, 560)
const BAR := Rect2(110, 668, 1060, 26)

var touch := Touch.new()
var tape: RefCounted = null             ## a cut of the recording, so that nothing runs away while one watches
var t := 0.0
var playing := false
var speed := 2.0
var follow := -1
var zoom := 0                           ## 0 the airport, 1 the last miles before the runways
var _drag := false

func build() -> void: rate = 0.05; mouse_exited.connect(func() -> void: touch.leave())
func fresh() -> void: tape = null; playing = false; follow = -1

static func recorder() -> RefCounted:
	var m: Variant = Game.main.mods.get("menu") if Game.main != null and "mods" in Game.main else null
	return m.inquiry.recorder if m != null and m.get("inquiry") != null else null
## Takes the last minutes off the live tape.
func load_tape(seconds := 300.0) -> bool:
	var r := recorder(); if r == null or r.rec.tracks.is_empty(): return false
	tape = r.snapshot(maxf(r.rec.from, Sim.time - seconds), Sim.time); t = tape.from; playing = true; follow = -1; queue_redraw(); return true

func tick(dt: float) -> void:
	if tape != null and playing: t += dt * speed; if t >= tape.to: t = tape.to; playing = false
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton: accept_event()
	if tape != null and e is InputEventMouse and (_drag or e is InputEventMouseButton and e.pressed and BAR.grow(14).has_point(e.position)):
		_drag = not (e is InputEventMouseButton and not e.pressed); t = lerpf(tape.from, tape.to, clampf((e.position.x - BAR.position.x) / BAR.size.x, 0, 1)); queue_redraw(); return
	if touch.input(e): queue_redraw()

func spoken() -> Array: return tape.events.filter(func(q: Dictionary) -> bool: return q.kind == "radio" and str(q.get("text", "")) != "")
func warnings() -> Array: return tape.events.filter(func(q: Dictionary) -> bool: return q.kind in ["alert", "emergency"])
func jump() -> void:
	for a in warnings(): if a.t > t + 6.0: t = a.t - 5.0; playing = true; queue_redraw(); return
	var w := warnings(); if not w.is_empty(): t = maxf(tape.from, w[0].t - 5.0); playing = true; queue_redraw()

func paint() -> void:
	touch.begin(); var r := recorder()
	title_bar("Recordings", "the last 5 minutes" if tape == null else "a copy, %s long" % UiKit.mmss(tape.to - tape.from))
	if tape == null:
		UiKit.label(self, Rect2(140, 170, 1000, 60), "Everything said and flown is recorded.", 34, UiKit.TEXT, UiKit.CENTER, true); UiKit.label(self, Rect2(140, 226, 1000, 50), "Play it again to see what happened, and in which order.", 24, UiKit.DIM, UiKit.CENTER)
		var ready: bool = r != null and not r.rec.tracks.is_empty(); var x := 220.0
		for q in [["Last minute", 60.0], ["Last 2 minutes", 120.0], ["Last 5 minutes", 300.0]]: touch.button(self, Rect2(x, 340, 268, 96), q[0], load_tape.bind(q[1]), {"fs": 26, "off": not ready}); x += 286.0
		if not ready: UiKit.label(self, Rect2(140, 460, 1000, 50), "The tape is still empty. Come back when planes have moved.", 22, UiKit.WARN, UiKit.CENTER)
		return
	_map(); _words()
	UiKit.label(self, Rect2(16, BAR.position.y - 4, 88, 34), UiKit.mmss(t - tape.from), 22, UiKit.TEXT, UiKit.LEFT, true, true); UiKit.label(self, Rect2(size.x - 104, BAR.position.y - 4, 88, 34), UiKit.mmss(tape.to - tape.from), 22, UiKit.DIM, UiKit.RIGHT, false, true)
	UiKit.box(self, BAR, WELL, 4, UiKit.LINE, 1); var span := maxf(tape.to - tape.from, 0.1); var k: float = (t - tape.from) / span; draw_rect(Rect2(BAR.position + Vector2(2, 2), Vector2((BAR.size.x - 4) * k, BAR.size.y - 4)), Color(UiKit.ACCENT, 0.35))
	for s in spoken(): var a: float = BAR.position.x + BAR.size.x * (s.t - tape.from) / span; draw_line(Vector2(a, BAR.position.y + 5), Vector2(a, BAR.end.y - 5), Color(UiKit.GOOD, 0.45), 2.0)
	for s in warnings(): var a: float = BAR.position.x + BAR.size.x * clampf((s.t - tape.from) / span, 0, 1); draw_rect(Rect2(a - 2, BAR.position.y - 5, 4, BAR.size.y + 10), UiKit.ALERT)
	draw_rect(Rect2(BAR.position.x + BAR.size.x * k - 3, BAR.position.y - 8, 6, BAR.size.y + 16), UiKit.TEXT)
	var y := 716.0; var at := 16.0
	var pad := func(x: float, w: float, s: String, f: Callable, o := {}) -> void: touch.button(self, Rect2(x, y, w, 64), s, f, o)
	pad.call(at, 150, "Pause" if playing else "Play", func() -> void: playing = not playing; if playing and t >= tape.to - 0.05: t = tape.from); at += 160.0
	pad.call(at, 130, "Back 10 s", func() -> void: t = maxf(tape.from, t - 10.0)); at += 140.0
	for q in [1.0, 2.0, 4.0]: pad.call(at, 74, "%dx" % int(q), func() -> void: speed = q, {"on": speed == q}); at += 82.0
	pad.call(at, 180, "Next warning", jump, {"off": warnings().is_empty()}); at += 190.0
	pad.call(at, 190, "Final approach" if zoom == 0 else "Airport", func() -> void: zoom = 1 - zoom); at += 200.0
	touch.button(self, Rect2(size.x - 176, y, 160, 64), "New copy", func() -> void: tape = null; playing = false)

func _to(p: Vector3) -> Vector2:
	var s := MAP.size.x / (3900.0 if zoom == 0 else 30000.0); return MAP.get_center() + Vector2(p.x, p.z + (430.0 if zoom == 0 else 600.0)) * s
func _map() -> void:
	UiKit.box(self, MAP, WELL, 4, UiKit.LINE, 1); var s := MAP.size.x / (3900.0 if zoom == 0 else 30000.0)
	if zoom == 0:
		for k in Airport.edges: var e: Dictionary = Airport.edges[k]; if e.kind != "runway": draw_line(_to(Airport.nodes[e.a].p), _to(Airport.nodes[e.b].p), Color("1d3140"), 5.0, true)
	for p in Airport.PAIRS: var q: Dictionary = Airport.PAIRS[p]; draw_line(_to(Vector3(q.x0, 0, q.z)), _to(Vector3(q.x1, 0, q.z)), Color("4a5a66"), maxf(3.0, 60.0 * s)); if zoom == 0: UiKit.label(self, Rect2(_to(Vector3(-500, 0, q.z)) + Vector2(0, -34), Vector2(200, 24)), p, 17, UiKit.FAINT, UiKit.CENTER)
	if zoom == 1: for side in [-1, 1]: for nm in [2, 4, 6]: var c := _to(Vector3(side * (1600.0 + nm * 1852.0), 0, -600)); if MAP.has_point(c): draw_line(c - Vector2(0, 14), c + Vector2(0, 14), UiKit.LINE2, 2.0); UiKit.label(self, Rect2(c + Vector2(-20, 16), Vector2(40, 22)), str(nm), 16, UiKit.FAINT, UiKit.CENTER)
	var busy: Array = []; for a in tape.events: if a.kind == "alert" and a.t <= t and t < a.t + 12.0: busy.append_array(a.ids)
	for id in tape.tracks:
		var tr: Variant = tape.tracks[id]; if tr.size() < 1 or t < tr.first_t() - 0.5 or t > tr.last_t() + 1.0: continue
		var at := _to(tr.pos(t)); if not MAP.grow(-14).has_point(at): continue
		var moving: bool = tr.val(t, 9) > 1.0; if not moving and zoom == 1: continue
		var c: Color = UiKit.ALERT if id in busy else (UiKit.ARR if tr.is_arrival else UiKit.DEP); if not moving: c = Color(c, 0.45)
		var old := at
		if moving: for i in range(1, 9): var q := _to(tr.pos(maxf(tr.first_t(), t - i * 3.0))); if MAP.has_point(q): draw_line(old, q, Color(c, 0.5 - i * 0.055), 2.0, true); old = q
		UiKit.tri(self, at, 9.0 if moving else 6.0, deg_to_rad(tr.val(t, 4) - 90.0), c); if id == follow: draw_arc(at, 20, 0, TAU, 32, UiKit.TEXT, 2.0, true)
		if moving or id == follow or id in busy:
			UiKit.text(self, at + Vector2(14, -6), tr.callsign, 17, c, true); if not tr.on_ground(t): UiKit.text(self, at + Vector2(14, 12), "%d ft  %d kt" % [roundi(tr.alt(t) / 100.0) * 100, roundi(tr.val(t, 9))], 15, UiKit.DIM)
		touch.area(Rect2(at - Vector2(16, 16), Vector2(32, 32)), func() -> void: follow = id if follow != id else -1, "track %d" % id)
	if follow in tape.tracks: var f: Variant = tape.tracks[follow]; UiKit.label(self, Rect2(MAP.position + Vector2(14, MAP.size.y - 44), Vector2(700, 36)), "%s  %s  %d kt  %d ft" % [f.callsign, AircraftTypes.get_type(f.type).get("name", f.type), roundi(f.val(t, 9)), roundi(maxf(0.0, f.alt(t)))], 20, UiKit.TEXT)

func _words() -> void:
	var r := Rect2(832, 72, 432, 560); card(r, "Radio"); var said: Array = tape.events.filter(func(q: Dictionary) -> bool: return q.t <= t and (q.kind == "alert" or q.kind == "radio" and str(q.get("text", "")) != "" and (follow < 0 or follow in q.ids)))
	var y := r.end.y - 14.0
	for i in range(said.size() - 1, -1, -1):
		var q: Dictionary = said[i]; var warn: bool = q.kind == "alert"; var from := "Warning" if warn else ("Tower" if q.from == "ATC" else str(q.cs)); var l := UiKit.wrap(str(q.text), r.size.x - 32, 18); var h := l.size() * 23.0 + 28.0
		if y - h < r.position.y + 44: break
		y -= h; var c: Color = UiKit.ALERT if warn else (UiKit.ACCENT if q.from == "ATC" else UiKit.ARR); UiKit.text(self, Vector2(r.position.x + 16, y + 16), from, 16, c, true); UiKit.label(self, Rect2(r.position.x + 200, y, r.size.x - 216, 22), UiKit.mmss(q.t - tape.from), 15, UiKit.FAINT, UiKit.RIGHT)
		for k in l.size(): UiKit.text(self, Vector2(r.position.x + 16, y + 38 + k * 23), l[k], 18, UiKit.TEXT if t - q.t < 6.0 else UiKit.DIM)
	if said.is_empty(): UiKit.label(self, r, "Nothing said yet", 20, UiKit.FAINT, UiKit.CENTER)
