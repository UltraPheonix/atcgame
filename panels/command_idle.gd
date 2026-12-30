extends "res://panels/command_area.gd"
## Nobody is selected: below the callers, everybody else on this frequency, clean calls in a row, and how much the screen should help.

const LEVELS := {"trainee": ["Trainee", "The blanks are filled in for you. You check and send."], "controller": ["Controller", "You make the decisions. Half as many points again."], "expert": ["Expert", "You fill in everything, without tips. Double points."]}
const P := Aircraft.Phase
var _page := 0

func paint() -> void:
	var here := Game.is_player(panel.position_id); var l := Sim.aircraft.filter(func(a): return a.controller == panel.position_id and not a.phase in [P.CRASHED, P.ARRIVED] and not (a.phase == P.PARKED and a.request == &"" and panel.position_id != &"DEL"))
	l.sort_custom(func(a, b): return _order(a) < _order(b) if _order(a) != _order(b) else a.id < b.id)
	var busy: Array = panel.rail.list.map(func(x): return x.ac); l = l.filter(func(q): return not busy.has(q))
	var foot := size.y - 172.0; var rows := int((foot - 44.0) / 74.0); var w := (size.x - 10.0) * 0.5
	var whose := "your" if here else "this"; var also := not busy.is_empty()
	txt(Rect2(4, 0, 700, 40), ("Nobody else on %s frequency" if also else "Nobody on %s frequency") % whose if l.is_empty() else ("Also on %s frequency" if also else "On %s frequency") % whose, 28, SOFT, UiKit.LEFT)
	_page = posmod(_page, maxi(1, ceili(l.size() / float(rows * 2)))); var part := l.slice(_page * rows * 2, (_page + 1) * rows * 2)
	if part.size() < l.size(): key("more_planes", Rect2(size.x - 170, 0, 170, 40), "%d more" % (l.size() - part.size()), func(): _page += 1; queue_redraw(), {"kind": "plain", "fs": 24, "bold": false})
	for i in part.size():
		var a: Aircraft = part[i]; var r := Rect2((i % 2) * (w + 10.0), 46.0 + (i / 2) * 74.0, w, 66); var id := "ac_%d" % a.id
		surface(r, KEY_HI if hot == id else Color(KEY, 0.6), Color(EDGE, 0.7)); UiKit.box(self, Rect2(r.position + Vector2(9, 12), Vector2(5, 42)), UiKit.ac_color(a), 2)
		txt(Rect2(r.position.x + 26, r.position.y, 136, 66), a.callsign, 29, UiKit.TEXT, UiKit.LEFT, true); txt(Rect2(r.position.x + 168, r.position.y, w - 182, 66), _state(a), 24, UiKit.ALERT.lightened(0.35) if _shut(a) else SOFT, UiKit.RIGHT); target(id, r, panel.choose.bind(a))
	_level(Rect2(0, foot + 6, size.x, 166), here)

static func _order(a: Aircraft) -> int: return {P.FINAL: 0, P.LINED_UP: 1, P.HOLD_SHORT: 2, P.TAXI_OUT: 4}.get(a.phase, 3)

## On final to a runway that is closed.
static func _shut(a: Aircraft) -> bool: return a.phase == P.FINAL and Airport.RWY.has(a.approach_runway) and PanelCommon.closed_reason(Airport.RWY[a.approach_runway].pair) != ""

static func _state(a: Aircraft) -> String:
	match a.phase:
		P.FINAL:
			var d := PanelCommon.final_nm(a)
			if _shut(a): return "%.1f nm out, %s closed" % [maxf(d, 0.0), a.approach_runway]
			return ("Over the runway" if d < 0.1 else ("%.1f nm final" % d if d < 1.0 else "%d nm final" % roundi(d))) + (", cleared" if a.cleared_land else "")
		P.ARRIVAL, P.CLIMB, P.GO_AROUND: return "%s, heading %s" % [feet(a.alt()), Units.hdg3(a.heading)]
		P.PARKED: return "Stand %s" % a.stand
		P.TAXI_IN, P.VACATING: return "To stand %s" % a.stand if a.stand != "" else "Off the runway"
		P.TAXI_OUT: return "To runway %s" % a.assigned_runway
		P.HOLD_SHORT: return "Holding at %s" % Phraseology.hold_point(a)
	return str(a.phase_name())

func _level(r: Rect2, here: bool) -> void:
	var lvl: String = brain.help(); var w := (r.size.x - 20.0) / 3.0; var i := 0
	var praise := many(brain.streak, "perfect call") + " in a row" if brain.streak > 0 else ("Best row today: %d" % brain.best_streak if brain.best_streak > 0 else "")
	txt(Rect2(r.position.x + 4, r.position.y, 400, 36), "How much help?", 26, SOFT); if here: txt(Rect2(r.end.x - 460, r.position.y, 456, 36), praise, 26, UiKit.GOOD, UiKit.RIGHT, true)
	for k in LEVELS:
		key("help_" + k, Rect2(r.position.x + i * (w + 10.0), r.position.y + 42, w, 78), LEVELS[k][0], func(): Settings.set_v("game/help", k), {"on": k == lvl, "fs": 30}); i += 1
	txt(Rect2(r.position.x, r.position.y + 128, r.size.x, 34), LEVELS[lvl][1], 24, SOFT, UiKit.CENTER)
