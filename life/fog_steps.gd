class_name FogSteps
extends RefCounted
## Fog in three steps. 1 Prepare: Ops clears the ground at the landing beams, that takes four minutes, and it stays there for twenty. 2 In force: crews
## may land in thick fog, but everybody keeps so much room that a third of the landings is lost. 3 End.
## Too early costs landings. Too late, and the first crew does not see the runway and has to go around. The weather office knows only roughly when it comes.
## Where: airfield screen, page Fog, and the red switch "Low visibility" on the airfield desk. The switch works without step 1 too: then the four minutes begin with it.

enum { NONE, PREPARING, READY, FORCE }
const NEEDS := 240.0                     ## s until the ground is clear
const HOLDS := 1200.0                    ## s that Ops can stay there
const NEAR := 900.0                      ## s ahead that the weather office speaks of fog
const FEWER := 1.5                       ## so much longer is the way from one landing to the next
const CLEAR := 4500.0                    ## ft of sight that need no rules
const LEFT_ON := 480.0                   ## s of good sight after which the staff ends rules that somebody forgot

var c: Choices
var step := NONE
var ready_t := 0.0                       ## when the ground is clear
var lost := 0.0                          ## landings that the rules have cost so far
var yours := false                       ## the player has said that he decides when they start
var _word := 0
var _asked_t := -9999.0
var _good := 0.0
var _said_good := false

func _init(choices: Choices) -> void: c = choices
func close() -> void: pass
static func it() -> FogSteps: return Life.it.choices.fog if Life.it != null and Life.it.choices != null and Life.it.choices.on("fog") else null

# ------------------------------------------------------------------ what other files ask
## The rules are in force, whoever has switched them on.
static func in_force() -> bool: return Game.field != null and Game.field.low_vis
## The staff leaves the start and the end to the player as long as he has said so and is not far too late.
static func player_decides() -> bool: var f := it(); return f != null and f.yours and c_at(f)
static func c_at(f: FogSteps) -> bool: return f.c.at([&"TWR"])

## The row of the check list on the page Fog: {ok, note, label, run, name (with a button the name says what the rules cost)}. Without this question it is the plain switch.
static func row(f: AirportField) -> Dictionary:
	var me := it()
	if me == null: return {"ok": f.low_vis, "note": "In force" if f.low_vis else "Not in force", "label": "" if f.low_vis else "Switch on", "run": func() -> void: f.set_low_vis(true)}
	var slow := "%d landings, not %d" % [roundi(HourPlan.room({}, true).x), roundi(HourPlan.room({}, false).x)]
	if f.low_vis: return {"ok": f.fog_wait <= 0.0, "name": slow + " an hour" if f.fog_wait <= 0.0 else "", "note": "In force" if f.fog_wait <= 0.0 else "Clear in %s" % UiKit.mmss(f.fog_wait), "label": "End them", "run": func() -> void: f.set_low_vis(false)}
	match me.step:
		PREPARING: return {"ok": false, "note": "Ready in %s" % UiKit.mmss(maxf(me.ready_t - Sim.time, 0.0)), "label": "", "run": Callable()}
		READY: return {"ok": false, "note": "Prepared", "name": "Rules: " + slow, "label": "Put in force", "run": func() -> void: f.set_low_vis(true)}
	return {"ok": false, "note": "Not prepared", "label": "Prepare", "run": me.prepare}

## What the rules mean for the next half hour, one line for the page Fog.
static func cost_words() -> String:
	var n: int = HourPlan.landings(1800.0).size(); var a := HourPlan.room({}, false).x * 0.5; var b := HourPlan.room({}, true).x * 0.5
	return "Next 30 minutes: %d want to land. Room for %d, with the rules for %d." % [n, roundi(a), roundi(b)]

# ------------------------------------------------------------------ the steps
func prepare() -> void:
	if step != NONE or Game.field == null or Game.field.low_vis: return
	step = PREPARING; ready_t = Sim.time + NEEDS; c.life.note("Ops 1 clears the ground at the landing beams"); c.life.tell("Ops 1: we clear the ground at the landing beams. Four minutes.", "info")

func second() -> void:
	var f: AirportField = Game.field; if f == null or not c.on("fog"): return
	var now: float = c.life.sim.time
	if f.low_vis and step != FORCE: _begin(f, now)
	elif not f.low_vis and step == FORCE: _end(f)
	match step:
		PREPARING:
			if now >= ready_t: step = READY; c.life.note("The airfield is ready for the fog rules"); c.life.tell("Ops 1: the ground is clear. Put the fog rules in force when you need them.", "good")
		READY:
			if now >= ready_t + HOLDS: step = NONE; c.life.note("Ops 1 has gone back to its rounds"); c.life.tell("Ops 1: no fog so far, we go back to our rounds. The preparation is over.", "info")
		FORCE:
			f.fog_wait = maxf(ready_t - now, 0.0); lost += _missing() / 3600.0
			_good = _good + 1.0 if f.rvr_ft > CLEAR else 0.0
			if _good > 60.0 and not _said_good and c.at([&"TWR"]): _said_good = true; c.life.tell("Weather office: you can see far again. The fog rules are still in force.", "info")
			if _good > LEFT_ON and yours: f.set_low_vis(false); c.life.tell("Ops 1 has ended the fog rules. Nobody needed them any more.", "info")
	if step == NONE or step == READY: f.fog_wait = 0.0
	if c.is_open("fog") and step in [NONE, READY] and AirportCommon.fog_coming(f) == 0.0 and f.rvr_ft > CLEAR and now - _asked_t > NEAR + 300.0: _settle("back", "the fog did not come"); yours = false
	if step == NONE and int(now) % 5 == 0: _look(f, now)

## Landings an hour that nobody can make because of the rules, as long as somebody wants to land.
func _missing() -> float: return maxf(HourPlan.room({}, false).x - HourPlan.room({}, true).x, 0.0) if HourPlan.landings(900.0).size() > int(HourPlan.room({}, true).x * 0.25) else 0.0

func _begin(f: AirportField, now: float) -> void:
	if step != READY: ready_t = now if now < 5.0 or not c.at([&"TWR"]) else (ready_t if step == PREPARING else now + NEEDS)      # the shift began in fog: the crew before you has prepared it; the computer at Tower always prepares in time
	var s := c.life.field(); if yours and s != null and not s.staff.by_player("low_vis", now - 3.0): c.book.settle(_word, "broken", "Ops 1 had to start them"); _word = 0; c.life.tell("Ops 1: the fog is here and nobody said anything. We have started the rules.", "warn")
	step = FORCE; _good = 0.0; _said_good = false; f.fog_wait = maxf(ready_t - now, 0.0)
	if f.fog_wait > 0.0 and c.at([&"TWR"]): c.life.tell("Ops 1: nobody has prepared this. Crews can land in thick fog in %s." % UiKit.mmss(f.fog_wait), "warn")
func _end(f: AirportField) -> void:
	step = NONE; f.fog_wait = 0.0; _settle("kept", "ended at %s" % Choices.clock(c.life.sim.time)); yours = false
	c.life.note("The fog rules are over. They cost about %d landings" % roundi(lost)); _asked_t = c.life.sim.time

func _settle(state: String, note: String) -> void:
	c.end("fog"); if _word != 0: c.book.settle(_word, state, note); _word = 0

## The weather office phones when fog is on its way. It is never sure about the minute.
func _look(f: AirportField, now: float) -> void:
	if not c.at([&"TWR"]) or f.low_vis or now - _asked_t < NEAR or not c.may("fog"): return
	var s := AirportCommon.fog_coming(f); if s < 120.0 or s > NEAR: return
	_asked_t = now; var about := snappedf(s * c.life.rng.randf_range(0.7, 1.4) / 60.0, 1.0)
	c.begin("fog", "wx")
	c.life.calls.ring("fog", {"who": "Weather office", "line": "met", "say": "Weather office. Fog comes in from the sea, in about %d minutes. It can be sooner, and it can stay away. Shall Ops prepare the airfield?" % about, "ask": "fog in about %d minutes, sooner or later or not at all. Prepare the airfield" % about,
		"note": cost_words(), "yes_text": "Prepare", "no_text": "Wait", "yes": _agreed.bind(true), "no": _agreed.bind(false)})

func _agreed(yes: bool) -> String:
	yours = true; _word = c.book.word("wx", "You say when the fog rules start and end", "you", "ops1")
	if yes: prepare(); return "Four minutes. Then you say when the rules start."
	return "Then it takes four minutes when you need it."
