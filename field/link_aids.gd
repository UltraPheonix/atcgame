class_name LinkAids
extends RefCounted
## Landing beams, visibility and wind shear as crews meet them: who can go on, who goes around and says why, who holds and who diverts.

const P := Aircraft.Phase
const DIVERT := ["Port Ellis", "Carrow Field", "Westmarch"]
const PATIENCE := 780.0                  ## s an arrival waits outside before it gives up
const HEAVY_CLOUD := 1000.0

var sys: AirportSystems
var shut_t := 0.0                        ## s that no runway in use could be landed on
var diverted: Array = []                 ## call signs
var tries := {}                          ## aircraft id -> go-arounds for reasons that are not its own
var _no_loc := {}                        ## aircraft id -> s without a localizer
var _swing := {}                         ## aircraft id -> s on an unsteady beam
var _told := {}                          ## "id/what" -> true
var _gust := {}                          ## aircraft id -> {last, lost, base}
var _stopped := false                    ## we have asked for no more arrivals
var _next_divert := 0.0
var _wait := {}                          ## aircraft id -> s it could not land

func _init(s: AirportSystems) -> void: sys = s
func reset(_c: Dictionary) -> void:
	shut_t = 0.0; diverted.clear(); tries.clear(); _no_loc.clear(); _swing.clear(); _told.clear(); _gust.clear(); _stopped = false; _next_divert = 0.0; _wait.clear()
func forget(ac: Aircraft) -> void: for d in [tries, _no_loc, _swing, _gust, _wait]: d.erase(ac.id)
func phase(ac: Aircraft, _old, now) -> void:
	if now == P.GO_AROUND: _no_loc.erase(ac.id); _swing.erase(ac.id); _gust.erase(ac.id); _told.erase("%d/ban" % ac.id); _told.erase("%d/da" % ac.id); _told.erase("%d/eye" % ac.id)

## Goes around for a reason nobody at a desk is to blame for, and says so.
func around(ac: Aircraft, why: String) -> void:
	if ac.on_ground or ac.phase != P.FINAL: return
	var st: Variant = Sim.state_of(ac); if st == null: return
	tries[ac.id] = int(tries.get(ac.id, 0)) + 1; ac.tags.event_go_around = true; ac.tags.field_go_around = why
	Sim.flight.go_around(ac, st, why)
	sys.points.went_around(ac, why)

# ------------------------------------------------------------------ once a second
func second() -> void:
	var f := sys.f; _beams(); var ok := {}
	for e in AirportField.ENDS: ok[e] = f.usable(e)
	for ac: Aircraft in Sim.aircraft:
		if ac.on_ground or not ac.is_arrival: continue
		if ac.phase == P.FINAL and ac.approach_runway != "": _final(ac, ok[ac.approach_runway])
		elif ac.phase == P.GO_AROUND and ac.alt() > 1500.0 and ac.tags.has("field_go_around"): ac.tags.erase("field_go_around"); ac.tags.erase("event_go_around")
	_flow(ok)

func _final(ac: Aircraft, use: Dictionary) -> void:
	var f := sys.f; var e := ac.approach_runway; var d := sys.final_nm(ac); var key := "%d/" % ac.id; var alt := ac.pos.y
	if ac.emergency != "" or d < 0.12: return
	var by_eye := f.vis_sm >= 3.0 and f.ceiling_ft >= 1000.0
	if ac.approach_kind != "VIS":
		if not f.ils_ok(e, "loc"): _no_loc[ac.id] = float(_no_loc.get(ac.id, 0.0)) + 1.0
		else: _no_loc.erase(ac.id)
		if float(_no_loc.get(ac.id, 0.0)) > 9.0:
			if by_eye:
				if not _told.has(key + "eye"): _told[key + "eye"] = true; ac.approach_kind = "VIS"; Radio.pilot_call(ac, &"NO_BEAM", {"text": "we have lost the localizer, runway in sight, continuing by eye"}); sys.note("met", "%s lost the localizer of %s and goes on by eye" % [ac.callsign, e])
				return
			if d < 7.0: around(ac, "we have no localizer for runway " + e); return
		elif not f.ils_ok(e, "gp") and f.ils_ok(e, "loc") and d < 7.0 and not _told.has(key + "gp"): _told[key + "gp"] = true; Radio.pilot_call(ac, &"NO_BEAM", {"text": "no glide path on runway %s, we go on with the localizer alone" % e})
		if f.beam_wobble(e) > 0.55 and d > 0.7 and d < 3.5 and not by_eye:
			_swing[ac.id] = float(_swing.get(ac.id, 0.0)) + 1.0
			if _swing[ac.id] > 6.0: sys.note("met", "Beam of %s disturbed by something in front of its aerials" % e); around(ac, "the landing beam is not steady"); return
	# one look before the final descent, one where the runway must be in sight
	var tag := "ban" if d < 5.0 and d > 4.0 else ("da" if alt < 75.0 and alt > 30.0 else "")
	if tag == "" or _told.has(key + tag): return
	_told[key + tag] = true
	if not use.ok: around(ac, _why(e))

func _why(e: String) -> String:
	var f := sys.f; var a := f.approach(e)
	if f.worst(AirportField.SIDE[e]) == 0: return "there is no braking on the runway"
	if a.kind == "VISUAL": return "no landing beam and we cannot see the runway"
	if f.ceiling_ft < a.ceiling_ft: return "the clouds are too low for us"
	return "the visibility is below our limit"

## Something large near the aerials bends the beam. With low visibility procedures everybody holds farther back.
func _beams() -> void:
	var f := sys.f
	for e in AirportField.ENDS:
		if not f.ils[e].on: f.beam_blocked[e] = 0.0; continue
		var r: Dictionary = Airport.RWY[e]; var far := 0.0
		for ac: Aircraft in Sim.aircraft:
			if not ac.on_ground or ac.gs > 25.0 or ac.phase in [P.PARKED, P.ARRIVED, P.PUSHBACK]: continue
			var l := Airport.rwy_local(e, ac.pos); var size := clampf((float(ac.perf().len) - 25.0) / 45.0, 0.1, 1.0)
			if l.x > r.len - 420.0 and absf(l.y) < 75.0 or l.x > 180.0 and l.x < 460.0 and absf(l.y) < 85.0: far = maxf(far, 0.35 + 0.6 * size)
		if not f.on_runway(r.pair).is_empty(): far = maxf(far, 0.5)
		if f.low_vis: far *= 0.45
		f.beam_blocked[e] = move_toward(float(f.beam_blocked[e]), far, 0.12)

## When nobody can land: no more arrivals, those here wait, and after a while they go elsewhere.
func _flow(ok: Dictionary) -> void:
	var f := sys.f; var tr: Variant = Sim.modules.get("traffic")
	var can: bool = Sim.rwy_config.arr.any(func(e): return (ok[e].ok or not f.ils[e].on and ok[AirportField.OTHER[e]].ok) and not sys.firmly_closed(AirportField.SIDE[e]))   # the last ones may still use the other end
	shut_t = 0.0 if can else shut_t + 1.0
	if tr != null:
		if shut_t > 45.0 and not tr.flow_stop:
			tr.flow_stop = true; _stopped = true; sys.note("met", "No landings possible: arrivals wait outside")
			if shut_t < 60.0: sys.say_to_player("Nobody can land at the moment: %s. New arrivals wait outside." % (_why(Sim.rwy_config.arr[0]) if not Sim.rwy_config.arr.is_empty() and not ok[Sim.rwy_config.arr[0]].ok else "the runway is closed"), "warn")
		elif _stopped and can: tr.flow_stop = false; _stopped = false; sys.note("met", "Landings are possible again")
	var worst: Aircraft = null
	for ac: Aircraft in Sim.aircraft:
		if ac.on_ground or not ac.is_arrival or ac.phase == P.CRASHED or ac.emergency != "" or ac.tags.has("returning"): continue
		if can and int(tries.get(ac.id, 0)) < 3: _wait.erase(ac.id); continue
		_wait[ac.id] = float(_wait.get(ac.id, 0.0)) + 1.0
		if ac.phase == P.FINAL and sys.final_nm(ac) < 6.0 or ac.phase == P.GO_AROUND: continue
		var gives_up: bool = float(_wait[ac.id]) > PATIENCE or not can and ac.fuel_min < LinkRamp.KEEP + 3.0 or int(tries.get(ac.id, 0)) >= 3 or int(tries.get(ac.id, 0)) == 2 and not can
		if gives_up and (worst == null or _wait[ac.id] > _wait[worst.id]): worst = ac
		elif _wait[ac.id] > 200.0 and not _told.has("%d/hold" % ac.id) and ac.checked_in: _told["%d/hold" % ac.id] = true; Radio.pilot_call(ac, &"HOLDING", {"text": "we can wait another %d minutes, then we go to " % clampi(int(ac.fuel_min - LinkRamp.KEEP), 1, 10) + DIVERT[ac.id % DIVERT.size()]})
	if worst != null and Sim.time > _next_divert: _next_divert = Sim.time + 40.0; divert(worst, "we cannot land here")

## It stops being an arrival and leaves like a departure, so every controller knows what to do with it.
func divert(ac: Aircraft, why: String, where := "") -> void:
	var st: Variant = Sim.state_of(ac); if st == null or ac.on_ground: return
	var to: String = where if where != "" else DIVERT[ac.id % DIVERT.size()]; diverted.append(ac.callsign)
	if ac.approach_runway != "": Sim.commands._break_off(ac, st)
	Radio.pilot_call(ac, &"DIVERTING", {"text": "%s, we divert to %s" % [why, to]})
	ac.is_arrival = false; ac.destination = "KDIV"; ac.dest_name = to; ac.stand = ""; ac.request = &""; ac.star = ""; ac.has_clearance = true; ac.direct_fix = ""; st.legs = []; st.lat = 1; st.never_vectored = false
	var out := roundf(Units.bearing(Vector3.ZERO, ac.pos) / 10.0) * 10.0; ac.asg_heading = 360.0 if out < 1.0 else out; ac.asg_alt = 9000.0; ac.asg_speed = -1.0; ac.asg_turn = ""; ac.fix = "SALTY" if ac.pos.z < 0.0 else "DUNES"
	Sim.set_phase(ac, P.CLIMB); if ac.controller == &"TWR": Sim.set_controller(ac, &"APP")
	sys.note("met", "%s diverts to %s: %s" % [ac.callsign, to, why]); sys.points.diverted(ac, to, why); tries.erase(ac.id); _wait.erase(ac.id)

# ------------------------------------------------------------------ wind shear, every frame but only while there is a downburst
func _outflow(p: Vector3) -> Vector2:
	var b: Dictionary = sys.f.burst; var at := Vector2(p.x, p.z) - (b.pos as Vector2); var q: float = at.length() / b.r
	return at.normalized() * float(b.kt) * q * exp(0.5 * (1.0 - q * q)) * sys.f._burst_power() * clampf(1.15 - p.y / 520.0, 0.0, 1.0)

func fast(_dt: float) -> void:
	if sys.f.burst.is_empty():
		if not _gust.is_empty(): _gust.clear()
		return
	for ac: Aircraft in Sim.aircraft:
		if ac.on_ground or ac.pos.y > 600.0 or not ac.phase in [P.FINAL, P.CLIMB, P.GO_AROUND]: continue
		var d := Units.dir(ac.track); var v := _outflow(ac.pos); var head := -(v.x * d.x + v.y * d.z)
		var g: Dictionary = _gust.get_or_add(ac.id, {"last": head, "top": head, "said": false})
		var step := head - float(g.last); g.last = head; g.top = maxf(g.top, head)
		ac.ias = maxf(ac.ias + step, 60.0)
		var lost: float = g.top - head; var st: Variant = Sim.state_of(ac); if st == null or g.said: continue
		if ac.phase == P.FINAL and ac.pos.y > 25.0 and (lost > 24.0 or ac.ias < st.vref - 10.0):
			g.said = true; sys.note("met", "%s lost %d knots on final to %s" % [ac.callsign, roundi(lost), ac.approach_runway]); around(ac, "wind shear, we lost %d knots" % int(snappedf(maxf(lost, 10.0), 5.0)))
		elif ac.phase == P.CLIMB and not ac.is_arrival and lost > 15.0:
			g.said = true; Radio.pilot_call(ac, &"SHEAR", {"text": "wind shear after takeoff, we lost %d knots" % int(snappedf(lost, 5.0))}); sys.note("met", "%s lost %d knots after takeoff" % [ac.callsign, roundi(lost)])

func command(ac: Aircraft, cmd: Dictionary) -> void:
	# sending somebody around because of the runway, the weather or a vehicle is good judgement
	if cmd.get("t", "") == "GO_AROUND": pass
	elif cmd.get("t", "") == "APPROACH" and str(cmd.get("kind", "ILS")) != "VIS":
		var e := str(cmd.get("runway", "")); if not lost(e): return
		if sys.f.vis_sm >= 3.0 and sys.f.ceiling_ft >= 1000.0: ac.approach_kind = "VIS"; Radio.pilot_call(ac, &"NO_BEAM", {"text": "no localizer for runway %s, but we have it in sight, we come in by eye" % e})

## The beam of this end is off or broken, and will not come by itself in a moment.
func lost(e: String) -> bool:
	return AirportField.SIDE.has(e) and not sys.f.ils_ok(e, "loc") and sys.f.ils[e].check <= 0.0 and (sys.f.ils[e].on or not sys.f.ils_auto or not sys.f.has_power())

## True while something outside the player's control stands against a landing here.
func hazard(rw: String) -> String:
	if not AirportField.SIDE.has(rw): return ""
	var p: String = AirportField.SIDE[rw]
	if absf(sys.f.shear(rw)) >= 20.0: return "wind shear"
	if not sys.f.on_runway(p).is_empty(): return "a vehicle on the runway"
	if not sys.f.usable(rw).ok: return "the weather"
	if Sim.closed_runways.has(p): return "a closed runway"
	return ""

func objection(ac: Aircraft, t: String, cmd: Dictionary) -> String:
	var f := sys.f
	if t in ["TAKEOFF", "LUAW"] and AirportField.SIDE.has(ac.assigned_runway) and absf(f.shear(ac.assigned_runway)) >= 30.0: return "there is a microburst over the runway, we will wait for it to pass"
	if t == "APPROACH" and str(cmd.get("kind", "ILS")) != "VIS":
		var e := str(cmd.get("runway", ""))
		if lost(e) and not (f.vis_sm >= 3.0 and f.ceiling_ft >= 1000.0): return "we are not receiving the localizer for runway " + e
	return ""
