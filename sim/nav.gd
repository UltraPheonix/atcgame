extends RefCounted
## Navigation knowledge shared by the flight simulation: private per-aircraft state, wind aloft, minimum altitudes,
## localizer geometry and the "what would a good controller say next" vectoring advice.

const G := 9.80665
const KT := 0.514444
const FT := 0.3048
const NM := 1852.0
const DOWNWIND_ALT := 4000.0

enum Lat { NONE, HEADING, DIRECT, SID, STAR, LOC, VISUAL, GO_AROUND }

## Everything about one aircraft that only sim/ needs. Reached through Sim.state_of(ac).
class AcState extends RefCounted:
	var ac: Aircraft
	# ---- cached performance
	var nose := 16.0; var tail := 20.0; var gear_l := 12.0; var half_span := 18.0; var guide := 5.0
	var vr := 140.0; var v2 := 147.0; var vref := 136.0; var climb := 2600.0; var climb_ias := 250.0
	var acc := 2.0; var dec := 2.0; var size := 3; var jet := true; var light := false; var heavy := false
	var roll_rate := 5.0; var vmax_low := 250.0; var ceiling := 41000.0
	var seed_f := 0.5            ## stable 0..1 number for small differences between crews
	# ---- airborne
	var lat := 0                 ## Lat mode
	var vs := 0.0                ## m/s
	var bank := 0.0; var bank_rate := 0.0
	var acc_now := 0.0           ## m/s^2 along the flight path
	var wind := Vector3.ZERO; var wind_t := 0.0
	var legs: Array = []         ## remaining fixes on the STAR
	var loc := false             ## localizer (or visual final) captured
	var gs := false              ## glideslope captured
	var hdg_after := -1.0        ## heading flown after the last fix
	var never_vectored := true
	var nag_t := 0.0
	var turn_dir := ""
	var td_x := 330.0            ## planned touchdown point past the threshold
	var ga_reason := ""
	var ga_t := -999.0
	var checked_wind := false
	var visual_ph := 0           ## visual pattern leg: 0 to the join point, 1 downwind, 2 base
	var wob := 0.0               ## turbulence phase
	var over_gs_t := 0.0
	var dep_rwy := ""
	var sid_fix := ""
	var touch := false
	var decrab := 0.0
	var pitch_t := 0.0
	# ---- ground
	var ids: Array = []          ## node ids of the whole path, "" for free points
	var node_s := PackedFloat32Array() ## arc length of each of those nodes on the path
	var path := PackedVector3Array()
	var cum := PackedFloat32Array()
	var vlim := PackedFloat32Array()
	var fillets: Array = []      ## [s0, s1] of each corner arc
	var s := 0.0                 ## guide point (on the centreline, a little ahead of the main gear)
	var idx := 0
	var v := 0.0                 ## guide speed m/s
	var a := 0.0
	var stops: Array = []        ## [{s, kind, pair, node, done}]
	var limit := 0.0             ## arc length where it has to stop next
	var limit_kind := ""
	var at_stop := false
	var hold_cmd := false
	var block_s := INF; var block_v := 0.0; var block_by := 0; var block_why := ""
	var scan_t := 0.0
	var stopped_t := 0.0
	var stuck_t := 0.0; var stuck_called := false
	var goal := ""               ## goal node of the taxi clearance
	var exit := {}               ## planned runway exit
	var exit_pref := ""
	var on_rwy := ""             ## pair id while any part of it is inside the holding positions
	var cross_ok := {}           ## pair -> true once cleared across
	var rejecting := false
	var spool := 0.0
	var roll_t := 0.0
	var tow := {}                ## while a tug pulls it back: {way: the route afterwards, to: callsign to let pass first}
	var pull_to := -1.0          ## arc length a tug is pulling it back to (a way out of nose-to-nose situations)
	var fut := PackedVector3Array(); var fut_s := PackedFloat32Array() ## where it is about to go (every 10 m, up to its next stop)
	var fut_box := Rect2()       ## box around `fut` (x, z)
	var next_k := 0              ## index in ids of the next node
	var chain: Array = []        ## node ids it is committed to when it has no route yet (just pushed back)
	var cleared_rwy := false     ## has announced itself clear of the runway
	# ---- pushback
	var push_pos := PackedVector3Array(); var push_hdg := PackedFloat32Array(); var push_s := 0.0; var push_stage := 0; var push_t := 0.0
	var pending_taxi := {}
	# ---- pilot's to-do list
	var call_t := -1.0           ## Sim.time of the pending check-in on a new frequency
	var ready_t := -1.0
	var said := {}               ## calls already made, kind -> time
	var last_call := -99.0
	var think_t := 0.0

	func setup(a_: Aircraft) -> AcState:
		ac = a_
		var p := ac.perf()
		nose = p.nose; tail = p.len - p.nose; gear_l = p.nose_gear; half_span = p.span * 0.5; guide = maxf(2.2, gear_l * 0.4)
		vr = p.vr; v2 = p.v2; vref = p.vref; climb = p.climb; climb_ias = p.climb_ias; acc = p.acc; dec = p.dec; size = p.size
		jet = String(p.eng).begins_with("jet"); light = p.wake == "L"; heavy = p.wake == "H"
		roll_rate = 4.0 if heavy else (7.0 if light else 5.0)
		if p.eng == "piston": vmax_low = 112.0; ceiling = 13000.0
		elif p.eng == "prop": vmax_low = 235.0; ceiling = 25000.0
		seed_f = fposmod(float(hash(ac.callsign) % 1000) / 1000.0, 1.0)
		td_x = 330.0 + (seed_f - 0.5) * 130.0
		return self

var sim

func setup(s) -> void:
	sim = s

# ------------------------------------------------------------------ air
## Wind at a height: stronger and veered above the surface layer. Moves towards this vector, m/s.
func wind_at(alt_ft: float) -> Vector3:
	var wx: WeatherState = sim.wx
	var k := clampf(alt_ft / 3000.0, 0.0, 1.0)
	var spd := wx.wind_kt * (1.0 + 0.9 * sqrt(k)) + maxf(0.0, alt_ft - 3000.0) * 0.0018
	return Units.dir(wx.wind_dir + 180.0 + 22.0 * k) * spd * KT

## Minimum vectoring altitude: low over the bay and the field, higher inland, highest towards the north-west mountains.
func min_altitude(p: Vector3) -> float:
	var e := p.x / NM; var n := -p.z / NM
	# Each is well above the highest ground below it (tests/fixed_traffic_test.gd, _land): change it together with the land.
	var out := e * e + n * n > 16.6 * 16.6 # behind the land the snowy range closes the horizon (tools/make_world_range.py, least)
	if out and e < -5.0 and e > -12.0 and n > 15.5: return 9500.0 # its highest part, between the routes from WINDR and to SALTY
	if e < -6.0 and e > -12.0 and n > 13.5: return 7500.0 # the slopes before it
	if out and (e < -12.0 and n > 11.0 or e < -17.0 and n > 8.0): return 6000.0
	if e < -8.0 and n > 14.0 or e < -17.0 and n > 5.0 or e < 9.0 and n > 16.0: return 5000.0
	if e > (8.0 if n < 11.0 else 11.0) and n > -4.0: return 1500.0 # the bay
	if absf(n) < (5.0 if e > 2.0 else 3.5) and e > -20.0: return 1500.0 if e > -4.0 else 2000.0 # the field and both finals
	if e * e + n * n < 144.0 or n > -4.0 and e > -8.0: return 2500.0 # hills round the bay
	return 3000.0

## Heading to steer so that the ground track becomes `track` in this wind.
func steer_for(track: float, tas: float, wind: Vector3) -> float:
	var d := Units.dir(track)
	var cross := wind.x * -d.z + wind.z * d.x # towards the right of track
	return track - rad_to_deg(asin(clampf(cross / maxf(tas, 20.0), -0.7, 0.7)))

static func turn_radius(tas: float, bank := 25.0) -> float:
	var b := minf(deg_to_rad(bank), atan(tas * deg_to_rad(3.0) / G))
	return tas * tas / (G * tan(maxf(b, 0.05)))

## Where an aircraft is relative to a final: {d: nm before threshold, y: m right of the centreline, ang: signed turn needed to line up,
## gs_ft: glideslope altitude here, high: ft above it}
func final_geometry(ac: Aircraft, rwy: String) -> Dictionary:
	var l: Vector2 = Airport.rwy_local(rwy, ac.pos)
	var r: Dictionary = Airport.RWY[rwy]
	var gsf := Units.alt_ft(Airport.glide_y(maxf(0.0, -l.x)))
	return {"d": -l.x / NM, "y": l.y, "ang": Units.turn(ac.track, r.hdg), "gs_ft": gsf, "high": ac.alt() - gsf}

## Judges an approach clearance before it is given: {ok, reason, join_nm}. Mistakes stay possible, this only predicts them.
func approach_check(ac: Aircraft, rwy: String, kind := "ILS", hdg := -1.0) -> Dictionary:
	var g := final_geometry(ac, rwy)
	var trk := hdg if hdg >= 0.0 else (ac.asg_heading if ac.asg_heading >= 0.0 else ac.track)
	var ang := Units.turn(trk, Airport.RWY[rwy].hdg)
	if g.d < 1.5 and (kind != "VIS" or absf(g.y) < 1800.0): return {"ok": false, "reason": "Too close to the runway", "join_nm": 0.0}
	if kind == "VIS":
		if not sim.wx.is_vmc(): return {"ok": false, "reason": "Weather is below visual minimums", "join_nm": 0.0}
		if Units.dist_nm(ac.pos, Airport.rwy(rwy).thr) > 25.0: return {"ok": false, "reason": "Field not in sight yet", "join_nm": 0.0}
		return {"ok": true, "reason": "", "join_nm": maxf(g.d, 4.0)}
	if absf(g.y) > 220.0:
		# must be converging: the track has to cross the centreline ahead
		var closing := -signf(g.y) * sin(deg_to_rad(-ang))
		if closing < 0.05: return {"ok": false, "reason": "Heading does not meet the localizer", "join_nm": 0.0}
		var along: float = absf(g.y) / tan(clampf(deg_to_rad(absf(ang)), 0.03, 1.5)) if absf(ang) < 88.0 else 0.0
		var join: float = g.d - along / NM
		if absf(ang) > 35.0: return {"ok": false, "reason": "Intercept angle of %d degrees is too steep" % roundi(absf(ang)), "join_nm": join}
		if join < 3.0: return {"ok": false, "reason": "Would join too close in", "join_nm": join}
		var jgs := Units.alt_ft(Airport.glide_y(join * NM))
		var a: float = ac.asg_alt if ac.asg_alt > 0.0 else ac.alt()
		if a > jgs + 150.0: return {"ok": false, "reason": "Too high, the glideslope is at %d there" % (roundi(jgs / 100.0) * 100), "join_nm": join}
		return {"ok": true, "reason": "", "join_nm": join}
	if absf(ang) > 35.0: return {"ok": false, "reason": "Not lined up with the runway", "join_nm": g.d}
	if g.high > 250.0 + g.d * 40.0: return {"ok": false, "reason": "Too high for the glideslope", "join_nm": g.d}
	return {"ok": true, "reason": "", "join_nm": g.d}

# ------------------------------------------------------------------ vectoring advice
## What a sensible approach controller would do with an arrival right now, for one runway:
## {hdg, alt, kt, approach: bool, turn, leg: "downwind"|"base"|"intercept"|"final"|"inbound"|"wide"}. Pure geometry, no regard for other traffic.
func advise(ac: Aircraft, rwy: String, join_nm := 9.0) -> Dictionary:
	var out := _advise(ac, rwy, join_nm)
	if out.leg != "final": # never below the minimum altitude here or a few miles further on
		var low := min_altitude(ac.pos)
		for d in [3.0, 6.0]: low = maxf(low, min_altitude(ac.pos + Units.dir(out.hdg) * d * NM))
		out.alt = maxf(out.alt, low)
	return out

func _advise(ac: Aircraft, rwy: String, join_nm: float) -> Dictionary:
	var r: Dictionary = Airport.RWY[rwy]
	var l: Vector2 = Airport.rwy_local(rwy, ac.pos)
	var d := -l.x / NM; var y := l.y / NM # y > 0: right of the centreline as seen flying the approach
	var side := 1.0 if y >= 0.0 else -1.0
	var hdg: float = r.hdg
	var out := {"hdg": hdg, "alt": DOWNWIND_ALT, "kt": 210.0, "approach": false, "turn": "", "leg": "inbound"}
	var st: AcState = sim.state_of(ac)
	var slow: float = minf(210.0, st.vmax_low) if st else 210.0
	var close_dw := 4.5
	var tas := Units.tas(maxf(ac.ias, 160.0), ac.alt()) * KT
	var rad := turn_radius(tas, 23.0) / NM
	out.kt = slow
	if st and st.loc: out.leg = "final"; out.alt = 2000.0; out.approach = true; return out
	if absf(y) < 0.35 and d > 4.0 and absf(Units.turn(ac.track, hdg)) < 30.0:
		out.leg = "final"; out.approach = true; out.alt = _join_alt(maxf(5.0, d)); out.kt = minf(slow, 180.0); return out
	var toward := -side # turn direction sign that brings it to the centreline: right of centreline needs a left turn
	var intercept := fposmod(hdg + toward * 30.0, 360.0)
	var run := absf(y) / tan(deg_to_rad(30.0))
	var room: float = d - run # where a 30 degree intercept from here would join
	if d > join_nm - 1.0 and room >= join_nm - 2.5 and absf(y) < 5.0 + rad:
		if room < join_nm + 14.0:
			out.leg = "intercept"; out.hdg = intercept; out.approach = true; out.kt = minf(slow, 190.0)
			out.alt = _join_alt(maxf(5.0, room)); return out
	if d > join_nm + 1.0 and absf(y) >= 2.2 + rad:
		# base leg; heading straight at the centreline until 30 degrees of intercept fits
		out.leg = "base"; out.hdg = fposmod(hdg + toward * 90.0, 360.0); out.alt = 3000.0 if absf(y) < 8.0 else DOWNWIND_ALT; out.kt = minf(slow, 190.0)
		if d > join_nm + 12.0: out.hdg = fposmod(hdg + toward * 45.0, 360.0); out.leg = "wide"
		return out
	if d > join_nm + 1.0:
		out.leg = "intercept"; out.hdg = intercept; out.approach = true; out.alt = _join_alt(maxf(5.0, room)); out.kt = minf(slow, 190.0)
		return out
	# not far enough out yet: downwind, held at a sensible lateral distance
	out.leg = "downwind"
	var err := absf(y) - close_dw
	var corr := clampf(err * 14.0, -40.0, 60.0)
	if absf(y) < 1.5 and d < 4.0 and d > -4.0: corr = -45.0
	out.hdg = fposmod(hdg + 180.0 + corr * side, 360.0) # on the right-hand side, a turn to the right of downwind goes towards the runway
	out.alt = DOWNWIND_ALT if absf(y) > 2.5 else 5000.0
	if err > 6.0: out.leg = "inbound"
	return out

func _join_alt(join: float) -> float:
	var gsf := Units.alt_ft(Airport.glide_y(join * NM))
	return clampf(floorf((gsf - 250.0) / 500.0) * 500.0, 1500.0, 4000.0)
