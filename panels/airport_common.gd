class_name AirportCommon
extends RefCounted
## What the airfield screen, the hotline, the real switches and the warning strip share: plain words, colours, the next landing and the gap before it,
## and for every alarm the one thing to do about it. No nodes; asks Game.field (AirportField) and Sim.

const PH := Aircraft.Phase
const WEST := {"09L/27R": "09L", "09R/27L": "09R"}                    ## the runway end at the west, and at the east
const EAST := {"09L/27R": "27R", "09R/27L": "27L"}
const SIDE_NAME := {"09L/27R": "north runway", "09R/27L": "south runway"}
## Condition codes 0..6. Every code is also written as a number, so nobody depends on the colours.
const CODE_COL := [Color("e0304a"), Color("ff5d4d"), Color("f58a3c"), Color("f2b84b"), Color("c9cf62"), Color("5cc7c0"), Color("5fd38a")]
const CODE_WORD := ["nothing holds", "poor", "medium to poor", "medium", "good to medium", "good", "dry"]
const GRIP := ["no grip", "poor grip", "weak grip", "medium grip", "fair grip", "good grip", "dry, full grip"]      ## the same for a line that beginners read
const MARGIN := 45.0                                                  ## s a runway must be empty before an aircraft crosses its threshold
const NO_GAP := 9999.0

const TEAM_ORDER := ["ops", "winter", "electric"]
const TEAM_JOBS := {"ops": ["inspect", "debris", "birds"], "winter": ["sweep", "plough", "deice", "rubber"], "electric": ["lamps", "repair", "drain"]}
const JOB_SHORT := {"inspect": "Inspect", "debris": "Pick up debris", "birds": "Scare birds", "sweep": "Sweep", "plough": "Clear snow", "deice": "De-ice", "rubber": "Clean rubber", "lamps": "Change lamps", "repair": "Repair", "drain": "Clear a drain"}
const JOB_WANTS := {"inspect": "wants to inspect", "debris": "wants to pick up something on", "birds": "wants to chase birds from", "sweep": "wants to sweep", "plough": "wants to clear snow from", "deice": "wants to de-ice", "rubber": "wants to clean rubber off", "lamps": "wants to change lamps on"}
const JOB_DOES := {"inspect": "inspects", "debris": "searches", "birds": "chases birds from", "sweep": "sweeps", "plough": "clears snow from", "deice": "de-ices", "rubber": "cleans", "lamps": "changes lamps on"}
const LINES := ["ops", "fire", "electric", "fuel", "terminal", "met"]
const LINE_NAME := {"ops": "Ops", "fire": "Fire", "electric": "Electrician", "fuel": "Fuel", "terminal": "Terminal", "met": "Weather office", "winter": "Snow team", "center": "Control room"}

static func field() -> AirportField: return Game.field

## The line somebody calls on. The snow team has no line of its own: it calls through Ops.
static func line_of(who: String) -> String: return "ops" if who in ["ops", "winter"] else (who if who in LINES else "ops")

static func code_text(c: Array) -> String: return "%d/%d/%d" % [c[0], c[1], c[2]]

## 175 -> "2:55"; an hour and more -> "1 h 05"
static func dur(s: float) -> String:
	if s >= 3600.0: return "%d h %02d" % [int(s) / 3600, (int(s) / 60) % 60]
	return UiKit.mmss(s)

## "under a minute", "2 minutes": how long ago or how long until
static func about(s: float) -> String:
	if s < 50.0: return "under a minute"
	var m := roundi(s / 60.0); return "1 minute" if m == 1 else "%d minutes" % m

## "in 5 minutes", or in endless play, where the clock runs faster than a watch, "at 14:20" (tomorrow and later with the day).
static func when(e: Dictionary) -> String:
	if not e.has("h"): return "in " + about(e["in"])
	return "%sat %s" % ["tomorrow " if floori(e.h / 24.0) > Sim.day_no else "", UiKit.clock(floorf(e.clock * 6.0) / 6.0)]

static func up(s: String) -> String: return s.substr(0, 1).to_upper() + s.substr(1)
static func low(s: String) -> String: return s.substr(0, 1).to_lower() + s.substr(1)

# ================================================================== the gap: when does the next aircraft need the runway?
## Landings on their way to this runway, nearest first: [{ac, rwy, nm, eta (s)}]
static func arrivals(pair: String) -> Array:
	var out := []; var plan: Object = _plan()
	for ac: Aircraft in Sim.aircraft:
		if not ac.is_arrival or ac.on_ground or not ac.phase in [PH.FINAL, PH.ARRIVAL]: continue
		var rw: String = ac.approach_runway; var known: Dictionary = plan.info.get(ac.id, {}) if plan != null else {}
		if rw == "" and not known.is_empty(): rw = str(plan.rwy_for(ac))
		if not Airport.RWY.has(rw) or Airport.RWY[rw].pair != pair: continue
		var nm := -Airport.rwy_local(rw, ac.pos).x / Units.M_PER_NM; var eta := 0.0
		if known.is_empty() or ac.phase == PH.FINAL and ac.established:
			if nm < -0.2 or nm > 40.0: continue
			var slow := clampf(ac.gs, 90.0, 145.0)                      # everybody slows down for the last six miles
			eta = minf(nm, 6.0) * 3600.0 / slow + maxf(0.0, nm - 6.0) * 3600.0 / clampf((ac.gs + 160.0) * 0.5, 120.0, 230.0)
		else: eta = float(known.get("t", known.get("sta", 0.0)) if ac.approach_runway != "" else known.get("sta", known.get("t", 0.0))) - (Sim.time - float(plan._stamp))
		out.append({"ac": ac, "rwy": rw, "nm": nm, "eta": maxf(0.0, eta)})
	out.sort_custom(func(a, b): return a.eta < b.eta)
	return out

## The landing order of the approach controller, when there is one that is up to date: it also knows who is still far away.
static func _plan() -> Object:
	var ai: Variant = Sim.modules.get("ai_controllers")
	if not ai is Object or not is_instance_valid(ai) or not "approach" in ai: return null
	var q: Variant = ai.approach; return q if q is Object and "info" in q and "_stamp" in q and q.has_method("rwy_for") and Sim.time - float(q._stamp) < 20.0 else null

# ------------------------------------------------------------------ orders to a team go over the radio when the airport has one (field/airport_systems.gd)
static func link(f: AirportField) -> Object:
	if f == null or not ResourceLoader.exists("res://field/airport_systems.gd"): return null
	var s: Variant = load("res://field/airport_systems.gd").get("it"); return s if is_instance_valid(s) and s.f == f and s.is_inside_tree() and Game.state == Game.State.SHIFT else null
static func _teams(f: AirportField) -> Object: var s := link(f); return s.teams if s != null else null
## False when a computer works the Tower: it lets teams on by itself, and nobody has to be rung up for that.
static func asks_you(f: AirportField) -> bool: var s := link(f); return s == null or not s.has_method("tower_is_player") or s.tower_is_player()
static func let_on(f: AirportField, id: int) -> bool:
	if told(f, id): return true
	var t := _teams(f); return t.permit(id) or f.permit(id) if t != null else f.permit(id)
static func hold(f: AirportField, id: int) -> void: var t := _teams(f); if t != null: t.hold(id)
static func call_off(f: AirportField, id: int) -> bool: var t := _teams(f); return t != null and t.call_off(id) or f.recall(id)
## The team has been told to go and is reading it back
static func told(f: AirportField, id: int) -> bool: var t := _teams(f); return t != null and "_s" in t and bool(t._s.get(id, {}).get("sent", false))

## Who is on the runway now, "" = nobody. Team cars are not counted: they are in the field's own list.
static func occupant(pair: String) -> String:
	for ac: Aircraft in Sim.aircraft:
		if ac.on_ground and not ac.phase in [PH.PARKED, PH.ARRIVED] and Airport.pair_of(ac.pos, 10.0) == pair: return ac.callsign
	return ""

## True when anything at all is on the runway: an aircraft, a team, a vehicle of the simulation.
static func occupied(f: AirportField, pair: String) -> bool:
	if occupant(pair) != "" or (f != null and not f.on_runway(pair).is_empty()): return true
	for v in Sim.vehicles: if v is Dictionary and Airport.pair_of(v.get("pos", Vector3(0, 0, 9e5)), 4.0) == pair: return true
	return false

## Seconds a team still needs on the runway, with driving off it at the end.
static func job_need(f: AirportField, j: Dictionary) -> float:
	var d: Array = AirportField.JOBS[j.kind]; var w: float = d[2]
	if j.kind == "repair" and f != null and f.faults.has(j.target): w = AirportField.FAULTS[j.target.get_slice("_", 0)][2]
	return w * (1.0 - float(j.done)) + 18.0

## Is there room for this job before the next landing?
## {next {} | arrival, left s until it lands, need s, off s to get off when called, call_off s until the last moment to call them off, verdict "free" "fits" "part" "no" "busy", words}
static func gap(f: AirportField, pair: String, j := {}) -> Dictionary:
	var l := arrivals(pair); var left: float = l[0].eta if not l.is_empty() else NO_GAP; var who := occupant(pair)
	var need := job_need(f, j) if not j.is_empty() else 0.0; var off: float = AirportField.JOBS[j.kind][4] if not j.is_empty() else 20.0
	var g := {"next": l[0] if not l.is_empty() else {}, "left": left, "need": need, "off": off, "call_off": left - MARGIN - off, "verdict": "free", "words": "", "all": l}
	if who != "": g.verdict = "busy"; g.words = "Wait: %s is on the runway" % who
	elif l.is_empty(): g.words = "Nobody is on the way to this runway"
	elif left - MARGIN >= need: g.verdict = "fits"; g.words = "It fits: they need %s" % dur(need)
	elif left - MARGIN - off >= 40.0: g.verdict = "part"; g.words = "Takes %s: call them off early" % dur(need)
	else: g.verdict = "no"; g.words = "Too tight: let %s land first" % l[0].ac.callsign
	return g

const VERDICT_COL := {"free": UiKit.GOOD, "fits": UiKit.GOOD, "part": UiKit.WARN, "no": UiKit.ALERT, "busy": UiKit.ALERT}

# ================================================================== the wind to read out
## The sensor at this end, or when that one is stuck the next best: {dir, kt, gust, end (whose number it is), stuck}
static func wind_for(f: AirportField, end: String) -> Dictionary:
	var same: String = AirportField.OTHER[end]; var across: Array = AirportField.ENDS.filter(func(e): return e.left(2) == end.left(2) and e != end)
	for e in [end] + across + [same]:
		if not f.faults.has("wind_" + e): return {"dir": f.wind[e].dir, "kt": f.wind[e].kt, "gust": f.wind[e].gust, "end": e, "stuck": e != end}
	return {"dir": f.wind[end].dir, "kt": f.wind[end].kt, "gust": f.wind[end].gust, "end": end, "stuck": true}

## "270 at 12, gusts 22" as it is spoken; magnetic numbers in tens of degrees, 360 instead of 0.
static func wind_text(w: Dictionary) -> String:
	if w.kt < 1.5: return "calm"
	var d := int(snappedf(w.dir, 10.0)) % 360; return "%03d at %d" % [360 if d == 0 else d, roundi(w.kt)] + (", gusts %d" % roundi(w.gust) if w.gust > w.kt + 4.0 else "")

## The end crews land on or take off from on this runway just now
static func active_end(f: AirportField, pair: String) -> String:
	for e in f.active.get("arr", []) + f.active.get("dep", []): if AirportField.SIDE.get(e, "") == pair: return e
	return EAST[pair]
static func lands_on(f: AirportField, pair: String) -> bool: return f.active.get("arr", []).any(func(e): return AirportField.SIDE.get(e, "") == pair)

# ================================================================== teams
static func team_job(f: AirportField, team: String) -> Dictionary:
	for j in f.jobs: if j.team == team and j.state != "queued": return j
	return {}

## What a team is doing in a few words: "Free", "Drives to 09L/27R", "Waits at 09L/27R", "Works, 45 %"
static func job_words(f: AirportField, j: Dictionary) -> String:
	if j.is_empty(): return "Free"
	var where: String = j.pair if j.pair != "" else (f._part(j.target) if j.target != "" else "")
	match j.state:
		"queued": return "Next: %s" % low(JOB_SHORT.get(j.kind, j.kind))
		"driving": return "Drives to %s" % (j.pair if j.pair != "" else "the repair")
		"asks": return "Waits at runway %s" % j.pair
		"leaving": return "Leaves runway %s" % j.pair
	return "%s, %d %%" % ["On runway " + j.pair if AirportField.JOBS[j.kind][3] else "Repairs " + (low(fault_name(f, j.target)) if j.target != "" else where), int(j.done * 100.0)]

static func fault_name(f: AirportField, id: String) -> String:
	var k := id.get_slice("_", 0); var p := f._part(id)
	return {"loc": "localizer " + p, "gp": "glide path " + p, "reg": p, "wind": "wind sensor " + p, "rvr": "visibility sensor", "pump": "fuel pump " + p, "feed": p + " power line", "truck": "fire engine " + p, "belt": "baggage belt " + p, "bridge": "jet bridge " + p, "drain": "drain " + p, "bar": "stop bar " + p, "radar": "approach radar", "smr": "surface radar"}.get(k, id)

## The fault the electrician should do next: what hurts most first.
const FIRST := ["feed", "loc", "gp", "reg", "drain", "bar", "wind", "rvr", "radar", "smr", "pump", "truck", "bridge", "belt"]
static func next_fault(f: AirportField) -> String:
	var best := ""; var bs := 999
	for id in f.faults:
		var r := FIRST.find(id.get_slice("_", 0)); r = 99 if r < 0 else r
		if not f.faults[id].fixing and r < bs: bs = r; best = id
	return best

## Best way to clean this runway, "" when it is fine
static func cleaning(f: AirportField, pair: String) -> String:
	var ice := 0.0; var snow := 0.0; var wet := 0.0
	for s in f.surface[pair]: ice = maxf(ice, s.ice); snow = maxf(snow, s.snow + s.slush); wet = maxf(wet, s.water)
	if snow > 4.0: return "plough"
	if ice > 0.15: return "deice"
	return "sweep" if snow > 0.6 or wet > 3.0 else ""

# ================================================================== one sentence, one action
const TEAM_SEND := {"ops": "Send Ops 1", "winter": "Send snow team", "electric": "Send electrician"}

## Marks one alarm as seen.
static func ack(f: AirportField, id: String) -> void:
	if f.alarms.has(id) and not f.alarms[id].ack: f.alarms[id].ack = true; f.changed.emit("alarm")

static func _job_step(f: AirportField, kind: String, pair: String, target := "") -> Dictionary:
	for j in f.jobs: if j.kind == kind and j.pair == pair and j.target == target: return {"note": job_words(f, j), "busy": true}
	return {"label": TEAM_SEND[AirportField.JOBS[kind][1]], "run": func(): return f.order_job(kind, pair, target)}

## The one thing to do about an alarm: {label, run: Callable} or, when somebody is on it already, {note, busy: true}. The fast way round comes first, the slow repair second.
static func next_step(f: AirportField, id: String) -> Dictionary:
	if not f.alarms.has(id): return {}
	var a: Dictionary = f.alarms[id]; var what: Dictionary = a.do
	if id.begins_with("fault_"):
		var x := id.trim_prefix("fault_"); var p := x.split("_")
		if p[0] in ["loc", "gp"] and f.ils[p[1]].on and str(f.ils[p[1]].tx) == p[2] and not f.faults.has("loc_%s_%d" % [p[1], 3 - int(p[2])]) and not f.faults.has("gp_%s_%d" % [p[1], 3 - int(p[2])]):
			return {"label": "Use transmitter %d" % (3 - int(p[2])), "run": func(): f.swap_transmitter(p[1])}
		if p[0] == "feed" and f.grid == p[1]:
			var o := "south" if p[1] == "north" else "north"
			if not f.faults.has("feed_" + o): return {"label": "Use the %s line" % o, "run": func(): f.set_grid(o)}
		return _job_step(f, "repair", "", x)
	if id.begins_with("grip_"):
		var pair := id.trim_prefix("grip_"); var way := cleaning(f, pair)
		for i in 3: if f.faults.has("drain_%s_%d" % [pair, i]) and f.surface[pair][i].ice <= 0.15 and f.surface[pair][i].snow < 1.0 and not f.faults["drain_%s_%d" % [pair, i]].fixing: return _job_step(f, "repair", "", "drain_%s_%d" % [pair, i])
		for j in f.jobs: if j.team == "winter" and j.pair == pair: return {"note": job_words(f, j), "busy": true}
		return _job_step(f, way if way != "" else "sweep", pair)
	if what.has("job"): return _job_step(f, what.job, what.get("pair", ""), what.get("target", ""))
	match str(what.get("do", "")):
		"low_vis": return {"label": "Switch on", "run": func(): f.set_low_vis(true)}
		"fuel_stop": return {"label": "Start the pumps", "run": func(): f.set_fuel_stop(false)}
	return {"note": "Seen"} if a.ack else {"label": "Got it", "run": func(): ack(f, id)}

# ------------------------------------------------------------------ closed runways
const CLOSED_WORDS := {"debris": "debris on it", "bird remains": "dead birds on it"}
## Why a runway is closed, "" while it is open.
static func closed_words(pair: String) -> String: var why := PanelCommon.closed_reason(pair); return CLOSED_WORDS.get(why, why.trim_prefix("closed "))
## Closed for a real reason, not only for the moment a team that was let on is at work.
static func shut(pair: String) -> bool: var why := PanelCommon.closed_reason(pair); return why != "" and not why in AirportField.TEAMS.values().map(func(t): return "%s is on it" % t[0])

## What opens a closed runway again. The airfield's alarms know nothing of runways that an event, an accident or the tower has closed.
static func open_step(f: AirportField, pair: String) -> Dictionary:
	var why := PanelCommon.closed_reason(pair); var open := func(): PanelCommon.set_closed(pair, false); return {"text": "Runway %s is open again." % pair}
	if why.begins_with("closed by"): return {"label": "Open it again", "run": open}
	if not CLOSED_WORDS.has(why): return {"note": "It opens when that is over", "busy": true}
	var ev: Variant = Sim.get("events"); var since: float = Sim.time - float(ev.current.t0) if ev != null and ev.current.get("pair", "") == pair else INF
	for j in f.jobs: if j.pair == pair and j.kind in ["inspect", "debris", "sweep"]: return {"note": job_words(f, j), "busy": true}
	if f.report_age(pair) < since and since < INF: return {"label": "Open the runway", "note": "%s has looked: it is clean" % f.reported[pair].by, "run": open}
	var car: bool = Sim.vehicles.any(func(v): return v is Dictionary and v.get("kind", "") == "ops" and str(v.get("state", "")).begins_with("inspect"))
	if car: return {"note": "The airfield truck looks at it now. The runway opens by itself after that", "busy": true}
	return {"label": "Inspect it", "run": func(): return f.order_job("inspect", pair)}

const LEVEL_RANK := {"warning": 0, "caution": 1, "info": 2}
const LEVEL_COL := {"warning": UiKit.ALERT, "caution": UiKit.WARN, "info": UiKit.ACCENT}

## Who is on a telephone line, in a sentence: "the fire station". Capital = at the start of one: "Fire station"
static func who(line: String, capital := false) -> String:
	var n: String = {"fire": "Fire station", "fuel": "Fuel team"}.get(line, LINE_NAME.get(line, "Hotline")); return n if capital or line == "ops" else "the " + low(n)

## Why nobody can land here now: [in a sentence, short], or [] when they can.
static func no_landing(f: AirportField, end: String) -> Array:
	var u := f.usable(end); if u.ok: return []
	if f.worst(AirportField.SIDE[end]) == 0: return ["the runway has no grip", "no grip"]
	if f.approach(end).kind == "VISUAL": return ["no landing beam in bad weather", "no landing beam"]
	return ["too little visibility", "too little visibility"] if str(u.why).contains(" needs ") else ["the clouds are too low", "clouds too low"]

const TROUBLE := {"engine": "an engine failed", "medical": "somebody is very ill", "fuel": "it is low on fuel", "radio": "its radio is dead", "gear": "the landing gear is not down", "bird": "it flew into birds", "hydraulic": "it is hard to steer"}
## The engines that help an aircraft in trouble: "" at the station, "respond" rolling, "standby" waiting next to the runway, "return" going home
static func engines_out() -> String:
	var l := Sim.vehicles.filter(func(v): return v is Dictionary and str(v.get("kind", "")) == "fire" and str(v.get("state", "")) in ["respond", "standby", "return"])
	for s in ["respond", "standby", "return"]: if l.any(func(v): return v.state == s): return s
	return ""
## The wind shear warning of the weather screen, so that no screen says that all is well while another one is red
static func storm_shear() -> String: return load("res://panels/weather.gd").shear()

## What needs attention, most important first: [{id, text, level, age, ack, step}]. Things somebody already works on go to the end.
static func attention(f: AirportField) -> Array:
	var out := []; var sh := storm_shear()
	for a: Aircraft in Sim.aircraft: if PanelCommon.sos(a) and not a.phase in [PH.PARKED, PH.ARRIVED]: out.append({"id": "emergency_%d" % a.id, "text": "%s needs help: %s" % [a.callsign, TROUBLE.get(a.emergency, a.emergency)], "level": "warning", "age": 0.0, "ack": false, "step": {"note": {"": "The crash alarm sends the fire engines", "respond": "The fire engines are on their way", "standby": "The fire engines stand by", "return": "The fire engines are driving home"}[engines_out()]}, "rank": 0})
	for e in f.active.get("arr", []): if AirportField.SIDE.has(e) and not shut(AirportField.SIDE[e]): var no := no_landing(f, e); if not no.is_empty(): out.append({"id": "no_landing_" + e, "text": "Nobody can land on %s: %s" % [e, no[0]], "level": "warning", "age": 0.0, "ack": false, "step": {"note": "Pilots wait outside or go around"}, "rank": 0})
	if sh != "" and not f.alarms.has("shear"): out.append({"id": "storm_shear", "text": sh, "level": "warning", "age": 0.0, "ack": false, "step": {"note": "Tell every pilot who lands or departs" if sh.begins_with("Gust") else "Tell every pilot who lands there"}, "rank": 0})
	for p in AirportField.PAIRS: if shut(p): out.append({"id": "closed_" + p, "text": "Runway %s is closed: %s" % [p, closed_words(p)], "level": "warning", "age": 0.0, "ack": false, "step": open_step(f, p), "rank": 0})
	for id in f.alarms:
		var a: Dictionary = f.alarms[id]
		out.append({"id": id, "text": a.text, "level": a.level, "age": f.time - float(a.t), "ack": a.ack, "step": next_step(f, id), "rank": 0})
	var fc := fog_coming(f)
	if fc > 0.0 and not f.low_vis and not f.alarms.has("low_vis"): out.append({"id": "fog_coming", "text": "Fog in about %s. Get the airfield ready" % about(fc) if FogSteps.it() == null else "Fog may come soon. Get the airfield ready", "level": "info", "age": 0.0, "ack": false, "step": {"label": "Checklist", "tab": "fog"}, "rank": 0})
	for r in out: r.rank = -3 if r.id.begins_with("closed_") else -2 if r.id.begins_with("emergency_") else -1 if r.id.begins_with("no_landing_") else LEVEL_RANK.get(r.level, 2) + (10 if r.step.get("busy", false) or r.ack and not r.step.has("run") else 0)
	out.sort_custom(func(a, b): return a.age > b.age if a.rank == b.rank else a.rank < b.rank)
	return out

# ================================================================== fog
## The list a tower works through before the fog arrives: [{id, name, ok, note, label, run}]
static func fog_list(f: AirportField, end: String) -> Array:
	var pair: String = AirportField.SIDE[end]; var out := []; var s: Dictionary = f.ils[end]; var tx: int = s.tx
	var bad := func(t: int) -> bool: return f.faults.has("loc_%s_%d" % [end, t]) or f.faults.has("gp_%s_%d" % [end, t])
	var add := func(id: String, n: String, ok: bool, note: String, label := "", run := Callable()): out.append({"id": id, "name": n, "ok": ok, "note": note, "label": label if not ok else "", "run": run})
	var fix := func(fault: String) -> Array:
		for j in f.jobs: if j.target == fault: return [job_words(f, j), "", Callable()]
		return ["", "Send electrician", func(): f.order_job("repair", "", fault)]
	# the beam in use
	if not s.on: add.call("beam", "Landing beam (ILS) " + end, false, "Switched off", "Switch on", func(): f.set_ils(end, true))
	elif bad.call(tx): add.call("beam", "Landing beam (ILS) " + end, false, "Transmitter %d has failed" % tx, "" if bad.call(3 - tx) else "Use transmitter %d" % (3 - tx), func(): f.swap_transmitter(end))
	elif s.check > 0.0: add.call("beam", "Landing beam (ILS) " + end, false, "Being checked, %d s" % ceili(s.check))
	else: add.call("beam", "Landing beam (ILS) " + end, f.has_power(), "On the air" if f.has_power() else "No electricity")
	# the one in reserve
	if bad.call(3 - tx):
		var id := "loc_%s_%d" % [end, 3 - tx]; if not f.faults.has(id): id = "gp_%s_%d" % [end, 3 - tx]
		var r: Array = fix.call(id); add.call("spare", "Spare transmitter", false, "Out of order" if r[0] == "" else r[0], r[1], r[2])
	else: add.call("spare", "Spare transmitter", true, "Ready")
	var broken := range(3).filter(func(i): return f.faults.has("rvr_%s_%d" % [pair, i]))
	if broken.size() > 1: var r: Array = fix.call("rvr_%s_%d" % [pair, broken[0]]); add.call("sensors", "Two visibility sensors", false, "%d of 3 work" % (3 - broken.size()) if r[0] == "" else r[0], r[1], r[2])
	else: add.call("sensors", "Two visibility sensors", true, "%d of 3 work" % (3 - broken.size()))
	_add_light(f, add, fix, "bars", "Stop bars", ["stopbars"], 0.9, pair)
	_add_light(f, add, fix, "lights", "95 of 100 runway lights", [pair, "als_" + end], 0.95, pair)
	var q := FogSteps.row(f); out.append({"id": "rules", "name": q.name if str(q.get("name", "")) != "" else "Low visibility rules", "ok": q.ok, "note": q.note, "label": q.label, "run": q.run})
	return out

static func _add_light(f: AirportField, add: Callable, fix: Callable, id: String, n: String, circuits: Array, least: float, pair: String) -> void:
	var worst := ""; var v := 2.0
	for c in circuits: if f.light(c) < v: v = f.light(c); worst = c
	var note := "%d of 100 shine" % roundi(v * 100.0)
	if v >= least: add.call(id, n, true, note); return
	if not f.has_power(): add.call(id, n, false, "No electricity"); return
	for h in ["/A", "/B"]:
		if f.faults.has("reg_" + worst + h): var r: Array = fix.call("reg_" + worst + h); add.call(id, n, false, note if r[0] == "" else r[0], r[1], r[2]); return
		if not f.regs[worst + h]: add.call(id, n, false, "Half of them are off", "Switch on", func(): f.set_regulator(worst + h, true)); return
	for j in f.jobs: if j.kind == "lamps" and j.pair == pair: add.call(id, n, false, job_words(f, j)); return
	add.call(id, n, false, note, "Change lamps", func(): f.order_job("lamps", pair))

## Seconds until the weather office expects visibility under a mile, 0 = not in the next quarter of an hour, -1 = it is here already.
static func fog_coming(f: AirportField) -> float:
	if f.vis_sm < 1.0: return -1.0
	var w = Sim.get("weather")
	if w == null or not "frames" in w: return 0.0
	if w.climate != null: for e in w.outlook(3.0): if e.kind == "fog" and e["in"] < 900.0: return e["in"]
	for q in w.frames: if q.t > Sim.time and q.t < Sim.time + 900.0 and q.get("vis_sm", 10.0) < 1.0: return q.t - Sim.time
	return 0.0

## What the weather office expects: [{in: s, words, clock: hour of the day in endless play}] of the next changes worth a sentence.
static func forecast() -> Array:
	var out := []; var w = Sim.get("weather"); var wx = Sim.wx
	if w == null or not "frames" in w or wx == null: return out
	if w.climate != null: return w.outlook(18.0)
	var was := {"vis_sm": wx.vis_sm, "precip_rate": wx.precip_rate, "wind_kt": wx.wind_kt, "gust_kt": wx.gust_kt, "ceiling_ft": wx.ceiling_ft, "thunder": wx.thunder}
	for q in w.frames:
		if q.t <= Sim.time + 20.0 or q.t > Sim.time + 3000.0: continue
		var s := ""; var v: float = q.get("vis_sm", was.vis_sm); var p: float = q.get("precip_rate", was.precip_rate); var g: float = q.get("gust_kt", was.gust_kt); var kind: String = "snow" if wx.precip == "snow" or wx.temp_c < 0.5 else "rain"
		if v < 1.0 and was.vis_sm >= 1.0: s = "fog, less than a mile of visibility"
		elif v >= 3.0 and was.vis_sm < 3.0: s = "visibility gets better, %d miles" % roundi(v)
		elif p > was.precip_rate + 0.25: s = "heavier " + kind if was.precip_rate > 0.1 else kind
		elif p < 0.1 and was.precip_rate >= 0.1: s = "the %s stops" % kind
		elif g > was.gust_kt + 9.0: s = "gusts up to %d knots" % roundi(g)
		elif g < 5.0 and was.gust_kt > 14.0: s = "the wind calms down"
		if s != "": out.append({"in": q.t - Sim.time, "words": s})
		was = {"vis_sm": v, "precip_rate": p, "wind_kt": q.get("wind_kt", was.wind_kt), "gust_kt": g, "ceiling_ft": q.get("ceiling_ft", was.ceiling_ft), "thunder": q.get("thunder", was.thunder)}
	return out

# ================================================================== small things
static func callsign(id: int) -> String:
	for ac: Aircraft in Sim.aircraft: if ac.id == id: return ac.callsign
	return "Aircraft %d" % id

## Closest runway end in words, for things seen from the tower
static func where(at: Vector2) -> String:
	var ew := "west" if at.x < -600.0 else ("east" if at.x > 600.0 else "middle")
	if at.y < -960.0: return "north of runway 09L/27R, " + ("near the %s end" % ew if ew != "middle" else "near the middle")
	if at.y < -640.0: return "over runway 09L/27R, " + ("%s end" % ew if ew != "middle" else "in the middle")
	if at.y < -560.0 and at.y > -640.0 or at.y < -500.0: return "between the two runways, " + ("in the " + ew if ew != "middle" else "in the middle")
	if at.y < -240.0: return "over runway 09R/27L, " + ("%s end" % ew if ew != "middle" else "in the middle")
	return "near the terminal" if ew == "middle" else "over the aprons in the " + ew
