class_name BossFound
extends RefCounted
## Who has found out what is really wrong. An incident may begin as a sign (boss/truths.gd): "The server hall gets warm". What is behind it is known
## here and to nobody else. You find out by asking somebody who hears or sees a part of it, by reading a gauge, by switching something and watching
## the needle, or by sending somebody, who always finds out. Every clue only says what it says; the causes that do not go with it drop out, and when
## one is left the last one who gave a clue says so. Until then title(), clues() and buttons() are the same whatever the cause is.
## Plain data with times. boss/incidents.gd asks hides() when it starts one: about every eighth one that comes to the boss begins as a sign, three to five in 40 minutes: there are six signs, and each one comes once in SAME_SIGN so that nobody says the same words again. Until somebody has found out, the incident wears the sign (veil): title, place, team and
## what it takes are the sign's, the orders are a question, the things to try and the one that always helps. Then it is what it is (lift). cfg "boss_causes": false is the evening without all of it.

signal found(case_id, cause, who, how)

const ASK_S := 10.0                      ## s: what each way costs
const READ_S := 4.0
const AUTO := 320.0                      ## s for which nothing changes over by itself: otherwise a machine solves it while one still asks
const NEAR := 150.0                      ## s after a clue, and after it has been found, in which it grows more slowly: whoever is after it looks after it meanwhile, and whoever knows what it is knows what to keep an eye on
const AGAIN := 60.0                      ## s until reading the same needle once more can say something new

var b: BossBrain
var cases := {}                          ## incident id -> {id, sign, cause, t0, ref, left [causes], clues [{t, how, key, text, who, out}], used {try: "yes"|"no"}, by, how, t}

func _init(brain: BossBrain) -> void: b = brain

# ================================================================== in the evening
## What everybody sees from the window, or what does not show this sign when it begins, is said at once
const PLAIN := ["power_line", "transformer_hot"]
const SAME_SIGN := 5400.0                ## s until the same words may come again
const WARM := 25.5                       ## nobody says that the hall gets warm before it does
## Who looks, and how long it takes
const LOOK := {"warm": ["tech", 25.0], "radar": ["tech", 35.0], "generator": ["tech", 25.0], "mute": ["tech", 30.0], "winds": ["electric", 30.0], "brakes": ["airfield", 40.0]}
const THING := {"warm": "the server hall", "radar": "the radar", "generator": "the power", "mute": "the radios", "winds": "the wind", "brakes": "the runway"}
const NEXT := {"warm": ["The computers slow down.", "They get too hot.", "They switch themselves off."], "radar": ["Approach sees old positions.", "Planes must be kept far apart.", "Planes get too close."], "generator": ["The generator burns fuel.", "It gets hot.", "Only the batteries are left."],
	"mute": ["Planes go around.", "Nobody hears the tower.", "Planes get too close."], "winds": ["Pilots get wrong numbers.", "Planes land long.", "One runs off the end."], "brakes": ["Planes slide.", "One needs the whole runway.", "One slides off."]}
## The order that helps whatever it is has an answer, too
const HELPED := {"help:spares": "The spare ones are off. That's less heat, and nothing to fall back on.", "help:spacing": "I'll keep them further apart.", "help:lights": "It's darker out there now. But the fuel lasts longer.", "help:spare_radios": "All desks on the spare radios. We sound like tin cans, but they hear us.", "help:both_winds": "I read them both. They can choose.", "help:braking": "I tell every crew before they come in."}
## cause -> [what one concludes from the desk, what whoever stands in front of it says]
const IT := {
	"pump_stops": ["That'll be the pump.", "It's the pump. It stands still, and it's hot."], "chiller_trips": ["That'll be the chiller.", "It's the chiller. There's a red light on it."], "water_leak": ["Then we've got a leak.", "A pipe's leaking, and the pressure's going down with it."],
	"water_air": ["That's air in the pipes.", "There's air in the pipes. You can hear it gurgle."], "water_filter": ["Then it's the filter.", "It's the filter. It's black with dirt."], "cooling_fails": ["Then it's the cooling unit itself.", "The water's fine. It's the cooling unit, it has switched itself off."],
	"radar_motor": ["That'll be the motor.", "It's the motor up on the mast. It doesn't turn."], "radar_ice": ["That's ice on the aerial.", "There's ice on the aerial, as thick as my hand."], "radar_down": ["Then it's the computers.", "The aerial's fine. Both radar computers hang."], "radar_head": ["Then it's the big radar itself.", "It's not the motor. The big radar itself is dead."],
	"fibre_cut": ["That'll be the cable.", "There's no light in the cable. Somebody has cut it."], "line_fails": ["Then it's our switch.", "It's the change-over switch. It's stuck, and one line is dead."], "power_cut": ["Then it's the town, not us.", "Both lines are dead. It's the town, not us."],
	"tx_stuck": ["Then one of the transmitters is stuck.", "One transmitter's stuck. It sends and sends."], "aerial_wet": ["That'll be the aerial.", "There's water in the plug of the aerial."], "radio_down": ["Then it's the main radios.", "The main radios are dead, the whole rack."],
	"mast_stuck": ["Then that mast is stuck.", "It's the mast. It hardly moves when I push it."], "wind_sensor": ["Then that mast is stuck.", "It's the wind meter out here. It's stuck."], "wind_turned": ["Then the wind has really turned.", "The mast's fine. The wind has turned round."],
	"drain": ["Then there's water standing on it.", "There's a lake on it. The drain's full of leaves."], "frost": ["That's ice.", "It's ice. You don't see it, you only feel it."],
}
const NOT_MINE := {"electric": "%s has to do that.", "outside": "The company has to mend that.", "service": "The firm has to mend that.", "snow": "That's one for the snow team.", "turn": "We have to use the runways the other way round.", "tech": "That needs a technician.", "airfield": "That's one for %s."}
## system -> its needles, for whoever opens it on the Systems screen
const ON := {"water": ["water_flow", "water_bar", "water_c"], "radar_head": ["aerial_turns", "radar_power"], "lines": ["town_lines"], "mains": ["town_lines"], "grid": ["airfield_volts"], "transformer": ["transformer_c"], "radio_main": ["radio_out"], "aerials": ["radio_back"], "wind": ["wind_moves", "wind_next"], "runway_n": ["ground_c", "water_mm"], "runway_s": ["ground_c", "water_mm"], "drains": ["water_mm"]}

var last := {}                           ## sign -> when it began last
var ahead: Array = []                    ## [{kind, x, t}] broken already, and nobody has noticed anything yet

## Does this one begin as a sign? simple: one of the small ones that somebody does alone
func hides(kind: String, from: Array, simple: bool) -> bool:
	return not simple and from.is_empty() and not b.lesson.on and BossTruths.sign_of(kind) != "" and not kind in PLAIN and not b.mute and not BossKinds.K[kind].get("large", false)
## Broken for real, but the hall is not warm yet: true = it is told when it is
func early(kind: String, i: Dictionary) -> bool:
	if BossTruths.sign_of(kind) != "warm" or b.time - float(last.get("warm", -9e9)) < SAME_SIGN or b.w.bld.rack_temp >= WARM: return false
	ahead.append({"kind": kind, "x": i._x, "t": b.time}); return true
func _notice() -> void:
	for a: Dictionary in ahead.duplicate():
		if b.w.bld.rack_temp < WARM and b.time - a.t < 200.0: continue
		ahead.erase(a); if b.w.works.active.get(a.kind, a.x) == a.x and not b.incidents.running(a.kind): b.incidents.start(a.kind, {}, [], "", {"x": a.x})
## The incident puts on the sign, when there may be one
func meet(i: Dictionary) -> void:
	if b.mute:
		if open(i.id): veil(i)
	elif may(i.kind) and b.time - float(last.get(_sign(i.kind), -9e9)) > SAME_SIGN: begin(i.id, i.kind, i.ref); last[cases[i.id].sign] = b.time; veil(i)
func veil(i: Dictionary) -> void:
	var n: String = cases[i.id].sign; var s: Dictionary = BossTruths.SIGN[n]; i._sys = i.system
	i._k = BossKinds.K[i.kind].merged({"t": s.t, "say": s.say, "at": s.at, "place": s.place, "team": s.team, "sys": s.sys, "next": NEXT[n], "why": [""]}, true)
	i.title = s.t; i.where = s.at; i.place = s.place; i.team = s.team; i.system = s.sys; i.cause = ""; i.sure = true; i.bogus = false; i.end = "clean"; i.snagged = true      # one surprise for each incident is enough
	i._needs = [b.incidents.need([LOOK[n][0], LOOK[n][1], "Look what it is"])]; i._ways = _ways(i); b.incidents._words(i)
func _ways(i: Dictionary) -> Array:
	var c: Dictionary = cases[i.id]; var h: Dictionary = BossTruths.SIGN[c.sign].helps; var o := []
	var q := question(i.id); if not q.is_empty(): o.append({"id": "ask:it", "label": "Ask %s: %s" % [_whom(q.who), q.q], "note": ""})
	for x: Dictionary in buttons(i.id):
		var w := {"id": x.id, "label": x.label, "note": x.note}; if x.help: w.merge({"hold": h.hold, "fx": h.fx} if h.has("fx") else {"hold": h.hold})
		o.append(w)
	return o
## Whom one asks, by name
func _asked(i: Dictionary) -> String:
	var w: String = BossTruths.SIGN[cases[i.id].sign].ask.who; if b.staff.seat.has(w): return b.staff.seat[w] if b.staff.p.has(b.staff.seat[w]) else i.told.get("who", "liaison")
	if w == "tech": for p: String in ["bea", "olav"]: if b.staff.p.has(p) and not b.staff.p[p].state in ["away", "aside"] and (b.staff.p[p].task.is_empty() or b.staff.p["olav" if p == "bea" else "bea"].state in ["away", "aside"]): return p
	return "pilot" if w == "pilot" else (w if b.staff.p.has(w) else str(i.told.get("who", "liaison")))
func whom(i: Dictionary) -> String: return _whom(BossTruths.SIGN[cases[i.id].sign].ask.who)
func _whom(w: String) -> String: return {"tech": "the technicians", "APP": "Approach", "TWR": "the tower", "pilot": "the last crew", "ops1": b.staff.the("ops1") if b.staff.p.has("ops1") else "the airfield"}.get(w, "them")
## Whoever notices the sign: it is on his glass, in his ear or under his feet
func teller(i: Dictionary) -> String:
	var n: String = cases[i.id].sign
	if n in ["warm", "generator"]: for free: bool in [true, false]: for p: String in ["olav", "bea"]: if b.staff.p.has(p) and not b.staff.p[p].state in ["away", "aside"] and (not free or b.staff.p[p].task.is_empty()): return p
	if n == "warm": return "liaison"
	var d: String = "APP" if n == "radar" else "TWR"; var s: String = b.staff.seat.get(d, ""); return s if b.staff.p.has(s) else "liaison"
func thing(id: int) -> String: return THING[cases[id].sign] if open(id) else ""
## What the numbers beside it may say: only what does not name it
func known(l: Array) -> Array: return l.filter(func(s: String) -> bool: return BossClerk.GAUGE.any(func(g: String) -> bool: return s.begins_with(g)))

# ------------------------------------------------------------------ what the boss orders while nobody knows
func order(i: Dictionary, w: Dictionary) -> Dictionary:
	var id := str(w.id); var what := id.get_slice(":", 1); var who: String = i.told.who; i._used[id] = "yes"
	if id == "ask:it":
		var p := _asked(i); var crew := p == "pilot"; if crew: p = who
		var r := ask(i.id, p); var t: String = ("The last crew says: " + b.low(r.text) if crew else str(r.text)); b.book.fact(BossClerk.key(i), t, p, "heard" if crew else "told", "reported"); return b.yes(t, p)
	if id.begins_with("help:"):
		attempt(i.id, id, who); i._hold = minf(i._hold, w.hold); if w.has("fx"): i._fx.append(w.fx)
		return b.yes(HELPED[id], who)
	BossTruths.act(b, what, cases[i.id].ref); i._used[id] = "going"; i._wait.append({"t": b.time + BossTruths.TRY[what].s, "w": w}); return b.yes(BossTruths.TRY[what].go, who)      # what comes of it he says when the needle has had its time
## What somebody sensible does next: one question, what can only be this one, somebody who looks, and when it gets bad what always helps
func best(i: Dictionary, skill: float) -> String:
	var c: Dictionary = cases[i.id]; var ok := func(id: String) -> bool: return i._ways.any(func(w: Dictionary) -> bool: return w.id == id and b.incidents.way_ok(i, w) == "")
	if ok.call("ask:it") and b.rng.randf() < skill: return "ask:it"
	for w: Dictionary in i._ways:
		if str(w.id).begins_with("try:") and ok.call(w.id) and not c.left.is_empty() and c.left.all(func(k: String) -> bool: return k in BossTruths.TRY[str(w.id).get_slice(":", 1)].good): return w.id
	if i.stage >= 1 and b.rng.randf() < skill: for w: Dictionary in i._ways: if str(w.id).begins_with("help:") and ok.call(w.id): return w.id
	var l := b.incidents.who_can(i.id); return "send:" + l[0].id if not l.is_empty() else ""
## The needle has had its time: what he switched did something, or it did not
func came(i: Dictionary, w: Dictionary) -> void:
	var what := str(w.id).get_slice(":", 1); var who: String = i.told.who; var good: bool = cases[i.id].cause in BossTruths.TRY[what].good; i._used[w.id] = "yes" if good else "failed"
	if not open(i.id): return                     # somebody has found it meanwhile
	var r := attempt(i.id, what, who, false); b.incidents._tell(i, who, r.text); b.book.fact(BossClerk.key(i), r.text, who, "gauge", "confirmed")
	b.say(who, r.text if r.ends or not r.found else r.text + " " + IT[i.kind][0], "radio")
	if not r.ends: i._hold = minf(i._hold, 0.4 if r.works else 1.0)
	else:
		var k: Dictionary = BossKinds.K[i.kind]
		for v: Dictionary in k.ways: if v.get("hold", 1.0) == 0.0 and v.get("debt", "") != "" and not b.incidents.real.fixed(i): b.upkeep.owe(v.debt, i.kind, k.left if k.left != "" else i.title, i); i.leaves.append(k.left); break
		i._x.heard = ""; b.incidents._close(i, BossTruths.TRY[what].label)
## He stands in front of it and has looked. He mends it if it is his work, else he says whose it is
func finds(i: Dictionary, t: Dictionary) -> void:
	var at: String = i.place; looked(i.id, t.who); var text: String = IT[i.kind][1]; var role: String = i._needs[0].role; var mine: bool = b.staff.able(role).has(t.who) if not role in ["desk", "helper", "turn", "talk"] else false
	if not mine: var q: String = NOT_MINE.get(role, ""); var e: String = {"electric": "electric", "airfield": "ops1"}.get(role, ""); if q != "": text += " " + (q % b.staff.The(e) if "%s" in q else q)
	b.incidents._tell(i, t.who, text); b.book.fact(BossClerk.key(i), text, t.who, "seen", "confirmed"); b.clerk.renew(i, t, "Found it")
	if mine: _on(i, t, at)
	else: b.incidents._free(t); i.owner = ""
	if not i.quiet: b.say(t.who, text, "radio")
## From looking to mending: the same person, the same incident, and perhaps somewhere else
func _on(i: Dictionary, t: Dictionary, at := "") -> void:
	var n: Dictionary = i._needs[0]; n.task = t.id; t.need = 0; t.text = n.text; t.work = n.work; t.left = n.left; i.owner = t.who
	if at == i.place and n.job == "": b.staff.p[t.who].doing = t.text; b.touch("staff")      # he stands in front of it already
	else: b.incidents.start_task(t)
## Everything is called what it is
func lift(i: Dictionary) -> void:
	var k: Dictionary = BossKinds.K[i.kind]; var was: Dictionary = i._needs[0]; i._k = k; i.title = k.t; i.where = k.at; i.place = k.place; i.team = k.team; i.system = i._sys; i.cause = k.why[b.rng_say.randi() % k.why.size()]; i.proposal = {}
	b.incidents._words(i); if b.staff.p.has(cases[i.id].by) and cases[i.id].how == "looked": i.told.who = cases[i.id].by
	else: i.told.who = b.incidents.teller(i)      # from now on whoever has to do with the thing itself tells how it goes on
	if b.incidents.minds != null and b.staff.p.has(i.told.who): b.incidents.minds.learned(i.told.who, i, "seen" if cases[i.id].how == "looked" else "told", 1)
	i._needs = k.needs.map(b.incidents.need); for n: Dictionary in i._needs: n.left *= 1.0 + 0.2 * i.stage; n.work = n.left
	i._ways = k.ways.duplicate(); if i.get("_ends", false): for n: Dictionary in i._needs: n.done = true
	if i.get("_ends", false): return
	for t: Dictionary in i.tasks:
		if t.need != 0 or not t.state in ["waits", "going"]: continue
		if not b.staff.able(i._needs[0].role).has(t.who): b.incidents._free(t); continue
		if t.state == "waits": i._needs[0].task = t.id; t.text = i._needs[0].text; t.work = i._needs[0].work; t.left = i._needs[0].left
		else: b.clerk.renew(i, t, ""); _on(i, t)
	was.task = 0; b.touch("incidents"); b.incidents._refresh(i)
## It ends before anybody has found out: a switch, a colleague, the town. What it was one sees by what has helped
func closes(i: Dictionary) -> void:
	if not open(i.id): return
	for x: Dictionary in i._wait: if str(x.w.id).begins_with("try:") and cases[i.id].cause in BossTruths.TRY[str(x.w.id).get_slice(":", 1)].good: i._x.heard = ""; b.say(i.told.who, BossTruths.TRY[str(x.w.id).get_slice(":", 1)].yes, "radio"); break
	i._ends = true; told(i.id, i.owner if i.owner != "" else i.told.who, "tried")

# ------------------------------------------------------------------ the Systems screen: whoever opens a system there reads its needles
## The boss has opened it
func glance(sys: String) -> void:
	for id: int in cases.keys():
		if not open(id) or b.incidents.get_one(id).is_empty(): continue
		for g: String in ON.get(sys, []): if g in gauges(id) and open(id): read(id, g)
		if open(id) and not ON.has(sys) and b.incidents.get_one(id)._sys == sys: told(id, "", "gauge")
		if not open(id): var i := b.incidents.get_one(id); b.incidents._tell(i, "", "The panel shows it: %s." % b.low(BossKinds.K[i.kind].t)); b.touch("incidents")
## A system with a needle nobody has read yet, "" = there is none left
func unread(id: int) -> String:
	if open(id): for g: String in gauges(id): if not cases[id].clues.any(func(x: Dictionary) -> bool: return x.key == g): for y: String in ON: if g in ON[y]: return y
	return ""
## Does this system belong to something nobody has explained yet? Then the list only says that it is not right; what its needles say one reads when one opens it
func covers(sys: String) -> bool:
	return cases.values().any(func(c: Dictionary) -> bool: return c.by == "" and BossTruths.SIGN[c.sign].causes.any(func(k: String) -> bool: return BossTruths.kind(k).get("sys", "") == sys or sys in _of(c.sign)))
func _of(s: String) -> Array: return ON.keys().filter(func(y: String) -> bool: return ON[y].any(func(g: String) -> bool: return g in BossTruths.SIGN[s].gauges))
## What its needles say now, the ones that are off first. "" until the boss has opened it
func needles(sys: String) -> String:
	var o := []
	for id: int in cases:
		if not open(id): continue
		for g: String in ON.get(sys, []):
			if not cases[id].clues.any(func(x: Dictionary) -> bool: return x.key == g): continue
			var r := BossTruths.read(b, g, cases[id].ref); if r.band in ["ok", "same", "both", "moves"]: o.append(r.text)
			else: o.push_front(r.text)
	return " ".join(PackedStringArray(o))

# ------------------------------------------------------------------ it begins
## May this incident begin as a sign? Not when the deep emergency with the same words is running, and not twice at once.
func may(kind: String) -> bool:
	var s := _sign(kind); if s == "" or cases.values().any(func(c): return c.sign == s and c.by == ""): return false
	var st: String = BossTruths.SIGN[s].story; return st == "" or not b.incidents.running(st)
## A cut cable shows itself by what has gone dark: the radar picture, or the radios. When it is neither of them, everybody sees at once what it is
func _sign(kind: String) -> String:
	if kind != "fibre_cut": return BossTruths.sign_of(kind)
	return "radar" if not b.w.works.fibre.up("radar") else ("mute" if not b.w.works.fibre.up("radio") else "")
func begin(id: int, kind: String, ref := {}) -> Dictionary:
	var s := _sign(kind); if s == "": return {}
	var r := {}; for q in ["pair", "end", "desk", "stand"]: r[q] = String(ref.get(q, ""))
	cases[id] = {"id": id, "sign": s, "cause": BossTruths.SAME.get(kind, kind), "kind": kind, "t0": b.time, "ref": r, "left": BossTruths.SIGN[s].causes.duplicate(), "clues": [], "used": {}, "by": "", "how": "", "t": -1.0}; return cases[id]
func forget(id: int) -> void: cases.erase(id)
func has(id: int) -> bool: return cases.has(id)
func open(id: int) -> bool: return cases.has(id) and cases[id].by == ""
## Somebody is on to it: he has asked, a needle has ruled something out, or a switch has. A switch thrown at random that says nothing does not count
func near(id: int) -> bool: return cases.has(id) and (cases[id].by != "" and b.time - cases[id].t < NEAR or open(id) and cases[id].clues.any(func(x: Dictionary) -> bool: return b.time - x.t < NEAR and not x.out.is_empty()))

## While somebody looks for it, the automatic side of the machines waits (systems/machines: pumps, chillers, the aerials, the radio link)
func tick(_dt: float) -> void:
	if not ahead.is_empty(): _notice()
	var k: TowerWorks = b.w.works; if k == null or ahead.is_empty() and not cases.values().any(func(c: Dictionary) -> bool: return c.by == "" and b.time - c.t0 < AUTO): return
	for p: MachinePart.Pair in [k.water.pumps, k.water.chillers, k.radar.motors, k.radar.channels, k.radar.dryers]: p.lost = 0.0
	k.radio._deaf = 0.0; k.fibre._dark_t = 0.0

# ------------------------------------------------------------------ what one may know
## The title on every screen: the sign, and the cause only when somebody has found it
func title(id: int) -> String:
	var c: Dictionary = cases.get(id, {}); if c.is_empty(): return ""
	return String(BossTruths.SIGN[c.sign].t if c.by == "" else BossTruths.kind(c.kind).t)
func says(id: int, stage: int) -> String:
	var c: Dictionary = cases.get(id, {}); if c.is_empty(): return ""
	var l: Array = BossTruths.SIGN[c.sign].say if c.by == "" else BossTruths.kind(c.kind).say; return l[mini(stage, l.size() - 1)]
## [{t, how "asked"|"gauge"|"tried"|"looked", key, text, who}] oldest first
func clues(id: int) -> Array: return cases[id].clues.map(func(x): return {"t": x.t, "how": x.how, "key": x.key, "text": x.text, "who": x.who}) if cases.has(id) else []
func gauges(id: int) -> Array: return BossTruths.SIGN[cases[id].sign].gauges if cases.has(id) else []
## What can be ordered while nobody knows: the order that always helps, and the things one can try. [{id, label, note, help}]
func buttons(id: int) -> Array:
	var c: Dictionary = cases.get(id, {}); var o := []; if c.is_empty(): return o
	var h: Dictionary = BossTruths.SIGN[c.sign].helps; if not c.used.has(h.id): o.append({"id": h.id, "label": h.label, "note": h.note, "help": true})
	if c.by == "": for t: String in BossTruths.SIGN[c.sign].tries: if not c.used.has(t): o.append({"id": "try:" + t, "label": BossTruths.TRY[t].label, "note": "", "help": false})
	return o
func question(id: int) -> Dictionary:
	var c: Dictionary = cases.get(id, {}); if c.is_empty() or c.by != "" or c.clues.any(func(x): return x.how == "asked"): return {}
	var a: Dictionary = BossTruths.SIGN[c.sign].ask; return {"who": a.who, "q": a.q}

# ------------------------------------------------------------------ the four ways. Each gives back what was said: {text, s, found}
func ask(id: int, who := "") -> Dictionary:
	if question(id).is_empty(): return {}
	var c: Dictionary = cases[id]; var a: Dictionary = BossTruths.SIGN[c.sign].ask; var t: String = a.a[c.cause]
	return _clue(c, "asked", "ask", t, who, c.left.filter(func(x): return a.a[x] == t), ASK_S, false)
func read(id: int, gauge: String, who := "") -> Dictionary:
	if not cases.has(id) or not gauge in gauges(id): return {}
	var c: Dictionary = cases[id]; var r := BossTruths.read(b, gauge, c.ref); var age: float = b.time - c.t0
	for x in c.clues: if x.key == gauge and x.band == r.band and (b.time - x.t < AGAIN or x.sure): return {"text": r.text, "s": READ_S, "found": false, "band": r.band}
	var o := _clue(c, "gauge", gauge, r.text, who, c.left.filter(func(x): return BossTruths.fits(c.sign, x, gauge, r.band, age)), READ_S, BossTruths.SIGN[c.sign].causes.any(func(x): return not BossTruths.fits(c.sign, x, gauge, r.band, age))); o.band = r.band
	c.clues[-1].band = r.band; c.clues[-1].sure = age >= BossTruths.SETTLE; return o
## Switches it for real. What it says comes when the needle has had its time: the caller waits s seconds and says the text then
## act: false when it has been switched already (order, came)
func attempt(id: int, what: String, who := "", act := true) -> Dictionary:
	var c: Dictionary = cases.get(id, {}); if c.is_empty() or c.used.has(what): return {}
	var h: Dictionary = BossTruths.SIGN[c.sign].helps
	if what == h.id: BossTruths.act(b, what, c.ref); c.used[what] = "yes"; return {"text": "", "s": 5.0, "found": false, "help": true, "hold": h.hold}
	if not what in BossTruths.SIGN[c.sign].tries: return {}
	var t: Dictionary = BossTruths.TRY[what]; var good: bool = c.cause in t.good; if act: BossTruths.act(b, what, c.ref)
	c.used[what] = "yes" if good else "no"
	var o := _clue(c, "tried", what, t.yes if good else t.no, who, c.left.filter(func(x): return (x in t.good) == good), t.s, good); o.works = good; o.ends = c.cause in t.ends; return o
## Whoever goes there and looks always finds out
func looked(id: int, who: String) -> Dictionary:
	var c: Dictionary = cases.get(id, {}); if c.is_empty() or c.by != "": return {}
	return _clue(c, "looked", "look", String(BossTruths.kind(c.kind).t) + ".", who, [c.cause], 0.0)
## Something else gave it away: a story, a repair, somebody who walked past
func told(id: int, who: String, how := "looked") -> void: if open(id): _found(cases[id], who, how)

func _clue(c: Dictionary, how: String, key: String, text: String, who: String, left: Array, s: float, tells := true) -> Dictionary:
	var was: String = c.by; var out: Array = c.left.filter(func(x): return not x in left)
	c.clues.append({"t": b.time, "how": how, "key": key, "text": text, "who": who, "out": out, "band": "", "sure": true}); if c.clues.size() > 24: c.clues.pop_front()
	if left.has(c.cause): c.left = left      # a broken gauge must not make the truth impossible
	if c.by == "" and c.left.size() == 1 and (tells or not out.is_empty() and how != "asked"): _found(c, who, how)      # tells: this clue itself says something. An answer is only an answer: what follows from it he has to see for himself
	return {"text": text, "s": s, "found": was == "" and c.by != ""}
func _found(c: Dictionary, who: String, how: String) -> void:
	c.left = [c.cause]; c.by = who if who != "" else "you"; c.how = how; c.t = b.time; found.emit(c.id, c.cause, c.by, how)
	if b.incidents != null and b.incidents.found == self: var i := b.incidents.get_one(c.id); if not i.is_empty(): lift(i)

# ------------------------------------------------------------------ an evening that is left and opened again
func save() -> Dictionary: return {"cases": cases.values().map(func(c): return c.duplicate(true)), "last": last.duplicate()}
## ids: old incident number -> new one, when they have changed. shift is added to every time
func lay(d: Dictionary, shift := 0.0, ids := {}) -> void:
	cases.clear(); last.clear(); for n: Variant in Keep.fit({}, d.get("last")): if BossTruths.SIGN.has(n) and (d.last[n] is float or d.last[n] is int): last[n] = float(d.last[n]) + shift
	if not d.get("cases") is Array: return
	for x in d.cases:
		if not x is Dictionary or not BossTruths.SIGN.has(x.get("sign", "")) or not x.get("cause", "") in BossTruths.SIGN[x.sign].causes: continue
		var c: Dictionary = Keep.fit({"id": 0, "sign": "", "cause": "", "kind": "", "t0": 0.0, "ref": {"pair": "", "end": "", "desk": "", "stand": ""}, "left": [], "clues": [], "used": {}, "by": "", "how": "", "t": -1.0}, x)
		if BossTruths.kind(c.kind).is_empty(): c.kind = c.cause
		c.id = int(ids.get(c.id, c.id)); c.t0 += shift; if c.t >= 0.0: c.t += shift
		c.left = c.left.filter(func(q): return q in BossTruths.SIGN[c.sign].causes); if not c.left.has(c.cause): c.left.append(c.cause)
		c.clues = c.clues.filter(func(q): return q is Dictionary).map(func(q): return Keep.fit({"t": 0.0, "how": "", "key": "", "text": "", "who": "", "out": [], "band": "", "sure": true}, q)); for q in c.clues: q.t += shift
		cases[c.id] = c
