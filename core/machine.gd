class_name Machine
extends Control
## The computer behind a screen. It lies over the panel's picture inside the same viewport: invisible while everything works,
## and in charge of what you see while the machine starts, waits for you to sign on, hangs, updates or loses its feed.
## Career mode sets the spec (model, age, speed) and causes trouble; the panels underneath never need to know.

signal state_changed(state)
enum S { RUN, OFF, BOOT, SIGN_ON, FROZEN, NO_SIGNAL, UPDATE, CRASHED }

const BG := Color(0.012, 0.016, 0.022)
const INK := Color(0.78, 0.83, 0.86)
const DIM := Color(0.42, 0.49, 0.54)
const GOOD := Color(0.42, 0.80, 0.55)
const WARN := Color(0.96, 0.74, 0.36)

var state: S = S.RUN
var title := ""
var position_name := ""
var touch := true                ## false: a mouse pointer is drawn
var system := "Kestrel Console"
var version := "7.2.1"
var speed := 1.0                 ## 1 = modern; an old laptop is about 0.35
var lag := 0.0                   ## s between touching and anything happening
var feed := "Radar feed"         ## what this screen depends on
var controller := ""             ## who is signed on
var _t := 0.0
var _len := 0.0
var _lines: Array = []           ## [time it appears, text, result]
var _ptr := Vector2(-100, -100)
var _rings: Array = []           ## touches: [point, age]
var _then := S.RUN
var _f := 1.0                    ## text scale for this screen's resolution
var screen: PanelScreen          ## the screen it stands behind, or null

func setup(panel_title: String, ctx: Dictionary, px: Vector2) -> Machine:
	title = panel_title; size = px; _f = clampf(minf(px.x, px.y) / 900.0, 0.65, 1.7)
	position_name = Airport.POSITION_NAMES.get(ctx.get("position", &""), "")
	mouse_filter = Control.MOUSE_FILTER_IGNORE; z_index = 100
	return self

func busy() -> bool: return state != S.RUN
func dark() -> bool: return state == S.OFF

func _go(s: S, seconds := 0.0) -> void:
	state = s; _t = 0.0; _len = seconds
	mouse_filter = Control.MOUSE_FILTER_IGNORE if s == S.RUN else Control.MOUSE_FILTER_STOP
	set_process(true); queue_redraw(); state_changed.emit(s)

func turn_off() -> void: controller = ""; _go(S.OFF)
func run() -> void: _go(S.RUN)

## Starts up the way real equipment does: a self-test you can read, then the program, then (if wanted) the sign-on page.
func boot(sign_on := false) -> void:
	_then = S.SIGN_ON if sign_on else S.RUN
	var k := 1.0 / maxf(speed, 0.1); var t := 0.25; _lines = []
	var cards := [["%s  %s" % [system, version], "", 0.25], ["Memory test", "OK", 0.45], ["Storage", "OK", 0.2], ["Display %d x %d" % [int(size.x), int(size.y)], "OK", 0.15],
		["Network", "1 Gb/s" if speed > 0.6 else "Wi-Fi, 2 bars", 0.35], ["Clock", "synchronised", 0.15], ["Halden Bay airport map, revision 118", "loaded", 0.4], [feed + " A", "connected", 0.45], [feed + " B", "standby", 0.2], ["Starting " + title, "", 0.6]]
	for c in cards: t += c[2] * k; _lines.append([t, c[0], c[1]])
	_go(S.BOOT, t + 0.5 * k)

func sign_on_page() -> void: _go(S.SIGN_ON)
## Hangs: the picture stays exactly as it was. That is the danger: it looks fine until you notice the clock has stopped.
func freeze(seconds: float) -> void: _then = S.CRASHED; _go(S.FROZEN, seconds)
func lose_signal(seconds: float) -> void: _then = S.RUN; _go(S.NO_SIGNAL, seconds)
func crash(seconds := 6.0) -> void: _go(S.CRASHED, seconds)
func update_to(v: String, seconds := 20.0) -> void: set_meta("to", v); _go(S.UPDATE, seconds)

func pointer(p: Vector2, pressed := false) -> void:
	_ptr = p
	if pressed and touch: _rings.append([p, 0.0]); set_process(true)
	if pressed and state == S.SIGN_ON: _go(S.RUN); Bus.ui_sound.emit("confirm")
	if not touch or pressed: queue_redraw()

func pointer_left() -> void: _ptr = Vector2(-100, -100); queue_redraw()

## Only while something moves: a machine that simply works, or is off, does nothing at all.
func _process(dt: float) -> void:
	if not _rings.is_empty():
		for r in _rings: r[1] += dt
		_rings = _rings.filter(func(r): return r[1] < 0.32); queue_redraw()
	if state == S.RUN or state == S.OFF:
		if _rings.is_empty(): set_process(false)
		return
	_t += dt
	if state != S.FROZEN and state != S.NO_SIGNAL and (screen == null or screen.seen()): queue_redraw()      # "No signal" stands still
	if _len <= 0.0 or _t < _len: return
	match state:
		S.BOOT: _go(_then); Bus.ui_sound.emit("confirm")
		S.FROZEN: crash()
		S.CRASHED: boot()
		S.UPDATE: version = str(get_meta("to", version)); boot()
		_: _go(S.RUN)

# ------------------------------------------------------------------ drawing
func _text(p: Vector2, s: String, px: float, col := INK, mono := false, bold := false) -> void:
	UiKit.text(self, p + Vector2(0, px * _f * 0.95), s, int(px * _f), col, bold, mono)   # p is the top left corner

func _centre(y: float, s: String, px: float, col := INK, bold := false) -> void:
	_text(Vector2((size.x - UiKit.width(s, int(px * _f), bold)) * 0.5, y), s, px, col, false, bold)

func _bar(y: float, k: float, w := 0.42) -> void:
	var r := Rect2(size.x * (1.0 - w) * 0.5, y, size.x * w, 6.0 * _f)
	draw_rect(r, Color(1, 1, 1, 0.10)); draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y)), Color(0.36, 0.72, 0.86))

func _draw() -> void:
	var m := 54.0 * _f; var h := size.y
	match state:
		S.OFF: draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK); return
		S.BOOT:
			draw_rect(Rect2(Vector2.ZERO, size), BG)
			var y := m
			for l in _lines:
				if _t < l[0]: break
				var head: bool = l == _lines[0]
				_text(Vector2(m, y), l[1], 24.0 if head else 20.0, INK if head else DIM, not head, head)
				if l[2] != "": _text(Vector2(size.x - m - UiKit.width(l[2], int(20 * _f), false, true), y), l[2], 20.0, GOOD if l[2] in ["OK", "connected", "loaded", "synchronised"] else WARN, true)
				y += (50.0 if head else 33.0) * _f
			if fmod(_t, 0.9) < 0.5: draw_rect(Rect2(m, y + 4.0, 11.0 * _f, 20.0 * _f), DIM)
			_bar(h - m, _t / _len, 1.0 - 2.0 * m / size.x)
		S.SIGN_ON:
			draw_rect(Rect2(Vector2.ZERO, size), BG)
			_text(Vector2(m, m), Airport.NAME, 20.0, DIM); var clk := UiKit.clock(); _text(Vector2(size.x - m - UiKit.width(clk, int(20 * _f), false, true), m), clk, 20.0, DIM, true)
			_centre(h * 0.36, position_name if position_name != "" else title, 46.0, INK, true); _centre(h * 0.36 + 62.0 * _f, title if position_name != "" else "", 22.0, DIM)
			var b := Rect2(size.x * 0.5 - 170.0 * _f, h * 0.60, 340.0 * _f, 72.0 * _f)
			UiKit.box(self, b, Color(0.10, 0.34, 0.42), int(6 * _f), Color(0.36, 0.72, 0.86, 0.5 + 0.3 * sin(_t * 2.4)), 2); _centre(b.position.y + 19.0 * _f, "Open position", 26.0, INK, true)
			_centre(h - m - 10.0 * _f, "The log records who is on duty from this moment", 17.0, DIM)
		S.NO_SIGNAL:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.005, 0.008))
			var b := Rect2(size * 0.5 - Vector2(190, 52) * _f, Vector2(380, 104) * _f); UiKit.box(self, b, Color(0.05, 0.07, 0.09), int(4 * _f), Color(1, 1, 1, 0.14), 1)
			_centre(b.position.y + 20.0 * _f, "No signal", 28.0, INK, true); _centre(b.position.y + 60.0 * _f, feed + " lost", 18.0, WARN)
		S.UPDATE:
			draw_rect(Rect2(Vector2.ZERO, size), BG)
			_centre(h * 0.40, "Installing version %s" % get_meta("to", ""), 32.0, INK, true); _bar(h * 0.52, _t / maxf(_len, 0.1)); _centre(h * 0.56, "%d%%. Do not switch off." % int(100.0 * clampf(_t / maxf(_len, 0.1), 0.0, 1.0)), 20.0, DIM)
		S.CRASHED:
			draw_rect(Rect2(Vector2.ZERO, size), BG)
			_text(Vector2(m, m), title + " stopped", 30.0, WARN, false, true)
			var y := m + 62.0 * _f
			for s in ["%s %s" % [system, version], "The display program did not answer for 30 seconds.", "Last picture saved. Flight data is safe.", "", "Restarting in %d s" % ceili(maxf(_len - _t, 0.0))]: _text(Vector2(m, y), s, 20.0, DIM, true); y += 34.0 * _f
	for r in _rings:
		var k: float = r[1] / 0.32; draw_arc(r[0], lerpf(10.0, 34.0, k) * _f, 0.0, TAU, 32, Color(0.75, 0.92, 1.0, (1.0 - k) * 0.55), 2.5 * _f, true)
	if not touch and _ptr.x >= 0.0 and state != S.OFF:
		var a := PackedVector2Array([Vector2(0, 0), Vector2(0, 21), Vector2(5, 16.5), Vector2(8.6, 24.5), Vector2(12.2, 23), Vector2(8.7, 15.2), Vector2(15.2, 15.2)])
		for i in a.size(): a[i] = _ptr + a[i] * _f
		draw_colored_polygon(a, Color.BLACK if state != S.FROZEN else DIM); a.append(a[0]); draw_polyline(a, Color.WHITE, 1.6 * _f, true)
