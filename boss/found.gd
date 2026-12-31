class_name BossFound
extends RefCounted
## Who has found out what is really wrong. An incident may begin as a sign (boss/truths.gd): "The server hall gets warm". What is behind it is known
## here and to nobody else. You find out by asking somebody who hears or sees a part of it, by reading a gauge, by switching something and watching
## the needle, or by sending somebody, who always finds out. Every clue only says what it says; the causes that do not go with it drop out, and when
## one is left the last one who gave a clue says so. Until then title(), clues() and buttons() are the same whatever the cause is.
## Plain data with times. Not switched on in the game yet: incidents.gd will ask begin() when it starts one.

signal found(case_id, cause, who, how)

const ASK_S := 10.0                      ## s: what each way costs
const READ_S := 4.0
const AUTO := 320.0                      ## s for which nothing changes over by itself: otherwise a machine solves it while one still asks
const AGAIN := 60.0                      ## s until reading the same needle once more can say something new

var b: BossBrain
var cases := {}                          ## incident id -> {id, sign, cause, t0, ref, left [causes], clues [{t, how, key, text, who, out}], used {try: "yes"|"no"}, by, how, t}

func _init(brain: BossBrain) -> void: b = brain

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

## While somebody looks for it, the automatic side of the machines waits (systems/machines: pumps, chillers, the aerials, the radio link)
func tick(_dt: float) -> void:
	var k: TowerWorks = b.w.works; if k == null or not cases.values().any(func(c: Dictionary) -> bool: return c.by == "" and b.time - c.t0 < AUTO): return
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
	return _clue(c, "asked", "ask", t, who, c.left.filter(func(x): return a.a[x] == t), ASK_S)
func read(id: int, gauge: String, who := "") -> Dictionary:
	if not cases.has(id) or not gauge in gauges(id): return {}
	var c: Dictionary = cases[id]; var r := BossTruths.read(b, gauge, c.ref); var age: float = b.time - c.t0
	for x in c.clues: if x.key == gauge and x.band == r.band and (b.time - x.t < AGAIN or x.sure): return {"text": r.text, "s": READ_S, "found": false, "band": r.band}
	var o := _clue(c, "gauge", gauge, r.text, who, c.left.filter(func(x): return BossTruths.fits(c.sign, x, gauge, r.band, age)), READ_S); o.band = r.band
	c.clues[-1].band = r.band; c.clues[-1].sure = age >= BossTruths.SETTLE; return o
## Switches it for real. What it says comes when the needle has had its time: the caller waits s seconds and says the text then
func attempt(id: int, what: String, who := "") -> Dictionary:
	var c: Dictionary = cases.get(id, {}); if c.is_empty() or c.used.has(what): return {}
	var h: Dictionary = BossTruths.SIGN[c.sign].helps
	if what == h.id: BossTruths.act(b, what, c.ref); c.used[what] = "yes"; return {"text": "", "s": 5.0, "found": false, "help": true, "hold": h.hold}
	if not what in BossTruths.SIGN[c.sign].tries: return {}
	var t: Dictionary = BossTruths.TRY[what]; var good: bool = c.cause in t.good; BossTruths.act(b, what, c.ref); c.used[what] = "yes" if good else "no"
	var o := _clue(c, "tried", what, t.yes if good else t.no, who, c.left.filter(func(x): return (x in t.good) == good), t.s); o.works = good; o.ends = c.cause in t.ends; return o
## Whoever goes there and looks always finds out
func looked(id: int, who: String) -> Dictionary:
	var c: Dictionary = cases.get(id, {}); if c.is_empty() or c.by != "": return {}
	return _clue(c, "looked", "look", String(BossTruths.kind(c.kind).t) + ".", who, [c.cause], 0.0)
## Something else gave it away: a story, a repair, somebody who walked past
func told(id: int, who: String, how := "looked") -> void: if open(id): _found(cases[id], who, how)

func _clue(c: Dictionary, how: String, key: String, text: String, who: String, left: Array, s: float) -> Dictionary:
	var was: String = c.by; var out: Array = c.left.filter(func(x): return not x in left)
	c.clues.append({"t": b.time, "how": how, "key": key, "text": text, "who": who, "out": out, "band": "", "sure": true}); if c.clues.size() > 24: c.clues.pop_front()
	if left.has(c.cause): c.left = left      # a broken gauge must not make the truth impossible
	if c.by == "" and c.left.size() == 1: _found(c, who, how)
	return {"text": text, "s": s, "found": was == "" and c.by != ""}
func _found(c: Dictionary, who: String, how: String) -> void:
	c.left = [c.cause]; c.by = who if who != "" else "you"; c.how = how; c.t = b.time; found.emit(c.id, c.cause, c.by, how)

# ------------------------------------------------------------------ an evening that is left and opened again
func save() -> Dictionary: return {"cases": cases.values().map(func(c): return c.duplicate(true))}
## ids: old incident number -> new one, when they have changed. shift is added to every time
func lay(d: Dictionary, shift := 0.0, ids := {}) -> void:
	cases.clear(); if not d.get("cases") is Array: return
	for x in d.cases:
		if not x is Dictionary or not BossTruths.SIGN.has(x.get("sign", "")) or not x.get("cause", "") in BossTruths.SIGN[x.sign].causes: continue
		var c: Dictionary = Keep.fit({"id": 0, "sign": "", "cause": "", "kind": "", "t0": 0.0, "ref": {"pair": "", "end": "", "desk": "", "stand": ""}, "left": [], "clues": [], "used": {}, "by": "", "how": "", "t": -1.0}, x)
		if BossTruths.kind(c.kind).is_empty(): c.kind = c.cause
		c.id = int(ids.get(c.id, c.id)); c.t0 += shift; if c.t >= 0.0: c.t += shift
		c.left = c.left.filter(func(q): return q in BossTruths.SIGN[c.sign].causes); if not c.left.has(c.cause): c.left.append(c.cause)
		c.clues = c.clues.filter(func(q): return q is Dictionary).map(func(q): return Keep.fit({"t": 0.0, "how": "", "key": "", "text": "", "who": "", "out": [], "band": "", "sure": true}, q)); for q in c.clues: q.t += shift
		cases[c.id] = c
