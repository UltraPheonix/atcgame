extends RefCounted
## Flight plans, weather storylines and ATIS wording, against a minimal stand-in for the simulation.

var _done := 0

class FakeSim extends RefCounted:
	var cfg := {}
	var time := 0.0
	var hour := 9.0
	var aircraft: Array[Aircraft] = []
	var wx: WeatherState
	var atis := {"letter": "A", "text": "", "spoken": "", "stale": false}
	var rwy_config := {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
	var vehicles: Array = []
	var alerts := {}
	var score := {}
	var weather: WeatherModel
	func _init(c: Dictionary) -> void:
		cfg = c; hour = c.get("hour", 9.0); wx = WeatherState.from_preset(c.get("weather", "fair"))

func run() -> Array:
	var f := []; _done = 0
	_data(f); _plans(f); _weather(f); _atis(f)
	if _done != 4: f.append("only %d of 4 parts ran to the end (script error above)" % _done)
	return f

func _data(f: Array) -> void:
	var al: Array = FlightPlans.airlines()
	if al.size() < 10: f.append("only %d airlines" % al.size())
	var types := {}
	for a in al:
		for k in ["code", "name", "callsign", "primary", "secondary", "tail", "fleet", "cargo", "cities"]:
			if not a.has(k): f.append("%s lacks %s" % [a.get("code"), k])
		for c in [a.primary, a.secondary, a.tail]:
			if not Color.html_is_valid(c): f.append("bad colour %s" % c)
		for t in a.fleet:
			types[t] = true
			if not AircraftTypes.T.has(t): f.append("%s flies unknown type %s" % [a.code, t])
		for c in a.cities:
			if not FlightPlans.airports().has(c): f.append("%s serves unknown %s" % [a.code, c])
	for t in AircraftTypes.T:
		if AircraftTypes.T[t].size > 1 and not types.has(t): f.append("nobody flies the %s" % t)
	if FlightPlans.airports().size() < 40: f.append("too few airports")
	for x in [[214, "two fourteen"], [7, "seven"], [42, "forty two"], [401, "four oh one"], [1100, "eleven hundred"], [2999, "twenty nine ninety nine"], [3105, "thirty one oh five"]]:
		if FlightPlans.say_number(x[0]) != x[1]: f.append("%d spoken as %s" % [x[0], FlightPlans.say_number(x[0])])
	_done += 1

func _plans(f: Array) -> void:
	var errs := {}; var total := 0; var fixes := {}
	for s in 20:
		var sim := FakeSim.new({"seed": 100 + s})
		var p := FlightPlans.new(); p.setup(sim)
		var signs := {}; var codes := {}
		for i in 60:
			var arr := i % 2 == 1
			var opts := {"ga": true} if i % 13 == 0 else ({"cargo": true} if i % 11 == 0 else {})
			var a := p.make_arrival(opts) if arr else p.make_departure(opts)
			sim.aircraft.append(a); total += 1
			fixes[a.fix] = fixes.get(a.fix, 0) + 1
			if signs.has(a.callsign): f.append("callsign twice: " + a.callsign)
			signs[a.callsign] = true
			if a.spoken_callsign == "" or a.reg == "": f.append("no spoken callsign or registration")
			if arr:
				if a.star != Airport.ARR_FIXES[a.fix].star: f.append("wrong star")
				continue
			var c := FlightPlans.correct(a); var course: float = a.tags.course
			if codes.has(c.squawk): f.append("squawk twice: " + c.squawk)
			codes[c.squawk] = true
			if c.squawk in ["7500", "7600", "7700", "1200"] or c.squawk.length() != 4: f.append("reserved squawk")
			if not FlightPlans.level_ok(c.cruise, course): f.append("%s: FL%d is wrong for course %d" % [a.callsign, c.cruise, course])
			if c.cruise < 60 or c.cruise > 430: f.append("odd level %d" % c.cruise)
			if c.sid != Airport.DEP_FIXES[a.fix].sid: f.append("sid does not match fix")
			if not a.route.begins_with(a.fix): f.append("route does not start at the exit fix: " + a.route)
			var w := FlightPlans.clearance_errors(a, {"t": "CLEARANCE", "sid": a.sid, "alt": a.initial_alt, "cruise": a.cruise_fl, "squawk": a.squawk})
			if a.plan_errors.is_empty() != w.is_empty(): f.append("%s: strip errors %s but check says %s" % [a.callsign, a.plan_errors, w])
			for e in a.plan_errors: errs[e] = errs.get(e, 0) + 1
			if not FlightPlans.clearance_errors(a, {"sid": c.sid, "alt": c.alt, "cruise": c.cruise, "squawk": c.squawk}).is_empty(): f.append("correct clearance judged wrong")
	print("  flights ", total, " strip errors ", errs, " fixes ", fixes)
	if errs.size() < 3: f.append("not every kind of strip error occurs: %s" % errs)
	_done += 1

func _weather(f: Array) -> void:
	for preset in WeatherState.PRESETS:
		for s in 4:
			var sim := FakeSim.new({"seed": 7 + s, "weather": preset, "dynamic_weather": true, "flow": "WEST"})
			var w := WeatherModel.new(); w.setup(sim); sim.weather = w
			var emits := [0]; var cb := func(_x): emits[0] += 1
			Bus.weather_changed.connect(cb)
			var last_dir := w.mean_dir; var last_vis := sim.wx.vis_sm; var turned := false
			for i in 7200:
				sim.time += 0.5; w.step(0.5)
				if absf(Units.turn(last_dir, w.mean_dir)) > 1.0: f.append("%s: wind jumps" % preset); break
				if absf(log(sim.wx.vis_sm / last_vis)) > 0.05: f.append("%s: visibility jumps" % preset); break
				if sim.wx.vis_sm <= 0.2 or sim.wx.wind_kt < 0.0 or sim.wx.wind_kt > 60.0 or is_nan(sim.wx.ceiling_ft): f.append("%s: nonsense weather" % preset); break
				if w.preferred_flow("WEST") == "EAST": turned = true
				last_dir = w.mean_dir; last_vis = sim.wx.vis_sm
			Bus.weather_changed.disconnect(cb)
			if s == 0: print("  %-9s %-16s changes %d, ends wind %s vis %.1f ceiling %d, runway change %s" % [preset, w.story, emits[0], sim.wx.wind_text(), sim.wx.vis_sm, sim.wx.ceiling_ft, turned])
			if emits[0] > 90: f.append("%s: weather_changed fired %d times in an hour" % [preset, emits[0]])
	_done += 1

func _atis(f: Array) -> void:
	for preset in WeatherState.PRESETS:
		var sim := FakeSim.new({"seed": 3, "weather": preset, "flow": "WEST", "hour": 13.9})
		var w := WeatherModel.new(); w.setup(sim); sim.weather = w
		var a := AtisBuilder.new(); a.setup(sim)
		if preset in ["fair", "fog", "storm"]: print("  ", sim.atis.text); print("  ", sim.atis.spoken)
		for need in ["INFORMATION", "ZULU", "WIND", "VISIBILITY", "ALTIMETER", "27R", "27L", "TEMPERATURE"]:
			if not sim.atis.text.contains(need): f.append("%s ATIS lacks %s" % [preset, need])
		if sim.atis.spoken.contains("%") or sim.atis.text.contains("%"): f.append("format leftovers in the ATIS")
		if sim.atis.stale: f.append("fresh ATIS is stale")
		var l: String = sim.atis.letter
		a.step(5.0)
		if sim.atis.stale: f.append("%s: stale without a change: %s" % [preset, a.stale_why])
		w.mean_dir = fposmod(w.mean_dir + 80.0, 360.0); w.mean_kt = 15.0; a.step(5.0)
		if not sim.atis.stale: f.append("%s: wind shift not noticed" % preset)
		a.publish()
		if sim.atis.letter == l or sim.atis.stale: f.append("publish did not advance the letter")
	_done += 1
