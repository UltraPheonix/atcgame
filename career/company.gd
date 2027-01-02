extends Node
## The player's company (autoload "Company"): the single owner of career state, signals and save files.
## Everything lives in `s`, a plain Dictionary that is written to disk. The helpers below work on it and are the public API:
##   ledger    money, statements            bank       loans, overdraft, conditions
##   growth    projects, stage, layout      equipment  models, service, software, faults, effects
##   people    hiring, roster, training     contracts  offers, bargaining, suppliers
##   calendar  days, outlook, challenges, shift_config()      settle  the evening after a shift
## Every action returns {ok: bool, text: String}; the text is a sentence for the player. Every page has a list() of ready-made cards.
##
## A day: office (buy, hire, sign, prepare) -> start_shift() -> the shift -> apply_report(report) (called by itself on Bus.shift_ended) -> next morning.

signal changed(what)                 ## money bank projects equipment staff contracts challenges plan stage day guide: refresh the page
signal money_changed(cash, amount, text)
signal live_money(ev)                ## during a shift: {amount, text, kind, total}: what a movement or a mistake is worth
signal day_started(day)
signal day_settled(result)           ## the result of apply_report() or pass_day()
signal stage_reached(stage)
signal project_started(id)
signal project_finished(id)
signal offer_added(offer)
signal challenge_announced(challenge)
signal equipment_fault(fault)        ## a fault begins during a shift; `effects` has already changed
signal equipment_restored(fault)
signal guide_step(step)              ## a step of the guided start is done
signal news_added(item)
signal saved(ok, text)

const Save := preload("res://career/save_file.gd")
const Ledger := preload("res://career/ledger.gd")
const Bank := preload("res://career/bank.gd")
const Growth := preload("res://career/growth.gd")
const Equipment := preload("res://career/equipment.gd")
const People := preload("res://career/people.gd")
const Contracts := preload("res://career/contracts.gd")
const Calendar := preload("res://career/calendar.gd")
const Settle := preload("res://career/settle.gd")
const Stages := preload("res://career/data/stages.gd")
const Models := preload("res://career/data/equipment_models.gd")
const Guide := preload("res://career/data/guide.gd")

const DIFFICULTY := {"relaxed": {"name": "Relaxed", "prices": 0.8, "cash": 3200, "text": "Everything costs a fifth less."}, "standard": {"name": "Standard", "prices": 1.0, "cash": 2200, "text": "The way it is meant to be."}, "demanding": {"name": "Demanding", "prices": 1.2, "cash": 1600, "text": "Everything costs a fifth more."}}
const PLAIN := {"display_ok": true, "display_kind": "approach_radar_dual", "display_update_s": 4.0, "display_delay_s": 0.0, "display_range_nm": 80.0, "display_frozen": false, "display_altitudes": true, "display_primary": true, "display_weather": true, "display_conflict_alert": true,
	"radio_ok": true, "radio_channels": 4, "radio_range_nm": 100.0, "radio_crackle": 0.02, "radio_dropout": 0.0, "surface_ok": true, "surface_update_s": 1.0, "surface_labels": 1.0, "surface_runway_warning": true, "lights_ok": true, "lights_max": 5, "lights_out": 0.0, "papi": true, "approach_lights": true, "stopbars": true,
	"ils_ok": true, "ils_glide_path": true, "ils_min_ceiling_ft": 200.0, "ils_min_vis_sm": 0.5, "ils_wobble": 0.0, "wind_update_s": 3.0, "wind_error_deg": 0.0, "wind_error_kt": 0.0, "wind_frozen": false, "altimeter_ok": true, "cloud_height": true, "runway_visibility": true, "wind_shear": true,
	"emergency_call_s": 6.0, "recorder": true, "crash_alarm": true, "power_ok": true, "power_gap_s": 0.5, "faults": []}       ## outside a career everything works

var active := false                  ## a career is loaded
var slot := 1
var s := {}                          ## the whole state, see fresh()
var shift := {}                      ## the cfg of the running (or last) shift
var effects: Dictionary = PLAIN.duplicate()     ## what the equipment can do right now; keys in equipment.gd. Always valid, also outside a career.
var last_result := {}                ## what apply_report() returned last
var save_dir := "user://"
var autosave := true
var auto_settle := true              ## apply_report() runs by itself when a career shift ends

var ledger := Ledger.new()
var bank := Bank.new()
var growth := Growth.new()
var equipment := Equipment.new()
var people := People.new()
var contracts := Contracts.new()
var calendar := Calendar.new()
var settle := Settle.new()

var rec := {"on": false, "moves": [], "scores": [], "counts": {}, "live": 0, "steps": []}
var _faults: Array = []              ## [{fault, state: 0 waiting 1 on 2 over}]
var _events: Array = []
var _dirty := 0.0

# ------------------------------------------------------------------ state
const PERSON := {"id": 0, "name": "", "who": "", "traits": [], "level": 0, "skills": {"DEL": 0.0, "GND": 0.0, "TWR": 0.0, "APP": 0.0}, "ratings": [], "speed": 50.0, "accuracy": 50.0, "nerves": 50.0, "tired": 0.0, "morale": 65.0, "raise": 1.0, "shifts": 0, "hired_day": 0, "training": {}, "day_off": false, "notice_day": 0, "wish": {}, "refused": 0, "unpaid": 0}
const CONTRACT := {"id": 0, "key": "", "party": "", "kind": "", "day": 0, "days": 0, "days_left": 0, "pay_day": 0, "pay_flight": 0, "per_pax": 0.0, "per_dep": 0.0, "on_time": 0.0, "penalty": 0, "cost_day": 0, "recent": [], "ok": 0, "all": 0, "below": 0, "unserved": 0, "earned": 0, "expires": 0, "final": false, "renewal": false}
const LINE := {"t": "", "kind": "", "text": "", "amount": 0}
const ITEMS := {"staff": PERSON, "pool": PERSON, "contracts": CONTRACT, "offers": CONTRACT, "today": LINE, "lines": LINE,
	"equipment": {"model": 0, "condition": 80.0, "software": 0, "bought_day": 1, "serviced_day": 1},
	"loans": {"id": 0, "amount": 0, "left": 0.0, "rate": 0.005, "daily": 1, "days": 1, "days_left": 1, "purpose": "", "missed": 0, "start_day": 1, "soft": 0.0},
	"projects_active": {"id": "", "days_left": 1, "days": 1, "paid": 0}, "statements": {"day": 0, "lines": []}, "news": {"day": 0, "kind": "", "text": ""},
	"challenges": {"id": "", "day": 0, "known": 0, "prepared": [], "kind": "", "fixed": false, "done": false},
	"history": {"day": 0, "worked": true, "minutes": 0.0, "grade": "", "percent": 0.0, "movements": 0, "income": 0, "costs": 0, "earned": 0, "cash": 0, "debt": 0, "reputation": 0.0, "stage": 1}}

func fresh() -> Dictionary:
	var eq := {}
	for k in Models.KINDS: eq[k] = {"model": Models.START[k], "condition": 82.0 if Models.START[k] > 0 else 0.0, "software": 0, "bought_day": -30, "serviced_day": 1}
	return {"name": "Halden Airstrip", "owner": "", "difficulty": "standard", "seed": 1, "day": 1, "phase": "office", "stage": 1, "cash": 0, "reputation": 18.0, "next_id": 1,
		"place": "", "small": {}, "other": {}, "bought": 0, "tomorrow": "", "last_page": {}, "told": [], "done_until": 0.0, "manager": {"who": "", "limit": 2000, "used": 0}, "bay": {}, "projects_done": [], "projects_active": [], "equipment": eq, "staff": [], "pool": [], "pool_day": -9, "roster": {"DEL": 0, "GND": 0, "TWR": 0, "APP": 0}, "player_desk": "TWR",
		"contracts": [], "offers": [], "cooldown": {}, "loans": [], "bank": {"missed": 0, "missed_ever": 0, "good": 0, "condition": {}}, "challenges": [], "last_seen": {}, "trust_days": 0,
		"options": {"slot": "morning", "minutes": 25.0, "workload": "normal"}, "today": [], "statements": [], "history": [], "news": [], "guide": {"on": true, "office": {}, "done": []},
		"stats": {"bay_planes": 0, "turned": 0, "shifts": 0, "minutes": 0.0, "movements": 0, "landings": 0, "passengers": 0, "points": 0, "best_percent": 0.0, "best_day": 0, "safe_run": 0, "accidents": 0, "emergencies": 0, "faults": 0, "loans": 0, "borrowed": 0, "stage_days": {"1": 1}, "stage_minutes": {"1": 0.0}}}

func _init() -> void:
	for h in [ledger, bank, growth, equipment, people, contracts, calendar, settle]: h.setup(self)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Bus.shift_started.connect(_on_shift_started); Bus.shift_ended.connect(_on_shift_ended)
	Bus.phase_changed.connect(_on_phase); Bus.score_event.connect(_on_score); Bus.command_executed.connect(_on_command)

# ------------------------------------------------------------------ careers and slots
## opts: name, owner, difficulty ("relaxed" "standard" "demanding"), guide (false skips the first three guided days), seed
func new_game(slot_no := 1, opts := {}) -> Dictionary:
	if slot_no < 1 or slot_no > Save.SLOTS: return {"ok": false, "text": "There is room for %d careers." % Save.SLOTS}
	slot = slot_no; s = fresh(); _still()
	s.seed = int(opts.get("seed", randi() % 1000000 + 1)); s.difficulty = opts.get("difficulty", "standard") if DIFFICULTY.has(opts.get("difficulty", "standard")) else "standard"
	if str(opts.get("name", "")).strip_edges() != "": s.name = str(opts.name).strip_edges()
	s.owner = str(opts.get("owner", "")); s.guide.on = opts.get("guide", true)
	active = true; shift = {}; last_result = {}
	ledger.book(DIFFICULTY[s.difficulty].cash, "start", "Your savings"); _morning()
	effects = equipment.effects(); changed.emit("day"); return save()

func load_game(slot_no := 1) -> Dictionary:
	var r := Save.read(save_dir, slot_no)
	if not r.ok: return r
	use_state(r.state); slot = slot_no
	if s.phase == "shift": s.phase = "office"; r.text = (r.text + " The last shift was not finished, so the day starts again.").strip_edges()
	changed.emit("day"); return {"ok": true, "text": r.text}

## Takes over a state Dictionary (from a file or a test) after bringing it into the present shape.
func use_state(raw: Dictionary) -> void:
	_still(); s = Save.fit(fresh(), raw, ITEMS); _repair()
	for p in s.staff + s.pool + s.contracts + s.offers + s.loans: s.next_id = maxi(s.next_id, int(p.id) + 1)
	for p in s.staff + s.pool + s.contracts + s.offers + s.loans:
		if p.id == 0: p.id = new_id()          # files from before everything had a number
	if s.place == "bay": s.player_desk = ""
	elif not growth.desks().has(s.player_desk): s.player_desk = "TWR"
	active = true; shift = {}; last_result = {}; effects = equipment.effects()

## Nothing of a shift that was running in the career before may reach into this one.
func _still() -> void:
	rec = {"on": false, "moves": [], "scores": [], "counts": {}, "live": 0, "steps": []}; _faults = []; _events = []; _dirty = 0.0

## Save.fit() makes sure that every value is of the right kind. This makes sure that it means something: a file can be damaged, edited or older.
func _repair() -> void:
	s.stage = clampi(s.stage, 1, 4); s.day = clampi(s.day, 1, 100000); s.reputation = clampf(s.reputation, 0.0, 100.0); s.trust_days = clampi(s.trust_days, 0, 9)
	if not DIFFICULTY.has(s.difficulty): s.difficulty = "standard"
	if not s.phase in ["office", "shift"]: s.phase = "office"
	calendar.repair_options()
	for d in [s.last_seen, s.cooldown, s.guide.office, s.stats.stage_days, s.stats.stage_minutes]:
		for k in d.keys():
			if not (d[k] is int or d[k] is float): d.erase(k)
	for k in s.roster.keys():
		if not Airport.POSITIONS.has(k): s.roster.erase(k)
	for k in s.equipment.keys():
		if not Models.KINDS.has(k): s.equipment.erase(k); continue
		var e: Dictionary = s.equipment[k]; e.model = clampi(e.model, 0, Models.M[k].size() - 1); e.condition = clampf(e.condition, 0.0, 100.0); e.software = clampi(e.software, 0, equipment.latest(k))
	for l in ["staff", "pool"]:
		s[l] = s[l].filter(func(p): return p.name != "")
		for p in s[l]:
			p.level = clampi(p.level, 0, people.N.LEVELS.size() - 1); p.raise = clampf(p.raise, 0.5, 4.0)
			p.traits = p.traits.filter(func(x): return x is String and people.N.TRAITS.has(x)); p.ratings = p.ratings.filter(func(x): return x is String and s.roster.has(x))
			for k in ["speed", "accuracy", "nerves", "tired", "morale"]: p[k] = clampf(p[k], 0.0, 100.0)
			for k in p.skills: p.skills[k] = clampf(Save._num(p.skills[k]), 0.0, 100.0)
			if not s.roster.has(str(p.training.get("desk", ""))) or not (p.training.get("days_left") is float or p.training.get("days_left") is int): p.training = {}
			if not p.wish.get("kind", "") is String or not p.wish.get("kind", "") in ["rest", "raise"] or p.wish.kind == "raise" and not (p.wish.get("percent") is float or p.wish.get("percent") is int): p.wish = {}
	for l in ["contracts", "offers"]:
		s[l] = s[l].filter(func(c): return not contracts.template(c.key).is_empty())
		for c in s[l]:
			c.kind = contracts.template(c.key).kind
			for k in ["pay_day", "pay_flight", "penalty", "cost_day", "below", "unserved"]: c[k] = clampi(c[k], 0, 1000000)
			c.per_pax = clampf(c.per_pax, 0.0, 100.0); c.per_dep = clampf(c.per_dep, 0.0, 10000.0); c.on_time = clampf(c.on_time, 0.0, 0.95)
	s.challenges = s.challenges.filter(func(c): return calendar.C.C.has(c.id) and (c.id != "bulletin" or Models.KINDS.has(c.kind)))
	var seen := []; s.projects_done = s.projects_done.filter(func(p): return p is String and growth.Projects.known(p))
	for p in s.projects_done:
		if not seen.has(p): seen.append(p)
	s.projects_done = seen; s.projects_active = s.projects_active.filter(func(p): return growth.Projects.known(p.id) and not seen.has(p.id))
	for p in s.projects_active: p.days_left = clampi(p.days_left, 1, 60); p.days = maxi(p.days, p.days_left)
	s.loans = s.loans.filter(func(l): return l.left > 0.0)
	for l in s.loans: l.daily = maxi(l.daily, 1); l.days = maxi(l.days, 1); l.days_left = clampi(l.days_left, 1, maxi(l.days, 60)); l.rate = clampf(l.rate, 0.0, 0.05); l.soft = maxf(l.soft, 0.0)
	var q: Dictionary = s.bank.condition
	if not q.is_empty():
		var good: bool = q.get("letter") is String and q.get("chosen") is String and q.get("options") is Array and (q.get("left") is float or q.get("left") is int) and (q.get("since") is float or q.get("since") is int)
		if not good or q.options.is_empty() or q.options.any(func(o): return not o is Dictionary or not o.get("id") is String or not o.get("name") is String or not o.get("text") is String or o.id == "sell" and not Models.KINDS.has(o.get("kind"))): s.bank.condition = {}

func save() -> Dictionary:
	if not active: return {"ok": false, "text": "No career is open."}
	var err := Save.write(save_dir, slot, s); _dirty = 0.0
	saved.emit(err == "", err); return {"ok": err == "", "text": err if err != "" else "Saved."}

func close() -> void:
	if active and autosave: save()
	active = false; s = {}; rec.on = false; effects = PLAIN.duplicate()

func slots() -> Array: return Save.slots(save_dir)
func erase(slot_no: int) -> void: Save.erase(save_dir, slot_no)

# ------------------------------------------------------------------ small things the helpers share
func stage_data() -> Dictionary: return Stages.get_stage(s.stage, s.get("place", ""))
func price_factor() -> float: return DIFFICULTY[s.difficulty].prices
func new_id() -> int: s.next_id += 1; return s.next_id - 1

## A random generator that always gives the same numbers for the same career, purpose and day, so loading a save changes nothing.
func rng(purpose: String, day: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = hash("%d/%s/%d" % [s.seed, purpose, day]); return r

func add_reputation(x: float) -> void:
	if x > 0.0: x *= clampf((stage_data().rep_cap - s.reputation) / 14.0, 0.0, 1.0)      # harder to grow close to what a place of this size can be
	s.reputation = clampf(s.reputation + x, 5.0, 100.0)

func news(text: String, kind := "info") -> void:
	var n := {"day": s.day, "kind": kind, "text": text}; s.news.append(n)
	while s.news.size() > 60: s.news.pop_front()
	news_added.emit(n)

func touch(what: String) -> void:
	if not rec.on: effects = equipment.effects()
	if _dirty <= 0.0: _dirty = 1.5
	changed.emit(what)

func challenge_fixed(kind: String) -> void:
	for c in s.challenges:
		if c.id == "bulletin" and c.kind == kind: c.fixed = true

# ------------------------------------------------------------------ the day
func _morning() -> void:
	if s.guide.on and not Guide.DAYS.has(s.day): s.guide.on = false; news(Guide.AFTER, "guide")
	contracts.morning(); calendar.schedule(); people.refresh_pool(); people.auto_roster()

func next_day() -> void:
	s.day += 1; s.phase = "office"; rec.on = false; effects = equipment.effects()
	_morning(); day_started.emit(s.day); changed.emit("day")

func shift_config() -> Dictionary: return calendar.shift_config()
func plan() -> Dictionary: return calendar.plan()

## Marks the day as being worked and returns the settings. start_shift() also hands them to the game.
func begin_shift() -> Dictionary:
	shift = shift_config(); s.phase = "shift"
	rec = {"on": true, "moves": [], "scores": [], "counts": {}, "live": 0, "steps": []}
	_faults = shift.faults.map(func(f): return {"f": f, "state": 0}); _events = shift.scheduled_events.map(func(e): return e.duplicate()); effects = shift.equipment.duplicate()
	if autosave: save()
	return shift

func start_shift() -> Dictionary:
	if not active: return {"ok": false, "text": "No career is open."}
	Game.start_shift(begin_shift()); return {"ok": true, "text": ""}

## Settles a finished shift and moves on to the next morning. report: Sim.report(). Returns the page for the report screen:
## {ok, day, date, title, grade, percent, summary, minutes, movements, points, on_time {ok, all, share}, money {lines, income, costs, net, by_kind, groups}, earned (result without purchases and loans),
##  cash_before, cash_after, reputation [{text, points}], rep_before, rep_after, highlights [{text, good}], challenge {id, name, good, text, reasons} (only on such a day), contracts [{party, text, good}],
##  staff [{id, name, text}], equipment [{text, good}], projects [{id, name, text}], bank [text], stage_reached (0 = no), progress (growth.stage_progress()), guide {title, steps, office}, next {day, date, challenges, offers, advice}}
func apply_report(report: Dictionary) -> Dictionary:
	if not active or s.phase != "shift": return last_result if not last_result.is_empty() else {"ok": false, "text": "There is no finished shift."}
	var g := guide()
	rec.on = false; last_result = settle.shift(report, rec); last_result.guide = g
	if autosave: save()
	day_settled.emit(last_result); return last_result

## The player stays away from the tower for a day.
func pass_day() -> Dictionary:
	if not active or s.phase != "office": return {"ok": false, "text": "Finish the shift first."}
	if s.guide.on: return {"ok": false, "text": "Work your first three days yourself. They are short."}
	shift = shift_config(); last_result = settle.away()
	if autosave: save()
	day_settled.emit(last_result); return last_result

## Leaves a running shift without a result. The same day can be started again.
func abandon_shift() -> void:
	if active and s.phase == "shift": s.phase = "office"; rec.on = false; effects = equipment.effects()

# ------------------------------------------------------------------ while a shift runs
func _on_shift_started(cfg: Dictionary) -> void:
	if active and not cfg.get("career", false): abandon_shift()
	if not active or not cfg.get("career", false): effects = PLAIN.duplicate()

func _on_shift_ended(report: Dictionary) -> void:
	if auto_settle and rec.on: apply_report(report)

func _process(dt: float) -> void:
	if _dirty > 0.0 and autosave and active and not rec.on:
		_dirty -= dt
		if _dirty <= 0.0: save()
	if rec.on and Game.state == Game.State.SHIFT: update_shift(Sim.time)

## Plays the planned faults and events at shift time t (seconds). Called every frame; tests may call it directly.
func update_shift(t: float) -> void:
	var turned := []; var on := false
	for x in _faults:
		if x.state == 0 and t >= x.f.at_s: x.state = 1; turned.append(x)
		if x.state == 1 and t >= x.f.at_s + x.f.lasts_s: x.state = 2; on = true; equipment_restored.emit.call_deferred(x.f)
	if on or not turned.is_empty():
		effects = equipment.effects(_faults.filter(func(x): return x.state == 1).map(func(x): return x.f))
		for x in turned: equipment_fault.emit(x.f)
	for e in _events.duplicate():
		if t < e.at_s: continue
		var ev = Sim.module("events") if Sim.has_method("module") else null
		if ev == null or t > e.at_s + 600.0: _events.erase(e)
		elif ev.has_method("trigger") and ev.current.is_empty() and ev.trigger(e.kind): _events.erase(e)
		else: e.at_s = t + 5.0 if t < shift.minutes * 45.0 else e.at_s      # nobody suitable yet: try again shortly

func _live(amount: int, text: String, kind: String) -> void:
	rec.live += amount; live_money.emit({"amount": amount, "text": text, "kind": kind, "total": rec.live})

func _on_phase(ac: Aircraft, old, now) -> void:
	if not rec.on: return
	var land: bool = now == Aircraft.Phase.LANDING_ROLL
	if now == Aircraft.Phase.ARRIVED: count("parked"); return
	if not land and not (now == Aircraft.Phase.CLIMB and old == Aircraft.Phase.TAKEOFF_ROLL): return
	if land and ac.tags.has("counted"): return       # a landing counts once, also after a bounced start of the roll
	if land: ac.tags.counted = true
	var m := Settle.movement(ac.callsign, ac.airline, ac.type, land, Sim.time - ac.sched_time, ac.pax, Sim.time, Calendar.clock(Sim.hour))
	rec.moves.append(m); count("landing" if land else "takeoff")
	_live(m.fee, "%s %s" % [ac.callsign, "landed" if land else "took off"], "fee")

func _on_score(ev: Dictionary) -> void:
	if not rec.on: return
	rec.scores.append({"kind": ev.get("kind", ""), "points": ev.get("points", 0), "text": ev.get("text", "")})
	var v := settle.value_of(ev)
	if not v.is_empty(): _live(v.amount, v.text, v.kind)

func _on_command(_ac: Aircraft, cmd: Dictionary) -> void:
	if rec.on: count("command"); count(str(cmd.get("t", "")))

# ------------------------------------------------------------------ the guided start
## Things the guide waits for: during a shift takeoff, landing, parked, command and every command type; in the office service, project, statement, hire, contract..
func count(what: String) -> void:
	if not active: return
	if rec.on:
		rec.counts[what] = rec.counts.get(what, 0) + 1
		for st in shift.get("guide", {}).get("steps", []):
			if not rec.steps.has(st.id) and _met(st.done, rec.counts): rec.steps.append(st.id); guide_step.emit(st)
	elif s.guide.on or s.day <= 4:
		s.guide.office[what] = s.guide.office.get(what, 0) + 1; changed.emit("guide")

func _met(want: Dictionary, have: Dictionary) -> bool:
	return want.keys().all(func(k): return have.get(k, 0) >= want[k])

## The card of the guided start: {on, day, title, goal, intro, steps [{id, text, done}], office {text, done}}. office belongs to the day before the present one.
func guide() -> Dictionary:
	var g: Dictionary = Guide.DAYS.get(s.day, {}) if s.guide.on else {}; var y: Dictionary = Guide.DAYS.get(s.day - 1, {})
	var out := {"on": not g.is_empty(), "day": s.day, "title": g.get("title", ""), "goal": g.get("goal", ""), "intro": g.get("intro", []), "steps": g.get("steps", []).map(func(x): return {"id": x.id, "text": x.text, "done": rec.steps.has(x.id)}), "office": {}}
	if not y.is_empty() and (s.guide.on or s.day == 4) and not s.guide.get("skipped", false): out.office = {"text": y.office.text, "done": _met(y.office.done, s.guide.office)}
	return out

func skip_guide() -> void:
	s.guide.on = false; s.guide.skipped = true; touch("guide")

# ------------------------------------------------------------------ one sentence of advice at a time
## The most useful things to do in the office now: [{text, page}], most urgent first. page: bank equipment staff contracts projects plan
func advice() -> Array:
	var a := []; var g := guide()
	if not g.office.is_empty() and not g.office.done: a.append({"text": g.office.text, "page": "guide"})
	if not s.bank.condition.is_empty() and s.bank.condition.chosen == "": a.append({"text": "The bank waits for an answer to its letter.", "page": "bank"})
	if s.cash < 0: a.append({"text": "The account is overdrawn. A few well-worked shifts put it right.", "page": "bank"})
	for c in calendar.challenges():
		if c.in_days <= 1 and not c.fixed and not c.prepare.any(func(p): return p.done): a.append({"text": "%s You can still prepare." % c.warning, "page": "plan"})
	for k in equipment.owned():
		if equipment.risk(k) >= 0.1 and ledger.can_pay(equipment.service_price(k)): a.append({"text": "%s: a service costs %s and prevents failures." % [equipment.model(k).name, Ledger.money(equipment.service_price(k))], "page": "equipment"})
		elif equipment.behind(k) >= 2: a.append({"text": "%s: new software is waiting." % equipment.model(k).name, "page": "equipment"})
	for p in s.staff:
		if not p.wish.is_empty(): a.append({"text": "%s asks for %s." % [p.name, "a day off" if p.wish.kind == "rest" else "a raise"], "page": "staff"})
	for d in growth.desks():
		if d != s.player_desk and int(s.roster[d]) == 0: a.append({"text": "Nobody is at the %s desk today." % people.N.DESK_NAMES[d], "page": "staff"})
	if not s.offers.is_empty(): a.append({"text": "%s waits for an answer." % s.offers[0].party, "page": "contracts"})
	var pr := growth.stage_progress()
	for i in pr.items:
		if i.kind != "project" or i.done or not growth.active(i.id).is_empty() or not growth.blockers(i.id).is_empty(): continue
		var c := growth.price(i.id)
		a.append({"text": "Next step: %s, %s.%s" % [i.text, Ledger.money(c), "" if ledger.can_pay(c) else " You are %s short." % Ledger.money(c - s.cash)], "page": "projects"}); break
	return a
