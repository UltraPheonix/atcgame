extends RefCounted
## The book of the desk (boss/book.gd): words stay as they were first said, a correction marks the old one, what is late becomes late by itself, everything survives saving, and an evening that is laid
## out again writes nothing. The clerk (boss/clerk.gd) writes into it what is reported, ordered and promised, and never what nobody has said. Then an evening with a real brain: what stands in the book after ten minutes still stands there after leaving and coming back, about the same incidents.
const Rig := preload("res://tests/boss_rig_test.gd")
var fails := []; var heard: Array = []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func run() -> Array:
	_alone(); await _evening(); await _clerk(); return fails

func _book() -> BossBook: var k := BossBook.new(); heard = []; k.written.connect(func(e: Dictionary) -> void: heard.append([e.id, e.get("state", "fact")])); return k
func _alone() -> void:
	var k := _book(); k.tick(100.0); ok(k.facts().is_empty() and k.words().is_empty() and k.latest("wx").is_empty(), "a new book is not empty")
	var a := k.fact("inc:3", "Fuel on the apron, 40 m.", "tug", "seen"); k.tick(160.0); var c := k.fact("inc:3", "It is water.", "ramp", "seen", "confirmed", a); var o := k.fact("wx", "Fog by six.", "liaison")
	ok(a > 0 and c > a and o > c, "ids %d %d %d" % [a, c, o]); var l := k.facts("inc:3"); ok(l.size() == 2 and l[0].id == a and l[1].id == c, "oldest first"); ok(k.facts().size() == 3, "all facts")
	ok(l[0].text == "Fuel on the apron, 40 m." and l[0].sure == "wrong" and l[0].t == 100.0, "the first words were changed: %s" % l[0]); ok(l[1].fixes == a and l[1].was == l[0].text and l[1].sure == "confirmed" and l[1].t == 160.0, "the correction: %s" % l[1])
	ok(k.latest("inc:3").id == c, "latest"); var e := k.fact("inc:3", "No, fuel after all.", "tug", "seen", "reported", c); ok(k.latest("inc:3").id == e, "latest after two corrections"); ok(k.fact("wx", "?", "guard", "smelled", "sure", 999) > 0 and k.latest("wx").how == "told" and k.latest("wx").sure == "reported" and k.latest("wx").fixes == 0, "unknown words are not caught")
	var w := k.word("inc:3", "There at 17:01.", "olav", "boss", 200.0); var never := k.word("cs:SKL1412", "SKL1412 leaves first.", "boss", "caller:Skylink"); k.tick(199.0); ok(k.words("inc:3", "open").size() == 1, "late too early")
	k.tick(200.5); ok(k.words("inc:3", "late").size() == 1 and heard[-1] == [w, "late"], "it does not become late: %s" % [heard[-1]]); var n := heard.size(); k.tick(201.0); ok(heard.size() == n, "late is said twice")
	k.settle(w, "kept", "There at 17:03."); ok(k.words("inc:3")[0].state == "kept" and k.words("inc:3")[0].note == "There at 17:03." and k.words("inc:3")[0].text == "There at 17:01." and heard[-1] == [w, "kept"], "settle"); n = heard.size(); k.settle(w, "kept"); k.settle(w, "nonsense"); k.settle(4711, "kept"); k.settle(a, "kept"); ok(heard.size() == n and k.facts("inc:3")[0].size() == 9, "settle does something it should not")
	k.tick(1.0e6); ok(k.words("cs:SKL1412", "open").size() == 1, "a word without a time became late")
	# ---- on the glass each thing stands once, from whoever is surest (it stood there twice: Walter said so, then Ops 1 had seen the same)
	var row := func(id: int, text: String, who: String, sure: String) -> Dictionary: return {"id": id, "text": text, "who": who, "sure": sure}
	var page: GDScript = load("res://boss/panels/incidents.gd"); var once := func(l_: Array) -> Array: return page.once(l_).map(func(f: Dictionary) -> int: return f.id)
	ok(once.call([row.call(3, "Forty birds.", "ops1", "confirmed"), row.call(2, "Forty birds.", "walter", "reported"), row.call(1, "Some birds.", "walter", "reported")]) == [3, 1], "the same thing stands there twice")
	ok(once.call([row.call(2, "Forty birds.", "bea", "reported"), row.call(1, "Forty birds.", "walter", "reported")]) == [1], "two who say the same: not the first one")
	ok(once.call([row.call(3, "It is fuel.", "ops1", "confirmed"), row.call(2, "It is water.", "walter", "reported"), row.call(1, "It is fuel.", "tug", "wrong")]) == [3, 2, 1], "what was wrong, or is different, has disappeared")
	# ---- saved, through the real writer
	ok(Keep.write("user://book_test.json", {}, {"book": k.save()}) == "", "cannot be written"); var d: Dictionary = Keep.read("user://book_test.json").state; Keep.erase("user://book_test.json")
	var q := _book(); q.lay(d.book); ok(heard.is_empty(), "laying it out sends signals"); ok(q.facts() == k.facts() and q.words() == k.words(), "not the same after saving"); ok(typeof(q.facts()[0].id) == TYPE_INT and q.one(c).fixes == a, "numbers changed their kind")
	var m := q.fact("wx", "Rain.", "liaison"); ok(m > k.facts()[-1].id and m > never, "a number is used twice"); q.settle(never, "broken", "It left third."); ok(q.words("cs:SKL1412", "broken").size() == 1 and k.words("cs:SKL1412", "open").size() == 1, "the copy is not a copy")
	q = _book(); q.lay(d.book, -50.0); ok(q.facts()[0].t == 50.0 and q.words("inc:3")[0].due == 150.0 and q.words("cs:SKL1412")[0].due == -1.0, "shift"); q.away("While you were away."); ok(q.words("", "open").is_empty() and heard.is_empty(), "away")
	q.lay({"facts": [1, {}, {"id": 1}, {"id": "x", "t": 1.0, "key": "wx", "text": "?", "who": ""}], "words": "no"}); ok(q.facts().is_empty(), "a damaged file"); q.quiet = true; ok(q.fact("wx", "Fog.", "bea") == 0 and q.word("wx", "Fog.", "bea", "boss") == 0 and q.facts().is_empty() and heard.is_empty(), "it writes while it is quiet")
	# ---- a long evening does not grow for ever
	q = _book(); var first := q.word("wx", "Never forgotten.", "bea", "boss"); var t0 := Time.get_ticks_usec(); for z in 4000: q.settle(q.word("inc:%d" % (z % 40), "Word %d" % z, "bea", "boss", 5.0), "kept"); q.fact("inc:%d" % (z % 40), "Fact %d" % z, "bea")
	ok(q.facts().size() == BossBook.MOST and q.words().size() == BossBook.MOST and q.words()[0].id == first and q.facts()[-1].text == "Fact 3999", "grows: %d facts, %d words" % [q.facts().size(), q.words().size()]); var sum := 0; for z in 40: sum += q.facts("inc:%d" % z).size()
	ok(sum == BossBook.MOST, "the pages by key do not fit: %d" % sum); print("  4000 facts and 4000 words in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))

func _evening() -> void:
	var rig := Rig.new(); var b := await rig.start({"seed": 7}); rig.go(1200.0); var i: Dictionary = b.incidents.list[0] if not b.incidents.list.is_empty() else {}; ok(not i.is_empty(), "nothing is open after twenty minutes"); if i.is_empty(): rig.stop(); return
	for x: Dictionary in b.incidents.list: b.book.fact("inc:%d" % x.id, "Test, " + x.title, x.told.who); b.book.word("inc:%d" % x.id, "Test, soon.", x.told.who, "boss", b.time + 3000.0)
	ok(absf(b.book.now - b.time) < 0.01, "the book has another clock"); var was := {}; for x: Dictionary in b.incidents.list: was[x.id] = x.kind
	var facts := b.book.facts().size(); var words := b.book.words().size(); var s := BossMemory.of(b); ok(Keep.write("user://book_test.json", {}, {"boss": s}) == "", "cannot be written"); s = Keep.read("user://book_test.json").state.boss; Keep.erase("user://book_test.json"); rig.stop()
	b = await rig.start({"seed": 9}); heard = []; b.book.written.connect(func(e: Dictionary) -> void: heard.append(e)); BossMemory.into(b, s); ok(heard.is_empty(), "coming back writes %d entries" % heard.size()); ok(b.book.facts().size() == facts and b.book.words().size() == words, "%d facts were %d, %d words were %d" % [b.book.facts().size(), facts, b.book.words().size(), words])
	for x: Dictionary in b.incidents.list: ok(was.get(x.id, "") == x.kind, "incident %d was %s and is %s" % [x.id, was.get(x.id, "nothing"), x.kind]); ok(b.incidents.get_one(x.id) == x, "incident %d cannot be found by its number" % x.id)
	ok(not b.incidents.list.is_empty(), "nothing came back"); ok(b.incidents.list.all(func(x: Dictionary) -> bool: return x.id < b.incidents._next), "a number would be given twice"); rig.go(60.0); ok(absf(b.book.now - b.time) < 0.01, "the book stands still"); rig.stop()
	b = await rig.start({"seed": 9}); BossMemory.into(b, s, 5.0); ok(b.book.words("", "open").is_empty() and b.book.facts().size() >= facts, "after five hours the team has not seen to it"); rig.stop()

## One incident from the first call to its end: who said what when, a time that stays as it was first said, and nothing on paper before somebody has been there
func _clerk() -> void:
	var rig := Rig.new(); var b := await rig.start({"seed": 5}); rig.go(30.0); var i := {}; for r: String in b.trust.on: b.trust.on[r] = false      # nobody starts by himself: it is the boss who waits for the call
	for k: String in ["breaker_trips", "drain", "pump_stops", "fence", "aerial_wet"]: if i.is_empty() and b.incidents.can(k): i = b.incidents.start(k)
	if i.is_empty(): ok(false, "no incident for the clerk"); rig.stop(); return
	i.bogus = false; i.sure = false; var key := BossClerk.key(i); var f: Array = b.book.facts(key); ok(f.size() == 1 and f[0].text == i.told.text and f[0].who == i.told.who and f[0].sure == "reported" and f[0].how == BossClerk._how(i), "the first call: %s, told %s" % [f, i.told]); ok(b.clerk.look(i).new and b.clerk.look(i).told and b.clerk.look(i).mine, "its mark: %s" % b.clerk.look(i))
	b.clerk.opened(i.id); ok(not b.clerk.look(i).new, "still new after he has opened it"); ok(b.clerk.who_until(i)[0] == "nobody", "somebody is on it: %s" % [b.clerk.who_until(i)]); var secret := b.clerk.machine_words(i); ok(not f.any(func(q: Dictionary) -> bool: return secret.has(q.text)), "the machine's own words before anybody has looked")
	# one truth about who has it: the list says the same as the head of the page, and it is his, not the boss's
	var had: String = i._handed; for w0: String in ["you", "person"]: i.waits = w0; i._handed = "walter"; ok(b.clerk.who_until(i)[0] == "Walter sees it through" and not b.clerk.mine(i), "the list says of what Walter has: %s" % [b.clerk.who_until(i)])
	i._handed = had; i.waits = "you"
	var who := ""; for o: Dictionary in b.incidents.orders(i.id): if who == "" and o.group == "send" and o.ok and b.staff.p.has(o.who) and not b.staff.busy(o.who): who = o.who; b.incidents.order(i.id, o.id, true)
	ok(who != "", "nobody can be sent"); if who == "": rig.stop(); return
	rig.go(2.0); var w: Array = b.book.words(key, "open").filter(func(q: Dictionary) -> bool: return q.who == who); ok(w.size() == 1 and w[0].text == BossClerk.WAY and w[0].due > b.time, "he does not say when he is there: %s" % [w]); if w.is_empty(): rig.stop(); return
	ok(b.clerk.says(who)[0] == "there " + b.clock(w[0].due) and b.clerk.who_until(i)[0].ends_with(b.clock(w[0].due)), "the screens give another time: %s, %s" % [b.clerk.says(who), b.clerk.who_until(i)]); var t: Dictionary = b.staff.p[who].task; var n := 0
	while t.state == "going" and n < 200: rig.go(5.0); n += 1
	rig.go(2.0); ok(b.book.one(w[0].id).state == "kept" and str(b.book.one(w[0].id).note).begins_with("Arrived"), "he is there, and the word is %s" % b.book.one(w[0].id)); ok(b.book.facts(key).any(func(q: Dictionary) -> bool: return q.who == who and q.sure == "confirmed"), "he sees nothing: %s" % [b.book.facts(key)])
	# the talk with him: before his answer stands what he was told, as it is said to him; and no codes for places
	var l: Array = b.clerk.talk(who); var at := -1; for q in l.size(): if at < 0 and l[q].me: at = q
	ok(at >= 0 and str(l[at].text).ends_with("please go there.") and at + 1 < l.size() and not l[at + 1].me and l[at + 1].t == l[at].t, "his answer stands alone: %s" % [l])
	ok(not b.clerk.talk("ingrid").any(func(q: Dictionary) -> bool: return q.me and "go there" in q.text), "the order stands with somebody else too"); ok(b.clerk.words_of("hand:olav.") == "Olav, see this one through.", b.clerk.words_of("hand:olav."))
	ok(b.clerk.doing({"doing": "", "place": "desk:DEL"}) == "at Delivery" and b.clerk.doing({"doing": "taking over GND", "place": "stairs"}) == "taking over Ground" and b.clerk.doing({"doing": "", "place": "workshop"}) == "in the workshop", "where somebody is: %s" % b.clerk.doing({"doing": "", "place": "desk:DEL"}))
	ok(not b.clerk.on_his_own(i, w[0]), "he was sent, and the screen says he went without an order"); i.story = i.story.filter(func(q: Dictionary) -> bool: return q.who != "boss"); b.staff.p[who].task.alone = true; ok(b.clerk.on_his_own(i, w[0]), "nobody sent him, and the screen says it was an order")
	# it takes longer than he said: his word stays, then it is late; only when he says so there is a new one
	w = b.book.words(key).filter(func(q: Dictionary) -> bool: return q.who == who and q.state == "open"); ok(w.size() == 1 and w[0].due > b.time, "he does not say how long: %s" % [w]); if w.is_empty(): rig.stop(); return
	var said: float = w[0].due; t.left += 900.0; t.work += 900.0; b.mute = true; rig.go(3.0); b.mute = false; ok(b.book.one(w[0].id).due == said and b.clerk.end_of(i) == said, "the glass knows it before he has said it"); b.say(who, "It takes longer than I thought."); ok(b.book.one(w[0].id).state == "back" and b.clerk.end_of(i) > said + 300.0, "his new time does not count: %s" % [b.book.words(key)])
	# a time that has passed says by how much; a pilot's words are not what the controller has seen; places as short as people say them
	var d: Array = b.clerk.due({"due": b.time - 60.0, "state": "late", "text": "Mend it"}); ok(d == ["said %s, 1 min over" % b.clock(b.time - 60.0), true], "a promise that has passed: %s" % [d])
	ok(BossClerk._how({"_k": {"src": "plane"}, "sure": true}) == "heard" and BossClerk._how({"_k": {"place": "desk"}, "sure": true}) == "told" and BossClerk._how({"_k": {}, "sure": true}) == "seen", "who has seen it himself")
	ok(b.clerk.place({"where": "Runway 27R", "ref": {}}) == "27R" and b.clerk.place({"where": "Gate 16, NTC218", "ref": {}}) == "gate 16", "short places: %s, %s" % [b.clerk.place({"where": "Runway 27R", "ref": {}}), b.clerk.place({"where": "Gate 16, NTC218", "ref": {}})])
	# saved and laid out: nothing is promised twice
	var c := b.book.words(key).size(); var s := BossMemory.of(b); rig.stop(); b = await rig.start({"seed": 9}); BossMemory.into(b, s); i = b.incidents.get_one(i.id); ok(not i.is_empty(), "it did not come back"); if i.is_empty(): rig.stop(); return
	rig.go(2.0); ok(b.book.words(key).size() == c, "after coming back %d words were %d: %s" % [b.book.words(key).size(), c, b.book.words(key)]); ok(not b.clerk.look(i).new, "it is new again")
	n = 0; while i.state != "closed" and n < 400: rig.go(10.0); n += 1
	ok(i.state == "closed", "it does not end"); ok(b.book.words(key, "open").is_empty() and b.book.words(key, "late").is_empty(), "words are left open: %s" % [b.book.words(key)]); ok(b.clerk.past.any(func(q: Dictionary) -> bool: return q.id == i.id and q.outcome == i.outcome), "it is not among those that are over"); ok(b.clerk.log.any(func(e: Dictionary) -> bool: return e.id == i.id and e.text.begins_with("Over")), "it is not in the log")
	# what turns out to be nothing corrects the first words
	b.incidents.list.clear(); i = {}; for k: String in ["fence", "bag_alone", "debris", "hall_smoke", "drone"]: if i.is_empty() and b.incidents.can(k): i = b.incidents.start(k)
	if not i.is_empty(): i.bogus = true; i.sure = false; i.outcome = "Nothing there."; b.incidents._tell(i, "guard", "It's only a fox."); b.clerk._closed(i); f = b.book.facts(BossClerk.key(i)); ok(f.size() == 2 and f[0].sure == "wrong" and f[1].fixes == f[0].id and f[1].who == "guard", "the correction: %s" % [f])
	rig.stop()
