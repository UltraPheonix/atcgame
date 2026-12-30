class_name Almanac
extends RefCounted
## The calendar and the sky's timetable: date, weekday, season, sunrise, sunset, moon. Only sums, no state.
## A day is a number (days since 1 January 1970). A moment is a number of clock hours: day * 24 + hour of the day ("abs hour").

const LAT := 47.0
const SOLAR_NOON := 12.5                 ## the clock says 12:30 when the sun stands highest
const TILT := 23.44
const MOON_MONTH := 29.530588
const DAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const SEASON_START := {"spring": [4, 14], "summer": [7, 6], "autumn": [10, 2], "winter": [1, 12]}      ## a good first day of each: [month, day]
const FIRST_DAY := 20728                 ## Friday 2 October 2026: where the clock starts when nobody chose a date

static func day_number(year: int, month: int, day: int) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": day, "hour": 0, "minute": 0, "second": 0}) / 86400)

## {year, month, day, weekday (0 = Sunday)}
static func date(day: int) -> Dictionary:
	return Time.get_date_dict_from_unix_time(day * 86400)

static func weekday(day: int) -> int: return posmod(day + 4, 7)
static func weekend(day: int) -> bool: return weekday(day) in [0, 6]

## "Friday 2 October", short: "Fri 2 Oct"
static func date_words(day: int, short := false) -> String:
	var d := date(day); var w: String = DAYS[weekday(day)]; var m: String = MONTHS[d.month - 1]
	return "%s %d %s" % [w.left(3) if short else w, d.day, m.left(3) if short else m]

static func of_year(day: int) -> int:
	return day - day_number(date(day).year, 1, 1)

static func season(day: int) -> String:
	return ["winter", "spring", "summer", "autumn"][(int(date(day).month) % 12) / 3]

## The day for {year, month, day}, for a season's name, for "" or for a number from a saved game.
static func start_day(what: Variant) -> int:
	if what is int or what is float: return int(what)
	if what is Dictionary: return day_number(int(what.get("year", 2026)), int(what.get("month", 10)), int(what.get("day", 2)))
	if SEASON_START.has(str(what)): return day_number(2027 if str(what) != "autumn" else 2026, SEASON_START[str(what)][0], SEASON_START[str(what)][1])
	return FIRST_DAY

# ------------------------------------------------------------------ sun
static func _sun_lon(day: float) -> float: return TAU * (fposmod(day - 79.6, 365.2422)) / 365.2422      # 0 at the spring equinox (days since 1970: 20 March)
## Height of the sun over the equator, degrees: +23 in June, -23 in December.
static func sun_decl(day: float) -> float: return rad_to_deg(asin(sin(deg_to_rad(TILT)) * sin(_sun_lon(day))))

static func _half_day(day: float) -> float:
	var l := deg_to_rad(LAT); var d := deg_to_rad(sun_decl(day))
	return rad_to_deg(acos(clampf((sin(deg_to_rad(-0.83)) - sin(l) * sin(d)) / (cos(l) * cos(d)), -1.0, 1.0))) / 15.0
static func sunrise(day: float) -> float: return SOLAR_NOON - _half_day(day)
static func sunset(day: float) -> float: return SOLAR_NOON + _half_day(day)

## Degrees of the sun over the horizon.
static func sun_alt(day: float, hour: float) -> float:
	var l := deg_to_rad(LAT); var d := deg_to_rad(sun_decl(day)); var h := deg_to_rad((hour - SOLAR_NOON) * 15.0)
	return rad_to_deg(asin(sin(l) * sin(d) + cos(l) * cos(d) * cos(h)))

## 0 in daylight .. 1 when lamps are all there is.
static func dark(day: float, hour: float) -> float: return clampf((1.5 - sun_alt(day, hour)) / 8.0, 0.0, 1.0)

# ------------------------------------------------------------------ moon
## Days since the last new moon, 0..29.5
static func moon_age(day: float) -> float: return fposmod(day - 10962.6, MOON_MONTH)
## How much of it shines, 0..1
static func moon_light(day: float) -> float: return 0.5 - 0.5 * cos(moon_age(day) / MOON_MONTH * TAU)
## Degrees it trails the sun on its way across the sky.
static func moon_lag(day: float) -> float: return moon_age(day) / MOON_MONTH * 360.0
static func moon_decl(day: float) -> float: return rad_to_deg(asin(sin(deg_to_rad(TILT)) * sin(_sun_lon(day) + deg_to_rad(moon_lag(day)))))
static func moon_words(day: float) -> String:
	return ["New moon", "Crescent moon", "Half moon", "Waxing moon", "Full moon", "Waning moon", "Half moon", "Old moon"][int(roundf(moon_age(day) / MOON_MONTH * 8.0)) % 8]
