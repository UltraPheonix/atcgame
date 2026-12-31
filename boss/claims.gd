class_name BossClaims
extends RefCounted
## Two want the same person at the same time, and both have a reason. Pavel cannot stand at the switch for the electricity company and lie under a runway lamp. Somebody has to say who gets him.
## Nothing is made up: a claim is a clash between two things that are planned, promised or broken now. Each side says for itself what it needs him for, and what happens if it has to wait.
##   find()                 the clashes there are now, as claims that nobody has heard yet
##   hear(id, side)         one side says why (0 or 1). The other one may have something to say about that
##   card(id)               both sides, and what one can do: the one, the other, or a third way when there is one
##   decide(id, option)     "first:0" "first:1" "other" somebody else does one of them, "home" one comes in from home, "they" they settle it among themselves
## A claim: {id, t, who, state: open settled past, sides: [{kind, key, by, what, why, else, from, to, ref}, ...], heard: [], choice, by}. Plain data

const SOON := 2400.0                     ## s ahead: what lies further away can still move by itself
const DRIVE := 1260.0                    ## s until one from home is here for certain (boss/staff.gd extra)
const EACH := {"task": 0, "promise": 1, "slot": 2, "rest": 3}

var b: BossBrain
var q: BossRequests                      ## may be null: then nobody has promised anything
var list: Array = []
var _id := 1

func _init(brain: BossBrain, requests: BossRequests = null) -> void: b = brain; q = requests
func one(id: int) -> Dictionary:
	for c: Dictionary in list: if c.id == id: return c
	return {}
func open() -> Array: return list.filter(func(c: Dictionary) -> bool: return c.state == "open")

# ------------------------------------------------------------------ who wants whom
## Everything somebody is wanted for: [{kind, key, by, what, why, else, from, to, ref}]
func wants(who: String) -> Array:
	var o := []; var x: Dictionary = b.staff.p.get(who, {}); if x.is_empty(): return o
	if not x.task.is_empty() and int(x.task.get("incident", 0)) != 0:
		var i := b.incidents.get_one(x.task.incident); if not i.is_empty(): var teller: String = str(i.told.get("who", "liaison")) if i.told is Dictionary else "liaison"; o.append({"kind": "task", "key": "inc:%d" % i.id, "by": teller if teller != who else "liaison", "what": BossBrain.low(i.title), "why": "It isn't over. If %s goes now, we start again from the beginning." % b.staff.the(who), "else": str(i.next) if str(i.next) != "" else "It gets worse.", "from": b.time, "to": b.time + maxf(60.0, b.incidents.task_left(x.task)), "ref": {"incident": i.id}})
	for s: Dictionary in b.upkeep.slots:
		if s.state != "planned" or s.t0 > b.time + SOON or not (s.who == who or s.who == "" and _only(BossUpkeep.M[s.machine][2]) == who): continue
		if q != null and q.open().any(func(r: Dictionary) -> bool: return r.state == "promised" and r.terms.get("machine", "") == s.machine): continue      # that is the promise itself
		var c: float = b.upkeep.condition(s.machine); o.append({"kind": "slot", "key": "sys:" + s.machine, "by": "olav" if who != "olav" else "bea", "what": "the service of the %s" % BossBrain.low(s.name), "why": "It's on the plan for %s. %s" % [b.clock(s.t0), "And it really needs it." if c < 40.0 else "I've got the parts laid out."], "else": "It runs on until it stops." if c < 40.0 else "Then it's tomorrow. It'll hold, I think.", "from": s.t0, "to": maxf(s.t1, s.t0 + 300.0), "ref": {"slot": s.id, "machine": s.machine}})
	if q != null: for r: Dictionary in q.open():
		if r.state != "promised" or r.ref.get("person", "") != who or q.look(r).busy: continue
		var t: float = r.terms.get("t0", r.due); if t > b.time + SOON: continue
		o.append({"kind": "promise", "key": q.about_key(r), "by": r.who, "what": q._kind(r).words(r, r.terms), "why": "You gave me your word for %s." % b.clock(t), "else": "Then I know what your word is worth.", "from": t - 240.0, "to": t - 120.0 + maxf(600.0, float(BossUpkeep.M[r.terms.machine][1]) * 60.0 if BossUpkeep.M.has(r.terms.get("machine", "")) else 0.0), "ref": {"request": r.id}})
	if x.tired > 78.0 and x.task.is_empty() and x.state != "break": o.append({"kind": "rest", "key": "who:" + who, "by": who, "what": "a break", "why": "I've been on my feet since noon. I'm starting to do things twice.", "else": "Then don't blame me for the second mistake.", "from": b.time, "to": b.time + 600.0, "ref": {}})
	return o
func _only(role: String) -> String: var l: Array = b.staff.able(role).keys().filter(func(id: String) -> bool: return b.staff.p.has(id) and b.staff.p[id].state != "away"); return l[0] if l.size() == 1 else ""
func find() -> Array:
	var o := []
	for who: String in b.staff.p:
		var l := wants(who); l.sort_custom(func(p: Dictionary, s: Dictionary) -> bool: return p.from < s.from if p.from != s.from else EACH[p.kind] < EACH[s.kind])
		for i in l.size(): for j in range(i + 1, l.size()):
			if l[i].from >= l[j].to or l[j].from >= l[i].to or list.any(func(c: Dictionary) -> bool: return c.who == who and c.sides.all(func(s: Dictionary) -> bool: return s.key in [l[i].key, l[j].key]) and (c.state == "open" or b.time - c.t < 1800.0)): continue
			var c := {"id": _id, "t": b.time, "who": who, "state": "open", "sides": [l[i], l[j]], "heard": [], "choice": "", "by": minf(l[i].to, l[j].to)}; _id += 1; list.append(c); o.append(c)
	return o

# ------------------------------------------------------------------ both say why
func _who(id: String) -> String: return b.staff.name_of(id) if b.staff.p.has(id) else (BossRequests.caller(id).get_slice(",", 0) if BossRequests.caller(id) != "" else {"firm": "Sven"}.get(id, id.capitalize()))
func opening(c: Dictionary) -> String: return "Two people want %s at the same time: %s, and %s." % [b.staff.the(c.who), c.sides[0].what, c.sides[1].what]
func hear(id: int, side: int) -> Dictionary:
	var c := one(id); if c.is_empty() or c.state != "open" or side < 0 or side > 1: return b.no("That's settled.")
	var s: Dictionary = c.sides[side]; var t: String = s.why; if side in c.heard: t = "If I have to wait? %s" % s["else"]
	elif c.heard.has(1 - side): t += " And I was first." if s.from < c.sides[1 - side].from else " I know what the other one says. It's still true."
	if not side in c.heard: c.heard.append(side)
	b.say(s.by, t, "phone" if not b.staff.p.has(s.by) else "radio"); return {"ok": true, "text": t, "who": s.by}
## A third way: another one who can do the same work and has his hands free
func _other(c: Dictionary) -> Dictionary:
	for n: int in [1, 0]:
		var s: Dictionary = c.sides[n]; if s.kind in ["rest", "promise"]: continue
		var role := _role(c, s); if role == "": continue
		var able: Dictionary = b.staff.able(role); for id: String in able: if id != c.who and b.staff.p.has(id) and not b.staff.busy(id) and not b.staff.p[id].state in ["away", "break"]: return {"side": n, "who": id, "skill": able[id]}
	return {}
## Which side is work on the plan, -1 = none: only that can wait for somebody who still has to drive in
func _slot(c: Dictionary) -> int: return 0 if c.sides[0].kind == "slot" else (1 if c.sides[1].kind == "slot" else -1)
func _role(c: Dictionary, s: Dictionary) -> String:
	if s.kind == "slot": return BossUpkeep.M[s.ref.machine][2]
	var i := b.incidents.get_one(int(s.ref.get("incident", 0))); var t: Dictionary = b.staff.p[c.who].task; if i.is_empty() or int(t.get("need", -1)) < 0 or int(t.get("incident", 0)) != i.id: return ""
	var r: String = i._needs[t.need].role; return "" if r in ["desk", "helper"] else r
func card(id: int) -> Dictionary:
	var c := one(id); if c.is_empty() or c.state != "open": return {}
	var o := []; for n in 2: o.append({"id": "first:%d" % n, "label": "%s first." % BossBrain.up(c.sides[n].what), "note": "%s has to wait" % BossBrain.up(c.sides[1 - n].what), "ok": true})
	var x := _other(c); if not x.is_empty(): o.append({"id": "other", "label": "%s does %s." % [_who(x.who), c.sides[x.side].what], "note": "Slower at it" if x.skill < 0.9 or b.staff.p[x.who].skill < b.staff.p[c.who].skill else "Then nobody is left over", "ok": true})
	var role: String = b.staff.p[c.who].role; if _slot(c) >= 0 and not b.staff.p.has("extra_" + role) and role in ["technician", "airfield", "security", "ramp", "electrician"]: o.append({"id": "home", "label": "Call one in from home for %s." % c.sides[_slot(c)].what, "note": "Here in a quarter of an hour or a little more, costs 4 thousand. Until then it waits", "ok": true})
	o.append({"id": "they", "label": "Settle it among yourselves.", "note": "", "ok": true})
	return {"id": id, "who": c.who, "text": opening(c), "sides": c.sides.map(func(s: Dictionary) -> Dictionary: return {"by": s.by, "name": _who(s.by), "what": s.what, "why": s.why if c.sides.find(s) in c.heard else ""}), "options": o, "heard": c.heard.duplicate()}

# ------------------------------------------------------------------ and somebody has to wait
func decide(id: int, option: String) -> Dictionary:
	var c := one(id); if c.is_empty() or c.state != "open": return b.no("That's settled.")
	var what := option.get_slice(":", 0); var win := clampi(int(option.get_slice(":", 1)), 0, 1) if ":" in option else 0
	match what:
		"other":
			var x := _other(c); if x.is_empty(): return b.no("Nobody else is free.")
			_hand(c, x.side, x.who); _end(c, option); return b.yes("All right, I'll take it.", x.who)
		"home":
			var n := _slot(c); if n < 0: return b.no("There's nothing he could take over.")
			var role: String = b.staff.p[c.who].role; var r: Dictionary = b.staff.extra(role); if not r.ok: return r
			for x: Dictionary in b.upkeep.slots: if x.id == int(c.sides[n].ref.slot) and x.state == "planned": x.who = "extra_" + role; b.upkeep.move(x.id, maxf(x.t0, b.time + DRIVE), true)
			if c.sides[1 - n].kind == "rest": b.staff.rest(c.who, 10.0, true)
		"they":      # whoever stands closer to him gets him, not whoever needs him more
			var l: Array = c.sides.map(func(s: Dictionary) -> float: return float(b.staff.p[s.by].bond) if b.staff.p.has(s.by) else 30.0); win = 0 if l[0] >= l[1] else 1; if c.heard.size() < 2 and b.staff.p.has(c.sides[1 - win].by): var y: Dictionary = b.staff.p[c.sides[1 - win].by]; y.mood = maxf(0.0, y.mood - 4.0)
			_wait(c, 1 - win)
		"first": _wait(c, 1 - win)
		_: return b.no("What?")
	_end(c, option)
	if what == "home": return b.yes("Then we manage until then.")
	var s: Dictionary = c.sides[1 - win]; var t: String = "Okay. You've heard me, that's something." if 1 - win in c.heard else "You haven't even asked me why. Fine."; if b.staff.p.has(s.by): var y: Dictionary = b.staff.p[s.by]; y.bond = maxf(0.0, y.bond - (1.0 if 1 - win in c.heard else 4.0))
	b.say(s.by, t, "phone" if not b.staff.p.has(s.by) else "radio"); return {"ok": true, "text": t, "win": win}
func _end(c: Dictionary, option: String) -> void: c.state = "settled"; c.choice = option; c.t1 = b.time
## This side waits until the other one is done with him. With the orders everybody has
func _wait(c: Dictionary, side: int) -> void:
	var s: Dictionary = c.sides[side]; var o: Dictionary = c.sides[1 - side]; var free: float = maxf(o.to, b.time) + 120.0
	match s.kind:
		"slot": b.upkeep.move(int(s.ref.slot), free, true)
		"task": if int(b.staff.p[c.who].task.get("incident", 0)) == int(s.ref.incident): b.staff.call_off(c.who, true)
		"rest": pass                                     # he goes on, and gets more tired
		"promise":                                       # the word stands, and nobody is there: that is what it costs
			var l := q.one(int(s.ref.request)) if q != null else {}
			for x: Dictionary in b.upkeep.slots: if not l.is_empty() and x.state == "planned" and x.machine == l.terms.get("machine", "") and x.who == c.who: b.upkeep.cancel(x.id)
	if o.kind == "rest": b.staff.rest(c.who, 10.0, true)
	elif o.kind == "promise" and q != null: var r := q.one(int(o.ref.request)); if not r.is_empty() and r.state == "promised": q._kind(r).act(r, c.who)
func _hand(c: Dictionary, side: int, to: String) -> void:
	var s: Dictionary = c.sides[side]
	if s.kind == "slot": for x: Dictionary in b.upkeep.slots: if x.id == int(s.ref.slot) and x.state == "planned": x.who = to; b.touch("upkeep")
	if s.kind == "task": b.staff.call_off(c.who, true); b.incidents.order(int(s.ref.incident), "send:" + to, true)
## What nobody decided decides itself: whoever was there first keeps him
func tick(_dt: float) -> void:
	for c: Dictionary in open(): if b.time > c.by or not b.staff.p.has(c.who): c.state = "past"; c.choice = ""

func save() -> Dictionary: return {"v": 1, "id": _id, "list": list.duplicate(true)}
func lay(d: Variant, hours := 0.0) -> void:
	if not d is Dictionary: return
	list.clear(); _id = maxi(1, int(Keep.fit(1, d.get("id"))))
	for c: Variant in Keep.fit([], d.get("list")):
		if not c is Dictionary or not c.has_all(["id", "who", "state", "sides", "heard", "by", "t"]) or not c.sides is Array or c.sides.size() != 2: continue
		c = c.duplicate(true); c.id = int(c.id); c.heard = c.heard.map(func(n: Variant) -> int: return int(n)); _id = maxi(_id, c.id + 1); list.append(c)
		if c.state == "open" and (hours >= 0.75 or not b.staff.p.has(c.who)): c.state = "past"
