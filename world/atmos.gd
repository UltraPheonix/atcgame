class_name WorldAtmos
extends RefCounted
## Sun, moon and sky brightness on the CPU. Same scattering model as sky_common.gdshaderinc, used for light colours and haze.

const LAT := 47.0
const SOLAR_NOON := 12.5
static var sun_decl := -4.6           ## early October, unless set_day() has been told a date
static var moon_decl := 9.0
static var moon_lag := 152.0          ## degrees the moon trails the sun: a bright waxing moon, up from dusk
static var star_turn := 0.0           ## the same stars rise four minutes earlier every day

## Endless play: sun, moon and stars of this day (a number with a fraction, sim/almanac.gd). NAN = the evening all other shifts share.
static func set_day(day: float) -> void:
	var on := not is_nan(day); sun_decl = Almanac.sun_decl(day) if on else -4.6; moon_decl = Almanac.moon_decl(day) if on else 9.0; moon_lag = Almanac.moon_lag(day) if on else 152.0
	star_turn = fposmod((day - Almanac.FIRST_DAY) * 0.98565, 360.0) if on else 0.0
const RE := 6371000.0
const B_RAY := Vector3(5.802e-6, 13.558e-6, 33.1e-6)
const B_OZO := Vector3(0.650e-6, 1.881e-6, 0.085e-6)
const B_MIE := 3.996e-6

## Direction towards a body with a given declination and hour angle (degrees), world axes (+X east, +Z south).
static func body_dir(decl: float, hour_angle: float) -> Vector3:
	var d := deg_to_rad(decl); var h := deg_to_rad(hour_angle); var l := deg_to_rad(LAT)
	var up := sin(l) * sin(d) + cos(l) * cos(d) * cos(h)
	var north := cos(l) * sin(d) - sin(l) * cos(d) * cos(h)
	return Vector3(-cos(d) * sin(h), up, -north).normalized()

static func sun(hour: float) -> Vector3:
	return body_dir(sun_decl, (hour - SOLAR_NOON) * 15.0)

static func moon(hour: float) -> Vector3:
	return body_dir(moon_decl, (hour - SOLAR_NOON) * 15.0 - moon_lag)

## Rotation that takes a world direction into the star field (turns once a day about the pole).
static func celestial(hour: float) -> Basis:
	return Basis(body_dir(90.0, 0.0), deg_to_rad(hour * 15.041 + 40.0 + star_turn))

static func _chapman(x: float, h: float, cz: float) -> float:
	var c := sqrt(x + h)
	if cz >= 0.0: return c / (c * cz + 1.0) * exp(-h)
	var x0 := sqrt(maxf(0.0, 1.0 - cz * cz)) * (x + h)
	return minf(2.0 * sqrt(x0) * exp(minf(x - x0, 40.0)) - c / (1.0 - c * cz) * exp(-h), 1e6)

static func tau_light(h: float, cz: float, turb: float) -> Vector3:
	var tr := 8000.0 * _chapman(RE / 8000.0, h / 8000.0, cz)
	var tm := 1200.0 * _chapman(RE / 1200.0, h / 1200.0, cz)
	var s := (RE + h) / (RE + 25000.0)
	var oz := 15000.0 / sqrt(maxf(0.02, 1.0 - s * s * (1.0 - cz * cz))) * smoothstep(40000.0, 10000.0, h)
	return B_RAY * tr + Vector3.ONE * (B_MIE * 1.11 * turb * tm) + B_OZO * oz

static func _exp3(v: Vector3) -> Vector3:
	return Vector3(exp(-v.x), exp(-v.y), exp(-v.z))

## Share of light that survives the air on the way from a body at elevation sin = cz to height h.
static func transmittance(h: float, cz: float, turb: float) -> Vector3:
	return _exp3(tau_light(h, cz, turb))

static func _hg(c: float, g: float) -> float:
	var g2 := g * g
	return (1.0 - g2) / (12.566 * pow(maxf(1e-4, 1.0 + g2 - 2.0 * g * c), 1.5))

static func scatter(rd: Vector3, ld: Vector3, turb: float, n := 10) -> Vector3:
	rd.y = maxf(rd.y, 0.0005); rd = rd.normalized()
	var r0 := RE + 60.0
	var b := r0 * rd.y
	var tmax := -b + sqrt(b * b + (RE + 90000.0) * (RE + 90000.0) - r0 * r0)
	var mu := rd.dot(ld)
	var pr := 0.0596831 * (1.0 + mu * mu); var pm := _hg(mu, 0.78)
	var out := Vector3.ZERO; var tv := Vector3.ZERO; var t0 := 0.0
	for i in n:
		var f := float(i + 1) / n
		var t1 := tmax * f * f * f; var dt := t1 - t0; var t := (t0 + t1) * 0.5; t0 = t1
		var r := sqrt(r0 * r0 + t * t + 2.0 * r0 * t * rd.y); var h := r - RE
		var dr := exp(-h / 8000.0); var dm := exp(-h / 1200.0) * turb
		var cz := (r0 * ld.y + t * mu) / r
		var tl := tau_light(h, cz, turb)
		var dtau := (B_RAY * dr + Vector3.ONE * (B_MIE * 1.11 * dm) + B_OZO * maxf(0.0, 1.0 - absf(h - 25000.0) / 15000.0)) * dt
		var tr := _exp3(tv + dtau * 0.5)
		var sr := B_RAY * dr; var sm := Vector3.ONE * (B_MIE * dm)
		out += tr * dt * ((sr * pr + sm * pm) * _exp3(tl) + (sr + sm) * _exp3(tl * 0.08) * Vector3(0.022, 0.026, 0.034) * smoothstep(-0.12, 0.12, cz))
		tv += dtau
	return out
