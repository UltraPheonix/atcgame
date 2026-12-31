extends RefCounted
## What the desk can do with a gate, for the maps of Ground and Delivery and their radio glass: hold a plane there, send one that comes to another gate, close the gate, call the ice truck.
## The ramp desk does the same (tower/interior/ramp_map.gd, ramp_list.gd). `picked` is the gate somebody touched on the map while no plane was chosen.

const Ramp := preload("res://tower/interior/ramp_map.gd")
const Turnaround := preload("res://tower/interior/ramp_list.gd")
const PH := Aircraft.Phase
const WHY := "closed by Ground"
static var picked := ""
static var says := ""                    ## the answer to the last key
static var _till := 0.0

static func _tell(t: String) -> void: says = t; _till = Sim.time + 8.0
static func said() -> String: return says if Sim.time < _till and Sim.time > _till - 9.0 else ""
## Who stands there: an empty gate has nobody.
static func here(id: String) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.stand == id and a.phase in [PH.PARKED, PH.ARRIVED]: return a
	return null
static func coming(id: String) -> Aircraft:
	for a: Aircraft in Sim.aircraft: if a.stand == id and a.is_arrival and not a.phase in [PH.PARKED, PH.ARRIVED, PH.CRASHED]: return a
	return null
static func state(id: String) -> String:
	var a := here(id); var c := coming(id); if Ramp.closed(id) != "": return "closed" if a == null else "closed, with " + a.callsign
	return a.callsign + (" is there" if a.is_arrival else ", leaves " + PanelCommon.clock_at(a.sched_time)) if a != null else "for " + c.callsign if c != null else "the bridge is broken" if Ramp.bridge_stuck(id) else "free"

static func held(a: Aircraft) -> bool: return a != null and Turnaround.holds.has(a.id)
static func can_hold(a: Aircraft) -> bool: return a != null and not a.is_arrival and a.phase == PH.PARKED and (held(a) or a.request != &"PUSH")
static func hold(a: Aircraft) -> void:
	if held(a): Turnaround.release(a); _tell("%s may leave again" % a.callsign)
	else: Turnaround.hold(a); _tell("%s waits 5 minutes more" % a.callsign)
static func can_move(a: Aircraft) -> bool: return a != null and a.is_arrival and a.stand != "" and not a.phase in [PH.TAXI_IN, PH.PARKED, PH.ARRIVED, PH.CRASHED]
static func other(a: Aircraft) -> void:
	var old := a.stand; var tr: Variant = Sim.modules.get("traffic"); if tr != null: tr.reassign_stand(a)
	if a.stand == old or not Ramp.usable(a.stand): a.stand = old; _tell("No other gate is free")
	else: _tell("%s goes to gate %s, not %s" % [a.callsign, a.stand, old]); if UiKit.composer() != null: UiKit.composer().refresh()
static func shut(id: String) -> bool: return Ramp.closed(id) != ""
static func close(id: String) -> void:
	var f := Ramp.fld(); if f == null: return
	var was := shut(id); f.close_stand(id, "" if was else WHY); _tell("Gate %s is %s" % [id, "open again" if was else "closed"])
static func icy(a: Aircraft) -> bool: var f := Ramp.fld(); return a != null and f != null and f.needs_deicing() and not a.is_arrival and a.phase == PH.PARKED and not f.treated.has(a.id) and not f.deicing.busy.has(a.id) and not a.id in f.deicing.queue
static func ice(a: Aircraft) -> void: Ramp.fld().deice(a.id); _tell("The ice truck goes to %s" % a.callsign)
