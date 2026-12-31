class_name QuietNight
extends RefCounted
## A quiet night: from 22 to 6 the town wants landings over the sea. The bay lies east of the runways, so that means landing on 27, towards the west.
## The question comes only when the wind makes it one: with some wind from behind the planes need more runway, and a crew may go around.
## Agree, and three landings over the houses break your word. Refuse, and the town counts them and complains.

const FROM := 22.0
const TO := 6.0
const SEA := "WEST"
const BREAKS := 3                        ## landings over the town that break a promise
const THANKS := 8                        ## landings over the sea after which the town says thank you, also when the shift ends before six
const ANGRY := 5                         ## without a promise: so many until the town hall phones
const Wind := preload("res://panels/runway_config.gd")

var c: Choices
var over_town := 0                       ## tonight, since the question
var over_sea := 0
var _word := 0
var _night := -1                         ## day number of the night it was asked for
var _asked := false
var _said := 0

func _init(choices: Choices) -> void: c = choices; Bus.phase_changed.connect(_on_phase)
func close() -> void: Bus.phase_changed.disconnect(_on_phase)

static func night(h := -1.0) -> bool: var x: float = Sim.hour if h < 0.0 else h; return x >= FROM or x < TO
## Is a landing in this direction over the houses, and does anybody sleep there?
static func wakes(flow: String) -> bool: return flow != SEA and night()
## For the screen Runways in use, "" by day or when the question is switched off: "over the sea" or "over the town"
static func words(flow: String) -> String: return "" if not night() or Life.it == null or not Life.it.choices.on("quiet") else ("over the sea" if flow == SEA else "over the town")
## What you have given your word for, for the screen Runways in use, "" without a promise.
static func promise() -> String: return "You promised the town: landings over the sea until 06:00.%s" % (" %d over the town so far." % Life.it.choices.quiet.over_town if Life.it.choices.quiet.over_town > 0 else "") if promised() else ""
static func promised() -> bool: return Life.it != null and Life.it.choices.quiet._word != 0

func second() -> void:
	if not c.on("quiet") or int(c.life.sim.time) % 5 != 0: return
	if not night():
		if _asked: _morning()
		return
	if _asked or not c.at([&"TWR"]) or not c.may("quiet"): return
	var tail: float = Wind.parts(SEA).x; var flow := str(c.life.sim.rwy_config.flow)
	if tail > Wind.TAIL_MAX or tail < 1.5 and flow == SEA or not c.life.sim.closed_runways.is_empty(): return      # impossible, or nothing to decide
	_ask(tail, flow)

func _ask(tail: float, flow: String) -> void:
	_asked = true; over_town = 0; over_sea = 0; _said = 0; c.begin("quiet", "rwy"); var kt := roundi(tail)
	c.life.calls.ring("quiet", {"who": "Town hall", "line": "terminal", "say": "Good evening, town hall here. People want to sleep. Can the planes land over the sea until six?", "ask": "landings over the sea until 06:00",
		"note": "Over the sea is runway 27. %s %s" % ["The wind is %d knots from behind there." % kt if kt > 0 else "The wind is no trouble there.", "You land %s now." % ("over the sea" if flow == SEA else "over the town")],
		"yes_text": "Over the sea", "no_text": "The wind decides", "yes": _agreed, "no": _refused})

func _agreed() -> String:
	_word = c.book.word("rwy:sea", "Landings come in over the sea until 06:00", "you", "town", float(c.life.sim.time_at(_six()))); return "Thank you. The whole town says good night."
func _refused() -> String: c.end("quiet"); return "Then we count them, and people will phone us."
func _six() -> float: var n: float = c.life.sim.now_h(); var d := floorf(n / 24.0) * 24.0 + TO; return d if d > n else d + 24.0

func _on_phase(a: Aircraft, _old: int, now: int) -> void:
	if now != Aircraft.Phase.LANDING_ROLL or not _asked or not night() or not Airport.RWY.has(a.approach_runway): return
	if a.approach_runway.begins_with("27"):
		over_sea += 1; if _word != 0 and over_sea == THANKS: c.points(15, "%d landings over the sea, as promised" % THANKS); c.life.tell("Town hall: it is quiet tonight. People sleep. Thank you.", "good")
		return
	over_town += 1; if a.emergency != "": over_town -= 1; return      # nobody minds that one
	if _word != 0 and over_town >= BREAKS:
		c.book.settle(_word, "broken", "%d landings over the town" % over_town); _word = 0; c.end("quiet"); c.points(-20, "You promised the town a quiet night"); c.life.tell("Town hall: that was the third one over our roofs. You gave us your word.", "bad"); _said = over_town
	elif _word == 0 and over_town - _said >= ANGRY:
		_said = over_town; c.points(-6, "The town complains about the noise"); c.life.tell("Town hall: %d planes over our roofs tonight. %d people have phoned." % [over_town, over_town * 7 + 3], "warn")

func _morning() -> void:
	_asked = false; c.end("quiet")
	if _word != 0: c.book.settle(_word, "kept", "%d landings over the sea" % over_sea); _word = 0; c.points(25, "A quiet night for the town"); c.life.tell("Town hall: thank you for the quiet night.", "good")
