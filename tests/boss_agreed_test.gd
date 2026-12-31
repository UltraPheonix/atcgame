extends "res://tests/boss_requests_test.gd"
## An evening in which the requests ring by themselves, through the telephone and the decisions of the game, with a boss who works (--bot=nothing: one who does not). Then the page "Agreed"
## with all that has come together (--out=DIR draws it), the memory of the game, and what happens when others see to it.
func run() -> Array: arguments(); await timed("others see to it", _people); await timed("an evening", _evening); return done()

# ------------------------------------------------------------------ an evening of them
## They ring by themselves for an hour and a half: how often, about what, and nobody says the same thing twice in a row
func _evening() -> void:
	await fresh({"hour": 17.2, "seed": 9, "boss_bot": args.get("bot", "trust"), "boss_requests": true}); q = b.phones.requests; ok(q != null and q.on, "the requests are not connected"); if q == null: return
	b.phones._next = 0.0; q._next = 60.0; var said := {}; var twice := 0; var most := [0]; var rings := [0]; b.rang.connect(func(_c: Dictionary) -> void: rings[0] += 1)
	q.rang.connect(func(r: Dictionary) -> void: var n: int = q.open().size(); most[0] = maxi(most[0], n); print("     %s %-8s %s" % [b.clock(b.time), r.kind, q.name_of(r.party)]))
	var t := b.time + 5400.0; var tick := 0
	while b.time < t:
		rig.step(); tick += 1; if tick % 5 != 0: continue
		for c: Dictionary in b.phones.waiting(): if c.rings_s > 6.0: b.phones.pick_up(c.id)
		for d: Dictionary in b.decisions.duplicate(): if int(d.call) >= BossRequests.FIRST: b.answer(d.id, d.options[b.rng.randi() % d.options.size()].id)
		for r: Dictionary in q.list: if r.state == "callback" and r.id % 2 == 0 and b.time - r.t > 60.0: var x := b.phones.call_back(r.id); ok(not x.ok or r.party.begins_with("own:") or b.decisions.any(func(d: Dictionary) -> bool: return int(d.call) == r.id), "he rings back, and has no question in front of him")
		for r: Dictionary in q.list: if r.has("first") and not r.has("_seen"): r._seen = true; twice += int(said.has(r.first)); said[r.first] = true
		for w: String in b.talk.waiting.keys(): if b.talk.waiting[w].matter == "request": b.talk.decide(w, b.talk.waiting[w].options[0].id)
	var n: int = q.list.size(); var kinds := {}; for r: Dictionary in q.list: kinds[r.kind] = kinds.get(r.kind, 0) + 1
	print("  evening: %d requests in an hour and a half, at most %d open, %s, ends %s" % [n, most[0], kinds, q.list.map(func(r: Dictionary) -> String: return r.state)])
	ok(n >= 3 and n <= 8, "%d requests in an hour and a half" % n); ok(kinds.size() >= 3, "only %s" % kinds); ok(most[0] <= 5, "%d at once" % most[0]); ok(twice == 0, "%d sentences were heard twice" % twice); ok(rings[0] >= n - int(kinds.get("own", 0)), "the telephone does not ring"); ok(b.phones._wait.is_empty(), "the nine old calls ring as well")
	var sum := 0.0; for e: Dictionary in b.day.entries: if str(e.text).begins_with("Kept: ") or str(e.text).begins_with("Not kept: "): sum += absf(e.points)
	ok(sum <= 6.5, "%.1f points in an hour and a half" % sum); await _page(q)
	# the whole evening on paper, with the memory of the game
	var paper := BossMemory.of(b); ok(paper.has("requests") and paper.requests.list.size() == n, "the evening forgets them"); var disk: Dictionary = bytes_to_var(var_to_bytes(paper)); 
	await fresh({"hour": 19.3, "seed": 9, "boss_requests": true}); q = b.phones.requests; BossMemory.into(b, disk, 0.0); ok(q.list.size() == n, "%d of %d after loading" % [q.list.size(), n]); for i in 900: rig.step()
	q.rows(); q = null
	await fresh(); ok(b.phones.requests == null and b.phones.claims == null, "cfg boss_requests: false, and they ring all the same"); q = null

# ------------------------------------------------------------------ the page "Agreed"
var lines := []
func _heard(_ci: CanvasItem, p: Vector2, w: float, fs: int, s: String, full: String) -> void: lines.append([Rect2(p.x, p.y - fs * 0.74, w, fs * 0.78), s, full, fs])
## The real Talk screen, tab "Agreed": everything that is promised stands there, open first, and nothing is cut off. A touch shows the thing on its own screen, the buttons do what they say
func _page(x: BossRequests) -> void:
	var tree: SceneTree = Engine.get_main_loop(); await tree.process_frame; BossMode.brain = b; var v := SubViewport.new(); v.size = PanelRegistry.P["boss_phone"].res; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; tree.root.add_child(v)
	var g: BossPanel = PanelScreen.make_content("boss_phone"); g.size = v.size; v.add_child(g); g.hand.forget(); g.hand.talk_page = "agreed"; b.incidents.minds.promise(b.staff.seat.TWR, "break", 1200.0); var l: Array = g.agreed.rows()
	ok(l.size() == x.rows().size() + 1 and l.any(func(r: Dictionary) -> bool: return r.id < 0 and r.waits), "a break you have promised is not on the page"); for i in range(1, l.size()): ok(not l[i - 1].over or l[i].over, "what is over stands above what is open")
	for turn: int in 4:
		for i in 4: await tree.process_frame
		UiKit.spy = _heard; lines.clear(); g.queue_redraw(); await tree.process_frame; await tree.process_frame; UiKit.spy = Callable(); ok(lines.size() > 4, "agreed: nothing is written there")
		if turn == 0: ok(lines.any(func(q_: Array) -> bool: return q_[1].begins_with("Agreed")), "the Talk screen has no tab for it: %s" % [lines.map(func(q_: Array) -> String: return q_[1])]); var by: String = b.clock(l[0].by); ok(lines.any(func(q_: Array) -> bool: return q_[1] == BossBrain.up(str(l[0].what)).replace(" by " + by, "")), "what is agreed does not stand there: %s" % l[0].what); ok(lines.any(func(q_: Array) -> bool: return by in q_[1]), "it does not say by when: %s" % by)
		for q_: Array in lines: ok(q_[1] == q_[2], "agreed: “%s” is cut to “%s”" % [q_[2], q_[1]]); ok(q_[3] >= 19, "agreed: “%s” is only %d high" % [q_[1], q_[3]]); ok(Rect2(-1, -1, 802, 772).encloses(q_[0]), "agreed: “%s” leaves the glass" % q_[1])
		for i in lines.size(): for j in range(i + 1, lines.size()): ok(not lines[i][0].grow(-2.0).intersects(lines[j][0].grow(-2.0)) or lines[i][1] == lines[j][1], "agreed: “%s” over “%s”" % [lines[j][1], lines[i][1]])
		if args.has("out"): await RenderingServer.frame_post_draw; v.get_texture().get_image().save_png("%s/agreed_%d.png" % [args.out, turn])
		g.turn(1); g.wheel(Vector2.ZERO, -1)
	v.queue_free(); BossMode.brain = null; await tree.process_frame

# ------------------------------------------------------------------ others see to it, taking it back, not calling back
func _people() -> void:
	await _ground(["connect"]); b.staff.p.ramp.tired = 10.0; b.staff.p.liaison.tired = 10.0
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
