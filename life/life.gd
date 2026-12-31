class_name Life
extends RefCounted
## What makes one shift differ from the next. Exists only while cfg.living or cfg.day is set; made by sim/traffic.gd, stepped once a second by sim/events.gd.
## It holds the parts (day, pilots, others, chains, calls, director, logbook) and carries out what the kind of day has planned.

const P := Aircraft.Phase
static var it: Life = null

var sim
var cfg := {}
var day := {}                            ## entry of Days.LIST, or {} on an ordinary day
var words := {}                          ## {name, brief, plan} with clock times
var rng := RandomNumberGenerator.new()
var spare_radar := false
var slot_gap := 0.0                      ## s between two takeoffs that Center accepts, 0 = any
var slot_at := 0.0                       ## the next takeoff may happen now or later than this
var early := 0                           ## takeoffs that Center did not want yet
var log_: Array = []                     ## [{t, text}] what this day did, for the report and the tests
var pilots: Pilots
var wishes: Wishes
var director: Director
var calls: Calls
var others: Others
var chains: Chains
var choices: Choices                     ## take-off slots, the fog rules in steps, a quiet night
var parts: Array = []
var slot_end := INF                      ## the gap between takeoffs ends at this time
var extra_nm := 0.0                      ## more room between arrivals, agreed on the phone
var extra_until := -1.0
var push_max := 5                        ## how many departures Ground lets out at the same time
var push_until := -1.0
var _acts: Array = []
var _told := false
var _checks: Array = []                  ## desks where this is the check shift, until it has been said

static func wanted(c: Dictionary) -> bool:
	return (c.get("living", false) or str(c.get("day", "")) != "") and str(c.get("tutorial", "")) == "" and not c.get("empty", false) and not c.get("attract", false)

func _init(s, c: Dictionary) -> void:
	sim = s; cfg = c; it = self; rng.seed = hash("life") + int(c.get("seed", 1)); day = Days.by_id(str(c.get("day", ""))); words = Days.words(c)
	for a in day.get("acts", []): _acts.append(a.duplicate())
	Bus.phase_changed.connect(_on_phase); pilots = Pilots.new(self); wishes = Wishes.new(self); calls = Calls.new(self); others = Others.new(self); chains = Chains.new(self); director = Director.new(self); choices = Choices.new(self); parts = [pilots, wishes, calls, others, chains, director, choices]

func close() -> void:
	for x in parts: x.close()
	if Bus.phase_changed.is_connected(_on_phase): Bus.phase_changed.disconnect(_on_phase)
	if it == self: it = null

# ------------------------------------------------------------------ small helpers for the parts
func mod(n: String) -> Variant: return sim.modules.get(n) if "modules" in sim else null
func field() -> AirportSystems: return AirportSystems.it if AirportSystems.it != null and AirportSystems.it.f != null else null
func mine(p: StringName) -> bool: return Game.staffing.get(p, "AI") == "PLAYER"
func note(text: String) -> void: log_.append({"t": sim.time, "text": text}); var s := field(); if s != null: s.note("terminal", text)
func tell(text: String, kind := "info") -> void:
	var s := field()
	if s != null: s.say_to_player(text, kind)
	else: Bus.toast.emit(text, kind)
func desks() -> Array: return Airport.POSITIONS.filter(func(p): return mine(p)).map(func(p): return String(p))
## In endless play a kind of day lasts from `from` to `to` of its cause (core/freeplay.gd); between causes it is an ordinary hour without an end.
func endless() -> bool: return cfg.get("endless", false)
func length() -> float: return maxf(float(cfg.get("minutes", 30.0)), 5.0) * 60.0 if not endless() else (Game.free.cause_length() if not day.is_empty() else 7200.0)
func passed() -> float:
	if endless(): return clampf(Game.free.cause_passed(), 0.0, length()) if not day.is_empty() else fposmod(sim.time, 3600.0)
	var t: Variant = mod("traffic"); return sim.time - (t._t0 if t is TrafficManager else 0.0)
## Words of our own on a frequency ("approved", "unable, traffic ahead"). The crew answers "roger".
func controller_says(pos: StringName, ac: Aircraft, text: String) -> void:
	if not Radio.channels.has(pos) or not sim.aircraft.has(ac): return
	var line := Phraseology.render("{cs}, " + Phraseology.tokenize(text), ac); line.kind = "INFO"; line.cmds = []
	Radio._sync(); Radio._enqueue(Radio.channels[pos], {"type": "ATC", "ac": ac, "cmds": [], "line": line, "player": mine(pos), "prio": 1, "wait": 0.1, "fixed": {"life": true}})
func offer_call(p: StringName) -> bool: return calls.offer(p)
func offer_guest(p: StringName) -> bool: return others.offer(p)
static func mmss(s: float) -> String: return "%d:%02d" % [int(s) / 60, int(s) % 60]

# ------------------------------------------------------------------ what other files ask
static func scan_s() -> float: return 12.0 if it != null and it.spare_radar else 4.8
static func room() -> float: return 0.0 if it == null else it.extra_nm + (1.2 if it.spare_radar else 0.0) + (1.6 if it._shut != "" else 0.0)      ## more miles between arrivals
static func pushes() -> int: return 8 if it == null else it.push_max
static func miles() -> float: return 4.0 if it != null and it.spare_radar else 3.0
## Why Center does not want this takeoff yet, "" when it may go.
static func slot_text() -> String:
	return "" if it == null or it.slot_gap <= 0.0 or it.sim.time >= it.slot_at else "Center takes the next one in %s" % mmss(it.slot_at - it.sim.time)
func beats() -> Array: return day.get("beats", ShiftShape.BEATS)
func mix() -> Dictionary: return day.get("mix", {})
func weight(kind: String) -> float: return float(day.get("events", {}).get(kind, 1.0))
func briefing() -> String: return "" if words.is_empty() else "%s %s" % [words.brief, words.plan]

# ------------------------------------------------------------------ before the first aircraft appears
func prepare() -> void:
	if day.has("id"): Days.remember(day.id)
	while not _acts.is_empty() and _acts[0][0] <= 0.0: _do(_acts.pop_front())

## Endless play: the day of the calendar brings its cause, its acts run on the clock, and at its end everything it changed is put back.
func _follow_calendar() -> void:
	var c: Dictionary = Game.free.today; var on: bool = not c.is_empty() and Game.free.cause_passed() >= 0.0 and Game.free.now() < float(c.to); var id := str(c.get("id", "")) if on else ""
	if id == str(day.get("id", "")): return
	while not _acts.is_empty(): _do_late(_acts.pop_front())
	if spare_radar: _do([0.0, "spare_radar", 0.0])
	if slot_gap > 0.0: _do([0.0, "slots", 0.0])
	if _shut != "": var s := _shut; _shut = ""; _open(s)
	day = Days.by_id(id) if on else {}; words = {"name": c.name, "brief": c.brief, "plan": c.plan} if on else {}; cfg["day"] = id
	for a in day.get("acts", []): _acts.append(a.duplicate())
	if on: Days.remember(id); note("%s begins" % c.name); _show()

## What is long over when the player comes back is not done again: a guest has landed, a runway is only opened, never closed for a moment.
func _do_late(a: Array) -> void: if str(a[1]) in ["open", "slots", "spare_radar"] and (str(a[1]) == "open" or float(a[2]) <= 0.0): _do(a)

func second() -> void:
	if endless(): _follow_calendar()
	if not _told and sim.time > 1.0: _told = true; _show(); _checks = [] if endless() else Logbook.checks(desks())      # an airport without an end has no result that could pass one
	if not _checks.is_empty() and sim.time > 45.0:
		for d in _checks: var lv := int(Logbook.desk(Logbook.book(), d).rating); tell("This is your check shift at %s for %s: %d points or more, and nobody too close." % [Logbook.DESK[d], Logbook.LEVELS[lv + 1], Logbook.NEED[lv]], "info")
		_checks = []
	while not _acts.is_empty() and passed() >= float(_acts[0][0]) * length():
		var a: Array = _acts.pop_front()
		if endless() and str(a[1]) == "visit" and passed() - float(a[0]) * length() > 120.0: continue
		_do(a)
	if slot_gap > 0.0 and not _waiting().is_empty() and slot_text() != "": sim.raise_alert("info", "center", slot_text() + ".", [], "center_slot")
	else: sim.clear_alert("center_slot")
	if day.get("id", "") == "works" and _shut != "": _one_runway()
	if sim.time > slot_end: slot_end = INF; slot_gap = 0.0; sim.clear_alert("center_slot"); tell("Center: takeoffs as you like again.", "good")
	if extra_nm > 0.0 and sim.time > extra_until: extra_nm = 0.0
	if _president != null: _receive()
	if push_max < 5 and sim.time > push_until: push_max = 5
	for x in parts: x.second()

func _show() -> void:
	if words.is_empty(): return
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null and "mods" in Game.main else null
	if hud is Node and "tip" in hud: hud.tip = {"title": "Today: " + words.name, "body": briefing(), "t": 40.0}
	else: Bus.toast.emit("Today: %s. %s" % [words.name, words.brief], "info")

func _waiting() -> Array: return sim.aircraft.filter(func(a): return a.phase == P.HOLD_SHORT or a.phase == P.LINED_UP)

# ------------------------------------------------------------------ what the kind of day does
var _shut := ""

func _do(a: Array) -> void:
	match str(a[1]):
		"close": _shut = str(a[2]); _close(_shut)
		"open": _open(str(a[2])); _shut = ""
		"slots":
			slot_gap = float(a[2]); slot_at = sim.time
			if slot_gap > 0.0: note("Center takes one departure every %d minutes" % int(slot_gap / 60.0)); tell("Center: one departure every %d minutes from now on." % int(slot_gap / 60.0), "warn")
			else: sim.clear_alert("center_slot"); note("Center takes every departure again"); tell("Center: all controllers are back. Send departures as you like.", "good")
		"spare_radar":
			spare_radar = float(a[2]) > 0.0; note("The spare radar is in use" if spare_radar else "The big radar is back")
			tell("The big radar stops now. The spare one turns slowly: keep 4 miles between aircraft." if spare_radar else "The big radar turns again. 3 miles are enough.", "warn" if spare_radar else "good")
		"visit": _visit()
		_: act.emit(str(a[1]), a[2])

signal act(what, value)                  ## a planned thing that belongs to another part ("guest")

func _runways(pair: String) -> Dictionary:  ## everything on the runway that is not `pair`
	var west: bool = sim.rwy_config.flow == "WEST"; var e: String = ("27L" if west else "09R") if pair == "09L/27R" else ("27R" if west else "09L")
	return {"flow": sim.rwy_config.flow, "arr": [e], "dep": [e]}

func _close(pair: String) -> void:
	var s := field(); var ai: Variant = mod("ai_controllers"); var why := "repair work"
	sim.closed_runways[pair] = why; if ai is AIControllers: ai.closed[pair] = why
	var at: Variant = mod("atis"); if at is AtisBuilder: at.add_notice("closed_" + pair, "Runway %s closed" % pair, "Runway %s is closed" % Airport.RWY[pair.split("/")[1]].name)
	sim.set_runway_config(_runways(pair)); note("Runway %s is closed for repair work" % pair)
	if s != null: s.f.order_job("lamps", pair)

func _open(pair: String) -> void:
	var ai: Variant = mod("ai_controllers"); if ai is AIControllers: ai.closed.erase(pair)
	sim.closed_runways.erase(pair); var at: Variant = mod("atis"); if at is AtisBuilder: at.remove_notice("closed_" + pair)
	note("Runway %s is open again" % pair)
	if mine(&"TWR"): tell("The repair is done. Runway %s is open again: use both runways." % pair, "good")
	else: sim.set_runway_config(AIControllers.config_for(sim.rwy_config.flow))
	sim.atis.stale = true

## While one runway is closed nobody may plan for it, also after the wind has turned.
func _one_runway() -> void:
	var bad := func(l: Array) -> bool: return l.any(func(r): return Airport.RWY[r].pair == _shut)
	if not mine(&"TWR") and (bad.call(sim.rwy_config.arr) or bad.call(sim.rwy_config.dep)): sim.set_runway_config(_runways(_shut))
	var ai: Variant = mod("ai_controllers")
	if not sim.closed_runways.has(_shut): sim.closed_runways[_shut] = "repair work"
	if ai is AIControllers: ai.closed[_shut] = "repair work"

func _visit() -> void:
	var tr: Variant = mod("traffic"); if not tr is TrafficManager: return
	tr.invite({"type": "A333", "airline": "AUR"}, 0.0, func(ac: Aircraft):
		ac.tags.visit = true; note("%s carries the president" % ac.callsign)
		_president = ac; _receive())

var _president: Aircraft = null
## The visit is the story of the day from the moment nothing else keeps everybody busy.
func _receive() -> void:
	if _president == null: return
	if _president.on_ground or not sim.aircraft.has(_president): _president = null; return
	var ev: Variant = mod("events"); if ev is ShiftEvents and ev.trigger("vip", {"ac": _president, "who": "the president"}): _president = null

func _on_phase(ac: Aircraft, _old, now) -> void:
	if now != P.CLIMB or slot_gap <= 0.0: return
	if sim.time < slot_at - 8.0:
		early += 1; var sc: Variant = mod("score"); var text := "%s left %s too early for Center" % [ac.callsign, mmss(slot_at - sim.time)]
		if mine(&"TWR"): (sc.add(-15, text, "event", ac, true) if sc is ScoreKeeper else null); tell("Center: %s came too early. We cannot take them that fast." % ac.callsign, "bad")
		slot_at += slot_gap
	else: slot_at = maxf(sim.time, slot_at) + slot_gap

func report() -> Dictionary:
	var r := {"day": day.get("id", ""), "day_name": words.get("name", ""), "day_log": log_.duplicate(true)}
	for x in parts: r.merge(x.report())
	return r
