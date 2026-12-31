extends RefCounted
## The book of the desk (boss/book.gd): words stay as they were first said, a correction marks the old one, what is late becomes late by itself, everything survives saving, and an evening that is laid
## out again writes nothing. Then an evening with a real brain: what stands in the book after ten minutes still stands there after leaving and coming back, about the same incidents.
const Rig := preload("res://tests/boss_rig_test.gd")
var fails := []; var heard: Array = []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func run() -> Array:
	_alone(); await _evening(); return fails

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
