class_name LinkSurface
extends RefCounted
## What the runway surface does to aircraft: how hard they can brake in each third, how much crosswind they accept, whether they want to
## land at all with the report they were given, what they say afterwards, and, after clear warnings only, a slide off the end.

const P := Aircraft.Phase
const REVERSE := {"jet": 0.28, "prop": 0.20, "piston": 0.06}          ## share of the braking that needs no grip: reversers, spoilers, air
const WARNED_S := 60.0                   ## s the "braking poor" alarm must have stood before anybody can slide off
const GRASS := 3.6                       ## m/s2
const TOW_S := 420.0

var sys: AirportSystems
var roll := {}                           ## aircraft id -> what is known about its roll
var stuck: Aircraft = null               ## off the end of a runway
var _stuck_t := 0.0
var _said := {}                          ## runway pair -> time of the last report by a crew
var _asked := {}                         ## aircraft id -> has judged the runway
var slides := 0

func _init(s: AirportSystems) -> void: sys = s
func reset(_c: Dictionary) -> void: roll.clear(); stuck = null; _said.clear(); _asked.clear(); slides = 0
func forget(ac: Aircraft) -> void:
	roll.erase(ac.id); _asked.erase(ac.id)
	if stuck == ac: stuck = null

# ------------------------------------------------------------------ how hard it can brake
## The simulation asks the same question once field/patches/braking.patch is in.
static func built_in() -> bool: return Sim.ground != null and Sim.ground.has_method("grip_share")
static func share_of(code: int, st: Object) -> float:
	var free: float = REVERSE.jet if st.jet and not st.light else (REVERSE.prop if not st.light else REVERSE.piston)
	return lerpf(AirportField.GRIP[clampi(code, 0, 6)], 1.0, free if code < 6 else 0.0)
static func third_at(rw: String, past_thr: float) -> int:
	var r: Dictionary = Airport.RWY[rw]; var x: float = r.thr.x + Units.dir(r.hdg).x * past_thr; var q: Dictionary = Airport.PAIRS[r.pair]
	return AirportField.third_of(clampf(inverse_lerp(q.x0, q.x1, x), 0.0, 0.999))
## Share of dry braking for an aircraft where it is now.
func share(ac: Aircraft, st: Object, rw: String) -> float: return share_of(sys.f.code(AirportField.SIDE[rw], third_at(rw, Airport.rwy_local(rw, ac.pos).x)), st)

## Metres past the threshold where it has slowed down enough to turn off, braking hard, on a runway with these codes (west to east).
func stop_point(st: Object, rw: String, codes: Array, from := -1.0, v := -1.0) -> float:
	var x := from; if x < 0.0: v = st.vref * 0.5144 * 1.02 - Sim.wx.components(Airport.RWY[rw].hdg).x * 0.35; x = st.td_x + v * 2.2
	while v > 6.0 and x < 6000.0: x += 25.0; v = sqrt(maxf(0.0, v * v - 2.0 * st.dec * share_of(codes[third_at(rw, x)], st) * 25.0))
	return x
func can_stop(ac: Aircraft, rw: String) -> bool:
	var st: Variant = Sim.state_of(ac); return st == null or stop_point(st, rw, sys.f.reported[AirportField.SIDE[rw]].codes) < Airport.RWY[rw].len - 90.0

func phase(ac: Aircraft, _old, now) -> void:
	if now == P.LANDING_ROLL: _touchdown(ac)
	elif now == P.TAKEOFF_ROLL: _start(ac, ac.assigned_runway, false)
	elif roll.has(ac.id) and not roll[ac.id].get("off", false):
		if now == P.VACATING: _after(ac, roll[ac.id])
		var st: Variant = Sim.state_of(ac); if st != null: st.dec = roll[ac.id].dec
		roll.erase(ac.id)

func _start(ac: Aircraft, rw: String, landing: bool) -> Dictionary:
	var st: Variant = Sim.state_of(ac); if st == null or not AirportField.SIDE.has(rw): return {}
	var p: String = AirportField.SIDE[rw]
	roll[ac.id] = {"ac": ac, "dec": st.dec, "v": st.v, "rw": rw, "pair": p, "told": sys.f.reported[p].codes.duplicate(), "worst": 6, "landing": landing, "t": Sim.time, "off": false, "short": false}
	return roll[ac.id]

## Called before the simulation picks an exit, so the exit already fits the runway.
func _touchdown(ac: Aircraft) -> void:
	var r := _start(ac, ac.approach_runway, true); if r.is_empty(): return
	sys.f.landed(r.rw, float(ac.perf().len))
	if built_in(): return
	var st: Variant = Sim.state_of(ac); var x: float = Airport.rwy_local(r.rw, ac.pos).x + st.v * 1.6
	var far := stop_point(st, r.rw, [0, 1, 2].map(func(i): return sys.f.code(r.pair, i)), x, st.v)
	_set_dec(st, r, clampf(st.v * st.v / (2.0 * maxf(far - x, 100.0)) / r.dec, 0.05, 1.0))

## The simulation multiplies `dec` by its own wet factor; take that out again so that only the field decides.
func _set_dec(st: Object, r: Dictionary, share_: float) -> void: st.dec = r.dec * share_ / (1.0 - 0.27 * Sim.wx.wetness)

# ------------------------------------------------------------------ every frame, only for aircraft that are rolling
func fast(dt: float) -> void:
	for id in roll.keys():
		var r: Dictionary = roll[id]; var ac: Aircraft = r.ac; var st: Variant = Sim.state_of(ac)
		if st == null: roll.erase(id); continue
		if r.off: _sliding(ac, st, r, dt); continue
		if not r.landing and not st.rejecting: r.v = st.v; continue
		var k := third_at(r.rw, Airport.rwy_local(r.rw, ac.pos).x); var c: int = sys.f.code(r.pair, k); var s := share_of(c, st)
		if st.v > 12.0: r.worst = mini(r.worst, c)
		if not r.landing and not r.has("told_stop"): r.told_stop = true; sys.note("ops", "%s stops its takeoff on runway %s, braking %s" % [ac.callsign, r.rw, AirportField.BRAKING[c]])
		if c < 6 or r.short:
			if not r.short and _last_chance(ac, st, r, s): return
			if r.short: s = maxf(s, 0.62)
			if not built_in(): _set_dec(st, r, s)
			var lim: float = r.dec * s * 1.15 * dt                      # no brake in the world is better than the ground under it
			if r.v - st.v > lim and r.v > 6.0: st.v = r.v - lim; st.a = -r.dec * s * 1.15
		elif not built_in(): st.dec = r.dec / (1.0 - 0.27 * Sim.wx.wetness)
		r.v = st.v

## The last turn-off comes closer and it is too fast for it. Returns true when it goes off the end.
func _last_chance(ac: Aircraft, st: Object, r: Dictionary, s: float) -> bool:
	var ln: float = Airport.RWY[r.rw].len; var x: float = Airport.rwy_local(r.rw, ac.pos).x
	if x < ln * 0.55: return false
	var exits: Array = Airport.exits(r.rw); var room: float = exits[-1].dist - 45.0 - x if r.landing else ln - 120.0 - x; var need: float = (st.v * st.v - 36.0) / (2.0 * maxf(room, 1.0))
	if need <= r.dec * s * 1.12: return false
	var al: Dictionary = sys.f.alarms.get("grip_" + r.pair, {}); var warned: bool = not al.is_empty() and sys.f.time - float(al.t) > WARNED_S
	if not warned or stuck != null or not r.landing: r.short = true; return false       # hard braking and a fright, no more
	if room > 60.0: return false
	_slide(ac, st, r); return true

# ------------------------------------------------------------------ off the end
func _slide(ac: Aircraft, st: Object, r: Dictionary) -> void:
	var rw: Dictionary = Airport.RWY[r.rw]; var d := Units.dir(rw.hdg); var x: float = Airport.rwy_local(r.rw, ac.pos).x; var s := share(ac, st, r.rw)
	var v_end := sqrt(maxf(16.0, st.v * st.v - 2.0 * r.dec * s * maxf(0.0, rw.len - x))); var over := clampf(v_end * v_end / (2.0 * GRASS), 25.0, 160.0)
	var g := ac.pos + Units.dir(ac.heading) * float(st.guide); g.y = 0.0
	Sim.ground._set_path(ac, st, [g, rw.thr + d * (float(rw.len) + over + float(st.guide))], ["", ""], [0.0, 0.0])
	st.stops = []; st.exit = {"name": "", "dist": 9000.0, "hs": false}; st.goal = ""; ac.taxi_nodes = []
	r.off = true; r.v = st.v; r.v0 = st.v; r.s0 = s; stuck = ac; _stuck_t = 0.0; slides += 1
	sys.note("ops", "%s cannot stop: runway %s, codes %s from the west, crews were told %s" % [ac.callsign, r.rw, [0, 1, 2].map(func(i): return sys.f.code(r.pair, i)), r.told])

func _sliding(ac: Aircraft, st: Object, r: Dictionary, dt: float) -> void:
	if r.has("done"): return
	var past: float = Airport.rwy_local(r.rw, ac.pos).x - Airport.RWY[r.rw].len
	st.v = maxf(2.2, r.v - (GRASS if past > 0.0 else r.dec * r.s0) * dt); r.v = st.v; st.a = -1.0
	if past < 0.0 or st.cum[-1] - st.s > 3.0 and r.v > 2.3: return
	r.done = true; st.v = 0.0; st.hold_cmd = true; ac.holding = true; ac.tags.excursion = true
	if ac.phase == P.LANDING_ROLL: Sim.set_phase(ac, P.VACATING)
	Radio.pilot_call(ac, &"PAN", {"text": "we have run off the end of runway " + r.rw, "intentions": "nobody is hurt, we need the fire crews and a tug"})
	sys.note("ops", "%s stands %d m past the end of runway %s" % [ac.callsign, roundi(past), r.rw]); sys.f.call_fire(2)
	var v: Variant = Sim.modules.get("vehicles"); if v != null: v.respond(ac)
	sys.close_runway(r.pair, "slide", "%s is off the end" % ac.callsign)
	Sim.raise_alert("alert", "excursion", "%s has slid off the end of runway %s" % [ac.callsign, r.rw], [ac], "slide%d" % ac.id, 60.0)
	sys.say_to_player("%s could not stop and slid off the end. Runway %s is closed until it is towed away." % [ac.callsign, r.pair], "bad")
	sys.points.slid(ac, r)

func second() -> void:
	var f := sys.f
	if stuck != null:
		_stuck_t += 1.0
		if roll.get(stuck.id, {}).has("done") and _stuck_t > TOW_S:
			var ac := stuck; var p: String = roll[ac.id].pair; stuck = null; roll.erase(ac.id)
			var v: Variant = Sim.modules.get("vehicles"); if v != null: v.recall()
			f.fire_return(0.0); sys.open_runway(p, "slide"); f.line.emit("ops", "%s has been towed away. Runway %s is free." % [ac.callsign, p], false); Sim.remove_aircraft(ac)
	for ac: Aircraft in Sim.aircraft:
		if ac.phase != P.FINAL or ac.approach_runway == "" or ac.emergency != "": continue
		var d := sys.final_nm(ac)
		if d < 4.2 and d > 1.0 and not _asked.has(ac.id): _asked[ac.id] = true; _judge(ac, d)
	for id in _asked.keys():
		var a: Aircraft = Sim.by_id(id); if a == null or a.phase != P.FINAL: _asked.erase(id)

## Before it is too late the crew compares the report with what its aircraft can do.
func _judge(ac: Aircraft, _d: float) -> void:
	var st: Variant = Sim.state_of(ac); var rw := ac.approach_runway; var told: Array = sys.f.told_codes(rw); var low: int = told.min()
	if st == null or low >= 6: return
	var c := Sim.wx.components(Airport.RWY[rw].hdg); var gust := maxf(0.0, Sim.wx.gust_kt - Sim.wx.wind_kt)
	var side := absf(c.y) * (1.0 + 0.4 * gust / maxf(Sim.wx.wind_kt, 1.0)); var lim: float = AirportField.CROSSWIND[low] * (0.6 if ac.type == "C172" else (0.85 if st.light else 1.0))
	var why := ""
	if side > lim: why = "too much crosswind for braking %s" % AirportField.BRAKING[low]
	elif not can_stop(ac, rw): why = "braking %s is not enough for us on this runway" % AirportField.BRAKING[low]
	if why == "": return
	sys.note("ops", "%s does not land on %s: %s" % [ac.callsign, rw, why]); sys.aids.around(ac, why)

# ------------------------------------------------------------------ how was it?
func _after(ac: Aircraft, r: Dictionary) -> void:
	if not r.landing: return
	var f := sys.f; var told: int = r.told.min(); var found: int = r.worst
	sys.note("ops", "%s landed on %s: was told %s, found %s" % [ac.callsign, r.rw, AirportField.BRAKING[told], AirportField.BRAKING[found]])
	var gap := told - found
	if r.short: Radio.pilot_call(ac, &"BRAKING", {"text": "we only just stopped, braking was %s" % AirportField.BRAKING[found], "pos": &"TWR"})
	elif gap >= 2: Radio.pilot_call(ac, &"BRAKING", {"text": "braking was %s, not %s as reported" % [AirportField.BRAKING[found], AirportField.BRAKING[told]], "pos": &"TWR"})
	elif gap != 0 and found < 6 and Sim.time - float(_said.get(r.pair, -999.0)) > 150.0: Radio.pilot_call(ac, &"BRAKING", {"text": "braking action %s" % AirportField.BRAKING[found], "pos": &"TWR"})
	else:
		if gap == 0: sys.points.told_right(ac, r)
		return
	_said[r.pair] = Sim.time; f.pilot_report(r.rw, ac.callsign)
	if gap >= 2: sys.points.told_wrong(ac, r)

func objection(ac: Aircraft, t: String, _cmd: Dictionary) -> String:
	if t in ["TAKEOFF", "LUAW"] and AirportField.SIDE.has(ac.assigned_runway) and sys.f.told_codes(ac.assigned_runway).min() == 0: return "there is no braking on that runway"
	return ""
