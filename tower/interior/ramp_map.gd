extends PanelCommon
## The gate map of the ramp desk: all stands seen from above, north up, with what stands on them, what is on its way and what works around
## it. Touch a stand for its card: close or open it, order de-icing, send an arrival somewhere else. Data: Sim.aircraft, Sim.vehicles,
## Game.field (field/field.gd). Panel "ramp_map" (1600 x 900). Nothing here is invented: what the simulation does not know is not shown.

const Touch := preload("res://tower/interior/power_screen.gd").Touch
const SurfaceMap := preload("res://panels/surface_map.gd")
const CLOSED_BY_US := "closed from the ramp desk"
const KIND := {"gate": "Gate with jet bridge", "remote": "Remote stand, bus", "cargo": "Cargo stand", "ga": "Light aircraft parking"}
const SIZE := {1: "light aircraft", 2: "regional jets", 3: "narrow-body jets", 4: "wide-body jets"}
const VEH := {"fuel": ["Fuel truck", Color("f2b84b")], "baggage": ["Baggage", Color("9fb6c4")], "bus": ["Bus", Color("9fb6c4")], "tug": ["Tug", Color("ffd257")], "fire": ["Fire engine", Color("ff5d4d")], "ops": ["Ops car", Color("ffcf70")]}
const SIDE_W := 476.0

## A piece of the airport on the screen: world x from .. to, z of the top edge, pixels per metre.
class Block:
	var r: Rect2; var x0: float; var z0: float; var s: float; var title: String; var ids: Array = []; var terminal := false; var small := false
	var fs := 16                         ## one size of letters for all flights of a block
	var busy: Array[Rect2] = []          ## where something rolls or its name stands now
	func px(p: Vector3) -> Vector2: return r.position + Vector2(p.x - x0, p.z - z0) * s
	func has(p: Vector3) -> bool: return r.grow(-4.0).has_point(px(p))
	func m(p: Vector3) -> Vector2: return px(p)
	## The first of three places in a row (left, right, middle) that nothing rolls over
	func free_x(y: float, w: float, h: float) -> float:
		for x: float in [r.position.x + 10.0, r.end.x - 10.0 - w, r.get_center().x - w * 0.5]: if not busy.any(func(q): return (q as Rect2).intersects(Rect2(x, y, w, h))): return x
		return r.position.x + 10.0

var touch := Touch.new()
var picked := ""
var moving := 0                          ## id of the arrival that waits for a new stand
var says := ""
var _says_t := 0.0
var _arm_fuel := 0.0
var _blocks: Array[Block] = []
var _on := {}                            ## stand -> aircraft on it, filled once per page
var _due := {}                           ## stand -> aircraft on its way there
static var _mesh := {}                   ## type -> [outline in metres, triangle indices]

func build() -> void:
	rate = 0.5; mouse_exited.connect(func(): touch.leave(); queue_redraw())
	var w := size.x - SIDE_W - 48.0
	_blocks = [_block("Terminal west", Rect2(16, 64, w, 302), -606.0, 1.95, 1, 10), _block("Terminal east", Rect2(16, 372, w, 302), 60.0, 1.95, 11, 21)]
	var s := (w - 28.0) / 700.0; var x := 16.0
	for d in [["Cargo", 51, 54, -1327.0, 300.0], ["Remote", 31, 38, 772.0, 288.0], ["Light aircraft", 41, 44, 1222.0, 112.0]]: var b := _block(d[0], Rect2(x, 680, d[4] * s, 204), d[3], s, d[1], d[2]); _blocks.append(b); x += d[4] * s + 14.0
func _block(t: String, r: Rect2, x0: float, s: float, a: int, b: int) -> Block:
	var o := Block.new(); o.title = t; o.r = r; o.x0 = x0; o.s = s; o.z0 = -80.0 if s > 1.7 else {51: -63.0, 31: -75.0, 41: -101.0}[a]; o.terminal = s > 1.7; o.small = a == 41
	for i in range(a, b + 1): o.ids.append(str(i))
	return o
func fresh() -> void: picked = ""; moving = 0; says = ""

func tick(dt: float) -> void:
	_says_t -= dt; if _says_t <= 0.0: says = ""
	_arm_fuel -= dt; queue_redraw()
func _gui_input(e: InputEvent) -> void:
	if touch.input(e): queue_redraw()
	if e is InputEventMouseButton: accept_event()
func tell(t: String) -> void: says = t; _says_t = 9.0

# ------------------------------------------------------------------ what is true about a stand (ramp_list.gd uses these too)
static func fld() -> AirportField: return Game.field as AirportField
static func on_stand(id: String) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.stand == id and a.phase in [PH.PARKED, PH.ARRIVED]: return a
	return null
static func coming(id: String) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.stand == id and a.is_arrival and not a.phase in [PH.PARKED, PH.ARRIVED, PH.CRASHED]: return a
	return null
## Being pushed back, but still in the way
static func leaving(id: String) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.stand == id and a.phase == PH.PUSHBACK and absf(a.pos.x - float(Airport.stands[id].x)) < 30.0 and a.pos.z > -50.0: return a
	return null
static func by_id(id: int) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.id == id: return a
	return null
static func closed(id: String) -> String: var f := fld(); return str(f.stands[id].closed) if f != null and f.stands.has(id) else ""
static func bridge_stuck(id: String) -> bool: return fld() != null and fld().faults.has("bridge_" + id)
static func at_work(ac: Aircraft) -> Array: return Sim.vehicles.filter(func(v): return v is Dictionary and v.ac_id == ac.id and v.kind != "fire" and v.state in ["service", "to_stand", "ready", "push"])
static func ramp() -> LinkRamp: return AirportSystems.it.ramp if AirportSystems.it != null and is_instance_valid(AirportSystems.it) else null
## Seconds this flight has lost at the gate, and to what
static func lost(ac: Aircraft) -> Array: var r := ramp(); return [float(r.lost.get(ac.id, 0.0)), str(r.why.get(ac.id, ""))] if r != null else [0.0, ""]
static func ice(ac: Aircraft) -> String:
	var f := fld(); if f == null: return ""
	if f.deicing.busy.has(ac.id): return "De-icing, %s left" % UiKit.mmss(f.deicing.busy[ac.id])
	if ac.id in f.deicing.queue: return "Waits for de-icing, number %d" % (f.deicing.queue.find(ac.id) + 1)
	if f.treated.has(ac.id): return "De-iced, protected for %d min" % ceili(f.treated[ac.id] / 60.0)
	return "Needs de-icing" if f.needs_deicing() and not ac.is_arrival and ac.phase == PH.PARKED else ""
static func miles(nm: float) -> String: return "under a mile" if nm < 1.0 else "1 mile" if roundi(nm) == 1 else "%d miles" % roundi(nm)
static func where(ac: Aircraft) -> String:
	match ac.phase:
		PH.TAXI_IN, PH.VACATING: return "Taxiing in"
		PH.LANDING_ROLL: return "Landing now"
		PH.FINAL: return "On final, " + miles(away(ac))
		PH.GO_AROUND: return "Going around"
	return "Inbound, " + miles(away(ac))
## Miles to the runway on final, else to the airport. The same number on the map, on the card and in the list.
static func away(ac: Aircraft) -> float: return maxf(final_nm(ac), 0.0) if ac.phase == PH.FINAL else Units.dist_h(ac.pos, Vector3.ZERO) / Units.M_PER_NM
## [word, colour, second line] for the card and the map
static func state(id: String, a := on_stand(id), c := coming(id)) -> Array:
	if a != null:
		var i := ice(a)
		if i.begins_with("De-icing"): return ["De-icing", UiKit.ACCENT, i]
		if a.phase == PH.ARRIVED or a.is_arrival: return ["Just arrived", UiKit.ARR, "Next flight is being planned"]
		if a.request == &"PUSH": return ["Ready", UiKit.GOOD, "Asked Ground for pushback %s ago" % UiKit.mmss(waited(a))]
		var due := a.sched_time - Sim.time; return ["Occupied", UiKit.DEP, "Pushback planned %s%s" % [clock_at(a.sched_time), ", in %d min" % ceili(due / 60.0) if due > 0.0 and Sim.day_speed == 1.0 else ""]]
	if closed(id) != "": return ["Closed", UiKit.ALERT, closed(id).capitalize() if closed(id) != CLOSED_BY_US else "Closed from this desk"]
	if bridge_stuck(id): return ["Bridge stuck", UiKit.WARN, "Out of use until it is repaired"]
	var l := leaving(id); if l != null: return ["Leaving", UiKit.DEP, "%s is being pushed back" % l.callsign]
	if c != null: return ["Reserved", UiKit.ARR, "%s: %s" % [c.callsign, where(c).to_lower()]]
	var q := LongStay.on(id); if not q.is_empty(): return ["Long stay", UiKit.M_PARKED, "%s stays here until the stand is needed" % q.reg]
	return ["Free", UiKit.DIM, "Ready for the next arrival"]
static func usable(id: String) -> bool: return fld() == null or fld().stand_ok(id)

## May this arrival still be sent to that stand? "" = yes
static func why_not(ac: Aircraft, id: String) -> String:
	var tr: Variant = Sim.modules.get("traffic"); var s: Dictionary = Airport.stands[id]; var old: Dictionary = Airport.stands.get(ac.stand, {})
	if tr == null or not ac.is_arrival or ac.phase in [PH.PARKED, PH.ARRIVED, PH.TAXI_IN]: return "It is already on its way to the gate."
	if id == ac.stand: return "That is its stand."
	if s.size < int(ac.perf().size): return "Stand %s is too small for a %s." % [id, ac.perf().name]
	if (s.kind == "cargo") != (old.get("kind", "gate") == "cargo") or (s.kind == "ga") != (old.get("kind", "gate") == "ga"): return "Stand %s is not for this kind of flight." % id
	if not usable(id): return "Stand %s is out of use." % id
	return "" if tr.stand_free(id, ac) else "Stand %s is taken or reserved." % id

# ------------------------------------------------------------------ what a touch does
func choose(id: String) -> void:
	if moving != 0:
		var ac := by_id(moving); moving = 0
		if ac != null:
			var no := why_not(ac, id)
			if no != "": tell(no)
			else:
				var old := ac.stand; ac.stand = id; tell("%s goes to stand %s instead of %s." % [ac.callsign, id, old]); picked = id
				if fld() != null: fld()._note("terminal", "%s goes to stand %s instead of %s" % [ac.callsign, id, old])
			return
	picked = "" if picked == id else id; says = ""
func toggle_closed(id: String) -> void:
	var f := fld(); if f == null: return
	var was := closed(id); f.close_stand(id, "" if was != "" else CLOSED_BY_US); var c := coming(id)
	tell("Stand %s is open again." % id if was != "" else "Stand %s is closed. %s" % [id, "%s will get another stand." % c.callsign if c != null else "No arrival will be sent there."])
func send_ice(ac: Aircraft) -> void:
	var f := fld(); if f == null: return
	f.deice(ac.id); tell("The de-icing truck is ordered for %s." % ac.callsign)
func touch_fuel() -> void:
	var f := fld(); if f == null: return
	if not f.fuel_stop and _arm_fuel <= 0.0: _arm_fuel = 4.0; UiKit.click("error"); return
	_arm_fuel = 0.0; f.set_fuel_stop(not f.fuel_stop)

# ------------------------------------------------------------------ the page
func paint() -> void:
	touch.begin(); var used := 0; var inb := 0; var ready_ := 0; var out := 0
	_on.clear(); _due.clear()
	for a: Aircraft in Sim.aircraft:
		if a.stand == "" or a.phase == PH.CRASHED: continue
		if a.phase in [PH.PARKED, PH.ARRIVED]: _on[a.stand] = a
		elif a.is_arrival: _due[a.stand] = a
	for id in Airport.stands:
		if _on.has(id): used += 1; ready_ += int(_on[id].request == &"PUSH")
		elif not LongStay.on(id).is_empty(): used += 1
		if _due.has(id): inb += 1
		if not usable(id): out += 1
	var extra := "%d of %d stands taken, %d reserved, %d ready to go" % [used, Airport.stands.size(), inb, ready_] + (", %d out of use" % out if out > 0 else "")
	for i in range(_blocks.size() - 1, -1, -1): _paint_block(_blocks[i])       # from the bottom up: a wing that sticks out of a picture ends under the one above it
	var right := size.x - SIDE_W - 32.0; for g in [Rect2(0, 56, right, 8), Rect2(0, 366, right, 6), Rect2(0, 674, right, 6), Rect2(0, 56, 16, size.y - 56), Rect2(right, 56, 16, size.y - 56)]: draw_rect(g, UiKit.BG)
	title_bar("Gates", extra)
	_card(Rect2(size.x - SIDE_W - 16, 70, SIDE_W, 500)); _services(Rect2(size.x - SIDE_W - 16, 582, SIDE_W, 302))

func _paint_block(b: Block) -> void:
	UiKit.box(self, b.r, Color("0b161e"), 6, UiKit.LINE, 1); var s := b.s; var r := b.r; var rolling: Array = Sim.aircraft.filter(func(a): return a.on_ground and not a.phase in [PH.PARKED, PH.ARRIVED] and b.has(a.pos))
	b.busy.clear(); for a: Aircraft in rolling: var l := float(a.perf().len) * s; b.busy.append(Rect2(b.px(a.pos) - Vector2(l, l) * 0.55, Vector2(l, l) * 1.1)); b.busy.append(_plate(b, a))
	if b.terminal:
		var k := b.px(Vector3(0, 0, -70.0)).y; draw_rect(Rect2(r.position.x + 1, k - 11.5 * s * 0.5, r.size.x - 2, 11.5 * s), SurfaceMap.C_TAXI.darkened(0.25)); draw_line(Vector2(r.position.x + 1, k), Vector2(r.end.x - 1, k), Color(SurfaceMap.C_LETTER, 0.45), 1.5); var kx := b.free_x(k - 10.0, 14.0, 20.0); draw_rect(Rect2(kx - 4, k - 9, 22, 18), SurfaceMap.C_TAXI.darkened(0.25)); UiKit.label(self, Rect2(kx, k - 10, 24, 20), "K", 16, SurfaceMap.C_LETTER, UiKit.LEFT, true)
		var t := b.px(Vector3(0, 0, 61.0)).y; draw_rect(Rect2(r.position.x + 1, t, r.size.x - 2, r.end.y - t - 1), SurfaceMap.C_BUILD); draw_line(Vector2(r.position.x + 1, t), Vector2(r.end.x - 1, t), SurfaceMap.C_BUILD_EDGE, 2.0)
	var ty := r.position.y + (34.0 if b.terminal else 1.0); var tw := UiKit.width(b.title, 16); UiKit.label(self, Rect2(b.free_x(ty, tw, 20.0), ty, tw + 4, 20), b.title, 16, UiKit.DIM)
	var mover := by_id(moving) if moving != 0 else null
	b.fs = 16 if b.terminal else 14
	for id in b.ids:
		var who: Aircraft = _on.get(id, _due.get(id)); if who != null: while b.fs > 8 and UiKit.width(who.callsign, b.fs, true) > _room(b, id): b.fs -= 1
	for id in b.ids: _stand(b, id, mover)
	for a: Aircraft in rolling: _mover(b, a)
	for v in Sim.vehicles:
		if not v is Dictionary or not VEH.has(v.kind) or not b.has(v.pos): continue
		var col: Color = VEH[v.kind][1]; draw_set_transform(b.px(v.pos), deg_to_rad(v.heading)); draw_rect(Rect2(-3.2, -6.0, 6.4, 12.0), Color("061018")); draw_rect(Rect2(-2.2, -5.0, 4.4, 10.0), col); draw_set_transform(Vector2.ZERO)

## An aircraft on its wheels, with a small plate behind it
func _mover(b: Block, a: Aircraft) -> void:
	_plane(b, a, UiKit.ac_color(a)); var q := _plate(b, a); UiKit.box(self, q, Color("061018d8"), 3); UiKit.label(self, q, a.callsign, 15, UiKit.ac_color(a), UiKit.CENTER, true)
func _plate(b: Block, a: Aircraft) -> Rect2:
	var w := UiKit.width(a.callsign, 15, true) + 10.0; var d := Units.dir(a.heading); var nose := float(a.perf().nose); var far := 2.0 + (absf(d.x) * w * 0.5 + absf(d.z) * 10.0) / b.s
	var low := b.r.position + Vector2(w * 0.5 + 4, 14); var high := b.r.end - Vector2(w * 0.5 + 4, 14); var p := b.px(a.pos - d * (float(a.perf().len) - nose + far))
	if p.distance_to(p.clamp(low, high)) > 6.0: p = b.px(a.pos + d * (nose + far))      # no room behind the tail at the edge of the picture: the name goes in front
	p = p.clamp(low, high); return Rect2(p - Vector2(w * 0.5, 10), Vector2(w, 20))
## Half width of the painted box of a stand in metres, and the room for the name of its flight in pixels
static func half(id: String) -> float: return {1: 11.5, 2: 16.5, 3: 19.5, 4: 34.0}[int(Airport.stands[id].size)]
static func _room(b: Block, id: String) -> float: return 74.0 if b.small else half(id) * 2.0 * b.s + 2.0

## A true-to-scale silhouette. The triangles are worked out once per type; doing that for thirty aircraft on every page is what costs.
func _plane(b: Block, a: Aircraft, col: Color) -> void:
	if not _mesh.has(a.type): var o: PackedVector2Array = SurfaceMap.shape(a.type); _mesh[a.type] = [o, Geometry2D.triangulate_polygon(o)]
	var p: PackedVector2Array = Transform2D(deg_to_rad(a.heading), Vector2(b.s, b.s), 0.0, b.px(a.pos)) * (_mesh[a.type][0] as PackedVector2Array); var tris: PackedInt32Array = _mesh[a.type][1]
	if not tris.is_empty(): RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), tris, p, PackedColorArray([col]))
	p.append(p[0]); draw_polyline(p, Color("061018") if tris.size() > 0 else col, 1.0, true)

## A painted box: straight lines on concrete, and thirty times cheaper than UiKit.box
func _paint_box(r: Rect2, bg: Color, line: Color, w := 1.0) -> void:
	if bg.a > 0.0: draw_rect(r, bg)
	draw_rect(r, line, false, w)

func _stand(b: Block, id: String, mover: Aircraft) -> void:
	var st: Dictionary = Airport.stands[id]; var hw := half(id); var c := b.px(Vector3(st.x, 0, st.z)); var len_: float = {1: 26.0, 2: 48.0, 3: 58.0, 4: 88.0}[int(st.size)]
	var r := Rect2(c.x - hw * b.s, c.y - len_ * b.s, hw * 2.0 * b.s, (len_ + 7.0) * b.s); var a: Aircraft = _on.get(id); var inc: Aircraft = _due.get(id); var x := state(id, a, inc); var col: Color = x[1]; var bad := not usable(id)
	var fits := mover != null and why_not(mover, id) == ""; var hot := touch.area(Rect2(r.position, Vector2(r.size.x, minf(r.size.y + 34, b.r.end.y - r.position.y - 2))), choose.bind(id), "stand " + id); var sel := picked == id
	# the painted box and the lead-in line
	_paint_box(r, Color("16323f") if sel else Color("15303a") if fits else UiKit.RAISED if hot else SurfaceMap.C_APRON.darkened(0.12), UiKit.ACCENT if sel or fits else UiKit.LINE2 if hot else UiKit.LINE, 2.0 if sel or fits else 1.0)
	var there := a if a != null else inc; draw_line(Vector2(c.x, r.position.y if there == null else c.y - (float(there.perf().len) + 1.0) * b.s), c, Color(SurfaceMap.C_LETTER, 0.34), 1.5); draw_line(c - Vector2(5, 0), c + Vector2(5, 0), Color(SurfaceMap.C_LETTER, 0.6), 2.0)
	if bad:
		var hc := Color(UiKit.ALERT if closed(id) != "" else UiKit.WARN, 0.32); var q := -r.size.y
		while q < r.size.x: _clip_line(r, Vector2(r.position.x + q, r.end.y), Vector2(r.position.x + q + r.size.y, r.position.y), hc); q += 13.0
		_paint_box(r, Color.TRANSPARENT, Color(hc, 0.9), 2.0)
	if a != null:
		var pc := UiKit.ACCENT if x[0] == "De-icing" else UiKit.GOOD if a.request == &"PUSH" else Color("b9c8d1") if not a.is_arrival and a.phase == PH.PARKED else UiKit.ARR; _plane(b, a, pc.darkened(0.12))
	elif not LongStay.on(id).is_empty(): var q := LongStay.on(id); draw_colored_polygon(Transform2D(PI, Vector2(b.s, b.s), 0.0, b.px(Airport.stand_pos(id, q.type))) * SurfaceMap.shape(q.type), Color(UiKit.M_PARKED, 0.75))
	elif inc != null:
		var tr := Transform2D(PI, Vector2(b.s, b.s), 0.0, b.px(Airport.stand_pos(id, inc.type))); var p: PackedVector2Array = tr * SurfaceMap.shape(inc.type); p.append(p[0]); draw_polyline(p, Color(UiKit.ARR, 0.55), 1.3, true)
	# words behind the tail
	var who := a if a != null else inc; var tail: float = c.y - ((float(who.perf().len) + 3.0) * b.s if who != null else 0.0); var fs := b.fs
	if who != null:
		var line := "" if a == null else "De-icing" if x[0] == "De-icing" else clock_at(a.sched_time) if not a.is_arrival and a.phase == PH.PARKED and a.request != &"PUSH" else "Ready" if a.request == &"PUSH" else "Arrived"
		if inc == who: line = "Taxiing" if inc.phase in [PH.TAXI_IN, PH.VACATING] else "Landing" if inc.phase == PH.LANDING_ROLL else "<1 mi" if away(inc) < 1.0 else "%d mi" % roundi(away(inc))
		var late: bool = a != null and lost(a)[0] > 120.0; var ww := _room(b, id); var ty := maxf(tail - fs * 2.4, b.r.position.y + (3.0 if b.terminal else 21.0)); var tc := UiKit.ARR if inc == who else UiKit.TEXT
		var tx := c.x
		if b.small: # stands for light aircraft are narrower than a name: the names stand above the boxes, every second one a row higher
			ty = r.position.y - fs * (2.5 if b.ids.find(id) % 2 == 1 else 4.8); tx = clampf(c.x, b.r.position.x + ww * 0.5, b.r.end.x - ww * 0.5); draw_line(Vector2(c.x, ty + fs * 2.4), Vector2(c.x, r.position.y), Color(tc, 0.3), 1.0)
		var pw := minf(UiKit.width(who.callsign, fs, true) + 6.0, ww); if ty < r.position.y + 2.0 and not b.small: draw_rect(Rect2(c.x - pw * 0.5, ty + 1, pw, fs * 2.3), Color("0b161e"))
		UiKit.label(self, Rect2(tx - ww * 0.5, ty, ww, fs * 1.2), who.callsign, fs, tc, UiKit.CENTER, true); UiKit.label(self, Rect2(tx - ww * 0.5, ty + fs * 1.15, ww, fs * 1.2), line, fs, UiKit.ACCENT if line == "De-icing" else UiKit.WARN if late else UiKit.GOOD if line == "Ready" else Color(tc, 0.75), UiKit.CENTER)
	elif bad: UiKit.label(self, Rect2(r.position.x, r.get_center().y - 12, r.size.x, 24), "Closed" if closed(id) != "" else "Bridge", fs, UiKit.ALERT if closed(id) != "" else UiKit.WARN, UiKit.CENTER, true)
	var ny := (b.px(Vector3(0, 0, 61.0)).y + b.r.end.y) * 0.5 - 12.0 if b.terminal else c.y + 7.0 * b.s
	UiKit.label(self, Rect2(c.x - 24, ny, 48, 24), id, 18 if b.terminal else 16, UiKit.ACCENT if sel else col if bad else UiKit.TEXT if who != null else UiKit.DIM, UiKit.CENTER, true)

func _clip_line(r: Rect2, a: Vector2, b: Vector2, col: Color) -> void:      # 45 degrees, rising to the right
	if a.x < r.position.x: a += Vector2(r.position.x - a.x, a.x - r.position.x)
	if b.x > r.end.x: b -= Vector2(b.x - r.end.x, r.end.x - b.x)
	if b.x > a.x: draw_line(a, b, col, 2.0, true)

# ------------------------------------------------------------------ the card on the right
func _card(r: Rect2) -> void:
	card(r); var x := r.position.x + 20; var w := r.size.x - 40; var y := r.position.y + 10
	if moving != 0 and by_id(moving) != null:
		var m := by_id(moving); UiKit.label(self, Rect2(x, y, w, 40), "Where should %s go?" % m.callsign, 26, UiKit.ACCENT, UiKit.LEFT, true)
		var free: Array = Airport.stands.keys().filter(func(q): return why_not(m, q) == ""); y = para(Vector2(x, y + 54), w, "Touch a stand with a bright border. %s" % ("%d would suit it." % free.size() if not free.is_empty() else "None is free for a %s now." % m.perf().name), 20, UiKit.TEXT, 1.4)
		touch.button(self, Rect2(x, r.end.y - 78, w, 58), "Leave it at stand %s" % m.stand, func(): moving = 0, {"fs": 20}); return
	if picked == "" or not Airport.stands.has(picked):
		UiKit.label(self, Rect2(x, y, w, 40), "No stand selected", 26, UiKit.TEXT, UiKit.LEFT, true); y = para(Vector2(x, y + 52), w, "Touch a stand to see its flight, close it or order de-icing.", 20, UiKit.DIM, 1.4) + 16
		UiKit.label(self, Rect2(x, y, w, 26), "Next arrivals", 18, UiKit.FAINT); y += 32
		var l: Array = Sim.aircraft.filter(func(a): return a.is_arrival and a.stand != "" and not a.phase in [PH.PARKED, PH.ARRIVED, PH.CRASHED]); l.sort_custom(func(a, b): return _near(a) < _near(b))
		var rows := 7 if says == "" else 6
		for a: Aircraft in l.slice(0, rows):
			var rr := Rect2(x - 8, y, w + 16, 40); if touch.area(rr, func(): picked = a.stand): UiKit.box(self, rr, UiKit.RAISED2, 4)
			UiKit.label(self, Rect2(x, y, 110, 40), a.callsign, 19, UiKit.ARR, UiKit.LEFT, true); UiKit.label(self, Rect2(x + 112, y, 210, 40), where(a), 18, UiKit.TEXT); UiKit.label(self, Rect2(x + w - 100, y, 100, 40), "Stand %s" % a.stand, 18, UiKit.DIM if usable(a.stand) else UiKit.ALERT, UiKit.RIGHT); y += 42
		if l.is_empty(): UiKit.label(self, Rect2(x, y, w, 30), "None at the moment", 19, UiKit.DIM)
		elif l.size() > rows and says == "": UiKit.label(self, Rect2(x, y, w, 24), "and %d more" % (l.size() - rows), 18, UiKit.FAINT)
		if says != "": para(Vector2(x, r.end.y - 62), w, says, 18, UiKit.ACCENT, 1.35, 2)
		return
	var id := picked; var sd: Dictionary = Airport.stands[id]; var s := state(id); var a := on_stand(id); var inc := coming(id); var ac := a if a != null else inc
	UiKit.label(self, Rect2(x, y, w, 42), "Stand %s" % id, 30, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(x, y, w, 42), s[0], 21, s[1], UiKit.RIGHT, true)
	UiKit.label(self, Rect2(x, y + 40, w, 26), "%s, up to %s" % [KIND[sd.kind], SIZE[int(sd.size)]], 17, UiKit.FAINT); y += 78; draw_line(Vector2(x, y), Vector2(x + w, y), UiKit.LINE, 1.0); y += 10
	if ac != null:
		UiKit.label(self, Rect2(x, y, 190, 36), ac.callsign, 26, UiKit.ac_color(ac), UiKit.LEFT, true); UiKit.label(self, Rect2(x + 180, y, w - 180, 36), ac.perf().name, 19, UiKit.TEXT, UiKit.RIGHT); y += 36
		UiKit.label(self, Rect2(x, y, w, 28), ("From " + city(ac.origin, ac.origin_name)) if ac.is_arrival else ("To " + city(ac.destination, ac.dest_name)), 19, UiKit.DIM); y += 34
	UiKit.label(self, Rect2(x, y, w, 28), s[2], 19, UiKit.TEXT); y += 30
	if a != null:
		var i := ice(a); if i != "" and s[0] != "De-icing": UiKit.label(self, Rect2(x, y, w, 28), i, 19, UiKit.WARN if i == "Needs de-icing" else UiKit.TEXT); y += 30
		var d := lost(a); if d[0] > 20.0: UiKit.label(self, Rect2(x, y, w, 28), "Lost %s waiting for %s" % [UiKit.mmss(d[0]), d[1]], 19, UiKit.WARN); y += 30
		var words: PackedStringArray = []
		for v in at_work(a): words.append(VEH[v.kind][0] + (" on its way" if v.state == "to_stand" else ""))
		UiKit.label(self, Rect2(x, y, w, 28), "At the aircraft: " + ", ".join(words).to_lower() if not words.is_empty() else "Nobody is working at it now", 19, UiKit.TEXT if not words.is_empty() else UiKit.DIM); y += 30
	if a != null and bridge_stuck(id): UiKit.label(self, Rect2(x, y, w, 28), "The jet bridge is stuck on the aircraft", 19, UiKit.ALERT); y += 30
	if a != null and closed(id) != "": UiKit.label(self, Rect2(x, y, w, 28), "Closed for the next arrival", 19, UiKit.ALERT); y += 30
	if says != "": para(Vector2(x, maxf(y, r.end.y - 206)), w, says, 18, UiKit.ACCENT, 1.35, 2 if y < r.end.y - 194 else 1)
	var bw := (w - 12) * 0.5; var by := r.end.y - 146; var f := fld()
	touch.button(self, Rect2(x, by, bw, 58), "Open stand" if closed(id) != "" else "Close stand", toggle_closed.bind(id), {"off": f == null, "on": closed(id) != "", "accent": UiKit.ALERT, "fs": 20})
	var can_ice: bool = a != null and f != null and not a.is_arrival and a.phase == PH.PARKED and not a.id in f.deicing.queue and not f.deicing.busy.has(a.id) and not f.treated.has(a.id) and sd.kind != "ga"
	touch.button(self, Rect2(x + bw + 12, by, bw, 58), "Order de-icing", send_ice.bind(a), {"off": not can_ice, "on": can_ice and f.needs_deicing(), "fs": 20})
	touch.button(self, Rect2(x, by + 68, bw, 58), "Other stand", func(): moving = inc.id, {"off": inc == null or inc.phase in [PH.TAXI_IN], "fs": 20})
	touch.button(self, Rect2(x + bw + 12, by + 68, bw, 58), "Show flight", func(): Game.select(ac), {"off": ac == null, "on": ac != null and Game.selected == ac, "fs": 20})

static func _near(a: Aircraft) -> float: return a.pos.length() * (0.01 if a.on_ground else 1.0)

func _services(r: Rect2) -> void:
	card(r); var x := r.position.x + 20; var w := r.size.x - 40; var y := r.position.y + 8; var f := fld()
	UiKit.label(self, Rect2(x, y, w, 30), "Ramp services", 20, UiKit.DIM)
	if f == null: UiKit.label(self, Rect2(x, y + 40, w, 30), "No data from the airport", 19, UiKit.DIM); return
	UiKit.label(self, Rect2(x, y, w, 30), "%d °C%s" % [roundi(f.temp_c), ", icing" if f.needs_deicing() else ""], 19, UiKit.WARN if f.needs_deicing() else UiKit.DIM, UiKit.RIGHT); y += 36
	var row := func(n: String, v: String, col: Color, yy: float): UiKit.label(self, Rect2(x, yy, 170, 34), n, 19, UiKit.DIM); UiKit.label(self, Rect2(x + 150, yy, w - 150, 34), v, 19, col, UiKit.RIGHT)
	var pumps: int = [f.pumps.A and not f.faults.has("pump_A"), f.pumps.B and not f.faults.has("pump_B")].count(true)
	row.call("Fuel", "Emergency stop" if f.fuel_stop else "%d taking fuel, %d of 2 pumps" % [Sim.vehicles.filter(func(v): return v is Dictionary and v.kind == "fuel" and v.state == "service").size(), pumps], UiKit.ALERT if f.fuel_stop else UiKit.TEXT if pumps == 2 else UiKit.WARN, y); y += 36
	row.call("Fuel in the tanks", "%d,000 L" % roundi(f.tank_l / 1000.0), UiKit.TEXT, y); y += 36
	var stuck: Array = range(1, 4).filter(func(i): return f.faults.has("belt_%d" % i)); row.call("Baggage belts", "All 3 running" if stuck.is_empty() else "Belt %s jammed" % ", ".join(stuck.map(func(i): return str(i))), UiKit.TEXT if stuck.is_empty() else UiKit.WARN, y); y += 36
	row.call("De-icing", "%d treated now, %d waiting" % [f.deicing.busy.size(), f.deicing.queue.size()], UiKit.TEXT, y); y += 36
	row.call("De-icing fluid", "%s L" % thousands(int(f.deicing.fluid_l)), UiKit.TEXT if f.deicing.fluid_l > 4000.0 else UiKit.WARN, y)
	var arm := _arm_fuel > 0.0
	touch.button(self, Rect2(x, r.end.y - 72, w, 56), "Release the fuel stop" if f.fuel_stop else "Touch again: stops all fuelling" if arm else "Emergency fuel stop", touch_fuel, {"on": f.fuel_stop or arm, "accent": UiKit.WARN if arm else UiKit.ALERT, "fs": 20})
