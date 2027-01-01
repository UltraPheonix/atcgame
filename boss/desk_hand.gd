class_name BossHand
extends RefCounted
## What the boss has chosen on his screens: the incident, person, plane, stand, system, bar, camera, and what he does with it. All screens (boss/panels/) read and write the same thing,
## so what one touches on Gates is lit on Airport too.
##   var hand := BossDeskTop.it.hand
##   hand.incident()                    the open line on Incidents ({} = none);   hand.question()   or a question of somebody
##   hand.take("incident", 17)          a touch on the glass chooses it
##   hand.give("tow", func(sure): return b.gates.tow(...))      gives an order. When somebody asks back first, hand.asks("tow") is true for a while and the same button then says "Yes, do it"

signal chosen(what: String)              ## "incident" "person" "plane" "stand" "system" "bar" "camera" "sky" "airport" "people" "gates" "systems" "next": something else is in the hand

const GROUPS := {"all": [], "power": ["Electricity"], "computers": ["Cooling", "Computers"], "building": ["Building", "Radio", "Safety"], "runways": ["Runways", "Lights", "Landing aids", "Weather"], "ramp": ["Apron"]}
const NOBODY := "Nobody reports to this desk. That starts with boss mode."

var desk: BossDeskTop
var incident_id := 0                     ## 0 = the top one
var question_id := 0                     ## a question of somebody (b.decisions) instead of an incident
var person := ""
var plane := ""
var stand := ""
var system := ""
var bar := {}                            ## {slot} a planned job, or {machine} one that is due
var shift_min := 0.0                     ## how far the bar has been pushed, not yet confirmed
var incidents_page := "open"             ## Incidents: "open", "over" today, "log"
var incidents_show := "all"              ## which of the open ones: "all" "mine" "quiet" (nobody has said anything for a while) "aside"
var log_show := "all"                    ## and of the log: "all" "one" (the open incident) "orders" "calls" "machines" "runways" "ramp" "people"
var people_page := "now"
var talk_page := "channels"              ## Talk: "channels" the voice system, "talk" to one of them, "calls" the telephones, "agreed" what you have promised, "all" to a whole team
var channel := "all"                     ## the team one speaks to on that page
var gates_page := "terminal"
var systems_page := "all"
var hours := 3
var sky := {"range": 30, "rain": true, "holding": true, "fuel": false}
var airport := {"show": "teams", "zoom": 1.0}
var camera := {"picture": 1, "pan": 0.0, "tilt": 0.0, "zoom": 1.0, "follow": true}
var _kept := {}                          ## what the lamps ask for again and again, for a moment: {name: [until ms, value]}
var said := ""                           ## the last answer, also shown as a message
var _asks := {"key": "", "until": 0, "text": ""}      ## somebody has asked back, and waits for a second yes

func _init(d: BossDeskTop) -> void: desk = d
static func b() -> BossBrain: return BossMode.brain

func forget() -> void: incident_id = 0; question_id = 0; person = ""; plane = ""; stand = ""; system = ""; bar = {}; shift_min = 0.0

## Chooses something: from the glass, from a knob, from anywhere.
func take(what: String, value: Variant) -> void:
	match what:
		"incident": incident_id = int(value); question_id = 0; if b() != null: b().clerk.opened(incident_id)      # now he has seen it: its mark stops blinking
		"question": question_id = int(value); what = "incident"
		"person": person = str(value)
		"plane": plane = str(value); stand = ""      # which gate it goes to is his choice: none is filled in
		"stand": stand = str(value)
		"system": system = str(value); if b() != null and b().incidents.found != null: b().incidents.found.glance(system)      # who opens it reads its needles
		"bar": bar = value; shift_min = 0.0
		"camera": camera.picture = int(value)
	_kept.clear(); chosen.emit(what)

## The same question within a fifth of a second gets the same answer (the lamps ask often, the brain has better things to do).
func _keep(k: String, f: Callable) -> Variant:
	var now := Time.get_ticks_msec(); if _kept.has(k) and _kept[k][0] > now: return _kept[k][1]
	var v: Variant = f.call(); _kept[k] = [now + 200, v]; return v

func tell(t: String, how := "info") -> void: said = t; Bus.toast.emit(t, how)
## Gives an order; `f` gets true when it is meant. The same order again within a few seconds means it. words: how he says it, for the talk with the one who answers
func give(key: String, f: Callable, words := "") -> bool:
	if b() == null: tell(NOBODY); return false
	b().clerk.asking = words; var r: Dictionary = f.call(asks(key)); b().clerk.asking = ""; _asks.key = ""; _kept.clear(); said = str(r.get("text", ""))
	if r.get("sure", false) and not r.get("ok", true): _asks = {"key": key, "until": Time.get_ticks_msec() + 9000, "text": said}; Bus.toast.emit(said, "warn"); return false
	if said not in ["", "Done."]: Bus.toast.emit(said, "info" if r.get("ok", true) else "warn")
	return bool(r.get("ok", true))
func asks(key: String) -> bool: return key != "" and _asks.key == key and int(_asks.until) > Time.get_ticks_msec()

static func _next_of(l: Array, now: String, way: int) -> String:
	if l.is_empty(): return ""
	var i := l.find(now); return str(l[posmod(i + way, l.size())] if i >= 0 else l[0 if way > 0 else -1])

# ================================================================== incidents
func incident() -> Dictionary: return BossClerk.once("incident", _incident)
func _incident() -> Dictionary:
	if b() == null: return {}
	var i := b().incidents.get_one(incident_id); if not i.is_empty() and i.state != "closed": return i
	var l: Array = incidents(); if l.is_empty(): l = b().incidents.open()
	return l[0] if not l.is_empty() else {}
## The open ones as they stand on the screen: what waits for him, what somebody is on, what he has put aside; and only the ones he wants to see
func incidents() -> Array:
	if b() == null: return []
	var l: Dictionary = b().clerk.lists(); return {"mine": l.mine, "quiet": l.quiet, "aside": l.aside}.get(incidents_show, l.mine + l.held + l.aside)
## The book of numbers behind one of the three phones
func numbers(line_: String) -> Array:
	var o := []
	for p: Dictionary in b().phones.book():
		var l := "red" if p.id == "center" else ("inside" if str(p.id).begins_with("extra_") else "outside"); if l != line_ and line_ != "": continue
		for c: Dictionary in p.can: o.append({"id": "%s|%s" % [p.id, c.id], "label": c.label if l == "red" else p.name, "note": "" if l == "red" else c.label, "ok": c.ok, "why": "Nothing for them to do now" if not c.ok else "", "group": "dial"})
	return o
func dial(who: String, what: String) -> void: give("dial" + who + what, func(sure: bool) -> Dictionary: return b().phones.ring(who, what, sure)); chosen.emit("phone")
func say_to(ch: String, id: String) -> void: give("say" + ch + id, func(_s: bool) -> Dictionary: return b().desk.speak(ch, id)); chosen.emit("phone")
## Takes the phone that rings off its hook
func pick_up(id: int) -> void:
	if b() == null: tell(NOBODY); return
	if desk != null: for t: BossTelephone in desk.phones.values(): if t.call_().get("id", -1) == id and not t.up: t.lift(); return
	b().phones.pick_up(id)
## Everything one can order about the chosen incident, always in the same order, so that a finger never presses something else than it meant
func orders() -> Array: return _keep("orders", _orders)
func _orders() -> Array:
	var i := incident(); if i.is_empty(): return []
	var l: Array = b().incidents.orders(i.id); var ways: Array = i._ways.map(func(w: Dictionary) -> String: return str(w.id)); var people: Array = b().staff.p.keys()
	var place := func(o: Dictionary) -> int: return (people.find(o.who) if o.group in ["send", "hand"] else 100 + (ways.find(o.id) if ways.has(o.id) else 50)) + (1000 if o.group == "hand" else 0)
	l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return place.call(x) < place.call(y)); return l
func order(oid: String) -> void:
	var i := incident(); if i.is_empty(): return
	incident_id = i.id; b().clerk.opened(i.id); give(order_key(i, oid), func(sure: bool) -> Dictionary: return b().incidents.order(i.id, oid, sure), b().clerk.words_of(b().incidents.order_label(i, oid) + ".")); chosen.emit("incident")
static func order_key(i: Dictionary, oid: String) -> String: return "order%d%s" % [i.id, oid]
func answer(q: Dictionary, oid: String) -> void: give("answer%d%s" % [q.id, oid], func(_s: bool) -> Dictionary: return b().answer(q.id, oid)); question_id = 0; chosen.emit("incident")
## The question that is open, {} = none. Without an open incident it is the first one that waits.
func question() -> Dictionary:
	if b() == null: return {}
	var q := b().decision(question_id); if q.is_empty(): question_id = 0; return b().decisions[0] if incident().is_empty() and not b().decisions.is_empty() else {}
	return q
func step_incident(way: int) -> void:
	if b() == null: tell(NOBODY); return
	var l := b().decisions.map(func(x: Dictionary) -> Array: return ["question", x.id]) + incidents().map(func(x: Dictionary) -> Array: return ["incident", x.id]); if l.is_empty(): tell("No incident is open."); return
	var q := question(); var i := l.find(["question", q.id] if not q.is_empty() else ["incident", incident().id]); var to: Array = l[posmod(i + way, l.size())]; take(to[0], to[1])
# ================================================================== people, gates, systems, next hours
func card() -> Dictionary:
	if b() == null: return {}
	if not b().staff.p.has(person): person = str(b().staff.p.keys()[0])
	return b().staff.person(person)
func _with_card(key: String, f: Callable, words := "") -> void:
	if card().is_empty(): tell(NOBODY)
	else: give(key + person, f, words)
func _send_person() -> void:
	var i := incident(); if i.is_empty(): tell("No incident is open." if b() != null else NOBODY); return
	_with_card("person", func(s: bool) -> Dictionary: return b().staff.send(person, i.id, s), "%s: please go there." % i.where)
## Opens the talk with this person on the Talk screen
func talk_to(id: String) -> void: talk_page = "talk"; take("person", id)
func _break_person() -> void: _with_card("break", func(s: bool) -> Dictionary: return b().staff.recall(person) if card().state == "break" else b().staff.rest(person, 8.0, s), "Come back, please." if card().get("state", "") == "break" else "Take a break.")

## What this person may decide alone: one thing, or everything he could
func trust_one(right: String) -> void: give("trust" + right, func(_s: bool) -> Dictionary: return b().trust.give(right, not b().trust.on[right])); chosen.emit("people")
## The chair of the person who is chosen: there and back with the same key. Held down: the boss takes it and stays where he is
func _take_over(stay: bool) -> void:
	var c := card(); if c.is_empty(): tell(NOBODY); return
	var s := BossTakeover.who_has(person); if s == "": tell("%s has no desk that you could take." % c.short); return
	give("take" + s, func(_s: bool) -> Dictionary: return BossTakeover.hold(s) if stay else BossTakeover.press(s)); chosen.emit("people")
func planes() -> Array:
	if b() == null: return []
	var out := []; var bad := []
	for r in b().gates.rows(gates_page): for v in r.visits: if v.state != "gone" and not out.has(v.key): out.append(v.key); if v.clash != "": bad.append(v.key)
	return bad + out.filter(func(k: String) -> bool: return not bad.has(k))
func visit() -> Dictionary:
	if b() == null: return {}
	var v := b().gates.visit(plane)
	if v.is_empty(): var l := planes(); if not l.is_empty(): plane = l[0]; stand = ""; v = b().gates.visit(plane)
	return v
func stands() -> Array: return _keep("stands" + plane, _stands)
## Every place it could go to, in the order of the airport: which one is better is not told
func _stands() -> Array: return [] if b() == null or plane == "" else Airport.stands.keys().filter(func(s: String) -> bool: return s != b().gates.visit(plane).get("stand", "") and b().gates.can_use(plane, s).ok)
func _move(tow: bool) -> void:
	var v := visit(); if v.is_empty(): tell("No plane is chosen." if b() != null else NOBODY); return
	if stand == "": tell("There is no other stand for %s now." % v.callsign if stands().is_empty() else "Touch a free stand for %s first." % v.callsign); return
	give(("tow" if tow else "move") + plane + stand, func(sure: bool) -> Dictionary: return b().gates.tow(plane, stand, sure) if tow else b().gates.move(plane, stand, sure), "%s: %s to %s." % [v.callsign, "tow it" if tow else "send it", stand])

func systems() -> Array: return _keep("systems" + systems_page, _systems)
func _systems() -> Array:
	if b() == null: return []
	var g: Array = GROUPS.get(systems_page, []); return b().systems.list().filter(func(r: Dictionary) -> bool: return g.is_empty() or r.group in g).map(func(r: Dictionary) -> String: return str(r.id))
func row() -> Dictionary:
	if b() == null: return {}
	if not systems().has(system): var w := b().systems.worst(8).filter(func(r: Dictionary) -> bool: return systems().has(r.id)); system = w[0].id if not w.is_empty() else _next_of(systems(), "", 1)
	return b().systems.one(system)
## [control, value] that does this to the chosen system, or [] when it cannot be done from here
func _way(what: String) -> Array:
	var r := row(); if r.is_empty(): return []
	for c in r.controls:
		var v: Array = c.options.map(func(o: Dictionary) -> Variant: return o.value) if c.kind == "choice" else []
		match what:
			"start":
				if c.id == "transfer": var to := "GEN" if b().w.bld != null and not b().w.bld.mains else "AUTO"; return [] if str(c.value) in [to, "AUTO"] else [c, to]      # never onto a line that is dead
				if c.kind == "switch" and not c.value: return [c, true]
				if v.has("RUN") and str(c.value) != "RUN": return [c, "RUN"]
				if v.has("AUTO") and not v.has("OFF"): for x in v: if str(x) not in ["AUTO", str(c.value)]: return [c, x]      # one of two: the other one
			"stop":
				if c.kind == "switch" and c.value: return [c, false]
				if v.has("OFF") and str(c.value) != "OFF": return [c, "OFF"]
			"reset": if c.kind == "press": return [c, true]
			"auto": if v.has("AUTO"): return [c, "AUTO"]
	return []
## What the key would do to the chosen system, in a few words, "" when nothing: "pump 2", "city line A"
func way_words(what: String) -> String:
	var w := _way(what); if w.is_empty() or not w[0].ok: return ""
	var c: Dictionary = w[0]; var t := BossBrain.low(str(c.label))
	if c.kind == "choice":
		for o: Dictionary in c.options: if o.value == w[1]: t += " " + BossBrain.low(str(o.label))
	return t
func _switch(what: String) -> void:
	var r := row(); if r.is_empty(): tell(NOBODY); return
	var far := b().systems.remote_block(system); if far != "": tell("%s: %s" % [r.name, far]); return
	var w := _way(what)
	if w.is_empty(): tell("%s: %s" % [r.name, {"start": "there is nothing to start from here", "stop": "this cannot be stopped from here", "reset": "nothing to reset", "auto": "this one has no automatic"}[what]]); return
	give(what + system, func(sure: bool) -> Dictionary: return b().systems.control(system, w[0].id, w[1], sure), "%s: %s %s." % [r.name, {"start": "start", "stop": "stop", "reset": "reset", "auto": "automatic for"}[what], way_words(what)])
func bars() -> Array:
	if b() == null: return []
	var l := b().upkeep.slots.filter(func(s: Dictionary) -> bool: return s.state == "planned"); l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.t0 < y.t0); var o := l.map(func(s: Dictionary) -> Dictionary: return {"slot": s.id})
	for m: Dictionary in promised(): o.append({"machine": m.machine})
	for m in b().upkeep.list(true).slice(0, 8): if not l.any(func(s: Dictionary) -> bool: return s.machine == m.id) and not o.has({"machine": m.id}): o.append({"machine": m.id})
	return o
## Work he has said yes to and nobody has a time for yet (boss/requests/field.gd): [{machine, who, t0}]
func promised() -> Array:
	if b() == null or b().phones.requests == null: return []
	return b().phones.requests.list.filter(func(r: Dictionary) -> bool: return r.state == "promised" and r.terms.what in ["machine", "line"] and not b().upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == r.ref.machine and s.state in ["planned", "walking", "working"])).map(func(r: Dictionary) -> Dictionary: return {"machine": r.ref.machine, "who": r.terms.get("who", ""), "t0": maxf(b().time + 60.0, float(r.terms.get("t0", b().time + 720.0)) - 120.0)})
func bar_now() -> Dictionary:
	var l := bars(); if not l.has(bar): bar = l[0] if not l.is_empty() else {}; shift_min = 0.0
	if bar.is_empty(): return {}
	if bar.has("slot"): for s in b().upkeep.slots: if s.id == bar.slot: return {"name": s.name, "t0": s.t0 + shift_min * 60.0, "new": false}
	var p := promised().filter(func(m: Dictionary) -> bool: return m.machine == bar.machine); var t0: float = p[0].t0 if not p.is_empty() else b().time + 600.0      # somebody waits for it at a certain time
	return {"name": b().upkeep.machine(str(bar.machine)).get("name", ""), "t0": t0 + shift_min * 60.0, "new": true, "who": p[0].who if not p.is_empty() else ""}
func _push(by: float) -> void:
	var x := bar_now(); if x.is_empty(): tell("No work is planned and nothing is due." if b() != null else NOBODY); return
	if b().time > float(x.t0) + by * 60.0: tell("%s: earlier than now is not possible." % x.name); return
	shift_min += by; chosen.emit("bar"); x = bar_now(); tell("%s at %s. Confirm?" % [x.name, b().clock(x.t0)])
func _confirm_bar() -> void:
	var x := bar_now(); if x.is_empty(): tell("No work is planned and nothing is due." if b() != null else NOBODY); return
	if not x.new and shift_min == 0.0: tell("%s stays at %s. Push it earlier or later first." % [x.name, b().clock(x.t0)]); return
	if give("bar" + str(bar) + str(shift_min), func(sure: bool) -> Dictionary: return b().upkeep.plan(str(bar.machine), x.t0, x.who, sure) if x.new else b().upkeep.move(int(bar.slot), x.t0, sure), "%s at %s, please." % [x.name, b().clock(x.t0)]): shift_min = 0.0; bar = {}; chosen.emit("bar")

# ================================================================== cameras
func _picture(n: int) -> void:
	if camera.picture == n: tell("Camera picture %d is on already." % n)
	else: camera.pan = 0.0; camera.tilt = 0.0; take("camera", n)
## The joystick leans: x to the right, y up, each -1 to 1.
func steer(to: Vector2, dt: float) -> void:
	if to == Vector2.ZERO: return
	camera.pan = wrapf(float(camera.pan) + to.x * dt * 40.0 / float(camera.zoom), -180.0, 180.0); camera.tilt = clampf(float(camera.tilt) + to.y * dt * 25.0 / float(camera.zoom), -40.0, 25.0); chosen.emit("camera")

func _put(where: Dictionary, k: String, v: Variant, what: String) -> void: where[k] = v; chosen.emit(what)
