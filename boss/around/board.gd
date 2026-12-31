class_name BossBoard
extends RefCounted
## What the big screens of the building tell on an evening with a boss, live from the brain: what is open, who is where. Drawn by the screens that hang there (briefing wall,
## status wall, journal); without a boss they show what they always show.

static func b() -> BossBrain: return BossMode.brain
static func on() -> bool: return BossMode.brain != null

## [colour, title, state, place] of everything open, the worst on top
static func incidents(most := 6) -> Array:
	var o := []; var l: Array = b().incidents.open().duplicate(); l.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return _rank(p) < _rank(q))
	for i: Dictionary in l.slice(0, most): o.append([UiKit.ALERT if i.level == "danger" else (UiKit.WARN if i.waits == "you" else UiKit.ACCENT), b().incidents.called(i), str(i.status), BossBrain.up(b().w.spot(i.place))])
	return o
static func _rank(i: Dictionary) -> float: return (0.0 if i.level == "danger" else (1000.0 if i.waits == "you" else 2000.0)) + float(i.id) * 0.01
static func count() -> int: return b().incidents.open().size()

## Everybody who is on duty: {id, name, place, doing, state, tired}
static func people() -> Array:
	var o := []
	for id: String in b().staff.p:
		var x: Dictionary = b().staff.p[id]; if x.state in ["away", "aside"]: continue
		var to: String = b().place_name(x.place); var doing: String = str(x.doing) if str(x.doing) != "" else ("On a break" if x.state == "break" else ("At the desk" if x.desk != "" else "Ready")); if x.state == "way" and x.way_s > 0.0: doing = "On the way, there in %s" % UiKit.mmss(maxf(0.0, x.left_s))
		o.append({"id": id, "name": str(x.name), "place": to, "doing": BossBrain.up(doing), "state": x.state, "lv": String(BossCrew.floor_of(x.place)), "way": x.state == "way" and x.way_s > 0.0, "work": x.state == "work" and x.desk == "", "break": x.state == "break"})
	return o
static func color(p: Dictionary) -> Color: return UiKit.WARN if p.work else (UiKit.ACCENT if p.way else (UiKit.FAINT if p["break"] else UiKit.GOOD))

## The two cards at the bottom of the briefing wall
static func open_card(c: PanelCommon, r: Rect2) -> void:
	var l := incidents(5); var n := count(); var y := r.position.y + 72.0
	if l.is_empty(): UiKit.label(c, Rect2(r.position + Vector2(24, 150), Vector2(r.size.x - 48, 60)), "Nothing is open. Use the minute.", 30, UiKit.GOOD, UiKit.CENTER); return
	for q: Array in l: c.draw_rect(Rect2(r.position.x + 24, y + 4, 6, 54), q[0]); UiKit.label(c, Rect2(r.position.x + 48, y, r.size.x - 400, 34), q[1], 26, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(c, Rect2(r.end.x - 350, y, 326, 34), q[3], 20, UiKit.DIM, UiKit.RIGHT); UiKit.label(c, Rect2(r.position.x + 48, y + 32, r.size.x - 80, 28), q[2], 21, q[0] if q[0] != UiKit.ACCENT else UiKit.DIM); y += 70.0
	if n > l.size(): UiKit.label(c, Rect2(r.end.x - 300, r.position.y + 12, 276, 44), "and %d more" % (n - l.size()), 22, UiKit.DIM, UiKit.RIGHT)
static func people_card(c: PanelCommon, r: Rect2) -> void:
	var l := people(); var half := ceili(l.size() / 2.0); var w := (r.size.x - 48.0) / 2.0; var h := minf(44.0, (r.size.y - 82.0) / maxf(1.0, half))
	for i in l.size():
		var q: Dictionary = l[i]; var x := r.position.x + 24.0 + (i / half) * w; var y := r.position.y + 68.0 + (i % half) * h; c.lamp(c, Vector2(x + 8, y + h * 0.5), 6, color(q), not q["break"])
		UiKit.label(c, Rect2(x + 26, y, 176, h), q.name, 20, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(c, Rect2(x + 200, y, w - 214, h), q.place, 19, UiKit.ACCENT if q.way else UiKit.DIM)

## Names on the floors of the cut through the tower (status wall)
static func on_floor(c: PanelCommon, lv: String, r: Rect2) -> void:
	var l := people().filter(func(p: Dictionary) -> bool: return p.lv == lv); var x := r.end.x - 10.0
	for q: Dictionary in l:
		var t: String = q.name.get_slice(" ", 0); var w := UiKit.width(t, 19, true) + 34.0; x -= w + 6.0; var k := Rect2(x, r.position.y + r.size.y - 36.0, w, 28); UiKit.box(c, k, Color(color(q), 0.14), 14, Color(color(q), 0.8), 1); c.draw_circle(Vector2(k.position.x + 13, k.get_center().y), 4.0, color(q), true, -1.0, true); UiKit.label(c, Rect2(k.position + Vector2(23, 0), Vector2(w - 26, 28)), t, 19, UiKit.TEXT, UiKit.LEFT, true)

## Lines for the journal on the wall: {hour, text, col, who}
static func journal(n: int) -> Array:
	return b().events.slice(-n).map(func(e: Dictionary) -> Dictionary: return {"hour": Sim.clock_at(Sim.time + e.t - b().time) if Sim.has_method("clock_at") else Sim.hour, "text": e.text, "col": {"bad": UiKit.ALERT, "danger": UiKit.ALERT, "warn": UiKit.WARN}.get(e.level, UiKit.ACCENT), "who": "Boss desk"})

# ------------------------------------------------------------------ the status screens send the people of the brain, nobody else
static func _for(l: Dictionary) -> Dictionary:
	for i: Dictionary in b().incidents.open(): if TowerWorks.SPEAKS.get(i.kind, "") == l.id or BossSystems.LINE.get(i.get("system", ""), "") == l.id: return i
	return {}
static func can_send(l: Dictionary) -> bool: var i := _for(l); return not i.is_empty() and i.waits == "you" and _best(i) != ""
static func _best(i: Dictionary) -> String:
	for c: Dictionary in b().incidents.who_can(i.id): if c.get("ok", true) and not b().staff.busy(c.id): return c.id
	return ""
## s until he is there, -1 = nobody
static func send(l: Dictionary) -> float:
	var i := _for(l); if i.is_empty(): return -1.0
	var who := _best(i); if who == "" or not b().staff.send(who, i.id).get("ok", false): return -1.0
	return float(b().staff.p[who].left_s)
## {left}: somebody is on the way to it
static func who(l: Dictionary) -> Dictionary:
	var i := _for(l); if i.is_empty(): return {}
	for t: Dictionary in i.tasks: if t.state in ["going", "working"]: return {"left": b().staff.p[t.who].left_s if t.state == "going" else 0.0, "who": b().staff.p[t.who].name.get_slice(" ", 0), "there": t.state == "working"}
	return {}
