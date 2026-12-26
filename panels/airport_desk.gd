extends PanelCommon
## The airfield screen, 1600 x 1000: the live map on top; below it the two runways as a timeline (where is the gap?), what needs attention, and four pages:
## teams, stands, fog, journal. Everything it orders goes to Game.field; everything it shows comes from there.

const C = preload("res://panels/airport_common.gd")
const TOP := 56.0
const MAP_H := 480.0
const Y0 := TOP + MAP_H + 12.0        ## where the lower part begins
const AHEAD := 480.0                  ## s that a timeline shows
const PAGES := ["Teams", "Stands", "Fog", "Journal"]

var map := AirportMap.new()
var lanes := {}                       ## pair -> Lane
var list := Attention.new()
var pages := {}
var tabs: Array[UiKit.Btn] = []
var page := "Teams"
var _slow := 0.0
var _toast := ""; var _toast_t := 0.0
var _wired: AirportField
var _phone := UiKit.Btn.new("", UiKit.Btn.PRIMARY, 20, Vector2(300, 40))

func build() -> void:
	map.position = Vector2(0, TOP); map.size = Vector2(size.x, MAP_H); add_child(map); map.picked.connect(func(p): pages["Teams"].pick(p)); map.ordered.connect(say)
	for i in 2:
		var l := Lane.new(); l.pair = AirportField.PAIRS[i]; l.position = Vector2(16, Y0 + i * 218); l.size = Vector2(584, 212); l.desk = self; add_child(l); lanes[l.pair] = l
	list.position = Vector2(612, Y0); list.size = Vector2(464, 430); list.desk = self; add_child(list)
	for i in PAGES.size():
		var b := UiKit.Btn.new(PAGES[i], UiKit.Btn.TAB, 21, Vector2(118, 42)); b.position = Vector2(1088 + i * 124.5, Y0); b.size = Vector2(120, 42); b.pressed.connect(open_page.bind(PAGES[i])); add_child(b); tabs.append(b)
	for k in [["Teams", Teams.new()], ["Stands", Stands.new()], ["Fog", Fog.new()], ["Journal", Journal.new()]]:
		var q: Control = k[1]; q.position = Vector2(1088, Y0 + 48); q.size = Vector2(496, 382); q.desk = self; add_child(q); pages[k[0]] = q
	_phone.position = Vector2(1110, 8); _phone.size = Vector2(330, 40); _phone.visible = false; _phone.pressed.connect(_take_call); add_child(_phone)
	open_page("Teams")

func open_page(n: String) -> void:
	page = n
	for i in PAGES.size(): tabs[i].on = PAGES[i] == n
	for k in pages: pages[k].visible = k == n
	if pages[n].has_method("show_now"): pages[n].show_now()
	_slow = 0.0

func fresh() -> void: _wired = null; _toast = ""

## A short answer to an order, shown for a few seconds in the title bar.
func say(t: String) -> void:
	if t != "": _toast = t; _toast_t = 5.0; queue_redraw()

func do(step: Dictionary) -> void:
	if step.has("tab"): open_page(str(step.tab).capitalize()); return
	if not step.has("run"): return
	var r: Variant = step.run.call(); say(str(r.get("text", "")) if r is Dictionary else ""); _slow = 0.0; map.changed_now(); tick(0.0)

func _take_call() -> void:
	var h := Hotline.main(); if h == null: return
	var c := h.first(); if c.is_empty(): return
	var t: Node = Game.tower
	if t != null and "panels" in t and t.panels.has("airport_line") and Game.player != null and Game.player.has_method("focus_panel"): h.lift(c.line); Game.player.focus_panel.call_deferred("airport_line")
	else: h.lift(c.line); say(h.said)

func tick(dt: float) -> void:
	var f := C.field(); _slow -= dt; _toast_t -= dt
	if f != _wired:
		_wired = f; map.selected = AirportField.PAIRS[0]
		if f != null and not f.changed.is_connected(_changed): f.changed.connect(_changed)
	map.update(dt)
	for l in lanes.values(): l.update()
	if _slow <= 0.0:
		_slow = 0.4; list.update(); pages[page].update(); queue_redraw(); var h := Hotline.main(); var c := h.first() if h != null else {}
		_phone.visible = not c.is_empty() and c.rings and not h.up; if _phone.visible: _phone.text = "%s on the telephone" % C.who(c.line, true); _phone.accent = UiKit.WARN if c.urgent else UiKit.ACCENT

func _changed(_what: String) -> void: _slow = minf(_slow, 0.05); map.changed_now()

func paint() -> void:
	title_bar("Airfield", "", UiKit.DIM, TOP); var f := C.field(); var x := 170.0
	if f == null: return
	if _toast_t > 0.0 and _toast != "": UiKit.label(self, Rect2(x, 0, 900, TOP), _toast, 22, UiKit.ACCENT); return
	for r in f.overview():
		if not r.id in ["lights", "fire", "power", "fuel", "birds", "sensors"]: continue
		var n: String = {"lights": "Lights", "fire": "Fire cover", "power": "Electricity", "fuel": "Fuel", "birds": "Birds", "sensors": "Sensors"}[r.id]; var col: Color = {"good": UiKit.GOOD, "watch": UiKit.WARN, "bad": UiKit.ALERT}[r.state]
		lamp(self, Vector2(x + 10, TOP * 0.5), 6.5, col, true); UiKit.label(self, Rect2(x + 26, 0, 140, TOP), n, 20, UiKit.DIM if r.state == "good" else col.lightened(0.2)); x += UiKit.width(n, 20) + 56.0

# ================================================================== one runway: the gap
class Lane extends Control:
	var pair := ""
	var desk: Control
	var yes := UiKit.Btn.new("Let them on", UiKit.Btn.PRIMARY, 24, Vector2(196, 54))
	var no := UiKit.Btn.new("Not yet", UiKit.Btn.NORMAL, 22, Vector2(120, 54))
	var job := {}
	var g := {}
	var state := ""                   ## "" idle | asks | works | comes
	var pulse := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(yes); add_child(no); yes.position = Vector2(226, 152); no.position = Vector2(430, 152); yes.size = Vector2(196, 50); no.size = Vector2(138, 50); yes.pressed.connect(_yes); no.pressed.connect(_no)
	func _yes() -> void:
		var f := AirportCommon.field(); if f == null: return
		match state:
			"asks": if Hotline.main().let_on(job.id): desk.say("%s may enter runway %s." % [job.name, pair])
			"works": AirportCommon.call_off(f, job.id); desk.say("%s, leave the runway." % job.name)
			"": desk.do({"run": func(): return f.order_job(way(f), pair)})
		desk.map.changed_now(); desk.tick(0.0)
	func _no() -> void:
		if state == "asks": Hotline.main().not_yet(job.id); desk.say("%s keeps waiting." % job.name)
		elif state == "comes": AirportCommon.field().recall(job.id)
	## What a quiet runway needs next: cleaning, or a look at it
	func way(f: AirportField) -> String: var c := AirportCommon.cleaning(f, pair); return c if c != "" else "inspect"
	func update() -> void:
		var f := AirportCommon.field(); job = {}; state = ""
		if f == null: visible = false; return
		visible = true; var rank := -1
		for j in f.jobs:
			if j.pair != pair or not AirportField.JOBS[j.kind][3]: continue
			var r: int = {"asks": 3, "leaving": 2, "working": 2, "driving": 1, "queued": 0}[j.state]
			if r > rank: rank = r; job = j; state = {"asks": "asks", "working": "works", "leaving": "leaves", "driving": "comes", "queued": "comes"}[j.state]
		if state == "asks" and AirportCommon.told(f, job.id): state = "goes"
		g = AirportCommon.gap(f, pair, job); var held: bool = state == "asks" and Hotline.main().held.has(job.id)
		yes.visible = state in ["asks", "works", ""]; no.visible = state in ["asks", "comes"]
		match state:
			"asks": yes.text = "Let them on"; yes.kind = UiKit.Btn.PRIMARY if g.verdict != "no" and g.verdict != "busy" else UiKit.Btn.NORMAL; no.text = "They wait" if held else "Not yet"; no.on = held
			"works": yes.text = "Call them off"; yes.kind = UiKit.Btn.DANGER if g.call_off < 40.0 and not g.next.is_empty() else UiKit.Btn.NORMAL
			"comes": no.text = "Turn back"; no.on = false
			"": var c := way(f); yes.text = {"inspect": "Inspect it", "sweep": "Sweep it", "plough": "Clear snow", "deice": "De-ice it"}[c]; yes.kind = UiKit.Btn.NORMAL if c == "inspect" else UiKit.Btn.PRIMARY; yes.set_disabled_soft(f.team_busy(AirportField.JOBS[c][1]) and f.jobs.any(func(j): return j.pair == pair and j.kind == c))
		if state != "": yes.set_disabled_soft(false)
		queue_redraw()
	func _t(x: float) -> float: return 16.0 + clampf(x / AHEAD, 0.0, 1.0) * (size.x - 32.0)
	func _draw() -> void:
		var f := AirportCommon.field(); if f == null or g.is_empty(): return
		var asks := state == "asks"; var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0045); var edge := UiKit.mix(UiKit.LINE, UiKit.ACCENT, k) if asks else UiKit.LINE
		UiKit.box(self, Rect2(Vector2.ZERO, size), PanelCommon.CARD, 6, edge, 2 if asks else 1)
		var end := AirportCommon.active_end(f, pair); var c := f.codes(end); var w: int = c.min(); UiKit.label(self, Rect2(16, 6, 260, 30), "Runway " + pair, 22, UiKit.TEXT, UiKit.LEFT, true)
		var low := ""; for ac: Aircraft in Sim.aircraft: if not ac.on_ground and ac.alt() < 1500.0 and Airport.pair_of(ac.pos, 10.0) == pair: low = ac.callsign      # just lifted off or about to touch down: the map shows it there too
		var who := AirportCommon.occupant(pair); var shut := AirportCommon.shut(pair); var st := "Closed" if shut else ("%s is on it" % who if who != "" else ("%s is on it" % job.name if state in ["works", "leaves"] else ("%s is above it" % low if low != "" else "Empty"))); var sc := UiKit.ALERT if shut else (UiKit.WARN if st != "Empty" else UiKit.GOOD)
		UiKit.label(self, Rect2(size.x - 276, 6, 260, 30), st, 22, sc, UiKit.RIGHT)
		_line(f, shut)
		# the clock of the gap
		var t: String = "Free" if g.next.is_empty() else UiKit.mmss(g.left); var cant: Array = AirportCommon.no_landing(f, end) if AirportCommon.lands_on(f, pair) else []; var cap := "nobody is coming" if g.next.is_empty() else ("until %s lands" if cant.is_empty() else "until %s is here") % g.next.ac.callsign; var col: Color = UiKit.GOOD if g.next.is_empty() else UiKit.TEXT if g.left > 150.0 else (UiKit.WARN if g.left > 60.0 else UiKit.ALERT)
		if state == "works" and not g.next.is_empty(): t = UiKit.mmss(maxf(0.0, g.call_off)); cap = "left to call them off"; col = UiKit.GOOD if g.call_off > 90.0 else (UiKit.WARN if g.call_off > 25.0 else UiKit.ALERT)
		elif shut: t = "Closed"; cap = AirportCommon.closed_words(pair); col = UiKit.ALERT
		UiKit.label(self, Rect2(16, 106, 204, 60), t, 48, col, UiKit.LEFT, true); UiKit.label(self, Rect2(16, 166, 212, 28), cap, 20, UiKit.DIM)
		var a := ""; var b := ""; var bc := UiKit.DIM
		match state:
			"asks": a = _ask(); b = g.words; bc = AirportCommon.VERDICT_COL[g.verdict]
			"works": a = "%s %s, %d %% done" % [job.name, AirportCommon.JOB_DOES[job.kind].trim_suffix(" from").trim_suffix(" on"), int(job.done * 100.0)]; b = "They leave in %d s when called" % int(g.off)
			"goes": a = "%s may enter" % job.name; b = "They read it back and look both ways"; bc = UiKit.ACCENT
			"leaves": a = "%s is leaving the runway" % job.name; b = "The runway is clear in %d s" % ceili(job.t); bc = UiKit.WARN
			"comes": a = "%s: %s" % [job.name, AirportCommon.low(AirportField.JOBS[job.kind][0])]; b = "There in %s, will ask you first" % UiKit.mmss(job.t) if job.state == "driving" else "Will do it after another job"
			"":
				var told := f.told_codes(end); a = "Pilots hear %s: %s" % [AirportCommon.code_text(told), AirportCommon.GRIP[told.min()]]
				if shut and not g.next.is_empty(): b = "%s is %s away: it cannot land" % [g.next.ac.callsign, UiKit.mmss(g.left)]; bc = UiKit.ALERT
				elif not cant.is_empty(): b = "No landings: %s" % cant[1]; bc = UiKit.ALERT
				elif f.report_wrong(pair): b = "It has changed: %s now" % AirportCommon.code_text(c); bc = UiKit.WARN if w < 5 else UiKit.ACCENT
				else: b = "%s looked %s ago" % [f.reported[pair].by, AirportCommon.about(f.report_age(pair))]
		UiKit.label(self, Rect2(226, 101, size.x - 242, 24), a, 21, UiKit.TEXT, UiKit.LEFT, asks); UiKit.label(self, Rect2(226, 125, size.x - 242, 24), b, 21, bc)
	func _ask() -> String: return "%s %s" % [job.name, {"inspect": "wants to inspect it", "debris": "wants to pick up debris", "birds": "wants to chase birds", "sweep": "wants to sweep it", "plough": "wants to clear the snow", "deice": "wants to de-ice it", "rubber": "wants to clean off rubber", "lamps": "wants to change lamps"}.get(job.kind, "wants to go on")]
	## Eight minutes from now to the right: landings as blocks, the team's work as a bar that fits into the gap or not
	func _line(_f: AirportField, shut: bool) -> void:
		var y := 58.0; var h := 22.0; var r := Rect2(16, y, size.x - 32, h); UiKit.box(self, r, PanelCommon.WELL, 4, UiKit.LINE, 1)
		var from := AHEAD if shut else 0.0; if shut: draw_rect(r.grow(-2), Color(UiKit.ALERT, 0.16))
		for q in g.all if not shut else []: # green where the runway is free long enough to be useful
			if q.eta - 45.0 - from > 60.0: draw_rect(Rect2(_t(from) + 1, y + 2, _t(minf(q.eta - 45.0, AHEAD)) - _t(from) - 2, h - 4), Color(UiKit.GOOD, 0.13))
			from = q.eta + 55.0
			if from > AHEAD: break
		if from < AHEAD: draw_rect(Rect2(_t(from) + 1, y + 2, _t(AHEAD) - _t(from) - 2, h - 4), Color(UiKit.GOOD, 0.13))
		for i in range(1, 8): draw_line(Vector2(_t(i * 60.0), y + h - (8 if i % 2 else 13)), Vector2(_t(i * 60.0), y + h), UiKit.LINE2, 1.5); if i % 2 == 0: UiKit.label(self, Rect2(_t(i * 60.0) - 40, y + h - 2, 80, 22), "%d min" % i, 20, UiKit.FAINT, UiKit.CENTER)
		UiKit.label(self, Rect2(16, y + h - 2, 60, 22), "now", 20, UiKit.FAINT)
		if state in ["asks", "goes", "works", "comes"]:
			var start: float = job.t if job.state == "driving" else 0.0; var need: float = g.need; var vc: Color = AirportCommon.VERDICT_COL[g.verdict]; var x0 := _t(start); var x1 := _t(minf(start + need, AHEAD))
			UiKit.box(self, Rect2(x0, y + 4, maxf(x1 - x0, 6.0), h - 8), Color(vc if state != "comes" else UiKit.ACCENT, 0.55), 3, Color(vc if state != "comes" else UiKit.ACCENT, 0.95), 1)
		var last := -200.0
		for q in g.all:
			if q.eta > AHEAD: break
			var x := _t(q.eta); var bw := maxf(_t(55.0) - _t(0.0), 10.0); var col := UiKit.ARR if q.eta > 60.0 else UiKit.ALERT; UiKit.box(self, Rect2(_t(q.eta - 45.0), y + 2, x - _t(q.eta - 45.0), h - 4), Color(col, 0.22), 2); UiKit.box(self, Rect2(x, y + 2, minf(bw, size.x - 18 - x), h - 4), col, 3)
			var n: String = q.ac.callsign; var tw := UiKit.width(n, 20) + 8.0; var lx := clampf(x - 6.0, 16.0, size.x - 16.0 - tw)
			if lx > last: UiKit.label(self, Rect2(lx, y - 25, tw, 24), n, 20, col); last = lx + tw

# ================================================================== what needs attention
class Attention extends Control:
	var desk: Control
	var scroll := PanelCommon.Scroller.new()
	var rows: Array = []
	var items: Array = []
	var all := UiKit.Btn.new("Seen all", UiKit.Btn.GHOST, 20, Vector2(110, 34))
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE; scroll.position = Vector2(8, 46); scroll.size = Vector2(size.x - 16, size.y - 54); add_child(scroll); add_child(all); all.position = Vector2(size.x - 122, 6); all.size = Vector2(112, 34)
		all.pressed.connect(func(): var f := AirportCommon.field(); if f != null: f.acknowledge(); desk.tick(0.0))
	func update() -> void:
		var f := AirportCommon.field(); items = AirportCommon.attention(f) if f != null else []
		while rows.size() < items.size(): var r := Row.new(); r.desk = desk; scroll.content.add_child(r); rows.append(r)
		var y := 0.0
		for i in rows.size():
			rows[i].visible = i < items.size()
			if i < items.size(): rows[i].position = Vector2(0, y); rows[i].size.x = scroll.size.x - 8; y += rows[i].put(items[i]) + 6.0
		scroll.content_h = y; scroll.content.size = Vector2(scroll.size.x, scroll.content_h); all.visible = items.any(func(a): return not a.ack and f.alarms.has(a.id)) and items.size() > 1; queue_redraw()
	func _draw() -> void:
		UiKit.box(self, Rect2(Vector2.ZERO, size), PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(16, 6, 300, 34), "Needs attention" if not items.is_empty() else "All is well", 22, UiKit.TEXT, UiKit.LEFT, true)
		if items.is_empty():
			var c := Vector2(size.x * 0.5, 150); draw_circle(c, 44, Color(UiKit.GOOD, 0.10), true, -1.0, true); draw_arc(c, 44, 0, TAU, 48, Color(UiKit.GOOD, 0.6), 2.0, true); UiKit.tick(self, c, 18.0, UiKit.GOOD, 5.0)
		var y := 214.0 if items.is_empty() else scroll.position.y + scroll.content_h + 40.0
		if y < size.y - 60.0: UiKit.label(self, Rect2(16, y, size.x - 32, 28), "Nothing needs you here." if items.is_empty() else "Nothing else needs you here.", 21, UiKit.DIM, UiKit.CENTER); UiKit.label(self, Rect2(16, y + 28, size.x - 32, 28), "Tap the map to ask about anything.", 21, UiKit.DIM, UiKit.CENTER)

class Row extends Control:
	var desk: Control
	var a := {}
	var b := UiKit.Btn.new("", UiKit.Btn.NORMAL, 20, Vector2(168, 48))
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(b); b.pressed.connect(func(): desk.do(a.step))
	var _l: Array = []                ## the lines: text above, what is being done about it below in another colour
	## Fills the row and gives back its height.
	func put(x: Dictionary) -> float:
		a = x; b.visible = x.step.has("label"); b.text = x.step.get("label", ""); b.kind = UiKit.Btn.PRIMARY if x.level == "warning" and not x.ack else UiKit.Btn.NORMAL; var bw := maxf(176.0, UiKit.width(b.text, 20, b.kind == UiKit.Btn.PRIMARY) + 28.0); var tw := size.x - (bw + 38.0 if b.visible else 28.0); _l = []
		for l in UiKit.wrap(x.text, tw, 21): _l.append([l, false])
		for l in UiKit.wrap(str(x.step.get("note", "")), tw, 21): _l.append([l, true])
		size.y = maxf(72.0, _l.size() * 26.0 + 16.0); b.size = Vector2(bw, 48); b.position = Vector2(size.x - bw - 8.0, (size.y - 48) * 0.5); queue_redraw(); return size.y
	func _draw() -> void:
		if a.is_empty(): return
		var col: Color = AirportCommon.LEVEL_COL.get(a.level, UiKit.ACCENT); var calm: bool = a.step.get("busy", false) or a.ack; if calm: col = UiKit.mix(col, UiKit.FAINT, 0.65)
		UiKit.box(self, Rect2(Vector2.ZERO, size), Color("101f2a") if not calm else Color("0d1822"), 5); UiKit.box(self, Rect2(0, 0, 6, size.y), col if calm or a.level != "warning" or UiKit.blink(1.0) else col.darkened(0.4), 3)
		var y := (size.y - _l.size() * 26.0) * 0.5
		for l in _l: UiKit.label(self, Rect2(18, y, size.x - 22, 26), l[0], 21, UiKit.mix(UiKit.ACCENT, UiKit.DIM, 0.35) if l[1] else (UiKit.TEXT if not calm else UiKit.DIM)); y += 26.0

# ================================================================== teams
class Teams extends Control:
	var desk: Control
	var pair := AirportField.PAIRS[0]
	var seg: UiKit.Seg
	var btn := {}                     ## job kind -> Btn
	var off := {}                     ## team -> Btn "Call back"
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE; seg = UiKit.Seg.new([{"value": "09L/27R", "label": "North, 09L/27R"}, {"value": "09R/27L", "label": "South, 09R/27L"}], pair, 20, 42.0); seg.size = Vector2(size.x, 42); add_child(seg); seg.picked.connect(pick)
		for i in 3:
			var t: String = AirportCommon.TEAM_ORDER[i]; var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 7); row.position = Vector2(12, 50 + i * 111 + 48); add_child(row)
			for k in AirportCommon.TEAM_JOBS[t]:
				var b := UiKit.Btn.new({"debris": "Pick up debris", "birds": "Scare birds", "plough": "Clear snow", "rubber": "Clean rubber", "lamps": "Change lamps", "repair": "Repair"}.get(k, AirportCommon.JOB_SHORT[k]), UiKit.Btn.NORMAL, 20, Vector2(60, 46)); b.pressed.connect(order.bind(k)); row.add_child(b); btn[k] = b
			PanelCommon.snug(row, 20, size.x - 24, 46.0); for b in row.get_children(): b.custom_minimum_size.x = UiKit.width(b.text, 20) + 25.0      # room for every word in the same size
			var o := UiKit.Btn.new("Call back", UiKit.Btn.GHOST, 20, Vector2(110, 34)); o.position = Vector2(size.x - 122, 50 + i * 111 + 8); o.size = Vector2(112, 34); o.pressed.connect(func(): var f := AirportCommon.field(); var j := AirportCommon.team_job(f, t) if f != null else {}; if not j.is_empty(): f.recall(j.id); desk.tick(0.0)); add_child(o); off[t] = o
	func pick(p: String) -> void: pair = p; seg.value = p; desk.map.selected = p; desk.map.changed_now(); update()
	func order(k: String) -> void:
		var f := AirportCommon.field(); if f == null: return
		var target := AirportCommon.next_fault(f) if k == "repair" else ""
		if k == "repair" and target == "": desk.say("Nothing is waiting for a repair."); return
		if k == "drain":
			for id in f.faults: if String(id).begins_with("drain_" + pair) and not f.faults[id].fixing: target = id
			if target == "": desk.say("No drain is blocked on that runway."); return
		desk.do({"run": func(): return f.order_job(k, "" if k == "repair" else pair, target)}); update()
	func update() -> void:
		var f := AirportCommon.field(); if f == null: return
		var way := AirportCommon.cleaning(f, pair)
		for k in btn:
			var b: UiKit.Btn = btn[k]; b.on = f.jobs.any(func(j): return j.kind == k and (j.pair == pair or k == "repair")); var hint: bool = k == way or k == "debris" and f.debris.has(pair) and f.debris[pair].known or k == "birds" and f.strike_risk(pair) > 0.12 or k == "repair" and AirportCommon.next_fault(f) != "" or k == "inspect" and way == "" and f.report_wrong(pair) or k == "lamps" and f.lamps[pair] < 0.95
			b.kind = UiKit.Btn.PRIMARY if hint and not b.on else UiKit.Btn.NORMAL
		for t in off: var j := AirportCommon.team_job(f, t); off[t].visible = not j.is_empty() and j.state != "leaving"
		queue_redraw()
	func _draw() -> void:
		var f := AirportCommon.field(); if f == null: return
		for i in 3:
			var t: String = AirportCommon.TEAM_ORDER[i]; var r := Rect2(0, 50 + i * 111, size.x, 105); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.LINE, 1); var j := AirportCommon.team_job(f, t); var n: String = AirportField.TEAMS[t][0]; var nw := UiKit.width(n, 22, true)
			AirportMap._car(self, r.position + Vector2(26, 25), AirportMap.TEAM_COL[t]); UiKit.label(self, Rect2(r.position + Vector2(48, 8), Vector2(nw + 4, 34)), n, 22, UiKit.TEXT, UiKit.LEFT, true)
			UiKit.label(self, Rect2(r.position + Vector2(62 + nw, 8), Vector2(size.x - nw - (194 if off[t].visible else 74), 34)), _words(f, j), 20, UiKit.DIM if j.is_empty() else (UiKit.ACCENT if j.state == "asks" else UiKit.TEXT))

	## "Fuel pump A, 2 %" next to the electrician: what they repair, without the word that no longer fits
	func _words(f: AirportField, j: Dictionary) -> String:
		var s := AirportCommon.job_words(f, j); return s.trim_prefix("Repairs ").left(1).to_upper() + s.trim_prefix("Repairs ").substr(1)

# ================================================================== stands and ice
class Stands extends Control:
	var desk: Control
	var rows: Array = []
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func update() -> void:
		var f := AirportCommon.field(); rows = []
		if f == null: return
		for id in f.deicing.busy: rows.append({"a": AirportCommon.callsign(id), "b": "being sprayed, %s" % UiKit.mmss(f.deicing.busy[id]), "k": 1.0 - f.deicing.busy[id] / 230.0, "c": Color("63b8ff"), "s": 1e6})
		for i in f.deicing.queue.size(): rows.append({"a": AirportCommon.callsign(f.deicing.queue[i]), "b": "number %d in line" % (i + 1), "k": 0.0, "c": UiKit.WARN, "s": 2e6 + i})
		for id in f.treated: var t: float = f.treated[id]; rows.append({"a": AirportCommon.callsign(id), "b": "protected for %s" % AirportCommon.dur(t), "k": t / maxf(f.holdover_s(), t), "c": Color("7fe3e0") if t > 600.0 else (UiKit.WARN if t > 240.0 else UiKit.ALERT), "s": t})
		rows.sort_custom(func(a, b): return a.s < b.s); queue_redraw()
	func _draw() -> void:
		var f := AirportCommon.field(); if f == null: return
		UiKit.box(self, Rect2(0, 0, size.x, 262), PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(16, 6, 330, 32), "Ice on the wings", 22, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(size.x - 236, 6, 220, 32), "Fluid %d %%" % roundi(f.deicing.fluid_l / 180.0), 20, UiKit.DIM if f.deicing.fluid_l > 4000.0 else UiKit.WARN, UiKit.RIGHT)
		if rows.is_empty(): var y := 74.0; for l in UiKit.wrap("Aircraft need de-icing before they leave. The fluid protects a wing for about %s, then they must come back." % AirportCommon.about(f.holdover_s()) if f.needs_deicing() else "It is too warm and dry for ice. Nobody needs de-icing.", size.x - 32, 20): UiKit.label(self, Rect2(16, y, size.x - 32, 28), l, 20, UiKit.DIM); y += 28.0
		for i in mini(rows.size(), 6):
			var r: Dictionary = rows[i]; var y := 42.0 + i * 35.0; UiKit.label(self, Rect2(16, y, 104, 30), r.a, 20, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(124, y, 210, 30), r.b, 20, r.c); PanelCommon.meter(self, Rect2(344, y + 8, size.x - 360, 14), r.k, r.c)
		if rows.size() > 6: UiKit.label(self, Rect2(16, 236, 300, 24), "and %d more" % (rows.size() - 6), 20, UiKit.DIM)
		UiKit.box(self, Rect2(0, 270, size.x, 112), PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(16, 276, 300, 30), "Stands and bags", 22, UiKit.TEXT, UiKit.LEFT, true)
		var shut := f.stands.keys().filter(func(id): return not f.stand_ok(id)); UiKit.label(self, Rect2(16, 308, size.x - 32, 28), "All stands are open" if shut.is_empty() else "Closed: stand %s" % ", ".join(shut.slice(0, 5)), 20, UiKit.DIM if shut.is_empty() else UiKit.WARN)
		var n := range(1, 4).filter(func(i): return f.faults.has("belt_%d" % i)).size(); UiKit.label(self, Rect2(16, 338, size.x - 32, 28), "All baggage belts run" if n == 0 else "%d of 3 baggage belts stopped: bags are late" % n, 20, UiKit.DIM if n == 0 else UiKit.WARN)

# ================================================================== fog
class Fog extends Control:
	var desk: Control
	var end := "27R"
	var seg: UiKit.Seg
	var items: Array = []
	var bs: Array[UiKit.Btn] = []
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE; seg = UiKit.Seg.new(AirportField.ENDS.map(func(e): return {"value": e, "label": e}), end, 20, 38.0); seg.position = Vector2(180, 6); seg.size = Vector2(size.x - 208, 38); add_child(seg); seg.picked.connect(func(e): end = e; update())
		for i in 6: var b := UiKit.Btn.new("", UiKit.Btn.NORMAL, 20, Vector2(168, 34)); b.position = Vector2(size.x - 184, 53 + i * 42); b.size = Vector2(172, 34); b.pressed.connect(func(): if i < items.size(): desk.do(items[i]); update()); add_child(b); bs.append(b)
	func show_now() -> void:
		var f := AirportCommon.field(); if f != null and not f.active.arr.is_empty() and AirportField.SIDE.has(f.active.arr[0]): end = f.active.arr[0]; seg.value = end
	func update() -> void:
		var f := AirportCommon.field(); if f == null: return
		items = AirportCommon.fog_list(f, end)
		for i in 6: bs[i].visible = i < items.size() and items[i].label != ""; if i < items.size(): bs[i].text = items[i].label
		queue_redraw()
	func _draw() -> void:
		var f := AirportCommon.field(); if f == null: return
		UiKit.box(self, Rect2(Vector2.ZERO, size), PanelCommon.CARD, 6, UiKit.LINE, 1); UiKit.label(self, Rect2(16, 8, 196, 34), "Ready for fog?", 22, UiKit.TEXT, UiKit.LEFT, true)
		for i in items.size():
			var q: Dictionary = items[i]; var y := 50.0 + i * 42.0; if i > 0: draw_line(Vector2(14, y - 1), Vector2(size.x - 14, y - 1), UiKit.LINE, 1.0)
			var c := Vector2(30, y + 20); draw_circle(c, 12.0, Color(UiKit.GOOD if q.ok else UiKit.WARN, 0.16), true, -1.0, true); if q.ok: UiKit.tick(self, c, 6.5, UiKit.GOOD, 3.0)
			else: UiKit.label(self, Rect2(c - Vector2(12, 13), Vector2(24, 24)), "!", 21, UiKit.WARN, UiKit.CENTER, true)
			var w := size.x - 54 - (192 if q.label != "" else 14)
			if q.label != "" or not q.ok: UiKit.label(self, Rect2(52, y, w, 40), q.name if q.label != "" else "%s: %s" % [q.name, AirportCommon.low(q.note)], 20, UiKit.TEXT)
			else: UiKit.label(self, Rect2(52, y, 270, 40), q.name, 20, UiKit.TEXT); UiKit.label(self, Rect2(size.x - 176, y, 160, 40), q.note, 20, UiKit.DIM, UiKit.RIGHT)
		var a := f.approach(end); var ready: bool = a.kind == "CAT III"; var u := f.usable(end); var td: float = f.true_rvr(AirportField.SIDE[end], AirportField.order(end)[0]); var col := UiKit.GOOD if ready else UiKit.WARN; if not u.ok: col = UiKit.ALERT
		UiKit.box(self, Rect2(10, 306, size.x - 20, 68), Color(col, 0.10), 5, Color(col, 0.6), 1)
		UiKit.label(self, Rect2(24, 310, size.x - 48, 30), "Crews may land by eye only" if a.kind == "VISUAL" else "Crews may land with %d ft of visibility (%s)" % [int(a.rvr_ft), {"LOC": "no glide path"}.get(a.kind, a.kind)], 20, col.lightened(0.2), UiKit.LEFT, true)
		UiKit.label(self, Rect2(24, 340, size.x - 48, 28), "Pilots see %s ft%s" % ["over 6,000" if td >= 5900.0 else PanelCommon.thousands(int(snappedf(td, 50.0))), ". Good." if u.ok else ". They wait: %s." % AirportCommon.no_landing(f, end)[1]], 20, UiKit.TEXT)

# ================================================================== journal
class Journal extends Control:
	var desk: Control
	var scroll := PanelCommon.Scroller.new()
	var page := JPage.new()
	var _n := -1
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE; scroll.position = Vector2(8, 8); scroll.size = Vector2(size.x - 16, size.y - 16); scroll.stick_bottom = true; add_child(scroll); page.mouse_filter = Control.MOUSE_FILTER_IGNORE; scroll.content.add_child(page)
	func show_now() -> void: update(); scroll.to_end()
	func update() -> void:
		var f := AirportCommon.field(); if f == null: return
		var last: int = f.journal.size() * 100000 + int(f.journal[-1].t if not f.journal.is_empty() else 0.0)
		if last == _n: return
		_n = last; page.lines = []; var y := 0.0
		for q in f.journal.slice(-60): var l := UiKit.wrap(str(q.text).substr(0, 1).to_upper() + str(q.text).substr(1), scroll.size.x - 92, 20); page.lines.append([y, UiKit.clock(q.hour), l]); y += l.size() * 26.0 + 10.0
		page.size = Vector2(scroll.size.x, maxf(y, 10.0)); scroll.content.size = page.size; scroll.content_h = y; page.queue_redraw(); queue_redraw()
	func _draw() -> void:
		UiKit.box(self, Rect2(Vector2.ZERO, size), PanelCommon.CARD, 6, UiKit.LINE, 1)
		if page.lines.is_empty(): UiKit.label(self, Rect2(16, 20, size.x - 32, 28), "Nothing has happened yet.", 20, UiKit.DIM)
class JPage extends Control:
	var lines := []
	func _draw() -> void:
		for r in lines:
			UiKit.label(self, Rect2(8, r[0], 64, 26), r[1], 20, UiKit.FAINT)
			for i in r[2].size(): UiKit.label(self, Rect2(78, r[0] + i * 26.0, size.x - 90, 26), r[2][i], 20, Color("b7c8d2"))
