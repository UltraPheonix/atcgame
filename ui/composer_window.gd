extends Control
## The command window: aircraft on top, commands or one command's controls in the middle, the pilot's reply, the exact words, Transmit.
## A view of the shared brain (composer.gd). Laid out at 384 x 752; the desk screens show it enlarged, `floating` puts it over the view
## with a bar of positions underneath.

const W := 384.0
const PAD := 14.0
const IW := W - PAD * 2.0
const HEAD_H := 150.0
const BODY_Y := 158.0
const BODY_H := 300.0
const HINT_Y := 461.0
const READ_Y := 486.0
const READ_H := 54.0
const CHIP_Y := 550.0
const PREV_Y := 588.0
const PREV_H := 94.0
const SEND_Y := 688.0
const H := 752.0
const BAR_H := 46.0
const Wd := preload("res://ui/composer_widgets.gd")
const BRIEF := {"TRAFFIC": "Traffic", "WIND": "Wind"}

var brain: Node                         ## composer.gd
var floating := false
var ac: Aircraft: get = _get_ac
var _hover_reason := ""
var _dock_left := false
var _fix_was := false

var panel: Control
var head: Control
var body: Control
var grid: Control
var edit: Control
var hint: Label
var foot: Control
var chips: HBoxContainer
var send: UiKit.Btn
var fix_btn: UiKit.Btn
var bar: Control
var bar_box: HBoxContainer
var next_btn: UiKit.Btn
var _slide: Tween
var _swap: Tween

func _init(the_brain: Node, over_view := false) -> void: brain = the_brain; floating = over_view
func _get_ac() -> Aircraft: return brain.ac

# ------------------------------------------------------------------ construction
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE; theme = UiKit.theme()
	if floating: set_anchors_preset(Control.PRESET_FULL_RECT)
	panel = Control.new(); panel.size = Vector2(W, H); panel.mouse_filter = Control.MOUSE_FILTER_STOP; panel.draw.connect(_draw_panel); panel.visible = false; add_child(panel)
	head = Control.new(); head.size = Vector2(W, HEAD_H); head.mouse_filter = Control.MOUSE_FILTER_IGNORE; head.draw.connect(_draw_head); panel.add_child(head)
	body = Control.new(); body.position = Vector2(PAD, BODY_Y); body.size = Vector2(IW, BODY_H); body.clip_contents = true; body.mouse_filter = Control.MOUSE_FILTER_IGNORE; panel.add_child(body)
	grid = Control.new(); grid.size = body.size; grid.mouse_filter = Control.MOUSE_FILTER_IGNORE; body.add_child(grid)
	edit = Control.new(); edit.size = body.size; edit.mouse_filter = Control.MOUSE_FILTER_IGNORE; edit.visible = false; body.add_child(edit)
	hint = Label.new(); hint.position = Vector2(PAD, HINT_Y); hint.size = Vector2(IW, 20); hint.add_theme_font_size_override("font_size", 14); hint.clip_text = true; panel.add_child(hint)
	foot = Control.new(); foot.position = Vector2(0, READ_Y); foot.size = Vector2(W, H - READ_Y); foot.mouse_filter = Control.MOUSE_FILTER_IGNORE; foot.draw.connect(_draw_foot); panel.add_child(foot)
	fix_btn = UiKit.Btn.new("Correct", UiKit.Btn.NORMAL, 14, Vector2(78, 34)); fix_btn.position = Vector2(W - PAD - 78, READ_Y + 10); fix_btn.size = Vector2(78, 34); fix_btn.pressed.connect(brain.correct); fix_btn.tooltip_text = "The readback was wrong: say the instruction again"; panel.add_child(fix_btn)
	var sc := ScrollContainer.new(); sc.position = Vector2(PAD, CHIP_Y); sc.size = Vector2(IW, 32); sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; panel.add_child(sc)
	chips = HBoxContainer.new(); chips.add_theme_constant_override("separation", 6); sc.add_child(chips)
	send = UiKit.Btn.new("Transmit", UiKit.Btn.PRIMARY, 18, Vector2(IW, 50)); send.key = "Space"; send.position = Vector2(PAD, SEND_Y); send.size = Vector2(IW, 50); send.sound = ""; send.pressed.connect(brain.transmit); panel.add_child(send)
	var x := UiKit.Btn.new("", UiKit.Btn.GHOST, 14, Vector2(28, 28)); x.position = Vector2(W - 34, 6); x.size = Vector2(28, 28); x.tooltip_text = "Deselect"; x.pressed.connect(func(): Game.select(null)); panel.add_child(x)
	x.deco = func(b): UiKit.cross(b, Vector2(14, 14), 5.0, UiKit.DIM)
	if floating:
		var dk := UiKit.Btn.new("", UiKit.Btn.GHOST, 14, Vector2(28, 28)); dk.position = Vector2(W - 62, 6); dk.size = Vector2(28, 28); dk.tooltip_text = "Move to the other side"; dk.pressed.connect(func(): _dock_left = not _dock_left; dk.queue_redraw(); _place(true)); panel.add_child(dk)
		dk.deco = func(b): UiKit.tri(b, Vector2(14, 14), 5.0, 90.0 if _dock_left else 270.0, UiKit.DIM)
		bar = Control.new(); bar.size = Vector2(W, BAR_H); bar.mouse_filter = Control.MOUSE_FILTER_STOP; bar.draw.connect(func(): UiKit.box(bar, Rect2(Vector2.ZERO, bar.size), Color(UiKit.BG, 0.9), 7, UiKit.LINE, 1)); bar.visible = false; add_child(bar)
		bar_box = HBoxContainer.new(); bar_box.position = Vector2(6, 6); bar_box.size = Vector2(W - 12, BAR_H - 12); bar_box.add_theme_constant_override("separation", 6); bar.add_child(bar_box)
	brain.selection_changed.connect(_on_selection); brain.commands_changed.connect(_build_grid); brain.editing_changed.connect(_on_editing); brain.parameters_changed.connect(_on_parameters)
	brain.draft_changed.connect(func(): _rebuild_chips(); _mark_grid(); foot.queue_redraw())
	brain.reply_changed.connect(foot.queue_redraw); brain.hint_changed.connect(_show_hint)
	if floating:
		brain.calls_changed.connect(_bar_refresh); Bus.staffing_changed.connect(_build_bar)
		get_viewport().size_changed.connect(_place); _build_bar(); _place()
	Bus.game_state_changed.connect(func(_s): _show_state()); _show_state(); _on_selection(false)

func _show_state() -> void:
	if floating: visible = Game.state == Game.State.SHIFT; bar.visible = visible

func _place(animate := false) -> void:
	var v := get_viewport_rect().size
	var x := 16.0 if _dock_left else v.x - W - 16.0
	var by := v.y - BAR_H - 14.0
	var target := Vector2(x, by - H - 8.0)
	if animate:
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(panel, "position", target, 0.22); tw.tween_property(bar, "position", Vector2(x, by), 0.22)
	else: panel.position = target; bar.position = Vector2(x, by)

# ------------------------------------------------------------------ following the brain
var _shown_id := -1
func _on_selection(same: bool) -> void:
	if ac == null: _shown_id = -1; _close(); return
	var was := panel.visible and _shown_id >= 0; var other: bool = ac.id != _shown_id; _shown_id = ac.id
	_on_editing(false)
	if brain.descs.is_empty() or grid.get_child_count() == 0: _build_grid()
	_rebuild_chips(); _show_hint(); head.queue_redraw(); foot.queue_redraw()
	if not was: _open()
	elif other and not same:
		if _swap: _swap.kill()
		body.modulate.a = 0.0; head.modulate.a = 0.35
		_swap = create_tween().set_parallel(); _swap.tween_property(body, "modulate:a", 1.0, 0.14); _swap.tween_property(head, "modulate:a", 1.0, 0.14)

func _on_editing(animate: bool) -> void:
	if brain.editing == "": _show_grid(animate)
	else: _open_editor(brain.editing, animate)

## The radar or the surface display changed the command whose page is open.
func _on_parameters() -> void:
	if edit.get_child_count() == 0: return
	var w := edit.get_child(0); var c: Dictionary = brain.pending_cmd(brain.editing)
	if w.has_method("reload"): w.reload()
	elif w.has_method("_apply") and c.has("hdg"): w.auto_turn = str(c.get("turn", "")) == ""; w._apply(float(c.hdg), false)
	else: _open_editor(brain.editing, false)

func _open() -> void:
	if _slide: _slide.kill()
	if floating: _place()
	panel.visible = true; panel.modulate.a = 0.0; body.modulate.a = 1.0; head.modulate.a = 1.0
	if not floating: _slide = create_tween(); _slide.tween_property(panel, "modulate:a", 1.0, 0.16); return
	var x := panel.position.x; panel.position.x = x + (-28.0 if _dock_left else 28.0)
	_slide = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_property(panel, "modulate:a", 1.0, 0.16); _slide.tween_property(panel, "position:x", x, 0.2)

func _close() -> void:
	if not panel.visible: return
	if _slide: _slide.kill()
	_slide = create_tween(); _slide.tween_property(panel, "modulate:a", 0.0, 0.12); _slide.tween_callback(func(): panel.visible = false)

# ------------------------------------------------------------------ command buttons
func _build_grid() -> void:
	for c in grid.get_children(): grid.remove_child(c); c.queue_free()
	_hover_reason = ""
	if ac == null: return
	if brain.descs.is_empty(): _build_note(); return
	# order: primary first, then groups in the order the simulation lists them
	var groups := []; var by := {}; var prim := []
	for d in brain.descs:
		if d.get("primary", false) and d.enabled and prim.is_empty(): prim.append(d); continue
		var g := str(d.get("group", ""))
		if not by.has(g): by[g] = []; groups.append(g)
		by[g].append(d)
	# the talk commands everybody has go last, three to a row
	var info: Array = by.get("Information", []); groups.erase("Information")
	var gap := 6.0; var top := 58.0 if not prim.is_empty() else 0.0; var irows := ceili(info.size() / 3.0)
	var rows := irows; for g in groups: rows += ceili(by[g].size() / 2.0)
	var ng := groups.size() + (1 if irows > 0 else 0); var caps := ng > 1; var rh := 44.0
	if top + rows * (rh + gap) + ng * 19.0 > BODY_H:
		rh = floorf((BODY_H - top - ng * 19.0) / rows - gap)
		if rh < 36.0: # no room for captions: let the groups flow into each other
			caps = false; var flow := []
			for g in groups: flow += by[g]
			groups = ["*"]; by["*"] = flow; rows = ceili(flow.size() / 2.0) + irows; rh = clampf(floorf((BODY_H - top - 8.0) / rows - gap), 30.0, 42.0)
	var host: Control = grid; var iw := IW
	var need := top + rows * (rh + gap) + (ng * 19.0 if caps else 8.0) - gap
	if need > BODY_H + 4.0:
		var sc := ScrollContainer.new(); sc.size = grid.size; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; grid.add_child(sc); host = Control.new(); host.custom_minimum_size = Vector2(IW - 10.0, need); sc.add_child(host); iw = IW - 10.0
	var y := 0.0
	if not prim.is_empty(): _cmd_btn(host, prim[0], Rect2(0, 0, iw, 50), true); y = top
	if irows > 0: groups.append("Information")
	for g in groups:
		var cols := 3 if g == "Information" else 2; var n: int = by[g].size(); var w := (iw - gap * (cols - 1)) / cols
		if caps:
			var l := Label.new(); l.text = g; l.position = Vector2(1, y - 1); l.add_theme_font_size_override("font_size", 13); l.add_theme_color_override("font_color", UiKit.DIM); host.add_child(l); y += 19.0
		elif g == "Information": y += 8.0
		for i in n:
			var wide := n == 1 and caps and str(by[g][i].label).length() > 20
			_cmd_btn(host, by[g][i], Rect2((i % cols) * (w + gap), y, iw if wide else w, rh), false, cols == 3)
			if i % cols == cols - 1 or i == n - 1: y += rh + gap

func _cmd_btn(host: Control, d: Dictionary, r: Rect2, prim: bool, small := false) -> void:
	var kind := UiKit.Btn.PRIMARY if prim else (UiKit.Btn.DANGER if d.t in ["GO_AROUND", "CANCEL_TAKEOFF"] else UiKit.Btn.NORMAL)
	var b := UiKit.Btn.new(BRIEF.get(d.t, str(d.label)) if small else str(d.label), kind, 18 if prim else (14 if small else 15), r.size); b.position = r.position; b.size = r.size; b.align = UiKit.LEFT; b.key = brain.key_of(d.t); b.set_meta("t", d.t)
	b.set_disabled_soft(not d.enabled)
	b.mouse_entered.connect(func(): _hover_reason = brain.warning(brain.desc(d.t)) if d.enabled else (str(d.reason) if str(d.get("reason", "")) != "" else "Not available now"); _show_hint())
	b.mouse_exited.connect(func(): _hover_reason = ""; _show_hint())
	b.pressed.connect(func(): brain.pick(d.t))
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.double_click and e.button_index == MOUSE_BUTTON_LEFT and d.enabled and not brain.pending_cmd(d.t).is_empty(): b.accept_event(); brain.transmit())
	host.add_child(b)

## The aircraft is not ours: say who has it instead of offering buttons.
func _build_note() -> void:
	var v := Control.new(); v.size = grid.size; v.mouse_filter = Control.MOUSE_FILTER_IGNORE; grid.add_child(v)
	var c := ac.controller; var t1 := ""; var t2 := ""
	if brain.pos != &"": t1 = "Nothing to say to it right now"; t2 = "Commands appear here as soon as they make sense."
	elif c == &"": t1 = "Not on any frequency yet"; t2 = "It will call when it is ready."
	else:
		t1 = "%s has this aircraft" % UiKit.pos_name(c)
		t2 = "It has left your airspace." if c == &"CTR" else "A computer controller is working it on %s. Take over that position to give it instructions." % Airport.FREQ.get(c, "")
	v.draw.connect(func():
		UiKit.box(v, Rect2(0, 0, IW, 116), Color(UiKit.RAISED, 0.7), 6, UiKit.LINE, 1)
		UiKit.label(v, Rect2(16, 14, IW - 32, 24), t1, 18, UiKit.TEXT, UiKit.LEFT, true)
		var y := 60.0
		for s in UiKit.wrap(t2, IW - 32.0, 15): UiKit.text(v, Vector2(16, y), s, 15, UiKit.DIM); y += 21.0)

func _mark_grid() -> void:
	var host := grid
	if grid.get_child_count() > 0 and grid.get_child(0) is ScrollContainer: host = grid.get_child(0).get_child(0)
	for b in host.get_children():
		if b is UiKit.Btn: b.on = not brain.pending_cmd(b.get_meta("t", "")).is_empty()

# ------------------------------------------------------------------ parameter page
func _open_editor(t: String, animate := true) -> void:
	var d: Dictionary = brain.desc(t); var c: Dictionary = brain.pending_cmd(t)
	if d.is_empty() or c.is_empty(): return
	for q in edit.get_children(): edit.remove_child(q); q.queue_free()
	var w := _make_editor(d, c); w.position = Vector2(0, 40); w.size = Vector2(IW, BODY_H - 40); edit.add_child(w)
	if w.has_signal("edited"): w.edited.connect(brain.changed)
	var b := UiKit.Btn.new("Commands", UiKit.Btn.GHOST, 14, Vector2(112, 30)); b.position = Vector2(0, 0); b.size = Vector2(112, 30); b.align = UiKit.RIGHT; b.pressed.connect(brain.close_editor); edit.add_child(b)
	b.deco = func(q): UiKit.tri(q, Vector2(14, 15), 5.0, 270.0, UiKit.DIM)
	var l := Label.new(); l.text = str(d.label); l.position = Vector2(118, 0); l.size = Vector2(IW - 118, 30); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UiKit.font(true)); l.add_theme_font_size_override("font_size", 16); edit.add_child(l)
	grid.visible = false; edit.visible = true
	if animate: _slide_in(edit, 26.0)
	else: edit.position.x = 0.0; edit.modulate.a = 1.0

func _make_editor(d: Dictionary, c: Dictionary) -> Control:
	var ps: Array = d.get("params", [])
	if d.t == "CLEARANCE": return Wd.Form.new(ac, c, ps, IW)
	if d.t in ["TAXI", "TAXI_GATE"]: return Wd.RouteEditor.new(ac, c, d)
	if d.t == "APPROACH": return Wd.ApproachPicker.new(ac, c)
	for p in ps:
		if p.kind == "heading" and d.t == "HEADING": return Wd.HeadingDial.new(ac, c)
		if p.kind in ["altitude", "speed"]:
			var last := NAN; var m: Dictionary = brain._memory.get("%s/%s" % [brain.pos, c.t], {})
			if m.has(p.key): last = float(m[p.key])
			return Wd.Tape.new(ac, c, p.key, p.get("options", []), last)
	if ps.size() == 1 and not ps[0].get("options", []).is_empty(): return Wd.ChoiceList.new(c, ps[0], IW)
	return Wd.Form.new(ac, c, ps, IW)

func _show_grid(animate := true) -> void:
	var was := edit.visible
	edit.visible = false; grid.visible = true
	for q in edit.get_children(): edit.remove_child(q); q.queue_free()
	if was and animate: _slide_in(grid, -26.0)
	else: grid.position.x = 0.0; grid.modulate.a = 1.0
	_mark_grid(); _show_hint()

func _slide_in(c: Control, from: float) -> void:
	c.position.x = from; c.modulate.a = 0.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "position:x", 0.0, 0.16); tw.tween_property(c, "modulate:a", 1.0, 0.13)

# ------------------------------------------------------------------ chips, hints
func _rebuild_chips() -> void:
	for c in chips.get_children(): chips.remove_child(c); c.queue_free()
	var total := -6.0
	for c in brain.stack: total += UiKit.width(brain.chip_text(c), 14) + 44.0
	var fs := 14 if total <= IW else 13; var extra := 38.0 if total <= IW else 28.0
	for c in brain.stack:
		var t: String = c.t
		var b := UiKit.Btn.new(brain.chip_text(c), UiKit.Btn.NORMAL, fs, Vector2(0, 30)); b.custom_minimum_size = Vector2(UiKit.width(b.text, fs) + extra, 30); b.closable = true; b.align = UiKit.LEFT; b.on = t == brain.editing
		b.gui_input.connect(func(e): # the cross removes, the rest opens the parameters again
			if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				b.accept_event(); UiKit.click()
				if e.button_index == MOUSE_BUTTON_RIGHT or e.position.x > b.size.x - 24.0 or brain.desc(t).get("params", []).is_empty(): brain.remove(t)
				else: brain.open_editor(t); _rebuild_chips())
		chips.add_child(b)
	send.set_disabled_soft(brain.stack.is_empty() or brain.pos == &"")
	if total > IW: (func(): chips.get_parent().scroll_horizontal = 9999).call_deferred()

func _show_hint() -> void:
	var s := _hover_reason; var col := UiKit.WARN
	if s == "": s = brain.hint if brain.hint != "" else brain.advice()
	if s == "" and brain.editing == "" and brain.pos != &"" and not brain.descs.is_empty(): s = "Click to add, double-click to send at once" if brain.stack.is_empty() else ""; col = UiKit.FAINT
	if s == "" and brain.editing == "HEADING": s = "Drag the ring, or drag from the target on the radar"; col = UiKit.FAINT
	elif s == "" and brain.editing in ["TAXI", "TAXI_GATE"]: s = "Click taxiways in the order you want them used"; col = UiKit.FAINT
	hint.text = s; hint.add_theme_color_override("font_color", col)

# ------------------------------------------------------------------ position bar (over the view only)
func _build_bar() -> void:
	for c in bar_box.get_children(): bar_box.remove_child(c); c.queue_free()
	for p in Airport.POSITIONS:
		if not Game.is_player(p): continue
		var b := UiKit.Btn.new(String(p), UiKit.Btn.TAB, 15, Vector2(56, BAR_H - 12)); b.bold = true; b.set_meta("p", p); b.tooltip_text = "%s, %s" % [UiKit.pos_name(p), Airport.FREQ[p]]
		b.pressed.connect(func(): Game.set_active_position(p))
		bar_box.add_child(b)
	next_btn = UiKit.Btn.new("", UiKit.Btn.GHOST, 15, Vector2(90, BAR_H - 12)); next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; next_btn.align = UiKit.LEFT; next_btn.key = brain.key_label("F"); next_btn.pressed.connect(brain.select_next); bar_box.add_child(next_btn)
	next_btn.deco = func(b): if not b.disabled: UiKit.box(b, Rect2(0, 9, 3, b.size.y - 18), UiKit.WARN, 1)
	_bar_refresh()

func _bar_refresh() -> void:
	if bar == null or next_btn == null: return
	var w: Array = brain.waiting()
	for b in bar_box.get_children():
		if not b.has_meta("p"): continue
		var p: StringName = b.get_meta("p"); b.on = p == Game.active_position
		b.badge = w.filter(func(a): return a.controller == p).size()
	w = w.filter(func(a): return a != ac)
	next_btn.set_disabled_soft(w.is_empty()); next_btn.accent = UiKit.WARN; next_btn.set_meta("ac", w[0] if not w.is_empty() else null)
	next_btn.text = ("No calls" if next_btn.size.x < 150.0 else "No calls waiting") if w.is_empty() else w[0].callsign if next_btn.size.x < 150.0 else "%s, %s" % [w[0].callsign, String(w[0].request).to_lower().replace("_", " ")]
	next_btn.tooltip_text = "" if w.is_empty() else "Select the aircraft that has waited longest"

# ------------------------------------------------------------------ frame
func _process(_d: float) -> void:
	if ac == null or not panel.visible or not is_visible_in_tree(): return
	head.queue_redraw()
	var rep: bool = brain.wants_repeat(); var can: bool = rep or brain.can_correct()
	if can != _fix_was: _fix_was = can; foot.queue_redraw()
	fix_btn.visible = can; fix_btn.text = "Repeat" if rep else "Correct"
	if brain.busy() or brain.reply().get("wait", false): foot.queue_redraw()

# ------------------------------------------------------------------ drawing
func _draw_panel() -> void:
	panel.draw_style_box(_shadow(), Rect2(0, 0, W, H))
	panel.draw_line(Vector2(PAD, HEAD_H), Vector2(W - PAD, HEAD_H), UiKit.LINE)

static var _sh: StyleBoxFlat
static func _shadow() -> StyleBoxFlat:
	if _sh == null:
		_sh = UiKit.sbox(Color(UiKit.BG, 0.955), 9, UiKit.LINE, 1).duplicate(); _sh.shadow_color = Color(0, 0, 0, 0.35); _sh.shadow_size = 14
	return _sh

func _draw_head() -> void:
	if ac == null: return
	var c := UiKit.ac_color(ac)
	head.draw_rect(Rect2(0, 14, 3, HEAD_H - 28), c)
	UiKit.text(head, Vector2(PAD, 36), ac.callsign, 28, UiKit.TEXT, true)
	var x := PAD + UiKit.width(ac.callsign, 28, true) + 12.0
	var who := String(ac.controller) if ac.controller != &"" else "none"; var mine: bool = brain.pos != &""
	var pw := UiKit.width(who, 14, true) + 18.0; UiKit.box(head, Rect2(x, 14, pw, 24), Color("123243") if mine else UiKit.RAISED, 4, UiKit.ACCENT if mine else UiKit.LINE, 1); UiKit.label(head, Rect2(x, 14, pw, 24), who, 14, UiKit.TEXT if mine else UiKit.DIM, UiKit.CENTER, true)
	var p := ac.perf()
	UiKit.label(head, Rect2(PAD, 43, IW, 18), "%s, %s, %s" % [ac.spoken_callsign, p.name, UiKit.wake_name(p.wake).to_lower()], 14, UiKit.DIM)
	var cells := _facts(); var w := IW / cells.size()
	for i in cells.size():
		var r := Rect2(PAD + i * w, 68, w, 40)
		if i > 0: head.draw_line(r.position + Vector2(-6, 4), r.position + Vector2(-6, 36), UiKit.LINE)
		UiKit.label(head, Rect2(r.position, Vector2(w - 8, 16)), cells[i][0], 12, UiKit.DIM)
		UiKit.label(head, Rect2(r.position + Vector2(0, 17), Vector2(w - 10, 22)), cells[i][1], 17, cells[i][2] if cells[i].size() > 2 else UiKit.TEXT)
	# request, or what it is doing
	var q := UiKit.request_text(ac); var ry := 114.0
	if ac.emergency != "":
		UiKit.box(head, Rect2(PAD, ry, IW, 28), Color("4a1a17"), 5, UiKit.ALERT, 1); UiKit.label(head, Rect2(PAD + 12, ry, IW - 20, 28), "Emergency: %s. %s" % [ac.emergency, q], 14, Color("ffd9d3"), UiKit.LEFT, true)
	elif q != "" and mine:
		var wait := Sim.time - ac.request_time; var hot := wait > 60.0
		UiKit.box(head, Rect2(PAD, ry, IW, 28), Color("33290f"), 5, Color(UiKit.WARN, 0.55 if not hot else 1.0), 1)
		var ts := UiKit.mmss(wait); UiKit.label(head, Rect2(PAD + 10, ry, IW - 66, 28), q, 14, Color("ffe2a8"), UiKit.LEFT, true); UiKit.label(head, Rect2(PAD, ry, IW - 10, 28), ts, 14, UiKit.WARN, UiKit.RIGHT)
	else:
		head.draw_circle(Vector2(PAD + 5, ry + 14), 4.0, c, true, -1.0, true); UiKit.label(head, Rect2(PAD + 18, ry, IW - 20, 28), _status(), 14, UiKit.TEXT)

func _facts() -> Array:
	var P := Aircraft.Phase
	if ac.is_airborne() or ac.phase == P.TAKEOFF_ROLL:
		var alt := Wd.Tape.fmt(maxf(0.0, snappedf(ac.alt(), 100.0))); var ar := absf(ac.vs) > 250.0
		return [["Altitude" + (", to " + Wd.Tape.fmt(ac.asg_alt) if ac.asg_alt > 0.0 else ""), alt + (" +" if ar and ac.vs > 0.0 else " -" if ar else "")],
			["Heading" + (", to " + Units.hdg3(ac.asg_heading) if ac.asg_heading >= 0.0 else ""), Units.hdg3(ac.heading)],
			["Speed" + (", to %d" % int(ac.asg_speed) if ac.asg_speed > 0.0 else ""), str(int(ac.ias))]]
	if ac.is_arrival: return [["Stand", ac.stand if ac.stand != "" else "-"], ["Landed", ac.assigned_runway if ac.assigned_runway != "" else "-"], ["From", ac.origin]]
	return [["Stand", ac.stand if ac.stand != "" else "-"], ["Runway", ac.assigned_runway if ac.assigned_runway != "" else "-"], ["Exit fix", ac.fix if ac.fix != "" else "-"], ["To", ac.destination]]

func _status() -> String:
	var s := ac.phase_name()
	if ac.direct_fix != "": s += ", direct " + ac.direct_fix
	if ac.on_ground: pass
	elif ac.established: s += ", established %s" % ac.approach_runway
	elif ac.approach_runway != "": s += ", cleared %s %s" % [ac.approach_kind, ac.approach_runway]
	if ac.cleared_land and not ac.on_ground: s += ", cleared to land"
	if ac.cleared_takeoff: s += ", cleared for takeoff"
	if ac.holding and ac.on_ground and not ac.phase == Aircraft.Phase.HOLD_SHORT: s += ", holding"
	if ac.give_way_to != "": s += ", giving way to " + ac.give_way_to
	if ac.phase in [Aircraft.Phase.TAXI_OUT, Aircraft.Phase.TAXI_IN] and ac.taxi_nodes.size() > 1:
		var n := SurfaceRoute.say_names(ac.taxi_nodes)
		if not n.is_empty(): s += " via " + " ".join(n)
	return s

func _draw_foot() -> void:
	if ac == null: return
	var r: Dictionary = brain.reply()
	# last exchange
	UiKit.box(foot, Rect2(PAD, 0, IW, READ_H), Color(UiKit.RAISED, 0.55), 5, UiKit.LINE, 1)
	var tw := IW - 20.0 - (84.0 if fix_btn.visible else 0.0)
	if r.get("wait", false):
		UiKit.label(foot, Rect2(PAD + 10, 0, IW - 40, READ_H), "Waiting for the reply", 14, UiKit.DIM); _wave(Vector2(W - PAD - 34, READ_H * 0.5), UiKit.DIM)
	elif str(r.get("text", "")) != "":
		var ls := UiKit.wrap(str(r.text), tw, 14)
		if ls.size() > 2: ls = UiKit.wrap(str(r.text), tw, 13)
		for i in mini(ls.size(), 3): UiKit.text(foot, Vector2(PAD + 10, (READ_H - mini(ls.size(), 3) * 16.0) * 0.5 + 13.0 + i * 16.0), ls[i], 14 if ls.size() < 3 else 13, UiKit.TEXT)
	else: UiKit.label(foot, Rect2(PAD + 10, 0, IW - 20, READ_H), "The pilot's reply appears here", 14, UiKit.FAINT)
	# preview
	var y := PREV_Y - READ_Y
	if brain.stack.is_empty(): UiKit.label(foot, Rect2(PAD, CHIP_Y - READ_Y, IW, 30), "Nothing to transmit yet" if brain.pos != &"" else "", 14, UiKit.FAINT)
	else:
		var s: String = brain.preview(); var sz := 15; var ls := UiKit.wrap(s, IW, sz)
		if ls.size() > 4: sz = 13; ls = UiKit.wrap(s, IW, sz)
		var lh := sz + 5.0
		for i in mini(ls.size(), int(PREV_H / (lh - 0.4))): UiKit.text(foot, Vector2(PAD, y + sz + i * lh), ls[i], sz, UiKit.TEXT)
	# channel state
	var busy: bool = brain.busy()
	send.text = "Transmit" if not busy else "Transmit when clear"
	if busy: _wave(Vector2(PAD + 24, SEND_Y - READ_Y + 25), UiKit.WARN)
	foot.draw_line(Vector2(PAD, CHIP_Y - READ_Y - 5), Vector2(W - PAD, CHIP_Y - READ_Y - 5), Color(UiKit.LINE, 0.6))

func _wave(c: Vector2, col: Color) -> void:
	var t := Time.get_ticks_msec() * 0.006
	for i in 5: var h := 3.0 + 6.0 * absf(sin(t + i * 0.9)); foot.draw_line(c + Vector2(i * 5 - 10, -h), c + Vector2(i * 5 - 10, h), col, 2.0)
