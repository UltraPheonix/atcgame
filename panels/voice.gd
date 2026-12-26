extends PanelCommon
## Voice switch of one position: its frequency, which colleagues are overheard, hotlines to them, guard, and what was said.

const TOP := 66.0
const ROW := 62.0
const ROWS_Y := 176.0
const LOG_Y := 566.0
const ORDER: Array[StringName] = [&"DEL", &"GND", &"TWR", &"APP"]

var _listen := {}                ## pos -> Btn: listen in on an AI position, or transmit on one of your own
var _call := {}                  ## pos -> Btn
var _guard: UiKit.Btn
var _replay: UiKit.Btn
var _vol: UiKit.Slide
var _all: UiKit.Btn
var _view: PanelCommon.Scroller
var _paper: Control
var _notes: Array = []           ## what colleagues answered on the hotline: {time, pos, text}
var _lines: Array = []           ## laid out transcript: {y, h, m, rows, cs}
var _sig := ""
var _fresh_log := true           ## jump to the newest line instead of gliding there
var _wide := false               ## transcript of every monitored frequency instead of only this one
var _level := 0.0
var _repeat := {}                ## message being shown again
var _repeat_t := 0.0
var _speaker: RadioSpeaker
var _key := ""
static var guard_on := true

func build() -> void:
	var y := ROWS_Y
	for p in ORDER:
		var l := UiKit.Btn.new("Listen", UiKit.Btn.NORMAL, 22, Vector2(140, 44)); l.position = Vector2(400, y + 9); l.sound = "switch"; l.pressed.connect(_toggle_listen.bind(p)); add_child(l); _listen[p] = l
		var c := UiKit.Btn.new("Call", UiKit.Btn.NORMAL, 22, Vector2(140, 44)); c.position = Vector2(552, y + 9); c.sound = "phone"; c.pressed.connect(hotline.bind(p)); add_child(c); _call[p] = c
		if p == position_id: c.visible = false
		y += ROW
	_guard = UiKit.Btn.new("Listen", UiKit.Btn.NORMAL, 22, Vector2(140, 44)); _guard.position = Vector2(400, y + 9); _guard.sound = "switch"; _guard.pressed.connect(func(): guard_on = not guard_on; tick(0.0)); add_child(_guard)
	_vol = UiKit.Slide.new("Radio volume", float(Settings.get_v("audio/radio")) if Settings.get_v("audio/radio") != null else 0.8, 20); _vol.position = Vector2(20, 500); _vol.size = Vector2(330, 48); _vol.changed.connect(func(v): Settings.set_v("audio/radio", v)); add_child(_vol)
	_replay = UiKit.Btn.new("Replay last", UiKit.Btn.NORMAL, 22, Vector2(152, 44)); _replay.position = Vector2(540, 506); _replay.pressed.connect(replay); add_child(_replay)
	_all = UiKit.Btn.new("All monitored", UiKit.Btn.TAB, 20, Vector2(160, 44)); _all.position = Vector2(372, 506); _all.pressed.connect(func(): _wide = not _wide; _sig = ""; _fresh_log = true; tick(0.0)); add_child(_all)
	_view = PanelCommon.Scroller.new(); _view.position = Vector2(14, LOG_Y); _view.size = Vector2(size.x - 24, size.y - LOG_Y - 12); _view.stick_bottom = true; add_child(_view)
	_paper = Control.new(); _paper.size = _view.size; _paper.mouse_filter = Control.MOUSE_FILTER_PASS; _paper.draw.connect(_draw_log); _paper.gui_input.connect(_log_input); _view.content.add_child(_paper)
	var fade := Control.new(); fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; fade.position = _view.position; fade.size = Vector2(_view.size.x - 14, 30); add_child(fade) # old lines fade out under the edge
	fade.draw.connect(func(): if _view.offset > 4.0: for i in 10: fade.draw_rect(Rect2(0, i * 3.0, fade.size.x, 3.0), Color(UiKit.BG, 1.0 - i / 10.0)))
	_view.draw.connect(_paper.queue_redraw); _paper.draw.connect(fade.queue_redraw) # only the lines in view are drawn, so scrolling has to redraw
	Bus.radio_message.connect(func(_m): _sig = ""); Bus.staffing_changed.connect(func(): tick(0.0)); Bus.settings_changed.connect(_sync_volume)
	if Radio.get("voices") != null and DisplayServer.get_name() != "headless": _speaker = RadioSpeaker.new(); _speaker.voices = Radio.voices; add_child(_speaker)

func fresh() -> void: _notes.clear(); _sig = ""; _repeat = {}; _fresh_log = true

func _sync_volume() -> void:
	var v: Variant = Settings.get_v("audio/radio")
	if v != null and absf(float(v) - _vol.value) > 0.01: _vol.value = float(v)

# ------------------------------------------------------------------ actions
func _toggle_listen(p: StringName) -> void:
	if Game.is_player(p): Game.set_active_position(p) # your own positions are always heard: choose which one you speak on
	elif Radio.has_method("set_monitor"): Radio.set_monitor(p, not Radio.monitored(p))
	_sig = ""; tick(0.0)

## Asks a colleague how it is going. The answer appears in the transcript, like a voice on the hotline.
func hotline(p: StringName) -> void:
	var said := PanelCommon.briefing(p); var t := " ".join(Array(said.slice(0, 4)).filter(func(x): return not x.begins_with("Last said")))
	if Game.is_player(p): t = "That is your own position. " + t
	_notes.append({"time": Sim.time, "pos": p, "text": short(p) + ": " + t}); _sig = ""; tick(0.0); _view.goal = _view.room()

func last_message() -> Dictionary:
	for i in range(Radio.log.size() - 1, -1, -1):
		var m: Dictionary = Radio.log[i]
		if m.pos == position_id and m.from == "PILOT": return m
	return {}

func replay(m := {}) -> void:
	if m.is_empty(): m = last_message()
	if m.is_empty(): Bus.ui_sound.emit("error"); return
	_repeat = m; _repeat_t = 0.0; _key = ""
	if _speaker != null and Radio.voices.ready_to_speak and Radio.voices.enabled and not str(m.get("spoken", "")).is_empty():
		_key = Radio.voices.prepare(m.spoken, Radio.voices.resolve(_profile(m)), 2)

func _profile(m: Dictionary) -> Dictionary:
	if m.from == "ATC": return RadioVoices.PLAYER_VOICE if m.get("player", false) else RadioVoices.STAFF_VOICES.get(m.pos, RadioVoices.PLAYER_VOICE)
	for a in Sim.aircraft: if a.id == m.get("ac_id", -1): return RadioVoices.profile(a.voice)
	return RadioVoices.profile(int(m.get("ac_id", 0)))

# ------------------------------------------------------------------ every tenth of a second
func tick(d: float) -> void:
	var on_air := Radio.speaking(position_id); var talking := not on_air.is_empty()
	_level = lerpf(_level, (0.55 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.011) * sin(Time.get_ticks_msec() * 0.0173))) if talking else 0.0, 0.5)
	for p in ORDER:
		if Game.is_player(p): var on: bool = Game.active_position == p; _listen[p].on = on; _listen[p].text = "Transmit"
		else: var hears: bool = Radio.monitored(p) if Radio.has_method("monitored") else false; _listen[p].on = hears; _listen[p].text = "Listening" if hears else "Listen"
		_call[p].badge = PanelCommon.callers(p).size() if Game.is_player(p) else 0
	_guard.on = guard_on; _guard.text = "Listening" if guard_on else "Listen"; _all.on = _wide; _replay.set_disabled_soft(last_message().is_empty())
	if not _repeat.is_empty():
		_repeat_t += maxf(d, 0.1)
		if _key != "" and _speaker != null:
			var c: Dictionary = Radio.voices.clip(_key)
			if not c.is_empty(): _speaker.open(_key, float(_profile(_repeat).get("pitch", 1.0)), c.length + 0.5, false, true); _key = ""; _repeat_t = 0.0
			elif Radio.voices.has_failed(_key): _key = ""
		if _repeat_t > maxf(3.0, float(_repeat.get("dur", 3.0))): _repeat = {}
	_layout_log(); queue_redraw(); _paper.queue_redraw()

## Distress on a frequency nobody at this desk hears comes in over guard.
func guard_call() -> Dictionary:
	for i in range(Radio.log.size() - 1, -1, -1):
		var m: Dictionary = Radio.log[i]
		if Sim.time - m.time > 90.0: break
		if m.from == "PILOT" and (m.text.to_lower().begins_with("mayday") or m.text.to_lower().contains("pan pan") or m.text.to_lower().contains("mayday")): return m
	return {}

# ------------------------------------------------------------------ transcript
func _shown(m: Dictionary) -> bool:
	return m.pos == position_id or (_wide and (Radio.is_audible(m.pos) if Radio.has_method("is_audible") else true))

func _layout_log() -> void:
	var sig := "%d %d %s" % [Radio.log.size(), _notes.size(), _wide]
	if sig == _sig: return
	_sig = sig; _lines.clear()
	var l: Array = Radio.log.slice(-160).filter(_shown).slice(-60).map(func(m): return {"time": m.time, "m": m})
	for n in _notes.slice(-8): l.append({"time": n.time, "n": n})
	l.sort_custom(func(a, b): return a.time < b.time)
	var y := 6.0; var w := _paper.size.x - 116.0
	for e in l:
		var t: String = e.m.text if e.has("m") else e.n.text
		if e.has("m") and _wide and e.m.pos != position_id: t = "(%s) %s" % [UiKit.pos_name(e.m.pos), t]
		var rows := UiKit.wrap(PanelCommon.full_freqs(t), w, 21); e.rows = rows; e.y = y; e.h = rows.size() * 27.0 + 9.0; y += e.h; _lines.append(e)
	var stay: bool = _view.goal >= _view.room() - 70.0; var first: bool = _fresh_log; _fresh_log = false
	_view.content.size = Vector2(_view.size.x, maxf(y, _view.size.y)); _paper.size = Vector2(_view.size.x - 12, _view.content.size.y); _view.content_h = y
	if first: _view.to_end()
	elif stay: _view.goal = _view.room()

func _log_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT): return
	for l in _lines:
		if e.position.y >= l.y and e.position.y < l.y + l.h and l.has("m"):
			for a in Sim.aircraft: if a.id == l.m.get("ac_id", -1): PanelCommon.pick(a)

func _draw_log() -> void:
	var help_on := PanelCommon.help() != "expert"; var a: float = _view.offset - 60.0; var b: float = _view.offset + _view.size.y + 10.0; var sel: int = Game.selected.id if Game.selected != null else -1
	if _lines.is_empty(): UiKit.label(_paper, Rect2(12, 10, 500, 30), "Nothing said yet", 21, UiKit.FAINT)
	for l in _lines:
		if l.y + l.h < a or l.y > b: continue
		var m: Dictionary = l.get("m", {}); var col := UiKit.TEXT; var bar := UiKit.LINE2
		if l.has("n"): col = Color("b9c4a8"); bar = Color("8d9a72")
		elif m.from == "ATC": col = UiKit.ACCENT if m.get("player", false) else UiKit.ACCENT.lerp(UiKit.DIM, 0.55); bar = UiKit.ACCENT if m.get("player", false) else UiKit.LINE2
		if sel >= 0 and m.get("ac_id", -2) == sel: _paper.draw_rect(Rect2(0, l.y - 2, _paper.size.x, l.h - 3), Color(1, 1, 1, 0.045))
		if not _repeat.is_empty() and m == _repeat: _paper.draw_rect(Rect2(0, l.y - 2, _paper.size.x, l.h - 3), Color(UiKit.ACCENT, 0.16 if UiKit.blink(1.6) else 0.08))
		_paper.draw_rect(Rect2(0, l.y, 3, l.h - 8), bar)
		UiKit.label(_paper, Rect2(12, l.y - 1, 78, 26), PanelCommon.clock_at(l.time), 20, UiKit.DIM)
		if help_on and m.get("error", null) and _over(m): UiKit.label(_paper, Rect2(74, l.y - 1, 16, 26), "*", 22, UiKit.WARN, UiKit.CENTER) # small on purpose
		for i in l.rows.size(): UiKit.text(_paper, Vector2(94, l.y + 19 + i * 27), l.rows[i], 21, col)

static func short(p: StringName) -> String: return "Delivery" if p == &"DEL" else UiKit.pos_name(p)

func _over(m: Dictionary) -> bool: # the player had the chance to hear it first
	return Sim.time - m.time > float(m.get("dur", 4.0)) + 9.0

# ------------------------------------------------------------------ painting
func paint() -> void:
	var own := Game.is_player(position_id)
	title_bar("Radio", UiKit.pos_name(position_id) + (", you" if own else ", AI controller"), UiKit.ACCENT if own else UiKit.DIM)
	var m := Radio.speaking(position_id); var tx: bool = m.get("from", "") == "ATC"; var rx: bool = m.get("from", "") == "PILOT"
	var r := Rect2(12, TOP, size.x - 24, 102); UiKit.box(self, r, PanelCommon.WELL, 6, UiKit.ALERT if PanelCommon.radio_fault(position_id) != "" else (UiKit.WARN if tx else (UiKit.GOOD if rx else UiKit.LINE2)), 2)
	UiKit.label(self, Rect2(28, TOP + 8, 270, 60), Airport.FREQ[position_id], 58, Color("ffe2ae") if own else UiKit.DIM, UiKit.LEFT, true)
	var who: String = "%s is speaking" % m.get("callsign", "") if rx else ("Transmitting" if tx and m.get("player", false) else ("%s to %s" % [UiKit.pos_name(position_id), m.get("callsign", "")] if tx else ("Waiting for the channel" if Radio.queue_len(position_id) > 0 else "Clear")))
	var dead := PanelCommon.radio_fault(position_id)
	UiKit.label(self, Rect2(28, TOP + 70, 420, 28), dead if dead != "" else who, 21, UiKit.ALERT if dead != "" else (UiKit.WARN if tx else (UiKit.GOOD if rx else UiKit.DIM)))
	for q in [["TX", tx, UiKit.WARN, 0], ["RX", rx, UiKit.GOOD, 1]]:
		var c := Vector2(476 + q[3] * 118, TOP + 32); PanelCommon.lamp(self, c, 11.0, q[2], q[1]); UiKit.label(self, Rect2(c.x + 24, c.y - 16, 60, 32), q[0], 24, UiKit.TEXT if q[1] else UiKit.DIM, UiKit.LEFT, true)
	for i in 16: # level meter
		var on: bool = _level * 16.0 > i; draw_rect(Rect2(462 + i * 14, TOP + 66, 10, 22), (UiKit.GOOD if i < 11 else (UiKit.WARN if i < 14 else UiKit.ALERT)) if on else Color(1, 1, 1, 0.06))
	var y := ROWS_Y
	for p in ORDER: _row(p, y); y += ROW
	_guard_row(y)
	draw_line(Vector2(12, 558), Vector2(size.x - 12, 558), UiKit.LINE, 1.0)

func _row(p: StringName, y: float) -> void:
	var r := Rect2(12, y + 3, size.x - 24, ROW - 6); var here := p == position_id; var ai := not Game.is_player(p); var s := Radio.speaking(p)
	UiKit.box(self, r, Color("12303f") if here else PanelCommon.CARD, 5, UiKit.ACCENT.darkened(0.35) if here else UiKit.LINE, 1)
	PanelCommon.lamp(self, Vector2(34, y + ROW * 0.5), 8.0, UiKit.GOOD if s.get("from", "") != "ATC" else UiKit.WARN, not s.is_empty())
	UiKit.label(self, Rect2(54, y + 5, 190, 28), short(p), 23, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(54, y + 31, 100, 26), Airport.FREQ[p], 20, UiKit.DIM)
	var v := PanelCommon.workload(p)
	UiKit.label(self, Rect2(250, y + 5, 136, 28), PanelCommon.load_word(v).capitalize(), 20, PanelCommon.load_color(v) if v >= 0.45 else UiKit.DIM); PanelCommon.load_bar(self, Rect2(250, y + 38, 130, 10), v)
	UiKit.label(self, Rect2(156, y + 31, 88, 26), "AI" if ai else "You", 20, UiKit.DIM if ai else UiKit.ACCENT)
	if here: UiKit.label(self, Rect2(552, y, 140, ROW), "This desk", 21, UiKit.ACCENT, UiKit.CENTER)

func _guard_row(y: float) -> void:
	var g := guard_call(); var hot := not g.is_empty() and guard_on; var r := Rect2(12, y + 3, size.x - 24, ROW - 6); var b := UiKit.blink(1.4)
	UiKit.box(self, r, Color(UiKit.ALERT, 0.28 if b else 0.14) if hot else PanelCommon.CARD, 5, UiKit.ALERT if hot else UiKit.LINE, 2 if hot else 1)
	PanelCommon.lamp(self, Vector2(34, y + ROW * 0.5), 8.0, UiKit.ALERT, hot and b)
	UiKit.label(self, Rect2(54, y + 5, 190, 28), "Guard", 23, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(54, y + 31, 120, 26), "121.500", 20, UiKit.DIM)
	UiKit.label(self, Rect2(180, y + 5, 210, 28), "For emergencies", 20, Color.WHITE if hot else UiKit.DIM); UiKit.label(self, Rect2(180, y + 31, 210, 26), "%s on %s" % [g.callsign, short(g.pos)] if hot else ("All quiet" if guard_on else "You do not hear it"), 20, Color.WHITE if hot else UiKit.DIM)
