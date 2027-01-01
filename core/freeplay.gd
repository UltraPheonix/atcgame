class_name FreePlay
extends Node
## The endless airport: one clock that never stops, a file that remembers, and a way home. Lives at Game.free. Works only while cfg.endless is set.
##   open(setup)            "Open the tower": a new airport. setup: {day, hour, weather, traffic, staffing, events, day_speed, flow, cold_start}
##   resume() -> ""         "Continue": the saved airport, or a sentence why it cannot be opened
##   saved() -> {}          what the first page shows: {day, hour, words, title}
##   save_now()             date, time, weather, machines, field, people, statistics. On leaving and on quitting, and by itself every 5 real minutes (save_behind: then the file is written in a thread)
##   come_back(hour)        go home and return at that clock hour: weather, machines, wear, repairs and people have moved on
##   reopen()               after an accident: the airport opens again later the same day, with its consequences
##   set_day_speed(1|4|8)   how fast the clock of the world runs. Aircraft always move in real time
##   figures()              statistics by hour and by day
##
## What the other parts have to offer (all optional, asked with has_method):
##   Sim.date, Sim.day_speed, Sim.clock_at(t)                 the clock (sim/sim.gd); cfg.date and cfg.day_speed set it
##   Sim.weather.save() -> Dictionary                         comes back as cfg.weather_state: weather.setup() goes on from there up to cfg.date and cfg.hour
##   life/days.gd LIST                                        the kinds of day. One of them is the cause of a clock day: today = {id, name, brief, plan, from, to, mult}. Signal
##                                                            day_began(today) when it starts; cause_passed() and cause_length() take the place of a shift's time and length
##   Building, AirportField, TowerWorks, MachinePart: save() and load(Dictionary)

const PATH := "user://airport.json"
const VERSION := 1
const EVERY := 300.0                     ## real seconds between two saves
const SPEEDS := {1: "Real time", 4: "A day in 6 hours", 8: "A day in 3 hours"}
const KEEP_HOURS := 72
const KEEP_DAYS := 60
const CALM := {"landed": 0, "departed": 0, "points": 0, "losses": 0, "go_arounds": 0, "incursions": 0, "unanswered": 0, "goals": 0, "goals_of": 0, "worked": 0.0}

signal moved_on(news)                    ## the player is back: [sentences] what happened meanwhile
signal going_home                        ## somebody reaches for the coat: ui/main_menu.gd opens the page
signal day_began(today)                  ## the cause of this clock day starts to matter (life/)
signal saved_now(text)                   ## "" or why it did not work

var crew := Crew.new()
var setup := {}                          ## what was chosen on the free play page
var hours: Array = []                    ## the last clock hours: {day, h, landed, departed, points, losses, go_arounds, wait, ...}
var days: Array = []                     ## the last clock days, the same sums
var tally := {}                          ## this clock day so far
var totals := {}                         ## since the airport was opened: the sums, and days, visits, accidents
var today := {}                          ## the cause of this clock day (life/): {id, name, brief, plan, from, to, mult}
var incident := {}                       ## the last accident: {day, hour, pair, open_day, open_hour, runway_until, slow_until (abs hours), who}
var news: Array = []                     ## what the player was told on coming back
var on_break := {}                       ## {desks: [positions], phase "rest"|"back"}
var path := PATH                         ## tests write somewhere else
var file := ""                           ## "" = path, or the other file this airport lives in: boss mode has its own (boss/boss_mode.gd)
var boss := {}                           ## the evening of the boss as it was left (boss/memory.gd), until his desk has read it
var came := 0.0                          ## abs hour at which this visit began
var save_ms := 0.0                       ## ms the last save held up the picture
var _behind := false                     ## a save is being written in a thread, and nobody has said yet how it went

var _day := 0
var _planned := -1                       ## the calendar day whose cause has been chosen
var _hour := -1
var _last_h := 0.0
var _mark := {}
var _real := 0.0
var _t_trim := 0.0
var _asked := {}
var _mail := 0
var _mends: Array = []                   ## [{at, kind, id}]: technicians on their way
var _lines: Array = []                   ## [{t, who, text}] waiting to be said
var _voice: AudioStreamPlayer
var _pitch := 1.0
var _key := ""
var _opening := false
var _was := {}                           ## the cause of the day as it was saved
var _began := false                      ## day_began was sent
var _rest := 0                           ## s on a seat of the break room
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	name = "FreePlay"; process_mode = Node.PROCESS_MODE_ALWAYS
	_voice = AudioStreamPlayer.new(); add_child(_voice)
	Bus.shift_ended.connect(_on_ended); Bus.crash.connect(_on_crash); Bus.emergency_started.connect(func(ac, _k): _call_back(ac)); Bus.aircraft_added.connect(_on_added)
	Bus.shift_started.connect(func(c): if not DayCurve.on(c): crew.joined = {}; on_break = {})

func active() -> bool: return DayCurve.on(Sim.cfg) and Game.state != Game.State.MENU
static func abs_hour(day: int, h: float) -> float: return day * 24.0 + h
func now() -> float: return abs_hour(day(), Sim.hour)
func day() -> int:
	var d: Variant = Sim.get("date")
	return Almanac.day_number(int(d.year), int(d.month), int(d.day)) if d is Dictionary and d.has("year") else _day
static func date_of(n: int) -> Dictionary: return Almanac.date(n)

# ================================================================== opening, continuing
func open(s: Dictionary) -> void:
	file = str(s.get("file", "")); setup = _sane_setup(s); hours.clear(); days.clear(); tally = CALM.duplicate(); totals = CALM.merged({"days": 0, "visits": 0, "accidents": 0, "since": setup.day}, true); incident = {}; news = []; today = {}; _was = {}; boss = {}
	crew = Crew.new(); _mail = 0
	_start({"day": setup.day, "hour": setup.hour}, {"cold_start": setup.cold_start, "weather": setup.weather, "flow": setup.flow})

static func _sane_setup(s: Dictionary) -> Dictionary:
	var o: Dictionary = Keep.fit({"day": Almanac.FIRST_DAY, "hour": 8.0, "weather": "fair", "traffic": 0.45, "events": true, "day_speed": 4.0, "flow": "WEST", "cold_start": false, "seed": 0, "boss": "", "boss_first": false}, s)
	o.day = clampi(o.day, 3650, 60000); o.hour = clampf(o.hour, 0.0, 23.99); o.traffic = clampf(o.traffic, 0.05, 1.0); o.day_speed = 1.0 if o.day_speed < 2.5 else (4.0 if o.day_speed < 6.0 else 8.0)
	if not WeatherState.PRESETS.has(o.weather): o.weather = "fair"
	if not o.flow in ["WEST", "EAST"]: o.flow = "WEST"
	var st := {}; var had: Dictionary = s.staffing if s.get("staffing") is Dictionary else {}
	for p in Airport.POSITIONS: st[p] = "PLAYER" if o.boss == "" and str(had.get(p, had.get(String(p), ""))) == "PLAYER" else "AI"      # the boss has no desk of his own
	o.staffing = st; return o

## Starts the shift the game knows, on the endless clock.
func _start(at: Dictionary, more := {}) -> void:
	_day = int(at.day); _hour = -1; _last_h = float(at.hour); _mark = {}; _real = 0.0; _asked.clear(); _lines.clear(); on_break = {}; _t_trim = 0.0; came = abs_hour(_day, _last_h)
	_rng.seed = hash("free %d %d" % [_day, int(_last_h * 60.0)]); totals.visits = int(totals.get("visits", 0)) + 1
	crew.desks = Crew.on_duty(_day, _last_h, crew.away); crew.shift = Crew.shift_at(_last_h); crew.joined = {}
	var c := setup.duplicate(true); c.erase("day"); c.merge({"endless": true, "minutes": 0.0, "dynamic_weather": true, "living": true, "title": "Free play", "hour": _last_h, "date": date_of(_day), "seed": randi() % 1000000 + 1}, true); c.merge(more, true)
	c.erase("boss"); c.erase("boss_first"); c.merge(boss_config(), true)
	_opening = true; Game.start_shift(c); _opening = false; _mark = _counters(); _open_hour = {}; _mends.clear()
	crew.joined = crew.wanted(_last_h); if not crew.joined.is_empty(): Bus.desks_joined.emit(crew.joined)
	_new_day()

## What the shift has to know when somebody sits at the desk of the boss
func boss_config() -> Dictionary: return {} if setup.get("boss", "") == "" else {"boss": true, "boss_level": setup.boss, "boss_first": setup.boss_first, "boss_save": false, "events": false, "title": "Boss mode" if setup.boss != "company" else "The big airport"}

func saved(at := "") -> Dictionary:
	var r := Keep.read(at if at != "" else path); if not r.ok: return {"damaged": true} if r.text != "" else {}
	var h: Dictionary = r.head
	if int(Keep.fit(0, h.get("version", 0))) > VERSION: return {}
	return Keep.fit({"day": Almanac.FIRST_DAY, "hour": 8.0, "words": "", "closed": false, "desks": []}, h)

func resume(from := "") -> String:
	var r := Keep.read(from if from != "" else path)
	if not r.ok: return r.text if r.text != "" else "There is no saved airport."
	if int(Keep.fit(0, r.head.get("version", 0))) > VERSION: return "This airport was saved by a newer version of the game."
	var s: Dictionary = r.state; file = from; _take(s)
	if not incident.is_empty() and incident.get("shut", false): reopen(s)
	else:
		_start({"day": clampi(int(Keep.fit(Almanac.FIRST_DAY, s.get("day"))), 3650, 60000), "hour": clampf(Keep.fit(8.0, s.get("hour")), 0.0, 23.99)}, _weather_of(s).merged({"cold_start": Keep.fit(false, s.get("cold"))}))
		_machines(s); BossMemory.after_machines(); _mend_later(); if s.get("score") is Dictionary and Sim.scoring is ScoreKeeper: Sim.scoring.load(s.score)
		came = clampf(Keep.fit(came, s.get("came")), came - 240.0, came); totals.visits -= 1; _mark = _counters(); _open_hour = Keep.fit({}, s.get("open_hour")); _runways_of(s)
		if str(s.get("atis", "")) in AtisBuilder.LETTERS.split(""): Sim.publish_atis(s.atis)
	_lights_of(s)
	if r.text != "": Bus.toast.emit(r.text, "warn")
	return ""

## He has chosen on the page where he works this time: those desks are his, the colleagues take the rest
func work_at(desks: Array) -> void:
	for p in Airport.POSITIONS: Game.set_staffing(p, "PLAYER" if desks.has(p) else "AI")
	if not desks.has(Game.active_position): Game.set_active_position(desks[0])

func _take(s: Dictionary) -> void:
	setup = _sane_setup(s.setup if s.get("setup") is Dictionary else {})
	hours = _sums(s.get("hours"), KEEP_HOURS); days = _sums(s.get("days"), KEEP_DAYS); tally = Keep.fit(CALM, s.get("tally")); totals = Keep.fit(CALM.merged({"days": 0, "visits": 0, "accidents": 0, "since": Almanac.FIRST_DAY}), s.get("totals"))
	incident = Keep.fit({}, s.get("incident", {})); if not incident.is_empty(): incident = Keep.fit({"day": 0, "hour": 0.0, "pair": "", "at": 0.0, "runway_until": 0.0, "slow_until": 0.0, "shut": false, "text": ""}, incident)
	crew = Crew.new(); crew.load(s.crew if s.get("crew") is Dictionary else {}); news = []; today = {}; _was = s.today if s.get("today") is Dictionary else {}; boss = s.boss if s.get("boss") is Dictionary and setup.boss != "" else {}

static func _sums(v: Variant, most: int) -> Array:
	if not v is Array: return []
	return v.filter(func(x): return x is Dictionary).map(func(x): return Keep.fit(CALM.merged({"day": 0, "h": 0, "wait": 0.0}), x)).slice(-most)

## The weather goes on where it was. Without a plan of its own the present numbers are taken over.
func _weather_of(s: Dictionary) -> Dictionary:
	var o := {"flow": s.get("flow") if s.get("flow") in ["WEST", "EAST"] else "WEST"}; var w: Dictionary = s.wx if s.get("wx") is Dictionary else {}
	o.weather = w.preset if WeatherState.PRESETS.has(w.get("preset")) else "fair"
	for k in ["wind_dir", "wind_kt", "gust_kt", "vis_sm", "ceiling_ft"]: if w.get(k) is float and is_finite(w[k]): o[k] = w[k]
	if s.get("weather") is Dictionary and not s.weather.is_empty(): o.weather_state = s.weather
	return o

# ================================================================== saving
func collect() -> Dictionary:
	_count(); var wx := Keep.of(Sim.wx); var sys := _systems()
	var s := {"setup": setup.merged({"staffing": _desks()}, true), "rwy": Sim.rwy_config, "open_hour": _open_hour, "day": day(), "hour": Sim.hour, "came": came, "flow": Sim.rwy_config.flow, "wx": wx, "hours": hours, "days": days, "tally": tally, "totals": totals, "incident": incident, "crew": crew.save(), "cold": Startup.it != null and Startup.it.quiet(), "machines": {}}
	s.today = today; s.atis = str(Sim.atis.get("letter", "A")); s.lights = Game.lighting.duplicate(true); s.lights.erase("power")
	if Sim.weather != null and Sim.weather.has_method("save"): s.weather = Sim.weather.save()
	if Sim.scoring is ScoreKeeper: s.score = Sim.scoring.save()
	if BossMode.brain != null: s.boss = BossMemory.of(BossMode.brain)
	elif not boss.is_empty(): s.boss = boss
	if Game.building != null: s.machines.building = Game.building.save()
	if Game.field != null: s.machines.field = Game.field.save()
	if sys != null and sys.works != null: s.machines.works = sys.works.save()
	return s.duplicate(true)

## Who works where when the tower opens again: what the player has now. A desk he only left for a break is his, one that a colleague lent him for the night is not.
func _desks() -> Dictionary:
	var d := {}
	for p in Airport.POSITIONS: d[p] = "PLAYER" if setup.get("boss", "") == "" and _asked.get(p, "") != "yes" and (Game.is_player(p) or on_break.get("desks", []).has(p)) else "AI"
	return d

## The runways his Tower had chosen. The direction itself comes with the weather.
func _runways_of(s: Dictionary) -> void:
	var r: Variant = s.get("rwy"); if not Game.is_player(&"TWR") or not r is Dictionary or r.get("flow") != Sim.rwy_config.flow: return
	for k in ["arr", "dep"]: if not r.get(k) is Array or r[k].is_empty() or not r[k].all(func(x): return AirportField.SIDE.has(x)): return
	if r.arr != Sim.rwy_config.arr or r.dep != Sim.rwy_config.dep: Sim.set_runway_config(r.duplicate(true)); Sim.publish_atis()

## The lights of the airfield as he had set them.
func _lights_of(s: Dictionary) -> void:
	if not s.get("lights") is Dictionary: return
	Game.reset_lighting(); var l: Dictionary = Keep.fit(Game.lighting, s.lights); Keep.only(l, Game.lighting.keys()); for k in ["rwy", "als", "papi"]: Keep.only(l[k], Airport.PAIRS.keys())
	Game.lighting = l; Bus.lighting_changed.emit(l)

static func _systems() -> TowerSystems:
	return Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null

func _head(s: Dictionary) -> Dictionary: return {"game": "halden-airport", "version": VERSION, "day": s.day, "hour": s.hour, "words": weather_words(), "desks": Airport.POSITIONS.filter(func(p: StringName) -> bool: return s.setup.staffing.get(p, "AI") == "PLAYER").map(func(p: StringName) -> String: return String(p)), "closed": not incident.is_empty() and incident.get("shut", false), "saved": Time.get_datetime_string_from_system(), "open": s.get("boss", {}).get("open", []).size()}

func save_now() -> String:
	if not active() or _opening: return ""
	var t := Time.get_ticks_usec(); var s := collect(); var text := Keep.write(file if file != "" else path, _head(s), s); save_ms = (Time.get_ticks_usec() - t) / 1000.0; _real = 0.0; _behind = false
	return _saved(text)
func _saved(text: String) -> String:
	if text != "": Bus.toast.emit(text, "warn")
	saved_now.emit(text); return text
## The save nobody has asked for: only what has to be known is collected in this picture (the copy belongs to nobody else), the file is written and read again in a thread. Whoever wants a saved game meanwhile waits for it in Keep
func save_behind() -> void:
	if not active() or _opening: return
	var t := Time.get_ticks_usec(); var s := collect(); Keep.write_behind(file if file != "" else path, _head(s), s); save_ms = (Time.get_ticks_usec() - t) / 1000.0; _real = 0.0; _behind = true
func _exit_tree() -> void: Keep.settle()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED: if is_inside_tree() and Game.free == self: save_now()

func _machines(s: Dictionary) -> void:
	var m: Dictionary = s.machines if s.get("machines") is Dictionary else {}; var sys := _systems()
	var dark := Startup.it != null and Startup.it.quiet()                       # a tower that was never started is started from the beginning
	if setup.boss != "" and not dark: BossMemory.before_machines(m)
	if Game.building != null and m.get("building") is Dictionary and not dark: Game.building.load(m.building)
	if not dark and sys != null and sys.works != null and m.get("works") is Dictionary: sys.works.load(m.works)
	if Game.field != null and m.get("field") is Dictionary: Game.field.load(m.field)
	# the spill for which the fuel was stopped is gone, unless the boss still has it on his list
	if Game.field != null and (BossMode.brain == null or not BossMode.brain.incidents.list.any(func(i): return i._used.has("switch:fuel_stop"))): Game.field.fuel_stop = false

## What was broken when the airport was closed has no trouble behind it any more that would end it (systems/effects/trouble.gd starts new ones): the technicians come one after the other.
func _mend_later() -> void:
	var at := Sim.time + _rng.randf_range(150.0, 260.0); var b := Game.building; var sys := _systems()
	if Startup.it != null and Startup.it.quiet() or setup.boss != "": return      # with a boss they come when he sends them
	if b != null:
		for o in b.outages: _mends.append({"at": at, "kind": "mains", "id": o}); at += 45.0
		for id in b.faults: _mends.append({"at": at, "kind": "tower", "id": id}); at += _rng.randf_range(90.0, 200.0)
	if sys != null and sys.works != null:
		for l in sys.works.status(): if l.state in ["warn", "fault"] and l.get("part", "") != "house" and not _mends.any(func(m): return m.id == l.part): _mends.append({"at": at, "kind": "works", "id": l.part, "name": l.name}); at += _rng.randf_range(90.0, 200.0)
	if Game.field != null: for id in Game.field.faults: _mends.append({"at": Sim.time + _rng.randf_range(60.0, 240.0), "kind": "field", "id": id})

func _mend() -> void:
	for m in _mends.duplicate():
		if Sim.time < m.at: continue
		_mends.erase(m); var sys := _systems()
		match m.kind:
			"mains": Game.building.restore_mains(m.id)
			"tower": if Game.building.faults.has(m.id): Game.building.fix_part(m.id); if Building.SERVERS.has(m.id): Bus.toast.emit("The technician has repaired %s." % Building.SERVERS[m.id][0], "good")
			"works": if sys != null and sys.works != null: sys.works.parts[m.id].well(); Bus.toast.emit("The technician has finished: %s." % String(m.name).to_lower(), "good")
			"field": if Game.field.faults.has(m.id) and not Game.field.faults[m.id].fixing: Game.field.order_job("repair", "", m.id)

static func weather_words(w: WeatherState = null) -> String:
	if w == null: w = Sim.wx
	if w.thunder: return "thunderstorm"
	if w.precip == "snow": return "light snow" if w.precip_rate < 0.35 else "snow"
	if w.precip == "rain": return "light rain" if w.precip_rate < 0.35 else "rain"
	if w.vis_sm < 0.7: return "fog"
	if w.vis_sm < 3.0: return "mist"
	return "clear sky" if w.cover < 0.2 else "fair weather" if w.cover < 0.55 else "cloudy" if w.cover < 0.85 else "low cloud" if w.ceiling_ft < 2500.0 else "overcast"
static func when_words(day_: int, h: float) -> String: return "%s, %s" % [Almanac.date_words(day_), UiKit.clock(h)]

# ================================================================== the clock of the world
func _process(delta: float) -> void:
	if _key != "": _speak_when_ready()
	if _behind and not Keep.behind(): _behind = false; _saved(Keep.settle())
	if Game.state != Game.State.SHIFT or not active(): return
	_real += delta
	if _real >= EVERY and not Sim.crashed: save_behind()

## Once every simulated second, from sim/score.gd: works in fast forward without a screen too.
func second() -> void:
	if not active() or _opening: return
	var h: float = Sim.hour
	if h < _last_h - 12.0 and not (Sim.get("date") is Dictionary and Sim.date.has("year")): _day += 1
	_last_h = h
	if int(h) != _hour:
		if _hour >= 0: _hour_over()
		_hour = int(h)
	if not _mends.is_empty(): _mend()
	if not _began and cause_passed() >= 0.0: _began = true; day_began.emit(today)
	_watch_crew(h); _watch_runway(); _watch_break(); _talk()
	if Sim.time - _t_trim >= 60.0: _t_trim = Sim.time; trim()

# ------------------------------------------------------------------ statistics
func _counters() -> Dictionary:
	var sc: Variant = Sim.scoring; var n: Dictionary = sc.n if sc is ScoreKeeper else {}; var w := 0.0
	if sc is ScoreKeeper: for p in sc._staffed: w = maxf(w, sc._staffed[p])
	return {"landed": Sim.landed, "departed": Sim.departed, "points": int(Sim.score.get("points", 0)), "losses": int(n.get("losses", 0)), "go_arounds": Sim.go_arounds, "incursions": int(n.get("incursions", 0)), "unanswered": int(n.get("unanswered", 0)), "worked": w}

## Books what happened since the last look into the open hour of the tally.
func _count() -> void:
	var c := _counters()
	if _mark.is_empty(): _mark = c.duplicate(); return
	for k in c:
		var d: Variant = c[k] - _mark.get(k, c[k])
		if d != 0: for t in [tally, totals, _open_hour]: t[k] = t.get(k, 0) + d
	_mark = c
var _open_hour := {}

func _hour_over() -> void:
	_count(); var d := day(); if _hour == 23: d -= 1
	var e := CALM.merged({"day": d, "h": _hour, "wait": Sim.scoring.longest_wait(Sim.time - 3600.0 / DayCurve.speed(Sim)) if Sim.scoring is ScoreKeeper else 0.0}); e.merge(_open_hour, true); _open_hour = {}
	hours.append(e); if hours.size() > KEEP_HOURS: hours = hours.slice(-KEEP_HOURS)
	if _hour == 23: _day_over(d)
	Bus.clock_hour_passed.emit(e)
	if int(Sim.hour) >= 4 and _planned != day() and (today.is_empty() or now() >= float(today.to)): _new_day()      # what began in the night ends first

func _day_over(d: int) -> void:
	tally.merge({"day": d, "cause": today.get("id", "")}, true); days.append(tally); if days.size() > KEEP_DAYS: days = days.slice(-KEEP_DAYS)
	totals.days = int(totals.get("days", 0)) + 1; tally = CALM.duplicate()

## inquiry/goals.gd: the goals of an hour are over.
func goals_over(done: int, of: int) -> void:
	for t in [tally, totals, _open_hour]: t.goals = t.get("goals", 0) + done; t.goals_of = t.get("goals_of", 0) + of

func figures() -> Dictionary:
	_count(); return {"day": day(), "hours": hours.duplicate(true), "days": days.duplicate(true), "today": tally.duplicate(), "totals": totals.duplicate(), "now": _open_hour.duplicate(), "came": came}

# ------------------------------------------------------------------ what shapes the traffic (sim/day_curve.gd asks)
func traffic_factor(t: float) -> float:
	var at := now() + (t - Sim.time) * DayCurve.speed(Sim) / 3600.0; var k := float(today.get("mult", 1.0)) if at >= float(today.get("from", INF)) and at < float(today.get("to", -INF)) else 1.0
	if not incident.is_empty() and at < float(incident.get("slow_until", 0.0)): k *= 0.55              # airlines have sent their flights elsewhere
	return k

## One mail plane a night, between four and half past five.
func mail_due(t: float) -> bool:
	var d := floori((now() + (t - Sim.time) * DayCurve.speed(Sim) / 3600.0) / 24.0)
	if _mail >= d: return false
	_mail = d; return true

func _on_added(ac: Aircraft) -> void:
	if ac.airline == "NVC" and ac.type == "AT76": ac.pax = 0; ac.tags.mail = true

## Every morning at four a new cause, from the kinds of day in life/days.gd. Weather is not among them, it has its own plan (sim/climate.gd); and some days are just days.
const NOT_CAUSES := ["fog", "front", "snow", "storms"]
const ONLY_ON := {"school": [0], "match": [0, 6]}       ## weekdays, 0 = Sunday
const CAUSE_MIN := 75.0                                 ## real minutes that such a thing lasts, however fast the day passes
var causes := "res://life/days.gd"

func _new_day() -> void:
	var d := day() if Sim.hour >= 4.0 else day() - 1; _planned = d; today = {}; _began = false; if not ResourceLoader.exists(causes): return
	var rng := RandomNumberGenerator.new(); rng.seed = hash("cause %d %d" % [d, int(totals.get("since", 0))]); var last := days.filter(func(x): return int(x.day) < d).slice(-3).map(func(x): return x.get("cause", "")); var wd := DayCurve.weekday_of(date_of(d))
	var l: Array = load(causes).get_script_constant_map().get("LIST", []).filter(func(x): return not x.id in NOT_CAUSES and not x.id in last and wd in ONLY_ON.get(x.id, [wd])); if l.is_empty() or rng.randf() < 0.3: return
	var x: Dictionary = l[rng.randi() % l.size()]; var h: float = rng.randf_range(x.hours[0], x.hours[1]); var from := abs_hour(d + int(h < 4.0), h); var to := from + clampf(CAUSE_MIN * DayCurve.speed(Sim) / 60.0, 1.25, 8.0)
	if now() >= to or now() > lerpf(from, to, 0.5) and str(_was.get("id", "")) != str(x.id): return      # too late to begin, unless he was in the middle of it when he went
	today = {"id": x.id, "name": x.name, "from": from, "to": to, "mult": float(x.get("mult", 1.0))}
	for k in ["brief", "plan"]:
		var t: String = x.get(k, ""); for m in RegEx.create_from_string("\\{([0-9.]+)\\}").search_all(t): t = t.replace(m.get_string(), UiKit.clock(roundf(fposmod(lerpf(from, to, float(m.get_string(1))), 24.0) * 12.0) / 12.0 + 0.001))
		today[k] = t
	tell(crew.who(&"TWR" if not Game.is_player(&"TWR") else &"GND"), "%s, from %s. %s" % [today.name, UiKit.clock(fposmod(from, 24.0)), today.brief], 40.0)

## Real seconds since the cause of the day began (negative before it), and how long it lasts: what a shift is to life/life.gd in ordinary play.
func cause_passed() -> float: return (now() - float(today.get("from", INF))) * 3600.0 / DayCurve.speed(Sim) if not today.is_empty() else -INF
func cause_length() -> float: return (today.to - today.from) * 3600.0 / DayCurve.speed(Sim) if not today.is_empty() else 0.0

# ================================================================== people
func _watch_crew(h: float) -> void:
	if setup.get("boss", "") != "": return                                    # his people have their own names and hours (boss/staff.gd)
	var s := Crew.shift_at(h)
	if s != crew.shift:
		var out_ := crew.desks.duplicate(); crew.shift = s; crew.desks = Crew.on_duty(day(), h, crew.away); _hand_over(out_)
	var want := crew.wanted(h)
	if want != crew.joined:
		var more := want.size() > crew.joined.size(); crew.joined = want; Bus.desks_joined.emit(want)
		if not more and want.is_empty(): tell(crew.who(&"DEL"), "Morning. I take Delivery back, every desk has its own person again.")
		elif more: tell(crew.who(&"TWR" if want.has(&"GND") else &"GND"), "It is quiet. I work %s from my desk until morning." % ("Ground and Delivery" if want.has(&"GND") else "Delivery"), 14.0)
	_ask_to_join(h)

func _hand_over(out_: Dictionary) -> void:
	var leaving := out_.values().filter(func(id): return not crew.desks.values().has(id)); var coming := crew.desks.values().filter(func(id): return not out_.values().has(id))
	Bus.crew_changed.emit({"shift": Crew.SHIFTS[crew.shift][0], "out": leaving, "in": coming, "desks": crew.desks.duplicate()})
	var pos: StringName = &"TWR"
	for p in [&"TWR", &"APP", &"GND", &"DEL"]: if not Game.is_player(p) and out_.has(p): pos = p; break
	var hello: String = Crew.SHIFTS[crew.shift][2]; var bye: String = {0: "Good night, that was us.", 1: "That was the early shift.", 2: "We go home now."}[crew.shift]
	tell(str(out_.get(pos, "")), "%s %s" % [bye, " ".join(PackedStringArray(Crew.facts(2)))])
	tell(str(crew.desks.get(pos, "")), "%s. Thank you, I have %s." % [hello, Crew.DESK[pos]], 8.0)

## The player's neighbour would like to go home for the night. It is a question, and no is a good answer.
func _ask_to_join(h: float) -> void:
	var s := AirportSystems.it
	for p in Crew.JOIN:
		var j: Array = Crew.JOIN[p]; var in_time: bool = h >= j[0] and h < fposmod(j[0] + 1.5, 24.0)
		if _asked.has(p) and Game.is_player(p) and not in_time and _asked[p] == "yes" and h >= j[1] and h < 12.0:
			_asked.erase(p); Game.set_staffing(p, "AI"); tell(crew.who(p), "Good morning. I take %s again, thank you." % Crew.DESK[p]); continue
		if h >= 12.0 and h < 20.0: if _asked.get(p, "") == "no": _asked.erase(p)
		if s == null or _asked.has(p) or not in_time or Game.is_player(p) or not Game.is_player(j[2]) or not on_break.is_empty(): continue
		_asked[p] = "no"; var who_ := crew.who(p)
		s.ask("%s: It is quiet tonight. Can you take %s too, until %s?" % [Crew.first(who_), Crew.DESK[p], UiKit.clock(j[1])], "You would work two frequencies", "Yes, go home", "Please stay", func(yes: bool):
			if yes: _asked[p] = "yes"; Game.set_staffing(p, "PLAYER"); tell(who_, "Thank you. Good night.")
			else: tell(who_, "All right, I stay."))

## Somebody in the room says something: a line on the screen, a voice, and a signal for the people you see.
func tell(who_: String, text: String, later := 0.0) -> void:
	if text == "": return
	if BossMode.brain != null: BossMode.brain.say(BossMode.brain.tower(), text); return
	var i := 0; while i < _lines.size() and _lines[i].t <= Sim.time + later: i += 1
	_lines.insert(i, {"t": Sim.time + later, "who": who_, "text": text})

func _talk() -> void:
	if _lines.is_empty() or _lines[0].t > Sim.time or Radio.busy(Game.active_position): return
	var l: Dictionary = _lines.pop_front(); if not _lines.is_empty(): _lines[0].t = maxf(_lines[0].t, Sim.time + 5.0)
	Bus.staff_said.emit(l.who, l.text); Bus.toast.emit(("%s: %s" % [Crew.first(l.who), l.text]) if Crew.STAFF.has(l.who) else l.text, "info")
	if DisplayServer.get_name() == "headless" or Radio.voices == null or Sim.time_scale > 1.5 or not Crew.STAFF.has(l.who): return
	var s := RadioSpoken.line(VoiceText.say(l.text), RadioTalker.manner(RadioCast.staff(l.who), &"room")); _pitch = s.who.pitch; _key = Radio.voices.prepare(s.text, Radio.voices.resolve(s.who), 1)

func _speak_when_ready() -> void:
	if Radio.voices == null or Radio.voices.has_failed(_key): _key = ""; return
	var c: Dictionary = Radio.voices.clip(_key); if c.is_empty() or c.get("stream") == null: return
	_key = ""; _voice.stream = c.stream; _voice.volume_db = RadioTalker.WAYS[&"room"][1] + float(c.get("gain_db", 0.0)); _voice.bus = &"Room" if AudioServer.get_bus_index(&"Room") >= 0 else &"Master"; _voice.pitch_scale = _pitch; _voice.play()

# ================================================================== a break
static func in_break_room() -> bool:
	var p: Variant = Game.player; if not is_instance_valid(p) or not "seated" in p or p.seated == null: return false
	var id := String(p.seated.pos_id); return ["SOFA8", "TUB8", "TABLE8", "WIN8", "READ8", "BAR8"].any(func(x): return id.begins_with(x))

func _watch_break() -> void:
	if on_break.is_empty() and setup.get("boss", "") != "": _rest = 0; return      # the boss may sit down, but his telephone does not ring four times as fast for it
	if on_break.is_empty():
		_rest = _rest + 1 if in_break_room() else 0
		if _rest >= 5 and Sim.alerts.is_empty() and (Startup.it == null or not Startup.it.quiet()): start_break()
		return
	if on_break.phase == "rest":
		if in_break_room(): return
		on_break.phase = "back"; Sim.time_scale = 1.0
	for p in on_break.desks.duplicate():
		if Game.is_player(p): on_break.desks.erase(p); continue
		if _at_desk(p): _take_desk(p)
	if on_break.desks.is_empty(): on_break = {}

func start_break() -> void:
	var mine := Airport.POSITIONS.filter(func(p): return Game.is_player(p))
	on_break = {"desks": mine, "phase": "rest"}
	for p in mine: Game.set_staffing(p, "AI")
	crew.joined = crew.wanted(Sim.hour); Sim.time_scale = 4.0
	if not mine.is_empty(): tell(crew.who(mine[0]), "I have %s. Rest as long as you like, I call you if I need you." % " and ".join(PackedStringArray(mine.map(func(p): return Crew.DESK[p]))))

## Something happened upstairs. Time runs normally again; whether you get up is your decision.
func _call_back(ac: Aircraft = null, text := "") -> void:
	if on_break.is_empty() or on_break.phase != "rest" or Sim.time_scale <= 1.0: return
	Sim.time_scale = 1.0; var p: StringName = on_break.desks[0] if not on_break.desks.is_empty() else &"TWR"
	tell(crew.who(p), text if text != "" else "Can you come up, please? %s has a problem." % (ac.callsign if ac != null else "Somebody"))

func _at_desk(pos: StringName) -> bool:
	var p: Variant = Game.player
	if not is_instance_valid(p) or Game.tower == null or not Game.tower.has_method("seat_transform"): return true
	return p.global_position.distance_to(Game.tower.seat_transform(pos).origin - Vector3(0, 1.6, 0)) < 1.9

func _take_desk(p: StringName) -> void:
	on_break.desks.erase(p); var id := crew.who(p); Game.set_staffing(p, "PLAYER"); Game.set_active_position(p); tell(id, "%s is yours again. %s" % [Crew.DESK[p], Crew.facts(1)[0]])

# ================================================================== going home
## When somebody could come back: [{text, note, hour, ahead}]. ahead = clock hours from now.
func returns() -> Array:
	var h: float = Sim.hour; var out := []
	for o in [["Come back %s morning", 6.5, "before the dawn wave"], ["Come back %s evening", 16.0, "for the evening wave"], ["Come back %s night", 22.0, "for a quiet night with cargo"]]:
		var a := fposmod(o[1] - h, 24.0); if a < 1.5: a += 24.0
		var d := day() + floori((h + a) / 24.0); var w := "this" if d == day() else ("tomorrow" if d == day() + 1 else "the next")
		out.append({"text": o[0] % (w if not (o[1] == 22.0 and d == day()) else "to") if not (o[1] == 22.0 and d == day()) else "Come back tonight", "note": "%s, %s" % [when_words(d, o[1]), o[2]], "hour": o[1], "ahead": a})
	out.sort_custom(func(x, y): return x.ahead < y.ahead); return out

## What the colleague who takes over says when you reach for your coat.
func farewell() -> String:
	var mine := Airport.POSITIONS.filter(func(p): return Game.is_player(p)); var p: StringName = Game.active_position if Game.is_player(Game.active_position) else (mine[0] if not mine.is_empty() else &"TWR")
	return "%s takes over %s. \"%s Go home, we have it.\"" % [Crew.name_of(crew.who(p)), Crew.DESK[p], Crew.facts(1)[0]]

func come_back(hour: float) -> void:
	var ahead := fposmod(hour - float(Sim.hour), 24.0); if ahead < 0.25: ahead += 24.0
	var s := collect(); _leave(s, ahead)

## The same airport, `ahead` clock hours later.
func _leave(s: Dictionary, ahead: float, more := {}) -> void:
	var from := abs_hour(int(s.day), float(s.hour)); var to := from + ahead; _take(s); if not boss.is_empty(): boss.away = ahead
	var moved := _without_you(from, to, Keep.fit({}, s.get("open_hour")))
	_start({"day": floori(to / 24.0), "hour": fposmod(to, 24.0)}, _weather_later(s, ahead).merged(more, true)); _machines(s); BossMemory.after_machines(ahead)
	news = moved + _wear(ahead); _mend_later(); news.append_array(_condition()); moved_on.emit(news); _greet(); save_now()

func _weather_later(s: Dictionary, ahead: float) -> Dictionary:
	var o := _weather_of(s)
	if not o.has("weather_state") and ahead > 2.0:                             # no plan to go on from: another weather, the wind blows on
		var n: String = ["fair", "fair", "clear", "overcast", "overcast", "rain"][_rng.randi() % 6]; o = {"weather": n, "flow": o.flow}
	return o

## The hours nobody played: movements as the curve would have had them, and the days they belong to. had = what the player did in the hour he left in.
func _without_you(from: float, to: float, had := {}) -> Array:
	var x := from; var rate := lerpf(12.0, 60.0, setup.traffic) / maxf(setup.day_speed, 1.0)* (Places.AWAY_PLANES if Firm.live() else 1.0); var sum := 0
	while x < to - 0.01:
		var n := minf(floorf(x) + 1.0, to); var d := floori(x / 24.0); var h := x - d * 24.0; var wd := DayCurve.weekday_of(date_of(d)); var part := n - x; var e := CALM.merged({"day": d, "h": int(h), "wait": 0.0, "away": true})
		e.landed = roundi(rate * 0.5 * part * DayCurve.share(h, wd, true) + _rng.randf_range(-0.4, 0.4)); e.departed = roundi(rate * 0.5 * part * DayCurve.share(h, wd, false) + _rng.randf_range(-0.4, 0.4)); e.landed = maxi(e.landed, 0); e.departed = maxi(e.departed, 0); sum += e.landed + e.departed
		hours.append(e)
		for t in [tally, totals]: t.landed = t.get("landed", 0) + e.landed; t.departed = t.get("departed", 0) + e.departed
		if x == from: for k in had: e[k] = e.get(k, 0) + had[k]      # the day and the total know these already
		x = n
		if absf(fposmod(x, 24.0)) < 0.001: _day_over(d)
	hours = hours.slice(-KEEP_HOURS); return ["%d planes landed and left while you were away." % sum] if sum > 0 else []

## Machines get older and people repair them. Sentences for the things worth knowing.
func _wear(h: float) -> Array:
	var out := []; var b := Game.building; var f := Game.field; var sys := _systems(); var mended := func(hrs: float) -> bool: return _rng.randf() < 1.0 - exp(-h / hrs)
	if b != null:
		for id in b.faults.keys(): if mended.call(3.0): b.fix_part(id); if Building.SERVERS.has(id): out.append("%s was repaired." % Building.SERVERS[id][0])
		for c in b.breakers: if b.breakers[c] == "tripped" and h > 1.0: b.set_breaker(c, true)
		if h > 1.0 and not b.mains: for o in b.outages.keys(): b.restore_mains(o)
		if h > 3.0 and (b.fuel < Building.TANK_L * 0.8 or b.fuel2 < Building.TANK2_L * 0.8): b.fuel = Building.TANK_L; b.fuel2 = Building.TANK2_L; out.append("The tanks of both generators are full again.")
		for id in b.info: b.info[id].up = float(b.info[id].up) + h * 3600.0
		if _rng.randf() < h / 40.0: var id: String = Building.SERVERS.keys()[_rng.randi() % Building.SERVERS.size()]; b.info[id].newest = int(b.info[id].newest) + 1; out.append("New software is waiting for %s." % Building.SERVERS[id][0])
		if _rng.randf() < h / 90.0: var id: String = ["radar_b", "flight_b", "voice_b", "net_b", "camera"][_rng.randi() % 5]; b.break_part(id); out.append("%s has stopped. Nobody has looked at it yet." % Building.SERVERS[id][0])
	if sys != null and sys.works != null:
		var bad: Dictionary = sys.works.worst()
		if h > 4.0: for k in sys.works.parts: if k != "house": sys.works.parts[k].well()
		if h > 4.0 and not bad.is_empty() and str(bad.get("part", "")) != "house": out.append("The technicians have repaired this: %s." % String(bad.name).to_lower())
	if f != null:
		for id in f.faults.keys(): if mended.call(3.5): var t := f.fault_text(id); f.fix_part(id); out.append("Repaired: %s." % t)
		for id in f.faults: f.faults[id].fixing = false
		f.jobs.clear(); f.debris.clear(); if h > 1.0: for t in f.trucks: if not f.faults.has("truck_%d" % (f.trucks.find(t) + 1)): t.state = "station"; t.water = 12000.0; t.foam = 1500.0; t.t = 0.0
		if f.tank_l < 250000.0: f.tank_l = 640000.0; out.append("A tanker has filled the fuel store.")
		for i in 120: f._surfaces(30.0)
		for p in AirportField.PAIRS:
			for q in f.surface[p]: q.snow = minf(q.snow, 1.0); q.slush = minf(q.slush, 0.5); q.ice = 0.0; q.rubber = minf(1.0, q.rubber + h * 0.004)
			if f.surface[p].any(func(q): return q.rubber > 0.7) and h > 6.0:
				for q in f.surface[p]: q.rubber = 0.05
				out.append("Ops 1 has washed the rubber off runway %s." % p)
			f.reported[p] = {"codes": range(3).map(func(i): return f.code(p, i)), "t": f.time, "by": "Ops 1", "text": f.surface_text(p, 1)}
		var dark := 0
		for c in f.lamps: f.lamps[c] = maxf(0.6, float(f.lamps[c]) - h * 0.0016 * _rng.randf_range(0.3, 1.8)); if f.lamps[c] < 0.95 and h > 5.0: f.lamps[c] = 1.0; dark += 1
		if dark > 0: out.append("The electrician has changed the dark lamps on %s." % MachinePart.many(dark, "circuit"))
		if _rng.randf() < h / 60.0:
			var id: String = ["wind_27R", "wind_09R", "rvr_09L/27R_1", "pump_A", "belt_2", "bridge_12", "reg_taxi/A"][_rng.randi() % 7]
			if f.break_part(id): out.append("%s. The electrician has not been there yet." % f.fault_text(id))
	return out

func _condition() -> Array:
	var o := ["%s now, wind %s, %s." % [weather_words().left(1).to_upper() + weather_words().substr(1), Sim.wx.wind_text(), "landing " + " and ".join(PackedStringArray(Sim.rwy_config.arr)) if not Sim.rwy_config.arr.is_empty() else "no runway open for landing"]]
	if not today.is_empty(): o.append("Today: %s. %s" % [today.name, today.brief])
	return o

func _greet() -> void:
	var p: StringName = Game.active_position; var id := crew.who(p); var h: float = Sim.hour; var words := news.duplicate(); if words.size() > 3: words = [words[0]] + words.slice(-2)
	tell(id, "%s. %s" % ["Good morning" if h < 11.0 and h > 4.0 else "Hello" if h < 17.0 else "Good evening", " ".join(PackedStringArray(words))], 3.0)
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null and "mods" in Game.main else null
	if hud is Node and "tip" in hud: hud.tip = {"title": when_words(day(), h), "body": " ".join(PackedStringArray(news)), "t": 24.0}

# ================================================================== after an accident
func _on_crash(a, b, where) -> void:
	if not active(): return
	var pair := Airport.pair_of(where, 70.0) if where is Vector3 else ""; var at := now(); totals.accidents = int(totals.get("accidents", 0)) + 1
	var mine: bool = Sim.scoring is ScoreKeeper and (Sim.scoring.responsible([a, b]) or Game.is_player(&"TWR")); var pos: StringName = a.controller if a != null and Crew.DESK.has(a.controller) else &"TWR"
	incident = {"day": day(), "hour": Sim.hour, "pair": pair, "at": at, "runway_until": 0.0, "slow_until": 0.0, "shut": true, "text": "%s%s" % [a.callsign if a != null else "An aircraft", " and " + b.callsign if b != null else ""]}
	if not mine and not Game.is_player(pos): crew.away[crew.who(pos)] = day() + 5                # the person who had them on the radio stays at home for some days

## The accident is written down before anybody can close the window.
func _on_ended(_r: Dictionary) -> void:
	if DayCurve.on(Sim.cfg) and not incident.is_empty() and incident.shut: _count(); var s := collect(); boss = s.get("boss", {}); Keep.write(file if file != "" else path, _head(s), s)      # his brain is gone before the menu writes once more

static func closed_hours(h: float) -> float: return 4.5 if h > 5.0 and h < 18.0 else 6.0

## The airport is open again: later the same day if there is enough of it left. The runway of the accident stays shut until the wreck is gone and somebody has looked at every light.
func reopen(s := {}) -> void:
	if s.is_empty(): s = collect()
	var at := abs_hour(int(s.day), float(s.hour)); var ahead := closed_hours(float(s.hour)); var i: Dictionary = s.incident
	i.shut = false; i.runway_until = at + ahead + 4.0; i.slow_until = at + ahead + 12.0; s.score = {}
	if s.machines.get("field") is Dictionary: s.machines.field.erase("debris")
	_leave(s, ahead, {"events": setup.events}); incident = i
	if Game.field != null and Game.field.trucks.size() > 2: Game.field.break_part("truck_3")                       # one engine is still being cleaned
	news.push_front("The airport has opened again after the accident with %s." % i.text); _watch_runway()
	tell(crew.who(&"TWR"), "We are open again.%s Fewer planes will come today." % (" Runway %s stays closed until %s, they are still working there." % [i.pair, UiKit.clock(fposmod(i.runway_until, 24.0))] if i.pair != "" else ""), 12.0); save_now()

func _watch_runway() -> void:
	if incident.is_empty() or incident.shut or incident.pair == "" or AirportSystems.it == null or AirportSystems.it.f == null: return
	var s := AirportSystems.it; var shut := s.closed_by(incident.pair, "accident"); var want: bool = now() < incident.runway_until
	if want and not shut: s.close_runway(incident.pair, "accident", "the wreck is being taken away"); s.avoid_runway(incident.pair, "accident"); _one_runway(incident.pair)
	elif not want and shut:
		s.open_runway(incident.pair, "accident"); s.free_runway(incident.pair, "accident"); tell(crew.who(&"TWR"), "They have finished. Runway %s is open again." % incident.pair)
		if not Game.is_player(&"TWR"): Sim.set_runway_config(AIControllers.config_for(Sim.rwy_config.flow))

func _one_runway(pair: String) -> void:
	var swap := {"27R": "27L", "27L": "27R", "09L": "09R", "09R": "09L"}; var c: Dictionary = Sim.rwy_config.duplicate(true)
	for k in ["arr", "dep"]: c[k] = c[k].map(func(r): return swap[r] if AirportField.SIDE[r] == pair else r)
	Sim.set_runway_config(c)

# ================================================================== the clock's speed, and things that would grow for ever
func set_day_speed(v: float) -> void:
	setup.day_speed = v; for c in [Game.config, Sim.cfg]: c.day_speed = v
	if Sim.has_method("set_day_speed"): Sim.set_day_speed(v)
	elif "day_speed" in Sim: Sim.set("day_speed", v)

## After twelve hours the game must be as fast as after ten minutes.
func trim() -> void:
	_cut(Radio.log, 400); var old: float = Sim.time - 1800.0
	for m in Sim.modules.values(): for k in ["history", "log_", "moments"]: if k in m and m.get(k) is Array: _cut(m.get(k), 200 if k != "history" else 40)
	if Sim.separation != null: _cut(Sim.separation.losses, 60)
	# tables by aircraft: a last goodbye on the radio or a late baggage cart puts aircraft back that have already left
	var here := {}; for x in Sim.aircraft: here[x.id] = true
	for t in [[Radio, ["_errors", "_waiting", "_again", "_asked", "_contacted", "_greeted", "_last_cmds", "_last_call", "_declared", "_count"]], [Sim.modules.get("vehicles"), ["_jobs"]], [Sim.scoring, ["_since", "_prev", "_gave", "_pending"]], [UiKit.composer_node, ["_replies", "_drafts"]], [Sim.ai, ["_busy", "_open"]]]:
		if is_instance_valid(t[0]): for k in t[1]: if k in t[0] and t[0].get(k) is Dictionary: _gone(t[0].get(k), here)
	if Sim.scoring != null and "_blamed" in Sim.scoring: _forget(Sim.scoring._blamed, old)
	var f := AirportSystems.it
	if f != null: _cut(f.record, 1500); _cut(f.said, 120); _forget(f._told, old)
	var s := _systems(); if s != null: _forget(s._told, old)
	var q: Variant = Game.main.mods.get("inquiry") if Game.main != null and "mods" in Game.main else null
	if q != null and "near_misses" in q: _cut(q.near_misses, 6)

static func _cut(a: Array, most: int) -> void:
	if a.size() > most: a.assign(a.slice(a.size() - most * 3 / 4))
static func _gone(d: Dictionary, here: Dictionary) -> void:
	for k in d.keys(): if k is int and not here.has(k): d.erase(k)
static func _forget(d: Dictionary, before: float) -> void:
	if d.size() > 60: for k in d.keys(): if (d[k] is float or d[k] is int) and d[k] < before: d.erase(k)
