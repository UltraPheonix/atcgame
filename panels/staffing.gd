extends PanelCommon
## The position board: who works what, how busy it is, taking over and handing back with a short relief briefing, and the shift itself.

const ORDER: Array[StringName] = [&"DEL", &"GND", &"TWR", &"APP"]
const WHAT := {&"DEL": "Reads clearances, keeps the ATIS current", &"GND": "Pushback and taxi", &"TWR": "Both runways, takeoff and landing", &"APP": "Radar vectors to final"}
const HARD := {&"DEL": ["Easy", 1], &"GND": ["Medium", 2], &"TWR": ["Demanding", 3], &"APP": ["Hard", 4]}
const TOP := 68.0
const CW := 262.0
const CH := 372.0

var _take := {}
var _ask := &""                  ## position whose relief briefing is on screen
var _brief: PackedStringArray = []
var _yes: UiKit.Btn; var _no: UiKit.Btn; var _end: UiKit.Btn
var _ending := false
var _hist := {}                  ## pos -> recent workloads for the small trace
var _hist_t := -99.0

func build() -> void:
	var x := 14.0
	for p in ORDER:
		var b := UiKit.Btn.new("Take over", UiKit.Btn.PRIMARY, 24, Vector2(CW - 32, 54)); b.position = Vector2(x + 16, TOP + CH - 70); b.pressed.connect(ask.bind(p)); add_child(b); _take[p] = b; _hist[p] = []; x += CW + 8.0
	_no = UiKit.Btn.new("Not now", UiKit.Btn.NORMAL, 24, Vector2(190, 58)); _no.position = Vector2(size.x - 30 - 250 - 202, size.y - 30 - 58); _no.pressed.connect(_cancel); add_child(_no)
	_yes = UiKit.Btn.new("I have it", UiKit.Btn.PRIMARY, 24, Vector2(250, 58)); _yes.position = Vector2(size.x - 30 - 250, size.y - 30 - 58); _yes.pressed.connect(confirm); add_child(_yes)
	_end = UiKit.Btn.new("End shift", UiKit.Btn.NORMAL, 24, Vector2(230, 58)); _end.position = Vector2(size.x - 30 - 230, size.y - 30 - 58); _end.pressed.connect(func(): _ending = true; _ask = &""; tick(0.0)); add_child(_end)
	Bus.staffing_changed.connect(func(): tick(0.0))

func fresh() -> void:
	_cancel(); _hist_t = -99.0
	for p in ORDER: _hist[p] = []

func ask(p: StringName) -> void:
	_ask = p; _ending = false; _brief = PanelCommon.briefing(p); tick(0.0)

func _cancel() -> void:
	_ask = &""; _ending = false; tick(0.0)

func confirm() -> void:
	if _ending: _ending = false; Game.end_shift(); return
	if _ask == &"": return
	var mine := Game.is_player(_ask); var p := _ask; _ask = &""
	Game.set_staffing(p, "AI" if mine else "PLAYER")
	if not mine: Game.set_active_position(p)
	Bus.ui_sound.emit("confirm"); Bus.toast.emit("%s is now %s" % [UiKit.pos_name(p), "with the AI controller" if mine else "yours"], "info"); tick(0.0)

func tick(_d: float) -> void:
	if Sim.time - _hist_t > 10.0 or Sim.time < _hist_t:
		_hist_t = Sim.time
		for p in ORDER:
			_hist[p].append(PanelCommon.workload(p))
			if _hist[p].size() > 30: _hist[p].pop_front()
	for p in ORDER:
		var mine := Game.is_player(p); _take[p].text = "Hand back" if mine else "Take over"; _take[p].kind = UiKit.Btn.NORMAL if mine else UiKit.Btn.PRIMARY; _take[p].on = _ask == p; _take[p].badge = PanelCommon.callers(p).size() if mine else 0
	var open := _ask != &"" or _ending; _yes.visible = open; _no.visible = open; _end.visible = not open
	_yes.text = "End the shift" if _ending else ("Hand it over" if Game.is_player(_ask) else "I have it"); _yes.kind = UiKit.Btn.DANGER if _ending else UiKit.Btn.PRIMARY
	_end.set_disabled_soft(Game.state != Game.State.SHIFT)
	queue_redraw()

func mine_count() -> int: return ORDER.filter(func(p): return Game.is_player(p)).size()

func paint() -> void:
	title_bar("Positions", str(Sim.cfg.get("title", "")) if "cfg" in Sim and Sim.cfg is Dictionary else "")
	var x := 14.0
	for p in ORDER: _card(p, Rect2(x, TOP, CW, CH)); x += CW + 8.0
	var r := Rect2(14, TOP + CH + 12, size.x - 28, size.y - TOP - CH - 26); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.ACCENT if _ask != &"" else (UiKit.ALERT if _ending else UiKit.LINE), 1)
	if _ask != &"": _briefing(r)
	elif _ending:
		UiKit.label(self, Rect2(r.position + Vector2(20, 12), Vector2(700, 40)), "End the shift now?", 28, UiKit.TEXT, UiKit.LEFT, true)
		var air := Sim.aircraft.filter(func(a): return not a.on_ground).size(); para(r.position + Vector2(20, 60), 980, "The next crew takes over %d aircraft, %d of them in the air. Your report opens at once." % [Sim.aircraft.size(), air], 23, UiKit.DIM, 1.35, 3)
	else: _shift(r)

func _card(p: StringName, r: Rect2) -> void:
	var mine := Game.is_player(p); var v := PanelCommon.workload(p); var col := PanelCommon.load_color(v)
	UiKit.box(self, r, Color("112735") if mine else PanelCommon.CARD, 6, UiKit.ACCENT if mine else UiKit.LINE, 2 if mine else 1); var x := r.position.x + 16; var w := r.size.x - 32; var y := r.position.y + 10
	UiKit.label(self, Rect2(x, y, w, 36), {&"DEL": "Delivery"}.get(p, UiKit.pos_name(p)), 28, UiKit.TEXT, UiKit.LEFT, true); y += 38
	PanelCommon.lamp(self, Vector2(x + 8, y + 15), 7.0, UiKit.ACCENT if mine else UiKit.DIM, mine); UiKit.label(self, Rect2(x + 26, y, 120, 30), "You" if mine else "AI", 22, UiKit.ACCENT if mine else UiKit.DIM)
	UiKit.label(self, Rect2(x + 146, y, w - 146, 30), Airport.FREQ[p], 21, UiKit.DIM, UiKit.RIGHT); y += 36
	para(Vector2(x, y), w, WHAT[p], 20, UiKit.DIM.lightened(0.1), 1.25, 2); y += 58
	UiKit.label(self, Rect2(x, y, 130, 30), "Workload", 20, UiKit.DIM); UiKit.label(self, Rect2(x + 110, y, w - 110, 30), PanelCommon.load_word(v), 21, col if v >= 0.45 else UiKit.TEXT, UiKit.RIGHT); y += 32
	PanelCommon.load_bar(self, Rect2(x, y, w, 14), v); y += 22
	UiKit.label(self, Rect2(x, y, 106, 30), "Last 5 min", 20, UiKit.DIM); _trace(Rect2(x + 110, y, w - 110, 30), _hist[p]); y += 36
	var n := PanelCommon.handled(p).size(); var c := PanelCommon.callers(p).size()
	UiKit.label(self, Rect2(x, y, w, 30), "%d aircraft%s" % [n, ", %d waiting" % c if c > 0 else ""], 21, UiKit.TEXT if c == 0 else PanelCommon.wait_color(PanelCommon.waited(PanelCommon.callers(p)[0]))); y += 34
	UiKit.label(self, Rect2(x, y, 140, 28), HARD[p][0], 20, UiKit.DIM)
	for i in 4: UiKit.box(self, Rect2(x + w - 84 + i * 22, y + 7, 16, 14), UiKit.LINE2.lightened(0.35) if i < HARD[p][1] else PanelCommon.WELL, 3)

func _trace(r: Rect2, h: Array) -> void:
	draw_rect(r, Color(0, 0, 0, 0.22))
	if h.size() < 2: return
	var pts := PackedVector2Array()
	for i in h.size(): pts.append(Vector2(r.end.x - 2 - (h.size() - 1 - i) * (r.size.x - 4) / 29.0, r.end.y - 3 - h[i] * (r.size.y - 6)))
	draw_polyline(pts, UiKit.DIM, 2.0, true)

func _briefing(r: Rect2) -> void:
	var mine := Game.is_player(_ask); var nm := UiKit.pos_name(_ask)
	UiKit.label(self, Rect2(r.position + Vector2(20, 12), Vector2(r.size.x - 40, 40)), "Hand %s to the AI controller" % nm if mine else "Take over " + nm, 28, UiKit.TEXT, UiKit.LEFT, true)
	var y := r.position.y + 58
	for i in mini(_brief.size(), 5): PanelCommon.arrow(self, Vector2(r.position.x + 22, y + 15), Vector2(r.position.x + 32, y + 15), UiKit.DIM, 2.0, 7.0); UiKit.label(self, Rect2(r.position.x + 46, y, r.size.x - 66, 32), _brief[i], 22, UiKit.TEXT); y += 33
	var many := mine_count(); var tip := ""
	if not mine and many >= 2: tip = "You already work %d positions" % many
	elif mine and many == 1: tip = "You will only be watching after this"
	if tip != "": UiKit.label(self, Rect2(r.position.x + 20, r.end.y - 74, 560, 58), tip, 22, UiKit.WARN)

func _shift(r: Rect2) -> void:
	var s: Dictionary = Sim.score if Sim.score is Dictionary else {}; var mins := float(Sim.cfg.get("minutes", 0.0)) if "cfg" in Sim and Sim.cfg is Dictionary else 0.0; var left := mins * 60.0 - Sim.time
	UiKit.label(self, Rect2(r.position + Vector2(20, 12), Vector2(200, 28)), "Time", 21, UiKit.DIM); UiKit.label(self, Rect2(r.position + Vector2(20, 38), Vector2(230, 64)), UiKit.clock(), 58, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(r.position + Vector2(20, 108), Vector2(250, 30)), "%d min on shift" % int(Sim.time / 60.0), 21, UiKit.DIM)
	UiKit.label(self, Rect2(r.position + Vector2(20, 138), Vector2(250, 30)), (("%d min left" % ceili(left / 60.0) if left > 60.0 else "Last minute") if left > 0.0 else "Time is up") if mins > 0.0 else "No fixed end", 22, UiKit.WARN if mins > 0.0 and left < 300.0 else UiKit.TEXT)
	if mins > 0.0: PanelCommon.meter(self, Rect2(r.position + Vector2(20, 178), Vector2(230, 12)), clampf(Sim.time / (mins * 60.0), 0.0, 1.0), UiKit.ACCENT)
	var x := r.position.x + 300; draw_line(Vector2(x - 20, r.position.y + 18), Vector2(x - 20, r.end.y - 84), UiKit.LINE, 1.0)
	UiKit.label(self, Rect2(x, r.position.y + 12, 200, 28), "Score", 21, UiKit.DIM); UiKit.label(self, Rect2(x, r.position.y + 38, 220, 64), PanelCommon.thousands(int(s.get("points", 0))), 58, UiKit.ALERT if int(s.get("points", 0)) < 0 else UiKit.TEXT, UiKit.LEFT, true)
	var st := int(s.get("streak", 0)); UiKit.label(self, Rect2(x, r.position.y + 108, 250, 30), "%d good moves in a row" % st if st > 1 else "Good moves add up", 21, UiKit.GOOD if st > 1 else UiKit.DIM)
	var wait := Sim.aircraft.filter(func(a): return a.request != &"" and a.controller in ORDER); wait.sort_custom(func(a, b): return a.request_time < b.request_time)      # who has been kept waiting longest, on any desk
	UiKit.label(self, Rect2(x, r.position.y + 138, 250, 30), "Nobody is waiting" if wait.is_empty() else "Longest wait: %s" % UiKit.mmss(PanelCommon.waited(wait[0])), 21, UiKit.DIM if wait.is_empty() else UiKit.TEXT)
	if not wait.is_empty(): UiKit.label(self, Rect2(x, r.position.y + 168, 250, 30), "%s on %s" % [wait[0].callsign, "Delivery" if wait[0].controller == &"DEL" else UiKit.pos_name(wait[0].controller)], 21, PanelCommon.wait_color(PanelCommon.waited(wait[0])))
	x += 260; draw_line(Vector2(x - 14, r.position.y + 18), Vector2(x - 14, r.end.y - 84), UiKit.LINE, 1.0)
	UiKit.label(self, Rect2(x, r.position.y + 12, 250, 28), "Your own work", 21, UiKit.DIM)
	var losses := int(s.get("losses", 0)); var i := 0
	for q in [["Landed", int(s.get("landings", 0)), UiKit.TEXT], ["Departed", int(s.get("takeoffs", 0)), UiKit.TEXT], ["Go-arounds", int(s.get("go_arounds", 0)), UiKit.TEXT], ["Separation lost", losses, UiKit.ALERT if losses > 0 else UiKit.GOOD], ["Calls unanswered", int(s.get("unanswered", 0)), UiKit.WARN if int(s.get("unanswered", 0)) > 0 else UiKit.GOOD]]:
		var y := r.position.y + 42 + i * 32; UiKit.label(self, Rect2(x, y, 190, 32), q[0], 21, UiKit.DIM); UiKit.label(self, Rect2(x + 180, y, 60, 32), str(q[1]), 23, q[2], UiKit.RIGHT, true); i += 1
	x += 270; draw_line(Vector2(x - 14, r.position.y + 18), Vector2(x - 14, r.end.y - 84), UiKit.LINE, 1.0)
	var soon := Sim.aircraft.filter(func(a): return not a.is_arrival and a.phase == PH.PARKED and a.sched_time > 0.0 and a.sched_time - Sim.time < 600.0).size(); var inb := Sim.aircraft.filter(func(a): return a.is_arrival and not a.on_ground).size()
	UiKit.label(self, Rect2(r.position + Vector2(20, r.size.y - 68), Vector2(760, 34)), "On the way in: %d. Leaving in the next 10 minutes: %d" % [inb, soon], 22, UiKit.TEXT)
	UiKit.label(self, Rect2(r.position + Vector2(20, r.size.y - 38), Vector2(760, 30)), "Landing %s, departing %s, wind %s" % [PanelCommon.ends_text(Sim.rwy_config.arr), PanelCommon.ends_text(Sim.rwy_config.dep), PanelCommon.mean_wind()], 21, UiKit.DIM)
	var worst := ORDER.map(func(p): return [PanelCommon.workload(p), p]); worst.sort(); var w: Array = worst[-1]; UiKit.label(self, Rect2(x, r.position.y + 12, 200, 28), "Advice", 21, UiKit.DIM)
	para(Vector2(x, r.position.y + 44), r.end.x - x - 16, "%s is %s. %s" % ["Delivery" if w[1] == &"DEL" else UiKit.pos_name(w[1]), PanelCommon.load_word(w[0]), "Hand a position back if it gets too much." if Game.is_player(w[1]) else "Take it over for more to do."] if w[0] >= 0.45 else "All positions are coping.", 21, UiKit.TEXT, 1.3, 6)
