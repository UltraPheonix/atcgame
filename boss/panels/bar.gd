extends BossPanel
## The bar over the desk, in three pieces: what one wants to know without looking for it. Grey caption, large value, one fact.

var part := "left"
func setup(ctx: Dictionary) -> void: super(ctx); part = str(ctx.get("part", "left"))
## All it shows is words and their colours: when they are the same as last time, it is not drawn again
func find() -> Variant:
	if part == "middle" and b != null and b.lesson.on and b.lesson.text != "": return b.lesson.text
	return {"left": _left, "middle": _middle, "right": _right}[part].call()
func look() -> Variant: return found()
func paint() -> void:
	if found() is String: UiKit.label(self, Rect2(22, 0, 120, 100), "Grace", 30, UiKit.ACCENT, UiKit.LEFT, true); _say(found()); return
	var c: Array = found(); var x := 22.0; var want := []; var sum := 0.0
	for q: Array in c: var w := maxf(UiKit.width(q[0], 23), UiKit.width(q[1], 38, true) + (_side(q[2]) + 14.0 if q[2] != "" else 0.0)); want.append(w); sum += w
	var gap := clampf((size.x - 44.0 - sum) / maxf(1.0, c.size()), 20.0, 120.0); var k := minf(1.0, (size.x - 44.0) / (sum + gap * c.size()))
	for i in c.size():
		var q: Array = c[i]; var w: float = want[i] * k; UiKit.label(self, Rect2(x, 8, w + 4, 30), q[0], 23, UiKit.DIM); var vw := minf(w, UiKit.width(q[1], int(38 * k), true)); UiKit.label(self, Rect2(x, 38, vw + 2, 52), q[1], int(38 * k), q[3], UiKit.LEFT, true)
		if q[2] != "": fit(x + vw + 12 * k, 40, w - vw - 10 * k, 52, q[2], int(25 * k), UiKit.DIM)
		x += w + gap * k; if i < c.size() - 1: UiKit.vline(self, x - gap * k * 0.5, 10, 90)
## Width of the fact beside the value: a long one stands in two lines
static func _side(t: String) -> float:
	var w := UiKit.width(t, 25); if w <= 250.0: return w
	w = 200.0; while UiKit.wrap(t, w, 21).size() > 2: w += 20.0
	return w + 4.0
static func words(o: Dictionary) -> String: return BossBrain.low(BossDay.words(o))

func _left() -> Array:
	var w := Sim.wx; var o := [[Almanac.date_words(Sim.day_no), UiKit.clock(), ":%02d" % int(fposmod(Sim.hour * 3600.0, 60.0)), UiKit.ON]]
	var turn := b.runways.turn_time() if b != null else -1.0; o.append(["Wind", "%03d°" % (int(round(w.wind_dir / 10.0)) * 10 if w.wind_dir >= 5.0 else 360), "%d kt%s" % [int(w.wind_kt), ", gusts %d" % int(w.gust_kt) if w.gust_kt > w.wind_kt + 7.0 else (", turns at " + b.clock(turn) if turn > 0.0 else "")], UiKit.WAIT if turn > 0.0 and turn < b.time + 1200.0 else UiKit.ON])
	var next := ["Next weather", "No change", "", UiKit.ON]
	if b != null:
		var f: Array = b.day.forecast(3.0)
		for x: Dictionary in f: if x.words != f[0].words: next = ["Next weather", x.clock, BossBrain.low(x.words), UiKit.WAIT if x.words in ["Thunderstorm", "Fog", "Snow", "Heavy rain"] else UiKit.ON]; break
	o.append(next); o.append(["Now", BossDay.words(b.w.forecast(Sim.time)) if b != null else ("Rain" if w.precip != "none" else "Dry"), "%d °C, view %s" % [int(w.temp_c), "over 6 miles" if w.vis_sm >= 6.0 else "%.1f miles" % w.vis_sm], UiKit.ON])
	return o
func _middle() -> Array:
	var o := []
	for pr: String in Airport.PAIRS:
		var end: String = pr.split("/")[1] if Sim.rwy_config.flow == "WEST" else pr.split("/")[0]; var shut: bool = Sim.closed_runways.has(pr); var job := []; if end in Sim.rwy_config.arr: job.append("landing")
		if end in Sim.rwy_config.dep: job.append("take-off")
		var br := 6 if b == null or b.w.f == null else b.w.f.worst(pr); o.append(["Runway " + end, "Closed" if shut else ("Slippery" if br < 4 else "Open"), BossBrain.low(str(Sim.closed_runways[pr])) if shut else " and ".join(PackedStringArray(job)), UiKit.BAD if shut else (UiKit.WAIT if br < 4 else UiKit.ON)])
	if b == null: return o + [["Landed today", str(Sim.landed), "", UiKit.ON], ["In the air", str(Sim.aircraft.filter(func(x: Aircraft) -> bool: return not x.on_ground).size()), "", UiKit.ON]]
	var land: Array = b.clerk.landings(); o.append(["Landings an hour", str(land[0]), "asked for %d" % land[1], UiKit.WAIT if land[0] < land[1] - 4 else UiKit.ON])
	o.append(["Center keeps for us", str(b.w.held), "planes" if b.w.held != 1 else "plane", UiKit.WAIT if b.w.held > 3 else UiKit.ON]); var least: Array = b.clerk.least_fuel()
	if not least.is_empty() and least[1] < 90.0: o.append(["Least fuel", "%d min" % int(least[1]), least[0], UiKit.WAIT if least[1] < 30.0 else UiKit.ON])
	return o
func _right() -> Array:
	if b == null: return [["Boss desk", "Free", "sit down to run the airport", UiKit.ON]]
	var q := b.bar_right(); var c := b.incidents.counts(); var said: Array = b.clerk.words(); var late: Array = Sim.aircraft.filter(func(x: Aircraft) -> bool: return x.phase == PH.PARKED and Sim.time - x.sched_time > 300.0); var mean := 0.0; for a: Aircraft in late: mean += (Sim.time - a.sched_time) / 60.0 / late.size()
	var o := [["Fire cover", ["None left", "One engine", "Two engines", "All ready"][clampi(q.engines, 0, 3)], "" if q.engines == 3 else "small planes only" if q.engines == 1 else "", UiKit.WAIT if q.engines < 2 else UiKit.ON], ["Power", q.power, "", UiKit.WAIT if q.dark else UiKit.ON],
		["Late planes", str(late.size()), "%d min on average" % int(mean) if not late.is_empty() else "", UiKit.WAIT if late.size() > 7 else UiKit.ON], ["Money today", "%d" % int(b.upkeep.spent) if not Firm.live() else Firm.price(b.upkeep.spent), "of %d thousand" % int(b.upkeep.budget) if not Firm.live() else "for repairs", UiKit.WAIT if b.upkeep.spent > b.upkeep.budget else UiKit.ON],
		["Incidents", said[0] if c.open > 0 else "None", said[1], UiKit.BAD if c.danger > 0 else (UiKit.WAIT if said[1] != "" else UiKit.ON)]]
	return o

## What Grace says in the first ten minutes: at most two lines, as large as they can be
func _say(t: String) -> void:
	var sz := 33; while sz > 25 and UiKit.wrap(t, size.x - 170.0, sz).size() > 2: sz -= 1
	var l := UiKit.wrap(t, size.x - 170.0, sz).slice(0, 2); for i in l.size(): UiKit.label(self, Rect2(150, 50 - l.size() * sz * 0.66 + i * sz * 1.32, size.x - 165, sz * 1.32), l[i], sz, UiKit.ON)
