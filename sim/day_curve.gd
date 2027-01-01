class_name DayCurve
extends RefCounted
## How much traffic, and which kind, at every hour of every weekday of the endless airport (cfg.endless). 1.0 is the average between six in the
## morning and ten at night; the player's traffic level multiplies it and never changes the shape. Hours are clock hours, rates are real hours:
## when the day runs four times as fast, the dawn wave is shorter but just as dense.
## sim/traffic.gd asks: demand(), after(), kind(), leave_at(), fleet(). Everything is off in ordinary shifts: on(cfg) is false.

const P := Aircraft.Phase
## landings and takeoffs at 0, 1, 2 ... 23 o'clock on a working day
const LAND := [0.34, 0.30, 0.26, 0.22, 0.24, 0.45, 0.75, 1.05, 1.15, 0.95, 0.75, 0.90, 1.25, 1.15, 0.80, 0.85, 1.12, 1.32, 1.36, 1.22, 1.00, 0.85, 0.60, 0.42]
const LEAVE := [0.16, 0.12, 0.14, 0.24, 0.34, 0.60, 1.25, 1.45, 1.28, 0.90, 0.80, 0.90, 1.12, 1.25, 0.85, 0.85, 1.15, 1.30, 1.28, 1.05, 0.75, 0.50, 0.32, 0.20]
const NAMES := [[5.5, "Dawn wave"], [9.3, "Quiet late morning"], [11.5, "Noon wave"], [14.0, "Slack hours"], [15.7, "Evening wave"], [20.2, "Last arrivals"], [22.5, "Night"]]
const WAVE := 0.16                       ## the banks about 45 minutes apart that ride on the big curve
const NIGHT := [22.0, 5.4]               ## no passenger flight leaves in between: it stays until morning
const FIELD_MAX := 68.0                  ## movements an hour: what two runways and their crews can take
const LEAST := 4.0                       ## landings an hour at which the quietest night still has something to watch

static func on(cfg: Variant) -> bool: return cfg is Dictionary and bool(cfg.get("endless", false)) and not cfg.get("attract", false)
static func on_sim(sim) -> bool: return on(sim.cfg if "cfg" in sim else null)

# ------------------------------------------------------------------ the clock
static func speed(sim) -> float:
	var v: Variant = sim.get("day_speed"); return maxf(float(v), 0.1) if v != null else 1.0

## [clock hour, weekday 0 = Sunday] at a moment of the simulation, also in the future.
static func moment(sim, t: float) -> Array:
	var ahead: float = (t - sim.time) * speed(sim) / 3600.0; var h: float = float(sim.hour) + ahead
	return [fposmod(sim.clock_at(t), 24.0) if sim.has_method("clock_at") else fposmod(h, 24.0), posmod(weekday(sim) + floori(h / 24.0), 7)]

static func weekday(sim) -> int:
	var d: Variant = sim.get("date"); if not d is Dictionary or d.is_empty(): d = sim.cfg.get("date", {})
	return weekday_of(d)

static func weekday_of(d: Variant) -> int:
	if not d is Dictionary or not d.has("year"): return 3
	return int(Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict({"year": int(d.year), "month": int(d.get("month", 1)), "day": int(d.get("day", 1)), "hour": 12, "minute": 0, "second": 0})).weekday)

# ------------------------------------------------------------------ the shape
static func _at(l: Array, h: float) -> float:
	h = fposmod(h - 0.5, 24.0); var i := int(h); return lerpf(l[i], l[(i + 1) % 24], h - i)

## Saturdays are slack after lunch, Sundays start late and bring everybody home in the evening.
static func day_factor(wd: int, h: float) -> float:
	if h < 5.0: return 0.75 if wd in [0, 1] else 1.0              # the parcels of a weekend are few
	match wd:
		6: return lerpf(1.0, 0.68, smoothstep(11.0, 14.0, h))
		0: return lerpf(0.62, 1.16, smoothstep(9.0, 15.5, h))
		1: return 1.04
		5: return lerpf(1.0, 1.14, smoothstep(12.0, 15.0, h))
	return 0.97

## Landings or takeoffs at this hour, 1 = average.
static func share(h: float, wd: int, landings: bool) -> float: return _at(LAND if landings else LEAVE, h) * day_factor(wd, h)
## Both together: what a person in the tower feels.
static func busy(h: float, wd := 3) -> float: return 0.5 * (share(h, wd, true) + share(h, wd, false))

static func name_of(h: float) -> String:
	var out: String = NAMES[-1][1]
	for n in NAMES: if h >= n[0]: out = n[1]
	return out
static func words(h: float) -> String:
	var b := busy(h); return "Very quiet" if b < 0.35 else "Quiet" if b < 0.7 else "Steady" if b < 1.0 else "Busy" if b < 1.25 else "Rush"

# ------------------------------------------------------------------ for sim/traffic.gd
## What else makes a day busier or calmer: the cause of the day (life/), a night after an accident.
static func _cause(t: float) -> float: return Game.free.traffic_factor(t) if Game.free != null else 1.0

static func demand(tr, t: float, landings := true) -> float:
	var m := moment(tr.sim, t); var x: float = share(m[0], m[1], landings) * _cause(t) * (1.0 + WAVE * sin(t / 2700.0 * TAU + tr._bank_phase))
	return Firm.demand(m[0], clampf(x, (LEAST if landings else 1.6) / maxf(tr.rate * 0.5, 1.0), FIELD_MAX / maxf(tr.rate, 1.0)))

## The moment after t when `need` more flights are due (1 = one, on average).
static func after(tr, t: float, need: float, landings := true) -> float:
	var left := need
	for i in 500:
		var k: float = tr.rate * 0.5 * demand(tr, t, landings) * 20.0 / 3600.0
		if k >= left: return t + 20.0 * left / k
		left -= k; t += 20.0
	return t

static func is_night(h: float) -> bool: return h >= NIGHT[0] or h < NIGHT[1]

## Which kind of flight is due at t: heavy cargo and the mail plane at night, light aircraft on fine days.
static func kind(tr, t: float) -> Dictionary:
	if Firm.live(): return Places.kind(Firm.it.co, tr.rng, moment(tr.sim, t)[0])
	var m := moment(tr.sim, t); var h: float = m[0]; var r: float = tr.rng.randf(); var weekend: bool = m[1] in [0, 6]
	if h >= 4.0 and h < 5.6 and Game.free != null and Game.free.mail_due(t): return {"cargo": true, "type": "AT76", "airline": "NVC"}
	if h >= 23.0 or h < 5.0: return {"cargo": true, "sizes": [4]} if r < 0.72 else {}
	var life: Variant = tr.get("life"); var mix: Dictionary = life.mix() if life != null and life.has_method("mix") else {}
	if not mix.is_empty() and tr.has_method("_day_kind"): return tr._day_kind(mix)
	if r < 0.05: return {"cargo": true}
	var wx: WeatherState = tr.sim.wx; var fine: bool = wx.vis_sm >= 5.0 and wx.ceiling_ft > 2500.0 and wx.wind_kt < 20.0 and h > maxf(8.0, Almanac.sunrise(tr.sim.day_no) + 0.5) and h < minf(19.0, Almanac.sunset(tr.sim.day_no) - 1.0)
	if r < 0.05 + (0.13 if weekend else 0.06) * float(fine) and tr.sim.time - tr._last_ga > 700.0 and share(h, m[1], true) < 1.2: return {"ga": true, "light": 0.65 if weekend else 0.35}
	return {}

## An aircraft that would leave in the night stays on its stand and goes with the dawn wave. Cargo leaves again before morning.
static func leave_at(tr, ac: Aircraft, t: float) -> float:
	if not on_sim(tr.sim) or tr._is_cargo(ac) or not is_night(moment(tr.sim, t)[0]): return t
	var stay := 0
	for a in tr.sim.aircraft: if a.phase == P.PARKED and a.sched_time > t: stay += 1
	return t if stay > Airport.stands.size() * 0.55 else morning(tr, t)

## Somewhere in the next dawn wave, most of it between six and half past eight.
static func morning(tr, t: float) -> float:
	var h: float = moment(tr.sim, t)[0]; var six := t + fposmod(5.7 - h, 24.0) * 3600.0 / speed(tr.sim)
	return six + (tr.rng.randf() + tr.rng.randf()) * 0.5 * 3.0 * 3600.0 / speed(tr.sim)

## The aircraft on the stands when somebody walks in: a full apron at night, and each one leaves when its hour has come.
static func fleet(tr) -> void:
	var now: Array = moment(tr.sim, tr.sim.time); var night := is_night(now[0]); var size: float = tr.rate * 0.5
	var count := clampi(roundi(size * (0.62 if not night else 0.8)), 6 if night else 4, 19); var t: float = tr.sim.time + 60.0
	for i in count:
		var at := moment(tr.sim, t); var opts := {}
		if Firm.live(): opts = kind(tr, t)
		elif at[0] >= 23.0 or at[0] < 5.0: opts = {"cargo": true}
		elif i > 2: opts = kind(tr, t)
		if opts.has("airline") and not Firm.live(): opts = {}
		var ac: Aircraft = tr.add_departure(opts.merged({"clean": i < 2}), 0.0)
		if ac == null: continue
		ac.sched_time = t; ac.tags.call_at = maxf(tr.sim.time + tr.rng.randf_range(4.0, 14.0) + i * 22.0, t - tr.CALL_AHEAD * tr.rng.randf_range(0.8, 1.2))
		t = maxf(t + 80.0, after(tr, t, tr.rng.randf_range(0.6, 1.25), false))
	if not night or Firm.live(): return
	for i in clampi(roundi(size * 2.4 / speed(tr.sim)), 4, 14):                       # and those that sleep here until the dawn wave
		tr.add_departure({}, tr._dep_slot(morning(tr, tr.sim.time)))
