class_name Chains
extends RefCounted
## One thing leads to another, and each link can be cut:
##   somebody lands with damage -> parts on the runway -> the next one bursts a tyre, runway closed -> arrivals circle -> one of them is short of fuel
## Cut by: an inspection before the next one rolls; the other runway for the arrivals (or a quick clean-up).
## Nothing here starts by itself: the first link is always an event of sim/events.gd.

const P := Aircraft.Phase
const PARTS := {"bird": "parts of the engine cover", "engine": "parts of the engine", "gear": "pieces of the brakes"}
const SAID := {"bird": "Bird strike", "engine": "Engine failure", "gear": "Trouble with the gear", "parts": "parts on the runway", "tyre": "a burst tyre", "fuel": "an arrival short of fuel"}
const GRACE := 150.0                      ## s in which nobody rolls over the parts: time to send Ops
const HOLD_WARN := 150.0                 ## s a runway for arrivals is shut before Center gets worried
const HOLD_FUEL := 330.0                 ## s before one of those who circle runs short

var life: Life
var rng := RandomNumberGenerator.new()
var steps: Array = []                    ## what followed from what: ["bird", "parts", ...]
var cut := 0                             ## links the player has cut
var parts := {}                          ## {pair, t, text}: lying there, nobody has looked yet
var _shut := {}                          ## {since, warned, fuel}
var hint := ""

func _init(l: Life) -> void: life = l; rng.seed = hash("chains") + int(l.cfg.get("seed", 1)); Bus.phase_changed.connect(_on_phase)
func close() -> void: Bus.phase_changed.disconnect(_on_phase)

func _events() -> ShiftEvents: return life.sim.events
func active() -> bool: return life.sim.cfg.get("events", false) and life.field() != null

func _on_phase(ac: Aircraft, _old, phase) -> void:
	if not active() or not phase in [P.LANDING_ROLL, P.TAKEOFF_ROLL]: return
	var rw: String = ac.approach_runway if phase == P.LANDING_ROLL else ac.assigned_runway; if not AirportField.SIDE.has(rw): return
	var pair: String = AirportField.SIDE[rw]
	if phase == P.LANDING_ROLL and PARTS.has(ac.emergency) and parts.is_empty() and rng.randf() < 0.75: drop(ac, pair, ac.emergency)
	elif not parts.is_empty() and parts.pair == pair and life.sim.time - parts.t > GRACE and life.field().f.debris.has(pair) and rng.randf() < 0.6: _burst(ac, pair)

## It says so itself: whoever listens can send Ops at once.
func drop(ac: Aircraft, pair: String, kind: String) -> void:
	var f := life.field().f; f.drop_debris(pair, -1.0, PARTS[kind]); f.debris[pair].known = true; parts = {"pair": pair, "t": life.sim.time, "kind": kind, "send": life.sim.time + rng.randf_range(40.0, 90.0) if not life.mine(&"TWR") and rng.randf() < 0.8 else INF}; steps = [kind, "parts"]; Radio.pilot_call(ac, &"POSITION", {"text": "we may have lost something on the runway"}); life.note("%s may have left %s on runway %s" % [ac.callsign, PARTS[kind], pair])

func _burst(ac: Aircraft, pair: String) -> void:
	var text := "%s rolled over %s and burst a tyre. Runway %s is closed" % [ac.callsign, PARTS[parts.kind], pair]
	if not _events().trigger("debris", {"pair": pair, "ac": ac, "text": text, "say": "we rolled over something, a tyre has burst"}): return      # something else is going on: the parts still lie there for the next one
	parts = {}; life.field().f.debris.erase(pair); steps.append("tyre"); hint = "%s, then parts on the runway, then a burst tyre. A runway inspection right after the first landing would have stopped it." % SAID[steps[0]]

func second() -> void:
	if not active(): return
	if not parts.is_empty() and not life.field().f.debris.has(parts.pair):
		parts = {}; if life.mine(&"TWR"): cut += 1; _points(20, "The runway was checked in time")
		life.tell("Ops found the parts before anybody rolled over them.", "good")
	if not parts.is_empty() and life.sim.time > parts.send: parts.send = INF; life.field().f.order_job("debris", parts.pair)          # somebody else sits at Tower and does it
	var arr: Array = life.sim.rwy_config.arr; var shut: bool = not arr.is_empty() and arr.all(func(r): return life.sim.closed_runways.has(Airport.RWY[r].pair)) and life.sim.closed_runways.size() < 2
	if not shut:
		if _shut.get("warned", false) and not _shut.get("fuel", false): cut += 1; _points(10, "The arrivals did not have to circle for long")
		_shut = {}; return
	if _shut.is_empty(): _shut = {"since": life.sim.time, "warned": false, "fuel": false}
	var t: float = life.sim.time - _shut.since
	if t > HOLD_WARN and not _shut.warned and not _circling().is_empty(): _shut.warned = true; life.tell("Center: the arrivals circle and their fuel goes down. Can they have the other runway?", "warn"); life.note("Center asks for the other runway for the arrivals")
	if t > HOLD_FUEL and not _shut.fuel and _events().current.is_empty() or t > HOLD_FUEL and not _shut.fuel and _events().current.get("kind", "") == "debris" and _events().step_aside():
		var l := _circling(); if l.is_empty(): return
		_shut.fuel = true
		if _events().trigger("fuel", {"ac": l[0]}): steps.append("fuel"); hint = "The runway for the arrivals was shut for %d minutes and one of them ran short of fuel. Give the arrivals the other runway early." % int(t / 60.0)

func _circling() -> Array: return life.sim.aircraft.filter(func(a): return a.is_arrival and a.phase == P.ARRIVAL and a.emergency == "" and a.approach_runway == "" and a.airline != "")
func _points(n: int, text: String) -> void:
	var sc: Variant = life.mod("score"); if sc is ScoreKeeper and (life.mine(&"TWR") or life.mine(&"APP")): sc.add(n, text, "event", null, true)
func report() -> Dictionary: return {"chain": steps.duplicate(), "chain_cut": cut, "chain_hint": hint}
