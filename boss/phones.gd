class_name BossPhones
extends RefCounted
## The telephones on the desk: who rings and what they want, and whom one can call. Nobody has to answer. Who is left ringing often enough thinks his part.
## Few calls, and every one of them matters:
##   Only what costs or changes something in the airport rings (_real). Everything else goes to Grace: she settles it and writes one line in the book (GRACE)
##   One caller at a time, and APART between two of them. Only an emergency may ring while somebody else does. Nobody at all in the first minute after something large has happened (may_ring)
##   A call ends everywhere at once: answered, hung up or run out, it is gone from the telephone, from the Talk screen and from the questions (_over)

const WHO := {"center": ["Bay Center", "red"], "airline": ["The airlines' duty desk", "outside"], "police": ["Police", "outside"], "hospital": ["City hospital", "outside"], "firm": ["Electricity company", "outside"], "press": ["Halden Bay News", "outside"], "town": ["The town hall", "outside"], "terminal": ["Terminal desk", "inside"], "fence": ["Fence firm", "outside"]}
## who, about, what they say, options [id, label, note, effect]
const CALLS := [
	["center", "wants to know your landing rate", "We have a wave coming. How many can you take in the next hour?", [["more", "Thirty-four an hour", "Everybody has to be awake", "rate:34"], ["same", "As we agreed", "", ""], ["less", "Twenty-four an hour", "Delays, but room to breathe", "rate:24"]]],
	["airline", "wait", "", []],         # an airline always speaks about one of its flights that is here or on its way: boss/airline_calls.gd says which, and what
	["airline", "gate", "", []],
	["town", "noise over the houses", "They're flying over the old town again, and our phones haven't stopped ringing.", [["sorry", "I'm sorry, the wind decides that", "", "town:2"], ["less", "Fewer at night", "Center gets twenty-six", "rate:26,town:6"]]],
	["press", "has heard something", "People are posting pictures of your runway. What's going on over there?", [["true", "Tell them, short and true", "", "press:5"], ["later", "No time now", "", "press:-5"]]],
	["terminal", "the cleaning company", "One of our people slipped on the wet floor. He's fine. Should we write it up?", [["yes", "Yes, please", "", "people:0.5"], ["no", "Never mind", "", "people:-0.5"]]],
	["hospital", "a helicopter is coming", "We're sending you a helicopter in half an hour. It needs a stand near the road.", [["yes", "It can come", "", "people:1"], ["later", "Later, please", "They will remember", "people:-1.5"]]],
	["fence", "offers their work", "We're on your street with the truck anyway. Want us to check the whole fence? It's two thousand.", [["yes", "Yes, please", "2 thousand", "fence"], ["no", "Not today", "", ""]]],
	["firm", "works on the line tomorrow", "We'd like to test one of your two lines. Ten minutes, now or never.", [["yes", "Go ahead", "No spare line meanwhile", "machines:1"], ["no", "Not in this weather", "", ""]]],
	["airline", "fuel", "", []],
]

var b: BossBrain:
	set(v):
		b = v; if v != null: return
		if air != null: air.b = null
		if requests != null: requests.release()
		if claims != null: claims.b = null; claims.q = null
		requests = null; claims = null
var trust := {"center": 60.0, "airlines": 55.0, "police": 65.0, "press": 50.0, "town": 55.0}
var log: Array = []
var _wait: Array = []
var _next := 200.0
var _id := 1
var _talk := {}
const PATIENCE := [50.0, 90.0]           ## how long somebody lets it ring, in seconds. Nobody gives up before one could have reached for the phone
const AGAIN := 5400.0                    ## s until somebody rings about the same thing again
const APART := 90.0                      ## s of quiet between two calls, from the end of one to the next
const SHOCK := 60.0                      ## s after something large has happened in which nobody rings
## What Grace settles herself: number of CALLS -> her line in the book
const GRACE := {4: "Halden Bay News asked what's going on. I told them what everybody can see from the road.", 5: "Somebody slipped on the wet floor in the terminal. He's fine. I've written it up.", 6: "The hospital wanted to know where a helicopter could land. I told them.", 8: "The electricity company wanted to test a line. I told them: not tonight."}
var _last := {}                         ## number of CALLS -> when it was last heard
var _used := -1e9                        ## when the line was last in use

var air: BossAirlines                   ## the airlines and their flights: numbers 1, 2 and 9 of CALLS
var requests: BossRequests = null        ## what people want from you about real things (boss/requests.gd). They ring instead of the calls above. Null with cfg "boss_requests": false (tests, and what it was before): then the calls above ring
var claims: BossClaims = null            ## somebody of yours is wanted in two places, and one of them is a word you have given (boss/claims.gd)

func _init(brain: BossBrain) -> void:
	b = brain; air = BossAirlines.new(b); if BossRequests.LIVE and b.cfg.get("boss_requests", true): requests = BossRequests.new(b); claims = BossClaims.new(b, requests)
static func caller(c: Dictionary) -> String: return c.get("name", WHO[c.who][0])
const HOME := {"technician": "a technician", "controller": "a controller", "airfield": "an airfield driver", "security": "a guard", "ramp": "a loader for the ramp", "electrician": "an electrician"}
## What he has asked for on the telephone, as it stands on the screen and in the log
const DID := {"center.fewer": "Asked Bay Center for fewer planes", "center.stop": "Asked Bay Center to stop the landings", "center.more": "Told Bay Center that we can take more", "airline.news": "Told the airlines what's going on", "press.news": "Told the paper what we know",
	"ambulance.come": "Called an ambulance", "police.come": "Called the police", "firm.come": "Called the repair firm", "tanker.come": "Called the fuel tanker", "buses.come": "Called the buses", "town_fire.come": "Called the town's fire engine"}
static func did(who: String, what: String) -> String: return "Called in %s from home" % HOME[who.trim_prefix("extra_")] if who.begins_with("extra_") else str(DID.get(who + "." + what, "Called %s" % BossBrain.low(str(WHO.get(who, [who])[0]))))
func waiting() -> Array: return (requests.waiting() if requests != null else []) + _wait.map(func(c): return {"id": c.id, "who": c.who, "name": caller(c), "ref": c.get("ref", {}), "about": c.about, "line": WHO[c.who][1], "rings_s": b.time - c.t, "incident": 0, "decision": 0})
func book() -> Array:
	var o := [{"id": "center", "name": WHO.center[0], "can": [{"id": "fewer", "label": "Fewer planes for 15 minutes", "ok": true}, {"id": "stop", "label": "None for 10 minutes", "ok": true}, {"id": "more", "label": "We can take more again", "ok": true}]}, {"id": "airline", "name": WHO.airline[0], "can": [{"id": "news", "label": "Tell them what's going on", "ok": true}]}, {"id": "press", "name": WHO.press[0], "can": [{"id": "news", "label": "Tell them what we know", "ok": true}]}]
	for s in BossIncidents.SERVICE: o.append({"id": s, "name": BossIncidents.SERVICE[s][0], "can": [{"id": "come", "label": "Please come", "ok": not b.incidents.list.is_empty()}]})
	for r in ["technician", "controller", "airfield", "security", "ramp", "electrician"]: if not b.staff.p.has("extra_" + r): o.append({"id": "extra_" + r, "name": "Call in %s from home" % HOME[r], "can": [{"id": "come", "label": "Please come in", "ok": true}]})
	return o
func pick_up(id: int, _sure := false) -> Dictionary:
	if requests != null and id >= BossRequests.FIRST: return _open(id)
	for c in _wait:
		if c.id != id: continue
		_wait.erase(c); log.append({"t": b.time, "name": caller(c), "text": c.text, "how": "answered"}); _talk = c; c.at = b.time; b.hung_up.emit(id, "answered"); b.say(c.who, c.text, "phone")
		b.ask({"kind": "call", "team": "liaison", "who": c.who, "via": "phone", "title": "%s: %s" % [caller(c), c.about], "name": caller(c), "ref": c.get("ref", {}), "text": c.text, "facts": [], "options": c.opts.map(func(o): return {"id": o[0], "label": o[1], "note": o[2], "ok": true}), "by_itself": "Grace answers for you", "effects": c.opts, "call": id}); b.touch("calls"); return b.yes(c.text)      # he has said it already: once is enough
	return b.no("They've hung up.")
## A request on the line: everything one can say is an option of one decision. After a question or a refusal it stands there again with what is left
func _open(id: int) -> Dictionary:
	var q := requests.one(id); if q.is_empty(): return b.no("They've hung up.")
	var here: bool = BossRequests.at_desk(q); var was := _talk; if not here: _talk = {"id": id, "at": b.time, "who": q.who, "text": ""}      # whoever is on the line is always heard (boss/lines.gd)
	var r := requests.pick_up(id); if not r.get("ok", false): _talk = was; return r
	if not here: _talk.text = q.text; log.append({"t": b.time, "name": BossRequests.name_of(q.party), "text": q.text, "how": "answered"}); b.hung_up.emit(id, "answered")
	_card(id); return r
## You ring somebody you have agreed something with. Whoever waits for your call has his question in front of you again
func call_back(id: int, _sure := false) -> Dictionary:
	if requests == null: return b.no("Nobody answers.")
	var open_: bool = requests.one(id).get("state", "") == "callback"
	var q := requests.one(id); if not q.is_empty() and not BossRequests.at_desk(q): _talk = {"id": id, "at": b.time, "who": q.who, "text": ""}; log.append({"t": b.time, "name": BossRequests.name_of(q.party), "text": "", "how": "made", "line": "Called %s back" % BossRequests.short(q.party) if open_ else "Called %s" % BossRequests.short(q.party)})
	var r := requests.ring(id); if open_ and r.get("ok", false): _card(id)
	return r
func _card(id: int) -> void:
	var c := requests.card(id); if c.is_empty(): return
	if BossRequests.at_desk(requests.one(id)): b.talk.waiting[c.who] = {"text": c.text, "options": c.options.map(func(o: Dictionary) -> Dictionary: return {"id": o.id, "label": o.label, "do": func() -> void: requests.say(id, o.id); _card(id)}), "t": b.time, "matter": "request"}; b.touch("staff"); return
	b.ask({"kind": "call", "team": "liaison", "who": c.who, "via": "phone", "title": c.name, "name": c.name, "text": c.text, "options": c.options, "by_itself": "They hang up", "waits": 1e9, "call": id, "effects": c.options.map(func(o: Dictionary) -> Array: return [o.id, "", "", func() -> void: requests.say(id, o.id); _card(id)])}); b.touch("calls")
## You put the receiver down. Whoever has had no answer yet gets it from Grace, and nothing of the call stays behind
func hang_up(id: int, _sure := false) -> Dictionary:
	if int(_talk.get("id", -1)) == id and b.time - float(_talk.get("at", -1e9)) < 2.0: return b.yes("Click.")      # answered on the screen, too far from the telephone: the receiver falls back at once, and the caller is still there
	var r: Dictionary = requests.one(id) if requests != null else {}
	if r.get("state", "") == "rings": requests._miss(r); return b.yes("Click.")
	if r.get("state", "") == "open" and b.time - r.since < 0.5: return b.yes("")      # you have only just asked him something: he is talking
	if r.get("state", "") == "open": requests._hangs_up(r)
	_talk = {}; for c in _wait: if c.id == id: _wait.erase(c); _miss(c, 0.5); b.hung_up.emit(id, "done"); return b.yes("Click.")
	_over(id); b.hung_up.emit(id, "done"); return b.yes("Click.")
func _over(id: int) -> void:
	for d: Dictionary in b.decisions.duplicate():
		if int(d.call) != id: continue
		if id >= BossRequests.FIRST or d.options.is_empty(): b.decisions.erase(d); b.touch("incidents"); b.touch("calls")
		else: b.answer(d.id, d.options[-1].id, "team")

# ------------------------------------------------------------------ when somebody may ring
func shock() -> bool: return b.incidents.list.any(func(i: Dictionary) -> bool: return i.large and b.time - float(i.t0) < SHOCK)
## Somebody rings, or is on the line
func busy() -> bool: return not waiting().is_empty() or b.decisions.any(func(d: Dictionary) -> bool: return int(d.call) != 0) or requests != null and requests.list.any(func(r: Dictionary) -> bool: return r.state == "open")
func may_ring(urgent := false) -> bool: return not shock() and b.fx_none("phones") and (urgent or not busy() and b.time - _used >= APART)
## Grace settles it, or takes a message. One line in the book, and nobody says a word
func grace(who: String, text: String) -> void:
	var k: Variant = b.get("book")
	if k is BossBook: k.fact("caller:" + who, text, "liaison", "told")
	else: b.happened("note", "Grace: " + text, "ops", "info")
## Is it about something that is there now, and would an answer change it?
func _real(n: int) -> bool:
	match n:
		0: return Sim.closed_runways.is_empty()
		1, 2, 9: return air.has_case(CALLS[n][1])
		3: return b.runways.rate > 26 and (Sim.hour >= 20.0 or Sim.hour < 6.0)
		7: return b.upkeep.cond.fence < 75.0
	return false
func ring(who: String, what: String, sure := false) -> Dictionary:
	log.append({"t": b.time, "name": WHO.get(who, [who.capitalize()])[0], "text": what, "how": "made", "line": did(who, what)})
	if who.begins_with("extra_"): return b.staff.extra(who.trim_prefix("extra_"))
	match who + "." + what:
		"center.fewer": return b.runways.fewer(20, 900.0)
		"center.stop": return stop(10.0, sure)
		"center.more": return b.runways.more(32)
		"airline.news": trust.airlines = minf(100.0, trust.airlines + 4.0); b.day.good("people", 0.8, "The airlines know what's going on"); return b.yes("Thank you for telling us.", "airline")
		"press.news":
			trust.press = minf(100.0, trust.press + 4.0); for i in b.incidents.list: if i.kind == "press": b.incidents.order(i.id, "tell:press")
			return b.yes("Thank you. That's how we'll write it.", "press")
	if BossIncidents.SERVICE.has(who): return b.incidents.call_to(who)
	return b.no("Nobody answers.")
func stop(minutes: float, sure := false) -> Dictionary:
	if not sure: return b.ask_sure("Then nobody lands for %d minutes. Are you sure?" % int(minutes), "center")
	b.w.stop_until = Sim.time + minutes * 60.0; trust.center = maxf(0.0, trust.center - 6.0); b.day.hit("on_time", minutes * 0.25, "No landings for %d minutes" % int(minutes))
	for i in b.incidents.list: if i.kind == "holding": i._hold = minf(i._hold, 0.3)
	return b.yes("Bay Center. We'll keep them all. %d minutes." % int(minutes), "center")
func _miss(c: Dictionary, k := 1.0) -> void: log.append({"t": b.time, "name": caller(c), "text": c.about, "how": "missed"}); var q: String = {"center": "center", "airline": "airlines", "police": "police", "press": "press"}.get(c.who, "town"); trust[q] = maxf(0.0, trust[q] - 4.0 * k)
## What an option does: "rate:24,town:6"
func effect(e: String) -> void:
	for x in e.split(",", false):
		var k := x.get_slice(":", 0); var v := float(x.get_slice(":", 1)) if ":" in x else 0.0
		if k == "rate": b.runways.set_rate(int(v))
		elif trust.has(k): trust[k] = clampf(trust[k] + v, 0.0, 100.0)
		elif b.day.fig.has(k) and v > 0.0: b.day.good(k, v, "A call was answered well")
		elif b.day.fig.has(k): b.day.hit(k, -v, "A call that went badly")
		elif k == "fence": b.day.spend(2.0, "Fence firm"); b.upkeep.cond.fence = 95.0
func tick(dt: float) -> void:
	air.tick(dt); if busy(): _used = b.time
	for c in _wait.duplicate():
		if shock(): _wait.erase(c); _last.erase(c.get("n", -1)); grace(c.who, "%s rang: %s. I said that you'll have time later." % [caller(c), c.about]); b.hung_up.emit(c.id, "gave up"); b.touch("calls")      # something large has happened: she takes a message, and nobody minds
		elif b.time - c.t > c.patience: _wait.erase(c); _miss(c); b.hung_up.emit(c.id, "gave up"); b.touch("calls")
	if requests != null: requests.tick(dt); _clean()
	if claims != null: claims.play(dt)
	if not _talk.is_empty() and not b.decisions.any(func(d: Dictionary) -> bool: return int(d.call) == int(_talk.id)): var id: int = _talk.id; _talk = {}; b.hung_up.emit(id, "done"); b.touch("calls")      # it is said: the receiver goes down by itself
	if requests != null and requests.on: return           # they ring instead of the nine calls above
	_next -= dt; if _next > 0.0 or not b.reports("liaison", ""): return
	var l := range(CALLS.size()).filter(func(n: int) -> bool: return b.time - float(_last.get(n, -1e9)) > AGAIN and (GRACE.has(n) or _real(n)) and (n != 4 or not b.incidents.done.is_empty()) and (GRACE.has(n) or not log.any(func(e: Dictionary) -> bool: return e.name == WHO[CALLS[n][0]][0] and e.how != "made" and b.time - e.t < AGAIN)))      # the log is saved with the evening: nobody rings again only because you were away
	if l.is_empty() or not may_ring(): _next = 45.0; return
	_next = b.rng.randf_range(600.0, 1000.0) / b.lv.speed; var n: int = l[b.rng.randi() % l.size()]
	if GRACE.has(n): _last[n] = b.time; grace(CALLS[n][0], GRACE[n])
	else: call_in(n)
## What is over with the requests is over on the screens too
func _clean() -> void:
	for d: Dictionary in b.decisions.duplicate(): if int(d.call) >= BossRequests.FIRST and requests.one(d.call).get("state", "") != "open": b.decisions.erase(d); b.touch("incidents")
	for who: String in b.talk.waiting.keys(): if b.talk.waiting[who].matter == "request" and not requests.list.any(func(r: Dictionary) -> bool: return r.state == "open" and r.party == "own:" + who): b.talk.waiting.erase(who); b.touch("staff")
	for c: Dictionary in requests.waiting(): if c.line == "desk" and not b.talk.waiting.has(c.who): b.door.last = b.time; _open(c.id)      # one of your own does not ring, she stands there
## Somebody rings about number n of CALLS
func call_in(n: int) -> Dictionary:
	if n < 0 or n >= CALLS.size(): return {}
	if CALLS[n][0] == "airline":
		var o := air.ring(CALLS[n][1]); if not o.is_empty(): o.n = n; _last[n] = b.time; _used = b.time
		return o
	_last[n] = b.time; _used = b.time
	var q: Array = CALLS[n]; var c := {"id": _id, "n": n, "who": q[0], "about": q[1], "text": Firm.said(q[2]), "opts": q[3].map(func(o: Array) -> Array: return [o[0], o[1], str(o[2]).replace("2 thousand", Firm.price(2.0)), o[3]]), "t": b.time, "patience": b.rng.randf_range(PATIENCE[0], PATIENCE[1])}; _id += 1; _wait.append(c)
	b.rang.emit(waiting()[-1]); b.touch("calls"); return c
