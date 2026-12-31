extends RefCounted
## Whole evenings with five kinds of boss (boss/bots.gd). Proves the numbers of BOSS.md: how much is open at once, how often something new comes, and who does well.
##   --boss_levels=normal --boss_seeds=2 --boss_bots=queue,trust --boss_min=60 --boss_real --boss_curves --boss_off=minds,causes,requests
## Without arguments: normal, three evenings of 60 minutes with each of the five. The full proof (8 evenings, 3 levels) takes about half an hour: --boss_levels=easy,normal,hard --boss_seeds=8
const Rig := preload("res://tests/boss_rig_test.gd")
const BOTS := ["nothing", "random", "queue", "urgent", "trust"]
const WANT := {"easy": [2.0, 3.0], "normal": [3.0, 5.0], "hard": [5.0, 8.0]}
const NAMES := {"nothing": "does nothing", "random": "presses anything", "queue": "first come, first served", "urgent": "by urgency", "trust": "by urgency, trust given before"}

static func arg(n: String, d := "") -> String:
	for a in OS.get_cmdline_user_args(): if a == "--" + n: return "1"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return d

var evenings := []

func evening(level: String, bot: String, seed_: int, minutes: float, real := false) -> Dictionary:
	var r := Rig.new(); var h: float = [16.5, 6.2, 19.0, 9.5, 14.0, 22.0, 11.5, 17.5][seed_ % 8]; var wx: String = ["fair", "rain", "fair", "marginal", "clear", "fair", "storm", "fair"][seed_ % 8]
	var c0 := {"seed": 100 + seed_, "boss_level": level, "boss_bot": bot, "hour": h, "weather": wx}; for n: String in arg("boss_off").split(",", false): c0["boss_" + n] = false      # to measure what a part of it changes
	var b: BossBrain = await r.start(c0, not real); var t0 := Time.get_ticks_msec()
	r.go(minutes * 60.0); var c := b.incidents.curve(); var all: Array = b.incidents.done + b.incidents.list; var large := all.filter(func(i): return i.large)
	var o := {"heart": avg(b.staff.p.keys().map(func(id): return b.staff.heart(id))), "level": level, "bot": bot, "seed": seed_, "score": b.day.mean().total, "end": b.day.figures(), "mean": b.day.mean(), "open": c.map(func(x): return x.open), "orders": c.map(func(x): return x.orders), "new": all.size(), "done": b.incidents.done.size(), "large": large.size(), "worst": all.filter(func(i): return i._worst >= 3).size(), "ms": r.brain_us / 1000.0 / r.steps, "wall": Time.get_ticks_msec() - t0, "landed": Sim.landed, "departed": Sim.departed, "kinds": all.map(func(i): return i.kind), "t": all.map(func(i): return i.t0), "money": b.upkeep.spent, "caused": all.filter(func(i): return not i.from.is_empty()).size(), "alone": b.bot.orders if b.bot != null else 0}
	if arg("boss_long") != "":
		for i in all: var d: float = (i.t1 if i.has("t1") else b.time) - i.t0; if d > 720.0: print("     %4.0f min  %s | %s | stage %d hold %.2f heat %.2f | %s | needs %s | ways %s | services %s | %s" % [d / 60.0, i.kind, i.status, i.stage, i._hold, i.heat, i.state, i._needs.map(func(n): return "%s%s" % [n.role, "+" if n.done else ("*" if n.task != 0 else "")]), i._used, i.services.map(func(s): return s.id + " " + s.state), i.story.slice(-3).map(func(s): return s.text)])
	if arg("boss_story") != "":
		for i in b.incidents.done: if i._worst >= int(arg("boss_story")): print("  * %s %s (%s) %.0f s, stage %d, handed %s: %s" % [b.clock(i.t0), i.title, i.kind, i.t1 - i.t0, i._worst, i._handed, " / ".join(PackedStringArray(i.story.map(func(s): return "+%d %s: %s" % [s.t - i.t0, s.who, s.text])))])
	if arg("boss_when") != "":
		for i in all:
			var th := -1.0; for s in i.story: if s.text == "I'm there now." and th < 0.0: th = s.t - i.t0
			print("WHEN %s %s handed=%s there=%.0f close=%.0f worst=%d needs=%s first=%s" % [bot, i.kind, i._handed, th, (i.t1 - i.t0) if i.has("t1") else -1.0, i._worst, i._needs[0].role, i.tasks[0].who + " %.0f" % (i.tasks[0].get("t0", 0.0) - i.t0) if not i.tasks.is_empty() else "-"])
		print("WHEN %s services %d" % [bot, b.upkeep.slots.filter(func(s): return s.state == "done").size()])
	if arg("boss_hits") != "":
		var by := {}; for e in b.day.entries: var q: Array = by.get_or_add("%s | %s" % [e.figure, e.text], [0.0, 0]); q[0] += e.points; q[1] += 1
		var ks := by.keys(); ks.sort_custom(func(x, y): return by[x][0] < by[y][0]); var tot := 0.0; for x in ks: tot += minf(0.0, by[x][0])
		print("     all losses %.0f, all gains %.0f" % [tot, avg(ks.map(func(x): return maxf(0.0, by[x][0]))) * ks.size()]); for x in ks.slice(0, 26): print("     %6.1f  x%d  %s" % [by[x][0], by[x][1], x])
		var w0 := []; var wd := []; for i in all: for s in i.story: if s.text == "I'm there now.": w0.append(s.t - i.t0); break
		for i in b.incidents.done: wd.append(i.t1 - i.t0)
		print("     somebody is there after %.0f s, closed after %.0f s; first stage reached: %s" % [avg(w0), avg(wd), range(4).map(func(s): return all.filter(func(i): return i._worst == s).size())])
		print("     trust: ", b.trust.book.filter(func(e): return not e.good).size(), " mistakes of ", b.trust.book.size(), "; tired ", b.staff.p.values().map(func(x): return "%s %d" % [x.short, int(x.tired)]))
	r.stop(); evenings.append(o); return o
static func avg(a: Array) -> float:
	var s := 0.0; for x in a: s += float(x)
	return s / maxf(1.0, a.size())
func line(o: Dictionary) -> String: return "%-7s %-8s %d  score %4.1f  (safety %2.0f on time %2.0f people %2.0f machines %2.0f)  open %.1f max %d  new %2d (caused %2d) done %2d large %d out of hand %d  orders/min %.1f  landed %d left %d  %.2f ms, %d s" % [o.level, o.bot, o.seed, o.score, o.mean.safety, o.mean.on_time, o.mean.people, o.mean.machines, avg(o.open.slice(5)), o.open.max(), o.new, o.caused, o.done, o.large, o.worst, avg(o.orders), o.landed, o.departed, o.ms, o.wall / 1000]

static func ok_(fails: Array, c: bool, t: String) -> void: if not c: fails.append(t)

func run() -> Array:
	var fails := []; var levels := arg("boss_levels", "normal").split(","); var seeds := int(arg("boss_seeds", "3")); var bots: Array = Array(arg("boss_bots", ",".join(BOTS)).split(",")); var minutes := float(arg("boss_min", "60")); var first := int(arg("boss_first_seed", "0"))
	for lv in levels:
		var sum := {}
		for bot in bots:
			var l := []
			for s in range(first, first + seeds):
				var o: Dictionary = await evening(lv, bot, s, minutes, arg("boss_real") != ""); l.append(o); print(line(o))
				if arg("boss_curves") != "": print("     open   |", Rig.curve(o.open, 12.0), "|\n     orders |", Rig.curve(o.orders, 6.0), "|")
				if arg("boss_kinds") != "": print("     ", o.kinds)
				if o.ms > 1.0: fails.append("%s %s: %.2f ms a step" % [lv, bot, o.ms])
			sum[bot] = {"score": avg(l.map(func(o): return o.score)), "open": avg(l.map(func(o): return avg(o.open.slice(8)))), "new": avg(l.map(func(o): return o.new)) / minutes, "worst": avg(l.map(func(o): return o.worst)), "orders": avg(l.map(func(o): return avg(o.orders))), "heart": avg(l.map(func(o): return o.heart))}
			# the mean evening as a curve
			var n: int = l[0].open.size(); var mo := []; var mr := []
			for k in n: mo.append(avg(l.map(func(o): return o.open[mini(k, o.open.size() - 1)]))); mr.append(avg(l.map(func(o): return o.orders[mini(k, o.orders.size() - 1)])))
			sum[bot].open_c = mo; sum[bot].ord_c = mr
		print("\n%s, %d evenings of %d minutes (one letter = one minute; open 0..12, orders a minute 0..6)" % [lv.to_upper(), seeds, int(minutes)])
		for bot in bots: print("  %-32s score %4.1f   open %4.1f   new every %3.0f s   out of hand %4.1f   orders a minute %.1f   crew works at %.2f\n     open   |%s|\n     orders |%s|" % [NAMES[bot], sum[bot].score, sum[bot].open, 60.0 / maxf(0.01, sum[bot].new), sum[bot].worst, sum[bot].orders, sum[bot].heart, Rig.curve(sum[bot].open_c, 12.0), Rig.curve(sum[bot].ord_c, 6.0)])
		if bots.size() == 5:
			for k: String in ["nothing", "random", "queue"]: if sum[k].score > sum.urgent.score - 18.0: fails.append("%s: '%s' does nearly as well as somebody who thinks (%.1f / %.1f)" % [lv, NAMES[k], sum[k].score, sum.urgent.score])
			ok_(fails, sum.trust.heart > sum.urgent.heart + 0.06, "%s: people who are trusted work no better (%.2f) than people who are told everything (%.2f)" % [lv, sum.trust.heart, sum.urgent.heart])
			ok_(fails, sum.trust.orders < sum.urgent.orders * 0.75, "%s: trust saves the boss no work (%.1f / %.1f orders a minute)" % [lv, sum.trust.orders, sum.urgent.orders])
			ok_(fails, sum.trust.score > sum.queue.score + 10.0, "%s: whoever lets his people decide does hardly better than one who works down the list (%.1f, %.1f)" % [lv, sum.queue.score, sum.trust.score])          # it is a choice, not the only way: it saves work and it costs mistakes
			var o: float = (sum.urgent.open + sum.trust.open) / 2.0; if o < WANT[lv][0] - 0.3 or o > WANT[lv][1] + 0.3: fails.append("%s: %.1f open at once with a good boss, wanted %s" % [lv, o, WANT[lv]])
	return fails
