class_name BossSpare
extends RefCounted
## Two of a kind: one works, one waits. As soon as one of them is broken the tower runs without a spare, and the second one can fail too.
## Whether both are well is read from the simulated machines themselves, so it is true whoever broke or repaired something, and it needs no saving.
## What is kept here is only when the second one gives up (as a plain time), how many did so in the last hour, and what was said about it.
##
##   state(id)     "spare" both are well    "alone" one works, the other is broken    "waiting" the broken one is still switched in    "down" both are broken
##   button(id)    {ok, why}: is there anything left to change to?
##   tick(dt)      gives back what happened: [{id, what "warn"|"gone"|"well", text}]. Never in a breather, never more than LIMIT an hour
## In the evening play() is asked (boss/brain.gd): the last one of two says so a minute before in the voice of a technician, then it is an incident of its own and takes the place of the next problem. A repair that does not hold
## (boss/incidents.gd, "owed") counts with it. Only the pairs of PLAYED: two town lines, two airport lines and both sets of radios have large stories of their own (blackout, deaf).

const LIMIT := {"easy": 1, "normal": 2, "hard": 3}      ## second failures an hour
const EARLY := {"easy": 1800.0, "normal": 0.0, "hard": 0.0}      ## s from the start before the first one
const WAIT := {"easy": [540.0, 1100.0], "normal": [330.0, 840.0], "hard": [260.0, 700.0]}      ## s the last one holds, when it does not hold for good
const CHANCE := {"easy": 0.25, "normal": 0.4, "hard": 0.5}      ## that it does not hold for good, for a machine in middling condition
const WARN := 75.0                       ## s before: a careful person can still act

## name, both    price: what the person says while he changes over    warn: the last one before it goes    sys: boss/systems.gd    kinds: incidents that are about it
const PAIR := {
	"water_pump": {"name": "Water pump", "sys": "water", "kinds": ["pump_stops"], "price": "That's the other pump in. It's the only one now.", "warn": "The other cooling pump's getting loud."},
	"chiller": {"name": "Chiller", "sys": "chillers", "kinds": ["chiller_trips"], "price": "The other chiller's running. There's no third.", "warn": "The other chiller keeps cutting out for a second."},
	"radar_motor": {"name": "Radar motor", "sys": "radar_head", "kinds": ["radar_motor"], "price": "It turns on the second motor. That's the last one.", "warn": "The radar aerial jerks when it comes round."},
	"radar_channel": {"name": "Radar transmitter", "sys": "radar_head", "kinds": ["radar_channel"], "price": "We're on the other transmitter. If it goes, the screen's empty.", "warn": "The small planes are fading on the radar again."},
	"radar_dryer": {"name": "Radar air dryer", "sys": "radar_head", "kinds": ["radar_air"], "price": "The other dryer's on. That's all the dry air we have.", "warn": "The air in the radar's getting damp again."},
	"fuel_pump": {"name": "Generator fuel pump", "sys": "fuel_store", "kinds": ["fuel_pump"], "price": "The other fuel pump's filling. There's no third.", "warn": "The other fuel pump keeps stopping and starting."},
	"town_line": {"name": "Town line", "sys": "lines", "kinds": ["line_fails"], "price": "We're on the other line. If that one goes, it's the generator.", "warn": "The lights keep dipping."},
	"airport_line": {"name": "Airport power line", "sys": "grid", "kinds": ["power_line"], "price": "The airport's on its other line. There's nothing behind that one.", "warn": "The runway lights just flickered."},
	"landing_beam": {"name": "Landing beam", "sys": "ils", "kinds": ["ils"], "price": "The second transmitter's sending. That's the last one for this runway.", "warn": "The monitor of the landing beam keeps blinking."},
	"radio": {"name": "Radio", "sys": "radio_main", "kinds": ["radio_down", "tx_stuck"], "price": "Everybody's on the spare radios. There's no third set.", "warn": "The spare radios crackle."},
	"fuel_farm": {"name": "Fuel farm pump", "sys": "fuel_farm", "kinds": ["fuel_pump_farm"], "price": "One pump does it all now, so every plane takes longer.", "warn": "The last fuel pump's running hot."},
}
## What goes on in the evening, what the incident is called then, and how it is told
const PLAYED := {
	"water_pump": ["Both cooling pumps are broken", "The other pump's stopped too. The water stands still."],
	"chiller": ["Both chillers are off", "The other chiller's off as well. From now on the water only gets warmer."],
	"radar_motor": ["Both radar motors are broken", "The second motor's given up too. The aerial stands still."],
	"radar_channel": ["Both radar transmitters are dead", "The other transmitter's gone too. The radar sends nothing."],
	"radar_dryer": ["Both air dryers are broken", "The second dryer's quit. There's no dry air for the radar now."],
	"landing_beam": ["Both transmitters of the landing beam are dead", "The second transmitter's gone too. There's no landing beam at all."],
}
const GONE := ["Hear that? No. Me neither. That was the second one.", "That was the other one. Now we have none.", "It's gone too. There's nothing left to change to."]

var b: BossBrain
var due := {}                            ## id -> {t since when alone, at when the last one fails or -1, warned, end}
var fails: Array = []                    ## times of second failures

func _init(brain: BossBrain) -> void: b = brain
static func of_kind(kind: String) -> String:
	for id in PAIR: if kind in PAIR[id].kinds: return id
	return ""

# ------------------------------------------------------------------ what is so, read from the machines
func _pair(id: String) -> MachinePart.Pair:
	var k: TowerWorks = b.w.works; if k == null: return null
	match id:
		"water_pump": return k.water.pumps
		"chiller": return k.water.chillers
		"radar_motor": return k.radar.motors
		"radar_channel": return k.radar.channels
		"radar_dryer": return k.radar.dryers
		"fuel_pump": return k.power.pumps
	return null
func _end(id: String) -> String: return due[id].end if due.has(id) and String(due[id].get("end", "")) != "" else b.w.landing()
## Are number 1 and number 2 well?
func well(id: String) -> Array:
	var p := _pair(id); if p != null: return [p.well[1], p.well[2]]
	var f: AirportField = b.w.f; var d: Building = b.w.bld; var k: TowerWorks = b.w.works
	match id:
		"town_line": return [k.power.line_ok.A, k.power.line_ok.B]
		"airport_line": return [not f.faults.has("feed_north"), not f.faults.has("feed_south")]
		"landing_beam": return [1, 2].map(func(n): return not ["loc", "gp"].any(func(x): return f.faults.has("%s_%s_%d" % [x, _end(id), n])))
		"radio": return [not d.faults.has("radio_main") and k.radio.stuck.values().all(func(v): return not v), not d.faults.has("radio_stby")]
		"fuel_farm": return [not f.faults.has("pump_A"), not f.faults.has("pump_B")]
	return [true, true]
## Which one is switched in: 1 or 2
func now(id: String) -> int:
	var p := _pair(id); if p != null: return p.now
	match id:
		"town_line": return 1 if b.w.works.power.now == "A" else 2
		"airport_line": return 1 if b.w.f.grid == "north" else 2
		"landing_beam": return int(b.w.f.ils[_end(id)].tx)
		"radio": return 2 if b.w.bld.radio_sel.values().all(func(v): return v == "STANDBY") else 1
		"fuel_farm": return 1 if not b.w.f.faults.has("pump_A") else 2      # both pump, whatever is well
	return 1
func state(id: String) -> String:
	var v := well(id); if v[0] and v[1]: return "spare"
	if not v[0] and not v[1]: return "down"
	return "alone" if v[now(id) - 1] else "waiting"
func alone(id: String) -> bool: return state(id) == "alone"
## Everything that has no spare now, for a screen: [{id, name, sys, text, state}]
func list() -> Array:
	var o := []; for id in PAIR: var s := state(id); if s != "spare": o.append({"id": id, "name": PAIR[id].name, "sys": PAIR[id].sys, "state": s, "text": {"alone": "Runs without a spare", "waiting": "Stopped. The spare is waiting", "down": "Both are broken"}[s]})
	return o
func button(id: String) -> Dictionary:
	match state(id):
		"down": return {"ok": false, "why": "There is nothing left to change to"}
		"alone": return {"ok": false, "why": "The other one is broken"}
	return {"ok": true, "why": ""}
func price(id: String) -> String: return PAIR[id].price

# ------------------------------------------------------------------ switches
func change(id: String) -> bool:
	if not button(id).ok: return false
	_use(id, 3 - now(id)); return true
func _use(id: String, n: int) -> void:
	var p := _pair(id); var f: AirportField = b.w.f; if p != null: p.set_pick(str(n)); return
	match id:
		"town_line": b.w.works.power.set_pick("AB"[n - 1])
		"airport_line": f.set_grid("north" if n == 1 else "south")
		"landing_beam": if f.ils[_end(id)].tx != n: f.swap_transmitter(_end(id))
		"radio": for q in b.w.bld.radio_sel: b.w.bld.set_radio(q, "MAIN" if n == 1 else "STANDBY")
## The one that works gives up, for real
func fail(id: String) -> void:
	var n := now(id); var p := _pair(id); var f: AirportField = b.w.f
	if p != null: p.well[n] = false; b.w.works.changed.emit("water" if id in ["water_pump", "chiller"] else ("power" if id == "fuel_pump" else "radar")); return
	match id:
		"town_line": var l := "AB"[n - 1]; b.w.works.power.line_ok[l] = false; b.w.works.power._line_t[l] = 560.0; b.w.works.changed.emit("power")
		"airport_line": f.break_part("feed_" + f.grid)
		"landing_beam": f.break_part("loc_%s_%d" % [_end(id), n])
		"radio": b.w.bld.break_part("radio_main" if n == 1 else "radio_stby")
		"fuel_farm": f.break_part("pump_A" if n == 1 else "pump_B")
## Number n is repaired. When nothing worked, it takes over at once: that is how it can be saved, whichever of the two one goes for
func mend(id: String, n: int) -> void:
	var none := state(id) == "down"; var p := _pair(id); var f: AirportField = b.w.f; var d: Building = b.w.bld
	if p != null: p.well[n] = true
	match id:
		"town_line": b.w.works.power.line_ok["AB"[n - 1]] = true; b.w.works.power._line_t["AB"[n - 1]] = 0.0
		"airport_line": f.fix_part("feed_north" if n == 1 else "feed_south")
		"landing_beam": for x in ["loc", "gp"]: f.fix_part("%s_%s_%d" % [x, _end(id), n])
		"radio":
			d.fix_part("radio_main" if n == 1 else "radio_stby"); if n == 1: for q in b.w.works.radio.stuck: b.w.works.radio.stuck[q] = false
		"fuel_farm": f.fix_part("pump_A" if n == 1 else "pump_B")
	if none: _use(id, n)

# ------------------------------------------------------------------ time
## Nothing gives up while everybody breathes out, and not more often than the level allows
func may_fail() -> bool:
	fails = fails.filter(func(t): return b.time - t < 3600.0)
	return b.director.phase != "breather" and not b.lesson.calm() and b.time >= EARLY.get(b.level, 0.0) and fails.size() < LIMIT.get(b.level, 2)
func tick(_dt: float, of: Array = PAIR.keys()) -> Array:
	var o := []
	for id: String in of:
		var s := state(id)
		if s == "spare": if due.has(id): due.erase(id); o.append({"id": id, "what": "well", "text": "Both are well again."})
		if s != "alone": continue
		if not due.has(id): _roll(id)
		var x: Dictionary = due[id]; if x.at < 0.0: continue
		if b.time > x.at - WARN and not x.warned: x.warned = true; x.at = maxf(x.at, b.time + WARN * 0.6); o.append({"id": id, "what": "warn", "text": PAIR[id].warn})
		if b.time < x.at: continue
		if not may_fail() or _runs(id) or _in_hand(id): x.at = b.time + 30.0; continue
		fails.append(b.time); x.at = -1.0; if b.incidents.spare != self: fail(id)      # in the evening the incident breaks it (play)
		o.append({"id": id, "what": "gone", "text": GONE[int(b.time) % GONE.size()]})
	return o
## Somebody is at the first one, on his way there, or the part for it comes soon: everything that can be done has been done, so the second one holds until then
func _in_hand(id: String) -> bool:
	var sys: String = PAIR[id].sys; if sys == "ils": sys = "ils_" + _end(id)
	var m: Dictionary = b.upkeep.machine(sys)
	return b.upkeep.slots.any(func(s: Dictionary) -> bool: return s.machine == sys and s.state in ["walking", "working"]) or m.get("part_state", "") == "ordered" and m.part_t - b.time < 1800.0
func _runs(id: String) -> bool: return b.incidents.spare == self and PAIR[id].kinds.any(func(k: String) -> bool: return b.incidents.running(k))
## Every second, from boss/brain.gd
func play() -> void:
	for e: Dictionary in tick(1.0, PLAYED.keys()):
		var kind: String = PAIR[e.id].kinds[0]
		match str(e.what):
			"warn": b.say(b.staff.seat.TWR if e.id == "landing_beam" and b.staff.p.has(b.staff.seat.TWR) else _tech(), e.text, "radio")
			"gone":
				b.incidents.second = PLAYED[e.id]; var i := b.incidents.start(kind, {"end": _end(e.id), "pair": b.w.pair_of(_end(e.id))} if e.id == "landing_beam" else {}); b.incidents.second = []
				if i.is_empty(): fail(e.id)
				else: b.director.took()
func _tech() -> String:
	for w: String in ["olav", "bea"]: if b.staff.p.has(w) and not b.staff.p[w].state in ["away", "aside"] and b.staff.p[w].task.is_empty(): return w
	return "olav"
## "" or why the other one cannot take over: it is broken, too
func none_left(kind: String) -> String: var id := of_kind(kind); return "The other one is broken too" if PLAYED.has(id) and state(id) == "down" else ""
## Does the last one hold until the first is repaired? A worn machine is more likely not to
func _roll(id: String) -> void:
	var c: float = CHANCE.get(b.level, 0.4) * lerpf(0.6, 1.6, b.upkeep.risk(PAIR[id].sys)); var w: Array = WAIT.get(b.level, WAIT.normal)
	due[id] = {"t": b.time, "at": b.time + b.rng.randf_range(w[0], w[1]) if b.rng.randf() < c else -1.0, "warned": false, "end": b.w.landing() if id == "landing_beam" else ""}

# ------------------------------------------------------------------ an evening that is left and opened again
func save() -> Dictionary: return {"due": due.duplicate(true), "fails": fails.duplicate()}
func lay(d: Dictionary, shift := 0.0) -> void:
	due.clear(); fails.clear()
	for t in (d.get("fails", []) if d.get("fails") is Array else []): if t is float or t is int: fails.append(float(t) + shift)
	for id in (d.get("due", {}) if d.get("due") is Dictionary else {}):
		if not PAIR.has(id) or not d.due[id] is Dictionary: continue
		var x: Dictionary = Keep.fit({"t": 0.0, "at": -1.0, "warned": false, "end": ""}, d.due[id]); x.t += shift; if x.at >= 0.0: x.at += shift
		if x.end != "" and not x.end in AirportField.ENDS: x.end = ""
		due[id] = x
