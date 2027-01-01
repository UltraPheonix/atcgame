class_name BossClerk
extends RefCounted
## Writes into the book (boss/book.gd) what is reported, ordered and promised about every incident, without touching boss/incidents.gd: it listens to the signals of the brain and looks once a second
## at who is on his way. It also keeps what the screens need beside it: which incident the boss has opened, what he has put aside, what is over, and the log of the evening.
## It decides nothing. Every screen that counts or marks an incident asks here, so that the same thing has the same number everywhere.
##   look(i)       {mine, new, told, danger, aside}: how its mark looks          lists()      {mine, held, aside, quiet}: the open ones, every one in its group
##   who_until(i)  ["Bea, there 16:58", false]: who, and the time he gave; true = that time has passed
##   news(i)       s since somebody said something about it                       put_aside(id, until), take_back(id), opened(id)

const WAY := "On the way"
const NO_NEWS := 600.0                   ## s without a word: "no news"
const NAMES := {"boss": "You", "ambulance": "The ambulance", "police": "The police", "firm": "The firm", "tanker": "The tanker", "buses": "The buses", "town_fire": "The town's fire engine", "press": "The newspaper", "center": "Bay Center"}
const CAT := {"service": "machines", "part": "machines", "radio": "people", "slip": "people", "note": "people", "alone": "people", "tow": "ramp", "ramp": "ramp", "after": "runways"}
const TEAM := {"technicians": "machines", "airfield": "runways", "snow": "runways", "fire": "runways", "ramp": "ramp", "controllers": "people", "liaison": "people", "security": "people"}
const PAST := 60
const LOG := 400

var b: BossBrain
var aside := {}                          ## incident -> b.time until which it waits
var seen := {}                           ## incident -> b.time when he opened it
var past: Array = []                     ## what is over, oldest first: {id, n, title, where, t0, t1, who, ending, outcome, leaves, said}
var log: Array = []                      ## {t, cat, who, text, n, id}       cat: "" "orders" "calls" "machines" "runways" "ramp" "people"
var told: Array = []                     ## {t, who, text}: what he ordered with his own hand, and who answered it. Not saved: the log keeps the orders
var asking := ""                         ## the order that is being given right now
var _in := {}                            ## incident -> {"t12": id of the word about task 12, ...}
var _last := {}                          ## incident -> the last line of its story that is in the log
var _calls := 0

func _init(brain: BossBrain) -> void:
	b = brain; b.opened.connect(_opened); b.staged.connect(_staged); b.closed.connect(_closed); b.event.connect(_event); b.settled.connect(_settled); b.line.connect(_line)
func release() -> void: b = null; _in.clear(); _last.clear()
static func key(i: Dictionary) -> String: return "inc:%d" % i.id

# ================================================================== what the screens ask
func mine(i: Dictionary) -> bool: return (i.waits == "you" and i.get("_handed", "") == "" or not i.get("asks", []).is_empty()) and not aside.has(i.id) and i.state != "closed"
func look(i: Dictionary) -> Dictionary:
	var me := mine(i); return {"mine": me, "new": me and not seen.has(i.id), "told": not i.get("sure", true), "danger": i.get("level", "") == "danger", "aside": aside.has(i.id)}
## While a page is being drawn nothing changes, and it asks for the same things up to seven times: then they are worked out once. asked = null: nobody draws (BossPanel._draw)
static var asked: Variant = null
static func once(k: Variant, f: Callable) -> Variant:
	if asked == null: return f.call()
	if not asked.has(k): asked[k] = f.call()
	return asked[k]
func lists() -> Dictionary: return once("lists", _lists)
func _lists() -> Dictionary:
	var o := {"mine": [], "held": [], "aside": [], "quiet": [], "asks": b.decisions.filter(func(d: Dictionary) -> bool: return d.get("via", "") != "phone")}      # asks: somebody waits for an answer of his
	for i: Dictionary in b.incidents.open(): (o.aside if aside.has(i.id) else (o.mine if mine(i) else o.held)).append(i); if news(i) >= NO_NEWS and not aside.has(i.id): o.quiet.append(i)
	return o
## "9 open, 1 waits for you": the same words on every screen
func words() -> Array:
	var n: int = b.incidents.open().size(); var l := lists(); var m: int = l.mine.size() + l.asks.size(); return ["%d open" % n if n > 0 else "Nothing is open", ("1 waits for you" if m == 1 else "%d wait for you" % m) if m > 0 else ""]
func news(i: Dictionary) -> float:
	var t: float = i.t0; var f: Array = b.book.facts(key(i)); if not f.is_empty(): t = maxf(t, f[-1].t)
	for n in range(i.story.size() - 1, -1, -1): if not i.story[n].who in ["", "boss"]: t = maxf(t, i.story[n].t); break
	return b.time - t
func name_of(who: String) -> String: return NAMES[who] if NAMES.has(who) else (b.staff.The(who) if b.staff.p.has(who) else BossBrain.up(who))
## A word on the glass: ["there 16:58", false], ["said 16:58, 4 min over", true] when that time has passed
func due(w: Dictionary) -> Array:
	if w.due < 0.0: return ["", false]
	return ["said %s, %s" % [b.clock(w.due), _late(w.due)], true] if w.state == "late" or w.due < b.time else [("there " if w.text == WAY else "until ") + b.clock(w.due), false]
func _late(t: float) -> String: return "%s over" % b.mins(maxf(b.time - t, 60.0))
const HAS := "Sees it through"
func who_until(i: Dictionary) -> Array:
	if aside.has(i.id): return ["until %s" % b.clock(aside[i.id]), false]
	if not i.get("asks", []).is_empty() or b.ops.of(i) != null or i.waits == "runway": return [str(i.status), false]
	var l: Array = b.book.words(key(i)).filter(func(w: Dictionary) -> bool: return w.state in ["open", "late"] and w.who != "boss"); var on := {}
	for w: Dictionary in l: if on.is_empty() or w.due >= 0.0 and (on.due < 0.0 or w.who == i.owner or on.who != i.owner): on = w
	if on.is_empty() or on.text == HAS and on.due < 0.0: return ["%s sees it through" % b.staff.The(i._handed) if i._handed != "" else ("nobody" if i.waits == "you" else str(i.status)), false]
	var d := due(on); return [name_of(on.who) + (" " if d[1] else ", ") + d[0] if d[0] != "" else "%s: %s" % [name_of(on.who), BossBrain.low(on.text)], d[1]]
## What somebody has said about his own work: ["there 16:58", false]; ["4 min over", true] when that time has passed, ["", false] when he gave none
func says(who: String) -> Array:
	var t: Dictionary = b.staff.p[who].task if b.staff.p.has(who) else {}; if t.is_empty(): return ["", false]
	if t.has("slot"): return ["until %s" % b.clock(t.slot.t1), false] if t.slot.t1 >= b.time else [_late(t.slot.t1), true]
	var l: Array = b.book.words("inc:%d" % int(t.get("incident", 0))); for n in range(l.size() - 1, -1, -1): if l[n].who == who and l[n].state in ["open", "late"]: var d := due(l[n]); return [_late(l[n].due), true] if d[1] else d
	return ["", false]
## b.time at which it should be settled as far as anybody has said, -1 = nobody gave a time
func end_of(i: Dictionary) -> float:
	var t := -1.0; for w: Dictionary in b.book.words(key(i)): if w.state in ["open", "late"]: t = maxf(t, w.due)
	return t
## The plane in the air with the least fuel, the same one on Sky and on the bar: [callsign, minutes], [] = none
func least_fuel() -> Array:
	var o := []
	for a: Aircraft in Sim.aircraft: if a.is_arrival and not a.on_ground and not a.phase in [Aircraft.Phase.CLIMB, Aircraft.Phase.CRASHED] and a.fuel_min > 0.0 and (o.is_empty() or a.fuel_min < o[1]): o = [a.callsign, a.fuel_min]
	return o
## Who has landed and finds somebody on his gate: [{"who", "stand", "by": the callsign that stands there}]. The same planes that become an incident (gates.gd)
func gate_queue() -> Array:
	var o := []; const P := Aircraft.Phase
	for a: Aircraft in Sim.aircraft:
		if not a.is_arrival or not a.on_ground or a.stand == "" or a.phase in [P.ARRIVED, P.CRASHED]: continue
		var on := b.w.at_stand(a.stand); if on != null and on != a: o.append({"who": a.callsign, "stand": a.stand, "by": on.callsign})
	return o
## Landings an hour: [what the runways can take now, what was asked for], the same on Airport and on the bar
func landings() -> Array: return [int(round(b.runways.effective())), b.runways.wish if b.runways.wish > 0 else b.runways.rate]
## Where it is, as short as people say it: "27R", "gate 16", "NTC816", "server hall"
func place(i: Dictionary) -> String:
	var w: String = str(i.where).get_slice(",", 0).trim_prefix("Runway "); var a: Aircraft = Sim.by_id(int(i.ref.get("ac_id", 0))) if w == "In the air" else null
	return a.callsign if a != null else BossBrain.low(w)
func opened(id: int) -> void: seen[id] = b.time
func put_aside(id: int, until: float) -> Dictionary:
	var i := b.incidents.get_one(id); if i.is_empty() or i.state == "closed": return b.no("That's over.")
	var r := b.incidents.leave(id); if r.ok: aside[id] = until; opened(id); b.touch("incidents")
	return r
func take_back(id: int) -> void: var i := b.incidents.get_one(id); aside.erase(id); if not i.is_empty(): i._left_alone = false; b.touch("incidents")

# ================================================================== what is written
func tick(_s: float) -> void:
	for i: Dictionary in b.incidents.list: _follow(i)
	for id: int in aside.keys():
		var i := b.incidents.get_one(id); if i.is_empty() or i.state == "closed": aside.erase(id); continue
		if i._left_alone and b.time < aside[id]: continue          # it also comes back when it has got worse (incidents.gd _stage)
		take_back(id); seen.erase(id)
	while _calls < b.phones.log.size(): var c: Dictionary = b.phones.log[_calls]; _calls += 1; _write("calls", "boss" if c.how == "made" else c.name, str(c.get("line", "Called %s" % c.name)) if c.how == "made" else {"answered": "Called: %s", "missed": "Rang and gave up: %s"}.get(c.how, "%s") % c.text, 0, c.t)
	_calls = mini(_calls, b.phones.log.size())
func _write(cat: String, who: String, text: String, id := 0, t := -1.0) -> void:
	if b.mute or text == "": return
	var i := b.incidents.get_one(id); log.append({"t": b.time if t < 0.0 else t, "cat": cat, "who": who, "text": text, "n": int(i.get("n", 0)), "id": id}); if log.size() > LOG: log.pop_front()
func _opened(i: Dictionary) -> void:
	if b.mute: return
	_in[i.id] = {}; if i._k.has("op"): return
	b.book.fact(key(i), i.told.text, i.told.who, _how(i), "confirmed" if i.sure else "reported")
func _staged(i: Dictionary, old: int, new: int) -> void:
	if b.mute or new <= old: return
	seen.erase(i.id); if b.ops.of(i) != null: return
	var was: String = b.incidents.minds.grown(i) if b.incidents.minds != null else ""; var old_: int = b.incidents.minds._fact(i, was) if was != "" else 0
	b.book.fact(key(i), i._k.say[mini(new, 3)], i.told.who, _how(i), "confirmed" if i.sure else "reported", old_)
func _event(e: Dictionary) -> void:
	if e.kind == "closed": return                          # _closed says it, with who did it
	var i := b.incidents.get_one(e.incident); var who := ""; var t := str(e.text)
	if e.kind in ["incident", "worse"] and not i.is_empty(): who = i.told.who; t = "“%s”" % (str(i.told.text) if e.kind == "incident" else t.trim_prefix(str(i.title) + ": "))
	elif e.kind in ["alone", "slip"]: for x: String in b.staff.p: if t.begins_with(b.staff.name_of(x) + " "): who = x; t = BossBrain.up(t.trim_prefix(b.staff.name_of(x) + " ")); break
	if e.kind == "slip" and log.slice(-30).any(func(q: Dictionary) -> bool: return q.who == who and q.text == t and b.time - q.t < 900.0): return      # once is enough
	_write(CAT.get(e.kind, TEAM.get(i.get("team", ""), "")), who, t, e.incident)
func _settled(d: Dictionary, option: String, by: String) -> void:
	for o: Dictionary in d.options: if o.id == option: _write("orders" if by == "boss" else "people", by if by == "boss" else str(d.get("who", "")), "%s: %s." % [d.title, BossBrain.low(str(o.label)).rstrip(".?!")])
func _closed(i: Dictionary) -> void:
	if b.mute: return
	_follow(i); var k := key(i); var l: Array = i.story.filter(func(s: Dictionary) -> bool: return not s.who in ["", "boss"] and s.text != i.outcome); var who: String = i.owner if i.owner != "" else i.told.who
	if i.bogus and not l.is_empty(): var f := b.book.facts(k); b.book.fact(k, l[-1].text, l[-1].who, "seen", "confirmed", f[0].id if not f.is_empty() else 0); who = l[-1].who
	for w: Dictionary in b.book.words(k): if w.state in ["open", "late"]: b.book.settle(w.id, "kept", "Done %s" % b.clock(b.time))
	past.append({"id": i.id, "n": i.n, "title": i.title, "where": i.where, "t0": i.t0, "t1": b.time, "who": who, "ending": i.get("ending", "good"), "outcome": i.outcome, "leaves": i.leaves.duplicate(), "said": i.story.slice(-16).map(func(s: Dictionary) -> Dictionary: return {"clock": s.clock, "who": s.who, "text": s.text})}); if past.size() > PAST: past.pop_front()
	_write(TEAM.get(i.team, ""), who, "Over: %s. %s" % [i.title, i.outcome], i.id); _in.erase(i.id); _last.erase(i.id); aside.erase(i.id); seen.erase(i.id)
## Somebody says something while he is on his way or works: when it takes longer than he said, he says so now
func _line(who: String, _t: String, _how: String) -> void:
	if not b.staff.p.has(who): return
	if asking != "": told.append({"t": b.time, "who": who, "text": asking}); asking = ""; if told.size() > 60: told.pop_front()
	restate(who)
## He gives a new time, when the old one will not do any more
func restate(who: String) -> void:
	var t: Dictionary = b.staff.p[who].task; var i := b.incidents.get_one(int(t.get("incident", 0))) if not t.is_empty() else {}; if b.mute or i.is_empty() or i.state == "closed" or b.ops.of(i) != null or not _in.has(i.id): return
	_follow(i); var w := b.book.one(int(_in[i.id].get("t%d" % t.id, 0))); if w.is_empty() or w.due < 0.0 or not w.state in ["open", "late"]: return
	var end := b.time + _left(t); if absf(end - w.due) < 75.0: return
	b.book.settle(w.id, "back", "Later: %s" % b.clock(end)); _in[i.id]["t%d" % t.id] = b.book.word(key(i), w.text, who, "boss", end)
func _left(t: Dictionary) -> float: return float(b.staff.p[t.who].left_s) if t.state == "going" else b.incidents.said_left(t)

## What has changed about one incident since the last look
func _follow(i: Dictionary) -> void:
	_story(i); var op := b.ops.of(i); if op != null: _op(i, op); return
	var m: Dictionary = _in.get_or_add(i.id, {}); var k := key(i)
	for t: Dictionary in i.tasks:
		var q := "t%d" % t.id; var was: String = m.get(q + "s", ""); if was == t.state or was == "" and t.state in ["done", "stopped"]: continue
		m[q + "s"] = t.state; var at := b.clock(b.time)
		if m.has(q): b.book.settle(m[q], "back" if t.state == "stopped" else ("broken" if t.state == "done" and i._used.get(t.way, "") == "failed" else "kept"), "Stopped %s" % at if t.state == "stopped" else ("Arrived %s" % at if was == "going" else ("It did not work" if i._used.get(t.way, "") == "failed" else ("Done %s" % at if was == "working" else ""))))
		if t.state == "going": m[q] = b.book.word(k, WAY, t.who, "boss", b.time + _left(t))
		elif t.state == "working": m[q] = b.book.word(k, t.text, t.who, "boss", b.time + _left(t)); _arrives(i, t)
		elif t.state == "waits": m[q] = b.book.word(k, "Comes after the other job", t.who, "boss")
	for n in i.services.size():
		var s: Dictionary = i.services[n]; var q := "s%d" % n; var was: String = m.get(q + "s", ""); if was == s.state: continue
		m[q + "s"] = s.state; if m.has(q): b.book.settle(m[q], "back" if s.state == "gone" else "kept", {"gone": "Not needed any more", "there": "Arrived %s" % b.clock(b.time)}.get(s.state, "") if was != "working" else "Done %s" % b.clock(b.time))
		if s.state == "coming": m[q] = b.book.word(k, WAY, s.id, "boss", b.time + s.left_s)
		elif s.state == "working": m[q] = b.book.word(k, "Working", s.id, "boss", b.time + s.left_s)
	for w: Dictionary in i._ways:
		var st: String = i._used.get(w.id, ""); var q := "w" + str(w.id); if st == "" or m.get(q + "s", "") == st or w.has("role") or w.has("need") or str(w.id).begins_with("ask:"): continue      # what comes of a question stands above, in what we know
		m[q + "s"] = st
		if not m.has(q):
			var at := -1.0; for x: Dictionary in i._wait: if x.w.id == w.id: at = x.t
			m[q] = b.book.word(k, w.label, i.told.who, "boss", at)
		if st == "yes": b.book.settle(m[q], "kept", "Done %s" % b.clock(b.time))
		elif st == "failed": b.book.settle(m[q], "broken", "It did not work")
	if i._handed != "" and not m.has("h" + i._handed): m["h" + i._handed] = b.book.word(k, HAS, i._handed, "boss")
## He goes on with another piece of work under the same order: the old line is done, a new one begins
func renew(i: Dictionary, t: Dictionary, note: String) -> void:
	var m: Dictionary = _in.get(i.id, {}); var q := "t%d" % t.id; if m.has(q): b.book.settle(m[q], "kept", note)
	m.erase(q); m.erase(q + "s")
## He is there and sees it with his own eyes
func _arrives(i: Dictionary, t: Dictionary) -> void:
	if i.bogus or b.incidents.hidden(i) or t.need < 0 and t.way == "" or not b.staff.p.has(t.who): return
	var k := key(i); var l := [i._k.say[mini(i.stage, 3)]] + machine_words(i); if b.book.facts(k).any(func(f: Dictionary) -> bool: return f.fixes != 0 and f.how == "seen" and f.sure == "confirmed"): l.pop_front()      # he has just put the first word right
	for s: String in l: if not b.book.facts(k).any(func(f: Dictionary) -> bool: return f.sure == "confirmed" and (f.text == s or s in i._k.say and f.text == i.told.text)): b.book.fact(k, s, t.who, "seen", "confirmed")
func _op(i: Dictionary, op: BossOp) -> void:
	var m: Dictionary = _in.get_or_add(i.id, {})
	for f: Dictionary in op.d.facts:
		var q: String = "f" + str(f.key); var v: String = str(f.text) + str(f.sure); if m.get(q + "s", "") == v: continue
		m[q + "s"] = v; if f.sure == "wrong" and str(f.key).ends_with("~"): continue
		if f.sure == "wrong":
			if m.has(q): b.book.fact(key(i), "That was wrong.", f.who, "told", "reported", m[q])
		else: m[q] = b.book.fact(key(i), f.text, f.who, "seen" if f.sure == "confirmed" else "told", f.sure, m.get(q, 0) if m.has(q) and b.book.one(m[q]).get("text", "") != f.text else 0)
func _story(i: Dictionary) -> void:
	if i.story.is_empty(): return
	var n: int = i.story.size() - 1; var last: Variant = _last.get(i.id); while n >= 0 and not (last is Dictionary and is_same(i.story[n], last)): n -= 1
	_last[i.id] = i.story[-1]; if last == null: n = -1
	for q in range(n + 1, i.story.size()): var s: Dictionary = i.story[q]; if s.who == "boss": _write("orders", "boss", words_of(s.text), i.id, s.t)
## An order as he would say it: nobody says "hand:olav"
func words_of(t: String) -> String:
	if t.begins_with("Ask ") and "?" in t: return t.get_slice(": ", 1).trim_suffix(".")      # the question itself (boss/found.gd)
	return "%s, see this one through." % BossBrain.up(b.staff.name_of(t.trim_prefix("hand:").trim_suffix("."))) if t.begins_with("hand:") else t
## Nobody answered, so somebody did it without an order: w is a word of the book about this incident
func on_his_own(i: Dictionary, w: Dictionary) -> bool:
	var told_: Array = i.story.filter(func(s: Dictionary) -> bool: return s.who == "boss").map(func(s: Dictionary) -> String: return s.text); var by_role := false
	for v: Dictionary in i._ways:
		if v.label == w.text and not v.has("role") and not v.has("need"): return not told_.has(v.label + ".")
		by_role = by_role or v.has("role") and told_.has(v.label + ".")
	return b.staff.p.has(w.who) and i._handed != w.who and not by_role and not told_.has("Send %s." % b.staff.the(w.who)) and i.tasks.any(func(t: Dictionary) -> bool: return t.who == w.who and t.alone)
## What he and one of his people have said to each other, newest last. An answer has the same time as the order it answers: the order stands before it, otherwise nobody knows what "Done." means
func talk(id: String) -> Array:
	var o := []; var by := {}; var own := told.filter(func(s: Dictionary) -> bool: return s.who == id)
	for c: Dictionary in b.channels.ch.values(): for e: Dictionary in c.log: if e.me: by[e.t] = e.text
	for s: Dictionary in log: if s.cat == "orders" and s.who == "boss": by[s.t] = _to(id, s.text, s.id)
	for q: Dictionary in b.talk.lines(id):
		if not q.me:
			var t: String = by.get(q.t, "")
			for n in own.size(): if own[n].t == q.t: t = _to(id, own[n].text); own.remove_at(n); break
			by.erase(q.t)
			if t != "": o.append({"t": q.t, "me": true, "text": t})
			else:
				for w: Dictionary in b.book.words():
					if w.who != id or absf(w.t - q.t) >= 3.0 or w.text == WAY or not str(w.key).begins_with("inc:"): continue
					var i := b.incidents.get_one(int(str(w.key).trim_prefix("inc:")))
					if not i.is_empty() and i._ways.any(func(v: Dictionary) -> bool: return v.label == w.text) and on_his_own(i, w): o.append({"t": q.t, "me": false, "text": "Without an order: %s." % BossBrain.low(str(w.text)), "note": true}); break
		o.append(q)
	return o
## The same order, said to him: not "Send Olav" but "Fuel farm: please go there"
func _to(id: String, t: String, inc := 0) -> String:
	for x: String in b.staff.p:
		if t == "Send %s." % b.staff.the(x):
			if x != id: return ""      # that was for somebody else
			var i := b.incidents.get_one(inc); var at: String = str(i.where) if not i.is_empty() else ""; for y: Dictionary in past: if at == "" and y.id == inc: at = y.where
			return "%s: please go there." % at if at != "" else "Please go there."
	return t
const DESKS := {"TWR": "Tower", "GND": "Ground", "DEL": "Delivery", "APP": "Approach"}
## What one of them does or where he is, the way one says it: "at Delivery", "in the workshop", "taking over Ground"
func doing(c: Dictionary) -> String:
	var t: String = c.doing; var p: String = c.place
	if t == "": return "at %s" % DESKS.get(p.get_slice(":", 1), p.get_slice(":", 1)) if p.begins_with("desk:") or p.begins_with("beside:") else b.w.spot(p)
	for d: String in DESKS: if t.ends_with(" " + d): return t.trim_suffix(d) + DESKS[d]
	return t

# ------------------------------------------------------------------ gauges, and what only somebody on the spot can say
const GAUGE := ["Batteries for", "Generator:", "Server hall", "Braking"]
## What can be read from here now, without anybody going there: [[words, from where], ...]
func gauges(i: Dictionary) -> Array:
	var o := []; if b.incidents.found != null: for q: Dictionary in b.incidents.found.clues(i.id): if q.how == "gauge": o.append([q.text, "measured, %s" % b.clock(q.t)])
	for s: String in i.known:
		if GAUGE.any(func(g: String) -> bool: return s.begins_with(g)): o.append([s, "measured, now"])
		elif i._k.src == "plane": o.append([s, "from the flight plan" if "on board" in s else "on the radar, now"])
	return o
func machine_words(i: Dictionary) -> Array: return i.known.filter(func(s: String) -> bool: return i._k.src != "plane" and not s.begins_with("Reason:") and not GAUGE.any(func(g: String) -> bool: return s.begins_with(g)))

# ================================================================== from evening to evening
## How the first one knows it: what a pilot reports, the controller has only heard; how somebody feels, he can only say
static func _how(i: Dictionary) -> String:
	var by: String = i.get("told", {}).get("by", ""); if by in ["gauge", "noise", "window"] and not i.quiet: return {"gauge": "gauge", "noise": "heard", "window": "seen"}[by]
	return "heard" if i._k.get("src", "") == "plane" else ("told" if str(i._k.get("place", "")).begins_with("desk") else "seen" if i.sure else "told")
func save() -> Dictionary: return {"aside": aside.duplicate(), "seen": seen.duplicate(), "past": past.duplicate(true), "log": log.duplicate(true)}
func lay(d: Dictionary, hours := 0.0) -> void:
	past = Keep.fit([], d.get("past")).filter(func(x: Variant) -> bool: return x is Dictionary and x.has_all(["id", "n", "title", "where", "t0", "t1", "who", "ending", "outcome", "leaves", "said"]))
	log = Keep.fit([], d.get("log")).filter(func(x: Variant) -> bool: return x is Dictionary and x.has_all(["t", "cat", "who", "text", "n", "id"])); _in.clear(); _last.clear(); _calls = b.phones.log.size(); var open := {}
	for i: Dictionary in b.incidents.list: open[key(i)] = i; _in[i.id] = {}; if not i.story.is_empty(): _last[i.id] = i.story[-1]
	for id: Variant in Keep.fit({}, d.get("aside")): var i := b.incidents.get_one(int(id)); if not i.is_empty() and i.state != "closed" and hours < 0.75: aside[int(id)] = float(d.aside[id]); i._left_alone = true
	for id: Variant in Keep.fit({}, d.get("seen")): if not b.incidents.get_one(int(id)).is_empty(): seen[int(id)] = float(d.seen[id])
	# the same people are still on their way: their words go on, nobody promises it a second time
	for w: Dictionary in b.book.words():
		if not w.state in ["open", "late"] or not str(w.key).begins_with("inc:"): continue
		if not open.has(w.key): b.book.away("Settled while you were away", w.key); continue
		var i: Dictionary = open[w.key]; var m: Dictionary = _in[i.id]
		for t: Dictionary in i.tasks: if t.who == w.who and t.state in ["going", "working"] and (w.text == WAY) == (t.state == "going"): m["t%d" % t.id] = w.id; m["t%ds" % t.id] = t.state
		for n in i.services.size(): var s: Dictionary = i.services[n]; if s.id == w.who and (w.text == WAY) == (s.state == "coming"): m["s%d" % n] = w.id; m["s%ds" % n] = s.state
		for q: Dictionary in i._ways: if q.label == w.text and w.who == i.told.who: m["w" + str(q.id)] = w.id
		if w.who == i._handed and w.text == HAS: m["h" + i._handed] = w.id
	for i: Dictionary in b.incidents.list: for q: Dictionary in i._ways: if i._used.get(q.id, "") in ["yes", "failed"]: _in[i.id]["w%ss" % q.id] = i._used[q.id]
