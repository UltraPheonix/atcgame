extends PanelCommon
## The departures of the ramp desk in the order they leave the gates: planned pushback, who works at the aircraft, clearance, de-icing, and
## a hold for a flight that should wait at its gate. Below: who arrives next. Data: Sim. Panel "ramp_list" (900 x 1200).
## The bar counts down to the planned pushback; it says "estimated" because the simulation knows the plan, not every suitcase.

const Ramp := preload("res://tower/interior/ramp_map.gd")
const Touch := preload("res://tower/interior/power_screen.gd").Touch
const ROWS := 9
const RH := 100.0
const HOLD_S := 300.0
const SPAN := 1500.0                     ## s of the bar
const WORD := {"none": ["Not yet", Color("4d6474")], "coming": ["Coming", Color("ffcf70")], "now": ["Working", Color("58c7e8")], "done": ["Done", Color("5fd38a")], "ready": ["Ready", Color("5fd38a")], "no": ["None", Color("4d6474")], "need": ["Needed", Color("f2b84b")], "wait": ["Queued", Color("ffcf70")]}

static var holds := {}                   ## aircraft id -> s added at this desk
var touch := Touch.new()
var page := 0

func build() -> void: rate = 0.5; mouse_exited.connect(func(): touch.leave(); queue_redraw())
func fresh() -> void: holds.clear(); page = 0
func _gui_input(e: InputEvent) -> void:
	if touch.input(e): queue_redraw()
	if e is InputEventMouseButton: accept_event()

static func departures() -> Array:
	var l: Array = Sim.aircraft.filter(func(a): return a.phase == PH.PARKED and not a.is_arrival); l.sort_custom(func(a, b): return a.sched_time < b.sched_time); return l

## none | coming | now | done for a kind of vehicle at this aircraft
static func service(ac: Aircraft, kind: String) -> String:
	for v in Sim.vehicles:
		if v is Dictionary and v.ac_id == ac.id and v.kind == kind: return "coming" if v.state == "to_stand" else "ready" if v.state == "ready" else "now"
	var m: Variant = Sim.vehicles_mod if "vehicles_mod" in Sim else null
	if m != null and (m._jobs.get(ac.id, {}) as Dictionary).has(kind): return "done"
	return "no" if Airport.stands.has(ac.stand) and Airport.stands[ac.stand].kind == "ga" else "none"
static func ice(ac: Aircraft) -> String:
	var f := Ramp.fld(); if f == null: return "none"
	return "now" if f.deicing.busy.has(ac.id) else "wait" if ac.id in f.deicing.queue else "done" if f.treated.has(ac.id) else "need"

static func hold(ac: Aircraft) -> void: _shift(ac, HOLD_S); holds[ac.id] = HOLD_S; _note(ac, "is held at the gate for 5 minutes")
## Takes back what is left of the hold.
static func release(ac: Aircraft) -> void: _shift(ac, -clampf(ac.sched_time - Sim.time - 5.0, 0.0, holds.get(ac.id, 0.0))); holds.erase(ac.id); _note(ac, "may leave the gate again")
static func _shift(ac: Aircraft, s: float) -> void:
	ac.sched_time += s; var st: Variant = Sim.state_of(ac); if st != null and st.ready_t > 0.0: st.ready_t += s
static func _note(ac: Aircraft, t: String) -> void: if Ramp.fld() != null: Ramp.fld()._note("terminal", "%s %s" % [ac.callsign, t])

func paint() -> void:
	touch.begin(); var l := departures(); var pages := maxi(1, ceili(l.size() / float(ROWS))); page = clampi(page, 0, pages - 1); title_bar("Turnarounds", "", UiKit.DIM, 56.0)
	UiKit.label(self, Rect2(20, 58, 520, 42), "Leaving next, %d to %d of %d" % [page * ROWS + 1, mini(l.size(), (page + 1) * ROWS), l.size()] if not l.is_empty() else "Nobody is getting ready to leave", 19, UiKit.DIM)
	if pages > 1:
		touch.button(self, Rect2(size.x - 256, 61, 116, 38), "Earlier", func(): page -= 1, {"off": page == 0, "fs": 18}); touch.button(self, Rect2(size.x - 132, 61, 116, 38), "Later", func(): page += 1, {"off": page >= pages - 1, "fs": 18})
	var y := 104.0
	for a in l.slice(page * ROWS, (page + 1) * ROWS): _row(a, Rect2(16, y, size.x - 32, RH - 6)); y += RH
	y = 104.0 + ROWS * RH + 2; draw_line(Vector2(16, y), Vector2(size.x - 16, y), UiKit.LINE, 1.0); UiKit.label(self, Rect2(20, y + 2, 400, 32), "Arriving next", 19, UiKit.DIM); y += 36
	var inb: Array = Sim.aircraft.filter(func(a): return a.is_arrival and a.stand != "" and not a.phase in [PH.PARKED, PH.ARRIVED, PH.CRASHED]); inb.sort_custom(func(a, b): return Ramp._near(a) < Ramp._near(b))
	for a: Aircraft in inb.slice(0, 3):
		var r := Rect2(16, y, size.x - 32, 44); if touch.area(r, func(): Game.select(a)): UiKit.box(self, r, UiKit.RAISED2, 4)
		UiKit.label(self, Rect2(28, y, 120, 44), a.callsign, 21, UiKit.ARR, UiKit.LEFT, true); UiKit.label(self, Rect2(152, y, 210, 44), a.perf().name, 18, UiKit.DIM); UiKit.label(self, Rect2(372, y, 300, 44), Ramp.where(a), 19, UiKit.TEXT)
		var good: bool = Ramp.usable(a.stand); UiKit.label(self, Rect2(size.x - 236, y, 208, 44), "Stand %s%s" % [a.stand, "" if good else ", not usable"], 19, UiKit.TEXT if good else UiKit.ALERT, UiKit.RIGHT, true); y += 46
	if inb.is_empty(): UiKit.label(self, Rect2(28, y, 500, 44), "None at the moment", 19, UiKit.DIM)

func _row(a: Aircraft, r: Rect2) -> void:
	var held := holds.has(a.id); var ready_ := a.request == &"PUSH"; var due := a.sched_time - Sim.time; var mins := floori(Sim.hour * 60.0 + due / 60.0) - floori(Sim.hour * 60.0); var hot := touch.area(r, func(): Game.select(a), a.callsign); var y := r.position.y
	UiKit.box(self, r, Color("16323f") if Game.selected == a else UiKit.RAISED2 if hot else CARD, 6, UiKit.ACCENT if Game.selected == a else UiKit.LINE, 1); UiKit.box(self, Rect2(r.position + Vector2(7, 9), Vector2(5, r.size.y - 18)), UiKit.GOOD if ready_ else UiKit.WARN if held else Color(UiKit.DEP, 0.6), 2)
	UiKit.label(self, Rect2(36, y + 9, 96, 40), UiKit.clock() if ready_ else clock_at(a.sched_time), 28, UiKit.GOOD if ready_ else UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(36, y + 50, 98, 30), "Ready %s" % UiKit.mmss(waited(a)) if ready_ else "Held" if held else "Due now" if mins <= 0 or due < 60.0 and Sim.day_speed != 1.0 else "in %d min" % mins if Sim.day_speed == 1.0 else "Planned", 17, UiKit.GOOD if ready_ else UiKit.WARN if held else UiKit.DIM)
	UiKit.label(self, Rect2(144, y + 9, 128, 40), a.callsign, 23, UiKit.DEP, UiKit.LEFT, true); UiKit.label(self, Rect2(144, y + 50, 134, 30), city(a.destination, a.dest_name), 17, UiKit.DIM)
	UiKit.label(self, Rect2(268, y + 9, 74, 40), a.stand, 26, UiKit.TEXT if Ramp.usable(a.stand) else UiKit.WARN, UiKit.CENTER, true); UiKit.label(self, Rect2(280, y + 50, 50, 30), a.type, 16, UiKit.FAINT, UiKit.CENTER)
	var f := Ramp.fld(); var icy: bool = f != null and (f.needs_deicing() or f.treated.has(a.id)); var cells := [["Fuel", service(a, "fuel")], ["Bags", service(a, "baggage")], ["Route", "done" if a.has_clearance else "none"], ["Tug", service(a, "tug")]]
	if icy: cells.insert(2, ["De-icing", ice(a)])
	var x0 := 356.0; var cw := 360.0 / cells.size()
	for i in cells.size():
		var w: Array = WORD[cells[i][1]]; var x := x0 + i * cw; draw_line(Vector2(x - 6, y + 14), Vector2(x - 6, y + 58), Color(UiKit.LINE, 0.8), 1.0)
		UiKit.label(self, Rect2(x + 2, y + 10, cw - 14, 24), cells[i][0], 15 if icy else 16, UiKit.DIM); UiKit.label(self, Rect2(x + 2, y + 34, cw - 14, 26), "Given" if cells[i][0] == "Route" and a.has_clearance else w[0], 15 if icy else 17, w[1])
	var bar := Rect2(x0 - 4, y + 70, 250, 9); var k := clampf(1.0 - due / SPAN, 0.0, 1.0); UiKit.box(self, bar, WELL, 4); if k > 0.02: UiKit.box(self, Rect2(bar.position, Vector2(bar.size.x * k, 9)), UiKit.GOOD if ready_ else UiKit.WARN if held or Ramp.lost(a)[0] > 120.0 else Color(UiKit.DEP, 0.8), 4)
	var d := Ramp.lost(a); UiKit.label(self, Rect2(bar.end.x + 8, y + 62, 104, 24), "late: %s" % d[1] if d[0] > 120.0 and not ready_ else "called Ground" if ready_ else "estimated", 14, UiKit.WARN if d[0] > 120.0 and not ready_ else UiKit.FAINT)
	touch.button(self, Rect2(r.end.x - 152, y + 16, 138, 62), "Release" if held else "Hold 5 min", (release if held else hold).bind(a), {"off": ready_ and not held, "on": held, "accent": UiKit.WARN, "fs": 19})
