class_name BossDirector
extends RefCounted
## Chooses what goes wrong, and when. It never makes things up: weather, time of day, load and worn machines decide what is likely.
## It comes in waves: a build-up, a peak of four to six minutes, then a minute or so to breathe. Large ones come on top, by their own clock.

var b: BossBrain
var phase := "build"                     ## build | peak | breather
var left := 170.0
var waves := 0
var log: Array = []                      ## [{t, phase}]
var made := 0
var _next := 25.0
var _large := 0.0
var _recent := {}                        ## kind -> time
var _story := 0.0                        ## s until the next serious emergency
const STORY_MIN := {"easy": [48.0, 75.0], "normal": [34.0, 62.0], "hard": [17.0, 34.0]}

func _init(brain: BossBrain) -> void: b = brain; _large = b.rng_next.randf_range(20.0, 40.0) * 60.0; _story = b.rng_next.randf_range(9.0, 30.0) * 60.0; log.append({"t": 0.0, "phase": phase})

func tick(dt: float) -> void:
	if b.lesson.calm(): return
	left -= dt; _next -= dt; _large -= dt; _story -= dt
	if _story <= 0.0: _story_comes()
	if left <= 0.0: _turn()
	if _next <= 0.0 and phase != "breather":
		var n: int = b.incidents.for_boss().size()
		if n >= b.lv.many + 3.0: _next = 20.0                    # enough for anybody: first the ones that are open
		else:
			_next = (b.lv.build if phase == "build" else b.lv.peak) * b.rng_next.randf_range(0.55, 1.45) * (1.0 + maxf(0.0, n - b.lv.many) * 0.18) * lerpf(1.35, 0.8, b.upkeep.mean_risk())
			var k := choose(); if k != "" and not b.incidents.start(k, {}, [], _why(k), {}, true).is_empty(): made += 1; _recent[k] = b.time
	if _large <= 0.0:
		_large = 45.0; if b.incidents.list.any(func(i): return i.large) and not (b.level == "hard" and b.rng_next.randf() < 0.3): return
		var l := b.mixed(BossKinds.LARGE, b.rng_next); l.sort_custom(func(x, y): return _recent.get(x, -9e9) < _recent.get(y, -9e9))
		for k in l: if b.incidents.can(k) and b.time - _recent.get(k, -9e9) > 2400.0 and b.rng_next.randf() < BossKinds.K[k].w * Firm.seldom(k): if not b.incidents.start(k).is_empty(): _recent[k] = b.time; _large = b.rng_next.randf_range(b.lv.large[0], b.lv.large[1]) * 95.0; return
## About one an hour. Which one: what weather, hour and machines ask for, and never the one of last time
func _story_comes() -> void:
	_story = 40.0; if b.incidents.list.any(func(i): return i.large) and not (b.level == "hard" and b.rng_next.randf() < 0.25): return
	var pool := {}; var sum := 0.0
	for k: String in BossKinds.STORY:
		var d: Dictionary = BossKinds.K[k]; if b.time - float(_recent.get(k, -9e9)) < 9000.0 or not b.incidents.can(k): continue
		var v: float = d.w * cause(d.get("when", "")) * Firm.seldom(k); if k == "intruder" and (Sim.hour < 6.0 or Sim.hour > 19.0): v *= 1.8
		pool[k] = v; sum += v
	var r := b.rng_next.randf() * sum
	for k: String in pool: r -= pool[k]; if r <= 0.0: if not b.incidents.start(k).is_empty(): went(k); return
## One has begun, by itself or because of something else
func went(k: String) -> void: _recent[k] = b.time; var m: Array = STORY_MIN.get(b.level, STORY_MIN.normal); _story = b.rng_next.randf_range(m[0], m[1]) * 60.0
## Something has come in the place of the next problem (a no that has a price, a spare that fails too): nothing ever comes on top
func took() -> void: _next = maxf(_next, 0.0) + (b.lv.build if phase == "build" else b.lv.peak)
func _turn() -> void:
	phase = {"build": "peak", "peak": "breather", "breather": "build"}[phase]; if phase == "breather" and b.level != "easy" and b.rng_next.randf() < 0.3: phase = "build"      # one cannot count on a pause
	waves += int(phase == "peak")
	left = {"build": b.rng_next.randf_range(100.0, 280.0), "peak": b.rng_next.randf_range(150.0, 440.0), "breather": b.rng_next.randf_range(40.0, 130.0)}[phase]; log.append({"t": b.time, "phase": phase})
	if phase == "breather": _next = 0.0
	elif phase == "build": _next = b.rng_next.randf_range(5.0, 40.0)

func choose() -> String:
	var pool := {}; var sum := 0.0
	for k in BossKinds.K:
		var d: Dictionary = BossKinds.K[k]; if d.w <= 0.0 or k in BossKinds.LARGE or k in BossKinds.STORY or d.get("join", 0) > stage() or not b.reports(d.team, d.sys): continue
		var v: float = d.w * cause(d.get("when", "")) * Firm.seldom(k) * lerpf(0.6, 2.2, b.upkeep.risk(d.sys)) * (0.05 if b.time - _recent.get(k, -9e9) < 1500.0 else 1.0)
		if b.incidents.list.any(func(i): return i.get("_sys", i.system) == d.sys and d.sys != ""): v *= 0.15
		if v <= 0.0 or not b.incidents.can(k): continue
		pool[k] = v; sum += v
	var r := b.rng_next.randf() * sum
	for k in pool: r -= pool[k]; if r <= 0.0: return k
	return ""
func stage() -> int: return 2 if b.time > 720.0 else (1 if b.time > 360.0 else 0)
## How much the world of this minute asks for it. 0 = it cannot be
func cause(when: String) -> float:
	var x := b.w.wx(); var h: float = Sim.hour; var wet := x.precip_rate > 0.02 and x.precip == "rain"
	match when:
		"wet": return 1.0 if wet else (0.35 if b.w.bld != null and b.w.bld.wet > 0.3 else 0.0)
		"rain": return 0.6 + 2.0 * x.precip_rate if wet else 0.0
		"frost": return 1.0 if x.temp_c < 2.5 else 0.0
		"thunder": return 1.0 if x.thunder else 0.0
		"day": return 1.0 if h > 5.0 and h < 21.0 else 0.0
		"dusk": return 1.0 if h < 8.0 or h > 17.0 else 0.1
		"fog": return 1.0 if x.vis_sm < 3.0 else (0.25 if x.temp_c - x.dew_c < 2.0 else 0.0)
		"storm": return 0.45 + 1.6 * smoothstep(12.0, 30.0, x.gust_kt) + (1.0 if x.thunder else 0.0) + (0.5 if x.cover > 0.7 else 0.0)
		"mains": return 1.0 + 3.0 * smoothstep(20.0, 40.0, x.gust_kt) + (1.5 if x.thunder else 0.0)
	return 1.0
func _why(k: String) -> String:
	var d: Dictionary = BossKinds.K[k]; var x := b.w.wx(); if b.upkeep.risk(d.sys) > 0.5 and not b.upkeep.note_of(d.sys).is_empty(): return b.upkeep.note_of(d.sys)
	if d.get("when", "") == "mains" and x.gust_kt > 25.0: return "Wind in the overhead lines"
	return ""

## Things that have become true in the world and that nobody has named yet
func watch() -> void:
	var s := b.incidents
	if not s.running("wind_turned") and b.runways.tail(b.w.landing()) > 7.0 and not b.runways.turning and b.time > 120.0: s.start("wind_turned")
	for d in ["DEL", "GND", "TWR", "APP"]:
		if b.staff.load_of(d) > 0.93 and not s.running("desk_full") and b.time - _recent.get("desk_full", -9e9) > 900.0: _recent.desk_full = b.time; s.start("desk_full", {"desk": d})
		var who: String = b.staff.seat[d]; if b.staff.p.has(who) and b.staff.p[who].tired > 88.0 and not s.running("desk_ill") and b.time - _recent.get("desk_ill", -9e9) > 900.0: _recent.desk_ill = b.time; s.start("desk_ill", {"desk": d}, [], "Too long without a break")
	if b.w.f != null and not s.running("frost"): for q in AirportField.PAIRS: if b.w.f.worst(q) <= 1 and b.w.wx().temp_c < 3.0 and b.time - _recent.get("frost", -9e9) > 900.0: _recent.frost = b.time; s.start("frost", {"pair": q}); break
	if b.w.held >= 5 and not s.running("holding") and b.time - _recent.get("holding", -9e9) > 900.0: _recent.holding = b.time; s.start("holding", {}, s.list.filter(func(i): return i._fx.any(func(v): return v.begins_with("rate")) or i.stage >= 1 and i._k.has("fx")).slice(0, 1).map(func(i): return i.id))
