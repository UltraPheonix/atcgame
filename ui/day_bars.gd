extends Control
## The airport so far: landings and takeoffs of the last 24 clock hours as bars, and the last days in a list. figures from core/freeplay.gd.
var figures := {}

func _draw() -> void:
	var l: Array = figures.get("hours", []).slice(-23); var now: Dictionary = figures.get("now", {}).duplicate(); now.h = int(Sim.hour); l.append(now)
	var top := 1; for e in l: top = maxi(top, int(e.get("landed", 0)) + int(e.get("departed", 0)))
	var w := size.x / 24.0; var h := 210.0; var base := 40.0 + h
	UiKit.label(self, Rect2(0, 0, 700, 26), "Planes by the hour, the last 24 hours", 17, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(size.x - 420, 0, 200, 26), "Landings", 16, UiKit.ARR, UiKit.RIGHT); UiKit.label(self, Rect2(size.x - 200, 0, 200, 26), "Takeoffs", 16, UiKit.DEP, UiKit.RIGHT)
	for i in l.size():
		var e: Dictionary = l[i]; var x := (24 - l.size() + i) * w; var a := h * float(e.get("landed", 0)) / top; var d := h * float(e.get("departed", 0)) / top; var k := 0.45 if e.get("away", false) else 1.0
		draw_rect(Rect2(x + 4, base - a, w - 8, a), Color(UiKit.ARR, 0.85 * k)); draw_rect(Rect2(x + 4, base - a - d, w - 8, d), Color(UiKit.DEP, 0.85 * k))
		if int(e.h) % 3 == 0 or i == l.size() - 1: UiKit.label(self, Rect2(x - 10, base + 6, w + 20, 22), "now" if i == l.size() - 1 else "%02d" % int(e.h), 15, UiKit.DIM, UiKit.CENTER, false, true)
		var n := int(e.get("landed", 0)) + int(e.get("departed", 0)); if n > 0: UiKit.label(self, Rect2(x - 6, base - a - d - 21, w + 12, 20), str(n), 14, UiKit.DIM, UiKit.CENTER, false, true)
	draw_line(Vector2(0, base), Vector2(size.x, base), UiKit.LINE2)
	var y := base + 58.0; var cols := [[0, "Day"], [330, "Landings"], [470, "Takeoffs"], [610, "Go-arounds"], [770, "Goals"], [930, "Your points"]]
	for c in cols: UiKit.label(self, Rect2(c[0], y, 300 if c[0] == 0 else 110, 24), c[1], 15, UiKit.DIM, UiKit.LEFT if c[0] == 0 else UiKit.RIGHT)
	y += 30.0; var rows: Array = figures.get("days", []).slice(-6); rows.append(figures.get("today", {}).merged({"day": figures.get("day", 0), "now": true}, true)); rows.reverse()
	for r in rows:
		draw_line(Vector2(0, y - 2), Vector2(1040, y - 2), UiKit.LINE); var goals := "%d of %d" % [int(r.get("goals", 0)), int(r.get("goals_of", 0))] if int(r.get("goals_of", 0)) > 0 else "-"
		var cells := ["Today" if r.has("now") else Almanac.date_words(int(r.day)), str(int(r.get("landed", 0))), str(int(r.get("departed", 0))), str(int(r.get("go_arounds", 0))), goals, str(int(r.get("points", 0)))]
		for i in cols.size(): UiKit.label(self, Rect2(cols[i][0], y, 300 if i == 0 else 110, 32), cells[i], 18, UiKit.TEXT, UiKit.LEFT if i == 0 else UiKit.RIGHT, i == 0, i > 0)
		y += 36.0
