class_name Director
extends RefCounted
## Keeps somebody at the player's desks busy, but never drowned. Moves only real things: the next departure calls earlier, a crew asks for a favour,
## Ops wants to inspect a runway, a neighbour phones, one more flight arrives. In an overload new traffic waits outside for a while.

const WAIT := {"trainee": 32.0, "controller": 20.0, "expert": 12.0}      ## s of nothing before it looks for something to do
const FULL := {"trainee": 3.0, "controller": 4.4, "expert": 6.0}         ## decisions a minute that are too many
const MOST_HELD := 300.0
const P := Aircraft.Phase

var life: Life
var rng := RandomNumberGenerator.new()
var done: Array = []                     ## times of decisions
var quiet := 0.0                         ## s since the player did, heard or was asked anything
var moves := {}                          ## what it did -> how often
var held := 0.0
var _next := 25.0
var _last := {}                          ## what -> time
var _held_at := -99.0
var _asked := 0

func _init(l: Life) -> void: life = l; rng.seed = hash("director") + int(l.cfg.get("seed", 1)); Bus.radio_message.connect(_on_said)
func close() -> void: Bus.radio_message.disconnect(_on_said)

func _on_said(m: Dictionary) -> void:
	if m.get("from") == "ATC" and m.get("player", false): decided()
	elif m.get("from") == "PILOT" and life.mine(StringName(str(m.get("pos", "")))): quiet = 0.0
func decided() -> void: done.append(life.sim.time); quiet = 0.0

func help() -> String: return str(life.cfg.get("help", Settings.get_v("game/help")))
func desks() -> Array: return Airport.POSITIONS.filter(func(p): return life.mine(p))
## Decisions a minute over the last while.
func pace(seconds := 90.0) -> float: return done.filter(func(t): return t > life.sim.time - seconds).size() * 60.0 / maxf(minf(seconds, life.sim.time), 20.0)
func waiting() -> int: return life.sim.aircraft.filter(func(a): return a.request != &"" and life.mine(a.controller) or not Radio.pending_error(a).is_empty()).size() + (life.field().questions.size() if life.field() != null else 0)

func second() -> void:
	var mine := desks(); if mine.is_empty(): return
	var n := waiting(); quiet += 1.0; var q := life.field().questions.size() if life.field() != null else 0
	if q > _asked: quiet = 0.0
	_asked = q
	var full: float = FULL.get(help(), 4.4)
	if (pace() > full or n >= 6 and pace() > full * 0.6) and held < MOST_HELD and life.sim.time - _held_at > 30.0:
		var tr: Variant = life.mod("traffic"); if tr is TrafficManager: tr.hold_back(30.0); held += 30.0; _held_at = life.sim.time; moves["hold"] = moves.get("hold", 0) + 1
	if life.sim.time < _next or quiet < _patience() or n >= 5 or not life.endless() and life.passed() > life.length() - 45.0: return
	_next = life.sim.time + 4.0; mine = mine.duplicate(); if mine.size() > 1: mine.sort_custom(func(a, b): return float(_last.get(a, 0.0)) < float(_last.get(b, 0.0)))
	for p in mine: if _something(p): _last[p] = life.sim.time; _next = life.sim.time + 9.0; return

## Patience follows the shape of the shift: a breather may be a breather.
func _patience() -> float:
	return clampf(float(WAIT.get(help(), 20.0)) / clampf((ShiftShape.intensity(life.passed() / life.length(), life.beats()) if not life.endless() or not life.day.is_empty() else 1.0), 0.75, 1.4), 9.0, 40.0)

func _something(p: StringName) -> bool:
	var l := ["wish", "traffic", "call", "team", "guest"]; var order := {}
	for k in l: order[k] = float(_last.get(k, -999.0 - rng.randf()))
	l.sort_custom(func(a, b): return order[a] < order[b])                        # what has not been used for longest
	for k in l:
		if life.sim.time - float(_last.get(k, -999.0)) < {"wish": 25.0, "traffic": 20.0, "call": 60.0, "team": 540.0, "guest": 420.0}[k]: continue
		var ok := false
		match k:
			"wish": ok = life.wishes.offer(p)
			"traffic": ok = _traffic(p)
			"call": ok = life.offer_call(p)
			"team": ok = _team(p)
			"guest": ok = life.offer_guest(p)
		if ok: _last[k] = life.sim.time; moves[k] = moves.get(k, 0) + 1; return true
	return false

func _traffic(p: StringName) -> bool:
	var tr: Variant = life.mod("traffic"); if not tr is TrafficManager or tr.paused: return false
	if life.sim.aircraft.any(func(a): return a.controller == &"DEL" and a.request != &""): return false            # Delivery is busy already
	if p == &"DEL": return tr.bring_forward(900.0) != null
	if p == &"GND":                                                          # somebody with a clearance is ready a little earlier
		for a in life.sim.aircraft:
			var st: Variant = life.sim.state_of(a)
			if a.phase == P.PARKED and not a.is_arrival and a.controller == &"GND" and a.has_clearance and a.request == &"" and st != null and maxf(st.ready_t, a.sched_time) - life.sim.time > 15.0 and maxf(st.ready_t, a.sched_time) - life.sim.time < 420.0: a.sched_time = life.sim.time + 3.0; st.ready_t = life.sim.time + 3.0; return true
		return not life.mine(&"DEL") and tr.bring_forward(600.0) != null
	return false

## Ops looks at the runway that is used less. The card or the airfield desk asks whether they may enter.
func _team(p: StringName) -> bool:
	var s := life.field(); if p != &"TWR" or s == null or not life.sim.closed_runways.is_empty() or life.sim.rwy_config.arr.is_empty() or life.sim.rwy_config.dep.is_empty() or not s.f.jobs.is_empty(): return false
	var pair: String = AirportField.SIDE[life.sim.rwy_config.arr[0]]; if s.next_landing(pair)[0] < 60.0: pair = AirportField.SIDE[life.sim.rwy_config.dep[0]]
	return s.f.order_job("inspect", pair).ok

func report() -> Dictionary: return {"decisions": done.size(), "director": moves.duplicate()}
