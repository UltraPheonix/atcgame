extends RefCounted
## Safety net: radar separation with a one-minute look-ahead, wake spacing, runway occupancy and incursions,
## minimum altitudes and collisions. Every loss is counted once in `losses`.
## Alert levels: "caution" and "warning" are predictions, "alert" is an actual loss (that is what the score counts).

const Nav := preload("res://sim/nav.gd")
const P := Aircraft.Phase
const NM := 1852.0
const KT := 0.514444
const FT := 0.3048
const VERT_FT := 1000.0
const VERT_TOL := 150.0           ## altitude wobble that is not a loss
const DEP_WAKE_S := 120.0
const WAKE_NM := {"HH": 4.0, "HM": 5.0, "HL": 6.0, "ML": 4.0}
const SAMPLES := 6                ## look-ahead points, 10 s apart

var sim
var losses: Array = []            ## [{time, kind: "separation"|"wake"|"runway"|"altitude", severity 1..3, ac: [ids], callsigns, min_nm, min_ft, text}]
var final_gaps: Array = []        ## [{lead, trail, rwy, nm, need}] every pair on final, for radar and hints
var dep_log := {}                 ## pair -> {time, id, wake, type, callsign} last aircraft airborne from it
var _pairs := {}                  ## "lo:hi" -> {n_loss, n_pred, n_clear, event}
var _low := {}                    ## id -> scans below the minimum altitude
var _done := {}                   ## event key -> time, so that nothing is counted twice
var _t_radar := 0.0; var _t_rwy := 0.0; var _odd := false

func setup(s) -> void:
	sim = s
	losses.clear(); final_gaps.clear(); dep_log.clear(); _pairs.clear(); _low.clear(); _done.clear()

func step(dt: float) -> void:
	_odd = not _odd
	if _odd: _collisions()
	_t_rwy += dt
	if _t_rwy >= 0.5: _t_rwy = 0.0; _runways()
	_t_radar += dt
	if _t_radar >= 1.0: _t_radar = 0.0; _radar()

func forget(ac: Aircraft) -> void:
	for k in _pairs.keys():
		if k.begins_with("%d:" % ac.id) or k.ends_with(":%d" % ac.id): sim.clear_alert("sep" + k); _pairs.erase(k)
	_low.erase(ac.id); sim.clear_alert("low%d" % ac.id)

func _count(kind: String, severity: int, acs: Array, text: String, nm := -1.0, ft := -1.0) -> Dictionary:
	var e := {"time": sim.time, "kind": kind, "severity": severity, "ac": acs.map(func(a): return a.id), "callsigns": acs.map(func(a): return a.callsign), "min_nm": nm, "min_ft": ft, "text": text}
	losses.append(e)
	return e

## True once per key and period.
func _once(key: String, period := 150.0) -> bool:
	if sim.time - _done.get(key, -1e9) < period: return false
	_done[key] = sim.time
	return true

# ================================================================== radar
static func wake_need(lead: Aircraft, trail: Aircraft) -> float:
	return WAKE_NM.get(lead.wake() + trail.wake(), 0.0)

func _final_dist(a: Aircraft) -> float:
	return -Airport.rwy_local(a.approach_runway, a.pos).x / NM

## Where it will be in the next minute, following its present clearance: 10 s steps of [x, alt ft, z].
func _predict(a: Aircraft, st: Nav.AcState) -> PackedVector3Array:
	var out := PackedVector3Array()
	var p := a.pos; var alt := a.alt(); var trk := a.track
	var tgt := trk
	var rw := a.approach_runway
	if st.loc: tgt = Airport.RWY[rw].hdg
	elif st.lat == Nav.Lat.HEADING:
		var h := a.asg_heading if a.asg_heading >= 0.0 else st.hdg_after
		if h >= 0.0: tgt = h + Units.turn(a.heading, a.track)
	elif st.lat == Nav.Lat.DIRECT and Airport.FIXES.has(a.direct_fix): tgt = Units.bearing(p, Airport.fix_pos(a.direct_fix))
	elif st.lat == Nav.Lat.STAR and not st.legs.is_empty(): tgt = Units.bearing(p, Airport.fix_pos(st.legs[0]))
	var goal := a.asg_alt if a.asg_alt > 0.0 else alt + a.vs
	var spd := a.gs * KT; var vs := a.vs
	if absf(goal - alt) > 200.0 and absf(vs) < 600.0: vs = signf(goal - alt) * 1200.0
	for i in SAMPLES:
		var e := Units.turn(trk, tgt)
		var d := clampf(e, -24.0, 24.0)
		p += Units.dir(trk + d * 0.5) * spd * 10.0; trk += d
		if st.loc or rw != "":
			var l: Vector2 = Airport.rwy_local(rw, p)
			if st.loc: alt = minf(alt, maxf(Units.alt_ft(Airport.glide_y(maxf(0.0, -l.x))), 20.0))
			elif l.x < -3000.0 and absf(l.y) < 700.0 and absf(Units.turn(trk, Airport.RWY[rw].hdg)) < 50.0: tgt = Airport.RWY[rw].hdg; trk = tgt
		if not st.loc:
			if absf(goal - alt) <= absf(vs) / 6.0: alt = goal
			elif signf(goal - alt) == signf(vs): alt += vs / 6.0
		out.append(Vector3(p.x, alt, p.z))
	return out

## Miles this pair needs, or 0 when nothing is required of the radar controller.
func _need(a: Aircraft, sa: Nav.AcState, b: Aircraft, sb: Nav.AcState, d: float, dv: float) -> float:
	var ra := Vector2(a.pos.x, a.pos.z).length() / NM; var rb := Vector2(b.pos.x, b.pos.z).length() / NM
	if a.controller == &"CTR" and b.controller == &"CTR": return 0.0
	if a.approach_runway != "" and b.approach_runway != "":
		if a.approach_runway == b.approach_runway:
			if sa.loc and sb.loc:
				var trail := a if _final_dist(a) > _final_dist(b) else b
				var lead := b if trail == a else a
				if _final_dist(lead) < 0.1: return 0.0
				var w := wake_need(lead, trail)
				if trail.approach_kind == "VIS": return maxf(1.6, w * 0.8)
				return maxf(2.5, w)
		elif Airport.RWY[a.approach_runway].hdg == Airport.RWY[b.approach_runway].hdg and ((sa.loc and sb.loc) or (sim.wx.is_vmc() and (sa.loc or sb.loc) and ra < 14.0 and rb < 14.0)): return 0.0
	var da := not a.is_arrival; var db := not b.is_arrival
	# tower keeps departures, missed approaches and landing traffic apart by sight and by runway
	var close: bool = ra < 5.0 or rb < 5.0
	if da and db and sim.time - float(a.tags.get("airborne_time", -999.0)) < 200.0 and sim.time - float(b.tags.get("airborne_time", -999.0)) < 260.0: return 0.7 if dv < 600.0 else 0.0
	if close and (sim.wx.is_vmc() or sim.time - maxf(sa.ga_t, sb.ga_t) < 100.0) and absf(absf(a.pos.z - b.pos.z) - 400.0) < 160.0 and absf(Units.turn(a.track, b.track)) < 12.0 and ra < 6.0 and rb < 6.0: return 0.0 # side by side off the parallel runways, in sight of each other
	if close and (sa.loc or sb.loc or a.phase == P.GO_AROUND or b.phase == P.GO_AROUND or a.controller == &"TWR" or b.controller == &"TWR") and minf(a.alt(), b.alt()) < 3200.0:
		return 0.5 if not (sa.loc and sb.loc) else 0.0
	if a.tags.has("circuit") or b.tags.has("circuit"): return 0.2 if dv < 200.0 else 0.0          # a student in the circuit sees the others
	if a.vfr or b.vfr: return 1.5 if dv < 500.0 else 0.0
	return 0.7 if apart(a, b) else Life.miles()

## Flying away from each other: 15 degrees or more between the courses, nobody still has to cross the way of the other, and the distance grows.
static func apart(a: Aircraft, b: Aircraft) -> bool:
	if absf(Units.turn(a.track, b.track)) < 15.0: return false
	var p := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z); var u := Vector2(sin(deg_to_rad(a.track)), -cos(deg_to_rad(a.track))); var v := Vector2(sin(deg_to_rad(b.track)), -cos(deg_to_rad(b.track)))
	if p.dot(v * b.gs - u * a.gs) <= 0.0: return false
	var c := u.cross(v); if absf(c) < 0.05: return true      # opposite directions, and already past each other
	return not (p.cross(v) / c > 0.0 and p.cross(u) / c > 0.0)

func _radar() -> void:
	final_gaps.clear()
	var air: Array[Aircraft] = []; var sts: Array = []; var pre: Array = []
	for a: Aircraft in sim.aircraft:
		if a.on_ground or a.phase == P.CRASHED: continue
		var st: Nav.AcState = sim.state_of(a)
		if st == null: continue
		air.append(a); sts.append(st); pre.append(_predict(a, st))
		_min_altitude(a, st, pre[-1][2])
	var n := air.size(); var seen := {}
	for i in n:
		var a := air[i]; var sa: Nav.AcState = sts[i]
		for j in range(i + 1, n):
			var b := air[j]
			var dx := a.pos.x - b.pos.x; var dz := a.pos.z - b.pos.z
			var d2 := dx * dx + dz * dz
			if d2 > 1.4e9: continue # 20 nm
			var sb: Nav.AcState = sts[j]
			var d := sqrt(d2) / NM; var dv := absf(a.pos.y - b.pos.y) / FT
			if sa.loc and sb.loc and a.approach_runway == b.approach_runway: _note_gap(a, b, d)
			var need := _need(a, sa, b, sb, d, dv)
			var key := "%d:%d" % [mini(a.id, b.id), maxi(a.id, b.id)]
			var rec: Dictionary = _pairs.get(key, {})
			var lost := need > 0.0 and d < need - 0.06 and dv < VERT_FT - VERT_TOL
			var tp := 999.0
			if need > 0.0 and not lost and d < need + 14.0:
				var pa: PackedVector3Array = pre[i]; var pb: PackedVector3Array = pre[j]
				for k in SAMPLES:
					var ex := pa[k].x - pb[k].x; var ez := pa[k].z - pb[k].z
					if sqrt(ex * ex + ez * ez) / NM < need * 0.94 and absf(pa[k].y - pb[k].y) < 800.0: tp = (k + 1) * 10.0; break
			if not lost and tp > 900.0 and rec.is_empty(): continue
			if rec.is_empty(): rec = {"l": 0, "p": 0, "c": 0, "ev": {}}; _pairs[key] = rec
			seen[key] = true
			_judge(key, rec, a, sa, b, sb, d, dv, need, lost, tp)
	for k in _pairs.keys():
		if not seen.has(k): sim.clear_alert("sep" + k); _pairs.erase(k)

func _note_gap(a: Aircraft, b: Aircraft, d: float) -> void:
	var trail := a if _final_dist(a) > _final_dist(b) else b
	var lead := b if trail == a else a
	final_gaps.append({"lead": lead, "trail": trail, "rwy": a.approach_runway, "nm": d, "need": maxf(2.5, wake_need(lead, trail))})

func _judge(key: String, rec: Dictionary, a: Aircraft, sa: Nav.AcState, b: Aircraft, sb: Nav.AcState, d: float, dv: float, need: float, lost: bool, tp: float) -> void:
	var id := "sep" + key
	if lost:
		rec.l += 1; rec.c = 0
		var same: bool = sa.loc and sb.loc and a.approach_runway == b.approach_runway
		var trail := a if same and _final_dist(a) > _final_dist(b) else b
		var lead := b if trail == a else a
		var wake: bool = same and d >= 2.5 and wake_need(lead, trail) > 2.5
		if rec.l == 3 and rec.ev.is_empty():
			var sev := 1 if d > need * 0.8 or dv > 700.0 else (2 if d > need * 0.45 or dv > 400.0 else 3)
			var txt := "%s too close behind %s: %.1f of %.0f miles" % [trail.callsign, lead.callsign, d, need] if wake else "%s and %s: %.1f miles, %d ft" % [a.callsign, b.callsign, d, int(snappedf(dv, 100.0))]
			rec.ev = _count("wake" if wake else "separation", sev, [trail, lead], txt, d, dv)
			sim.raise_alert("alert", "wake" if wake else "separation loss", txt, [trail, lead], id)
		elif not rec.ev.is_empty():
			var ev: Dictionary = rec.ev
			if d < ev.min_nm: ev.min_nm = d; ev.min_ft = dv
			if not wake and d < need * 0.45 and dv < 400.0: ev.severity = 3
			sim.raise_alert("alert", ev.kind if ev.kind == "wake" else "separation loss", "%s and %s: %.1f miles, %d ft" % [a.callsign, b.callsign, d, int(snappedf(dv, 100.0))] if ev.kind != "wake" else ev.text, [a, b], id)
		return
	if not rec.ev.is_empty():
		rec.c += 1
		if rec.c > 8: rec.ev = {}; rec.l = 0; rec.p = 0; sim.clear_alert(id)
		return
	rec.l = 0
	if tp < 900.0:
		rec.p += 1; rec.c = 0
		if rec.p >= 3: sim.raise_alert("warning" if tp <= 30.0 else "caution", "conflict", "Conflict in %d seconds: %s and %s" % [int(tp), a.callsign, b.callsign], [a, b], id)
	else:
		rec.c += 1
		if rec.c > 3: sim.clear_alert(id); _pairs.erase(key)

func _min_altitude(a: Aircraft, st: Nav.AcState, soon: Vector3) -> void: # soon: predicted [x, alt, z] in half a minute
	var k := "low%d" % a.id
	if st.loc or st.lat == Nav.Lat.VISUAL or a.vfr or a.phase == P.GO_AROUND or (not a.is_arrival and (a.vs > 200.0 or sim.time - float(a.tags.get("airborne_time", -999.0)) < 90.0)) or (a.vs > 300.0 and a.asg_alt > a.alt() + 200.0 and _low.get(a.id, 0) == 0):
		if _low.has(a.id): _low.erase(a.id); sim.clear_alert(k)
		return
	var mva: float = sim.nav.min_altitude(a.pos)
	if a.alt() < mva - 200.0 and soon.y < sim.nav.min_altitude(soon) - 200.0:
		_low[a.id] = _low.get(a.id, 0) + 1
		if _low[a.id] == 4:
			var t := "%s is at %d ft, the minimum here is %d" % [a.callsign, int(snappedf(a.alt(), 100.0)), int(mva)]
			if _once("low%d" % a.id): _count("altitude", 2 if a.alt() > mva - 1000.0 else 3, [a], t, -1.0, mva - a.alt())
			sim.raise_alert("warning", "low altitude", t, [a], k)
	elif _low.has(a.id): _low.erase(a.id); sim.clear_alert(k)

# ================================================================== runways
func _state(a: Aircraft) -> Nav.AcState:
	return sim.state_of(a)

func occupants(pair: String) -> Array:
	var out := []
	for a: Aircraft in sim.aircraft:
		if a.on_ground and a.phase != P.PARKED and a.phase != P.ARRIVED and _state(a) != null and _state(a).on_rwy == pair: out.append(a)
	return out

## Arrivals on final to a runway pair, nearest first: [[nm, ac], ...]
func inbound(pair: String, within := 12.0) -> Array:
	var out := []
	for a: Aircraft in sim.aircraft:
		if a.on_ground or a.approach_runway == "" or not (a.phase == P.FINAL) or Airport.RWY[a.approach_runway].pair != pair: continue
		var d := _final_dist(a)
		if d > -0.6 and d < within: out.append([d, a])
	out.sort_custom(func(x, y): return x[0] < y[0])
	return out

func seconds_out(d: float, a: Aircraft) -> float:
	return maxf(d, 0.0) / maxf(a.gs, 60.0) * 3600.0

func airborne(ac: Aircraft) -> void:
	var rw := ac.assigned_runway
	if Airport.RWY.has(rw): dep_log[Airport.RWY[rw].pair] = {"time": sim.time, "id": ac.id, "wake": ac.wake(), "type": ac.type, "callsign": ac.callsign}

func entered_runway(ac: Aircraft, st: Nav.AcState, pair: String) -> void:
	if ac.phase in [P.LANDING_ROLL, P.TAKEOFF_ROLL]: return
	if ac.phase == P.VACATING and sim.time - float(ac.tags.get("touchdown_time", -999.0)) < 12.0: return
	if not st.cross_ok.has(pair) and not (ac.luaw or ac.cleared_takeoff):
		_incursion("%s is on runway %s without a clearance" % [ac.callsign, pair], [ac], 2, "enter%d" % ac.id); return
	for o in occupants(pair):
		if o == ac: continue
		var os := _state(o)
		var along: float = (ac.pos - o.pos).dot(Units.dir(o.heading))
		if o.phase == P.TAKEOFF_ROLL and along > -40.0 and os.v > 8.0: _incursion("%s entered runway %s in front of %s taking off" % [ac.callsign, pair, o.callsign], [ac, o], 3, _pk(ac, o))
		elif o.phase == P.LANDING_ROLL and along > 0.0 and os.v > 16.0 and along < os.v * os.v / 3.0 + 250.0: _incursion("%s entered runway %s in front of %s landing" % [ac.callsign, pair, o.callsign], [ac, o], 3, _pk(ac, o))
	for x in inbound(pair, 2.0):
		if seconds_out(x[0], x[1]) < 42.0: _incursion("%s entered runway %s with %s on short final" % [ac.callsign, pair, x[1].callsign], [ac, x[1]], 2, _pk(ac, x[1]))

func left_runway(_ac: Aircraft, _st: Nav.AcState, _pair: String) -> void:
	pass

func _pk(a: Aircraft, b: Aircraft) -> String:
	return "rwy%d:%d" % [mini(a.id, b.id), maxi(a.id, b.id)]

func _incursion(text: String, acs: Array, severity: int, key: String) -> void:
	if not _once(key): return
	_count("runway", severity, acs, text)
	sim.raise_alert("alert", "runway incursion", text, acs, key, 14.0)

## Departures that roll towards somebody, landings over traffic, wake intervals between departures.
func _runways() -> void:
	for a: Aircraft in sim.aircraft:
		if a.phase == P.TAKEOFF_ROLL:
			var pair: String = Airport.RWY[a.assigned_runway].pair if Airport.RWY.has(a.assigned_runway) else ""
			if pair == "": continue
			if not a.tags.has("roll_checked"): a.tags.roll_checked = true; _roll_started(a, pair)
			var st := _state(a)
			if st.v > 12.0 and not st.rejecting:
				var o := on_runway_ahead(a, 2600.0)
				if o != null and o.phase != P.TAKEOFF_ROLL: _incursion("%s is taking off towards %s" % [a.callsign, o.callsign], [a, o], 3, _pk(a, o))
		elif a.phase == P.FINAL and a.pos.y < 24.0:
			var l: Vector2 = Airport.rwy_local(a.approach_runway, a.pos)
			if l.x < -250.0: continue
			for o in occupants(Airport.RWY[a.approach_runway].pair):
				var ox: float = Airport.rwy_local(a.approach_runway, o.pos).x
				if ox < l.x - 60.0: continue
				if o.phase in [P.TAKEOFF_ROLL, P.LANDING_ROLL] and ox - l.x > 1800.0: continue
				if o.phase == P.VACATING and absf(Airport.rwy_local(a.approach_runway, o.pos).y) > 30.0 and _state(o).v > 3.0: continue
				_incursion("%s is landing with %s on the runway" % [a.callsign, o.callsign], [a, o], 3, _pk(a, o))

func _roll_started(a: Aircraft, pair: String) -> void:
	for x in inbound(pair, 1.5):
		if Airport.RWY[x[1].approach_runway].hdg == Airport.RWY[a.assigned_runway].hdg and seconds_out(x[0], x[1]) < 30.0: _incursion("%s starts its takeoff with %s %.1f miles out" % [a.callsign, x[1].callsign, x[0]], [a, x[1]], 1, _pk(a, x[1]))
	for o in occupants(pair):
		if o != a and o.phase == P.TAKEOFF_ROLL and (o.pos - a.pos).dot(Units.dir(a.heading)) > 0.0: _incursion("%s and %s on the takeoff roll together" % [a.callsign, o.callsign], [a, o], 2, _pk(a, o))
	var d: Dictionary = dep_log.get(pair, {})
	if d.is_empty() or d.id == a.id: return
	var gap: float = sim.time - d.time
	var lead: Aircraft = sim.by_id(d.id)
	if d.wake == "H" and gap < DEP_WAKE_S - 30.0 or d.wake == "M" and a.wake() == "L" and gap < 60.0: # roll to lift-off adds about 30 s
		if _once("depwake%d" % a.id):
			var t := "%s follows the %s after %d seconds" % [a.callsign, "heavy " + d.callsign if d.wake == "H" else d.callsign, int(gap + 30.0)]
			var acs := [a] + ([lead] if lead != null else [])
			_count("wake", 1 if gap > 50.0 else 2, acs, t); sim.raise_alert("alert", "wake", t, acs, "depwake%d" % a.id, 12.0)
	elif lead != null and not lead.on_ground and Units.dist_h(lead.pos, a.pos) < 1830.0 and _once("dep6000%d" % a.id):
		var t := "%s rolls with %s less than 6000 ft ahead" % [a.callsign, lead.callsign]
		_count("separation", 1, [a, lead], t, Units.dist_nm(lead.pos, a.pos), 0.0); sim.raise_alert("alert", "separation loss", t, [a, lead], "dep6000%d" % a.id, 12.0)

## Somebody a landing crew would not land over. Gives people who are just leaving the runway until the last moment.
func landing_blocked_by(ac: Aircraft) -> Aircraft:
	var rw := ac.approach_runway
	if rw == "": return null
	var l: Vector2 = Airport.rwy_local(rw, ac.pos)
	var d := -l.x / NM
	if not sim.wx.is_vmc() and d > 0.25 and ac.pos.y > 80.0: return null # cannot see that far
	for o: Aircraft in occupants(Airport.RWY[rw].pair):
		var ol: Vector2 = Airport.rwy_local(rw, o.pos); var os := _state(o)
		if ol.x < -120.0: continue
		match o.phase:
			P.TAKEOFF_ROLL:
				if os.v > 22.0 and not os.rejecting: continue
			P.LANDING_ROLL:
				if ol.x > 1500.0 and os.v > 10.0 or d > 0.3 and os.v > 12.0: continue
			P.LINED_UP:
				if o.cleared_takeoff and d > 0.36: continue
			P.CRASHED: return o
			_:
				if os.v > 2.0 and (d > 0.2 or absf(ol.y) > 45.0): continue
		return o
	return null

## The nearest aircraft on the ground ahead on the same runway, close enough to the centreline to matter.
func on_runway_ahead(ac: Aircraft, dist: float) -> Aircraft:
	var st := _state(ac)
	var pair := st.on_rwy if st.on_rwy != "" else Airport.pair_of(ac.pos, 10.0)
	if pair == "": return null
	var f := Units.dir(ac.heading); var zc: float = Airport.PAIRS[pair].z
	var best: Aircraft = null; var bd := dist + st.nose
	for o: Aircraft in occupants(pair):
		if o == ac: continue
		var os := _state(o)
		var along: float = (o.pos - ac.pos).dot(f)
		if along < 8.0 or along > bd: continue
		var fo := Units.dir(o.heading)
		var n := o.pos + fo * os.nose; var t := o.pos - fo * os.tail
		var reach := st.half_span + 7.0
		if absf(o.pos.z - zc) > reach and absf(n.z - zc) > reach and absf(t.z - zc) > reach and (n.z - zc) * (t.z - zc) > 0.0: continue
		if o.phase in [P.LANDING_ROLL, P.TAKEOFF_ROLL] and absf(Units.turn(o.heading, ac.heading)) < 40.0 and os.v > st.v - 4.0 and along > 250.0: continue
		bd = along; best = o
	return best

# ================================================================== advice for the command window and the pilots
func _adv(ok: bool, why := "") -> Dictionary:
	return {"ok": ok, "reason": why}

func first_at_entry(ac: Aircraft, st: Nav.AcState) -> bool:
	if ac.phase in [P.LINED_UP, P.HOLD_SHORT]: return true
	for o: Aircraft in sim.aircraft:
		if o != ac and o.on_ground and o.phase in [P.HOLD_SHORT, P.TAXI_OUT] and o.assigned_runway == ac.assigned_runway:
			var os := _state(o)
			if os.goal == st.goal and os.limit - os.s < st.limit - st.s: return false
	return true

## Somebody who has been told to go onto the runway but has not got there yet.
func _entering(ac: Aircraft, pair: String) -> Aircraft:
	for o: Aircraft in sim.aircraft:
		if o == ac or not o.on_ground: continue
		var os := _state(o)
		if os == null or os.on_rwy != "" or os.hold_cmd: continue
		if (o.luaw or o.cleared_takeoff) and Airport.RWY.has(o.assigned_runway) and Airport.RWY[o.assigned_runway].pair == pair and o.phase in [P.TAXI_OUT, P.HOLD_SHORT]: return o
	return null

func _crossing_soon(ac: Aircraft, pair: String) -> Aircraft:
	for o: Aircraft in sim.aircraft:
		if o != ac and o.on_ground and o.tags.get("cross_ok", false) and _state(o) != null and _state(o).cross_ok.has(pair) and _state(o).on_rwy == "": return o
	return null

func takeoff_advice(ac: Aircraft, rw: String) -> Dictionary:
	if not Airport.RWY.has(rw): return _adv(false, "No runway assigned")
	var pair: String = Airport.RWY[rw].pair
	if sim.closed_runways.has(pair): return _adv(false, "Runway closed: %s" % sim.closed_runways[pair])
	var x0: float = Airport.rwy_local(rw, ac.pos).x
	var e := _entering(ac, pair)
	if e != null and ac.phase != P.LINED_UP: return _adv(false, "%s is lining up" % e.callsign)
	e = _crossing_soon(ac, pair)
	if e != null: return _adv(false, "%s is about to cross" % e.callsign)
	for o in occupants(pair):
		if o == ac or (ac.phase == P.LINED_UP and Airport.rwy_local(rw, o.pos).x < x0): continue
		if o.phase == P.TAKEOFF_ROLL: return _adv(false, "%s is still rolling" % o.callsign)
		return _adv(false, "%s is on the runway" % o.callsign)
	for x in inbound(pair, 6.0):
		if x[0] > -0.6 and (x[0] < 2.2 or seconds_out(x[0], x[1]) < 65.0): return _adv(false, "%s is %.1f miles out" % [x[1].callsign, maxf(x[0], 0.0)])
	for o in sim.aircraft: # the runways have been turned round and somebody still comes in the old way: the two would meet head on
		if o == ac or o.phase != P.FINAL or not Airport.RWY.has(o.approach_runway) or absf(Units.turn(Airport.RWY[o.approach_runway].hdg, Airport.RWY[rw].hdg)) < 90.0: continue
		var m: float = -Airport.rwy_local(o.approach_runway, o.pos).x / NM
		if m > -0.3 and m < 8.0: return _adv(false, "%s comes the other way, %d miles out" % [o.callsign, maxi(roundi(m), 1)])
	for o in sim.aircraft: # somebody leaves the other runway: side by side is only free when that one has a heading away from us and the routes part
		if o == ac or o.is_arrival or not Airport.RWY.has(o.assigned_runway) or Airport.RWY[o.assigned_runway].pair == pair or parted(ac, rw, o): continue
		if o.phase == P.TAKEOFF_ROLL or (o.phase == P.LINED_UP and o.cleared_takeoff): return _adv(false, "%s leaves the other runway right now, and nothing turns it away from you" % o.callsign)
		if o.phase == P.CLIMB and o.alt() < 7000.0 and Units.dist_nm(o.pos, ac.pos) < 3.2: return _adv(false, "%s left the other runway and is only %.1f miles ahead" % [o.callsign, Units.dist_nm(o.pos, ac.pos)])
	if Life.slot_text() != "": return _adv(false, Life.slot_text())
	if TakeoffSlots.why_not(ac) != "": return _adv(false, TakeoffSlots.why_not(ac))
	var d: Dictionary = dep_log.get(pair, {})
	if not d.is_empty():
		var gap: float = sim.time - d.time
		if d.wake == "H" and gap < DEP_WAKE_S - 25.0: return _adv(false, "Wake behind heavy %s, %d s to go" % [d.callsign, int(DEP_WAKE_S - 25.0 - gap)])
		if d.wake == "M" and ac.wake() == "L" and gap < 60.0: return _adv(false, "Wake behind %s, %d s to go" % [d.callsign, int(60.0 - gap)])
		var o: Aircraft = sim.by_id(d.id)
		if o != null and not o.on_ground and Units.dist_h(o.pos, ac.pos) < 4200.0 and gap < 90.0: return _adv(false, "%s is only %.1f miles ahead" % [o.callsign, Units.dist_nm(o.pos, ac.pos)])
	return _adv(true)

## The heading that leads away from the other runway: 15 degrees to the north from the northern one, to the south from the southern one.
static func away_heading(rw: String, deg := 15.0) -> float:
	var r: Dictionary = Airport.RWY[rw]; var north: bool = r.thr.z < -600.0
	return fposmod(r.hdg + deg * (1.0 if north == (r.hdg > 180.0) else -1.0), 360.0)

## `o` has left, or is leaving, the other runway: does it turn away from `ac`, and do the two routes stay apart later on?
static func parted(ac: Aircraft, rw: String, o: Aircraft) -> bool:
	var ow: String = o.assigned_runway
	if absf(Units.turn(Airport.RWY[rw].hdg, Airport.RWY[ow].hdg)) > 90.0: return false
	var north := ac; var south := o
	if Airport.RWY[rw].thr.z > Airport.RWY[ow].thr.z: north = o; south = ac
	if int(FlightPlans.FIX_SIDE.get(north.fix, 0)) <= int(FlightPlans.FIX_SIDE.get(south.fix, 0)): return false
	return o.asg_heading >= 0.0 and absf(Units.turn(o.asg_heading, away_heading(ow, 25.0))) < 13.0

func lineup_advice(ac: Aircraft, rw: String) -> Dictionary:
	if not Airport.RWY.has(rw): return _adv(false, "No runway assigned")
	var pair: String = Airport.RWY[rw].pair
	if sim.closed_runways.has(pair): return _adv(false, "Runway closed: %s" % sim.closed_runways[pair])
	var e := _entering(ac, pair)
	if e != null: return _adv(false, "%s is lining up" % e.callsign)
	for o in occupants(pair):
		if o == ac: continue
		if o.phase in [P.TAKEOFF_ROLL, P.LANDING_ROLL] and (o.pos - ac.pos).dot(Units.dir(Airport.RWY[rw].hdg)) > 150.0 and absf(Units.turn(o.heading, Airport.RWY[rw].hdg)) < 90.0: continue
		if o.phase == P.VACATING or o.phase == P.TAXI_IN: continue
		return _adv(false, "%s is on the runway" % o.callsign)
	for x in inbound(pair, 8.0):
		if x[0] < 4.5: return _adv(false, "%s is %.1f miles out" % [x[1].callsign, maxf(x[0], 0.0)])
	return _adv(true)

func landing_advice(ac: Aircraft, rw: String) -> Dictionary:
	if not Airport.RWY.has(rw): return _adv(false, "No runway")
	var pair: String = Airport.RWY[rw].pair
	if sim.closed_runways.has(pair): return _adv(false, "Runway closed: %s" % sim.closed_runways[pair])
	var d := -Airport.rwy_local(rw, ac.pos).x / NM; var t := seconds_out(d, ac)
	for x in inbound(pair, 14.0):
		if x[1] != ac and x[0] < d and x[0] > -0.6 and d - x[0] < 2.3: return _adv(false, "%s is %.1f miles ahead" % [x[1].callsign, d - x[0]])
	var e := _entering(ac, pair)
	if e != null and not e.cleared_takeoff: return _adv(false, "%s is lining up" % e.callsign)
	for o in occupants(pair):
		if o.phase == P.LINED_UP and not (o.cleared_takeoff and t > 45.0): return _adv(false, "%s is lined up" % o.callsign)
		if o.phase in [P.LANDING_ROLL, P.VACATING] and t > 45.0 or o.phase == P.TAKEOFF_ROLL and t > 30.0: continue
		if o.phase != P.LINED_UP and _state(o).v > 2.0 and t > 45.0: continue
		if o.phase != P.LINED_UP: return _adv(false, "%s is on the runway" % o.callsign)
	return _adv(true)

## A plane that a tug pulls along this runway, or back onto it, close to where this one wants to cross: nose to nose neither of them gets on, and nobody can push back from a runway
const TOW_NEAR := 320.0
func _tow_near(ac: Aircraft, pair: String) -> Aircraft:
	for o: Aircraft in sim.aircraft:
		if o != ac and o.on_ground and o.tags.get("towed", false) and absf(o.pos.x - ac.pos.x) < TOW_NEAR and (o.tags.has("driver") and absf(o.pos.z - Airport.PAIRS[pair].z) < 300.0 or Airport.pair_of(o.pos, 30.0) == pair): return o
	return null

func crossing_advice(ac: Aircraft, pair: String) -> Dictionary:
	var tow := _tow_near(ac, pair)
	if tow != null: return _adv(false, "%s is being towed there" % tow.callsign)
	if sim.closed_runways.has(pair): return _adv(true)
	var e := _entering(ac, pair)
	if e != null and e.cleared_takeoff: return _adv(false, "%s is about to take off" % e.callsign)
	for o in occupants(pair):
		if o == ac: continue
		var ahead: bool = (ac.pos - o.pos).dot(Units.dir(o.heading)) > -80.0
		if o.phase == P.TAKEOFF_ROLL and ahead: return _adv(false, "%s is taking off" % o.callsign)
		if o.phase == P.LANDING_ROLL and ahead: return _adv(false, "%s is landing" % o.callsign)
		if o.phase == P.LINED_UP and o.cleared_takeoff: return _adv(false, "%s is about to take off" % o.callsign)
	for x in inbound(pair, 4.0):
		if x[0] < 2.0 or seconds_out(x[0], x[1]) < 60.0: return _adv(false, "%s is %.1f miles out" % [x[1].callsign, maxf(x[0], 0.0)])
	return _adv(true)

# ================================================================== collisions
static func _seg_gap(p1: Vector2, q1: Vector2, p2: Vector2, q2: Vector2) -> float:
	var r := Geometry2D.get_closest_points_between_segments(p1, q1, p2, q2)
	return r[0].distance_to(r[1])

func _shape(a: Aircraft, st: Nav.AcState) -> Array: # fuselage and wing as two segments
	var f := Units.dir(a.heading); var c := Vector2(a.pos.x, a.pos.z); var u := Vector2(f.x, f.z); var w := Vector2(-u.y, u.x)
	return [c + u * (st.nose - 1.0), c - u * (st.tail - 1.0), c + w * (st.half_span - 1.0), c - w * (st.half_span - 1.0)]

func _collisions() -> void:
	var mv: Array[Aircraft] = []
	for a: Aircraft in sim.aircraft:
		if a.phase != P.PARKED and a.phase != P.ARRIVED and not (a.phase == P.CRASHED and a.gs < 1.0 and a.tags.has("wreck_seen")): mv.append(a)
	var n := mv.size()
	for i in n:
		var a := mv[i]; var ap := a.pos
		for j in range(i + 1, n):
			var b := mv[j]
			var dx := ap.x - b.pos.x
			if dx > 85.0 or dx < -85.0: continue
			var dz := ap.z - b.pos.z
			if dz > 85.0 or dz < -85.0: continue
			var dy := absf(ap.y - b.pos.y)
			if a.phase == P.CRASHED and b.phase == P.CRASHED: continue
			if not a.on_ground and not b.on_ground:
				if dx * dx + dz * dz < 2500.0 and dy < 16.0 and ap.y > 1.0: sim.crash(a, b)
				continue
			if dy > 9.0 or (a.gs < 0.5 and b.gs < 0.5): continue
			var sa := _shape(a, sim.state_of(a)); var sb := _shape(b, sim.state_of(b))
			var g := minf(_seg_gap(sa[0], sa[1], sb[0], sb[1]), minf(_seg_gap(sa[0], sa[1], sb[2], sb[3]), minf(_seg_gap(sa[2], sa[3], sb[0], sb[1]), _seg_gap(sa[2], sa[3], sb[2], sb[3]) + 1.5)))
			if g < 1.6: sim.crash(a, b)
