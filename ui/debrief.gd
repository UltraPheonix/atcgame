extends Control
## The end of a normal shift: calm, over the best moments of it, replayed from the tape. Grade with its reasons, goals, streak, and one thing to try next time.
##   Debrief.new().setup(report, inquiry, {title, record, first}) ; signals again, menu
## Everything it says comes from the report; the words live in the static functions at the bottom, so they can be tested without a screen.
const Ink := preload("res://inquiry/ink.gd")
const Sheet := preload("res://inquiry/sheet.gd")
const X := 84.0
const W1 := 420.0
const X2 := 568.0
const W2 := 380.0
const GRADES := [[97.0, "A+"], [92.0, "A"], [87.0, "A-"], [82.0, "B+"], [76.0, "B"], [70.0, "C+"], [62.0, "C"], [50.0, "D"]]

const FAIR := {"clearance": 45.0, "pushback": 90.0, "taxi": 60.0, "taxi in": 60.0, "takeoff": 180.0, "crossing": 90.0, "landing": 40.0, "check-in": 30.0} ## seconds a pilot waits without complaining

signal again
signal menu

var r := {}
var host                           ## inquiry.gd or null
var o := {}
var blocks: Array = []             ## parts of the page, shown one after the other
var clips: Array = []
var _cover: ColorRect
var _shown := -1
var _next := -1
var _c := 0.0
var _t := 0.0
var _out := false
var _chips: HBoxContainer
var _cap: Ink
var _said := ""
var _said_t := 0.0

func setup(report: Dictionary, inquiry, opts := {}) -> Control:
	r = report; host = inquiry; o = opts
	return self

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new(); _cover.color = Color(0.008, 0.014, 0.021, 0.0); _cover.set_anchors_preset(Control.PRESET_FULL_RECT); _cover.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_cover)
	var sc := Shade.new(); sc.set_anchors_preset(Control.PRESET_FULL_RECT); sc.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(sc)
	if host != null: clips = pick_clips(host.recorder.clips); host.stage.moved.connect(_on_moved)
	_write()
	_next = 0 if not clips.is_empty() else -1
	resized.connect(_place); _place()

func _exit_tree() -> void:
	if host != null and is_instance_valid(host):
		if host.stage.moved.is_connected(_on_moved): host.stage.moved.disconnect(_on_moved)
		host.hide_clip()

class Shade extends Control: ## dark on the left where the words are, open sky on the right
	func _draw() -> void:
		var c := Color(0.010, 0.019, 0.030); var a := size.x * 0.40; var b := size.x * 0.80
		_q(0, a, Color(c, 0.90), Color(c, 0.80)); _q(a, b, Color(c, 0.80), Color(c, 0.0))
		draw_polygon(PackedVector2Array([Vector2(0, size.y - 210), Vector2(size.x, size.y - 210), size, Vector2(0, size.y)]), PackedColorArray([Color(c, 0), Color(c, 0), Color(c, 0.72), Color(c, 0.5)]))
	func _q(x0: float, x1: float, p: Color, q: Color) -> void:
		draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]), PackedColorArray([p, q, q, p]))

func _block(x: float, y: float, w: float) -> Ink:
	var i := Ink.new(); i.position = Vector2(x, y); i.size = Vector2(w, 10); i.mouse_filter = Control.MOUSE_FILTER_IGNORE; i.modulate.a = 0.0; add_child(i); blocks.append(i); return i

func _btn(text: String, kind: int, w: float, f: Callable, key := "") -> UiKit.Btn:
	var b := UiKit.Btn.new(text, kind, 18, Vector2(w, 52)); b.key = key; b.pressed.connect(f); return b

func _write() -> void:
	var crash: bool = r.get("crashed", false); var head := headline(r)
	var a := _block(X, 52, 860)
	a.para(0, 860, str(o.get("title", "")) + span_text(r), 17, UiKit.DIM); a.y += 4.0
	a.para(0, 860, head[0], 38, UiKit.TEXT, true, 1.25)
	if o.has("farewell"): head[1] = o.farewell
	if head[1] != "": a.y += 4.0; a.para(0, 800, head[1], 19, Color("b9cad3"))
	a.finish_page()
	var top := 52.0 + a.y + 34.0
	# grade and why
	var g := _block(X, top, W1); var col := grade_color(str(r.get("grade", "-")))
	if crash:
		g.para(0, W1, "What it came to", 17, UiKit.DIM); g.y += 8.0
		var f: Dictionary = r.get("inquiry", {})
		if not f.is_empty():
			g.para(0, W1, f.verdict, 21, UiKit.TEXT, false, 1.4); g.y += 16.0
			for l in [["Cost", Sheet.money(f.cost.money)], ["Reputation", "%.1f" % f.cost.reputation]]: g.put(0, 0, l[0], 18, UiKit.DIM); g.put(W1, 0, l[1], 18, UiKit.TEXT, true, true, true); g.y += 32.0
	else:
		var gw := g.put(-6, -26, str(r.get("grade", "-")), 118, col, true)
		g.put(gw + 18, 26, "%d of 100" % roundi(r.get("percent", 0.0)), 24, UiKit.TEXT, true)
		g.put(gw + 18, 60, points_text(r, o.get("record", false), o.get("first", false)), 17, UiKit.DIM); g.y += 122.0
	g.y += 12.0
	for row in reasons(r):
		var v: float = row[1]; var c := UiKit.GOOD if v >= 90.0 else (UiKit.TEXT if v >= 75.0 else (UiKit.WARN if v >= 50.0 else UiKit.ALERT))
		g.put(0, 0, row[0], 18, UiKit.TEXT, true); g.put(W1, 0, str(roundi(v)), 18, c, true, true, true); g.y += 30.0
		g.rect(Rect2(0, g.y, W1, 4), UiKit.LINE, 2); g.rect(Rect2(0, g.y, maxf(W1 * v / 100.0, 3.0), 4), Color(c, 0.9), 2); g.y += 10.0
		g.para(0, W1, row[2], 16, UiKit.DIM, false, 1.4); g.y += 16.0
	g.finish_page(); _logbook(top + g.y + 20.0)
	# goals, streak, traffic
	var b := _block(X2, top, W2)
	var goals: Array = r.get("goals", [])
	if not goals.is_empty():
		b.para(0, W2, "Goals", 18, UiKit.TEXT, true); b.y += 8.0
		for q in goals:
			var p := Vector2(12, b.y + 13)
			if q.done: b.dot(p, 12.0, Color(UiKit.GOOD, 0.18)); b.glyph("tick", p, 6.0, UiKit.GOOD)
			else: b.dot(p, 10.5, UiKit.FAINT, 2.0)
			var y0 := b.y; b.para(38, W2 - 38 - 78, q.text, 17, UiKit.TEXT if q.done else Color("a9bcc6")); var y1 := b.y; b.y = y0; b.put(W2, 0, str(q.get("now", "")), 16, UiKit.GOOD if q.done else UiKit.DIM, false, false, true); b.y = y1 + 11.0
		b.y += 16.0
	var st := int(r.get("best_streak", 0))
	b.para(0, W2, "Best streak", 18, UiKit.TEXT, true); b.y += 6.0
	b.para(0, W2, streak_text(st), 17, UiKit.DIM if st < 5 else Color("a9bcc6"))
	if st > 0:
		b.y += 8.0
		var n := mini(st, 30); for i in n: b.dot(Vector2(5 + i * 12.4, b.y + 5), 4.2, Color(UiKit.ACCENT, lerpf(0.35, 1.0, float(i + 1) / n)))
		b.y += 14.0
	b.y += 24.0
	for l in facts(r): b.put(0, 0, l[0], 17, UiKit.DIM); b.put(W2, 0, l[1], 17, UiKit.TEXT, false, false, true); b.y += 28.0
	b.finish_page()
	# one tip
	var t := _block(X2, top + b.y + 22.0, W2); var tp: String = str(r.get("logbook", {}).get("hint", "")) if not r.get("crashed", false) else ""; if tp == "": tp = tip(r)      # what several shifts say counts more
	var near := almost(r); var y2 := 16.0
	t.y = y2; t.para(20, W2 - 40, "For next time", 16, UiKit.ACCENT, true); t.y += 3.0; t.para(20, W2 - 40, tp, 18, UiKit.TEXT, false, 1.42)
	if near != "": t.y += 9.0; t.para(20, W2 - 40, near, 16, Color("a9bcc6"))
	t.y += 16.0; t.rect(Rect2(0, 0, W2, t.y), Color(UiKit.RAISED, 0.78), 7, Color(UiKit.LINE2, 0.7), true); t.finish_page()
	# buttons
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); h.modulate.a = 0.0; add_child(h); blocks.append(h); h.set_meta("foot", true)
	for w in o.get("ways", []): var k := _btn(w.text, UiKit.Btn.PRIMARY if w.text == "Carry on" else UiKit.Btn.NORMAL, UiKit.width(w.text, 18) + 44.0, _go_way.bind(w.do)); h.add_child(k)      # endless play: when to come back
	if not o.has("ways"): h.add_child(_btn(o.get("again", "Work it again"), UiKit.Btn.PRIMARY, 200 if not o.has("again") else 260, func(): _leave_with(again)))
	if crash and host != null and not host.finding.is_empty(): h.add_child(_btn("See the investigation again", UiKit.Btn.NORMAL, 290, func(): visible = false; host.review()))   # a new page comes when it is closed
	h.add_child(_btn("Main menu", UiKit.Btn.NORMAL, 160, func(): _leave_with(menu)))
	# the clips
	if not clips.is_empty():
		_cap = Ink.new(); _cap.mouse_filter = Control.MOUSE_FILTER_IGNORE; _cap.size = Vector2(560, 10); add_child(_cap)
		_chips = HBoxContainer.new(); _chips.add_theme_constant_override("separation", 6); _chips.alignment = BoxContainer.ALIGNMENT_END; _chips.modulate.a = 0.0; add_child(_chips); blocks.append(_chips)
		for i in clips.size():
			var c := UiKit.Btn.new(clip_name(clips, i), UiKit.Btn.NORMAL, 15, Vector2(0, 38)); c.custom_minimum_size.x = UiKit.width(c.text, 15) + 34.0; c.pressed.connect(func(): _next = c.get_index() if c.get_index() != _shown else -1); _chips.add_child(c)

## Hours, rating and personal bests (life/logbook.gd), as far as there is room above the buttons.
func _logbook(y: float) -> void:
	var l: Dictionary = r.get("logbook", {}); if l.is_empty(): return
	var b := _block(X, y, W1); b.para(0, W1, "Your logbook", 18, UiKit.TEXT, true); b.y += 6.0
	for x in l.rows: b.put(0, 0, x[0], 17, UiKit.DIM); b.put(W1, 0, x[1], 17, UiKit.TEXT, false, false, true); b.y += 26.0
	for t in l.news.slice(0, clampi(7 - l.rows.size(), 1, 4)): b.para(0, W1, t, 16, UiKit.GOOD, false, 1.35); b.y += 3.0
	b.finish_page()
func _go_way(does: Callable) -> void:
	if host != null: host.hide_clip()
	does.call()

func _leave_with(s: Signal) -> void:
	if host != null: host.hide_clip()
	s.emit()

func _place() -> void:
	for b in blocks: if b.has_meta("foot"): b.position = Vector2(X, size.y - 84)
	if _chips != null: _chips.size = Vector2(620, 38); _chips.position = Vector2(size.x - 40 - 620, size.y - 76 - (64.0 if o.has("ways") else 0.0))
	_caption()

func _caption() -> void:
	if _cap == null or _shown < 0: return
	var c: Dictionary = clips[_shown]; _cap.clear(); var w := 560.0
	var words := UiKit.wrap(c.text, w, 17); var said := UiKit.wrap(_said, w, 16) if _said != "" else PackedStringArray()
	_cap.put(w, 0, "%s, %s" % [clip_name(clips, _shown), UiKit.clock(c.hour)], 16, UiKit.ACCENT, true, false, true); _cap.y += 27.0
	_cap.put(w, 0, c.title, 25, UiKit.TEXT, true, false, true); _cap.y += 38.0
	for l in words: _cap.put(w, 0, l, 17, Color("c3d2da"), false, false, true); _cap.y += 25.0
	for l in said: _cap.put(w, 0, l, 16, Color("8fb8c8"), false, false, true); _cap.y += 23.0
	_cap.finish_page(); _cap.position = Vector2(size.x - 40 - w, size.y - 94 - _cap.y - (64.0 if o.has("ways") else 0.0))

func _process(d: float) -> void:
	_t += d
	for i in blocks.size():
		var want := smoothstep(0.35 + i * 0.22, 1.1 + i * 0.22, _t)
		if blocks[i].modulate.a < want: blocks[i].modulate.a = want
	if clips.is_empty(): _cover.color.a = move_toward(_cover.color.a, 0.0, d); return
	if host.busy(): return # the investigation has the stage
	if _said != "":
		_said_t -= d
		if _said_t <= 0.0: _said = ""; _caption()
	if _next >= 0: # dip to dark, change the clip, come back
		_c = move_toward(_c, 1.0, d * 1.9); _cap.modulate.a = 1.0 - _c
		if _c >= 1.0:
			if host.show_clip(clips[_next]): _shown = _next
			else: clips.remove_at(_next); var gone := _chips.get_child(_next); _chips.remove_child(gone); gone.queue_free(); _shown = -1; _next = 0 if not clips.is_empty() else -1; return
			_next = -1; _said = ""; _caption()
			for i in _chips.get_child_count(): _chips.get_child(i).on = i == _shown
	else:
		_c = move_toward(_c, 0.0, d * 0.9); _cap.modulate.a = 1.0 - _c
		if _shown >= 0 and host.stage.is_open and host.stage.t >= host.stage.stop_at - 0.55: _next = (_shown + 1) % clips.size()
	_cover.color.a = smoothstep(0.0, 1.0, _c)

func _on_moved(from: float, to: float) -> void:
	if _shown < 0 or host.busy(): return
	for e in clips[_shown].rec.events:
		if e.kind == "radio" and e.t > from and e.t <= to and e.text != "": _said = "%s: %s" % [e.cs if e.from == "PILOT" else ("You" if e.player else UiKit.pos_name(e.pos)), e.text]; _said_t = maxf(e.dur, 3.0); _caption()

# ================================================================== words
static func pick_clips(all: Array) -> Array:
	var good := all.filter(func(c): return c.kind == "best"); good.sort_custom(func(x, y): return x.score > y.score)
	var close := all.filter(func(c): return c.kind == "closest"); close.sort_custom(func(x, y): return x.score > y.score)
	var out := good.slice(0, 1); out.append_array(close.slice(0, 1))
	for c in good.slice(1): if out.size() < 4 and not out.any(func(x): return x.focus == c.focus): out.append(c)
	return out

static func clip_name(list: Array, i: int) -> String:
	if list[i].kind == "closest": return "Closest call"
	return "Best moment" if i == 0 else "Also today"

static func grade_color(g: String) -> Color:
	return {"A": UiKit.GOOD, "B": Color("a5d68a"), "C": UiKit.WARN, "D": UiKit.WARN}.get(g.left(1), UiKit.ALERT)

static func span_text(rep: Dictionary) -> String:
	var m: float = rep.get("minutes", 0.0); var c: Dictionary = rep.get("config", {}); var h := float(rep.get("clock_from", c.get("hour", 9.0)))
	return ", %s to %s" % [UiKit.clock(h), UiKit.clock(rep.get("clock_to", h + m / 60.0))] if m > 0.5 else ""

## [big line, small line]
static func headline(rep: Dictionary) -> Array:
	var s := str(rep.get("summary", "The shift is over."))
	if rep.get("crashed", false): return ["The shift ended in an accident.", ""]
	var i := s.find(". ")
	if i > 0 and i < 60: return [s.left(i + 1), s.substr(i + 2)]
	i = s.find(": ")
	if i > 0 and i < 40: return [s.left(i) + ".", s.substr(i + 2, 1).to_upper() + s.substr(i + 3)]
	i = s.find(", ")
	if i > 0 and s.length() > 48: return [s.left(i) + ".", s.substr(i + 2, 1).to_upper() + s.substr(i + 3)]
	return [s, ""]

static func points_text(rep: Dictionary, record: bool, first: bool) -> String:
	var p := int(rep.get("points", 0)); var s := Sheet.money(p).replace("$", "") + (" points" if absi(p) != 1 else " point")
	return s + (", your best so far" if record and p > 0 and not first else "")

static func _n(k: int, one: String, many: String) -> String:
	return "one " + one if k == 1 else ("%d " % k) + many

static func _list(parts: Array) -> String:
	if parts.is_empty(): return ""
	var s: String = ", ".join(parts.slice(0, -1)) + (" and " if parts.size() > 1 else "") + parts[-1]
	return s.left(1).to_upper() + s.substr(1) + "."

## [[name, 0..100, why], ...]
static func reasons(rep: Dictionary) -> Array:
	var c: Dictionary = rep.get("counts", {}); var out := []; var s := []
	if rep.get("crashed", false): return []
	if c.get("incursions", 0) > 0: s.append(_n(c.incursions, "runway conflict", "runway conflicts"))
	if c.get("losses", 0) > 0: s.append(_n(c.losses, "pair too close together", "pairs too close together"))
	if c.get("wake", 0) > 0: s.append(_n(c.wake, "plane too near the wake of another", "planes too near the wake of another"))
	if c.get("low_altitude", 0) > 0: s.append(_n(c.low_altitude, "plane sent too low", "planes sent too low"))
	out.append(["Safety", rep.get("safety", 0.0), _list(s) if not s.is_empty() else "Nobody came closer than the rules allow."])
	s = []; var wait := float(rep.get("average_wait", 0.0))
	if c.get("go_arounds", 0) > 0: s.append(_n(c.go_arounds, "go-around", "go-arounds"))
	if c.get("unanswered", 0) > 0: s.append(_n(c.unanswered, "call had to be repeated", "calls had to be repeated"))
	out.append(["Service", rep.get("service", 0.0), ("Pilots waited %d seconds on average." % roundi(wait) if wait >= 1.0 else "Nobody had to wait.") + "".join(s.map(func(x): return " " + _list([x])))])
	s = []
	if c.get("wrong_clearances", 0) > 0: s.append(_n(c.wrong_clearances, "clearance with a mistake in it", "clearances with a mistake in them"))
	if c.get("readbacks_missed", 0) > 0: s.append(_n(c.readbacks_missed, "wrong readback not noticed", "wrong readbacks not noticed"))
	if c.get("early_handoffs", 0) > 0: s.append(_n(c.early_handoffs, "plane handed over too early", "planes handed over too early"))
	var caught := int(c.get("readbacks_caught", 0))
	out.append(["Accuracy", rep.get("accuracy", 0.0), _list(s) if not s.is_empty() else ("Every instruction was right, and you caught %s." % _n(caught, "wrong readback", "wrong readbacks") if caught > 0 else "Every instruction was right the first time.")])
	return out

static func facts(rep: Dictionary) -> Array:
	return [["Landings", str(int(rep.get("landed", 0)))], ["Takeoffs", str(int(rep.get("departed", 0)))]]

static func streak_text(n: int) -> String:
	if n <= 0: return "No clean calls in a row yet."
	return "One clean call" if n == 1 else "%d clean calls in a row" % n

## The one thing that would have helped most.
static func tip(rep: Dictionary) -> String:
	var c: Dictionary = rep.get("counts", {}); var f: Dictionary = rep.get("inquiry", {})
	if rep.get("crashed", false): return f.lesson if str(f.get("lesson", "")) != "" else "Before every runway clearance, look at the runway and at the final."
	if held_back(rep): return "The grade stops at %d until you have done three jobs, a landing or a takeoff for example. Stay a little longer." % roundi(rep.percent)
	var lost := [[(100.0 - float(rep.get("safety", 100.0))) * 0.5, "safety"], [(100.0 - float(rep.get("service", 100.0))) * 0.3, "service"], [(100.0 - float(rep.get("accuracy", 100.0))) * 0.2, "accuracy"]]
	lost.sort_custom(func(x, y): return x[0] > y[0])
	if lost[0][0] >= 1.0:
		match lost[0][1]:
			"safety":
				if c.get("incursions", 0) > 0: return "One plane on a runway at a time. Look at the runway and at the final before you say cleared."
				if c.get("losses", 0) > 0: return "When two planes are about to cross, give one of them another height first and turn it afterwards."
				if c.get("wake", 0) > 0: return "Behind a heavy, count two minutes before the next takeoff, or use the time to let others cross."
				return "Check the height on the map before you send somebody down."
			"service":
				if c.get("go_arounds", 0) > 0 and c.get("go_arounds", 0) * 7.0 >= (100.0 - float(rep.get("service", 100.0))) * 0.4: return "Most go-arounds start four miles out. If the runway is not free by then, slow the next arrival or hold the takeoff."
				var worst := ""; var x := 0.0; var over := 1.0; var d: Dictionary = rep.get("delays", {})
				for k in d: if d[k].longest / float(FAIR.get(k, 60.0)) > over and d[k].count > 0: x = d[k].longest; over = x / float(FAIR.get(k, 60.0)); worst = k
				if worst != "": return "The longest wait was %d seconds, for %s. Press F after every call, it takes you to the most urgent caller." % [roundi(x), worst]
				return "Press F after every call, it takes you to the most urgent caller. Even \"stand by\" keeps a pilot calm."
			"accuracy":
				if c.get("readbacks_missed", 0) * 9.0 >= float(c.get("wrong_clearances", 0)) / maxf(c.get("clearances", 1), 1.0) * 120.0 and c.get("readbacks_missed", 0) > 0: return "Read along while the pilot repeats your words. If one number differs, touch \"Correct the readback\" at once."
				if c.get("wrong_clearances", 0) > 0: return "Compare the flight plan with the strip before you read out a clearance: route, height, code."
				return "Keep a plane until it has done what you asked, then send it to the next frequency."
	for g in rep.get("goals", []): if not g.done and g.near >= 0.6: return goal_tip(g)
	if float(rep.get("percent", 0.0)) >= 92.0: return "This traffic suits you. Try a busier hour, or take a second desk."
	return "Have the next instruction ready before the pilot calls. It turns a good shift into a quick one."

static func goal_tip(g: Dictionary) -> String:
	match str(g.get("id", "")):
		"landings", "movements": return "Use the gap behind every landing: line the next one up while the runway is being cleared."
		"streak": return "A streak ends with the first wrong or missing word. Take one second more before you transmit."
		"wait": return "Press F after every call, it takes you to the most urgent caller."
		"calm": return "Look four miles out. If the runway will not be free, slow that arrival now."
		"quiet": return "Give another height before you turn two planes towards each other."
	return "You were close: %s." % (str(g.text).left(1).to_lower() + str(g.text).substr(1))

## The three parts are worth more than the grade: too little happened for a better one (sim/score.gd).
static func held_back(rep: Dictionary) -> bool:
	return int(rep.get("handled", 3)) < 3 and float(rep.get("safety", 0.0)) * 0.5 + float(rep.get("service", 0.0)) * 0.3 + float(rep.get("accuracy", 0.0)) * 0.2 > float(rep.get("percent", 0.0)) + 0.5

## What was almost within reach.
static func almost(rep: Dictionary) -> String:
	if rep.get("crashed", false): return ""
	for g in rep.get("goals", []):
		if g.done or g.near < 0.7 or not g.get("now", "").contains(" of "): continue
		var p: PackedStringArray = str(g.now).split(" of "); var d := int(p[1]) - int(p[0])
		if d > 0 and d <= 4: return "%s short of a goal: %s." % ["Only one" if d == 1 else "Only %d" % d, str(g.text).left(1).to_lower() + str(g.text).substr(1)]
	var pc := float(rep.get("percent", 0.0)); var up := []
	for q in GRADES: if q[0] > pc: up = q
	if not up.is_empty() and up[0] - pc <= 3.0 and not held_back(rep): return "%.1f points more would have been %s %s." % [up[0] - pc, "an" if up[1].left(1) == "A" else "a", up[1]]
	return ""
