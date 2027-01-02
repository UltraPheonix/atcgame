class_name BossIncidents
extends RefCounted
## The heart of boss mode: everything that gets worse if nobody deals with it, many at a time. What an incident is made of is in boss/kinds.gd,
## what it does to the simulated machines in boss/real.gd. Nothing here ends because time has passed: somebody has to do something about it.

const SERVICE := {"ambulance": ["The ambulance", 330.0, 0.0], "police": ["The police", 300.0, 0.0], "firm": ["The firm", 110.0, 1.0], "tanker": ["The tanker", 280.0, 2.0], "buses": ["The buses", 140.0, 1.0], "town_fire": ["The town's fire engine", 420.0, 6.0]}
const LEAD := {"technicians": ["olav", "bea"], "airfield": ["ops1", "electric"], "fire": ["chief"], "ramp": ["ramp", "tug"], "snow": ["snow"], "security": ["guard"], "liaison": ["liaison"], "controllers": ["walter"]}
const MAYBE := ["stranger", "deer", "bag_alone", "fence_hole", "door_open", "drone"]      ## what people sometimes only think they have seen
const NOTHING := {"stranger": ["Found him. He works here, he just forgot his vest.", "Nobody here. I've looked everywhere."], "deer": ["No deer. Just a couple of bushes in the wind.", "They're outside the fence. No problem."], "bag_alone": ["Found the owner. She was getting a coffee.", "It belongs to the cleaning crew. All good."],
	"fence_hole": ["The fence is fine. The sensor's just wet.", "It was the wind rattling the fence. No hole."], "door_open": ["The door's shut. The contact's a bit loose, that's all.", "Someone propped it open for a delivery. It's shut again."], "drone": ["That was a kite. The kids are packing up.", "Nothing up there. It might've been a bird."]}
const SNAG := ["This is worse than it looked. I need more time.", "There's more broken here than I thought. Give me longer.", "I've got the wrong part with me. This is going to take a while.", "Didn't work. I have to start over."]
const SAFE := 0.35                       ## share of the harm to people that is left once they are out of the way

var b: BossBrain
var real: BossReal
var list: Array = []                     ## open ones
var done: Array = []                     ## closed ones of today
var by_id := {}
var _next := 1
var _task := 1
var _curve: Array = []
var _given := 0
var _soon: Array = []                    ## [{t, kind, from, opts}] what is on its way because of something else

func _init(brain: BossBrain) -> void: b = brain; real = BossReal.new(brain)
## What goes on in people's heads (boss/minds/minds.gd). It is asked who can have noticed something and what he says about it, when somebody gets there, when a repair ends and when an incident is over.
## Without it (cfg "boss_minds": false) everybody knows everything, and every repair is as good as any other
var minds: BossMinds = null
func _first(i: Dictionary, who: String, text: String) -> String:
	if hidden(i) or not second.is_empty():
		if minds != null and hidden(i): minds.learned(who, i, "told", 0, "gauge")      # that something is wrong, and not what
		elif minds != null: var s := minds.senses(who, i); minds.learned(who, i, s.get("how", "told"), 1, s.get("by", "told"))      # he has had an eye on the last one of two
		return text if second.is_empty() else str(second[1])
	return text if minds == null else minds.first(i, who, text)
func _there(i: Dictionary, t: Dictionary) -> bool: return minds != null and minds.there(i, t)
## What is behind it, and who has found that out (boss/found.gd). Without it (cfg "boss_causes": false) every title says at once what is broken
var found: BossFound = null
## Two of a kind (boss/spare.gd). second: [title, words] while the second one of two gives up
var spare: BossSpare = null
var second: Array = []
## "The police are here", "The ambulance is here"
static func are(name: String, one: String, many: String) -> String: return "%s %s" % [name, many if name in ["The police", "The buses"] else one]
func hidden(i: Dictionary) -> bool: return found != null and found.open(i.id)

# ================================================================== questions
func open() -> Array: return list
## Without the small things that somebody does alone
func for_boss() -> Array: return list.filter(func(i: Dictionary) -> bool: return not i.quiet)
func all() -> Array: return list + done
func get_one(id: int) -> Dictionary: return by_id.get(id, {})
func last_closed(n := 8) -> Array: var o := done.slice(-n); o.reverse(); return o
func at(place: String) -> Array: return list.filter(func(i): return i.place == place)
func of_system(sys: String) -> Array: return list.filter(func(i): return i.system == sys)
func of_person(id: String) -> Array: return list.filter(func(i): return i.owner == id or i.tasks.any(func(t): return t.who == id and t.state != "done" and t.state != "stopped"))
func running(kind: String) -> bool: return list.any(func(i): return i.kind == kind)
func counts() -> Dictionary: return {"open": list.size(), "unowned": list.filter(func(i): return i.owner == "").size(), "danger": list.filter(func(i): return i.level == "danger").size(), "today": _next - 1, "closed_today": done.size()}
func curve() -> Array: return _curve
func who_can(id: int) -> Array:
	var i := get_one(id); var o := []; if i.is_empty(): return o
	for n in i._needs.size():
		var nd: Dictionary = i._needs[n]; if nd.done or nd.task != 0: continue
		var able: Dictionary = b.staff.able(nd.role) if not nd.role in ["desk", "helper"] else {}
		if nd.role in ["desk", "helper"]:
			for c in b.staff.reserves(i.ref.desk): if c.desk == "" and not o.any(func(x): return x.id == c.id): c.eta_s = b.staff.eta(c.id, "desk:" + i.ref.desk); c.work_s = BossStaff.SIT_S; c.need = n; o.append(c)
			continue
		for who in able:
			if o.any(func(x): return x.id == who) or b.staff.p[who].state == "away": continue
			var c := b.staff.person(who); var tk: Dictionary = b.staff.p[who].task; var slot := tk.has("slot"); var free: bool = (tk.is_empty() or slot) and b.staff.p[who].desk == ""
			c.eta_s = b.staff.eta(who, i.place) + (0.0 if free else b.staff.left(who)); c.work_s = nd.left / (_pace(i, who) * able[who]); c.need = n; c.why = ("can leave a service for it" if slot else "free") if free else ("works on something else" if b.staff.p[who].desk == "" else "sits at a desk"); c.free = free; c.fit = able[who]; o.append(c)
	o.sort_custom(func(l, r): return l.eta_s + l.work_s + (0.0 if l.get("free", true) else 60.0) < r.eta_s + r.work_s + (0.0 if r.get("free", true) else 60.0)); return o
func deputy() -> Dictionary:
	if not b.lv.deputy: return {}
	for i in list:
		if i.waits != "you" or i._left_alone: continue
		var o := best_order(i, 0.95); if o != "": return {"incident": i.id, "order": o, "text": "I'd do this first: %s. %s." % [String(i.title).to_lower(), order_label(i, o)]}
	return {}

## Everything that can be ordered about it now
func orders(id: int) -> Array:
	var i := get_one(id); var o := []; if i.is_empty() or i.state == "closed": return o
	if b.ops.of(i) != null: return b.ops.of(i).orders()
	for w in i._ways:
		if hidden(i) and i._used.get(w.id, "") in ["yes", "failed"]: continue      # what has been asked or tried stands in what we know
		var g: String = String(w.id).get_slice(":", 0); var ok := way_ok(i, w); o.append({"id": w.id, "group": g if g in ["switch", "close", "call", "tell", "send"] else "tell", "who": "", "label": way_label(i, w), "note": (w.get("note", "") + ((". Costs %s" % Firm.price(w.cost)) if w.get("cost", 0) > 0 and not "cost" in String(w.get("note", "")).to_lower() else "")) if b.lv.deputy else ("Costs %d thousand" % int(w.cost) if w.get("cost", 0) > 0 else ""), "ok": ok == "", "why": ok})
	for c in who_can(id): o.append({"id": "send:" + c.id, "group": "send", "who": c.id, "label": "Send %s" % b.staff.the(c.id), "note": "%s away" % b.mins(c.eta_s) if c.get("free", true) else _busy(c.id), "ok": true, "why": ""})
	for nd in i._needs:
		if nd.done or nd.service != "" or not nd.role in ["service", "outside"]: continue
		if not i._ways.any(func(w): return w.id == "call:" + nd.who): o.append({"id": "call:" + nd.who, "group": "call", "who": "", "label": "Call %s" % String(SERVICE[nd.who][0]).to_lower(), "note": "Here in about %s" % b.mins(SERVICE[nd.who][1]), "ok": true, "why": ""})
	for h in LEAD.get(i.team, []): if b.staff.p.has(h) and i._handed == "" and not b.staff.p[h].state in ["away", "aside"]: o.append({"id": "hand:" + h, "group": "hand", "who": h, "label": "Leave it to %s" % b.staff.the(h), "note": "Decides alone, asks nothing", "ok": true, "why": ""})
	var rank := ["switch", "send", "close", "call", "tell", "hand"]; o.sort_custom(func(l, r): return rank.find(l.group) < rank.find(r.group)); return o
func order_label(i: Dictionary, oid: String) -> String:
	if b.ops.of(i) != null and b.ops.of(i).said.has(oid): return b.ops.of(i).words(b.ops.of(i).said[oid][1])
	for w in i._ways: if w.id == oid: return way_label(i, w)
	if oid.begins_with("send:"): return "Send %s" % b.staff.the(oid.trim_prefix("send:"))
	if oid.begins_with("call:"): return "Call %s" % String(SERVICE.get(oid.trim_prefix("call:"), ["them"])[0]).to_lower()
	return oid
## A runway that is closed already can only be kept closed
func way_label(i: Dictionary, w: Dictionary) -> String:
	var t: String = w.label; if w.id != "close:rwy" or not t.begins_with("Close ") or not Sim.closed_runways.has(i.ref.pair): return t
	return "Keep it closed%s" % t.substr(8) if t.begins_with("Close it") else "Keep the runway closed%s" % t.trim_prefix("Close the runway")
## "" when this way can be taken now, otherwise the reason
func way_ok(i: Dictionary, w: Dictionary) -> String:
	if i._used.has(w.id): return "Done already" if i._used[w.id] == "yes" else ("It did not work" if i._used[w.id] == "failed" else "On its way")
	if w.has("role"): var r := best_free(w.role, i.place); if r == "": return "Nobody is free for it"
	if w.get("when", "") == "clear" and not b.w.clear(): return "They can't see enough"
	if spare != null and w.id in ["switch:quick", "switch:tx"]: var none: String = spare.none_left(i.kind); if none != "": return none
	if String(w.id).get_slice(":", 0) in ["switch", "try", "help"]: var r := b.systems.remote_block(i.system); if r != "": return r
	return real.way_block(i, w)
func best_free(role: String, place: String, idle := false) -> String:
	var best := ""; var bs := INF; var able := b.staff.able(role)
	for who in able:
		var x: Dictionary = b.staff.p[who]; if not x.task.is_empty() and (idle or not x.task.has("slot")) or x.desk != "" or x.state in ["away", "aside", "break"]: continue
		var s: float = b.staff.eta(who, place) + 120.0 / able[who] + x.tired; if s < bs: bs = s; best = who
	return best
## What a sensible person would order next. skill: how often it is really the best
func best_order(i: Dictionary, skill := 0.9) -> String:
	if b.ops.of(i) != null: return b.ops.of(i).next(skill)
	if hidden(i): return found.best(i, skill)
	var good := []
	for w in i._ways:
		if way_ok(i, w) != "" or w.get("hold", 1.0) > 0.7 and not w.has("need") and not w.get("safe", false) or i._hold <= 0.3 and w.get("hold", 1.0) > 0.0 and not w.get("safe", false): continue
		var v: float = (1.0 - w.get("hold", 1.0 if not w.has("need") else 0.45)) * (0.4 + 0.6 * w.get("luck", 1.0)) - 0.03 * w.get("cost", 0.0) - 0.06 * _sum(w.get("hurt", {})) - (0.12 if w.has("fx") else 0.0) - w.get("wait", 0.0) / 900.0 + (0.5 if w.get("safe", false) and i.stage >= 1 and not i._safe else 0.0)
		if v > 0.05: good.append([v, w.id])
	var c := who_can(i.id).filter(func(x: Dictionary) -> bool: return b.staff.p[x.id].desk == ""); if not c.is_empty() and (c[0].get("free", true) or good.is_empty()): good.append([0.95 if c[0].get("free", true) else 0.5, "send:" + c[0].id])
	for nd in i._needs: if not nd.done and nd.service == "" and nd.role in ["service", "outside"]: good.append([0.7, "call:" + nd.who])
	if good.is_empty(): return ""
	good.sort_custom(func(l, r): return l[0] > r[0]); return good[1][1] if good.size() > 1 and b.rng.randf() > skill else good[0][1]
func _sum(d: Dictionary) -> float:
	var s := 0.0; for k in d: s += float(d[k])
	return s

# ================================================================== it begins
## The small number an open incident has on every screen: the lowest one that is free
func _number() -> int:
	var n := 1
	while list.any(func(i): return i.n == n): n += 1
	return n
func can(kind: String) -> bool: return BossKinds.K.has(kind) and not running(kind) and not (kind in OFF and OFF.any(running)) and real.can(kind)
const OFF := ["skid", "tyre_burst", "long_landing"]      ## three names for a plane that is off the runway (start makes the large story of the other two): one at a time
## ref: {pair, end, stand, desk, ac_id, callsign, machine}. from: ids of the incidents that caused it
## small: it comes by itself in the course of the evening (boss/director.gd). Then somebody may see to it alone, or it begins as a sign (boss/found.gd)
func start(kind: String, ref := {}, from := [], seen := "", kept := {}, small := false) -> Dictionary:
	if not BossKinds.K.has(kind): return {}
	var sign_: bool = found != null and second.is_empty() and (b.mute or kept.has("x") or small and found.hides(kind, from, by_one({"kind": kind, "large": false, "from": from, "place": BossKinds.K[kind].place, "_needs": [{"role": BossKinds.K[kind].needs[0][0]}]}) != ""))
	if kept.is_empty() and not from.is_empty() and kind in ["tyre_burst", "long_landing"] and b.ops.may("skid"): ref = ref.merged({"how": "end" if kind == "long_landing" else "side"}, true); kind = "skid"
	var k: Dictionary = BossKinds.K[kind]; var i := {"id": _next, "n": _number(), "kind": kind, "title": k.t, "where": k.at, "place": k.place, "pos": Vector3.ZERO, "team": k.team, "stage": 0, "stage_word": BossKinds.STAGE[0], "heat": 0.02, "trend": "worse", "level": "worse", "pulse": false, "next": "", "owner": "", "status": "", "waits": "you",
		"tasks": [], "proposal": {}, "told": {}, "known": [], "story": [], "from": from.duplicate(), "led_to": [], "system": k.sys, "ref": {"callsign": "", "ac_id": 0, "stand": "", "pair": "", "end": "", "person": "", "machine": "", "desk": ""}, "large": k.get("large", false), "services": [], "t0": b.time, "state": "open", "outcome": "", "ending": "", "_out": 0.0, "leaves": [], "cause": "",
		"_k": k, "_needs": [], "_ways": [], "_used": {}, "_hold": 1.0, "_fx": [], "_x": {}, "_idle": 0.0, "_left_alone": false, "_handed": "", "_safe": false, "_wait": [], "_worst": 0, "_hurt_t": 0.0, "_eta": -1.0, "_landed": false, "_trust": "", "_key": 0.0, "_orders": 0, "_lit": 0.0,
		"quiet": false, "sure": k.get("large", false) or k.src == "plane" or String(k.place).begins_with("desk"), "bogus": false, "_pace": b.rng.randf_range(0.7, 1.45)}      # sure: somebody has seen it. Until then it is only what people say
	for q in ref: i.ref[q] = ref[q]
	if kept.has("x"): real.begin_with(i, kept.x)      # it has been broken for a minute already
	elif kept.is_empty() and not real.begin(i): return {}
	if sign_ and kept.is_empty() and not b.mute and found.early(kind, i): return {}      # broken, and nobody has noticed anything yet
	if k.sys != "": i.heat += 0.09 * b.upkeep.risk(k.sys) * float(b.upkeep.cond.has(k.sys))      # a worn machine breaks harder
	_next += 1; by_id[i.id] = i; list.append(i); _words(i); i.asks = []; if k.has("op"): return _large(i, from, kept)
	real.stage(i, 0)
	i._needs = k.needs.map(need); for w in k.ways: i._ways.append(w)
	if not second.is_empty(): i.title = second[0]; i.snagged = true; i.end = "clean"; i.sure = true      # one surprise for each incident
	i.bogus = from.is_empty() and second.is_empty() and kind in MAYBE and b.rng.randf() < b.lv.get("bogus", 0.0)
	var other: Array = k.why.filter(func(w: String) -> bool: return not by_id.values().any(func(o: Dictionary) -> bool: return o.kind == kind and o.cause == w))      # the second time it is something else
	if other.is_empty(): other = k.why
	i.cause = seen if seen != "" else other[b.rng_say.randi() % other.size()]
	if sign_: found.meet(i); k = i._k
	var again: bool = not from.is_empty() and by_id.has(from[0]) and by_id[from[0]].kind == kind; if again and minds != null: i.cause = "The last repair did not hold"
	for f in from: if by_id.has(f): by_id[f].led_to.append(i.id); if b.lv.deputy: _tell(by_id[f], "", "This has led to something new: %s." % String(i.title).to_lower())
	var who := teller(i); i.told = {"who": who, "how": "walk" if i.place.begins_with("desk") else ("desk" if k.team == "controllers" else ("radio" if k.team in ["airfield", "fire", "snow"] else "phone")), "text": _first(i, who, k.say[0])}; if minds != null: i.told.by = str(minds.knows(who, i).get("by", "")); i.sure = i.sure or i.told.by == "seen" and not kind in MAYBE
	i.ref.person = who if i.ref.person == "" else i.ref.person
	_tell(i, who, i.told.text)
	var one := by_one(i) if small else ""; if one != "": i.quiet = true; i.told.who = one; i.story[-1].who = one; _send(i, one, false, one)
	_refresh(i); b.touch("incidents")
	if i.quiet: b.happened("alone", "%s: %s is on it" % [i.title, b.staff.the(one)], i.place, "info", i.id); sort(); b.opened.emit(i); return i
	b.happened("incident", i.title, i.place, "bad" if i.large else "warn", i.id); b.trust.consider(i); sort(); _open_aloud(i, who, i.told.text); b.opened.emit(i)      # the book has it in the words that were spoken
	if again and minds != null: var v := minds.back(by_id[from[0]]); if not v.is_empty(): _tell(i, v.who, v.text); if not i.quiet and minds.may_say(i): b.later_do(9.0, b.say.bind(v.who, v.text, "radio"))
	return i
func need(n: Array) -> Dictionary: var o: Dictionary = n[3] if n.size() > 3 else {}; return {"role": n[0], "work": float(n[1]) * b.lv.work, "left": float(n[1]) * b.lv.work, "text": n[2], "done": false, "task": 0, "service": "", "job": o.get("job", ""), "after": o.get("after", -1), "opt": o.get("opt", false), "who": o.get("who", "")}
## Who does this one without the boss, "" = it is for him. Good at it, rested, well, and nothing else to do: two things for one person are a choice, and the boss makes it
func by_one(i: Dictionary) -> String:
	if not i.kind in BossKinds.SMALL or i.large or not i.from.is_empty() or b.lesson.on: return ""
	var best := ""; var bs := INF; var able := b.staff.able(i._needs[0].role)
	for who: String in able:
		var x: Dictionary = b.staff.p[who]; if able[who] < 0.9 or x.skill < 0.6 or x.tired > 55.0 or x.mood < 35.0 or x.ill or x.desk != "" or x.state in ["away", "aside", "break"] or not x.task.is_empty() or not x.queue.is_empty(): continue
		var s: float = b.staff.eta(who, i.place); if s < bs: bs = s; best = who
	return best
## It needs the boss after all: it has got worse, or nobody is on it any more
func _up(i: Dictionary) -> void:
	i.quiet = false; i._idle = 0.0; i._came = b.time; b.happened("incident", i.title, i.place, "warn", i.id); b.touch("incidents")
## Small things are not called across the room one after the other: they stand on the screen. A voice only when it is large, or when nobody takes it by himself and it has been quiet for a while.
const HUSH := 45.0                       ## s between two small things that are said aloud
var _hush := -INF
func _open_aloud(i: Dictionary, who: String, text: String) -> void:
	if not i.large and (i._handed != "" or b.time - _hush < HUSH or list.any(func(o: Dictionary) -> bool: return o.large)): return
	_hush = b.time; b.say(who, text, i.told.how)
## One with a story of its own (boss/ops/): from here on the story says what happens
func _large(i: Dictionary, from: Array, kept: Dictionary) -> Dictionary:
	i.cause = ""; for f in from: if by_id.has(f): by_id[f].led_to.append(i.id)
	if kept.is_empty() and i._k.has("t0"): i.title = str(i._k.t0).replace("A plane", i.ref.callsign if i.ref.callsign != "" else "A plane")
	i.told = {"who": teller(i), "how": "radio", "text": i._k.say[0]}; b.opened.emit(i); b.happened("incident", i.title, i.place, "bad", i.id); b.ops.attach(i, kept)
	if not i.story.is_empty(): i.told.text = i.story[0].text; i.told.who = i.story[0].who
	b.trust.consider(i); sort(); b.touch("incidents"); return i
func _words(i: Dictionary) -> void:
	var r: Dictionary = i.ref; if i._k.src == "plane" and r.pair != "": i.place = "runway:" + r.pair                   # the teams wait where it lands
	if i.place == "runway": i.place = "runway:" + r.pair; i.where = "Runway " + BossWorld.rw(r.pair)
	elif i.where == "Runway": i.where = "Runway " + (str(r.end) if r.end != "" else BossWorld.rw(r.pair)) if r.end != "" or r.pair != "" else "At the runways"
	elif i.place == "stand": i.place = "stand:" + r.stand; i.where = "%s %s" % ["Gate" if Airport.stands.get(r.stand, {}).get("kind", "") == "gate" else "Stand", r.stand]
	elif i.place == "desk": i.place = "desk:" + r.desk; i.where = "%s desk" % Airport.POSITION_NAMES[StringName(r.desk)]; var w: String = b.staff.seat.get(r.desk, ""); r.person = w if b.staff.p.has(w) else ""
	if r.get("waiting_cs", "") != "" and i.kind == "gate_blocked": i.title = "%s is still on %s's gate" % [r.callsign, r.waiting_cs]
	if r.callsign != "" and not r.callsign in i.title: i.title = String(i.title).replace("A plane's", r.callsign + ":").replace("A plane", r.callsign); if not r.callsign in i.title: i.where += ", " + r.callsign
	i.pos = b.place_pos(i.place)
## Who reports it: whoever sees it, has it on his panel or hears it from where he is now. When nobody of ours can know, somebody has rung up the ones who look after it
func teller(i: Dictionary) -> String:
	if hidden(i): return found.teller(i)
	var w := _teller(i); var t: Dictionary = minds.teller(i) if minds != null and i.ref.desk == "" else {}; return t.id if t.get("id", "") != "" else w
func _teller(i: Dictionary) -> String:
	if i.ref.desk != "" and b.staff.p.has(b.staff.seat.get(i.ref.desk, "")): return b.staff.seat[i.ref.desk]
	if i.kind in ["radar_down", "radar_motor", "radar_channel", "radar_air", "radar_ice", "radar_head", "holding", "low_fuel"] and b.staff.p.has(b.staff.seat.get("APP", "")): return b.staff.seat.APP
	if i.kind in ["tx_stuck", "radio_down", "aerial_wet", "ils", "debris", "wind_turned", "wind_sensor", "mast_stuck", "drone", "low_fog", "power_line", "lights"] and b.staff.p.has(b.staff.seat.get("TWR", "")): return b.staff.seat.TWR
	var l: Array = LEAD.get(i.team, ["liaison"]); return l[b.rng.randi() % l.size()] if b.staff.p[l[0]].state != "away" else l[-1]
## "My picture's a minute old": how these get worse only the one at that desk can say, whoever told it first
const AT_DESK := {"radar_down": "APP", "radar_motor": "APP", "radar_channel": "APP", "tx_stuck": "TWR", "radio_down": "TWR", "aerial_wet": "TWR", "mast_stuck": "TWR", "cloud_dirty": "TWR", "ils": "TWR", "low_fog": "TWR"}
func _at_desk(i: Dictionary) -> String: var w: String = b.staff.seat.get(AT_DESK.get(i.kind, ""), "") if not hidden(i) else ""; return w if b.staff.p.has(w) else ""
func _tell(i: Dictionary, who: String, text: String) -> void: i.story.append({"t": b.time, "clock": b.clock(b.time), "who": who, "text": text}); if i.story.size() > (400 if i._k.has("op") else 40): i.story.pop_front()
## Something starts because of something else, a little later
func later(kind: String, s: float, from := [], ref := {}) -> void: _soon.append({"t": b.time + s, "kind": kind, "from": from, "ref": ref})

# ================================================================== orders
func order(id: int, oid: String, sure := false, by := "boss") -> Dictionary:
	var i := get_one(id); if i.is_empty() or i.state == "closed": return b.no("That's over.")
	if b.ops.of(i) != null: return b.ops.of(i).order(oid, sure, by)
	var r: Dictionary
	var way := {}; for w in i._ways: if w.id == oid: way = w
	var whom: String = "" if by != "boss" else (oid.trim_prefix("send:") if oid.begins_with("send:") else (i.told.who if not way.is_empty() else ""))
	if whom != "" and (oid.begins_with("send:") or way_ok(i, way) == ""):
		if hidden(i): b.lines.ordered(i, oid)      # nobody minds a question or a try, but it is an order, and what he says is the answer to it
		var no := b.voice.doubt(i, oid, whom, way) if not hidden(i) else ""; if no != "": _tell(i, whom, no); return b.ask_sure(no, whom)
		b.voice.insist(i, oid, whom)
	var said := not way.is_empty() and by == "boss" and way_ok(i, way) == ""; if said: _tell(i, "boss", order_label(i, oid) + ".")      # first the order, then what comes of it
	if not way.is_empty(): r = found.order(i, way) if hidden(i) and way_ok(i, way) == "" else _go_way(i, way, by)
	elif oid.begins_with("send:"): r = _send(i, oid.trim_prefix("send:"), sure, by)
	elif oid.begins_with("call:"): r = _call(i, oid.trim_prefix("call:"))
	elif oid.begins_with("hand:"): r = hand_to(id, oid.trim_prefix("hand:"), sure)
	else: r = b.no("I don't know how to do that.")
	if r.ok:
		i._idle = 0.0; i._orders += 1; i.proposal = {}; if by == "boss": i.quiet = false      # now it is his
		if minds != null and i._used.get(oid, "") == "yes": minds.shown(i)
		if by == "boss": _given += 1; if not said: _tell(i, "boss", order_label(i, oid) + ".")
		_refresh(i); sort(); b.touch("incidents")
	return r
func leave(id: int) -> Dictionary:
	var i := get_one(id); if i.is_empty(): return b.no("That's over.")
	i._left_alone = true; i.proposal = {}; _given += 1; _tell(i, "boss", "This one can wait."); return b.yes(b.voice.of(i.told.who, "wait", "All right. I'll tell you if it gets worse."), i.told.who)
func hand_to(id: int, who: String, _sure := false) -> Dictionary:
	var i := get_one(id); if i.is_empty() or not b.staff.p.has(who): return b.no("That's over.")
	i._handed = who; i._lit = b.time + (12.0 if b.lv.deputy else 25.0); b.staff.p[who].bond = minf(100.0, b.staff.p[who].bond + 1.0); return b.yes(b.voice.of(who, "have", "Okay. Mine until it's over."), who)

func _go_way(i: Dictionary, w: Dictionary, by: String) -> Dictionary:
	var no := way_ok(i, w); if no != "": return b.no(no + ".")
	if w.has("role"):
		var who := best_free(w.role, i.place); var t := _new_task(i, -1, who, w.label); t.way = w.id; t.work = w.get("work", 60.0); t.left = t.work; i._used[w.id] = "going"
		var had: Dictionary = b.staff.p[who].task; if not had.is_empty(): drop_task(had, false); had.state = "waits"; b.staff.p[who].queue.push_front(had); if had.need >= 0 and not get_one(had.incident).is_empty(): get_one(had.incident)._needs[had.need].task = had.id      # he goes on with it afterwards
		start_task(t)
		return b.yes(b.voice.of(who, "go", b.up(b.span(b.staff.left(who)))), who)
	i._used[w.id] = "yes"
	if w.get("cost", 0) > 0: b.day.spend(w.cost, w.label)
	if w.has("need"):
		var s: Array = SERVICE.get(String(w.id).trim_prefix("call:"), SERVICE.firm); var sv := {"id": String(w.id).trim_prefix("call:"), "name": s[0], "state": "coming", "left_s": float(w.get("wait", s[1] * 0.6)), "work": float(w.need), "need": 0, "act": ""}; i.services.append(sv); i._needs[0].service = sv.id
		for o in i.services: if o != sv and o.need == 0: o.state = "gone"
		return b.yes("%s is on the way. %s." % [s[0], b.up(b.span(sv.left_s))] if sv.id != "firm" else "I've got them on the line. They're leaving right away.", "liaison")
	var who: String = by if b.staff.p.has(by) else i.told.who
	if w.get("wait", 0.0) > 0.0: i._wait.append({"t": b.time + w.wait, "w": w}); i._used[w.id] = "going"; return b.yes(real.way_soon(w), who)
	var last: Variant = b.lines._now[-1] if not b.lines._now.is_empty() else null; _way_works(i, w)                          # one order, one answer, and it says what has really happened
	if i._used[w.id] == "failed": return {"ok": true, "text": real.way_not(w)}
	var text := real.way(i, w); if i._x.has("heard"): return {"ok": true, "text": text}
	if i.state == "closed" and not b.lines._now.is_empty() and not is_same(b.lines._now[-1], last): return {"ok": true, "text": b.lines._now[-1].text}      # the end has said it already
	var r := b.yes(text, who); if r.text == "": r.text = text
	return r
## The boss has said a moment ago what is to be done here: what comes of it at once is the answer to him
func _just_ordered(i: Dictionary) -> bool: return b.lines._order.get("i", {}).get("id", 0) == i.id and b.time - float(b.lines._order.get("t", -9e9)) < 3.0
func _way_works(i: Dictionary, w: Dictionary) -> void:
	if i.state == "closed": return
	if str(w.id).begins_with("try:"): found.came(i, w); return
	var luck: float = w.get("luck", 1.0)
	if luck < 1.0 and b.rng.randf() > luck:
		i._used[w.id] = "failed"; i.proposal = {}; _tell(i, i.told.who, real.way_not(w))
		if i.large or i._orders > 0 or _just_ordered(i): b.say(i.told.who, real.way_not(w), "radio")
		return
	i._used[w.id] = "yes"; if w.id in BossReal.HIMSELF: i._x.heard = ""
	real.way_done(i, w)
	for f in w.get("hurt", {}): b.day.hit(f, w.hurt[f], w.label)
	if w.has("fx"): for v in String(w.fx).split(" "): i._fx.append(v)
	if w.get("safe", false): i._safe = true
	var h: float = 0.0 if w.get("solves", false) else w.get("hold", 1.0)
	if h > 0.0:
		i._hold = minf(i._hold, h); if w.get("wait", 0.0) > 0.0: _tell(i, i.told.who, real.way(i, w)); if i.large or _just_ordered(i) or i._orders > 0: b.say(i.told.who, real.way(i, w), "radio")
		return
	if w.get("again", 0.0) > 0.0 and b.rng.randf() < w.again: later(i.kind, b.rng.randf_range(200.0, 600.0), [i.id], i.ref.duplicate())
	if w.get("debt", "") != "": b.upkeep.owe(w.debt, i.kind, i._k.left if i._k.left != "" else i.title, i); i.leaves.append(i._k.left)
	_close(i, w.label)
func _call(i: Dictionary, what: String) -> Dictionary:
	var s: Dictionary = {}; var sv: Array = SERVICE.get(what, []); if sv.is_empty(): return b.no("I don't have their number.")
	for n in i._needs.size():
		var nd: Dictionary = i._needs[n]; if nd.who != what or nd.done: continue
		if nd.service != "": return b.no("They're already on the way.")
		s = {"id": what, "name": sv[0], "state": "coming", "left_s": sv[1] * b.rng.randf_range(0.85, 1.15), "work": nd.left, "need": n, "act": ""}; nd.service = what
	if s.is_empty(): s = {"id": what, "name": sv[0], "state": "coming", "left_s": sv[1], "work": 60.0, "need": -1, "act": ""}
	i.services.append(s); if sv[2] > 0.0: b.day.spend(sv[2], sv[0])
	return b.yes("%s is on the way. %s." % [sv[0], b.up(b.span(s.left_s))], "liaison")
func call_to(what: String, id := 0) -> Dictionary:
	var i: Dictionary = get_one(id)
	if id == 0:                                    # over the telephone nobody says where: the one that waits for them, and of several the one chosen on the desk
		var l := list.filter(func(o: Dictionary) -> bool: return o._needs.any(func(n: Dictionary) -> bool: return n.who == what and not n.done and n.service == "") or o._ways.any(func(w: Dictionary) -> bool: return w.id == "call:" + what and way_ok(o, w) == ""))
		var on: int = BossDeskTop.it.hand.incident_id if BossDeskTop.it != null and BossDeskTop.it.hand != null else 0
		for o: Dictionary in l: if o.id == on or i.is_empty(): i = o
	if i.is_empty(): return b.no("Nobody here needs them now.", "liaison")
	return order(i.id, "call:" + what)

func _send(i: Dictionary, who: String, sure: bool, by: String) -> Dictionary:
	if not b.staff.p.has(who): return b.no("Who?")
	var x: Dictionary = b.staff.p[who]; if x.state in ["away", "aside"]: return b.no("%s is not here." % x.short)
	for t in i.tasks: if t.who == who and t.state in ["waits", "going", "working"]: return b.no("I'm already on it.", who)
	for c in who_can(i.id):
		if c.id != who: continue
		var nd: Dictionary = i._needs[c.need]
		if nd.role in ["desk", "helper"]:
			var a: Dictionary = b.staff.assign(who, i.ref.desk, sure, true) if nd.role == "desk" else b.staff.help(i.ref.desk, who, sure)
			if a.ok: nd.task = -1; i.owner = who
			return a
		if x.desk != "": return b.no("I'm at %s. Find somebody for my desk first." % Airport.POSITION_NAMES[StringName(x.desk)], who)
		var t := _new_task(i, c.need, who, nd.text); t.alone = by == "alone"
		if not x.task.is_empty() and not sure and not x.task.has("slot"):      # a service can wait, trouble cannot
			x.queue.append(t); return b.yes("%s %s." % [b.voice.of(who, "next", "I do that next."), b.up(b.span(c.eta_s))], who)
		if not x.task.is_empty(): var old: Dictionary = x.task; drop_task(old, false); old.state = "waits"; x.queue.push_front(old); if old.need >= 0: get_one(old.incident)._needs[old.need].task = old.id
		start_task(t); return b.yes(b.voice.of(who, "go", b.up(b.span(b.staff.left(who)))), who) if by != "alone" and (by == "boss" or not i.quiet) else b.yes("I'll go and look.")
	return b.no("I can't help with that one.", who)
func _new_task(i: Dictionary, need: int, who: String, text: String) -> Dictionary:
	var t := {"id": _task, "incident": i.id, "need": need, "way": "", "who": who, "text": text, "state": "waits", "left_s": 0.0, "work": 60.0, "left": 60.0, "job": 0, "alone": false, "danger": i.large, "slow": 1.0, "t0": b.time}; _task += 1
	if need >= 0: i._needs[need].task = t.id; t.work = i._needs[need].work; t.left = i._needs[need].left
	i.tasks.append(t); if i.owner == "" or need == 0: i.owner = who
	return t
func start_task(t: Dictionary) -> void:
	if t.has("slot"): b.upkeep.resume(t); return
	if t.has("op"): return
	var i := get_one(t.incident); var x: Dictionary = b.staff.p[t.who]
	if i.is_empty() or i.state == "closed" or t.state in ["done", "stopped"]: return
	if x.state == "break": x.break_s = 0.0
	x.task = t; t.state = "going"; var nd: Dictionary = i._needs[t.need] if t.need >= 0 else {}
	if not nd.is_empty() and nd.job != "": t.job = b.w.order_job(nd.job, i, t.who)
	_walk(i, t); real.sent(i, t)
func _walk(i: Dictionary, t: Dictionary) -> void:
	var x: Dictionary = b.staff.p[t.who]; t.state = "going"; b.staff.go(t.who, i.place, func(): if t.state == "going": t.state = "working"; x.state = "work"; x.doing = t.text; _arrived(i, t), t.text)
## What somebody would have to leave for it
func _busy(who: String) -> String:
	var x: Dictionary = b.staff.p[who]; if x.desk != "": return "sits at a desk"
	if not x.task.is_empty() and x.task.get("incident", 0) != 0: return "on: " + b.low(called(get_one(x.task.incident))) if not get_one(x.task.incident).is_empty() else "busy"
	return "would leave a service"
func _arrived(i: Dictionary, t: Dictionary) -> void:
	if i.state == "closed": _free(t); return
	var at_: String = i.place
	if _there(i, t):
		if i.place != at_: _walk(i, t); return      # it was not where they said: he goes on
	else:
		var s: String = i._k.say[mini(i.stage, 3)]; _tell(i, t.who, "I'm there now."); if i.large and not i.bogus: b.say(t.who, s, "radio")
	i.sure = true; b.touch("incidents")
	if i.bogus: _nothing(i, t); return
	if not i.quiet and not hidden(i): BossOpSmall.maybe(b, i, t)
	# where something is mended the end shows how well it was done (_turns_out). Everywhere else there may simply be more of it than he thought, more often for somebody who seldom does it
	var more: float = b.lv.snag if minds == null else (0.0 if BossWho.family(i.kind) in BossWho.MENDED else minds.more_work(minds.fit(t.who, i.kind)))
	if t.need >= 0 and not i.get("snagged", false) and b.rng.randf() < more: i.snagged = true; b.later_do(b.rng.randf_range(20.0, 70.0), _snag.bind(i, t))
## It is not what he thought: he finds out while he works, and says so
func _snag(i: Dictionary, t: Dictionary) -> void:
	if t.state != "working" or i.state == "closed": return
	t.left = maxf(t.left, 25.0) * b.rng.randf_range(1.6, 2.6); var w: String = SNAG[b.rng_say.randi() % SNAG.size()]; _tell(i, t.who, w); b.touch("incidents")
	if i.large: b.say(t.who, w, "radio")
## He is through. Once for each incident it shows how good the work was (BossMinds.finish). false: that was not it, he begins again
func _turns_out(i: Dictionary, t: Dictionary) -> bool:
	if minds == null or t.need != 0 or t.job != 0 or i.has("end") or i.large or i._k.src == "plane": return true
	var with := ""; for o: Dictionary in i.tasks: if o.who != t.who and o.state == "working": with = o.who
	var e := minds.finish(t.who, i.kind, {"hurried": t.get("pushed", false), "helper": with}, minds.rng.randf(), minds.rng.randf()); i.end = e.result
	match e.result:
		"wrong":
			t.left = maxf(40.0, t.work * minds.rng.randf_range(0.5, 0.9)); _tell(i, t.who, e.text); b.clerk.restate(t.who); b.touch("incidents")
			if i._orders > 0 and not i.quiet and minds.may_say(i): b.say(t.who, e.text, "radio")
			return false
		"holds":
			var on: String = i.system if b.upkeep.cond.has(i.system) and e.admits else ""; if on != "": b.upkeep.owe(on, i.kind, i._k.left if i._k.left != "" else i.title, i)
			if minds.rng.randf() < 0.7: _soon.append({"t": b.time + minds.rng.randf_range(420.0, 1100.0), "kind": i.kind, "from": [i.id], "ref": _same(i), "owed": on})
			if e.admits: i.words = [t.who, e.text]
		"broke":
			var l: Array = BossWho.FAMILY[BossWho.family(i.kind)].filter(func(k: String) -> bool: return k != i.kind and k in BossKinds.SMALL and can(k)); if not l.is_empty(): later(l[minds.rng.randi() % l.size()], minds.rng.randf_range(15.0, 60.0), [i.id]); _tell(i, t.who, e.text)
	return true
## The same place and the same thing, for when it comes back
func _same(i: Dictionary) -> Dictionary: var r: Dictionary = i.ref.duplicate(); r.ac_id = 0; r.callsign = ""; r.person = ""; return r
## He looks, and there is nothing
func _nothing(i: Dictionary, t: Dictionary) -> void:
	var l: Array = NOTHING[i.kind]; var s: String = l[b.rng_say.randi() % l.size()]; _tell(i, t.who, s); i.leaves = []; for n in i._needs: n.done = true
	if i.large or i._orders > 0: b.say(t.who, s, "radio")
	_close(i, "")
## The person lets go of it. The work that is done stays done.
func drop_task(t: Dictionary, stop := true) -> void:
	var i := get_one(t.incident); var x: Dictionary = b.staff.p[t.who]
	if t.job != 0: b.w.drop_job(t.job); t.job = 0
	if not i.is_empty() and t.need >= 0: i._needs[t.need].left = t.left; i._needs[t.need].task = 0
	if stop: t.state = "stopped"; if t.way != "" and not i.is_empty(): i._used.erase(t.way)
	if t.has("slot"): b.upkeep.leave(t.slot)      # nobody is at it: the machine runs again until he is back
	if stop and t.has("slot"): t.slot.state = "planned"; t.slot.who = ""; t.slot.t0 = b.time + 900.0; t.slot.t1 = t.slot.t0 + BossUpkeep.M[t.slot.machine][1] * 60.0; b.touch("upkeep")      # a service that was stopped is done later
	if x.task == t: x.task = {}; x.then = Callable(); if x.desk == "": x.since = b.time; _turn_round(t.who, stop)
	if not i.is_empty(): if i.owner == t.who and stop: i.owner = ""
func _free(t: Dictionary) -> void:
	var x: Dictionary = b.staff.p[t.who]; t.state = "done" if t.left <= 0.0 else "stopped"
	if t.job != 0: b.w.drop_job(t.job); t.job = 0
	x.queue.erase(t); if x.task == t: x.task = {}; x.then = Callable(); x.since = b.time; if x.desk == "": _turn_round(t.who)
## What he was on the way to is over, or he was called off: he turns round where he is. (He used to be free at once, in the place where he had never arrived)
func _turn_round(who: String, back := true) -> void:
	var x: Dictionary = b.staff.p[who]; var gone: float = x.way_s - x.left_s
	if x.state != "way" or not back: x.state = "free"; return
	if gone < 1.0 or x.from == x.place or not x.queue.is_empty(): x.state = "free"; if gone < x.way_s * 0.5: x.place = x.from
	if x.state == "free": return                                # the next one waits for him already: from the nearer end
	var to: String = x.from; x.from = x.place; x.place = to; x.left_s = gone; x.doing = "on the way back"; b.w.send_car(x, to, gone); b.moved.emit(who, x.from, to, gone); b.touch("staff")
func _pace(i: Dictionary, who: String) -> float: return b.staff.speed(who) * (minds.pace(who, i.kind) if minds != null and not i.is_empty() else 1.0)
## s until he is through as he says it himself: some promise too much, some keep a little in hand (BossMinds.guess). Every screen and his own answer use this one
func said_left(t: Dictionary) -> float:
	var i := get_one(t.incident); if minds == null or i.is_empty() or i.large: return task_left(t)
	var way: float = b.staff.p[t.who].left_s if t.state == "going" else 0.0; return way + (task_left(t) - way) * minds.guess(t.who, i)
func task_left(t: Dictionary) -> float:
	var x: Dictionary = b.staff.p[t.who]; var w: float = t.left * t.slow / maxf(0.3, _pace(get_one(t.get("incident", 0)), t.who)); return (x.left_s if t.state == "going" else 0.0) + w

# ================================================================== time
func tick(dt: float) -> void:
	for s in _soon.duplicate():
		if b.time < s.t: continue
		_soon.erase(s); if s.get("owed", "") != "" and b.upkeep.debt(s.owed).is_empty(): continue      # it was only patched, and somebody has mended it since
		if int(s.ref.get("ac_id", 0)) != 0 and BossKinds.K[s.kind].place == "stand": var a: Aircraft = Sim.by_id(int(s.ref.ac_id)); if a == null or a.phase != Aircraft.Phase.PARKED: continue      # that plane has left meanwhile
		if s.has("owed") and spare != null:                    # what comes back and the last one of two have one budget
			if not spare.may_fail(): _soon.append(s.merged({"t": b.time + 60.0}, true)); continue
			spare.fails.append(b.time)
		if can(s.kind) and list.size() < b.lv.most: start(s.kind, s.ref, s.from.filter(func(f): return by_id.has(f)), "" if s.from.is_empty() else String(by_id[s.from[0]].title) if by_id.has(s.from[0]) else "", {}, s.from.is_empty())
	for i in list.duplicate(): _run(i, dt)
	sort()
func _run(i: Dictionary, dt: float) -> void:
	if b.ops.of(i) != null: return                             # it has its own clock
	var k: Dictionary = i._k; real.tick(i, dt); if i._landed: check_close(i); if i.state == "closed": return
	for w in i._wait.duplicate(): if b.time >= w.t: i._wait.erase(w); _way_works(i, w.w); if i.state == "closed": return
	var busy := 0.0; var alone := false
	for t in i.tasks:
		if t.state != "working": continue
		if t.need >= 0 and i._needs[t.need].after >= 0 and not i._needs[i._needs[t.need].after].done: continue
		busy = 1.0; alone = alone or t.alone; _work(i, t, dt); if i.state == "closed": return
	for s in i.services: _serve(i, s, dt); if i.state == "closed": return
	if not i._needs[0].done and real.fixed(i): _need_done(i, 0); if i.state == "closed": return
	# ---- it gets worse
	var g: float = float(k.grow[i.stage]) if i.stage < 3 else 320.0; var h: float = i._hold; if real.eased(i): h = minf(h, 0.3)
	if busy > 0.0: h *= 0.4 if alone else 0.14
	elif i.tasks.any(func(t): return t.state == "going"): h *= 0.6      # somebody is on the way and talks them through it
	if i._needs[0].done: h *= 0.1
	elif found != null and found.near(i.id): h *= 0.45
	var rate: float = 0.25 / g * b.lv.speed * h * float(i.get("_pace", 1.0)); var was: float = i.heat; i.heat = clampf(i.heat + rate * dt - (0.0004 * dt if busy > 0.0 and i.heat > 0.3 else 0.0), 0.0, 1.0 if not i.get("bogus", false) else 0.22)
	i.trend = "worse" if h > 0.4 else ("better" if i.heat < was else "held"); i._rate = rate
	var st := clampi(int(i.heat * 4.0), 0, 3); if st > i.stage: _stage(i, st)
	elif st < i.stage and i.heat < i.stage * 0.25 - 0.04: var o: int = i.stage; i.stage = st; i.stage_word = BossKinds.STAGE[st]; b.staged.emit(i, o, st)
	if i.stage == 3:
		i._hurt_t += dt; if i._hurt_t > 200.0: i._hurt_t = 0.0; _hurt(i, 0.45); if not i.large: _lead(i, 0.5)
	# ---- out of hand for a long time: the others stop waiting for the boss. It is over then, and it is expensive
	i._out = i._out + dt * (0.45 if busy > 0.0 else 1.0) if i.stage == 3 and (i._k.src != "plane" or i._landed) else 0.0; if i._out > 1200.0: _others(i); return
	# ---- nobody has said anything
	if i.owner == "" and i._handed == "" or i.quiet and not i.tasks.any(func(t): return t.state in ["going", "working"]): i._idle += dt
	if i.quiet and i._idle > 20.0: _up(i); b.say(i.told.who, i.told.text, "radio")
	if i._handed != "" and b.time > i._lit: i._lit = b.time + (20.0 if b.lv.deputy else 32.0); _by_himself(i, i._handed)
	elif i._idle > (b.lv.patience * (0.4 if i.large else (1.5 if i._left_alone else 1.0))) and (i.stage >= 1 or i.large): i._idle = b.lv.patience * 0.55; _alone(i)
	if b.time - i._key > 2.0: i._key = b.time; _refresh(i)

## Grace does it without him: with a firm when a machine is broken, else with whoever has a say in it
func _others(i: Dictionary) -> void:
	var firm: bool = i.system != "" and i.team in ["technicians", "airfield", "ramp"] and not i.kind in ["birds", "debris", "deer", "low_fog"]
	i._worst = 3; b.day.spend(8.0 if i.large else 5.0, ("A firm for: %s" if firm else "Settled without you: %s") % i.title); b.day.hit("people", 1.5, "Nobody decided about it: %s" % i.title); for w: String in b.staff.p: b.staff.p[w].bond = maxf(0.0, b.staff.p[w].bond - 0.6)
	_tell(i, "liaison", "Nobody decided, so I called a firm. It's done now, but it wasn't cheap." if firm else "Nobody decided, so I've rung round until somebody did. It's over now, but it has cost us."); for n in i._needs.size(): if i.state != "closed" and not i._needs[n].done: _need_done(i, n)
	if i.state != "closed": _close(i, "Settled by others")
func _work(i: Dictionary, t: Dictionary, dt: float) -> void:
	if t.job != 0:                       # the airfield teams do it in the real simulation: ask for the runway, drive on, work, come back
		var j := b.w.job(t.job, i._needs[t.need].work if t.need >= 0 else 60.0, dt); i.waits = "runway" if j.state == "asks" else i.waits
		if j.state != "gone": t.left = maxf(1.0, t.work * (1.0 - j.done)); return
		t.job = 0; t.left = 0.0
	else:
		var able: Dictionary = b.staff.able(i._needs[t.need].role) if t.need >= 0 else {}
		t.left -= dt * (Firm.rush() if BossKinds.K[i.kind].get("place", "") == "runway" else 1.0) * _pace(i, t.who) * able.get(t.who, 1.0) * (0.6 if t.alone else 1.0) / t.slow
	if t.left > 0.0: return
	if hidden(i) and t.need == 0: found.finds(i, t); return
	if not _turns_out(i, t): return
	var x: Dictionary = b.staff.p[t.who]; x.mood = minf(100.0, x.mood + 1.5); x.skill = minf(0.98, x.skill + 0.002); _free(t)
	if t.way != "": for w in i._ways: if w.id == t.way: _way_works(i, w); return
	if t.alone: var a: String = b.voice.of(t.who, "alone", "Nobody answered, so I did it my way."); _tell(i, t.who, a); b.day.hit("people", 0.6, "%s had to decide alone" % x.short); x.bond = maxf(0.0, x.bond - 3.0); x.mood = maxf(0.0, x.mood - 5.0)
	if t.need >= 0: _need_done(i, t.need)
func _need_done(i: Dictionary, n: int) -> void:
	var nd: Dictionary = i._needs[n]; if nd.done: return
	nd.done = true; nd.left = 0.0; real.mend(i, n)
	for t in i.tasks: if t.need == n and t.state in ["waits", "going", "working"]: t.left = 0.0; _free(t)
	if not i._needs.any(func(o): return not o.done and not o.opt) and real.may_close(i): _close(i, nd.text)
	else: _tell(i, i.owner, b.lines.half(i, n)); b.touch("incidents")
func _serve(i: Dictionary, s: Dictionary, dt: float) -> void:
	match s.state:
		"coming":
			s.left_s -= dt * (1.0 if b.fx_none("phones") else 0.7)
			if s.left_s <= 0.0: s.state = "there"; s.left_s = s.work; _tell(i, "", are(s.name, "is here.", "are here.")); b.happened("service", are(s.name, "is here", "are here"), i.place, "info", i.id)
		"there", "working":
			var n: int = s.need; if n >= 0 and i._needs[n].after >= 0 and not i._needs[i._needs[n].after].done: return
			if i.kind in ["bird_strike", "engine_fail", "smoke_cabin", "gear_stuck"] and not i._landed: return
			s.state = "working"; s.left_s -= dt
			if s.left_s > 0.0: return
			s.state = "leaving"; s.left_s = 0.0
			if n >= 0: _need_done(i, n)
			else: i._hold *= 0.8
func _stage(i: Dictionary, st: int) -> void:
	var old: int = i.stage; i.stage = st; i._worst = maxi(i._worst, st); i.stage_word = BossKinds.STAGE[st]; i._left_alone = false; var k: Dictionary = i._k; var text: String = k.say[st] if not i._landed or st == 0 or b.ops.of(i) != null else BossReal.DOWN[st - 1] % i.ref.callsign
	for n in i._needs: if not n.done: n.left *= 1.2 if st < 3 else 1.35; n.work = maxf(n.work, n.left)
	if st >= 2: i.sure = true; if i.quiet: _up(i)
	var who := _at_desk(i); if who == "": who = i.told.who
	_tell(i, who, text); i.told = {"who": who, "how": "radio", "text": text}; if i.large or st == 2: b.say(who, text, "radio")
	real.stage(i, st); _hurt(i, [0.0, 0.35, 1.0, 1.7][st]); _lead(i); _refresh(i)
	b.staged.emit(i, old, st); b.happened("worse", "%s: %s" % [i.title, text], i.place, "bad" if st >= 2 else "warn", i.id); b.touch("incidents")
func _lead(i: Dictionary, less := 1.0) -> void:
	if list.size() >= b.lv.many + 4.0: return                   # who is under water already does not get more water
	for l in i._k.get("leads", {}).get(i.stage, []):
		if b.rng.randf() < l[1] * less * b.lv.chain and not _soon.any(func(s): return s.kind == l[0]): later(l[0], b.rng.randf_range(8.0, 50.0), [i.id], real.hand_on(i, l[0]))
func _hurt(i: Dictionary, share: float) -> void:
	for f in i._k.get("hurt", {}): b.day.hit(f, float(i._k.hurt[f]) * share * float(b.lv.get("hurt", 1.0)) * (SAFE if i._safe and f in ["safety", "people"] else 1.0), i.title, i.id)
## The team does what it can without an answer: slower, and it shows
func _alone(i: Dictionary) -> void:
	for n in i._needs.size():
		var nd: Dictionary = i._needs[n]; if nd.done or nd.task != 0 or nd.service != "": continue
		if nd.role in ["service", "outside"]: _call(i, nd.who); _tell(i, "", "%s called them." % b.staff.name_of(i.told.who)); return
		if nd.role == "desk": var r := b.staff.reserves(i.ref.desk).filter(func(c): return c.desk == ""); if not r.is_empty() and i.stage >= 2: nd.task = -1; b.staff.assign(r[0].id, i.ref.desk, true, true); i.owner = r[0].id; return
		if nd.role == "helper": var r := b.staff.reserves(i.ref.desk).filter(func(c): return c.desk == ""); if not r.is_empty() and i.stage >= 2: nd.task = -1; b.staff.help(i.ref.desk, r[0].id, true); i.owner = r[0].id; return
		if nd.role in ["turn", "talk"]: if i.stage >= 2 and not i._ways.is_empty(): _go_way(i, i._ways[-1], "team"); return
		var who := best_free(nd.role, i.place) if not nd.role in ["desk", "helper", "turn", "talk"] else ""
		if who != "": _send(i, who, false, "alone"); _refresh(i); b.happened("alone", "%s goes without an order" % b.staff.name_of(who), i.place, "info", i.id); return
	if not hidden(i) and i.ref.desk != "" and i.stage >= 3 and not i._used.has(i._ways[0].id): _go_way(i, i._ways[0], "team")
## Somebody was told "this is yours", or has the right to: one step at a time, as good as his skill
func _by_himself(i: Dictionary, who: String) -> void:
	if i.state == "closed" or not i.waits in ["you", "person", "outside"]: return
	var x: Dictionary = b.staff.p.get(who, {}); if x.is_empty(): return
	var o := best_order(i, clampf((0.6 if b.lv.deputy else 0.5) + 0.42 * x.skill - x.tired / 350.0, 0.5, 0.97)); if o == "": return
	order(i.id, o, false, who)
func desk_changed(d: String, _who: String) -> void:
	for i in list: if i.ref.desk == d: for n in i._needs.size(): if i._needs[n].role in ["desk", "helper", "talk"] and not i._needs[n].done: _need_done(i, n); return

## Somebody has asked something about an ordinary incident, and has his answer
func answered(i: Dictionary, id: String, option: String, by: String) -> void: if id == "how": BossOpSmall.answered(b, i, option, by)

# ================================================================== the line in the list
func _refresh(i: Dictionary) -> void:
	if b.ops.of(i) != null: b.ops.of(i).refresh(); return
	var k: Dictionary = i._k; i.next = k.next[mini(i.stage, k.next.size() - 1)] if i.stage < 3 else ""; i.known = real.facts(i) if not hidden(i) else found.known(real.facts(i))
	if i.owner != "" and not i.tasks.any(func(t): return t.who == i.owner and t.state in ["waits", "going", "working"]) and not i._needs.any(func(n): return n.task == -1 and not n.done): i.owner = ""
	var best := {}; for t in i.tasks: if t.state in ["working", "going", "waits"]: t.left_s = task_left(t); if best.is_empty() or ["working", "going", "waits"].find(t.state) < ["working", "going", "waits"].find(best.state): best = t
	var sv: Array = i.services.filter(func(s): return s.state in ["coming", "there", "working"])
	if i.owner == "" and not best.is_empty(): i.owner = best.who
	i.waits = "you"; i.gap = ""; i.line = ""
	if not best.is_empty():
		var n := b.staff.The(best.who); i.waits = ""
		match best.state:
			"working":
				var s: Array = b.clerk.says(best.who) if minds != null else ["", false]; i.status = "%s works, %s" % [n, s[0] if s[0] != "" else "until " + b.clock(b.time + said_left(best))]      # the time he gave, and not the one only the machine knows
				if best.job != 0 and b.w.job_state(best.job) == "asks": i.status = "%s waits for a gap to drive on" % n; i.waits = "runway"
			"going": i.status = "%s comes, there %s" % [n, b.clock(b.time + b.staff.p[best.who].left_s)]
			_: i.status = "Waits for %s, busy" % b.staff.the(best.who); i.waits = "person"
	elif i.owner != "": i.status = "%s takes over" % b.staff.The(i.owner); i.waits = ""
	elif not sv.is_empty() and not i._needs.any(func(nd): return not nd.done and nd.service == "" and nd.task == 0 and not nd.opt): i.status = are(sv[0].name, "is working", "are working") if sv[0].state == "working" else (are(sv[0].name, "is here", "are here") if sv[0].state == "there" else are(sv[0].name, "comes", "come") + ", here %s" % b.clock(b.time + sv[0].left_s)); i.waits = "outside"
	elif i._needs[0].done and i._eta > 0.0 and not i._landed: i.status = "All ready, it lands %s" % b.clock(b.time + i._eta); i.waits = "outside"
	elif i._handed != "": i.status = "%s has it" % b.staff.The(i._handed); i.waits = "person"
	elif i._hold < 0.5: i.status = "Held for now. Waits for you"
	else: i.status = "Waits for you"
	var gap := {}; for nd in i._needs: if not nd.done and not nd.opt and nd.task == 0 and nd.service == "" and (nd.after < 0 or i._needs[nd.after].done): gap = nd; break
	if not gap.is_empty() and i.waits != "you" and i._needs.size() > 1: i.gap = gap.text; i.waits = "you" if i._handed == "" else "person"; if i.waits == "you": i.status = "Missing: %s" % _who_word(gap) if b.lv.deputy else "Not enough people there"
	var red: bool = i.large or k.get("danger", false) or i.stage >= k.get("danger_at", 9); i.level = "danger" if red and not (i._safe and i.stage < 2) else ("held" if i.waits != "you" or i._hold <= 0.3 or i.trend != "worse" else "worse")
	if not i.asks.is_empty(): i.status = "%s asks you" % b.staff.The(i.asks[0].who)
	if b.lv.deputy and i.proposal.is_empty() and i.waits == "you" and not i._left_alone and b.time - i.t0 > 4.0:
		var w: String = i.told.who; var o := best_order(i, b.staff.p[w].skill if b.staff.p.has(w) else 0.7); if o != "": i.proposal = {"who": w, "text": propose(i, o), "order": o}
func propose(i: Dictionary, oid: String) -> String:
	if oid.begins_with("send:"): var p := oid.trim_prefix("send:"); return "I can go. %s." % b.up(b.span(b.staff.eta(p, i.place))) if p == i.told.who else "Send %s. %s away." % [b.staff.the(p), b.up(b.span(b.staff.eta(p, i.place)))]
	if oid == "ask:it": return "I'd ask %s first." % found.whom(i)
	return "I'd do this: %s." % b.low(order_label(i, oid))
## How it stands, in one sentence of the person who is there: "The tow bar is broken, gate 14. Until 17:20."
func report(i: Dictionary) -> String: return "%s, %s. %s." % [i.title, b.low(i.where), i.status] if i.get("sure", true) else "%s %s." % [i.told.text, i.status]
## What the boss knows it as: the thing itself once somebody has seen it, before that only the words of whoever called
func called(i: Dictionary) -> String: return i.title if i.get("sure", true) else "“%s”" % str(i.told.text)
## Who is still missing for it, in a word: "a technician"
func _who_word(nd: Dictionary) -> String: return SERVICE[nd.who][0].to_lower() if nd.role in ["service", "outside"] and SERVICE.has(nd.who) else BossStaff.ROLE_WORD.get(nd.role, "somebody")
## s until the next stage, as things are now
func until_worse(i: Dictionary) -> float:
	if b.ops.of(i) != null: return 5.0 if not i.asks.is_empty() else (60.0 if i.level == "danger" else 500.0)
	if i.stage >= 3: return 5.0 if i.waits == "you" else 400.0
	return ((i.stage + 1) * 0.25 - i.heat) / maxf(0.00004, i.get("_rate", 0.001))
func sort() -> void:
	if not b.lv.deputy:                                        # nobody tells him what comes first: what waits for him, the oldest on top, then what somebody is on
		for i in list: i._sort = float(i.t0) + (1.0e6 if i.waits != "you" else 0.0) + (1.0e8 if i.state == "after" else 0.0); i.pulse = i.large and i.waits == "you" and i.level == "danger"
		list.sort_custom(func(l, r): return l._sort < r._sort if l._sort != r._sort else l.id < r.id); return
	for i in list: i._sort = until_worse(i) * (0.12 if i.level == "danger" else 1.0) * (1.0 if i.waits == "you" else 2.5) + (600.0 if i.state == "after" else 0.0); i.pulse = false
	list.sort_custom(func(l, r): return l._sort < r._sort if absf(l._sort - r._sort) > 12.0 else l.id < r.id)
	if not list.is_empty() and list[0].waits == "you" and list[0].level in ["danger", "worse"]: list[0].pulse = true

# ================================================================== it is over
func check_close(i: Dictionary) -> void:
	if i.state == "open" and not i._needs.any(func(o): return not o.done and not o.opt) and real.may_close(i): _close(i, "")
func _close(i: Dictionary, how: String) -> void:
	if i.state == "closed": return
	if found != null: found.closes(i)
	if minds != null: minds.ended(i)
	i.state = "closed"; list.erase(i); i.t1 = b.time; i.pulse = false; i.level = "after"
	for t in i.tasks: if t.state in ["waits", "going", "working"]: t.left = 0.0; _free(t)
	b.ops.drop(i); real.close(i); i._fx.clear()
	var w: int = i._worst; i.outcome = ["It was over before anybody outside noticed.", "Settled before it cost much.", "It got serious, then it was settled.", "It got out of hand. We have it back now."][w] if not i.has("story_end") else i.story_end
	if i._k.left != "" and i.leaves.is_empty() and (w >= 1 or i.large): i.leaves.append(i._k.left); b.upkeep.wear(i.system, 6.0 + 5.0 * w)
	b.after.settle(i)
	if w <= 1: for f in i._k.hurt: b.day.good(f, 0.5 if w == 1 else 1.0, i.title)
	_tell(i, i.owner if not i.has("story_end") else "", i.outcome); i.status = how; done.append(i); if done.size() > 300: by_id.erase(done.pop_front().id)
	b.closed.emit(i); b.happened("closed", "%s: %s" % [i.title, i.outcome], i.place, "good" if w <= 2 else "warn", i.id); b.touch("incidents")
	var v := minds.closed(i, i.ending == "good" and i.get("end", "clean") == "clean") if minds != null else {}
	if not v.is_empty():                                                           # one of you two was right
		_tell(i, v.who, v.text); if minds.may_say(i): b.say(v.who, v.text, "radio")
		return
	if i.has("words"): _tell(i, i.words[0], i.words[1]); if not i.quiet and minds.may_say(i): b.say(i.words[0], i.words[1], "radio"); return      # that it is only patched one has to hear
	if i.has("story_end") or i._x.has("heard") or i._x.has("own") or i.quiet or not i.large and w < 2 and not _just_ordered(i): return      # small work ends without a word: it goes from the screen and stands in the book
	var who: String = i.owner if b.staff.p.has(i.owner) else i.told.who; b.say(who, b.voice.of(who, {"good": "done", "slow": "slow", "bad": "bad"}[i.ending], "That's done."), "radio")

# ================================================================== large ones, by hand
func alarm(level: int) -> Dictionary: return b.desk.alarm(level)
func reopen(pair: String, how := "quick look", sure := false) -> Dictionary: return b.runways.reopen(pair, how, sure)
func minute() -> void: _curve.append({"t": b.time, "open": for_boss().size(), "alone": list.size() - for_boss().size(), "orders": _given}); _given = 0
