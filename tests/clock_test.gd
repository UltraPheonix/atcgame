extends RefCounted
## The clock of the world: how fast it runs, date, sunrise and moon, and that every screen turns a moment into the same clock time.
## Then endless play with the real weather module: smooth, honest about when, limits in real minutes at every speed.

var f := []
func ok(c: bool, text: String) -> void: if not c and f.size() < 40: f.append(text)
func near(a: float, b: float, d: float, text: String) -> void: ok(absf(a - b) <= d, "%s: %.3f instead of %.3f" % [text, a, b])
func fresh(c := {}) -> void: Game.start_shift({"endless": true, "minutes": 0.0, "hour": 8.0, "seed": 5, "traffic": 0.1, "events": false, "dynamic_weather": true, "weather": "auto", "staffing": {}}.merged(c, true)); Settings.set("ptt_mode", false)
func wind_and_weather(sec: float, dt := 0.5) -> void:      # the clock, the weather and the ATIS, without a single aircraft
	var t := 0.0
	while t < sec: Sim._tick(dt); Sim.weather.step(dt); Sim.atis_mod.step(dt); t += dt

func run() -> Array:
	_calendar(); _speeds(); _words(); _ordinary(); _weather(); _turns(); _saved(); _causes(); Game.end_shift(); return f

func _calendar() -> void:
	var a := Almanac; ok(a.date(a.FIRST_DAY).month == 10 and a.weekday(a.FIRST_DAY) == 5 and a.date_words(a.FIRST_DAY) == "Friday 2 October", "the first day is " + a.date_words(a.FIRST_DAY))
	ok(a.day_number(2026, 10, 2) == a.FIRST_DAY and a.day_number(2028, 3, 1) - a.day_number(2028, 2, 28) == 2, "leap years are wrong"); ok(a.season(a.start_day("winter")) == "winter" and a.season(a.start_day("summer")) == "summer" and a.season(a.start_day("spring")) == "spring", "the seasons are mixed up")
	var jun := a.day_number(2027, 6, 21); var dec := a.day_number(2026, 12, 21); var mar := a.day_number(2027, 3, 20)
	near(a.sunset(jun) - a.sunrise(jun), 15.9, 0.25, "longest day"); near(a.sunset(dec) - a.sunrise(dec), 8.5, 0.25, "shortest day"); near(a.sunset(mar) - a.sunrise(mar), 12.15, 0.15, "equinox")
	near(a.sun_alt(jun, a.SOLAR_NOON), 66.4, 0.5, "sun at noon in June"); near(a.sun_alt(dec, a.SOLAR_NOON), 19.6, 0.5, "sun at noon in December"); ok(a.dark(jun, 21.5) < a.dark(dec, 21.5) + 0.001 and a.dark(dec, 17.5) == 1.0 and a.dark(jun, 17.5) == 0.0, "June evenings are not brighter than December evenings")
	near(a.moon_light(a.day_number(2026, 1, 3) + 0.5), 1.0, 0.03, "full moon of 3 January 2026"); near(a.moon_light(a.day_number(2026, 8, 12) + 0.7), 0.0, 0.03, "new moon of 12 August 2026")
	print("  %s: sun %s to %s, %s" % [a.date_words(a.FIRST_DAY), UiKit.clock(a.sunrise(a.FIRST_DAY)), UiKit.clock(a.sunset(a.FIRST_DAY)), a.moon_words(a.FIRST_DAY).to_lower()])

func _speeds() -> void:
	fresh({"hour": 23.5, "date": {"year": 2026, "month": 12, "day": 31}}); ok(Sim.day_speed == 4.0, "endless play does not start at four times the speed"); near(Sim.clock_at(Sim.time + 900.0), 0.5, 0.001, "a quarter of an hour ahead")
	for i in 6000: Sim._tick(0.1)
	near(Sim.hour, 0.1667, 0.002, "after ten real minutes"); ok(Sim.date.year == 2027 and Sim.date.month == 1 and Sim.date.day == 1 and Sim.date.weekday == 5, "midnight of new year: %s" % Sim.date)
	near(Sim.clock_at(0.0), 23.5, 0.002, "the beginning, looked at from the next day"); var before: float = Sim.abs_at(300.0); var t1: float = Sim.time
	Sim.set_day_speed(8.0); near(Sim.abs_at(300.0), before, 0.0005, "the past moves when the speed changes"); for i in 3000: Sim._tick(0.1)
	near(Sim.abs_at(300.0), before, 0.0005, "the past moves after the speed has changed"); near(Sim.abs_at(t1), before + 300.0 * 4.0 / 3600.0, 0.001, "the moment of the change")
	Sim.set_day_speed(1.0); var h: float = Sim.now_h(); for i in 3600: Sim._tick(0.1)
	near(Sim.now_h() - h, 0.1, 0.001, "real time"); near(Sim.time_at(Sim.now_h() + 1.0) - Sim.time, 3600.0, 0.5, "seconds until the next hour"); near(Sim.abs_at(300.0), before, 0.0005, "the past moves after two changes")
	Sim.hour = 14.0; Sim._tick(0.1); near(Sim.clock_at(Sim.time), 14.0, 0.001, "the hour is set by hand"); near(Sim.abs_at(300.0), before, 0.0005, "the past moves when the hour is set by hand")

func _words() -> void:
	fresh({"hour": 9.0}); near(Sim.clock_at(Sim.time + 600.0), 9.667, 0.01, "ten minutes from now"); ok(PanelCommon.clock_at(Sim.time + 600.0) == "09:40", "the strips say %s" % PanelCommon.clock_at(Sim.time + 600.0))
	var l := AirportCommon.forecast(); ok(l.size() > 0, "no forecast in endless play"); for e in l: ok(e["in"] > 0.0 and e.words != "" and absf(fposmod(Sim.clock_at(Sim.time + e["in"]) - e.clock + 12.0, 24.0) - 12.0) < 0.02, "the forecast says %s and %s for the same thing" % [e["in"], e.clock])
	if l.size() > 0: print("  hotline: %s: %s" % [AirportCommon.when(l[0]), l[0].words]); ok(AirportCommon.when(l[0]).contains("at "), "the forecast has no clock time")
	var W: GDScript = load("res://panels/weather.gd"); var m: String = W.metar({"dir": 270.0, "kt": 9.0, "gust": 0.0}); ok(m.begins_with("KHDB 02"), "the report of 2 October says " + m)
	var r: Dictionary = Sim.report(); ok(r.has("clock_from") and absf(r.clock_from - 9.0) < 0.01, "the report does not know when the visit began")

## Scenarios, tutorial, career and tests: nothing of this may reach them.
func _ordinary() -> void:
	Game.start_shift({"hour": 9.0, "weather": "rain", "minutes": 30.0, "traffic": 0.1, "events": false, "dynamic_weather": false, "seed": 5}); ok(Sim.day_speed == 1.0 and Sim.weather.climate == null, "an ordinary shift has the endless clock"); ok(Sim.wx.precip == "rain" and is_equal_approx(Sim.wx.precip_rate, 0.55), "the chosen weather is not there")
	for i in 3000: Sim._tick(0.1); Sim.weather.step(0.1)
	near(Sim.hour, 9.0833, 0.001, "five minutes"); near(Sim.wx.precip_rate, 0.55, 0.001, "fixed weather moves"); ok(PanelCommon.clock_at(Sim.time + 600.0) == "09:15", "clock times are wrong: " + PanelCommon.clock_at(Sim.time + 600.0)); ok(Sim.weather.outlook().is_empty() and Sim.weather.cells().is_empty(), "fixed weather has a plan")
	Game.start_shift({"endless": true, "dynamic_weather": false, "minutes": 0.0, "hour": 9.0, "weather": "fog", "traffic": 0.1, "events": false}); ok(Sim.weather.climate == null and Sim.wx.vis_sm < 1.0, "weather that is switched off moves")

## Two days at every speed, seen in real seconds: what a person sees out of the window never jumps, and it still gets where the plan is.
func _weather() -> void:
	for sp in [1.0, 4.0, 8.0]:
		fresh({"day_speed": sp, "seed": 21, "hour": 5.0}); var wx: WeatherState = Sim.wx; var n := int((6.0 if sp == 1.0 else 48.0) * 3600.0 / sp / 0.5); var was := {}; var off := 0.0; var most := 0.0; var changes := 0; var sent := [0]; var stale := 0; var last_stale := false
		var cb := func(_w): sent[0] += 1
		Bus.weather_changed.connect(cb)
		for i in n:
			Sim._tick(0.5); Sim.weather.step(0.5); Sim.atis_mod.step(0.5)
			if i % 120 == 0: # a minute
				var q: Dictionary = Sim.weather.target
				if not was.is_empty():
					ok(absf(wx.temp_c - was.t) <= 2.1, "%.0fx: %.1f degrees in a minute" % [sp, wx.temp_c - was.t]); ok(absf(log(wx.vis_sm / was.v)) < 1.1, "%.0fx: visibility %.1f to %.1f in a minute" % [sp, was.v, wx.vis_sm]); ok(absf(wx.cover - was.c) < 0.7, "%.0fx: cloud %.2f to %.2f in a minute" % [sp, was.c, wx.cover]); ok(absf(wx.altimeter - was.p) < 0.032, "%.0fx: pressure" % sp)
				ok(wx.dew_c <= wx.temp_c + 0.001 and wx.wetness >= 0.0 and wx.wetness <= 1.0 and wx.snow_mm >= 0.0, "%.0fx: impossible weather" % sp); if wx.precip != "none": ok(wx.cover > 0.6, "%.0fx: rain from %.2f cloud" % [sp, wx.cover])
				off += absf(wx.temp_c - q.temp); most = maxf(most, absf(wx.temp_c - q.temp)); changes += 1; was = {"t": wx.temp_c, "v": wx.vis_sm, "c": wx.cover, "p": wx.altimeter}
				if Sim.atis.stale and not last_stale: stale += 1; Sim.publish_atis()
				last_stale = Sim.atis.stale
		Bus.weather_changed.disconnect(cb); print("  %.0fx: %.1f real hours, temperature %.2f behind the plan (at most %.1f), %d messages, a new ATIS every %.0f real minutes" % [sp, n * 0.5 / 3600.0, off / changes, most, sent[0], n * 0.5 / 60.0 / maxi(stale, 1)])
		ok(off / changes < 0.6, "%.0fx: the weather stays behind its plan" % sp); ok(n * 0.5 / 60.0 / maxi(stale, 1) > 4.0, "%.0fx: the ATIS is out of date every %.1f minutes" % [sp, n * 0.5 / 60.0 / maxi(stale, 1)])

## The runways turn at most about every 25 real minutes, even when the clock runs eight times as fast.
func _turns() -> void:
	var gaps := []
	for sd in 6:
		fresh({"day_speed": 8.0, "seed": 300 + sd, "hour": 6.0}); var last := -1e9; var flow: String = Sim.rwy_config.flow
		for i in int(72.0 * 3600.0 / 8.0 / 1.0):
			Sim._tick(1.0); Sim.weather.step(1.0); var want: String = Sim.weather.preferred_flow(flow)
			if want != flow: flow = want; if last > 0.0: gaps.append((Sim.time - last) / 60.0)
			if want == flow and Sim.weather.preferred_flow(flow) == flow and last < 0.0 and flow != Sim.rwy_config.flow: last = Sim.time
			elif flow != Sim.rwy_config.flow: last = Sim.time; Sim.rwy_config = Sim._config_for(flow)
	gaps.sort(); print("  runway changes at 8 times the speed, real minutes apart: ", gaps.map(func(x): return roundi(x))); ok(gaps.size() > 3 and gaps[0] > 24.0, "the runways turn after only %.0f minutes" % (gaps[0] if gaps.size() > 0 else 0.0))

func _saved() -> void:
	fresh({"seed": 9, "weather": "storm", "hour": 15.0}); wind_and_weather(1800.0); var s: Dictionary = JSON.parse_string(JSON.stringify(Sim.weather.save())); var q: Dictionary = Sim.weather.target.duplicate(); var date := Sim.date.duplicate(); var hour: float = Sim.hour; var want: Dictionary = Sim.weather.climate.at(Sim.now_h() + 14.0)
	fresh({"seed": 1234, "weather": "clear", "hour": hour, "date": date, "weather_state": s}); var t: Dictionary = Sim.weather.target; near(t.temp, q.temp, 0.05, "temperature after loading"); near(t.p, q.p, 0.003, "pressure after loading"); near(t.kt, q.kt, 0.3, "wind after loading")
	near(Sim.weather.climate.at(Sim.now_h() + 14.0).temp, want.temp, 0.01, "tomorrow after loading")
	for broken in [{"seed": 1.0}, {"seed": 1.0, "mark": {}}, {"seed": "x", "mark": s.mark}, {"seed": 1.0, "mark": s.mark.merged({"h": 1e12}, true)}, {"seed": 1.0, "mark": s.mark.merged({"key": {"p": "wet"}}, true)}]:
		fresh({"weather": "fair", "hour": 10.0, "date": date, "weather_state": broken}); ok(Sim.weather.climate != null and Sim.wx.vis_sm > 3.0 and not is_nan(Sim.wx.temp_c), "a damaged weather file is not replaced: %s" % str(broken).left(60))
	fresh({"weather": "fair", "hour": 7.0, "date": Almanac.date(Almanac.start_day(date) + 2), "weather_state": s}); ok(Sim.weather.climate.seed_ == int(s.seed), "coming back after two days starts another weather")

## The cause of a day comes true: what the weather office says in the morning is what happens, give or take an hour and a half.
func _causes() -> void:
	var n := {}
	for q in [["autumn", 4], ["winter", 2], ["summer", 3], ["winter", 6]]:
		fresh({"season": q[0], "seed": q[1], "hour": 4.0}); var c: Climate = Sim.weather.climate; var d0: int = Sim.day_no
		for d in 14:
			var now := (d0 + d) * 24.0 + 4.0; c.ensure(now); var w := c.day_cause(d0 + d, now); if w.is_empty(): continue
			n[w.id] = n.get(w.id, 0) + 1; ok(w.from < w.to and w.brief != "" and not w.brief.contains("%") and w.plan != "", "a cause without words: %s" % w); var said := float(w.brief.get_slice(":", 0).right(2)) + float(w.brief.get_slice(":", 1).left(2)) / 60.0; var seen := false; var h: float = (d0 + d) * 24.0 + said - 2.0
			while h < (d0 + d) * 24.0 + said + 2.5:
				var x := c.at(h); match w.id:
					"front": seen = seen or x.front < 0.1
					"snow": seen = seen or x.precip == "snow"
					"storms": seen = seen or x.thunder
					"fog": seen = seen or x.vis < 1.5 and c.at(h + 1.0).vis > 1.5
				h += 0.1
			ok(seen, "%s on day %d does not come true: %s" % [w.id, d, w.brief]); if n[w.id] == 1: print("  %s: %s %s" % [w.name, w.brief, w.plan])
	print("  weather causes in eight weeks: ", n); ok(n.size() == 4, "not every kind of weather day was the cause of a day: %s" % n)
