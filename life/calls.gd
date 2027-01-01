class_name Calls
extends RefCounted
## Colleagues who phone with something to agree: Center, the terminal, the fire station, the desks next door.
## The phone on the desk rings (field/desk/hotline.gd) and a card shows the same question: whichever is answered first counts.
## Yes and no both change something real, and the card says what. Nobody answers for a while: they do it their own way, which is "no".

const P := Aircraft.Phase
const PATIENCE := 80.0
const REST := 700.0                      ## s before the same call can come again
const KINDS := {&"DEL": ["connect", "swap", "level"], &"GND": ["stand", "connect", "stop_push", "swap"], &"TWR": ["space", "gate_hold", "early_two", "drill", "every_two"], &"APP": ["early_two", "wide"]}

var life: Life
var rng := RandomNumberGenerator.new()
var open := {}                           ## id -> {kind, q, line, t, yes, no}
var agreed := 0
var refused := 0
var missed := 0
var promises: Array = []                 ## [{kind, until, broken}] what the player has agreed to do himself
var _last := {}
var _next := 9000                        ## ids far away from those of the airfield's jobs

func _init(l: Life) -> void: life = l; rng.seed = hash("calls") + int(l.cfg.get("seed", 1)); Bus.command_executed.connect(_on_order)
func close() -> void: Bus.command_executed.disconnect(_on_order)

func offer(pos: StringName) -> bool:
	if not open.is_empty() or life.field() == null: return false
	var kinds: Array = KINDS.get(pos, []).filter(func(k): return life.sim.time - float(_last.get(k, -9999.0)) > REST); var order := {}
	for k in kinds: order[k] = float(_last.get(k, -9999.0)) + rng.randf()
	kinds.sort_custom(func(a, b): return order[a] < order[b])
	for k in kinds:
		var c: Dictionary = call("_" + k, pos); if c.is_empty(): continue
		_last[k] = life.sim.time; ring(k, c); return true
	return false

## c: {who, line, say, ask, note, yes_text, no_text, yes: Callable -> reply, no: Callable -> reply}
func ring(kind: String, c: Dictionary) -> int:
	_next += 1; var id := _next; var o := {"kind": kind, "t": life.sim.time, "yes": c.yes, "no": c.get("no", Callable()), "who": c.who, "q": 0}; open[id] = o
	var h := Hotline.main()
	if h != null: h._add({"line": c.line, "who": c.line, "text": c.say, "urgent": false, "topic": "life", "job": id, "says": [
		{"text": c.yes_text, "run": func(): return _done(id, true, false), "then": []}, {"text": c.no_text, "run": func(): return _done(id, false, false), "then": []}]})
	if life.field() != null: o.q = life.field().ask("%s on the phone: %s" % [c.who, c.ask], c.note, c.yes_text, c.no_text, func(yes: bool): o.q = 0; _done(id, yes, true))
	return id

func _done(id: int, yes: bool, by_card: bool, late := false) -> String:
	if not open.has(id): return "It is settled already, tower."
	var o: Dictionary = open[id]; open.erase(id); if o.q != 0: life.field().withdraw(o.q)
	var h := Hotline.main(); if h != null: h.calls = h.calls.filter(func(c): return c.job != id or c.topic != "life"); h.changed.emit()
	if late: missed += 1
	elif yes: agreed += 1
	else: refused += 1
	life.director.decided() if not late else null
	var f: Callable = o.yes if yes else o.no; var r: Variant = f.call() if f.is_valid() else ""
	var reply: String = r if r is String and r != "" else ("Thank you, tower." if yes else "Understood.")
	if by_card or late: life.tell("%s: %s" % [o.who, ("Nobody answers. " if late else "") + reply], "info")
	life.note("%s: %s" % [o.who, "agreed" if yes else ("nobody answered" if late else "refused")]); return reply

func second() -> void:
	for id in open.keys(): if life.sim.time - open[id].t > PATIENCE: _done(id, false, false, true)
	for p in promises.duplicate():
		if life.sim.time < p.until: continue
		promises.erase(p)
		if not p.broken: _points(8, p.good)

func _points(n: int, text: String, ac: Aircraft = null) -> void:
	var sc: Variant = life.mod("score"); if sc is ScoreKeeper: sc.add(n, text, "service", ac)

func _promise(kind: String, seconds: float, good: String, bad: String) -> void: promises.append({"kind": kind, "until": life.sim.time + seconds, "broken": false, "good": good, "bad": bad})
func _on_order(ac: Aircraft, cmd: Dictionary) -> void:
	for p in promises:
		if p.broken or p.kind != str(cmd.get("t", "")): continue
		p.broken = true; _points(-10, p.bad, ac); life.tell(p.bad + ".", "warn")

func _tr() -> TrafficManager: var t: Variant = life.mod("traffic"); return t if t is TrafficManager else null
func _queue() -> int: return life.sim.aircraft.filter(func(a): return not a.is_arrival and a.phase in [P.TAXI_OUT, P.HOLD_SHORT]).size()
func _parked(more: Callable) -> Array: return life.sim.aircraft.filter(func(a): return a.phase == P.PARKED and not a.is_arrival and a.airline != "" and not a.tags.has("asked_wait") and more.call(a))

# ------------------------------------------------------------------ Terminal
func _connect(_pos: StringName) -> Dictionary:
	var l := _parked(func(a): return a.pax > 60 and a.sched_time - life.sim.time > 40.0 and a.sched_time - life.sim.time < 500.0 and a.request != &"PUSH"); if l.is_empty(): return {}
	var from: Array = life.sim.aircraft.filter(func(a): return a.is_arrival and a.pax > 60 and a.phase in [P.FINAL, P.LANDING_ROLL, P.VACATING, P.TAXI_IN]); if from.is_empty(): return {}
	var b: Aircraft = l[rng.randi() % l.size()]; var a: Aircraft = from[0]; var n := rng.randi_range(9, 38); b.tags.asked_wait = true
	return {"who": "Terminal", "line": "terminal", "say": "Terminal here. %d passengers from %s want to change to %s. Can it wait five minutes?" % [n, a.callsign, b.callsign], "ask": "%d passengers from %s want to change to %s" % [n, a.callsign, b.callsign], "note": "It would leave stand %s five minutes later." % b.stand,
		"yes_text": "Let it wait", "no_text": "It goes on time", "yes": func(): _later(b, 300.0); _points(6, "%d passengers caught %s" % [n, b.callsign], b); return "Great, we will run them over to gate %s." % b.stand, "no": func(): return "Then we book %d people on the evening flight." % n}

func _later(a: Aircraft, s: float) -> void:
	a.sched_time = maxf(a.sched_time, life.sim.time) + s; var st: Variant = life.sim.state_of(a); if st != null and st.ready_t > 0.0: st.ready_t = maxf(st.ready_t, life.sim.time) + s
	if a.tags.get("call_at", 0.0) > life.sim.time: a.tags.call_at += s

func _stand(_pos: StringName) -> Dictionary:
	var tr := _tr(); if tr == null: return {}
	var l: Array = life.sim.aircraft.filter(func(a): return a.is_arrival and a.stand != "" and a.airline != "" and a.phase in [P.ARRIVAL, P.FINAL] and not a.tags.get("gate_cleared", false) and not a.tags.has("asked_wait")); if l.is_empty(): return {}
	var a: Aircraft = l[0]; var to: String = tr.pick_stand(a.type, FlightPlans.airline(a.airline).get("cargo", false), a); if to == "" or to == a.stand or not life.field().f.stand_ok(to): return {}
	a.tags.asked_wait = true; var old := a.stand
	return {"who": "Terminal", "line": "terminal", "say": "Terminal here. The people for stand %s are busy next door. Can %s go to stand %s?" % [old, a.callsign, to], "ask": "move %s from stand %s to stand %s" % [a.callsign, old, to], "note": "It is still in the air. If it goes to %s it may wait there for its stairs." % old,
		"yes_text": "Move it to %s" % to, "no_text": "Keep stand %s" % old, "yes": _move_to.bind(a, to), "no": func(): _points(-4, "%s had to wait for its stairs" % a.callsign, a); return "All right, they will have to wait a little for us."}

func _move_to(a: Aircraft, to: String) -> String:
	if life.sim.commands.stand_user(to, a) != null or a.tags.get("gate_cleared", false): return "Too late, somebody else took it. We stay with stand %s." % a.stand
	a.stand = to; return "Thank you, we meet it at stand %s." % to

func _swap(_pos: StringName) -> Dictionary:
	var by := {}
	for a in _parked(func(a): return a.sched_time - life.sim.time > 30.0 and a.request != &"PUSH" and a.controller in [&"DEL", &"GND"]):
		if not by.has(a.airline): by[a.airline] = []
		by[a.airline].append(a)
	for k in by:
		if by[k].size() < 2: continue
		by[k].sort_custom(func(x, y): return x.sched_time < y.sched_time); var a: Aircraft = by[k][0]; var b: Aircraft = by[k][1]; if b.sched_time - a.sched_time < 60.0: continue
		var nm: String = FlightPlans.airline(k).get("callsign", k); a.tags.asked_wait = true; b.tags.asked_wait = true
		return {"who": nm + " office", "line": "terminal", "say": "Hello, this is the %s office. The crew of %s runs out of working hours. Can it go before %s?" % [nm, b.callsign, a.callsign], "ask": "%s first, then %s. The crew runs out of hours" % [b.callsign, a.callsign], "note": "They change places: %s would go %d minutes later." % [a.callsign, ceili((b.sched_time - a.sched_time) / 60.0)],
			"yes_text": "Change them", "no_text": "Keep the order", "yes": _change.bind(a, b), "no": func(): _later(b, 420.0); return "Then we need a new crew, that takes seven minutes."}
	return {}

func _change(a: Aircraft, b: Aircraft) -> String:
	var at := a.sched_time; _later(a, b.sched_time - at); b.sched_time = at; var st: Variant = life.sim.state_of(b)
	if st != null and st.ready_t > at: st.ready_t = maxf(at, life.sim.time)
	if b.tags.get("call_at", 0.0) > life.sim.time + 5.0: b.tags.call_at = life.sim.time + 5.0
	_points(5, "%s left before its crew ran out of hours" % b.callsign, b); return "You saved my day. Thank you."

# ------------------------------------------------------------------ Center and the desks next door
func _level(_pos: StringName) -> Dictionary:
	var l := _parked(func(a): return not a.has_clearance and a.request == &"" and a.cruise_fl > 300 and a.plan_errors.is_empty() and a.tags.has("plan")); if l.is_empty(): return {}
	var a: Aircraft = l[0]; var fl: int = a.cruise_fl - 20; a.tags.asked_wait = true
	return {"who": "Center", "line": "center", "say": "Center here. FL%d is full on the way to %s. Can you give %s FL%d?" % [a.cruise_fl, a.dest_name, a.callsign, fl], "ask": "FL%d is full. Give %s FL%d" % [a.cruise_fl, a.callsign, fl], "note": "Its strip changes now. No: it waits at the gate until there is room.",
		"yes_text": "Change the strip", "no_text": "It waits", "yes": func(): a.cruise_fl = fl; a.tags.plan.cruise = fl; _points(5, "%s has a free level all the way" % a.callsign, a); return "Thank you. FL%d is free all the way." % fl, "no": func(): _later(a, 360.0); return "Then I need it six minutes later."}

func _early_two(_pos: StringName) -> Dictionary:
	var tr := _tr(); if tr == null or tr.paused or tr.flow_stop: return {}
	var l: Array = tr.pending.filter(func(p): return p.spawn > life.sim.time + 90.0).slice(0, 2); if l.size() < 2: return {}
	return {"who": "Center", "line": "center", "say": "Center here. I have a long line of arrivals. Can I send you two of them early?", "ask": "two arrivals want to come early", "note": "%d are on the way in now. No: they come later than planned." % tr._inbound(), "yes_text": "Send them", "no_text": "Not now",
		"yes": _sooner.bind(l, true), "no": _sooner.bind(l, false)}

func _sooner(l: Array, yes: bool) -> String:
	for i in l.size():
		var d: float = -maxf(l[i].spawn - life.sim.time - 10.0 - i * 70.0, 0.0) if yes else 120.0
		l[i].spawn += d; l[i].slot += d
	_tr().pending.sort_custom(func(a, b): return a.spawn < b.spawn)
	if yes: _points(8, "Center could send two arrivals early")
	return "You are a star. They are on their way." if yes else "Then they fly a circle out here."

func _every_two(_pos: StringName) -> Dictionary:
	if life.slot_gap > 0.0 or _queue() < 1 or _queue() > 3 or not life.sim.closed_runways.is_empty(): return {}
	return {"who": "Center", "line": "center", "say": "Center here. We are short of people for ten minutes. Two and a half minutes between departures, please?", "ask": "2:30 between takeoffs for ten minutes", "note": "No: Center stops everybody for four minutes instead, then all is normal.", "yes_text": "Agree", "no_text": "We cannot",
		"yes": func(): _slots(150.0, 600.0); return "Thank you. The strip board shows the next time.", "no": func(): _slots(240.0, 240.0); life.slot_at = life.sim.time + 240.0; return "Then nobody for four minutes. After that send them all."}

func _slots(gap: float, seconds: float) -> void:
	life.slot_gap = gap; life.slot_at = life.sim.time; life.slot_end = life.sim.time + seconds

func _space(_pos: StringName) -> Dictionary:
	if _tr() == null or life.mine(&"APP") or _queue() < 3 or life.extra_until > life.sim.time: return {}
	return {"who": "Approach", "line": "center", "say": "Approach here. I see your line getting long. Shall I leave bigger gaps on the final for six minutes?", "ask": "bigger gaps between arrivals for six minutes", "note": "%d wait for takeoff. Arrivals will come later." % _queue(), "yes_text": "Yes please", "no_text": "Keep them coming",
		"yes": func(): life.extra_nm = 2.5; life.extra_until = life.sim.time + 360.0; _tr().hold_back(60.0); return "Two and a half miles more from now on.", "no": func(): return "Fine, I keep them close."}

func _gate_hold(_pos: StringName) -> Dictionary:
	if life.mine(&"GND") or _queue() < 3 or life.push_max < 5: return {}
	return {"who": "Ground", "line": "center", "say": "Ground here. The taxiway to the runway fills up. Shall I keep the next ones at the gates for five minutes?", "ask": "keep the next departures at their gates for five minutes", "note": "%d are on the taxiways. No: more of them queue at the runway." % _queue(), "yes_text": "Keep them there", "no_text": "Send them",
		"yes": func(): life.push_max = 3; life.push_until = life.sim.time + 300.0; return "They wait with the engines off.", "no": func(): return "Then they come to you."}

func _stop_push(_pos: StringName) -> Dictionary:
	if life.mine(&"TWR") or _queue() < 3 or not promises.is_empty(): return {}
	return {"who": "Tower", "line": "center", "say": "Tower here. I have %d in line. Can you stop pushing for three minutes?" % _queue(), "ask": "no pushbacks for three minutes", "note": "%d are in line for the runway. If you agree, keep to it." % _queue(), "yes_text": "No pushbacks", "no_text": "I must push",
		"yes": func(): _promise("PUSHBACK", 180.0, "Tower got its quiet three minutes", "You pushed somebody although you had agreed to wait"); return "Thanks, that helps.", "no": func(): return "All right, the line gets longer then."}

func _wide(_pos: StringName) -> Dictionary:
	if _tr() == null or life.mine(&"TWR") or _queue() < 3: return {}
	return {"who": "Tower", "line": "center", "say": "Tower here. My line is long. Can new arrivals wait outside for two minutes?", "ask": "a break in the arrivals for two minutes", "note": "%d wait for takeoff. Those already with you still land." % _queue(), "yes_text": "Hold them out", "no_text": "No room",
		"yes": func(): _tr().hold_back(120.0); _points(5, "Tower got a gap for its departures"); return "Perfect, I get three away.", "no": func(): return "Then I squeeze them in between."}

# ------------------------------------------------------------------ Fire station
func _drill(_pos: StringName) -> Dictionary:
	var s := life.field(); if not life.sim.closed_runways.is_empty() or life.sim.rwy_config.dep.is_empty() or not s.f.jobs.is_empty() or not life.sim.events.current.is_empty(): return {}
	var pair: String = AirportField.SIDE[life.sim.rwy_config.dep[0]]; var n: Array = s.next_landing(pair)
	return {"who": "Fire station", "line": "fire", "say": "Fire station here. We want to practise the drive to runway %s and check the surface with Ops. Is now a good time?" % pair, "ask": "practise on runway %s, together with an inspection" % pair, "note": "%d wait for takeoff there. The team asks again at the runway." % _queue(), "yes_text": "Yes, come", "no_text": "Not now",
		"yes": func(): s.f.order_job("inspect", pair); _points(4, "The fire crew practised its drive"); return "We are rolling out.", "no": func(): return "Then we wash the trucks."}

func report() -> Dictionary: return {"calls": agreed + refused + missed, "calls_agreed": agreed, "calls_missed": missed}
