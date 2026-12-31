extends RefCounted
## Airborne model: point mass with indicated / true / ground speed, wind, banked turns and an energy balance between
## thrust, drag and the flight path. Also the takeoff and landing rolls' speed laws (their steering is in ground.gd).

const Nav := preload("res://sim/nav.gd")
const G := 9.80665
const KT := 0.514444
const FT := 0.3048
const NM := 1852.0
const TAN_GS := 0.0524078

var sim
var nav: Nav

func setup(s) -> void:
	sim = s; nav = s.nav

# ================================================================== starting states
## Puts a new airborne aircraft into a consistent state. Anything the caller already set is kept.
func init_airborne(ac: Aircraft, st: Nav.AcState) -> void:
	ac.on_ground = false; ac.engines_on = true
	st.wind = nav.wind_at(ac.alt())
	if ac.is_arrival and ac.phase == Aircraft.Phase.FINAL:
		var rw := ac.approach_runway if ac.approach_runway != "" else (ac.assigned_runway if ac.assigned_runway != "" else Startup.landing())
		ac.approach_runway = rw; ac.assigned_runway = rw
		if ac.approach_kind == "": ac.approach_kind = "ILS"
		if ac.pos == Vector3.ZERO:
			var f := Airport.final_point(rw, 9.0); ac.pos = Vector3(f.x, Airport.glide_y(9.0 * NM), f.z)
		var d := -Airport.rwy_local(rw, ac.pos).x
		if ac.ias <= 0.0: ac.ias = st.vref + 5.0 if d < 5.0 * NM else minf(170.0, st.vmax_low)
		ac.heading = Airport.RWY[rw].hdg; ac.track = ac.heading
		st.lat = Nav.Lat.LOC; st.loc = true; st.gs = absf(ac.pos.y - Airport.glide_y(d)) < 80.0; ac.established = true; st.never_vectored = false
		st.vs = -ac.ias * KT * TAN_GS if st.gs else 0.0
		ac.flaps = _flap_target(ac, st); ac.gear = 1.0 if d < 6.0 * NM else 0.0
	else:
		if ac.pos == Vector3.ZERO:
			if Airport.FIXES.has(ac.fix):
				ac.pos = Airport.fix_pos(ac.fix); ac.pos.y = Units.y_from_alt(9000.0 if st.jet else 6000.0)
			else: ac.pos = Vector3(0, Units.y_from_alt(4000.0), -20.0 * NM)
		if ac.ias <= 0.0: ac.ias = minf(250.0, st.vmax_low)
		if ac.is_arrival:
			if ac.asg_heading >= 0.0: st.lat = Nav.Lat.HEADING; st.never_vectored = false
			elif ac.direct_fix != "": st.lat = Nav.Lat.DIRECT
			else: start_star(ac, st)
			if ac.heading == 0.0 and ac.track == 0.0:
				var tgt := Airport.fix_pos(st.legs[0]) if not st.legs.is_empty() else Vector3.ZERO
				ac.heading = Units.bearing(ac.pos, tgt)
			ac.gear = 0.0; ac.flaps = 0.0
		else:
			st.sid_fix = ac.fix; ac.gear = 0.0
			st.lat = Nav.Lat.HEADING if ac.asg_heading >= 0.0 else Nav.Lat.DIRECT
			if ac.asg_heading < 0.0 and ac.direct_fix == "": ac.direct_fix = ac.fix
			if ac.asg_alt < 0.0: ac.asg_alt = float(ac.initial_alt)
	ac.lights = {"nav": true, "beacon": true, "strobe": true, "landing": ac.alt() < 10000.0, "taxi": false}
	var tas := Units.tas(ac.ias, ac.alt()) * KT
	var gv := Units.dir(ac.heading) * tas + st.wind
	ac.track = Units.hdg_of(gv); ac.gs = gv.length() / KT
	ac.vs = st.vs / FT * 60.0
	ac.pitch = 2.5; ac.thrust = 0.35

func start_star(ac: Aircraft, st: Nav.AcState) -> void:
	st.lat = Nav.Lat.STAR; st.legs = []
	var a: Dictionary = Airport.ARR_FIXES.get(ac.fix, {})
	if a.is_empty():
		st.lat = Nav.Lat.VISUAL if ac.approach_runway != "" else Nav.Lat.HEADING
		if ac.asg_heading < 0.0: st.hdg_after = Units.bearing(ac.pos, Vector3.ZERO)
		return
	if ac.star == "": ac.star = a.star
	st.legs = [a.via]

# ================================================================== the airborne step
func step(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	var alt_ft := ac.pos.y / FT + 20.0
	var rho := 1.0 + alt_ft * 0.0000175
	var tas := ac.ias * KT * rho
	st.wind_t -= dt
	if st.wind_t <= 0.0: st.wind_t = 0.4; st.wind = nav.wind_at(alt_ft)
	var fwd := Units.dir(ac.heading)
	var gv := fwd * tas + st.wind
	# ---------------------------------------------------------------- lateral
	var bank_cmd := _lateral(ac, st, dt, tas, gv)
	var bmax := minf(25.0, rad_to_deg(atan(tas * 0.05236 / G)))
	if st.loc and ac.pos.y < 120.0: bmax = minf(bmax, 6.0 + ac.pos.y * 0.12)
	bank_cmd = clampf(bank_cmd, -bmax, bmax)
	var want := clampf((bank_cmd - st.bank) * 1.3, -st.roll_rate, st.roll_rate)
	st.bank_rate = move_toward(st.bank_rate, want, st.roll_rate * 1.6 * dt)
	st.bank += st.bank_rate * dt
	ac.heading = fposmod(ac.heading + rad_to_deg(G * tan(deg_to_rad(st.bank)) / maxf(tas, 20.0)) * dt, 360.0)
	# ---------------------------------------------------------------- vertical + speed
	var flare := st.loc and ac.phase == Aircraft.Phase.FINAL and ac.pos.y < _flare_height(st)
	var drag := 0.55 + ac.flaps * 0.5 + ac.gear * 0.45 + ac.spoilers * 0.45
	if not st.jet: drag += 0.25
	var roc := _climb_ms(ac, st, alt_ft)
	var vt := _target_speed(ac, st, alt_ft)
	var err := vt - ac.ias
	var a_v := 0.9 if ac.phase != Aircraft.Phase.CLIMB or ac.pos.y > 200.0 else 1.8
	var vs_des := 0.0
	if st.gs and st.loc:
		vs_des = _glide_vs(ac, st, gv)
		a_v = 1.4
		if flare: a_v = 2.6
	else:
		vs_des = _alt_vs(ac, st, alt_ft, roc, err, drag, tas)
		if ac.tags.has("glide"): vs_des = -8.5 if st.jet else -4.5; a_v = 0.5      # no engine: sim/stories.gd _fuel_air
	st.vs = move_toward(st.vs, vs_des, a_v * dt)
	var grav := G * st.vs / maxf(tas, 25.0)
	var a_dn := -drag - grav
	var a_up := maxf(0.05, G * roc / maxf(tas, 25.0) - grav)
	var a_cmd := clampf(err * KT * 0.22, a_dn, minf(a_up, 1.6))
	if flare: a_cmd = maxf(a_dn, -0.9)
	st.acc_now = move_toward(st.acc_now, a_cmd, 0.7 * dt)
	ac.ias = maxf(ac.ias + st.acc_now / KT / rho * dt, 40.0)
	# engine power needed for this flight path (visual and sound)
	var need := (drag + st.acc_now + grav) / (drag + maxf(0.2, G * roc / maxf(tas, 25.0)))
	var th := clampf(0.07 + 0.93 * need, 0.07, 1.0)
	if flare: th = 0.07
	elif st.gs and st.jet: th = clampf(th, 0.28, 0.7) # approach idle and thrust carried by flaps and gear drag
	if ac.tags.has("glide"): th = 0.0
	ac.thrust = move_toward(ac.thrust, th, 0.22 * dt)
	# ---------------------------------------------------------------- integrate
	fwd = Units.dir(ac.heading)
	gv = fwd * tas + st.wind
	if st.decrab > 0.0 or (flare and st.loc): # rudder lines the nose up in the flare while the wings hold the drift
		st.decrab = minf(1.0, st.decrab + dt * 0.35)
		var r: Dictionary = Airport.RWY[ac.approach_runway]
		var rd := Units.dir(r.hdg)
		var side := Vector3(-rd.z, 0, rd.x)
		var lat_v := gv.dot(side)
		var y: float = Airport.rwy_local(ac.approach_runway, ac.pos).y
		gv = rd * gv.dot(rd) + side * lerpf(lat_v, clampf(-y * 0.25, -1.2, 1.2), smoothstep(0.0, 0.6, st.decrab))
		ac.heading = fposmod(ac.heading + clampf(Units.turn(ac.heading, r.hdg), -3.0 * dt, 3.0 * dt), 360.0)
	ac.pos += Vector3(gv.x, 0, gv.z) * dt
	ac.pos.y += st.vs * dt
	ac.gs = Vector2(gv.x, gv.z).length() / KT
	if ac.gs > 1.0: ac.track = Units.hdg_of(gv)
	ac.vs = st.vs / FT * 60.0
	ac.fuel_min -= dt / 60.0
	_attitude(ac, st, dt, tas, flare)
	_config(ac, st, dt)
	_progress(ac, st, dt, alt_ft)
	if ac.pos.y <= 0.0: _ground_contact(ac, st, gv)

## What the crew decides on the way: phase changes, the landing decision, missed approach clean-up.
func _progress(ac: Aircraft, st: Nav.AcState, dt: float, alt_ft: float) -> void:
	match ac.phase:
		Aircraft.Phase.ARRIVAL:
			if st.loc: sim.set_phase(ac, Aircraft.Phase.FINAL)
		Aircraft.Phase.FINAL:
			_final_checks(ac, st, dt)
		Aircraft.Phase.GO_AROUND:
			if alt_ft > 1800.0 and not st.said.has("ga_done"):
				st.said["ga_done"] = sim.time
				sim.commands.missed_approach_handoff(ac, st)
			if (alt_ft > 2600.0 and sim.time - st.ga_t > 25.0) or sim.time - st.ga_t > 75.0: sim.set_phase(ac, Aircraft.Phase.ARRIVAL)

func _climb_ms(ac: Aircraft, st: Nav.AcState, alt_ft: float) -> float:
	var f := clampf(1.0 - alt_ft / st.ceiling * 0.75, 0.15, 1.0)
	if ac.emergency == "engine" or ac.tags.get("situation", "") == "engine": f *= 0.45
	return st.climb * f * FT / 60.0

# ------------------------------------------------------------------ vertical
func _alt_vs(ac: Aircraft, st: Nav.AcState, alt_ft: float, roc: float, spd_err: float, drag: float, tas: float) -> float:
	var tgt := _target_alt(ac, st, alt_ft)
	var dh := (tgt - alt_ft) * FT
	var cap := minf(sqrt(2.0 * 0.4 * absf(dh)), absf(dh) * 0.28 + 0.02)
	if dh >= 0.0:
		var lim := roc
		if ac.phase == Aircraft.Phase.CLIMB or ac.phase == Aircraft.Phase.GO_AROUND:
			if spd_err > 6.0 and ac.pos.y > 120.0: lim *= 0.5 # accelerate and clean up in a shallower climb
		elif not st.light: lim = minf(lim, 11.0)
		return minf(cap, lim)
	# descent at idle: what the drag allows without gaining speed
	var idle := (drag + 0.02) * tas / G
	var lim_d := clampf(idle * 1.35, 2.5, 10.5)
	if st.light: lim_d = minf(lim_d, 3.6)
	if spd_err < -6.0: lim_d = clampf(idle * 0.55, 2.0, 7.0) # slowing down and going down do not mix
	if st.gs == false and st.loc and st.over_gs_t > 0.0: lim_d = clampf(idle * 1.5, 5.0, 8.6)
	return -minf(cap, lim_d)

func _target_alt(ac: Aircraft, st: Nav.AcState, alt_ft: float) -> float:
	if st.lat == Nav.Lat.VISUAL and not st.gs and ac.approach_runway != "":
		var togo := _visual_distance(ac, st)
		var prof := Units.alt_ft(Airport.glide_y(maxf(0.0, togo)))
		return minf(minf(ac.asg_alt, alt_ft + 20.0) if ac.asg_alt > 0.0 else alt_ft, maxf(prof - 60.0, 900.0 if st.light else 1400.0))
	if st.loc and st.over_gs_t > 0.0: return 300.0
	if ac.asg_alt > 0.0: return ac.asg_alt
	if ac.is_arrival:
		if st.lat == Nav.Lat.STAR and not st.legs.is_empty():
			return maxf(6000.0, 6000.0 + maxf(0.0, Units.dist_nm(ac.pos, Airport.fix_pos(st.legs[0])) - 2.0) * 300.0)
		return minf(6000.0, maxf(alt_ft, 3000.0)) if alt_ft > 6000.0 else snappedf(alt_ft, 1000.0)
	return float(ac.initial_alt)

func _flare_height(st: Nav.AcState) -> float:
	return 4.0 if st.light else (10.5 if st.heavy else 8.5)

func _glide_vs(ac: Aircraft, st: Nav.AcState, gv: Vector3) -> float:
	var l: Vector2 = Airport.rwy_local(ac.approach_runway, ac.pos)
	var y := ac.pos.y
	var hf := _flare_height(st)
	var sink := (0.55 if st.light else 0.8)
	var spd := Vector2(gv.x, gv.z).length()
	if y < hf:
		return -(sink + (maxf(spd * TAN_GS, 1.6) - sink) * clampf(y / hf, 0.0, 1.0))
	var aim := lerpf(Airport.AIM_DIST, st.td_x - (60.0 if st.light else 150.0), smoothstep(90.0, 25.0, y))
	var ygs := maxf(0.0, (aim - l.x) * TAN_GS)
	return clampf(-spd * TAN_GS + (ygs - y) * 0.16, -7.6, 0.6)

# ------------------------------------------------------------------ speed
func _target_speed(ac: Aircraft, st: Nav.AcState, alt_ft: float) -> float:
	var P := Aircraft.Phase
	var vmax := st.vmax_low if alt_ft < (12000.0 if ac.is_arrival else 10000.0) else (290.0 if st.jet else st.vmax_low)
	var asg := ac.asg_speed
	match ac.phase:
		P.CLIMB, P.GO_AROUND:
			if alt_ft < 1500.0: return st.v2 + (15.0 if st.jet else 8.0)
			if ac.phase == P.GO_AROUND: return minf(200.0, maxf(st.climb_ias, st.v2 + 10.0))
			var v := st.climb_ias
			if absf(ac.asg_alt - alt_ft) < 400.0: v = maxf(v, minf(vmax, 250.0)) if st.vmax_low > 200.0 else vmax
			if alt_ft > 10000.0 and st.jet: v = 290.0
			return clampf(asg, st.v2 + 10.0, vmax) if asg > 0.0 else v
	var app := st.vref + 5.0 + clampf((sim.wx.gust_kt - sim.wx.wind_kt) * 0.4, 0.0, 6.0)
	if st.light: app = st.vref + 3.0
	var own := vmax
	var r := Vector2(ac.pos.x, ac.pos.z).length() / NM
	if r < 20.0: own = minf(vmax, 220.0)
	if ac.approach_runway != "":
		var d := -Airport.rwy_local(ac.approach_runway, ac.pos).x / NM
		if st.lat == Nav.Lat.VISUAL and not st.loc: own = minf(own, st.vref + 30.0 if st.light and _visual_distance(ac, st) < 7.0 * NM else maxf(st.vref + 40.0, 170.0))
		elif st.loc:
			if d < 5.2: return 85.0 if d > 1.0 and ac.tags.has("circuit") else app
			own = minf(own, maxf(180.0, st.vref + 25.0))
			if d < 7.0: own = minf(own, maxf(160.0, st.vref + 18.0))
		elif d < 16.0: own = minf(own, 200.0)
	elif st.lat == Nav.Lat.HEADING and r < 14.0: own = minf(own, 210.0)
	return clampf(asg, st.vref + 8.0, vmax) if asg > 0.0 else own

# ------------------------------------------------------------------ lateral
func _bank_for(ac: Aircraft, st: Nav.AcState, target_hdg: float, tas: float) -> float:
	var e := Units.turn(ac.heading, target_hdg)
	if st.turn_dir != "":
		if absf(e) < 12.0: st.turn_dir = ""
		elif st.turn_dir == "L" and e > 0.0: e -= 360.0
		elif st.turn_dir == "R" and e < 0.0: e += 360.0
	var sq := rad_to_deg(sqrt(2.0 * deg_to_rad(st.roll_rate) * tas * deg_to_rad(absf(e)) / G)) * 0.72
	return signf(e) * minf(sq, absf(e) * 1.5)

func _lateral(ac: Aircraft, st: Nav.AcState, dt: float, tas: float, gv: Vector3) -> float:
	# an approach clearance arms the localizer whatever else the aircraft is doing
	if ac.approach_runway != "" and not st.loc and ac.phase != Aircraft.Phase.GO_AROUND:
		if st.lat == Nav.Lat.VISUAL: _visual_capture(ac, st, gv)
		else: _localizer(ac, st, gv)
	if st.loc:
		var l: Vector2 = Airport.rwy_local(ac.approach_runway, ac.pos)
		if not st.gs and absf(l.y) < 400.0: _glideslope(ac, st, -l.x, dt)
		if not st.loc: return 0.0 # gave up just now
		return _track_line(ac, l.y, Airport.RWY[ac.approach_runway].hdg, tas, gv)
	match st.lat:
		Nav.Lat.HEADING, Nav.Lat.GO_AROUND:
			if ac.asg_heading >= 0.0:
				if st.lat == Nav.Lat.GO_AROUND and ac.pos.y < 120.0: return _bank_for(ac, st, nav.steer_for(ac.asg_heading, tas, st.wind), tas)
				return _bank_for(ac, st, ac.asg_heading, tas)
			if st.hdg_after >= 0.0: return _bank_for(ac, st, st.hdg_after, tas)
		Nav.Lat.SID:
			var r: Dictionary = Airport.RWY[st.dep_rwy] if Airport.RWY.has(st.dep_rwy) else Airport.RWY["27L"]
			var l: Vector2 = Airport.rwy_local(r.id, ac.pos)
			if ac.pos.y / FT > (400.0 if ac.asg_heading >= 0.0 else 1480.0) and (ac.asg_heading >= 0.0 or l.x > r.len + 2.2 * NM or st.light):
				if ac.asg_heading >= 0.0: st.lat = Nav.Lat.HEADING
				else: st.lat = Nav.Lat.DIRECT; ac.direct_fix = st.sid_fix if st.sid_fix != "" else ac.fix
			return _track_line(ac, l.y * 0.5, r.hdg, tas, gv) if ac.pos.y > 60.0 else 0.0
		Nav.Lat.STAR:
			if st.legs.is_empty():
				st.lat = Nav.Lat.HEADING; return _bank_for(ac, st, st.hdg_after if st.hdg_after >= 0.0 else ac.heading, tas)
			var f := Airport.fix_pos(st.legs[0])
			if _passed(ac, f, tas):
				st.legs.pop_front()
				if st.legs.is_empty():
					var arr: Array = sim.rwy_config.arr
					st.hdg_after = fposmod(Airport.RWY[arr[0] if not arr.is_empty() else "27R"].hdg + 180.0, 360.0)
					st.lat = Nav.Lat.HEADING; st.nag_t = 25.0
			return _bank_for(ac, st, nav.steer_for(Units.bearing(ac.pos, f), tas, st.wind), tas)
		Nav.Lat.DIRECT:
			if not Airport.FIXES.has(ac.direct_fix): st.lat = Nav.Lat.HEADING; st.hdg_after = ac.heading; return 0.0
			var f := Airport.fix_pos(ac.direct_fix)
			if _passed(ac, f, tas):
				if st.said.has("resume"): st.legs = [st.said.resume]; st.said.erase("resume"); ac.direct_fix = ""; st.lat = Nav.Lat.STAR; st.never_vectored = true; return 0.0      # told to resume the arrival
				st.hdg_after = ac.heading; ac.direct_fix = ""; st.lat = Nav.Lat.HEADING
				if ac.is_arrival: st.nag_t = 20.0; st.never_vectored = true
				return 0.0
			return _bank_for(ac, st, nav.steer_for(Units.bearing(ac.pos, f), tas, st.wind), tas)
		Nav.Lat.VISUAL:
			return _visual(ac, st, tas)
	return _bank_for(ac, st, ac.heading, tas)

func _passed(ac: Aircraft, f: Vector3, tas: float) -> bool:
	var d := Units.dist_h(ac.pos, f)
	if d > 6000.0: return false
	return d < tas * 6.0 or (d < 4000.0 and absf(Units.turn(ac.track, Units.bearing(ac.pos, f))) > 90.0)

## Follows a straight line (L1 guidance on the ground track, so the wind correction appears by itself). y = metres right of the line.
func _track_line(ac: Aircraft, y: float, hdg: float, tas: float, gv: Vector3) -> float:
	var spd := maxf(Vector2(gv.x, gv.z).length(), 25.0)
	var l1 := maxf(spd * 11.0, 420.0)
	var look := rad_to_deg(asin(clampf(-y / l1, -0.6, 0.6)))
	var eta := clampf(Units.turn(Units.hdg_of(gv), hdg + look), -80.0, 80.0)
	return rad_to_deg(atan(2.0 * spd * spd / l1 * sin(deg_to_rad(eta)) / G))

func _localizer(ac: Aircraft, st: Nav.AcState, gv: Vector3) -> void:
	var rw := ac.approach_runway
	var hdg: float = Airport.RWY[rw].hdg
	var l: Vector2 = Airport.rwy_local(rw, ac.pos)
	var d := -l.x
	if d < 2500.0 or d > 34.0 * NM or absf(l.y) > 6000.0: return
	var ang := Units.turn(Units.hdg_of(gv), hdg)
	var spd := Vector2(gv.x, gv.z).length()
	var lead := Nav.turn_radius(spd, 22.0) * (1.0 - cos(deg_to_rad(minf(absf(ang), 90.0)))) + spd * absf(sin(deg_to_rad(ang))) * 3.0
	var closing := l.y * sin(deg_to_rad(-ang)) < 0.0
	if absf(ang) < 6.0 and absf(l.y) < 260.0: _capture(ac, st); return
	if not closing or absf(l.y) > lead: return
	var cut := minf(absf(ang), absf(Units.turn(ac.heading, hdg)))      # the heading they were told counts: a side wind is not their controller's fault
	if cut <= 36.5 and absf(ang) < 52.0 and ac.ias < 232.0: _capture(ac, st); return
	if absf(l.y) < 120.0: # crossed it without being able to turn on
		var why := "the intercept angle was %d degrees" % roundi(maxf(cut, 37.0) if cut > 36.5 else absf(ang)) if cut > 36.5 or absf(ang) >= 52.0 else "we were too fast"
		ac.approach_runway = ""; ac.approach_kind = ""
		if ac.asg_heading < 0.0: st.hdg_after = ac.heading
		sim.commands.flew_through(ac, st, rw, why)

func _capture(ac: Aircraft, st: Nav.AcState) -> void:
	st.loc = true; st.lat = Nav.Lat.LOC; ac.established = true; st.turn_dir = ""; st.over_gs_t = 0.0; st.never_vectored = false
	sim.commands.clear_request(ac, [&"VECTOR"])
	st.decrab = 0.0

func _glideslope(ac: Aircraft, st: Nav.AcState, d: float, dt: float) -> void:
	var ygs := Airport.glide_y(d)
	var above := ac.pos.y - ygs
	if above > -14.0 and above < 45.0: st.gs = true; st.over_gs_t = 0.0; return
	if above >= 45.0:
		st.over_gs_t += dt
		if d < 3.2 * NM and above > 90.0: go_around(ac, st, "too high to land from here")
	else: st.over_gs_t = 0.0

# ------------------------------------------------------------------ visual pattern flown by the crew
func _visual_join(ac: Aircraft) -> float:
	return 2.2 if ac.tags.has("circuit") else (3.0 if ac.perf().wake == "L" else 5.5)

func _visual_distance(ac: Aircraft, st: Nav.AcState) -> float:
	var l: Vector2 = Airport.rwy_local(ac.approach_runway, ac.pos)
	var j := _visual_join(ac) * NM
	if st.loc or -l.x > j: return maxf(-l.x, 0.0) + absf(l.y) * 0.35
	return j + (j + l.x) + absf(l.y)

func _visual(ac: Aircraft, st: Nav.AcState, tas: float) -> float:
	var rw := ac.approach_runway
	if rw == "": st.lat = Nav.Lat.HEADING; st.hdg_after = ac.heading; return 0.0
	var hdg: float = Airport.RWY[rw].hdg
	var l: Vector2 = Airport.rwy_local(rw, ac.pos)
	var j := _visual_join(ac) * NM
	var d := -l.x; var side := 1.0 if l.y >= 0.0 else -1.0
	var tgt := 0.0; var ay := absf(l.y)
	if d > j: st.visual_ph = 2
	elif d < (0.8 if ac.tags.has("circuit") else 1.3) * NM: st.visual_ph = 0
	if st.visual_ph == 2:
		if ay > (700.0 if ac.tags.has("circuit") else 2200.0) and d < j + ay * 0.7: tgt = hdg - side * 90.0 # base
		else: # aim at a point on the centreline that gives a comfortable intercept
			var aim := maxf(minf(j, d - ay * 1.6), 1500.0)
			tgt = Units.bearing(ac.pos, Airport.final_point(rw, aim / NM))
	else: # downwind, about 2.5 nm (1.3 for light aircraft) to the side
		var off := (1.3 if st.light else 2.6) * NM
		tgt = hdg + 180.0 + side * clampf((ay - off) / NM * 25.0, -45.0, 60.0)
	return _bank_for(ac, st, nav.steer_for(tgt, tas, st.wind), tas)

func _visual_capture(ac: Aircraft, st: Nav.AcState, gv: Vector3) -> void:
	var hdg: float = Airport.RWY[ac.approach_runway].hdg
	var l: Vector2 = Airport.rwy_local(ac.approach_runway, ac.pos)
	if l.x > -1800.0 or -l.x > 26.0 * NM: return
	var ang := Units.turn(Units.hdg_of(gv), hdg)
	if absf(ang) > 50.0: return
	var spd := Vector2(gv.x, gv.z).length()
	var lead := Nav.turn_radius(spd, 22.0) * (1.0 - cos(deg_to_rad(absf(ang)))) + spd * absf(sin(deg_to_rad(ang))) * 3.0
	if absf(l.y) < maxf(lead, 130.0): _capture(ac, st)

# ------------------------------------------------------------------ the end of the approach
func _final_checks(ac: Aircraft, st: Nav.AcState, _dt: float) -> void:
	if ac.pos.y > 700.0: return
	var l: Vector2 = Airport.rwy_local(ac.approach_runway, ac.pos)
	var d := -l.x / NM
	var y := ac.pos.y
	if y < 320.0 and not st.checked_wind:
		st.checked_wind = true
		var c: Vector2 = sim.wx.components(Airport.RWY[ac.approach_runway].hdg)
		var gust := maxf(0.0, sim.wx.gust_kt - sim.wx.wind_kt)
		var xw := absf(c.y) * (1.0 + gust / maxf(sim.wx.wind_kt, 1.0) * 0.6)
		var lim := 17.0 if ac.type == "C172" else (25.0 if st.light else (30.0 if not st.jet else 35.0))
		if ac.emergency == "":
			if -c.x > 12.5: go_around(ac, st, "the tailwind is over our limit"); return
			if xw > lim: go_around(ac, st, "the crosswind is over our limit"); return
	if y < 150.0 and y > 60.0 and ac.emergency == "":
		if absf(l.y) > 70.0 or ac.ias > st.vref + 32.0: go_around(ac, st, "we were not stable"); return
	if d < 0.62 and y > 12.0:
		if not ac.cleared_land and ac.emergency != "radio": go_around(ac, st, "no landing clearance"); return
		if d < 0.42 and not ac.emergency in ["engine", "fuel"]:     # those have to land whatever happens
			var occ: Aircraft = sim.separation.landing_blocked_by(ac)
			if occ != null: go_around(ac, st, "traffic on the runway"); return

func go_around(ac: Aircraft, st: Nav.AcState, why: String) -> void:
	if ac.on_ground: return
	var rw := ac.approach_runway if ac.approach_runway != "" else (ac.assigned_runway if ac.assigned_runway != "" else "27R")
	st.ga_reason = why; st.loc = false; st.gs = false; st.lat = Nav.Lat.GO_AROUND; st.over_gs_t = 0.0; st.decrab = 0.0; st.checked_wind = false
	st.dep_rwy = rw; st.said.erase("ga_done"); st.said.erase("landing")
	ac.established = false; ac.cleared_land = false; ac.approach_runway = ""; ac.approach_kind = ""; ac.direct_fix = ""
	ac.asg_heading = Airport.RWY[rw].hdg; ac.asg_alt = maxf(3000.0, ceilf(ac.alt() / 1000.0) * 1000.0); ac.asg_speed = -1.0; ac.asg_turn = ""
	st.turn_dir = ""; st.ga_t = sim.time
	sim.set_phase(ac, Aircraft.Phase.GO_AROUND)
	sim.commands.went_around(ac, st, rw, why)

func _ground_contact(ac: Aircraft, st: Nav.AcState, gv: Vector3) -> void:
	ac.pos.y = 0.0
	var pair := Airport.pair_of(ac.pos, 3.0)
	if ac.phase == Aircraft.Phase.FINAL and pair != "" and st.vs > -5.5:
		ac.tags.touchdown_fpm = st.vs / FT * 60.0; ac.tags.touchdown_time = sim.time; ac.tags.touchdown_x = Airport.rwy_local(ac.approach_runway, ac.pos).x
		ac.on_ground = true; st.vs = 0.0; ac.vs = 0.0; st.bank = 0.0; st.bank_rate = 0.0
		st.v = Vector2(gv.x, gv.z).length()
		sim.landed += 1
		sim.commands.landed(ac, st)
		sim.set_phase(ac, Aircraft.Phase.LANDING_ROLL)
		sim.ground.begin_rollout(ac, st)
	elif st.vs < -1.0:
		sim.crash(ac, null)
	else: st.vs = maxf(st.vs, 0.0)

# ------------------------------------------------------------------ looks
func _attitude(ac: Aircraft, st: Nav.AcState, dt: float, tas: float, flare: bool) -> void:
	var gamma := rad_to_deg(atan(st.vs / maxf(tas, 25.0)))
	var q := st.vref / maxf(ac.ias, 50.0)
	var aoa := 1.2 + 4.6 * q * q
	if not st.jet: aoa -= 1.6
	var p := clampf(gamma + aoa, -7.0, 17.0)
	if flare: p = maxf(p, 4.2 if not st.light else 3.4)
	var rough := 0.0
	var wx: WeatherState = sim.wx
	if ac.pos.y < 900.0:
		rough = clampf((wx.wind_kt - 6.0) * 0.045 + maxf(0.0, wx.gust_kt - wx.wind_kt) * 0.10, 0.0, 2.2) * (1.0 - ac.pos.y / 900.0) * (1.5 if st.light else (0.55 if st.heavy else 1.0))
	if wx.thunder: rough += 0.5
	st.wob += dt
	var t := st.wob + st.seed_f * 50.0
	var wp := (sin(t * 1.31) * 0.6 + sin(t * 2.23 + 1.0) * 0.35) * rough * 0.55
	var wb := (sin(t * 0.93 + 2.0) * 0.7 + sin(t * 1.87) * 0.5 + sin(t * 3.1) * 0.2) * rough * 1.25
	st.pitch_t = move_toward(st.pitch_t, p, (3.0 if ac.phase in [Aircraft.Phase.CLIMB, Aircraft.Phase.GO_AROUND] else 1.6) * dt)
	ac.pitch = st.pitch_t + wp
	ac.bank = st.bank + (wb if ac.pos.y > 4.0 else wb * ac.pos.y / 4.0)
	ac.steer = 0.0

func _flap_target(ac: Aircraft, st: Nav.AcState) -> float:
	var over := ac.ias - st.vref
	if over > 72.0: return 0.0
	if over > 50.0: return 0.2
	if over > 32.0: return 0.45
	if over > 16.0 or ac.gear < 0.5: return 0.7
	return 1.0

func _config(ac: Aircraft, st: Nav.AcState, dt: float) -> void:
	var f := 0.0; var g := 0.0; var sp := 0.0
	match ac.phase:
		Aircraft.Phase.CLIMB, Aircraft.Phase.GO_AROUND:
			f = 0.35 if ac.ias < st.v2 + 22.0 else (0.15 if ac.ias < st.v2 + 42.0 else 0.0)
			g = 0.0 if (st.vs > 2.0 and ac.pos.y > 18.0) or ac.pos.y > 120.0 else ac.gear
		_:
			if ac.is_arrival: f = _flap_target(ac, st)
			if st.loc or st.lat == Nav.Lat.VISUAL:
				var d := -Airport.rwy_local(ac.approach_runway, ac.pos).x / NM if ac.approach_runway != "" else 99.0
				if d < 6.2 and (st.loc or st.visual_ph > 0): g = 1.0
				if st.loc and ac.ias > _target_speed(ac, st, ac.alt()) + 14.0 and d > 1.5: sp = 0.45
			elif ac.is_arrival and st.vs < -4.0 and ac.ias > _target_speed(ac, st, ac.alt()) + 15.0: sp = 0.5
	if ac.type == "C172": g = 1.0
	if ac.emergency == "gear" and ac.tags.get("gear_stuck", false): g = ac.gear
	ac.flaps = move_toward(ac.flaps, f, 0.055 * dt)
	ac.gear = move_toward(ac.gear, g, 0.12 * dt)
	ac.spoilers = move_toward(ac.spoilers, sp, 0.35 * dt)
	ac.reverse = 0.0
	ac.lights.landing = ac.pos.y < 3040.0
	ac.lights.strobe = true; ac.lights.taxi = ac.gear > 0.9

# ================================================================== on the runway
## Speed change along the takeoff roll. Returns the acceleration in m/s^2.
func takeoff_accel(ac: Aircraft, st: Nav.AcState) -> float:
	var q := ac.ias / st.vr
	var wet: float = 1.0 - 0.06 * sim.wx.wetness
	return st.acc * st.spool * (1.12 - 0.36 * q * q) * wet

## Leaves the ground: hands the aircraft from the runway path to the airborne model.
func lift_off(ac: Aircraft, st: Nav.AcState) -> void:
	ac.on_ground = false
	st.vs = 0.4; st.acc_now = 0.8; st.bank = 0.0; st.bank_rate = 0.0; st.wind_t = 0.0; st.pitch_t = ac.pitch
	st.lat = Nav.Lat.SID; st.dep_rwy = ac.assigned_runway; st.loc = false; st.gs = false
	if ac.asg_alt < 0.0: ac.asg_alt = float(ac.initial_alt)
	ac.cleared_takeoff = false; ac.luaw = false
	sim.departed += 1
	ac.tags.airborne_time = sim.time
	sim.set_phase(ac, Aircraft.Phase.CLIMB)
	sim.ground.clear_path(ac, st)
