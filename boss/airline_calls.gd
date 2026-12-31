class_name BossAirlines
extends RefCounted
## An airline on the telephone. It always speaks about one of its flights that is here or on its way, and wants something one can see: a gate instead of a stand outside, a few minutes for people
## who change planes, the next fuel truck. When no flight has such a trouble, nobody rings. A yes really does it; when you still have to choose the gate, the yes is a promise with a time (boss/book.gd).
##   ring("gate" "wait" "fuel")       somebody rings, {} when nobody has a reason
##   on_line(), ringing()             the call about a plane, as the Gates and the Talk screen show it: {id, name, ref, plane, is, want}. The requests of boss/requests.gd in the same form
##   does(ref, stand)                 would this place do for them, and if not, why
##   give(question, stand, sure)      the plane goes there, and that is the answer
##   last                             what they said to your answer: {t, name, text, cs}

## who sits at the desk of which airline (the same people as in boss/requests.gd)
const DESKS := {"MBA": "Maya", "NTC": "Dina", "ALB": "Henrik", "SKL": "Dex", "RDG": "Corin", "HBL": "Tessa", "SNT": "Sofia", "PCR": "Kai", "AUR": "Olivia", "BLW": "Bram", "VTX": "Lou", "NVC": "Willa"}
const LONG := [" Airlines", " Airways", " Air Freight", " International", " Connect", " Vacations", " Cargo", " Air"]
const KINDS := ["wait", "gate", "fuel"]
const WALK := 80.0                       ## m a minute, with bags
const CHANGE := 480.0                    ## s from one door to the other, with bags and children
const FAR := 4                           ## minutes on foot to the hall: from here on they ask for something closer
const PROMISE := "res://boss/requests/promise.gd"

var b: BossBrain
var open: Array = []                     ## what you have promised: {what, cs, key, cs2, name, n, stand, due, word, why, walk}
var last := {}
var _had: Array = []                     ## flights somebody has rung about already
var _forms := {}
var _gave := ""

func _init(brain: BossBrain) -> void: b = brain

# ------------------------------------------------------------------ words
static func brand(code: String) -> String:
	var n: String = str(FlightPlans.airline(code).get("name", "")) if code != "" else ""; for s: String in LONG: n = n.trim_suffix(s)
	return n
static func desk(code: String) -> String: return "%s, %s" % [brand(code), DESKS[code]] if DESKS.has(code) else (brand(code) if brand(code) != "" else "An airline")
static func outside(stand: String) -> bool: return Airport.stands.get(stand, {}).get("kind", "gate") != "gate"
static func spot(stand: String) -> String: return ("stand " if outside(stand) else "gate ") + stand
## Minutes on foot from the door of the plane to the hall in the middle
static func walk(stand: String) -> int: return maxi(1, roundi(absf(float(Airport.stands.get(stand, {}).get("x", 0.0))) / WALK))
func at(t: float) -> String: return b.clock(b.time + maxf(0.0, t - Sim.time))
func _way(key: String, l: Array) -> String:
	var n := b.rng.randi() % l.size(); if l.size() > 1 and _forms.get(key, -1) == n: n = (n + 1) % l.size()
	_forms[key] = n; return l[n]

# ------------------------------------------------------------------ the plane they mean
## By its flight number, or by its key when it had none yet ("in5" becomes "ac12" when it comes into sight)
func plane(r: Dictionary, second := false) -> Dictionary:
	var cs: String = str(r.get("cs2" if second else "cs", "")); var key: String = str(r.get("key2" if second else "key", ""))
	for v: Dictionary in b.gates._visits: if cs != "" and v.ac_id != 0 and v.callsign == cs or key != "" and v.key == key: return v
	if key.begins_with("in"): for a: Aircraft in Sim.aircraft: if a.is_arrival and a.tags.get("boss_key", "") == key: return b.gates.visit("ac%d" % a.id)
	return {}
## Somebody else on the place it is meant to have, "" = nobody
func blocker(v: Dictionary) -> String:
	if v.is_empty() or v.state != "landed": return ""
	var o: Aircraft = b.w.at_stand(v.stand); return o.callsign if o != null and o.id != v.ac_id else ""

# ------------------------------------------------------------------ who has a reason to ring
func _gate_case() -> Dictionary:
	var o := []
	for v: Dictionary in b.gates._visits:
		if v.kind != "arrival" or v.ac_id == 0 or v.airline == "" or v.people <= 0 or not v.state in ["inbound", "landed"] or _had.has(v.callsign): continue
		var why := "taken" if blocker(v) != "" else ("out" if outside(v.stand) else ("far" if walk(v.stand) >= FAR else "")); if why == "": continue
		if v.state == "landed" and why != "taken": continue                     # it is rolling to its place already
		var r := {"want": "gate", "key": v.key, "cs": v.callsign, "code": v.airline, "n": v.people, "stand": v.stand, "why": why, "walk": walk(v.stand)}
		if fits(r).is_empty(): continue
		for k in (3 if why == "taken" else 1): o.append(r)
	return _some(o)
func _wait_case() -> Dictionary:
	var o := []
	for i: Dictionary in b.gates._visits:
		if i.kind != "arrival" or i.ac_id == 0 or i.people <= 30 or i.airline == "" or not i.state in ["inbound", "landed"] or _had.has(i.callsign): continue
		for d: Dictionary in b.gates._visits:
			if d.airline != i.airline or d.people <= 0 or _had.has(d.callsign) or not _stays(d): continue
			var a: Aircraft = Sim.by_id(d.ac_id); var s: float = i.t0 + CHANGE - a.sched_time; if a.sched_time < Sim.time + 150.0 or s < 100.0 or s > 900.0: continue
			o.append({"want": "wait", "key": d.key, "cs": d.callsign, "key2": i.key, "cs2": i.callsign, "code": d.airline, "stand": d.stand, "min": ceili(s / 60.0)})
	var r := _some(o); if not r.is_empty(): r.n = mini(int(plane(r, true).people) - 4, b.rng.randi_range(9, 38))
	return r
func _fuel_case() -> Dictionary:
	var l: Array = b.ramp._queue("fuel"); if l.size() < 2 or b.ramp.stopped() != "": return {}
	var o := []
	for n in range(1, l.size()):
		var a: Aircraft = Sim.by_id(l[n].id); if a == null or a.airline == "" or a.pax <= 0 or l[n].first or _had.has(a.callsign): continue
		o.append({"want": "fuel", "key": "ac%d" % a.id, "cs": a.callsign, "code": a.airline, "n": a.pax, "stand": a.stand, "before": n})
	return _some(o)
func _some(l: Array) -> Dictionary: return l[b.rng.randi() % l.size()] if not l.is_empty() else {}
func _case(kind: String) -> Dictionary: return {"gate": _gate_case, "wait": _wait_case, "fuel": _fuel_case}[kind].call() if kind in KINDS else {}
func has_case(kind: String) -> bool:      # only asked: the dice of the evening stay where they are
	var dice := b.rng.state; var o := not _case(kind).is_empty(); b.rng.state = dice; return o
## Parked, nobody has let it go yet
func _stays(v: Dictionary) -> bool:
	if v.is_empty() or v.kind != "departure" or v.state != "here": return false
	var a: Aircraft = Sim.by_id(v.ac_id); return a != null and a.phase == Aircraft.Phase.PARKED and a.request == &"" and not a.has_clearance and a.emergency == ""
## Is it still so? A plane that is parked needs no other gate, one that has left cannot wait
func still(r: Dictionary) -> bool:
	var v := plane(r); if v.is_empty(): return false
	match r.want:
		"gate": return v.kind == "arrival" and v.state in ["inbound", "landed"] and v.stand == r.stand
		"wait": return _stays(v)
		"fuel": var t: Dictionary = b.ramp.turn_of(v.key); return not t.is_empty() and t.jobs.fuel.state == "waits"
	return true

# ------------------------------------------------------------------ the call
func ring(kind: String) -> Dictionary:
	var r := _case(kind); if r.is_empty(): return {}
	_had.append(r.cs); if r.has("cs2"): _had.append(r.cs2)
	var p: BossPhones = b.phones; var c := {"id": p._id, "who": "airline", "name": desk(r.code), "about": _about(r), "text": _says(r), "opts": _opts(r), "ref": r, "t": b.time, "patience": b.rng.randf_range(p.PATIENCE[0], p.PATIENCE[1])}
	p._id += 1; p._wait.append(c); b.rang.emit(p.waiting()[-1]); b.touch("calls"); return c
func _about(r: Dictionary) -> String: return {"gate": "wants a gate for %s" if r.get("why", "") == "out" else ("wants another gate for %s" if r.get("why", "") == "taken" else "wants a closer gate for %s"), "wait": "wants %s to wait", "fuel": "wants fuel for %s"}[r.want] % r.cs
func _says(r: Dictionary) -> String:
	var who: String = DESKS.get(r.code, brand(r.code)); var s: String = spot(r.stand)
	match str(r.want) + str(r.get("why", "")):
		"gateout": return _way("out", ["It's about %s. You've put it on %s, so %d people have to wait for a bus. Do you have a gate for it?" % [r.cs, s, r.n], "%s is down for %s. That's %d people on a bus. Can you find us a gate?" % [r.cs, s, r.n], "%s from %s. Can %s come to the terminal instead of %s? There are %d people on it." % [who, brand(r.code), r.cs, s, r.n]])
		"gatefar": return _way("far", ["%s is going to %s. That's %s on foot, with %d people. Have you got anything closer?" % [r.cs, s, BossBrain.span(r.walk * 60.0), r.n], "It's about %s. Does it have to be %s? There are %d people on it, and it's a long way to the hall." % [r.cs, s, r.n]])
		"gatetaken": return _way("taken", ["%s is standing on the taxiway with %d people, and somebody's still on %s. Can you give us another gate?" % [r.cs, r.n, s], "We've landed with %s, and %s isn't free. Do you have another one? There are %d people in there." % [r.cs, s, r.n]])
	if r.want == "wait": return _way("wait", ["%d people on %s have to change to %s at %s, and they won't make it. Can it wait %s?" % [r.n, r.cs2, r.cs, s, BossBrain.span(r.min * 60.0)], "Can you keep %s at %s for me? %s is all I need. %d people are coming over from %s." % [r.cs, s, BossBrain.up(BossBrain.span(r.min * 60.0)), r.n, r.cs2]])
	return _way("fuel", ["%s is standing at %s and there's no fuel truck in sight. Can the next one come to us?" % [r.cs, s], "%d people on %s at %s, and all we need is fuel. Could you put us in front?" % [r.n, r.cs, s]])
func _opts(r: Dictionary) -> Array:
	var v := plane(r); var yes := ""; var no := ""; var y := ""; var n := ""
	match r.want:
		"gate":
			yes = "Yes, by %s." % at(_by(r, v)); y = "You choose the gate later"; no = {"out": "No, it stays outside.", "far": "No, it stays at %s." % spot(r.stand), "taken": "No, it waits for %s." % spot(r.stand)}[r.why]
			n = {"out": "%d people go by bus" % r.n, "far": "%d people walk %d min" % [r.n, r.walk], "taken": "%s is still on it" % blocker(v)}[r.why]
		"wait": yes = "Yes, it waits %s." % BossBrain.span(r.min * 60.0); y = "It leaves at %s then" % at(v.t1 + r.min * 60.0); no = "No, it leaves on time."; n = "%d people stay here tonight" % r.n
		"fuel": yes = "Yes, the next truck goes there."; y = "%s waits longer then" % _first(); no = "No, everybody in turn."; n = "%s before it" % ("One plane is" if r.before == 1 else "%s planes are" % BossPanel.number(r.before).capitalize())
	return [["yes", yes, y, _answer.bind(r, "yes")], ["no", no, n, _answer.bind(r, "no")]]
func _first() -> String: var l: Array = b.ramp._queue("fuel"); return str(l[0].cs) if not l.is_empty() else "Another one"
## A promised gate is there when the plane is. When it stands and waits already: soon
func _by(_r: Dictionary, v: Dictionary) -> float: return maxf(v.get("t0", 0.0), Sim.time + 300.0)

# ------------------------------------------------------------------ what the screens show
func on_line() -> Dictionary:
	for d: Dictionary in b.decisions: if d.get("via", "") == "phone": var q := view(d); if not q.is_empty(): return q
	return {}
func ringing() -> Dictionary:
	for c: Dictionary in b.phones.waiting(): var q := view(c); if not q.is_empty(): return q
	return {}
## q: a question on the telephone (b.decisions) or somebody who rings (b.phones.waiting()). {} when it is about no plane
func view(q: Dictionary) -> Dictionary:
	var r: Dictionary = q.get("ref", {}); var name: String = q.get("name", ""); var want := ""; var id: int = q.get("call", 0) if q.has("via") else q.id
	if not r.has("want"):      # one of boss/requests.gd
		var all: Variant = b.phones.get("requests"); if all == null: return {}
		var x: Dictionary = all.one(id); if x.is_empty() or str(x.ref.get("cs", "")) == "" and str(x.ref.get("key", "")) == "": return {}
		var k: Object = all._kind(x); var t: Dictionary = k.yes(x).get("terms", {}); r = x.ref.duplicate(); r.want = {"stand": "gate", "wait": "wait", "first": "fuel"}.get(t.get("what", ""), "other"); r.terms = t; name = all.name_of(x.party); want = BossBrain.up(str(k.about(x))) + "."
	var v := plane(r); if v.is_empty(): return {}
	return {"id": q.id, "call": id, "name": name, "ref": r, "plane": v, "is": _is(r, v), "want": want if want != "" else _wants(r, v), "page": _page(r, v), "q": q}
func _page(r: Dictionary, v: Dictionary) -> String:
	var k: Array = r.terms.get("kinds", ["gate"]) if r.has("terms") and r.want == "gate" else (["gate"] if r.want == "gate" else [Airport.stands.get(v.stand, {}).get("kind", "gate")])
	return "terminal" if k.has("gate") else ("cargo" if k[0] == "cargo" else "remote")
## How it stands with their plane now, in one sentence
func _is(r: Dictionary, v: Dictionary) -> String:
	var o: String = v.callsign if v.ac_id != 0 else "Their flight"; if v.people > 0: o += ", %d people" % v.people
	if r.want == "wait" and r.has("cs2"): var i := plane(r, true); return "%s leaves %s at %s. %s people change to it from %s%s." % [v.callsign, spot(v.stand), at(v.t1), str(r.get("n", "Some")), r.cs2, ", there at %s" % at(i.t0) if not i.is_empty() and i.state != "here" else ""]
	if v.kind == "departure" or v.state == "here": return "%s, %s, leaves at %s." % [o, spot(v.stand), at(v.t1)]
	var on := blocker(v); if on != "": return "%s, has landed and waits. %s is still on its %s." % [o, on, spot(v.stand)]
	return "%s, comes at %s to %s, %s." % [o, at(v.t0), spot(v.stand), "outside: they go by bus" if outside(v.stand) else "%s on foot to the hall" % BossBrain.span(walk(v.stand) * 60.0)]
func _wants(r: Dictionary, _v: Dictionary) -> String:
	match str(r.want) + str(r.get("why", "")):
		"gateout": return "They want a gate at the terminal."
		"gatefar": return "They want a gate closer to the hall."
		"gatetaken": return "They want another gate now."
		"wait": return "They want it to wait %s." % BossBrain.span(r.min * 60.0)
	return "They want the next fuel truck."
## Would this place do for what they want? {ok, why}. Whether the plane can go there at all says BossGates.can_use
func does(r: Dictionary, stand: String) -> Dictionary:
	if not Airport.stands.has(stand): return {"ok": false, "why": "There is no such place"}
	if r.has("terms"):
		var t: Dictionary = r.terms; if not (t.get("list", []) as Array).is_empty(): return {"ok": stand in t.list, "why": "Not beside the other one"}
		if not Airport.stands[stand].kind in t.get("kinds", ["gate"]): return {"ok": false, "why": "Not what they want"}
		if float(t.get("apart", 0.0)) > 0.0 and ResourceLoader.exists(PROMISE) and not (load(PROMISE) as GDScript).good_stand(b, t, stand): return {"ok": false, "why": "People next to it"}
		return {"ok": true, "why": ""}
	if outside(stand): return {"ok": false, "why": "Not at the terminal"}
	if r.get("why", "") == "far" and walk(stand) > int(r.walk) - 2: return {"ok": false, "why": "Not much closer"}
	return {"ok": true, "why": ""}
## Every place that would do, in the order of the airport
func fits(r: Dictionary) -> Array:
	var v := plane(r); if v.is_empty(): return []
	return Airport.stands.keys().filter(func(s: String) -> bool: return s != v.stand and does(r, s).ok and b.gates.can_use(v.key, s).ok)

# ------------------------------------------------------------------ the answer
## Their plane goes there, and they hear it. d: the question on the line (b.decisions)
func give(d: Dictionary, stand: String, sure := false) -> Dictionary:
	var q := view(d); if q.is_empty(): return b.no("That plane isn't on its way any more.")
	var fit := does(q.ref, stand); if not fit.ok: return b.no("%s: %s." % [BossBrain.up(spot(stand)), BossBrain.low(fit.why)])
	var r := b.gates.move(q.plane.key, stand, sure); if not r.get("ok", false): return r
	_gave = stand; b.answer(d.id, "yes"); _gave = ""; return b.yes("%s goes to %s." % [q.plane.callsign, spot(stand)])
func _answer(r: Dictionary, what: String) -> void:
	var v := plane(r); var cs: String = r.cs
	if what == "no":
		if r.want == "wait": b.day.hit("people", 1.5, "%d people missed %s" % [r.n, cs]); _speak(r, _way("nowait", ["Then I need %d beds for tonight. All right." % r.n, "They'll see %s leave from the window. All right." % cs]))
		elif r.want == "fuel": _like(-1.0); _speak(r, _way("nofuel", ["It was worth a try. %s waits its turn." % cs, "All right. Then %s leaves late, and I'll say why." % cs]))
		else: _like(-3.0); _speak(r, _way("nogate" + r.why, {"out": ["Then %d people take the bus. They won't be happy with us, or with you." % r.n, "No gate for %s? All right. I'll order the buses." % cs], "far": ["Then they walk. I'll tell the crew of %s." % cs, "All right, %s it is. %d people will need good shoes." % [spot(r.stand), r.n]], "taken": ["Then %s waits. I'll tell the crew it takes a while." % cs, "All right. But %d people are sitting in %s, and they can see the terminal." % [r.n, cs]]}[r.why]))
		return
	match r.want:
		"gate":
			if _gave != "": _like(4.0); _speak(r, _way("gave", ["%s for %s. Thank you, that helps a lot." % [BossBrain.up(spot(_gave)), cs], "%s, got it. I'll tell the crew of %s. Thank you!" % [BossBrain.up(spot(_gave)), cs]])); return
			var due := b.time + _by(r, v) - Sim.time; _promise(r, due, "A gate at the terminal for %s" % cs if r.why == "out" else ("A closer gate for %s" % cs if r.why == "far" else "Another gate for %s" % cs)); _speak(r, _way("promise", ["All right, I count on it. By %s, then." % b.clock(due), "Good. A gate for %s by %s. I'm writing that down." % [cs, b.clock(due)]]))
		"wait":
			if not _stays(v): _speak(r, "%s is leaving already. Too late, then." % cs); return
			b.gates.hold(v.key, r.min); _like(2.0); var due := b.time + Sim.by_id(v.ac_id).sched_time - Sim.time; _promise(r, due, "%s waits until %s for %d people from %s" % [cs, b.clock(due), r.n, r.cs2]); _speak(r, _way("yeswait", ["Thank you. I'll tell them to run for %s." % cs, "%s is all they need. Thank you!" % BossBrain.up(BossBrain.span(r.min * 60.0))]))
		"fuel": b.ramp.first(r.key); _like(3.0); _speak(r, _way("yesfuel", ["Great. Then %s is out of your way sooner. Thank you." % cs, "Thanks. I'll tell the crew of %s the truck is coming." % cs]))
func _like(n: float) -> void: b.phones.trust.airlines = clampf(b.phones.trust.airlines + n, 0.0, 100.0)
func _speak(r: Dictionary, t: String) -> void: last = {"t": b.time, "name": desk(r.code), "text": b.say("airline", t, "phone"), "cs": r.cs}; b.touch("calls")

# ------------------------------------------------------------------ what you have promised
func _promise(r: Dictionary, due: float, text: String) -> void:
	var o := r.duplicate(); o.due = due; o.text = text; o.word = b.book.word("cs:" + r.cs, text, "boss", "airline", due); open.append(o)
func promise_for(cs: String) -> Dictionary:
	for o: Dictionary in open: if o.cs == cs: return o
	return {}
func _over(o: Dictionary, state: String, like: float, t: String) -> void: open.erase(o); b.book.settle(o.word, state); _like(like); if t != "": _speak(o, t)
func tick(_dt: float) -> void:
	for c: Dictionary in b.phones._wait.duplicate(): if c.has("ref") and not still(c.ref): b.phones._wait.erase(c); b.hung_up.emit(c.id, "gave up"); b.touch("calls")      # it has settled itself while it rang
	for d: Dictionary in b.decisions.duplicate():
		if d.get("via", "") != "phone" or not d.get("ref", {}).has("want") or still(d.ref): continue
		b.decisions.erase(d); b.hung_up.emit(d.call, "done"); b.touch("incidents"); var v := plane(d.ref); _speak(d.ref, "Never mind. %s." % ("%s goes to %s now" % [d.ref.cs, spot(v.stand)] if not v.is_empty() and v.stand != d.ref.stand else ("%s has its fuel truck" % d.ref.cs if d.ref.want == "fuel" else ("%s is at %s already" % [d.ref.cs, spot(v.stand)] if not v.is_empty() and v.state == "here" and d.ref.want == "gate" else "%s is on its way" % d.ref.cs))))
	for o: Dictionary in open.duplicate(): if o.want == "gate": _gate_kept(o)
	for o: Dictionary in open.duplicate(): if o.want == "wait": _wait_kept(o)
func _gate_kept(o: Dictionary) -> void:
	var v := plane(o); if v.is_empty(): _over(o, "back", 0.0, ""); return
	if v.stand != o.stand and does(o, v.stand).ok: _over(o, "kept", 4.0, _way("kept", ["There it is: %s for %s. Thank you." % [spot(v.stand), o.cs], "I see %s at %s now. Thank you, that's what I wanted." % [o.cs, spot(v.stand)]])); return
	if v.state == "here" or v.kind == "departure" or b.time > o.due + 120.0: _over(o, "broken", -6.0, _way("broken", ["%s has no other gate. You said it would get one." % o.cs, "You promised me a gate for %s. I've got %d people here who heard me say so." % [o.cs, o.n]]))
func _wait_kept(o: Dictionary) -> void:
	var v := plane(o); var i := plane(o, true); if Sim.find(o.cs) == null: _over(o, "back", 0.0, ""); return
	if not _stays(v) and b.time < o.due - 45.0: _over(o, "broken", -6.0, _way("left", ["%s has left without them. You said it would wait." % o.cs, "They're standing at an empty window. %s was supposed to wait." % o.cs])); return
	if b.time < o.due - 45.0: return
	if not i.is_empty() and i.state in ["inbound", "landed"]: _over(o, "kept", 0.0, "%s still isn't at its gate. Don't wait any longer, let %s go." % [o.cs2, o.cs])
	else: _over(o, "kept", 2.0, _way("made", ["They're all on %s. Thank you for waiting." % o.cs, "The last one's through the door. %s can go. Thank you!" % o.cs]))
func save() -> Dictionary: return {"open": open.duplicate(true), "had": _had.duplicate()}
## The planes of a new evening are others: a promise about one that is not here any more is over (tick finds that out)
func lay(d: Variant) -> void:
	if not d is Dictionary: return
	_had = Keep.fit([], d.get("had")); open = Keep.fit([], d.get("open")).filter(func(o: Variant) -> bool: return o is Dictionary and o.has_all(["want", "cs", "key", "code", "n", "stand", "due", "word", "why" if o.get("want", "") == "gate" else "min"]))
	for o: Dictionary in open: o.key = ""; o.key2 = ""; o.word = int(o.word)
