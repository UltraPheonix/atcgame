extends RefCounted
## What people say in boss mode (boss/lines.gd, boss/voice.gd, boss/talk.gd): nobody repeats a sentence all evening, an answer fits what happened, and what somebody says changes nothing else of the evening.
##   (nothing)                          one evening of an hour with a careful boss, and the single checks: about a minute
##   --lines_min=60 --lines_seeds=3     how long and how many;  --lines_first=0;  --lines_level=normal
##   --lines_read                       prints everything that is said, to read it;  --lines_top the sentences that come most often
const Rig := preload("res://tests/boss_rig_test.gd")
const E := preload("res://tests/boss_evening_test.gd")
var fails := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)

## A careful boss who also talks: picks up the phone, answers whoever asks him, wants to know how it looks, how long it takes and how they are
class Talker extends BossBots:
	var r2 := RandomNumberGenerator.new()
	var asked := {}
	var spoke := {}                      # whom the boss has spoken to himself, and when
	func tick(dt: float) -> void:
		_t -= dt; if _t > 0.0: return
		_t = HAND_S * b.rng.randf_range(0.8, 1.25)
		var l: Array = b.incidents.list.duplicate(); l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return _worth(x) > _worth(y))
		for i: Dictionary in l: if not i.get("asks", []).is_empty(): _answers(i, 0.93); return
		for i: Dictionary in l:
			if i._handed != "" and (b.time - i.t0 < 25.0 or i.tasks.any(func(t: Dictionary) -> bool: return t.state in ["going", "working"]) and i.waits != "you" and not i.large): continue
			var o: String = b.incidents.best_order(i, 0.93); if _useful(i, o): _do(i, o); return
		if not b.phones._wait.is_empty(): spoke[str(b.phones._wait[0].who)] = b.time; b.phones.pick_up(b.phones._wait[0].id); _t += 8.0; return
		if not b.decisions.is_empty(): b.answer(b.decisions[0].id, b.decisions[0].options[r2.randi() % 2 if b.decisions[0].kind == "call" else 0].id); return
		if not b.talk.waiting.is_empty(): var id: String = b.talk.waiting.keys()[0]; var q: Dictionary = b.talk.waiting[id]; spoke[id] = b.time; b.talk.decide(id, q.options[r2.randi() % q.options.size()].id); return
		for i: Dictionary in l:
			for t: Dictionary in i.tasks: if t.state == "working" and b.staff.p.has(t.who) and not asked.has(i.id): asked[i.id] = true; spoke[t.who] = b.time; b.talk.speak(t.who, ["sees", "long"][r2.randi() % 2]); return
		for d: String in ["APP", "TWR", "GND", "DEL"]: if b.time - float(asked.get(d, -9e9)) > 500.0 and b.staff.p.has(b.staff.seat[d]): asked[d] = b.time; spoke[b.staff.seat[d]] = b.time; b.talk.speak(b.staff.seat[d], "how"); return
		_quiet()

## An evening, and everything that was said in it: {said: [[t, who, text, how]], heard: [[t, who, text]] all channels, kinds, t0, score}
func evening(seed_: int, minutes: float, level := "normal", words := 0) -> Dictionary:
	seed(1); var r := Rig.new(); var b: BossBrain = await r.start({"seed": 100 + seed_, "boss_level": level, "boss_bot": "urgent", "hour": [16.5, 6.2, 19.0, 9.5][seed_ % 4], "weather": ["fair", "rain", "fair", "marginal"][seed_ % 4]})
	b.bot = Talker.new(b, "urgent"); b.bot.r2.seed = seed_ + 5; if words != 0 and b.get("lines") != null: b.lines.rng.seed = words
	var o := {"said": [], "heard": []}; b.line.connect(func(who: String, t: String, how: String) -> void: o.said.append([b.time, who, t, how, b.time - float(b.bot.spoke.get(who, -99.0)) < 6.0, b.time - float(b.lines._order.get("t", -9e9)) < 3.0 or t in BossPhrases.SAME[-1]])); b.channels.said.connect(func(id: String, e: Dictionary) -> void: if e.how != "air" and e.how != "tape" and not e.me: o.heard.append([e.t, e.who, e.text, id]))
	r.go(minutes * 60.0); var all: Array = b.incidents.done + b.incidents.list; o.kinds = all.map(func(i: Dictionary) -> String: return i.kind); o.t0 = all.map(func(i: Dictionary) -> float: return snappedf(i.t0, 0.1)); o.score = b.day.mean().total; o.moods = b.staff.p.values().map(func(x: Dictionary) -> int: return int(x.mood + x.bond + x.tired))
	o.jobs = all.map(func(i: Dictionary) -> Dictionary: return _spoken(i, o.said.filter(func(l: Array) -> bool: return not all.any(func(w: Dictionary) -> bool: return w.id != i.id and w.large and w.story.any(func(s: Dictionary) -> bool: return s.who == l[1] and s.text == l[2] and absf(s.t - l[0]) < 0.8)))).merged({"sign": b.incidents.found != null and b.incidents.found.cases.has(i.id)})); r.stop(); return o

## What was said aloud about this one, without being asked: by whoever told it or worked on it, in the seconds when something happened to it. What he says at the same moment about a large emergency is not about this one
static func _spoken(i: Dictionary, said: Array) -> Dictionary:
	var at: Array = i.story.map(func(s: Dictionary) -> float: return s.t); var who := [i.told.get("who", ""), i.owner, i._handed]
	for t: Dictionary in i.tasks: at.append(float(t.get("t0", -9.0))); who.append(t.who)
	if i.has("t1"): at.append(i.t1)
	var l := said.filter(func(l: Array) -> bool: return l[1] in who and l[1] != "" and not l[4] and not l[5] and at.any(func(t: float) -> bool: return absf(t - l[0]) < 0.8))
	return {"kind": i.kind, "odd": i.get("end", "clean") != "clean" or i._x.has("extra"), "small": not i.large and i._worst <= 1 and i._k.src != "plane" and not BossWho.family(i.kind) in BossLines.DEADLY, "lines": l.map(func(x: Array) -> String: return "%s: %s" % [x[1], x[2]])}
## Sentences of three words or more that two different people have said
const SPAN := [" minutes", " minute", " seconds", " a minute"]
static func two_mouths(lines: Array) -> Array:
	var by := {}; for l: Array in lines: if l[1] != "boss": for s: String in _split(l[2]): if s.split(" ", false).size() >= 3 and not SPAN.any(func(e: String) -> bool: return s.trim_suffix(".").ends_with(e)): by.get_or_add(s, {})[l[1]] = true      # how long it takes is no phrase of his own
	return by.keys().filter(func(s: String) -> bool: return by[s].size() > 1).map(func(s: String) -> String: return "%s (%s)" % [s, ", ".join(PackedStringArray(by[s].keys()))])
static func long_ones(lines: Array) -> Array:
	var o := []; for l: Array in lines: if l[1] != "boss": for s: String in _split(l[2]): if s.split(" ", false).size() >= 5: o.append(s)
	return o
static func _split(t: String) -> Array:
	var o := []; var s := ""
	for k in t.length(): s += t[k]; if t[k] in ".!?" and (k + 1 >= t.length() or t[k + 1] == " "): o.append(s.strip_edges()); s = ""
	if s.strip_edges() != "": o.append(s.strip_edges())
	return o
## Which part of the long sentences has been said before in this evening
static func again(lines: Array) -> Dictionary:
	var n := {}; var l := long_ones(lines); for s: String in l: n[s] = n.get(s, 0) + 1
	var twice := 0; for s: String in n: twice += n[s] - 1
	var top := n.keys(); top.sort_custom(func(x: String, y: String) -> bool: return n[x] > n[y]); return {"share": twice / maxf(1.0, l.size()), "of": l.size(), "top": top.slice(0, 40).filter(func(s: String) -> bool: return n[s] > 1).map(func(s: String) -> String: return "%dx %s" % [n[s], s])}

## One order has one answer: who has just said that it went wrong, how it ended or what is so now does not say another of these in the same second
static func _answers() -> Array:
	var l: Array = BossLines.EMPTY + BossPhrases.ALL.failed + ["Turning it round."]; for d: Dictionary in BossPhrases.OVER.values() + [BossPhrases.NOW]: for k: String in d: l += d[k].map(func(e: Variant) -> String: return e[1] if e is Array else e)
	return l
static func double(lines: Array) -> Array:
	var o := []; var l := _answers(); var is_one := func(t: String) -> bool: return l.any(func(a: String) -> bool: return t.begins_with(a))
	for k in range(1, lines.size()): for j in range(maxi(0, k - 4), k):
		if lines[k][0] - lines[j][0] < 1.0 and lines[k][1] != "boss" and (lines[k][2] in BossLines.EMPTY or lines[j][1] == lines[k][1] and is_one.call(lines[j][2]) and is_one.call(lines[k][2])): o.append("%s: %s | %s" % [lines[k][1], lines[j][2], lines[k][2]])
	return o

func run() -> Array:
	if E.arg("lines_only") != "evening": _tables(); await _single(); await _same()
	print("  single checks: %d s" % int(Time.get_ticks_msec() / 1000.0)); if E.arg("lines_only") == "single": return fails
	var minutes := float(E.arg("lines_min", "60")); var first := int(E.arg("lines_first", "0")); var level := E.arg("lines_level", "normal")
	for s in range(first, first + int(E.arg("lines_seeds", "1"))):
		var o := await evening(s, minutes, level); var a := again(o.said); var h := again(o.heard); var d := double(o.said)
		print("  %s, evening %d: %d lines of your people, %d long sentences, %.1f %% said before; all channels %d, %.1f %%; %d times two answers; %d incidents, score %.1f" % [level, s, o.said.size(), a.of, a.share * 100.0, h.of, h.share * 100.0, d.size(), o.kinds.size(), o.score])
		var said: Array = o.said.filter(func(l: Array) -> bool: return l[1] != "boss"); var own: Array = said.filter(func(l: Array) -> bool: return not l[4] and not l[5]); var small: Array = o.jobs.filter(func(j: Dictionary) -> bool: return j.small); var two := two_mouths(o.said); var per: float = small.reduce(func(a: float, j: Dictionary) -> float: return a + j.lines.size(), 0.0) / maxf(1.0, small.size()); var most: int = small.reduce(func(a: int, j: Dictionary) -> int: return maxi(a, j.lines.size() - int(j.odd or j.sign)), 0)      # one sentence more when it was not what they had said, or was not mended the first time, or when it began as a sign: then what the switch has done is the second
		print("     spoken: %.2f lines a minute, %.2f of them neither asked for nor the answer to an order; %d small jobs, %.2f lines each, at most %d; %d sentences from two people" % [said.size() / minutes, own.size() / minutes, small.size(), per, most, two.size()])
		if E.arg("lines_top") != "": print("     two people: ", "\n      ".join(PackedStringArray(two)), "\n     small jobs with more than one: ", "\n      ".join(PackedStringArray(small.filter(func(j: Dictionary) -> bool: return j.lines.size() > 1).map(func(j: Dictionary) -> String: return "%s | %s" % [j.kind, " | ".join(PackedStringArray(j.lines))]))))
		if E.arg("lines_top") != "": print("     ", "\n      ".join(PackedStringArray(a.top)), "\n     channels: ", "\n      ".join(PackedStringArray(h.top.slice(0, 25))), "\n     two answers: ", "\n      ".join(PackedStringArray(d)))
		if E.arg("lines_read") != "": for l: Array in o.said: print("     %5d %-9s %-6s %s" % [l[0], l[1], l[3], l[2]])
		ok(a.share < 0.10, "evening %d: %.0f of 100 long sentences are said a second time" % [s, a.share * 100.0])
		ok(most <= 1, "evening %d: somebody talks %d times about one small job: %s" % [s, most, small.filter(func(j: Dictionary) -> bool: return j.lines.size() == most).map(func(j: Dictionary) -> String: return "%s %s" % [j.kind, j.lines])]); ok(two.is_empty(), "evening %d: two people with the same words: %s" % [s, "; ".join(PackedStringArray(two.slice(0, 4)))]); ok(said.size() / minutes <= 3.4 and own.size() / minutes <= 1.9, "evening %d: %.1f lines a minute, %.1f of them unasked" % [s, said.size() / minutes, own.size() / minutes])
		ok(d.is_empty(), "evening %d: two answers in one second: %s" % [s, "; ".join(PackedStringArray(d.slice(0, 3)))])
		for l: Array in o.said: if "{" in l[2] or "%s" in l[2] or "%d" in l[2] or l[2].strip_edges() == "": fails.append("evening %d: a sentence with a hole in it: %s" % [s, l[2]])
		print("  after %d s" % int(Time.get_ticks_msec() / 1000.0))
	return fails

## The tables: short enough to say, nothing in them that nobody can fill in, no condition that nobody knows, and an answer for every order there is
func _tables() -> void:
	var all := []
	for who: String in BossPhrases.P:
		for act: String in BossPhrases.P[who]: for e: Variant in BossPhrases.P[who][act]: all.append([who + " " + act, e])
		for act: String in ["go", "next", "alone", "goes", "slow", "bad", "thanks", "tired", "trade"]: ok(BossPhrases.P[who].has(act), "%s has no words of his own for %s" % [who, act])
		ok(not BossPhrases.P[who].has("let_me") and not BossPhrases.ALL.has("let_me"), "%s offers to take care of things" % who)
	for act: String in BossPhrases.ALL: for e: Variant in BossPhrases.ALL[act]: all.append(["all " + act, e])
	for t: Array in [["again", BossPhrases.AGAIN], ["over", BossPhrases.OVER]]:
		for k: String in t[1]: ok(BossKinds.K.has(k), "%s: there is no %s" % [t[0], k]); for x: Variant in t[1][k]: for e: Variant in t[1][k][x]: all.append(["%s %s %s" % [t[0], k, x], e])
	for k: String in BossPhrases.NOW: for e: Variant in BossPhrases.NOW[k]: all.append(["now " + k, e])
	for k: String in BossPhrases.HALF: ok(BossKinds.K.has(k), "half: there is no " + k); for l: Array in BossPhrases.HALF[k]: for e: Variant in l: all.append(["half " + k, e])
	for k: String in BossKinds.K:      # one of several things is done: he says what is so now, and does not read the order out
		var d: Dictionary = BossKinds.K[k]; if d.has("op") or d.needs.size() < 2: continue
		for n in d.needs.size():
			var l: Array = BossPhrases.HALF.get(k, []); if n >= l.size() or l[n].is_empty(): fails.append("nobody can say that it is half done: %s, %s" % [k, d.needs[n][2]]); continue
			for e: String in l[n]: ok(e != d.needs[n][2] and not e.begins_with("Done") and e.ends_with(".") and e[0] == e[0].to_upper(), "%s: nobody talks like that: %s" % [k, e])
	var hole := RegEx.create_from_string("\\{(\\w+)\\}"); var known := ["t", "_t", "at", "At", "rw", "cs", "Cs", "Next", "teller", "Teller", "job", "n", "N", "name", "Name", "with", "thing", "Thing"]; var conds := {}
	for l: Array in all:
		var e: String = l[1][1] if l[1] is Array else l[1]; if l[1] is Array: for c: String in str(l[1][0]).split(" "): conds[c.trim_prefix("!").get_slice(":", 0)] = true
		for m: RegExMatch in hole.search_all(e): ok(m.get_string(1) in known, "%s: nobody knows what %s is" % [l[0], m.get_string(0)])
		var s := _split(e); ok(s.size() <= 4, "%s: too long: %s" % [l[0], e]); for q: String in s: ok(q.split(" ", false).size() <= 17, "%s: too long to say: %s" % [l[0], q])
		for w: String in ["because of", "the reason", "caused by", "due to"]: ok(not w in e.to_lower(), "%s: a cause that nobody has found: %s" % [l[0], e])
	for c: String in conds: ok(c in ["light", "dark", "cold", "rain", "snowing", "windy", "lift", "tower", "free", "fresh", "else", "own", "desk", "many", "fam", "burned"], "nobody knows the condition " + c)
	for k: String in BossKinds.K:
		if BossKinds.K[k].has("op"): continue
		if BossKinds.K[k].src != "plane": ok(BossPhrases.OVER.has(k), "nobody can say how it ended: " + k)
		for w: Dictionary in BossKinds.K[k].ways:
			if w.has("role") or w.has("need") or w.id in ["close:rwy", "tell:turn", "tell:relief", "tell:join"]: continue
			ok(BossPhrases.NOW.has(w.id + ":" + k) or BossPhrases.NOW.has(w.id) or BossPhrases.OVER.get(k, {}).has(w.id), "no answer to %s, %s" % [k, w.id])

## The single rules, with a brain and nothing going on
func _single() -> void:
	seed(1); var r := Rig.new(); var b: BossBrain = await r.start({"seed": 7, "boss_bot": ""}); var l := b.lines; var heard := []; b.line.connect(func(who: String, t: String, _how: String) -> void: heard.append([who, t]))
	b.director.left = 1e9; r.go(5.0); heard.clear()
	# what was said is not chosen while there is another one, then the one that has been away the longest
	var three := ["One two three four five.", "Six seven eight nine ten.", "This one is rather long too."]; var got := []; for n in 4: got.append(l.pick(three)); l.note(got[-1]); b.time += 1.0
	ok(got.slice(0, 3).all(func(t: String) -> bool: return got.slice(0, 3).count(t) == 1) and got[3] == got[0], "the words do not take turns: %s" % [got])
	ok(l.pick([["snowing", "It is snowing here a lot."], "Nothing is falling from the sky."]) == "Nothing is falling from the sky.", "somebody says what is not so")
	ok(l.pick(["You have {n} of them here."]) == "" and l.pick(["You have {n} of them here."], {"n": "two"}) == "You have two of them here.", "a hole in a sentence")
	# one row of dice, one draw for each choice, however many there are to choose from
	var d0 := l.rng.state; l.pick(["A b c d e."]); var d1 := l.rng.state; l.rng.state = d0; l.pick(["One.", "Two.", "Three.", "Four.", "Five.", ["dark", "Six."]]); ok(l.rng.state == d1, "more sentences draw more often")
	var e0 := b.rng.state; for n in 20: l.by("olav", "go", {"t": "Two minutes"}); ok(b.rng.state == e0, "words move the dice of the evening")
	# the same sentence twice in one breath, and an answer that says nothing after the ending
	b.say("bea", "This is said on two telephones.", "phone"); b.say("bea", "This is said on two telephones.", "radio"); ok(heard.size() == 1, "said twice in one breath: %s" % [heard])
	b.time += 10.0; heard.clear(); var i := b.incidents.start("breaker_trips"); var first := str(i.told.text); ok(heard.size() == 1 and heard[0][1] == first and i.story[0].text == first, "the list and the voice tell it differently")
	b.time += 5.0; heard.clear(); var a := b.incidents.order(i.id, "switch:breaker", true); if i.state != "closed": heard.clear(); a = b.incidents.order(i.id, "switch:breaker", true)
	ok(i.state == "closed" and heard.size() == 1 and heard[0][1] == a.text and a.text in BossPhrases.OVER.breaker_trips["switch:breaker"], "one order, one answer, the same aloud and on the screen: %s, %s" % [heard, a.text])
	# the second time in one evening it is told in other words, and who gets there does not say the same as the one who called
	b.time += 60.0; heard.clear(); var i2 := b.incidents.start("breaker_trips"); ok(str(i2.told.text) != first, "the second breaker is told like the first")
	b.time += 5.0; heard.clear(); i2.tasks.append({"who": "olav", "state": "working", "need": 0, "left": 1.0, "work": 1.0, "job": 0, "way": ""}); var there := b.say("olav", BossKinds.K.breaker_trips.say[0], "radio"); ok(heard.is_empty() and there != str(i2.told.text) and not there in BossKinds.K.breaker_trips.say, "he calls to say that he is there, or repeats what he was told: %s, %s" % [heard, there])
	# nobody calls about a small one once it is settled. When it gets out of hand it is said, and also how that ended
	i2.tasks.clear(); b.incidents._close(i2, "x"); ok(heard.is_empty(), "a small job is over, and somebody calls: %s" % [heard]); b.time += 60.0; var ia := b.incidents.start("server_hang"); b.time += 5.0; heard.clear(); b.incidents._stage(ia, 1); ok(heard.is_empty(), "a little worse, and somebody calls"); b.time += 5.0; b.incidents._stage(ia, 2); ok(heard.size() == 1, "it gets out of hand and nobody says so: %s" % [heard]); b.time += 5.0; heard.clear(); b.incidents._close(ia, "x"); ok(heard.size() == 1, "the end of something serious: %s" % [heard]); b.time += 60.0
	# somebody sees to these by himself: then there is nothing to decide and nothing to hear. A fire is always heard
	var rt: String = b.trust.of_kind.get("camera_dirty", "x"); heard.clear(); if b.trust.on.has(rt): b.trust.on[rt] = true; var ib := b.incidents.start("camera_dirty"); ok(heard.is_empty() and not ib.story.is_empty(), "what is in good hands is told all the same: %s" % [heard]); b.incidents._close(ib, "x"); b.trust.on[rt] = false
	b.time += 60.0; heard.clear(); var ic := b.incidents.start("hall_smoke"); ok(heard.size() == 1, "smoke, and nobody says a word"); b.incidents._close(ic, "x"); b.time += 60.0; heard.clear()
	b.say("ramp", "Fuel truck 2 is running again.", "radio"); ok(heard.is_empty(), "every truck of the ramp is in his ear"); b.talk._says("olav", "I am fine, thank you for asking."); ok(heard.size() == 1, "he is asked and says nothing")
	b.time += 60.0; heard.clear(); for n in 2: b.say("ambulance", "We are going with eight of them now.", "radio"); b.time += 20.0
	ok(heard.size() == 1, "the same words from the same person a moment later: %s" % [heard]); b.time += 60.0; b.say("bea", "Everybody says the same thing.", "phone"); ok(b.lines._others("Everybody says the same thing.", "olav") and not b.lines._others("Everybody says the same thing.", "bea"), "nobody notices who has said it")
	b.time += 400.0
	# it went wrong: no "done" behind it
	var i3 := b.incidents.start("cooling_fails"); i3._ways = i3._ways.duplicate(true); for w: Dictionary in i3._ways: if w.id == "switch:cooling": w.luck = 0.0
	b.time += 5.0; heard.clear(); a = b.incidents.order(i3.id, "switch:cooling", true); if i3._used.is_empty(): heard.clear(); a = b.incidents.order(i3.id, "switch:cooling", true)
	ok(heard.size() == 1 and heard[0][1] == a.text and (a.text in BossPhrases.ALL.failed or a.text in BossReal.NOT.values()), "after it went wrong: %s, %s" % [heard, a.text]); b.time += 5.0; b.incidents._close(i3, "x"); b.time += 10.0
	# nobody makes conversation while people are in danger
	ok(not l.grave(), "an ordinary evening is grave"); var chat: BossChatter = b.channels.chat; ok(chat._say("ramp", "idle", [[["ramp", "Nice evening for it, isn't it?"]]]), "small talk is dead")
	var i4 := b.incidents.start("ill_person"); i4.stage = 2; l._grave_t = -9.0; ok(l.grave() and not chat._say("ramp", "stopped", [[["ramp", "Nice evening for it, isn't it?"]]]) and not l.holds("light"), "small talk while somebody lies on the floor"); b.incidents._close(i4, "x")
	# on paper and back: the same is remembered, and the dice fall the same way
	var s: Dictionary = JSON.parse_string(JSON.stringify(l.save())); var six := func() -> Array: return range(6).map(func(_n: int) -> String: return l.by("ops1", "snag"))
	var n1: Array = six.call(); l.lay(s); var n2: Array = six.call(); ok(n1 == n2 and l.said.size() == s.said.size(), "the words are forgotten when the evening is laid out again")
	r.stop()

## The same start number is the same evening, word for word. Other dice for the words: other sentences, the same evening
func _same() -> void:
	var m := float(E.arg("lines_same", "10")); var x := await evening(5, m); var y := await evening(5, m); var z := await evening(5, m, "normal", 4711); var words := func(o: Dictionary) -> Array: return o.said.map(func(l: Array) -> String: return "%d %s %s" % [l[0], l[1], l[2]])
	var wx: Array = words.call(x); var wy: Array = words.call(y); var at := 0; while at < mini(wx.size(), wy.size()) and wx[at] == wy[at]: at += 1
	ok(wx == wy and is_equal_approx(x.score, y.score), "the same start number gives another evening, from line %d on: %s and %s" % [at, wx.slice(at, at + 1), wy.slice(at, at + 1)])
	ok(words.call(z) != wx, "other dice for the words, and the same words"); ok(z.kinds == x.kinds and z.t0 == x.t0 and is_equal_approx(z.score, x.score) and z.moods == x.moods, "other words change the evening: %.2f and %.2f, %d and %d incidents" % [x.score, z.score, x.kinds.size(), z.kinds.size()])
	print("  same start number: %d lines the same; other words: score %.2f and %.2f" % [at, x.score, z.score])
