extends RefCounted
## boss/minds/: what the people of the airport can know, how good their work is, what they remember and what they have against an order. The files are not switched on in the game yet; here they are played with alone.
##   --minds_table    prints who does which work how well
##   --minds_read     prints every sentence with a real incident in it, to read
const Rig := preload("res://tests/boss_rig_test.gd")
const E := preload("res://tests/boss_evening_test.gd")
var fails := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
var b: BossBrain
var m: BossMinds
func put(id: String, place: String, state := "free") -> void: var x: Dictionary = b.staff.p[id]; x.place = place; x.state = state; x.left_s = 0.0
## Time goes by for the minds alone, and everybody stays where he is
func wait(s: float) -> void: for n in int(s / 0.5): b.time += 0.5; m.tick(0.5)
func begin(kind: String, ref := {}) -> Dictionary:
	var i := b.incidents.start(kind, ref); if i.is_empty(): fails.append("cannot begin: " + kind)
	i.bogus = false; return i

func run() -> Array:
	seed(1); var r := Rig.new(); b = await r.start({"seed": 3, "boss_bot": ""}); b.director.left = 1e9; r.go(3.0); m = BossMinds.new(b)
	_tables(); _known(); _first(); _work(); _memory(); _against(); _paper()
	if "--minds_read" in OS.get_cmdline_user_args(): _read()
	m.release(); r.stop(); return fails

func _tables() -> void:
	for id: String in BossStaff.WHO: ok(BossWho.TRAITS.has(id) and BossWho.KNOWS.has(id), "nobody knows who %s is" % id)
	for k: String in BossKinds.K: if BossKinds.K[k].src != "plane": ok(BossWho.family(k) != "", "%s belongs to no family" % k); if not BossKinds.K[k].has("op"): ok(BossWho.thing(k) != "that", "%s has no name one can say" % k)
	for f: String in BossWho.FAMILY: ok(BossWho.KNOWS.values().any(func(d: Dictionary) -> bool: return float(d.get(f, 0.0)) >= 0.7), "nobody is good at " + f)
	for a: String in BossPhrases.MIND: for who: String in BossPhrases.MIND[a]: for t: String in BossPhrases.MIND[a][who]: for w: Array in BossStaff.WHO.values(): ok(not str(w[1]) in t, "%s names %s, whoever it was: %s" % [a, w[1], t])
	for a: String in BossPhrases.MIND: ok(BossPhrases.MIND[a].has("") and not BossPhrases.MIND[a][""].is_empty(), "only some can say " + a); for who: String in BossPhrases.MIND[a]: ok(who == "" or BossStaff.WHO.has(who), "%s: who is %s" % [a, who])

## Nobody says what he cannot know
func _known() -> void:
	for id: String in b.staff.p: if b.staff.p[id].desk == "": put(id, "break")
	put("olav", "workshop"); put("bea", "level:B"); put("guard", "gate:west"); put("ops1", "field", "way"); var i := begin("breaker_trips"); i.place = "level:11"
	ok(m.senses("olav", i).get("how", "") == "gauge" and m.senses("guard", i).is_empty() and m.senses("ops1", i).is_empty() and m.senses("bea", i).is_empty(), "who notices the breaker: %s %s" % [m.senses("bea", i), m.senses("guard", i)])
	var g := m.report("guard", i); ok(g.depth == -1 and not "breaker" in g.text.to_lower(), "the guard at the gate knows about it: %s" % g.text); m.tick(2.0); var o := m.report("olav", i); ok(o.how == "gauge" and not o.sure and o.depth == 1, "Olav reads it off his panel: %s" % o)
	ok(not str(i.cause).to_lower() in o.text.to_lower(), "the cause before anybody has been there: %s" % o.text)
	# at the place: at once what it is, after a look why, then how long. Who knows nothing about it never finds out why
	put("bea", "level:11", "work"); put("guard", "level:11"); wait(4.0); ok(m.depth("bea", i) == 1 and m.knows("bea", i).sure, "she stands before it"); wait(26.0); ok(m.depth("bea", i) == 2, "after a look she knows why: %d" % m.depth("bea", i)); ok(m.depth("guard", i) == 1, "the guard understands breakers: %d" % m.depth("guard", i))
	put("olav", "level:11", "work"); wait(80.0); ok(m.depth("olav", i) == 3, "Olav can say how long: %d" % m.depth("olav", i))
	# told: one step less, and nothing from somebody who knows nothing
	put("liaison", "ops"); ok(m.tell("olav", "liaison", i) and m.depth("liaison", i) == 2 and m.knows("liaison", i).how == "told" and not m.knows("liaison", i).sure, "told by Olav: %s" % m.knows("liaison", i)); ok(not m.tell("chief", "tug", i), "the chief tells what she does not know")
	put("chief", "station"); put("tug", "terminal"); put("ramp", "terminal"); m.learned("tug", i, "seen", 1); wait(4.0); ok(m.depth("ramp", i) == -1, "news travels by itself"); wait(40.0); ok(m.depth("ramp", i) == 0 and m.depth("chief", i) == -1, "side by side for a while, and Una has said nothing: %d" % m.depth("ramp", i))
	# far away: from the window, not in fog, and only the bright things at night
	b.incidents._close(i, "x"); b.time += 5.0; var w: String = b.staff.seat.TWR; var f := begin("birds", {"pair": Airport.PAIRS.keys()[0]}); var v: float = Sim.wx.vis_sm; Sim.wx.vis_sm = 10.0; var day := Almanac.dark(Sim.day_no, Sim.hour) < 0.5
	ok(m.senses(w, f).is_empty() != day, "the window of the tower"); Sim.wx.vis_sm = 0.5; ok(m.senses(w, f).is_empty(), "he sees birds through fog"); Sim.wx.vis_sm = v; b.incidents._close(f, "x"); b.time += 5.0
	# who can notice it first. Nobody: then a stranger rings up, and no incident is lost
	put("bea", "workshop"); put("olav", "break"); put("guard", "gate:west"); var p := begin("pump_stops"); ok(m.teller(p).id == "bea" and m.teller(p).how == "gauge", "first the one at the panel: %s" % m.teller(p)); put("bea", "break"); ok(m.teller(p).how == "stranger" or m.teller(p).id != "bea", "nobody is near it: %s" % m.teller(p)); b.incidents._close(p, "x")
	b.staff.p.bea.tired = 95.0; ok(not m.hears("bea", p), "worn out, and she hears everything"); b.staff.p.bea.tired = 15.0

## At most one first word in four is wrong, never about people in danger once somebody is with them, and whoever stands there puts it right within a minute
func _first() -> void:
	var fake := func(kind: String, n: int) -> Dictionary: var i := {"kind": kind, "t0": 1000.0 + n * 7.0, "place": "stand:" + str(Airport.stands.keys()[n % 20]), "large": false, "cause": "", "_needs": []}; return i
	var bad := 0; for n in 400: bad += int(m.first_word(fake.call("bridge", n), "tug", "heard").wrong != "")
	ok(bad > 40 and bad <= 100, "%d of 400 first words are wrong" % bad)
	m.tally = {"first": 100000, "wrong": 0}; for n in 200: var f := m.first_word(fake.call("stand_fire", n), "chief", "seen"); ok(f.wrong == "", "she stands before the fire and is wrong about it")
	for n in 200: var f := m.first_word(fake.call("ill_person", n), "chief", "heard"); ok(f.wrong in ["", "where"], "how bad it is, wrong, and somebody lies there")
	b.time += 5.0; var i := begin("breaker_trips"); m.words0[BossMinds.key(i)] = {"who": "olav", "how": "gauge", "wrong": "where", "place": "level:10", "t": b.time, "fixed": false}; m.learned("olav", i, "gauge", 1); i.place = "level:11"
	ok("level 11" not in m.report("olav", i).text, "he says the right place, and has it wrong"); put("bea", "level:11", "work"); m.out.clear(); wait(60.0)
	ok(m.words0[BossMinds.key(i)].fixed and m.out.size() == 1 and m.out[0].who == "bea" and "level 11" in m.out[0].text, "nobody puts it right within a minute: %s" % [m.out]); put("bea", "break"); b.incidents._close(i, "x")
	# the openings in boss/incidents.gd: who stands before it says it as it is, who has it from a panel says so, a serious thing is always told in full
	b.time += 5.0; var q := begin("pump_stops"); put("olav", "workshop"); put("bea", q.place, "work"); var full: String = q._k.say[0]; m.tally = {"first": 0, "wrong": 0}; ok(m.first(q, "bea", full) == full, "she stands before it: %s" % m.first(q, "bea", full))
	var pa := m.first(q, "olav", full); ok(pa != full and pa != "" and not "{" in pa and m.knows("olav", q).how == "gauge", "Olav says more than his panel does: %s" % pa); ok(m.first(q, "terminal", full) == full, "a stranger rings up and says nothing"); ok(not m.there(q, {"who": "olav"}) and m.knows("olav", q).how == "seen", "he is there and has seen nothing"); q.large = true; ok(m.first(q, "olav", full) == full, "something serious, and he is vague"); q.large = false; put("bea", "break"); b.incidents._close(q, "x")

## The mean of extra work stays what it was, who is good at it has less of it than before, and nobody is sure to do it well
func _work() -> void:
	var per := []; var kinds := []; for f: String in BossWho.MENDED: kinds += BossWho.FAMILY[f]
	for k: String in kinds:
		if not BossKinds.K.has(k) or BossKinds.K[k].has("op"): continue
		for nd: Array in BossKinds.K[k].needs:
			if not nd[0] in ["tech", "electric", "ramp", "tug"]: continue
			var who := b.staff.able(nd[0]); var l := who.keys().filter(func(q: String) -> bool: return who[q] >= 0.7); l.sort_custom(func(x: String, y: String) -> bool: return m.skill(x, BossWho.family(k)) > m.skill(y, BossWho.family(k)))
			for q in mini(2, l.size()): for tired: float in [20.0, 45.0, 75.0]: b.staff.p[l[q]].tired = tired; per.append([m.more_work(m.fit(l[q], k)), l[q], k, tired, 2.0 if q == 0 else 1.0])
	var sum := 0.0; var n := 0.0; for x: Array in per: sum += x[0] * x[4]; n += x[4]
	var mean := sum / n; per.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0]); var half := per.slice(0, per.size() / 2); var best := 0.0; for x: Array in half: best += x[0] / half.size()
	print("  more work than thought: %.1f in 100 (today %.1f), the best half %.1f, from %.1f to %.1f" % [mean * 100.0, b.lv.snag * 100.0, best * 100.0, per[0][0] * 100.0, per[-1][0] * 100.0]); if E.arg("minds_table") != "": for x: Array in per: print("    %5.1f  %-9s %-16s tired %d" % [x[0] * 100.0, x[1], x[2], x[3]])
	ok(absf(mean - b.lv.snag) < 0.02, "extra work is %.3f and was %.3f" % [mean, b.lv.snag]); ok(best < b.lv.snag * 0.85, "the best are no better than today: %.3f" % best); ok(per[0][0] > 0.01, "somebody never makes a mistake")
	for id: String in ["bea", "olav"]: b.staff.p[id].tired = 20.0
	ok(m.fit("bea", "water_leak") > m.fit("olav", "water_leak") and m.fit("olav", "breaker_trips") > m.fit("bea", "breaker_trips"), "each of the two has something he is better at"); ok(m.fit("bea", "water_leak", {"hurried": true}) < m.fit("bea", "water_leak"), "hurry does no harm"); ok(m.fit("bea", "water_leak", {"helper": "olav"}) > m.fit("bea", "water_leak"), "two are no better than one")
	var fresh := m.fit("bea", "water_leak"); b.staff.p.bea.tired = 90.0; ok(m.fit("bea", "water_leak") < fresh - 0.15, "she is as good at the end of the night"); b.staff.p.bea.tired = 20.0
	var got := {}; for k in 1000: var f := m.finish("olav", "server_hang", {}, (k + 0.5) / 1000.0, float(k % 10) / 10.0); got[f.result] = got.get(f.result, 0) + 1; ok(f.text != "" and not "{" in f.text, "a result without words: %s" % f.result)
	ok(got.get("clean", 0) > 600 and got.get("holds", 0) > got.get("wrong", 0) and got.get("broke", 0) <= 12, "how it ends: %s" % got); ok(m.finish("chief", "stand_fire", {}, 0.0, 0.0).result == "clean", "a fire that is out is half out")
	# honest people say so, proud ones do not
	var says := func(who: String) -> int: return range(100).filter(func(k: int) -> bool: return m.finish(who, "breaker_trips", {}, 0.0, k / 100.0).admits).size()
	ok(says.call("bea") > says.call("ramp") + 20, "Bea tells you, Tomas does not: %d and %d" % [says.call("bea"), says.call("ramp")])

func _memory() -> void:
	m.mem.clear(); m.out.clear(); for n in 20: m.remember("olav", {"what": "did", "kind": "bags", "end": "clean"})
	ok(m.mem.olav.size() == BossMinds.EPISODES, "he remembers everything"); ok(m.recall("olav", {"act": "ordered", "kind": "lift_stuck"}) == "", "it reminds him of something else"); m.mem.clear()
	ok(m.recall("bea", {"act": "break"}) == "", "she remembers a break nobody has refused"); b.time += 10.0; m.remember("bea", {"what": "refused"}); b.time += 900.0; var t := m.recall("bea", {"act": "break"}); ok(t != "" and not "{" in t, "the refused break is forgotten"); ok(m.recall("bea", {"act": "break"}) == "", "twice in ten minutes")
	m.remember("olav", {"what": "did", "kind": "breaker_trips", "end": "clean"}); b.time += 700.0; ok("reaker" in m.recall("olav", {"act": "ordered", "kind": "breaker_trips"}), "the same breaker, and he has forgotten it")
	m.promise("ingrid", "break", 1200.0); wait(600.0); ok(m.out.is_empty(), "twenty minutes are not over"); ok(m.keep("ingrid", "break") and m.out.size() == 1 and m.out[0].bond > 0.0 and not m.keep("ingrid", "break"), "a promise that is kept: %s" % [m.out]); m.out.clear()
	m.promise("ingrid", "break", 100.0); wait(110.0); ok(m.out.size() == 1 and m.out[0].bond < 0.0 and m.out[0].text != "" and m.given[-1].state == "broken", "a promise that is not kept: %s" % [m.out]); wait(100.0); ok(m.out.size() == 1, "she says it twice"); ok(m.carry().ingrid.size() <= 3 and m.carry().ingrid.all(func(e: Dictionary) -> bool: return e.end != ""), "what goes on to tomorrow: %s" % m.carry())

## An objection is an opinion: with a reason that is there, or one he only believes in, as often as he does not know his way around
func _against() -> void:
	b.time += 100.0; m.out.clear(); for id: String in ["bea", "olav", "electric"]: put(id, "workshop"); b.staff.p[id].task = {}; b.staff.p[id].tired = 20.0
	var i := begin("pump_stops"); b.upkeep.cond.water = 30.0; var o := m.objection(i, "switch:quick", "bea", 0.0, 0.0); ok(o.get("reason", "") == "patch" and o.right and o.instead.order == "send:bea" and o.cost_s > 20.0 and "minute" in o.text, "she would mend it: %s" % o)
	ok(m.objection(i, "switch:quick", "bea", 0.0, 0.0).is_empty(), "she says it twice"); b.time += 100.0; b.upkeep.cond.water = 90.0; m._asked.clear(); ok(m.objection(i, "switch:quick", "bea", 0.0, 0.0).is_empty(), "the pump is as good as new, she can see that, and still minds"); m._asked.clear(); var w := m.objection(i, "switch:quick", "bea", 0.999, 0.0); ok(w.get("reason", "") == "patch" and not w.right, "she is never wrong: %s" % w); ok(m.objection(i, "send:olav", "olav", 0.0, 0.0).is_empty(), "two objections in one minute")
	var seen := {"right": 0, "wrong": 0}; for n in 300: b.time += 100.0; m._asked.clear(); b.upkeep.cond.water = 30.0 if n % 2 == 0 else 90.0; var q := m.objection(i, "switch:quick", "olav", fposmod(n * 0.618, 1.0), 0.0); if not q.is_empty(): seen["right" if q.right else "wrong"] += 1
	var share: float = seen.wrong / maxf(1.0, seen.right + seen.wrong); ok(absf(share - (1.0 - m.skill("olav", "water"))) < 0.12, "Olav is wrong in %.2f of his objections, and knows %.2f of it" % [share, m.skill("olav", "water")])
	b.time += 100.0; m._asked.clear(); b.staff.p.olav.tired = 90.0; var t := m.objection(i, "send:olav", "olav", 0.0, 0.0); ok(t.get("reason", "") == "tired" and t.other in ["bea", "electric"] and t.instead.order == "send:" + t.other, "worn out, and he goes: %s" % t); b.staff.p.olav.tired = 20.0
	# the other one, and who was right in the end
	b.time += 100.0; m._asked.clear(); b.upkeep.cond.water = 30.0; var ob := m.objection(i, "switch:quick", "bea", 0.0, 0.0); var a := m.ask_other(ob, 0.1); ok(a.who != "bea" and a.agrees and a.s >= 15.0 and a.s <= 30.0 and a.text != "", "asked the other one: %s" % a); ok(not m.ask_other(ob, 0.99).agrees, "the other one is never wrong")
	m.answered(ob, "do"); var e := m.turned_out(i, false); ok(e.act == "r_right" and e.who == "bea" and not m.episodes("bea", "right").is_empty(), "she was right, and says nothing"); ok(m.turned_out(i, false).is_empty(), "she says it twice")
	m.answered(ob, "do"); ok(m.turned_out(i, true).act == "r_boss", "you were right, and nobody says so"); m.answered(ob, "his"); m.turned_out(i, true); ok(m.recall("bea", {"act": "ordered"}) != "" or b.time - m._back.get("bea", -9e9) < 600.0, "you listened, and it is forgotten"); b.incidents._close(i, "x")

func _read() -> void:
	for k: String in ["pump_stops", "breaker_trips", "birds"]:
		b.time += 5.0; var i := begin(k, {"pair": Airport.PAIRS.keys()[0]} if k == "birds" else {}); if i.is_empty(): continue
		var nd: Dictionary = i._needs[0]; print("\n=== %s, %s, cause: %s" % [k, i.place, i.cause])
		for a: String in BossPhrases.MIND: for who: String in BossPhrases.MIND[a]: for t: String in BossPhrases.MIND[a][who]:
			var o := {"thing": BossWho.thing(k), "at": b.w.spot(i.place), "here": b.w.spot(b.staff.p.bea.place), "other": b.staff.the("electric"), "way": str(nd.text), "cost": BossBrain.span(float(nd.left)), "why": str(i.cause), "n": BossTalk._n(2), "ago": BossBrain.span(900.0)}
			for q: String in o.keys(): o[q.capitalize()] = BossBrain.up(o[q])
			if a in ["o_slow", "o_open"]: o.way = str(i._ways[0].label) if not i._ways.is_empty() else "?"; o.Way = BossBrain.up(o.way)
			print("  %-10s %-9s %s" % [a, who, t.format(o)])
		b.incidents._close(i, "x")

func _paper() -> void:
	b.time += 5.0; var i := begin("breaker_trips"); m.learned("olav", i, "gauge", 1); m.promise("noor", "break", 500.0); var s: Variant = JSON.parse_string(JSON.stringify(m.save())); ok(s is Dictionary, "it does not go on paper"); var n := BossMinds.new(b); n.lay(s)
	ok(n.depth("olav", i) == 1 and n.mem.size() == m.mem.size() and n.given.size() == m.given.size() and n.rng.state == m.rng.state and n.tally == m.tally, "it comes back different"); ok(n.save().hash() == m.save().hash() or JSON.stringify(n.save()) == JSON.stringify(m.save()), "saved twice, two results"); n.lay("rubbish"); n.lay({"know": 3, "mem": [], "given": {}}); n.tick(5.0); n.release(); b.incidents._close(i, "x")
