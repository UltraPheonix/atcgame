extends PanelCommon
## Flight data desk of Clearance Delivery: the filed plan as a form, what a controller compares before speaking, the clearance being
## put together, and the readback next to what was said. Strips can carry mistakes; the panel lays the facts side by side and leaves
## it to the player to notice (trainee help also marks what looks wrong).

const LX := 14.0
const LW := 290.0
const MX := 318.0
const FW := 560.0
const RX := 892.0
const RW := 374.0
const TOP := 68.0
const PICK_Y := 508.0
const HEARD := [["dest", "Cleared to"], ["sid", "Departure"], ["alt", "First altitude"], ["cruise", "Cruise"], ["freq", "Departure frequency"], ["squawk", "Code"]]
const FL_NOTE := ["even", "odd"]

var ac: Aircraft = null
var work := {}                   ## aircraft id -> {draft, stage: draft|sent|heard|done|handed, cmd, heard, text, t, note, checks}
var queue: PanelCommon.Scroller
var _list: Control
var _rows: Array = []            ## [[aircraft or heading text, y, h], ...]
var _pick: Control               ## pickers, shown while the clearance is being put together
var _sid: UiKit.Seg; var _alt: UiKit.Seg; var _fl: UiKit.Seg
var _code_old: UiKit.Btn; var _code_new: UiKit.Btn
var _read: UiKit.Btn; var _wait_btn: UiKit.Btn; var _accept: UiKit.Btn; var _correct: UiKit.Btn; var _hand: UiKit.Btn
var _hot := -1
var _words := ""

func build() -> void:
	queue = PanelCommon.Scroller.new(); queue.position = Vector2(LX, TOP + 40); queue.size = Vector2(LW, size.y - TOP - 54); add_child(queue)
	_list = Control.new(); _list.size = queue.size; _list.mouse_filter = Control.MOUSE_FILTER_PASS; _list.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_list.draw.connect(_draw_queue); _list.gui_input.connect(_queue_input); _list.mouse_exited.connect(func(): _hot = -1; _list.queue_redraw()); queue.content.add_child(_list)
	_pick = Control.new(); _pick.position = Vector2(MX, PICK_Y); _pick.size = Vector2(size.x - MX - 14, 200); _pick.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_pick)
	_sid = _seg(Vector2(14, 34), 450, Airport.DEP_FIXES.keys().map(func(k): return {"value": Airport.DEP_FIXES[k].sid, "label": Airport.DEP_FIXES[k].sid, "note": {"SALTY": "north", "EMBER": "east", "DUNES": "south", "WESTN": "west"}.get(k, "")}), "sid")
	_alt = _seg(Vector2(484, 34), 450, [3000, 4000, 5000, 6000, 7000].map(func(a): return {"value": a, "label": PanelCommon.thousands(a), "note": "standard" if a == 5000 else " "}), "alt")
	_fl = _seg(Vector2(14, 132), 450, [], "cruise")
	_code_old = UiKit.Btn.new("", UiKit.Btn.NORMAL, 22, Vector2(218, 56)); _code_old.position = Vector2(484, 132); _code_old.pressed.connect(func(): _set_value("squawk", _code_old.get_meta("v", ""))); _pick.add_child(_code_old)
	_code_new = UiKit.Btn.new("New code", UiKit.Btn.NORMAL, 22, Vector2(218, 56)); _code_new.position = Vector2(714, 132); _code_new.note = "ask the computer"; _code_new.pressed.connect(_new_code); _pick.add_child(_code_new)
	var by := size.y - 82.0
	_wait_btn = _button("Stand by", UiKit.Btn.NORMAL, Vector2(MX + 14, by), 170, func(): Radio.transmit(&"DEL", ac, [{"t": "STANDBY"}]))
	_read = _button("Read clearance", UiKit.Btn.PRIMARY, Vector2(size.x - 14 - 14 - 300, by), 300, read)
	_correct = _button("Correct it", UiKit.Btn.DANGER, Vector2(size.x - 28 - 300 - 220, by), 204, correct)
	_accept = _button("Readback correct", UiKit.Btn.PRIMARY, Vector2(size.x - 28 - 300, by), 300, accept)
	_hand = _button("Hand to Ground", UiKit.Btn.PRIMARY, Vector2(size.x - 28 - 300, by), 300, hand_over)
	Bus.selection_changed.connect(func(_a): tick(0.0)); Bus.radio_message.connect(_on_radio); Bus.aircraft_removed.connect(func(a): work.erase(a.id); if ac == a: ac = null)
	Bus.staffing_changed.connect(func(): tick(0.0)); Bus.settings_changed.connect(func(): tick(0.0))

func fresh() -> void:
	work.clear(); ac = null

func _seg(p: Vector2, w: float, options: Array, key: String) -> UiKit.Seg:
	var s := UiKit.Seg.new(options, null, 22, 56.0); s.position = p; s.picked.connect(func(v): _set_value(key, v)); _pick.add_child(s); PanelCommon.even(s, w, 56.0)
	return s

func _button(t: String, kind: int, p: Vector2, w: float, f: Callable) -> UiKit.Btn:
	var b := UiKit.Btn.new(t, kind, 24, Vector2(w, 56)); b.position = p; b.size = Vector2(w, 56); b.pressed.connect(f); add_child(b)
	return b

# ------------------------------------------------------------------ the flight on the desk
func mine() -> bool: return Game.is_player(&"DEL")

static func handles(a: Aircraft) -> bool:
	return a != null and not a.is_arrival and a.phase == Aircraft.Phase.PARKED and a.controller in [&"DEL", &""]

func waiting() -> Array:
	var l := Sim.aircraft.filter(func(a): return handles(a) and a.request != &"")
	l.sort_custom(func(a, b): return a.request_time < b.request_time)
	return l

func _choose() -> void:
	if handles(Game.selected) and Sim.aircraft.has(Game.selected): _show(Game.selected); return
	if ac != null and Sim.aircraft.has(ac) and handles(ac): return
	var w := waiting()
	if w.is_empty(): w = Sim.aircraft.filter(func(a): return handles(a) and not a.has_clearance)
	_show(w[0] if not w.is_empty() else null)

func _show(a: Aircraft) -> void:
	if a == ac: return
	ac = a
	if ac == null: return
	var o := []
	for k in range(-2, 3):
		var v: int = ac.cruise_fl + k * 10
		if v >= 30 and v <= 430: o.append({"value": v, "label": level_text(v), "note": FL_NOTE[(v / 10) % 2]})
	_fl.set_options(o, null, 56.0); PanelCommon.even(_fl, 450.0, 56.0)

func job() -> Dictionary:
	if ac == null: return {}
	if not work.has(ac.id):
		var filled := PanelCommon.help() == "trainee"
		work[ac.id] = {"stage": "draft", "draft": filed(ac) if filled else {}, "cmd": {}, "heard": {}, "text": "", "t": 0.0, "note": "", "checks": {}, "filed": filed(ac)}
	var w: Dictionary = work[ac.id]
	if ac.has_clearance and w.stage in ["draft", "sent"] and w.cmd.is_empty(): w.stage = "done"; w.cmd = {"dest": ac.destination, "sid": ac.sid, "alt": ac.initial_alt, "cruise": ac.cruise_fl, "squawk": ac.squawk, "freq": Airport.FREQ[&"APP"]}; w.heard = w.cmd
	return w

static func filed(a: Aircraft) -> Dictionary:
	return {"sid": a.sid if a.sid != "" else str(Airport.DEP_FIXES.get(a.fix, {}).get("sid", "")), "alt": 5000, "cruise": a.cruise_fl, "squawk": a.squawk}

static func level_text(fl: int) -> String:
	return "FL%03d" % fl if fl >= 180 else PanelCommon.thousands(fl * 100)

func _set_value(k: String, v: Variant) -> void:
	var w := job()
	if w.is_empty() or w.stage != "draft": return
	w.draft[k] = v; w.note = ""
	var c := UiKit.composer() # already being written on the command screen: keep both the same
	if c != null and c.has_method("pending_cmd") and Game.selected == ac and not c.pending_cmd("CLEARANCE").is_empty(): c.propose(command())
	tick(0.0)

## A code nobody else uses. A filed code that is free stays: the computer never swaps one without a reason.
func _new_code() -> void:
	var w := job()
	if w.is_empty(): return
	var planned := str(ac.tags.get("plan", {}).get("squawk", ""))
	if same_code(ac).is_empty() and (planned == "" or planned == ac.squawk): _set_value("squawk", ac.squawk); w.note = "%s is free. The computer keeps it" % ac.squawk; return
	if planned != "" and planned != ac.squawk: _code_new.set_meta("v", planned); _set_value("squawk", planned); return
	var used := {}
	for a in Sim.aircraft: used[a.squawk] = true
	var c := "";
	for i in 200:
		c = "%d%d%d%d" % [randi_range(1, 6), randi_range(0, 7), randi_range(0, 7), randi_range(1, 7)]
		if not used.has(c): break
	_code_new.set_meta("v", c); _set_value("squawk", c)

static func same_code(a: Aircraft) -> Array:
	return Sim.aircraft.filter(func(o): return o != a and o.squawk == a.squawk and a.squawk != "" and o.phase != Aircraft.Phase.ARRIVED)

func command() -> Dictionary:
	var c := {"t": "CLEARANCE", "dest": ac.destination, "after": 10, "freq": Airport.FREQ[&"APP"]}
	c.merge(job().draft, true)
	return c

func missing() -> Array:
	var d: Dictionary = job().get("draft", {}); var out := []
	for k in [["sid", "a departure"], ["alt", "a first altitude"], ["cruise", "a cruise level"], ["squawk", "a code"]]:
		if not d.has(k[0]) or str(d[k[0]]) == "": out.append(k[1])
	return out

# ------------------------------------------------------------------ talking
func read() -> void:
	if ac == null or not mine() or not missing().is_empty(): return
	var w := job(); w.cmd = command(); w.stage = "sent"; w.t = Sim.time; w.heard = {}; w.text = ""; w.note = ""
	Radio.transmit(&"DEL", ac, [w.cmd])
	tick(0.0)

func _on_radio(m: Dictionary) -> void:
	if m.get("pos", &"") != &"DEL": return
	var id: int = m.get("ac_id", -1); var a: Aircraft = null
	for x in Sim.aircraft: if x.id == id: a = x
	if a == null: return
	if m.from == "ATC":
		if m.get("kind", "") != "CLEARANCE" and m.get("kind", "") != "NEGATIVE": return
		if not m.get("player", false): return
		var last = Radio.get("_last_cmds") # sent from the command screen: follow it here too
		if last is Dictionary and last.has(id) and (not work.has(id) or work[id].stage == "draft"):
			for c in last[id].cmds:
				if c.t == "CLEARANCE":
					var keep := ac; ac = a; var w := job(); ac = keep
					w.cmd = c.duplicate(); w.stage = "sent"; w.t = Sim.time
		return
	if not work.has(id): return
	var w: Dictionary = work[id]
	if w.stage != "sent" or not m.get("kind", "") in ["READBACK", "SAY_AGAIN", "UNABLE"]: return
	if m.kind != "READBACK": w.stage = "draft"; w.note = "The pilot did not get that. Read it once more" if m.kind == "SAY_AGAIN" else "The pilot cannot take that clearance"; return
	w.stage = "heard"; w.text = m.text; w.t = Sim.time; w.dur = float(m.get("dur", 4.0))
	w.heard = w.cmd.duplicate(); var e: Dictionary = Radio.pending_error(a) if Radio.has_method("pending_error") else {}
	if e.has("key"): w.heard[e.key] = e.wrong

func accept() -> void:
	var w := job()
	if w.get("stage", "") != "heard": return
	w.stage = "done"; w.note = ""; Bus.ui_sound.emit("confirm"); tick(0.0)

func correct() -> void:
	var w := job()
	if w.get("stage", "") != "heard": return
	if Radio.has_method("correct") and Radio.correct(ac): w.stage = "sent"; w.t = Sim.time; w.heard = {}; w.text = ""; w.note = "Correcting"
	elif wrong_keys(w).is_empty(): w.note = "They had it right. Nothing to correct"; Bus.ui_sound.emit("error")
	else: w.stage = "sent"; w.t = Sim.time; w.heard = {}; Radio.transmit(&"DEL", ac, [w.cmd]); w.note = "Reading it again"
	tick(0.0)

static func wrong_keys(w: Dictionary) -> Array:
	return HEARD.map(func(h): return h[0]).filter(func(k): return w.cmd.has(k) and w.heard.has(k) and str(w.cmd[k]) != str(w.heard[k]))

func hand_over() -> void:
	if ac == null or not ac.has_clearance: return
	job().stage = "handed"
	Radio.transmit(&"DEL", ac, [{"t": "CONTACT", "pos": &"GND", "freq": Airport.FREQ[&"GND"]}])
	var w := waiting().filter(func(a): return a != ac)
	if not w.is_empty(): PanelCommon.pick(w[0])
	tick(0.0)

# ------------------------------------------------------------------ every tenth of a second
func tick(_d: float) -> void:
	_choose(); _rebuild_rows()
	var w := job(); var st: String = w.get("stage", ""); var me := mine() and ac != null
	_pick.visible = st == "draft" and ac != null
	_read.visible = st in ["draft", "sent"] and ac != null; _wait_btn.visible = _read.visible and st == "draft"; _accept.visible = st == "heard"; _correct.visible = st == "heard"; _hand.visible = st in ["done", "handed"]
	if ac != null:
		var miss := missing()
		_read.set_disabled_soft(not me or st != "draft" or not miss.is_empty()); _read.text = "Reading" if st == "sent" else "Read clearance"
		_wait_btn.set_disabled_soft(not me or ac.request == &""); _accept.set_disabled_soft(not me or _progress(w) < 1.0); _correct.set_disabled_soft(not me or _progress(w) < 0.4)
		_hand.set_disabled_soft(not me or st != "done" or not ac.has_clearance)
		if st == "draft":
			_sid.value = w.draft.get("sid"); _alt.value = w.draft.get("alt"); _fl.value = w.draft.get("cruise")
			var sq := str(w.draft.get("squawk", "")); var old: String = w.filed.squawk
			_code_old.text = old; _code_old.note = "filed"; _code_old.set_meta("v", old); _code_old.on = sq == old and old != ""
			var nw := str(_code_new.get_meta("v", "")); var is_new := sq != "" and sq != old
			_code_new.on = is_new; _code_new.text = sq if is_new else "New code"; _code_new.note = "new code" if is_new else "ask the computer"
			if nw != "" and not is_new: _code_new.remove_meta("v")
			_words = PanelCommon.full_freqs(Radio.preview(&"DEL", ac, [command()])) if miss.is_empty() else "Still to choose: " + ", ".join(miss)
			for b in _pick.find_children("*", "BaseButton", true, false): b.set_disabled_soft(not me)
	queue_redraw(); _list.queue_redraw()

func _progress(w: Dictionary) -> float:
	return clampf((Sim.time - float(w.get("t", 0.0))) / maxf(float(w.get("dur", 4.0)), 0.1), 0.0, 1.0)

# ------------------------------------------------------------------ queue on the left
func _rebuild_rows() -> void:
	_rows.clear(); var y := 0.0; var calling := waiting()
	for a in calling: _rows.append([a, y, 72.0]); y += 78.0
	if calling.is_empty(): _rows.append(["Nobody is calling", y, 34.0]); y += 40.0
	var ready := Sim.aircraft.filter(func(a): return handles(a) and a.has_clearance and a.request == &"")
	if not ready.is_empty():
		_rows.append(["Cleared, still here", y + 6, 30.0]); y += 42.0
		for a in ready: _rows.append([a, y, 72.0]); y += 78.0
	var later := Sim.aircraft.filter(func(a): return handles(a) and not a.has_clearance and a.request == &"")
	later.sort_custom(func(a, b): return a.sched_time < b.sched_time)
	if not later.is_empty():
		_rows.append(["Later", y + 6, 30.0]); y += 42.0
		for a in later: _rows.append([a, y, 72.0]); y += 78.0
	queue.content.size = Vector2(LW, maxf(y, queue.size.y)); _list.size = queue.content.size; queue.content_h = y

func _row_at(p: Vector2) -> int:
	for i in _rows.size():
		if _rows[i][0] is Aircraft and p.y >= _rows[i][1] and p.y < _rows[i][1] + _rows[i][2]: return i
	return -1

func _queue_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := _row_at(e.position)
		if h != _hot: _hot = h; _list.queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _row_at(e.position) >= 0:
		_list.accept_event(); Bus.ui_sound.emit("strip"); PanelCommon.pick(_rows[_row_at(e.position)][0]); tick(0.0)

func _draw_queue() -> void:
	for i in _rows.size():
		var q: Array = _rows[i]; var r := Rect2(0, q[1], LW - 12, q[2])
		if not q[0] is Aircraft: UiKit.label(_list, r.grow_individual(-6, 0, 0, 0), q[0], 21, UiKit.DIM); continue
		var a: Aircraft = q[0]; var on := a == ac
		UiKit.box(_list, r, Color("1c3c4d") if on else (Color("14242f") if i == _hot else Color("101f2e")), 4, UiKit.ACCENT if on else UiKit.LINE, 2 if on else 1)
		_list.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(6, r.size.y - 4)), UiKit.DEP)
		UiKit.label(_list, Rect2(18, q[1] + 5, 160, 34), a.callsign, 25, UiKit.TEXT, UiKit.LEFT, true)
		UiKit.label(_list, Rect2(18, q[1] + 38, 170, 28), "%s  %s" % [a.destination, a.type], 21, UiKit.DIM.lightened(0.1), UiKit.LEFT, false, true)
		if a.request != &"":
			var t := PanelCommon.waited(a); UiKit.label(_list, Rect2(r.end.x - 90, q[1] + 5, 78, 34), UiKit.mmss(t), 24, PanelCommon.wait_color(t), UiKit.RIGHT)
			PanelCommon.meter(_list, Rect2(r.end.x - 74, q[1] + 47, 62, 10), t / 120.0, PanelCommon.wait_color(t))
		else: UiKit.label(_list, Rect2(r.end.x - 90, q[1] + 5, 78, 34), PanelCommon.clock_at(a.sched_time), 22, UiKit.DIM, UiKit.RIGHT)

# ------------------------------------------------------------------ the page
func paint() -> void:
	title_bar("Flight data", "Clearance Delivery %s" % Airport.FREQ[&"DEL"] if mine() else "Delivery is worked by the AI controller", UiKit.DIM)
	UiKit.label(self, Rect2(LX, TOP, LW, 32), "Calling", 22, UiKit.TEXT, UiKit.LEFT, true)
	var n := waiting().size(); UiKit.label(self, Rect2(LX + 92, TOP, 60, 32), str(n) if n > 0 else "", 22, UiKit.WARN if n > 2 else UiKit.DIM, UiKit.LEFT, false, true)
	if ac == null:
		card(Rect2(MX, TOP, size.x - MX - 14, size.y - TOP - 14))
		UiKit.label(self, Rect2(MX, 400, size.x - MX - 14, 40), "No departures on this desk", 28, UiKit.DIM, UiKit.CENTER); UiKit.label(self, Rect2(MX, 442, size.x - MX - 14, 34), "The next flight plan appears here as soon as it is filed", 22, UiKit.FAINT, UiKit.CENTER)
		return
	var w := job()
	_form(Rect2(MX, TOP, FW, 262), w); _checks(Rect2(MX, TOP + 270, FW, 162), w); _rose(Rect2(RX, TOP, RW, 432))
	if w.stage == "draft": _pickers(w)
	else: _readback(w)

func _field(x: float, y: float, w: float, name: String, v: String, fs := 24, col := UiKit.TEXT, bold := false, mono := false) -> void:
	UiKit.label(self, Rect2(x, y - 1, w, 26), name, 22, UiKit.DIM); UiKit.label(self, Rect2(x, y + 24, w, 32), v, fs, col, UiKit.LEFT, bold, mono)

func _form(r: Rect2, w: Dictionary) -> void:
	UiKit.box(self, r, CARD, 6, UiKit.LINE, 1); var x := r.position.x + 16; var y := r.position.y + 8; var d: Dictionary = w.filed
	draw_rect(Rect2(r.position + Vector2(1, 6), Vector2(5, r.size.y - 12)), UiKit.DEP)
	for i in range(1, 4): draw_line(Vector2(x, y + i * 63 - 3), Vector2(r.end.x - 16, y + i * 63 - 3), UiKit.LINE, 1.0)
	_field(x, y, 170, "Flight", ac.callsign, 28, UiKit.TEXT, true)
	_field(x + 180, y, 200, "Aircraft", "%s, %s" % [ac.type, UiKit.wake_name(ac.wake()).to_lower()], 24, UiKit.WARN if ac.wake() in ["H", "J"] else UiKit.TEXT)
	_field(x + 390, y, 62, "Stand", ac.stand); _field(x + 460, y, 76, "People", str(ac.pax) if ac.pax > 0 else "cargo" if ac.airline != "" else "-", 24)
	y += 63.0
	var nm := _nm(); _field(x, y, 380, "To", "%s  %s" % [ac.destination, PanelCommon.city(ac.destination, ac.dest_name)], 24); _field(x + 390, y, 146, "Distance", "%s nm" % PanelCommon.thousands(nm) if nm > 0 else "-", 24)
	y += 63.0
	_field(x, y, 380, "Filed route", ac.route if ac.route != "" else ac.fix, 23, UiKit.TEXT, false, true); _field(x + 390, y, 146, "Off stand", PanelCommon.clock_at(ac.sched_time) if ac.sched_time > 0.0 else "-", 24)
	y += 63.0
	# what was filed; once another clearance is given the old value is struck out and the new one stands beside it, as on a paper strip
	var said: Dictionary = w.cmd if w.stage != "draft" else {}; var at := x; var i := 0; var stop := [x + 180, x + 300, x + 390]
	for q in [["sid", "Filed departure" if said.is_empty() else "Departure", d.sid], ["cruise", "Level", level_text(d.cruise)], ["squawk", "Code", d.squawk if d.squawk != "" else "none"]]:
		var now: String = q[2] if not said.has(q[0]) else level_text(int(said.cruise)) if q[0] == "cruise" else str(said[q[0]]); var dx := 0.0
		if now != q[2]:
			dx = UiKit.width(q[2], 17, true) + 8.0; UiKit.label(self, Rect2(at, y + 25, dx, 32), q[2], 17, UiKit.DIM, UiKit.LEFT, true); draw_line(Vector2(at - 1, y + 41), Vector2(at + dx - 7, y + 41), UiKit.DIM, 2.0)
		_field(at, y, 170, q[1], "", 24); UiKit.label(self, Rect2(at + dx, y + 24, 120, 32), now, 24, UiKit.TEXT, UiKit.LEFT, true, q[0] == "squawk"); at = maxf(stop[i], at + dx + UiKit.width(now, 24, true, q[0] == "squawk") + 12.0); i += 1
	_field(at, y, 146, "Runway", ac.assigned_runway if ac.assigned_runway != "" else str(Sim.rwy_config.dep[0]) if not Sim.rwy_config.dep.is_empty() else "-", 24, UiKit.TEXT, true)

func _nm() -> int:
	if ac.tags.has("dist"): return roundi(ac.tags.dist)
	return roundi(_airport().get("dist", 0.0))

func _airport() -> Dictionary:
	return load("res://sim/flight_plans.gd").airports().get(ac.destination, {}) if ResourceLoader.exists("res://sim/flight_plans.gd") else {}

func course() -> float:
	if ac.tags.has("course"): return float(ac.tags.course)
	var a := _airport()
	if a.has("bearing"): return a.bearing
	return Units.bearing(Vector3.ZERO, Airport.fix_pos(ac.fix)) if Airport.FIXES.has(ac.fix) else 90.0

## Facts to compare: {key, text, good}. `good` is only shown at trainee level.
func facts() -> Array:
	var w := job(); var d: Dictionary = w.draft if w.stage == "draft" else w.cmd
	var sid := str(d.get("sid", w.filed.sid)); var cr := int(d.get("cruise", w.filed.cruise)); var code := str(d.get("squawk", w.filed.squawk)); var c := course(); var east := fposmod(c, 360.0) < 180.0
	var fix := ""
	for k in Airport.DEP_FIXES: if Airport.DEP_FIXES[k].sid == sid: fix = k
	var used := Sim.aircraft.filter(func(o): return o != ac and o.squawk == code and code != "" and o.phase != PH.ARRIVED)
	return [
		{"key": "sid", "text": "Route leaves over %s, %s goes to %s" % [ac.fix, sid, fix if fix != "" else "?"], "good": fix == ac.fix},
		{"key": "cruise", "text": "Course %s, so %s levels. %s is %s" % [Units.hdg3(c), "odd" if east else "even", level_text(cr), FL_NOTE[(cr / 10) % 2]], "good": ((cr / 10) % 2 == 1) == east},
		{"key": "squawk", "text": "Code %s is %s" % [code, "not used by anyone else" if used.is_empty() else "also on " + used[0].callsign], "good": used.is_empty()},
		{"key": "atis", "text": "Information %s is %s" % [Sim.atis.get("letter", "A"), "out of date" if Sim.atis.get("stale", false) else "current"], "good": not Sim.atis.get("stale", false)}]

func _checks(r: Rect2, w: Dictionary) -> void:
	UiKit.box(self, r, CARD, 6, UiKit.LINE, 1); var y := r.position.y + 5; var show := PanelCommon.help() == "trainee"
	for f in facts():
		var c := Vector2(r.position.x + 30, y + 19); var ticked: bool = f.good if show else w.checks.get(f.key, false)
		var bad: bool = show and not f.good
		var q := Rect2(c - Vector2(13, 13), Vector2(26, 26)); UiKit.box(self, q, Color(UiKit.WARN, 0.2) if bad else WELL, 4, UiKit.WARN if bad else (UiKit.GOOD if ticked else UiKit.LINE2), 2)
		if bad: UiKit.label(self, q, "!", 22, UiKit.WARN, UiKit.CENTER, true)
		elif ticked: UiKit.tick(self, c, 7.0, UiKit.GOOD, 3.0)
		UiKit.label(self, Rect2(r.position.x + 58, y, r.size.x - 72, 38), f.text, 21, UiKit.WARN if bad else UiKit.TEXT); y += 38.0

func _gui_input(e: InputEvent) -> void: # without help the boxes are the player's own ticks
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or ac == null or PanelCommon.help() == "trainee": return
	var r := Rect2(MX, TOP + 275, FW, 152)
	if r.has_point(e.position):
		var k: String = facts()[clampi(int((e.position.y - r.position.y) / 38.0), 0, 3)].key; var c: Dictionary = job().checks; c[k] = not c.get(k, false); Bus.ui_sound.emit("click"); queue_redraw(); accept_event()

## Compass picture: exit fixes where they lie, the direction to the destination, and which half flies odd levels.
func _rose(r: Rect2) -> void:
	UiKit.box(self, r, CARD, 6, UiKit.LINE, 1)
	var c := r.position + Vector2(r.size.x * 0.5, 196); var rad := 128.0; var crs := course(); var up := Vector2(0, -1)
	draw_circle(c, rad, Color("081722"), true, -1.0, true)
	draw_colored_polygon(_half(c, rad, 0.0), Color(UiKit.ACCENT, 0.07))
	draw_line(c + Vector2(0, -rad), c + Vector2(0, rad), Color(UiKit.ACCENT, 0.25), 1.0)
	for k in [0.5, 1.0]: draw_arc(c, rad * k, 0, TAU, 72, UiKit.LINE2 if k == 1.0 else UiKit.LINE, 2.0 if k == 1.0 else 1.0, true)
	for a in range(0, 360, 30):
		var v := up.rotated(deg_to_rad(a)); draw_line(c + v * rad, c + v * (rad - (12 if a % 90 == 0 else 7)), UiKit.LINE2, 2.0, true)
	for q in [["N", 0], ["E", 90], ["S", 180], ["W", 270]]:
		var v := up.rotated(deg_to_rad(q[1])); UiKit.label(self, Rect2(c + v * (rad + 17) - Vector2(14, 14), Vector2(28, 28)), q[0], 22, UiKit.TEXT, UiKit.CENTER, true)
	UiKit.label(self, Rect2(r.position.x + 14, r.position.y + 6, 140, 28), "Even levels", 22, UiKit.DIM); UiKit.label(self, Rect2(r.end.x - 154, r.position.y + 6, 140, 28), "Odd levels", 22, UiKit.ACCENT.lerp(UiKit.DIM, 0.4), UiKit.RIGHT)
	var fv := Vector2.ZERO
	if Airport.FIXES.has(ac.fix): var p: Vector2 = Airport.FIXES[ac.fix]; fv = Vector2(p.x, -p.y).normalized() * rad * 0.62
	var tip := c + up.rotated(deg_to_rad(crs)) * (rad - 4)
	draw_line(c, c + fv, Color(UiKit.DEP, 0.8), 3.0, true); PanelCommon.arrow(self, c + fv, tip, UiKit.DEP, 3.0, 13.0)
	for k in Airport.DEP_FIXES: # fixes at their true bearing, on the inner ring; the name on a side where the drawn way does not cross it
		var p: Vector2 = Airport.FIXES[k]; var v := Vector2(p.x, -p.y).normalized(); var at := c + v * rad * 0.62; var on: bool = k == ac.fix
		UiKit.tri(self, at, 8.0, 0.0, UiKit.DEP if on else UiKit.LINE2)
		var lw := UiKit.width(k, 21, on) + 4.0; var below := Rect2(at + Vector2(-lw * 0.5, 9), Vector2(lw, 26)); var above := Rect2(at + Vector2(-lw * 0.5, -37), Vector2(lw, 26)); var lab := below if absf(v.x) < 0.5 else above
		for q: Rect2 in [lab, above, below, Rect2(at + Vector2(14, -13), Vector2(lw, 26)), Rect2(at + Vector2(-14 - lw, -13), Vector2(lw, 26))]:
			if not range(0, 21).any(func(i): return q.grow(2).has_point(c.lerp(c + fv, i / 20.0)) or q.grow(2).has_point((c + fv).lerp(tip, i / 20.0))): lab = q; break
		UiKit.label(self, lab, k, 21, UiKit.DEP if on else UiKit.FAINT, UiKit.CENTER, on)
	draw_circle(c, 5.0, UiKit.TEXT, true, -1.0, true)
	var y := r.end.y - 78
	UiKit.label(self, Rect2(r.position.x + 14, y, r.size.x - 28, 34), PanelCommon.city(ac.destination, ac.dest_name), 26, UiKit.TEXT, UiKit.CENTER, true)
	UiKit.label(self, Rect2(r.position.x + 14, y + 34, r.size.x - 28, 30), "Course %s, %s nm" % [Units.hdg3(crs), PanelCommon.thousands(_nm())] if _nm() > 0 else "Course " + Units.hdg3(crs), 22, UiKit.DIM, UiKit.CENTER)

func _half(c: Vector2, rad: float, from: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 25: pts.append(c + Vector2(0, -1).rotated(deg_to_rad(from + i * 7.5)) * rad)
	return pts

func _pickers(w: Dictionary) -> void:
	var r := Rect2(MX, PICK_Y, size.x - MX - 14, 200); UiKit.box(self, r, CARD, 6, UiKit.LINE, 1)
	for q in [["Departure", 14, 4], ["First altitude", 484, 4], ["Cruise", 14, 102], ["Code", 484, 102]]: UiKit.label(self, Rect2(r.position + Vector2(q[1], q[2]), Vector2(300, 30)), q[0], 22, UiKit.DIM)
	var b := Rect2(MX, PICK_Y + 208, size.x - MX - 14, 170); UiKit.box(self, b, CARD, 6, UiKit.LINE, 1)
	var note: String = w.note; var ready := missing().is_empty()
	para(b.position + Vector2(16, 8), b.size.x - 32, "\"%s\"" % _words if ready and _words != "" else _words, 22, UiKit.TEXT if ready else UiKit.DIM, 1.3, 3)
	if note != "": UiKit.label(self, Rect2(b.position.x + 200, b.end.y - 66, 420, 56), note, 21, UiKit.WARN)
	elif ac.request == &"" and mine(): UiKit.label(self, Rect2(b.position.x + 200, b.end.y - 66, 420, 56), "They have not called yet", 21, UiKit.FAINT)

func _readback(w: Dictionary) -> void:
	var r := Rect2(MX, PICK_Y, size.x - MX - 14, size.y - PICK_Y - 14); UiKit.box(self, r, CARD, 6, UiKit.LINE, 1)
	var x := r.position.x + 16; var cols := [0.0, 230.0, 420.0]; var st: String = w.stage; var k := _progress(w) if st == "heard" else 1.0
	for q in [["Clearance", 0], ["You said", 1], ["Heard", 2]]: UiKit.label(self, Rect2(x + cols[q[1]], r.position.y + 6, 180, 30), q[0], 22, UiKit.DIM)
	var y := r.position.y + 38; var help_on := PanelCommon.help() == "trainee"
	for i in HEARD.size():
		var h: Array = HEARD[i]; var v: Variant = w.cmd.get(h[0])
		if i % 2 == 0: draw_rect(Rect2(r.position.x + 6, y, 590, 38), Color(1, 1, 1, 0.025))
		UiKit.label(self, Rect2(x, y, 220, 38), h[1], 22, UiKit.TEXT); UiKit.label(self, Rect2(x + cols[1], y, 170, 38), _say(h[0], v), 24, UiKit.TEXT, UiKit.LEFT, true)
		if not w.heard.is_empty() and k * (HEARD.size() + 0.5) > i + 0.5: # filled in as the pilot says it
			var o := _say(h[0], w.heard.get(h[0])); var diff: bool = o != _say(h[0], v)
			UiKit.label(self, Rect2(x + cols[2], y, 160, 38), o, 24, (UiKit.WARN if diff and help_on else UiKit.TEXT), UiKit.LEFT, true)
			if diff and help_on: UiKit.label(self, Rect2(x + cols[2] - 24, y, 20, 38), "!", 24, UiKit.WARN, UiKit.LEFT, true)
		elif st == "sent": UiKit.label(self, Rect2(x + cols[2], y, 160, 38), "...", 24, UiKit.FAINT)
		y += 38.0
	var q := Rect2(r.position.x + 612, r.position.y + 12, r.size.x - 628, 246); UiKit.box(self, q, WELL, 5, UiKit.LINE, 1)
	UiKit.label(self, Rect2(q.position + Vector2(12, 6), Vector2(q.size.x - 24, 28)), ac.callsign, 22, UiKit.DEP, UiKit.LEFT, true)
	var txt := PanelCommon.full_freqs(w.text)
	if st == "sent": txt = "Reading the clearance" if Radio.busy(&"DEL") and Radio.speaking(&"DEL").get("from", "") == "ATC" else "Waiting for the readback"
	elif txt == "": txt = "Cleared as shown"
	para(q.position + Vector2(12, 36), q.size.x - 24, txt.substr(0, int(txt.length() * k)) if st == "heard" else txt, 21, UiKit.TEXT if st != "sent" else UiKit.DIM, 1.28, 7)
	var msg := ""; var col := UiKit.DIM
	match st:
		"heard":
			msg = "Is every item right?" if k >= 1.0 else "Listen"
			if w.note != "": msg = w.note; col = UiKit.WARN
			var left := clampf(1.0 - (Sim.time - w.t - w.dur) / 8.0, 0.0, 1.0)
			if k >= 1.0 and left > 0.0: PanelCommon.meter(self, Rect2(x, r.end.y - 22, 380, 10), left, UiKit.ACCENT)
		"sent": msg = w.note
		"done": msg = ("Cleared. Now they ask for Ground, %s" if ac.request == &"HANDOFF" else "Cleared. Ground is on %s") % Airport.FREQ[&"GND"] if ac.has_clearance else "Taking it down"
		"handed": msg = "Sent to Ground"
	UiKit.label(self, Rect2(x, r.end.y - 62, 590 if st == "done" else 380, 36), msg, 22, col)

static func _say(k: String, v: Variant) -> String:
	if v == null: return "-"
	match k:
		"alt": return PanelCommon.thousands(int(v))
		"cruise": return level_text(int(v))
	return str(v)
