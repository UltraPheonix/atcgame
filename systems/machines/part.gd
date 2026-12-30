class_name MachinePart
extends RefCounted
## One family of machines in the lower rooms: what it is doing, what can break in it, and how a person puts it right. Pure simulation, no nodes.
## systems/machines/works.gd owns all of them, steps them and hands them the troubles that systems/effects/trouble.gd starts.

const AUTO_S := 75.0                     ## s until an automatic change-over helps itself, if nobody was faster

var w: TowerWorks
var b: Building

func _init(works: TowerWorks) -> void: w = works; b = works.b

func step(_dt: float) -> void: pass
## One line for every machine, see TowerWorks.status()
func status() -> Array: return []
## Is this the moment for such a trouble at all?
func can(_kind: String) -> bool: return true
## How much more or less often than usual, by weather and load. 0 = not now
func likely(_kind: String) -> float: return 1.0
func begin(_x: Dictionary) -> void: pass
## The sign before the failure: something a careful person can still act on
func hint(x: Dictionary) -> void: x.was = 0
## ... and did
func saved(_x: Dictionary) -> bool: return false
## The tower works well enough again, by the way round or by the repair
func ok(_x: Dictionary) -> bool: return true
## Really repaired
func over(_x: Dictionary) -> bool: return true
## What the technician does
func repair(_x: Dictionary) -> void: pass
## The quick way round, as if somebody had turned the switch upstairs. True when there was something to do
func quick(_kind: String) -> bool: return false
## Everything on, for a fresh tower or one that was started with "skip"
func well() -> void: pass

## Something helped itself: the trouble still ends, but nobody earned it
func by_itself() -> void:
	for x in w.active.values(): if x.get("part", "") != "" and w.parts.get(x.part) == self: x.auto = true

func say(text: String, kind := "info") -> void: w.say(text, kind)

## "1 minute", "5 minutes"
static func many(n: int, what: String) -> String: return "%d %s%s" % [n, what, "" if n == 1 else "s"]
## {id, name, level, room, state "ok"|"warn"|"fault"|"off", text, cost, todo, alarm: does it light a window}
static func line(id: String, name: String, level: String, room: String, state: String, text: String, cost := "", todo := "", alarm := true) -> Dictionary:
	return {"id": id, "name": name, "level": level, "room": room, "state": state, "text": text, "cost": cost, "todo": todo, "alarm": alarm and state in ["warn", "fault"]}

## A pair of machines, one works and one waits, with a switch 1 - Auto - 2. Used by pumps, chillers, radar motors, radar channels, fuel pumps.
class Pair extends RefCounted:
	var well := {1: true, 2: true}
	var pick := "AUTO"                   ## "1" | "AUTO" | "2"
	var now := 1
	var lost := 0.0                      ## s without a working one
	var patience := AUTO_S               ## s until the automatic side acts
	var moved := false                   ## it has just changed over by itself
	func set_pick(v: String) -> void: pick = v; if v != "AUTO": now = int(v)
	func works() -> bool: return well[now]
	func other() -> int: return 3 - now
	func step(dt: float) -> void:
		moved = false
		if well[now]: lost = 0.0; return
		lost += dt
		if pick == "AUTO" and lost >= patience and well[other()]: now = other(); lost = 0.0; moved = true
	func spare() -> bool: return well[1] and well[2]

# ------------------------------------------------------------------ the endless airport remembers (core/freeplay.gd): plain values and the pairs
func _pairs() -> Array: return get_property_list().filter(func(p): return p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and get(p.name) is Pair).map(func(p): return String(p.name))
func save() -> Dictionary:
	var d := Keep.of(self); for n in _pairs(): d[n] = Keep.of(get(n))
	return d
func load(d: Dictionary) -> void:
	Keep.into(self, d); for n in _pairs(): Keep.into(get(n), d.get(n))
