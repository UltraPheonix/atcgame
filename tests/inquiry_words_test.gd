extends RefCounted
## The debrief and the finding page on paper: right words for all kinds of shifts, nothing longer than its line, nothing below the buttons.
const Debrief := preload("res://ui/debrief.gd")
const Sheet := preload("res://inquiry/sheet.gd")
const StageT := preload("res://tests/inquiry_stage_test.gd")
const Goals := preload("res://inquiry/goals.gd")
var out := []

static func report(o := {}, counts := {}) -> Dictionary:
	var n := {"clearances": 6, "wrong_clearances": 0, "handoffs": 5, "early_handoffs": 0, "losses": 0, "wake": 0, "incursions": 0, "go_arounds": 0, "readbacks_missed": 0, "readbacks_caught": 0, "unanswered": 0, "low_altitude": 0, "crashes": 0}
	n.merge(counts, true)
	var r := {"grade": "A", "percent": 94.0, "points": 3420, "minutes": 30.0, "safety": 100.0, "service": 88.0, "accuracy": 92.0, "landed": 11, "departed": 9, "average_wait": 14.0, "best_streak": 14, "counts": n, "delays": {"takeoff": {"count": 6, "average": 40.0, "longest": 95.0}, "taxi in": {"count": 3, "average": 40.0, "longest": 82.0}},
		"summary": "A clean, brisk shift. The next controller finds a tidy board.", "config": {"hour": 17.1}, "moments": [], "title": "Evening rush",
		"goals": [{"id": "landings", "text": "8 landings in 20 minutes", "done": true, "now": "8 of 8", "near": 1.0}, {"id": "calm", "text": "No go-arounds", "done": true, "now": "None", "near": 1.0}, {"id": "streak", "text": "15 clean calls in a row", "done": false, "now": "14 of 15", "near": 0.93}]}
	r.merge(o, true)
	return r

func ok(b: bool, what: String) -> void:
	if not b: out.append(what)

func inside(ink, w: float, name_: String) -> void:
	for op in ink.ops:
		if op[0] != "t": continue
		var x: float = op[1].x; var end := x + UiKit.width(op[2], op[3], op[5], op[6])
		if x < -8.0 or end > w + 1.0: out.append("%s: '%s' runs from %d to %d of %d" % [name_, op[2], x, end, w])
	for i in ink.ops.size(): for j in range(i + 1, ink.ops.size()): # no two texts on top of each other
		var p: Array = ink.ops[i]; var q: Array = ink.ops[j]
		if p[0] != "t" or q[0] != "t" or absf(p[1].y - q[1].y) > 10.0: continue
		var a0: float = p[1].x; var a1 := a0 + UiKit.width(p[2], p[3], p[5], p[6]); var b0: float = q[1].x; var b1 := b0 + UiKit.width(q[2], q[3], q[5], q[6])
		if a0 < b1 - 1.0 and b0 < a1 - 1.0: out.append("%s: '%s' and '%s' overlap" % [name_, p[2], q[2]])

func run() -> Array:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame
	var cases := {
		"good": report(),
		"quiet": report({"points": 0, "best_streak": 0, "average_wait": 0.0, "goals": [], "percent": 75.0, "grade": "C+", "summary": "A short stint: not much passed through your hands."}),
		"rough": report({"grade": "C-", "percent": 58.0, "points": -1240, "safety": 40.0, "service": 35.0, "accuracy": 55.0, "average_wait": 73.0, "best_streak": 41, "summary": "Traffic moved, but a runway was not protected. That comes before everything else."},
			{"losses": 2, "wake": 1, "incursions": 1, "low_altitude": 2, "go_arounds": 3, "unanswered": 7, "wrong_clearances": 2, "readbacks_missed": 3, "early_handoffs": 1}),
		"slow": report({"service": 40.0}), "radio": report({"accuracy": 40.0}, {"readbacks_missed": 4}), "near": report({"percent": 91.0, "goals": []}),
		"crash": report({"crashed": true, "grade": "F", "percent": 0.0, "summary": "The shift ended in an accident.", "inquiry": {"verdict": "This was mostly not your mistake, but you could have softened it.", "lesson": "Before every runway clearance, look at the runway and at the final.", "cost": {"money": -9100, "reputation": -7.0}}}),
	}
	var tips := {}
	for k in cases:
		var d = Debrief.new().setup(cases[k], null, {"title": "Evening rush", "record": true, "first": false}); d.size = Vector2(1600, 900); tree.root.add_child(d); await tree.process_frame
		var low := 0.0
		for b in d.blocks:
			if not "ops" in b: continue
			inside(b, b.size.x if b.size.x > 10.0 else 380.0, k); low = maxf(low, b.position.y + b.y)
		ok(low < 900.0 - 92.0, "%s: the page is %d high, the buttons start at 808" % [k, low])
		tips[k] = d.tip(cases[k]); print("  %-6s %d high | %s | %s | %s" % [k, low, d.headline(cases[k]), tips[k], d.almost(cases[k])])
		for r in d.reasons(cases[k]): print("           %s: %s" % [r[0], r[2]])
		d.queue_free()
	ok(tips.rough.contains("runway"), "a runway conflict is the first thing to fix"); ok(tips.slow.contains("82 seconds"), "the longest wait is named"); ok(tips.radio.contains("Correct"), "missed readbacks give a radio tip"); ok(Debrief.almost(cases.near).contains("an A"), "says how close the next grade was"); ok(Debrief.almost(cases.good).contains("Only one short"), "says which goal was nearly reached")
	# the finding page, for real accidents
	for c in [["land_occupied", 3.0], ["wake", 35.0]]:
		var s: Dictionary = Callable(StageT, c[0]).call(c[1])
		if s.is_empty(): out.append("%s did not happen" % c[0]); continue
		var f: Dictionary = StageT.Finding.make(s.record, s.event); var sh := Sheet.new(); sh.write(f, 486.0); inside(sh, 486.0, c[0]); ok(sh.hot.size() == f.chain.size(), "every step can be clicked"); sh.free()
	# goals
	var g := Goals.new(); var seen := {}
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}
	for i in 60:
		g.start({"seed": i, "minutes": 30.0, "traffic": 0.5}); ok(g.goals.size() == 3, "three goals")
		for q in g.goals: seen[q.id] = q.text
	ok(seen.size() == 6, "all kinds of goals come up: %s" % [seen.keys()]); print("  goals: ", seen.values())
	return out
