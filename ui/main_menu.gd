extends CanvasLayer
## Title screen, free play, set shifts, settings, controls, pause, going home and the report. The live airport, run by AI controllers, plays behind the title.

const Best := preload("res://core/best.gd")
const SCENARIOS := [
	{"id": "learn", "title": "Your first shift", "sub": "A guided shift on Tower. Start here.", "tag": "TWR", "cfg": {"hour": 9.2, "weather": "fair", "traffic": 0.22, "minutes": 25.0, "events": false, "dynamic_weather": false, "tutorial": "tower", "seed": 4107}},
	{"id": "bank", "title": "Morning bank", "sub": "Everybody wants to leave before eight.", "tag": "TWR", "cfg": {"hour": 7.3, "weather": "fair", "traffic": 0.5, "minutes": 30.0}},
	{"id": "ground", "title": "Gate rush", "sub": "Clearances, pushbacks and taxi routes.", "tag": "DEL GND", "cfg": {"hour": 11.5, "weather": "clear", "traffic": 0.6, "minutes": 30.0, "staffing": {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "AI", &"APP": "AI"}}},
	{"id": "final", "title": "Down the final", "sub": "Radar room. Build the arrival sequence.", "tag": "APP", "cfg": {"hour": 17.4, "weather": "overcast", "traffic": 0.5, "minutes": 30.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "PLAYER"}}},
	{"id": "fog", "title": "Fog lifting", "sub": "You hear them before you see them.", "tag": "GND TWR", "cfg": {"hour": 6.9, "weather": "fog", "traffic": 0.35, "minutes": 35.0, "staffing": {&"DEL": "AI", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "AI"}}},
	{"id": "storm", "title": "Storm front", "sub": "Gusts, go-arounds, perhaps a runway change.", "tag": "TWR", "cfg": {"hour": 16.2, "weather": "storm", "traffic": 0.5, "minutes": 35.0}},
	{"id": "night", "title": "Night freight", "sub": "Heavies, long gaps, one bad engine.", "tag": "TWR", "cfg": {"hour": 1.5, "day": "freight", "event": "engine", "weather": "clear", "traffic": 0.35, "minutes": 35.0}},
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
var _setup := {}                  ## what the page on the screen has chosen (the rows below write into it)
var _free := {}                   ## the choices of free play. Boss mode keeps its own (boss/menu_pages.gd)
var _report := {}
var _new: StripBtn                ## the update button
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
	Bus.game_state_changed.connect(_on_state); Game.free.going_home.connect(func(): if Game.state == Game.State.PAUSED: show_page("home")); Game.free.moved_on.connect(_curtain)
	Bus.shift_ended.connect(func(r): _report = r; if inquiry == null or not inquiry.holds_report(): show_page("report"))
	if inquiry != null: inquiry.done.connect(func(_f): if Game.state == Game.State.REPORT: show_page("report"))
	if Game.main and (Game.main.args.has("shift") or Game.main.args.has("shot") or Game.main.args.has("mock")) and not Game.main.args.has("menu"): hide_all(); return
	if Game.main and Game.main.scene_file_path != "" and DisplayServer.get_name() != "headless" and not Game.main.args.has("bench"): _watch_window()      # started as the game, not by a test
	if Updates.possible() and Settings.get_v("game/updates"):
		var u := Updates.new(); u.name = "Updates"; add_child(u); u.found.connect(func(_v, _mb): if _page_name == "title" and in_menu(): show_page("title"))
		u.moved.connect(func(): if is_instance_valid(_new): _new.sub = Updates.says(); _new.queue_redraw()); u.loaded.connect(func(): if in_menu(): u.press()); u.leave.connect(func(): get_tree().quit()); u.ask()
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
	get_viewport().set_input_as_handled(); if _covered(): return      # nobody goes back to work behind the picture of the tower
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
	if _unknown and n in LOOKS: _rested()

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
	_again = false
	var v := _col(84, 96, 560, 0)
	_lbl(v, "Halden Tower", 66, UiKit.TEXT, true)
	_lbl(v, "Halden Bay International, KHDB", 18, UiKit.DIM)
	var saved: Dictionary = Game.free.saved(); var m := _col(84, 226 if saved.has("day") else 262, 500, 8)
	var done: bool = Settings.get_v("game/tutorial_done")
	if not Updates.newest.is_empty(): _new = _strip(_col(640, 226 if saved.has("day") else 262, 500), "Update to version %s" % Updates.newest.version, Updates.says(), "NEW", UiKit.GOOD, _update, 62.0)      # beside the list: it comes a moment later and must not push the list away under the mouse
	var firm := Firm.saved(); var boss: Dictionary = BossMode.saved()
	if firm.is_empty(): _strip(m, "Your company", "Start alone on a small island, and make it grow", "NEW", UiKit.GOOD, func(): SmallMode.company(true), 72.0)
	else: _strip(m, "Your company", firm_words(firm), "OPEN", UiKit.GOOD, func(): show_page("firm"), 72.0)
	if saved.has("day"): _strip(m, "Continue free play", saved_words(saved), "OPEN", UiKit.GOOD, func(): _resume(), 62.0)
	if boss.has("day"): _strip(m, "Continue at the boss table", BossMenu.words(), "BOSS", UiKit.GOOD, func(): BossMenu.resume(self), 62.0)
	if not done: _strip(m, "Your first shift", "Guided, about ten minutes", "START", UiKit.GOOD, func(): _launch(SCENARIOS[0]), 62.0)
	_strip(m, "Free play", "The big airport or the small island, and no money to worry about", "FREE", UiKit.DEP, func(): show_page("setup"), 62.0)
	_strip(m, "Shifts", "Eight set pieces, from calm to chaos", "SHIFT", UiKit.DEP, func(): show_page("shifts"), 62.0)
	_strip(m, "How to play", "Controls and the four positions", "BRIEF", UiKit.ARR, func(): show_page("help"), 62.0)
	_strip(m, "Guidebook", "Every desk, switch and problem explained", "BOOK", UiKit.ARR, func(): show_page("guide"), 62.0)
	_strip(m, "Settings", "", "SET", UiKit.ARR, func(): show_page("settings"), 48.0)
	_strip(m, "Quit", "", "OFF", UiKit.FAINT, func(): get_tree().quit(), 48.0)

static func firm_words(f: Dictionary) -> String: return "Day %d%s%s, %s in the bank" % [f.day, " at the big airport" if f.get("place", "") == "bay" else " on the island", ", " + SmallField.clock(f.t) if f.t > 0.0 else "", preload("res://career/ledger.gd").money(f.cash)]
## Into the company, wherever he is today
func _go_firm(f: Dictionary) -> void:
	var why := ""; if f.get("place", "") == "bay": why = Firm.go_on()
	elif SmallMode.company(f.is_empty()) == null: why = "The file of your company could not be read."
	if why != "": show_page("title"); _lbl(_col(84, 184, 560), why, 17, UiKit.WARN, false, 560)
## The company: go on, or begin again. Beginning again asks once more, because the old one is gone then.
var _again := false
func _page_firm() -> void:
	_heading("Your company"); var f := Firm.saved(); var m := _col(84, 226, 500, 8)
	_strip(m, "Go on", firm_words(f) if not f.is_empty() else "There is no company yet", "OPEN", UiKit.GOOD, func(): _go_firm(f), 72.0)
	_strip(m, "Yes, start from nothing" if _again else "Start again from nothing", "Your company of today is gone then" if _again else "A new island, a new loan, and nobody knows you", "NEW", UiKit.WARN if _again else UiKit.DEP, func(): if _again: _again = false; SmallMode.company(true) else: _again = true; show_page("firm"), 62.0)

static func saved_words(s: Dictionary) -> String:
	return FreePlay.when_words(s.day, s.hour) + (". The airport reopens after the accident" if s.get("closed", false) else ", " + s.words if s.words != "" else "")

## Starts what replaces the game, and makes room for it: the installer in the Terminal of a Mac, the setup on Windows once it is downloaded
func _update() -> void:
	if OS.get_name() == "Windows": get_node("Updates").press()
	elif Updates.begin(): get_tree().quit()
	else:
		show_page("title"); _lbl(_col(640, 336, 500), "The update could not start. The page that opens now shows how to do it by hand.", 17, UiKit.WARN, false, 500); OS.shell_open("https://github.com/UltraPheonix/atcgame#install-and-update")

## desks: where he wants to work this time, [] = where he worked last
func _resume(desks: Array = []) -> void:
	var why: String = Game.free.resume()
	if why == "" and not desks.is_empty(): Game.free.work_at(desks)
	if why != "": show_page("title"); _lbl(_col(84, 184, 560), why, 17, UiKit.WARN, false, 560)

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

# ------------------------------------------------------------------ free play: an airport that never closes (core/freeplay.gd)
func _page_setup() -> void:
	_heading("Free play", "The airport is open day and night. Stay as long as you like, go home, come back."); _which("setup")
	var saved: Dictionary = Game.free.saved()
	if _free.is_empty():
		_free = {"hour": 8.5, "season": "autumn", "weather": "fair", "traffic": 0.45, "events": true, "day_speed": 4.0, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}}
		var last: Array = saved.get("desks", []); if not last.is_empty(): for p in Airport.POSITIONS: _free.staffing[p] = "PLAYER" if last.has(String(p)) else "AI"
	_setup = _free
	var v := _col(84, 164, 640, 12); var go := UiKit.Btn.new("Open the tower", UiKit.Btn.PRIMARY, 20, Vector2(316, 62))
	_row_desks(v); _gap(v, 2); _row_weather(v); _row_when(v); _row_traffic(v); _gap(v, 2); _row_time(v, _setup.day_speed, func(x): _setup.day_speed = x); _row_tower(v); _gap(v, 10)
	# at the bottom the airport that is already there, and the new one
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); v.add_child(h); go.sound = "confirm"
	if saved.has("day"):
		var c := UiKit.Btn.new("Continue", UiKit.Btn.PRIMARY, 20, Vector2(316, 62)); c.note = "%s, %s" % [Almanac.date_words(saved.day, true), UiKit.clock(saved.hour)]; c.sound = "confirm"; c.pressed.connect(func(): _resume(Airport.POSITIONS.filter(func(p): return _setup.staffing[p] == "PLAYER"))); h.add_child(c); go.kind = UiKit.Btn.NORMAL; go.note = "A new airport replaces the saved one"
	else: go.custom_minimum_size.x = 640
	go.pressed.connect(func(): Game.free.open(_setup.merged({"day": Almanac.start_day(_setup.season)}))); h.add_child(go)
	_back("title")

## Free play has two airports. The choice stands beside the heading, at the same place on both pages.
func _which(now: String) -> void:
	var s := UiKit.Seg.new([{"value": "setup", "label": "Big airport"}, {"value": "island", "label": "Small island"}], now, 17, 46); s.position = Vector2(384, 52); s.custom_minimum_size = Vector2(340, 46); s.size = s.custom_minimum_size
	s.picked.connect(func(x: String) -> void: if x != _page_name: show_page.call_deferred(x)); page.add_child(s)

var _isle := {"hour": 7.0, "weather": "fair", "planes": 1, "trouble": true, "full": true}
func _page_island() -> void:
	_heading("Free play", "One runway, one desk, and you do everything yourself. The island is saved when you leave."); _which("island"); var saved := SmallStation.saved(SmallStation.FREE); var v := _col(84, 164, 640, 12)
	_lbl(v, "How many planes come. They come in waves, with quiet hours between them.", 15, UiKit.DIM); var n := UiKit.Seg.new([{"value": 0, "label": "A few"}, {"value": 1, "label": "Steady"}, {"value": 2, "label": "Many"}], _isle.planes, 16, 46); n.picked.connect(func(x: int) -> void: _isle.planes = x); v.add_child(n); _gap(v, 4)
	_lbl(v, "Weather to start with. After that it changes by itself.", 15, UiKit.DIM)
	var wx := UiKit.Seg.new([{"value": "clear", "label": "Clear"}, {"value": "fair", "label": "Fair"}, {"value": "overcast", "label": "Overcast"}, {"value": "rain", "label": "Rain"}, {"value": "mist", "label": "Morning mist"}], _isle.weather, 16, 46); wx.picked.connect(func(x: String) -> void: _isle.weather = x); v.add_child(wx); _gap(v, 4)
	_lbl(v, "What stands on the island", 15, UiKit.DIM); var b := UiKit.Seg.new([{"value": true, "label": "Everything is built"}, {"value": false, "label": "As on the first day"}], _isle.full, 16, 46); b.picked.connect(func(x: bool) -> void: _isle.full = x); v.add_child(b); _gap(v, 4)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); v.add_child(h); var hr := UiKit.Slide.new("Start", 0, 17); hr.lo = 7.0; hr.hi = 19.0; hr.step = 0.25; hr.value = _isle.hour; hr.fmt = func(x: float) -> String: return "%s, the field closes at 21:00" % UiKit.clock(x)
	hr.changed.connect(func(x: float) -> void: _isle.hour = x); hr.custom_minimum_size = Vector2(476, 48); h.add_child(hr)
	var t := UiKit.Btn.new("Emergencies", UiKit.Btn.NORMAL, 16, Vector2(150, 42)); t.on = _isle.trouble; t.pressed.connect(func() -> void: _isle.trouble = not _isle.trouble; t.on = _isle.trouble); h.add_child(t); _gap(v, 12)
	var d := HBoxContainer.new(); d.add_theme_constant_override("separation", 8); v.add_child(d); var go := UiKit.Btn.new("Open the small tower", UiKit.Btn.PRIMARY, 20, Vector2(640 if saved.is_empty() else 316, 62)); go.sound = "confirm"
	if not saved.is_empty():
		var c := UiKit.Btn.new("Continue", UiKit.Btn.PRIMARY, 20, Vector2(316, 62)); c.note = "Day %d, %s" % [saved.day, SmallField.clock(saved.t) if saved.t > 0.0 else "morning"]; c.sound = "confirm"; d.add_child(c); go.kind = UiKit.Btn.NORMAL; go.note = "A new island replaces the saved one"
		c.pressed.connect(func() -> void: if SmallMode.company(false, 0, SmallStation.FREE) == null: show_page("island"); _lbl(_col(84, 640, 640), "The saved island could not be read. Open a new one.", 17, UiKit.WARN, false, 640))
	go.pressed.connect(_open_isle); d.add_child(go); _back("title")
func _open_isle() -> void:
	var o := _isle.duplicate(); if o.hour <= 7.0: o.hour = SmallDays.OPENS - 0.14
	SmallMode.play(o)

## Where he works. A touch takes that desk and leaves the other one; "More than one desk" keeps those he has. There is always one, so the tower can always be opened.
func _row_desks(v: Node) -> void:
	var st: Dictionary = _setup.staffing; var mine := func() -> Array: return Airport.POSITIONS.filter(func(p): return st[p] == "PLAYER")
	if mine.call().is_empty(): st[&"TWR"] = "PLAYER"
	if not _setup.has("many"): _setup.many = mine.call().size() > 1
	var top := HBoxContainer.new(); v.add_child(top); _lbl(top, "Where you work", 15, UiKit.DIM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var more := UiKit.Btn.new("More than one desk", UiKit.Btn.NORMAL, 14, Vector2(190, 28)); more.on = _setup.many; top.add_child(more)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); v.add_child(row); var tiles := {}; var said := _lbl(v, "", 15, UiKit.TEXT)
	var show := func() -> void:
		for p in tiles: tiles[p].on = st[p] == "PLAYER"
		more.on = _setup.many; said.text = desk_words(mine.call())
	for p in Airport.POSITIONS:
		var b := UiKit.Btn.new(Airport.POSITION_NAMES[p].replace("Clearance ", ""), UiKit.Btn.NORMAL, 17, Vector2(121, 58)); b.note = {&"DEL": "Flight plans", &"GND": "Push and taxi", &"TWR": "Runways", &"APP": "Radar"}[p]; row.add_child(b); tiles[p] = b
		b.pressed.connect(func():
			if not _setup.many: for q in Airport.POSITIONS: st[q] = "PLAYER" if q == p else "AI"
			elif st[p] != "PLAYER": st[p] = "PLAYER"
			elif mine.call().size() > 1: st[p] = "AI"
			show.call())
	var boss := UiKit.Btn.new("Boss table", UiKit.Btn.NORMAL, 17, Vector2(124, 58)); boss.note = "All the rest"; boss.pressed.connect(func(): show_page("boss")); row.add_child(boss)
	more.pressed.connect(func():
		_setup.many = not _setup.many
		if not _setup.many: var l: Array = mine.call(); for q in l.slice(1): st[q] = "AI"
		show.call())
	show.call()
## "You work at Ground. Colleagues take the other desks."
static func desk_words(l: Array) -> String:
	var n: Array = l.map(func(p): return Airport.POSITION_NAMES[p].replace("Clearance ", ""))
	if n.size() >= 4: return "You work at all four desks, alone."
	var w: String = n[0] if n.size() == 1 else ", ".join(n.slice(0, -1)) + " and " + n[-1]
	return "You work at %s. Colleagues take the other %s." % [w, "desk" if n.size() == 3 else "desks"]

func _row_weather(v: Node) -> void:
	_lbl(v, "Weather to start with. After that it changes by itself.", 15, UiKit.DIM)
	var wx := UiKit.Seg.new([{"value": "clear", "label": "Clear"}, {"value": "fair", "label": "Fair"}, {"value": "overcast", "label": "Overcast"}, {"value": "rain", "label": "Rain"}, {"value": "fog", "label": "Fog"}, {"value": "storm", "label": "Storm"}], _setup.weather, 16, 42); wx.picked.connect(func(x): _setup.weather = x); v.add_child(wx)

func _row_when(v: Node) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); v.add_child(h)
	var hr := UiKit.Slide.new("Start", 0, 17); hr.lo = 0; hr.hi = 23.75; hr.step = 0.25; hr.value = _setup.hour; hr.fmt = func(x): return "%s, %s" % [UiKit.clock(x), DayCurve.name_of(x).to_lower()]
	hr.changed.connect(func(x): _setup.hour = x); hr.custom_minimum_size = Vector2(300, 48); h.add_child(hr)
	var se := UiKit.Seg.new([{"value": "spring", "label": "Spring"}, {"value": "summer", "label": "Summer"}, {"value": "autumn", "label": "Autumn"}, {"value": "winter", "label": "Winter"}], _setup.season, 15, 42); se.size_flags_horizontal = Control.SIZE_EXPAND_FILL; se.picked.connect(func(x): _setup.season = x); h.add_child(se)

func _row_traffic(v: Node) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); v.add_child(h)
	var tr := UiKit.Slide.new("Traffic", 0, 17); tr.lo = 0.1; tr.hi = 1.0; tr.step = 0.05; tr.value = _setup.traffic; tr.fmt = func(x): return "%s, about %d planes an hour" % [["Quiet", "Steady", "Busy", "Relentless"][clampi(int(x * 4.0), 0, 3)], roundi(lerpf(12.0, 60.0, x))]
	tr.changed.connect(func(x): _setup.traffic = x); tr.custom_minimum_size = Vector2(476, 48); h.add_child(tr)
	var b := UiKit.Btn.new("Emergencies", UiKit.Btn.NORMAL, 16, Vector2(150, 42)); b.on = _setup.events; b.pressed.connect(func(): _setup.events = not _setup.events; b.on = _setup.events); h.add_child(b)

func _row_time(v: Node, now: float, f: Callable) -> void:
	_lbl(v, "How fast the day passes. Planes and people always move in real time.", 15, UiKit.DIM)
	var t := UiKit.Seg.new(FreePlay.SPEEDS.keys().map(func(k): return {"value": float(k), "label": FreePlay.SPEEDS[k]}), now, 16, 42); t.picked.connect(f); v.add_child(t)

func _row_tower(v: Node) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); v.add_child(h)
	for o in [[[{"value": false, "label": "Tower is running"}, {"value": true, "label": "Dark tower, I start it"}], _setup.get("cold_start", false), func(x): _setup.cold_start = x], [[{"value": "trainee", "label": "Easy"}, {"value": "controller", "label": "Normal"}, {"value": "expert", "label": "Expert"}], Settings.get_v("game/help"), func(x): Settings.set_v("game/help", x)]]:
		var s := UiKit.Seg.new(o[0], o[1], 16, 42); s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.picked.connect(o[2]); h.add_child(s)

## The way to the coat hook: hand over in a sentence, see the report, choose when you come back.
func _page_boss() -> void: BossMenu.setup(self)

func _page_home() -> void:
	if BossMode.brain != null and BossMode.mine(): BossMenu.home(self); return
	var r: Dictionary = Sim.report(); if inquiry != null: inquiry.fill(r)
	r.clock_from = fposmod(Game.free.came, 24.0); r.clock_to = Sim.hour; _report = r; scrim.visible = false
	var ways: Array = Game.free.returns().map(func(o): return {"text": o.text, "do": func(): Game.free.come_back(o.hour)}); ways.append({"text": "Carry on", "do": func(): Game.set_paused(false)})
	var d = load("res://ui/debrief.gd").new().setup(r, inquiry, {"title": FreePlay.when_words(Game.free.day(), Sim.hour).get_slice(",", 0), "ways": ways, "farewell": Game.free.farewell()}); page.add_child(d)
	d.menu.connect(func(): Game.to_menu())

## What happened at the airport, by the hour and by the day.
func _page_days() -> void:
	_heading("The airport so far", "Open since %s" % Almanac.date_words(int(Game.free.totals.get("since", 0)))); var g: Dictionary = Game.free.figures()
	var b := preload("res://ui/day_bars.gd").new(); b.figures = g; b.position = Vector2(84, 150); b.size = Vector2(1100, 600); page.add_child(b); _back("pause")

## Hours have gone by: a dark moment with the date and what happened meanwhile. A key or a click ends it.
func _curtain(news: Array) -> void:
	var c := preload("res://ui/curtain.gd").new(); c.title = FreePlay.when_words(Game.free.day(), Sim.hour); c.lines = news; add_child(c)

func _page_guide() -> void:
	var g: Control = preload("res://guide/guide_view.gd").new(); g.set_anchors_preset(Control.PRESET_FULL_RECT); page.add_child(g)
	g.closed.connect(func(): show_page("title" if in_menu() else "pause")); g.open("")

func _page_help() -> void:
	_heading("How to play")
	var a := _col(84, 136, 470, 5)
	for k in [["W A S D", "Walk. Hold Shift to walk faster."], ["Mouse", "Look. Click a plane to select it."], ["E", "Use what you look at. At a screen, lean in and work on it."], ["Q and E", "On a dial: Q turns it left, E turns it right. Hold to keep turning."], ["In a chair", "W A S D rolls it, E gets you up. Double-click a screen to lean in."], ["Esc", "Lean back, or pause."], ["Tab", "Free the mouse while you stand or sit."], ["1 2 3 4", "Go to Delivery, Ground, Tower, Approach. At a screen: its metal keys."], ["Pinch, + -", "Zoom in on a screen. Two fingers move it. Pinch zooms the binoculars (B) too."], ["Space", "Say it: the sentence on the radio screen goes out."], ["F", "Go to the next caller, the most urgent one first."], ["H", "Ask your supervisor what to do next."], ["%s  %s" % [Controls.sign_on(KEY_BRACKETLEFT), Controls.sign_on(KEY_BRACKETRIGHT)], "Slow down or speed up time in a shift. Not in free play."]]:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 16); a.add_child(h)
		var kb := _lbl(h, Controls.here(k[0]), 17, UiKit.ACCENT, true); kb.add_theme_font_override("font", UiKit.font(true, true)); kb.custom_minimum_size.x = 104
		_lbl(h, Controls.here(k[1]), 17, UiKit.TEXT, false, 340)
	var b := _col(620, 136, 470, 14)
	for p in [["Clearance Delivery", "Checks each departure's flight plan, fixes mistakes and reads the route to the pilot."], ["Ground", "Pushbacks and taxi routes. Everything that moves, except on the runways."], ["Tower", "Owns the runways: line up, take off, land, cross. One aircraft on a runway at a time."], ["Approach", "Works radar one floor down. Turns, descents and speeds that put arrivals in a neat line. Keep everyone 3 miles or 1,000 feet apart."]]:
		var c := VBoxContainer.new(); c.add_theme_constant_override("separation", 2); b.add_child(c)
		_lbl(c, p[0], 19, UiKit.TEXT, true); _lbl(c, p[1], 16, UiKit.DIM, false, 450)
	_gap(b, 2)
	_lbl(b, "Always listen to the readback. Now and then a pilot repeats the wrong number, and you are the only one who will notice.", 17, UiKit.WARN, false, 450)
	_back("title" if in_menu() else "pause")

func _page_settings() -> void:
	WorldGraphics.see_window(); _heading("Settings")
	var v := _col(84, 136, 460, 10); var w := _col(600, 136, 460, 10)
	_lbl(v, "Graphics", 15, UiKit.DIM)
	var q := UiKit.Seg.new([{"value": "low", "label": "Low"}, {"value": "medium", "label": "Medium"}, {"value": "high", "label": "High"}, {"value": "ultra", "label": "Ultra"}], Settings.get_v("gfx/preset"), 16, 42); q.picked.connect(func(x): Settings.set_v("gfx/preset", x)); v.add_child(q)
	var b := UiKit.Btn.new("Find the best setting for this computer", UiKit.Btn.NORMAL, 15, Vector2(460, 40)); v.add_child(b); b.pressed.connect(_find_best)
	if not _best.is_empty(): _lbl(v, _best, 15, UiKit.WARN if _best.contains("cannot") else UiKit.GOOD, false, 450)
	_slide(v, "Resolution scale", "gfx/render_scale", 0.5, 1.0, 0.05); _slide(v, "Field of view", "gfx/fov", 45, 95, 1, func(x): return "%d°" % int(x))
	_lbl(v, "Highest frame rate", 15, UiKit.DIM); var h := UiKit.Seg.new([{"value": "60", "label": "60"}, {"value": "screen", "label": "Like the screen"}, {"value": "none", "label": "No limit"}], Settings.get_v("gfx/max_fps"), 16, 42); v.add_child(h)
	h.picked.connect(func(x: String) -> void: Settings.set_v("gfx/max_fps", x))
	_toggles(v, [["gfx/fullscreen", "Full screen"], ["gfx/vsync", "V-sync"], ["gfx/show_fps", "Show FPS"]])
	if OS.get_name() != "Windows": _toggles(v, [["gfx/steady", "Steady picture (High and Ultra)"]])      # only a Mac can do that (world/graphics.gd)
	_gap(v, 8); _lbl(v, "Controls", 15, UiKit.DIM)
	_slide(v, "Mouse sensitivity", "control/mouse_sens", 0.2, 3.0, 0.1, func(x): return "%.1f" % x)
	_toggles(v, [["control/invert_y", "Invert look"], ["control/head_bob", "Head bob"]])
	_lbl(w, "Sound", 15, UiKit.DIM)
	_slide(w, "Master", "audio/master"); _slide(w, "Radio", "audio/radio"); _slide(w, "Ambience", "audio/ambience"); _slide(w, "Effects", "audio/effects")
	_toggles(w, [["audio/voices", "Pilot voices"], ["audio/controller_voice", "Your own voice"]])
	if Radio.voices != null and Radio.voices.state_words() != "": _lbl(w, Radio.voices.state_words(), 14, UiKit.WARN, false, 460)
	_gap(w, 8); _lbl(w, "Game", 15, UiKit.DIM)
	_toggles(w, [["game/subtitles", "Radio subtitles"], ["game/tags", "Tags on all planes"], ["game/helpers", "Floating lists"]]); _toggles(w, [["game/readback_errors", "Wrong readbacks"], ["game/hints", "Supervisor tips"]]); _toggles(w, [["game/updates", "Look for updates on the internet at every start"]])
	_back("title" if in_menu() else "pause")

var _best := ""                    ## what the search found, shown until the page is left
func _find_best() -> void:
	var r: Dictionary = await Game.main.find_best(); if _page_name != "settings": return
	_best = "%s, resolution %d %%: %s" % [str(r.level).capitalize(), roundi(r.scale * 100.0), "a picture takes %.0f ms, and 60 a second allow 17" % r.ms if r.ms <= 16.7 else "the lightest one, but this computer cannot draw 60 a second"]; show_page("settings"); _best = ""

func _slide(p: Node, t: String, k: String, lo := 0.0, hi := 1.0, st := 0.05, f := Callable()) -> void:
	var s := UiKit.Slide.new(t, 0, 16); s.lo = lo; s.hi = hi; s.step = st; s.value = Settings.get_v(k)
	if f.is_valid(): s.fmt = f
	s.custom_minimum_size = Vector2(460, 44); s.changed.connect(func(x): Settings.set_v(k, x)); p.add_child(s)

func _toggles(p: Node, list: Array) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); p.add_child(h)
	for o in list:
		var b := UiKit.Btn.new(o[1], UiKit.Btn.NORMAL, 15, Vector2(0, 40)); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.on = Settings.get_v(o[0])
		b.pressed.connect(func(): Settings.set_v(o[0], not Settings.get_v(o[0])); b.on = Settings.get_v(o[0]); if o[0] == "gfx/fullscreen": _other_size()); h.add_child(b)

## A window made large has two to five times the points, and full screen has more than the window: the level that was right for one is wrong for the other, unless the player has chosen himself. What was
## found for the new size before is taken at once (core/best.gd). Else the game looks, which covers the picture for a few seconds: on these pages, or when the next of them opens. Never while somebody works.
const LOOKS := ["title", "pause", "settings"]
var _unknown := false              ## the window has a size the game has never looked for
var _rest: Timer
func _other_size() -> void:
	for i in 8: await get_tree().process_frame
	if not _covered(): _rested()
## A window that is being dragged says a new size with every picture: it counts when it has rested for a second. Also when it was only moved: the other screen may show more pictures a second.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_POSITION_CHANGED and _rest != null: _rest.start()
func _watch_window() -> void:
	_rest = Timer.new(); _rest.one_shot = true; _rest.wait_time = 1.0; _rest.timeout.connect(_rested); add_child(_rest); get_window().size_changed.connect(func() -> void: _rest.start())
func _rested() -> void:
	if _covered(): _rest.start(); return      # the game still starts, or is looking: afterwards
	WorldGraphics.apply_window()
	var was := Best.now(); _unknown = not Best.settle(get_window().size)
	if _unknown and _page_name in LOOKS: _look()
	elif _page_name == "settings" and was != Best.now(): show_page("settings")
func _look() -> void:
	if not Best.up_there(): return            # on a lower floor there is nothing to measure: with the next page after he has come up again
	_unknown = false; if Game.main == null: return
	if _page_name == "settings": _find_best()
	else: Game.main.find_best()
## The picture of the tower lies over everything (core/loading.gd) and is not yet on its way out
func _covered() -> bool: return Game.main != null and Game.main.get_children().any(func(n: Node) -> bool: return n is LoadingScreen and n.share < 1.0)

func _page_pause() -> void:
	var free := DayCurve.on(Game.config); var boss: bool = BossMode.brain != null
	_heading("Paused", "%s, %s local" % [Game.config.get("title", "Shift") if not free else Almanac.date_words(Game.free.day()), UiKit.clock()])
	var m := _col(84, 172, 500, 9)
	_strip(m, "Back to the tower", "", "RESUME", UiKit.GOOD, func(): Game.set_paused(false), 56.0)
	if Firm.live(): _pause_firm(m); return
	if Game.small != null: _pause_small(m); return
	if free: _strip(m, "Go home", "See your report, choose when you come back", "HOME", UiKit.WARN, func(): show_page("home"), 62.0); _strip(m, "The airport so far", "", "DAYS", UiKit.DEP, func(): show_page("days"), 56.0)
	_strip(m, "How to play", "", "BRIEF", UiKit.ARR, func(): show_page("help"), 56.0)
	_strip(m, "Guidebook", "", "BOOK", UiKit.ARR, func(): show_page("guide"), 56.0)
	_strip(m, "Settings", "", "SET", UiKit.ARR, func(): show_page("settings"), 56.0)
	if boss and not BossMode.mine(): _strip(m, "Give the desk to Grace", "You are no longer the boss", "GRACE", UiKit.ARR, func(): BossMode.it.leave(); show_page("pause"), 56.0)
	if free: _strip(m, "Leave", "The airport is saved", "MENU", UiKit.FAINT, func(): Game.to_menu(), 62.0); _pause_free(); return
	_strip(m, "End shift", "See your report", "RELIEF", UiKit.WARN, func(): Game.end_shift(), 62.0)
	_strip(m, "Leave without a report", "", "MENU", UiKit.FAINT, func(): Game.to_menu(), 56.0)

## The small tower: the company or free play, both with a file; only a single shift has none
func _pause_small(m: VBoxContainer) -> void:
	var st: SmallStation = Game.small.station; _strip(m, "How to play", "", "BRIEF", UiKit.ARR, func(): show_page("help"), 56.0); _strip(m, "Guidebook", "", "BOOK", UiKit.ARR, func(): show_page("guide"), 56.0); _strip(m, "Settings", "", "SET", UiKit.ARR, func(): show_page("settings"), 56.0)
	_strip(m, "Leave", "" if not st.days else "The island is saved" if st.carefree else "Your company is saved", "MENU", UiKit.FAINT, func(): Game.to_menu(), 62.0)

## The big airport of the company: nobody goes home here, he sleeps on floor 7
func _pause_firm(m: VBoxContainer) -> void:
	_strip(m, "How to play", "", "BRIEF", UiKit.ARR, func(): show_page("help"), 56.0); _strip(m, "Guidebook", "", "BOOK", UiKit.ARR, func(): show_page("guide"), 56.0); _strip(m, "Settings", "", "SET", UiKit.ARR, func(): show_page("settings"), 56.0)
	_strip(m, "Leave", "Your company is saved", "MENU", UiKit.FAINT, func(): Game.to_menu(), 62.0)
	var v := _col(660, 172, 480, 8); _lbl(v, "Your company today", 15, UiKit.DIM)
	for q: Array in Firm.it.today_words():
		var h := HBoxContainer.new(); h.custom_minimum_size.x = 480; v.add_child(h); _lbl(h, q[0], 18).size_flags_horizontal = Control.SIZE_EXPAND_FILL; _lbl(h, q[1], 18, UiKit.DIM)
	_gap(v, 8); _lbl(v, "The office and your bed are on floor 7. Go to bed when the day is done: that closes the books.", 16, UiKit.DIM, false, 480)

## Beside the strips: how fast the day passes, and how the goals of this hour stand.
func _pause_free() -> void:
	var v := _col(660, 172, 480, 10); _row_time(v, DayCurve.speed(Sim), func(x): Game.free.set_day_speed(x)); _gap(v, 18)
	if inquiry == null or inquiry.goals.goals.is_empty(): return
	_lbl(v, "Goals until %s" % UiKit.clock(inquiry.goals.until), 15, UiKit.DIM)
	for g in inquiry.goals.list(false):
		var h := HBoxContainer.new(); h.custom_minimum_size.x = 480; v.add_child(h); var t := _lbl(h, g.text, 18, UiKit.GOOD if g.done else UiKit.TEXT); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _lbl(h, g.now, 18, UiKit.GOOD if g.done else UiKit.DIM)

func _page_report() -> void:
	var r := _report; var t: String = Game.config.get("title", "Free play")
	if DayCurve.on(Game.config): # an accident. The airport opens again later the same day
		scrim.visible = false; fade.visible = false; r.clock_from = fposmod(Game.free.came, 24.0); r.clock_to = Sim.hour
		var e = load("res://ui/debrief.gd").new().setup(r, inquiry, {"title": t, "again": "Open the airport again"}); page.add_child(e); e.again.connect(func(): Game.free.reopen()); e.menu.connect(func(): Game.to_menu()); return
	var pts := int(r.get("points", 0)); var best: Dictionary = Settings.get_v("game/best_scores").duplicate()
	if not r.has("record"): r["first"] = not best.has(t); r["record"] = r.first or pts > int(best[t]) # the page can be shown twice
	if r.record and pts > int(best.get(t, 0)): best[t] = pts; Settings.set_v("game/best_scores", best)
	if Game.config.get("tutorial", "") != "": Settings.set_v("game/tutorial_done", true)
	scrim.visible = false; fade.visible = false # the page brings its own light
	var d = load("res://ui/debrief.gd").new().setup(r, inquiry, {"title": t, "record": r.record, "first": r.first}); page.add_child(d)
	d.again.connect(func(): var c := Game.asked.duplicate(true); c.seed = 0 if c.get("tutorial", "") == "" else c.seed; Game.start_shift(c))
	d.menu.connect(func(): Game.to_menu())
