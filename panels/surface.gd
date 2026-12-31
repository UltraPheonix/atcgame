extends Control
## Ground radar for Ground and Tower: the airport from above with everything that moves on it, a second window at the busiest place, and for Tower the final from the side.
## Click a plane to choose it, wheel or knob zooms, drag moves. At Ground, with a plane chosen, clicking taxiways and holding points in order draws a route;
## right click or "Use route" hands it to the radio screen. The metal under it: view, zoom, move, labels, routes, brightness.

const Tags := preload("res://panels/radar_tags.gd")
const Flow := preload("res://tower/interior/flow.gd")
const Fake := preload("res://ui/composer_fake.gd")
const TOP_H := UiKit.TOP_H
const LOW_H := 262.0       ## the row with the second window
const SIDE_W := 472.0
const WIDE := 4100.0       ## metres across the whole field
const PLACES := {          ## for the second window: centre x, z. The name of the runway end is filled in
	"27L": ["27L, east end", 1550.0, -350.0], "09R": ["09R, west end", -1550.0, -350.0], "27R": ["27R, east end", 1440.0, -740.0], "09L": ["09L, west end", -1300.0, -740.0],
	"west": ["Gates, west", -430.0, -60.0], "mid": ["Gates, middle", 0.0, -60.0], "east": ["Gates, east", 450.0, -60.0], "cargo": ["Cargo gates", -1160.0, -60.0], "apron": ["Taxiways A and B", 0.0, -190.0],
}
const NAMES := {"fire": "Fire truck", "ops": "Ops 1", "follow": "Follow me", "tug": "Tug", "fuel": "Fuel truck", "baggage": "Baggage", "bus": "Bus"}

var position_id: StringName = &"GND"
var inside := false            ## the map of the long glass of a desk (panels/work.gd): no title line and no second window; what is urgent stands in the title of the glass
var final := Rect2()           ## inside: where the final from the side stands on the map; no area = across its foot
var keep: Array[Rect2] = []    ## places of the large map that belong to the glass around it: no labels there
var main_view: View = View.new(self, true)
var insets: Array[View] = []
var side: Control              ## the final from the side (Tower)
var top: Control
var route_bar: Control
var view := "field"            ## field, 27R, 27L, gates, follow
var opt := {"tags": true, "routes": true}
var hover: Aircraft = null
var occupied := {}         ## runway pair -> Array of aircraft / vehicles on it
var hot := {}              ## runway pair -> true: taken or about to be
var finals := []           ## [{ac, rwy, d (nm), eta (s)}] nearest first
var queue := []            ## departures waiting at the runway
var banner := {}           ## {text, ac: {id: true}, pairs: runways it is about, urgent: bool}
var plan := {}             ## route being built: {ac, cmd, via}
var _t := 0.0
var _due := 0.0                    ## what _t was set to, see PanelCommon.next_turn
var _slow := 0.0
var _screen: Node = null
var _side_labels := KitLabels.new(1.15)
var _place_t := {}         ## window -> seconds since its place changed

func setup(ctx: Dictionary) -> void:
	position_id = ctx.get("position", &"GND")

func _ready() -> void:
	clip_contents = true; theme = UiKit.theme(); mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = UiKit.BG; bg.size = size; bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	var top_h := 0.0 if inside else TOP_H; var low := LOW_H if not inside else (218.0 if position_id == &"TWR" and not final.has_area() else 0.0); var sx := SIDE_W + 2.0 if not inside else 0.0
	add_child(main_view); main_view.position = Vector2(0, top_h); main_view.size = Vector2(size.x, size.y - top_h - low)
	for i in 0 if inside else (1 if position_id == &"TWR" else 2):
		var v := View.new(self, false); insets.append(v); add_child(v); v.position = Vector2(0 if i == 0 else SIDE_W + 2.0, size.y - LOW_H + 2.0); v.size = Vector2(SIDE_W if i == 0 else size.x - SIDE_W - 2.0, LOW_H - 2.0)
	if position_id == &"TWR":
		side = Control.new(); side.position = Vector2(sx, size.y - low + 2.0); side.size = Vector2(size.x - sx, low - 2.0); if final.has_area(): side.position = final.position; side.size = final.size
		side.draw.connect(_draw_side); side.gui_input.connect(_side_input); add_child(side)
	var hair := Control.new(); hair.size = size; hair.mouse_filter = Control.MOUSE_FILTER_IGNORE; hair.draw.connect(func(): if low > 0.0: UiKit.hline(hair, 0, size.x, size.y - low + 1); if not inside: UiKit.vline(hair, SIDE_W + 1, size.y - LOW_H, size.y)); add_child(hair)
	top = Control.new(); top.size = Vector2(size.x, TOP_H); top.draw.connect(_draw_top); top.visible = not inside; add_child(top)
	route_bar = Control.new(); route_bar.visible = false; route_bar.mouse_filter = Control.MOUSE_FILTER_STOP; route_bar.size = Vector2(size.x, 62); route_bar.position = Vector2(0, size.y - low - 61.0); route_bar.draw.connect(_draw_route_bar); add_child(route_bar)
	_default_insets(); set_view("field")
	Bus.runway_config_changed.connect(func(_c): _default_insets(); set_view(view)); Bus.selection_changed.connect(_on_select)
	Bus.shift_started.connect(func(_c): _default_insets(); plan = {}; _plan_changed()); Bus.command_executed.connect(func(a, c): if not plan.is_empty() and plan.ac == a and c.get("t", "") in ["TAXI", "TAXI_GATE"]: plan = {}; _plan_changed())
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	_scan()

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	var out := [
		{"kind": "turn", "id": "view", "text": "View", "names": ["27R", "Field", "27L", "Gates", "Follow"], "values": ["27R", "field", "27L", "gates", "follow"], "read": func(): return view, "write": set_view},
		{"kind": "knob", "id": "zoom", "text": "Zoom", "min": 1.0, "max": 8.0, "step": 0.25, "read": func(): return main_view.z, "write": func(v): main_view.set_zoom(v)},
		{"kind": "knob", "id": "move", "text": "Move", "min": -1900.0, "max": 1900.0, "step": 50.0, "read": func(): return main_view.c.x, "write": move_to},
		{"kind": "switch", "id": "labels", "text": "Labels", "read": func(): return opt.tags, "write": func(v): opt.tags = v},
		{"kind": "switch", "id": "routes", "text": "Routes", "read": func(): return opt.routes, "write": func(v): opt.routes = v}]
	if position_id == &"GND": out.append({"kind": "keys", "id": "way", "cols": 1, "keys": [
		{"text": "Use way", "id": "use", "press": use_route, "lamp": func(): return "wait" if not plan.is_empty() else ""},
		{"text": "Undo", "id": "undo", "press": undo_route}, {"text": "Clear", "id": "clear", "press": clear_route}]})
	out.append({"kind": "bright"}); return out

## Which part of the airport: the whole field, the busy end of one runway, the gates, or the chosen plane wherever it goes.
func set_view(v: String) -> void:
	view = v
	match v:
		"27R", "27L":
			var rw := StripLogic.active_end("09L/27R" if v == "27R" else "09R/27L"); var r: Dictionary = Airport.RWY[rw]; var p: Vector3 = r.thr + Units.dir(r.hdg) * 560.0
			main_view.c = Vector2(p.x, p.z + (90.0 if v == "27R" else 130.0)); main_view.set_zoom(2.75)
		"gates": main_view.c = Vector2(0, -90); main_view.set_zoom(2.75)
		"follow": main_view.set_zoom(3.5); _follow()
		_: home()

## The knob Move, west to east. It lets go of the plane it follows, and from the whole field it goes a little nearer, or there is nothing to move.
func move_to(x: float) -> void:
	if view == "follow": view = "field"
	if main_view.z < 1.05: main_view.set_zoom(1.5)
	main_view.c.x = x; main_view.refresh()

func _follow() -> void:
	var ac := Game.selected
	if ac == null or ac.pos.length() > 4500.0: return
	var to := Vector2(ac.pos.x, ac.pos.z)
	if main_view.c.distance_to(to) > 4.0: main_view.c = to; main_view.refresh()

## The windows that show the busiest place start at the runways in use (Tower) or at the gates (Ground).
func _default_insets() -> void:
	if insets.is_empty(): return
	if position_id == &"TWR": insets[0].look(Sim.rwy_config.dep[0] if not Sim.rwy_config.dep.is_empty() else "27L")
	else: insets[0].look("west"); insets[1].look("east")
	_place_t.clear()

## The second window goes where most is going on, but not more often than every 25 seconds.
func _busiest() -> void:
	var taken := []
	for i in insets.size():
		var v := insets[i]; _place_t[i] = _place_t.get(i, 0.0) + 0.4; var l: Array = (["27L", "27R"] if str(Sim.rwy_config.get("flow", "WEST")) == "WEST" else ["09R", "09L"]) if position_id == &"TWR" else ["west", "mid", "east", "cargo"]
		var best := v.key; var most := _busy_at(v.key) + 0.9
		for k in l: var n := _busy_at(k); if n > most and not taken.has(k) and not insets.any(func(o): return o.key == k): most = n; best = k
		if best != v.key and _place_t[i] > 25.0: v.look(best); _place_t[i] = 0.0
		taken.append(v.key)

func _busy_at(k: String) -> float:
	var n := 0.0; var c := Vector2(PLACES[k][1], PLACES[k][2])
	for ac in Sim.aircraft:
		if ac.on_ground and absf(ac.pos.x - c.x) < 330.0 and absf(ac.pos.z - c.y) < 190.0 and (not ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED] or ac.request != &""): n += 1.5 if ac.controller == position_id and ac.request != &"" else 1.0
	return n

func home() -> void: view = "field"; main_view.c = Vector2(0, -390); main_view.set_zoom(1.0)

# ------------------------------------------------------------------ what is going on
func _scan() -> void:
	occupied.clear(); hot.clear(); finals.clear(); queue.clear()
	for ac in Sim.aircraft:
		if ac.on_ground:
			var p := Airport.pair_of(ac.pos, 6.0)
			if p != "": occupied[p] = occupied.get(p, []) + [ac]
			if ac.phase == Aircraft.Phase.HOLD_SHORT and not ac.is_arrival: queue.append(ac)
		elif ac.is_arrival and ac.phase in [Aircraft.Phase.FINAL, Aircraft.Phase.ARRIVAL] and ac.approach_runway != "":
			var l := Airport.rwy_local(ac.approach_runway, ac.pos)
			if l.x < 0.0 and absf(l.y) < 900.0 and l.x > -14.0 * Units.M_PER_NM: finals.append({"ac": ac, "rwy": ac.approach_runway, "d": -l.x / Units.M_PER_NM, "eta": Flow.landing_eta(ac)}) # the same time as on every other screen
	for v in Sim.vehicles:
		var p := Airport.pair_of(v.get("pos", Vector3(0, 0, 9e5)), 4.0)
		if p != "": occupied[p] = occupied.get(p, []) + [v]
	finals.sort_custom(func(a, b): return a.d < b.d); queue.sort_custom(func(a, b): return a.request_time < b.request_time)
	for p in occupied: hot[p] = true
	banner = {}
	for f in finals:
		var pair: String = Airport.RWY[f.rwy].pair
		if f.eta < 60.0: hot[pair] = true
		var others: Array = occupied.get(pair, []).filter(func(o): return not (o is Aircraft) or o != f.ac)
		if f.eta < 20.0 and not others.is_empty() and banner.is_empty():
			var o: Variant = others[0]; banner = {"text": "Runway %s occupied by %s, %s is %d seconds out" % [f.rwy, o.callsign if o is Aircraft else "a vehicle", f.ac.callsign, int(f.eta)], "ac": {f.ac.id: true, (o.id if o is Aircraft else -1): true}, "pairs": [pair], "urgent": true}
	for a in Sim.alerts.values():
		var k := (str(a.get("kind", "")) + " " + str(a.get("text", ""))).to_upper()
		if k.contains("INCURSION") or k.contains("RUNWAY") or k.contains("COLLISION") or k.contains("GROUND"):
			var ids := {}
			for q in a.get("ac", []):
				var x: Aircraft = q if q is Aircraft else null
				if x == null:
					for b in Sim.aircraft: if (q is int and b.id == q) or str(q) == b.callsign: x = b
				if x: ids[x.id] = true
			var text := str(a.get("text", "Runway incursion")); var pairs := Airport.PAIRS.keys().filter(func(p): return Array(p.split("/")).any(func(e): return text.contains(e)))
			if pairs.is_empty(): pairs = occupied.keys().filter(func(p): return occupied[p].any(func(o): return o is Aircraft and ids.has(o.id)))
			var urgent: bool = str(a.get("level", "alert")) in ["alert", "warning"]; banner = {"text": text, "ac": ids if urgent else {}, "pairs": pairs, "urgent": urgent}; break # who only reported something is in no danger
	if not banner.get("urgent", false):
		var t := PanelCommon.sos_line(position_id, size.x - 40.0, 24); 
		if t != "": banner = {"text": t, "ac": _ids(PanelCommon.emergencies()), "pairs": [], "urgent": true}

static func _ids(l: Array) -> Dictionary:
	var out := {}
	for a: Aircraft in l: out[a.id] = true
	return out

func _process(d: float) -> void:
	_t -= d; _slow -= d
	if _screen and not _screen.seen() or not is_visible_in_tree(): return
	if _t > 0.0: _rest(1); return
	_rest(9); _step = maxf(d, _due - _t); _due = PanelCommon.next_turn(_due, _t, 0.09); _t = _due
	_scan(); if view == "follow": _follow()
	_part = -1
	if d > 0.04: _rest(9)

## The large map, the small windows and the lines around them follow one by one in the next pictures, so that none has to carry all of it.
var _part := 99
var _step := 0.09
func _rest(n: int) -> void:
	while n > 0 and _part <= insets.size():
		if _part < 0: main_view.live(_step)
		elif _part < insets.size(): insets[_part].live(_step)
		else:
			if side: _side_live()
			if _slow <= 0.0: _slow = 0.4; top.queue_redraw(); _busiest(); _check_plan()
		_part += 1; n -= 1

func set_hover(ac: Aircraft) -> void:
	if hover == ac: return
	if Game.hovered == hover or ac != null: Game.hovered = ac
	hover = ac

# ------------------------------------------------------------------ route building (Ground)
func _taxi_desc(ac: Aircraft) -> Dictionary:
	if ac == null or position_id != &"GND" or ac.controller != &"GND" or not Game.is_player(&"GND"): return {}
	for d in (Fake.commands(ac, &"GND") if Fake.sim_is_stub() else Sim.available_commands(ac, &"GND")):
		if d.t in ["TAXI", "TAXI_GATE"] and d.enabled: return d
	return {}

func _on_select(ac) -> void:
	if not plan.is_empty() and plan.ac != ac: plan = {}; _plan_changed()
	if view == "follow": _follow()
	main_view.over.queue_redraw()

func _check_plan() -> void:
	if not plan.is_empty() and (_taxi_desc(plan.ac).is_empty() or not Sim.aircraft.has(plan.ac)): plan = {}; _plan_changed()

## A click on the pavement while an aircraft that can taxi is selected. Returns false when it means nothing.
func plan_click(p: Vector3, px_per_m: float) -> bool:
	if inside and get_parent().take_from_map(p, px_per_m): return true
	var ac := Game.selected; var d := _taxi_desc(ac)
	if d.is_empty(): return false
	var reach := maxf(20.0, 16.0 / px_per_m); var entry := ""
	if d.t == "TAXI":
		var bd := reach * 1.3
		for e in Airport.EXITS:
			var q: float = Airport.nodes["H_" + e].p.distance_to(p)
			if q < bd: bd = q; entry = e
	var name := "" if entry != "" else str(SurfaceRoute.taxiway_at(p, reach).name)
	if entry == "" and not SurfaceRoute.names().has(name): return false
	if plan.is_empty():
		var c: Dictionary = d.cmd.duplicate(true); c.t = d.t
		if d.t == "TAXI" and str(c.get("runway", "")) == "": c.runway = ac.assigned_runway if ac.assigned_runway != "" else Startup.leaving()
		if d.t == "TAXI" and str(c.get("entry", "")) == "": c.entry = Airport.entries(c.runway)[0].name
		plan = {"ac": ac, "cmd": c, "via": []}
	if entry != "":
		var ok := false
		for r in [plan.cmd.runway] + Sim.rwy_config.dep + Airport.RWY.keys():
			if not ok and Airport.entries(r).any(func(e): return e.name == entry): plan.cmd.runway = r; plan.cmd.entry = entry; ok = true
		if not ok: Bus.toast.emit("%s cannot be used for departure" % entry, "info"); return true
	elif plan.via.has(name): plan.via.erase(name)
	else: plan.via.append(name)
	UiKit.click(); _plan_changed()
	return true

func _plan_changed() -> void:
	if not plan.is_empty():
		SurfaceRoute.fill(plan.ac, plan.cmd, plan.via)
		var c := UiKit.composer() # already in the composer: keep it in step
		if c and not c.pending_cmd(plan.cmd.t).is_empty(): _hand_over()
	route_bar.visible = not plan.is_empty(); route_bar.queue_redraw(); top.queue_redraw(); main_view.over.queue_redraw()

func _hand_over() -> void:
	var c := UiKit.composer(); var q: Dictionary = plan.cmd.duplicate(true); q["_custom"] = not plan.via.is_empty()
	if c: c.propose(q)

func use_route() -> void:
	if plan.is_empty(): return
	_hand_over(); UiKit.click("confirm"); plan = {}; _plan_changed()
func undo_route() -> void: if not plan.is_empty(): plan.via.pop_back(); _plan_changed()
func clear_route() -> void: plan = {}; _plan_changed()

func _draw_route_bar() -> void:
	if plan.is_empty(): return
	route_bar.draw_rect(Rect2(Vector2.ZERO, route_bar.size), UiKit.UP); UiKit.hline(route_bar, 0, size.x, 0)
	var x := UiKit.SIDE; UiKit.text(route_bar, Vector2(x, 41), plan.ac.callsign, 25, UiKit.ON, true); x += UiKit.width(plan.ac.callsign, 25, true) + 18.0
	var names: Array = plan.cmd.get("via", [])
	for i in names.size():
		var w := UiKit.width(names[i], 23, true) + 22.0
		if x + w > 520.0: UiKit.text(route_bar, Vector2(x, 40), "...", 22, UiKit.DIM); x += 26.0; break
		UiKit.key(route_bar, Rect2(x, 11, w, 40), names[i], UiKit.KEY_ON if plan.via.has(names[i]) else UiKit.KEY_OFF, 1.0, 23); x += w + 6.0
	var goal := "to %s, runway %s" % [plan.cmd.get("entry", ""), plan.cmd.get("runway", "")] if plan.cmd.t == "TAXI" else "to gate %s" % plan.cmd.get("stand", "")
	UiKit.label(route_bar, Rect2(x + 10, 5, size.x - 300 - x, 28), goal, 22, UiKit.TEXT); UiKit.label(route_bar, Rect2(x + 10, 31, size.x - 300 - x, 26), SurfaceRoute.describe(plan.cmd.get("route", [])), 19, UiKit.DIM); UiKit.label(route_bar, Rect2(size.x - 290, 0, 272, 62), "Key: Use this way", 20, UiKit.WAIT, UiKit.RIGHT)

# ------------------------------------------------------------------ top line and the final from the side
func _draw_top() -> void:
	var n := Sim.aircraft.filter(func(a): return a.on_ground and a.phase not in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED, Aircraft.Phase.CRASHED]).size()
	var where: String = {"field": "Whole field", "gates": "Gates", "follow": "Following " + Game.selected.callsign if Game.selected != null else "Choose a plane to follow", "27R": "Runway " + StripLogic.active_end("09L/27R"), "27L": "Runway " + StripLogic.active_end("09R/27L")}[view]
	var free := UiKit.top(top, size.x, "Ground radar", "%s, %d moving" % [where, n])
	if position_id == &"GND" and plan.is_empty() and not _taxi_desc(Game.selected).is_empty(): UiKit.label(top, Rect2(free[0], 0, free[1] - free[0], TOP_H), "Touch taxiways to draw the way of " + Game.selected.callsign, 20, UiKit.WAIT, UiKit.RIGHT)

## Everybody on the last ten miles, also when planes land on both runways.
func _side_planes() -> Array:
	return finals.filter(func(f): return f.rwy in Sim.rwy_config.arr and f.d < 10.6).slice(0, 6)

## The next one behind the first on the same runway; between two different runways a gap means nothing.
static func _behind(l: Array) -> Variant:
	for i in range(1, l.size()): if l[i].rwy == l[0].rwy: return l[i]
	return null

## The words under the final: who comes first and what it was told, and how much room there is behind it.
func _side_words(l: Array) -> Array:
	if l.is_empty(): return []
	var a: Aircraft = l[0].ac; var mine: bool = a.controller == &"TWR"; var out := []
	out.append([a.callsign, UiKit.ON, true]); out.append([("lands on %s " % l[0].rwy if Sim.rwy_config.arr.size() > 1 else "lands ") + ("in " + UiKit.mmss(l[0].eta) if l[0].eta >= 3.0 else "now"), UiKit.TEXT, false])
	if a.cleared_land: out.append(["cleared to land", UiKit.GO, false])
	elif not mine: out.append(["still with %s" % PanelCommon.desk_name(a.controller), UiKit.DIM, false])
	else: out.append(["not cleared yet", UiKit.WAIT, false])
	return out

var _side_sig := 0
func _side_live() -> void:
	var l := _side_planes(); var sig := hash([Sim.rwy_config.arr, Game.selected, l.map(func(f): return [f.ac.id, snappedf(f.d, 0.02), roundi(f.ac.gs), int(f.eta), f.ac.controller, f.ac.cleared_land, f.ac.emergency])])
	if sig != _side_sig: _side_sig = sig; side.queue_redraw()

func _draw_side() -> void:
	var r := Rect2(Vector2.ZERO, side.size); var arr: Array = Sim.rwy_config.arr
	if final.has_area(): side.draw_rect(r, UiKit.BG); side.draw_rect(r.grow(-1.0), UiKit.LINE2, false, UiKit.HAIR)
	if arr.is_empty(): UiKit.label(side, Rect2(20, 8, 400, 28), "No runway in use for landing", UiKit.S_SMALL, UiKit.DIM); return
	UiKit.final_view(side, r, ("Final %s, miles" if not inside else "Coming in to land on %s, miles to go") % " and ".join(arr)); var l := _side_planes(); _side_labels.begin(); var on_line := UiKit.final_at(r, 0.0, 0.0)
	for f in l:
		var ac: Aircraft = f.ac; var p := UiKit.final_at(r, minf(f.d, 10.2), minf(ac.alt(), 3600.0)); var mine: bool = ac.controller == &"TWR"; var c := UiKit.BAD if PanelCommon.sos(ac) else (UiKit.ARR if mine else UiKit.ARR.darkened(0.35))
		UiKit.plane(side, p, -90.0, c, UiKit.plane_px(ac.type, 27.0), ac.type); _side_labels.add(ac.id, p, ac.callsign, ("%s, " % f.rwy if arr.size() > 1 else "") + "%d kt" % roundi(ac.gs), c, {"r": 13.0, "on": ac == Game.selected, "pref": 2, "dim": 0.0 if mine else 0.3})
	_side_labels.solve(Rect2(8, 34, r.size.x - 16, on_line.y - 48.0), 9.0, [[Rect2(0, on_line.y - 14, r.size.x, 50), 90.0]]); _side_labels.draw(side)
	var b: Variant = _behind(l); var y := r.end.y - (45.0 if b != null else 32.0); var fs := UiKit.S_SMALL
	if l.is_empty(): UiKit.label(side, Rect2(20, y - 14, 400, 28), "Nobody on final", fs, UiKit.DIM); return
	var x := 20.0; for w in _side_words(l): UiKit.text(side, Vector2(x, y), w[0], fs, w[1], w[2]); x += UiKit.width(w[0], fs, w[2]) + 14.0
	if b != null: # and under it the room behind
		var need := Flow.final_need_s(l[0].ac, b.ac); var gap: float = b.eta - l[0].eta; var close := gap < need - 8.0; var room: bool = gap >= need + 55.0; var mixed: bool = l[0].rwy in Sim.rwy_config.dep
		var q := [["Gap behind it", UiKit.DIM, false], ["%.1f mi" % (b.d - l[0].d), UiKit.ON, true], ["Too close, %.1f mi needed" % maxf(2.5, Flow.Separation.wake_need(l[0].ac, b.ac)) if close else ("Far enough apart" if not mixed else ("Room for one departure" if room else "No room for a departure")), UiKit.BAD if close else (UiKit.GO if room or not mixed else UiKit.DIM), false]]
		x = 20.0; for w in q: UiKit.text(side, Vector2(x, y + 27.0), w[0], fs, w[1], w[2]); x += UiKit.width(w[0], fs, w[2]) + 14.0

func _side_input(e: InputEvent) -> void:
	if not (e is InputEventMouse): return
	var id: Variant = _side_labels.at(e.position); var hit: Aircraft = null
	for f in _side_planes(): if f.ac.id == id or UiKit.final_at(Rect2(Vector2.ZERO, side.size), minf(f.d, 10.2), minf(f.ac.alt(), 3600.0)).distance_to(e.position) < 20.0: hit = f.ac
	set_hover(hit)
	if hit and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: PanelCommon.pick(hit); UiKit.click()

# ================================================================== one map window
class View extends Control:
	var panel: Control; var main := true; var f := KitField.new(); var z := 1.0; var c := Vector2(0, -390); var key := ""; var title := ""
	var s: float:                                  ## pixels per metre east to west
		get: return f.s
	var still: Control; var over: Control; var labels := KitLabels.new(1.15)      # a little larger than the kit: read from the chair
	var _solid := []; var _sig := ""; var _box := Rect2()
	var _press := {}
	func _init(p: Control, is_main: bool) -> void:
		panel = p; main = is_main; if main: labels = KitLabels.new(UiKit.Style.MAP_LABELS)
		clip_contents = true; still = Control.new(); over = Control.new(); still.name = "Still"
		for q in [still, over]: q.mouse_filter = Control.MOUSE_FILTER_IGNORE; q.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(q)
		still.draw.connect(_draw_still); over.draw.connect(_draw_over); mouse_exited.connect(func(): panel.set_hover(null)); resized.connect(refresh)
	func look(k: String) -> void:
		key = k; title = panel.PLACES[k][0]; c = Vector2(panel.PLACES[k][1], panel.PLACES[k][2]); refresh()
	func set_zoom(v: float) -> void: z = clampf(v, 1.0, 8.0); refresh()
	func zoom(k: float, at := Vector2.INF) -> void:
		if at == Vector2.INF: at = size * 0.5
		var w := world(at); set_zoom(z * k); var q := world(at); c += Vector2(w.x - q.x, w.z - q.z); refresh()
	## The whole field is stretched north to south so that it fills the screen; from near it is true to scale.
	func refresh() -> void:
		if size.x < 10.0: return
		if main and z < 1.05: f.fit(Rect2(Vector2.ZERO, size)); c = f.mid
		else:
			c = Vector2(clampf(c.x, -1900, 1900), clampf(c.y, -950, 200)); var wide: float = panel.WIDE / z if main else 600.0 * size.x / 470.0
			f.look(Rect2(Vector2.ZERO, size), c, wide, lerpf(KitField.STRETCH, 1.0, clampf((z - 1.0) / 1.5, 0.0, 1.0)) if main else 1.0)
		f.veil = Rect2() if main else Rect2(0, 0, UiKit.width(title, 18) + 24.0, 30.0)
		_solid = f.solid(); still.queue_redraw(); over.queue_redraw()
	func m(p: Vector3) -> Vector2: return f.m(p)
	func world(p: Vector2) -> Vector3: return f.back(p)
	func _still_opt() -> Dictionary:
		var o := {"busy": {}, "closed": {}, "bad": {}, "use": Sim.rwy_config.arr + Sim.rwy_config.dep, "numbers": main or true}
		for k in Airport.PAIRS:
			if PanelCommon.closed_reason(k) != "": o.closed[k] = true
			elif panel.banner.get("urgent", false) and panel.banner.pairs.has(k): o.bad[k] = true
			elif panel.occupied.has(k): o.busy[k] = true
		return o
	func _draw_still() -> void: f.draw(still, _still_opt()); if main: UiKit.scale_bar(still, Vector2(24, size.y - 26), f.s)

	func pick(p: Vector2) -> Aircraft:
		var best: Aircraft = null; var bd := INF
		for ac in Sim.aircraft:
			if not ac.on_ground and ac.pos.y > 400.0: continue
			var d := p.distance_to(m(ac.pos)); var r := maxf(15.0, float(ac.perf().len) * 0.5 * f.s)
			if d < r and d < bd: bd = d; best = ac
		if best: return best
		var id: Variant = labels.at(p); if id is int: for ac in Sim.aircraft: if ac.id == id: return ac
		return null

	func _gui_input(e: InputEvent) -> void:
		if not (e is InputEventMouse): return
		if e is InputEventMouseButton:
			if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				if main: zoom(1.18 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18, e.position)
			elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
				if e.pressed: _press = {"p": e.position, "c": c, "moved": false, "b": e.button_index}
				elif not _press.is_empty():
					var q := _press; _press = {}
					if not q.moved and q.b == MOUSE_BUTTON_LEFT: _click(e.position)
			elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
				if not panel.plan.is_empty(): panel.use_route()
				else: Game.select(null)
		elif e is InputEventMouseMotion:
			if _press.is_empty(): panel.set_hover(pick(e.position)); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if panel.hover else Control.CURSOR_ARROW
			elif main and z > 1.05 and (_press.moved or e.position.distance_to(_press.p) > 8.0):
				_press.moved = true; var d: Vector2 = e.position - _press.p; c = _press.c - Vector2(d.x / f.s, d.y / f.sz); if panel.view == "follow": panel.view = "field"
				refresh()
		accept_event()
	func _click(p: Vector2) -> void:
		var ac := pick(p)
		if ac == Game.selected and ac != null and p.distance_to(m(ac.pos)) > 24.0: ac = null # its own label must not hide the taxiway under it
		if ac and ac != Game.selected: PanelCommon.pick(ac); UiKit.click()
		elif ac == null and not panel.plan_click(world(p), f.s): Game.select(null)

	func _tagged(ac: Aircraft) -> bool:
		if ac == Game.selected or ac == panel.hover or panel.banner.get("ac", {}).has(ac.id): return true
		if not panel.opt.tags: return false
		if ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]: return ac.request != &"" and ac.controller == panel.position_id
		return true
	## What stands under the callsign: type and speed, or in orange what it wants from this desk.
	func _line(ac: Aircraft) -> Array:
		var P := Aircraft.Phase; var a := ac.type + " " if not panel.inside else ""
		if ac.request != &"" and ac.controller == panel.position_id:
			var t := UiKit.mmss(PanelCommon.waited(ac))
			match String(ac.request):
				"TAKEOFF": return [a + "ready " + t, UiKit.WAIT]
				"CROSS": return [a + "cross %s?" % StripLogic.cross_runway(ac), UiKit.WAIT]
				"PUSH": return [a + "pushback " + t, UiKit.WAIT]
				"TAXI", "TAXI_IN": return [a + "taxi " + t, UiKit.WAIT]
				"LANDING": return [a + "wants to land", UiKit.WAIT]
			return [a + "calls " + t, UiKit.WAIT]
		if ac.phase == P.PARKED: return [a + "gate " + ac.stand, Color.TRANSPARENT]
		if ac.phase == P.HOLD_SHORT: return [a + ("cleared" if ac.cleared_takeoff or ac.luaw else ("at " + StripLogic.entry_name(ac) if StripLogic.entry_name(ac) != "" else "waits")), Color.TRANSPARENT]
		if ac.phase == P.LINED_UP: return [a + ("cleared to go" if ac.cleared_takeoff else "lined up"), Color.TRANSPARENT]
		if ac.gs < 1.0: return [a + ("holding" if ac.holding or ac.taxi_nodes.is_empty() else "stopped"), Color.TRANSPARENT]
		return [a + "%d kt" % roundi(ac.gs), Color.TRANSPARENT]

	func live(dt: float) -> void:
		f.planes = []
		for ac in Sim.aircraft: if ac.on_ground: var q := m(ac.pos); if f.rect.grow(20).has_point(q): f.planes.append([q, f.len_px(ac.type, UiKit.Style.MAP_PLANE) * 0.45]); if ac.request == &"CROSS": for i in 12: f.planes.append([Vector2(q.x, m(Vector3(0, 0, -620.0 + i * 30.0)).y), 1.0])      # the dashed way across: letters stand beside it
		var sig := str(_still_opt()) + str(f.letters().map(func(n): return Vector2i(n[1])))
		if sig != _sig: _sig = sig; _solid = f.solid(); still.queue_redraw()
		var full := Rect2(Vector2.ZERO, size); var solid := _solid.duplicate(); labels.begin(); _box = full.grow(-5.0); if not main: _box.position.y += 28.0; _box.size.y -= 28.0
		var terse := not main and Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.on_ground and _tagged(a) and full.has_point(m(a.pos))).size() > int(size.x / 170.0) # a small map with many planes: only who, the large one says the rest
		for ac in Sim.aircraft:
			if (not ac.on_ground and ac.pos.y > 400.0): continue
			var p := m(ac.pos); if not full.has_point(p) or f.veil.has_point(p): continue
			var r := f.len_px(ac.type, UiKit.Style.MAP_PLANE) * 0.5
			if _tagged(ac):
				var l := _line(ac); var bad: bool = panel.banner.get("ac", {}).has(ac.id) or PanelCommon.sos(ac)
				labels.add(ac.id, p, ac.callsign, "" if terse else l[0], UiKit.ac_color(ac), {"on": ac == Game.selected, "r": r, "prio": 3.0 if ac == Game.selected else (2.0 if ac.controller == panel.position_id else 1.0), "pref": 0 if ac.pos.z < -300.0 else 1, "col2": UiKit.BAD if bad else l[1], "dim": 0.0 if ac.controller == panel.position_id or ac == Game.selected else 0.25})
			else: solid.append([Rect2(p, Vector2.ZERO).grow(r * 0.8), 12.0])
		for v in _cars():
			var p := m(v.pos); if full.has_point(p) and panel.opt.tags: labels.add(-1000 - v.id, p, panel.NAMES.get(v.kind, "Vehicle"), "on the runway" if Airport.pair_of(v.pos, 4.0) != "" else ("%d kt" % roundi(v.speed / Units.MS_PER_KT) if v.speed > 1.0 else "waiting"), "car", {"r": 9.0, "prio": 1.5})
		if main: solid.append([Rect2(10, size.y - 48, 260, 44), 90.0]); for q in panel.keep: solid.append([q, 90.0])
		if not panel.banner.is_empty() and main and not panel.inside: solid.append([Rect2(0, 0, size.x, 44), 90.0]); _box = _box.grow_individual(0, -44, 0, 0)
		labels.solve(_box, dt, solid)
		for id in labels.rects.keys(): if not full.grow(1.0).encloses(labels.rects[id]): labels.rects.erase(id)      # better no label than half of one
		var shown := _shown_now(); if shown != _drawn: _drawn = shown; over.queue_redraw()

	## Everything the moving layer shows, as one number: drawn again only when this changes.
	var _drawn := 0
	func _shown_now() -> int:
		var l := [Game.selected, panel.hover, panel.banner, panel.opt, panel.plan, f.s, c, title]; var comp := UiKit.composer(); var full := Rect2(Vector2.ZERO, size).grow(50.0)
		if comp and Game.selected != null: l.append(comp.pending_cmd("TAXI")); l.append(comp.pending_cmd("TAXI_GATE"))
		for ac in Sim.aircraft:
			if not ac.on_ground and ac.pos.y > 400.0: continue
			var p := m(ac.pos); if full.has_point(p): l.append([ac.id, Vector2i(p * 3.0), roundi(ac.heading), ac.phase, ac.request, ac.emergency, ac.controller, ac.taxi_path.size(), ac.taxi_nodes.size(), ac.luaw, ac.cleared_takeoff])
		for v in _cars(): l.append(Vector2i(m(v.pos) * 3.0))
		for it in labels.items: l.append([it.key, it.call, it.text, it.o.get("col2", 0), Vector2i(labels.rects[it.key].position * 2.0) if labels.rects.has(it.key) else 0])
		return hash(l)

	## Fire engines, airfield cars and tugs that are out on the taxiways or runways.
	func _cars() -> Array:
		return Sim.vehicles.filter(func(v): return v.has("pos") and (v.pos.z < -105.0 or v.kind in ["fire", "ops", "follow"] and v.get("lights", false)))

	func _path(ac: Aircraft) -> Array:
		if ac.taxi_path.size() > 1:
			var out := [ac.pos]; var i0 := 0; var bd := INF
			for i in ac.taxi_path.size(): var d: float = ac.taxi_path[i].distance_squared_to(ac.pos); if d < bd: bd = d; i0 = i
			for i in range(i0 + 1, ac.taxi_path.size()): out.append(ac.taxi_path[i])
			return out
		return Array(Airport.smooth_path(Airport.node_points(ac.taxi_nodes), 40.0)) if ac.taxi_nodes.size() > 1 else []

	func _draw_over() -> void:
		var P := Aircraft.Phase; var sel := Game.selected
		# ways ahead
		if panel.opt.routes:
			for ac in Sim.aircraft:
				if ac == sel or not ac.on_ground: continue
				if ac.phase in [P.LANDING_ROLL, P.TAKEOFF_ROLL]:
					var rw := StripLogic.landing_runway(ac); if Airport.RWY.has(rw): f.ahead(over, Airport.RWY[rw].pair, ac.pos.x, Units.dir(Airport.RWY[rw].hdg).x > 0.0, UiKit.ac_color(ac))
				elif ac.controller == panel.position_id and (ac.request != &"" or ac == panel.hover): var w := _path(ac); if w.size() > 1: f.way(over, w, Color(UiKit.ac_color(ac), 0.8))
		var pr: Array = []
		if not panel.plan.is_empty(): pr = panel.plan.cmd.get("route", [])
		elif sel != null:
			var comp := UiKit.composer(); if comp: pr = comp.pending_cmd("TAXI").get("route", comp.pending_cmd("TAXI_GATE").get("route", []))
		if sel != null and sel.on_ground:
			var w := _path(sel); if w.size() > 1: f.way(over, w, UiKit.ON)
			if not sel.is_arrival and sel.phase in [P.HOLD_SHORT, P.LINED_UP] and Airport.RWY.has(sel.assigned_runway):
				var r: Dictionary = Airport.RWY[sel.assigned_runway]; f.way(over, [sel.pos, Vector3(sel.pos.x, 0, Airport.PAIRS[r.pair].z), r.thr + Units.dir(r.hdg) * 3000.0], UiKit.ON)
		if not pr.is_empty(): UiKit.dash(over, PackedVector2Array(Array(Airport.smooth_path(Airport.node_points(pr), 40.0)).map(func(p): return m(p))), UiKit.WAIT, 3.0, 9.0, 5.0)
		if main and sel != null and sel.on_ground and not sel.is_arrival: # the holding point it goes to
			var e := StripLogic.entry_name(sel); if Airport.nodes.has("H_" + e): f.stop_bar(over, "H_" + e, UiKit.GO if sel.luaw or sel.cleared_takeoff else UiKit.BAD, 4.0)
		for v in _cars(): f.car(over, v.pos, UiKit.BAD if v.kind == "fire" else UiKit.CAR)
		# planes that stay for days, then those that fly
		for q in LongStay.list:
			var lp := m(q.pos); if Rect2(Vector2.ZERO, size).grow(50).has_point(lp): UiKit.plane(over, lp, f.turn(q.heading), Color(UiKit.M_PARKED, 0.6), f.len_px(q.type, UiKit.Style.MAP_PLANE) * (0.72 if not f.close() else 1.0), q.type)
		for ac in Sim.aircraft:
			if not ac.on_ground and ac.pos.y > 400.0: continue
			var p := m(ac.pos); if not Rect2(Vector2.ZERO, size).grow(50).has_point(p): continue
			var quiet: bool = ac.phase in [P.PARKED, P.ARRIVED] and ac.request == &""; var bad: bool = panel.banner.get("ac", {}).has(ac.id) or ac.phase == P.CRASHED or PanelCommon.sos(ac)
			var col := UiKit.BAD if bad else (UiKit.M_PARKED if quiet else UiKit.ac_color(ac)); var l := f.len_px(ac.type, UiKit.Style.MAP_PLANE) * (0.72 if quiet and not f.close() else 1.0)
			UiKit.plane(over, p, f.turn(ac.heading), col, l, ac.type)
			if ac == sel: over.draw_arc(p, l * 0.5 + 6.0, 0, TAU, 48, UiKit.ON, 2.0, true)
			elif ac == panel.hover: over.draw_arc(p, l * 0.5 + 6.0, 0, TAU, 48, UiKit.DIM, 1.5, true)
		labels.draw(over)
		if not main: UiKit.inset(over, Rect2(Vector2.ZERO, size).grow(1.0), title); return
		if not panel.banner.is_empty() and not panel.inside:
			var r := Rect2(0, 0, size.x, 42); var bad: bool = panel.banner.get("urgent", true); over.draw_rect(r, UiKit.BAD_BG if bad else UiKit.WAIT_BG); UiKit.hline(over, 0, size.x, 42); over.draw_rect(Rect2(0, 0, 6, 42), UiKit.BAD if bad else UiKit.WAIT)
			UiKit.label(over, Rect2(UiKit.SIDE, 0, size.x - 36, 42), panel.banner.text, 24, UiKit.BAD if bad else UiKit.WAIT, UiKit.LEFT, true)
