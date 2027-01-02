class_name Firm
extends Node
## Your company while you are at the big airport (COMPANY.md). The airport itself is the endless one (core/freeplay.gd) with its boss table (boss/), in a file of its own;
## this node puts the company into it: what is not built yet stays closed, every plane brings money, people of yours sit at the desks you have hired them for, Bay Center works the others,
## trouble costs real money, and at night the books are closed. One lives at a time, as a child of Game.main, from the morning he comes until he goes back to the menu or to the island.
##   Firm.go_on()            opens the big airport where the company is. "" or why not
##   Firm.saved()            what the start page says: {place, day, cash, hour} or {}
##   Firm.live()             is the company here now?
##   it.co                   the company (career/company.gd)      it.crew  career/firm_staff.gd      it.desk  the desk he works at himself, "" = none
##   lie_down()              the bed: closes the day, others work until the morning. co.s.tomorrow says where he wakes up
## Everything that is only arithmetic stands in career/places.gd and career/settle.gd.

const FILE := "user://company_bay.json"
const DIR := "user://company_"
static func bay_file(from: String) -> String: return from.trim_suffix("_") + "_bay.json"
const MORNING := 6.0
const FIRST := [2027, 3, 1]              ## day 1 of every company
const STANDS := [Aircraft.Phase.TAXI_OUT, Aircraft.Phase.HOLD_SHORT, Aircraft.Phase.LINED_UP, Aircraft.Phase.VACATING, Aircraft.Phase.TAXI_IN]      ## engines on and not moving: that costs the airline fuel
const SWAP := {"27R": "27L", "27L": "27R", "09L": "09R", "09R": "09L"}

static var it: Firm
var guide: FirmGuide
signal changed                           ## money, people, buildings: the screens of the office draw again
signal day_closed(out)
signal earned(amount, text, good)        ## one plane, for the small line on the screen

var co: Node
var crew: FirmStaff
var chief: FirmChief                     ## his manager at the boss table, and the telephone at his own desk
var desk := ""
var last := {}                           ## the page of yesterday
var file := FILE
var dir := DIR
var night: SmallNight
var _shut: Array = []
var _shut_pairs: Array = []
var _sec := 0.0
var _min := 0.0
var _store := 0.0
var _sat := 0.0
var _off := 0.0
var _sure := -99.0
var _pops: Array = []

static func live() -> bool: return it != null and is_instance_valid(it) and it.co != null
static func date_no(c) -> int: return Almanac.day_number(FIRST[0], FIRST[1], FIRST[2]) + int(c.s.day) - 1

# ================================================================== coming and going
static func saved(from := DIR, bay := FILE) -> Dictionary:
	var r: Dictionary = SmallStation.Save.read(from, 1); if not r.ok or not r.state is Dictionary or not str(r.state.get("place", "")) in ["small", "bay"]: return {}
	if r.state.place == "small": return SmallStation.saved(from).merged({"place": "small"})
	var b: Variant = r.state.get("bay"); return {"place": "bay", "day": int(r.state.get("day", 1)), "cash": int(r.state.get("cash", 0)), "t": (float(b.get("hour", MORNING)) if b is Dictionary else MORNING) * 3600.0}

static func load_company(from := DIR) -> Node:
	var c: Node = load("res://career/company.gd").new(); c.save_dir = from; c.autosave = false; c.set_process(false); var r: Dictionary = c.load_game(1)
	if not r.ok: c.free(); return null
	return c

static func go_on(from := DIR, bay := FILE) -> String:
	if it != null: it.close()
	var c := load_company(from); if c == null: return "The file of your company could not be read."
	if Places.here(c) != "bay": c.free(); return "Your company is on the island."
	var f := Firm.new(); f.name = "Firm"; f.co = c; f.dir = from; f.file = bay; f.add_child(c); Game.main.add_child(f); return f._open()

func _open() -> String:
	it = self; process_mode = Node.PROCESS_MODE_ALWAYS; crew = FirmStaff.new(self); chief = FirmChief.new(); chief.setup(self); add_child(chief); guide = FirmGuide.new(self)
	co.changed.connect(_company); co.people.refresh_pool(); co.people.auto_roster(true); if co.s.offers.is_empty() and co.s.contracts.is_empty(): _first_offer()
	_look(); Bus.shift_started.connect(_started); Bus.phase_changed.connect(_phase); Bus.score_event.connect(_score); Bus.game_state_changed.connect(_state)
	var r := Keep.read(file); var now := date_no(co)
	if r.ok and r.state is Dictionary:
		var s: Dictionary = r.state; var was: int = int(Keep.fit(now, s.get("day"))); var h: float = clampf(Keep.fit(MORNING, s.get("hour")), 0.0, 23.99)
		if was == now: return Game.free.resume(file)
		if was < now:                                      # he was on the island meanwhile
			Game.free.file = file; Game.free._leave(s, (now - was) * 24.0 + MORNING - h); return ""
	Game.free.boss = {}; Game.free.open(_setup(now)); return ""

## On the first morning one airline has written already
func _first_offer() -> void:
	var l: Array = co.contracts.T.keys().filter(func(k: String) -> bool: return co.contracts.T[k].kind == "airline" and co.contracts.eligible(k)); if not l.is_empty(): co.contracts.add_offer(l[0], co.contracts.BAY_PAYS)

func _setup(day: int) -> Dictionary:
	var w: String = co.calendar.weather(); var c := {}; for d: String in Places.DESKS: c[StringName(d)] = "AI"
	return {"day": day, "hour": MORNING, "weather": w if WeatherState.PRESETS.has(w) else "fair", "traffic": traffic(), "staffing": c, "events": false, "day_speed": Places.SPEED, "flow": "WEST" if co.rng("flow", co.s.day).randf() < 0.62 else "EAST", "cold_start": false, "file": file, "boss": "company"}
## For the pause page: what stands in the books right now
func today_words() -> Array:
	var t: Dictionary = preload("res://career/ledger.gd").sum_up(co.s.today); var mny := preload("res://career/ledger.gd"); var l: Array = co.s.bay.get("moves", [])
	return [["In the bank", mny.money(co.s.cash)], ["Planes today", "%d, %d on time" % [l.size(), l.filter(func(q: Dictionary) -> bool: return q.on_time).size()]], ["Came in", mny.money(t.income)], ["Went out", mny.money(t.costs)], ["Wages tonight", mny.money(co.people.wages() + Manager.wage(co))]]
func traffic() -> float: return clampf((Places.rate(co, Places.seats(co).size()) - 12.0) / 48.0, 0.05, 1.0)

func store() -> void:
	if co == null: return
	_store = 0.0; co.s.bay["hour"] = Sim.hour; co.save()
func close() -> void:
	if it != self: return
	it = null; store(); chief.release(); crew.release(); queue_free()
func _exit_tree() -> void: if it == self: it = null
func _state(s: int) -> void: if s == Game.State.MENU and it == self: close()
func _notification(w: int) -> void: if w == NOTIFICATION_WM_CLOSE_REQUEST and it == self: store()

# ================================================================== a visit begins: the airport as it is today
func _started(cfg: Dictionary) -> void:
	if not cfg.get("endless", false) or not cfg.get("boss", false): return
	_look(); _fences(); crew.sync(true); desk = ""; _rate(); _tone.call_deferred()
func _tone() -> void: if it == self: _fences()      # the field and its runways are built after this signal by some
## What stands there and what not, asked once and kept: the traffic asks for every plane
func _look() -> void: _shut = Places.shut(co); _shut_pairs = Places.shut_runways(co)
static func shut_stands() -> Array: return it._shut if live() else []
static func shut_pairs() -> Array: return it._shut_pairs if live() else []
## The runways a plan may use: a runway that does not exist yet is replaced by the other one of the same direction
static func one(c: Dictionary) -> Dictionary:
	if not live() or it._shut_pairs.is_empty(): return c
	for k: String in ["arr", "dep"]: c[k] = c[k].map(func(r: String) -> String: return SWAP[r] if AirportField.SIDE[r] in it._shut_pairs else r)
	return c

const WHY := "Not open yet"
func _fences() -> void:
	var a := AirportSystems.it; if a == null or a.f == null: return
	for p: String in Airport.PAIRS:
		var want := p in _shut_pairs; var has := a.closed_by(p, "company")
		if want and not has: a.close_runway(p, "company", WHY); a.avoid_runway(p, "company")
		elif has and not want: a.open_runway(p, "company"); a.free_runway(p, "company"); Sim.set_runway_config(AIControllers.config_for(Sim.rwy_config.flow))
	for s: String in Airport.stands:
		if s in _shut: a.f.close_stand(s, WHY)
		elif a.f.stands.has(s) and a.f.stands[s].closed == WHY: a.f.close_stand(s, "")

func _company(what: String) -> void:
	if what in ["projects", "stage"]: _look(); _fences(); _rate()
	if what in ["staff"]: crew.sync(); _rate()
	changed.emit()
## The timetable follows the company: a new airline or a new controller is felt within minutes
func _rate() -> void:
	if Sim.traffic == null: return
	var on: int = Places.DESKS.filter(func(d: String) -> bool: return crew.who(d) != "center").size(); Sim.traffic.rate = Places.rate(co, on); var b := BossMode.brain; if b == null: return
	var k := clampf((Sim.traffic.rate - 14.0) / 40.0, 0.0, 1.0); b.lv.build = lerpf(330.0, 130.0, k); b.lv.peak = lerpf(210.0, 75.0, k); b.lv.many = lerpf(1.0, 3.0, k); b.upkeep.budget = roundf(lerpf(8.0, 30.0, k))

## One runway for everything: what lies on it stops the whole airport, and the money with it. So it happens less often than where there is a second one, and everybody who can clears it first.
const BLOCKS := ["drone", "long_landing", "debris", "intruder"]
static func single() -> bool: return live() and not shut_pairs().is_empty()
const LONG := ["skid", "gear_stuck"]      ## half an hour with crews, buses and investigators: they belong to an airport that can go on meanwhile. They begin with the second runway
static func seldom(k: String) -> float: return 1.0 if not single() else (0.0 if k in LONG else (0.3 if k in BLOCKS else 1.0))
static func rush() -> float: return 2.6 if single() and Airport.PAIRS.keys().all(func(p: String) -> bool: return Sim.closed_runways.has(p)) else 1.0

## Landings and take-offs wait for the morning when nobody pays for the night
static func demand(h: float, x: float) -> float:
	if not live(): return x
	return x if h >= Places.OPENS - 0.3 and h < Places.CLOSES - 0.4 or Places.open_at_night(it.co) else 0.0

# ================================================================== time
func _process(d: float) -> void:
	if co == null or Game.state != Game.State.SHIFT or not Game.free.active(): return
	_sec += d * Sim.time_scale; _store += d; _chair(d); chief.tick(d)
	if _sec < 1.0: return
	var s := _sec; _sec = 0.0; _second(s)
	if _store > 120.0: store()
func _second(s: float) -> void:
	_min += s; if _min >= 20.0: _min = 0.0; _rate()
	var d: Dictionary = co.s.bay; d["minutes"] = float(d.get("minutes", 0.0)) + s / 60.0
	guide.tick(s)
	for a: Aircraft in Sim.aircraft: if a.holding and a.phase in STANDS: a.tags.held_s = float(a.tags.get("held_s", 0.0)) + s
	if Game.free.day() > date_no(co): books(); co.people.refresh_pool(); Bus.toast.emit("Midnight. The books of today are closed: %s." % words_of(last), "good" if last.money.net >= 0 else "warn")
static func words_of(out: Dictionary) -> String: return "%s%s" % ["+" if out.money.net >= 0 else "-", preload("res://career/ledger.gd").money(absi(int(out.money.net)))]

# ================================================================== what a plane brings, and what goes wrong
func today() -> Dictionary: var d: Dictionary = co.s.bay; d.merge({"moves": [], "marks": {}, "news": [], "by": {}, "region": 0.0, "minutes": 0.0, "away": {"n": 0, "ok": 0, "money": 0}, "missed": [], "trouble": 0}); return d
func _phase(ac: Aircraft, old: int, now: int) -> void:
	if Game.state != Game.State.SHIFT or not Game.free.active(): return
	var land := now == Aircraft.Phase.LANDING_ROLL; if not land and not (now == Aircraft.Phase.CLIMB and old == Aircraft.Phase.TAKEOFF_ROLL): return
	if land and ac.tags.has("counted"): return
	if land: ac.tags.counted = true
	var d := today(); var m: Dictionary = co.Settle.movement(ac.callsign, ac.airline, ac.type, land, Sim.time - ac.sched_time, ac.pax, Sim.time, co.calendar.clock(Sim.hour)); var w := Places.worth(co, ac.type, land, m.late_s, ac.pax, float(ac.tags.get("held_s", 0.0)))
	d.moves.append(m); var t := "%s %s%s" % [ac.callsign, "landed" if land else "left", ", on time" if w.on_time else ", late"]; co.ledger.book(w.total, "fee", t, m.clock); crew.worked(ac, land); earned.emit(w.total, t, w.on_time); pop(w.total, t)
func pop(amount: int, text: String) -> void:
	var hud: Variant = Game.main.mods.get("hud") if Game.main != null and "mods" in Game.main else null
	if hud != null and "pops" in hud: hud.pops.push_front({"text": text, "points": amount, "t": 5.0, "money": true}); hud.pops = hud.pops.slice(0, 4)
	changed.emit()
## How money is written and said at the boss table: "3 thousand" in boss mode, the real sum here
static func price(k: float) -> String: return preload("res://career/ledger.gd").money(it.dollars(k)) if live() else "%d thousand" % int(k)
static func said(text: String) -> String:
	if not live(): return text
	var n := it.dollars(2.0); var w := "%s hundred" % ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"][clampi(roundi(n / 100.0), 1, 9)]; return text.replace("two thousand", w).replace("Two thousand", BossBrain.up(w))
const MARK := {"separation": "close", "wake": "close", "incursion": "bad", "go_around": "around"}
func _score(e: Dictionary) -> void:
	if not Game.free.active(): return
	var k: String = str(e.get("kind", "")); if float(e.get("points", 0)) < 0.0 and MARK.has(k): var m: Dictionary = today().marks; m[MARK[k]] = int(m.get(MARK[k], 0)) + 1
	var v: Dictionary = co.settle.value_of(e); if v.is_empty(): return
	if v.amount < 0: var n: int = co.ledger.charge(-int(v.amount), "fine", v.text); if n > 0: pop(-n, v.text)
	else: co.ledger.book(int(v.amount), "reward", v.text); pop(int(v.amount), v.text)
## The boss table counts in thousands (boss/day.gd). What one of them is for this company, with its own workshop a third less
const THOUSAND := 250.0
func dollars(k: float) -> int: return roundi(k * THOUSAND * (0.67 if co.growth.has("workshop") else 1.0) / 10.0) * 10
func spent(k: float, what: String) -> void:
	var n: int = co.ledger.charge(dollars(k), "trouble", what); today().trouble += n; if n > 0: pop(-n, what)

# ================================================================== the chair he sits in
## Whoever sits down at a desk has it: the one who was there says what is going on, gets up and stays near. When he has walked away, they take it again.
func _chair(d: float) -> void:
	var p: Node = Game.player; var b := BossMode.brain; if b == null or not is_instance_valid(p): return
	var at := String(p.seated.pos_id) if p.seated != null and is_instance_valid(p.seated) else ""; if not at in Places.DESKS: at = ""
	if at != "" and at != desk:
		_sat += d; if _sat < 0.35: return
		_sat = 0.0; if desk != "": _give()
		if not at in b.holding: b.take(at); desk = at
		if at in b.holding: Game.set_active_position(StringName(at))
		_rate(); changed.emit()
	elif at == "": _sat = 0.0
	if desk == "": return
	if not desk in b.holding: desk = ""; return                           # given back at the boss table
	_off = _off + d if at == "" and _far(p) else 0.0
	if _off > 2.5: _off = 0.0; _give(); _rate(); changed.emit()
func _far(p: Node) -> bool:
	var t: Transform3D = Game.tower.seat_transform(StringName(desk)); return p.global_position.distance_to(t.origin - Vector3(0, 1.6, 0)) > 2.6
func _give() -> void: var b := BossMode.brain; var d := desk; desk = ""; if d != "" and b != null and d in b.holding: b.give_back(d)
## Is he at the boss table himself?
static func at_table() -> bool:
	var p: Node = Game.player; if not is_instance_valid(p): return false
	if p.seated != null and is_instance_valid(p.seated): return p.seated.pos_id == &"BOSS"
	return String(p.focused_panel_id).begins_with("boss")

# ================================================================== the evening
## Closes the books of the company's day and turns the page. What the airport itself looks like does not change.
func books() -> Dictionary:
	crew.evening(); var d := today(); co.s.bay = {}; last = co.settle.big_day(d); last.trouble = int(d.trouble); co.s.bay = {}; today(); _look(); _fences(); crew.sync(); store(); day_closed.emit(last); changed.emit(); return last

## Somebody lies down on a bed. A company sleeps until the next morning, a free game only until an hour he may choose (the coat hook does that).
static func bed() -> void:
	if live(): it.lie_down()
	elif Game.free.active(): Game.set_paused(true); Game.free.going_home.emit()
	else: Bus.toast.emit("You are not tired yet.", "info")
func why_awake() -> String:
	var b := BossMode.brain; if b == null: return ""
	for i: Dictionary in b.incidents.list: if i.large: return "%s. Nobody sleeps now." % str(i.title)
	if Sim.aircraft.any(func(a: Aircraft) -> bool: return a.emergency != "" and not a.on_ground): return "Somebody is in trouble up there. Wait until they are down."
	return ""
func lie_down() -> void:
	if night != null and is_instance_valid(night): return
	var why := why_awake(); if why != "": Bus.toast.emit(why, "info"); return
	var now := Time.get_ticks_msec() / 1000.0; var h := Sim.hour
	if h >= MORNING and h < 19.0 and now - _sure > 12.0: _sure = now; Bus.toast.emit("It is only %s. %s Lie down again to sleep until tomorrow." % [UiKit.clock(h), "%s looks after everything then." % Manager.of(co).short if Places.manager(co) != "" else "Your people go on without you, and much of it is not done."], "info"); return
	_sure = -99.0; Audio.play_ui("click"); night = FirmNight.new().begin(self); Game.main.add_child(night)
func leaves() -> bool: return str(co.s.get("tomorrow", "")) == "small"
## In the dark: the hours he sleeps through. Returns the page for the diary. Afterwards it is morning, here or on the island.
func close_day() -> Dictionary:
	var h := Sim.hour; var b := BossMode.brain; if b != null: for s: String in b.holding.duplicate(): b.give_back(s)
	desk = ""; var out := {}
	if h >= MORNING - 1.0: Places.absent(co, today(), h, 24.0); out = books(); h = 0.0
	else: out = last
	Places.absent(co, today(), h, MORNING); co.people.refresh_pool(); out["left"] = 0; out["debt"] = co.bank.debt(); out["wake"] = "Press any key to wake up. It is %s." % co.calendar.date_text(); out["cash_after"] = co.s.cash; out["goal"] = Places.goal(co).done
	if leaves(): out["wake"] = "The evening boat is in. Press any key to wake up on the island."; return out
	var ahead := fposmod(MORNING - Sim.hour, 24.0); Game.free._leave(Game.free.collect(), ahead); store(); return out
## After the page, still in the dark when he goes over to the island
## The boat has brought him over in the night: he wakes in the bedroom of the tower, not at a desk
static var by_boat := false      ## he came in the night: nobody puts him into the chair at the boss table (boss/boss_mode.gd _sit)
func wake() -> void:
	for i in 6: await get_tree().process_frame
	by_boat = false
	if it != self or Game.main == null: return
	var fl: Node = Game.main.mods.get("floors"); if fl != null and Game.player != null: fl.wake()
	Audio.play_ui("sys_alarm")
func sail() -> void:
	Game.free.save_now(); Places.swap(co, "small"); co.s["tomorrow"] = ""; co.save(); var from := dir; Game.to_menu(); SmallMode.company(false, 0, from)
