class_name BossOp
extends RefCounted
## One large emergency while it runs: what is known, who is there, what they ask, what can be said to whom, what has been said. The stories beside this file fill it.
## There is no bar and no best answer on the glass. People carry on by themselves when nobody speaks: later, and in their own way.
##
## A story has            begin()              the first sign
##   SAY  id -> [to, sentence, s until they do it themselves (0 = never), what they say then, who has to walk or drive for it]
##   look(id)             "" can be said now, "-" is not there, anything else = why not
##   done(id, by)         does it, returns the answer
##   answered(q, o, by)   somebody's question has been answered (o: the option), by "boss" or "team"
##   when(what, arg)      something that was due with later()
##   came(unit)           a car is there;   second()  every second
##   wise()               what a good boss would say, in order (bots, and Grace on an easy evening);  best(q)  what he would answer
## Everything one has to remember is in d and is plain data.

const P := Aircraft.Phase
const ENGINES := ["eng1", "eng2", "eng3"]
const CITY := ["town", "amb2", "police", "squad"]
const WORD := {"signs": "Not clear yet", "coming": "In the air", "scene": "At the scene", "people": "Looking after the people", "clear": "Clearing up", "after": "Over, with loose ends", "work": "Under way"}
const DESKS := ["DEL", "GND", "TWR", "APP"]
const BASE := {
	"standby": ["chief", "Two engines out to the runway, just in case"], "full": ["chief", "Full emergency. All three engines, and call in the city"], "ours": ["chief", "Send our own ambulance along"], "two_home": ["chief", "One engine stays. The others go home and fill up", 420.0, "Nothing burns any more. Two of us go home and fill up."],
	"gate": ["guard", "Go to the west gate. Open it and lead the city's cars in", 0.0, "", "guard"], "police": ["liaison", "Call the police. We need the road to the west gate free"],
	"hold": ["APP", "Nobody else lands until I say so"], "go": ["APP", "You can take the others in again", 330.0, "I'm taking them in again. They can't circle all night."], "stop_dep": ["TWR", "No take-offs for now"], "dep": ["TWR", "They can take off again", 260.0, "I'm letting them go again."],
	"hospital": ["liaison", "Ask the hospital how many they can take"], "names": ["liaison", "Get the list of names from the airline"], "kin": ["liaison", "Bring the relatives into a quiet room, and tell them what we know", 540.0, "There are people crying at the counter. I'm going down to them now."], "hands": ["liaison", "Get somebody to help you with the phones"],
	"see": ["eye", "What do you see?"],
	"over": ["liaison", "Tell everybody: it's over, thank you all", 200.0, "I think we can call it over. I'll tell them."], "debrief": ["liaison", "Everybody who was in it, ten minutes in the operations room"],
}

var b: BossBrain
var i: Dictionary
var d := {}
var said := {}                           ## BASE and SAY of the story together

# ================================================================== what a story fills in
func say() -> Dictionary: return {}
func begin() -> void: pass
func look(id: String) -> String: return look_base(id)
func done(id: String, by: String) -> String: return done_base(id, by)
func answered(q: String, o: String, _by: String) -> void: answered_base(q, o)
func when(_what: String, _arg: Variant) -> void: pass
func sees() -> String: return ""         ## what whoever is there sees at this moment
func came(_u: String) -> void: pass
func second() -> void: pass
func wise() -> Array: return []
func best(_q: String) -> String: return ""
func resume() -> void: pass             ## it goes on after it has been on paper
func scene() -> String: return i.place

# ================================================================== begin, keep, end
func start() -> void: empty(); d.phase_t = b.time; d.id = i.id; _words(); begin(); refresh()
func empty() -> void: d = {"phase": "signs", "phase_t": 0.0, "facts": [], "flags": {}, "times": {}, "used": {}, "since": {}, "due": [], "people": {}, "calls": [], "hands": 1, "harm": 0.0, "low": 0, "alone": 0, "said": 0, "id": 0, "shut": [], "hurt": 0, "bad": 0, "dead": 0}
func _words() -> void: said = BASE.merged(say(), true)
## Everything as plain data
func save() -> Dictionary:
	var s := d.duplicate(true); s.now = b.time; s.asks = i.asks.duplicate(true); s.stage = i.stage; s.place = i.place; s.where = i.where; s.title = i.title; s.pos = [i.pos.x, i.pos.y, i.pos.z]; var a := plane(); s.plane = {}
	if a != null and not on("towed"): s.plane = {"callsign": a.callsign, "spoken": a.spoken_callsign, "airline": a.airline, "type": a.type, "reg": a.reg, "pax": a.pax, "voice": a.voice, "stand": a.stand, "origin": a.origin, "origin_name": a.origin_name, "x": a.pos.x, "y": a.pos.y, "z": a.pos.z, "hdg": a.heading, "gear": a.gear, "ground": a.on_ground, "fire": a.on_fire, "emergency": a.emergency, "fuel": a.fuel_min, "rwy": a.assigned_runway}
	return s
func lay(s: Dictionary) -> void:
	empty(); for k: String in d: if s.has(k): d[k] = Keep.fit(d[k], s[k])
	var gone: float = b.time - float(Keep.fit(b.time, s.get("now")))          # what was due in five minutes is due in five minutes
	for x: Dictionary in d.due + d.facts + s.get("asks", []): x.t = float(x.t) + gone
	for l: Dictionary in [d.times, d.used]: for k: String in l: l[k] = float(l[k]) + gone
	d.phase_t = float(d.phase_t) + gone
	_words(); i.asks = Keep.fit([], s.get("asks")).filter(func(q: Variant) -> bool: return q is Dictionary and q.has_all(["id", "who", "text", "opts", "t", "wait", "other"])); i.stage = clampi(int(Keep.fit(0, s.get("stage"))), 0, 3); i.place = Keep.fit(i.place, s.get("place")); i.where = Keep.fit(i.where, s.get("where")); i.title = Keep.fit(i.title, s.get("title"))
	var v: Array = Keep.fit([], s.get("pos")); if v.size() == 3: i.pos = Vector3(v[0], v[1], v[2])
	for u: String in b.ops.units: if b.ops.units[u].op == d.id: b.ops.units[u].op = i.id
	d.id = i.id; for q: Dictionary in i.asks: b.ops._mirror(i, q)
	for p: String in d.shut: b.w.close_runway(p, key(), i.title)
	var on: Dictionary = d.people; d.people = {}
	for who: String in on: if b.staff.p.has(who) and on[who] is Dictionary: go(who, str(on[who].place), str(on[who].what), str(on[who].then) if str(on[who].state) != "working" or float(on[who].work) > 0.0 else "", float(on[who].left)); if str(on[who].state) == "working": b.staff.p[who].left_s = minf(b.staff.p[who].left_s, 20.0)
	var pl: Dictionary = Keep.fit({}, s.get("plane")); if not pl.is_empty(): BossOpWorld.put_back(self, pl)
	resume(); refresh()
## It is over: everybody goes home, everything that was only stopped goes on
func leave() -> void:
	for p: String in d.shut: b.w.open_runway(p, key())
	for u: String in b.ops.units: if b.ops.units[u].op == i.id and b.ops.units[u].state != "home": b.ops.home(u, 3000.0 if on("foamed") else 200.0)
	if on("held"): b.w.stop_until = 0.0
	if on("no_dep"): b.talk._off("no_takeoff")
	for q: Dictionary in i.asks: if b.talk.waiting.has(q.who) and str(b.talk.waiting[q.who].matter).begins_with("op%d:" % i.id): b.talk.waiting.erase(q.who)
	i.asks = []; BossOpWorld.clear(self)
## The end. text: how it went, in one or two sentences. low: 0 good, 1 it cost something, 2 a bad evening, 3 very bad
func over(text: String) -> void:
	if i.state == "closed": return
	var n: int = maxi(d.low, 0 if d.harm < 5.0 else (1 if d.harm < 10.0 else (2 if d.harm < 17.0 else 3))); if d.dead > 0: n = maxi(n, 2)
	i._worst = n; i.story_end = text
	if n == 0: b.day.good("safety", 3.0, i.title); b.day.good("people", 2.0, i.title)
	for w: String in b.staff.p: if b.staff.p[w].get("in_op", 0) == i.id: b.staff.p[w].tired = minf(100.0, b.staff.p[w].tired + 5.0)
	if b.time - float(i.t0) < 400.0: b.director._story = minf(b.director._story, span(800.0, 1500.0))      # it was a small one after all, the next one comes sooner
	b.incidents._close(i, "")

# ================================================================== small words for the stories
func on(k: String) -> bool: return bool(d.flags.get(k, false)) if not d.flags.get(k) is String else d.flags[k] != ""
func val(k: String, or_: Variant = 0.0) -> Variant: return d.flags.get(k, or_)
func put(k: String, v: Variant = true) -> void: d.flags[k] = v
func rnd(p: float) -> bool: return b.rng.randf() < p
func span(lo: float, hi: float) -> float: return b.rng.randf_range(lo, hi)
func one(l: Array) -> Variant: return l[b.rng.randi() % l.size()]
func key() -> String: return "boss%d" % i.id
func used(id: String) -> bool: return d.used.has(id)
func mark(k: String) -> void: d.times[k] = b.time
## s since that moment, -1 = it has not been
func since(k: String) -> float: return b.time - float(d.times[k]) if d.times.has(k) else -1.0
func since_phase() -> float: return b.time - float(d.phase_t)
func phase(p: String) -> void:
	if d.phase == p or d.phase == "after": return      # what is over does not begin again, also when the plane comes in only now
	d.phase = p; d.phase_t = b.time; b.touch("incidents"); if p == "after": _turn_round()
## Whoever is still on the way when it is over can turn round
func _turn_round() -> void:
	var l := (CITY + ENGINES).filter(func(u: String) -> bool: return mine(u) and (b.ops.units[u].state == "way" or b.ops.units[u].place == BossOps.MEET)); if l.is_empty(): return
	for u: String in l: b.ops.home(u)
	if l.any(func(u: String) -> bool: return u in CITY): note("liaison", one(["I've told the city's people that they can turn round.", "The others are turning round. Their driver says that's how he likes it best.", "I'm sending the rest of them home, with our thanks."]))
func later(s: float, what: String, arg: Variant = "") -> void: d.due.append({"t": b.time + s, "what": what, "arg": arg})
func never(what: String) -> void: d.due = d.due.filter(func(x: Dictionary) -> bool: return x.what != what)
func waits_for(what: String) -> bool: return d.due.any(func(x: Dictionary) -> bool: return x.what == what)
func plane() -> Aircraft: return Sim.by_id(i.ref.ac_id) if int(i.ref.ac_id) != 0 else null
## How many of ours are in the air at this moment
func flying_now() -> int: return maxi(2, Sim.aircraft.filter(func(a: Aircraft) -> bool: return not a.on_ground).size())
func night() -> bool: return Sim.hour < 6.0 or Sim.hour > 19.5
func wet() -> bool: return Sim.wx.precip == "rain" and Sim.wx.precip_rate > 0.05
func clock(t: float) -> String: return b.clock(t)
static func num(n: int) -> String: return ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"][n] if n >= 0 and n < 13 else str(n)
static func Num(n: int) -> String: return BossBrain.up(num(n))
func desk(dk: String) -> String: var s: String = b.staff.seat.get(dk, ""); return s if b.staff.p.has(s) else ""
## Whoever sits there, or Grace when nobody does
func at_desk(dk: String) -> String: var s := desk(dk); return s if s != "" else "liaison"
func who(id: String) -> String: return at_desk(id) if id in DESKS else (eye() if id == "eye" else id)
## Whoever is nearest to it and can say what he sees
func eye() -> String:
	for id: String in ["chief", "ops1", "guard", "ramp", "tug", "olav", "bea"]: if here(id) and d.people[id].place == scene(): return id
	return "fire2" if out_there() > 0 else at_desk("TWR")
func name_of(id: String) -> String:
	if id == "captain": return i.ref.callsign if i.ref.callsign != "" else "The captain"
	return b.staff.name_of(id) if b.staff.p.has(id) or id == "boss" else BossOps.name_of(id)
## {cs} callsign, {rwy} the runway, {n} how many people
func words(t: String) -> String: return t.replace("{cs}", i.ref.callsign).replace("{rwy}", BossWorld.rw(i.ref.pair) if i.ref.pair != "" else "the runway").replace("{n}", str(int(val("souls", 0))))

## Now one knows what it is: it gets its name in the list
func name_it(t: String) -> void:
	t = words(t); if i.title == t: return
	i.title = t; b.touch("incidents")
func note(who_: String, t: String) -> void: b.incidents._tell(i, who(who_), words(t))
func tell(who_: String, t: String, how := "radio") -> void: note(who_, t); b.say(who(who_), words(t), how if not who(who_) in ["center", "airline", "press", "hospital", "alder", "met", "experts"] else "phone")
## A pilot speaks on the frequency everybody hears
func pilot(t: String, kind := &"POSITION", more := {}) -> void:
	t = words(t); note("captain", BossBrain.up(t) + ("" if t[-1] in "?!." else ".")); var a := plane()
	if a != null and b.with_radio: Radio.pilot_call(a, kind, more.merged({"text": t.trim_suffix(".")}))
	elif not b.with_radio: b.say("captain", BossBrain.up(t), "radio")
## sure: "reported" somebody says so, "confirmed" somebody has seen it, "wrong" it was not true
func fact(k: String, t: String, who_: String, sure := "reported") -> void:
	t = words(t); for x: Dictionary in d.facts:
		if x.key != k: continue
		if x.text == t and x.sure == sure: return
		if x.text != t and x.sure == "reported" and sure == "confirmed": var o := x.duplicate(); o.key = k + "~"; o.sure = "wrong"; o.t = b.time; d.facts.append(o)
		x.text = t; x.who = who(who_); x.sure = sure; x.t = b.time; b.touch("incidents"); return
	d.facts.append({"key": k, "text": t, "who": who(who_), "t": b.time, "sure": sure}); b.touch("incidents")
func sure(k: String, who_ := "") -> void: for x: Dictionary in d.facts: if x.key == k and x.sure != "confirmed": x.sure = "confirmed"; x.t = b.time; if who_ != "": x.who = who(who_)
func wrong(k: String) -> void: for x: Dictionary in d.facts: if x.key == k: x.sure = "wrong"; x.t = b.time
func knows(k: String) -> bool: return d.facts.any(func(x: Dictionary) -> bool: return x.key == k and x.sure != "wrong")
func is_sure(k: String) -> bool: return d.facts.any(func(x: Dictionary) -> bool: return x.key == k and x.sure == "confirmed")

func ask(id: String, who_: String, t: String, opts: Array, wait: float, other: String, how := "radio") -> void:
	if on("asked:" + id): return
	put("asked:" + id); b.ops.ask(i, id, who(who_), words(t), opts.map(func(o: Array) -> Array: return [o[0], words(o[1])]), wait * (0.35 if _his(who(who_)) else 1.0), other, how)
func open_ask(id: String) -> bool: return not b.ops.question(i, id).is_empty()
func withdraw(id: String) -> void: var q := b.ops.question(i, id); if not q.is_empty(): i.asks.erase(q); if b.talk.waiting.has(q.who) and b.talk.waiting[q.who].matter == "op%d:%s" % [i.id, id]: b.talk.waiting.erase(q.who)

func cost(n: float, t: String, fig := "safety") -> void: d.harm += n; b.day.hit(fig, n, words(t), i.id)
func win(n: float, t: String, fig := "safety") -> void: b.day.good(fig, n, words(t))
## They had to decide without you: a little each time, and one line in the list, not ten
func _silent() -> void:
	if i._handed != "": return
	var t := "They waited for a word from you: %s" % BossBrain.low(i.title); d.harm += 0.6; b.day.hit("people" if d.alone % 2 == 0 else "safety", 0.6, t, i.id); var l: Array = b.day.entries; if l.is_empty(): return
	for n in range(l.size() - 2, maxi(-1, l.size() - 40), -1): if l[n].text == t and l[n].figure == l[-1].figure: l[-1].points += l[n].points; l.remove_at(n); return
func like(whom: String, n: float) -> void: if b.phones.trust.has(whom): b.phones.trust[whom] = clampf(b.phones.trust[whom] + n, 0.0, 100.0)
func danger(n: int) -> void:
	if n == i.stage: return
	var o: int = i.stage; i.stage = n; i.stage_word = BossKinds.STAGE[n]; b.incidents.b.staged.emit(i, o, n); b.touch("incidents")
	if n > o: b.happened("worse", "%s: %s" % [i.title, d.facts[-1].text if not d.facts.is_empty() else ""], i.place, "bad" if n >= 2 else "warn", i.id)

# ================================================================== people and cars
## Somebody of ours goes there. work: s he is busy there (0 = until he is let go). then: what comes when() he is done, or there
func go(id: String, place: String, what: String, then := "", work := 0.0) -> float:
	if not b.staff.p.has(id): return 0.0
	var x: Dictionary = b.staff.p[id]; if d.people.has(id): let_go(id)
	if x.desk != "": return 0.0
	if not x.task.is_empty():
		var old: Dictionary = x.task; b.incidents.drop_task(old, false); if not old.has("op"): old.state = "waits"; x.queue.push_front(old); var oi := b.incidents.get_one(old.get("incident", 0)); if not oi.is_empty() and int(old.get("need", -1)) >= 0: oi._needs[old.need].task = old.id
	var t := b.incidents._new_task(i, -1, id, what); t.op = then; t.state = "going"; t.work = work; t.left = work; if x.state == "break": x.break_s = 0.0
	x.task = t; x.in_op = i.id; d.people[id] = {"place": place, "what": what, "then": then, "left": work, "work": work, "state": "going"}
	var me: BossOp = self; var n: int = t.id; b.staff.go(id, place, func() -> void: if me.b != null and me.d.people.has(id) and b_task(id) == n: me._there(id), what); return b.staff.p[id].left_s
func b_task(id: String) -> int: return int(b.staff.p[id].task.get("id", 0))
func _there(id: String) -> void:
	var q: Dictionary = d.people[id]; var x: Dictionary = b.staff.p[id]; q.state = "working"; x.task.state = "working"; x.state = "work"; x.doing = q.what
	if q.work <= 0.0 and q.then != "": _when(q.then, id)
func let_go(id: String) -> void:
	if not d.people.has(id): return
	d.people.erase(id); var x: Dictionary = b.staff.p[id]; var t: Dictionary = x.task; if t.has("op"): t.left = 0.0; b.incidents._free(t)
func here(id: String) -> bool: return d.people.has(id) and d.people[id].state == "working"
## "" he can go, otherwise why not
func busy(id: String) -> String:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty(): return "Nobody is there"
	if x.state in ["away", "aside"]: return "%s is not here" % b.staff.The(id)
	if x.desk != "": return "Sits at a desk"
	if d.people.has(id) and d.people[id].work > 0.0: return "Still busy: " + BossBrain.low(str(d.people[id].what))
	return ""
func unit(u: String, place: String, what := "", s := -1.0) -> float: return b.ops.send(u, place, i.id, what, s)
func mine(u: String) -> bool: return b.ops.units[u].op == i.id
func there(u: String) -> bool: return mine(u) and b.ops.units[u].state == "there" and b.ops.units[u].place != BossOps.MEET
func out_there() -> int: return ENGINES.filter(there).size()
func rolling() -> int: return ENGINES.filter(mine).size()
func arrived(u: String) -> void:
	if b.ops.units[u].place == BossOps.MEET and u in CITY:
		mark("meet:" + u); if on("gate"): note(u, one(["At the west gate, following your car.", "Through the west gate now.", "We're in. Your man's driving ahead of us."]))
		elif d.people.values().any(func(q: Dictionary) -> bool: return q.then == "gate"): note(u, one(["We're at your west gate. It's still shut.", "West gate. I can see your man coming."]))
		return
	came(u)

# ================================================================== the orders on the glass
func to(id: String) -> String: return who(said[id][0])
func alone_ok(_id: String) -> bool: return true
## Can be said more than once
func again(id: String) -> bool: return id == "see" and b.time - float(d.used.see) > 40.0
func can(id: String) -> String:
	if d.used.has(id) and not again(id): return "-"
	var r := look(id); if r != "": return r
	if said[id][0] in DESKS and desk(said[id][0]) == "": return "Nobody sits at that desk"
	return busy(said[id][4]) if said[id].size() > 4 and said[id][4] != "" else ""
func orders() -> Array:
	var o := []
	for id: String in said: var why := can(id); if why != "-": o.append({"id": id, "group": "say", "who": to(id), "label": words(said[id][1]), "note": "", "ok": why == "", "why": why})
	if i._handed == "": for h: String in BossIncidents.LEAD.get(i.team, []): if b.staff.p.has(h) and not b.staff.p[h].state in ["away", "aside"]: o.append({"id": "hand:" + h, "group": "say", "who": h, "label": "You lead this one. Decide, and tell me afterwards", "note": "", "ok": true, "why": ""}); break
	return o
func doubt(id: String) -> String:
	if said[id].size() < 5 or said[id][4] == "": return ""
	var x: Dictionary = b.staff.p[said[id][4]]; var t: Dictionary = x.task; if t.is_empty() or t.get("incident", 0) in [0, i.id] or t.state != "working": return ""
	var o := b.incidents.get_one(t.incident); if o.is_empty(): return ""
	d.doubts = int(d.get("doubts", 0)) + 1; var n: String = str(o.title)      # asked again, he does not say the same again
	return "I'm in the middle of something: %s. Do I leave it?" % BossBrain.low(n) if d.doubts < 2 else ("You want me to leave this one? %s." % n if d.doubts == 2 else "Say it once more and I'll drop it. I'm on this: %s." % BossBrain.low(n))
func order(id: String, sure_ := false, by := "boss") -> Dictionary:
	if id.begins_with("hand:"): i._handed = id.trim_prefix("hand:"); i._lit = b.time + 8.0; note("boss", "You lead this one."); return b.yes("All right. I'll take it from here.", i._handed)
	if not said.has(id): return b.no("I don't know how to do that.")
	var why := can(id); if why != "": return b.no("That's done already." if why == "-" else why + ".")
	var w := to(id); if by == "boss" and not sure_: var no := doubt(id); if no != "": note(w, no); return b.ask_sure(words(no), w)
	d.used[id] = b.time; d.since.erase(id); i._idle = 0.0; mark("last_order")
	if by == "boss": d.said += 1; i._orders += 1; b.incidents._given += 1; note("boss", said[id][1] + ("" if str(said[id][1])[-1] in "?!." else "."))
	elif by == "team": d.alone += 1; _silent(); tell(w, said[id][3] if said[id].size() > 3 and said[id][3] != "" else "I'm doing this now: " + BossBrain.low(said[id][1]) + ".")
	else: note(w, "(does it without asking) " + str(said[id][1]) + ".")
	mark("gave:" + id); var bb := b; var a := words(done(id, by)); if b == null: return bb.yes(a, w)      # that was the last word: it is over
	refresh(); b.touch("incidents")
	if a != "" and by == "boss": note(w, a); return b.yes(a, w)
	return b.yes("")
func answer(q: String, o: String, by: String) -> void:
	if by == "team": d.alone += 1; _silent()
	answered(q, o, by); refresh()

# ================================================================== time
func _his(w: String) -> bool: return i._handed != "" and (i._handed == w or i._trust != "" and i._handed == w)
func tick(dt: float) -> void:
	for x: Dictionary in d.due.duplicate(): if b.time >= x.t: d.due.erase(x); _when(x.what, x.arg); if b == null or i.is_empty() or i.state == "closed": return
	for id: String in d.people.keys():
		var q: Dictionary = d.people.get(id, {}); if q.is_empty() or q.state != "working" or q.work <= 0.0: continue
		if b.staff.p[id].task.get("incident", 0) != i.id: continue      # called away this moment: _pulled() strikes him off
		q.left -= dt * b.staff.speed(id) * (Firm.rush() if not d.shut.is_empty() else 1.0); b.staff.p[id].task.left = maxf(1.0, q.left); if q.left > 0.0: continue
		var then: String = q.then; let_go(id); if then != "": _when(then, id); if i.is_empty() or i.state == "closed": return
	d.sec = float(d.get("sec", 0.0)) + dt; if d.sec < 1.0: return
	d.sec = 0.0; _pulled(); _phones(); _gate(); second(); if i.is_empty() or i.state == "closed": return
	_alone()
	if i._handed != "" and b.time > i._lit: _lead()
	if b == null: return
	# nothing left to do or to wait for, and still no end: that must never happen, and the player shall not sit there
	var rests: bool = d.phase != "after" and d.due.is_empty() and d.calls.is_empty() and i.asks.is_empty() and not d.people.values().any(func(q: Dictionary) -> bool: return q.then != "" or q.work > 0.0)
	d.rests = float(d.get("rests", 0.0)) + 1.0 if rests else 0.0
	if d.rests > (700.0 if d.phase in ["scene", "people", "clear", "work"] else 1200.0): push_warning("%s has come to a dead end in phase %s: %s, could be ordered: %s" % [i.kind, d.phase, d.flags, said.keys().filter(func(id: String) -> bool: return can(id) == "")]); phase("after")
	refresh()
## Somebody has been called away to something else: he is missing here now, and can be asked again
func _pulled() -> void:
	for id: String in d.people.keys():
		var q: Dictionary = d.people[id]; var t: Dictionary = b.staff.p[id].task; if t.has("op") and t.incident == i.id: continue
		d.people.erase(id); if q.then == "" and q.work <= 0.0: continue
		for o: String in d.used.keys(): if said.has(o) and said[o].size() > 4 and said[o][4] == id and not on("did:" + o): d.used.erase(o); d.times.erase("gave:" + o)
		note(id, one(["I've been called away. Somebody else has to do this.", "I have to leave here. They need me somewhere else."]))
func _when(what: String, arg: Variant) -> void: if not common(what, arg): when(what, arg)
## They do it by themselves, one thing at a time
func _alone() -> void:
	var k: float = b.lv.patience / 150.0
	for id: String in said:
		var s: Array = said[id]; if s.size() < 3 or float(s[2]) <= 0.0: continue
		if can(id) != "" or not alone_ok(id): d.since.erase(id); continue
		d.since[id] = float(d.since.get(id, 0.0)) + 1.0; if d.since[id] >= float(s[2]) * k * (0.4 if _his(to(id)) else 1.0): order(id, true, "team"); return
## Somebody else leads it: what he would do, as good as he is
func _lead() -> void:
	i._lit = b.time + span(20.0, 34.0); var h: String = i._handed; if not b.staff.p.has(h): i._handed = ""; return
	var x: Dictionary = b.staff.p[h]; var skill := clampf(0.55 + 0.42 * x.skill - x.tired / 350.0, 0.5, 0.96)
	if not i.asks.is_empty(): var q: Dictionary = i.asks[0]; var o := best(q.id); b.ops.answer(i, q.id, o if o != "" and rnd(skill) else q.other, h); return
	var n := next(skill); if n != "": order(n, true, h)
## What a good boss would say now. skill: how often it is really that
func next(skill := 1.0) -> String:
	var l: Array = wise().filter(func(id: String) -> bool: return said.has(id) and not d.times.has("gave:" + id) and can(id) == "" and _ripe(id)); if l.is_empty(): return ""
	var sound := l.filter(func(id: String) -> bool: return doubt(id) == ""); if not sound.is_empty(): l = sound      # what makes somebody ask twice waits until nothing else is left
	elif rnd(skill) and (since("last_order") >= 0.0 and since("last_order") < 150.0 or d.people.values().any(func(q: Dictionary) -> bool: return q.then != "" or q.work > 0.0)): return ""
	return l[0] if rnd(skill) or l.size() < 2 else l[1 + b.rng.randi() % (l.size() - 1)]
## Nobody opens the sky or the ground again a minute after he has shut it
func _ripe(id: String) -> bool:
	return not id in ["go", "dep", "move"] or d.phase in ["clear", "after"] or since({"go": "held", "dep": "gave:stop_dep", "move": "gave:all_stop"}[id]) > 400.0
## The line in the list
func refresh() -> void:
	if i.is_empty() or i.state == "closed": return
	i.known = d.facts.filter(func(x: Dictionary) -> bool: return x.sure != "wrong").map(func(x: Dictionary) -> String: return x.text); i.waits = "you" if not i.asks.is_empty() else ""; i.gap = ""; i.owner = "" if d.people.is_empty() else d.people.keys()[0]
	i.level = "danger" if i.stage >= 2 or d.phase in ["signs", "coming", "scene"] and i.stage >= 1 else ("worse" if d.phase in ["signs", "coming", "scene", "work"] else "held"); i.trend = "worse" if i.stage >= 2 else "held"
	i.status = "%s asks you" % name_of(i.asks[0].who) if not i.asks.is_empty() else str(WORD.get(d.phase, "Under way")); i.pulse = not i.asks.is_empty() and i.level == "danger"

# ================================================================== the telephones: one voice, one call at a time
func phone(id: String, s: float) -> void: d.calls.append({"id": id, "left": s, "s": s})
func _phones() -> void:
	for k in mini(d.hands - int(d.people.has("liaison")), d.calls.size()):
		var c: Dictionary = d.calls[k]; c.left -= 1.0 * (1.0 if b.fx_none("phones") else 0.6); if c.left > 0.0: continue
		d.calls.erase(c); _when("call:" + str(c.id), ""); return
func calling(id: String) -> bool: return d.calls.any(func(c: Dictionary) -> bool: return c.id == id)
func _busy_line() -> String: return "" if d.calls.size() < d.hands + 1 else ["I've still got somebody on the line, then I do that.", "After this call.", "Two calls first, then that one."][mini(d.calls.size() - 1, 2)]

# ================================================================== the city's cars come to the west gate, and somebody has to let them in
func call_city(l: Array) -> void:
	for u: String in l: if b.ops.units[u].state == "home": unit(u, BossOps.MEET, "", float(BossOps.UNIT[u][2]) * span(0.8, 1.2))
	if b.ops.learned.has("gate") and not on("gate") and busy("guard") == "" and b.staff.p.guard.task.is_empty(): d.used.gate = b.time; go("guard", BossOps.MEET, "opens the west gate", "gate"); tell("guard", "I'm going to the west gate, like we said last time.")
func waiting_out() -> Array: return CITY.filter(func(u: String) -> bool: return mine(u) and b.ops.units[u].state == "there" and b.ops.units[u].place == BossOps.MEET)
func _gate() -> void:
	if on("gate") and not CITY.any(func(u: String) -> bool: return mine(u) and b.ops.units[u].place == BossOps.MEET):      # all of them are in: whoever has opened it goes back to his own work
		for id: String in d.people.keys(): if d.people[id].then == "gate" and d.people[id].state == "working" and d.people[id].work <= 0.0: let_go(id)
	var l := waiting_out(); if l.is_empty(): return
	if on("gate"):
		for u: String in l: var to_ := city_goes(u); var s := unit(u, to_ if to_ != BossOps.MEET else "field"); if not on("led"): put("led"); note("guard" if here("guard") else "ops1", "I've got them behind me. We're there in %s." % BossBrain.span(s))
	elif not on("asked:gate") and since("meet:" + l[0]) > 14.0 and not d.people.values().any(func(q: Dictionary) -> bool: return q.then == "gate"):
		var o := [["guard", "The guard is coming to open it"], ["ops1", "The airfield car comes and leads you in"], ["cut", "Cut the lock, and follow the road to the left"]].filter(func(x: Array) -> bool: return x[0] == "cut" or busy(x[0]) == "")
		put("at_gate", {"amb2": "ambulance"}.get(l[0], l[0])); ask("gate", str(val("at_gate")), one(["We're at the west gate. It's locked, and there's nobody here.", "Hello? We're standing at a closed gate on the west side. Who lets us in?", "There's a gate here, a chain on it, and a sign with a dog. Is that the right one?"]), o, 75.0, "cut", "phone")
func city_goes(_u: String) -> String: return scene()

# ================================================================== what is the same in most stories
func look_base(id: String) -> String:
	match id:
		"see": return "" if d.phase in ["scene", "people", "work"] and sees() != "" else "-"
		"gate": return "" if not on("gate") and CITY.any(mine) and not open_ask("gate") and not d.people.values().any(func(q: Dictionary) -> bool: return q.then == "gate") else "-"
		"hold": return "" if not on("held") and d.phase in ["signs", "coming", "scene", "work"] else "-"
		"go": return "" if on("held") else "-"
		"stop_dep": return "" if not on("no_dep") and d.phase in ["signs", "coming", "scene", "work"] else "-"
		"dep": return "" if on("no_dep") else "-"
		"hands": return "" if d.calls.size() >= 2 and d.hands < 2 and _helper() != "" else "-"
		"over": return "" if d.phase == "after" and i.asks.is_empty() and not waits_for("debrief") else "-"
		"debrief": return "" if d.phase == "after" and i.asks.is_empty() else "-"
	return "-"
func _helper() -> String:
	for id: String in ["jonas", "elif", "samuel"]: if b.staff.p[id].desk == "" and b.staff.p[id].task.is_empty() and not b.staff.p[id].state in ["away", "aside", "way"]: return id
	return ""
func done_base(id: String, _by := "boss") -> String:
	match id:
		"see": return sees()
		"gate": return "On my way. %s." % BossBrain.up(BossBrain.span(go("guard", BossOps.MEET, "opens the west gate", "gate")))
		"hold": put("held"); mark("held"); d.used.erase("go"); b.w.stop_until = maxf(b.w.stop_until, Sim.time + 1500.0); return one(["Everybody else stays outside.", "I'm keeping them out. They won't like it.", "Nobody comes in. I'm telling them to slow down.", "They're all going round in circles now. That's all right for a while."])
		"go": put("held", false); d.used.erase("hold"); b.w.stop_until = 0.0; return one(["Good. I'm bringing them in one by one.", "The first one's turning in.", "They'll be glad. I'm starting with the one that's been waiting longest."])
		"stop_dep": put("no_dep"); d.used.erase("dep"); b.talk.force.no_takeoff = b.time; b.talk._obey(); return one(["Nobody leaves.", "They're standing still. I've told them why.", "All right. The next one was just about to go."])
		"dep": put("no_dep", false); d.used.erase("stop_dep"); b.talk._off("no_takeoff"); return one(["They're moving again.", "The first one's rolling.", "Good. There are five of them in the queue."])
		"hands": var h := _helper(); d.hands = 2; b.staff.go(h, "ops", Callable(), "helps with the phones"); return "%s sits down with me." % b.staff.name_of(h)
		"over": _the_end("over"); return "Good. Then I'll thank everybody and send them home."
		"debrief":
			put("debrief"); for w: String in b.staff.p: if b.staff.p[w].get("in_op", 0) == i.id and b.staff.p[w].desk == "" and b.staff.p[w].task.is_empty(): b.staff.go(w, "ops", Callable(), "talks about it")
			later(span(70.0, 110.0), "debrief"); return "I'll get them together."
	return ""
## Things every story knows. True = it was one of them
func common(what: String, _arg: Variant) -> bool:
	match what:
		"gate":
			if on("gate"): tell(_arg if _arg is String and _arg != "" else "guard", one(["It's open already. Somebody was quicker than me.", "The gate's open, and there's nobody here. Then I'm going back."])); return true
			if not on("key") and rnd(0.2) and str(_arg) in ["", "guard"] and here("guard"): put("key"); later(span(45.0, 90.0), "gate", _arg); tell("guard", one(["This key doesn't fit. Somebody's changed the lock. I'm getting the bolt cutter.", "The lock's rusted. Give me a minute with the hammer."])); return true
			put("gate"); tell(_arg if _arg is String and _arg != "" else "guard", "The gate's open."); return true
		"lost": tell(str(val("at_gate", "town")), one(["We're standing in front of a hangar. This isn't it, is it?", "There's a big blue door in front of us. Where are we?"])); return true
		"debrief": _debrief(); _the_end("debrief"); return true
	return false
func answered_base(q: String, o: String) -> bool:
	if q != "gate": return false
	match o:
		"cut":
			put("gate"); put("cut"); note(str(val("at_gate", "town")), one(["Then we cut it. Which way is left?", "All right, the chain's off. We're driving in.", "It's open. Your lock's in two pieces, I'm sorry."])); b.incidents.later("fence_hole", span(420.0, 900.0), [i.id]); if rnd(0.45): later(20.0, "lost"); for u: String in waiting_out(): unit(u, city_goes(u), "", b.ops.eta(u, city_goes(u)) + 130.0)
			put("led")
		_: d.used.gate = b.time; var s := go(o, BossOps.MEET, "opens the west gate", "gate"); note(o, "I'm going. %s." % BossBrain.up(BossBrain.span(s)))
	return true
## What went wrong is said once, in a closed room. The next time it is better
func lessons() -> Array:                 ## [[key, who, what he says]]
	var l := []
	if on("cut") or on("asked:gate"): l.append(["gate", "guard", "Nobody was at the gate for the city's cars. Next time I go there as soon as they're called."])
	if val("press_wrong", false): l.append(["press", "liaison", "We told the newspaper something we didn't know. Next time only what somebody has seen."])
	return l
func _debrief() -> void:
	var l := b.mixed(lessons())
	for x: Array in l.slice(0, 2): b.ops.learned[x[0]] = true; tell(x[1], x[2], "desk")
	if l.is_empty(): tell("liaison", _quiet_end(), "desk")
	for w: String in b.staff.p: if b.staff.p[w].get("in_op", 0) == i.id: var x: Dictionary = b.staff.p[w]; x.mood = minf(100.0, x.mood + 7.0); x.bond = minf(100.0, x.bond + 5.0)
func _quiet_end() -> String:
	if d.harm > 5.0 or d.hurt > 2: return one(["Nobody wanted to start. Then they all talked at once.", "A long silence, and then one of them said: next time we call you earlier.", "They're tired, and nobody's proud of it. But they came, all of them."])
	return one(["Nobody had much to say. It went well.", "Short meeting. They're tired, and a bit proud.", "They ate all my biscuits and went back to work. I think that's a good sign.", "The chief said thank you to everybody, one by one. He's never done that before.", "We talked for five minutes, and then somebody laughed for the first time."])
func _the_end(_how: String) -> void: over(ending())
func ending() -> String: return "It is over."
