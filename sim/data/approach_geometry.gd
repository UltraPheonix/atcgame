class_name ApproachGeometry
extends RefCounted
## Shared maths of the arrival patterns: used by traffic.gd to place inbound aircraft and by the approach AI to sequence them.
## Runway frame "dn": x = nm before the threshold along the extended centreline (positive on final),
##                    y = nm north of the centreline.
## Aircraft from the two entry fixes on the final side fly base legs; those from the other two fly a downwind first.

const DOWNWIND_N := 8.5      ## lateral offset of the downwind legs
const BASE_D := 15.0         ## earliest base leg, nm from the threshold
const DIAG_N := 2.0          ## offset at which base becomes a 30 degree intercept
const FINAL_KT := {"A320": 141, "A321": 147, "B738": 146, "E190": 133, "CRJ9": 139, "AT76": 115, "A333": 145, "B789": 149, "B77W": 154, "B748": 157, "B763": 145, "C56X": 115, "C172": 70}

static func sign_of(rwy: String) -> float:
	return 1.0 if Airport.RWY[rwy].hdg > 180.0 else -1.0

static func to_dn(p: Vector3, rwy: String) -> Vector2:
	var t: Vector3 = Airport.RWY[rwy].thr
	return Vector2(sign_of(rwy) * (p.x - t.x), -(p.z - t.z)) / Units.M_PER_NM

static func from_dn(v: Vector2, rwy: String) -> Vector3:
	var t: Vector3 = Airport.RWY[rwy].thr
	return Vector3(t.x + sign_of(rwy) * v.x * Units.M_PER_NM, 0.0, t.z - v.y * Units.M_PER_NM)

## Compass heading of a direction given in the dn frame.
static func hdg_dn(v: Vector2, rwy: String) -> float:
	return fposmod(rad_to_deg(atan2(sign_of(rwy) * v.x, v.y)), 360.0)

static func is_near(fix: String, rwy: String) -> bool:
	return to_dn(Airport.fix_pos(fix), rwy).x > 0.0

## Polyline (dn frame) from an entry fix to the threshold with the base leg at `base_d`.
static func nominal(fix: String, rwy: String, base_d := BASE_D) -> PackedVector2Array:
	var f := to_dn(Airport.fix_pos(fix), rwy)
	var s := signf(f.y)
	var pts := PackedVector2Array([f])
	if f.x < 0.0: pts.append(Vector2(-6.0, DOWNWIND_N * s)); pts.append(Vector2(base_d, DOWNWIND_N * s))
	else: pts.append(Vector2(base_d + 2.0, DOWNWIND_N * s)); pts.append(Vector2(base_d, 6.0 * s))
	pts.append(Vector2(base_d, DIAG_N * s)); pts.append(Vector2(base_d - DIAG_N * 1.732, 0.0)); pts.append(Vector2.ZERO)
	return pts

static func length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1: l += pts[i].distance_to(pts[i + 1])
	return l

## Point and direction on a polyline at a distance before its end.
static func at_to_go(pts: PackedVector2Array, togo: float) -> Array:
	var l := togo
	for i in range(pts.size() - 1, 0, -1):
		var seg := pts[i].distance_to(pts[i - 1])
		if l <= seg: return [pts[i].lerp(pts[i - 1], l / maxf(seg, 0.001)), (pts[i] - pts[i - 1]).normalized()]
		l -= seg
	return [pts[0], (pts[1] - pts[0]).normalized()]

static func is_slow(type: String) -> bool:
	return type == "C172"

## Normal speed (IAS) at a distance to go; crews fly this unless told otherwise.
static func plan_ias(type: String, togo: float) -> float:
	var vf: float = FINAL_KT.get(type, 140)
	if type == "C172": return vf if togo < 5.0 else 105.0
	if togo < 5.2: return vf
	if togo < 7.0: return maxf(vf, 162.0)
	if togo < 19.0: return 180.0
	if togo < 34.0: return 210.0
	return 250.0 if type != "AT76" else 225.0

static func plan_alt(togo: float, far: bool) -> float:
	if togo < 9.0: return Units.alt_ft(Airport.glide_y(togo * Units.M_PER_NM))
	if togo < 14.0: return 3000.0
	if togo < 20.0: return 4000.0
	if far: return 6000.0 if togo < 40.0 else minf(11000.0, 6000.0 + (togo - 40.0) * 320.0)
	return minf(11000.0, 4000.0 + (togo - 20.0) * 380.0)

static var _tables := {}

## Cumulative flying time (s) for every nm to go, 0..90. `cap` = speed limit given by ATC, `wind` = headwind on final (kt).
static func _table(type: String, cap: float, wind: float) -> PackedFloat32Array:
	var c := int(clampf(cap, 100.0, 260.0) / 10.0); var w := int(roundf(wind / 4.0))
	var key := "%s|%d|%d" % [type, c, w]
	if _tables.has(key): return _tables[key]
	var out := PackedFloat32Array([0.0]); var t := 0.0
	for i in 90:
		var m := i + 0.5
		var v := plan_ias(type, m)
		if m > 6.0: v = minf(v, maxf(c * 10.0, FINAL_KT.get(type, 140)))
		var gs := Units.tas(v, minf(11000.0, 300.0 + m * 290.0))
		if m < 15.5: gs -= w * 3.2 * (1.0 + 0.9 * sqrt(minf(m * 318.0, 3000.0) / 3000.0))      # the wind is nearly twice as strong at 3,000 ft as on the ground (nav.wind_at)
		t += 3600.0 / maxf(gs, 45.0); out.append(t)
	_tables[key] = out
	return out

## Seconds to fly `togo` nm along a normal arrival.
static func plan_time(type: String, togo: float, wind := 0.0, cap := 260.0) -> float:
	var tb := _table(type, cap, wind)
	var i := clampi(int(togo), 0, 89)
	return tb[i] + (tb[i + 1] - tb[i]) * (maxf(togo, 0.0) - i)

## Distance to go that takes `t` seconds.
static func plan_dist(type: String, t: float, wind := 0.0, cap := 260.0) -> float:
	var tb := _table(type, cap, wind)
	if t <= 0.0: return 0.0
	var i := clampi(tb.bsearch(t) - 1, 0, 89)
	return i + (t - tb[i]) / maxf(tb[i + 1] - tb[i], 0.01)

## Radar spacing (nm) needed behind a leader on final.
static func wake_nm(lead: String, follow: String) -> float:
	match lead + follow:
		"HH": return 4.0
		"HM": return 5.0
		"HL": return 6.0
		"ML": return 4.0
	return 3.0
