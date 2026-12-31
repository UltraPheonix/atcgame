class_name BossDoor
extends RefCounted
## The doorman. Only so many things ask for the boss at once, and there is a quiet moment between two that he has not asked for. Whoever finds no place waits at the door and comes later: nothing is dropped without a word.
## What does not wait: a caller he has picked up himself, an answer to an order of his, whatever belongs to a large emergency, and a controller who still holds planes because of him.
##   b.may_ask()            is there a place for a question now?      b.may_ask(true): for a small one, that also keeps out of a breather and of a large emergency
##   b.ask({...})           a question: comes in now, or stands at the door. Plain data only, so that it can be saved: effects are words ("relieve:APP:jonas", "mood:walter:-6", "rate:24,town:6")
##   small                  it can wait for a quiet moment      until: boss time after which nobody needs the answer any more

const MOST := {"easy": 2, "normal": 3, "hard": 3}              ## questions open at once
const GAP := {"easy": 120.0, "normal": 75.0, "hard": 75.0}     ## s between two that nobody has asked for
const LONG := 720.0                      ## s at the door: then they settle it among themselves

var b: BossBrain
var line: Array = []                     ## who waits at the door, the oldest first
var last := -1e9                         ## when somebody came in last
var waited := 0                          ## how many have had to wait today

func _init(brain: BossBrain) -> void: b = brain
## How many things want an answer from him at this moment
func open() -> int:
	var n: int = b.decisions.size(); for i: Dictionary in b.incidents.list: n += i.get("asks", []).size()
	for id: String in b.talk.waiting: n += int(not str(b.talk.waiting[id].matter).begins_with("op"))      # those of an emergency are counted there
	return n
func may(small := false) -> bool:
	if open() >= int(MOST.get(b.level, 3)) or b.time - last < float(GAP.get(b.level, 75.0)): return false
	return not small or b.director.phase != "breather" and not b.lesson.calm() and not b.incidents.list.any(func(i: Dictionary) -> bool: return i.large)
## Somebody at a desk comes with something (boss/talk.gd). Only what is still true in a minute can wait: he comes again by himself then
const LATER := ["over", "tired", "wind", "gates"]
func desk(matter: String) -> bool:
	if matter in LATER and not may(): return false
	if matter != "object" and not matter.begins_with("op"): last = b.time      # an answer to an order, and what belongs to an emergency, are no interruption
	return true

func knock(d: Dictionary) -> void:
	d.merge({"id": b._dec, "facts": [], "urgent": false, "small": false, "until": 0.0, "t": b.time, "place": "boss", "ref": {}, "call": 0, "effects": [], "waits": 130.0}); b._dec += 1
	if d.get("via", "") == "phone" or d.urgent or line.is_empty() and may(d.small): _in(d)
	else: line.append(d); waited += 1
func _in(d: Dictionary) -> void:
	d.t = b.time; if d.get("via", "") != "phone": last = b.time
	b.decisions.push_front(d); b.asked.emit(d); b.touch("incidents")
func tick() -> void:
	for d: Dictionary in line.duplicate():
		if d.until > 0.0 and b.time > d.until or b.time - d.t > LONG: line.erase(d); _alone(d)
	for d: Dictionary in line:
		if not may(d.small): continue
		line.erase(d); var n := _still(d); if not n.is_empty(): n.id = d.id; _in(n)
		return
## Nobody has had time for it: they do what they would have done without him, and it is in the log
func _alone(d: Dictionary) -> void: b.settle_alone(d); b.happened("note", "%s. They settled it among themselves" % d.title, "", "info")
## Is it still so? A break is asked for with whoever is free now, not with whoever was free then
func _still(d: Dictionary) -> Dictionary: return tired(d.who) if d.kind == "break" else d
## He asks for a break. {} = there is no reason to, or nobody could take over
func tired(p: String) -> Dictionary:
	var x: Dictionary = b.staff.p.get(p, {}); if x.is_empty() or x.desk == "" or x.ill or x.tired < 60.0: return {}
	var r := b.staff.reserves(x.desk).filter(func(c: Dictionary) -> bool: return c.desk == ""); if r.is_empty(): return {}
	return {"id": b._dec, "kind": "break", "team": "controllers", "who": p, "via": "desk", "title": "%s asks for a break" % x.short, "text": _asks(p), "facts": r.map(func(c: Dictionary) -> Array: return [c.short, c.why]),
		"options": [{"id": "yes", "label": "%s takes over" % b.staff.p[r[0].id].short, "note": b.staff.p[r[0].id].role, "ok": true}, {"id": "no", "label": "Hold on a little longer", "note": "", "ok": true}], "by_itself": "They settle it among themselves",
		"effects": [["yes", "", "", "relieve:%s:%s" % [x.desk, r[0].id]], ["no", "", "", "mood:%s:-6" % p]], "urgent": false, "small": false, "until": 0.0, "t": b.time, "place": "boss", "ref": {}, "call": 0, "waits": 130.0}
## He remembers that you have said no, or later, and what you had promised
func _asks(p: String) -> String:
	var m := b.incidents.minds; var t := m.owed(p, "break") if m != null else ""; if t == "" and m != null: t = m.recall(p, {"act": "break"})
	return t if t != "" else b.lines.by(p, "break_ask")
## What an answer does, in words. false = it is none of these (boss/phones.gd knows the others)
func effect(e: String) -> bool:
	var q := e.split(":"); if q.size() < 3: return false
	match q[0]:
		"relieve": if b.staff.p.has(q[2]) and b.staff.seat.has(q[1]) and b.staff.p[q[2]].desk == "": b.staff.relieve(q[1], q[2], true)
		"mood": if b.staff.p.has(q[1]): b.staff.p[q[1]].mood = clampf(b.staff.p[q[1]].mood + float(q[2]), 0.0, 100.0)
		_: return false
	return true

# ------------------------------------------------------------------ the evening on paper
func save() -> Dictionary:
	var plain := func(l: Array) -> Array: return l.filter(func(d: Dictionary) -> bool: return not d.effects.any(func(e: Array) -> bool: return e[3] is Callable)).map(func(d: Dictionary) -> Dictionary: return d.duplicate(true))
	return {"open": plain.call(b.decisions), "line": plain.call(line), "last": last, "dec": b._dec, "waited": waited}
const SHAPE := {"id": 0, "kind": "", "team": "", "who": "", "via": "", "title": "", "text": "", "facts": [], "options": [], "by_itself": "", "effects": [], "urgent": false, "small": false, "until": 0.0, "t": 0.0, "place": "boss", "ref": {}, "call": 0, "waits": 130.0}
## away: s he was not there. Then everything has been settled long ago
func lay(v: Variant, away := 0.0) -> void:
	var s: Dictionary = Keep.fit({}, v); last = minf(b.time, Keep.fit(-1e9, s.get("last"))); waited = Keep.fit(0, s.get("waited")); b._dec = maxi(b._dec, Keep.fit(1, s.get("dec"))); line.clear()
	for k: String in ["open", "line"]:
		for q: Variant in Keep.fit([], s.get(k)):
			if not q is Dictionary: continue
			var d := {}; for n: String in SHAPE: d[n] = Keep.fit(SHAPE[n], q.get(n))
			d.options = d.options.filter(func(o: Variant) -> bool: return o is Dictionary and o.has_all(["id", "label"])); d.effects = d.effects.filter(func(e: Variant) -> bool: return e is Array and e.size() == 4 and e[3] is String)
			d.facts = d.facts.filter(func(f: Variant) -> bool: return f is Array and f.size() == 2); if d.options.is_empty() or d.title == "" or d.kind == "break" and not b.staff.p.has(d.who): continue
			b._dec = maxi(b._dec, d.id + 1); if away > 0.0: if d.kind != "break": b.settle_alone(d)
			if away > 0.0: continue
			if k == "open": b.decisions.append(d)
			else: line.append(d)
