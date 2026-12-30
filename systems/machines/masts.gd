class_name WeatherMasts
extends MachinePart
## The weather cabinet in the telecom room: four wind masts, their heaters, and the lamp that measures the cloud base by looking straight up. A stuck
## mast is a fault of the airport (AirportField "wind_27R"), so every wind display knows it; from here it can be freed without driving out.

const FREE_S := 12.0

var freeing := {}                        ## runway end -> s
var dirty := 0.0                         ## 0..1 on the window of the cloud meter
var washing := 0.0
var estimate := false                    ## the ATIS uses the number a person gives

func f() -> AirportField: return Game.field
var _own := ""                           ## the stuck mast when no airport is loaded
func stuck(e: String) -> bool: return f().faults.has("wind_" + e) if f() != null else _own == e
func any_stuck() -> bool: return ["27R", "09L", "27L", "09R"].any(stuck)
func _stick(e: String) -> void:
	if f() != null: f().break_part("wind_" + e)
	else: _own = e
func _unstick(e: String) -> void:
	if f() != null: f().fix_part("wind_" + e)
	else: _own = ""

func step(dt: float) -> void:
	for e in freeing.keys():
		freeing[e] -= dt
		if freeing[e] <= 0.0: freeing.erase(e); _free(e)
	if washing > 0.0:
		washing -= dt; dirty = maxf(0.0, dirty - dt / 6.0)
		if washing <= 0.0 and dirty <= 0.0: say("The cloud meter sees the clouds again.", "good"); estimate = false; w.changed.emit("weather")
	var good := dirty < 0.5 or estimate
	if b.cloud_meter != good: b.cloud_meter = good; b.changed.emit("server")

func _free(e: String) -> void:
	if stuck(e):
		if AirportSystems.it != null and f() != null: AirportSystems.it.staff.player_acts.append({"t": Sim.time, "what": "repair", "id": 0, "pair": "", "target": "wind_" + e})      # as good as sending the electrician
		_unstick(e); say("The wind mast at %s turns freely again." % e, "good")
	w.changed.emit("weather")
func free_mast(e: String) -> void:
	if not stuck(e): say("The mast at %s turns freely." % e, "info"); return
	if not freeing.has(e): freeing[e] = FREE_S; w.noise("hum", "weather"); say("The heater of mast %s is on and its motor shakes it." % e, "info"); w.changed.emit("weather")
func wash() -> void:
	if dirty <= 0.0: say("The window of the cloud meter is clean.", "info"); return
	if washing <= 0.0: washing = 7.0; w.noise("hiss", "weather"); w.changed.emit("weather")
func set_estimate(on: bool) -> void: estimate = on; w.noise("relay", "weather"); w.changed.emit("weather"); if on: say("You look up and tell the computer how high the clouds are. The ATIS goes on.", "good")
func mast_lamp(e: String) -> String: return "off" if not b.live("sensors") else ("amber blink" if freeing.has(e) else ("red blink" if stuck(e) else "green"))
func mast_words(e: String) -> String: return "Wind mast %s: %s" % [e, "no electricity" if not b.live("sensors") else ("the heater works on it, " + many(ceili(freeing[e]), "second") if freeing.has(e) else ("stuck. Hold to heat and shake it" if stuck(e) else "%d knots" % roundi(f().wind[e].kt if f() != null else 0.0)))]
func cloud_words() -> String: return "Cloud meter: %s" % ("washing" if washing > 0.0 else ("its window is dirty. Press Wash" if dirty > 0.5 else "clean window"))
func cloud_lamp() -> String: return "off" if not b.live("sensors") else ("amber blink" if washing > 0.0 else ("red blink" if dirty > 0.5 else "green"))

func well() -> void:
	dirty = 0.0; washing = 0.0; estimate = false; freeing.clear()
	for e in AirportField.ENDS: if stuck(e): _unstick(e)

func status() -> Array:
	if not b.live("sensors"): return [line("masts", "Weather masts", "10", "Telecom room", "off", "No electricity: the breaker \"Weather sensors\" is off.")]
	var o := []; var bad := AirportField.ENDS.filter(func(e): return stuck(e))
	if not bad.is_empty(): o.append(line("masts", "Weather masts", "10", "Telecom room", "warn", "The wind mast at %s is stuck%s." % [bad[0], " with ice" if b.outside_temp < 3.0 else ""], "Its wind is wrong. Pilots would land with old numbers.", "Read the wind of another mast. Then hold its button at the weather cabinet, telecom room, level 10.", false))
	else: o.append(line("masts", "Weather masts", "10", "Telecom room", "ok", "Four masts turn freely."))
	if dirty > 0.5: o.append(line("cloud", "Cloud meter", "10", "Telecom room", "warn", "The window of the cloud meter is dirty%s." % (". Your own number is in use" if estimate else ""), "Yours gets old while the clouds move." if estimate else "The ATIS screen has no picture and cannot be renewed.", ("" if estimate else "Press \"I look at the clouds\" on the remote board. ") + "Then press Wash at the weather cabinet, telecom room, level 10."))
	else: o.append(line("cloud", "Cloud meter", "10", "Telecom room", "ok", "Clean window."))
	return o

func can(kind: String) -> bool:
	if not b.live("sensors") or not b.links.wx: return false
	if kind == "mast_stuck": return AirportField.ENDS.all(func(e): return not stuck(e))
	return dirty < 0.2
func likely(kind: String) -> float: return 1.0 + (4.0 if b.outside_temp < 2.0 and b.damp > 0.7 else 0.0) if kind == "mast_stuck" else 1.0 + 2.0 * b.wet
func begin(x: Dictionary) -> void:
	if x.kind == "mast_stuck": x.end = x.opts.get("end", Startup.landing()); _stick(x.end)
	else: dirty = 1.0
	w.changed.emit("weather")
func ok(x: Dictionary) -> bool:
	if x.kind == "mast_stuck": return (w.st != null and w.st.wind_sel != x.end) or over(x)
	return estimate or over(x)
func over(x: Dictionary) -> bool: return not stuck(x.end) if x.kind == "mast_stuck" else dirty <= 0.0
func repair(x: Dictionary) -> void:
	if x.kind == "mast_stuck": freeing.erase(x.end); _unstick(x.end)
	else: dirty = 0.0; washing = 0.0; estimate = false
	w.changed.emit("weather")
func quick(kind: String) -> bool:
	if kind == "cloud_dirty": set_estimate(true); return true
	if w.st == null: return false
	for e in AirportField.ENDS: if not stuck(e): w.st.set_wind_sel(e); return true
	return false
