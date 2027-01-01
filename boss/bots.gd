class_name BossBots
extends RefCounted
## Five bosses that prove the balance. All have the same eyes and hands: to read, to decide and to say one thing takes them about 25 seconds, a telephone call 35.
##   nothing    never says a word
##   random     presses anything on the desk: mostly orders that belong to some incident, sometimes a switch, a break, a gate
##   queue      first come, first served: stays with the two oldest until they are over, then takes the next
##   slow       sees what is urgent but needs a minute and a half for every decision, never looks ahead and lets the phone ring
##   urgent     what gets worse first, people in danger before everything
##   trust      the same, and has told his people beforehand what they may decide alone. So he has time for what comes next
## The last two listen: when somebody has something against an order and says what he would do, they do that (_do). Before 31 December 2026 they always insisted, so the older numbers of these two are not
## to be compared with the new ones. The rules of the game did not change with it.
## What somebody asks of them (boss/requests.gd): the last two say yes when there is nothing large to do and see to it, or give it to one of their own; queue and slow say yes to whoever is before them and think no more of it

const HAND_S := 26.0
const RIGHTS := ["tech_water", "tech_power", "ops_runway", "elec_power", "guard_go", "chief_go", "chief_air", "ramp_go", "gates_5", "snow_go", "swap", "center", "turn"]

var b: BossBrain
var kind := ""
var orders := 0
var skill := 0.93                     ## how often the best way is chosen
var hand := 1.0                       ## how slow the hands are. The manager of a company has other ones (career/firm_chief.gd)
var _t := 6.0
var _gave := false
var _seen := {}

func _init(brain: BossBrain, k: String) -> void: b = brain; kind = k; if k == "queue": skill = 0.8
## May this be done without asking somebody? A manager has a limit
func may(_i: Dictionary, _o: String) -> bool: return true
func may_spend(_k: float, _what: String) -> bool: return true
func tick(dt: float) -> void:
	if kind == "nothing": return
	if kind == "trust" and not _gave: _gave = true; for r in RIGHTS: b.trust.give(r)
	_t -= dt; if _t > 0.0: return
	_t = HAND_S * b.rng.randf_range(0.8, 1.25) * (3.2 if kind == "slow" else hand)
	if b.phones.requests != null and _asked(b.phones.requests): return      # who is on the line or stands there first gets his answer
	var rings: Array = b.phones.waiting().filter(func(c: Dictionary) -> bool: return c.line != "desk") if kind in ["urgent", "trust"] else []
	if not rings.is_empty() and rings[0].rings_s > 25.0: b.phones.pick_up(rings[0].id); _t += 8.0; return      # nobody lets it ring for a whole minute
	var l: Array = b.incidents.list.duplicate()
	if kind == "random":
		if l.is_empty() or b.rng.randf() < 0.5: _anything(); return
		for x: Dictionary in l: if not x.get("asks", []).is_empty() and b.rng.randf() < 0.6: _answers(x, 0.0); return
		var i: Dictionary = l[b.rng.randi() % l.size()]; var all: Array = b.incidents.orders(i.id).filter(func(x): return x.ok); if not all.is_empty(): b.incidents.order(i.id, all[b.rng.randi() % all.size()].id, true); orders += 1
		return
	if kind == "queue": l.sort_custom(func(x, y): return x.id < y.id); l = l.slice(0, 2)
	else: l.sort_custom(func(x, y): return _worth(x) > _worth(y))
	for i in l: if not i.get("asks", []).is_empty(): _answers(i, skill); return
	for i in l:
		if i._handed != "" and (b.time - i.t0 < 25.0 or i.tasks.any(func(t): return t.state in ["going", "working"]) and i.waits != "you" and not i.large): continue      # his people are on it
		if kind in ["urgent", "trust"] and b.incidents.hidden(i) and i._used.has("ask:it"): var y: String = b.incidents.found.unread(i.id); if y != "": b.incidents.found.glance(y); _t += 4.0; return      # he opens it on the Systems screen
		var o: String = b.incidents.best_order(i, skill); if _useful(i, o) and may(i, o): _do(i, o); return
	if not rings.is_empty(): b.phones.pick_up(rings[0].id); _t += 8.0; return
	if kind in ["urgent", "trust"] and b.phones.requests != null and _keeps(b.phones.requests): return
	if kind != "random" and not b.decisions.is_empty(): b.answer(b.decisions[0].id, b.decisions[0].options[0].id); orders += 1; return
	if kind in ["urgent", "trust"]: _quiet()
## Somebody wants something: an answer first
func _asked(q: BossRequests) -> bool:
	for r: Dictionary in q.list:
		if r.state != "open": continue
		var o: Array = q.card(r.id).options; var ids: Array = o.map(func(x: Dictionary) -> String: return x.id); var pick := "yes"
		if kind == "random": pick = ids[b.rng.randi() % ids.size()]
		elif kind in ["urgent", "trust"]:
			var to: Array = ids.filter(func(x: String) -> bool: return x.begins_with("to:") and not b.staff.busy(x.trim_prefix("to:"))); var much: bool = b.incidents.list.any(func(i: Dictionary) -> bool: return i.large) or q.open().filter(func(x: Dictionary) -> bool: return x.held == "boss" and x.state == "promised").size() > 1
			if not to.is_empty() and (much or kind == "trust"): pick = to[0]
			elif much: pick = "no"
		orders += 1
		if BossRequests.at_desk(r): b.talk.decide(r.who, pick)
		else: for d: Dictionary in b.decisions: if int(d.call) == int(r.id): b.answer(d.id, pick); break
		return true
	return false
## And then what has been promised has to be done
func _keeps(q: BossRequests) -> bool:
	for r: Dictionary in q.list:
		if r.state == "promised" and r.held == "boss" and q.look(r).state == "wait" and b.time - float(r.x.get("tried", -1e9)) > 90.0: r.x.tried = b.time; orders += 1; q._kind(r).act(r, "boss"); return true
	return false
## Somebody asks something about an emergency. skill 0 = anything
func _answers(i: Dictionary, skill: float) -> void:
	var q: Dictionary = i.asks[0]; var o: String = b.ops.best(i, q) if b.rng.randf() < skill else str(q.opts[b.rng.randi() % q.opts.size()][0]); orders += 1; b.ops.answer(i, q.id, o)
func _useful(i: Dictionary, o: String) -> bool:
	if o == "": return false
	if o.begins_with("send:") and b.staff.p.has(o.trim_prefix("send:")): var x: Dictionary = b.staff.p[o.trim_prefix("send:")]; return x.task.is_empty() or kind != "queue" and x.task.get("incident", 0) != 0 and _worth(i) > _worth(b.incidents.get_one(x.task.incident)) * 2.2 and b.incidents.task_left(x.task) > 60.0
	return i._needs.any(func(n): return not n.done and n.task == 0) or i._hold > 0.3 or o.begins_with("call:") or i.large
func _do(i: Dictionary, o: String) -> void:
	orders += 1; var a: Dictionary = b.incidents.order(i.id, o, kind != "queue")
	# somebody has something against it and says what he would do: who is careful listens
	if kind in ["urgent", "trust"] and a.get("sure", false): var his: String = str(i._x.get("ob", {}).get("instead", {}).get("order", "")); if his != "" and may(i, his): orders += 1; b.incidents.order(i.id, his, true)
## How much it hurts to wait with this one
func _worth(i: Dictionary) -> float:
	if i.is_empty(): return 0.0
	var h := 0.0; for f in i._k.hurt: h += i._k.hurt[f] * (1.6 if f == "safety" else 1.0)
	return (h + 1.5) * (2.2 if i.large else 1.0) * (1.0 + 0.6 * i.stage) / (30.0 + minf(600.0, b.incidents.until_worse(i)))
## Nothing burns: look ahead
func _quiet() -> void:
	for d in ["TWR", "APP", "GND", "DEL"]:
		var who: String = b.staff.seat[d]; if b.staff.p.has(who) and b.staff.p[who].tired > 66.0: var r := b.staff.reserves(d).filter(func(c): return c.desk == "" and c.tired < 40.0); if not r.is_empty(): b.staff.relieve(d, r[0].id, true); orders += 1; return
	if b.incidents.list.any(func(i): return i.waits == "you"): return
	for id: String in b.staff.p:                                  # his people: a break for the tired one, a kind word for the one who is fed up
		var x: Dictionary = b.staff.p[id]; if x.state in ["away", "aside", "break"] or x.desk != "": continue
		if x.tired > 60.0 and x.task.is_empty(): b.staff.rest(id, 8.0, true); orders += 1; return
		if x.mood < 66.0 and b.time - x.talked > 900.0: b.staff.talk(id); orders += 1; return
	for m in b.upkeep.list(true).slice(0, 4):
		if m.slot != 0 or m.part_state == "ordered": continue
		if m.part_state == "missing":
			if b.upkeep.spent < b.upkeep.budget * 0.7 and may_spend(BossUpkeep.PART[m.part][1], BossUpkeep.PART[m.part][0]): b.upkeep.order_part(m.part, true); orders += 1; return
		else: var who := b.incidents.best_free(m.crew, m.place); if who != "" and b.upkeep.now(m.id, who, true).ok: orders += 1; return
func _anything() -> void:
	orders += 1; var who: Array = b.staff.p.keys(); var w: String = who[b.rng.randi() % who.size()]
	match b.rng.randi() % 6:
		0: b.staff.rest(w, 6.0)
		1: b.staff.call_off(w)
		2: var s: Array = b.systems.list(); var id: String = s[b.rng.randi() % s.size()].id; var c: Array = b.systems.controls(id).filter(func(x): return x.ok and x.kind == "switch"); if not c.is_empty(): b.systems.control(id, c[0].id, b.rng.randf() < 0.7, true)
		3: b.runways.set_rate(b.rng.randi_range(16, 36))
		4: var g: Array = b.gates._visits; if not g.is_empty(): b.gates.move(g[b.rng.randi() % g.size()].key, Airport.stands.keys()[b.rng.randi() % Airport.stands.size()], true)
		5: b.desk.alarm(b.rng.randi_range(0, 2))
