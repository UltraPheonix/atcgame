extends RefCounted
## Boss mode played by script, three ways: a good boss, a slow one, and one who does nothing. The three must end clearly apart, nothing may get stuck, and there must be moments to breathe.
##   (nothing)                 60 minutes at normal, planes as clocks: about half a minute
##   --long                    three hours, normal and hard, all three ways
##   --real [--boss_min=60]    the same with the whole simulation behind it: real planes, real links, real machines
const Rig := preload("res://tests/boss_rig_test.gd")
const E := preload("res://tests/boss_evening_test.gd")
const WAYS := {"trust": "good boss", "slow": "slow boss", "nothing": "does nothing"}
var fails := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	var long := E.arg("long") != ""; var minutes := float(E.arg("boss_min", "180" if long else "60")); var levels := E.arg("boss_levels", "normal,hard" if long else "normal").split(","); var evenings := int(E.arg("evenings", "2" if E.arg("real") == "" else "1")); var ways: Array = Array(E.arg("boss_ways", ",".join(WAYS.keys())).split(","))
	for lv: String in levels:
		var got := {}
		for w: String in ways:                                       # not one lucky evening: the mean of several, and in every single one the good boss before the slow one before nobody
			var l := []; for s in evenings: var o: Dictionary = await play(lv, w, minutes, int(E.arg("seed", "3")) + s); l.append(o); _print(lv, w, o)
			got[w] = {"score": E.avg(l.map(func(o: Dictionary) -> float: return o.score)), "bad": E.avg(l.map(func(o: Dictionary) -> float: return o.bad)), "each": l.map(func(o: Dictionary) -> float: return o.score)}
		if ways.size() > 1: print("  %-7s mean of %d evenings: %s" % [lv, evenings, ", ".join(PackedStringArray(ways.map(func(w: String) -> String: return "%s %.1f" % [WAYS.get(w, w), got[w].score])))])
		if got.has("trust") and got.has("slow") and got.has("nothing"): for s in evenings: ok(got.trust.each[s] > got.slow.each[s] and got.slow.each[s] > got.nothing.each[s], "%s, evening %d: %.0f, %.0f, %.0f" % [lv, s, got.trust.each[s], got.slow.each[s], got.nothing.each[s]])
		if ways.size() < 2: continue
		if got.has("trust") and got.has("nothing"): ok(got.trust.score > got.nothing.score + 25.0, "%s: a good boss (%.0f) ends hardly better than none (%.0f)" % [lv, got.trust.score, got.nothing.score]); ok(got.trust.bad * 3 < maxf(3.0, got.nothing.bad), "%s: %.1f bad endings with a good boss, %.1f with none" % [lv, got.trust.bad, got.nothing.bad])
		if got.has("slow") and got.has("trust"): ok(got.trust.score > got.slow.score + 12.0, "%s: the slow boss (%.0f) does as well as the good one (%.0f)" % [lv, got.slow.score, got.trust.score])
		if got.has("slow") and got.has("nothing"): ok(got.slow.score > got.nothing.score + 5.0, "%s: the slow boss (%.0f) does no better than nobody (%.0f)" % [lv, got.slow.score, got.nothing.score])
	if not long: await _lesson_alone(); await _not_helped(); await _opened_early()
	return fails

## A plane that nobody helps does not circle for ever: it goes to Port Alder, and it is a bad ending
func _not_helped() -> void:
	var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "nothing"}); r.go(30.0); var i := b.incidents.start("low_fuel")
	if i.is_empty(): r.go(300.0); i = b.incidents.start("low_fuel")
	ok(not i.is_empty(), "no plane can be short of fuel"); if i.is_empty(): r.stop(); return
	var id: int = i.ref.ac_id; Sim.by_id(id).tags.left = 99999.0          # nobody lets it land
	var t := r.until(func() -> bool: return i.state == "closed", 2900.0); print("  a plane without help: closed after %.0f s, %s, %s" % [t, i.ending, i.status])
	ok(t > 0.0, "the plane without help is still open"); ok(i.status == "Landed at Port Alder", "it did not go to Port Alder: %s" % i.status); ok(i.ending == "bad", "ending %s" % i.ending); ok(Sim.by_id(id) == null, "it is still in the sky here"); r.go(120.0)
	r.stop()
## A runway that is closed for a check after an accident: opening it early is possible, he is asked first, and it can go wrong. The less of the check is done, the more often
func _opened_early() -> void:
	var r := Rig.new(); var b: BossBrain = await r.start({"boss_bot": "nothing"}); var pair := "09R/27L"; b.rng.seed = 11; var went := {0.05: 0, 0.9: 0}; var n := 60
	for part: float in went: for k in n:
		b.incidents._soon.clear(); b.after.list.clear(); b.runways.close(pair, 60, "a check after ice", true); var a := b.after.add({"id": 0}, "Runway 27L is closed", "", 60.0, [], {"pair": pair}); a.t = b.time - part * 3600.0; a.until = a.t + 3600.0
		if k == 0: var q := b.runways.open(pair); ok(q.get("sure", false) and Sim.closed_runways.has(pair), "nobody asks before it is opened early: %s" % q.text)
		ok(b.runways.open(pair, true).ok and not Sim.closed_runways.has(pair) and b.after.list.is_empty(), "it stays closed"); went[part] += int(b.incidents._soon.any(func(x: Dictionary) -> bool: return x.kind == "debris" and x.ref.pair == pair))
	print("  opened early: something lay there in %d of %d just after the closing, in %d of %d near the end" % [went[0.05], n, went[0.9], n]); ok(went[0.05] > n / 2 and went[0.9] < n / 5, "the risk does not follow the check: %s" % went)
	b.incidents._soon.clear(); b.runways.close(pair, 60, "Closed by the boss", true); ok(b.runways.open(pair).ok, "a runway he has closed himself cannot be opened without a question")
	b.incidents.later("debris", 1.0, [], {"pair": pair}); r.go(5.0); ok(b.incidents.list.any(func(i: Dictionary) -> bool: return i.kind == "debris" and i.ref.pair == pair), "nothing lies there after all"); r.stop()
## Grace explains, and nobody listens: she must come to an end by herself, and then the evening begins
func _lesson_alone() -> void:
	var r := Rig.new(); var b: BossBrain = await r.start({"boss_first": true, "boss_bot": "nothing"}); ok(b.lesson.on, "no lesson"); var t := r.until(func() -> bool: return not b.lesson.on, 900.0); ok(t > 0.0 and t < 660.0, "the lesson takes %.0f s when nobody does anything" % t); var n: int = b.incidents.list.size() + b.incidents.done.size(); r.go(600.0); ok(b.incidents.list.size() + b.incidents.done.size() > n + 3, "after the lesson nothing happens"); print("  Grace alone: %.0f s, %d incidents meanwhile" % [t, n]); r.stop()

func play(level: String, way: String, minutes: float, seed_: int) -> Dictionary:
	var r := Rig.new(); var b: BossBrain = await r.start({"seed": 100 + seed_, "boss_level": level, "boss_bot": way, "hour": 16.5, "weather": "fair"}, E.arg("real") == ""); var longest := 0.0; var worst := ""; var last := 0; var t0 := Time.get_ticks_msec(); var span := 30.0; var k := 0.0
	while k < minutes:
		var step := minf(span, minutes - k); r.go(step * 60.0); k += step; var n: int = b.after.count.good + b.after.count.slow + b.after.count.bad; if step >= 20.0: ok(n > last, "%s, %s: nothing was closed between minute %d and %d" % [level, way, k - step, k])
		last = n
		for i: Dictionary in b.incidents.list: var d: float = b.time - i.t0; if d > longest: longest = d; worst = i.kind
		for x: Dictionary in b.staff.p.values(): ok(x.tired >= 0.0 and x.tired <= 100.0 and is_finite(x.tired), "%s is %s tired" % [x.short, x.tired])
	var all: Array = b.incidents.done + b.incidents.list; var c := b.incidents.curve().slice(10); var open := c.map(func(x: Dictionary) -> float: return float(x.open)); var f: Dictionary = b.day.mean()
	var o := {"score": f.total, "figures": f, "open": E.avg(open), "most": open.max() if not open.is_empty() else 0, "calm": open.filter(func(v: float) -> bool: return v <= (2.0 if level == "normal" else 4.0)).size(), "minutes": open.size(), "in": b.after.count.good + b.after.count.slow + b.after.count.bad + b.incidents.list.size(), "done": b.incidents.done.size(), "good": b.after.count.good, "slow": b.after.count.slow, "bad": b.after.count.bad,
		"longest": longest / 60.0, "worst": worst, "landed": Sim.landed, "departed": Sim.departed, "money": b.upkeep.spent, "trust": b.phones.trust.duplicate(), "tired": E.avg(b.staff.p.values().map(func(x: Dictionary) -> float: return x.tired)), "after": b.after.list.size(), "curve": Rig.curve(b.incidents.curve().map(func(x: Dictionary) -> int: return x.open), 12.0), "s": (Time.get_ticks_msec() - t0) / 1000.0, "late": b.day.report().late}
	ok(longest < (90.0 if way == "nothing" else 60.0) * 60.0, "%s, %s: %s is open for %.0f minutes" % [level, way, worst, longest / 60.0])
	r.stop(); return o
func _print(lv: String, w: String, o: Dictionary) -> void:
	print("  %-7s %-13s score %4.1f (safety %2.0f, on time %2.0f, people %2.0f, machines %2.0f)  incidents %d: %d good, %d slow, %d bad  open %.1f, most %d, quiet %d of %d min  longest %.0f min (%s)" % [lv, WAYS.get(w, w), o.score, o.figures.safety, o.figures.on_time, o.figures.people, o.figures.machines, o["in"], o.good, o.slow, o.bad, o.open, o.most, o.calm, o.minutes, o.longest, o.worst])
	print("          landed %d, departed %d, late %d, money %.0f, Center %d, airlines %d, press %d, mean tiredness %.0f, still felt %d   (%.0f s)" % [o.landed, o.departed, o.late, o.money, o.trust.center, o.trust.airlines, o.trust.press, o.tired, o.after, o.s])
	print("          |%s|" % o.curve)
