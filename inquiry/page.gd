extends Control
## The investigation: the replay fills the screen, the tape runs along the bottom, and the finding comes in from the right once it has been watched.
const Sheet := preload("res://inquiry/sheet.gd")
const Timeline := preload("res://inquiry/timeline.gd")
const Plan := preload("res://inquiry/plan.gd")
const Overlay := preload("res://inquiry/overlay.gd")
const Finding := preload("res://inquiry/finding.gd")
const PANEL := 560.0
const CAMERAS := [["guided", "Guided"], ["free", "Free"], ["tower", "From the tower"], ["above", "From above"]]

signal leave

var f := {}
var stage
var host                           ## inquiry.gd
var veil: ColorRect
var over: Overlay
var line: Timeline
var plan: Plan
var sheet: Sheet
var panel: Control
var _title: Label; var _sub: Label; var _gap: Label
var _play: UiKit.Btn; var _speed: UiKit.Seg; var _cams: UiKit.Seg; var _show: UiKit.Btn; var _fog: UiKit.Btn
var _bar: HBoxContainer
var _go: UiKit.Btn
var _open := 0.0                   ## 0..1 the finding panel
var _want := 0.0
var _seen := false                 ## watched to the end once
var _t := 0.0
var _end_t := -1.0
var _voice: Object = null
var _voice_t := 0.0
var _scroll: ScrollContainer

func setup(h, s, finding: Dictionary) -> void:
	host = h; stage = s; f = finding
	set_anchors_preset(Control.PRESET_FULL_RECT); theme = UiKit.theme(); mouse_filter = Control.MOUSE_FILTER_IGNORE; process_mode = Node.PROCESS_MODE_ALWAYS
	var crash: bool = f.kind == "crash"; var ids: Array = f.aircraft.map(func(x): return x.id)
	var first: float = f.t - 45.0
	for c in f.chain: if c.t > f.t - 170.0: first = minf(first, c.t - 7.0)
	var t0: float = maxf(first, f.record.from); var t1: float = f.t if crash else minf(f.t + 7.0, f.record.to)
	var cues := []
	for c in f.chain: if not c.ids.is_empty() and ids.has(c.ids[0]): cues.append({"t": c.t - 1.5, "id": c.ids[0]})
	stage.open(f.record, {"t0": t0, "t1": t1, "moment": f.t, "a": ids[0] if ids.size() > 0 else -1, "b": ids[1] if ids.size() > 1 else -1, "crash": crash, "cues": cues, "hour": _hour()})
	stage.easing = true
	_build(crash, ids, t0, t1)
	stage.moved.connect(_on_moved); stage.ended.connect(_on_end)
	resized.connect(_layout); _layout(); stage.pause()

func _hour() -> float:
	var w: Dictionary = f.record.weather_at(f.t)
	return w.hour + (f.t - w.t) / 3600.0 if not w.is_empty() else Sim.hour

func _exit_tree() -> void:
	if stage != null and stage.moved.is_connected(_on_moved): stage.moved.disconnect(_on_moved); stage.ended.disconnect(_on_end)
	_hush()

func clock(t: float) -> String:
	var s := int(round(fposmod(_hour() + (t - float(f.t)) / 3600.0, 24.0) * 3600.0)) % 86400
	return "%02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]

# ------------------------------------------------------------------ building
func _lbl(p: Node, s: String, size_: int, col := UiKit.TEXT, bold := false) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_override("font", UiKit.font(bold)); l.add_theme_font_size_override("font_size", size_); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(l); return l

func _build(crash: bool, ids: Array, t0: float, t1: float) -> void:
	veil = ColorRect.new(); veil.set_anchors_preset(Control.PRESET_FULL_RECT); veil.mouse_filter = Control.MOUSE_FILTER_IGNORE; var m := ShaderMaterial.new(); m.shader = preload("res://inquiry/veil.gdshader"); veil.material = m; add_child(veil)
	over = Overlay.new(); over.stage = stage; over.set_anchors_preset(Control.PRESET_FULL_RECT); over.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(over)
	_title = _lbl(self, f.title, 32, UiKit.TEXT, true); _title.position = Vector2(40, 26)
	_sub = _lbl(self, "", 17, Color("b5c7d0")); _sub.position = Vector2(40, 72)
	plan = Plan.new(); plan.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(plan); plan.size = Vector2(250, 190); plan.setup(stage)
	_gap = _lbl(self, "", 17, UiKit.TEXT); _gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line = Timeline.new(); add_child(line); line.crash = crash; line.moment = f.t; line.chain = f.chain; line.clock = clock; line.setup(f.record, t0, t1, ids); line.seek_to.connect(_seek); line.picked.connect(_pick)
	_bar = HBoxContainer.new(); _bar.add_theme_constant_override("separation", 8); add_child(_bar)
	_play = UiKit.Btn.new("Play", UiKit.Btn.PRIMARY, 17, Vector2(126, 42)); _play.key = "Space"; _play.pressed.connect(_toggle); _bar.add_child(_play)
	_speed = UiKit.Seg.new([{"value": 0.25, "label": "Slow"}, {"value": 1.0, "label": "Normal"}, {"value": 3.0, "label": "Fast"}], 1.0, 16, 42); _speed.custom_minimum_size.x = 234; _speed.picked.connect(func(v): stage.rate = v); _bar.add_child(_speed)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp.mouse_filter = Control.MOUSE_FILTER_IGNORE; _bar.add_child(sp)
	_fog = UiKit.Btn.new("Lift the fog", UiKit.Btn.NORMAL, 16, Vector2(118, 42)); _fog.visible = stage.foggy(); _fog.pressed.connect(func(): stage.lifted = not stage.lifted; _fog.on = stage.lifted); _bar.add_child(_fog)
	_cams = UiKit.Seg.new(CAMERAS.map(func(c): return {"value": c[0], "label": c[1]}), "guided", 16, 42); _cams.custom_minimum_size.x = 440; _cams.picked.connect(_camera); _bar.add_child(_cams)
	for i in _cams.get_child_count(): _cams.get_child(i).size_flags_stretch_ratio = [1.0, 0.7, 1.45, 1.3][i]
	# the finding
	panel = Control.new(); panel.clip_contents = true; add_child(panel)
	var bg := ColorRect.new(); bg.color = Color(UiKit.BG, 0.955); bg.set_anchors_preset(Control.PRESET_FULL_RECT); panel.add_child(bg)
	var edge := ColorRect.new(); edge.color = UiKit.LINE; edge.size = Vector2(1, 4000); panel.add_child(edge)
	var h := _lbl(panel, "The finding", 28, UiKit.TEXT, true); h.position = Vector2(34, 26)
	_scroll = ScrollContainer.new(); _scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; _scroll.position = Vector2(34, 82); panel.add_child(_scroll)
	sheet = Sheet.new(); sheet.write(f, PANEL - 34.0 - 40.0); _scroll.add_child(sheet); sheet.chose.connect(_pick); sheet.hovered.connect(func(i): line.lit = i; line.queue_redraw())
	_go = UiKit.Btn.new("Continue" if crash else "Back to the tower", UiKit.Btn.PRIMARY, 19, Vector2(0, 54)); _go.key = "Enter"; _go.pressed.connect(func(): leave.emit()); panel.add_child(_go)
	_show = UiKit.Btn.new("Show the finding", UiKit.Btn.NORMAL, 17, Vector2(200, 42)); _show.pressed.connect(show_finding); add_child(_show)
	_words()

func _layout() -> void:
	if line == null: return
	var pw := PANEL * smoothstep(0.0, 1.0, _open); var w := size.x - pw; var h := size.y
	panel.visible = _open > 0.001; panel.position = Vector2(w, 0); panel.size = Vector2(PANEL, h)
	_scroll.size = Vector2(PANEL - 34.0 - 14.0, h - 82.0 - 96.0); _go.position = Vector2(34, h - 78); _go.size = Vector2(PANEL - 68.0, 54)
	line.position = Vector2(40, h - 146); line.size = Vector2(w - 80, 116)
	_bar.position = Vector2(40, h - 200); _bar.size = Vector2(w - 80, 42)
	plan.position = Vector2(w - 40 - plan.size.x, 30); _gap.position = Vector2(plan.position.x - 30, plan.position.y + plan.size.y + 6); _gap.size = Vector2(plan.size.x + 60, 26)
	_show.visible = _want < 0.5; _show.position = Vector2(w - 40 - 200, plan.position.y + plan.size.y + 44)
	_title.size.x = plan.position.x - 60; _title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	over.room = Rect2(0, 0, w, h - 206); over.queue_redraw()
	stage.aside = pw / maxf(size.x, 1.0) # the picture stays in the middle of what is left of the screen

# ------------------------------------------------------------------ running
## Called when the black starts to clear.
func begin() -> void:
	stage.play(); _words()

func _toggle() -> void:
	if stage.playing: stage.pause()
	else: _end_t = -1.0; over.note = ""; stage.play()

func _seek(t: float) -> void:
	_end_t = -1.0; over.note = ""; over.said = {}; _hush(); stage.seek(t); stage.focus = stage.a

func _pick(i: int) -> void:
	var c: Dictionary = f.chain[i]
	_seek(maxf(c.t - 2.0, stage.t0)); stage.play()
	if not c.ids.is_empty() and stage.track(c.ids[0]) != null: stage.focus = c.ids[0]

func _camera(m: String) -> void:
	stage.mode = m
	if m == "above" and stage.foggy(): stage.lifted = true; _fog.on = true

func show_finding() -> void:
	if _want > 0.5: return
	_want = 1.0; line.reveal = true; line.queue_redraw()

func _on_end() -> void:
	_end_t = 0.0

func _on_moved(from: float, to: float) -> void:
	for e in f.record.events:
		if e.kind != "radio" or e.t <= from or e.t > to or e.dur <= 0.0: continue
		if not e.ids.any(func(i): return i == stage.a or i == stage.b): continue
		var who: String = e.cs if e.from == "PILOT" else ("You, %s" % UiKit.pos_name(e.pos) if e.player else UiKit.pos_name(e.pos))
		over.say(who, e.text, e.dur / clampf(stage.rate, 1.0, 3.0), e.from != "PILOT")
		if stage.rate <= 1.0: _speak(e)

## Lets the tape be heard again, in the same voices.
func _speak(e: Dictionary) -> void:
	_hush()
	if not ("voices" in Radio) or Radio.voices == null or not ("channels" in Radio) or not Radio.channels.has(e.pos) or str(e.get("spoken", "")) == "": return
	var sp = Radio.channels[e.pos].speaker
	if sp == null or e.player and not Settings.get_v("audio/controller_voice"): return
	var prof: Dictionary = RadioVoices.profile(e.voice) if e.from == "PILOT" else (RadioVoices.PLAYER_VOICE if e.player else RadioVoices.STAFF_VOICES[e.pos])
	var key: String = Radio.voices.prepare(e.spoken, Radio.voices.resolve(prof), 0) if Radio.voices.enabled and Radio.voices.ready_to_speak else ""
	sp.level_db = 0.0; sp.open(key, float(prof.pitch), e.dur, e.player, true); _voice = sp; _voice_t = e.dur

func _hush() -> void:
	if is_instance_valid(_voice): _voice.hush()
	_voice = null

func _words() -> void:
	_sub.text = "%s     %s" % [clock(stage.t), "What was recorded before the collision" if f.kind == "crash" and f.aircraft.size() > 1 else ("What was recorded before the accident" if f.kind == "crash" else "What was recorded as they passed")]
	_play.text = "Pause" if stage.playing else "Play"
	if stage.b >= 0:
		var a: Vector3 = stage.track(stage.a).pos(stage.t); var b: Vector3 = stage.track(stage.b).pos(stage.t); var up := absf(a.y - b.y) * Units.FT_PER_M
		_gap.text = Finding.miles(Units.dist_h(a, b)) + " apart" + (", %s in height" % Finding.feet(up) if up > 40.0 else "")
	else: _gap.text = ""

func _process(d: float) -> void:
	if stage == null or not stage.is_open: return
	_t += d
	if is_instance_valid(_voice):
		_voice_t -= d
		if _voice_t <= 0.0: _voice.close(); _voice = null
	if _open != _want: _open = move_toward(_open, _want, d * 1.7); _layout()
	_show.visible = _want < 0.5
	if _cams.value != stage.mode: _cams.value = stage.mode
	line.set_now(stage.t); _words()
	var shade := 0.0
	if _end_t >= 0.0:
		_end_t += d
		if f.kind == "crash": shade = 0.62 * smoothstep(0.0, 1.4, _end_t); over.note = "The recording ends here."
		if _end_t > 2.4 and not _seen: _seen = true; show_finding()
	over.shade = shade
	veil.material.set_shader_parameter("grey", 0.42 if f.kind == "crash" else 0.22)

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed: return
	var used := true
	match e.physical_keycode:
		KEY_SPACE: if not e.echo: _toggle()
		KEY_LEFT: _seek(stage.t - 5.0)
		KEY_RIGHT: _seek(minf(stage.t + 5.0, stage.stop_at - 0.2))
		KEY_1, KEY_2, KEY_3, KEY_4: if not e.echo: _camera(CAMERAS[e.physical_keycode - KEY_1][0])
		KEY_TAB: if stage.b >= 0 and not e.echo: stage.look_at_aircraft(stage.b if stage.focus == stage.a else stage.a)
		KEY_ENTER, KEY_KP_ENTER:
			if not e.echo:
				if _want > 0.5 and _open > 0.95: leave.emit()
				else: show_finding()
		KEY_ESCAPE: if not e.echo: show_finding()
		_: used = false
	if used: get_viewport().set_input_as_handled()
