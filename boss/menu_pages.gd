class_name BossMenu
extends RefCounted
## The pages of boss mode in the menu: how the evening shall be, and what became of it. ui/main_menu.gd calls them and lends its helpers (m).

const PICTURE := "res://assets/boss/desk_menu.jpg"
static var _s := {}

## What the strip on the first page says
static func words() -> String:
	var s: Dictionary = BossMode.saved(); if not s.has("day"): return "Run the whole airport from one desk"
	var n := int(s.get("open", 0)); return "%s, %s" % [FreePlay.when_words(s.day, s.hour), "nothing open" if n == 0 else ("one incident open" if n == 1 else "%d incidents open" % n)]

static func setup(m: Node) -> void:
	m._heading("The boss table", "You run the whole airport: people, gates, machines, runways, and whatever goes wrong. You hear every channel, and you can speak on each of them.")
	if _s.is_empty(): _s = {"hour": 16.5, "season": "autumn", "weather": "fair", "traffic": 0.65, "day_speed": 1.0, "level": str(Settings.get_v("boss/level")), "first": not bool(Settings.get_v("boss/taught"))}
	if bool(Settings.get_v("boss/taught")) and _s.get("asked", false) != true: _s.first = false          # she has shown it by now
	m._setup = _s; var v: Node = m._col(84, 170, 640, 12); m._lbl(v, "How much happens at once", 15, UiKit.DIM); var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); v.add_child(row); var tiles := []; var note: Label
	for k: String in BossMode.LEVELS:
		var t := UiKit.Btn.new(BossMode.LEVELS[k][0], UiKit.Btn.NORMAL, 18, Vector2(208, 52)); t.on = _s.level == k; row.add_child(t); tiles.append([k, t])
	note = m._lbl(v, BossMode.LEVELS[_s.level][1], 16, UiKit.TEXT, false, 640)
	for q: Array in tiles: q[1].pressed.connect(func() -> void: _s.level = q[0]; Settings.set_v("boss/level", q[0]); note.text = BossMode.LEVELS[q[0]][1]; for o: Array in tiles: o[1].on = o[0] == q[0]; o[1].queue_redraw())
	m._gap(v, 2); m._row_weather(v); m._row_when(v)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 14); v.add_child(h); var tr := UiKit.Slide.new("Traffic", 0, 17); tr.lo = 0.2; tr.hi = 1.0; tr.step = 0.05; tr.value = _s.traffic; tr.fmt = func(x: float) -> String: return "about %d planes an hour" % roundi(lerpf(12.0, 60.0, x)); tr.changed.connect(func(x: float) -> void: _s.traffic = x); tr.custom_minimum_size = Vector2(420, 48); h.add_child(tr)
	var g := UiKit.Btn.new("Grace shows me the desk", UiKit.Btn.NORMAL, 16, Vector2(206, 42)); g.on = _s.first; g.pressed.connect(func() -> void: _s.first = not _s.first; _s.asked = _s.first; g.on = _s.first); h.add_child(g)
	m._gap(v, 2); m._row_time(v, _s.day_speed, func(x: float) -> void: _s.day_speed = x); m._gap(v, 10)
	var saved: Dictionary = BossMode.saved(); var b := HBoxContainer.new(); b.add_theme_constant_override("separation", 8); v.add_child(b); var go := UiKit.Btn.new("Sit down at the desk", UiKit.Btn.PRIMARY, 20, Vector2(640, 62)); go.sound = "confirm"
	if saved.has("day"):
		var c := UiKit.Btn.new("Continue", UiKit.Btn.PRIMARY, 20, Vector2(316, 62)); c.note = words(); c.sound = "confirm"; c.pressed.connect(func() -> void: resume(m)); b.add_child(c); go.kind = UiKit.Btn.NORMAL; go.custom_minimum_size.x = 316; go.note = "A new evening replaces the saved one"
	go.pressed.connect(func() -> void: BossMode.open(_s.merged({"day": Almanac.start_day(_s.season)}))); b.add_child(go); m._back("setup")
	var w: Node = m._col(800, 170, 430, 16)
	if ResourceLoader.exists(PICTURE):                       # the desk as it really looks, from the chair
		var f := TextureRect.new(); f.texture = load(PICTURE); f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; f.custom_minimum_size = Vector2(430, 242); f.clip_contents = true; w.add_child(f)
	for q: Array in [["One desk", "Twelve screens and about seventy real controls under your hands. Look down to use them, lean in to read."], ["Your people", "Fifteen of them. They have names, get tired, and tell you when they think that you are wrong."], ["Every incident is real", "It breaks something at the airport, it gets worse while you look elsewhere, and how it ends you feel for hours."], ["Take over", "One key puts you into the chair of any station. Get up, and you are back at your desk."]]:
		var c := VBoxContainer.new(); c.add_theme_constant_override("separation", 2); w.add_child(c); m._lbl(c, q[0], 19, UiKit.TEXT, true); m._lbl(c, q[1], 16, UiKit.DIM, false, 420)

static func resume(m: Node) -> void:
	var why := BossMode.resume(); if why != "": m.show_page("title"); m._lbl(m._col(84, 184, 560), why, 17, UiKit.WARN, false, 560)

## You go home: what became of the evening, and when you come back.
static func home(m: Node) -> void:
	var p := Report.new(); p.r = facts(); p.set_anchors_preset(Control.PRESET_FULL_RECT); m.page.add_child(p); m.scrim.strength = 1.6; m.scrim.queue_redraw(); m._heading("You go home", "%s. Grace has the desk until you are back." % FreePlay.when_words(Game.free.day(), Sim.hour))
	var h := HBoxContainer.new(); h.position = Vector2(84, 792); h.add_theme_constant_override("separation", 10); m.page.add_child(h)
	for o: Dictionary in Game.free.returns(): var t := UiKit.Btn.new(o.text, UiKit.Btn.NORMAL, 17, Vector2(262, 60)); t.note = o.note; t.pressed.connect(func() -> void: Game.free.come_back(o.hour)); h.add_child(t)
	var c := UiKit.Btn.new("Stay at the desk", UiKit.Btn.PRIMARY, 17, Vector2(220, 60)); c.pressed.connect(func() -> void: Game.set_paused(false)); h.add_child(c); var e := UiKit.Btn.new("Main menu", UiKit.Btn.NORMAL, 17, Vector2(180, 60)); e.note = "The evening is saved"; e.pressed.connect(func() -> void: Game.to_menu()); h.add_child(e)

static func facts() -> Dictionary:
	var b := BossMode.brain; if b == null: return {}
	var d: Dictionary = b.day.report(); var worst: Array = b.incidents.done.duplicate(); worst.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x._worst * 100 + int(x.large) * 50 > y._worst * 100 + int(y.large) * 50)
	var tired: Array = b.staff.p.values().filter(func(x: Dictionary) -> bool: return x.tired > 60.0).map(func(x: Dictionary) -> String: return x.short)
	return {"mean": b.day.mean(), "now": b.day.figures(), "count": b.after.count.duplicate(), "open": b.incidents.list.size(), "worst": worst.slice(0, 5).map(func(i: Dictionary) -> Array: return [b.clock(i.t0), i.title, _story(i), i.ending]), "landed": d.landed, "departed": d.departed, "late": d.late, "diverted": d.get("diverted", 0), "money": [b.upkeep.spent, b.upkeep.budget], "tomorrow": d.tomorrow, "tired": tired, "why": b.day.entries.filter(func(e: Dictionary) -> bool: return e.points < -1.0).size(), "trust": b.phones.trust.duplicate(), "best": d.best, "low": d.worst, "after": _once(b), "doubts": [b.voice.refused, b.voice.insisted], "minutes": b.time / 60.0}

## What one incident left behind, in one line: how long, and the mark it made
static func _story(i: Dictionary) -> String:
	var m := maxi(1, roundi((i.t1 - i.t0) / 60.0)); var long := "a minute" if m == 1 else "%d minutes" % m; var mark: String = i.get("_mark", "")
	return "Over after %s. %s." % [long, mark] if mark != "" else "Over after %s. %s" % [long, i.outcome]
## The same trouble twice is one line, with the later time
static func _once(b: BossBrain) -> Array:
	var last := {}; for a: Dictionary in b.after.list: last[a.title] = maxf(last.get(a.title, 0.0), a.until)
	var o := last.keys(); o.sort_custom(func(x: String, y: String) -> bool: return last[x] > last[y]); return o.map(func(k: String) -> Array: return [k, b.clock(last[k])])
static func grade(v: float) -> String: return "A very good evening" if v > 86.0 else ("A good evening" if v > 79.0 else ("An evening with scars" if v > 68.0 else ("A hard evening" if v > 52.0 else "It got away from you")))

class Report extends Control:
	var r := {}
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _t(x: float, y: float, w: float, s: String, sz: int, c: Color, bold := false, al := UiKit.LEFT) -> void: UiKit.label(self, Rect2(x, y, w, sz * 1.4), s, sz, c, al, bold)
	func _lines(x: float, y: float, w: float, s: String, sz: int, c: Color, most := 3) -> float:
		for l: String in UiKit.wrap(s, w, sz).slice(0, most): _t(x, y, w, l, sz, c); y += sz * 1.35
		return y
	func _draw() -> void:
		if r.is_empty(): return
		var x := 84.0; _t(x, 158, 700, BossMenu.grade(r.mean.total), 34, UiKit.TEXT, true); var y := 222.0
		for f: String in BossDay.NAME:
			var v: float = r.mean[f]; var c := UiKit.GOOD if v > 80.0 else (UiKit.ARR if v > 62.0 else UiKit.WARN); _t(x, y, 150, BossDay.NAME[f], 20, UiKit.DIM); draw_rect(Rect2(x + 130, y + 11, 250, 7), Color(1, 1, 1, 0.10)); draw_rect(Rect2(x + 130, y + 11, 250 * clampf(v / 100.0, 0, 1), 7), c); _t(x + 396, y, 60, str(roundi(v)), 22, UiKit.TEXT, true); y += 38
		y += 14; for q: Array in [["Landed", str(r.landed)], ["Departed", str(r.departed)], ["Late planes", str(r.late)], ["Money", "%d of %d thousand" % [int(r.money[0]), int(r.money[1])] if not Firm.live() else "%s for repairs" % Firm.price(r.money[0])], ["Center", _believes(r.trust.center)], ["Airlines", _believes(r.trust.airlines)]]: _t(x, y, 150, q[0], 18, UiKit.DIM); _t(x + 130, y, 330, q[1], 18, UiKit.TEXT); y += 28
		if not r.tired.is_empty(): _lines(x, y + 10, 440, "Worn out: %s." % ", ".join(PackedStringArray(r.tired)), 17, UiKit.WARN, 2)
		x = 600.0; y = 166.0; var n: Dictionary = r.count; _t(x, y, 460, "%d incidents are over" % (n.good + n.slow + n.bad), 22, UiKit.TEXT, true); y += 42; var sum := maxf(1.0, n.good + n.slow + n.bad); var a := x
		for q: Array in [["good", UiKit.GOOD, "ended well"], ["slow", UiKit.ARR, "took too long"], ["bad", UiKit.WARN, "went badly"]]: var w: float = 440.0 * n[q[0]] / sum; draw_rect(Rect2(a, y, maxf(0.0, w - 3.0), 10), q[1]); a += w
		y += 20; a = x
		for q: Array in [["good", UiKit.GOOD, "ended well"], ["slow", UiKit.ARR, "too slow"], ["bad", UiKit.WARN, "badly"]]: _t(a, y, 146, "%d %s" % [n[q[0]], q[2]], 17, q[1]); a += 150
		y += 42
		for q: Array in r.worst: _t(x, y, 60, q[0], 16, UiKit.FAINT); _t(x + 58, y, 390, q[1], 18, UiKit.TEXT, true); _t(x + 58, y + 24, 390, q[2], 16, {"good": UiKit.GOOD, "slow": UiKit.ARR, "bad": UiKit.WARN}.get(q[3], UiKit.DIM)); y += 58
		if r.worst.is_empty(): _t(x, y, 440, "Nothing has happened yet.", 18, UiKit.DIM)
		x = 1110.0; y = 166.0; _t(x, y, 420, "What you leave to the next one", 22, UiKit.TEXT, true); y += 42; var l: Array = r.after.map(func(q: Array) -> String: return "%s, until %s" % q) + r.tomorrow
		for s: String in l.slice(0, 7): draw_circle(Vector2(x + 4, y + 13), 3, UiKit.WARN); y = _lines(x + 18, y, 400, s, 17, UiKit.TEXT, 2) + 8
		if l.is_empty(): y = _lines(x, y, 420, "A tidy airport. Nothing is broken and nothing is promised.", 18, UiKit.DIM)
		y += 12; if r.best.text != "" and r.best.points > 0.0: y = _lines(x, y, 420, "Best: %s." % str(r.best.text).trim_suffix("."), 17, UiKit.GOOD, 2)
		if r.low.text != "" and r.low.points < 0.0: y = _lines(x, y, 420, "What cost most: %s." % str(r.low.text).trim_suffix("."), 17, UiKit.WARN, 2)
	func _believes(v: float) -> String: return "believe you" if v > 70.0 else ("are polite" if v > 45.0 else ("are getting short with you" if v > 25.0 else "do not trust you"))
