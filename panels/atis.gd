extends PanelCommon
## The recorded information broadcast: what is on the air, what has changed since, remarks, and the next letter.

const TOP := 68.0
const LETTER := Rect2(14, 68, 262, 330)
const TABLE := Rect2(290, 68, 696, 330)
const TEXT := Rect2(14, 410, 972, 148)
const NOTES := Rect2(14, 570, 650, 176)
const REMARKS := [ # wet runways, storms, low visibility and hold short readbacks are added by the recorder itself
	["birds", "Birds", "Birds in the vicinity of the airport"], ["shear", "Wind shear", "Low level wind shear reported on final"], ["braking", "Braking medium", "Braking action medium"],
	["delay", "Delays", "Expect departure delays"], ["works", "Works on taxiways", "Caution, men and equipment beside the taxiways"], ["crane", "Crane", "Crane operating two miles north of the airport"],
	["lights", "Lights out", "Some taxiway lights out of service"], ["vehicles", "Vehicles", "Vehicles operating beside the runways"]]

var _chips := {}
var _publish: UiKit.Btn
var _listen: UiKit.Btn
var _read_t := -1.0              ## seconds into the broadcast while it plays, -1 when silent
var _flash := 0.0
var _voice := false

func build() -> void:
	var p := NOTES.position + Vector2(12, 40); var x := 0.0; var y := 0.0
	for q in REMARKS:
		var b := UiKit.Btn.new(q[1], UiKit.Btn.NORMAL, 20, Vector2(UiKit.width(q[1], 20) + 26, 38)); b.pressed.connect(_toggle.bind(q)); b.accent = UiKit.WARN
		if x + b.custom_minimum_size.x > NOTES.size.x - 24: x = 0.0; y += 44.0
		b.position = p + Vector2(x, y); x += b.custom_minimum_size.x + 8; add_child(b); _chips[q[0]] = b
	_listen = UiKit.Btn.new("Listen", UiKit.Btn.NORMAL, 22, Vector2(230, 46)); _listen.position = LETTER.position + Vector2(16, LETTER.size.y - 60); _listen.pressed.connect(listen); add_child(_listen)
	_publish = UiKit.Btn.new("Publish", UiKit.Btn.PRIMARY, 26, Vector2(280, 62)); _publish.position = Vector2(size.x - 14 - 14 - 280, NOTES.end.y - 76); _publish.sound = ""; _publish.pressed.connect(publish); add_child(_publish)
	Bus.atis_changed.connect(func(_l, _t): _flash = 1.0; _stop(); tick(0.0))

func fresh() -> void: _stop()

func mod() -> Variant: return Sim.get("atis_mod")

func next_letter() -> String:
	if mod() != null: return mod().next_letter()
	return char(65 + (str(Sim.atis.get("letter", "A")).unicode_at(0) - 64) % 26)

static func word(l: String) -> String:
	return str(FlightPlans.PHONETIC.get(l, l)).capitalize()

func has_note(key: String) -> bool:
	return mod() != null and mod().notices.any(func(n): return n.key == "remark_" + key)

func _toggle(q: Array) -> void:
	if mod() == null: return
	if has_note(q[0]): mod().remove_notice("remark_" + q[0])
	else: mod().add_notice("remark_" + q[0], q[2])
	mod()._chk = 0.0; tick(0.0)

func publish() -> void:
	Sim.publish_atis(next_letter()); Bus.ui_sound.emit("confirm"); Bus.toast.emit("Information %s is on the air" % word(Sim.atis.letter), "good")

func listen() -> void:
	if _read_t >= 0.0: _stop(); return
	_voice = Radio.has_method("play_atis") and Radio.play_atis(); _read_t = 0.0

func _stop() -> void:
	_read_t = -1.0
	if _voice and Radio.has_method("stop_atis"): Radio.stop_atis()
	_voice = false

func tick(d: float) -> void:
	_flash = maxf(0.0, _flash - maxf(d, rate) * 0.8)
	if _read_t >= 0.0:
		_read_t += maxf(d, 0.0)
		if _voice and not Radio.get("atis_playing"): _stop()
		elif not _voice and _read_t * 15.0 > str(Sim.atis.get("text", "")).length(): _stop()
	_listen.text = "Stop" if _read_t >= 0.0 else "Listen"; _listen.on = _read_t >= 0.0
	for k in _chips: _chips[k].on = has_note(k); _chips[k].set_disabled_soft(mod() == null)
	_publish.text = "Publish %s" % word(next_letter()); _publish.kind = UiKit.Btn.PRIMARY if Sim.atis.get("stale", false) else UiKit.Btn.NORMAL
	again()

# ------------------------------------------------------------------ broadcast against now
static func _wind(s: Dictionary) -> String:
	if s.kt < 2.5: return "calm"
	return "%s at %d%s" % [Units.hdg3(snappedf(s.dir, 10.0)), roundi(s.kt), ", gusts %d" % roundi(s.gust) if s.gust > 0.0 else ""]

static func _ceil(c: float) -> String: return "none" if c > 30000.0 else PanelCommon.thousands(int(snappedf(c, 100.0))) + " ft"

static func _sky(s: Dictionary) -> String:
	var out := [] if s.precip == "none" else [str(s.precip)]
	if s.thunder: out.append("thunderstorm")
	return "dry" if out.is_empty() else ", ".join(out)

## [name, on the air, now, differs, matters]
func rows() -> Array:
	var m = mod()
	if m == null or m.issued.is_empty(): return []
	var o: Dictionary = m.issued; var n: Dictionary = m._snapshot(); var out := []
	var turned: bool = maxf(n.kt, o.kt) >= 6.0 and absf(Units.turn(o.dir, n.dir)) >= 30.0
	out.append(["Wind", _wind(o), _wind(n), turned or absf(n.kt - o.kt) >= 6.0 or (n.gust > 0.0) != (o.gust > 0.0)])
	out.append(["Visibility", PanelCommon.miles(o.vis), PanelCommon.miles(n.vis), m._vis_cat(n.vis) != m._vis_cat(o.vis) and maxf(n.vis, o.vis) / minf(n.vis, o.vis) > 1.25])
	out.append(["Ceiling", _ceil(o.ceil), _ceil(n.ceil), m._ceil_cat(n.ceil) != m._ceil_cat(o.ceil) and absf(n.ceil - o.ceil) > 150.0])
	out.append(["Weather", _sky(o), _sky(n), _sky(o) != _sky(n)])
	out.append(["Altimeter", "%.2f" % o.alt, "%.2f" % n.alt, absf(n.alt - o.alt) >= 0.03])
	for q in [["Landing", "arr"], ["Departing", "dep"]]: var was := _ends(o[q[1]], o.notes); var is_ := _ends(n[q[1]], n.notes); out.append([q[0], was, is_, was != is_])
	return out

## "27R (closed)": a runway counts as closed when a notice says so, on the air or in the next recording.
static func _ends(l: Array, notes: Array) -> String:
	return "none" if l.is_empty() else ", ".join(l.map(func(e): return str(e) + (" (closed)" if Airport.RWY.has(e) and ("closed_" + str(Airport.RWY[e].pair)) in notes else "")))

## Why a new recording is due. The recorder only says that notices have changed; here is which one.
func _due() -> String:
	var m = mod(); var why: String = m.stale_why if m != null else ""
	if why == "" or not why.begins_with("Airfield notices") or m.issued.is_empty(): return why
	var new_: Array = m.notices.filter(func(n): return not n.key in m.issued.notes)
	if new_.is_empty(): return "A notice on the air is no longer true"
	return "New: %s" % new_[0].text + ("" if new_.size() == 1 else ", and %d more" % (new_.size() - 1))

## Everything the page shows, put together once; what is below draws only from it.
func find() -> Variant:
	var stale: bool = Sim.atis.get("stale", false); var said := REMARKS.filter(func(q): return has_note(q[0])).map(func(q): return q[2])
	return {"stale": stale, "letter": str(Sim.atis.get("letter", "A")), "why": _due(), "flash": _flash, "lamp": not stale or UiKit.blink(1.0), "time": PanelCommon.clock_at(Sim.atis.get("time", 0.0)), "clock": UiKit.clock(), "said": said, "mine": Game.is_player(&"DEL"), "rows": rows(),
		"text": str(Sim.atis.get("text", "")), "read": _read_t, "fast": _voice and Radio.get("_atis_speaker") != null, "turn": int(Time.get_ticks_msec() / 8000)}
func look() -> Variant: return found()
func paint() -> void:
	var f: Dictionary = found(); var stale: bool = f.stale; var l: String = f.letter; var why: String = f.why
	title_bar("Airport information", "ATIS " + str(Airport.FREQ.get(&"ATIS", "")), UiKit.DIM)
	var edge := UiKit.WARN if stale else UiKit.LINE2
	UiKit.box(self, LETTER, PanelCommon.WELL, 6, UiKit.mix(edge, UiKit.GOOD, f.flash), 2)
	UiKit.label(self, Rect2(LETTER.position + Vector2(0, 14), Vector2(LETTER.size.x, 150)), l, 158, UiKit.TEXT if not stale else UiKit.WARN, UiKit.CENTER, true)
	UiKit.label(self, Rect2(LETTER.position + Vector2(0, 172), Vector2(LETTER.size.x, 38)), word(l), 28, UiKit.TEXT, UiKit.CENTER)
	var c := LETTER.position + Vector2(28, 240); PanelCommon.lamp(self, c, 8.0, UiKit.WARN if stale else UiKit.GOOD, f.lamp)
	UiKit.label(self, Rect2(c + Vector2(20, -17), Vector2(210, 34)), "Recorded %s" % f.time, 21, UiKit.WARN if stale else UiKit.DIM)
	_table(f.rows); _broadcast(f)
	UiKit.box(self, NOTES, PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(NOTES.position + Vector2(14, 6), Vector2(400, 30)), "Remarks for the next recording", 21, UiKit.DIM)
	var said: Array = f.said
	var words := ". ".join(said) + "." if not said.is_empty() else "No remarks"; var fs := 20; var ls := UiKit.wrap(words, NOTES.size.x - 28, fs)
	if ls.size() > 2: fs = 18; ls = UiKit.wrap(words, NOTES.size.x - 28, fs)
	if ls.size() > 2: fs = 20; ls = PackedStringArray(["These %d remarks go into the next recording." % said.size()])      # the lit buttons say which
	for i in ls.size(): UiKit.label(self, Rect2(NOTES.position.x + 14, NOTES.end.y - 28 + (i - ls.size() * 0.5) * (fs + 3), NOTES.size.x - 28, fs + 3), ls[i], fs, UiKit.WARN if not said.is_empty() else UiKit.DIM)
	var r := Rect2(NOTES.end.x + 12, NOTES.position.y, size.x - 14 - NOTES.end.x - 12, NOTES.size.y); UiKit.box(self, r, PanelCommon.CARD, 6, edge if stale else UiKit.LINE, 1)
	para(r.position + Vector2(16, 8), r.size.x - 32, (why + "." if why != "" else "The recording is out of date.") if stale else ("Nothing important has changed since the recording." if f.mine else "A colleague on Delivery keeps this current."), 21, UiKit.WARN if stale else UiKit.DIM, 1.3, 3)

func _table(l: Array) -> void:
	UiKit.box(self, TABLE, PanelCommon.CARD, 6, UiKit.LINE, 1); var x := TABLE.position.x; var y := TABLE.position.y + 6
	UiKit.label(self, Rect2(x + 170, y, 240, 32), "On the air", 21, UiKit.DIM); UiKit.label(self, Rect2(x + 430, y, 240, 32), "Now", 21, UiKit.DIM); y += 34
	if l.is_empty(): UiKit.label(self, Rect2(x + 16, y + 40, 600, 40), "No observations to compare with", 22, UiKit.FAINT)
	for i in l.size():
		var q: Array = l[i]; var r := Rect2(x + 6, y, TABLE.size.x - 12, 40)
		if q[3]: UiKit.box(self, r.grow(-1), Color(UiKit.WARN, 0.14), 4, Color(UiKit.WARN, 0.5), 1)
		elif i % 2 == 0: draw_rect(r, Color(1, 1, 1, 0.022))
		UiKit.label(self, Rect2(x + 18, y, 150, 40), q[0], 22, UiKit.DIM); UiKit.label(self, Rect2(x + 170, y, 244, 40), q[1], 23, UiKit.TEXT if not q[3] else UiKit.DIM)
		if q[3]: PanelCommon.arrow(self, Vector2(x + 396, y + 20), Vector2(x + 418, y + 20), UiKit.WARN, 2.0, 7.0)
		UiKit.label(self, Rect2(x + 430, y, 256, 40), q[2], 23, UiKit.WARN if q[3] else UiKit.TEXT, UiKit.LEFT, q[3]); y += 40.5

## The whole broadcast: up to six lines at once, a longer one turns its page by itself (dots at the edge) and follows the voice while it plays.
func _broadcast(f: Dictionary) -> void:
	UiKit.box(self, TEXT, PanelCommon.WELL, 6, UiKit.LINE, 1); var s: String = f.text; var w := TEXT.size.x - 48; var read: float = f.read
	if s.length() <= 1: UiKit.label(self, TEXT, "Nothing recorded yet", 22, UiKit.FAINT, UiKit.CENTER); return
	var fs := 20; var lines := UiKit.wrap(s, w, fs); var per := 5; var lh := 26.0
	if lines.size() > per: fs = 19; lines = UiKit.wrap(s, w, fs); per = 6; lh = 22.5
	var at := read * (14.0 if f.fast else 15.0); var starts := []; var done := 0; var now := 0
	for i in lines.size():
		starts.append(done); done += lines[i].length() + 1
		if read >= 0.0 and at > starts[i]: now = i
	var pages := ceili(lines.size() / float(per)); var page := now / per if read >= 0.0 else int(f.turn) % pages; var y := TEXT.position.y + 27
	for i in range(page * per, mini(lines.size(), page * per + per)):
		var p := Vector2(TEXT.position.x + 16, y); var n := clampi(int(at - starts[i]), 0, lines[i].length()) if read >= 0.0 else 0; var said: String = lines[i].left(n)
		if n > 0: UiKit.text(self, p, said, fs, UiKit.ACCENT)      # the words being read light up
		if n < lines[i].length(): UiKit.text(self, p + Vector2(UiKit.width(said, fs), 0), lines[i].substr(n), fs, UiKit.TEXT if read < 0.0 else UiKit.TEXT.darkened(0.35))
		y += lh
	for i in pages if pages > 1 else 0: draw_circle(Vector2(TEXT.end.x - 14, TEXT.get_center().y + (i - (pages - 1) * 0.5) * 18.0), 4.5, UiKit.ACCENT if i == page else UiKit.LINE2, true, -1.0, true)
