class_name Choices
extends RefCounted
## Questions that need a plan and not a fast click (PROGRESSION.md, part 1): take-off slots, the fog rules in three steps, a quiet night.
## This file keeps them few: at most three are open, a new one comes four to five minutes after the last, none while somebody is in trouble.
## Whatever is promised stands in the one book of the airport (boss/book.gd). No screen says which answer is best.

## Switch one off here and it never comes up. cfg.choices = false switches all of them off for one shift.
const ON := {"slot": true, "fog": true, "quiet": true}
const MOST := 3
const REST := 270.0                      ## s between two new ones
const FIRST := 100.0                     ## s before the first one of a shift
const FOG_AHEAD := 60.0                  ## fog does not wait for its turn: it only keeps this much distance

var life: Life
var book := BossBook.new()               ## a boss at his desk puts his own here: use(book)
var slots: TakeoffSlots
var fog: FogSteps
var quiet: QuietNight
var open: Array = []                     ## [{kind, key, t}]
var asked := {}                          ## kind -> how often
var most := 0                            ## the largest number that was open at once, for the tests
var times: Array = []                    ## when each one came, for the tests

func _init(l: Life) -> void:
	life = l; slots = TakeoffSlots.new(self); fog = FogSteps.new(self); quiet = QuietNight.new(self)
func close() -> void: slots.close(); fog.close(); quiet.close()

## The one book: in a shift with a boss it is his.
func use(b: BossBook) -> void: book = b

func on(kind: String) -> bool: return ON.get(kind, false) and life.cfg.get("choices", true)
## Has somebody at one of these desks to decide?
func at(desks: Array) -> bool: return desks.any(func(p: StringName) -> bool: return life.mine(p))

## May a new question of this kind come up now?
func may(kind: String) -> bool:
	if not on(kind) or open.size() >= MOST or life.sim.time < FIRST or trouble(): return false
	return times.is_empty() or life.sim.time - float(times[-1]) >= (REST if kind != "fog" else FOG_AHEAD)

## Somebody is in danger, or something large is going on: then nobody wants to plan.
func trouble() -> bool:
	if life.sim.crashed or life.sim.aircraft.any(func(a: Aircraft) -> bool: return a.emergency != "" and a.phase != Aircraft.Phase.PARKED and a.phase != Aircraft.Phase.ARRIVED): return true
	var s := life.field(); return s != null and s.trouble != null and s.trouble.large_running()

func begin(kind: String, key: String) -> void:
	open.append({"kind": kind, "key": key, "t": life.sim.time}); times.append(life.sim.time); asked[kind] = int(asked.get(kind, 0)) + 1; most = maxi(most, open.size())
func end(kind: String, key := "") -> void: open = open.filter(func(o: Dictionary) -> bool: return o.kind != kind or key != "" and o.key != key)
func is_open(kind: String) -> bool: return open.any(func(o: Dictionary) -> bool: return o.kind == kind)

func second() -> void:
	book.tick(life.sim.time); slots.second(); fog.second(); quiet.second()

func points(n: int, text: String, ac: Aircraft = null) -> void:
	var sc: Variant = life.mod("score"); if sc is ScoreKeeper: sc.add(n, text, "event" if n < 0 else "service", ac)

static func clock(t: float) -> String: return PanelCommon.clock_at(t)

func report() -> Dictionary: return {"choices": asked.duplicate(), "slots_kept": slots.kept, "slots_missed": slots.missed, "town_landings": quiet.over_town}
