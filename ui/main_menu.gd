extends CanvasLayer
## Title screen, shift setup, settings, controls, pause and shift report. The live airport, run by AI controllers, plays behind the title.

const SCENARIOS := [
	{"id": "learn", "title": "Your first shift", "sub": "A guided shift on Tower. Start here.", "tag": "TWR", "cfg": {"hour": 9.2, "weather": "fair", "traffic": 0.22, "minutes": 25.0, "events": false, "dynamic_weather": false, "tutorial": "tower", "seed": 4107}},
	{"id": "bank", "title": "Morning bank", "sub": "Everybody wants to leave before eight.", "tag": "TWR", "cfg": {"hour": 7.3, "weather": "fair", "traffic": 0.5, "minutes": 30.0}},
	{"id": "ground", "title": "Gate rush", "sub": "Clearances, pushbacks and taxi routes.", "tag": "DEL GND", "cfg": {"hour": 11.5, "weather": "clear", "traffic": 0.6, "minutes": 30.0, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "AI", &"APP": "AI"}}},
	{"id": "final", "title": "Down the final", "sub": "Radar room. Build the arrival sequence.", "tag": "APP", "cfg": {"hour": 17.4, "weather": "overcast", "traffic": 0.5, "minutes": 30.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "PLAYER"}}},
	{"id": "fog", "title": "Fog lifting", "sub": "You hear them before you see them.", "tag": "GND TWR", "cfg": {"hour": 6.9, "weather": "fog", "traffic": 0.35, "minutes": 35.0, "staffing": {&"DEL": "AI", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "AI"}}},
	{"id": "storm", "title": "Storm front", "sub": "Gusts, go-arounds and a runway change.", "tag": "TWR", "cfg": {"hour": 16.2, "weather": "storm", "traffic": 0.5, "minutes": 35.0}},
	{"id": "night", "title": "Night freight", "sub": "Heavies, long gaps, one bad engine.", "tag": "TWR", "cfg": {"hour": 23.1, "weather": "clear", "traffic": 0.35, "minutes": 35.0}},
	{"id": "all", "title": "The whole building", "sub": "All four positions are yours.", "tag": "ALL", "cfg": {"hour": 8.0, "weather": "fair", "traffic": 0.35, "minutes": 40.0, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}}},
]
const SHOTS := [ # camera from, to, look at, fov, seconds
	[Vector3(330, 34, -190), Vector3(250, 40, -215), Vector3(0, 44, 95), 38.0, 16.0],
	[Vector3(-1080, 16, -338), Vector3(-1000, 18, -330), Vector3(600, 14, -410), 34.0, 15.0],
	[Vector3(-470, 7, -118), Vector3(-400, 8, -122), Vector3(-190, 9, 24), 42.0, 14.0],
	[Vector3(1950, 120, 160), Vector3(1840, 130, 260), Vector3(-200, 0, -520), 40.0, 17.0],
	[Vector3(-30, 78, 190), Vector3(40, 80, 190), Vector3(-60, 20, -900), 52.0, 16.0],
]

class StripBtn extends BaseButton:
	## A menu entry drawn like a flight progress strip: edge colour, code box, two lines.
	var title := ""; var sub := ""; var code := ""; var edge := UiKit.DEP; var note := ""; var _h := 0.0
	func _init(t: String, s := "", c := "", e := UiKit.DEP, h := 66.0) -> void:
		title = t; sub = s; code = c; edge = e; custom_minimum_size = Vector2(500, h); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _ready() -> void:
		pressed.connect(func(): Bus.ui_sound.emit("strip"))
		mouse_entered.connect(func(): Bus.ui_sound.emit("hover"))
	func _process(d: float) -> void:
		var w := 1.0 if (is_hovered() or has_focus()) and not disabled else 0.0
		if _h != w: _h = move_toward(_h, w, d * 7.0); queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2(_h * 8.0, 0), size - Vector2(8, 0))
		UiKit.box(self, r, Color(UiKit.BG.lerp(UiKit.RAISED2, _h), 0.88), 3, Color(UiKit.LINE2, 0.55 + 0.45 * _h), 1)
		draw_rect(Rect2(r.position, Vector2(6, r.size.y)), edge if not disabled else UiKit.FAINT)
		var x := r.position.x + 22.0
		if code != "":
			UiKit.label(self, Rect2(x, 0, 76, size.y), code, 15, UiKit.mix(UiKit.DIM, edge, _h), UiKit.LEFT, true, true); x += 98
			draw_line(Vector2(x - 12, 8), Vector2(x - 12, size.y - 8), UiKit.LINE)
		var w := r.end.x - x - 14.0 - (90.0 if note != "" else 0.0)
		if sub == "": UiKit.label(self, Rect2(x, 0, w, size.y), title, 21, UiKit.TEXT, UiKit.LEFT, true)
		else:
			UiKit.label(self, Rect2(x, size.y * 0.5 - 27, w, 28), title, 20, UiKit.TEXT, UiKit.LEFT, true)
			UiKit.label(self, Rect2(x, size.y * 0.5 + 2, w, 22), sub, 15, UiKit.DIM)
		if note != "": UiKit.label(self, Rect2(r.end.x - 100, 0, 86, size.y), note, 16, UiKit.GOOD, UiKit.RIGHT, true, true)

class Scrim extends Control:
	var strength := 1.0
	func _draw() -> void:
		var w := minf(size.x, 980.0); var c := Color(0.012, 0.022, 0.034, 0.90 * strength); var z := Color(c, 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, size.y), Vector2(0, size.y)]), PackedColorArray([c, z, z, c]))

var root: Control
var scrim: Scrim
var page: Control
var cam: Camera3D
var fade: ColorRect
var _shot := -1
var _shot_t := 0.0
var _page_name := ""
var _setup := {}
var _report := {}
var inquiry: Node                 ## inquiry/inquiry.gd: the tape, the investigation, the clips for the report

func _ready() -> void:
	layer = 20; process_mode = Node.PROCESS_MODE_ALWAYS
	fade = ColorRect.new(); fade.color = Color(0, 0, 0, 1); fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; fade.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(fade)
	scrim = Scrim.new(); scrim.set_anchors_preset(Control.PRESET_FULL_RECT); scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(scrim)
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.theme = UiKit.theme(); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(root)
	cam = Camera3D.new(); cam.near = 0.5; cam.far = 90000.0; add_child(cam)
	inquiry = Game.main.mods.get("inquiry") if Game.main != null and "mods" in Game.main else null
	if inquiry == null and ResourceLoader.exists("res://inquiry/inquiry.gd"):
		inquiry = load("res://inquiry/inquiry.gd").new(); inquiry.name = "Inquiry"; add_child(inquiry)
		if Game.main != null and "mods" in Game.main: Game.main.mods["inquiry"] = inquiry
	Bus.game_state_changed.connect(_on_state)
	Bus.shift_ended.connect(func(r): _report = r; if inquiry == null or not inquiry.holds_report(): show_page("report"))
	if inquiry != null: inquiry.done.connect(func(_f): if Game.state == Game.State.REPORT: show_page("report"))
	if Game.main and (Game.main.args.has("shift") or Game.main.args.has("shot") or Game.main.args.has("mock")) and not Game.main.args.has("menu"): hide_all(); return
	_attract()
	show_page(Game.main.args.get("menu", "title") if Game.main and Game.main.args.get("menu", "1") != "1" else "title")

func _attract() -> void:
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}
	var c := Game.DEFAULT_CONFIG.duplicate(true)
	c.merge({"seed": randi() % 9999 + 1, "hour": 17.55, "weather": "fair", "traffic": 0.75, "events": false, "dynamic_weather": false, "attract": true, "minutes": 100000.0, "staffing": Game.staffing.duplicate()}, true)
	Game.config = c; Game.reset_lighting(); Sim.reset(c); Sim.time_scale = 1.0; Sim.running = true; Bus.lighting_changed.emit(Game.lighting)
	_shot = -1; _shot_t = 0.0

func _on_state(s: int) -> void:
	match s:
		Game.State.MENU: _attract(); show_page("title")
		Game.State.SHIFT: hide_all()
		Game.State.PAUSED: if inquiry == null or not inquiry.busy(): show_page("pause")

func hide_all() -> void:
	if page: page.queue_free(); page = null
	_page_name = ""; scrim.visible = false; fade.visible = false; cam.current = false
	if Game.player and Game.player.get("camera"): Game.player.camera.make_current()

func in_menu() -> bool:
	return Game.state == Game.State.MENU

func _process(d: float) -> void:
	if not in_menu() or _page_name == "": return
	# one slow camera move after another, dipping to black between them
	_shot_t -= d
	if _shot_t <= 0.0:
		_shot = (_shot + 1) % SHOTS.size(); _shot_t = SHOTS[_shot][4]
	var s: Array = SHOTS[_shot]; var k: float = 1.0 - _shot_t / s[4]
	cam.global_position = s[0].lerp(s[1], k); cam.look_at(s[2]); cam.fov = s[3]
	if not cam.current: cam.make_current()
	fade.visible = true; fade.color.a = clampf(maxf(1.0 - k * s[4] / 1.2, 1.0 - _shot_t / 1.0), 0.0, 1.0)

func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE): return
	get_viewport().set_input_as_handled()
	if Game.state == Game.State.SHIFT: Game.set_paused(true)
	elif Game.state == Game.State.PAUSED:
		if _page_name == "pause": Game.set_paused(false)
		else: show_page("pause")
	elif in_menu() and _page_name != "title": show_page("title")

# ------------------------------------------------------------------ pages
func show_page(n: String) -> void:
	if page: page.queue_free()
	_page_name = n; scrim.visible = true; scrim.strength = 1.0 if in_menu() else 1.1; scrim.queue_redraw()
	if not in_menu(): fade.visible = true; fade.color = Color(0.01, 0.02, 0.03, 0.55)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	page = Control.new(); page.set_anchors_preset(Control.PRESET_FULL_RECT); page.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(page)
	call("_page_" + n)
	page.modulate.a = 0.0
	create_tween().tween_property(page, "modulate:a", 1.0, 0.22)

func _col(x: float, y: float, w: float, sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new(); v.position = Vector2(x, y); v.custom_minimum_size.x = w; v.size.x = w; v.add_theme_constant_override("separation", sep); page.add_child(v); return v

func _lbl(parent: Node, t: String, sz := 16, c := UiKit.TEXT, bold := false, w := 0.0) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_override("font", UiKit.font(bold)); l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", c)
	if w > 0.0: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = w
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; parent.add_child(l); return l

func _gap(parent: Node, h: float) -> void:
	var c := Control.new(); c.custom_minimum_size.y = h; c.mouse_filter = Control.MOUSE_FILTER_IGNORE; parent.add_child(c)

func _heading(t: String, sub := "") -> void:
	var v := _col(84, 62, 900, 2); _lbl(v, t, 38, UiKit.TEXT, true)
	if sub != "": _lbl(v, sub, 17, UiKit.DIM)

func _strip(parent: Node, t: String, s: String, code: String, edge: Color, f: Callable, h := 66.0, w := 500.0) -> StripBtn:
	var b := StripBtn.new(t, s, code, edge, h); b.custom_minimum_size.x = w; b.focus_mode = Control.FOCUS_NONE; b.pressed.connect(f); parent.add_child(b); return b

func _back(to: String) -> void:
	var b := UiKit.Btn.new("Back", UiKit.Btn.NORMAL, 17, Vector2(130, 44)); b.key = "Esc"; b.position = Vector2(84, 0); b.pressed.connect(func(): show_page(to)); page.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT); b.position += Vector2(84, -52)

func _page_title() -> void:
	var v := _col(84, 96, 560, 0)
	_lbl(v, "Halden Tower", 66, UiKit.TEXT, true)
	_lbl(v, "Halden Bay International, KHDB", 18, UiKit.DIM)
	var m := _col(84, 262, 500, 9)
	var done: bool = Settings.get_v("game/tutorial_done")
	if not done: _strip(m, "Your first shift", "Guided, about ten minutes", "START", UiKit.GOOD, func(): _launch(SCENARIOS[0]))
	_strip(m, "Shifts", "Eight set pieces, from calm to chaos", "SHIFT", UiKit.DEP, func(): show_page("shifts"))
	_strip(m, "Free shift", "Pick the hour, the weather and your desks", "FREE", UiKit.DEP, func(): show_page("setup"))
	_strip(m, "How to play", "Controls and the four positions", "BRIEF", UiKit.ARR, func(): show_page("help"))
	_strip(m, "Guidebook", "Every desk, switch and problem explained", "BOOK", UiKit.ARR, func(): show_page("guide"))
	_strip(m, "Settings", "", "SET", UiKit.ARR, func(): show_page("settings"), 52.0)
	_strip(m, "Quit", "", "OFF", UiKit.FAINT, func(): get_tree().quit(), 52.0)

func _launch(s: Dictionary) -> void:
	var c: Dictionary = s.cfg.duplicate(true); c["title"] = s.title; c["scenario"] = s.id; c["living"] = s.id != "learn"
	Game.start_shift(c)

func _page_shifts() -> void:
	_heading("Shifts")
	var best: Dictionary = Settings.get_v("game/best_scores")
	for i in SCENARIOS.size():
		var s: Dictionary = SCENARIOS[i]
		var v := _col(84 + (i / 4) * 530, 146 + (i % 4) * 92, 510)
		var b := _strip(v, s.title, s.sub, s.tag, UiKit.GOOD if i == 0 else UiKit.DEP, func(): _launch(s), 80.0, 510.0)
		if best.has(s.title): b.note = str(best[s.title])
	_back("title")

func _page_setup() -> void:
	_heading("Free shift")
	if _setup.is_empty(): _setup = {"hour": 8.5, "weather": "fair", "traffic": 0.45, "minutes": 30.0, "flow": "WEST", "events": true, "dynamic_weather": true, "day": "auto", "living": true, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}
	var v := _col(84, 136, 620, 10)
	_lbl(v, "Your positions", 15, UiKit.DIM)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); v.add_child(row)
	var start: Array = []
	for p in Airport.POSITIONS:
		var b := UiKit.Btn.new(Airport.POSITION_NAMES[p].replace("Clearance ", ""), UiKit.Btn.NORMAL, 17, Vector2(149, 58)); b.note = {&"DEL": "Flight plans", &"GND": "Push and taxi", &"TWR": "Runways", &"APP": "Radar"}[p]
		b.on = _setup.staffing[p] == "PLAYER"
		b.pressed.connect(func():
			_setup.staffing[p] = "AI" if _setup.staffing[p] == "PLAYER" else "PLAYER"; b.on = _setup.staffing[p] == "PLAYER"
			start[0].set_disabled_soft(not _setup.staffing.values().has("PLAYER")))
		row.add_child(b)
	_gap(v, 6)      # what kind of day: "auto" is a surprise, "" keeps the weather and the hour chosen below
	var days := ["auto", ""] + Days.LIST.map(func(d): return d.id); var dy := UiKit.Slide.new("Day", 0, 17); dy.lo = 0; dy.hi = days.size() - 1; dy.step = 1; dy.value = maxi(0, days.find(_setup.day))
	dy.fmt = func(x): return ["A surprise", "My own, as set below"][int(x)] if int(x) < 2 else Days.by_id(days[int(x)]).name
	dy.changed.connect(func(x): _setup.day = days[int(x)]); dy.custom_minimum_size = Vector2(620, 48); v.add_child(dy); var own := func(): if _setup.day != "": _setup.day = ""; dy.value = 1; dy.queue_redraw()
	_lbl(v, "Weather", 15, UiKit.DIM)
	var wx := UiKit.Seg.new([{"value": "clear", "label": "Clear"}, {"value": "fair", "label": "Fair"}, {"value": "overcast", "label": "Overcast"}, {"value": "rain", "label": "Rain"}, {"value": "fog", "label": "Fog"}, {"value": "storm", "label": "Storm"}], _setup.weather, 16, 42); wx.picked.connect(func(x): _setup.weather = x; own.call()); v.add_child(wx)
	_gap(v, 6)
	var hr := UiKit.Slide.new("Start time", 0, 17); hr.lo = 0; hr.hi = 23.75; hr.step = 0.25; hr.value = _setup.hour; hr.fmt = func(x): return UiKit.clock(x)
	hr.changed.connect(func(x): _setup.hour = x; own.call()); hr.custom_minimum_size = Vector2(620, 48); v.add_child(hr)
	var tr := UiKit.Slide.new("Traffic", 0, 17); tr.lo = 0.1; tr.hi = 1.0; tr.step = 0.05; tr.value = _setup.traffic
	tr.fmt = func(x): return "%s, about %d movements an hour" % [["Quiet", "Steady", "Busy", "Relentless"][clampi(int(x * 4.0), 0, 3)], roundi(lerpf(12.0, 60.0, x))]
	tr.changed.connect(func(x): _setup.traffic = x); tr.custom_minimum_size = Vector2(620, 48); v.add_child(tr)
	var ln := UiKit.Slide.new("Shift length", 0, 17); ln.lo = 10; ln.hi = 120; ln.step = 5; ln.value = _setup.minutes; ln.fmt = func(x): return "%d minutes" % int(x)
	ln.changed.connect(func(x): _setup.minutes = x); ln.custom_minimum_size = Vector2(620, 48); v.add_child(ln)
	_gap(v, 4)
	var r2 := HBoxContainer.new(); r2.add_theme_constant_override("separation", 8); v.add_child(r2)
	for o in [["events", "Emergencies"], ["dynamic_weather", "Changing weather"]]:
		var b := UiKit.Btn.new(o[1], UiKit.Btn.NORMAL, 16, Vector2(190, 42)); b.on = _setup[o[0]]; b.pressed.connect(func(): _setup[o[0]] = not _setup[o[0]]; b.on = _setup[o[0]]); r2.add_child(b)
	var fl := UiKit.Seg.new([{"value": "WEST", "label": "Landing west"}, {"value": "EAST", "label": "Landing east"}], _setup.flow, 16, 42); fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fl.picked.connect(func(x): _setup.flow = x; own.call()); r2.add_child(fl)
	var r3 := HBoxContainer.new(); r3.add_theme_constant_override("separation", 8); v.add_child(r3)
	var how := UiKit.Seg.new([{"value": false, "label": "Tower is running"}, {"value": true, "label": "Dark tower, I start it"}], _setup.get("cold_start", false), 16, 42); how.size_flags_horizontal = Control.SIZE_EXPAND_FILL; how.picked.connect(func(x): _setup.cold_start = x); r3.add_child(how)
	var hp := UiKit.Seg.new([{"value": "trainee", "label": "Easy"}, {"value": "controller", "label": "Normal"}, {"value": "expert", "label": "Expert"}], Settings.get_v("game/help"), 16, 42); hp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hp.picked.connect(func(x): Settings.set_v("game/help", x)); r3.add_child(hp)
	_gap(v, 10)
	var go := UiKit.Btn.new("Start shift", UiKit.Btn.PRIMARY, 20, Vector2(620, 58)); go.sound = "confirm"; go.set_disabled_soft(not _setup.staffing.values().has("PLAYER")); start.append(go)
	go.pressed.connect(func(): var c := _setup.duplicate(true); c["title"] = "Free shift"; Game.start_shift(c)); v.add_child(go)
	_back("title")

func _page_guide() -> void:
	var g: Control = preload("res://guide/guide_view.gd").new(); g.set_anchors_preset(Control.PRESET_FULL_RECT); page.add_child(g)
	g.closed.connect(func(): show_page("title" if in_menu() else "pause")); g.open("")

func _page_help() -> void:
	_heading("How to play")
	var a := _col(84, 136, 470, 5)
	for k in [["W A S D", "Walk. Hold Shift to walk faster."], ["Mouse", "Look. Click a plane to select it."], ["E", "Use what you look at. At a screen, lean in and work on it."], ["Q and E", "On a dial: Q turns it left, E turns it right. Hold to keep turning."], ["In a chair", "W A S D rolls it, E gets you up. Double-click a screen to lean in."], ["Esc", "Lean back, or pause."], ["Tab", "Free the mouse while you stand or sit."], ["1 2 3 4", "Go to Delivery, Ground, Tower, Approach."], ["Pinch, + -", "Zoom in on a screen. Two fingers move it. Pinch zooms the binoculars (B) too."], ["Space", "Transmit the instruction you built."], ["F", "Go to the next caller, the most urgent one first."], ["H", "Ask your supervisor what to do next."], ["[  ]", "Slow down or speed up time."]]:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 16); a.add_child(h)
		var kb := _lbl(h, k[0], 17, UiKit.ACCENT, true); kb.add_theme_font_override("font", UiKit.font(true, true)); kb.custom_minimum_size.x = 104
		_lbl(h, k[1], 17, UiKit.TEXT, false, 340)
	var b := _col(620, 136, 470, 14)
	for p in [["Clearance Delivery", "Checks each departure's flight plan, fixes mistakes and reads the route to the pilot."], ["Ground", "Pushbacks and taxi routes. Everything that moves, except on the runways."], ["Tower", "Owns the runways: line up, take off, land, cross. One aircraft on a runway at a time."], ["Approach", "Works radar one floor down. Turns, descents and speeds that put arrivals in a neat line. Keep everyone 3 miles or 1,000 feet apart."]]:
		var c := VBoxContainer.new(); c.add_theme_constant_override("separation", 2); b.add_child(c)
		_lbl(c, p[0], 19, UiKit.TEXT, true); _lbl(c, p[1], 16, UiKit.DIM, false, 450)
	_gap(b, 2)
	_lbl(b, "Always listen to the readback. Now and then a pilot repeats the wrong number, and you are the only one who will notice.", 17, UiKit.WARN, false, 450)
	_back("title" if in_menu() else "pause")

func _page_settings() -> void:
	_heading("Settings")
	var v := _col(84, 136, 460, 10); var w := _col(600, 136, 460, 10)
	_lbl(v, "Graphics", 15, UiKit.DIM)
	var q := UiKit.Seg.new([{"value": "low", "label": "Low"}, {"value": "medium", "label": "Medium"}, {"value": "high", "label": "High"}, {"value": "ultra", "label": "Ultra"}], Settings.get_v("gfx/preset"), 16, 42); q.picked.connect(func(x): Settings.set_v("gfx/preset", x)); v.add_child(q)
	_slide(v, "Resolution scale", "gfx/render_scale", 0.5, 1.0, 0.05); _slide(v, "Field of view", "gfx/fov", 55, 95, 1, func(x): return "%d°" % int(x))
	_toggles(v, [["gfx/fullscreen", "Full screen"], ["gfx/vsync", "V-sync"], ["gfx/show_fps", "Show FPS"]])
	_gap(v, 8); _lbl(v, "Controls", 15, UiKit.DIM)
	_slide(v, "Mouse sensitivity", "control/mouse_sens", 0.2, 3.0, 0.1, func(x): return "%.1f" % x)
	_toggles(v, [["control/invert_y", "Invert look"], ["control/head_bob", "Head bob"]])
	_lbl(w, "Sound", 15, UiKit.DIM)
	_slide(w, "Master", "audio/master"); _slide(w, "Radio", "audio/radio"); _slide(w, "Ambience", "audio/ambience"); _slide(w, "Effects", "audio/effects")
	_toggles(w, [["audio/voices", "Pilot voices"], ["audio/controller_voice", "Your own voice"]])
	_gap(w, 8); _lbl(w, "Game", 15, UiKit.DIM)
	_toggles(w, [["game/subtitles", "Radio subtitles"], ["game/tags", "Tags on all planes"], ["game/helpers", "Floating lists"]]); _toggles(w, [["game/readback_errors", "Wrong readbacks"], ["game/hints", "Supervisor tips"]])
	_back("title" if in_menu() else "pause")

func _slide(p: Node, t: String, k: String, lo := 0.0, hi := 1.0, st := 0.05, f := Callable()) -> void:
	var s := UiKit.Slide.new(t, 0, 16); s.lo = lo; s.hi = hi; s.step = st; s.value = Settings.get_v(k)
	if f.is_valid(): s.fmt = f
	s.custom_minimum_size = Vector2(460, 44); s.changed.connect(func(x): Settings.set_v(k, x)); p.add_child(s)

func _toggles(p: Node, list: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); p.add_child(h)
	for o in list:
		var b := UiKit.Btn.new(o[1], UiKit.Btn.NORMAL, 15, Vector2(0, 40)); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.on = Settings.get_v(o[0])
		b.pressed.connect(func(): Settings.set_v(o[0], not Settings.get_v(o[0])); b.on = Settings.get_v(o[0])); h.add_child(b)

func _page_pause() -> void:
	_heading("Paused", "%s, %s local" % [Game.config.get("title", "Shift"), UiKit.clock()])
	var m := _col(84, 172, 500, 9)
	_strip(m, "Back to the tower", "", "RESUME", UiKit.GOOD, func(): Game.set_paused(false), 56.0)
	_strip(m, "How to play", "", "BRIEF", UiKit.ARR, func(): show_page("help"), 56.0)
	_strip(m, "Guidebook", "", "BOOK", UiKit.ARR, func(): show_page("guide"), 56.0)
	_strip(m, "Settings", "", "SET", UiKit.ARR, func(): show_page("settings"), 56.0)
	_strip(m, "End shift", "See your report", "RELIEF", UiKit.WARN, func(): Game.end_shift(), 62.0)
	_strip(m, "Leave without a report", "", "MENU", UiKit.FAINT, func(): Game.to_menu(), 56.0)

func _page_report() -> void:
	var r := _report; var t: String = Game.config.get("title", "Free shift")
	var pts := int(r.get("points", 0)); var best: Dictionary = Settings.get_v("game/best_scores").duplicate()
	if not r.has("record"): r["first"] = not best.has(t); r["record"] = r.first or pts > int(best[t]) # the page can be shown twice
	if r.record and pts > int(best.get(t, 0)): best[t] = pts; Settings.set_v("game/best_scores", best)
	if Game.config.get("tutorial", "") != "": Settings.set_v("game/tutorial_done", true)
	scrim.visible = false; fade.visible = false # the page brings its own light
	var d = load("res://ui/debrief.gd").new().setup(r, inquiry, {"title": t, "record": r.record, "first": r.first}); page.add_child(d)
	d.again.connect(func(): var c := Game.asked.duplicate(true); c.seed = 0 if c.get("tutorial", "") == "" else c.seed; Game.start_shift(c))
	d.menu.connect(func(): Game.to_menu())
