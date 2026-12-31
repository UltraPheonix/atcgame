class_name BossTalk
extends RefCounted
## Talking to your people. You pick somebody on the Talk screen, ask, tell or thank; they answer in their own way, from what is really going on at their desk. They do not do everything
## at once and without a word: with a good reason they object, and then you decide. And they come to you: when it gets too much, when they still hold planes for you, when they have made a mistake.
##   talk.can("ingrid")              what one can say to her now: [{id, label, group "ask" "tell" "care", on}]
##   talk.speak("ingrid", "space")   says it; the answer comes a moment later
##   talk.waiting                    who waits for an answer of yours: {id: {text, options: [{id, label}], t}}
##   talk.lines("ingrid")            what has been said, newest last: [{t, me, text}]

const PATIENCE := 200.0                  ## s: then they settle it themselves, and remember it
const DESKS := ["TWR", "GND", "DEL", "APP"]
## what holds while it is in force: [what the controllers do, how it reads on the glass]
const ORDERS := {"space": ["APP", "more room between planes"], "close": ["APP", "closer together"], "no_landing": ["APP", "nobody lands"], "no_takeoff": ["TWR", "departures are held"], "no_push": ["GND", "nobody pushes back"], "no_clearance": ["DEL", "no clearances"]}
var b: BossBrain
var waiting := {}                        ## id -> {text, options: [{id, label, do: Callable}], t}
var force := {}                          ## order -> the time it began
var close_t := 0.0                       ## b.time when "closer together" ends by itself, 0 = when he says so
var _log := {}                           ## id -> [{t, me, text}]
var _due: Array = []                     ## answers on their way: [t, id, Callable]
var _told := {}                          ## id + matter -> when they last came with it
var spoken := 0                          ## how often the boss has said something
var _hot := {}                           ## desk -> s that it has been too much there
var _check := 4.0
var _thanked := {}

func _init(brain: BossBrain) -> void: b = brain; b.line.connect(_heard)
func release() -> void:
	if b.line.is_connected(_heard): b.line.disconnect(_heard)
	force.clear(); _obey(); _due.clear(); waiting.clear()
func _heard(who: String, text: String, how: String) -> void: if how != "phone" and b.staff.p.has(who): _note(who, false, text)
func _note(id: String, me: bool, text: String) -> void:
	var l: Array = _log.get_or_add(id, []); l.append({"t": b.time, "me": me, "text": text}); if l.size() > 40: l.pop_front()
func lines(id: String) -> Array: return _log.get(id, [])

# ------------------------------------------------------------------ what one can say
func can(id: String) -> Array:
	var x: Dictionary = b.staff.p.get(id, {}); var o := []; if x.is_empty() or x.state == "away": return o
	var d: String = x.desk
	if d != "":
		o.append({"id": "how", "label": "How's it going?", "group": "ask"}); o.append({"id": "need", "label": "What do you need?", "group": "ask"}); if d == "TWR": o.append({"id": "see", "label": "What do you see?", "group": "ask"})
		match d:
			"APP":
				o.append({"id": "space", "label": "More room between them", "group": "tell", "on": force.has("space")}); o.append({"id": "close", "label": "Bring them in closer together", "group": "tell", "on": force.has("close")}); o.append({"id": "no_landing", "label": "Nobody lands for ten minutes", "group": "tell", "on": force.has("no_landing")})
				if force.has("space") or force.has("close") or force.has("no_landing"): o.append({"id": "normal", "label": "Back to normal", "group": "tell"})
			"TWR": o.append({"id": "no_takeoff", "label": "Hold all departures", "group": "tell", "on": true} if force.has("no_takeoff") else {"id": "no_takeoff", "label": "Hold all departures", "group": "tell"}); if force.has("no_takeoff"): o.append({"id": "go_takeoff", "label": "Let them go again", "group": "tell"})
			"GND": o.append({"id": "no_push", "label": "Nobody pushes back for now", "group": "tell", "on": force.has("no_push")}); if force.has("no_push"): o.append({"id": "go_push", "label": "You can push them again", "group": "tell"})
			"DEL": o.append({"id": "no_clearance", "label": "No more clearances for now", "group": "tell", "on": force.has("no_clearance")}); if force.has("no_clearance"): o.append({"id": "go_clearance", "label": "Carry on with the clearances", "group": "tell"})
		if d == "TWR": o.append({"id": "turn", "label": "Turn the runways round", "group": "tell"})
		if b.staff.helper.get(d, "") == "" and not _spare(d).is_empty(): o.append({"id": "helper", "label": "%s sits down with you" % _spare(d).short, "group": "care"})
		if not _spare(d).is_empty(): o.append({"id": "relief", "label": "Break, %s takes over" % _spare(d).short, "group": "care"})
	else:
		if x.state == "way" or not x.task.is_empty(): o.append({"id": "where", "label": "Where are you?", "group": "ask"})
		if not x.task.is_empty(): o.append({"id": "long", "label": "How long will it take?", "group": "ask"}); o.append({"id": "sees", "label": "What does it look like?", "group": "ask"}); o.append({"id": "faster", "label": "Can you do it faster?", "group": "tell"}); o.append({"id": "drop", "label": "Leave it and come back", "group": "tell"})
		else: o.append({"id": "how", "label": "How are you?", "group": "ask"})
		if id == "ramp": o.append({"id": "ramp", "label": "How does the ramp look?", "group": "ask"})
	o.append({"id": "thanks", "label": "Good work today", "group": "care"}); return o
func _spare(d: String) -> Dictionary:
	for c: Dictionary in b.staff.reserves(d): if c.desk == "" and c.state in ["free", "break"] and not b.staff.busy(c.id): return c
	return {}

## The boss says something
func speak(id: String, what: String) -> void:
	spoken += 1
	for o: Dictionary in can(id): if o.id == what: _note(id, true, o.label if o.label.ends_with("?") else o.label + ".")
	_answer(id, _reply.bind(id, what), b.rng.randf_range(1.2, 3.0) * (1.5 if _over(id) else 1.0)); b.touch("staff")
## The boss answers somebody who waits for it
func decide(id: String, option: String) -> void:
	var w: Dictionary = waiting.get(id, {}); if w.is_empty(): return
	for o: Dictionary in w.options: if o.id == option: waiting.erase(id); _note(id, true, o.label if o.label[-1] in "?!." else o.label + "."); _answer(id, o.do, b.rng.randf_range(0.8, 1.8)); b.touch("staff"); return
func _answer(id: String, f: Callable, s: float) -> void: _due.append([b.time + s, id, f])
func _says(id: String, t: String) -> void:
	if t == "": return
	b.lines.talking = true; b.say(id, t, "radio"); b.lines.talking = false
## Is this question worth a voice? What somebody wonders over a small job, and a slip that nobody was hurt by, only stands on the screen. Nobody has to answer, then he does it his way
func _worth(matter: String) -> bool:
	if matter == "slip": return false
	var i := b.incidents.get_one(matter.trim_prefix("op").get_slice(":", 0).to_int()) if matter.begins_with("op") else {}; return i.is_empty() or not b.lines.small(i)
## Somebody comes to the boss and wants to know something. options: [[id, label, Callable], ...]
func ask(id: String, matter: String, text: String, options: Array) -> void:
	if waiting.has(id) or not b.door.desk(matter): return
	_told[id + matter] = b.time; if not b.lines._mine.has(text): for g: Array in BossPhrases.SAME: if text in g: var t := _pick(g); b.lines._swap(text, t); text = t
	waiting[id] = {"text": text, "options": options.map(func(o: Array) -> Dictionary: return {"id": o[0], "label": o[1], "do": o[2]}), "t": b.time, "matter": matter}; b.touch("staff")
	if _worth(matter): _says(id, text)
	else: _note(id, false, text)
func _since(id: String, matter: String) -> float: return b.time - float(_told.get(id + matter, -9e9))

# ------------------------------------------------------------------ what they answer
## The words are in boss/minds/phrases.gd, and boss/lines.gd sees to it that nobody says the same thing all evening
func _pick(l: Array, o := {}) -> String: return b.lines.pick(l, o)
func _by(id: String, act: String, o := {}) -> String: return b.lines.by(id, act, o)
func _over(id: String) -> bool: var d: String = b.staff.p[id].desk; return d != "" and b.staff.load_of(d) > 0.8
## Does he tell you how it really is? People who like you do.
func _open(id: String) -> bool: var x: Dictionary = b.staff.p[id]; return x.bond * 0.7 + x.mood * 0.3 > 38.0
static func _n(n: int, what := "") -> String: return ("%s %s" % [["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][n] if n < 10 else str(n), what + ("s" if n != 1 and what != "" else "")]).strip_edges()
func _how(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var d: String = x.desk
	if d == "": return _by(id, "worn" if x.tired > 60.0 else "free")
	var l: float = b.staff.load_of(d); if x.ill: return _by(id, "ill")
	if l > 0.5 and not _open(id): return _by(id, "short")
	var q: Dictionary = b.w.desk_queue(d); var s := _by(id, "calm" if l < 0.36 else ("busy" if l < 0.8 else "over"))
	if l >= 0.36 and q.planes > 1: s += " " + BossBrain.up(_n(q.planes, "plane")) + (", %s for an answer." % (_n(q.waiting) + (" waits" if q.waiting == 1 else " wait")) if q.waiting > 0 else ".")
	for k: String in force: if ORDERS[k][0] == d and b.time - force[k] > 60.0: s += " " + {"no_takeoff": _pick(["And I'm still holding everybody at the runway.", "The departures are still waiting for your word."]), "no_push": _pick(["And nobody's leaving the gates, like you said.", "The gates are full of people who'd like to go."]), "no_clearance": _pick(["And the clearances are on hold, like you said.", "I've still got a pile I'm not allowed to read out."]), "space": _pick(["The extra room helps.", "Seven miles is a different life."]), "close": _pick(["They're close together. I don't want to do this for long.", "It's tight up there. How long do you need it like this?"]), "no_landing": _pick(["They're all circling, burning fuel.", "Nobody's landing, and they keep asking why."])}[k]; break
	if x.tired > 64.0: s += _by(id, "tired_too")
	return s
func _need(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var d: String = x.desk; if d == "": return _by(id, "need_rest" if x.tired > 66.0 else "need_idle")
	if x.tired > 66.0: return _by(id, "need_rest")
	if b.staff.load_of(d) > 0.8: return _by(id, "need_less" if b.staff.helper.get(d, "") == "" else "need_less2")
	if not Sim.closed_runways.is_empty() and d in ["TWR", "APP", "GND"]: return _by(id, "need_rwy")
	if d == "APP" and b.w.f != null and not b.w.f.ils_ok(b.w.landing()): return _by(id, "need_ils")
	if d == "GND":
		for a: Aircraft in Sim.aircraft: if a.tags.has("boss_wait") and a.stand != "" and b.w.at_stand(a.stand) != null: return "A free gate. %s has landed and somebody is still standing on %s." % [a.callsign, a.stand]
	return _by(id, "need_none")
func _see() -> String:
	var o := []; var hold := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.phase == Aircraft.Phase.HOLD_SHORT).size(); var x := b.w.wx()
	if x.vis_sm < 1.5: return b.lines.by("", "see_fog")
	for i: Dictionary in b.incidents.open():
		if o.size() >= 2 or BossWorld.level(i.place) != 99 or i.place == "out": continue
		o.append(_pick(["there's something going on %s", "something isn't right %s", "people are standing around %s"]) % b.w.spot(i.place) if i.owner == "" else _pick(["somebody's working %s", "I can see one of ours %s"]) % b.w.spot(i.place))
	if hold > 1: o.append("%s are lined up at the runway" % _n(hold))
	if x.precip == "snow": o.append("the snow is starting to stick")
	elif x.precip != "none" and x.precip_rate > 0.6: o.append("the rain is coming down hard")
	if o.is_empty(): return b.lines.by("", "see_none")
	return BossBrain.up(", and ".join(PackedStringArray(o.slice(0, 2)))) + "."
func _reply(id: String, what: String) -> void:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty(): return
	var d: String = x.desk
	match what:
		"how": _says(id, _how(id)); x.bond = minf(100.0, x.bond + (0.6 if b.time - float(_told.get(id + "asked", -9e9)) > 300.0 else 0.0)); _told[id + "asked"] = b.time
		"need": _says(id, _need(id))
		"see": _says(id, _see())
		"thanks": _thank(id)
		"helper": var c := _spare(d); if not c.is_empty(): b.staff.help(d, c.id); _says(id, _by(id, "helped")); x.bond = minf(100.0, x.bond + 2.0)
		"relief":
			var c := _spare(d); if c.is_empty(): _says(id, _by(id, "nobody")); return
			if x.tired < 25.0 and b.staff.load_of(d) < 0.85: _object(id, _by(id, "too_soon"), func() -> void: b.staff.relieve(d, c.id, true))
			else: b.staff.relieve(d, c.id, true); x.bond = minf(100.0, x.bond + 1.5)
		"space", "close", "no_landing", "normal", "no_takeoff", "go_takeoff", "no_push", "go_push", "no_clearance", "go_clearance", "turn": _told_to(id, what)
		"where": _says(id, _where(id))
		"long": _says(id, _long(id))
		"sees": _says(id, _sees(id))
		"ramp": _says(id, _ramp())
		"faster":
			var t: Dictionary = x.task; if t.is_empty(): _says(id, _by(id, "done_already")); return
			if t.get("pushed", false): _says(id, _by(id, "pushed")); x.mood = maxf(0.0, x.mood - 3.0); return
			var was: String = b.incidents.minds.recall(id, {"act": "hurry"}) if b.incidents.minds != null else ""; if was != "": _object(id, was, _push.bind(id)); return
			if x.tired > 60.0 or x.bond < 35.0: _object(id, _by(id, "push_no"), _push.bind(id)); return
			_push(id)
		"drop":
			if x.task.is_empty(): _says(id, _by(id, "nothing_on")); return
			_object(id, _by(id, "drop"), func() -> void: b.staff.call_off(id), [], ["Yes, come back", "No, finish it"])
func _push(id: String) -> void:
	var x: Dictionary = b.staff.p[id]; if x.task.is_empty(): return
	x.task.pushed = true; x.task.left *= 0.72; x.tired = minf(100.0, x.tired + 7.0); x.mood = maxf(0.0, x.mood - 2.0); _says(id, _by(id, "hurry" if b.lines._used.get("hurry" + id, -9e9) < b.time - 1500.0 else "push")); b.lines._used["hurry" + id] = b.time
func _thank(id: String) -> void:
	var x: Dictionary = b.staff.p[id]; var gone: float = b.time - float(_thanked.get(id, -9e9)); _thanked[id] = b.time
	if gone < 900.0: _says(id, _by(id, "thanked")); return
	var m := b.incidents.minds; var was := m.recall(id, {"act": "thanks"}) if m != null else ""; if m != null: m.remember(id, {"what": "praised"})
	if x.mood < 25.0: _says(id, _by(id, "thanks_low"))
	else: _says(id, was if was != "" else _by(id, "thanks"))
	x.mood = minf(100.0, x.mood + 8.0); x.bond = minf(100.0, x.bond + 4.0); x.talked = b.time
func _where(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; return _by(id, "where_way" if x.state == "way" else "where", {"at": b.w.spot(x.place), "t": b.span(x.left_s)})
func _long(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var s: float = b.staff.left(id); if s <= 20.0: return _by(id, "soon")
	return _by(id, "long", {"t": b.span(s * b.lines.rng.randf_range(0.8, 1.25) if b.incidents.minds == null or x.task.is_empty() or x.task.has("slot") else b.incidents.said_left(x.task))})
func _sees(id: String) -> String:
	var x: Dictionary = b.staff.p[id]; var i: Dictionary = b.incidents.get_one(int(x.task.get("incident", 0))); if x.state == "way": return _by(id, "sees_way", {"t": b.span(x.left_s)})
	if i.is_empty(): return _by(id, "sees_job")
	# what it is he has told already, or somebody else has: now how it stands, and what he does about it
	var nd: Dictionary = i._needs[x.task.need] if int(x.task.get("need", -1)) >= 0 else {}; var part: float = 1.0 - float(x.task.left) / maxf(1.0, float(x.task.work)); var job := BossBrain.low(str(nd.get("text", x.task.get("text", ""))))
	if b.ops.of(i) != null or not b.lines._told.has(BossLines._id(i, mini(int(i.stage), 3))): return str(i._k.say[mini(int(i.stage), 3)])
	return _by(id, "sees_half" if part > 0.55 else ("sees_worse" if i.stage >= 2 and i._hold > 0.5 and i.trend == "worse" else "sees_held"), {"job": job})
func _ramp() -> String:
	var bad := []; for k: String in BossRamp.KINDS: var q: Dictionary = b.ramp.crew_state(k); if q.waiting > 0: bad.append([q.waiting, k])
	var stop := b.ramp.stopped(); if stop != "": return "Empty. Nobody goes out there while it's flashing."
	if bad.is_empty(): return b.lines.by("ramp", "ramp_good")
	bad.sort_custom(func(l: Array, r: Array) -> bool: return l[0] > r[0]); var t: Dictionary = b.ramp._queue(bad[0][1])[0]
	return {"fuel": "I'm short of fuel trucks. %s waiting, %s is next.", "bags": "Not enough hands for the bags. %s waiting, %s is next.", "clean": "The cleaners can't keep up. %s waiting, %s is next."}[bad[0][1]] % [BossBrain.up(_n(bad[0][0], "plane")), t.cs]
## With a reason against it. The boss can insist; that costs a little of their liking
func _object(id: String, text: String, f: Callable, other := [], words := ["Do it anyway", "You're right, leave it"]) -> void:
	var o := [["do", words[0], func() -> void: _insist(id); f.call()]]; if not other.is_empty(): o.append(other)
	o.append(["leave", words[1], func() -> void: _says(id, _by(id, "kept")); b.staff.p[id].bond = minf(100.0, b.staff.p[id].bond + 1.5)]); ask(id, "object", text, o)
func _insist(id: String) -> void: var x: Dictionary = b.staff.p[id]; x.bond = maxf(0.0, x.bond - 3.0); x.mood = maxf(0.0, x.mood - 4.0)

# ------------------------------------------------------------------ instructions to the desks
func _told_to(id: String, what: String) -> void:
	var wx := b.w.wx(); var fuel := _least_fuel()
	match what:
		"space":
			if force.has("space"): _says(id, "They already have it. Any more and Center gets angry."); return
			_on("space"); _says(id, _by(id, "space"))
		"close":
			if force.has("close"): _says(id, "Closer than this isn't allowed."); return
			var why := "In this visibility? If one of them needs longer on the runway, the next one has to go around." if wx.vis_sm < 3.0 else ("The runway is wet, they need longer to get off it. I'd rather not." if wx.precip != "none" else ("I'm at my limit as it is. Closer means faster, and I can't talk any faster." if b.staff.load_of("APP") > 0.72 else ""))
			var f := func() -> void: _on("close"); _says(id, _by(id, "close_ok"))
			if why != "": _object(id, why, f, ["short", "Only for ten minutes", func() -> void: _on("close"); close_t = b.time + 600.0; _says(id, "Ten minutes. I can do that.")])
			else: f.call()
		"no_landing":
			var f := func() -> void: _on("no_landing"); b.w.stop_until = Sim.time + 600.0; b.phones.trust.center = maxf(0.0, b.phones.trust.center - 4.0); _says(id, "I'm sending them round. Ten minutes, not longer.")
			if fuel < 38.0: _object(id, "One of them has fuel for %d minutes. If we send him round now, he'll call an emergency." % int(fuel), f)
			else: f.call()
		"normal":
			for k: String in ["space", "close", "no_landing"]: _off(k)
			b.w.stop_until = minf(b.w.stop_until, Sim.time); _says(id, "Back to normal.")
		"no_takeoff": _on(what); _says(id, _by(id, "no_takeoff"))
		"no_push": _on(what); _says(id, _by(id, "no_push"))
		"no_clearance": _on(what); _says(id, _by(id, "no_clearance"))
		"go_takeoff", "go_push", "go_clearance": _off("no_" + what.trim_prefix("go_")); _says(id, _by(id, "go_on"))
		"turn":
			var to: String = "EAST" if Sim.rwy_config.flow == "WEST" else "WEST"; var c := AIControllers.config_for(to); var t := b.runways.tail(c.arr[0])
			if b.runways.turning > 0.0: _says(id, "We're in the middle of turning. One thing at a time."); return
			if t > 5.0: _object(id, "That gives them %d knots from behind. They'll need a lot of runway. Why do you want that?" % int(t), func() -> void: b.runways.turn(to, true))
			elif b.runways.tail(b.w.landing()) < 4.0: _object(id, "The wind is fine as it is, and turning costs us four minutes. Do you still want it?", func() -> void: b.runways.turn(to, true))
			else: b.runways.turn(to, true)
func _least_fuel() -> float:
	var l := 999.0; for a: Aircraft in Sim.aircraft: if a.phase == Aircraft.Phase.ARRIVAL and a.fuel_min > 0.0: l = minf(l, a.fuel_min)
	return l
func _on(k: String) -> void:
	if k in ["space", "close"]: close_t = 0.0
	if k == "space": force.erase("close")
	if k == "close": force.erase("space")
	force[k] = b.time; _obey()
func _off(k: String) -> void: force.erase(k); _obey()
func _obey() -> void:
	if Sim.ai == null: return
	Sim.ai.asked = {}; if force.has("space"): Sim.ai.asked.space = 1.6
	if force.has("close"): Sim.ai.asked.space = -0.7
	for k: String in ["no_takeoff", "no_push", "no_clearance"]: if force.has(k): Sim.ai.asked[k] = true
## What it does to the number of landings, and to the nerves
func rate_cap() -> float: return 24.0 if force.has("space") else 99.0
func rate_more() -> float: return 4.0 if force.has("close") else 0.0
func strain(d: String) -> float: return 1.7 if force.has("close") and d in ["APP", "TWR"] else (0.7 if force.has("space") and d in ["APP", "TWR"] else 1.0)
## "more room between planes": what holds at this desk now
func rule(d: String) -> String:
	for k: String in force: if ORDERS[k][0] == d: return ORDERS[k][1]
	return ""

# ------------------------------------------------------------------ they come to you
func tick(dt: float) -> void:
	for q: Array in _due.duplicate(): if b.time >= q[0]: _due.erase(q); if b.staff.p.has(q[1]): (q[2] as Callable).call()
	for id: String in waiting.keys():
		if b.time - waiting[id].t < PATIENCE: continue
		var m: String = waiting[id].matter; waiting.erase(id); b.staff.p[id].mood = maxf(0.0, b.staff.p[id].mood - 4.0); b.staff.p[id].bond = maxf(0.0, b.staff.p[id].bond - 2.0); b.touch("staff")
		var t := _by(id, "held_self" if m == "held" else ("left" if m == "object" else "never_mind")); if m != "held": _note(id, false, t); continue      # nobody calls to say that it is settled
		_says(id, t); for k: String in ["no_takeoff", "no_push", "no_clearance"]: if ORDERS[k][0] == b.staff.p[id].desk: _off(k)
	if force.has("no_landing") and Sim.time > b.w.stop_until: _off("no_landing"); var a: String = b.staff.seat.get("APP", ""); if b.staff.p.has(a): _says(a, "Ten minutes are over. They're coming in again.")
	if close_t > 0.0 and b.time > close_t: close_t = 0.0; if force.has("close"): _off("close"); var a: String = b.staff.seat.get("APP", ""); if b.staff.p.has(a): _says(a, "That's ten minutes. I'm giving them their room back.")
	_check -= dt; if _check > 0.0: return
	_check = 4.0; for d: String in DESKS: if _desk(d): return
## You have asked for twenty minutes more. He counts them
func _twenty(id: String) -> void: if b.incidents.minds != null: b.incidents.minds.promise(id, "break", 1200.0)
func _desk(d: String) -> bool:
	var id: String = b.staff.seat.get(d, ""); if not b.staff.p.has(id) or not b.reports("controllers", "") or waiting.has(id): return false
	var x: Dictionary = b.staff.p[id]; var l: float = b.staff.load_of(d); _hot[d] = float(_hot.get(d, 0.0)) + 4.0 if l > 0.86 else 0.0; var spare := _spare(d); var q: Dictionary = b.w.desk_queue(d)
	# they still hold planes because of you
	for k: String in ["no_takeoff", "no_push", "no_clearance"]:
		if force.has(k) and ORDERS[k][0] == d and b.time - maxf(force[k], float(_told.get(id + "held", 0.0))) > 260.0 and q.waiting > 0:
			ask(id, "held", _by(id, "held_" + k, {"n": _n(q.waiting), "many": q.waiting > 1}), [["go", "Yes, let them go", func() -> void: _off(k); _says(id, _by(id, "held_yes"))], ["stay", "Not yet", func() -> void: _says(id, _by(id, "held_no"))]]); return true
	if _hot[d] > 60.0 and _since(id, "over") > 700.0:
		_hot[d] = 0.0; var o := []; if not spare.is_empty() and b.staff.helper.get(d, "") == "": o.append(["help", "%s is coming over" % spare.short, func() -> void: b.staff.help(d, spare.id); x.bond = minf(100.0, x.bond + 2.0)])
		if d in ["APP", "TWR"]: o.append(["slow", "Slow them down", func() -> void: _on("space"); _says(id, "Thank you. That helps in a few minutes.")])
		if d == "GND": o.append(["stop", "Stop the pushbacks", func() -> void: _on("no_push"); _says(id, "Good. Let me sort out the ones that are rolling.")])
		o.append(["on", "Hang on a bit longer", func() -> void: x.mood = maxf(0.0, x.mood - 5.0); _says(id, _by(id, "hang_on"))])
		ask(id, "over", _by(id, "over_" + d, {"n": _n(q.planes, "plane")}), o); return true
	var m := b.incidents.minds; if x.tired > 70.0 and _since(id, "tired") > 900.0 and (m == null or not m.waits(id, "break")):      # you have said twenty minutes: he waits for them
		var was := "" if m == null else m.owed(id, "break"); if was == "" and m != null: was = m.recall(id, {"act": "break"})
		var o := []; if not spare.is_empty(): o.append(["go", "Go, %s takes over" % spare.short, func() -> void: b.staff.relieve(d, spare.id, true); x.bond = minf(100.0, x.bond + 2.0)])
		o.append(["later", "Can you do another twenty minutes?", func() -> void: x.mood = maxf(0.0, x.mood - 3.0); _twenty(id); _says(id, _by(id, "twenty"))]); ask(id, "tired", was if was != "" else _by(id, "tired_ask"), o); return true
	var turn: float = b.runways.turn_time()
	if d == "TWR" and turn > 0.0 and turn < b.time + 900.0 and b.runways.turning <= 0.0 and _since(id, "wind") > 1500.0:
		var to: String = "EAST" if Sim.rwy_config.flow == "WEST" else "WEST"; ask(id, "wind", _by(id, "wind_ask", {"t": b.span(turn - b.time)}), [["now", "Now", func() -> void: b.runways.turn(to, true)], ["then", "When it gets there", func() -> void: b.later_do(maxf(30.0, turn - b.time), func() -> void: if Sim.rwy_config.flow != to: b.runways.turn(to, true)); _says(id, "OK. I'll do it when it's time.")], ["no", "I'll tell you", func() -> void: _says(id, "Fine. Don't forget it.")]]); return true
	if d == "GND" and _since(id, "gates") > 1100.0:
		var n := Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.tags.has("boss_wait") and a.stand != "" and b.w.at_stand(a.stand) != null and a.on_ground).size()
		if n >= 2: ask(id, "gates", _by(id, "gates_ask", {"n": _n(n, "plane"), "name": b.staff.name_of(b.staff.seat.get("APP", ""))}), [["slow", "I'll slow the landings", func() -> void: _on("space"); _says(id, "Thanks. I'll park them on the taxiway until then.")], ["gates", "I'll find you gates", func() -> void: _says(id, "Good. Any will do.")]]); return true
	if _since(id, "slip") > 600.0:
		for s: Dictionary in b.staff.slips.slice(-2): if s.who == id and b.time - s.t < 40.0 and s.t > 0.0 and x.bond > 30.0:
			ask(id, "slip", _by(id, "slip_ask", {"with": " with %s" % s.callsign if s.callsign != "" else ""}), [["ok", "It happens. Carry on", func() -> void: x.bond = minf(100.0, x.bond + 3.0); x.mood = minf(100.0, x.mood + 4.0); _says(id, _by(id, "slip_ok"))], ["bad", "That must not happen again", func() -> void: x.mood = maxf(0.0, x.mood - 8.0); x.bond = maxf(0.0, x.bond - 2.0); x.careful = b.time + 900.0; _says(id, _by(id, "slip_bad"))]]); return true
	return false
