extends RefCounted
## The weather of endless play, without a single aircraft: 30 simulated days for several seeds and seasons.
## Physical limits, every kind of weather and how often, fog only when it can exist, no jumps, runway changes far enough apart, the forecast against the truth, save and restore.

const STEP := 0.05                       ## clock hours, 3 minutes
var f := []
func ok(c: bool, text: String) -> void: if not c and f.size() < 40: f.append(text)

func run() -> Array:
	var total := {}
	for q in [["autumn", 11], ["winter", 12], ["spring", 13], ["summer", 14], ["autumn", 25], ["summer", 26]]:
		var c := Climate.new(); var h0: float = Almanac.start_day(q[0]) * 24.0 + 6.0; c.start(q[1], h0, "auto"); var s := _month(c, h0, 30.0, "%s %d" % q); for k in s: total[k] = total.get(k, 0.0) + s[k]
	_often(total); _starts(); _forecast(); _save(); _kinds(); _speed(); return f

func _month(c: Climate, h0: float, days: float, name: String) -> Dictionary:
	var n := {"h": 0.0, "fog": 0.0, "fog_dawn": 0.0, "rain": 0.0, "snow": 0.0, "thunder": 0.0, "clear": 0.0, "cloud": 0.0, "gale": 0.0, "calm": 0.0, "low": 0.0, "turns": 0.0, "fronts": 0.0, "halo": 0.0, "halo_ok": 0.0, "days": days}
	var was := {}; var flow := ""; var flip := -99.0; var kinds := {}; var tmin := 99.0; var tmax := -99.0; var pmin := 99.0; var pmax := 0.0; var h := h0; var night := 0.0; var noon := 0.0; var nn := 0; var nd := 0; var fogs := 0
	while h < h0 + days * 24.0:
		c.ensure(h); var q := c.at(h); var hour := fposmod(h, 24.0); n.h += STEP; var kind: String = c.system_at(h).kind; kinds[kind] = kinds.get(kind, 0.0) + STEP
		for k in q: if q[k] is float and is_nan(q[k]): ok(false, "%s: %s is no number at %.2f" % [name, k, h])
		# limits
		ok(q.dew <= q.temp + 0.001, "%s: dew point over temperature at %.2f (%s)" % [name, h, kind]); ok(q.temp > -22.0 and q.temp < 38.0, "%s: %.1f degrees" % [name, q.temp]); ok(q.p > 28.7 and q.p < 30.9, "%s: pressure %.2f" % [name, q.p])
		ok(q.kt >= 0.0 and q.kt < 38.0 and q.gust < 58.0 and (q.gust == 0.0 or q.gust > q.kt + 4.0), "%s: wind %.0f gusts %.0f" % [name, q.kt, q.gust]); ok(q.vis >= 0.2 and q.vis <= 10.0 and q.ceil >= 100.0 and q.ceil < 14000.0 and q.cover >= 0.0 and q.cover <= 1.0, "%s: vis %.2f ceiling %d cover %.2f" % [name, q.vis, q.ceil, q.cover])
		# what belongs together
		if q.rate > 0.1: ok(q.cover > 0.75, "%s: rain out of a clear sky at %.2f, cover %.2f (%s)" % [name, h, q.cover, kind])
		if q.precip == "snow": ok(q.temp < 0.6, "%s: snow at %.1f degrees" % [name, q.temp])
		if q.precip == "rain": ok(q.temp > 0.4, "%s: rain at %.1f degrees" % [name, q.temp])
		if q.vis < 1.0 and q.precip == "none": ok(q.temp - q.dew < 0.8 and q.kt < 7.0, "%s: fog with %.1f degrees between temperature and dew point and %.0f knots at %.2f (%s)" % [name, q.temp - q.dew, q.kt, h, kind])
		if q.vis < 2.5: ok(q.fog > 0.05 or q.rate > 0.1 or q.temp - q.dew < 2.8, "%s: %.1f miles for no reason (%s)" % [name, q.vis, kind])
		if q.thunder: ok(q.temp > 1.0 or q.precip != "snow", "%s: a thunderstorm at %.1f degrees" % [name, q.temp])
		# no jumps: three clock minutes are 45 real seconds at the usual speed
		if not was.is_empty():
			ok(absf(q.temp - was.temp) < 0.75, "%s: temperature jumps %.2f at %.2f (%s)" % [name, q.temp - was.temp, h, kind]); ok(absf(q.p - was.p) < 0.03, "%s: pressure jumps %.3f" % [name, q.p - was.p]); ok(absf(log(q.vis / was.vis)) < 0.7, "%s: visibility jumps %.2f to %.2f at %.2f (%s)" % [name, was.vis, q.vis, h, kind])
			ok(absf(q.cover - was.cover) < 0.25, "%s: cloud jumps %.2f to %.2f (%s)" % [name, was.cover, q.cover, kind]); ok(absf(log(q.ceil / was.ceil)) < 0.7 or minf(q.cover, was.cover) < 0.5, "%s: ceiling jumps %d to %d (%s)" % [name, was.ceil, q.ceil, kind]); ok(absf(q.rate - was.rate) < 0.42, "%s: rain jumps %.2f to %.2f" % [name, was.rate, q.rate])
			var a: Vector2 = Vector2(sin(deg_to_rad(q.dir)), cos(deg_to_rad(q.dir))) * q.kt; var b: Vector2 = Vector2(sin(deg_to_rad(was.dir)), cos(deg_to_rad(was.dir))) * was.kt; ok(a.distance_to(b) < 6.5, "%s: wind jumps %.1f knots at %.2f (%s)" % [name, a.distance_to(b), h, kind])
		# the runway direction this wind asks for
		var x: float = -cos(deg_to_rad(q.dir - 270.0)) * q.kt
		if flow == "": flow = "EAST" if x > 0.0 else "WEST"
		if (x > 5.0 and flow == "WEST") or (x < -5.0 and flow == "EAST"):
			flow = "EAST" if flow == "WEST" else "WEST"; n.turns += 1.0; ok(h - flip >= Climate.MIN_TURN - 0.1, "%s: the runways turn twice within %.1f hours at %.2f (%s)" % [name, h - flip, h, kind])
			flip = h
		if q.fog > 0.4 and q.vis < 1.0: n.fog += STEP; if hour > 1.0 and hour < 11.0: n.fog_dawn += STEP
		if q.fog > 0.5 and was.get("fog", 0.0) <= 0.5: fogs += 1
		if q.precip == "rain": n.rain += STEP
		if q.precip == "snow": n.snow += STEP
		if q.thunder: n.thunder += STEP
		if q.cover < 0.3 and q.vis > 7.0: n.clear += STEP
		if q.cover > 0.85: n.cloud += STEP
		if q.gust > 25.0: n.gale += STEP
		if q.kt < 4.0: n.calm += STEP
		if q.cover > 0.6 and q.ceil < 1000.0: n.low += STEP
		if q.high > 0.7 and q.cover < 0.4: n.halo += STEP; if c.tendency(h) < -0.02: n.halo_ok += STEP
		if kind == "cold_front" and was.get("kind", "") != "cold_front": n.fronts += 1.0
		tmin = minf(tmin, q.temp); tmax = maxf(tmax, q.temp); pmin = minf(pmin, q.p); pmax = maxf(pmax, q.p)
		if hour > 2.0 and hour < 5.0: night += q.kt; nn += 1
		if hour > 13.0 and hour < 16.0: noon += q.kt; nd += 1
		was = q; was.kind = kind; h += STEP
	ok(noon / nd > night / nn * 1.12, "%s: nights are not calmer than afternoons: %.1f and %.1f knots" % [name, night / nn, noon / nd]); ok(n.fronts >= 3.0, "%s: only %d cold fronts in a month" % [name, n.fronts])
	var l := []; for k in kinds: l.append("%s %d" % [k, roundi(kinds[k])])
	print("  %-10s %4.0f to %3.0f C, %.2f to %.2f inHg, wind night %.1f noon %.1f | hours: rain %.0f snow %.0f fog %.1f (%d times) thunder %.1f clear %.0f low cloud %.0f | %d turns, %d fronts | %s" % [name, tmin, tmax, pmin, pmax, night / nn, noon / nd, n.rain, n.snow, n.fog, fogs, n.thunder, n.clear, n.low, n.turns, n.fronts, ", ".join(l)])
	return n

## Six months together: nothing is missing and nothing is everywhere.
func _often(n: Dictionary) -> void:
	var d: float = n.days; var share := func(k: String) -> float: return n[k] / n.h * 100.0
	print("  of all hours: rain %.0f %%, snow %.0f, fog %.1f, thunder %.1f, clear %.0f, closed cloud %.0f, gusts over 25 %.0f, calm %.0f, low cloud %.0f, runway turns a day %.2f, halo %.1f" % [share.call("rain"), share.call("snow"), share.call("fog"), share.call("thunder"), share.call("clear"), share.call("cloud"), share.call("gale"), share.call("calm"), share.call("low"), n.turns / d, share.call("halo")])
	for q in [["rain", 6.0, 24.0], ["snow", 0.7, 8.0], ["fog", 1.0, 8.0], ["thunder", 0.4, 6.0], ["clear", 20.0, 60.0], ["cloud", 18.0, 55.0], ["gale", 1.0, 20.0], ["calm", 6.0, 45.0], ["low", 2.0, 20.0], ["halo", 0.8, 12.0]]:
		var s: float = share.call(q[0]); ok(s >= q[1] and s <= q[2], "%s in %.1f %% of the hours, expected %.1f to %.1f" % [q[0], s, q[1], q[2]])
	ok(n.fog_dawn > n.fog * 0.5, "most fog should belong to the morning: %.0f of %.0f hours" % [n.fog_dawn, n.fog]); ok(n.turns / d > 0.6 and n.turns / d < 3.0, "%.2f runway changes a day" % (n.turns / d)); ok(n.halo_ok > n.halo * 0.6, "high cloud should come with falling pressure")

## "What weather to start with" is there at once, at any hour and in any season.
func _starts() -> void:
	for season in ["autumn", "winter", "summer"]: for hour in [2.0, 7.0, 13.0, 21.0]: for w in ["clear", "fair", "overcast", "rain", "fog", "storm", "snow"]:
		var c := Climate.new(); var h: float = Almanac.start_day(season) * 24.0 + hour; c.start(5 + int(hour), h, w); var q := c.at(h); var tag := "start with %s, %s at %d:00" % [w, season, hour]
		match w:
			"clear": ok(q.cover < 0.35 and q.vis > 6.0, "%s: cover %.2f vis %.1f" % [tag, q.cover, q.vis])
			"fair": ok(q.cover < 0.65 and q.vis > 6.0 and q.rate == 0.0, "%s: cover %.2f vis %.1f" % [tag, q.cover, q.vis])
			"overcast": ok(q.cover > 0.8 and q.rate < 0.3, "%s: cover %.2f" % [tag, q.cover])
			"rain": ok(q.rate > 0.15 and (q.precip == "rain" or season == "winter"), "%s: %s %.2f" % [tag, q.precip, q.rate])
			"fog": ok(q.vis < 1.5, "%s: vis %.2f, %.1f / %.1f, %.0f kt" % [tag, q.vis, q.temp, q.dew, q.kt])
			"storm": ok(c.at(h + 0.3).rate > 0.3 or q.rate > 0.3, "%s: no rain, %.2f" % [tag, q.rate])
			"snow": ok(q.precip == "snow", "%s: %s at %.1f" % [tag, q.precip, q.temp])

## Asked every six hours for three months: how often is it right about what (within an hour) and how wrong about when?
func _forecast() -> void:
	var hit := {}; var sharp := {}; var all := {}
	for season in ["autumn", "winter", "summer"]:
		var c := Climate.new(); var h0: float = Almanac.start_day(season) * 24.0; c.start(77, h0, "auto"); var now := h0
		while now < h0 + 30.0 * 24.0:
			c.ensure(now)
			for lead in [1.0, 3.0, 6.0, 12.0, 24.0]:
				var q := c.forecast(now, now + lead); var truth := [c.at(now + lead - 1.0), c.at(now + lead - 0.5), c.at(now + lead), c.at(now + lead + 0.5), c.at(now + lead + 1.0)]
				for k in [["rain", func(x): return x.rate > 0.1], ["fog", func(x): return x.vis < 1.0 and x.fog > 0.3], ["runway", func(x): return sin(deg_to_rad(x.dir)) * x.kt > 0.0], ["cloud", func(x): return x.cover > 0.6]]:
					var id := "%s %dh" % [k[0], lead]; var said: bool = k[1].call(q); if k[0] == "rain" and not said and q.showers > 0.4: said = true
					all[id] = all.get(id, 0) + 1; if truth.any(func(t): return k[1].call(t) == said) or (k[0] == "rain" and q.showers > 0.25): hit[id] = hit.get(id, 0) + 1
					if k[1].call(truth[2]) == said: sharp[id] = sharp.get(id, 0) + 1
			now += 6.0
	var words := []; for id in all: words.append("%s %d%%" % [id, roundi(100.0 * hit.get(id, 0) / all[id])]); ok(float(hit.get(id, 0)) / all[id] > 0.85, "forecast %s right only %d of %d times" % [id, hit.get(id, 0), all[id]])
	print("  forecast right within an hour: ", ", ".join(words))
	var exact := func(lead: String) -> float:
		var a := 0.0; var b := 0.0
		for id in all: if id.ends_with(" " + lead): a += sharp.get(id, 0); b += all[id]
		return 100.0 * a / b
	var far: float = exact.call("24h"); print("  right to the minute: 1 h ahead %.0f %%, 6 h %.0f, 12 h %.0f, 24 h %.0f" % [exact.call("1h"), exact.call("6h"), exact.call("12h"), far]); ok(far > 80.0 and far < 97.5 and exact.call("1h") > far, "the forecast makes too many or no mistakes: %.0f %% a day ahead" % far)
	var c2 := Climate.new(); var seen := []; var worst := 0.0; var sum := 0.0; var n := 0
	for sd in 40:
		c2.start(sd, 600000.0, "auto"); c2.plan_to(600150.0)
		for s in c2.systems: for e in s.cells: if e[7] == "front" and absf(e[1]) < 1.0 and e[0] > 600013.0:
			var from: float = e[0] - 12.0; var x := from + 8.0; while x < from + 16.0 and c2.forecast(from, x).front > 0.11: x += 0.05
			var d: float = x - e[0]; worst = maxf(worst, absf(d)); sum += absf(d); n += 1
	print("  a cold front asked for 12 hours before: on average %.1f h early or late, at worst %.1f h, %d fronts" % [sum / maxi(n, 1), worst, n])
	ok(n > 30 and sum / n < 0.9 and sum / n > 0.15 and worst < 2.2, "the time of a front is %.2f h wrong on average, at worst %.2f (%d fronts)" % [sum / maxi(n, 1), worst, n])
	# the words come in order, for the next 24 hours, and are not empty over a month
	var c3 := Climate.new(); c3.start(3, 600000.0, "fair"); var said := {}
	for i in 60:
		c3.ensure(600000.0 + i * 12.0); var l := c3.outlook(600000.0 + i * 12.0); var last := 0.0
		for e in l: ok(e.h >= last and e.words != "", "the outlook is out of order"); last = e.h; said[e.kind] = said.get(e.kind, 0) + 1
		if i < 5: print("  day %d %02d:00: " % [i / 2, i % 2 * 12], "; ".join(l.map(func(e): return "%s %s" % [UiKit.clock(fposmod(e.h, 24.0)), e.words])))
	print("  said in a month: ", said); for k in ["rain", "fog", "front", "east", "west"]: ok(said.has(k), "the outlook never says %s" % k)

func _save() -> void:
	for sd in 6:
		var a := Climate.new(); var h := 600000.0 + sd * 3000.0; a.start(sd + 1, h, ["auto", "fog", "snow", "storm", "fair", "rain"][sd]); var now := h + 13.0 * sd * sd + 3.0; var x := h; while x < now: a.ensure(x); x += 5.0
		a.ensure(now); var text := JSON.stringify(a.save()); ok(text.length() < 1500, "a saved plan is %d letters long" % text.length()); var b := Climate.new(); b.restore(JSON.parse_string(text), now)
		var worst := 0.0; for i in 300: # and it goes on in step while both plan further
			var t := now + i * 0.25; a.ensure(t); b.ensure(t); var p := a.at(t); var q := b.at(t)
			for k in p: if p[k] is float and p[k] != INF: worst = maxf(worst, absf(p[k] - q[k]))
			ok(p.precip == q.precip and p.thunder == q.thunder, "seed %d: other weather after loading, %d h later" % [sd, i / 4])
			ok(absf(a.snow_mm(t) - b.snow_mm(t)) < 0.01, "seed %d: other snow after loading" % sd)
		ok(worst < 0.001, "seed %d: the weather is not the same after loading, off by %.4f" % [sd, worst])
		if sd == 0: print("  saved: ", text)

func _kinds() -> void:
	var n := {}
	for q in [["autumn", 1], ["winter", 2], ["winter", 5], ["winter", 6], ["spring", 4], ["summer", 3]]:
		var c := Climate.new(); var d: int = Almanac.start_day(q[0]); c.start(q[1], d * 24.0 + 6.0, "auto")
		for i in range(1, 30): c.ensure((d + i) * 24.0); var o := c.day_facts(d + i); n[o.kind] = n.get(o.kind, 0) + 1; ok(o.kind == "" or (o.at >= (d + i) * 24.0 and o.at <= (d + i + 1) * 24.0), "the main thing of day %d is not on that day: %s" % [i, o])
	print("  kinds of day in six months: ", n); for k in ["fog", "front", "snow", "storms", ""]: ok(n.has(k), "no day of the kind '%s'" % k)

func _speed() -> void:
	var c := Climate.new(); c.start(9, 600000.0, "auto"); var t := Time.get_ticks_usec(); for i in 1000: c.at(600000.0 + i * 0.05)
	var one := (Time.get_ticks_usec() - t) / 1000.0; t = Time.get_ticks_usec(); c.outlook(600010.0); var look := (Time.get_ticks_usec() - t) / 1000.0; t = Time.get_ticks_usec(); var c2 := Climate.new(); c2.start(4, 600000.0, "auto")
	print("  one look at the weather %.0f us, an outlook %.1f ms, a new plan %.1f ms" % [one, look, (Time.get_ticks_usec() - t) / 1000.0]); ok(one < 600.0, "at() costs %.0f us" % one)
