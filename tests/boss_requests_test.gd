extends RefCounted
## The requests (boss/requests.gd): every one is about something that is there, every promise can be kept with the orders the desk has, nobody is a menu with a right answer, an evening
## can be put away in the middle of it, a plane may be gone afterwards. Two people want the same person (boss/claims.gd). The change-over at 18:00 (boss/handover.gd).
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
	rig = Rig.new(); b = await rig.start({"boss_bot": "nothing"}.merged(over, true)); hush(); q = BossRequests.new(b)
	if args.has("talk"): b.line.connect(func(who: String, t: String, _h: String) -> void: print("     %s %s: %s" % [b.clock(b.time), who, t]))
func go(s: float) -> void: var t := b.time + s; while b.time < t: rig.step(); q.tick(1.0)
func until(f: Callable, most: float) -> bool:
	var t := b.time + most
	while b.time < t:
		if f.call(): return true
		rig.step(); q.tick(1.0)
	return f.call()

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	ok(not BossRequests.LIVE, "the requests are switched on in the game before everything is joined")
	var l: Array = args.only.split(",") if args.has("only") else KINDS
	for k: String in l: if KINDS.has(k): var t0 := Time.get_ticks_msec(); await _one(k); print("  %-8s %d s of real time" % [k, (Time.get_ticks_msec() - t0) / 1000])
	if not disks.is_empty(): await _days_later()
	if not args.has("only") or args.only.contains("people"): await _people()
	if not args.has("only") or args.only.contains("claims"): await _claims()
	if not args.has("only") or args.only.contains("change"): await _change()
	if not args.has("only") or args.only.contains("evening"): await _evening()
	if rig != null: rig.stop(); rig = null
	return fails

# ------------------------------------------------------------------ one of every kind
## What the airport needs for it. Nothing is invented for the request itself
func _ground(k: String) -> void:
	await fresh({"hour": 19.2 if k == "early" else 16.5, "seed": {"horses": 5, "early": 11}.get(k, 7)}); go(420.0)
	if k == "own": b.upkeep.cond.chillers = 34.0; b.upkeep.stock.filter = 2; b.staff.p.bea.state = "free"
	if k == "hunch": b.runways.rate = 30
	if k == "early": b.upkeep.cond.runway_n = 50.0; Sim.wx.precip_rate = 0.0
func _call(k: String) -> Dictionary:
	var o := [{}]; until(func() -> bool: o[0] = q.call_in(k); return not o[0].is_empty(), 5400.0); return o[0]
func _one(k: String) -> void:
	await _ground(k); var t := b.time; var r := _call(k); ok(not r.is_empty(), "%s: nobody had a reason to ask for it in an hour and a half" % k); if r.is_empty(): return
	_real(k, r); _talk(k, r)
	# yes, and then done with the orders of the desk
	r = q.one(r.id); if r.state == "rings": q.pick_up(r.id)
	var a := q.say(r.id, "yes"); ok(a.ok and r.state == "promised", "%s: a yes is no promise: %s" % [k, r.state]); ok(not b.gates._visits.is_empty(), "no planes")
	var w := q.book.one(r.word); ok(not w.is_empty() and w.state == "open" and w.due > b.time and w.who == "boss", "%s: the promise is not in the book" % k)
	var row: Array = q.rows().filter(func(x: Dictionary) -> bool: return x.id == r.id); ok(row.size() == 1 and row[0].now != "" and row[0].what != "", "%s: it is not on the page" % k)
	var before: float = q.trust(r.party) if not r.party.begins_with("airline:") else float(q.faith.get(r.party, 0.0)); var asked: float = b.time; var moved: Array = _state(k, r); go(2.0); ok(k == "hunch" or k == "horses" or _state(k, r) == moved, "%s: the yes alone has moved something" % k); _middle(k, r)
	until(func() -> bool: _do(k, r); return q.over(r), 7200.0)
	ok(r.state in ["kept", "late"], "%s: cannot be kept with the orders of the desk: %s, %s, %s" % [k, r.state, r.end, q._kind(r).words(r, r.terms)])
	ok(q.book.one(r.word).state == "kept", "%s: the book says %s" % [k, q.book.one(r.word).state]); if r.state == "kept": ok((q.trust(r.party) if not r.party.begins_with("airline:") else float(q.faith.get(r.party, 0.0))) > before - 1.0, "%s: they think less of you after a kept word" % k)
	print("  %-8s asked after %4d s, %s after %4d s: %s, now: %s" % [k, asked - t, r.state, b.time - asked, q._kind(r).words(r, r.terms), r.end])
	await _forgotten(k)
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
	q.pick_up(r.id); var c := q.card(r.id); ok(r.text.length() > 30, "%s: says nothing" % k); ok(r.text.find("%") < 0 and r.text.find("  ") < 0, "%s: “%s”" % [k, r.text])
	var ids: Array = c.options.map(func(o: Dictionary) -> String: return o.id); ok(c.asks >= 1, "%s: one cannot ask back" % k); ok(ids.has("yes") and ids.has("no"), "%s: no yes or no" % k); ok(ids.any(func(i: String) -> bool: return i.begins_with("but:") or i.begins_with("to:")), "%s: only yes or no" % k)
	# always in the same order, and no word about which one is good
	var rank := ["ask", "yes", "but", "later", "to", "no"]; var at := -1; for i: String in ids: var n := rank.find(i.get_slice(":", 0)); ok(n >= at, "%s: %s stands in the wrong place" % [k, i]); at = n
	for o: Dictionary in c.options: for w: String in JUDGE: ok(not (" " + (o.label + " " + o.note).to_lower() + " ").contains(" " + w + " "), "%s: “%s, %s” says what one should do" % [k, o.label, o.note])
	# he has left something out, and one can find out
	var hid: Array = q._kind(r).asks(r).filter(func(a: Array) -> bool: return a.size() > 2 and a[2]); ok(not hid.is_empty(), "%s: he tells everything at once" % k)
	for o: Dictionary in c.options: if o.id.begins_with("ask:"): var n: int = q.book.facts("caller:" + r.party).size(); var x := q.say(r.id, o.id); ok(x.text.length() > 3 and x.text.find("%") < 0, "%s: no answer to “%s”: %s" % [k, o.label, x.text]); ok(q.book.facts("caller:" + r.party).size() == n + 1, "%s: the answer is not in the book" % k); break
	# no "yes, but" costs less, takes less and leaves nothing open at the same time
	for m: Dictionary in q._kind(r).buts(r): ok(str(m.get("note", "")) != "", "%s: “%s” has no other side" % [k, m.label]); ok(m.terms.hash() != q._kind(r).yes(r).terms.hash(), "%s: “%s” is the same as yes" % [k, m.label])
	if ids.has("later"):
		q.say(r.id, "later"); ok(r.state == "callback" and q.rows().any(func(x: Dictionary) -> bool: return x.id == r.id and x.waits), "%s: the call back is not on the page" % k); go(20.0); ok(q.ring(r.id).ok and r.state == "open", "%s: one cannot ring back" % k)
func _state(k: String, r: Dictionary) -> Array:
	var a: Aircraft = Sim.find(r.ref.get("cs", "")); return [Sim.closed_runways.size(), b.runways.rate, b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == r.ref.get("machine", "")).size(), b.ramp.asked_first if k != "x" else 0, a.stand if a != null else "", a.sched_time if a != null and a.phase == Aircraft.Phase.PARKED else 0.0]
## What a boss does for it. Only orders that a screen or a person at the desk has
func _do(k: String, r: Dictionary) -> void:
	if r.state != "promised": return
	var l := q.look(r); if l.state == "on" and k != "horses": return
	if int(b.time) % 20 != 0 and k != "hunch": return
	match k:
		"connect": b.gates.hold(BossRequestKind.new(b, q).key_of(r.ref.cs), 5, true)
		"hours": var key := BossRequestKind.new(b, q).key_of(r.ref.cs); var u: Dictionary = b.ramp.turn_of(key); if not u.is_empty() and not u.first: b.ramp.first(key); b.gates.hurry(key, true)
		"fuel": b.ramp.first(BossRequestKind.new(b, q).key_of(r.ref.cs))
		"horses", "outside": if l.state != "on": q._kind(r).act(r, "ramp")
		"line": b.upkeep.plan("grid", maxf(b.time + 5.0, r.terms.t0 - 150.0), "electric", true)
		"early": b.runways.close(r.ref.pair, 0, "", true)
		"hunch": b.runways.set_rate(int(r.terms.max))
		"own": b.upkeep.plan(r.ref.machine, b.time + 30.0, "bea", true)

# ------------------------------------------------------------------ nobody does it
func _forgotten(k: String) -> void:
	await _ground(k); var r := _call(k); if r.is_empty(): return
	q.pick_up(r.id); q.say(r.id, "yes"); var before: float = q.trust(r.party)
	if k == "hunch": b.runways.rate = 34; b.runways.wish = 0
	if k == "connect": var a: Aircraft = Sim.find(r.ref.cs); a.sched_time = Sim.time + 30.0; a.tags.call_at = 0.0
	if k == "outside": b.gates.move("ac%d" % r.ref.ac_id, _worst(r), true)
	if k == "horses": for s: String in Airport.stands: if Airport.stands[s].kind == "cargo": b.gates.close(s, 0, "Closed for the test")
	until(func() -> bool: return q.over(r), 7200.0); ok(q.over(r), "%s: a forgotten promise never ends" % k)
	if r.state in ["broken", "late"]: ok(r.text != "" and r.text.find("%") < 0, "%s: they say nothing about it" % k)
	if r.state == "broken": ok(q.trust(r.party) < before - 1.0, "%s: a broken word costs nothing" % k); ok(q.book.one(r.word).state == "broken", "%s: the book does not know that it was broken" % k)
	go(1200.0); print("  %-8s forgotten: %s, %s" % [k, r.state, r.end]); ok(k in ["hours", "fuel", "horses", "outside", "connect"] or r.state == "broken", "%s: forgotten and still %s" % [k, r.state])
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
		var o: Dictionary = other.one(r.id); ok(o.state == r.state and str(o.ref) == str(r.ref) or d == paper and o.state == r.state, "%s: another state: %s" % [k, o.state]); other.rows(); other.history(r.party); other.release()
## All of them again in an evening with other planes: once two days later, once as if no time had passed
func _days_later() -> void:
	await fresh({"seed": 21}); var last := 0.0
	for k: String in disks: var x := BossRequests.new(b); x.lay(disks[k][0], 50.0); ok(x.open().is_empty(), "%s: still open after two days" % k); last = maxf(last, disks[k][2]); for i in 30: x.tick(1.0)
	b.time = maxf(b.time, last + 90.0); var all := {}; for k: String in disks: var x := BossRequests.new(b); x.lay(disks[k][0], 0.0); all[k] = x
	for i in 1500: rig.step(); for k: String in all: all[k].tick(1.0)
	for k: String in all:
		var x: BossRequests = all[k]; var o := x.one(disks[k][1]); ok(not o.is_empty(), "%s: lost on the way" % k); if o.is_empty(): continue
		x.rows(); x.history(o.party); x.card(o.id); if disks[k][3] != "": ok(o.state in ["let_go", "kept", "late", "broken"], "%s: the plane has gone, and it still says %s" % [k, o.state])
	print("  days later, other planes: %s" % [all.keys().map(func(k: String) -> String: return k + " " + str(all[k].one(disks[k][1]).get("state", "?")))]); for k: String in all: all[k].release()

# ------------------------------------------------------------------ an evening of them
## They ring by themselves for two hours: how often, about what, and nobody says the same thing twice in a row
func _evening() -> void:
	await fresh({"hour": 17.2, "seed": 9, "boss_bot": args.get("bot", "trust")}); b.phones.requests = q; q.on = true; var said := {}; var twice := 0; var most := [0]; var rings := [0]; b.rang.connect(func(_c: Dictionary) -> void: rings[0] += 1)
	q.rang.connect(func(r: Dictionary) -> void: var n: int = q.open().size(); most[0] = maxi(most[0], n); print("     %s %-8s %s" % [b.clock(b.time), r.kind, q.name_of(r.party)]))
	var t := b.time + 7200.0; var tick := 0
	while b.time < t:
		rig.step(); tick += 1; if tick % 5 != 0: continue
		for c: Dictionary in b.phones.waiting(): if c.rings_s > 6.0: b.phones.pick_up(c.id)
		for d: Dictionary in b.decisions.duplicate(): if int(d.call) >= BossRequests.FIRST: b.answer(d.id, d.options[b.rng.randi() % d.options.size()].id)
		for r: Dictionary in q.list: if r.has("first") and not r.has("_seen"): r._seen = true; twice += int(said.has(r.first)); said[r.first] = true
		for w: String in b.talk.waiting.keys(): if b.talk.waiting[w].matter == "request": b.talk.decide(w, b.talk.waiting[w].options[0].id)
	var n: int = q.list.size(); var kinds := {}; for r: Dictionary in q.list: kinds[r.kind] = kinds.get(r.kind, 0) + 1
	print("  evening: %d requests in two hours, at most %d open, %s, ends %s" % [n, most[0], kinds, q.list.map(func(r: Dictionary) -> String: return r.state)])
	ok(n >= 12 and n <= 26, "%d requests in two hours" % n); ok(kinds.size() >= 4, "only %s" % kinds); ok(most[0] <= 5, "%d at once" % most[0]); ok(twice == 0, "%d sentences were heard twice" % twice); ok(rings[0] >= n, "the telephone does not ring"); ok(b.phones._wait.is_empty(), "the nine old calls ring as well")
	var sum := 0.0; for e: Dictionary in b.day.entries: if str(e.text).begins_with("Kept: ") or str(e.text).begins_with("Not kept: "): sum += absf(e.points)
	ok(sum <= 6.5, "%.1f points in two hours" % sum); await _page(q)
	# the whole evening on paper, with the memory of the game
	var paper := BossMemory.of(b); ok(paper.has("requests") and paper.requests.list.size() == n, "the evening forgets them"); var disk: Dictionary = bytes_to_var(var_to_bytes(paper)); b.phones.requests = null
	await fresh({"hour": 19.3, "seed": 9}); b.phones.requests = q; BossMemory.into(b, disk, 0.0); ok(q.list.size() == n, "%d of %d after loading" % [q.list.size(), n]); go(900.0); q.rows(); b.phones.requests = null; q = null

# ------------------------------------------------------------------ the page "Agreed"
class Glass extends BossPanel:
	var page := BossAgreedPage.new(self)
	func paint() -> void: top("Talk"); page.paint()
var lines := []
func _heard(_ci: CanvasItem, p: Vector2, w: float, fs: int, s: String, full: String) -> void: lines.append([Rect2(p.x, p.y - fs * 0.74, w, fs * 0.78), s, full, fs])
func _page(x: BossRequests) -> void:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; BossMode.brain = b; var v := SubViewport.new(); v.size = Vector2i(800, 770); v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(v); var g := Glass.new(); g.size = v.size; v.add_child(g)
	for show: String in ["all", "me", "others", "over"]:
		g.page.show = show; for i in 4: await tree.process_frame
		UiKit.spy = _heard; lines.clear(); g.queue_redraw(); await tree.process_frame; await tree.process_frame; UiKit.spy = Callable(); ok(lines.size() > 4, "agreed, %s: nothing is written there" % show)
		for l: Array in lines:
			ok(l[1] == l[2], "agreed: “%s” is cut to “%s”" % [l[2], l[1]]); ok(l[3] >= 19, "agreed: “%s” is only %d high" % [l[1], l[3]]); ok(Rect2(-1, -1, 802, 772).encloses(l[0]), "agreed: “%s” leaves the glass" % l[1])
		for i in lines.size(): for j in range(i + 1, lines.size()): ok(not lines[i][0].grow(-2.0).intersects(lines[j][0].grow(-2.0)) or lines[i][1] == lines[j][1], "agreed: “%s” over “%s”" % [lines[j][1], lines[i][1]])
		g.page.turn(1); g.page.wheel(Vector2.ZERO, -1)
		if args.has("out"): await RenderingServer.frame_post_draw; v.get_texture().get_image().save_png("%s/agreed_%s.png" % [args.out, show])
	ok(x.rows().size() > 0, "the page is empty after an evening"); v.queue_free(); BossMode.brain = null; await tree.process_frame

# ------------------------------------------------------------------ others see to it, taking it back, not calling back
func _asked(kind: String) -> Dictionary:
	var r := _call(kind); if not r.is_empty(): q.pick_up(r.id)
	return r
func _people() -> void:
	await _ground("connect"); b.staff.p.ramp.tired = 10.0; b.staff.p.liaison.tired = 10.0
	var r := _asked("connect"); ok(not r.is_empty(), "nobody to give away"); if r.is_empty(): return
	q.say(r.id, "to:ramp"); ok(r.state == "passed" and q.rows()[0].held == "ramp", "Tomas has not got it"); until(func() -> bool: return r.state != "passed", 200.0); ok(r.state == "promised" and r.held == "ramp", "Tomas: %s" % r.state); var l := q.look(r); ok(l.state in ["on", "done"], "Tomas said yes and did nothing: %s" % l.now); ok(q.book.one(r.word).who == "ramp", "it is not his word in the book")
	# back again: costs less than breaking it, and nobody runs any more
	var f: float = q.faith.get(r.party, 0.0); q.back(r.id); ok(r.state == "let_go" and q.faith[r.party] < f and q.faith[r.party] > f - 4.0, "taken back costs %.1f" % (f - q.faith[r.party])); ok(q.book.one(r.word).state == "back", "the book still waits")
	# somebody tired forgets it, and one sees that nothing has happened
	b.staff.p.ramp.tired = 100.0; b.staff.p.ramp.skill = 0.3; ok(BossRequests.forgets(b.staff.p.ramp) > 0.3, "nobody ever forgets"); var fresh_: Dictionary = {"tired": 20.0, "skill": 0.8}; ok(BossRequests.forgets(fresh_) == 0.0, "somebody awake forgets")
	# you said you would ring
	r = _asked("line"); if r.is_empty(): return
	q.say(r.id, "later"); var w: int = r.word; ok(q.book.one(w).state == "open", "a call back is no word"); f = q.trust("firm"); until(func() -> bool: return r.state != "callback", 900.0); ok(q.trust("firm") < f - 3.0, "forgetting to ring costs nothing"); ok(r.state == "rings" and q.book.one(w).state == "broken", "he does not ring again: %s" % r.state)
	q.pick_up(r.id); ok(r.text.begins_with("You said you'd call"), "he has forgotten it too: %s" % r.text); q.say(r.id, "no"); ok(r.state == "declined", "no is not no")
	# the same caller with much trust and with none
	q.faith.firm = 95.0; var tells := 0; var short_ := 0
	for i in 12:
		q._last.clear(); var s := q.call_in("line"); if s.is_empty(): continue
		q.pick_up(s.id); tells += int(not s.told.is_empty()); q.say(s.id, "no")
	q.faith.firm = 10.0; var asks := 0
	for i in 12:
		q._last.clear(); var s := q.call_in("line"); if s.is_empty(): continue
		q.pick_up(s.id); asks += int(not s.told.is_empty()); var x := q.say(s.id, "but:late"); short_ += int(not x.ok); q.say(s.id, "no")
	ok(tells > asks + 4, "trust changes nothing: he says why %d times and %d times" % [tells, asks]); ok(short_ > 8, "without trust he agrees to everything"); print("  trust: tells it by himself %d of 12 and %d of 12, refuses the later time %d of 12" % [tells, asks, short_])
	# he switches anyway
	ok(until(func() -> bool: return b.w.f.faults.has("feed_north") or b.w.f.faults.has("feed_south"), 2400.0), "without trust they still wait for a yes"); ok(until(func() -> bool: return not b.w.f.faults.has("feed_north") and not b.w.f.faults.has("feed_south"), 2400.0), "the line never comes back")

# ------------------------------------------------------------------ two want the same person
func _claims() -> void:
	await _ground("line"); b.staff.p.bea.tired = 10.0; b.upkeep.slots.clear(); var r := _asked("line"); ok(not r.is_empty(), "nobody wants the electrician"); if r.is_empty(): return
	q.say(r.id, "yes"); var c := BossClaims.new(b, q); ok(c.find().filter(func(x: Dictionary) -> bool: return x.who == "electric" and x.sides.any(func(s: Dictionary) -> bool: return s.kind == "slot")).is_empty(), "a clash before there is one")
	b.staff.p.electric.task = {}; b.upkeep.stock.lamp = 3; ok(b.upkeep.plan("runway_lights", r.terms.t0 - 60.0, "electric", true).ok, "his other work cannot be planned"); var l := c.find().filter(func(x: Dictionary) -> bool: return x.who == "electric" and x.sides.any(func(s: Dictionary) -> bool: return s.kind == "slot") and x.sides.any(func(s: Dictionary) -> bool: return s.kind == "promise"))
	ok(l.size() == 1, "%d claims on the electrician" % l.size()); if l.is_empty(): return
	var k: Dictionary = l[0]; var one := c.hear(k.id, 0); var two := c.hear(k.id, 1); ok(one.ok and two.ok and one.text != two.text and one.who != two.who, "both must say why: %s / %s" % [one.text, two.text]); print("  claim: %s\n     %s: %s\n     %s: %s" % [c.opening(k), one.who, one.text, two.who, two.text])
	ok(c.hear(k.id, 0).text != one.text, "he only says the same again"); var card := c.card(k.id); ok(card.heard.size() == 2 and card.sides.all(func(s: Dictionary) -> bool: return s.why != ""), "the card does not know both"); ok(card.options.any(func(o: Dictionary) -> bool: return o.id == "home" or o.id == "other"), "no third way")
	for o: Dictionary in card.options: for w: String in JUDGE: ok(not (" " + (o.label + " " + o.note).to_lower() + " ").contains(" " + w + " "), "claim: “%s, %s” says what one should do" % [o.label, o.note])
	ok(c.find().is_empty() or not c.find().any(func(x: Dictionary) -> bool: return x.id == k.id), "the same clash twice"); var d: Dictionary = bytes_to_var(var_to_bytes(c.save())); var again := BossClaims.new(b, q); again.lay(d); ok(again.one(k.id).heard == [0, 1] and again.one(k.id).state == "open", "lost in the middle"); again.lay(d, 30.0); ok(again.open().is_empty(), "still open after a day"); again.lay(JSON.parse_string(JSON.stringify(c.save()))); ok(again.one(k.id).heard == [0, 1], "it does not fit on paper")
	var side := 0 if k.sides[0].kind == "promise" else 1; ok(c.decide(k.id, "first:%d" % side).ok and k.state == "settled", "one cannot decide"); var s2: Array = b.upkeep.slots.filter(func(s: Dictionary) -> bool: return s.machine == "runway_lights" and s.state == "planned"); ok(s2.size() == 1 and s2[0].t0 > r.terms.t0 + 300.0, "the other one does not wait"); ok(BossPromise._slot(b, "grid", r.terms.t0 - 420.0, r.terms.t0 + 360.0).size() > 0, "nobody goes to the switch")
	# decided without asking the other side: it is remembered
	b.staff.p.guard.tired = 90.0; b.staff.p.guard.task = {}; b.staff.p.guard.state = "free"; b.upkeep.cond.fence = 30.0; b.upkeep.plan("fence", b.time + 120.0, "guard", true); l = c.find().filter(func(x: Dictionary) -> bool: return x.who == "guard"); ok(not l.is_empty(), "a tired man is nobody's business"); if l.is_empty(): return
	var bond: float = b.staff.p.guard.bond; var rest: int = 0 if l[0].sides[0].kind == "rest" else 1; c.decide(l[0].id, "first:%d" % (1 - rest)); ok(b.staff.p.guard.bond < bond - 2.0, "he does not mind that nobody asked"); for i in 3: c.tick(1.0)

# ------------------------------------------------------------------ 18:00
func _change() -> void:
	await fresh({"hour": 17.65, "seed": 12}); go(60.0); var h := BossHandover.new(b, q); b.staff.p.ramp.tired = 80.0; b.staff.p.electric.tired = 80.0
	b.gates.close("33", 0, "Closed by the police"); b.gates.close("35", 0, "A hole in the ground"); b.upkeep.stock.lamp = 2; b.upkeep.plan("approach_lights", b.time + 3000.0, "electric", true)
	var step := func() -> void: rig.step(); q.tick(1.0); h.tick(1.0)
	var r := _asked("fuel"); if not r.is_empty(): q.say(r.id, "to:liaison")
	var most := 2000; while h.state == "" and most > 0: step.call(); most -= 1
	ok(h.state == "talk", "nobody writes anything down before 18:00"); ok(Sim.hour > 17.7 and Sim.hour < 18.0, "at %.2f" % Sim.hour); for t: Dictionary in h.list: if t.kind in ["stand", "slot"]: t.told = ""
	var keys: Array = h.list.map(func(t: Dictionary) -> String: return t.key); ok(keys.has("stand:33") and keys.has("stand:35") and keys.any(func(x: String) -> bool: return x.begins_with("slot:")), "not everything is on the list: %s" % [keys])
	ok(h.tell("stand:33").ok, "one cannot pass it on"); ok(h.left() < BossHandover.MINUTES, "talking takes no time"); var paper: Dictionary = bytes_to_var(var_to_bytes(h.save())); var x := BossHandover.new(b, q); x.lay(paper); ok(x.state == "talk" and x.one("stand:33").told == "boss", "lost in the middle")
	var name_: String = b.staff.p.ramp.short; most = 2000; while h.state != "done" and most > 0: step.call(); most -= 1
	print("  18:00: gone %s, still at it %s" % [h.gone, h.stay]); ok(h.gone.size() + h.stay.size() >= 4, "nobody goes home"); most = 1500; while h.stay.has("ramp") and most > 0: step.call(); most -= 1      # he finishes what he is at, and goes then
	ok(not h.stay.has("ramp"), "he never goes home")
	ok(h.state == "done" and b.staff.p.ramp.short != name_, "nobody has come: %s" % h.state); ok(b.staff.p.ramp.tired < 20.0, "the new one is tired already"); ok(h.knows("stand:33") and not h.knows("stand:35"), "they know %s, %s" % [h.knows("stand:33"), h.knows("stand:35")])
	print("  18:00: %d things, %d passed on, %d not: %s" % [h.list.size(), h.list.filter(func(t: Dictionary) -> bool: return t.told != "").size(), h.lost.size(), h.lost.map(func(t: Dictionary) -> String: return t.text)]); var heard := []; b.line.connect(func(who: String, t: String, _how: String) -> void: heard.append(who + ": " + t)); for i in 600: step.call()
	ok(heard.any(func(t: String) -> bool: return t.contains("stand 35")), "nobody wonders about stand 35"); ok(not heard.any(func(t: String) -> bool: return t.contains("stand 33") and t.contains("Nobody told me")), "he asks about what he was told"); ok(h.knows("stand:35"), "he never finds out"); paper = bytes_to_var(var_to_bytes(h.save())); x = BossHandover.new(b, q); x.lay(paper, 0.0); ok(x.state == "done" and b.staff.p.ramp.short == "Ivo", "the relief has gone again"); x.lay(paper, 40.0); ok(x.state == "", "the next evening begins with the old change-over"); x.lay({"list": [3, {}], "gone": ["nobody"], "lost": "x"}); x.tick(1.0)
	if not r.is_empty(): q.rows()
