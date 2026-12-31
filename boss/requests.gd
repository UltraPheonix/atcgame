class_name BossRequests
extends RefCounted
## Somebody wants something from you: an airline, the police, a builder, one of your own. Always about something that is really there (this plane, that stand, that line), with a time, and with
## something they leave out. Your yes moves nothing: it is a promise, it stands in the book (boss/book.gd) and on the page "Agreed", and somebody has to see to it, you or the one you gave it to.
## Whether it is kept, the airport says (boss/requests/promise.gd). What they think of you afterwards decides what they tell you and do for you the next time.
##   waiting()                        who rings now, in the form of BossPhones.waiting()
##   pick_up(id), card(id)            what he says, and what one can say: questions, yes, "yes, but", ring back, Tomas or Grace or Bea, no. Always in this order
##   say(id, option)                  one of them. The answer comes back as text and over the line
##   rows()                           the page "Agreed"
##   back(id), give(id, who), ring(id)      later: it won't work out / somebody else sees to it / a word with them
##   save(), lay(d, hours)            all of it is plain data
## One request: {id, kind, party, who, ref, x, state, t, by, asked, told, terms, held, word, due, calls, ...}
##   state: rings, open (on the line), callback (you ring back), passed (one of yours is at it), promised, and at the end: kept late broken let_go declined missed

const LIVE := true                       ## the requests ring in the game, instead of the nine calls of boss/phones.gd. cfg "boss_requests": false is the evening without them
const FIRST := 5000                      ## numbers of requests, so that no other call has the same
const END := ["kept", "late", "broken", "let_go", "declined", "missed"]
const OPEN_MOST := {"easy": 2, "normal": 3, "hard": 4}
const EVERY := {"easy": 1500.0, "normal": 1150.0, "hard": 850.0}      ## s from one new request to the next: as many as the calls that rang before them
const PATIENCE := [50.0, 90.0]
const MOST := 7                          ## answers on one card
const LISTENS := 150.0                   ## s somebody stays on the line without an answer
const SAME_KIND := 5400.0                ## s until somebody comes with the same matter again
const SAME_PLANE := 2100.0               ## and with one that is about a plane: another plane, another airline
const QUIET := 1200.0                    ## s that small matters hold back when something large has happened. After that the world wants something again
const SAME_PARTY := 480.0
const MOST_POINTS := 3.0                 ## an hour, up and down together
const OWN := {"ramp": "Tomas", "liaison": "Grace", "bea": "Bea"}
## party -> [who speaks, name on the glass, what one calls them, line]
const PARTY := {"police": ["police", "Police, Sergeant Brandt", "the police", "outside"], "firm": ["firm", "Halden Power, Sven", "Halden Power", "outside"], "builder": ["mick", "Builder, Mick", "Mick", "outside"], "met": ["met", "Weather office, Yusuf", "the weather office", "outside"], "own:bea": ["bea", "Bea", "Bea", "desk"]}
const DESKS := {"MBA": "Maya", "NTC": "Dina", "ALB": "Henrik", "SKL": "Dex", "RDG": "Corin", "HBL": "Tessa", "SNT": "Sofia", "PCR": "Kai", "AUR": "Olivia", "BLW": "Bram", "VTX": "Lou", "NVC": "Willa"}
const Air := preload("res://boss/requests/air.gd")
const Field := preload("res://boss/requests/field.gd")
const Town := preload("res://boss/requests/town.gd")

signal rang(r: Dictionary)
signal changed(r: Dictionary)

var b: BossBrain
var book: BossBook
var kinds := {}                          ## name -> BossRequestKind
var list: Array = []                     ## all of this evening, oldest first
var faith := {"firm": 50.0, "builder": 50.0, "met": 50.0}      ## what they think of you, 0..100. The police and the airlines together stand in BossPhones.trust; "airline:SKL" is what this one thinks on top
var _id := FIRST
var _next := 720.0                       ## the first one when everybody has reported
var _last := {}                          ## kind and party -> b.time
var _forms := {}                         ## which way of saying it came last
var on := LIVE                           ## they ring by themselves in this brain (a test may switch it on)
var _soon: Array = []                    ## [{t, id, what}] what the other side does later by itself, also when the request is over
var _points: Array = []                  ## [t, points]
var _slow := 0.0

func _init(brain: BossBrain) -> void:
	b = brain; var one: Variant = b.get("book"); book = one if one is BossBook else BossBook.new()
	for k: Array in [["connect", Air.Connect], ["hours", Air.Hours], ["fuel", Air.Fuel], ["horses", Air.Horses], ["outside", Town.Outside], ["line", Field.Line], ["early", Field.Early], ["hunch", Town.Hunch], ["own", Field.Own]]: var x: BossRequestKind = k[1].new(b, self); x.id = k[0]; kinds[k[0]] = x
	if not b.cfg.get("boss_first", false): _next = b.rng.randf_range(180.0, 600.0)
func release() -> void: for k: BossRequestKind in kinds.values(): k.b = null; k.q = null
func one(id: int) -> Dictionary:
	for r: Dictionary in list: if r.id == id: return r
	return {}
## One of your own, who does not ring but stands at your desk
static func at_desk(r: Dictionary) -> bool: return str(r.party).begins_with("own:")
func over(r: Dictionary) -> bool: return r.state in END
func open() -> Array: return list.filter(func(r: Dictionary) -> bool: return not over(r))
func _kind(r: Dictionary) -> BossRequestKind: return kinds[r.kind]

# ------------------------------------------------------------------ who they are, and what they think of you
static func voice(party: String) -> String: return PARTY[party][0] if PARTY.has(party) else str(DESKS.get(party.get_slice(":", 1), "airline")).to_lower()
static func name_of(party: String) -> String:
	if PARTY.has(party): return PARTY[party][1]
	var c := party.get_slice(":", 1); return "%s, %s" % [_short(c), DESKS[c]] if DESKS.has(c) else _short(c)
## Somebody who only rings: his name on the channel of the outside lines, "" for everybody else
static func caller(who: String) -> String:
	for c: String in DESKS: if DESKS[c].to_lower() == who: return "%s, %s" % [DESKS[c], _short(c)]
	return "Mick, builder" if who == "mick" else ""
static func short(party: String) -> String: return PARTY[party][2] if PARTY.has(party) else _short(party.get_slice(":", 1))
static func _short(c: String) -> String: return str(FlightPlans.airline(c).get("name", "The airline")).trim_suffix(" Airlines").trim_suffix(" Airways").trim_suffix(" Air Lines").trim_suffix(" Air")
func trust(party: String) -> float:
	if party.begins_with("airline:"): return clampf(float(b.phones.trust.airlines) + float(faith.get(party, 0.0)), 0.0, 100.0)
	if party.begins_with("own:"): return float(b.staff.p[party.trim_prefix("own:")].bond)
	return float(b.phones.trust.get(party, faith.get(party, 50.0)))
func believe(party: String, by: float) -> void:
	if party.begins_with("airline:"): faith[party] = clampf(float(faith.get(party, 0.0)) + by, -50.0, 50.0); b.phones.trust.airlines = clampf(b.phones.trust.airlines + by * 0.3, 0.0, 100.0)
	elif party.begins_with("own:"): var x: Dictionary = b.staff.p[party.trim_prefix("own:")]; x.bond = clampf(x.bond + by, 0.0, 100.0); x.mood = clampf(x.mood + by, 0.0, 100.0)
	elif b.phones.trust.has(party): b.phones.trust[party] = clampf(b.phones.trust[party] + by, 0.0, 100.0)
	else: faith[party] = clampf(float(faith.get(party, 50.0)) + by, 0.0, 100.0)
static func words_for(t: float) -> String: return "They take your word" if t > 70.0 else ("They're polite" if t > 45.0 else ("They're losing patience" if t > 25.0 else "They don't believe you any more"))
func warm(party: String) -> bool: return trust(party) > 70.0
func cold(party: String) -> bool: return trust(party) < 30.0

# ------------------------------------------------------------------ somebody rings
## One of this kind, if there is a real case for it. The way of the lesson and of the tests
func call_in(kind: String) -> Dictionary:
	if not kinds.has(kind): return {}
	var k: BossRequestKind = kinds[kind]; var f := k.find(); if f.is_empty(): return {}
	var r := {"id": _id, "kind": kind, "party": str(f.party), "who": voice(f.party), "ref": f.ref, "x": f.get("x", {}), "state": "rings", "t": b.time, "since": b.time, "patience": b.rng.randf_range(PATIENCE[0], PATIENCE[1]), "by": float(f.get("by", b.time + 900.0)), "asked": [], "told": [], "terms": {}, "but": "", "held": "", "do_t": -1.0, "word": 0, "due": -1.0, "t_yes": -1.0, "calls": 1, "nudged": false, "forgot": false, "log": [], "end": "", "text": ""}
	_id += 1; list.append(r); if list.size() > 80: for o: Dictionary in list: if over(o): list.erase(o); break
	k.begin(r); _last[kind] = b.time; _last[r.party] = b.time; _emit(r); _rang(r)
	rang.emit(r); return r
func row(r: Dictionary) -> Dictionary: return {"id": r.id, "who": r.who, "name": name_of(r.party), "about": _kind(r).about(r), "line": PARTY[r.party][3] if PARTY.has(r.party) else "outside", "rings_s": b.time - r.since, "incident": 0, "decision": 0}
func waiting() -> Array: return list.filter(func(r: Dictionary) -> bool: return r.state == "rings" and not r.get("pause", false)).map(row)
func _emit(r: Dictionary) -> void: changed.emit(r); b.touch("calls")
## He speaks, at your ear or in front of your desk
func _says(r: Dictionary, text: String) -> void:
	if text == "": return
	r.text = text; r.log.append([b.time, r.who, text]); b.say(r.who, text, "desk" if at_desk(r) else "phone")
## A word from somebody you are not on the line with. When it is not quiet Grace writes it down instead
func _tells(r: Dictionary, text: String) -> void:
	if text == "": return
	if b.phones.may_ring(): b.phones._used = b.time; _says(r, text)
	else: _writes(r, text)
## Nobody has to hear it: it stands with him on the page and in the book
func _writes(r: Dictionary, text: String) -> void: r.text = text; r.log.append([b.time, r.who, text]); book.fact(_key(r), text, r.who, "told")
func _form(key: String, l: Array) -> String:
	if l.is_empty(): return ""
	var n: int = (int(_forms.get(key, b.rng_say.randi() % l.size())) + 1) % l.size(); _forms[key] = n; return l[n]      # every way once before one comes back
## A set answer that has been heard this evening does not come a second time
func _once(r: Dictionary, text: String) -> String:
	return text if not list.any(func(o: Dictionary) -> bool: return o.log.any(func(e: Array) -> bool: return e[2] == text)) else _form("okay", ["Good. Thank you.", "Okay, I count on it.", "All right, that's a word."])
func pick_up(id: int) -> Dictionary:
	var r := one(id); if r.is_empty() or r.state != "rings" or _too_late(r): return b.no("They've hung up.")
	var k := _kind(r); var again: bool = r.calls > 1; r.state = "open"; r.since = b.time; var said: bool = again and r.has("first"); var t: String = (("You said you'd call about %s. So?" if r.get("waited", false) else "Me again, about %s. So?") % k.thing(r)) if said else _form(r.kind, k.opening(r))      # what he wants he says once. After that it stands on the card
	if not said: r.first = t; _note(r, t)
	# with somebody who trusts you he says more than he has to
	if not said and r.told.is_empty(): for a: Array in k.asks(r): if a.size() > 2 and a[2] and b.rng.randf() < lerpf(0.0, 0.8, clampf((trust(r.party) - 45.0) / 45.0, 0.0, 1.0)): t += " " + _tell(r, a[0]); break
	r.waited = false; r.shown = r.first if said else t; _says(r, t); _emit(r); return {"ok": true, "text": t, "card": card(id)}
func _note(r: Dictionary, t: String) -> void: r.fact = book.fact(_key(r), t, r.who, "told")
func _key(r: Dictionary) -> String: return "caller:" + r.party
## What about: the plane, the runway, the machine, so that the other screens find it
func about_key(r: Dictionary) -> String:
	var f: Dictionary = r.ref; if f.get("cs", "") != "": return "cs:" + f.cs
	if f.has("pair"): return "rwy:" + f.pair
	if f.has("machine"): return "sys:" + f.machine
	return _key(r)

# ------------------------------------------------------------------ what one can say
## {id, who, name, text, options: [{id, label, note, ok}], asks: how many of them are questions}
func card(id: int) -> Dictionary:
	var r := one(id); if r.is_empty() or r.state != "open": return {}
	var k := _kind(r); var o := []; var n := 0
	for a: Array in k.asks(r): if n == 0 and not a[0] in r.asked and not a[0] in r.told and r.asked.size() < 2: o.append({"id": "ask:" + a[0], "label": a[1], "note": "", "ok": true}); n += 1
	var y := k.yes(r); o.append({"id": "yes", "label": y.get("label", "Yes."), "note": y.get("note", ""), "ok": true})
	for m: Dictionary in k.buts(r): o.append({"id": "but:" + m.id, "label": m.label, "note": m.get("note", ""), "ok": true})
	if r.party != "own:bea" and not r.get("called_back", false): o.append({"id": "later", "label": "I'll call you back.", "note": "Before %s" % b.clock(_ring_by(r)), "ok": true})
	# one question at a time and one name, whoever has his hands free: more than MOST lines do not go on the glass
	var l: Array = k.hands(r).filter(func(p: String) -> bool: return b.staff.p.has(p) and not b.staff.p[p].state in ["away", "aside"]); var free := l.filter(func(p: String) -> bool: return not b.staff.busy(p)); if not l.is_empty(): var p: String = free[0] if not free.is_empty() else l[0]; o.append({"id": "to:" + p, "label": _to_words(r, p), "note": _able(p), "ok": true})
	o.append({"id": "no", "label": "No.", "note": "", "ok": true}); return {"id": id, "who": r.who, "name": name_of(r.party), "text": r.get("shown", r.text), "options": o, "asks": n}
func _to_words(r: Dictionary, p: String) -> String: return "You decide when, Bea." if r.party == "own:bea" and p == "bea" else "Give it to %s." % OWN[p]
func _able(p: String) -> String: var x: Dictionary = b.staff.p.get(p, {}); return "" if x.is_empty() else ("Busy: " + x.doing if b.staff.busy(p) and x.doing != "" else ("Very tired" if x.tired > 72.0 else ""))
func _ring_by(r: Dictionary) -> float: return b.time + clampf((r.by - b.time) * 0.45, 180.0, 360.0)
func _tell(r: Dictionary, ask: String) -> String:
	var t := _kind(r).reply(r, ask); r.told.append(ask); book.fact(_key(r), t, r.who, "told"); return t
func say(id: int, option: String) -> Dictionary:
	var r := one(id); if r.is_empty() or r.state != "open": return b.no("They've hung up.")
	if not option in ["no", "later"] and _too_late(r, true): return {"ok": true, "text": r.text}
	var k := _kind(r); var what := option.get_slice(":", 0); var which := option.get_slice(":", 1) if ":" in option else ""; r.since = b.time
	match what:
		"ask":
			if not k.asks(r).any(func(a: Array) -> bool: return a[0] == which): return b.no("What?")
			r.asked.append(which); var t: String = k.reply(r, which) if which in r.told else _tell(r, which); r.shown = t; _says(r, t); _emit(r); return {"ok": true, "text": t, "card": card(id)}
		"yes": return _agree(r, k.yes(r), "")
		"but":
			for m: Dictionary in k.buts(r): if m.id == which:
				if trust(r.party) < float(m.get("need", 0.0)): r.refused = r.get("refused", []) + [which]; r.shown = m.get("refuse", "No. That doesn't help me."); _says(r, r.shown); _emit(r); return {"ok": false, "text": r.text, "card": card(id)}
				return _agree(r, m, which)
			return b.no("What?")
		"later":
			var till := _ring_by(r); r.state = "callback"; r.called_back = true; r.due = till; r.held = "boss"; r.t_yes = b.time; r.terms = {"what": "word", "text": "a call back"}; r.word = book.word(_key(r), "You ring %s back" % short(r.party), "boss", r.who, till); _says(r, _form("later", ["Okay. But soon, please.", "Fine. I'll wait by the phone.", "Until %s, then." % b.clock(till)])); _emit(r); return {"ok": true, "text": r.text}
		"to": return _pass(r, which)
		"no":
			_end(r, "declined", "no"); believe(r.party, -1.0); k.on_no(r); _says(r, _form(r.kind + "no", k.after_no(r))); return {"ok": true, "text": r.text}
	return b.no("What?")
func _agree(r: Dictionary, m: Dictionary, but: String) -> Dictionary:
	var k := _kind(r); r.but = but; r.gain = float(m.get("gain", 5.0)); _promise(r, m.terms, "boss"); _says(r, _once(r, m.get("say", "Good. Thank you."))); if m.get("on_yes", true): k.on_yes(r)
	_emit(r); return {"ok": true, "text": r.text}
func _promise(r: Dictionary, t: Dictionary, by: String) -> void:
	r.terms = t.duplicate(true); r.state = "promised"; r.held = by; r.t_yes = b.time; r.due = float(t.get("due", r.by)); r.nudged = false
	r.word = book.word(about_key(r), _kind(r).words(r, r.terms), by, r.who, r.due); _look(r)
func _pass(r: Dictionary, who: String) -> Dictionary:
	if not who in _kind(r).hands(r) or not b.staff.p.has(who): return b.no("Who?")
	r.state = "passed"; r.held = who; r.t_yes = b.time; r.do_t = b.time + b.rng.randf_range(20.0, 45.0) + (50.0 if b.staff.busy(who) else 0.0); r.due = r.do_t + 30.0; r.terms = {"what": "word", "text": "an answer from %s" % OWN.get(who, b.staff.name_of(who))}; r.word = 0
	var t: String = _form("mine", ["Good. I'll find a moment for it.", "Okay. I'll fit it in tonight."]) if at_desk(r) else _form("pass", ["Put them through to me.", "Okay, I'll talk to %s." % short(r.party), "All right. I'm calling %s now." % short(r.party)]); b.say(who, t, "radio" if who != "liaison" else "desk"); _emit(r); return {"ok": true, "text": t}

# ------------------------------------------------------------------ somebody else sees to it
static func forgets(x: Dictionary) -> float: return clampf((float(x.tired) - 55.0) / 120.0, 0.0, 0.35) * (1.3 - float(x.skill))
func _takes(r: Dictionary) -> void:
	var k := _kind(r); var who: String = r.held; r.do_t = -1.0; if not b.staff.p.has(who): r.held = "boss"; return
	var fresh: bool = r.state == "passed"
	if fresh: r.word = 0; _promise(r, k.yes(r).terms, who)
	if b.rng.randf() < forgets(b.staff.p[who]): r.forgot = true; b.say(who, "%s: it's settled." % BossBrain.up(short(r.party)), "radio"); _emit(r); return      # he means it, and has forgotten it a minute later
	var was := b.mute; b.mute = true; var done := k.act(r, who); b.mute = was      # he tells you in one sentence, not once for every order he gives
	if at_desk(r): r.held = who if done else "boss"; b.say(who, "Okay. %s." % BossBrain.up(k.words(r, r.terms)) if done else "I can't find a time for %s." % k.thing(r), "desk")
	elif done: b.write(who, _form("told", ["I told %s yes. %s. It's under way.", "%s, that's fixed: %s.", "%s has my word: %s."]) % [BossBrain.up(short(r.party)) if _forms.told > 0 else short(r.party), k.words(r, r.terms)], "radio")
	elif fresh: b.say(who, BossBrain.up(_form("cannot", ["%s: can't be done. I've told %s.", "No way, not with %s. %s knows."]) % [k.thing(r), short(r.party)]), "radio"); believe(r.party, -1.0); book.settle(r.word, "back", "couldn't be done"); _end(r, "declined", "%s said no" % OWN.get(who, b.staff.name_of(who)))
	else: b.say(who, _form("cannot2", ["I don't see how, with %s. It's yours again.", "Not from here. You'll have to see to %s yourself."]) % k.thing(r), "radio"); r.held = "boss"
	_look(r); _emit(r)
## Later, from the page "Agreed"
func give(id: int, who: String) -> Dictionary:
	var r := one(id); if r.is_empty() or r.state != "promised" or not who in _kind(r).hands(r): return b.no("That isn't open any more.")
	r.held = who; r.forgot = false; r.do_t = b.time + b.rng.randf_range(12.0, 30.0) + (45.0 if b.staff.busy(who) else 0.0); var t := _form("give", ["Okay. %s.", "Got it: %s.", "All right, %s."]) % BossBrain.low(_kind(r).words(r, r.terms)); b.say(who, t, "radio" if who != "liaison" else "desk"); _emit(r); return b.yes(t)
func hands(id: int) -> Array: var r := one(id); return _kind(r).hands(r).filter(func(p: String) -> bool: return p != r.held and b.staff.p.has(p)) if not r.is_empty() and r.state == "promised" else []
## It won't work out. Early it costs little
func back(id: int) -> Dictionary:
	var r := one(id); if r.is_empty() or not r.state in ["promised", "callback", "passed"]: return b.no("That's over.")
	var k := _kind(r); var nice: bool = warm(r.party) and not r.nudged; if not nice: believe(r.party, -2.0 if not r.nudged else -3.5)
	book.settle(r.word, "back", "taken back")
	var mid := k.called_off(r) if r.state == "promised" else ""; _end(r, "let_go", "taken back at %s" % b.clock(b.time))
	if mid != "": _says(r, mid); return b.yes(mid)      # they stand in the middle of it: they clear up first
	k.on_no(r); _says(r, "Thanks for telling me. I'll find another way." if nice else _form("back", ["You said yes. Well. Better now than later.", "Then I have to find something else. Quickly.", "Okay. I'd already told everybody."])); return b.yes(r.text)
## A word with them: they say how it looks from their side. Whoever waits for your call gets it
func ring(id: int) -> Dictionary:
	var r := one(id); if r.is_empty(): return b.no("Nobody answers.")
	if r.state == "callback" and _too_late(r, true): return {"ok": true, "text": r.text}
	if r.state == "callback": book.settle(r.word, "kept"); r.state = "open"; r.since = b.time; r.word = 0; r.shown = r.get("first", r.text); _says(r, _form("ah", ["There you are. So, what do you say?", "Good that you call. And?", "I was waiting. Yes or no?"])); _emit(r); return {"ok": true, "text": r.text, "card": card(id)}
	if r.state == "promised": var l := look(r); r.rung = true; _says(r, "I can wait until %s." % b.clock(r.due) if l.state != "on" else "Looks good from here."); _emit(r); return b.yes(r.text)
	return b.no("They're not on the phone now.")

# ------------------------------------------------------------------ time
func look(r: Dictionary) -> Dictionary: return BossPromise.look(b, r.terms, r.x) if r.state == "promised" else {"state": "wait", "now": "", "busy": false, "due": -1.0}
func _look(r: Dictionary) -> Dictionary:
	var l := look(r); if r.state == "promised": r.now = l.now; r.stands = l.state; if l.due > r.due: r.due = l.due
	return l
func tick(dt: float) -> void:
	if b.get("book") == null: book.tick(b.time)
	for r: Dictionary in list: if not over(r): _tick(r, dt)
	for e: Dictionary in _soon.duplicate(): if b.time >= e.t: _soon.erase(e); var o := one(int(e.id)); if not o.is_empty(): _kind(o).happens(o, str(e.what))
	for k: String in faith: var base := 0.0 if k.begins_with("airline:") else 50.0; faith[k] = move_toward(float(faith[k]), base, dt * 4.0 / 3600.0)
	if not on: return
	_next -= dt; if _next > 0.0 or not b.reports("liaison", ""): return
	var got := offer(); _next = float(EVERY.get(b.level, 360.0)) * b.rng.randf_range(0.65, 1.35) if not got.is_empty() else 75.0      # nobody had a reason just now: a little later perhaps
## Plain data with a time, so that it survives the evening being put away
func soon(r: Dictionary, s: float, what: String) -> void: _soon.append({"t": b.time + s, "id": r.id, "what": what})
func _rang(r: Dictionary) -> void: if on and not at_desk(r): b.rang.emit(row(r))
func _quiet(r: Dictionary) -> void: if on and not at_desk(r): b.hung_up.emit(r.id, "gave up")
## What they wanted has gone meanwhile, or it has settled itself: nobody is asked for a yes that means nothing. Whoever is on the line says it, and it costs nothing
func _too_late(r: Dictionary, aloud := false) -> bool:
	var t := _kind(r).too_late(r); if t == "": return false
	var was: String = r.state; if r.word != 0: book.settle(r.word, "back", "too late")
	_end(r, "let_go", "too late"); if was == "rings": _quiet(r)
	elif was == "callback" and not aloud: _writes(r, t)
	else: _says(r, t)
	return true
func _tick(r: Dictionary, dt: float) -> void:
	var k := _kind(r); if r.state in ["rings", "open", "callback"] and _too_late(r): return
	match r.state:
		"rings":
			if r.get("pause", false):          # he waits until it is quiet
				if b.phones.may_ring(k.urgent): r.pause = false; r.since = b.time; rang.emit(r); _emit(r); _rang(r)
				elif b.time > r.by: _end(r, "missed", "Grace took a message"); k.on_no(r)
			elif b.phones.shock(): r.pause = true; _emit(r); _quiet(r)
			elif b.time - r.since > r.patience: _miss(r)
		"open": if b.time - r.since > LISTENS: _hangs_up(r)
		"callback": if b.time > r.due: _waited(r)
		"passed": if r.do_t >= 0.0 and b.time >= r.do_t: _takes(r)
		"promised":
			if r.do_t >= 0.0 and b.time >= r.do_t: _takes(r)
			if r.state != "promised": return
			k.step(r, dt); if r.state != "promised": return
			var l := _look(r)
			match l.state:
				"done": _kept(r, b.time <= r.due + 20.0 or r.get("began", false) or r.terms.what == "wait")
				"lost": _let_go(r, l.now)
				"fail": _broken(r)
				_:
					if l.busy: r.began = r.get("began", false) or b.time <= r.due + 60.0; return
					if b.time > r.due + clampf((r.due - r.t_yes) * 0.25, 120.0, 420.0): _broken(r)
					elif not r.nudged and not r.get("rung", false) and l.state == "wait" and b.time > (r.t_yes + r.due) * 0.5 and b.time - r.t_yes > 100.0: r.nudged = true; if not cold(r.party): _tells(r, _form(r.kind + "nudge", k.nudge(r))); _emit(r)      # whoever has given up on you does not ask any more
func _end(r: Dictionary, state: String, end: String) -> void: r.state = state; r.end = end; r.t1 = b.time; r.do_t = -1.0; _emit(r)
func _miss(r: Dictionary) -> void: believe(r.party, -2.0); _end(r, "missed", "nobody answered"); _kind(r).on_no(r); _quiet(r)
func _hangs_up(r: Dictionary) -> void:
	believe(r.party, -2.0); _says(r, _form("never", ["Never mind. I'll sort it out myself.", "You're busy, I can hear it. Forget it."])); _end(r, "missed", "no answer"); _kind(r).on_no(r)
## You had said you would ring
func _waited(r: Dictionary) -> void:
	believe(r.party, -5.0); book.settle(r.word, "broken", "no call"); r.word = 0
	if b.time > r.by - 90.0 or r.get("waited_once", false): _end(r, "broken", "you never called"); _kind(r).on_no(r); return
	r.waited_once = true; r.waited = true; r.calls += 1; r.state = "rings"; r.pause = true; r.since = b.time; r.by = maxf(r.by, b.time + 120.0); _emit(r)      # he rings again as soon as it is quiet
func _score(k: BossRequestKind, v: float, text: String) -> void:
	_points = _points.filter(func(p: Array) -> bool: return b.time - p[0] < 3600.0); var used := 0.0; for p: Array in _points: used += absf(p[1])
	v = clampf(v, -(MOST_POINTS - used), MOST_POINTS - used); if absf(v) < 0.05: return
	_points.append([b.time, v])
	if v > 0.0: b.day.good(k.fig, v, text)
	else: b.day.hit(k.fig, -v, text)
func _kept(r: Dictionary, in_time: bool) -> void:
	var k := _kind(r); var note: String = r.now; r.took = b.time - r.t_yes; believe(r.party, float(r.get("gain", 5.0)) if in_time else 1.0); book.settle(r.word, "kept", note if in_time else "late, " + note); _score(k, k.points if in_time else k.points * 0.3, "Kept: %s" % k.words(r, r.terms))
	_end(r, "kept" if in_time else "late", note); k.on_kept(r); var t := _form(r.kind + "thanks", k.thanks(r) if in_time else k.late(r)); r.text = t; r.log.append([b.time, r.who, t]); book.fact(_key(r), t, r.who, "told")      # nobody rings to say thank you: it stands in the book
func _broken(r: Dictionary) -> void:
	var k := _kind(r); believe(r.party, -7.0 if r.held == "boss" else -5.0); book.settle(r.word, "broken", r.get("now", "")); _score(k, -1.0, "Not kept: %s" % k.words(r, r.terms)); _end(r, "broken", r.get("now", "")); _tells(r, k.alone(r))
func _let_go(r: Dictionary, why: String) -> void: book.settle(r.word, "back", why); _end(r, "let_go", why)

# ------------------------------------------------------------------ how often, and what fits now
func offer() -> Dictionary:
	if open().size() >= int(OPEN_MOST.get(b.level, 3)) or not b.phones.may_ring(true): return {}
	var calm: bool = b.phones.may_ring()
	var large: bool = b.incidents.list.any(func(i: Dictionary) -> bool: return i.large and b.time - float(i.t0) < QUIET); var first: bool = list.is_empty() and b.cfg.get("boss_first", false); var l := []; var sum := 0.0
	for n: String in kinds:
		var k: BossRequestKind = kinds[n]; if not calm and not k.urgent or k.small and (large or b.director.phase == "breather") or first and not k.easy or b.time - _last.get(n, -1e9) < (SAME_PLANE if k.plane else SAME_KIND): continue
		if k.desk and not b.door.may(true): continue      # she comes in when there is a moment
		var f := k.find(); if f.is_empty() or b.time - _last.get(f.party, -1e9) < SAME_PARTY: continue
		var w: float = k.weight * (2.5 if touches(f.ref) else 1.0); sum += w; l.append([n, w])
	var x := b.rng.randf() * sum
	for c: Array in l: x -= c[1]; if x <= 0.0: return call_in(c[0])
	return {}
## The same thing is promised already: that is how two promises get in each other's way, without a script
func touches(f: Dictionary) -> bool:
	return open().any(func(r: Dictionary) -> bool: return ["cs", "stand", "pair", "machine", "person"].any(func(n: String) -> bool: return str(f.get(n, "")) != "" and (str(r.ref.get(n, "")) == str(f[n]) or str(r.terms.get(n, "")) == str(f[n]))))

# ------------------------------------------------------------------ the page "Agreed"
## {id, by, who, what, now, held, waits: it waits for you, over, state, party}, the next one first
func rows() -> Array:
	var o := []
	for r: Dictionary in list:
		if r.state in ["rings", "open"]: continue
		var end := over(r); var mine: bool = r.held == "boss"; var t := {"id": r.id, "by": r.due if r.due >= 0.0 else r.by, "who": name_of(r.party), "what": _kind(r).words(r, r.terms) if r.terms.get("what", "word") != "word" else BossBrain.up(str(r.terms.get("text", _kind(r).about(r)))), "now": r.end if end else str(r.get("now", "")), "held": r.held, "waits": not end and mine and (r.state == "callback" or r.get("stands", "") == "wait"), "over": end, "state": r.state, "party": r.party}
		if r.state == "callback": t.now = "waits for your call"
		if r.state == "passed": t.now = "%s talks to them" % OWN.get(r.held, r.held)
		o.append(t)
	o.sort_custom(func(p: Dictionary, s: Dictionary) -> bool: return p.by < s.by if p.over == s.over else not p.over); return o

# ------------------------------------------------------------------ from evening to evening
func save() -> Dictionary: return {"v": 1, "list": list.duplicate(true), "faith": faith.duplicate(), "id": _id, "next": _next, "last": _last.duplicate(), "points": _points.duplicate(true), "soon": _soon.duplicate(true), "book": book.save() if b.get("book") == null else {}}
## Laid out again, `hours` later. A call that was on the line rings once more; a plane that has gone meanwhile takes its promise with it
func lay(d: Variant, hours := 0.0) -> void:
	if not d is Dictionary: return
	list.clear(); _id = maxi(FIRST, int(Keep.fit(FIRST, d.get("id")))); _next = float(Keep.fit(_next, d.get("next"))); if d.get("book") is Dictionary and not d.book.is_empty() and b.get("book") == null: book.lay(d.book)
	for k: Variant in Keep.fit({}, d.get("faith")): if d.faith[k] is float or d.faith[k] is int: faith[str(k)] = float(d.faith[k])
	for k: Variant in Keep.fit({}, d.get("last")): if d.last[k] is float or d.last[k] is int: _last[str(k)] = float(d.last[k])
	_soon = Keep.fit([], d.get("soon")).filter(func(e: Variant) -> bool: return e is Dictionary and e.has_all(["t", "id", "what"]) and hours < 0.75)
	_points = Keep.fit([], d.get("points")).filter(func(e: Variant) -> bool: return e is Array and e.size() == 2)
	for r: Variant in Keep.fit([], d.get("list")):
		if not r is Dictionary or not r.has_all(["id", "kind", "party", "state", "ref", "x", "terms", "t", "by", "due"]) or not kinds.has(r.kind): continue
		r = r.duplicate(true); r.id = int(r.id); r.word = int(r.get("word", 0)); _id = maxi(_id, r.id + 1); list.append(r); if over(r): continue
		if hours >= 0.75: _let_go(r, "the others saw to it"); continue
		if r.state == "open": r.state = "rings"; r.calls = int(r.calls) + 1
		if r.state == "rings": r.since = b.time + 20.0
		if r.state == "promised": _kind(r).again(r)
