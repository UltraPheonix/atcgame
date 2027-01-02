class_name SmallStation
extends Node
## The one desk of the small tower. Everything belongs to one person: the planes, the truck, the phone, and the airport as a business on the laptop.
## It holds the airfield (small/field.gd) and the company (career/company.gd) and carries the money from one to the other.
## begin() is a single shift without a tomorrow (tests, pictures). found() and go_on() are the company: days, nights, and a file.

const DIR := "user://company_"
const FREE := "user://island_"           ## free play keeps its own file, beside the one of the company
const Save := preload("res://career/save_file.gd")
static var it: SmallStation
var field := SmallField.new()
var co: Node                             ## Company
var running := true
var speed := 1.0
var battery := 0.61
var plugged := true
var charge := 0.38                       ## of the handheld radio
var checks := {"wind": true, "runway": true, "radio": false, "generator": false}
var letters_read := {}
var selected := ""                       ## who is chosen on the Tower computer
var days := false                        ## there is a tomorrow: the company, or free play
var carefree := false                        ## free play: the same days and nights, and nobody counts the money
var sky := "fair"                        ## the weather of the day, for the big picture
var passing := false                     ## time is running fast until somebody needs him
var worked := 0.0                        ## s of real time he has spent on this day
var _gap := 0.0                          ## s of the day left until the next call when the fast time began
var _stored := 0.0
signal changed
signal new_day(no: int)

func _init() -> void: name = "SmallStation"
func _enter_tree() -> void: it = self
func _exit_tree() -> void: if it == self: it = null

func _company(seed_no: int, dir: String) -> void:
	co = load("res://career/company.gd").new(); co.save_dir = dir; co.autosave = false; co.set_process(false); add_child(co); co.new_game(1, {"seed": seed_no, "guide": false})
	co.s.stage = 2; co.s.projects_done = ["runway_lights", "apron_regional", "small_tower"]; co.s.reputation = 30.0; co.s.guide.on = false; co.s.cash = 3640; co.s.today = []
	co.equipment.install("lights", 1); co.equipment.install("generator", 1); var c := {"radio": 38.0, "lights": 82.0, "weather": 71.0, "generator": 55.0, "display": 64.0, "phones": 94.0}
	for k: String in c: co.s.equipment[k].condition = c[k]
	co.bank.borrow(2600, 20, "tower"); co.s.today = []; co.s.place = "small"
func _listen() -> void:
	field.earned.connect(func(amount: int, text: String, kind: String) -> void: if not carefree: co.ledger.book(amount, kind, text, SmallField.clock(field.t)); changed.emit()); field.happened.connect(_trouble)

## An airport that has just got its tower: three large stands, runway lamps, a loan at the bank, and the first airline asks.
func begin(seed_no := 7, hour := 8.0) -> SmallStation:
	_company(seed_no, "user://small_"); co._morning(); if co.s.offers.is_empty(): co.contracts.add_offer("harborlink")
	var o: Dictionary = co.calendar.outlook(1)[0]; field.wx.temp = float(o.temp_c) - 1.0; field.open(seed_no, hour); _listen(); return self

# ------------------------------------------------------------------ the company
## What the start page says about it: {} = there is none yet.
static func saved(dir := DIR) -> Dictionary:
	var r := Save.read(dir, 1); if not r.ok or not r.state is Dictionary or str(r.state.get("place", "")) != "small": return {}
	return {"day": int(r.state.get("day", 1)), "cash": int(r.state.get("cash", 0)), "t": float(r.state.small.field.t) if r.state.get("small") is Dictionary and r.state.small.get("field") is Dictionary else 0.0}
func found(seed_no := 0, dir := DIR) -> SmallStation:
	Keep.erase(Firm.bay_file(dir)); days = true; _company(seed_no if seed_no > 0 else randi() % 900000 + 1, dir); co._morning(); co.s.offers = []; co.contracts.add_offer("harborlink"); _listen(); _dawn(); store(); return self
## Free play. o: {hour, weather, planes 0 to 2, trouble, full: everything the island can have stands there already}
func open_free(o := {}, seed_no := 0, dir := FREE) -> SmallStation:
	days = true; carefree = true; _company(seed_no if seed_no > 0 else randi() % 900000 + 1, dir); co.s.small["free"] = {"planes": clampi(int(o.get("planes", 1)), 0, 2), "trouble": bool(o.get("trouble", true))}
	if o.get("full", true): co.s.projects_done = preload("res://career/data/projects.gd").ISLE.keys()
	co._morning(); _carefree(); _listen(); _dawn(float(o.get("hour", SmallDays.OPENS - 0.14)), str(o.get("weather", ""))); store(); return self
## The company underneath goes on, but it never lacks anything: no debts, no letters, nothing wears out.
func _carefree() -> void:
	co.s.cash = 100000; co.s.loans = []; co.s.offers = []; co.s.contracts = []; co.s.today = []
	for k: String in co.s.equipment: co.s.equipment[k].condition = 100.0
func go_on(dir := DIR) -> bool:
	days = true; co = load("res://career/company.gd").new(); co.save_dir = dir; co.autosave = false; co.set_process(false); add_child(co); var r: Dictionary = co.load_game(1); if not r.ok or co.s.place != "small": co.queue_free(); co = null; return false
	carefree = co.s.small.has("free"); _listen(); var q: Dictionary = co.s.small; letters_read = {}; for k: Variant in q.get("read", []): letters_read[str(k)] = true
	if not q.get("field") is Dictionary: _dawn(); return true
	sky = str(q.get("sky", "fair")); worked = float(q.get("worked", 0.0)); field.built = co.s.projects_done.duplicate(); field.unpack(q.field, hash([int(co.s.seed), int(co.s.day), int(float(q.field.t))])); field.lamps = bool(q.get("lamps", false)); _sunset(); return true
func store() -> void:
	if not days or co == null: return
	_stored = 0.0; co.s.small.merge({"field": field.pack(), "read": letters_read.keys(), "sky": sky, "lamps": field.lamps, "worked": worked}, true); co.save()

## Morning: the plan of the day, its weather, and everything that was built overnight.
func _dawn(from := SmallDays.OPENS - 0.14, want := "") -> void:
	worked = 0.0; passing = false; field.built = co.s.projects_done.duplicate(); sky = SmallDays.weather(co, field, want, from); field.lamps = false; var p := SmallDays.plan(co, from); field.day(hash([int(co.s.seed), int(co.s.day)]), from, p); _sunset()
	var had: Array = co.s.small.get("had", []); had.append_array(p.trouble); co.s.small["had"] = had.slice(-3)
func _sunset() -> void: var m: int = co.calendar.month(); field.sunset = (18.9 - 1.7 * cos((m - 6.5) / 12.0 * TAU + PI)) * 3600.0 if m != 3 else 18.6 * 3600.0
func letters() -> Array: return SmallDays.letters(co) if days else []

## Nobody is in the air, nobody waits: the day can be closed. "" = yes, else why not.
func why_awake() -> String:
	if not field.waiting().is_empty(): return "%s still waits for you." % field.waiting()[0].id
	if field.planes.any(func(a: SmallPlane) -> bool: return a.phase != &"parked"): return "Somebody is still on the way. Wait until everybody is down."
	if field.truck_busy() or field.birds_there(): return "The truck is still out on the runway."
	return ""
func still_to_come() -> int: return field.plan.size() + field._offered.size()
## The day ends. Returns what the evening brought (career/settle.gd) together with what the day was.
func close_day() -> Dictionary:
	passing = false; var left := still_to_come(); var d := {"moves": field.moves.duplicate(true), "marks": field.marks.duplicate(), "news": field.news.duplicate(true), "left": left, "minutes": maxf(worked / 60.0, 1.0)}
	var was: int = co.s.day; var out: Dictionary = co.settle.tower_day(d); out["left"] = left; out["day_no"] = was;
	if carefree: _carefree(); out.merge({"free": true, "contracts": [], "bank": [], "equipment": [], "projects": [], "all": int(co.s.stats.movements)}, true)
	co.s.small.erase("field"); _dawn(); store(); changed.emit(); new_day.emit(co.s.day)
	if co.s.tomorrow == "bay": out["wake"] = "The evening boat is in. Press any key to wake up at the big airport."
	return out

# ------------------------------------------------------------------ time
## Nobody needs him now, and somebody comes later: then the time may run.
func can_wait() -> bool: return days and running and field._queue.is_empty() and field.t >= field.air_free and field.waiting().is_empty() and field.planes.all(func(a: SmallPlane) -> bool: return not a.calling) and not field.birds_there() and (field.next_call() >= 0.0 or not field.idle())
func wait() -> void: if can_wait(): passing = true; _gap = maxf(field.next_call() - field.t, 1.0) if field.idle() else 0.0
func _pass(d: float) -> void:
	var quiet := field.idle(); var left := maxf(field.next_call() - field.t, 0.0); var k := (clampf(maxf(_gap, left) / 6.0, 40.0, 1900.0) * clampf(left / 420.0, 0.06, 1.0)) if quiet else 9.0; var go := minf(d, 0.1) * (maxf(k, 14.0) if quiet else k)          # a long gap takes about eight seconds, and the last minutes before the call are slow again
	while go > 0.0 and passing:
		var q := minf(go, 4.0 if field.idle() else 0.2); field.step(q); go -= q; if not can_wait(): passing = false

func _trouble(what: String, text: String) -> void:
	if what == "close" and not carefree: co.ledger.book(-72, "fine", text, SmallField.clock(field.t)); changed.emit()
func _process(d: float) -> void:
	if not running or Game.state == Game.State.PAUSED: return
	worked += minf(d, 0.25); _stored += d; if days and _stored > 90.0 and not passing: store()
	if passing: _pass(d)
	else: field.step(minf(d, 0.25) * speed)
static func here() -> SmallStation: return it
