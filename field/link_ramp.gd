class_name LinkRamp
extends RefCounted
## Fuel, bags, jet bridges, ice on wings and fire cover, as delays, new stands, refusals and questions.

const P := Aircraft.Phase
const WINDOW := 700.0                    ## s before departure in which work at the stand counts
const MOST := 900.0                      ## nobody is delayed longer than this by one shift's trouble
const DEICE_AT := 400.0                  ## s before departure when the de-icing truck is ordered

var sys: AirportSystems
var lost := {}                           ## aircraft id -> s of delay caused by the ramp
var why := {}                            ## aircraft id -> the last reason
var again := {}                          ## aircraft id -> true: protection ran out, treated a second time at the runway
var moved := 0                           ## arrivals sent to another stand
var _told := {}
var _index := {}                         ## stand -> 0..1 along the terminal, tells which baggage belt serves it
var _heavy := {}                         ## aircraft id -> {q, wait}: too large for the fire cover

func _init(s: AirportSystems) -> void: sys = s
func reset(_c: Dictionary) -> void:
	for d in [lost, why, again, _told, _heavy, _index]: d.clear()
	moved = 0; var l: Array = Airport.stands.keys(); for i in l.size(): _index[l[i]] = float(i) / l.size()
func forget(ac: Aircraft) -> void:
	if _heavy.has(ac.id) and _heavy[ac.id].q != 0: sys.withdraw(_heavy[ac.id].q)
	for d in [lost, why, again, _heavy]: d.erase(ac.id)

func belt_of(stand: String) -> int: return 1 + mini(2, int(float(_index.get(stand, 0.0)) * 3.0))

func second() -> void:
	var f := sys.f; f.fuelling = Sim.vehicles.filter(func(v): return v.kind == "fuel" and v.state == "service").size() if not Sim.vehicles.is_empty() and Sim.vehicles[0] is Dictionary else 0
	var icy := f.needs_deicing(); var flow := f.fuel_flow()
	for ac: Aircraft in Sim.aircraft:
		if ac.phase == P.PARKED and not ac.is_arrival and ac.request != &"PUSH": _turnaround(ac, icy, flow)
		elif ac.is_arrival and ac.stand != "" and not ac.phase in [P.PARKED, P.ARRIVED, P.CRASHED] and not f.stand_ok(ac.stand): _other_stand(ac)
		if ac.is_arrival and not ac.on_ground: _cover(ac)
		if ac.phase == P.HOLD_SHORT and icy and again.has(ac.id) and f.treated.has(ac.id): again.erase(ac.id); sys.note("ops", "%s is protected again" % ac.callsign)

func _turnaround(ac: Aircraft, icy: bool, flow: float) -> void:
	var due := ac.sched_time - Sim.time; if due > WINDOW or lost.get(ac.id, 0.0) > MOST: return
	var f := sys.f; var hold := 0.0; var r := ""
	if ac.airline != "":
		var boss: bool = BossMode.brain != null and BossMode.brain.ramp != null and BossMode.brain.ramp.turns.has(ac.id)        # then fuel, bags and doors count there
		if not boss and flow < 1.0 and f.fuelling > 0 and Sim.vehicles.any(func(v): return v is Dictionary and v.kind == "fuel" and v.ac_id == ac.id and v.state == "service"): hold = 1.0 - flow; r = "fuel"
		if not boss and f.faults.has("belt_%d" % belt_of(ac.stand)) and hold < 0.6: hold = 0.6; r = "bags"
		if not boss and f.faults.has("bridge_" + ac.stand): hold = 1.0; r = "the jet bridge"
	if icy and due < DEICE_AT and not f.treated.has(ac.id): f.deice(ac.id); if due < 25.0: hold = 1.0; r = "de-icing"
	if hold <= 0.0: return
	lost[ac.id] = float(lost.get(ac.id, 0.0)) + hold; ac.sched_time += hold; var st: Variant = Sim.state_of(ac); if st != null and st.ready_t > 0.0: st.ready_t += hold
	if why.get(ac.id, "") != r: why[ac.id] = r; sys.note("terminal", "%s waits for %s" % [ac.callsign, r])
	if lost[ac.id] > 150.0 and r != "de-icing" and not _told.has(ac.id) and Game.is_player(&"GND"): _told[ac.id] = true; sys.say_to_player("%s will be late: it waits for %s." % [ac.callsign, r], "info")

func _other_stand(ac: Aircraft) -> void:
	var tr: Variant = Sim.modules.get("traffic"); if tr == null or _told.get("st%d" % ac.id, -99.0) > Sim.time - 20.0: return
	_told["st%d" % ac.id] = Sim.time; var old := ac.stand; var bad := old
	for i in 4:
		bad = tr.reassign_stand(ac); if bad != "" and bad != old and sys.f.stand_ok(bad): break
	if ac.stand == old or not sys.f.stand_ok(ac.stand): ac.stand = old; return
	moved += 1; sys.note("terminal", "%s goes to stand %s instead of %s" % [ac.callsign, ac.stand, old])
	if Game.is_player(&"GND"): sys.say_to_player("Stand %s is out of use. %s goes to stand %s." % [old, ac.callsign, ac.stand], "info")

func _late_wings(ac: Aircraft) -> void:
	if sys.tower_is_player(): sys.say_to_player("%s waited too long and may have ice on its wings. The de-icing truck comes to it again." % ac.callsign, "warn")

# ------------------------------------------------------------------ fire cover
func covered(ac: Aircraft) -> bool: return ac.emergency != "" or sys.f.fire_cover_ok(float(ac.perf().len))

## An aircraft too large for the fire engines that are ready does not land. Its airline asks whether to wait.
func _cover(ac: Aircraft) -> void:
	var f := sys.f; var h: Dictionary = _heavy.get(ac.id, {})
	if covered(ac):
		if not h.is_empty():
			if h.q != 0: sys.withdraw(h.q)
			_heavy.erase(ac.id); var b0 := sys.teams.brain(); if b0 != null: b0.later.erase(ac.id)
		return
	if ac.phase == P.FINAL and sys.final_nm(ac) < 5.0: sys.aids.around(ac, "the fire cover is too low for our size"); return
	if not ac.checked_in: return
	var b := sys.teams.brain(); if b != null and ac.approach_runway == "": b.later[ac.id] = Sim.time + 200.0
	if not h.is_empty(): return
	h = {"q": 0, "t": Sim.time}; _heavy[ac.id] = h; sys.note("fire", "%s needs fire cover %d, there is %d" % [ac.callsign, AirportField.category_needed(ac.perf().len) - 1, f.fire_category()])
	if not (Game.is_player(&"APP") or Game.is_player(&"TWR")): return
	h.q = sys.ask("%s may not land: too few fire engines are ready for an aircraft of its size" % ac.callsign, "%s asks: wait here or go to another airport?" % AirportSystems.airline(ac), "Wait", "Send it away", func(yes: bool):
		h.q = 0; sys.note("fire", "%s: %s" % [ac.callsign, "waits for the fire engines" if yes else "was sent to another airport"])
		if not yes: sys.aids.divert(ac, "there is no fire cover for us"))

# ------------------------------------------------------------------ what a crew says
func phase(_ac: Aircraft, _old, _now) -> void: pass

func objection(ac: Aircraft, t: String, cmd: Dictionary) -> String:
	var f := sys.f
	match t:
		"PUSHBACK":
			if f.faults.has("bridge_" + ac.stand): return "the jet bridge is still attached"
			if f.needs_deicing() and not f.treated.has(ac.id) and lost.get(ac.id, 0.0) < MOST: f.deice(ac.id); return "we are not de-iced yet"
		"TAKEOFF", "LUAW":
			if not covered(ac): return "the fire cover is too low for our size"
			if f.needs_deicing() and not f.treated.has(ac.id):
				if not again.has(ac.id): again[ac.id] = true; sys.note("ops", "%s: the protection on its wings has run out" % ac.callsign); _late_wings(ac)
				f.deice(ac.id); return "our de-icing has run out, we need the truck again"
		"TAXI_GATE":
			var s := str(cmd.get("stand", ac.stand)); if f.stands.has(s) and not f.stand_ok(s): return "stand %s is out of use" % s
	return ""
