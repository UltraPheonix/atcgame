class_name BossVoice
extends RefCounted
## How the people of the airport talk on the telephone and on the radio. Everybody has his own way to say the same thing, and says it differently when he is tired or cross.
##   b.voice.of("olav", "go", "Four minutes")    a sentence. The words are in boss/minds/phrases.gd, which one it is decides boss/lines.gd
##   b.voice.doubt(incident, "send:olav")         "" or what somebody has against it. He says it once. Who insists gets it done, and is remembered for it when it was wrong
##
## go: on the way   next: after what he does now   done: how it ended, for the incident that has just been closed   alone: did it without an answer   have: "this is yours"   wait: told that it can wait   rest   kind: after a kind word
## tired: would rather not, he is worn out   trade: that is not his work   slow, bad: how it ended   free: called while he has nothing to do

var b: BossBrain
var _sour := {}                          ## who -> when he let somebody feel it last
var refused := 0                         ## how often somebody had something against an order
var insisted := 0

func _init(brain: BossBrain) -> void: b = brain
func of(id: String, what: String, more := "") -> String:
	if what in ["done", "slow", "bad"]: return b.lines.over(id, what)
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty(): return more
	var m := b.incidents.minds; if m != null and what == "rest" and m.keep(id, "break"): return m.out[-1].text      # you had said that he would get one
	if m != null and what == "go" and more != "":
		var t := m.recall(id, {"act": "ordered", "kind": str(b.incidents.get_one(int(x.task.get("incident", 0))).get("kind", ""))}); if t != "": t = _with(t + " ", BossBrain.up(more) + "."); b.lines._acts[t] = "go"; return t
	return _tone(id, what, b.lines.by(id, what, {"t": more, "at": b.w.spot(x.place), "place": x.place}))
## Tired people say less, cross people do not say please
func _tone(id: String, what: String, t: String) -> String:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or what in ["tired", "trade", "kind"]: return t
	if x.tired > 78.0 and what in ["go", "next", "have"] and b.time - float(_sour.get(id, -9e9)) > 300.0: _sour[id] = b.time; return _with(["Yeah. ", "Again? ", "All right. "][int(b.time) % 3], t)
	if x.mood < 45.0 and what in ["go", "next"] and b.time - float(_sour.get(id, -9e9)) > 900.0: _sour[id] = b.time; return _with(b.lines.pick(["You could've called sooner.", "I was wondering when you'd call.", "Now, of all times.", "That could've come earlier."]) + " ", t)
	return t
func _with(front: String, t: String) -> String: b.lines._mine[front + t] = b.time; return front + t

## Has somebody a reason against this order? Said once for each incident; the same order again means it.
func doubt(i: Dictionary, oid: String, who: String, way := {}) -> String:
	b.lines.ordered(i, oid); var x: Dictionary = b.staff.p.get(who, {}); if x.is_empty() or i._x.get("said", {}).has(who + oid): return ""
	var m := b.incidents.minds; if m != null and i._x.has("ob") and i._x.ob.instead.order == oid: m.answered(i._x.ob, "his"); i._x.erase("ob"); x.bond = minf(100.0, x.bond + 1.5); return ""      # you do it his way
	var t := ""; var others := b.incidents.who_can(i.id).filter(func(c: Dictionary) -> bool: return c.id != who and c.get("ok", true) and c.get("fit", 0.5) > 0.45 and not b.staff.busy(c.id)) if way.is_empty() else []
	if way.is_empty():
		var nd: Dictionary = {}; for n in i._needs: if not n.done and b.staff.able(n.role).has(who): nd = n; break
		var fit: float = b.staff.able(nd.role).get(who, 1.0) if not nd.is_empty() else 1.0
		if fit < 0.62 and not others.is_empty() and (m == null or not m._asked.has("trade|%s|%s" % [who, BossWho.family(i.kind)])):
			t = of(who, "trade") + " %s is free." % b.staff.The(others[0].id); if m != null: m._asked["trade|%s|%s" % [who, BossWho.family(i.kind)]] = b.time      # you know it from now on
		elif m == null and x.tired > 80.0 and not i.large: t = of(who, "tired")
	elif m == null and way.get("debt", "") != "" and i.stage <= 1 and x.role in ["technician", "electrician"] and x.skill > 0.66 and b.upkeep.condition(str(way.debt)) < 45.0: t = b.lines.by(who, "patch")
	if t == "" and m != null: var ob := m.objection(i, oid, who, 0.0, m.rng.randf()); if not ob.is_empty(): i._x.ob = ob; t = ob.text      # 0.0: only what is really so
	if t == "": return ""
	if not i._x.has("said"): i._x.said = {}
	i._x.said[who + oid] = b.time; refused += 1; return t
## The boss has insisted: it is done, and it is remembered
func insist(i: Dictionary, oid: String, who: String) -> void:
	if not i._x.get("said", {}).has(who + oid) or i._x.get("meant", {}).has(who + oid): return
	if not i._x.has("meant"): i._x.meant = {}
	i._x.meant[who + oid] = true; insisted += 1; if i._x.has("ob") and i._x.ob.order == oid and b.incidents.minds != null: b.incidents.minds.answered(i._x.ob, "do"); i._x.erase("ob")
	if b.staff.p.has(who): b.staff.p[who].bond = maxf(0.0, b.staff.p[who].bond - 4.0); b.staff.p[who].mood = maxf(0.0, b.staff.p[who].mood - 5.0)
