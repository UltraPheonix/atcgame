class_name BossBrain
extends RefCounted
## The airport as its boss sees it. Pure simulation, see boss/API.md. BossMode makes a new one for every start and steps it with simulated time.

signal opened(i)
signal staged(i, old, new)
signal closed(i)
signal asked(d)
signal settled(d, option_id, by)
signal line(who, text, how)
signal written(who, text, how)            ## the same for what is not said aloud: it can be read in its channel
signal moved(person_id, from, to, travel_s)
signal rang(call)
signal hung_up(call_id, how)
signal changed(what)
signal event(e)
signal handed_over(station, person_id, text, to_boss)
signal handover(report)

const TICK := 0.5
## speed how fast things get worse, work how long a repair takes, patience s until a team acts alone, chain how surely one thing leads to the next, build/peak s between two new ones, many the number that is normal, most the number the airport can ever have
const LEVELS := {
	"easy": {"speed": 1.0, "patience": 110.0, "chain": 0.5, "build": 116.0, "peak": 76.0, "work": 1.15, "many": 2.5, "most": 9, "large": [32.0, 44.0], "deputy": true, "bogus": 0.0, "snag": 0.06, "hurt": 1.0},
	"normal": {"speed": 1.6, "patience": 150.0, "chain": 0.8, "build": 72.0, "peak": 43.0, "work": 1.5, "many": 4.0, "most": 15, "large": [16.0, 42.0], "deputy": false, "bogus": 0.30, "snag": 0.16, "hurt": 1.25},
	"company": {"speed": 1.0, "patience": 140.0, "chain": 0.6, "build": 300.0, "peak": 190.0, "work": 1.2, "many": 1.0, "most": 7, "large": [44.0, 80.0], "deputy": false, "bogus": 0.15, "snag": 0.10, "hurt": 1.0},      # the company beside him: build, peak and many grow with his airport (career/firm.gd, _rate)
	"hard": {"speed": 1.75, "patience": 170.0, "chain": 0.9, "build": 56.0, "peak": 33.0, "work": 1.6, "many": 6.5, "most": 18, "large": [12.0, 36.0], "deputy": false, "bogus": 0.38, "snag": 0.22, "hurt": 1.4},
}
const JOIN := {"controllers": 0.0, "technicians": 0.0, "airfield": 0.0, "fire": 180.0, "ramp": 330.0, "security": 480.0, "snow": 600.0, "liaison": 720.0}
const JOIN_SYS := {"Electricity": 0.0, "Runways": 0.0, "Cooling": 150.0, "Computers": 270.0, "Lights": 390.0, "Landing aids": 500.0, "Radio": 600.0, "Apron": 330.0, "Building": 700.0, "Weather": 780.0, "Safety": 840.0}
const STATIONS := {"DEL": ["Delivery", ["work_del", "talk_del"]], "GND": ["Ground", ["work_gnd", "talk_gnd"]], "TWR": ["Tower", ["work_twr", "talk_twr"]], "APP": ["Approach", ["work_app", "talk_app"]], "TECH": ["Technicians", ["sys_power", "sys_net"]], "FIELD": ["Airfield", ["airport", "lighting"]], "GATES": ["Gates", ["work_gnd", "ramp_map"]], "FIRE": ["Fire and rescue", ["emergency", "wall_field"]], "SNOW": ["Snow team", ["flow_field", "flow_wx"]]}
const LEADS := {"TECH": "olav", "FIELD": "ops1", "GATES": "ramp", "FIRE": "chief", "SNOW": "snow"}

var cfg := {}
var level := "normal"
var lv := {}
var rng := RandomNumberGenerator.new()   ## three rows of dice, all from the evening's number: this one for what happens to things and people,
var rng_next := RandomNumberGenerator.new()      ## this one for what comes next (boss/director.gd, hints that come true),
var rng_say := RandomNumberGenerator.new()       ## and this one for words only: another sentence never makes another evening
var time := 0.0
var with_cars := true
var with_radio := true
var w: BossWorld
var plants: BossPlants
var incidents: BossIncidents
var systems: BossSystems
var staff: BossStaff
var trust: BossTrust
var gates: BossGates
var runways: BossRunways
var upkeep: BossUpkeep
var phones: BossPhones
var ramp: BossRamp                       ## fuel, bags, cleaners: what a plane needs before it leaves
var talk: BossTalk                       ## what you and your people say to each other
var channels: BossChannels               ## the voice system: every channel, what was said there, what the boss says (boss/channels.gd)
var desk: BossDesk
var day: BossDay
var director: BossDirector
var voice: BossVoice
var lines: BossLines                     ## which words somebody uses (boss/lines.gd)
var after: BossAfter                     ## what stays of the closed incidents for the next hours
var lesson: BossLesson                   ## the first ten minutes
var ops: BossOps                         ## the large emergencies, played over ten to twenty-five minutes (boss/ops/)
var mute := false                        ## nobody speaks while an old evening is being laid out again
var bot: BossBots
var book := BossBook.new()               ## what people said is so, and what somebody said will happen (boss/book.gd)
var clerk: BossClerk                     ## writes the incidents into it, and keeps what the screens show beside them (boss/clerk.gd)
var decisions: Array = []
var door: BossDoor                       ## who may ask now, and who waits for a quieter moment
var holding: Array = []
var events: Array = []
var cost_ms := 0.0                       ## smoothed cost of one simulated 0.1 s
var _left := 0.0
var _sec := 0.0
var _five := 0.0
var _ten := 0.0
var _min := 60.0
var _look := false                       ## the machines have to be looked at, see tick()
var _later: Array = []
var _dec := 1
var _dirty := {}
var _fx := {}
var _hands := false
var _mending := 0

func _init(c := {}, world := {}) -> void:
	cfg = c; level = String(c.get("boss_level", "normal")); lv = LEVELS.get(level, LEVELS.normal).duplicate(); rng.seed = hash("boss") + int(c.get("seed", 1)); rng_next.seed = hash("director") + int(c.get("seed", 1)); rng_say.seed = hash("words") + int(c.get("seed", 1))
	voice = BossVoice.new(self); after = BossAfter.new(self); w = BossWorld.new(self); w.attach(world); plants = BossPlants.new(self); upkeep = BossUpkeep.new(self); day = BossDay.new(self); staff = BossStaff.new(self); trust = BossTrust.new(self); incidents = BossIncidents.new(self); systems = BossSystems.new(self)
	lines = BossLines.new(self)
	gates = BossGates.new(self); runways = BossRunways.new(self); ramp = BossRamp.new(self); talk = BossTalk.new(self); phones = BossPhones.new(self); desk = BossDesk.new(self); director = BossDirector.new(self); lesson = BossLesson.new(self); channels = BossChannels.new(self)
	ops = BossOps.new(self); clerk = BossClerk.new(self); door = BossDoor.new(self)
	if c.get("boss_minds", true): incidents.minds = BossMinds.new(self)
	if c.get("boss_causes", true): incidents.found = BossFound.new(self); incidents.spare = BossSpare.new(self); upkeep.window = BossWindow.new(self)
	if c.get("boss_save", true): load_saved()
	if c.has("boss_bot"): bot = BossBots.new(self, String(c.boss_bot))
	gates.plan(); w.desk_count(); gates.refresh()
func release() -> void:
	save(); channels.release(); ops.release(); ramp.release(); talk.release(); gates.release(); w.release()
	for x in [incidents.real, incidents, systems, staff, trust, gates, runways, upkeep, phones, desk, day, director, plants, bot, voice, after, lesson, ramp, talk, ops, channels, clerk, door]: if x != null: x.b = null
	incidents.real.w = null; if incidents.minds != null: incidents.minds.release()
	for o: Object in [incidents.found, incidents.spare, upkeep.window]: if o != null: o.b = null
	incidents.found = null; incidents.spare = null; upkeep.window = null; incidents.minds = null; _later.clear(); decisions.clear(); incidents.list.clear(); incidents.done.clear(); incidents.by_id.clear(); upkeep.debts.clear()
	for id in staff.p: staff.p[id].then = Callable(); staff.p[id].task = {}; staff.p[id].queue = []
	lines.release()

# ------------------------------------------------------------------ time
func step(dt: float) -> void:
	_left += dt; if _left < TICK: return
	var t0 := Time.get_ticks_usec(); var d := _left; _left = 0.0; tick(d); cost_ms = lerpf(cost_ms, (Time.get_ticks_usec() - t0) / 1000.0 * 0.1 / d, 0.02)
func tick(dt: float) -> void:
	time += dt; _sec += dt; _five += dt; _ten += dt; _min -= dt; _fx.clear(); book.tick(time)
	for x in _later.duplicate(): if time >= x.t: _later.erase(x); x.f.call()
	channels.tick(dt); staff.tick(dt); incidents.tick(dt); if incidents.minds != null: incidents.minds.tick(dt)
	if incidents.found != null: incidents.found.tick(dt)
	ops.tick(dt); after.tick(dt); upkeep.work(dt); _fx.clear(); if _mending != 0: _mend(dt)
	var second := _sec >= 1.0; var five := _five >= 5.0
	if second:
		var s := _sec; _sec = 0.0; clerk.tick(s); w.quiet(); w.desk_count(); w.flow(s); runways.tick(s); ramp.tick(s); talk.tick(s); day.tick(s); phones.tick(s); _ask(s); director.tick(s); if incidents.spare != null: incidents.spare.play()
		lesson.tick(s); if bot != null: bot.tick(s)
	if five: gates.tick(_five); upkeep.tick(_five); plants.step(_five); director.watch(); _five = 0.0; gates.plan()
	if _ten >= 10.0: _ten = 0.0; _look = true; gates.refresh()
	# One tick is one picture, and the look at all machines on top of everything else made the longest one of the evening. It only writes down how they are, for the curves and the arrows, and nobody
	# decides by that: so it waits for a tick without the work of the second and of the 5 seconds. In fast time a tick is a second or more, and it is done at once.
	if _look and (dt >= 1.0 or not second and not five): _look = false; systems.sample()
	if _min <= 0.0: _min += 60.0; incidents.minute(); day.minute(); staff.minute(); touch("figures")
	for what in _dirty: changed.emit(what)
	_dirty.clear(); lines.tick()
func touch(what: String) -> void: _dirty[what] = true
func later_do(s: float, f: Callable) -> void: _later.append({"t": time + s, "f": f})
## The same list in another order, by the evening's own dice. shuffle() of an Array takes dice of its own: the evening could not be played twice
func mixed(l: Array, dice := rng) -> Array:
	var o := l.duplicate()
	for n in range(o.size() - 1, 0, -1): var k := dice.randi() % (n + 1); var x: Variant = o[n]; o[n] = o[k]; o[k] = x
	return o

# ------------------------------------------------------------------ words
func yes(text: String, who := "") -> Dictionary:
	if who != "": text = say(who, text)
	return {"ok": true, "text": text}
func no(text: String, who := "") -> Dictionary:
	if who != "": text = say(who, text)
	return {"ok": false, "text": text}
func ask_sure(text: String, who := "") -> Dictionary:
	if who != "": text = say(who, text)
	return {"ok": false, "sure": true, "text": text}
## Gives back what was really said: boss/lines.gd finds other words for what was heard before, and "" is nothing at all
func say(who: String, text: String, how := "radio") -> String:
	if mute: return text
	var l := lines.through(who, text, how); if l.on: line.emit(who, l.text, how)
	elif l.get("written", false) and not mute: written.emit(who, l.text, how)
	return l.text
## Only in his channel and in the talk with him: worth knowing, and no reason to interrupt anybody
func write(who: String, text: String, how := "radio") -> void:
	if mute or text == "": return
	if staff.p.has(who): talk._note(who, false, text)
	written.emit(who, text, how)
func happened(kind: String, text: String, place := "", lvl := "info", incident := 0) -> void:
	var e := {"t": time, "kind": kind, "text": text, "place": place, "pos": place_pos(place), "ref": {}, "incident": incident, "level": lvl}; events.append(e); if events.size() > 300: events.pop_front()
	event.emit(e)
static func span(s: float) -> String:
	if s < 45.0: return "half a minute"
	var m := roundi(s / 60.0); return "one minute" if m <= 1 else ("%s minutes" % (["two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"][m - 2] if m <= 10 else str(m)))
## For the glass: "4 min"
static func mins(s: float) -> String: return "%d min" % maxi(1, roundi(s / 60.0))
## The same with a capital, for the start of a sentence
static func up(t: String) -> String: return t.left(1).to_upper() + t.substr(1)
## The beginning of a sentence in the middle of another one. Names stay as they are
const NAMES := ["Ops 1", "Ops one", "Center", "Bay Center", "Halden", "Walter", "Ingrid", "Samuel", "Noor", "Elif", "Jonas", "Bea", "Olav", "Marta", "Pavel", "Karim", "Rosa", "Tomas", "Una", "Gustav", "Grace", "I "]
static func low(t: String) -> String:
	if t.length() < 2 or t[1] == t[1].to_upper() and t[1] != " " and t[1] != "'" or t.begins_with("I'"): return t
	return t if NAMES.any(func(n: String) -> bool: return t.begins_with(n) and (n.ends_with(" ") or t.length() == n.length() or t[n.length()].to_lower() == t[n.length()].to_upper())) else t[0].to_lower() + t.substr(1)
func clock(t: float) -> String:
	var h: float = Sim.clock_at(Sim.time + t - time) if Sim.has_method("clock_at") else fposmod(Sim.hour + (t - time) / 3600.0, 24.0); var m := int(h * 60.0 + 0.001); return "%02d:%02d" % [m / 60, m % 60]
func tower() -> String: var s: String = staff.seat.get("TWR", ""); return s if staff.p.has(s) else "liaison"
func place_name(p: String) -> String: return w.place_name(p)
func place_pos(p: String) -> Vector3: return BossWorld.pos(p)

# ------------------------------------------------------------------ what the open incidents do to the airport
func fx_of(i: Dictionary) -> Array:
	var o: Array = i._fx.duplicate(); var f: Dictionary = i._k.get("fx", {}); if i._hold <= 0.15: return o
	for s in range(i.stage, -1, -1): if f.has(s): o += f[s]; break
	return o
func fx_on(what: String) -> bool:
	if _fx.is_empty():
		_fx["."] = true
		for i in incidents.list: for v in fx_of(i): _fx[v] = true
		for v in after.fx(): _fx[v] = true
	return _fx.has(what)
func fx_none(what: String) -> bool: return not fx_on(what)
func fx_rate() -> float:
	fx_on("."); var r := 99.0; for v in _fx: if v.begins_with("rate:"): r = minf(r, float(v.substr(5)))
	return r
## Has this team, and this system, reported yet? (first evening)
func reports(team: String, sys: String) -> bool:
	if _hands or not cfg.get("boss_first", false): return true
	return time >= JOIN.get(team, 0.0) and (sys == "" or not BossSystems.S.has(sys) or time >= JOIN_SYS.get(BossSystems.S[sys][2], 0.0))
func reporting() -> Dictionary:
	var n := INF; for t in JOIN: if JOIN[t] > time: n = minf(n, JOIN[t])
	return {"teams": JOIN.keys().filter(func(t): return reports(t, "")), "systems": BossSystems.S.keys().filter(func(s): return reports("controllers", s)), "next_t": n if n < INF and not _hands and cfg.get("boss_first", false) else -1.0}
func all_hands() -> Dictionary: _hands = true; return yes("Everybody reports to you now.", "liaison")

# ------------------------------------------------------------------ questions that are no incident
func ask(d: Dictionary) -> void:
	door.knock(d)
## Is there room for one more question now? Whoever asks for the boss without having been asked looks here first (boss/door.gd)
func may_ask(small := false) -> bool: return door.may(small)
func decision(id: int) -> Dictionary:
	for d in decisions: if d.id == id: return d
	return {}
func answer(id: int, option: String, by := "boss") -> Dictionary:
	var d := decision(id); if d.is_empty(): return no("That's settled.")
	decisions.erase(d); if by == "boss": incidents._given += 1
	return yes(_does(d, option, by) + ".")
func _does(d: Dictionary, option: String, by: String) -> String:
	for e in d.effects:
		if e[0] != option: continue
		if e[3] is Callable: e[3].call()
		elif not door.effect(e[3]): phones.effect(e[3])
	if d.kind == "break" and option == "no" and incidents.minds != null: incidents.minds.remember(d.who, {"what": "refused"})
	settled.emit(d, option, by); touch("incidents"); var l := ""; for o in d.options: if o.id == option: l = o.label
	return l
## Nobody has answered: they do what they would have done without him
func settle_alone(d: Dictionary) -> void: _does(d, d.options[-1].id if d.kind != "break" else "yes", "team")
func _ask(_dt: float) -> void:
	for d in decisions.duplicate(): if time - d.t > d.waits: decisions.erase(d); settle_alone(d)
	door.tick(); if int(time) % 45 != 0: return
	for p in staff.p:
		var x: Dictionary = staff.p[p]; if x.tired < 72.0 or x.desk == "" or x.ill or time - x.get("asked", -999.0) < 900.0 or talk.waiting.has(p) or incidents.minds != null and incidents.minds.waits(p, "break"): continue
		var d := door.tired(p); if d.is_empty(): continue
		x.asked = time; ask(d); return

# ------------------------------------------------------------------ taking over
func stations() -> Array: return STATIONS.keys().map(func(s): return {"id": s, "name": STATIONS[s][0], "who": staff.seat.get(s, LEADS.get(s, "")), "panels": STATIONS[s][1], "ok": not s in holding, "why": "" if not s in holding else "You have it already", "boss": s in holding})
func take(s: String, _sure := false) -> Dictionary:
	if not STATIONS.has(s) or s in holding: return no("You have it already.")
	holding.append(s); var t := "It's yours. We'll do what you say, and nothing else."; var who: String = LEADS.get(s, "")
	if staff.seat.has(s):
		who = staff.seat[s]; t = w.desk_words(s); if staff.p.has(who): staff.p[who].desk = ""; staff.p[who].place = "beside:" + s; staff.p[who].state = "free"; staff.p[who].since = time + 1e6
		staff.seat[s] = "boss"; w.desk_empty(s, false); Game.set_staffing(StringName(s), "PLAYER")
	handed_over.emit(s, who, t, true); say(who, t, "desk"); touch("staff"); return {"ok": true, "text": t}
func give_back(s := "", _sure := false) -> Dictionary:
	if s == "":
		var last := "Thank you."; for q in holding.duplicate(): last = give_back(q).text
		return {"ok": true, "text": last}
	if not s in holding: return no("That one isn't yours to decide.")
	holding.erase(s); var who: String = LEADS.get(s, ""); var t := "Thanks. We'll take it from here."; if s == "TECH": _mending = 0
	if staff.seat.has(s):
		Game.set_staffing(StringName(s), "AI"); for id in staff.p: if staff.p[id].place == "beside:" + s: who = id
		if who == "": var r := staff.reserves(s).filter(func(c): return c.desk == ""); who = r[0].id if not r.is_empty() else ""
		staff.seat[s] = ""
		if who != "": staff._sit(who, s)
		else: w.desk_empty(s, true)
		var q := w.desk_queue(s); t = "I've got it back. %s." % ("Nobody's waiting" if q.waiting == 0 else "%d of them are waiting for an answer" % q.waiting if q.waiting > 1 else "One of them is waiting for an answer")
	handed_over.emit(s, who, t, false); say(who, t, "desk"); touch("staff"); return {"ok": true, "text": t}
## At the technicians' station you put your own hands to it
func mend(id: int) -> Dictionary:
	if not "TECH" in holding: return no("Take the station first.")
	_mending = id; return yes("You take the tools.")
func _mend(dt: float) -> void:
	var i := incidents.get_one(_mending); if i.is_empty() or i.state == "closed": _mending = 0; return
	if incidents.hidden(i): i._needs[0].left -= dt; if i._needs[0].left <= 0.0: incidents.found.looked(i.id, "boss")
	else: for n in i._needs.size(): var d: Dictionary = i._needs[n]; if not d.done and d.role in ["tech", "electric"]: d.left -= dt * 1.1; i.owner = "boss"; if d.left <= 0.0: incidents._need_done(i, n)
	return

# ------------------------------------------------------------------ the bar on top, and the next hours
## Of all that the three things the bar over the desk shows and has to ask for (boss/panels/bar.gd)
func bar_right() -> Dictionary:
	var src: String = w.bld.source() if w.bld != null else "mains"; return {"engines": w.f.trucks_ready() if w.f != null else 3, "power": {"mains": "City power", "gen": "Generator 1", "gen2": "Generator 2", "battery": "Batteries", "ups": "Batteries"}.get(src, "Nothing"), "dark": src != "mains" and not src.begins_with("gen")}
func bar() -> Dictionary:
	var c := incidents.counts(); var g := gates.free_stands("terminal"); var a := w.f; var d := w.bld; var bad := systems.worst(1); var rw := {}; var f := day.forecast(2.0); var now: Dictionary = f[0]; var news := ""
	for p in Airport.PAIRS: var shut: bool = Sim.closed_runways.has(p); var q := a.worst(p) if a != null else 6; rw[p] = {"name": p, "state": "bad" if shut or q <= 1 else ("watch" if q < 4 else "good"), "text": "Closed" if shut else ("Braking %s" % AirportField.BRAKING[q] if q < 5 else "Open")}
	for x in f: if x.words != now.words: news = "%s from %s" % [x.words, x.clock]; break
	var src: String = d.source() if d != null else "mains"; var top: Dictionary = incidents.list[0] if not incidents.list.is_empty() else {}; var trucks := a.trucks_ready() if a != null else 3
	return {"clock": clock(time), "landings": Sim.landed, "rate": runways.rate, "late": after.late().size(), "in_air": Sim.aircraft.filter(func(x): return not x.on_ground).size(), "gates_free": g.free, "gates": g.of, "tired": staff.p.values().filter(func(x): return x.tired > 70.0).size(), "open": c.open, "danger": c.danger, "calls": phones._wait.size(), "runways": rw,
		"fire": {"category": a.fire_category() if a != null else 9, "engines": trucks, "state": "good" if trucks == 3 else ("watch" if trucks == 2 else "bad")}, "power": {"text": {"mains": "City power", "gen": "Generator 1", "gen2": "Generator 2", "battery": "Batteries", "ups": "Batteries"}.get(src, "Nothing"), "state": "good" if src == "mains" else ("watch" if src.begins_with("gen") else "bad")}, "machines": {"text": "All running" if bad.is_empty() else "%s: %s" % [bad[0].name, bad[0].text], "state": "good" if bad.is_empty() else bad[0].state},
		"weather": {"now": "%s, %d knots" % [now.words, int(now.wind_kt)], "text": news if news != "" else "It stays like this", "state": "good" if news == "" else "watch"}, "money": {"spent": upkeep.spent, "budget": upkeep.budget}, "worst": {} if top.is_empty() else {"incident": top.id, "text": top.title}}
func today(hours := 3.0) -> Array:
	var o := []; var end := time + hours * 3600.0; var add := func(t: float, kind: String, text: String, st: String, ref := {}, mv := false): if t <= end: o.append({"t": t, "clock": clock(t), "kind": kind, "text": text, "state": st, "ref": ref, "movable": mv})
	var was := ""
	for x in day.forecast(hours):
		if x.words != was and was != "": add.call(x.t, "weather", x.words, "next")
		was = x.words
	for s in upkeep.slots: if s.state != "off": add.call(s.t0, "slot", s.name, {"planned": "at risk" if s.late else "next", "walking": "now", "working": "now", "done": "done"}[s.state], {"slot": s.id}, s.state == "planned")
	for c in gates.clashes(int(hours * 60.0)): add.call(c.t, "gate", "Two planes for %s" % c.stand, "at risk", {"stand": c.stand})
	for x in upkeep.coming: add.call(x.t, "part", "%s arrive" % BossUpkeep.PART[x.part][0], "next")
	var tt := runways.turn_time(); if tt > 0.0: add.call(tt, "runway", "The wind turns", "next")
	for p in runways.until: if runways.until[p] > time: add.call(runways.until[p], "runway", "Runway %s opens" % p, "next")
	for e in events: if e.kind in ["incident", "closed"] and e.t > time - 1800.0: add.call(e.t, "incident", e.text, "done", {"incident": e.incident})
	o.sort_custom(func(l, r): return l.t < r.t); return o

# ------------------------------------------------------------------ what stays from day to day
const FILE := "user://boss_airport.json"
func save() -> void:
	if not cfg.get("boss_save", true): return
	var d := {"v": 1, "day": day.number, "cond": upkeep.cond, "stock": upkeep.stock, "spent": upkeep.spent, "trust": phones.trust, "rights": trust.on, "notes": upkeep.notes.map(func(n): return {"t": 0.0, "sys": n.get("sys", ""), "text": n.text}), "debts": upkeep.debts.map(func(x): return {"sys": x.sys, "text": x.text}), "people": {}, "figures": day.fig}
	for id in staff.p: if not staff.p[id].extra: d.people[id] = {"skill": staff.p[id].skill, "bond": staff.p[id].bond, "mood": staff.p[id].mood}
	var f := FileAccess.open(FILE, FileAccess.WRITE); if f != null: f.store_string(JSON.stringify(d))
func load_saved() -> void:
	if not FileAccess.file_exists(FILE): return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)); if not d is Dictionary or int(d.get("v", 0)) != 1: return
	day.number = int(d.day) + 1; upkeep.spent = 0.0
	for m in d.cond: if upkeep.cond.has(m): upkeep.cond[m] = float(d.cond[m])
	for p in d.stock: if upkeep.stock.has(p): upkeep.stock[p] = int(d.stock[p])
	for k in d.trust: phones.trust[k] = float(d.trust[k])
	for r in d.rights: if trust.on.has(r): trust.on[r] = bool(d.rights[r])
	for n in d.notes: upkeep.notes.append({"t": 0.0, "sys": n.sys, "text": n.text})
	for x in d.debts: if upkeep.cond.has(x.sys): upkeep.cond[x.sys] = minf(upkeep.cond[x.sys], 26.0)      # patched yesterday, still not repaired
	for id in d.people: if staff.p.has(id): for k in ["skill", "bond", "mood"]: staff.p[id][k] = float(d.people[id][k])
