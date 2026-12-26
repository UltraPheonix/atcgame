extends "res://panels/command_area.gd"
## Nobody is selected: everybody on this frequency, how the player is doing, and how much the screen should help.

const LEVELS := {"trainee": ["Trainee", "Every blank is filled in and explained. You check, then send."], "controller": ["Controller", "You fill in what a computer cannot know. Half as many points again."], "expert": ["Expert", "Every blank is yours, no notes. Double points."]}
const P := Aircraft.Phase

func paint() -> void:
	var here := Game.is_player(panel.position_id); var l := Sim.aircraft.filter(func(a): return a.controller == panel.position_id and a.phase != P.CRASHED and not (a.phase == P.PARKED and a.request == &"" and panel.position_id != &"DEL"))
	l.sort_custom(func(a, b): return _order(a) < _order(b) if _order(a) != _order(b) else a.id < b.id)
	txt(Rect2(4, 0, 500, 40), "On this frequency", 26, UiKit.TEXT, UiKit.LEFT, true); txt(Rect2(size.x - 300, 0, 296, 40), "%d aircraft" % l.size(), 22, SOFT, UiKit.RIGHT)
	var foot := size.y - 262.0; var rows := int((foot - 60.0) / 78.0); var w := (size.x - 10.0) * 0.5
	if l.is_empty(): txt(Rect2(0, 60, size.x, 200), "Quiet for now" if here else "Nobody here", 28, SOFT, UiKit.CENTER)
	for i in mini(l.size(), rows * 2):
		var a: Aircraft = l[i]; var r := Rect2((i / rows) * (w + 10.0), 48.0 + (i % rows) * 78.0, w, 68); var id := "ac_%d" % a.id
		surface(r, KEY_HI if hot == id else Color(KEY, 0.6), Color(EDGE, 0.7)); UiKit.box(self, Rect2(r.position + Vector2(9, 12), Vector2(5, 44)), UiKit.ac_color(a), 2)
		txt(Rect2(r.position.x + 26, r.position.y, 168, 68), a.callsign, 27, UiKit.TEXT, UiKit.LEFT, true); txt(Rect2(r.position.x + 200, r.position.y, w - 216, 68), _state(a), 21, SOFT, UiKit.RIGHT); target(id, r, panel.choose.bind(a))
	if l.size() > rows * 2: txt(Rect2(size.x - 300, foot - 26, 296, 26), "and %d more" % (l.size() - rows * 2), 20, UiKit.DIM, UiKit.RIGHT)
	_score(Rect2(0, foot, size.x, 88), here); _level(Rect2(0, foot + 100, size.x, 162))

static func _order(a: Aircraft) -> int: return {P.FINAL: 0, P.LINED_UP: 1, P.HOLD_SHORT: 2, P.TAXI_OUT: 4}.get(a.phase, 3)

static func _state(a: Aircraft) -> String:
	match a.phase:
		P.FINAL: return "%d nm final%s" % [maxi(0, roundi(PanelCommon.final_nm(a))), ", cleared" if a.cleared_land else ""]
		P.ARRIVAL, P.CLIMB, P.GO_AROUND: return "%s ft, %s" % [PanelCommon.alt_text(maxf(a.alt(), 0.0)), Units.hdg3(a.heading)]
		P.PARKED: return "Stand %s" % a.stand
		P.TAXI_IN, P.VACATING: return "To stand %s" % a.stand if a.stand != "" else "Off the runway"
		P.TAXI_OUT: return "To runway %s" % a.assigned_runway
		P.HOLD_SHORT: return "Holding at %s" % Phraseology.hold_point(a)
	return str(a.phase_name())

func _score(r: Rect2, here: bool) -> void:
	surface(r, Color(SURF, 0.7)); var s: Array = brain.stats.filter(func(q): return q.total > 0 and not q.answer); var n := s.size()
	var clean := s.filter(func(q): return q.issues.is_empty()).size(); var sec := 0.0; for q in s: sec += q.seconds
	var f := [["Calls", str(n)], ["Clean", "%d%%" % roundi(100.0 * clean / n) if n > 0 else "-"], ["In a row", str(brain.streak)], ["Best row", str(brain.best_streak)], ["Time per call", "%.1f s" % (sec / n) if n > 0 else "-"]]
	for i in f.size():
		var x := r.position.x + 22.0 + i * (r.size.x - 30.0) / f.size(); txt(Rect2(x, r.position.y + 10, 170, 26), f[i][0], 20, UiKit.DIM); txt(Rect2(x, r.position.y + 38, 170, 40), f[i][1], 30, UiKit.GOOD if i == 2 and brain.streak > 2 else (UiKit.TEXT if here else UiKit.DIM), UiKit.LEFT, true)

func _level(r: Rect2) -> void:
	var lvl: String = brain.help(); var w := (r.size.x - 20.0) / 3.0; var i := 0
	for k in LEVELS:
		key("help_" + k, Rect2(r.position.x + i * (w + 10.0), r.position.y, w, 84), LEVELS[k][0], func(): Settings.set_v("game/help", k), {"on": k == lvl, "fs": 28}); i += 1
	txt(Rect2(r.position.x, r.position.y + 98, r.size.x, 32), LEVELS[lvl][1], 22, SOFT, UiKit.CENTER)
