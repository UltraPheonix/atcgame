class_name TakeoffSlots
extends RefCounted
## Take-off slots: Center has room for a flight only in a short window. The window stands on its strip, and Center does not take it before or after.
## Miss it, and it gets a new one some minutes later: it stands there, and everybody behind it stands there too.
## The question for the player: the one with the slot first, or the one that has already waited for eight minutes?
## The flight carries it: ac.tags.slot = {from, to, word, n}. Times are Sim.time.

const P := Aircraft.Phase
const LONG := 300.0                      ## s from the first to the last moment
const EASY := 30.0                       ## s before and after it that nobody at Center minds
const SOON := 480.0                      ## a flight is picked when it could take off after this ..
const LATE := 1500.0                     ## .. and before this
const AGAIN := 240.0                     ## s until the next window when one has been missed
const TRIES := 2                         ## after so many missed ones Center takes it as it comes

var c: Choices
var kept := 0
var missed := 0
var early := 0

func _init(choices: Choices) -> void: c = choices; Bus.phase_changed.connect(_on_phase); Bus.aircraft_removed.connect(_on_gone)
func close() -> void: Bus.phase_changed.disconnect(_on_phase); Bus.aircraft_removed.disconnect(_on_gone)

# ------------------------------------------------------------------ what other files ask
static func of(ac: Aircraft) -> Dictionary: return ac.tags.get("slot", {})
## Why Center does not want this takeoff now, "" when it may go or has no slot.
static func why_not(ac: Aircraft) -> String:
	var s := of(ac); if s.is_empty(): return ""
	if Sim.time < s.from - EASY: return "Its slot opens at %s, in %s" % [Choices.clock(s.from), UiKit.mmss(s.from - Sim.time)]
	return "" if Sim.time <= s.to + EASY else "Its slot ended at %s" % Choices.clock(s.to)
## [caption, value, does it press] for a strip, [] without a slot: first when it opens, then when it ends.
static func words(ac: Aircraft) -> Array:
	var s := of(ac); if s.is_empty() or not ac.on_ground or ac.phase == P.TAKEOFF_ROLL: return []
	if Sim.time < s.from - EASY: return ["Slot opens", Choices.clock(s.from), false]
	return ["Slot ends", Choices.clock(s.to), s.to - Sim.time < 120.0]
## The whole window: "10:24 to 10:29"
static func window(ac: Aircraft) -> String: var s := of(ac); return "" if s.is_empty() else "%s to %s" % [Choices.clock(s.from), Choices.clock(s.to)]

## For the computer at Ground and Tower. How much sooner than the others it should go: 0 without a slot, more when the window is about to end, -1 when it is too early to move it.
static func hurry(ac: Aircraft, way_s := 0.0) -> float:
	var s := of(ac); if s.is_empty(): return 0.0
	if Sim.time + way_s < s.from - EASY: return -1.0
	return clampf(1.0 - (s.to - Sim.time - way_s) / LONG, 0.1, 1.0)
## Seconds from the gate to the runway, for Ground.
static func way(ac: Aircraft) -> float: return 480.0 if ac.phase == P.PARKED else maxf(HourPlan.Flow.takeoff_eta(ac), 0.0)

# ------------------------------------------------------------------ a new one
func second() -> void:
	for a: Aircraft in c.life.sim.aircraft: if a.on_ground and a.tags.has("slot") and c.life.sim.time > float(a.tags.slot.to) + EASY and a.phase != P.TAKEOFF_ROLL: _miss(a)
	if int(c.life.sim.time) % 7 != 0 or not c.at([&"DEL", &"GND", &"TWR"]) or c.open.filter(func(o: Dictionary) -> bool: return o.kind == "slot").size() >= 2 or not c.may("slot") or c.life.slot_gap > 0.0: return      # when Center takes only one every three minutes nobody gets a window of his own
	var a := _pick(); if a != null: give(a)

## The flight whose time falls together with that of others: only there a slot asks for a decision.
func _pick() -> Aircraft:
	var best: Aircraft = null; var most := 0; var l: Array = c.life.sim.aircraft.filter(func(a: Aircraft) -> bool: return not a.is_arrival and a.on_ground)
	for a: Aircraft in l:
		if a.phase != P.PARKED or a.airline == "" or a.vfr or a.cruise_fl < 100 or a.emergency != "" or a.tags.has("slot") or a.tags.has("had_slot") or a.tags.has("visit") or a.sched_time <= 0.0: continue
		var t := eta(a); if t < SOON or t > LATE: continue
		var n := l.filter(func(o: Aircraft) -> bool: return o != a and absf(eta(o) - t) < 240.0).size(); if n > most: most = n; best = a
	return best
static func eta(a: Aircraft) -> float: return HourPlan.Flow.takeoff_eta(a)

func give(a: Aircraft, from := -1.0) -> void:
	var t := c.life.sim.time as float; if from < 0.0: from = t + eta(a) - 45.0
	var n: int = int(a.tags.get("slot", {}).get("n", 0)) + 1; a.tags.slot = {"from": from, "to": from + LONG, "word": 0, "n": n}; a.tags.had_slot = true
	a.tags.slot.word = c.book.word("cs:" + a.callsign, "%s takes off between %s" % [a.callsign, window(a).replace(" to ", " and ")], "center", "tower", from + LONG + EASY)
	if n == 1: c.begin("slot", a.callsign)
	c.life.note("Center gives %s a take-off slot, %s" % [a.callsign, window(a)])
	c.life.tell(("Center: %s may only take off between %s. It stands on the strip." if n == 1 else "Center: %s has missed its slot. The next one is between %s.") % [a.callsign, window(a).replace(" to ", " and ")], "info" if n == 1 else "warn")

# ------------------------------------------------------------------ what becomes of it
func _miss(a: Aircraft) -> void:
	missed += 1; c.book.settle(int(a.tags.slot.word), "broken", "still on the ground at %s" % Choices.clock(c.life.sim.time))
	if c.at([&"GND", &"TWR"]): c.points(-12, "%s missed its take-off slot" % a.callsign, a)
	c.life.pilots.impression(a, -1, "waited")
	if int(a.tags.slot.n) < TRIES: give(a, float(c.life.sim.time) + AGAIN); return
	a.tags.erase("slot"); c.end("slot", a.callsign); c.life.tell("Center: %s may go when it can. We make room for it." % a.callsign, "info")

func _on_phase(a: Aircraft, _old: int, now: int) -> void:
	if now != P.CLIMB or not a.tags.has("slot"): return
	var s: Dictionary = a.tags.slot; a.tags.erase("slot"); c.end("slot", a.callsign)
	if Sim.time < float(s.from) - EASY - 8.0:
		early += 1; c.book.settle(int(s.word), "broken", "it left too early"); c.life.tell("Center: %s came before its slot. There is no room for it yet." % a.callsign, "bad")
		if c.at([&"TWR"]): c.points(-15, "%s left before its slot" % a.callsign, a)
		return
	kept += 1; c.book.settle(int(s.word), "kept", "off at %s" % Choices.clock(Sim.time)); if c.at([&"GND", &"TWR"]): c.points(8, "%s left in its slot" % a.callsign, a)

func _on_gone(a: Aircraft) -> void:
	if not a.tags.has("slot"): return
	c.book.settle(int(a.tags.slot.word), "back", "it does not fly today"); a.tags.erase("slot"); c.end("slot", a.callsign)
