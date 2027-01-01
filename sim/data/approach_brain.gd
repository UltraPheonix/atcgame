class_name ApproachBrain
extends RefCounted
## The approach controller's head: builds the landing sequence, turns each arrival onto base when its slot comes up,
## steps altitudes down only through air that is clear, separates departures, hands everybody over at the right moment.
## think() returns the most useful transmission right now; it never touches an aircraft itself.
## Distances are nautical miles in the runway frame of ApproachGeometry ("dn": d before the threshold, n north).

const P := Aircraft.Phase
const G := preload("res://sim/data/approach_geometry.gd")
const LAT_SID := 3               ## nav.gd Lat.SID
const STEP_S := 6.0              ## prediction step
const STEPS := 22                ## 132 s ahead
const LAG := 8.0                 ## s from deciding to the aircraft starting to turn
const SAID := 15.0               ## the same as it really is with a readback and a busy frequency: what the landing order is planned with
const EARLY := 18.0               ## s by which a base leg is turned too early on purpose: a little speed can be taken away on the final, but none of the lost time comes back
const AGAIN := 170.0     ## s: somebody who had to go around stands this much further ahead in the line, so that he does not lose his place four times
const LOSE := 35.0       ## s that somebody who flies the final already can still lose by slowing down
const LAT := 3.7                 ## planning separation (3.0 is the rule)
const VERT := 940.0

var ai                           ## AIControllers
var sim
var seq: Array = []              ## ids in landing order
var info := {}                   ## id -> {d, n, togo, t, sta, delay, leg}
var memo := {}                   ## id -> {hdg_t, base, avoid_until, ...} lasting notes per aircraft
var tracks := {}                 ## id -> predicted track
var _airborne: Array = []
var _stamp := -1.0

func setup(ai_) -> void:
	ai = ai_; sim = ai.sim; seq.clear(); info.clear(); memo.clear(); tracks.clear(); _stamp = -1.0

func _note(ac: Aircraft) -> Dictionary:
	if not memo.has(ac.id):
		var based := false
		if ac.is_arrival and ac.asg_heading >= 0.0: # placed or handed to us already closing on the final
			var rw := rwy_for(ac); var dn := G.to_dn(ac.pos, rw)
			based = dn.x > 8.0 and absf(dn.y) < 9.0 and cos(deg_to_rad(Units.turn(ac.asg_heading, 180.0 if dn.y > 0.0 else 0.0))) > 0.4
		memo[ac.id] = {"hdg_t": -99.0, "alt_t": -99.0, "spd_t": -99.0, "avoid_until": -1.0, "base": based, "again": 0.0}
	return memo[ac.id]

func rwy_for(ac: Aircraft) -> String:
	if ac.approach_runway != "": return ac.approach_runway
	var want: String = ac.tags.get("want", "")      # the boss has said which runway a plane in trouble gets (boss/ops/gear.gd)
	if Airport.RWY.has(want) and not ai.closed.has(Airport.RWY[want].pair): return want
	var arr: Array = sim.rwy_config.arr
	if ac.assigned_runway != "" and arr.has(ac.assigned_runway): return ac.assigned_runway
	return arr[0] if not arr.is_empty() else (ac.assigned_runway if Airport.RWY.has(ac.assigned_runway) else "27R")

func _headwind(rwy: String) -> float:
	return sim.wx.components(Airport.RWY[rwy].hdg).x * 1.25

# ------------------------------------------------------------------ picture
func update() -> void:
	if _stamp == sim.time: return
	_stamp = sim.time
	_airborne.clear(); tracks.clear()
	for a in sim.aircraft:
		if a.is_airborne() and a.phase != P.CRASHED and not a.tags.has("circuit"): _airborne.append(a); tracks[a.id] = predict(a)
	_sequence()

## Shortest way in from here, assuming the base turn happens as soon as geometry allows.
func _min_togo(d: float, n: float, ac: Aircraft) -> float:
	var an := absf(n); var bd := _bd(ac)
	if ac.established or (an < 0.4 and d > 0.0 and ac.approach_runway != ""): return maxf(d, 0.0)
	var based: bool = _note(ac).base
	if an < 4.0 and (ac.approach_runway != "" or (based or _joining(ac, n)) and an < 3.2): # onto the localizer from where it is, after the turn that takes
		var t := _turned(d, n, ac, true, Vector2(-0.875, -0.485 * signf(n)))
		var a2 := absf(t[1].y)
		return t[0] + a2 * 2.0 + maxf(t[1].x - a2 * 1.732, 4.0)
	if d < -6.0: return Vector2(d, an).distance_to(Vector2(-5.0, 8.0)) + _downwind_len(-5.0, 8.0, bd)
	if an <= 3.0 and not based: return _direct_len(d, an, maxf(bd, d + 3.0)) # so close to the centreline there is no room for the turn yet
	if d < bd - 4.5 and an >= 4.5 and not based: return _downwind_len(d, an, bd)
	var q := _turned(d, n, ac, based, Vector2(bd, 2.2 * signf(n)) - Vector2(d, n))
	return q[0] + _direct_len(q[1].x, absf(q[1].y), bd)

## It is on a heading that meets the final at a flat angle: it can join from there, whatever it was told before.
func _joining(ac: Aircraft, n: float) -> bool:
	var a := Units.turn(_is_flying(ac), Airport.RWY[rwy_for(ac)].hdg)
	return absf(a) < 60.0 and -signf(n) * G.sign_of(rwy_for(ac)) * a < -8.0

## Miles to the runway on the heading of its base leg, when nobody says anything more until it can join. 0 when it is not on one.
func _way_left(ac: Aircraft, d: float, n: float, rw: String) -> float:
	if ac.approach_runway != "" or not _note(ac).base or absf(n) <= 3.2 or d < 4.0: return 0.0
	var m := _note(ac); var hdg: float = m.hdg if m.has("hdg") and sim.time - m.hdg_t < 30.0 else _is_flying(ac)
	var h := deg_to_rad(hdg); var q := _turned(d, n, ac, true, Vector2(G.sign_of(rw) * sin(h), cos(h)) * 5.0); var c := _on_course(q[1].x, q[1].y, hdg, rw)
	return q[0] + c[1] if not c.is_empty() and c[0] < 32.0 else 0.0

## The turn from its present course to direction `to`: [miles flown until it is complete, where that is]. An aircraft going the other
## way needs two or three miles for it, which is most of the spacing between two landings.
func _turned(d: float, n: float, ac: Aircraft, based: bool, to: Vector2) -> Array:
	var p := Vector2(d, n)
	if d < -6.0 or G.is_slow(ac.type) or to.length() < 0.9: return [0.0, p]
	var rw := rwy_for(ac); var h := deg_to_rad(ac.track if based else _is_flying(ac))
	var u := Vector2(G.sign_of(rw) * sin(h), cos(h))
	var th := u.angle_to(to)
	if absf(th) < 0.35: return [0.0, p]
	var v := Units.tas(ac.ias, ac.alt()) / 3600.0; var ms := v * Units.M_PER_NM; var r := ms * ms / (9.81 * 0.45) / Units.M_PER_NM      # they bank 25 degrees
	var lag := v * (SAID if not based else _unsaid(ac)); var t := absf(th)
	var w := Vector2(-u.y, u.x) * signf(th)
	return [lag + r * t, p + u * (lag + r * sin(t)) + w * r * (1.0 - cos(t))]

## Seconds until the turn it has just been told to make begins: the words and the readback come first.
func _unsaid(ac: Aircraft) -> float:
	var m := _note(ac); var since: float = sim.time - m.hdg_t
	return maxf(SAID - since, 2.0) if since < 30.0 and m.has("hdg") and absf(Units.turn(_is_flying(ac), m.hdg)) > 3.0 else 0.0

## Track length via the point (bd, 2.2) where base becomes the intercept.
func _direct_len(d: float, an: float, bd: float) -> float:
	return Vector2(d, an).distance_to(Vector2(bd, 2.2)) + bd + 0.55

## The same with the whole downwind still to fly.
func _downwind_len(d: float, an: float, bd: float) -> float:
	return Vector2(d, an).distance_to(Vector2(bd - 1.0, 7.0)) + _direct_len(bd - 1.0, 7.0, bd)

func gap_s(lead: Aircraft, follow: Aircraft, rwy: String) -> float:
	var v: float = maxf(G.FINAL_KT.get(follow.type, 140) - _headwind(rwy), 55.0)
	return _miles(lead.wake(), follow.wake(), rwy) / v * 3600.0

## Miles between two landings that are planned: the rule and a little more, and room for a takeoff when the runway is used for both.
func _miles(lead: String, follow: String, rwy: String) -> float:
	var nm := maxf(G.wake_nm(lead, follow) + 0.8, ai.final_spacing())
	if sim.rwy_config.dep.any(func(r): return Airport.RWY[r].pair == Airport.RWY[rwy].pair): nm = maxf(nm, 7.0)
	return nm

## Between a landing on one runway and the next one on the other: they only have to stay clear of each other on the way there.
func gap_beside(follow: Aircraft, rwy: String) -> float:
	return maxf(3.6 + Life.room() + Outage.spacing(), 3.6) / maxf(G.FINAL_KT.get(follow.type, 140) - _headwind(rwy), 55.0) * 3600.0

func _sequence() -> void:
	var live := {}
	for a in _airborne:
		if not a.is_arrival: continue
		if a.phase == P.GO_AROUND: _note(a).again = AGAIN; _note(a).base = false      # it flies out again: without this nobody turned it back for minutes
		if a.phase == P.GO_AROUND and a.alt() < 1500.0: continue
		var rw := rwy_for(a); var dn := G.to_dn(a.pos, rw)
		var cap: float = a.asg_speed if a.asg_speed > 0.0 else 260.0
		var least := _min_togo(dn.x, dn.y, a); var togo := maxf(least, _way_left(a, dn.x, dn.y, rw)); var hw := _headwind(rw)
		if togo < 25.0 and not G.is_slow(a.type): cap = minf(cap, 180.0)      # nobody flies the base leg faster
		live[a.id] = {"ac": a, "rwy": rw, "d": dn.x, "n": dn.y, "togo": togo, "cap": cap, "t": G.plan_time(a.type, togo, hw, cap), "soon": G.plan_time(a.type, least, hw, cap), "slot": -INF}
	seq = seq.filter(func(id): return live.has(id))
	for id in live:
		if seq.has(id): continue
		var k := 0
		while k < seq.size() and _key(live[seq[k]], live[id]) < _key(live[id], live[seq[k]]): k += 1
		seq.insert(k, id)
	# overtaking is allowed only while nobody involved has committed to a base turn
	for i in range(seq.size() - 1, 0, -1):
		var a: Dictionary = live[seq[i - 1]]; var b: Dictionary = live[seq[i]]
		if _committed(a) and not _committed(b) and not (urgent(b.ac) and b.t + 25.0 < a.t): continue
		var margin := 45.0
		if _committed(b): margin = 10.0 if _committed(a) else 12.0
		if a.ac.established and b.ac.established: margin = 0.0
		var lined := int(b.ac.approach_runway != "") - int(a.ac.approach_runway != "")
		if lined > 0 and a.rwy == b.rwy and not urgent(a.ac): margin = -maxf(gap_s(a.ac, b.ac, b.rwy) - LOSE, 0.0)      # b flies the final already and cannot make room for a: a goes behind it
		elif lined < 0 and a.rwy == b.rwy and not urgent(b.ac): margin = maxf(margin, gap_s(b.ac, a.ac, a.rwy) - LOSE + 10.0)
		if _key(b, a) + margin < _key(a, b):
			var id = seq[i]; seq[i] = seq[i - 1]; seq[i - 1] = id
	info = live; _line()
	for id in memo.keys():
		if not tracks.has(id): memo.erase(id)

## When each of them lands: one behind the other, in the order of `seq`.
func _line() -> void:
	var prev := {}; var last_on := {}
	for id in seq:
		var x: Dictionary = info[id]
		x.slot = -INF; x.erase("lead")
		if not prev.is_empty(): x.slot = prev.sta + (gap_s(prev.ac, x.ac, x.rwy) if prev.rwy == x.rwy else gap_beside(x.ac, x.rwy)); x.lead = prev.ac
		if last_on.has(x.rwy): x.slot = maxf(x.slot, last_on[x.rwy].sta + gap_s(last_on[x.rwy].ac, x.ac, x.rwy))
		var least := _not_before(x, maxf(x.t, x.slot)); x.held = least > -INF; x.slot = maxf(x.slot, least)
		x.sta = maxf(x.t, x.slot)
		last_on[x.rwy] = x
		x.delay = x.sta - x.t
		prev = x

## Seconds from now before which it may not land for another reason than the plane ahead, when it would land after `sta` (field/link_brain.gd).
func _not_before(_x: Dictionary, _sta: float) -> float: return -INF

## Seconds that one more arrival, which would need `t` seconds to the runway, has to lose behind the others, or that it makes somebody behind it lose.
## traffic.gd lets the next one in as soon as this is little enough: a hole in the line is filled although somebody else is late already.
func delay_with(t: float, type: String, rwy: String) -> float:
	if sim.time - _stamp > 4.0: update()
	var v: float = maxf(G.FINAL_KT.get(type, 140) - _headwind(rwy), 55.0); var wake := str(AircraftTypes.get_type(type).wake); var free := -INF; var lead := ""; var out := 0.0; var put := false
	for id in seq + [-1]:
		var x: Dictionary = info[id] if id >= 0 else {}
		if not x.is_empty() and x.rwy != rwy and sim.rwy_config.arr.size() > 1: continue
		if not put and (x.is_empty() or not _committed(x) and x.t > t):
			put = true; var at := maxf(t, free + (_miles(lead, wake, rwy) / v * 3600.0 if lead != "" else 0.0)); out = at - t; free = at; lead = wake
		if x.is_empty(): break
		var sta: float = maxf(x.t, free + (_miles(lead, x.ac.wake(), rwy) / maxf(G.FINAL_KT.get(x.ac.type, 140) - _headwind(rwy), 55.0) * 3600.0 if lead != "" else 0.0))
		if put and sta > x.sta + 1.0: out = maxf(out, sta - x.t)
		free = sta; lead = x.ac.wake()
	return out

## Seconds the last arrivals in line will have to lose.
func backlog() -> float:
	if sim.time - _stamp > 4.0: update()
	var b := 0.0
	for id in seq: b = maxf(b, info[id].delay)
	return b

func _committed(x: Dictionary) -> bool:
	return x.ac.approach_runway != "" or x.ac.established or _note(x.ac).base

## When it wants to land, compared with somebody else. A plane that has gone around comes first only among those who can still make room for it:
## one that is lined up on the final already stays where it is, and the other one goes behind it instead of being sent out again and again.
func _key(x: Dictionary, other := {}) -> float:
	var again: float = 0.0 if _committed(x) or not other.is_empty() and _committed(other) else float(_note(x.ac).again)
	return x.t - (420.0 if urgent(x.ac) and not _committed(x) else 0.0) - again

static func urgent(a: Aircraft) -> bool:
	return a.emergency in ["engine", "medical", "fuel", "bird", "hydraulic", "gear"] or a.tags.has("min_fuel")      # field/link_ramp.gd: no fuel for a delay

## Where the base leg is flown: closer in for somebody in trouble, and for somebody who has been here before.
func _bd(a: Aircraft) -> float:
	return 10.5 if urgent(a) else (11.5 if float(_note(a).again) > 0.0 else G.BASE_D)

# ------------------------------------------------------------------ prediction
## Where an aircraft will be over the next two minutes. hdg / alt override what it is flying now (after the usual lag).
func predict(a: Aircraft, hdg := -1.0, alt := -1.0, fix := "") -> Dictionary:
	var pts := PackedVector2Array(); var lo := PackedFloat32Array(); var hi := PackedFloat32Array()
	var x := a.pos.x / Units.M_PER_NM; var y := -a.pos.z / Units.M_PER_NM
	var h := a.heading; var al := a.alt(); var tgt_alt := a.asg_alt if a.asg_alt > 0.0 else (6000.0 if a.is_arrival else float(a.initial_alt))
	var st = sim.state_of(a) if sim.has_method("state_of") else null
	var v := maxf(a.ias, 60.0)
	if not a.is_arrival or a.phase == P.GO_AROUND: v = maxf(v, 170.0 if v > 120.0 else v)
	var tas := Units.tas(v, al); var rate := rad_to_deg(9.81 * 0.42 / (tas * Units.MS_PER_KT))
	var w: Vector3 = st.wind if st != null else Vector3.ZERO
	var wx := w.x / Units.MS_PER_KT; var wy := -w.z / Units.MS_PER_KT
	var on_final := a.established and a.approach_runway != ""
	var rw := a.approach_runway
	var fh := a.asg_heading
	var goal := Vector2.INF; var after := -1.0
	var sid_rw := ""      # still flying the first part of its SID along the runway
	if st != null and not a.is_arrival and st.lat == LAT_SID and Airport.RWY.has(st.dep_rwy): sid_rw = st.dep_rwy
	if on_final and hdg < 0.0: fh = Airport.RWY[rw].hdg
	elif a.phase == P.TAKEOFF_ROLL: fh = a.heading
	elif fh < 0.0:
		if a.direct_fix != "" and Airport.FIXES.has(a.direct_fix): goal = Airport.FIXES[a.direct_fix]
		elif st != null and not st.legs.is_empty() and Airport.FIXES.has(st.legs[0]):
			goal = Airport.FIXES[st.legs[0]]; after = fposmod(Airport.RWY[rwy_for(a)].hdg + 180.0, 360.0)
		elif st != null and st.hdg_after >= 0.0: fh = st.hdg_after
		elif not a.is_arrival and Airport.FIXES.has(a.fix): goal = Airport.FIXES[a.fix]
	var fast := 2700.0; var slow := 900.0
	for i in STEPS:
		var t := i * STEP_S
		pts.append(Vector2(x, y))
		var target := tgt_alt
		if on_final and hdg < 0.0:
			# on the glidepath
			var g := G.to_dn(Vector3(x * Units.M_PER_NM, 0, -y * Units.M_PER_NM), rw).x
			var gy := Units.alt_ft(Airport.glide_y(maxf(g, 0.0) * Units.M_PER_NM))
			lo.append(minf(al, gy) - 60.0); hi.append(minf(al, gy + 100.0))
		else:
			if alt > 0.0:
				# until the new altitude is acknowledged the old one applies
				var c0 := clampf(tgt_alt, al - fast * t / 60.0, al + fast * t / 60.0)
				var c1 := clampf(alt, al - fast * t / 60.0, al + fast * t / 60.0)
				var c2 := clampf(alt, al - slow * maxf(t - 12.0, 0.0) / 60.0, al + slow * maxf(t - 12.0, 0.0) / 60.0)
				lo.append(minf(c1, c2) if t > 15.0 else minf(minf(c0, c1), c2)); hi.append(maxf(c1, c2) if t > 15.0 else maxf(maxf(c0, c1), c2))
			else:
				var a1 := clampf(target, al - fast * t / 60.0, al + fast * t / 60.0)
				var a2 := clampf(target, al - slow * t / 60.0, al + slow * t / 60.0)
				lo.append(minf(a1, a2)); hi.append(maxf(a1, a2))
		var want := h
		if sid_rw != "":
			var far: float = -G.to_dn(Vector3(x * Units.M_PER_NM, 0, -y * Units.M_PER_NM), sid_rw).x
			if far > Airport.RWY[sid_rw].len / Units.M_PER_NM + 2.2 or fh >= 0.0 and al > 400.0 or hdg >= 0.0 and t >= LAG - 3.0: sid_rw = ""
			else: want = Airport.RWY[sid_rw].hdg
		if sid_rw != "": pass
		elif hdg >= 0.0 and t >= LAG - 3.0: want = hdg
		elif fix != "" and t >= LAG - 3.0:
			var f: Vector2 = Airport.FIXES[fix]; want = rad_to_deg(atan2(f.x - x, f.y - y))
		elif goal != Vector2.INF:
			if Vector2(x, y).distance_to(goal) < 0.8: goal = Vector2.INF; fh = after if after >= 0.0 else h; want = fh
			else: want = rad_to_deg(atan2(goal.x - x, goal.y - y))
		elif fh >= 0.0: want = fh
		if on_final and hdg < 0.0 and fix == "":
			h = want
			var spd: float = maxf(minf(a.ias, 175.0), G.FINAL_KT.get(a.type, 140)) - _headwind(rw)
			var r := deg_to_rad(h); x += sin(r) * spd * STEP_S / 3600.0; y += cos(r) * spd * STEP_S / 3600.0
			continue
		h += clampf(Units.turn(h, want), -rate * STEP_S, rate * STEP_S)
		var rr := deg_to_rad(h)
		x += (sin(rr) * tas + wx) * STEP_S / 3600.0; y += (cos(rr) * tas + wy) * STEP_S / 3600.0
	return {"p": pts, "lo": lo, "hi": hi}

## First moment (s) two predicted tracks come too close, or INF. Second value: smallest lateral distance while not vertically apart.
func clash(a: Dictionary, b: Dictionary, lat := LAT, steps := STEPS) -> Array:
	var first := INF; var mn := INF
	for i in steps:
		if a.lo[i] - b.hi[i] >= VERT or b.lo[i] - a.hi[i] >= VERT: continue
		var d: float = a.p[i].distance_to(b.p[i])
		if d < mn: mn = d
		if d < lat and first == INF: first = i * STEP_S
	return [first, mn]

## Would this track stay clear of everybody? Returns [ok, seconds to the first conflict, other aircraft].
func check(ac: Aircraft, track: Dictionary, horizon := STEPS) -> Array:
	var worst := INF; var who: Aircraft = null
	for o in _airborne:
		if o == ac: continue
		var a: Vector2 = track.p[0]; var b: Vector2 = tracks[o.id].p[0]
		if absf(a.x - b.x) > 22.0 or absf(a.y - b.y) > 22.0: continue
		if _pair_exempt(ac, o): continue
		var c := clash(track, tracks[o.id], LAT if a.distance_to(b) > LAT + 0.3 else maxf(3.05, minf(LAT, a.distance_to(b) - 0.15)), horizon)
		if c[0] < worst: worst = c[0]; who = o
	return [worst == INF, worst, who]

## In-trail neighbours on final are spaced by the sequence, not by the conflict check; departures are Tower's until they call.
func _pair_exempt(a: Aircraft, b: Aircraft) -> bool:
	var fa := a.approach_runway != "" ; var fb := b.approach_runway != ""
	if fa and fb: return not info.has(a.id) or not info.has(b.id) or absf(info[a.id].togo - info[b.id].togo) > 3.0
	if (fa and a.established and a.alt() < 2600.0 and not b.is_arrival) or (fb and b.established and b.alt() < 2600.0 and not a.is_arrival): return true
	return false

# ------------------------------------------------------------------ decisions
## Best transmission for Approach: {ac, cmds, why, u (urgency)} or {}.
func think() -> Dictionary:
	update()
	var best := {}; var bar: float = 12.0 + 26.0 * clampf(ai.load_of(&"APP") - 0.35, 0.0, 0.6)   # small touches wait when the frequency is busy
	for a in _airborne:
		if a.controller != &"APP" or not ai.available(a): continue
		var act := {}
		if a.is_arrival: act = _arrival(a)
		else: act = _departure(a)
		if not act.is_empty() and act.u > best.get("u", bar): act.ac = a; best = act
	return best

func _hold(ac: Aircraft) -> bool: # recently vectored for traffic: leave it alone for a moment
	return sim.time < _note(ac).avoid_until

func _is_flying(ac: Aircraft) -> float: # the heading it has been told to fly, or its present one
	if ac.asg_heading >= 0.0: return ac.asg_heading
	return ac.heading

func _mva(p: Vector3) -> float:
	if "nav" in sim and sim.nav and sim.nav.has_method("min_altitude"): return sim.nav.min_altitude(p)
	return 3000.0

## The highest minimum altitude on the way it will take: round the turn, with the wind, half a mile to either side. m = how far ahead.
func _mva_way(ac: Aircraft, hdg: float, m: float) -> float:
	var pts: PackedVector2Array = predict(ac, hdg).p; var top := _mva(ac.pos); var run := 0.0
	for i in range(1, pts.size()):
		var step := pts[i] - pts[i - 1]; run += step.length() * Units.M_PER_NM; if run > m + 500.0: break
		var side := Vector2(step.y, -step.x).normalized() * 0.5
		for q in [pts[i] + side, pts[i] - side]: top = maxf(top, _mva(Vector3(q.x, 0, -q.y) * Units.M_PER_NM))
	return top

## Lowest (or highest) thousand between now and the wish that keeps everybody apart. Returns -1 when nothing better is free.
func _step_alt(ac: Aircraft, wish: float, hdg: float, fix := "") -> float:
	var cur: float = ac.asg_alt if ac.asg_alt > 0.0 else (6000.0 if ac.is_arrival else float(ac.initial_alt))
	if absf(cur - wish) < 50.0: return -1.0
	var s := signf(wish - cur); var a := wish
	while (a - cur) * s > 50.0:
		if check(ac, predict(ac, hdg, a, fix), 18)[0]: return a
		a = (ceilf(a / 1000.0) if s < 0.0 else floorf(a / 1000.0)) * 1000.0 if fmod(a, 1000.0) != 0.0 else a - s * 1000.0   # back towards where it is
	return -1.0

## Which way it is heading out of the pattern right now, as the length of the path it is on: [base distance, miles to go], or [] when
## its heading does not lead to the final.
func _on_course(d: float, n: float, hdg: float, rw: String) -> Array:
	var h := deg_to_rad(Units.turn(G.hdg_dn(Vector2(1.0, 0.0), rw), hdg)); var sg := G.sign_of(rw)
	var v := Vector2(cos(h), -sin(h) * sg) # dn frame: x outwards, y north
	var closing := -v.y * signf(n)
	if closing < 0.3 or absf(n) < 2.2: return []
	var run := (absf(n) - 2.0) / closing
	return [d + v.x * run, run + d + v.x * run + 0.54]

func _arrival(ac: Aircraft) -> Dictionary:
	if not info.has(ac.id): return {}
	var bd_ := _bd(ac)
	var x: Dictionary = info[ac.id]; var m := _note(ac); var rw: String = x.rwy
	var d: float = x.d; var n: float = x.n; var an := absf(n)
	var side := signf(n) if an > 0.05 else 1.0
	var waiting: bool = ac.request in [&"CHECKIN", &"HANDOFF", &"LANDING"] or (not ac.checked_in and ac.request != &"")
	if ac.phase == P.GO_AROUND and ac.alt() < 1600.0: return {}
	# ---- on the localizer: hand over, or trim the speed
	if ac.approach_runway != "":
		var out := _other_runway(ac, x)
		if out.is_empty(): out = _turned_round(ac, x, side)
		if out.is_empty(): out = _break_out(ac, x, side)
		if out.is_empty(): out = _last_moment(ac, x, side)
		if not out.is_empty(): return out
		if ac.established:
			if d < 9.5 or waiting and d < 11.0: return {"cmds": [{"t": "CONTACT", "pos": &"TWR"}], "why": "Established on the localizer and %d miles out: hand over to Tower" % roundi(d), "u": 45.0 + (9.5 - d) * 14.0}
			return _final_speed(ac, x, m)
		if an < 0.5 and d < 4.5: return {"cmds": [{"t": "CANCEL_APPROACH"}, {"t": "HEADING", "hdg": roundf(G.hdg_dn(Vector2(0.5, side), rw)), "turn": ""}, {"t": "ALTITUDE", "ft": 3000.0}], "why": "Too close in to join: break off and bring it round again", "u": 70.0}
		if ac.approach_kind != "VIS" and an > 0.15 and sim.time - m.hdg_t > 15.0 and absf(Units.turn(ac.heading, _is_flying(ac))) < 8.0 and cos(deg_to_rad(Units.turn(ac.track, 180.0 if n > 0.0 else 0.0))) < 0.1:
			# cleared too late, or on a heading that leads away: it would never meet the localizer and fly on for ever
			var back := fposmod(roundf(G.hdg_dn(Vector2(-0.875, -side * 0.485), rw) / 5.0) * 5.0, 360.0)
			if d - an * 1.8 > 4.5 and check(ac, predict(ac, back), 16)[0]: return {"cmds": [{"t": "HEADING", "hdg": back if back > 0.5 else 360.0, "turn": _turn(ac, back)}], "why": "It is flying away from the localizer: turn it back to join", "u": 86.0}
			return {"cmds": [{"t": "CANCEL_APPROACH"}], "why": "It cannot join from there: call the approach off and bring it round again", "u": 70.0}
		return {}
	if not ac.checked_in and ac.request == &"": return {}      # not on the frequency yet
	var need: float = G.plan_dist(ac.type, maxf(x.slot - EARLY, x.soon), _headwind(rw), x.cap)     # miles it should still fly
	var h_now := _is_flying(ac); var hdg := -1.0; var why := ""; var u := 0.0; var leg := "out"; var cmds := []
	var app := false; var another := false
	var st = sim.state_of(ac)
	var on_star: bool = st != null and ac.asg_heading < 0.0 and not st.legs.is_empty()
	var v_nm := Units.tas(ac.ias, ac.alt()) / 3600.0
	var trk := ac.track if not (ac.asg_heading >= 0.0 and absf(Units.turn(ac.heading, ac.asg_heading)) > 8.0) else ac.asg_heading
	var ang := Units.turn(trk, Airport.RWY[rw].hdg)   # turn needed onto the runway heading
	var closing := cos(deg_to_rad(Units.turn(trk, 180.0 if n > 0.0 else 0.0)))
	var tweak := false
	# ---- where to point it
	if d < -4.0:
		leg = "transit"
		if not (on_star and Units.dist_nm(ac.pos, Airport.fix_pos(st.legs[0])) > 1.5):
			var to := Vector2(bd_ + 2.0, 7.8 * side if not urgent(ac) else 5.5 * side) - Vector2(d, n)     # one heading for the whole downwind
			hdg = G.hdg_dn(to.normalized() if an > 5.0 else Vector2(0.5, side).normalized(), rw); why = "Downwind, clear of the departures"
	else:
		var straight: bool = an >= 10.0 and d > 9.0        # from the near corners: one heading that uses up the delay
		var q := _turned(d, n, ac, m.base, Vector2(bd_, 2.2 * side) - Vector2(d, n)) if an > 3.2 else [0.0, Vector2(d, n)]
		var qd: float = q[1].x; var qn: float = absf(q[1].y)
		var hi := 26.0 if straight else maxf(qd, bd_)
		var lmax: float = q[0] + _direct_len(qd, qn, hi)
		var ready: bool = need <= lmax + (0.6 if m.base else 0.1) or d > 27.0 or (straight and need < lmax + 14.0)
		if m.base and need < lmax + 4.5: ready = true       # do not change our mind over a few seconds
		if an < 5.0 and d < bd_ - 2.5 and closing < 0.3: ready = false      # it would cut the corner and join too close in
		if d < bd_ - 4.5 and an >= 4.5 and not straight and not m.base: ready = false     # first the downwind
		if an <= 3.2 and not m.base: ready = closing > 0.3 and d - an * 1.8 > 5.5
		if ready:
			leg = "base"
			var lo := bd_
			if m.base and not straight: hi += clampf((qn - 3.0) * 0.8, 0.0, 5.0)      # on the base leg already, and the one ahead takes longer: slant it outwards
			for i in 12:
				var md := (lo + hi) * 0.5
				if q[0] + _direct_len(qd, qn, md) < need: lo = md
				else: hi = md
			var v := Vector2(lo, 2.0 * side) - Vector2(qd, q[1].y)
			if an < 4.0 or v.length() < 1.5: v = Vector2(0.0, -side)
			hdg = G.hdg_dn(v.normalized(), rw)
			why = "Its slot has come up: turn it towards the final" if not m.base else "Fine-tune the base leg"
			tweak = m.base
			var c := _on_course(d, n, h_now, rw)
			if m.base and an < 5.0 and closing > 0.3: hdg = -1.0
			elif m.base and not c.is_empty() and c[0] > 11.0 and c[0] < 29.0 and absf(c[1] - maxf(need, _direct_len(d, an, bd_))) < 0.8: hdg = -1.0
		else:
			# keep going outbound on this side, drifting back to the usual distance from the final
			var out_dir := Vector2(1.0, 0.0)
			if an < 6.0: out_dir = Vector2(0.866, 0.5 * side)
			elif an > 10.5: out_dir = Vector2(0.94, -0.34 * side)
			hdg = G.hdg_dn(out_dir, rw)
			var h := deg_to_rad(Units.turn(G.hdg_dn(Vector2(1.0, 0.0), rw), h_now)); var ahead := maxf(18.0 - d, 3.0)
			if absf(h) < 0.6 and ac.asg_heading >= 0.0:      # the heading it is on will do
				var then := (n - tan(h) * G.sign_of(rw) * ahead) * side
				if then > 5.4 and then < 10.8: hdg = -1.0
			why = "Number %d: keep it going outbound until there is room behind %s" % [seq.find(ac.id) + 1, x.lead.callsign if x.has("lead") else "the traffic ahead"]
	# ---- close enough to turn onto the localizer?
	if an < 6.0 and d - an * 1.8 > 4.5 and leg == "base":
		var r_nm := pow(Units.tas(ac.ias, ac.alt()) * Units.MS_PER_KT, 2.0) / (9.81 * 0.42) / Units.M_PER_NM
		var a0 := absf(ang)
		var turn_room := r_nm * maxf(0.0, 0.875 - cos(deg_to_rad(a0)))
		var trig: float = turn_room + 0.5 + v_nm * closing * (24.0 + 8.0 * ai.load_of(&"APP"))      # the clearance takes 15 s to say, and the frequency may be busy
		if a0 < 36.0: trig = maxf(trig, 4.5)
		var toward := G.hdg_dn(Vector2(-0.875, -side * 0.485), rw)
		if closing <= 0.15 and a0 < 75.0 and an < 4.0 or closing > 0.15 and an <= trig:
			var cut := minf(need, G.plan_dist(ac.type, maxf(x.slot - EARLY, 0.0), _headwind(rw), x.cap)) - (an * 2.0 + maxf(d - an * 1.732, 4.0))    # miles it would be too close to the one ahead
			var sq := _squeeze(ac, x, an * 2.0 + maxf(d - an * 1.732, 4.0), true)
			var bare: bool = not ai.covered(ac) and (d < 13.0 or x.slot - x.t > 30.0)      # the fire engines are all with somebody else: it would only have to go around
			if bare or sq[2] != null and sq[0] < sq[1] + 0.15 or cut > (2.6 if a0 > 36.0 else 3.4) and x.slot > -INF and (d < 24.0 or x.held and cut > 5.0): # it would run into another one: take it out again
				leg = "out"; m.base = false; tweak = false; another = true
				var lose: float = 9.0 if bare else maxf(cut, sq[1] + 0.8 - sq[0] if sq[2] != null else 0.0)
				hdg = G.hdg_dn((Vector2(0.3, 0.954 * side) if lose < 4.5 else Vector2(0.866, 0.5 * side)) if an > 1.2 or closing < 0.2 else Vector2(0.4, -side), rw); u = 80.0
				if d > 24.0 and (bare or x.held): hdg = G.hdg_dn(Vector2(-0.5, 0.866 * side), rw)      # far out already: not farther
				why = "No fire engine is free for its size: another turn" if bare else ("Too tight behind %s: take it out for another turn" % (sq[2].callsign if sq[2] != null and sq[0] < sq[1] + 0.15 else x.lead.callsign) if sq[2] != null or x.has("lead") else "The runway is not free for it yet: another turn")
			elif closing > 0.15 and an < turn_room + v_nm * closing * 14.0 - 0.1: # it will cross the localizer before it can turn: join from the other side
				hdg = G.hdg_dn(Vector2(-0.875, side * 0.485), rw); u = 90.0; tweak = false; leg = "across"
				why = "Too late for a clean turn: take it across and join from the other side"
			elif _in_the_way(ac, toward if a0 > 36.0 or a0 < 14.0 or closing < 0.2 else h_now) != null:
				if closing <= 0.15 or an < turn_room + v_nm * closing * 26.0: # no time to wait until it has passed
					var o := _in_the_way(ac, toward); leg = "out"; m.base = false; tweak = false; u = 80.0; another = true
					hdg = G.hdg_dn(Vector2(0.866, 0.5 * side) if an > 1.2 or closing < 0.2 else Vector2(0.4, -side), rw); why = "%s crosses the final right there: take it out for another turn" % (o.callsign if o != null else "Traffic")
			else:
				app = true; leg = "intercept"; u = 88.0
				why = "Cleared for the approach: %d degree intercept, below the glideslope" % (30 if a0 > 36.0 else roundi(a0))
				hdg = toward if a0 > 36.0 or a0 < 14.0 or closing < 0.2 or d - an / tan(deg_to_rad(a0)) < 8.5 else -1.0      # a flat angle would meet the localizer too close in, and too high
	# ---- build the transmission
	var first: bool = waiting and ac.request == &"CHECKIN"
	if first: cmds.append({"t": "RADAR_CONTACT"}); u = maxf(u, 46.0 + (sim.time - ac.request_time) * 0.6)
	var use_h := h_now
	if leg in ["out", "transit"] and st != null and st.never_vectored and st.legs.is_empty() and ac.asg_heading < 0.0 and not first:
		var oh := roundf((hdg if hdg >= 0.0 else ac.heading) / 5.0) * 5.0      # before the crew has to ask
		if not check(ac, predict(ac, oh), 16)[0]: oh = roundf(ac.heading / 5.0) * 5.0      # straight on as it flies now, but somebody has said so
		cmds.append({"t": "HEADING", "hdg": oh if oh > 0.5 else 360.0, "turn": _turn(ac, oh)}); use_h = oh; u = maxf(u, 58.0); hdg = -1.0
		if why == "": why = "Its arrival route ends here: give it a heading"
	if app:
		if hdg >= 0.0: hdg = roundf(hdg / 5.0) * 5.0; cmds.append({"t": "HEADING", "hdg": hdg if hdg > 0.5 else 360.0, "turn": _turn(ac, hdg)})
		var join := maxf(d - an * (1.73 if hdg >= 0.0 else 1.0 / tan(deg_to_rad(clampf(absf(ang), 10.0, 36.0)))) - 0.6, 4.0)
		var gsf := Units.alt_ft(Airport.glide_y(join * Units.M_PER_NM))
		var al := clampf(floorf((gsf - 120.0) / 500.0) * 500.0, 1500.0, 4000.0)
		if ac.asg_alt > 0.0 and ac.asg_alt < al: al = ac.asg_alt
		al = maxf(al, _mva(ac.pos))
		if al < ac.asg_alt - 50.0 and ac.asg_alt < gsf + 350.0 and not check(ac, predict(ac, hdg, al), 9)[0]: al = ac.asg_alt      # somebody on the final beside it is less than 1,000 feet below that: it stays where it is until the glide path takes it down
		if absf(al - ac.asg_alt) > 50.0: cmds.append({"t": "ALTITUDE", "ft": al})
		cmds.append({"t": "APPROACH", "runway": rw, "kind": "ILS"})
		if not G.is_slow(ac.type) and (ac.asg_speed < 0.0 or ac.asg_speed > 185.0): cmds.append({"t": "SPEED", "kt": 180.0})
		return {"cmds": cmds, "why": why, "u": u, "leg": leg}
	if hdg >= 0.0 and not _hold(ac):
		hdg = roundf(hdg / 5.0) * 5.0
		var diff := absf(Units.turn(h_now, hdg))
		var lim := 14.0 if leg != "base" else (11.0 if m.base else 6.0)
		if diff > lim and (sim.time - m.hdg_t > (34.0 if tweak else 24.0) or (leg == "base" and not m.base) or u >= 80.0 and sim.time - m.hdg_t > 12.0):
			var safe := check(ac, predict(ac, hdg), 16)
			if safe[0] or safe[1] > 80.0 and not check(ac, tracks[ac.id], 16)[0]:
				cmds.append({"t": "HEADING", "hdg": fposmod(hdg, 360.0) if fposmod(hdg, 360.0) > 0.5 else 360.0, "turn": _turn(ac, hdg)}); use_h = hdg
				if leg == "base" and not m.base: u = maxf(u, 72.0 + clampf(turn_excess(x, need) * 5.0, 0.0, 14.0))
				elif leg == "across": pass
				elif tweak: u = maxf(u, 26.0 + diff * 0.4)
				else: u = maxf(u, 40.0 + diff * 0.35)
	# ---- altitude
	var wish := 6000.0
	if leg in ["base", "across"]: wish = 3000.0 if an < 11.0 else 4000.0
	elif d > 1.0: wish = 4000.0
	if G.is_slow(ac.type): wish = minf(wish, 4000.0)
	var far := 10000.0 if leg in ["out", "transit"] else 6500.0; var floor_ := _mva_way(ac, use_h, far); wish = maxf(wish, floor_)      # the words, the crew and the climb take over a minute
	var cur_alt: float = ac.asg_alt if ac.asg_alt > 0.0 else 6000.0
	if floor_ > cur_alt + 50.0 and sim.time - m.alt_t > 12.0: # high ground ahead
		if check(ac, predict(ac, use_h, floor_), 16)[0]: cmds.append({"t": "ALTITUDE", "ft": floor_}); u = maxf(u, 80.0); why = "High ground ahead: %d feet is the minimum there" % int(floor_)
		else: # somebody is right above it: round to lower ground instead, unless that one climbs first
			var low := _lower_ground(ac, cur_alt)
			if low >= 0.0 and floor_ > _mva(ac.pos): return {"cmds": ([{"t": "RADAR_CONTACT"}] if first else []) + [{"t": "HEADING", "hdg": low, "turn": _turn(ac, low)}], "why": "High ground ahead and traffic above it: turn it away", "u": 84.0, "avoid": true}
			cmds.append({"t": "ALTITUDE", "ft": floor_}); u = maxf(u, 79.0); why = "High ground ahead: %d feet is the minimum there" % int(floor_)
	if wish < cur_alt - 50.0 and sim.time - m.alt_t > 12.0:
		var a := _step_alt(ac, wish, use_h if not on_star or not cmds.is_empty() else -1.0)
		if a > 0.0:
			var late := clampf((ac.alt() - wish) / 150.0 - x.togo * 0.6, 0.0, 36.0)
			if not cmds.is_empty() or a == wish or late > 6.0:
				cmds.append({"t": "ALTITUDE", "ft": a})
				u = maxf(u, 24.0 + late)
				if why == "" or cmds.size() == 1: why = "Clear below: step it down"
	# ---- speed
	var kt := _speed_wish(ac, x, leg)
	if kt > 0.0 and sim.time - m.spd_t > 25.0:
		if not cmds.is_empty() or x.delay > 25.0 or x.togo < 17.0:
			var alone := cmds.is_empty()
			cmds.append({"t": "SPEED", "kt": kt})
			u = maxf(u, 26.0 + clampf(x.delay * 0.12, 0.0, 14.0))
			if alone: why = "Slow it down: %d seconds to lose behind the traffic ahead" % int(x.delay) if x.delay > 15.0 else "Slow down for the approach"
	# ---- traffic
	var c := _avoid(ac, tracks[ac.id])
	if not c.is_empty() and c.u > u:
		if first: c.cmds.push_front({"t": "RADAR_CONTACT"})
		return c
	if cmds.is_empty(): return {}
	if first and cmds.size() == 1: why = "Answer the check-in"
	return {"cmds": cmds, "why": why, "u": u + (22.0 if urgent(ac) else 0.0), "leg": leg, "another": another}

## Somebody who is not in the line for the runway and would be met during the turn onto the localizer and the descent that goes with it.
func _in_the_way(ac: Aircraft, hdg: float) -> Aircraft:
	var c := check(ac, predict(ac, hdg, maxf(_mva(ac.pos), minf(2000.0, ac.alt()))), 9)
	return null if c[0] or c[2].approach_runway != "" else c[2]

## The smallest turn that keeps it above the minimum altitude at the height it has, and clear of everybody. -1 when there is none.
func _lower_ground(ac: Aircraft, ft: float) -> float:
	for dh in [40.0, -40.0, 70.0, -70.0, 100.0, -100.0, 140.0, -140.0]:
		var h := roundf(fposmod(_is_flying(ac) + dh, 360.0) / 5.0) * 5.0
		if _mva_way(ac, h, 11000.0) <= ft + 50.0 and check(ac, predict(ac, h), 15)[0]: return h if h > 0.5 else 360.0
	return -1.0

func turn_excess(x: Dictionary, need: float) -> float:
	return maxf(0.0, _direct_len(x.d, absf(x.n), maxf(x.d, _bd(x.ac))) - need)

func _turn(ac: Aircraft, hdg: float) -> String:
	var t := Units.turn(ac.heading, hdg)
	return "" if absf(t) < 4.0 else ("R" if t > 0.0 else "L")

## The fastest speed that still arrives no earlier than its slot; everybody is at 180 kt from the base turn on.
func _speed_wish(ac: Aircraft, x: Dictionary, leg: String) -> float:
	if G.is_slow(ac.type): return -1.0
	var cur: float = ac.asg_speed if ac.asg_speed > 0.0 else 260.0
	var want := 180.0
	if leg == "base" and x.togo < 24.0 and x.slot - x.t > 14.0: want = 170.0 if x.slot - x.t < 28.0 else 160.0      # the one ahead takes longer than it should
	elif not (leg == "base" and absf(x.n) < 11.0 or x.togo < 21.0):
		want = 250.0 if x.togo > 42.0 else 210.0
		for v in [250.0, 210.0, 190.0, 180.0]:
			if v > want: continue
			want = v
			if G.plan_time(ac.type, x.togo, _headwind(x.rwy), v) >= x.sta - 25.0: break
	want = maxf(want, snappedf(ac.perf().vref + 14.0, 10.0))
	if want >= 245.0: return -1.0
	return want if want < cur - 8.0 else -1.0

func _final_speed(ac: Aircraft, x: Dictionary, m: Dictionary) -> Dictionary:
	if not x.has("lead") or G.is_slow(ac.type) or sim.time - m.spd_t < 20.0 or x.d < 6.5: return {}
	var lead: Aircraft = x.lead
	if not info.has(lead.id) or x.delay < 7.0: return {}
	var slow := maxf(150.0, ac.perf().vref + 9.0)
	if x.d > 11.0: slow = maxf(slow, 160.0)
	if x.d > 17.0: slow = maxf(slow, 170.0)
	var kt := 180.0; var hw := _headwind(x.rwy)      # the fastest that still keeps the distance
	while kt > slow and G.plan_time(ac.type, x.togo, hw, kt) < x.sta - 5.0: kt -= 10.0
	kt = maxf(kt, slow)
	if ac.asg_speed > 0.0 and ac.asg_speed < kt + 6.0: return {}
	return {"cmds": [{"t": "SPEED", "kt": snappedf(kt, 5.0)}], "why": "Closing on %s: slow it down" % lead.callsign, "u": 46.0 + minf(x.delay * 0.4, 20.0)}

## The tightest neighbour cleared for the same runway: [miles left between them when the first one lands, miles needed, the other one].
## Only looks at those this aircraft has to give way to: whoever is ahead, or already on the localizer when it is not.
func _squeeze(ac: Aircraft, x: Dictionary, togo: float, joining := false) -> Array:
	var out := [99.0, 3.0, null]
	var hw := _headwind(x.rwy); var cap := minf(x.cap, maxf(160.0, ac.perf().vref + 9.0))
	for id in info:
		var y: Dictionary = info[id]; var o: Aircraft = y.ac
		if o == ac or y.rwy != x.rwy or o.approach_runway == "": continue
		var left := 0.0; var need := 3.0
		if togo < y.togo - 0.05 or togo <= y.togo + 0.05 and ac.id < o.id: # we are first: only a problem when cutting in on somebody who is already established
			if ac.established or not o.established and not joining: continue
			left = y.togo - togo; need = maxf(G.wake_nm(ac.wake(), o.wake()), 3.0)
		else:
			left = G.plan_dist(ac.type, maxf(G.plan_time(ac.type, togo, hw, cap) - y.t, 0.0), hw, cap); need = maxf(G.wake_nm(o.wake(), ac.wake()), 3.0)
			if togo - y.togo < 3.0: left = minf(left, togo - y.togo)
		if left - need < out[0] - out[1]: out = [left, need, o]
	return out

## Its runway has closed while it was on the way: over to the other one, as long as it is far enough out to join a new localizer.
func _other_runway(ac: Aircraft, x: Dictionary) -> Dictionary:
	var rw := ac.approach_runway; var to: String = ai.beside(rw)
	if not ai.closed.has(Airport.RWY[rw].pair) or to == "" or not sim.rwy_config.arr.has(to) or x.d < 5.6 or not sim.nav: return {}
	var dn := G.to_dn(ac.pos, to); var side := signf(dn.y); var an := absf(dn.y); var cmds := []; var hdg := _is_flying(ac)
	if ac.established or not sim.nav.approach_check(ac, to, "ILS", hdg).ok:
		hdg = fposmod(roundf(G.hdg_dn(Vector2(-0.94, -0.342 * side), to) / 5.0) * 5.0, 360.0); hdg = hdg if hdg > 0.5 else 360.0
		if an > 0.12: cmds.append({"t": "HEADING", "hdg": hdg, "turn": _turn(ac, hdg)})
	var join := maxf(dn.x - an * 2.75 - 0.4, 3.5); var al := maxf(clampf(floorf((Units.alt_ft(Airport.glide_y(join * Units.M_PER_NM)) - 120.0) / 500.0) * 500.0, 1500.0, 4000.0), _mva(ac.pos) if x.d > 12.0 else 1500.0)
	if ac.alt() > al + 100.0 and absf(al - ac.asg_alt) > 50.0: cmds.append({"t": "ALTITUDE", "ft": al})
	cmds.append({"t": "APPROACH", "runway": to, "kind": "ILS"})
	return {"cmds": cmds, "why": "Runway %s is closed: over to %s" % [rw, to], "u": 98.0}

## Cleared for the approach but it will end up too close to another one whatever its speed: better to take it out while there is room.
func _break_out(ac: Aircraft, x: Dictionary, side: float) -> Dictionary:
	if x.d < 5.5: return {}
	var sq := _squeeze(ac, x, x.togo)
	if sq[2] == null or sq[0] > sq[1] + 0.1 or sq[2].established and info[sq[2].id].d < 0.6: return {}
	var best := _way_out(ac, x, side)
	return {"cmds": best.cmds, "u": 94.0, "leg": "out",
		"why": "It would be only %.1f miles from %s: break it off early and bring it round again" % [sq[0], sq[2].callsign]}

## The runways have been turned round since it was cleared: whoever is still far out goes to the new end, or everybody else waits for ten
## minutes until it has landed from the wrong side. Those near the field land the old way as long as the wind lets them.
func _turned_round(ac: Aircraft, x: Dictionary, side: float) -> Dictionary:
	var arr: Array = sim.rwy_config.arr
	if arr.is_empty() or ac.emergency != "" or ac.controller != &"APP" or arr.any(func(r): return Airport.RWY[r].hdg == Airport.RWY[x.rwy].hdg): return {}
	if x.d < (8.0 if _headwind(x.rwy) < -11.0 else 12.0): return {}
	return {"cmds": _way_out(ac, x, side).cmds, "u": 82.0, "leg": "out", "why": "The runways have been turned round: call the approach off, it lands from the other side now"}

## Somebody who is not in the line for this runway comes across the final, and has not been turned away in time.
func _last_moment(ac: Aircraft, x: Dictionary, side: float) -> Dictionary:
	if x.d < 4.0 or ac.emergency != "": return {}
	var c := check(ac, tracks[ac.id], 8)
	if c[0] or c[2].approach_runway != "" or c[1] > (24.0 if _hold(c[2]) else 40.0): return {}
	return {"cmds": _way_out(ac, x, side).cmds, "u": 140.0, "leg": "out", "avoid": true, "why": "%s is in the way: break the approach off now" % c[2].callsign}

## Off the final to the side with the most room.
func _way_out(ac: Aircraft, x: Dictionary, side: float) -> Dictionary:
	var best := {}; var score := -INF
	for sd in [side, -side]:
		for v in [Vector2(0.25, sd), Vector2(0.866, 0.5 * sd), Vector2(-0.35, sd)]:
			var h := roundf(G.hdg_dn(v.normalized(), x.rwy) / 5.0) * 5.0
			var low := maxf(3000.0, maxf(_mva(ac.pos), _mva(ac.pos + Units.dir(h) * 9000.0)))
			for a in [low, low + 1000.0]:
				var sc: float = minf(_room(ac, predict(ac, h, a)), 6.0) * 10.0 + (3.0 if sd == side else 0.0) - (a - 3000.0) / 500.0 - 3.0 * absf(v.x)
				if sc > score: score = sc; best = {"h": h if h > 0.5 else 360.0, "a": a}
	best.cmds = [{"t": "CANCEL_APPROACH"}, {"t": "HEADING", "hdg": best.h, "turn": _turn(ac, best.h)}, {"t": "ALTITUDE", "ft": best.a}]
	return best

## Closest anybody at the same height gets to this track once the turn has begun, nm.
func _room(ac: Aircraft, track: Dictionary) -> float:
	var mn := 99.0
	for o in _airborne:
		if o == ac: continue
		var b: Dictionary = tracks[o.id]
		for i in range(3, 16):
			if track.lo[i] - b.hi[i] < VERT and b.lo[i] - track.hi[i] < VERT: mn = minf(mn, track.p[i].distance_to(b.p[i]))
	return mn

## Resolves a predicted loss of separation: first by altitude, then by a turn.
func _avoid(ac: Aircraft, now: Dictionary) -> Dictionary:
	var c := check(ac, now, 15)
	if c[0]: return {}
	var o: Aircraft = c[2]; var m := _note(ac)
	if _hold(ac) and c[1] > 40.0: return {}
	# the other one moves if it is easier for it
	if o.controller == &"APP" and _rank(o) < _rank(ac) and ai.available(o) and c[1] > 45.0: return {}
	var u: float = 130.0 + (60.0 - c[1]) * 0.3 if c[1] < 60.0 else 68.0      # before every caller, however long he has been waiting
	var why := "Traffic: keep it clear of %s" % o.callsign
	var cur := snappedf(ac.alt(), 100.0); var tgt: float = ac.asg_alt if ac.asg_alt > 0.0 else 6000.0
	var opts := []; var least := maxf(_mva(ac.pos), _mva(ac.pos + Units.dir(ac.heading) * 5500.0))
	if absf(tgt - cur) > 700.0: # stop the climb or descent on the safe side
		for a in ([ceilf(cur / 1000.0) * 1000.0, ceilf(cur / 1000.0) * 1000.0 + 1000.0] if tgt < cur else [floorf(cur / 1000.0) * 1000.0, floorf(cur / 1000.0) * 1000.0 - 1000.0]):
			if a >= least and a <= 11000.0 and a >= 2000.0: opts.append(a)
	for a in [roundf(cur / 1000.0) * 1000.0 + 1000.0, roundf(cur / 1000.0) * 1000.0 - 1000.0]:
		if a >= maxf(least, 3000.0) and a <= 11000.0 and not opts.has(a): opts.append(a)
	var score := -INF; var pick := {}
	for a in opts:
		var r := check(ac, predict(ac, -1.0, a), 15)
		var s: float = (200.0 if r[0] else minf(r[1], 120.0)) - absf(a - tgt) / 200.0
		if s > score and (r[0] or r[1] > c[1] + 25.0): score = s; pick = {"t": "ALTITUDE", "ft": a}
	if score < 160.0 and not ac.established:
		var base := _is_flying(ac)
		for dh in [25.0, -25.0, 45.0, -45.0, 70.0, -70.0, 100.0, -100.0]:
			var h := roundf(fposmod(base + dh, 360.0) / 5.0) * 5.0
			var r := check(ac, predict(ac, h), 15)
			var s: float = (200.0 if r[0] else minf(r[1], 120.0)) - absf(dh) * 0.45 - 12.0 - (45.0 if _mva(ac.pos + Units.dir(h) * 9000.0) > tgt + 50.0 else 0.0)
			if s > score and (r[0] or r[1] > c[1] + 20.0): score = s; pick = {"t": "HEADING", "hdg": h if h > 0.5 else 360.0, "turn": "R" if dh > 0.0 else "L"}
	if not pick.is_empty(): return {"cmds": [pick], "why": why, "u": u, "avoid": true}
	if c[1] > 50.0: return {}
	# nothing keeps them apart altogether any more: the widest miss there is
	var cmds := []; var most := _room(ac, now) + 0.3; var at := _is_flying(ac)
	for dh in [0.0, 40.0, -40.0, 80.0, -80.0, 120.0, -120.0]:
		if dh != 0.0 and ac.established: continue
		var h := roundf(fposmod(at + dh, 360.0) / 5.0) * 5.0
		for a in [-1.0] + opts:
			if dh == 0.0 and a < 0.0: continue
			var far := _room(ac, predict(ac, -1.0 if dh == 0.0 else h, a)) - absf(dh) * 0.003
			if far < most: continue
			most = far; cmds = []
			if dh != 0.0: cmds.append({"t": "HEADING", "hdg": h if h > 0.5 else 360.0, "turn": "R" if dh > 0.0 else "L"})
			if a > 0.0: cmds.append({"t": "ALTITUDE", "ft": a})
	return {"cmds": cmds, "why": why, "u": u, "avoid": true} if not cmds.is_empty() else {}

## Higher = keeps its plan. Established and committed arrivals first, then early in the sequence, then departures.
func _rank(a: Aircraft) -> float:
	if a.controller != &"APP": return 1000.0
	if a.approach_runway != "": return 500.0
	if a.is_arrival: return 300.0 - seq.find(a.id) + (100.0 if _note(a).base else 0.0) + float(_note(a).again) * 0.5
	return 200.0

# ------------------------------------------------------------------ departures
func _departure(ac: Aircraft) -> Dictionary:
	var m := _note(ac); var cmds := []; var u := 0.0; var why := ""
	var rw: String = ac.assigned_runway if Airport.RWY.has(ac.assigned_runway) else "27L"
	var dn := G.to_dn(ac.pos, rw)             # behind the departure end d is negative
	var fx: String = ac.fix if Airport.DEP_FIXES.has(ac.fix) else "WESTN"
	var f := G.to_dn(Airport.fix_pos(fx), rw)
	if ac.request == &"CHECKIN": cmds.append({"t": "RADAR_CONTACT"}); u = 44.0 + (sim.time - ac.request_time) * 0.6; why = "Answer the check-in and let it climb"
	elif not ac.checked_in: return {}
	var alt := ac.alt(); var use_h := -1.0; var use_fix := ""
	var asg: float = ac.asg_alt if ac.asg_alt > 0.0 else float(ac.initial_alt)
	# ---- direction
	if alt > 1400.0 and not _hold(ac):
		if f.x > 8.0: # has to come back past the field: a turn to the south, then on course above the arrivals
			var south := -1.0
			if dn.x < 6.0 and not (alt > 8500.0 and dn.y < -3.0):
				var tgt := Vector2(1.0, 0.0)
				if dn.y > -3.6: tgt = Vector2(0.25, south)
				elif dn.y < -6.2: tgt = Vector2(0.94, 0.34)
				# straight round in one turn: the turn itself carries it about 4 nm south
				use_h = G.hdg_dn(Vector2(1.0, 0.0), rw) if dn.y > -5.6 else G.hdg_dn(tgt.normalized(), rw)
				if dn.x > -3.0 and ac.asg_heading < 0.0: use_h = -1.0
				if use_h >= 0.0 and why == "": why = "Turn it back past the field, south of the final"
			elif ac.direct_fix != fx:
				use_fix = fx
				if why == "": why = "Clear of the arrivals: on course"
		elif ac.direct_fix != fx and ac.asg_heading >= 0.0 and (dn.x < -3.4 or absf(dn.y) > 2.0): # crews on the SID turn there by themselves
			use_fix = fx
			if why == "": why = "On course to %s" % fx
	if use_h >= 0.0:
		use_h = roundf(use_h / 5.0) * 5.0
		if absf(Units.turn(_is_flying(ac) if ac.direct_fix == "" else ac.heading, use_h)) < 9.0 and ac.asg_heading >= 0.0 or sim.time - m.hdg_t < 20.0: use_h = -1.0
		elif not check(ac, predict(ac, use_h), 14)[0]: use_h = -1.0
		else: cmds.append({"t": "HEADING", "hdg": use_h if use_h > 0.5 else 360.0, "turn": "L" if G.sign_of(rw) > 0.0 and ac.asg_heading < 0.0 else ("R" if ac.asg_heading < 0.0 else _turn(ac, use_h))}); u = maxf(u, 40.0)
	elif use_fix != "":
		if check(ac, predict(ac, -1.0, -1.0, use_fix), 16)[0]: cmds.append({"t": "DIRECT", "fix": use_fix}); u = maxf(u, 32.0)
		else: use_fix = ""
	# ---- climb
	var top := 11000.0 if ac.cruise_fl >= 110 else ac.cruise_fl * 100.0
	if asg < top - 50.0 and sim.time - m.alt_t > 10.0:
		var a := _step_alt(ac, top, use_h, use_fix)
		if a > asg + 50.0 and (a - asg >= 1900.0 or a == top or asg - alt < 500.0):
			cmds.append({"t": "ALTITUDE", "ft": a}); u = maxf(u, 36.0 + clampf(12.0 - (asg - alt) / 250.0, 0.0, 14.0))
			if why == "": why = "Clear above: let it climb"
	var floor_ := _mva_way(ac, use_h if use_h >= 0.0 else _is_flying(ac), 8000.0)      # kept low because somebody was above it: not into the hills
	if floor_ > asg + 50.0:
		if cmds.any(func(x): return x.t == "ALTITUDE"): u = maxf(u, 80.0)      # before the others on a busy frequency
		elif sim.time - m.alt_t > 10.0 and check(ac, predict(ac, use_h, floor_), 16)[0]: cmds.append({"t": "ALTITUDE", "ft": floor_}); u = maxf(u, 80.0); why = "High ground ahead: %d feet is the minimum there" % int(floor_)
		elif ac.request != &"CHECKIN" and not _hold(ac):
			var low := _lower_ground(ac, asg)
			if low >= 0.0: return {"cmds": [{"t": "HEADING", "hdg": low, "turn": _turn(ac, low)}], "why": "High ground ahead and traffic above it: turn it away", "u": 84.0, "avoid": true}
	# ---- hand over
	var out := Vector2(ac.pos.x, ac.pos.z).length() / Units.M_PER_NM
	if ac.checked_in and ac.request != &"CHECKIN" and cmds.is_empty() and asg >= top - 50.0 and (alt > 8000.0 or alt > top - 1500.0) and out > 9.0 and ac.direct_fix == fx:
		if check(ac, tracks[ac.id])[0]: return {"cmds": [{"t": "CONTACT", "pos": &"CTR"}], "why": "Climbing on course with nothing ahead: hand over to Center", "u": maxf(28.0 + maxf(0.0, out - 16.0) * 2.5, 50.0 if alt > 8800.0 else 0.0)}      # before the crew has to ask: that call costs time on the frequency
	if out > 30.0 and ac.request != &"CHECKIN": return {"cmds": [{"t": "CONTACT", "pos": &"CTR"}], "why": "About to leave our airspace: hand over to Center", "u": 60.0}
	var c := _avoid(ac, tracks[ac.id])
	if not c.is_empty() and c.u > u: return c
	if cmds.is_empty(): return {}
	return {"cmds": cmds, "why": why, "u": u}

## Called when a transmission was really made.
func sent(act: Dictionary) -> void:
	var m := _note(act.ac)
	for c in act.cmds:
		match c.t:
			"HEADING": m.hdg_t = sim.time; m.hdg = float(c.hdg)
			"DIRECT": m.hdg_t = sim.time; m.erase("hdg")
			"ALTITUDE": m.alt_t = sim.time
			"SPEED": m.spd_t = sim.time
			"APPROACH": m.base = true
			"CANCEL_APPROACH": m.base = false
	if act.get("leg", "") == "base" and act.cmds.any(func(c): return c.t == "HEADING"): m.base = true
	if (act.get("another", false) or act.get("leg", "") == "out" and act.cmds.any(func(c): return c.t == "CANCEL_APPROACH")): m.again = maxf(m.again, 120.0)      # sent out for another turn: it keeps its place
	if act.get("avoid", false):
		m.avoid_until = sim.time + 40.0
		if act.cmds.any(func(c): return c.t == "HEADING"): m.base = false

## Picture for the hint system: "number 3, 41 s to lose".
func describe(ac: Aircraft) -> String:
	if not info.has(ac.id): return ""
	return "Number %d for %s" % [seq.find(ac.id) + 1, info[ac.id].rwy]
