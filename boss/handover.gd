class_name BossHandover
extends RefCounted
## The change-over at 18:00. Some of your people go home and others come who were not there. They know what somebody has told them, and nothing else: a stand that is closed for the police is just a
## closed stand to them, and a promise nobody mentioned is no promise.
##   things()                 what is going on now that one would have to know
##   begin()                  a quarter of an hour before: everybody who goes writes down what he thinks of
##   tell(key), leave(key)    you see to it that it is on the list, or not. There is time for some of it, not for all: MINUTES and what each one takes
##   change()                 they go, the others come
##   tick(dt)                 later: what nobody passed on comes back as a question, or as a mistake
## A thing: {key, kind, text, whose, min, told: "" boss or a person, ref}. Everything is plain data

const AT := 18.0
const BEFORE := 900.0
const MINUTES := 10.0                    ## there is time to talk before they are in their coats
## who goes -> who comes, how good, what he is like. Controllers have their own reliefs (boss/staff.gd)
const RELIEF := {"ramp": ["Ivo Brandl", "Ivo", 0.70], "ops1": ["Signe Dahl", "Signe", 0.72], "electric": ["Goran Petrov", "Goran", 0.66], "guard": ["Nadia Farah", "Nadia", 0.74], "olav": ["Henning Lie", "Henning", 0.70]}

var b: BossBrain
var q: BossRequests
var state := ""                          ## "" before, "talk" the list is open, "done"
var list: Array = []                     ## the things
var gone: Array = []                     ## who has gone home
var stay: Array = []                     ## who was in the middle of something at 18:00: he finishes it, and goes then
var lost: Array = []                     ## [{t, key, kind, text, whose, ref, asked}] what the new ones do not know, and when it comes up
var used := 0.0                          ## minutes of talk

func _init(brain: BossBrain, requests: BossRequests = null) -> void: b = brain; q = requests
func one(key: String) -> Dictionary:
	for t: Dictionary in list: if t.key == key: return t
	return {}
func _short(id: String) -> String: return b.staff.name_of(id)

# ------------------------------------------------------------------ what there is to know
func things() -> Array:
	var o := []
	if q != null: for r: Dictionary in q.open():
		if r.state in ["promised", "callback", "passed"]: o.append({"key": "word:%d" % r.id, "kind": "word", "text": "%s was promised: %s" % [BossBrain.up(BossRequests.short(r.party)), str(r.terms.get("text", "an answer"))], "whose": _whose(r), "min": 1.5, "ref": {"request": r.id}})
	for i: Dictionary in b.incidents.list: o.append({"key": "inc:%d" % i.id, "kind": "incident", "text": "Still open: %s" % BossBrain.low(i.title), "whose": i.owner if RELIEF.has(i.owner) else "", "min": 1.5, "ref": {"incident": i.id}})
	for s: Dictionary in b.upkeep.slots: if s.state == "planned": o.append({"key": "slot:%d" % s.id, "kind": "slot", "text": "%s at %s" % [s.name, b.clock(s.t0)], "whose": s.who if RELIEF.has(s.who) else "olav", "min": 1.0, "ref": {"slot": s.id}})
	if b.w.f != null: for d: String in b.w.f.stands:
		var why: String = b.w.f.stands[d].closed; if why != "" and why != BossGates.TOW: o.append({"key": "stand:" + d, "kind": "stand", "text": "Stand %s stays closed: %s" % [d, BossBrain.low(why)], "whose": "ramp", "min": 0.5, "ref": {"stand": d, "why": why}})
	for p: String in Sim.closed_runways: o.append({"key": "rwy:" + p, "kind": "runway", "text": "Runway %s is closed: %s" % [b.w.rw(p), BossBrain.low(str(Sim.closed_runways[p]))], "whose": "ops1", "min": 0.5, "ref": {"pair": p}})
	for d: Dictionary in b.upkeep.debts: o.append({"key": "sys:" + d.sys, "kind": "patched", "text": "Only patched: %s" % BossBrain.low(BossSystems.S[d.sys][0]), "whose": "electric" if BossUpkeep.M.get(d.sys, ["", 0, "tech"])[2] == "electric" else "olav", "min": 1.0, "ref": {"machine": d.sys}})
	return o
func _whose(r: Dictionary) -> String: return r.held if RELIEF.has(r.held) else str({"machine": "olav", "line": "electric", "runway": "ops1"}.get(str(r.terms.get("what", "")), "ramp"))
func due() -> bool: return state == "" and Sim.hour < AT and (AT - Sim.hour) * 3600.0 <= BEFORE
## Everybody writes down what he thinks of: the better and the fresher, the more
func begin() -> Array:
	state = "talk"; used = 0.0; list.clear(); lost.clear()
	for t: Dictionary in things():
		t.told = ""; var x: Dictionary = b.staff.p.get(t.whose, {}); if not x.is_empty(): var c := clampf(0.55 + 0.4 * float(x.skill) - float(x.tired) / 160.0, 0.15, 0.9); if b.rng.randf() < c: t.told = t.whose
		list.append(t)
	return list
func left() -> float: return MINUTES - used
func tell(key: String) -> Dictionary:
	var t := one(key); if state != "talk" or t.is_empty(): return b.no("It's too late for that.")
	if t.told != "": return b.yes("That's on the list already.")
	if t.min > left(): return b.no("They're putting their coats on. There's no time for that one.")
	used += t.min; t.told = "boss"; b.touch("staff"); return b.yes("Okay, I'll pass it on.", t.whose if b.staff.p.has(t.whose) else "liaison")
func leave(key: String) -> Dictionary:
	var t := one(key); if state != "talk" or t.is_empty() or t.told != "boss": return b.no("That isn't yours to strike out.")
	t.told = ""; used = maxf(0.0, used - t.min); return b.yes("Struck out.")

# ------------------------------------------------------------------ they go, the others come
func change() -> Array:
	if state != "talk": begin()
	for t: Dictionary in things(): if one(t.key).is_empty(): t.told = ""; list.append(t)      # what came up after the list was written
	stay.clear()
	for id: String in RELIEF:
		if not b.staff.p.has(id) or b.staff.p[id].state == "away": continue
		if b.staff.p[id].task.is_empty(): _goes(id)
		else: stay.append(id)
	state = "done"; var n := lost.size(); b.happened("note", "Change-over. %d have gone home%s" % [gone.size(), ", %d finish what they are at first" % stay.size() if not stay.is_empty() else ""], "ops", "info"); if n == 0: b.say("liaison", "Everybody's here, and they know what's going on.", "desk")
	else: b.say("liaison", "Everybody's here. Let's hope nobody forgot to mention something.", "desk")
	b.touch("staff"); return gone
func _goes(id: String) -> void:
	_swap(id); for t: Dictionary in list: if t.told == "" and t.whose == id and _still(t): _forget(t)
## The place stays, somebody else fills it: rested, and he has never spoken with you
func _swap(id: String) -> void:
	var x: Dictionary = b.staff.p[id]; var r: Array = RELIEF[id]; gone.append(id); x.name = r[0]; x.short = r[1]; x.skill = r[2]; x.tired = 6.0; x.mood = 70.0; x.bond = 50.0
## Whoever is still at it stays until it is done: he knows
func _still(t: Dictionary) -> bool:
	match t.kind:
		"incident": var i := b.incidents.get_one(t.ref.incident); return not i.is_empty() and i.state != "closed"
		"word": return q != null and not q.over(q.one(t.ref.request))
	return true
func _forget(t: Dictionary) -> void:
	var e: Dictionary = t.duplicate(true); e.asked = false; e.t = b.time + b.rng.randf_range(120.0, 420.0); lost.append(e)
	match t.kind:
		"word": var r := q.one(t.ref.request); if not r.is_empty() and r.held == t.whose: r.forgot = true; r.do_t = -1.0      # nobody is at it any more
		"slot": for s: Dictionary in b.upkeep.slots: if s.id == int(t.ref.slot) and s.state == "planned": s.t0 += 2400.0; s.t1 += 2400.0; b.touch("upkeep")      # nobody comes, and it is found on the plan later

# ------------------------------------------------------------------ what nobody has told them
func tick(_dt: float) -> void:
	if due(): begin(); b.say("liaison", "Some of them go home in a quarter of an hour. What do the others have to know?", "desk")
	if state == "talk" and Sim.hour >= AT and Sim.hour < AT + 1.0: change()
	for id: String in stay.duplicate(): if not b.staff.p.has(id) or b.staff.p[id].task.is_empty(): stay.erase(id); if b.staff.p.has(id): _goes(id)
	for e: Dictionary in lost: if not e.asked and b.time >= e.t: e.asked = true; _comes_up(e)
func _comes_up(e: Dictionary) -> void:
	var who: String = e.whose; if not b.staff.p.has(who): return
	match e.kind:
		"stand":      # an open stand and a full airport: he does the obvious thing
			var d: String = e.ref.stand; if b.w.f == null or b.w.f.stands[d].closed == "": return
			if b.rng.randf() < 0.5: b.gates.open(d); b.say(who, "Somebody left stand %s closed. I've opened it, we need every one." % d, "radio")
			else: b.say(who, "Why is stand %s closed? Nobody told me anything." % d, "radio")
		"runway": b.say(who, "I'm looking at runway %s, and it's closed. Does anybody know why?" % b.w.rw(e.ref.pair), "radio")
		"word": var r := q.one(int(e.ref.request)) if q != null else {}; if not r.is_empty() and not q.over(r): b.say(who, "%s asked me when it's coming. When what's coming?" % BossBrain.up(BossRequests.short(r.party)), "radio")
		"incident": b.say(who, "Is anybody at this? %s. I've only just read it." % BossBrain.up(BossBrain.low(e.text.trim_prefix("Still open: "))), "radio")
		"slot": b.say(who, "There was work on the plan that nobody mentioned. I've put it further back.", "radio")
		"patched": b.upkeep.wear(e.ref.machine, 6.0); b.say(who, "Who mended the %s with tape? You could have said something." % BossBrain.low(BossSystems.S[e.ref.machine][0]), "radio")
## What one of them knows about something, told at the change-over or found out since
func knows(key: String) -> bool:
	if state != "done": return true
	for e: Dictionary in lost: if e.key == key: return e.asked
	return true

func save() -> Dictionary: return {"v": 1, "state": state, "list": list.duplicate(true), "gone": gone.duplicate(), "stay": stay.duplicate(), "lost": lost.duplicate(true), "used": used}
func lay(d: Variant, hours := 0.0) -> void:
	if not d is Dictionary: return
	state = Keep.fit("", d.get("state")); used = Keep.fit(0.0, d.get("used")); gone = Keep.fit([], d.get("gone")).filter(func(id: Variant) -> bool: return RELIEF.has(id) and b.staff.p.has(id))
	list = Keep.fit([], d.get("list")).filter(func(t: Variant) -> bool: return t is Dictionary and t.has_all(["key", "kind", "text", "whose", "min", "told", "ref"])); lost = Keep.fit([], d.get("lost")).filter(func(t: Variant) -> bool: return t is Dictionary and t.has_all(["key", "kind", "whose", "ref", "asked", "t"]))
	stay = Keep.fit([], d.get("stay")).filter(func(id: Variant) -> bool: return RELIEF.has(id) and b.staff.p.has(id) and not gone.has(id))
	if hours >= 0.75: state = ""; list.clear(); lost.clear(); gone.clear(); stay.clear(); return      # another evening, and the first ones are back
	for id: String in gone: var x: Dictionary = b.staff.p[id]; x.name = RELIEF[id][0]; x.short = RELIEF[id][1]
