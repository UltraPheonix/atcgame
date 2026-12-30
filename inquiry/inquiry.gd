extends CanvasLayer
## What happens when aircraft meet, and the tape every shift is recorded on.
##   recorder   the live tape and its clips (recorder.gd)
##   finding    the last finding, {} when there was none (fields: see finding.gd)
##   goals      the three goals of this shift (goals.gd)
##   holds_report() -> bool   true while the investigation comes before the end-of-shift page
##   show_clip(clip) / hide_clip()   replays a clip behind a page (the debrief uses it)
##   signal done(finding)     the investigation page was closed
## Also on the bus, for the career: Bus "inquiry_finished"(finding), and `inquiry` in the shift report: finding.cost = {money, reputation, days, share, lines}.
## A crash: slow time and silence, black, then the investigation; the shift is over. A near miss that was pure luck: the same, but the shift goes on.
const Recorder := preload("res://inquiry/recorder.gd")
const Finding := preload("res://inquiry/finding.gd")
const Goals := preload("res://inquiry/goals.gd")
const Stage := preload("res://inquiry/replay_stage.gd")
const Page := preload("res://inquiry/page.gd")

signal done(finding)

enum { IDLE, MOMENT, DARK, PAGE, LEAVING }
const MOMENT_CRASH := 5.4          ## real seconds between the impact and black
const MOMENT_NEAR := 2.2
const DARK_CRASH := 3.6
const DARK_NEAR := 1.6
const SLOW := 0.16
const SCALE := [1.0, 1.0, 2.4, 6.5, 13.0]   ## size of the airport by career stage, for the costs (career/data); a single shift is the big one
const HUSH := {&"Radio": -60.0, &"UI": -60.0, &"Effects": -30.0, &"Ambience": -14.0}

var recorder := Recorder.new()
var goals := Goals.new()
var finding := {}
var near_misses: Array = []        ## findings of near misses this shift
var stage: Stage
var page: Page
var enabled := true                ## false = nothing interrupts the shift (test bots)

var _phase := IDLE
var _c := 0.0
var _event := {}
var _bus := {}
var _black: ColorRect
var _line1: Label
var _line2: Label
var _told := false
var _hidden: Array = []            ## overlays of the tower that were put away for the investigation

func _ready() -> void:
	layer = 30; process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = 2
	if not Bus.has_signal("inquiry_finished"): Bus.add_user_signal("inquiry_finished", [{"name": "finding", "type": TYPE_DICTIONARY}])
	_black = ColorRect.new(); _black.color = Color(0.004, 0.007, 0.011, 0.0); _black.set_anchors_preset(Control.PRESET_FULL_RECT); _black.mouse_filter = Control.MOUSE_FILTER_IGNORE; _black.visible = false; add_child(_black)
	var v := VBoxContainer.new(); v.set_anchors_and_offsets_preset(Control.PRESET_CENTER); v.grow_horizontal = Control.GROW_DIRECTION_BOTH; v.grow_vertical = Control.GROW_DIRECTION_BOTH; v.add_theme_constant_override("separation", 10); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; _black.add_child(v)
	_line1 = _label(v, 30, UiKit.TEXT); _line2 = _label(v, 18, UiKit.DIM)
	stage = Stage.new(); stage.name = "Replay"; add_child(stage)
	recorder.attach(); recorder.very_close.connect(_on_very_close)
	Bus.crash.connect(_on_crash); Bus.shift_started.connect(_on_start); Bus.shift_ended.connect(_on_ended); Bus.game_state_changed.connect(_on_state)
	Bus.phase_changed.connect(goals.on_phase); Bus.alert_raised.connect(goals.on_alert)

func _exit_tree() -> void:
	recorder.detach()
	if not _bus.is_empty(): _sound(0.0)

func _label(p: Node, size: int, col: Color) -> Label:
	var l := Label.new(); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_font_override("font", UiKit.font()); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(l)
	return l

func busy() -> bool:
	return _phase != IDLE

func holds_report() -> bool:
	return _phase != IDLE

# ------------------------------------------------------------------ the shift
func _on_start(cfg: Dictionary) -> void:
	_drop(); finding = {}; near_misses.clear(); _told = false
	recorder.reset(); goals.start(cfg)

func _on_state(s: int) -> void:
	if s == Game.State.MENU: _drop()

## Leaves everything as it is outside, whatever was going on.
func _drop() -> void:
	if page != null: page.queue_free(); page = null
	stage.close(); _overlays(true)
	if _phase != IDLE: _sound(0.0)
	_phase = IDLE; _event = {}; _black.visible = false; _black.color.a = 0.0

func _on_crash(x, y, where) -> void:
	if not enabled or Game.state != Game.State.SHIFT or _phase in [DARK, PAGE, LEAVING] or _phase == MOMENT and _event.kind == "crash": return
	_begin({"kind": "crash", "a": x.id, "b": y.id if y != null else -1, "t": Sim.time, "pos": where, "d": 0.0, "h": 0.0, "v": 0.0})

func _on_very_close(i: Dictionary) -> void:
	if not enabled or _phase != IDLE or Game.state != Game.State.SHIFT or Sim.crashed: return
	var e := {"kind": "near", "a": i.a, "b": i.b, "t": i.t, "d": i.d, "h": i.h, "v": i.v, "what": i.kind}
	if not _ours(i.a) and not _ours(i.b) or not near_misses.is_empty(): # not at the player's desk, or the second one today: only write it down
		near_misses.append(_investigate(e)); return
	_begin(e)

func _ours(id: int) -> bool:
	var ac := Sim.by_id(id)
	return ac != null and (Game.is_player(ac.controller) or Game.is_player(&"TWR") and (ac.on_ground and ac.phase != Aircraft.Phase.PARKED or ac.phase in [Aircraft.Phase.FINAL, Aircraft.Phase.GO_AROUND]))

func _begin(e: Dictionary) -> void:
	_event = e; _phase = MOMENT; _c = 0.0
	_event.staffing = Game.staffing.duplicate()
	if _bus.is_empty():
		for n in HUSH: var i := AudioServer.get_bus_index(n); if i >= 0: _bus[n] = AudioServer.get_bus_volume_db(i)

func _investigate(e: Dictionary) -> Dictionary:
	e["staffing"] = e.get("staffing", Game.staffing.duplicate()); e["scale"] = SCALE[clampi(int(Game.config.get("stage", 4)), 1, 4)]
	return Finding.make(recorder.snapshot(), e)

## 0 = as it was, 1 = silence.
func _sound(k: float) -> void:
	for n in _bus: AudioServer.set_bus_volume_db(AudioServer.get_bus_index(n), _bus[n] + HUSH[n] * k)
	if k <= 0.0:
		_bus = {}
		if Audio.has_method("_volumes"): Audio._volumes()

# ------------------------------------------------------------------ the moment
func _process(delta: float) -> void:
	if Game.state == Game.State.SHIFT and Sim.running:
		recorder.tick(); goals.tick()
		if not _told and Sim.time > 7.0:
			_told = true
			if not goals.goals.is_empty() and str(Game.config.get("tutorial", "")) == "": Bus.toast.emit(goals.words(), "info")
	if _phase == IDLE: return
	var d := minf(delta, 0.1); _c += d
	match _phase:
		MOMENT:
			var len_ := MOMENT_CRASH if _event.kind == "crash" else MOMENT_NEAR
			if Game.state == Game.State.SHIFT: Sim.time_scale = lerpf(1.0, SLOW, smoothstep(0.0, 0.7, _c))
			_sound(smoothstep(0.5 if _event.kind == "crash" else 0.0, len_ * 0.7, _c))
			_dark(smoothstep(len_ - (2.2 if _event.kind == "crash" else 1.0), len_, _c), "", "")
			if _c >= len_: _go_dark()
		DARK:
			var len_ := DARK_CRASH if _event.kind == "crash" else DARK_NEAR
			_line1.modulate.a = smoothstep(0.2, 0.9, _c); _line2.modulate.a = smoothstep(0.7, 1.5, _c)
			if _c >= len_ and page != null: _phase = PAGE; _c = 0.0; page.begin()
		PAGE:
			var k := 1.0 - smoothstep(0.0, 1.6, _c); _dark(k, _line1.text, _line2.text); _line1.modulate.a = clampf(k * 2.0 - 1.0, 0.0, 1.0); _line2.modulate.a = _line1.modulate.a
		LEAVING:
			_dark(smoothstep(0.0, 0.5, _c), "", "")
			if _c >= 0.5: _leave()

func _dark(a: float, l1: String, l2: String) -> void:
	_black.color.a = a; _black.visible = a > 0.002; _line1.text = l1; _line2.text = l2

func _go_dark() -> void:
	_phase = DARK; _c = 0.0
	if finding.is_empty() or finding.get("event_t", -1.0) != _event.t: _find()
	_dark(1.0, "%s, %s" % [finding.place.left(1).to_upper() + finding.place.substr(1), finding.clock.left(5)] if finding.place != "" else finding.clock.left(5),
		"The rescue crews are on their way. The airport is closed." if _event.kind == "crash" else "That was too close. Before the shift goes on, look at how it happened.")
	_line1.modulate.a = 0.0; _line2.modulate.a = 0.0
	Sim.time_scale = 1.0
	if Game.state == Game.State.SHIFT:
		if _event.kind == "crash": Game.end_shift()
		else: Game.set_paused(true)
	_open.call_deferred()

func _find() -> void:
	finding = _investigate(_event); finding["event_t"] = _event.t; finding["record"] = recorder.snapshot()
	if _event.kind == "near": near_misses.append(finding)
	Bus.emit_signal("inquiry_finished", finding)

func _open() -> void:
	if _phase != DARK or page != null: return
	_overlays(false)
	page = Page.new(); add_child(page); move_child(page, 0)
	page.setup(self, stage, finding); page.leave.connect(func(): if _phase == PAGE: _phase = LEAVING; _c = 0.0)

## Binoculars, prompts and the like belong to the player's eyes, not to the replay.
func _overlays(on: bool) -> void:
	if on:
		for l in _hidden: if is_instance_valid(l): l.visible = true
		_hidden.clear()
	elif Game.main != null:
		for l in Game.main.find_children("*", "CanvasLayer", true, false):
			if l != self and l.layer < 20 and l.visible: l.visible = false; _hidden.append(l)

func _leave() -> void:
	var near: bool = _event.kind == "near"
	if page != null: page.queue_free(); page = null
	stage.close(); _overlays(true); _phase = IDLE; _sound(0.0); _event = {}
	if near and Game.state == Game.State.PAUSED: Game.set_paused(false)
	done.emit(finding)
	var tw := create_tween(); tw.tween_property(_black, "color:a", 0.0, 0.8); tw.tween_callback(func(): if _phase == IDLE: _black.visible = false)

## Runs before anybody else reads the report, so the career finds the finding in it.
func _on_ended(r: Dictionary) -> void:
	recorder.finish(); fill(r)
	if Sim.crashed and enabled:
		if _phase == MOMENT: _find(); _go_dark.call_deferred() # ended by the clock or by the player before the screen was black
		if not finding.is_empty() and finding.kind == "crash": r["inquiry"] = finding

## What the tape and the goals add to a report. Endless play asks for one while the game goes on.
func fill(r: Dictionary) -> void:
	r["best_streak"] = maxi(recorder.best_streak, int(r.get("best_streak", 0)))
	if not r.has("goals") and not goals.goals.is_empty(): r["goals"] = goals.list()
	r["closest"] = recorder.closest.duplicate()
	r["near_misses"] = near_misses.map(func(f): return {"title": f.title, "clock": f.clock, "cost": f.cost, "yours": f.yours})

func _input(e: InputEvent) -> void:
	if _phase in [MOMENT, DARK, LEAVING] and (e is InputEventKey or e is InputEventMouseButton): get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ clips behind another page
func show_clip(c: Dictionary) -> bool:
	if _phase != IDLE or c.is_empty() or c.get("rec") == null: return false
	var ok := stage.open(c.rec, {"t0": c.t0, "t1": c.t1, "moment": c.t, "a": c.focus, "b": c.ids[1] if c.ids.size() > 1 else -1, "hour": c.hour, "style": "clip"})
	stage.aside = -0.42
	if ok: stage.easing = false; stage.play()
	return ok

## Opens the investigation once more from the end-of-shift page; done is emitted again afterwards.
func review() -> void:
	if finding.is_empty() or _phase != IDLE: return
	stage.close(); _overlays(false); _event = {"kind": finding.kind, "t": finding.event_t}; _phase = PAGE; _c = 0.0; _line1.text = ""; _line2.text = ""; _dark(1.0, "", "")
	page = Page.new(); add_child(page); move_child(page, 0)
	page.setup(self, stage, finding); page.leave.connect(func(): if _phase == PAGE: _phase = LEAVING; _c = 0.0); page.begin()

func hide_clip() -> void:
	if _phase == IDLE: stage.close()
