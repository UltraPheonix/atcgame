extends RefCounted
## The requests (boss/requests.gd): every one is about something that is there, every promise can be kept with the orders the desk has, nobody is a menu with a right answer, an evening
## can be put away in the middle of it, a plane may be gone afterwards. An evening of them and the page "Agreed": tests/boss_agreed_test.gd. Claims and the change-over: tests/boss_change_test.gd.
##   --only=connect,hours   some kinds only      --talk   prints what is said
const Rig := preload("res://tests/boss_rig_test.gd")
const KINDS := ["connect", "hours", "fuel", "horses", "outside", "line", "early", "hunch", "own"]
const JUDGE := ["best", "right", "wrong", "correct", "safe choice", "recommended", "good idea", "bad", "better", "risky", "should"]

var fails: Array = []
var rig: RefCounted
var b: BossBrain
var q: BossRequests
var args := {}

var disks := {}                          ## kind -> [what was saved in the middle, number, time, callsign]
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func hush() -> void: b.director._next = 1e12; b.director._large = 1e12; b.director.left = 1e12; b.director._story = 1e12; b.incidents._soon.clear(); b.phones._next = 1e12
func fresh(over := {}) -> void:
	if rig != null: rig.stop()
	rig = Rig.new(); b = await rig.start({"boss_bot": "nothing", "boss_requests": false}.merged(over, true)); hush()      # by themselves, without the telephone: that they really ring in the game is tests/boss_agreed_test.gd, live
	q = BossRequests.new(b)
	if args.has("talk"): b.line.connect(func(who: String, t: String, _h: String) -> void: print("     %s %s: %s" % [b.clock(b.time), who, t]))
func go(s: float) -> void: var t := b.time + s; while b.time < t: rig.step(); q.tick(1.0)
func until(f: Callable, most: float) -> bool:
	var t := b.time + most
	while b.time < t:
		if f.call(): return true
		rig.step(); q.tick(1.0)
	return f.call()

func run() -> Array:
	arguments(); ok(BossRequests.LIVE, "the requests are not switched on in the game")
	var l: Array = (Array(args.only.split(",")) if args.has("only") else KINDS).filter(func(k: String) -> bool: return KINDS.has(k))
	var day := l.filter(func(k: String) -> bool: return k != "early"); var late := l.filter(func(k: String) -> bool: return k == "early")
	for some: Array in [day, late]:
		if some.is_empty(): continue
		await timed("kept " + ", ".join(some), _kept.bind(some)); await timed("forgotten " + ", ".join(some), _forgotten.bind(some))
	await timed("days later", _days_later); return done()
func arguments() -> void: for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
func timed(n: String, f: Callable) -> void: var t := Time.get_ticks_msec(); await f.call(); print("  (%d s) %s" % [(Time.get_ticks_msec() - t) / 1000, n])
func done() -> Array:
	if rig != null: rig.stop(); rig = null
	return fails

# ------------------------------------------------------------------ one of every kind
## All of them in the same evening, as it would be in the game: whoever has a reason rings. What the airport needs for it is there, nothing is invented for the request itself
func _ground(l: Array) -> void:
	var late := l.has("early"); await fresh({"hour": 19.2 if late else 16.5, "seed": 11 if late else 7}); go(240.0)
	b.upkeep.cond.chillers = 34.0; b.upkeep.stock.filter = 2; b.staff.p.bea.state = "free"; b.runways.rate = 30; b.upkeep.cond.runway_n = 50.0
	if l.has("fuel"): for c: Dictionary in b.ramp.of_kind("fuel").slice(1): c.state = "down"; c.until = b.time + 9000.0      # one truck left: then they queue
	if l.has("horses"): b.w.tr.invite({"type": "B763", "airline": "VTX", "cargo": true}, 60.0)
func _call(k: String) -> Dictionary:
	var o := [{}]; until(func() -> bool: o[0] = q.call_in(k); return not o[0].is_empty(), 1500.0); return o[0]
func _all(l: Array, f: Callable, each: Callable) -> Dictionary:
	await _ground(l); var o := {}; var t := b.time
	until(func() -> bool:
		for k: String in l:
			if o.has(k): continue
			var r := q.call_in(k); if r.is_empty(): continue
			o[k] = r; if k == "early": r.x.real = 780.0      # he takes less long than in the game, so that the test is short
			f.call(k, r)
		each.call(o); return o.size() == l.size() and o.values().all(func(r: Dictionary) -> bool: return q.over(r)), 6000.0)
	for k: String in l: ok(o.has(k), "%s: nobody had a reason to ask for it all evening" % k)
	print("  %d s of the evening" % (b.time - t)); return o
func _trust(p: String) -> float: return q.trust(p) if not p.begins_with("airline:") else float(q.faith.get(p, 0.0))
func _kept(l: Array) -> void:
	var x := {}
	var yes := func(k: String, r: Dictionary) -> void:
		_real(k, r); _talk(k, r); if r.state == "rings": q.pick_up(r.id)
		var a := q.say(r.id, "yes"); ok(a.ok and r.state == "promised", "%s: a yes is no promise: %s" % [k, r.state])
		var w := q.book.one(r.word); ok(not w.is_empty() and w.state == "open" and w.due > b.time and w.who == "boss", "%s: the promise is not in the book" % k)
		var row: Array = q.rows().filter(func(y: Dictionary) -> bool: return y.id == r.id); ok(row.size() == 1 and row[0].now != "" and row[0].what != "", "%s: it is not on the page" % k)
		x[k] = [b.time, _trust(r.party)]; var moved := _state(k, r); go(2.0); ok(_state(k, r) == moved, "%s: the yes alone has moved something" % k); _middle(k, r)
	var work := func(all: Dictionary) -> void:
		for k: String in all: _do(k, all[k])
	var o: Dictionary = await _all(l, yes, work)
	for k: String in o:
		var r: Dictionary = o[k]; print("  %-8s %s after %4d s: %s, now: %s" % [k, r.state, r.get("took", 0.0), q._kind(r).words(r, r.terms), r.end])
		ok(r.state in ["kept", "late"], "%s: cannot be kept with the orders of the desk: %s, %s, %s" % [k, r.state, r.end, q._kind(r).words(r, r.terms)]); ok(q.book.one(r.word).state == "kept", "%s: the book says %s" % [k, q.book.one(r.word).state])
		if r.state == "kept": ok(_trust(r.party) > x[k][1] - 2.0, "%s: they think less of you after a kept word" % k)
## Everything he speaks about is there
func _real(k: String, r: Dictionary) -> void:
	var f: Dictionary = r.ref; var c: Dictionary
	for n: String in ["cs", "cs2"]: if f.get(n, "") != "": ok(Sim.find(f[n]) != null, "%s: there is no %s" % [k, f[n]])
	if f.has("key"): ok(not BossPromise.visit(b, f).is_empty(), "%s: nothing is on its way" % k)
	if f.has("stand"): ok(Airport.stands.has(f.stand), "%s: no stand %s" % [k, f.stand])
	if f.has("pair"): ok(Airport.PAIRS.has(f.pair), "%s: no runway %s" % [k, f.pair])
	if f.has("machine"): ok(BossUpkeep.M.has(f.machine) and BossSystems.S.has(f.machine), "%s: no machine %s" % [k, f.machine])
	if f.has("person"): ok(b.staff.p.has(f.person), "%s: nobody is called %s" % [k, f.person])
	ok(r.by > b.time + 120.0 and r.by < b.time + 3600.0, "%s: the time is %d s away" % [k, r.by - b.time]); c = q.row(r); ok(c.name != "" and c.about != "", "%s: nobody rings" % k)
	ok(var_to_str(r).find("Object") < 0 and var_to_str(r).find("Callable") < 0, "%s: it is not plain data" % k)
func _talk(k: String, r: Dictionary) -> void:
	if r.party.begins_with("airline:"): for t: String in q._kind(r).opening(r): ok(t.contains(r.ref.cs) and r.ref.cs != "" and (t.contains("gate ") or t.contains("stand ")), "%s: which flight, and where? “%s”" % [k, t])
	var said := [0]
	var hear := func(who: String, t: String, _h: String) -> void: said[0] += int(who == r.who and r.has("first") and t.contains(r.first.left(30)))
	b.line.connect(hear)
	q.pick_up(r.id); var c := q.card(r.id); ok(r.text.length() > 30, "%s: says nothing" % k); ok(r.text.find("%") < 0 and r.text.find("  ") < 0, "%s: “%s”" % [k, r.text])
	var ids: Array = c.options.map(func(o: Dictionary) -> String: return o.id); ok(c.asks >= 1, "%s: one cannot ask back" % k); ok(ids.has("yes") and ids.has("no"), "%s: no yes or no" % k); ok(ids.any(func(i: String) -> bool: return i.begins_with("but:") or i.begins_with("to:")), "%s: only yes or no" % k)
	ok(ids.size() <= BossRequests.MOST and UiKit.wrap("“%s”" % r.text, 756.0, 27).size() * 36 + 156 + ids.size() * 66 <= 770, "%s: %d answers and “%s” do not go on the glass" % [k, ids.size(), r.text])
	# always in the same order, and no word about which one is good
	var rank := ["ask", "yes", "but", "later", "to", "no"]; var at := -1; for i: String in ids: var n := rank.find(i.get_slice(":", 0)); ok(n >= at, "%s: %s stands in the wrong place" % [k, i]); at = n
	for o: Dictionary in c.options: for w: String in JUDGE: ok(not (" " + (o.label + " " + o.note).to_lower() + " ").contains(" " + w + " "), "%s: “%s, %s” says what one should do" % [k, o.label, o.note])
	# he has left something out, and one can find out
	var hid: Array = q._kind(r).asks(r).filter(func(a: Array) -> bool: return a.size() > 2 and a[2]); ok(not hid.is_empty(), "%s: he tells everything at once" % k)
	for o: Dictionary in c.options: if o.id.begins_with("ask:"): var n: int = q.book.facts("caller:" + r.party).size(); var x := q.say(r.id, o.id); ok(x.text.length() > 3 and x.text.find("%") < 0, "%s: no answer to “%s”: %s" % [k, o.label, x.text]); ok(q.book.facts("caller:" + r.party).size() == n + 1, "%s: the answer is not in the book" % k); break
	# no "yes, but" costs less, takes less and leaves nothing open at the same time
	for m: Dictionary in q._kind(r).buts(r): ok(str(m.get("note", "")) != "", "%s: “%s” has no other side" % [k, m.label]); ok(m.terms.hash() != q._kind(r).yes(r).terms.hash(), "%s: “%s” is the same as yes" % [k, m.label])
	if ids.has("later"):
		q.say(r.id, "later"); ok(r.state == "callback" and q.rows().any(func(x: Dictionary) -> bool: return x.id == r.id and x.waits), "%s: the call back is not on the page" % k); go(20.0); ok(q.ring(r.id).ok and r.state == "open", "%s: one cannot ring back" % k); ok(q.card(r.id).text == r.first, "%s: the card has forgotten what he wants" % k)
	b.line.disconnect(hear); ok(said[0] == 1, "%s: he says it %d times" % [k, said[0]])
## What this one would move
func _state(k: String, r: Dictionary) -> Array:
	var a: Aircraft = Sim.find(r.ref.get("cs", ""))
	match k:
		"early": return [Sim.closed_runways.size()]
		"line", "own": return [b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == r.ref.machine and s.state in ["planned", "walking", "working"]).size()]
		"connect", "hours", "outside": return [a.stand, a.sched_time] if a != null else []
		"fuel": return [b.ramp.asked_first]
	return []
## What a boss does for it. Only orders that a screen or a person at the desk has
func _do(k: String, r: Dictionary) -> void:
	if r.state != "promised": return
	var l := q.look(r); if l.state == "on" and k != "horses": return
	if int(b.time) % 20 != 0 and k != "hunch": return
	match k:
		"connect": b.gates.hold(BossRequestKind.new(b, q).key_of(r.ref.cs), 5, true)
		"hours":
			for c: Dictionary in b.ramp.of_kind("fuel"): if c.state == "down" and c.until > b.time + 60.0: c.until = b.time + 5.0; break      # only for the sake of "fuel" there was one truck left for the whole airport
			var key := BossRequestKind.new(b, q).key_of(r.ref.cs); var u: Dictionary = b.ramp.turn_of(key); if not u.is_empty() and not u.first: b.ramp.first(key); b.gates.hurry(key, true)
		"fuel": b.ramp.first(BossRequestKind.new(b, q).key_of(r.ref.cs))
		"horses", "outside": if l.state != "on": q._kind(r).act(r, "ramp")
		"line": b.upkeep.plan("grid", maxf(b.time + 5.0, r.terms.t0 - 150.0), "electric", true)
		"early": b.runways.close(r.ref.pair, 0, "", true)
		"hunch": b.runways.set_rate(int(r.terms.max))
		"own": b.upkeep.plan(r.ref.machine, b.time + 30.0, "bea", true)

func _asked(kind: String) -> Dictionary:
	var r := _call(kind); if not r.is_empty(): q.pick_up(r.id)
	return r

# ------------------------------------------------------------------ nobody does it
func _forgotten(l: Array) -> void:
	var x := {}; var y := {}; var at := {}
	var yes := func(k: String, r: Dictionary) -> void:
		q.pick_up(r.id); q.say(r.id, "yes"); x[k] = _trust(r.party)
		if k == "connect": var a: Aircraft = Sim.find(r.ref.cs); a.sched_time = Sim.time + 30.0; a.tags.call_at = 0.0
		if k == "outside": b.gates.move("ac%d" % r.ref.ac_id, _worst(r), true)
	var work := func(all: Dictionary) -> void:
		if all.has("hunch"): b.runways.rate = 34; b.runways.wish = 0
		for k: String in all:      # what they think of you just before it is broken, and just after: the same airline may have something else with you
			if not q.over(all[k]): x[k] = _trust(all[k].party)
			elif not y.has(k): y[k] = _trust(all[k].party); at[k] = b.time
	var o: Dictionary = await _all(l, yes, work)
	go(900.0)
	for k: String in o:
		var r: Dictionary = o[k]; print("  %-8s forgotten: %s after %d s, %s, trust %+.1f" % [k, r.state, at[k] - r.t, r.end, y[k] - x[k]]); ok(q.over(r), "%s: a forgotten promise never ends" % k)
		if r.state in ["broken", "late"]: ok(r.text != "" and r.text.find("%") < 0, "%s: they say nothing about it" % k)
		if r.state == "broken" and not o.keys().any(func(n: String) -> bool: return n != k and o[n].party == r.party and at[n] == at[k]): ok(y[k] < x[k] - 3.0, "%s: a broken word costs only %.1f" % [k, x[k] - y[k]])
		if r.state == "broken": ok(q.book.one(r.word).state == "broken", "%s: the book does not know that it was broken" % k)
		ok(k in ["hours", "fuel", "horses", "outside", "connect"] or r.state == "broken", "%s: forgotten and still %s" % [k, r.state])
func _worst(r: Dictionary) -> String:
	for s: String in Airport.stands: if Airport.stands[s].kind == "gate" and b.gates.can_use("ac%d" % r.ref.ac_id, s).ok: return s
	return "1"

# ------------------------------------------------------------------ put away in the middle
## The paper is written while the word is open. It must say the same when it is read again, from the disk and from JSON
func _middle(k: String, r: Dictionary) -> void:
	var paper: Variant = JSON.parse_string(JSON.stringify(q.save())); ok(paper is Dictionary, "%s: it does not fit on paper" % k)
	var disk: Dictionary = bytes_to_var(var_to_bytes(q.save())); var n := q.list.size(); disks[k] = [disk, r.id, r.t, r.ref.get("cs", "")]
	for d: Variant in [disk, paper]:
		var other := BossRequests.new(b); other.lay(d); ok(other.list.size() == n, "%s: %d of %d are left" % [k, other.list.size(), n]); if other.list.is_empty(): continue
		var o: Dictionary = other.one(r.id); ok(o.state == r.state and str(o.ref) == str(r.ref) or d == paper and o.state == r.state, "%s: another state: %s" % [k, o.state]); other.rows(); other.release()
## All of them again in an evening with other planes: once two days later, once as if no time had passed
func _days_later() -> void:
	if disks.is_empty(): return
	await fresh({"seed": 21}); var last := 0.0
	for k: String in disks: var x := BossRequests.new(b); x.lay(disks[k][0], 50.0); ok(x.open().is_empty(), "%s: still open after two days" % k); last = maxf(last, disks[k][2]); for i in 30: x.tick(1.0)
	b.time = maxf(b.time, last + 90.0); var all := {}; for k: String in disks: var x := BossRequests.new(b); x.lay(disks[k][0], 0.0); all[k] = x
	for i in 1000: rig.step(); for k: String in all: all[k].tick(1.0)
	for k: String in all:
		var x: BossRequests = all[k]; var o := x.one(disks[k][1]); ok(not o.is_empty(), "%s: lost on the way" % k); if o.is_empty(): continue
		x.rows(); x.card(o.id); if disks[k][3] != "": ok(o.state in ["let_go", "kept", "late", "broken"], "%s: the plane has gone, and it still says %s" % [k, o.state])
	print("  days later, other planes: %s" % [all.keys().map(func(k: String) -> String: return k + " " + str(all[k].one(disks[k][1]).get("state", "?")))]); for k: String in all: all[k].release()
