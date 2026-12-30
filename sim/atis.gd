class_name AtisBuilder
extends RefCounted
## Automatic terminal information: writes the broadcast from the current weather and runways, knows when it is out of date.

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const UTC_OFFSET := 4            ## local time + 4 h = Zulu

var sim
var issued := {}                 ## what the current broadcast says (compared against reality)
var stale_since := -1.0
var stale_why := ""
var notices: Array = []          ## extra lines, e.g. "Runway 09L/27R closed" ({key, text, spoken})
var _chk := 0.0

func setup(s) -> void:
	sim = s
	var cfg: Dictionary = sim.cfg if "cfg" in sim else {}
	notices = []
	publish(LETTERS[posmod(hash("atis%d" % int(cfg.get("seed", 1))), 26)])

func step(dt: float) -> void:
	_chk -= dt
	if _chk > 0.0: return
	_chk = 3.0
	stale_why = _difference()
	var was: bool = sim.atis.get("stale", false)
	sim.atis.stale = stale_why != ""
	if sim.atis.stale and not was: stale_since = sim.time

func letter_word(l: String) -> String:
	return FlightPlans.PHONETIC.get(l, l)

func next_letter() -> String:
	return LETTERS[(LETTERS.find(sim.atis.get("letter", "A")) + 1) % 26]

## Broadcasts current conditions. Without a letter the next one is used.
func publish(letter := "") -> Dictionary:
	if letter == "": letter = next_letter()
	issued = _snapshot()
	sim.atis.letter = letter
	sim.atis.text = build_text(letter)
	sim.atis.spoken = build_spoken(letter)
	sim.atis.stale = false; sim.atis.time = sim.time
	stale_since = -1.0; stale_why = ""
	Bus.atis_changed.emit(letter, sim.atis.text)
	return sim.atis

func add_notice(key: String, text: String, spoken := "") -> void:
	remove_notice(key); notices.append({"key": key, "text": text, "spoken": spoken if spoken != "" else text})

func remove_notice(key: String) -> void:
	notices = notices.filter(func(n): return n.key != key)

# ------------------------------------------------------------------ content
func _wind() -> Array: # [dir, kt, gust] as a two-minute average
	var w = sim.get("weather")
	if w is WeatherModel: return [w.mean_dir, w.mean_kt, w.mean_gust]
	return [sim.wx.wind_dir, sim.wx.wind_kt, sim.wx.gust_kt]

func _snapshot() -> Dictionary:
	var w := _wind(); var wx: WeatherState = sim.wx
	return {"dir": w[0], "kt": w[1], "gust": w[2], "vis": wx.vis_sm, "ceil": wx.ceiling_ft if wx.cover >= 0.55 else 99999.0, "precip": wx.precip, "thunder": wx.thunder,
		"alt": wx.altimeter, "arr": sim.rwy_config.arr.duplicate(), "dep": sim.rwy_config.dep.duplicate(), "notes": notices.map(func(n): return n.key), "time": sim.time}

func _difference() -> String:
	if issued.is_empty(): return "No broadcast yet"
	var n := _snapshot(); var o := issued
	if n.arr != o.arr or n.dep != o.dep: return "Runways in use have changed"
	if n.notes != o.notes: return "Airfield notices have changed"
	if maxf(n.kt, o.kt) >= 6.0 and absf(Units.turn(o.dir, n.dir)) >= 30.0: return "The wind has shifted"
	if absf(n.kt - o.kt) >= 6.0: return "The wind speed has changed"
	if (n.gust > 0.0) != (o.gust > 0.0): return "Gusts have started or stopped"
	if _vis_cat(n.vis) != _vis_cat(o.vis) and maxf(n.vis, o.vis) / minf(n.vis, o.vis) > 1.25: return "The visibility has changed"
	if _ceil_cat(n.ceil) != _ceil_cat(o.ceil) and absf(n.ceil - o.ceil) > 150.0: return "The ceiling has changed"
	if n.precip != o.precip: return "%s has started or stopped" % ("Snow" if "snow" in [n.precip, o.precip] else "Rain")
	if n.thunder != o.thunder: return "Thunderstorm activity has changed"
	var endless: bool = "climate" in sim.get("weather") and sim.weather.climate != null if sim.get("weather") != null else false      # there the clock runs fast, and the crews still need their time
	if absf(n.alt - o.alt) >= (0.06 if endless else 0.03): return "The altimeter setting has changed"
	if n.time - o.time > (1500.0 if endless else 3600.0): return "The hourly observation is due"
	return ""

func _vis_cat(v: float) -> int:
	var i := 0
	for lim in [0.5, 1.0, 2.0, 3.0, 5.0]: i += int(v >= lim)
	return i

func _ceil_cat(c: float) -> int:
	var i := 0
	for lim in [250.0, 500.0, 1000.0, 1500.0, 2000.0, 3000.0]: i += int(c >= lim)
	return i

func zulu() -> String:
	var m := int(fposmod(sim.hour + UTC_OFFSET, 24.0) * 60.0)
	return "%02d%02d" % [m / 60, m % 60]

func _vis_text(v: float) -> Array: # [text, spoken]
	if v >= 9.5: return ["10", "one zero"]
	if v >= 2.75: return [str(roundi(v)), FlightPlans.say_chars(str(roundi(v)))]
	var q := maxi(1, roundi(v * 4.0))
	var whole := q / 4; var frac: String = ["", "1/4", "1/2", "3/4"][q % 4]
	var fs: String = ["", "one quarter", "one half", "three quarters"][q % 4]
	var t := (str(whole) if whole > 0 else "") + (" " if whole > 0 and frac != "" else "") + frac
	var s: String = (FlightPlans.ONES[whole] if whole > 0 else "") + (" and " if whole > 0 and frac != "" else "") + fs
	return [t, s]

static func say_altitude(ft: int) -> String:
	var th := ft / 1000; var h := (ft % 1000) / 100
	var out := ""
	if th > 0: out = (FlightPlans.say_chars(str(th)) + " thousand")
	if h > 0: out += (" " if out != "" else "") + ("niner" if h == 9 else FlightPlans.ONES[h]) + " hundred"
	return out if out != "" else "zero"

func _sky() -> Array: # [text, spoken]
	var wx: WeatherState = sim.wx
	var base := minf(wx.ceiling_ft, 25000.0)
	var b := int(snappedf(base, 100.0 if base < 5000.0 else 1000.0)); b = maxi(b, 100)
	var hi := mini(b * 2 + 1500, 25000); hi = int(snappedf(hi, 500.0 if hi < 10000 else 1000.0))
	if wx.cover < 0.15: return ["SKY CLEAR", "Sky clear"]
	if wx.cover < 0.3: return ["FEW CLOUDS AT %d" % mini(hi, 25000), "Few clouds at " + say_altitude(mini(hi, 25000))]
	if wx.cover < 0.55: return ["%d SCATTERED" % b, say_altitude(b) + " scattered"]
	var cov := "OVERCAST" if wx.cover >= 0.88 else "BROKEN"
	return ["CEILING %d %s" % [b, cov], "Ceiling %s %s" % [say_altitude(b), cov.to_lower()]]

func _weather_words() -> String:
	var wx: WeatherState = sim.wx
	var out := []
	if wx.thunder: out.append("thunderstorm")
	if wx.precip != "none": out.append(("light " if wx.precip_rate < 0.35 else "heavy " if wx.precip_rate > 0.75 else "") + wx.precip)
	if wx.vis_sm < 0.65: out.append("fog")
	elif wx.vis_sm < 5.5 and wx.precip == "none": out.append("mist")
	return ", ".join(out)

func _rwy_say(id: String) -> String:
	return FlightPlans.say_chars(id.substr(0, 2)) + (" left" if id.ends_with("L") else " right")

func _runways() -> Array:
	var arr: Array = sim.rwy_config.arr; var dep: Array = sim.rwy_config.dep
	var vis: bool = sim.wx.is_vmc() and sim.wx.ceiling_ft >= 2500.0 and sim.wx.vis_sm >= 5.0
	var t := ""; var s := ""
	if arr.is_empty(): t = "NO ARRIVALS."; s = "The airport is not accepting arrivals."
	else:
		t = "ILS%s RWY %s APCH IN USE." % [" OR VISUAL" if vis else "", " AND RWY ".join(arr)]
		s = "I L S %srunway %s approach in use." % ["or visual " if vis else "", " and runway ".join(arr.map(_rwy_say))]
	if dep.is_empty(): t += " NO DEPARTURES."; s += " Departures are stopped."
	else:
		t += " DEPG RWY %s." % " AND RWY ".join(dep); s += " Departing runway %s." % " and runway ".join(dep.map(_rwy_say))
	return [t, s]

func build_text(letter: String) -> String:
	var w := _wind(); var wx: WeatherState = sim.wx
	var wind := "CALM" if w[1] < 2.5 else "%s AT %d%s" % [Units.hdg3(snappedf(w[0], 10.0)), roundi(w[1]), " GUSTS %d" % roundi(w[2]) if w[2] > 0.0 else ""]
	var ww := _weather_words()
	var p := ["%s INFORMATION %s." % [Airport.NAME.to_upper(), letter_word(letter).to_upper()], zulu() + " ZULU.", "WIND %s." % wind,
		"VISIBILITY %s%s." % [_vis_text(wx.vis_sm)[0], (", " + ww.to_upper()) if ww != "" else ""]]
	if wx.rvr_ft < 6000.0: p.append("RUNWAY %s RVR %d." % [sim.rwy_config.arr[0] if not sim.rwy_config.arr.is_empty() else "27R", int(wx.rvr_ft)])
	p.append(_sky()[0] + ".")
	p.append("TEMPERATURE %d, DEW POINT %d." % [roundi(wx.temp_c), roundi(minf(wx.dew_c, wx.temp_c))])
	p.append("ALTIMETER %.2f." % wx.altimeter)
	p.append(_runways()[0])
	for n in _all_notices(): p.append(n[0].to_upper() + ("" if n[0].ends_with(".") else "."))
	p.append("ADVISE ON INITIAL CONTACT YOU HAVE INFORMATION %s." % letter_word(letter).to_upper())
	return " ".join(p)

func build_spoken(letter: String) -> String:
	var w := _wind(); var wx: WeatherState = sim.wx
	var wind := "calm" if w[1] < 2.5 else "%s at %s%s" % [FlightPlans.say_chars(Units.hdg3(snappedf(w[0], 10.0))), FlightPlans.say_chars(str(roundi(w[1]))), ", gusts " + FlightPlans.say_chars(str(roundi(w[2]))) if w[2] > 0.0 else ""]
	var ww := _weather_words()
	var word := letter_word(letter)
	var p := ["%s, information %s." % [Airport.NAME, word], FlightPlans.say_chars(zulu()) + " zulu.", "Wind %s." % wind,
		"Visibility %s%s." % [_vis_text(wx.vis_sm)[1], (", " + ww) if ww != "" else ""]]
	if wx.rvr_ft < 6000.0: p.append("Runway %s R V R %s." % [_rwy_say(sim.rwy_config.arr[0] if not sim.rwy_config.arr.is_empty() else "27R"), say_altitude(int(wx.rvr_ft))])
	p.append(_sky()[1] + ".")
	p.append("Temperature %s, dew point %s." % [_say_temp(wx.temp_c), _say_temp(minf(wx.dew_c, wx.temp_c))])
	p.append("Altimeter %s." % FlightPlans.say_chars(("%.2f" % wx.altimeter).replace(".", "")))
	p.append(_runways()[1])
	for n in _all_notices(): p.append(n[1] + ("" if n[1].ends_with(".") else "."))
	p.append("Advise on initial contact you have information %s." % word)
	return " ".join(p)

func _say_temp(c: float) -> String:
	var n := roundi(c)
	return ("minus " if n < 0 else "") + FlightPlans.say_chars(str(absi(n)))

func _all_notices() -> Array:
	var out := []
	for n in notices: out.append([n.text, n.spoken])
	if sim.wx.thunder: out.append(["Thunderstorms in the vicinity. Low level wind shear advisories in effect", "Thunderstorms in the vicinity. Low level wind shear advisories are in effect"])
	if sim.wx.precip == "snow" or sim.wx.temp_c < 0.5 and sim.wx.wetness > 0.6: out.append(["Snow and ice on runways and taxiways. Braking action advisories in effect", "Snow and ice on runways and taxiways. Braking action advisories are in effect"])
	elif sim.wx.wetness > 0.6: out.append(["Runways wet. Braking action advisories in effect", "Runways are wet. Braking action advisories are in effect"])
	if sim.wx.rvr_ft < 2600.0: out.append(["Low visibility procedures in effect. Expect progressive taxi", "Low visibility procedures are in effect"])
	out.append(["Read back all runway hold short instructions", "Read back all runway hold short instructions"])
	return out

func report() -> Dictionary:
	return {}
