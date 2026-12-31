extends PanelCommon
## Landing order: who lands first, second, third, how far each one is behind the plane in front of it on the same runway and how far it has to be, then who
## comes later, the final from the side, and what the wind does to the landing runway. The metal under it: a knob that walks through the planes, which runway
## is shown, the gap you want at least, and two keys that write "slower" or "faster" for the chosen plane on the radio screen.

const Flow := preload("res://tower/interior/flow.gd")
const Separation := preload("res://sim/separation.gd")
const VIEW_H := 236.0
const FROM := {"HARBR": "north-east", "KELPP": "south-east", "WINDR": "north-west", "MOSSI": "south-west"}

var show := "all"                ## "all" or a runway pair
var wish := 3.0                  ## miles between two landings you want at least; a wake may ask for more
var says := ""
var list := []                   ## [{ac, end, nm, t, gap, need, front}], the first to land first
var later := []                  ## [{t, from}]: planned, not on the radar yet
var rows := []                   ## [[Rect2, Aircraft], ...]
var tags := KitLabels.new()
var _says_t := 0.0
var _hot := 0

func build() -> void: rate = 0.25; Bus.selection_changed.connect(func(_a): tick(0.0)); mouse_exited.connect(func(): _hot = 0; tick(0.0))
func fresh() -> void: says = ""; show = "all"

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	return [
		{"kind": "list", "id": "pick", "text": "Turn: next plane", "write": step, "press": func(): if not list.is_empty(): PanelCommon.pick(list[0].ac)},
		{"kind": "turn", "id": "runway", "text": "Runway", "names": ["Both", "North", "South"], "values": ["all", "09L/27R", "09R/27L"], "read": func(): return show, "write": func(v): show = v; tick(0.0)},
		{"kind": "knob", "id": "gap", "text": "Gap, miles", "min": 2.5, "max": 8.0, "step": 0.5, "read": func(): return wish, "write": func(v): wish = v; tick(0.0)},
		{"kind": "keys", "cols": 1, "keys": [
			{"id": "faster", "text": "Faster", "say": "write a faster speed for the chosen plane on the radio screen", "press": func(): speed(1)},
			{"id": "slower", "text": "Slower", "say": "write a slower speed for the chosen plane on the radio screen", "press": func(): speed(-1), "lamp": func(): return "wait" if _tight(Game.selected) else ""}]},
		{"kind": "bright"}]

func tell(t: String, good := true) -> void: says = t; _says_t = 6.0; UiKit.click("confirm" if good else "error"); tick(0.0)
func step(by: int) -> void:
	if list.is_empty(): return
	var l := list.map(func(q): return q.ac); var i := l.find(Game.selected)
	PanelCommon.pick(l[posmod(i + by, l.size()) if i >= 0 else (0 if by > 0 else l.size() - 1)])

## Puts the next slower or faster speed on the radio screen; it is said only when the player sends it.
func speed(way: int) -> void:
	var a := Game.selected; var c := UiKit.composer()
	if a == null or not list.any(func(q): return q.ac == a): tell("Choose a plane first", false); return
	if a.controller != position_id or not Game.is_player(position_id): tell("%s talks to %s" % [a.callsign, desk_name(a.controller)], false); return
	if c == null: return
	var before: Dictionary = c.pending_cmd("SPEED"); var now: float = float(before.kt) if before.has("kt") and float(before.kt) > 0.0 else (a.asg_speed if a.asg_speed > 0.0 else a.ias)
	var kt := int(snappedf(now + way * 10.0, 10.0)); var ok: Array = c.desc("SPEED").get("params", [{}])[0].get("options", []).map(func(o): return int(o.value)).filter(func(v): return v > 0)
	if ok.is_empty() or kt < ok.min() or kt > ok.max(): tell("%s cannot fly %s here" % [a.callsign, "faster" if way > 0 else "slower"], false); return
	if c.propose({"t": "SPEED", "kt": kt}): tell("%s, %d knots: ready on the radio" % [a.callsign, kt])
	else: tell("%s cannot change its speed now" % a.callsign, false)

func _tight(a: Aircraft) -> bool: return list.any(func(q): return q.ac == a and q.gap >= 0.0 and q.gap < q.need)

# ------------------------------------------------------------------ the order
func tick(d: float) -> void:
	_says_t -= d; if _says_t <= 0.0: says = ""
	list = order(show, wish); later.clear(); var tr: Variant = Sim.modules.get("traffic")
	if tr != null: for p in tr.pending.slice(0, 8): later.append({"t": float(p.slot), "from": FROM.get(p.fix, "")})
	again()

## Everybody who is going to land, first one first, with the gap to the plane in front on the same runway. Static: tests and other screens ask too.
static func order(pair := "all", want := 0.0) -> Array:
	var l := []; var last := {}
	for a: Aircraft in Sim.aircraft:
		var t := Flow.landing_eta(a); if t < 0.0 or a.phase == PH.CRASHED: continue
		var e := Flow.arr_end(a); if pair != "all" and Airport.RWY[e].pair != pair: continue
		l.append({"ac": a, "end": e, "nm": Flow.togo_nm(a), "t": t, "gap": -1.0, "need": 0.0, "front": null})
	l.sort_custom(func(x, y): return x.t < y.t)
	for q in l:
		var f: Variant = last.get(q.end); last[q.end] = q
		if f != null: q.front = f.ac; q.gap = maxf(q.nm - f.nm, 0.0); q.need = maxf(want, maxf(2.5, Separation.wake_need(f.ac, q.ac)))
	return l

func _seen() -> int: return maxi(1, int((size.y - UiKit.TOP_H - UiKit.BAY_H * 2.0 - UiKit.STRIP_H - VIEW_H) / UiKit.STRIP_H))

func look() -> Variant:
	var l := [UiKit.clock_s(), show, wish, says, _hot, Game.selected.id if Game.selected != null else 0, _wind_cells(), _state()]
	for q in list.slice(0, _seen()): l.append(_cells(q)); l.append(snappedf(q.nm, 0.05)); l.append(roundi(q.ac.alt() / 20.0))
	for q in later: l.append(int(q.t))
	return l

func _state() -> Array:
	var ends: Array = Sim.rwy_config.arr if show == "all" else [StripLogic.active_end(show)]
	for e in ends: var s := StripLogic.runway_state(Airport.RWY[e].pair); if s.level == 3: return ["%s is closed" % e, UiKit.BAD]
	if show != "all" and not ends[0] in Sim.rwy_config.arr: return ["nobody lands on %s now" % ends[0], UiKit.DIM]
	if list.size() < 2: return ["", UiKit.DIM]
	var bad := list.filter(func(q): return q.gap >= 0.0 and q.gap < q.need).size(); return ["%d too close" % bad, UiKit.WAIT] if bad > 0 else ["gaps are good", UiKit.DIM]

func _cells(q: Dictionary) -> Array:
	var a: Aircraft = q.ac; var i := list.find(q) + 1; var out := [{"head": true, "w": 206, "val": "%d  %s" % [i, a.callsign], "cap": StripLogic.type_name(a.type) + ("" if a.wake() == "M" else ", " + UiKit.wake_name(a.wake()).to_lower())}]
	var shut: bool = PanelCommon.closed_reason(Airport.RWY[q.end].pair) != ""
	out.append({"w": 100, "cap": "Runway", "val": q.end, "bad": shut}); out.append({"w": 116, "cap": "To fly", "val": "%.1f mi" % q.nm}); out.append({"w": 112, "cap": "Lands in", "val": UiKit.mmss(q.t) if q.t >= 5.0 else "now"})
	if PanelCommon.sos(a): out.append({"cap": trouble(a), "val": "Goes first", "bad": true})
	elif a.phase == PH.GO_AROUND: out.append({"cap": "Going around", "val": "New try", "wait": a.controller == position_id})
	elif shut: out.append({"cap": "Runway closed", "val": "Needs another", "wait": a.controller == position_id})
	elif q.gap < 0.0: out.append({"cap": "First on " + str(q.end), "val": "May land" if a.cleared_land else ("With " + desk_name(a.controller) if a.controller != position_id else "Keep coming")})
	else:
		var short: float = q.need - q.gap; out.append({"cap": "Gap, needs %s miles" % _mi(q.need) if i > 1 and list[i - 2].ac == q.front else "Gap to " + q.front.callsign, "val": "%.1f mi" % q.gap, "bad": short > 0.6, "wait": short > 0.0 and short <= 0.6, "col": UiKit.GO})
	return out

static func _mi(v: float) -> String: return "%d" % int(v) if absf(v - roundf(v)) < 0.05 else "%.1f" % v

## What the wind does to the landing runway, in words.
func _wind_cells() -> Array:
	var e: String = StripLogic.active_end(show) if show != "all" else (str(Sim.rwy_config.arr[0]) if not Sim.rwy_config.arr.is_empty() else "27R"); var w := Sim.wx.components(Airport.RWY[e].hdg); var h := roundi(w.x); var c := roundi(absf(w.y))
	var st := StripLogic.runway_state(Airport.RWY[e].pair); var b: Building = Game.building; var blind: bool = b != null and (not b.live("sensors") or not b.links.wx or b.server_for("wx") == "")
	var who := str(st.text).trim_prefix("Occupied by ") if st.level == 2 else ""; var both := {}
	if show == "all" and Sim.rwy_config.arr.size() > 1: # two runways to land on: say of both whether they are free
		var used := []; var shut := []
		for q in Sim.rwy_config.arr:
			var lv := int(StripLogic.runway_state(Airport.RWY[q].pair).level)
			if lv == 3: shut.append(q)
			elif lv == 2: used.append(q)
		both = {"cap": "Runways now", "val": "%s closed" % shut[0] if not shut.is_empty() else ("Both taken" if used.size() > 1 else ("%s taken" % used[0] if used.size() == 1 else "Both free")), "bad": not shut.is_empty(), "col": UiKit.GO if used.is_empty() else UiKit.ARR}
	return [{"w": 206, "head": true, "val": " ".join(Sim.rwy_config.arr) if not both.is_empty() else e, "cap": "Runways to land on" if not both.is_empty() else "Runway to land on"}, {"w": 216, "cap": "Wind from the front" if h >= 0 else "Wind from behind", "val": "No data" if blind else "%d knots" % absi(h), "wait": h < -8 or blind}, {"w": 150, "cap": "From the side", "val": "No data" if blind else ("none" if c == 0 else "%d %s" % [c, "right" if w.y > 0.0 else "left"]), "wait": c > 22 and not blind},
		both if not both.is_empty() else {"cap": "Runway now", "val": ["Free", "Free", who if who != "Vehicle on the runway" else "A car", "Closed"][int(st.level)], "bad": st.level == 3, "col": UiKit.ARR if st.level == 2 else UiKit.GO}]

# ------------------------------------------------------------------ the page
func paint() -> void:
	var coming := list.filter(func(q): return q.ac.controller == position_id).size()
	if says != "": UiKit.top(self, size.x, "Landing order", says, 1.0, UiKit.ON)
	else: UiKit.top(self, size.x, "Landing order", "%d coming, %d of them yours" % [list.size(), coming] if not list.is_empty() else "nobody is coming")
	var y := UiKit.TOP_H; var st := _state(); var h := UiKit.STRIP_H; rows.clear()
	UiKit.headline(self, y, size.x, "Both runways" if show == "all" else "Runway " + StripLogic.active_end(show), ("next lands in " + UiKit.mmss(list[0].t) if list[0].t >= 5.0 else "one lands now") if not list.is_empty() else "nobody on the way", st[0], st[1]); y += UiKit.BAY_H
	var n := mini(_seen(), list.size())
	for i in n:
		var a: Aircraft = list[i].ac; var r := Rect2(0, y, size.x, h); rows.append([r, a]); UiKit.row(self, r, _cells(list[i]), {"fit": 760.0, "side": "arr" if not PanelCommon.sos(a) else UiKit.BAD, "on": a == Game.selected, "hot": _hot == a.id, "dim": 0.35 if a.controller != position_id and not PanelCommon.sos(a) and a != Game.selected else 0.0}); y += h
	# there is room left: who is planned after them
	var foot := size.y - VIEW_H - UiKit.STRIP_H - UiKit.BAY_H; var left := int((foot - y - UiKit.BAY_H) / 52.0)
	if left > 0 and not later.is_empty():
		UiKit.headline(self, y, size.x, "Later", "not on the radar yet"); y += UiKit.BAY_H; var k := mini(left, later.size()); var lh := clampf((foot - y) / k, 52.0, 64.0)
		for i in k:
			var q: Dictionary = later[i]; UiKit.label(self, Rect2(18, y, 188, lh), "Lands at " + clock_at(q.t), UiKit.S_FACT, UiKit.DIM); UiKit.vline(self, 212, y, y + lh)
			UiKit.label(self, Rect2(224, y, 330, lh), "comes from the " + q.from, UiKit.S_FACT, UiKit.DIM); UiKit.label(self, Rect2(560, y, size.x - 578, lh), "in %d min" % maxi(1, ceili((q.t - Sim.time) / 60.0)), UiKit.S_FACT, UiKit.FAINT, UiKit.RIGHT); y += lh; UiKit.hline(self, 0, size.x, y)
	var top := foot
	UiKit.headline(self, top, size.x, "From the side", "the line is the way down"); _side(Rect2(0, top + UiKit.BAY_H, size.x, VIEW_H))
	UiKit.row(self, Rect2(0, size.y - UiKit.STRIP_H, size.x, UiKit.STRIP_H), _wind_cells(), {"fit": 760.0, "side": UiKit.LINE2})

## The last ten miles from the side, every plane at its height.
func _side(r: Rect2) -> void:
	var near := list.filter(func(q): return q.ac.approach_runway != "" and q.nm <= 10.5 and q.ac.phase in [PH.FINAL, PH.ARRIVAL])
	UiKit.final_view(self, r, "Miles to the runway" if not near.is_empty() else "Nobody within 10 miles", 10); tags.begin()
	for q in near:
		var a: Aircraft = q.ac; var p := UiKit.final_at(r, clampf(q.nm, 0.0, 10.0), clampf(a.alt() - Units.FIELD_ELEV_FT, 0.0, 3400.0)); var c := UiKit.BAD if PanelCommon.sos(a) else UiKit.ARR
		UiKit.plane(self, p, -90.0, c if a.controller == position_id else UiKit.M_PARKED, 34.0, a.type); if a == Game.selected: draw_arc(p, 24.0, 0, TAU, 40, UiKit.ON, 2.0, true)
		tags.add(a.id, p, a.callsign, "%s ft" % thousands(int(snappedf(a.alt(), 100.0))), c, {"on": a == Game.selected, "r": 14.0, "pref": 0})
	var line := UiKit.final_at(r, 0.0, 0.0).y      # the miles under the line stay free
	tags.solve(r.grow_individual(-8, -36, -8, -44), 9.0, [[Rect2(r.position.x, line - 13.0, r.size.x, 48.0), 90.0]], [22.0, 40.0, 62.0]); tags.draw(self)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := 0
		for r in rows: if r[0].has_point(e.position): h = r[1].id
		if h != _hot: _hot = h; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != 0 else Control.CURSOR_ARROW; tick(0.0)
	elif e is InputEventMouseButton and e.pressed:
		accept_event()
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: step(-1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: step(1)
		elif e.button_index == MOUSE_BUTTON_LEFT: for r in rows: if r[0].has_point(e.position): PanelCommon.pick(r[1]); Bus.ui_sound.emit("strip"); return
