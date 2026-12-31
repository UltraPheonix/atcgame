class_name BossPhones
extends RefCounted
## The telephones on the desk: who rings and what they want, and whom one can call. Nobody has to answer. Who is left ringing often enough thinks his part.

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
		b = v; if v == null and air != null: air.b = null
var trust := {"center": 60.0, "airlines": 55.0, "police": 65.0, "press": 50.0, "town": 55.0}
var log: Array = []
var _wait: Array = []
var _next := 200.0
var _id := 1
var _talk := {}
const PATIENCE := [50.0, 90.0]           ## how long somebody lets it ring, in seconds. Nobody gives up before one could have reached for the phone
var _said: Array = []                   ## numbers of the last calls: nobody rings twice about the same thing in one evening

var air: BossAirlines                   ## the airlines and their flights

func _init(brain: BossBrain) -> void: b = brain; air = BossAirlines.new(b)
static func caller(c: Dictionary) -> String: return c.get("name", WHO[c.who][0])
func waiting() -> Array: return _wait.map(func(c): return {"id": c.id, "who": c.who, "name": caller(c), "ref": c.get("ref", {}), "about": c.about, "line": WHO[c.who][1], "rings_s": b.time - c.t, "incident": 0, "decision": 0})
func trust_words(who: String) -> String: var t: float = trust.get(who, 50.0); return "They believe you" if t > 70.0 else ("They're polite" if t > 45.0 else ("They're losing patience" if t > 25.0 else "They don't trust you"))
func book() -> Array:
	var o := [{"id": "center", "name": WHO.center[0], "can": [{"id": "fewer", "label": "Fewer planes for 15 minutes", "ok": true}, {"id": "stop", "label": "None for 10 minutes", "ok": true}, {"id": "more", "label": "We can take more again", "ok": true}]}, {"id": "airline", "name": WHO.airline[0], "can": [{"id": "news", "label": "Tell them what's going on", "ok": true}]}, {"id": "press", "name": WHO.press[0], "can": [{"id": "news", "label": "Tell them what we know", "ok": true}]}]
	for s in BossIncidents.SERVICE: o.append({"id": s, "name": BossIncidents.SERVICE[s][0], "can": [{"id": "come", "label": "Please come", "ok": not b.incidents.list.is_empty()}]})
	for r in ["technician", "controller", "airfield", "security", "ramp", "electrician"]: if not b.staff.p.has("extra_" + r): o.append({"id": "extra_" + r, "name": "One more %s from home" % r, "can": [{"id": "come", "label": "Please come in", "ok": true}]})
	return o
func pick_up(id: int, _sure := false) -> Dictionary:
	for c in _wait:
		if c.id != id: continue
		if b.decisions.size() >= 3: return b.no("Three people are waiting for an answer already.")
		_wait.erase(c); log.append({"t": b.time, "name": caller(c), "text": c.text, "how": "answered"}); _talk = c; b.hung_up.emit(id, "answered"); b.say(c.who, c.text, "phone")
		b.ask({"kind": "call", "team": "liaison", "who": c.who, "via": "phone", "title": "%s: %s" % [caller(c), c.about], "name": caller(c), "ref": c.get("ref", {}), "text": c.text, "facts": [], "options": c.opts.map(func(o): return {"id": o[0], "label": o[1], "note": o[2], "ok": true}), "by_itself": "Grace answers for you", "effects": c.opts, "call": id}); b.touch("calls"); return b.yes(c.text)      # he has said it already: once is enough
	return b.no("They've hung up.")
func hang_up(id: int, _sure := false) -> Dictionary:
	_talk = {}; for c in _wait: if c.id == id: _wait.erase(c); _miss(c, 0.5); b.hung_up.emit(id, "done"); return b.yes("Click.")
	b.hung_up.emit(id, "done"); return b.yes("Click.")
func ring(who: String, what: String, sure := false) -> Dictionary:
	log.append({"t": b.time, "name": WHO.get(who, [who.capitalize()])[0], "text": what, "how": "made"})
	if who.begins_with("extra_"): return b.staff.extra(who.trim_prefix("extra_"))
	match who + "." + what:
		"center.fewer": b.runways.set_rate(20); return b.yes("Bay Center. Fewer it is, for a while.", "center")
		"center.stop": return stop(10.0, sure)
		"center.more": b.w.stop_until = 0.0; b.runways.set_rate(32); return b.yes("Good to hear. We'll send them.", "center")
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
	air.tick(dt)
	for c in _wait.duplicate(): if b.time - c.t > c.patience: _wait.erase(c); _miss(c); b.hung_up.emit(c.id, "gave up"); b.touch("calls")
	_next -= dt; if _next > 0.0 or not b.reports("liaison", ""): return
	_next = b.rng.randf_range(170.0, 330.0) / b.lv.speed; if _wait.size() >= 2 or not b.fx_none("phones"): return
	var n := b.rng.randi() % CALLS.size(); while n in _said and _said.size() < CALLS.size(): n = (n + 1) % CALLS.size()
	if CALLS[n][0] == "press" and b.incidents.done.is_empty(): return
	if call_in(n).is_empty(): _next = 40.0      # no flight has such a trouble now
## Somebody rings about number n of CALLS
func call_in(n: int) -> Dictionary:
	if n < 0 or n >= CALLS.size(): return {}
	if CALLS[n][0] == "airline": return air.ring(CALLS[n][1])
	_said.append(n); if _said.size() > CALLS.size() * 2 / 3: _said.pop_front()
	var q: Array = CALLS[n]; var c := {"id": _id, "who": q[0], "about": q[1], "text": q[2], "opts": q[3], "t": b.time, "patience": b.rng.randf_range(PATIENCE[0], PATIENCE[1])}; _id += 1; _wait.append(c); b.rang.emit(waiting()[-1]); b.touch("calls"); return c
