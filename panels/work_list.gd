extends PanelCommon
## The left edge of the map glass of a desk (panels/work.gd): who waits for you, with what he wants and for how long, and below it who comes next. A touch on a name chooses the plane.
## Which groups stand below is told by _groups(); everything else is the same at all four desks.

const Answers := preload("res://panels/work_answers.gd")
const Flow := StripLogic.Flow
const Style := UiKit.Style
const W := 336.0
const HEAD := 66.0                       ## where the first card begins
const ROW_BIG := 98.0
const STEP := 106.0
const ROW := 39.0
var rows: Array = []                     ## what can be touched, filled while drawing: [{r, ac, card}]
var hot := -1                            ## id of the plane under the pointer
var full := {}                           ## what stands there now, for tests and the card: {waits: [...], more: n, groups: [[title, [[ac, word, colour], ...]], ...]}

func build() -> void: rate = 0.25; mouse_exited.connect(func(): _hover(-1)); full = _what()

## Who waits: those who call and those in trouble, the most urgent first; then the ones that are finished here. [{ac, what, time, quiet, bad}]
func _waits() -> Array:
	var b := UiKit.composer(); var out := []; var late := []; if b == null: return out
	for x: Dictionary in b.due(position_id):
		var a: Aircraft = x.ac; var bad := PanelCommon.sos(a)
		if x.calling or bad: out.append({"ac": a, "what": Answers.wish(x), "time": Answers.waited(x.since) if x.calling else "", "quiet": false, "bad": bad})
		elif str(x.text).begins_with("Hand to "): late.append({"ac": a, "what": Answers.wish(x), "time": "", "quiet": true, "bad": false})
	return out + late

func _groups(waits: Array) -> Array:
	match position_id:
		&"TWR": return _runways(waits)
		&"GND": return _ground(waits)
		&"APP": return _air(waits)
		&"DEL": return _routes(waits)
	return []

## Tower: for each runway in use who lands and who leaves there next, then everybody else who listens here.
func _runways(waits: Array) -> Array:
	var out := []; var seen := {}
	for e: String in Sim.rwy_config.arr + Sim.rwy_config.dep.filter(func(q): return not q in Sim.rwy_config.arr):
		var l := []
		for a: Aircraft in Sim.aircraft:
			if a.phase == Aircraft.Phase.CRASHED: continue
			if a.is_arrival and not a.on_ground and a.phase != Aircraft.Phase.GO_AROUND and Flow.arr_end(a) == e:
				var t := Flow.landing_eta(a); if t >= 0.0 and t < 780.0: l.append([a, UiKit.mmss(t), UiKit.BAD if PanelCommon.sos(a) else UiKit.DIM if a.controller != position_id else UiKit.WAIT if not a.cleared_land and a.request != &"" else UiKit.ARR, t])
			elif not a.is_arrival and a.on_ground and a.controller == position_id and Flow.dep_end(a) == e and a.phase in [Aircraft.Phase.TAXI_OUT, Aircraft.Phase.HOLD_SHORT, Aircraft.Phase.LINED_UP, Aircraft.Phase.TAKEOFF_ROLL]: l.append([a, Answers.doing(a), UiKit.DEP, Flow.takeoff_eta(a)])
		l.sort_custom(func(p, q): return p[3] < q[3]); for q in l: seen[q[0].id] = true
		out.append(["Next on " + e, l])
	for x in waits: seen[x.ac.id] = true
	var rest := Sim.aircraft.filter(func(a): return a.controller == position_id and not seen.has(a.id) and not a.phase in [Aircraft.Phase.CRASHED, Aircraft.Phase.ARRIVED])
	if not rest.is_empty(): out.append(["Also with you", rest.map(func(a): return [a, Answers.doing(a), UiKit.ac_color(a), 0.0])])
	return out

const P := Aircraft.Phase
const Out := preload("res://panels/departures.gd")
## Ground: who moves, and who will soon belong here: a plane that lands, or one at its gate that leaves.
func _ground(waits: Array) -> Array:
	var seen := {}; for x in waits: seen[x.ac.id] = true
	var on := []; var soon := []
	for a: Aircraft in Sim.aircraft:
		if seen.has(a.id): continue
		if a.controller == position_id and a.on_ground and not a.phase in [P.PARKED, P.ARRIVED, P.CRASHED]: on.append([a, Answers.doing(a), UiKit.ac_color(a), a.id])
		elif a.is_arrival and a.controller != position_id and not a.phase in [P.PARKED, P.ARRIVED, P.CRASHED, P.TAXI_IN]:
			var t := Flow.landing_eta(a) if not a.on_ground else 0.0; if t >= 0.0 and t < 480.0: soon.append([a, "in " + UiKit.mmss(t) if t > 0.0 else Answers.doing(a), UiKit.DIM, t])
		elif not a.is_arrival and a.phase == P.PARKED and a.has_clearance: var t := a.sched_time - Sim.time; if t < 900.0: soon.append([a, PanelCommon.clock_at(a.sched_time), UiKit.DIM, maxf(t, 0.0)])
	for l: Array in [on, soon]: l.sort_custom(func(p, q): return p[3] < q[3])
	return [["On the move", on], ["Coming to you", soon]]

## Approach: for each runway who lands there and when, then who flies away.
func _air(waits: Array) -> Array:
	var asks := {}; for x in waits: if not x.quiet: asks[x.ac.id] = true
	var out := []
	for e: String in Sim.rwy_config.arr:
		var l := []; for a: Aircraft in Sim.aircraft:
			if a.is_arrival and not a.on_ground and a.phase != P.CRASHED and Flow.arr_end(a) == e: var t := Flow.landing_eta(a); if t >= 0.0: l.append([a, UiKit.mmss(t), UiKit.BAD if PanelCommon.sos(a) else UiKit.WAIT if asks.has(a.id) else UiKit.ARR if a.controller == position_id else UiKit.DIM, t])
		l.sort_custom(func(p, q): return p[3] < q[3]); out.append(["Landing on " + e, l])
	var away := []; for a: Aircraft in Sim.aircraft: if not a.is_arrival and not a.on_ground and a.phase != P.CRASHED and a.controller in [position_id, &"TWR"]: away.append([a, "with Tower" if a.controller != position_id else Out.fix_of(a) if Out.fix_of(a) != "" else Answers.doing(a), UiKit.DEP if a.controller == position_id else UiKit.DIM, Units.dist_nm(a.pos, Vector3.ZERO)])
	away.sort_custom(func(p, q): return p[3] < q[3]); out.append(["Flying away", away]); return out

## Delivery: who will ask for a route later, and who has one and waits for the tug.
func _routes(waits: Array) -> Array:
	var seen := {}; for x in waits: seen[x.ac.id] = true
	var later := []; var have := []
	for a: Aircraft in Sim.aircraft: if not a.is_arrival and a.phase == P.PARKED and not seen.has(a.id): (have if a.has_clearance else later).append([a, PanelCommon.clock_at(a.sched_time), UiKit.DEP if a.has_clearance else UiKit.DIM, a.sched_time])
	for l: Array in [later, have]: l.sort_custom(func(p, q): return p[3] < q[3])
	return [["Need it later", later], ["Have their route", have]]

static func _need(all: int, n: int, groups: Array, per: int) -> float: return HEAD + n * STEP + (44.0 if n < all else 0.0) + groups.reduce(func(h, g): return h + 68.0 + mini(g[1].size(), per) * ROW, 0.0)
## Everything that is shown, cut to the room there is: first the groups get shorter, then the row of those who wait.
func _what() -> Dictionary:
	var waits := _waits(); var groups := _groups(waits).filter(func(g): return not g[1].is_empty()); var n := waits.size(); var per := 5
	while _need(waits.size(), n, groups, per) > size.y and per > 2: per -= 1
	while _need(waits.size(), n, groups, per) > size.y and n > 4: n -= 1
	while _need(waits.size(), n, groups, per) > size.y and per > 1: per -= 1
	while _need(waits.size(), n, groups, per) > size.y and n > 1: n -= 1
	return {"waits": waits.slice(0, n), "more": waits.size() - n, "groups": groups.map(func(g): return [g[0], g[1].slice(0, per)])}

func tick(_d: float) -> void: full = _what(); again()
func look() -> Variant: return [full.waits.map(func(x): return [x.ac.id, x.what, x.time, x.quiet, x.bad]), full.more, full.groups.map(func(g): return [g[0], g[1].map(func(q): return [q[0].id, q[1], q[2]])]), Game.selected, hot, size, Game.is_player(position_id)]

func paint() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.M_GROUND); rows = []; var n: int = full.waits.filter(func(x): return not x.quiet).size() + full.more; var y := HEAD
	UiKit.text(self, Vector2(28, 48), "Waiting for you" if n > 0 else "The computer works here" if not Game.is_player(position_id) else "Nobody waits for you" if full.waits.is_empty() else "Ready for the next desk", Style.S_LIST, UiKit.DIM)
	for x: Dictionary in full.waits:
		var r := Rect2(0, y, W, ROW_BIG); var a: Aircraft = x.ac; Style.waiting(self, r, a.callsign, x.what, x.time, {"on": a == Game.selected, "bad": x.bad, "quiet": x.quiet, "col": UiKit.ac_color(a), "hot": hot == a.id}); rows.append({"r": r, "ac": a, "card": true}); y += STEP
	if full.more > 0: UiKit.text(self, Vector2(28, y + 28), "%d more wait" % full.more if full.more > 1 else "1 more waits", Style.S_LIST, UiKit.WAIT); y += 44.0
	for g: Array in full.groups:
		UiKit.text(self, Vector2(28, y + 44), g[0], Style.S_LIST, UiKit.DIM); y += 58.0
		for q: Array in g[1]: var r := Rect2(0, y, W, ROW); var a: Aircraft = q[0]; Style.next(self, r, a.callsign, q[1], q[2], a == Game.selected, hot == a.id); rows.append({"r": r, "ac": a, "card": false}); y += ROW
		y += 10.0

## Where a plane stands in the list, no area = nowhere.
func row_of(a: Aircraft) -> Rect2:
	for q: Dictionary in rows: if q.ac == a: return q.r
	return Rect2()

func _hover(id: int) -> void:
	if hot == id: return
	hot = id; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id >= 0 else Control.CURSOR_ARROW; Game.hovered = Sim.by_id(id) if id >= 0 else null; again()
func _gui_input(e: InputEvent) -> void:
	if not e is InputEventMouse: return
	var a: Aircraft = null; for q: Dictionary in rows: if q.r.has_point(e.position): a = q.ac
	_hover(a.id if a != null else -1)
	if a != null and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: UiKit.click("click"); PanelCommon.pick(a)
	accept_event()
