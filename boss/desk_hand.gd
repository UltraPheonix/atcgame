class_name BossHand
extends RefCounted
## What the hand of the boss has chosen on his desk, and what every control of a screen means: the chosen incident, person, plane, stand, system, bar, camera.
## The console (boss/console.gd) turns and presses it, the screens (boss/panels/) read it, so knob, glass and brain always speak of the same thing:
##
##   var hand := BossDeskTop.it.hand
##   hand.incident()                    the open line on Incidents ({} = none); hand.orders() its orders, in the order of the keys 1 to 6
##   hand.question()                    or a question of somebody, when that is what the knob stands on: then hand.orders() are the answers
##   hand.take("incident", 17)          a touch on the glass chooses it, and the knob on the desk knows it
##   hand.chosen.connect(func(what): if what == "incident": queue_redraw())
##
## of(panel) gives the controls of one screen in the words of core/control_strip.gd ({id, read, write, press, lamp, say}). It is the stand-in: as soon as a screen has a
## func controls() of its own, what stands there under the same id counts instead (see BossConsole.TABLE for the ids that have a place on the desk).

signal chosen(what: String)              ## "incident" "person" "plane" "stand" "system" "bar" "camera" "sky" "airport" "people" "gates" "systems" "next": something else is in the hand

const GROUPS := {"all": [], "power": ["Electricity"], "building": ["Cooling", "Computers", "Building", "Radio", "Safety"], "runways": ["Runways", "Lights", "Landing aids", "Weather"], "ramp": ["Apron"]}
const NOBODY := "Nobody reports to this desk. That starts with boss mode."

var desk: BossDeskTop
var incident_id := 0                     ## 0 = the top one
var question_id := 0                     ## a question of somebody (b.decisions) instead of an incident: then 1 to 6 are its answers
var _on_keys := {"of": "", "ids": []}    ## which order lies on which key: it stays there, so that a finger never presses something else than it meant
var person := ""
var plane := ""
var stand := ""
var system := ""
var bar := {}                            ## {slot} a planned job, or {machine} one that is due
var shift_min := 0.0                     ## how far the bar has been pushed, not yet confirmed
var people_page := "now"
var gates_page := "terminal"
var systems_page := "all"
var hours := 3
var sky := {"range": 30, "rain": true, "holding": true, "fuel": false}
var airport := {"show": "teams", "zoom": 1.0}
var camera := {"picture": 1, "pan": 0.0, "tilt": 0.0, "zoom": 1.0, "follow": true}
var _kept := {}                          ## what the lamps ask for again and again, for a moment: {name: [until ms, value]}
var said := ""                           ## the last answer, also shown as a message

func _init(d: BossDeskTop) -> void: desk = d
static func b() -> BossBrain: return BossMode.brain

func forget() -> void: incident_id = 0; question_id = 0; person = ""; plane = ""; stand = ""; system = ""; bar = {}; shift_min = 0.0

## Chooses something: from the glass, from a knob, from anywhere.
func take(what: String, value: Variant) -> void:
	match what:
		"incident": incident_id = int(value); question_id = 0
		"question": question_id = int(value); what = "incident"
		"person": person = str(value)
		"plane": plane = str(value); stand = ""; stand = _next_of(stands(), "", 1)
		"stand": stand = str(value)
		"system": system = str(value)
		"bar": bar = value; shift_min = 0.0
		"camera": camera.picture = int(value)
	_kept.clear(); chosen.emit(what)

## The same question within a fifth of a second gets the same answer (the lamps ask often, the brain has better things to do).
func _keep(k: String, f: Callable) -> Variant:
	var now := Time.get_ticks_msec(); if _kept.has(k) and _kept[k][0] > now: return _kept[k][1]
	var v: Variant = f.call(); _kept[k] = [now + 200, v]; return v

func tell(t: String, how := "info") -> void: said = t; Bus.toast.emit(t, how)
## Gives an order; `f` gets true when it is meant. The same key again within a few seconds means it.
func give(key: String, f: Callable) -> bool:
	if b() == null: tell(NOBODY); return false
	var r: Dictionary = f.call(desk != null and desk.means(key)); _kept.clear(); said = str(r.get("text", "")); return desk.answer(key, r) if desk != null else bool(r.ok)

static func _next_of(l: Array, now: String, way: int) -> String:
	if l.is_empty(): return ""
	var i := l.find(now); return str(l[posmod(i + way, l.size())] if i >= 0 else l[0 if way > 0 else -1])

# ================================================================== incidents
func incident() -> Dictionary:
	if b() == null: return {}
	var i := b().incidents.get_one(incident_id); if not i.is_empty() and i.state != "closed": return i
	var l := b().incidents.open(); return l[0] if not l.is_empty() else {}
## What the keys 1 to 6 are good for just now: {} the chosen incident or question, else {what "say" or "dial", title, list [{id, label, note, ...}]}: the microphone is open to a team, or a telephone is off its hook and nobody is on it.
func other() -> Dictionary:
	if b() == null or desk == null: return {}
	if desk.channel != "":
		for c: Dictionary in b().desk.channels(): if c.id == desk.channel: return {"what": "say", "title": "You speak to %s" % BossBrain.low(c.name), "list": c.says.map(func(s: Dictionary) -> Dictionary: return {"id": s.id, "label": "“%s.”" % s.label, "note": s.get("note", ""), "ok": true, "why": "", "group": "say"})}
	for k: String in desk.phones:
		var t: BossTelephone = desk.phones[k]; if not t.up or not t.talk.is_empty(): continue
		return {"what": "dial", "title": {"red": "Red phone to Center", "outside": "Outside line", "inside": "Inside line"}[t.line], "list": numbers(t.line).slice(0, 6)}
	return {}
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
## At most six, those that can be given first; key 1 gives the first of them.
func orders() -> Array: return _keep("orders", _orders)
func _orders() -> Array:
	var x := other(); if not x.is_empty(): return x.list
	var q := question(); if not q.is_empty(): return q.options.slice(0, 6).map(func(o: Dictionary) -> Dictionary: return {"id": o.id, "label": o.label, "note": str(o.get("note", "")), "ok": o.get("ok", true), "why": str(o.get("why", "")), "group": "answer"})
	var i := incident(); if i.is_empty(): return []
	var now := {}; for o in b().incidents.orders(i.id): now[o.id] = o
	if _on_keys.of != str(i.id): _on_keys = {"of": str(i.id), "ids": []}
	var ids: Array = _on_keys.ids; for n in ids.size(): if not now.has(ids[n]): ids[n] = ""
	for good: bool in [true, false]:
		for k: String in now:
			if ids.has(k) or now[k].ok != good: continue
			var gap := ids.find(""); if gap >= 0: ids[gap] = k
			elif ids.size() < 6: ids.append(k)
			elif good: for n in 6: if not now[ids[n]].ok: ids[n] = k; break                 # something one can do now is worth more than something one cannot
	return ids.map(func(k: String) -> Dictionary: return now[k] if now.has(k) else {"id": "", "label": "", "note": "", "ok": false, "why": "Nothing on this key now", "group": ""})
## The question the knob stands on, {} = none. Without an open incident it is the first one that waits.
func question() -> Dictionary:
	if b() == null: return {}
	var q := b().decision(question_id); if q.is_empty(): question_id = 0; return b().decisions[0] if incident().is_empty() and not b().decisions.is_empty() else {}
	return q
func step_incident(way: int) -> void:
	if b() == null: tell(NOBODY); return
	var l := b().incidents.open().map(func(x: Dictionary) -> Array: return ["incident", x.id]) + b().decisions.map(func(x: Dictionary) -> Array: return ["question", x.id]); if l.is_empty(): tell("No incident is open."); return
	var q := question(); var i := l.find(["question", q.id] if not q.is_empty() else ["incident", incident().id]); var to: Array = l[posmod(i + way, l.size())]; take(to[0], to[1]); said = words()
## What the big knob stands on, in one line
func words() -> String:
	var q := question(); if not q.is_empty(): return str(q.title)
	var i := incident(); return "Pick incident" if i.is_empty() else "%s, %s" % [i.title, i.where]
## The one that gets worse first and waits for you.
func pressing() -> Dictionary:
	if b() == null: return {}
	for i in b().incidents.open(): if i.level in ["danger", "worse"] and (i.waits == "you" or i.owner == ""): return i
	return {}
func _next_incident() -> void:
	var i := pressing(); if i.is_empty() or i == incident() and question().is_empty(): step_incident(1); return
	take("incident", i.id)
func press_order(n: int) -> void:
	var l := orders(); if b() == null: tell(NOBODY); return
	if l.is_empty(): tell("No incident is open."); return
	if n >= l.size() or l[n].id == "": tell("Nothing on key %d now." % (n + 1)); return
	var i := incident(); var o: Dictionary = l[n]; var q := question(); var x := other()
	if not x.is_empty() and o.ok:
		if x.what == "say": say_to(desk.channel, o.id)
		else: dial(str(o.id).get_slice("|", 0), str(o.id).get_slice("|", 1))
		return
	if not o.ok: tell("%s: %s" % [o.label, o.why if o.why != "" else "not possible now"]); return
	if not q.is_empty(): give("answer%d%s" % [q.id, o.id], func(_s: bool) -> Dictionary: return b().answer(q.id, o.id)); question_id = 0; chosen.emit("incident"); return
	incident_id = i.id; give("order%d%s" % [i.id, o.id], func(sure: bool) -> Dictionary: return b().incidents.order(i.id, o.id, sure))
func order_words(n: int) -> String:
	var l := orders(); if n >= l.size() or l[n].id == "": return "Key %d: nothing to order now" % (n + 1)
	return "%d  %s. %s" % [n + 1, l[n].label, l[n].note if l[n].ok else l[n].why]
func _order_lamp(n: int) -> String:
	var l := orders(); if n >= l.size() or not l[n].ok: return ""
	if not question().is_empty() or not other().is_empty(): return "green"
	if incident().get("level", "") not in ["danger", "worse"]: return ""
	return "amber" if l[n].id == _keep("best", _best) else "green"
## What somebody has proposed, otherwise what would help most.
func _best() -> String:
	var i := incident(); var p: Variant = i.get("proposal"); if p is Dictionary and str(p.get("order", "")) != "": return str(p.order)
	var dice := b().rng.state; var o := b().incidents.best_order(i, 1.0); b().rng.state = dice; return o          # a lamp must not change what happens next
func _call_there() -> void:
	var i := incident(); if i.is_empty(): tell("No incident is open." if b() != null else NOBODY); return
	var who: String = i.owner if i.owner != "" else str(i.told.get("who", "")); var t: String = i.status if i.owner != "" else ". ".join(i.known)
	if who == "" or t == "": tell("Nobody is there yet. Send somebody."); return
	desk.say(who, t + ".", "radio"); tell("%s: %s." % [b().staff.name_of(who), t])
func _let_wait() -> void:
	var i := incident(); if i.is_empty(): tell("No incident is open." if b() != null else NOBODY); return
	give("leave", func(_s: bool) -> Dictionary: return b().incidents.leave(i.id))
func _send_best() -> void:
	var i := incident(); if i.is_empty(): tell("No incident is open." if b() != null else NOBODY); return
	var l := b().incidents.orders(i.id).filter(func(o: Dictionary) -> bool: return o.group == "send"); if l.is_empty(): tell("This is nothing for a person who drives there."); return
	for o in l: if o.ok: give("send%d%s" % [i.id, o.id], func(sure: bool) -> Dictionary: return b().incidents.order(i.id, o.id, sure)); return
	tell("%s: %s" % [l[0].label, l[0].why])

# ================================================================== people, gates, systems, next hours
func card() -> Dictionary:
	if b() == null: return {}
	if not b().staff.p.has(person): person = str(b().staff.p.keys()[0])
	return b().staff.person(person)
func _with_card(key: String, f: Callable) -> void:
	if card().is_empty(): tell(NOBODY)
	else: give(key + person, f)
func _step_person(by: int) -> void:
	if b() == null: tell(NOBODY); return
	card(); take("person", _next_of(b().staff.p.keys(), person, by))
func _call_person() -> void:
	var c := card(); if c.is_empty(): tell(NOBODY); return
	var t: String = ("I am %s." % c.doing) if c.doing != "" else "I am free."; desk.say(person, t, "radio"); tell("%s: %s" % [c.short, t])
func _send_person() -> void:
	var i := incident(); if i.is_empty(): tell("No incident is open." if b() != null else NOBODY); return
	_with_card("person", func(s: bool) -> Dictionary: return b().staff.send(person, i.id, s))
func _person_lamp() -> bool:
	var i := incident(); return not i.is_empty() and i.owner == "" and i.level in ["danger", "worse"] and not b().staff.busy(card().id) and b().staff.who_can(i.id).any(func(q: Dictionary) -> bool: return q.id == person)
func _break_person() -> void: _with_card("break", func(s: bool) -> Dictionary: return b().staff.recall(person) if card().state == "break" else b().staff.rest(person, 8.0, s))

## What this person may decide alone: one thing, or everything he could
func trust_one(right: String) -> void: give("trust" + right, func(_s: bool) -> Dictionary: return b().trust.give(right, not b().trust.on[right])); chosen.emit("people")
func _trust_person() -> void:
	var c := card(); if c.is_empty(): tell(NOBODY); return
	var l := b().trust.rights(person); if l.is_empty(): tell("%s has a desk. That is enough to decide." % c.short); return
	var on: bool = not l.all(func(q: Dictionary) -> bool: return q.on); give("trust" + person, func(_s: bool) -> Dictionary: return b().trust.give_all(person, on)); people_page = "trust"; chosen.emit("people")

## The chair of the person who is chosen: there and back with the same key. Held down: the boss takes it and stays where he is
func _take_over(stay: bool) -> void:
	var c := card(); if c.is_empty(): tell(NOBODY); return
	var s := BossTakeover.who_has(person); if s == "": tell("%s has no desk that you could take." % c.short); return
	give("take" + s, func(_s: bool) -> Dictionary: return BossTakeover.hold(s) if stay else BossTakeover.press(s)); chosen.emit("people")
func _take_words() -> String:
	var c := card(); if c.is_empty(): return "Take over a station"
	var s := BossTakeover.who_has(person); if s == "": return "%s has no desk that you could take" % c.short
	return "Give %s back to %s" % [BossTakeover.name_of(s), c.short] if s in b().holding else "Take over %s from %s. Hold it: take it and stay here" % [BossTakeover.name_of(s), c.short]

func planes() -> Array:
	if b() == null: return []
	var out := []; var bad := []
	for r in b().gates.rows(gates_page): for v in r.visits: if v.state != "gone" and not out.has(v.key): out.append(v.key); if v.clash != "": bad.append(v.key)
	return bad + out.filter(func(k: String) -> bool: return not bad.has(k))
func visit() -> Dictionary:
	if b() == null: return {}
	var v := b().gates.visit(plane)
	if v.is_empty(): var l := planes(); if not l.is_empty(): plane = l[0]; stand = ""; v = b().gates.visit(plane)
	if stand == "" and not v.is_empty(): stand = _next_of(stands(), "", 1)
	return v
func stands() -> Array: return _keep("stands" + plane, _stands)
func _stands() -> Array: return [] if b() == null or plane == "" else b().gates.best(plane, 8).map(func(s: Dictionary) -> String: return str(s.stand))
func _step_plane(by: int) -> void:
	if b() == null: tell(NOBODY); return
	visit(); if planes().is_empty(): tell("No plane stands here now."); return
	take("plane", _next_of(planes(), plane, by))
func _step_stand(by: int) -> void:
	if visit().is_empty(): tell("No plane is chosen." if b() != null else NOBODY); return
	if stands().is_empty(): tell("There is no other stand for this plane now."); return
	take("stand", _next_of(stands(), stand, by))
func _move(tow: bool) -> void:
	var v := visit(); if v.is_empty(): tell("No plane is chosen." if b() != null else NOBODY); return
	if stand == "": tell("There is no other stand for %s now." % v.callsign); return
	give(("tow" if tow else "move") + plane + stand, func(sure: bool) -> Dictionary: return b().gates.tow(plane, stand, sure) if tow else b().gates.move(plane, stand, sure))

func systems() -> Array: return _keep("systems" + systems_page, _systems)
func _systems() -> Array:
	if b() == null: return []
	var g: Array = GROUPS.get(systems_page, []); return b().systems.list().filter(func(r: Dictionary) -> bool: return g.is_empty() or r.group in g).map(func(r: Dictionary) -> String: return str(r.id))
func row() -> Dictionary:
	if b() == null: return {}
	if not systems().has(system): var w := b().systems.worst(8).filter(func(r: Dictionary) -> bool: return systems().has(r.id)); system = w[0].id if not w.is_empty() else _next_of(systems(), "", 1)
	return b().systems.one(system)
func _step_system(by: int) -> void:
	if b() == null: tell(NOBODY); return
	row(); take("system", _next_of(systems(), system, by))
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
	give(what + system, func(sure: bool) -> Dictionary: return b().systems.control(system, w[0].id, w[1], sure))
func _switch_lamp(what: String) -> String:
	var r := row(); if r.is_empty(): return ""
	var w := _way(what); if w.is_empty() or not w[0].ok or b().systems.remote_block(system) != "": return ""
	match what:
		"auto": return "green" if str(w[0].value) == "AUTO" else ""
		"start": return "green" if r.state in ["bad", "off"] else ""
		"reset": return "amber" if r.state in ["bad", "off"] else ""
	return ""

func bars() -> Array:
	if b() == null: return []
	var l := b().upkeep.slots.filter(func(s: Dictionary) -> bool: return s.state == "planned"); l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.t0 < y.t0); var o := l.map(func(s: Dictionary) -> Dictionary: return {"slot": s.id})
	for m in b().upkeep.list(true).slice(0, 8): if not l.any(func(s: Dictionary) -> bool: return s.machine == m.id): o.append({"machine": m.id})
	return o
func bar_now() -> Dictionary:
	var l := bars(); if not l.has(bar): bar = l[0] if not l.is_empty() else {}; shift_min = 0.0
	if bar.is_empty(): return {}
	if bar.has("slot"): for s in b().upkeep.slots: if s.id == bar.slot: return {"name": s.name, "t0": s.t0 + shift_min * 60.0, "new": false}
	return {"name": b().upkeep.machine(str(bar.machine)).get("name", ""), "t0": b().time + 600.0 + shift_min * 60.0, "new": true}
func _step_bar(by: int) -> void:
	var l := bars(); if l.is_empty(): tell("No work is planned and nothing is due." if b() != null else NOBODY); return
	var was := bar; bar_now(); take("bar", l[posmod(l.find(bar) + by, l.size())]); if bar == was or l.size() == 1: tell("%s is the only one." % bar_now().get("name", ""))
func _push(by: float) -> void:
	var x := bar_now(); if x.is_empty(): tell("No work is planned and nothing is due." if b() != null else NOBODY); return
	if b().time > float(x.t0) + by * 60.0: tell("%s: earlier than now is not possible." % x.name); return
	shift_min += by; chosen.emit("bar"); x = bar_now(); tell("%s at %s. Confirm?" % [x.name, b().clock(x.t0)])
func _confirm_bar() -> void:
	var x := bar_now(); if x.is_empty(): tell("No work is planned and nothing is due." if b() != null else NOBODY); return
	if not x.new and shift_min == 0.0: tell("%s stays at %s. Push it earlier or later first." % [x.name, b().clock(x.t0)]); return
	if give("bar" + str(bar) + str(shift_min), func(sure: bool) -> Dictionary: return b().upkeep.plan(str(bar.machine), x.t0, "", sure) if x.new else b().upkeep.move(int(bar.slot), x.t0, sure)): shift_min = 0.0; bar = {}; chosen.emit("bar")

# ================================================================== cameras
func _picture(n: int) -> void:
	if camera.picture == n: tell("Camera picture %d is on already." % n)
	else: camera.pan = 0.0; camera.tilt = 0.0; take("camera", n)
## The joystick leans: x to the right, y up, each -1 to 1.
func steer(to: Vector2, dt: float) -> void:
	if to == Vector2.ZERO: return
	camera.pan = wrapf(float(camera.pan) + to.x * dt * 40.0 / float(camera.zoom), -180.0, 180.0); camera.tilt = clampf(float(camera.tilt) + to.y * dt * 25.0 / float(camera.zoom), -40.0, 25.0); chosen.emit("camera")

func _put(where: Dictionary, k: String, v: Variant, what: String) -> void: where[k] = v; chosen.emit(what)

# ================================================================== the table
func of(panel: String) -> Array:
	match panel:
		"boss_incidents":
			var l := [{"id": "pick", "write": step_incident, "say": words}]
			for n in 6: l.append({"id": "order%d" % (n + 1), "n": n + 1, "press": press_order.bind(n), "lamp": _order_lamp.bind(n), "say": order_words.bind(n)})
			l.append_array([{"id": "call", "press": _call_there, "say": "Call whoever is there"},
				{"id": "send", "press": _send_best, "lamp": func() -> bool: var i := incident(); return not i.is_empty() and i.owner == "" and i.level in ["danger", "worse"], "say": "Send the best one who is free"},
				{"id": "all", "press": func() -> void: desk.set_channel("all"), "lamp": func() -> bool: return desk.channel == "all", "say": "Talk to everybody"},
				{"id": "wait", "press": _let_wait, "say": "Seen. It can wait"}])
			return l
		"boss_people": return [
			{"id": "pick", "write": _step_person, "say": func() -> String: var c := card(); return "Pick a person" if c.is_empty() else "%s: %s" % [c.name, c.doing if c.doing != "" else c.state]},
			{"id": "page", "values": ["now", "trust", "shifts"], "read": func() -> String: return people_page, "write": func(v: String) -> void: people_page = v; chosen.emit("people")},
			{"id": "call", "press": _call_person, "say": func() -> String: return "Call %s" % card().get("short", "this person")},
			{"id": "send", "press": _send_person, "lamp": _person_lamp, "say": func() -> String: return "Send %s to the open incident" % card().get("short", "this person")},
			{"id": "break", "press": _break_person, "lamp": func() -> String: return "" if card().is_empty() or card().state == "break" or float(card().tired) < 70.0 else "amber", "say": func() -> String: return "End the break" if card().get("state", "") == "break" else "Eight minutes of break"},
			{"id": "take", "press": _take_over.bind(false), "hold": _take_over.bind(true), "lamp": func() -> String: return "white" if b() != null and BossTakeover.who_has(person) in b().holding else "", "say": _take_words},
			{"id": "trust", "press": _trust_person, "lamp": func() -> String: return "green" if b() != null and b().staff.p.has(person) and not b().trust.rights(person).is_empty() and b().trust.rights(person).all(func(q: Dictionary) -> bool: return q.on) else "", "say": func() -> String: var c := card(); return "Trust: this person decides alone" if c.is_empty() else ("%s asks you first again" % c.short if not b().trust.rights(person).is_empty() and b().trust.rights(person).all(func(q: Dictionary) -> bool: return q.on) else "%s may decide alone what belongs to the job" % c.short)},
			{"id": "kind", "press": func() -> void: _with_card("kind", func(_s: bool) -> Dictionary: return b().staff.talk(person)), "say": "A kind word"}]
		"boss_gates": return [
			{"id": "plane", "write": _step_plane, "say": func() -> String: var v := visit(); return "Pick a plane" if v.is_empty() else "%s, stand %s" % [v.callsign, v.stand]},
			{"id": "stand", "write": _step_stand, "say": func() -> String: visit(); return "Move to stand" + (" " + stand if stand != "" else "")},
			{"id": "page", "values": ["terminal", "cargo", "remote"], "read": func() -> String: return gates_page, "write": func(v: String) -> void: gates_page = v; plane = ""; stand = ""; chosen.emit("gates")},
			{"id": "confirm", "press": _move.bind(false), "lamp": func() -> bool: var v := visit(); return not v.is_empty() and v.clash != "" and stand != "", "say": func() -> String: var v := visit(); return "Confirm" if v.is_empty() or stand == "" else "%s to stand %s" % [v.callsign, stand]},
			{"id": "tow", "press": _move.bind(true), "say": func() -> String: var v := visit(); return "Tow" if v.is_empty() or stand == "" else "Tow %s to stand %s" % [v.callsign, stand]}]
		"boss_systems":
			var l := [{"id": "pick", "write": _step_system, "say": func() -> String: var r := row(); return "Pick a system" if r.is_empty() else "%s: %s" % [r.name, r.text]},
				{"id": "page", "values": ["all", "power", "building", "runways", "ramp"], "read": func() -> String: return systems_page, "write": func(v: String) -> void: systems_page = v; chosen.emit("systems")}]
			for k: String in ["start", "stop", "reset", "auto"]: l.append({"id": k, "press": _switch.bind(k), "lamp": _switch_lamp.bind(k), "say": func() -> String: var r := row(); return k.capitalize() + (" " + str(r.name).to_lower() if not r.is_empty() else "")})
			return l
		"boss_sky":
			var l := [{"id": "range", "values": [30, 60], "read": func() -> int: return sky.range, "write": func(v: int) -> void: _put(sky, "range", v, "sky")}]
			for k: String in ["rain", "holding", "fuel"]: l.append({"id": k, "read": func() -> bool: return sky[k], "write": func(v: bool) -> void: _put(sky, k, v, "sky")})
			return l
		"boss_airport": return [
			{"id": "show", "values": ["teams", "all", "lights", "surface"], "read": func() -> String: return airport.show, "write": func(v: String) -> void: _put(airport, "show", v, "airport")},
			{"id": "zoom", "min": 1.0, "max": 4.0, "step": 0.25, "read": func() -> float: return airport.zoom, "write": func(v: float) -> void: _put(airport, "zoom", v, "airport")},
			{"id": "next", "press": _next_incident, "lamp": func() -> String: var i := pressing(); return "" if i.is_empty() or i == incident() else "amber", "say": "Next incident"}]
		"boss_camera":
			var l := []
			for n in range(1, 7): l.append({"id": "picture%d" % n, "n": n, "press": _picture.bind(n), "lamp": func() -> String: return "white" if camera.picture == n else "", "say": "Camera picture %d" % n})
			l.append_array([{"id": "zoom", "min": 1.0, "max": 8.0, "step": 0.5, "read": func() -> float: return camera.zoom, "write": func(v: float) -> void: _put(camera, "zoom", v, "camera")}, {"id": "follow", "read": func() -> bool: return camera.follow, "write": func(v: bool) -> void: _put(camera, "follow", v, "camera")}])
			return l
		"boss_next": return [
			{"id": "hours", "values": [3, 6, 12], "read": func() -> int: return hours, "write": func(v: int) -> void: hours = v; chosen.emit("next")},
			{"id": "pick", "write": _step_bar, "say": func() -> String: var x := bar_now(); return "Pick a bar" if x.is_empty() else "%s%s at %s" % [x.name, ", due" if x.new else "", b().clock(x.t0)]},
			{"id": "earlier", "press": _push.bind(-10.0), "say": "Ten minutes earlier"}, {"id": "later", "press": _push.bind(10.0), "say": "Ten minutes later"},
			{"id": "confirm", "press": _confirm_bar, "lamp": func() -> bool: return b() != null and shift_min != 0.0, "say": func() -> String: var x := bar_now(); return "Confirm" if x.is_empty() else "%s at %s" % [x.name, b().clock(x.t0)]}]
	return []
