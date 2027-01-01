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
	again()

## Everything the page shows, put together once; what is below draws only from it.
func find() -> Variant:
	var desks := {}
	for p in ORDER:
		var c := PanelCommon.callers(p); desks[p] = {"mine": Game.is_player(p), "load": _step_of(PanelCommon.workload(p)), "n": PanelCommon.handled(p).size(), "waiting": c.size(), "col": PanelCommon.wait_color(PanelCommon.waited(c[0])) if not c.is_empty() else UiKit.TEXT, "hist": _hist[p].duplicate()}
	var f := {"title": str(Sim.cfg.get("title", "")) if "cfg" in Sim and Sim.cfg is Dictionary else "", "clock": UiKit.clock(), "desks": desks, "ask": _ask, "ending": _ending, "brief": _brief}
	if _ask == &"": f.merge(_facts())
	return f
func look() -> Variant: return found()
## The workload moves with every breath on the radio; the page shows only its word, its colour and how many of four parts are lit. So many loads look the same: one of them stands for all.
static func _step_of(v: float) -> float:
	for q: float in [0.1, 0.3, 0.5, 0.6, 0.8, 0.95]: if PanelCommon.load_word(q) == PanelCommon.load_word(v) and PanelCommon.load_color(q) == PanelCommon.load_color(v) and (q >= 0.45) == (v >= 0.45): return q
	return v

func paint() -> void:
	var f: Dictionary = found(); title_bar("Positions", f.title)
	var x := 14.0
	for p in ORDER: _card(p, f.desks[p], Rect2(x, TOP, CW, CH)); x += CW + 8.0
	var r := Rect2(14, TOP + CH + 12, size.x - 28, size.y - TOP - CH - 26); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.ACCENT if f.ask != &"" else (UiKit.ALERT if f.ending else UiKit.LINE), 1)
	if f.ask != &"": _briefing(r, f)
	elif f.ending:
		UiKit.label(self, Rect2(r.position + Vector2(20, 12), Vector2(700, 40)), "End the shift now?", 28, UiKit.TEXT, UiKit.LEFT, true)
		para(r.position + Vector2(20, 60), 980, "The next crew takes over %d aircraft, %d of them in the air. Your report opens at once." % [f.all, f.air], 23, UiKit.DIM, 1.35, 3)
	else: _shift(r, f)

func _card(p: StringName, d: Dictionary, r: Rect2) -> void:
	var mine: bool = d.mine; var v: float = d.load; var col := PanelCommon.load_color(v)
	UiKit.box(self, r, Color("112735") if mine else PanelCommon.CARD, 6, UiKit.ACCENT if mine else UiKit.LINE, 2 if mine else 1); var x := r.position.x + 16; var w := r.size.x - 32; var y := r.position.y + 10
	UiKit.label(self, Rect2(x, y, w, 36), {&"DEL": "Delivery"}.get(p, UiKit.pos_name(p)), 28, UiKit.TEXT, UiKit.LEFT, true); y += 38
	PanelCommon.lamp(self, Vector2(x + 8, y + 15), 7.0, UiKit.ACCENT if mine else UiKit.DIM, mine); UiKit.label(self, Rect2(x + 26, y, 120, 30), "You" if mine else "AI", 22, UiKit.ACCENT if mine else UiKit.DIM)
	UiKit.label(self, Rect2(x + 146, y, w - 146, 30), Airport.FREQ[p], 21, UiKit.DIM, UiKit.RIGHT); y += 36
	para(Vector2(x, y), w, WHAT[p], 20, UiKit.DIM.lightened(0.1), 1.25, 2); y += 58
	UiKit.label(self, Rect2(x, y, 130, 30), "Workload", 20, UiKit.DIM); UiKit.label(self, Rect2(x + 110, y, w - 110, 30), PanelCommon.load_word(v), 21, col if v >= 0.45 else UiKit.TEXT, UiKit.RIGHT); y += 32
	PanelCommon.load_bar(self, Rect2(x, y, w, 14), v); y += 22
	UiKit.label(self, Rect2(x, y, 106, 30), "Last 5 min", 20, UiKit.DIM); _trace(Rect2(x + 110, y, w - 110, 30), d.hist); y += 36
	var n: int = d.n; var c: int = d.waiting
	UiKit.label(self, Rect2(x, y, w, 30), "%d aircraft%s" % [n, ", %d waiting" % c if c > 0 else ""], 21, d.col); y += 34
	UiKit.label(self, Rect2(x, y, 140, 28), HARD[p][0], 20, UiKit.DIM)
	for i in 4: UiKit.box(self, Rect2(x + w - 84 + i * 22, y + 7, 16, 14), UiKit.LINE2.lightened(0.35) if i < HARD[p][1] else PanelCommon.WELL, 3)

func _trace(r: Rect2, h: Array) -> void:
	draw_rect(r, Color(0, 0, 0, 0.22))
	if h.size() < 2: return
	var pts := PackedVector2Array()
	for i in h.size(): pts.append(Vector2(r.end.x - 2 - (h.size() - 1 - i) * (r.size.x - 4) / 29.0, r.end.y - 3 - h[i] * (r.size.y - 6)))
	draw_polyline(pts, UiKit.DIM, 2.0, true)

func _briefing(r: Rect2, f: Dictionary) -> void:
	var mine: bool = f.desks[f.ask].mine; var nm := UiKit.pos_name(f.ask); var brief: PackedStringArray = f.brief
	UiKit.label(self, Rect2(r.position + Vector2(20, 12), Vector2(r.size.x - 40, 40)), "Hand %s to the AI controller" % nm if mine else "Take over " + nm, 28, UiKit.TEXT, UiKit.LEFT, true)
	var y := r.position.y + 58
	for i in mini(brief.size(), 5): PanelCommon.arrow(self, Vector2(r.position.x + 22, y + 15), Vector2(r.position.x + 32, y + 15), UiKit.DIM, 2.0, 7.0); UiKit.label(self, Rect2(r.position.x + 46, y, r.size.x - 66, 32), brief[i], 22, UiKit.TEXT); y += 33
	var many: int = f.desks.values().filter(func(d: Dictionary) -> bool: return d.mine).size(); var tip := ""
	if not mine and many >= 2: tip = "You already work %d positions" % many
	elif mine and many == 1: tip = "You will only be watching after this"
	if tip != "": UiKit.label(self, Rect2(r.position.x + 20, r.end.y - 74, 560, 58), tip, 22, UiKit.WARN)

## What _shift shows, in words and whole numbers where it shows words and whole numbers, so that it is drawn again once a second and not with every step of the simulation.
func _facts() -> Dictionary:
	var s: Dictionary = Sim.score if Sim.score is Dictionary else {}; var mins := float(Sim.cfg.get("minutes", 0.0)) if "cfg" in Sim and Sim.cfg is Dictionary else 0.0; var left := mins * 60.0 - Sim.time
	var wait := Sim.aircraft.filter(func(a): return a.request != &"" and a.controller in ORDER); wait.sort_custom(func(a, b): return a.request_time < b.request_time)      # who has been kept waiting longest, on any desk
	var w0: Aircraft = wait[0] if not wait.is_empty() else null; var worst := ORDER.map(func(p): return [PanelCommon.workload(p), p]); worst.sort()
	return {"all": Sim.aircraft.size(), "air": Sim.aircraft.filter(func(a): return not a.on_ground).size(), "min": int(Sim.time / 60.0), "left": (("%d min left" % ceili(left / 60.0) if left > 60.0 else "Last minute") if left > 0.0 else "Time is up") if mins > 0.0 else "No fixed end", "late": mins > 0.0 and left < 300.0,
		"done": snappedf(clampf(Sim.time / (mins * 60.0), 0.0, 1.0), 0.001) if mins > 0.0 else -1.0, "score": ["points", "streak", "losses", "landings", "takeoffs", "go_arounds", "unanswered"].reduce(func(o: Dictionary, k: String) -> Dictionary: o[k] = int(s.get(k, 0)); return o, {}),
		"wait": [] if w0 == null else ["Longest wait: %s" % UiKit.mmss(PanelCommon.waited(w0)), "%s on %s" % [w0.callsign, "Delivery" if w0.controller == &"DEL" else UiKit.pos_name(w0.controller)], PanelCommon.wait_color(PanelCommon.waited(w0))],
		"soon": Sim.aircraft.filter(func(a): return not a.is_arrival and a.phase == PH.PARKED and a.sched_time > 0.0 and a.sched_time - Sim.time < 600.0).size(), "inb": Sim.aircraft.filter(func(a): return a.is_arrival and not a.on_ground).size(),
		"runs": "Landing %s, departing %s, wind %s" % [PanelCommon.ends_text(Sim.rwy_config.arr), PanelCommon.ends_text(Sim.rwy_config.dep), PanelCommon.mean_wind()],
		"advice": "%s is %s. %s" % ["Delivery" if worst[-1][1] == &"DEL" else UiKit.pos_name(worst[-1][1]), PanelCommon.load_word(worst[-1][0]), "Hand a position back if it gets too much." if Game.is_player(worst[-1][1]) else "Take it over for more to do."] if worst[-1][0] >= 0.45 else "All positions are coping."}
func _shift(r: Rect2, f: Dictionary) -> void:
	var s: Dictionary = f.score
	UiKit.label(self, Rect2(r.position + Vector2(20, 12), Vector2(200, 28)), "Time", 21, UiKit.DIM); UiKit.label(self, Rect2(r.position + Vector2(20, 38), Vector2(230, 64)), f.clock, 58, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(r.position + Vector2(20, 108), Vector2(250, 30)), "%d min on shift" % f.min, 21, UiKit.DIM)
	UiKit.label(self, Rect2(r.position + Vector2(20, 138), Vector2(250, 30)), f.left, 22, UiKit.WARN if f.late else UiKit.TEXT)
	if f.done >= 0.0: PanelCommon.meter(self, Rect2(r.position + Vector2(20, 178), Vector2(230, 12)), f.done, UiKit.ACCENT)
	var x := r.position.x + 300; draw_line(Vector2(x - 20, r.position.y + 18), Vector2(x - 20, r.end.y - 84), UiKit.LINE, 1.0)
	UiKit.label(self, Rect2(x, r.position.y + 12, 200, 28), "Score", 21, UiKit.DIM); UiKit.label(self, Rect2(x, r.position.y + 38, 220, 64), PanelCommon.thousands(int(s.points)), 58, UiKit.ALERT if int(s.points) < 0 else UiKit.TEXT, UiKit.LEFT, true)
	var st := int(s.streak); UiKit.label(self, Rect2(x, r.position.y + 108, 250, 30), "%d good moves in a row" % st if st > 1 else "Good moves add up", 21, UiKit.GOOD if st > 1 else UiKit.DIM)
	var wait: Array = f.wait
	UiKit.label(self, Rect2(x, r.position.y + 138, 250, 30), "Nobody is waiting" if wait.is_empty() else wait[0], 21, UiKit.DIM if wait.is_empty() else UiKit.TEXT)
	if not wait.is_empty(): UiKit.label(self, Rect2(x, r.position.y + 168, 250, 30), wait[1], 21, wait[2])
	x += 260; draw_line(Vector2(x - 14, r.position.y + 18), Vector2(x - 14, r.end.y - 84), UiKit.LINE, 1.0)
	UiKit.label(self, Rect2(x, r.position.y + 12, 250, 28), "Your own work", 21, UiKit.DIM)
	var losses := int(s.losses); var i := 0
	for q in [["Landed", int(s.landings), UiKit.TEXT], ["Departed", int(s.takeoffs), UiKit.TEXT], ["Go-arounds", int(s.go_arounds), UiKit.TEXT], ["Separation lost", losses, UiKit.ALERT if losses > 0 else UiKit.GOOD], ["Calls unanswered", int(s.unanswered), UiKit.WARN if int(s.unanswered) > 0 else UiKit.GOOD]]:
		var y := r.position.y + 42 + i * 32; UiKit.label(self, Rect2(x, y, 190, 32), q[0], 21, UiKit.DIM); UiKit.label(self, Rect2(x + 180, y, 60, 32), str(q[1]), 23, q[2], UiKit.RIGHT, true); i += 1
	x += 270; draw_line(Vector2(x - 14, r.position.y + 18), Vector2(x - 14, r.end.y - 84), UiKit.LINE, 1.0)
	UiKit.label(self, Rect2(r.position + Vector2(20, r.size.y - 68), Vector2(760, 34)), "On the way in: %d. Leaving in the next 10 minutes: %d" % [f.inb, f.soon], 22, UiKit.TEXT)
	UiKit.label(self, Rect2(r.position + Vector2(20, r.size.y - 38), Vector2(760, 30)), f.runs, 21, UiKit.DIM)
	UiKit.label(self, Rect2(x, r.position.y + 12, 200, 28), "Advice", 21, UiKit.DIM)
	para(Vector2(x, r.position.y + 44), r.end.x - x - 16, f.advice, 21, UiKit.TEXT, 1.3, 6)
