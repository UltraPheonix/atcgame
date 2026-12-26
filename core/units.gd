class_name Units
extends RefCounted
## Unit conversions and compass maths. World: 1 unit = 1 metre, +X east, +Y up, +Z SOUTH (so -Z is north).

const FT_PER_M := 3.280839895
const M_PER_NM := 1852.0
const MS_PER_KT := 0.514444
const FIELD_ELEV_FT := 20.0  ## world y = 0 is the airport surface, 20 ft above sea level

static func alt_ft(y: float) -> float:
	return y * FT_PER_M + FIELD_ELEV_FT

static func y_from_alt(ft: float) -> float:
	return (ft - FIELD_ELEV_FT) / FT_PER_M

static func nm(m: float) -> float:
	return m / M_PER_NM

static func kt(ms: float) -> float:
	return ms / MS_PER_KT

## Horizontal unit vector for a compass heading (0 = north = -Z, 90 = east = +X).
static func dir(hdg: float) -> Vector3:
	var r := deg_to_rad(hdg)
	return Vector3(sin(r), 0.0, -cos(r))

## Compass heading (0..360) of a horizontal vector.
static func hdg_of(v: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0)

static func bearing(from: Vector3, to: Vector3) -> float:
	return hdg_of(to - from)

## Signed smallest turn from a to b, -180..180 (positive = right turn).
static func turn(a: float, b: float) -> float:
	return fposmod(b - a + 180.0, 360.0) - 180.0

static func dist_h(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func dist_nm(a: Vector3, b: Vector3) -> float:
	return dist_h(a, b) / M_PER_NM

## Rotation about Y that points a model whose nose is -Z along the heading.
static func yaw(hdg: float) -> float:
	return -deg_to_rad(hdg)

static func hdg3(h: float) -> String:
	var i := int(round(fposmod(h, 360.0)))
	if i == 0: i = 360
	return "%03d" % i

## True airspeed from indicated (approx 2% per 1000 ft).
static func tas(ias_kt: float, altitude_ft: float) -> float:
	return ias_kt * (1.0 + altitude_ft / 1000.0 * 0.0175)
