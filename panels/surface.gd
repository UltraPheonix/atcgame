extends Control
## Surface movement display (ASDE-X style) for Ground and Tower: the airport from above with everything that moves on it.
## Click an aircraft to select it, wheel zooms, drag pans. At Ground, with an aircraft selected, clicking taxiways and
## holding points in order draws a route; right click or "Use route" hands it to the composer.

const Map := preload("res://panels/surface_map.gd")
const Tags := preload("res://panels/radar_tags.gd")
const Flow := preload("res://tower/interior/flow.gd")
const Fake := preload("res://ui/composer_fake.gd")
const TOP_H := 50.0
const BOT_H := 56.0
const LOW_H := 276.0       ## strip with the two close-up windows and the lists
const HOME_C := Vector2(0, -350)
const VIEWS := { # close-ups: name -> [centre x, z, px per metre]
	"27L": ["Hold for 27L", 1500.0, -290.0, 0.9], "09R": ["Hold for 09R", -1500.0, -290.0, 0.9], "27R": ["Hold for 27R", 1380.0, -690.0, 0.9], "09L": ["Hold for 09L", -1200.0, -690.0, 0.9],
	"west": ["Terminal west", -430.0, -25.0, 1.15], "mid": ["Terminal centre", -40.0, -25.0, 1.15], "east": ["Terminal east", 450.0, -25.0, 1.15], "ramp": ["East ramp", 1010.0, -25.0, 1.15], "cargo": ["Cargo", -1160.0, -25.0, 1.15],
}

var position_id: StringName = &"GND"
var main_view: View
var insets: Array[View] = []
var lists: Control
var top: Control
var bottom: HBoxContainer
var route_bar: Control
var show_low := true
var opt := {"stands": true, "vehicles": true, "tags": true}
var hover: Aircraft = null
var occupied := {}         ## runway pair -> Array of aircraft / vehicles on it
var hot := {}              ## runway pair -> true: taken or about to be
var finals := []           ## [{ac, rwy, d (nm), eta (s)}] nearest first
var queue := []            ## departures waiting at the runway
var banner := {}           ## {text, ac: {id: true}, pairs: runways it is about, urgent: bool}
var plan := {}             ## route being built: {ac, cmd, via}
var _btn := {}
var _t := 0.0
var _slow := 0.0
var _screen: Node = null

func setup(ctx: Dictionary) -> void:
	position_id = ctx.get("position", &"GND")

func _ready() -> void:
	clip_contents = true; theme = UiKit.theme(); mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = UiKit.BG; bg.size = size; bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	main_view = View.new(self, true); add_child(main_view)
	for i in 2: var v := View.new(self, false); insets.append(v); add_child(v)
	lists = Control.new(); lists.draw.connect(_draw_lists); lists.gui_input.connect(_lists_input); add_child(lists)
	top = Control.new(); top.size = Vector2(size.x, TOP_H); top.draw.connect(_draw_top); add_child(top)
	bottom = HBoxContainer.new(); bottom.position = Vector2(10, size.y - BOT_H + 7); bottom.size = Vector2(size.x - 20, BOT_H - 14); bottom.add_theme_constant_override("separation", 8); add_child(bottom)
	route_bar = Control.new(); route_bar.visible = false; route_bar.mouse_filter = Control.MOUSE_FILTER_STOP; route_bar.draw.connect(_draw_route_bar); add_child(route_bar)
	_build_buttons(); _build_route_bar(); _default_insets(); _layout(); home()
	Bus.runway_config_changed.connect(func(_c): _default_insets()); Bus.selection_changed.connect(_on_select)
	Bus.shift_started.connect(func(_c): _default_insets(); plan = {}; _plan_changed()); Bus.command_executed.connect(func(a, c): if not plan.is_empty() and plan.ac == a and c.get("t", "") in ["TAXI", "TAXI_GATE"]: plan = {}; _plan_changed())
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	_scan()

func _default_insets() -> void:
	var dep: String = Sim.rwy_config.dep[0]; var arr: String = Sim.rwy_config.arr[0]
	if position_id == &"TWR": insets[0].look(dep); insets[1].look("09R" if arr == "27R" else "27L") # departures waiting, arrivals crossing
	else: insets[0].look("west"); insets[1].look("east")
	if position_id == &"TWR" and insets[1].key == dep: insets[1].look(arr)

func _layout() -> void:
	var y1 := size.y - BOT_H - (LOW_H if show_low else 0.0)
	main_view.position = Vector2(0, TOP_H); main_view.size = Vector2(size.x, y1 - TOP_H); main_view.refresh()
	var w := 580.0
	for i in 2:
		insets[i].visible = show_low; insets[i].position = Vector2(10 + i * (w + 10), y1 + 6); insets[i].size = Vector2(w, LOW_H - 8); insets[i].refresh()
	lists.visible = show_low; lists.position = Vector2(20 + 2 * (w + 5), y1 + 6); lists.size = Vector2(size.x - lists.position.x - 10, LOW_H - 8)
	route_bar.size = Vector2(980, BOT_H); route_bar.position = Vector2(size.x - 990, size.y - BOT_H)

func home() -> void:
	var y := main_view.size.y; main_view.s = minf((size.x - 30.0) / 3440.0, (y - 24.0) / 1120.0); main_view.c = HOME_C; main_view.refresh()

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

func _process(d: float) -> void:
	_t -= d; _slow -= d
	if _t > 0.0 or (_screen and not _screen.on_screen.is_on_screen()): return
	var step := maxf(d, 0.09 - _t); _t = 0.09
	_scan(); main_view.live(step)
	if show_low:
		for v in insets: v.live(step)
	if _slow <= 0.0: _slow = 0.4; top.queue_redraw(); lists.queue_redraw(); _check_plan()

func eta_text(rwy: String) -> String:
	for f in finals: if f.rwy == rwy: return "%s %s" % [f.ac.callsign, UiKit.mmss(f.eta)]
	return ""

# ------------------------------------------------------------------ route building (Ground)
func _taxi_desc(ac: Aircraft) -> Dictionary:
	if ac == null or position_id != &"GND" or ac.controller != &"GND" or not Game.is_player(&"GND"): return {}
	for d in (Fake.commands(ac, &"GND") if Fake.sim_is_stub() else Sim.available_commands(ac, &"GND")):
		if d.t in ["TAXI", "TAXI_GATE"] and d.enabled: return d
	return {}

func _on_select(ac) -> void:
	if not plan.is_empty() and plan.ac != ac: plan = {}; _plan_changed()
	main_view.over.queue_redraw()

func _check_plan() -> void:
	if not plan.is_empty() and (_taxi_desc(plan.ac).is_empty() or not Sim.aircraft.has(plan.ac)): plan = {}; _plan_changed()

## A click on the pavement while an aircraft that can taxi is selected. Returns false when it means nothing.
func plan_click(p: Vector3, px_per_m: float) -> bool:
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
		if d.t == "TAXI" and str(c.get("runway", "")) == "": c.runway = ac.assigned_runway if ac.assigned_runway != "" else Sim.rwy_config.dep[0]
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
	route_bar.visible = not plan.is_empty(); route_bar.queue_redraw(); main_view.over.queue_redraw()

func _hand_over() -> void:
	var c := UiKit.composer(); var q: Dictionary = plan.cmd.duplicate(true); q["_custom"] = not plan.via.is_empty()
	if c: c.propose(q)

func use_route() -> void:
	if plan.is_empty(): return
	_hand_over(); UiKit.click("confirm"); plan = {}; _plan_changed()

func _build_route_bar() -> void:
	var x := 980.0 - 12.0
	for b in [["Use route", UiKit.Btn.PRIMARY, 140.0, use_route], ["Clear", UiKit.Btn.NORMAL, 84.0, func(): plan = {}; _plan_changed()], ["Undo", UiKit.Btn.NORMAL, 84.0, func(): plan.via.pop_back(); _plan_changed()]]:
		x -= b[2]; var q := UiKit.Btn.new(b[0], b[1], 20, Vector2(b[2], 42)); q.position = Vector2(x, 7); q.size = Vector2(b[2], 42); q.pressed.connect(b[3]); route_bar.add_child(q); x -= 8.0

func _draw_route_bar() -> void:
	if plan.is_empty(): return
	UiKit.box(route_bar, Rect2(Vector2.ZERO, route_bar.size), UiKit.BG, 6, UiKit.ACCENT, 1)
	var x := 16.0; UiKit.text(route_bar, Vector2(x, 37), plan.ac.callsign, 22, UiKit.ac_color(plan.ac), true); x += UiKit.width(plan.ac.callsign, 22, true) + 16.0
	var names: Array = plan.cmd.get("via", [])
	for i in names.size():
		var w := UiKit.width(names[i], 22, true) + 14.0; var own: bool = plan.via.has(names[i])
		if x + w > 560.0: UiKit.text(route_bar, Vector2(x, 36), "...", 20, UiKit.DIM); x += 24.0; break
		UiKit.box(route_bar, Rect2(x, 13, w, 32), Color("123243") if own else UiKit.RAISED, 4, UiKit.ACCENT if own else UiKit.LINE, 1); UiKit.label(route_bar, Rect2(x, 13, w, 32), names[i], 22, UiKit.TEXT if own else UiKit.DIM, UiKit.CENTER, true); x += w + 6.0
	var goal := "to %s, %s" % [plan.cmd.get("entry", ""), plan.cmd.get("runway", "")] if plan.cmd.t == "TAXI" else "to stand %s" % plan.cmd.get("stand", "")
	UiKit.label(route_bar, Rect2(x + 6, 6, 626 - x, 24), goal, 20, UiKit.TEXT); UiKit.label(route_bar, Rect2(x + 6, 30, 626 - x, 22), SurfaceRoute.describe(plan.cmd.get("route", [])), 20, UiKit.DIM)

# ------------------------------------------------------------------ strips and lists
func _build_buttons() -> void:
	var add := func(id: String, t: String, f: Callable, w: float) -> void:
		var b := UiKit.Btn.new(t, UiKit.Btn.NORMAL, 20, Vector2(w, BOT_H - 14)); b.pressed.connect(func(): f.call(); _sync()); _btn[id] = b; bottom.add_child(b)
	add.call("out", "-", func(): main_view.zoom(1.0 / 1.35), 54.0); add.call("in", "+", func(): main_view.zoom(1.35), 54.0); add.call("home", "Whole field", home, 150.0)
	add.call("low", "Close-ups", func(): show_low = not show_low; var z := main_view.s; _layout(); (home() if z < 0.6 else main_view.refresh()), 136.0)
	add.call("tags", "Data tags", func(): opt.tags = not opt.tags, 130.0); add.call("stands", "Stands", func(): opt.stands = not opt.stands; for v in [main_view] + insets: v.refresh(), 110.0); add.call("vehicles", "Vehicles", func(): opt.vehicles = not opt.vehicles, 122.0)
	var sp := Label.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; sp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; sp.size_flags_vertical = Control.SIZE_FILL
	sp.add_theme_font_size_override("font_size", 20); sp.add_theme_color_override("font_color", UiKit.FAINT); sp.text = "Select an aircraft, then click taxiways to draw its route" if position_id == &"GND" else ""; bottom.add_child(sp)
	_sync()

func _sync() -> void:
	_btn.low.on = show_low; _btn.tags.on = opt.tags; _btn.stands.on = opt.stands; _btn.vehicles.on = opt.vehicles

func _draw_top() -> void:
	top.draw_rect(Rect2(0, 0, size.x, TOP_H), UiKit.BG); top.draw_line(Vector2(0, TOP_H - 1), Vector2(size.x, TOP_H - 1), UiKit.LINE, 2.0)
	var wx := Sim.wx; var x := 18.0
	for i in [["", "%s:%02d" % [UiKit.clock(), int(fposmod(Sim.hour * 3600.0, 60.0))], UiKit.TEXT], ["Wind", PanelCommon.mean_wind(), UiKit.TEXT], ["Altim", "%.2f" % wx.altimeter, UiKit.TEXT], ["Info", str(Sim.atis.get("letter", "A")), UiKit.WARN if Sim.atis.get("stale", false) else UiKit.TEXT],
			["RVR" if wx.rvr_ft < 6000.0 else "Vis", "%d ft" % int(snappedf(wx.rvr_ft, 100.0)) if wx.rvr_ft < 6000.0 else PanelCommon.miles(wx.vis_sm), UiKit.WARN if wx.rvr_ft < 6000.0 else UiKit.TEXT], ["Land", " ".join(Sim.rwy_config.arr), UiKit.ARR], ["Depart", " ".join(Sim.rwy_config.dep), UiKit.DEP]]:
		if i[0] != "": UiKit.text(top, Vector2(x, 33), i[0], 20, UiKit.DIM); x += UiKit.width(i[0], 20) + 9.0
		UiKit.text(top, Vector2(x, 33), i[1], 21, i[2], true); x += UiKit.width(i[1], 21, true) + 34.0
	var n := Sim.aircraft.filter(func(a): return a.on_ground and a.phase not in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]).size()
	UiKit.label(top, Rect2(size.x - 260, 0, 242, TOP_H), "%d moving" % n, 20, UiKit.DIM, UiKit.RIGHT)

func _rows() -> Array: # [{y, ac}]
	var o := []; var y := 30.0
	for f in finals.slice(0, 4): o.append({"y": y, "ac": f.ac, "f": f}); y += 27.0
	y = 164.0
	for a in queue.slice(0, 4): o.append({"y": y, "ac": a}); y += 27.0
	return o

func _draw_lists() -> void:
	var w := lists.size.x
	UiKit.box(lists, Rect2(Vector2.ZERO, lists.size), Color("0b161f"), 5, UiKit.LINE, 1)
	UiKit.text(lists, Vector2(12, 23), "On final", 20, UiKit.ARR, true); UiKit.text(lists, Vector2(12, 157), "Holding for departure", 20, UiKit.DEP, true); lists.draw_line(Vector2(10, 134), Vector2(w - 10, 134), UiKit.LINE)
	if finals.is_empty(): UiKit.text(lists, Vector2(12, 54), "Nobody", 20, UiKit.FAINT)
	else: UiKit.label(lists, Rect2(230, 3, 120, 26), "lands in", 20, UiKit.DIM, UiKit.RIGHT)
	if queue.is_empty(): UiKit.text(lists, Vector2(12, 186), "Nobody", 20, UiKit.FAINT)
	else: UiKit.label(lists, Rect2(230, 137, 120, 26), "waits", 20, UiKit.DIM, UiKit.RIGHT)
	for r in _rows():
		var ac: Aircraft = r.ac; var y: float = r.y; var box := Rect2(5, y, w - 10, 26)
		if ac == Game.selected or ac == hover: UiKit.box(lists, box, Color("173443") if ac == Game.selected else UiKit.RAISED2, 3)
		UiKit.label(lists, Rect2(12, y, 88, 26), ac.callsign, 20, UiKit.TEXT, UiKit.LEFT, true)
		UiKit.label(lists, Rect2(106, y, 54, 26), ac.type, 20, UiKit.DIM)
		if r.has("f"):
			var f: Dictionary = r.f; var late: bool = f.eta < 60.0 and not ac.cleared_land
			UiKit.label(lists, Rect2(160, y, 48, 26), f.rwy, 20, UiKit.TEXT)
			UiKit.label(lists, Rect2(206, y, 86, 26), "%.1f nm" % f.d, 20, UiKit.DIM, UiKit.RIGHT)
			UiKit.label(lists, Rect2(294, y, 56, 26), UiKit.mmss(f.eta), 20, UiKit.ALERT if late and UiKit.blink() else UiKit.TEXT, UiKit.RIGHT, true)
			if ac.cleared_land: UiKit.tick(lists, Vector2(w - 24, y + 13), 7.0, UiKit.GOOD, 3.0)
			else: lists.draw_arc(Vector2(w - 24, y + 13), 6.0, 0, TAU, 20, UiKit.ALERT if late else UiKit.FAINT, 2.0, true)
		else:
			UiKit.label(lists, Rect2(160, y, 48, 26), ac.assigned_runway, 20, UiKit.TEXT); UiKit.label(lists, Rect2(212, y, 74, 26), ac.fix, 20, UiKit.DIM)
			UiKit.label(lists, Rect2(294, y, 56, 26), UiKit.mmss(Sim.time - ac.request_time), 20, UiKit.WARN if Sim.time - ac.request_time > 120.0 else UiKit.TEXT, UiKit.RIGHT, true)

func _lists_input(e: InputEvent) -> void:
	if not (e is InputEventMouse): return
	var hit: Aircraft = null
	for r in _rows(): if e.position.y >= r.y and e.position.y < r.y + 27.0: hit = r.ac
	set_hover(hit)
	if hit and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: Game.select(hit); UiKit.click(); lists.queue_redraw()

func set_hover(ac: Aircraft) -> void:
	if hover == ac: return
	if Game.hovered == hover or ac != null: Game.hovered = ac
	hover = ac; lists.queue_redraw()

# ================================================================== one map window
class View extends Control:
	var panel: Control; var main := true; var s := 0.45; var c := Vector2.ZERO; var key := ""; var title := ""
	var still: Control; var lett: Control; var over: Control; var tags := Tags.new(); var rects := {}; var words := []; var ends := []; var note := {}
	var _under: Array[Rect2] = []   ## what the letters have to give way to
	var _field := []                ## [[Rect2, weight]] runways and holding bars: a tag lies on them only when there is no better place
	var _press := {}; var _mouse := Vector2.ZERO; var _title: UiKit.Btn
	func _init(p: Control, is_main: bool) -> void:
		panel = p; main = is_main; clip_contents = true
		still = Control.new(); lett = Control.new(); over = Control.new()
		for q in [still, lett, over]: q.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(q)
		still.draw.connect(func(): Map.still(still, self)); lett.draw.connect(func(): Tags.write(lett, words)); over.draw.connect(_draw_over)
		mouse_exited.connect(func(): panel.set_hover(null))
	func _ready() -> void:
		if main: return
		_title = UiKit.Btn.new("", UiKit.Btn.NORMAL, 20, Vector2(200, 34)); _title.position = Vector2(8, 8); _title.size = Vector2(206, 34); _title.tooltip_text = "Click for the next view"; _title.pressed.connect(_next); add_child(_title); _title.text = title
	func _next() -> void: var k := VIEWS.keys(); look(k[(k.find(key) + 1) % k.size()])
	func look(k: String) -> void:
		key = k; title = VIEWS[k][0]; c = Vector2(VIEWS[k][1], VIEWS[k][2]); s = VIEWS[k][3]
		if _title: _title.text = title
		refresh()
	func refresh() -> void:
		words = Map.names(self, panel.opt); Tags.settle(words, _under); _field = []
		for k in Airport.PAIRS: var q: Dictionary = Airport.PAIRS[k]; var a := m(Vector3(q.x0, 0, q.z - 22.5)); _field.append([Rect2(a, m(Vector3(q.x1, 0, q.z + 22.5)) - a), 24.0])
		for n in Airport.nodes.values(): if n.kind == "hold": _field.append([Rect2(m(n.p), Vector2.ZERO).grow(9.0), 4.0])
		for q in [still, lett, over]: q.size = size; q.queue_redraw()
	func m(p: Vector3) -> Vector2: return size * 0.5 + (Vector2(p.x, p.z) - c) * s
	func world(p: Vector2) -> Vector3: var q := (p - size * 0.5) / s + c; return Vector3(q.x, 0, q.y)
	func zoom(k: float, at := Vector2.INF) -> void:
		if at == Vector2.INF: at = size * 0.5
		var w := world(at); s = clampf(s * k, 0.3, 6.0); var q := world(at); c += Vector2(w.x - q.x, w.z - q.z); _limit(); refresh()
	func _limit() -> void: c = Vector2(clampf(c.x, -1900, 1900), clampf(c.y, -950, 250))

	func pick(p: Vector2) -> Aircraft:
		var best: Aircraft = null; var bd := INF
		for ac in Sim.aircraft:
			if not ac.on_ground and ac.pos.y > 400.0: continue
			var d := p.distance_to(m(ac.pos)); var r := maxf(15.0, float(ac.perf().len) * 0.5 * s)
			if d < r and d < bd: bd = d; best = ac
		if best: return best
		for id in rects:
			if rects[id].has_point(p):
				for ac in Sim.aircraft: if ac.id == id: return ac
		return null

	func _gui_input(e: InputEvent) -> void:
		if not (e is InputEventMouse): return
		_mouse = e.position
		if e is InputEventMouseButton:
			if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom(1.18, e.position)
			elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom(1.0 / 1.18, e.position)
			elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
				if e.pressed: _press = {"p": e.position, "c": c, "moved": false, "b": e.button_index}
				elif not _press.is_empty():
					var q := _press; _press = {}
					if not q.moved and q.b == MOUSE_BUTTON_LEFT: _click(e.position)
			elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
				if not panel.plan.is_empty(): panel.use_route()
				else: Game.select(null)
		elif e is InputEventMouseMotion:
			if _press.is_empty(): panel.set_hover(pick(e.position)); mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if panel.hover else Control.CURSOR_ARROW; over.queue_redraw()
			elif _press.moved or e.position.distance_to(_press.p) > 8.0: _press.moved = true; c = _press.c - (e.position - _press.p) / s; _limit(); refresh()
		accept_event()
	func _click(p: Vector2) -> void:
		var ac := pick(p)
		if ac == Game.selected and ac != null and p.distance_to(m(ac.pos)) > 24.0: ac = null # its own data tag must not hide the taxiway under it
		if ac and ac != Game.selected: Game.select(ac); UiKit.click()
		elif ac == null and not panel.plan_click(world(p), s): Game.select(null)
		over.queue_redraw()

	func _tagged(ac: Aircraft) -> bool:
		if ac == Game.selected or ac == panel.hover or panel.banner.get("ac", {}).has(ac.id): return true
		if not panel.opt.tags: return false
		if ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]: return ac.request != &"" and (ac.controller == panel.position_id or s > 0.9)
		return true
	func _lines(ac: Aircraft) -> Array:
		var l2 := ""
		if ac.is_arrival: l2 = "stand " + ac.stand if ac.stand != "" and ac.on_ground else ac.approach_runway
		elif ac.phase == Aircraft.Phase.PARKED: l2 = {"CLEARANCE": "clearance", "PUSH": "push", "TAXI": "taxi"}.get(String(ac.request), ac.fix)
		else: l2 = ac.assigned_runway + " " + ac.fix
		return [ac.callsign, "%s %s" % [ac.type, l2]]

	func live(dt: float) -> void:
		var items := []; var box := Rect2(Vector2(3, 3 if main else 46), size - Vector2(6, 6 if main else 49)); var alive := {}
		for ac in Sim.aircraft:
			var p := m(ac.pos)
			if (not ac.on_ground and ac.pos.y > 400.0) or not Rect2(Vector2.ZERO, size).has_point(p) or not _tagged(ac): continue
			alive[ac.id] = true; var l := _lines(ac)
			items.append({"key": ac.id, "p": p, "size": Vector2(maxf(UiKit.width(l[0], 20, true), UiKit.width(l[1], 20)) + 14.0, 47.0), "prio": 3.0 if ac == Game.selected else (2.0 if ac.controller == panel.position_id else 1.0), "pref": 0 if ac.pos.z < -300.0 else 1})
		# what the tags should leave free
		ends = _ends(); note = _banner(); var full := Rect2(Vector2.ZERO, size); var solid := _field.duplicate(); _under = []
		for w in words: solid.append([w.r, w.w])
		for e in ends: for q in [e.r, e.chip]: if q.size.x > 0.0: solid.append([q.grow(3.0), 90.0]); _under.append(q)
		if not note.is_empty(): solid.append([note.r.grow(4.0), 90.0]); _under.append(note.r)
		if not main: _under.append(Rect2(0, 0, 220, 46)) # the button with the name of the view
		for ac in Sim.aircraft:
			var p := m(ac.pos); var still_there: bool = ac.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]
			if (not ac.on_ground and ac.pos.y > 400.0) or not full.has_point(p): continue
			var q := Rect2(p, Vector2.ZERO).grow(maxf(10.0, float(ac.perf().len) * 0.4 * s))
			if not alive.has(ac.id): solid.append([q, 6.0 if still_there else 22.0])
			if not still_there: _under.append(Rect2(p, Vector2.ZERO).grow(maxf(10.0, float(ac.perf().len) * 0.5 * s))) # the whole length of it: no letter under the nose
		tags.forget(alive); var r := maxf(10.0, 18.0 * s)
		rects = tags.place(items, box, [r + 8.0, r + 34.0, r + 70.0, r + 110.0, r + 155.0], dt, r * 1.6, solid); over.queue_redraw()
		for q: Rect2 in rects.values(): _under.append(q.grow(1.0))
		if Tags.settle(words, _under): lett.queue_redraw()

	func _path(nodes: Array, col: Color, w: float, dashed := false) -> void:
		if nodes.size() < 2: return
		var pts := PackedVector2Array()
		for p in Airport.smooth_path(Airport.node_points(nodes), 40.0): pts.append(m(p))
		_line(pts, col, w, dashed)
	func _line(pts: PackedVector2Array, col: Color, w: float, dashed: bool) -> void:
		if pts.size() < 2: return
		if dashed:
			var acc := 0.0
			for i in range(1, pts.size()):
				if fposmod(acc, 20.0) < 12.0: over.draw_line(pts[i - 1], pts[i], col, w, true)
				acc += pts[i].distance_to(pts[i - 1])
		else: over.draw_polyline(pts, col, w, true)
		var n := pts.size(); UiKit.tri(over, pts[n - 1], w * 2.6, rad_to_deg((pts[n - 1] - pts[maxi(0, n - 4)]).angle()) + 90.0, col)

	func _draw_over() -> void:
		var P := Aircraft.Phase; var sel := Game.selected; var bl := UiKit.blink(2.0)
		# runways: tinted while occupied, red when that is dangerous
		for k in Airport.PAIRS:
			var q: Dictionary = Airport.PAIRS[k]; var a := m(Vector3(q.x0 - 60, 0, q.z - 22.5)); var r := Rect2(a, m(Vector3(q.x1 + 60, 0, q.z + 22.5)) - a)
			if Sim.closed_runways.has(k): # as on the live table: dark red with crosses
				over.draw_rect(r, Color(0.45, 0.07, 0.05, 0.5)); for x in [0.08, 0.36, 0.64, 0.92]: UiKit.cross(over, Vector2(lerpf(r.position.x, r.end.x, x), r.get_center().y), clampf(r.size.y * 0.35, 7.0, 16.0), UiKit.ALERT, 4.0)
			if panel.occupied.has(k):
				var bad: bool = panel.banner.get("urgent", false) and panel.banner.pairs.has(k)
				over.draw_rect(r, Color(UiKit.ALERT, 0.36 if bl else 0.18) if bad else Color("c98f2e", 0.24)); over.draw_rect(r, UiKit.ALERT if bad else Color("c98f2e"), false, 2.0)
		Map.hold_bars(over, self, panel.hot)
		# routes
		var show: Array = []
		for ac in [panel.hover, sel]:
			if ac != null and ac.on_ground and not show.has(ac): show.append(ac)
		for ac in show:
			var col := Color(UiKit.ac_color(ac), 0.9 if ac == sel else 0.55)
			if ac.taxi_path.size() > 1:
				var pts := PackedVector2Array([m(ac.pos)]); var i0 := 0; var bd := INF
				for i in ac.taxi_path.size():
					var d: float = ac.taxi_path[i].distance_squared_to(ac.pos)
					if d < bd: bd = d; i0 = i
				for i in range(i0 + 1, ac.taxi_path.size()): pts.append(m(ac.taxi_path[i]))
				_line(pts, col, maxf(2.5, 3.0 * s), false)
			elif ac.taxi_nodes.size() > 1: _path(ac.taxi_nodes, col, maxf(2.5, 3.0 * s))
		var pr: Array = []
		if not panel.plan.is_empty(): pr = panel.plan.cmd.get("route", [])
		elif sel != null:
			var comp := UiKit.composer()
			if comp: pr = comp.pending_cmd("TAXI").get("route", comp.pending_cmd("TAXI_GATE").get("route", []))
		if not pr.is_empty(): _path(pr, UiKit.ACCENT, maxf(3.0, 3.6 * s), true)
		# vehicles
		if panel.opt.vehicles:
			for v in Sim.vehicles:
				var p := m(v.get("pos", Vector3.ZERO))
				if not Rect2(Vector2.ZERO, size).has_point(p): continue
				var vc := UiKit.ALERT if v.get("kind", "") == "fire" else (Color("f0a13c") if v.get("lights", false) else Color("8f9a78")); var k := maxf(3.2, 2.6 * s)
				over.draw_set_transform(p, deg_to_rad(v.get("heading", 0.0))); over.draw_rect(Rect2(-k * 0.6, -k, k * 1.2, k * 2.0), vc); over.draw_set_transform(Vector2.ZERO)
		# aircraft
		for ac in Sim.aircraft:
			if not ac.on_ground and ac.pos.y > 400.0: continue
			var p := m(ac.pos)
			if not Rect2(Vector2.ZERO, size).grow(50).has_point(p): continue
			var quiet: bool = ac.phase in [P.PARKED, P.ARRIVED] and ac.request == &""; var col := Color("5b7484") if quiet else UiKit.ac_color(ac); var bad: bool = panel.banner.get("ac", {}).has(ac.id) or ac.phase == P.CRASHED or ac.emergency != ""
			if bad: col = UiKit.ALERT
			Map.aircraft(over, self, ac, col, Color.WHITE if ac == sel else (UiKit.ACCENT if ac == panel.hover else Color.TRANSPARENT))
			if ac == sel or bad and bl: over.draw_arc(p, maxf(17.0, float(ac.perf().len) * 0.62 * s), 0, TAU, 48, UiKit.ALERT if bad else UiKit.ACCENT, 2.2, true)
			if ac.on_ground and ac.gs > 3.0 and not quiet: over.draw_line(p + _dir(ac) * maxf(12.0, float(ac.perf().nose) * s), p + _dir(ac) * (maxf(12.0, float(ac.perf().nose) * s) + ac.gs * 0.8), col, 2.0, true)
		# data tags: first all the leader lines, so that none runs over a text
		var tagged := Sim.aircraft.filter(func(a): return rects.has(a.id))
		for ac: Aircraft in tagged:
			var p := m(ac.pos); var q := Tags.attach(p, rects[ac.id]); var d := q - p; var e := maxf(10.0, float(ac.perf().len) * 0.45 * s)
			if d.length() > e: over.draw_line(p + d.normalized() * e, q, Color(UiKit.ac_color(ac), 0.7), 1.4, true)
		for ac: Aircraft in tagged:
			var r: Rect2 = rects[ac.id]; var mine: bool = ac.controller == panel.position_id; var col := UiKit.ac_color(ac); var bad: bool = panel.banner.get("ac", {}).has(ac.id)
			var calls: bool = mine and ac.request != &""
			UiKit.box(over, r, Color(UiKit.BG, 0.86) if not bad else Color("5a1512"), 3, UiKit.ACCENT if ac == sel else (UiKit.ALERT if bad else (UiKit.WARN if calls and UiKit.blink(1.2) else Color(UiKit.LINE, 0.9))), 2 if ac == sel or calls or bad else 1)
			var l := _lines(ac); UiKit.label(over, Rect2(r.position + Vector2(7, 2), Vector2(r.size.x - 9, 22)), l[0], 20, col if mine or ac == sel else UiKit.mix(col, UiKit.DIM, 0.5), UiKit.LEFT, true); UiKit.label(over, Rect2(r.position + Vector2(7, 23), Vector2(r.size.x - 9, 22)), l[1], 20, UiKit.TEXT if mine else UiKit.DIM)
		for e in ends: # runway numbers and the next landing, on top of everything
			UiKit.label(over, e.r, e.id, 24, e.col, UiKit.CENTER, true)
			if e.t != "": UiKit.box(over, e.chip, Color("33290f", 0.95), 4, UiKit.ARR, 1); UiKit.label(over, e.chip, e.t, 20, UiKit.ARR, UiKit.CENTER, true)
		if not note.is_empty():
			UiKit.box(over, note.r, Color("c22b1f") if bl and note.urgent else Color("6e1711"), 6, Color("ffb3aa"), 2)
			for i in note.lines.size(): UiKit.label(over, Rect2(note.r.position + Vector2(10, 3 + i * note.lh), Vector2(note.r.size.x - 20, note.lh)), note.lines[i], note.fs, Color.WHITE, UiKit.CENTER, true)
		if not main: over.draw_rect(Rect2(Vector2.ZERO, size), UiKit.LINE2, false, 2.0)

	static func _dir(ac: Aircraft) -> Vector2: return Vector2(0, -1).rotated(deg_to_rad(ac.track if ac.gs > 1.0 else ac.heading))

	## Runway numbers off the ends of the runways and, beside those in use for landing, who comes next: [{id, r, col, t, chip}]
	func _ends() -> Array:
		var out := []
		for id in Airport.RWY:
			var r: Dictionary = Airport.RWY[id]; var p := m(r.thr - Units.dir(r.hdg) * 95.0); var arr: bool = Sim.rwy_config.arr.has(id); var use: bool = arr or Sim.rwy_config.dep.has(id)
			if (main and s < 0.6) or (p.x > -10.0 and p.x < size.x + 10.0): p.x = clampf(p.x, 34.0, size.x - 34.0)
			p.y += -26.0 if r.pair == "09L/27R" else 26.0
			var e := {"id": id, "r": Rect2(p.x - 32, p.y - 14, 64, 28), "col": UiKit.TEXT if use else UiKit.FAINT, "t": panel.eta_text(id) if arr and main else "", "chip": Rect2()}
			if e.t != "": var w := UiKit.width(e.t, 20, true) + 16.0; e.chip = Rect2(p.x - 40.0 - w if p.x > size.x * 0.5 else p.x + 40.0, p.y - 14.0, w, 28)
			if Rect2(Vector2.ZERO, size).intersects(e.r): out.append(e)
		return out

	## The alert line: on the grass between the two runways, where no plane can be; when that is not in view at the top or at the bottom.
	func _banner() -> Dictionary:
		if not main or panel.banner.is_empty(): return {}
		var t: String = panel.banner.text; var fs := 28; var lines := PackedStringArray([t])
		if UiKit.width(t, fs, true) > 900.0:
			fs = 24; lines = UiKit.wrap(t, UiKit.width(t, fs, true) * 0.55, fs, true) # two lines of about the same length
			if lines.size() > 2: lines = UiKit.wrap(t, 860.0, fs, true)
		var w := 0.0; var lh := fs * 1.17
		for l in lines: w = maxf(w, UiKit.width(l, fs, true) + 48.0)
		var h := lines.size() * lh + 6.0; var a := m(Vector3(-1120, 0, -600)); var b := m(Vector3(1120, 0, -400)); var y0 := a.y + 12.0; var y1 := b.y - 22.5 * s - 2.0; var r := Rect2((size.x - w) * 0.5, 12, w, h)
		if y1 - y0 >= h and y0 > 0.0 and y1 < size.y and a.x + 14.0 < r.position.x and b.x - 14.0 > r.end.x: r.position.y = (y0 + y1 - h) * 0.5
		elif ends.any(func(e): return r.intersects(e.r) or r.intersects(e.chip)): r.position.y = size.y - h - 12.0
		return {"r": r, "lines": lines, "fs": fs, "lh": lh, "urgent": panel.banner.get("urgent", true)}
