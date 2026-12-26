class_name AirportSystems
extends Node3D
## Lets the airport act on the traffic: owns the AirportField of the shift, feeds it weather and movements, and turns its state into longer
## landing rolls, go-arounds, late departures, radio calls, points and alerts. Loaded by core/main.gd as module "field".
##
##   Game.field               the airport (field/field.gd): a new one every shift, stepped once per simulated second
##   trouble.trigger(kind)    starts something going wrong, see field/trouble.gd
##   say_to_player(text, kind)   one short message; the same words are not repeated within a minute
##   questions                what somebody waits for: [{id, text, note, yes, no, t, urgent}]; answer(id, true | false); signal asked / answered
##   prompt_here = false      set by a screen that shows the questions itself, so that the small prompt over the view stays away
##   record                   every fact of the shift, never cut: [{t, hour, who, text}] (Game.field.journal keeps the last 200)
##   advance(seconds)         simulated time by hand, for tests: call it after Sim.step()
##   AirportSystems.objection(ac, cmd)   why this crew will not do that now, "" when it will

signal rebuilt(field)
signal asked(question)
signal answered(question, yes)

const P := Aircraft.Phase
const SETTLE := 420                     ## s of weather the runways have already seen when the shift begins

static var it: AirportSystems = null

var f: AirportField
var cfg := {}
var trouble: FieldTrouble
var surface: LinkSurface                ## braking, crosswind, reports from crews
var aids: LinkAids                      ## landing beams, visibility, wind shear, holding and diverting
var teams: LinkTeams                    ## Ops 1 and the others on the radio and on the runway
var ramp: LinkRamp                      ## fuel, bags, jet bridges, ice on wings, fire cover
var wild: LinkWild                      ## birds and drones
var staff: LinkStaff                    ## the people who react when the player does not
var points: LinkPoints
var parts: Array = []
var hazards := false                    ## may anything go wrong by itself? (not in lessons)
var questions: Array = []
var record: Array = []
var said: Array = []                    ## [{t, text, kind}] what the player was told
var prompt_here := true
var cost_ms := 0.0
var rng := RandomNumberGenerator.new()
var _sim_t := 0.0
var _left := 0.0
var _why := {}                          ## runway pair -> {key: reason}: runways closed from here
var _mine := {}                         ## runway pair -> the reason written into Sim
var _mine_ai := {}                      ## the same for the AI controllers
var _away := {}                         ## runway pair -> {key: true}: traffic uses the other runway
var _config_set := {}
var _seen_j := 0
var _powered := true
var _cut_tower := false
var _told := {}
var _next_q := 1
var _execute: Callable
var _prompt: CanvasLayer

func _ready() -> void:
	name = "Field"; it = self
	surface = LinkSurface.new(self); aids = LinkAids.new(self); teams = LinkTeams.new(self); ramp = LinkRamp.new(self); wild = LinkWild.new(self); staff = LinkStaff.new(self); points = LinkPoints.new(self)
	trouble = FieldTrouble.new(self); parts = [surface, aids, teams, ramp, wild, staff, points, trouble]
	Bus.shift_started.connect(rebuild)
	Bus.game_state_changed.connect(func(s): if s == Game.State.MENU: rebuild({}))
	Bus.phase_changed.connect(_on_phase); Bus.aircraft_removed.connect(_on_removed); Bus.command_executed.connect(_on_command); Bus.thunder.connect(func(p): if Game.state == Game.State.SHIFT: trouble.on_thunder(p))
	_execute = Radio.execute
	Radio.execute = func(ac: Aircraft, cmd: Dictionary) -> Variant:      # a crew decides for itself before it does what it is told
		var no := AirportSystems.objection(ac, cmd)
		if no == "": return _execute.call(ac, cmd)
		Bus.command_rejected.emit(ac, cmd, no); return {"ok": false, "reason": no}
	if DisplayServer.get_name() != "headless": _prompt = LinkPrompt.new(); _prompt.sys = self; add_child(_prompt)
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://field/world/field_world.gd"): add_child(load("res://field/world/field_world.gd").new())      # what all this looks and sounds like outside
	if Game.tower != null and ResourceLoader.exists("res://field/desk/desk.gd"): add_child(load("res://field/desk/desk.gd").new())      # the fifth working place, at the east window
	rebuild(Game.config)

func _exit_tree() -> void:
	if _execute.is_valid(): Radio.execute = _execute
	for p in _why.keys(): for k in _why[p].keys(): open_runway(p, k)
	if Game.field == f: Game.field = null
	if it == self: it = null

# ------------------------------------------------------------------ a fresh airport for every shift
func rebuild(c := {}) -> void:
	if f != null: f.line.disconnect(_on_line); f.changed.disconnect(_on_changed)
	cfg = c; hazards = bool(c.get("events", false)) and str(c.get("tutorial", "")) == "" and not c.get("attract", false)
	rng.seed = hash("link") + int(c.get("seed", 1))
	_why.clear(); _mine.clear(); _mine_ai.clear(); _away.clear(); _config_set = {}; questions.clear(); record.clear(); said.clear(); _told.clear(); _left = 0.0; _seen_j = 0; _cut_tower = false; _sim_t = Sim.time
	f = AirportField.new(int(c.get("seed", 1)), Airport.stands.keys())
	_feed(); f._follow_runways(true)
	for p in AirportField.PAIRS: for s in f.surface[p]: s.temp = f.temp_c
	if c.has("seed"): for i in SETTLE: f._surfaces(1.0)                      # rain that began before the shift has already wet the runways
	for p in AirportField.PAIRS:                                             # the crew before you left things in order
		for s in f.surface[p]: s.snow = minf(s.snow, 1.0); s.ice = 0.0
		f.reported[p] = {"codes": range(3).map(func(i): return f.code(p, i)), "t": 0.0, "by": "Ops 1", "text": f.surface_text(p, 1)}
	for e in AirportField.ENDS: f.ils[e].check = 0.0; f.wind[e].dir = f.wind_dir; f.wind[e].kt = f.wind_kt
	f.low_vis = f.rvr_ft < 3000.0; f.bird_level = 0.2
	f.journal.clear(); f.alarms.clear()
	f.line.connect(_on_line); f.changed.connect(_on_changed); Game.field = f; _powered = f.has_power()
	for x in parts: x.reset(c)
	rebuilt.emit(f)

# ------------------------------------------------------------------ time
func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec(); var d := Sim.time - _sim_t; _sim_t = Sim.time
	if d > 0.0 and Game.state == Game.State.SHIFT: advance(d)
	cost_ms = lerpf(cost_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.02)

func advance(seconds: float) -> void:
	_sim_t = Sim.time; _left += seconds
	surface.fast(seconds); aids.fast(seconds)
	while _left >= 0.9999:
		_left -= 1.0; _feed(); f.step(1.0)
		for x in parts: x.second()
		_closures(); _supply(); _copy_journal()

func _feed() -> void:
	var wx: WeatherState = Sim.wx
	f.hour = Sim.hour; f.temp_c = wx.temp_c; f.dew_c = wx.dew_c; f.thunder = wx.thunder
	f.rain = wx.precip_rate if wx.precip == "rain" else 0.0; f.snow = wx.precip_rate if wx.precip == "snow" else 0.0
	f.wind_dir = wx.wind_dir; f.wind_kt = wx.wind_kt; f.gust_kt = wx.gust_kt; f.rvr_ft = wx.rvr_ft; f.vis_sm = wx.vis_sm; f.ceiling_ft = snappedf(wx.ceiling_ft, 10.0)
	# the beam of an end is switched over only when nobody is flying down the other one any more
	var arr := []
	for e in Sim.rwy_config.arr:
		var o: String = AirportField.OTHER[e]
		arr.append(o if Sim.aircraft.any(func(a): return a.approach_runway == o and not a.on_ground) else e)
	f.active = {"arr": arr, "dep": Sim.rwy_config.dep.duplicate()}

func _on_phase(ac: Aircraft, old, now) -> void:
	if f == null or Game.state == Game.State.MENU: return
	for x in [surface, aids, ramp, wild, points]: x.phase(ac, old, now)

func _on_command(ac: Aircraft, cmd: Dictionary) -> void:
	if f != null: points.command(ac, cmd); aids.command(ac, cmd)

func _on_removed(ac: Aircraft) -> void:
	if f == null: return
	f.forget_aircraft(ac.id)
	for x in [surface, aids, ramp, wild]: x.forget(ac)

# ------------------------------------------------------------------ talking
func say_to_player(text: String, kind := "info") -> void:
	if text == "" or Sim.time - float(_told.get(text, -99.0)) < 60.0: return
	_told[text] = Sim.time; said.append({"t": Sim.time, "text": text, "kind": kind})
	if Game.state == Game.State.SHIFT: Bus.toast.emit(text, kind)

## A fact for the investigation. Also shows in Game.field.journal.
func note(who: String, text: String) -> void: f._note(who, text)

func _on_line(who: String, text: String, _urgent: bool) -> void: f._note(who, text)

## The field keeps 200 lines; the investigation wants all of them.
func _copy_journal() -> void:
	if f.journal.is_empty(): return
	var i := f.journal.size() - 1; var fresh := []
	while i >= 0 and f.journal[i].t > float(record[-1].t if not record.is_empty() else -1.0): fresh.push_front(f.journal[i]); i -= 1
	while i >= 0 and not record.is_empty() and not record.slice(-30).has(f.journal[i]) and f.journal[i].t == record[-1].t: fresh.push_front(f.journal[i]); i -= 1
	record.append_array(fresh)

func _on_changed(what: String) -> void:
	if what != "alarm": return
	for id in f.alarms:
		var a: Dictionary = f.alarms[id]; if a.level != "warning" and id != "low_vis" or _told.get("alarm " + id, -999.0) > Sim.time - 240.0: continue
		_told["alarm " + id] = Sim.time
		if id.begins_with("fault_"): say_to_player("%s. %s." % [a.text, f.fault_help(id.trim_prefix("fault_"))], "warn")
		elif id.begins_with("grip_"): say_to_player("%s. Tell crews, or send a team." % a.text, "warn")
		elif id == "low_vis": say_to_player("Fog is near the limit. Switch on low visibility procedures so that landings can go on.", "warn")
		else: say_to_player(a.text + ".", "warn")

# ------------------------------------------------------------------ somebody waits for an answer
func ask(text: String, note_ := "", yes := "Yes", no := "Not now", done := Callable(), urgent := false) -> int:
	var q := {"id": _next_q, "text": text, "note": note_, "yes": yes, "no": no, "t": Sim.time, "done": done, "urgent": urgent}
	_next_q += 1; questions.append(q); asked.emit(q); return q.id

func answer(id: int, yes: bool) -> bool:
	for q in questions:
		if q.id != id: continue
		questions.erase(q); answered.emit(q, yes)
		if q.done.is_valid(): q.done.call(yes)
		return true
	return false

func withdraw(id: int) -> void:
	for q in questions.duplicate(): if q.id == id: questions.erase(q); answered.emit(q, false)

# ------------------------------------------------------------------ closing runways, without touching what others closed
## firm = false: no landing or takeoff clearance, but arrivals keep coming (a car that will be off again in time). firm = true: they are sent around.
func close_runway(pair: String, key: String, why: String, firm := true) -> void: _why.get_or_add(pair, {})[key] = [why, firm]; _closures()
func open_runway(pair: String, key: String) -> void:
	if _why.has(pair): _why[pair].erase(key)
	_closures()
func closed_by(pair: String, key: String) -> bool: return _why.get(pair, {}).has(key)
## Closed by somebody else: an event, the career, an accident.
func closed_elsewhere(pair: String) -> bool: return Sim.closed_runways.has(pair) and Sim.closed_runways[pair] != _mine.get(pair, "")

## Closed for landings, not only taken by a car for a moment.
func firmly_closed(pair: String) -> bool: return closed_elsewhere(pair) or _why.get(pair, {}).values().any(func(x): return x[1])

func _closures() -> void:
	var ai: Variant = Sim.modules.get("ai_controllers")
	for p in AirportField.PAIRS:
		var all: Array = _why.get(p, {}).values(); var firm := all.filter(func(x): return x[1])
		_write(Sim.closed_runways, p, "" if all.is_empty() else (firm[0][0] if not firm.is_empty() else all[0][0]), _mine)
		if ai != null: _write(ai.closed, p, "" if firm.is_empty() else firm[0][0], _mine_ai)

func _write(d: Dictionary, p: String, want: String, own: Dictionary) -> void:
	if want != "" and (not d.has(p) or d[p] == own.get(p, "")): d[p] = want; own[p] = want
	elif want == "" and own.has(p):
		if d.get(p, "") == own[p]: d.erase(p)
		own.erase(p)

# ------------------------------------------------------------------ one runway for everything, while the other one is needed for work or danger
## Only when nobody plays Tower: a player changes the runways himself. free_runway() gives it back.
func avoid_runway(pair: String, key: String) -> void: _away.get_or_add(pair, {})[key] = true; _use_runways()
func free_runway(pair: String, key: String) -> void:
	if _away.has(pair) and _away[pair].erase(key): _use_runways()
func avoiding(pair: String) -> bool: return not _away.get(pair, {}).is_empty()

func _use_runways() -> void:
	if tower_is_player(): return
	var base: Dictionary = AIControllers.config_for(Sim.rwy_config.flow); var c := base.duplicate(true)
	if not avoiding(AirportField.PAIRS[0]) or not avoiding(AirportField.PAIRS[1]):
		for p in AirportField.PAIRS:
			if not avoiding(p): continue
			var swap := {"27R": "27L", "27L": "27R", "09L": "09R", "09R": "09L"}
			for k in ["arr", "dep"]: c[k] = c[k].map(func(r): return swap[r] if AirportField.SIDE[r] == p else r)
	if c.arr == Sim.rwy_config.arr and c.dep == Sim.rwy_config.dep: return
	if c == base and Sim.rwy_config != _config_set: return                   # somebody else has changed the runways meanwhile
	note("ops", "Runways in use: landing %s, departing %s" % [", ".join(PackedStringArray(c.arr)), ", ".join(PackedStringArray(c.dep))])
	Sim.set_runway_config(c); _config_set = Sim.rwy_config.duplicate(true)

## AI controllers leave this instruction alone for the next few seconds.
func not_now(ac: Aircraft, t: String) -> void:
	var ai: Variant = Sim.modules.get("ai_controllers")
	if ai != null: ai._refused["%d|%s" % [ac.id, t]] = Sim.time

# ------------------------------------------------------------------ electricity: the tower hangs on the airport's supply
func _supply() -> void:
	var on := f.has_power()
	if on == _powered: return
	_powered = on; var b: Building = Game.building
	if not on:
		note("electric", "The airport has no electricity")
		say_to_player("The %s power line is down. Switch the airport to the other line." % f.grid, "warn")
		if b != null and b.mains: _cut_tower = true; b.fail_mains()
	else:
		note("electric", "The airport has electricity again")
		if _cut_tower and b != null: b.restore_mains()
		_cut_tower = false

# ------------------------------------------------------------------ small questions the parts share
static func pair_of(rw: String) -> String: return AirportField.SIDE.get(rw, "")
## The end of this runway that is in use, for the radio.
func end_in_use(pair: String) -> String:
	for r in Sim.rwy_config.dep + Sim.rwy_config.arr: if AirportField.SIDE[r] == pair: return r
	return pair.split("/")[1] if Sim.rwy_config.flow == "WEST" else pair.split("/")[0]
static func other_pair(pair: String) -> String: return AirportField.PAIRS[1 - AirportField.PAIRS.find(pair)]
func tower_is_player() -> bool: return Game.is_player(&"TWR")
static func final_nm(ac: Aircraft) -> float: return -Airport.rwy_local(ac.approach_runway, ac.pos).x / Units.M_PER_NM if ac.approach_runway != "" else 99.0
static func airline(ac: Aircraft) -> String: return Phraseology.telephony(ac) if ac.airline != "" else "The owner of %s" % ac.callsign

## Seconds until the next landing on this runway, and who it is: [s, ac]. [INF, null] when nobody is coming.
func next_landing(pair: String) -> Array:
	var best := INF; var who: Aircraft = null; var ai: Variant = Sim.modules.get("ai_controllers"); var info: Dictionary = {}; var age := 0.0
	if ai != null:
		if Sim.time - ai.approach._stamp > 5.0: ai.approach.update()
		info = ai.approach.info; age = Sim.time - ai.approach._stamp
	for a: Aircraft in Sim.aircraft:
		if a.on_ground or not a.is_arrival or a.phase == P.CRASHED: continue
		var rw: String = a.approach_runway if a.approach_runway != "" else (ai.approach.rwy_for(a) if ai != null else a.assigned_runway)
		if AirportField.SIDE.get(rw, "") != pair: continue
		var t := INF; var d := -Airport.rwy_local(rw, a.pos).x / Units.M_PER_NM
		if a.phase == P.FINAL and a.established: t = maxf(d, 0.0) / maxf(a.gs, 70.0) * 3600.0
		elif info.has(a.id): t = maxf(0.0, float(info[a.id].t if a.approach_runway != "" or ai.approach._note(a).base else info[a.id].sta) - age)
		else: t = maxf(Units.dist_nm(a.pos, Airport.RWY[rw].thr), 4.0) / 170.0 * 3600.0
		if t < best: best = t; who = a
	return [best, who]

## Somebody is on this runway, or has been told to go there.
func runway_used(pair: String) -> bool:
	if not Sim.separation.occupants(pair).is_empty(): return true
	for a: Aircraft in Sim.aircraft:
		if not a.on_ground or a.phase in [P.PARKED, P.ARRIVED, P.PUSHBACK]: continue
		if (a.luaw or a.cleared_takeoff) and AirportField.SIDE.get(a.assigned_runway, "") == pair: return true
		var st: Variant = Sim.state_of(a); if st != null and st.cross_ok.has(pair) and a.phase != P.VACATING: return true
	return false

static func objection(ac: Aircraft, cmd: Dictionary) -> String:
	if it == null or it.f == null or ac == null or not Sim.aircraft.has(ac): return ""
	for x in [it.teams, it.ramp, it.surface, it.aids]:
		var no: String = x.objection(ac, str(cmd.get("t", "")), cmd)
		if no != "": return no
	return ""
