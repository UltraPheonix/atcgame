extends RefCounted
## The black box of the whole airport: the last five minutes of every aircraft (position, attitude, speed, phase, clearances),
## every radio call, alert, instruction and equipment failure, and a small bank of clips worth seeing again.
## Call attach() once and tick() after the simulation has moved; it follows Sim.time, so pauses and fast time need no care.
## Cost: about 0.02 ms a frame. Memory: bounded (WINDOW, CLIPS).

const Record := preload("res://inquiry/record.gd")
const P := Aircraft.Phase
const WINDOW := 300.0             ## s of movement kept
const ORDERS := 48                ## instructions kept per aircraft, however old
const EVENTS := 1800              ## events kept at most
const CLIPS := 10
const CLIP_BEFORE := 14.0
const CLIP_AFTER := 9.0
## Who gives an instruction. Anything else belongs to whoever has the aircraft.
const OWNER := {"CLEARANCE": &"DEL", "PUSHBACK": &"GND", "TAXI": &"GND", "TAXI_GATE": &"GND", "GIVE_WAY": &"GND", "CROSS": &"TWR", "LUAW": &"TWR", "TAKEOFF": &"TWR", "CANCEL_TAKEOFF": &"TWR",
	"LAND": &"TWR", "GO_AROUND": &"TWR", "CONTINUE": &"TWR", "EXIT": &"TWR", "APPROACH": &"APP", "CANCEL_APPROACH": &"APP"}
const SCREENS := {"radar_app": "Approach radar", "radar_twr": "Tower radar", "asde_twr": "Tower surface radar", "asde_gnd": "Ground surface radar", "command_twr": "Tower command screen", "command_app": "Approach command screen",
	"command_gnd": "Ground command screen", "strips_twr": "Tower strips", "weather": "Weather screen"}
const LIGHTS := {"09R/27L": "Runway lights 09R/27L", "09L/27R": "Runway lights 09L/27R", "twy": "Taxiway lights", "als": "Approach lights"}

signal very_close(info)           ## a near miss bad enough to be investigated: {a, b, t, d, h, v, kind, key}

var rec := Record.new()
var clips: Array = []             ## [{id, kind, title, text, good, score, t, t0, t1, ids, focus, rec}] best kept, weakest dropped
var best_streak := 0
var closest := {}                 ## the closest call so far: {a, b, t, d, h, v, text, ratio, kind}
var _live: Array = []             ## tracks of aircraft that exist now, in step with _acs
var _acs: Array[Aircraft] = []
var _now := 0.0
var _last_sync := -1
var _t_slow := 0.0
var _t_trim := 0.0
var _t_wx := -99.0
var _watch := {}                  ## alert key -> {a, b, kind, best, t, d, h, v, last, fired}
var _pending: Array = []          ## clips waiting for their last seconds
var _gear := {}                   ## equipment name -> "" or what is wrong
var _equipment_from = null       ## tests put a broken tower here
var _on := false
var _clip_id := 0

func _links() -> Array:
	var l := [[Bus.aircraft_added, _on_added], [Bus.aircraft_removed, _on_removed], [Bus.command_executed, _on_order], [Bus.command_rejected, _on_refused], [Bus.radio_message, _on_radio], [Bus.alert_raised, _on_alert],
		[Bus.alert_cleared, _on_alert_end], [Bus.phase_changed, _on_phase], [Bus.controller_changed, _on_controller], [Bus.score_event, _on_score], [Bus.emergency_started, _on_emergency], [Bus.runway_config_changed, _on_runways]]
	for s in [["readback_error", _on_wrong], ["readback_corrected", _on_corrected], ["readback_missed", _on_missed], ["no_answer", _on_no_answer]]:
		if Radio.has_signal(s[0]): l.append([Signal(Radio, s[0]), s[1]])
	return l

func attach() -> void:
	if _on: return
	_on = true
	for c in _links(): c[0].connect(c[1])
	reset()

func detach() -> void:
	if not _on: return
	_on = false
	for c in _links():
		if c[0].is_connected(c[1]): c[0].disconnect(c[1])

## Starts an empty tape for a new shift.
func reset() -> void:
	rec = Record.new(); clips.clear(); best_streak = 0; closest = {}; _live.clear(); _acs.clear(); _watch.clear(); _pending.clear(); _gear.clear()
	_now = Sim.time; rec.from = _now; rec.to = _now; _last_sync = -1; _t_slow = 0.0; _t_trim = _now; _t_wx = -99.0
	for ac in Sim.aircraft: _on_added(ac)

# ------------------------------------------------------------------ the tape
func tick() -> void:
	var now: float = Sim.time
	if now < _now - 0.01: reset(); return
	if now == _now and not _live.is_empty(): return
	_now = now; rec.to = now
	for i in _live.size():
		var tr: Record.Track = _live[i]
		if tr.due <= now: _sample(tr, _acs[i], now)
	if not _watch.is_empty(): _watch_pairs(now)
	if now - _t_slow >= 1.0: _t_slow = now; _slow(now)

func _bits(ac: Aircraft) -> int:
	var l: Dictionary = ac.lights
	var b := (1 if ac.on_ground else 0) | (2 if ac.engines_on else 0) | (4 if l.nav else 0) | (8 if l.beacon else 0) | (16 if l.strobe else 0) | (32 if l.landing else 0) | (64 if l.taxi else 0)
	return b | (clampi(roundi(ac.spoilers * 7.0), 0, 7) << 8) | (clampi(roundi(ac.reverse * 7.0), 0, 7) << 11)

func _sample(tr: Record.Track, ac: Aircraft, now: float) -> void:
	var b := _bits(ac); var p := ac.pos
	var every := 0.2
	if ac.on_ground:
		var st = Sim.state_of(ac)
		if st != null and st.on_rwy != "": b |= (1 if st.on_rwy == "09R/27L" else 2) << 14
		if ac.gs < 0.05 and ac.phase != P.TAKEOFF_ROLL: every = 0.5
		elif ac.gs < 45.0: every = 0.25
	else:
		var far := maxf(absf(p.x), absf(p.z))
		if far > 45000.0: every = 1.0
		elif far > 16000.0: every = 0.5
	tr.due = now + every
	var n := tr.buf.size()
	if every == 0.5 and ac.on_ground and n >= 32: # standing still: stretch the last sample instead of adding another
		if tr.buf[n - 16 + 1] == p.x and tr.buf[n - 32 + 1] == p.x and tr.buf[n - 16 + 3] == p.z and tr.buf[n - 16 + 4] == ac.heading and int(tr.buf[n - 16 + 15]) == b and int(tr.buf[n - 32 + 15]) == b and int(tr.buf[n - 16 + 11]) == ac.phase:
			tr.buf[n - 16] = now
			if now >= tr.due_state: _state(tr, ac, now)
			return
	tr.buf.append_array(PackedFloat32Array([now, p.x, p.y, p.z, ac.heading, ac.track, ac.pitch, ac.bank, ac.ias, ac.gs, ac.vs, ac.phase, ac.gear, ac.flaps, ac.thrust, b]))
	if now >= tr.due_state: _state(tr, ac, now)

## What it has been cleared to do. Only written down when something changed.
func _state(tr: Record.Track, ac: Aircraft, now: float) -> void:
	tr.due_state = now + 1.0
	var l: Dictionary = tr.states[-1] if not tr.states.is_empty() else {}
	if not l.is_empty() and l.controller == ac.controller and l.heading == ac.asg_heading and l.alt == ac.asg_alt and l.speed == ac.asg_speed and l.fix == ac.direct_fix and l.appr == ac.approach_runway and l.land == ac.cleared_land \
			and l.takeoff == ac.cleared_takeoff and l.luaw == ac.luaw and l.runway == ac.assigned_runway and l.request == ac.request and l.emergency == ac.emergency and l.est == ac.established: return
	tr.states.append({"t": now, "controller": ac.controller, "heading": ac.asg_heading, "alt": ac.asg_alt, "speed": ac.asg_speed, "fix": ac.direct_fix, "appr": ac.approach_runway, "kind": ac.approach_kind, "est": ac.established, "land": ac.cleared_land,
		"takeoff": ac.cleared_takeoff, "luaw": ac.luaw, "runway": ac.assigned_runway, "request": ac.request, "emergency": ac.emergency, "fuel": ac.fuel_min})
	if tr.states.size() > 90: tr.states = tr.states.slice(30)

func _event(kind: String, ids: Array, d := {}) -> Dictionary:
	d.t = Sim.time; d.kind = kind; d.ids = ids
	rec.events.append(d)
	return d

func _slow(now: float) -> void:
	if now - _t_wx >= 10.0:
		_t_wx = now; var w = Sim.wx
		rec.weather.append({"t": now, "vis": w.vis_sm, "ceiling": w.ceiling_ft, "rvr": w.rvr_ft, "wind_dir": w.wind_dir, "wind_kt": w.wind_kt, "gust": w.gust_kt, "cover": w.cover, "precip": w.precip, "rate": w.precip_rate, "thunder": w.thunder, "high": w.high, "wet": w.wetness, "hour": Sim.hour, "dark": Almanac.dark(Sim.day_no, Sim.hour), "speed": Sim.day_speed, "vmc": w.is_vmc()})
	best_streak = maxi(best_streak, int(Sim.score.get("streak", 0)))
	_equipment()
	_closest_on_final()
	_near_the_runway()
	for c in _pending.duplicate():
		if now >= c.t1: _pending.erase(c); _bank(c)
	if now - _t_trim >= 20.0: _t_trim = now; _trim(now - WINDOW)

func _trim(old: float) -> void:
	var i := 0
	while i < rec.events.size() and rec.events[i].t < old: i += 1
	i = maxi(i, rec.events.size() - EVENTS)
	if i > 0: rec.events = rec.events.slice(0, i).filter(func(e): return e.kind == "emergency" and e.ids.any(func(k): return rec.tracks.has(k) and not rec.tracks[k].gone)) + rec.events.slice(i)      # since when somebody is in trouble stays known
	while rec.weather.size() > 2 and rec.weather[1].t < old: rec.weather.pop_front()
	rec.from = maxf(rec.from, old)
	for id in rec.tracks.keys():
		var tr: Record.Track = rec.tracks[id]
		if tr.gone and tr.last_t() < old: rec.tracks.erase(id); continue
		var k := tr.at(old) # the sample before the edge stays, so that the edge itself can still be asked for
		if k > 60 or k > 0 and tr.gone: tr.buf = tr.buf.slice(k * 16); tr._hint = 0
		while tr.states.size() > 1 and tr.states[1].t < old: tr.states.pop_front()

# ------------------------------------------------------------------ who and what
func _on_added(ac: Aircraft) -> void:
	if rec.tracks.has(ac.id) and not rec.tracks[ac.id].gone: return
	var tr := Record.Track.new()
	tr.id = ac.id; tr.callsign = ac.callsign; tr.spoken = ac.spoken_callsign; tr.type = ac.type; tr.airline = ac.airline; tr.reg = ac.reg; tr.wake = ac.wake(); tr.is_arrival = ac.is_arrival; tr.stand = ac.stand; tr.pax = ac.pax
	tr.due = Sim.time + 0.02 * (ac.id % 10) # spread over the frames
	rec.tracks[ac.id] = tr; _live.append(tr); _acs.append(ac)

func _on_removed(ac: Aircraft) -> void:
	var i := _acs.find(ac)
	if i < 0: return
	_live[i].gone = true; _live.remove_at(i); _acs.remove_at(i)

func _on_order(ac: Aircraft, cmd: Dictionary) -> void:
	var tr: Record.Track = rec.tracks.get(ac.id)
	if tr == null: return
	var had: Dictionary = tr.states[-1] if not tr.states.is_empty() else {}
	var pos: StringName = OWNER.get(cmd.get("t", ""), had.get("controller", ac.controller))
	if not OWNER.has(cmd.get("t", "")) and pos == &"CTR": pos = &"APP"
	var e := _event("order", [ac.id], {"cs": ac.callsign, "cmd": cmd.duplicate(true), "pos": pos, "by": "you" if Game.is_player(pos) else "colleague", "before": had})
	tr.orders.append(e)
	if tr.orders.size() > ORDERS: tr.orders.pop_front()
	tr.due = 0.0; tr.due_state = 0.0 # write down at once where it was and what changed

func _on_refused(ac: Aircraft, cmd: Dictionary, why: String) -> void:
	if ac != null: _event("refused", [ac.id], {"cs": ac.callsign, "cmd": cmd.duplicate(true), "why": why, "pos": ac.controller, "by": "you" if Game.is_player(ac.controller) else "colleague"})

func _on_radio(m: Dictionary) -> void:
	_event("radio", [m.get("ac_id", -1)], {"from": m.get("from", ""), "cs": m.get("callsign", ""), "pos": m.get("pos", &""), "text": str(m.get("text", "")), "dur": float(m.get("dur", 2.0)), "what": m.get("kind", &""), "player": m.get("player", false), "error": m.get("error", false), "spoken": str(m.get("spoken", "")), "voice": _voice_of(m)})

## Whose voice it was, so that a replay can say it again.
func _voice_of(m: Dictionary) -> int:
	var ac := Sim.by_id(int(m.get("ac_id", -1)))
	return ac.voice if ac != null and m.get("from", "") == "PILOT" else -1

func _ids(list: Array) -> Array:
	return list.filter(func(a): return a != null).map(func(a): return a.id if a is Aircraft else int(a))

func _on_alert(al: Dictionary) -> void:
	var ids := _ids(al.get("ac", []))
	for i in range(rec.events.size() - 1, -1, -1): # the same alarm getting worse
		var e: Dictionary = rec.events[i]
		if e.kind == "alert" and e.key == al.id and e.end == INF: e.steps.append([Sim.time, al.level, al.text]); e.level = al.level; e.what = al.kind; e.text = al.text; _watch_alert(al, ids); return
	_event("alert", ids, {"key": al.id, "level": al.level, "what": al.kind, "text": al.text, "end": INF, "steps": [[Sim.time, al.level, al.text]]})
	_watch_alert(al, ids)

func _on_alert_end(id: String) -> void:
	for i in range(rec.events.size() - 1, -1, -1):
		var e: Dictionary = rec.events[i]
		if e.kind == "alert" and e.key == id and e.end == INF: e.end = Sim.time; break
	if _watch.has(id): _watch[id].until = Sim.time + 12.0

func _on_phase(ac: Aircraft, old: int, now: int) -> void:
	var tr: Record.Track = rec.tracks.get(ac.id)
	if tr != null: tr.due = 0.0; tr.due_state = 0.0
	_event("phase", [ac.id], {"cs": ac.callsign, "old": old, "now": now, "why": _go_around_reason(ac) if now == P.GO_AROUND else ""})
	if now == P.LANDING_ROLL or now == P.CLIMB and old == P.TAKEOFF_ROLL: _fine_moment(ac, now)

func _go_around_reason(ac: Aircraft) -> String:
	var st = Sim.state_of(ac)
	return str(st.ga_reason) if st != null and "ga_reason" in st else ""

func _on_controller(ac: Aircraft, old: StringName, now: StringName) -> void:
	_event("controller", [ac.id], {"cs": ac.callsign, "old": old, "now": now})
func _on_emergency(ac: Aircraft, kind) -> void:
	_event("emergency", [ac.id] if ac != null else [], {"cs": ac.callsign if ac != null else "", "what": str(kind)})
func _on_runways(c: Dictionary) -> void:
	_event("runways", [], {"arr": c.get("arr", []), "dep": c.get("dep", [])})
func _on_wrong(ac: Aircraft, i: Dictionary) -> void: _event("readback", [ac.id], {"cs": ac.callsign, "state": "wrong", "key": i.get("key", ""), "right": i.get("right"), "wrong": i.get("wrong")})
func _on_corrected(ac: Aircraft, i: Dictionary) -> void: _event("readback", [ac.id], {"cs": ac.callsign, "state": "corrected", "key": i.get("key", ""), "right": i.get("right"), "wrong": i.get("wrong")})
func _on_missed(ac: Aircraft, i: Dictionary) -> void:
	_event("readback", [ac.id], {"cs": ac.callsign, "state": "missed", "key": i.get("key", ""), "right": i.get("right"), "wrong": i.get("wrong")})
	var tr: Record.Track = rec.tracks.get(ac.id)
	if tr == null: return
	for k in range(tr.orders.size() - 1, -1, -1):
		if tr.orders[k].cmd.get("t", "") == i.get("cmd", {}).get("t", "?"): tr.orders[k].meant = i.cmd.duplicate(true); tr.orders[k].misread = i.get("key", ""); return
func _on_no_answer(ac: Aircraft, pos: StringName) -> void:
	if ac != null: _event("no_answer", [ac.id], {"cs": ac.callsign, "pos": pos})

func _on_score(ev: Dictionary) -> void:
	var ac = ev.get("ac"); var pts := int(ev.get("points", 0))
	_event("score", [ac.id] if ac is Aircraft else [], {"points": pts, "text": str(ev.get("text", "")), "what": str(ev.get("kind", ""))})
	if pts >= 40 and ac is Aircraft and rec.tracks.has(ac.id): keep("best", str(ev.get("text", "")), "", 60.0 + pts, [ac.id])

# ------------------------------------------------------------------ equipment
func _equipment() -> void:
	var b = _equipment_from if _equipment_from != null else Game.building
	if b == null or not b.has_method("screen"): return
	for id in SCREENS:
		var s: Dictionary = b.screen(id); _gear_state(SCREENS[id], "" if s.state == "ok" else ("had no power" if s.state == "dark" else "had no picture: %s was down" % str(s.feed).to_lower()), id)
	for p in Airport.POSITIONS:
		var r: Dictionary = b.radio(p); _gear_state("%s radio" % Airport.POSITION_NAMES[p], "" if r.ok else str(r.why), "radio_" + String(p).to_lower())
	for k in LIGHTS: _gear_state(LIGHTS[k], "" if b.airfield_light(k) else "were out", "lights_" + k)

func _gear_state(what: String, why: String, id: String) -> void:
	if _gear.get(what, "") == why: return
	if why == "":
		for i in range(rec.events.size() - 1, -1, -1):
			if rec.events[i].kind == "equipment" and rec.events[i].what == what and rec.events[i].end == INF: rec.events[i].end = Sim.time; break
	else: _event("equipment", [], {"what": what, "text": why, "id": id, "end": INF})
	_gear[what] = why

# ------------------------------------------------------------------ close calls
func _watch_alert(al: Dictionary, ids: Array) -> void:
	if ids.size() < 2 or not str(al.kind) in ["conflict", "separation loss", "runway incursion", "wake"]: return
	var w: Dictionary = _watch.get_or_add(al.id, {"a": ids[0], "b": ids[1], "kind": al.kind, "t": Sim.time, "d": INF, "h": INF, "v": INF, "start": Sim.time, "until": INF, "fired": false, "text": al.text, "next": 0.0})
	w.kind = al.kind; w.until = INF

## Two on the same runway, one of them fast: watched even when no alarm has sounded yet.
func _near_the_runway() -> void:
	for a in _acs:
		if a.gs < 60.0 or a.pos.y > 150.0 or absf(a.pos.x) > 3200.0 or not a.phase in [P.FINAL, P.GO_AROUND, P.LANDING_ROLL, P.TAKEOFF_ROLL, P.CLIMB]: continue
		for k in Airport.PAIRS:
			if absf(a.pos.z - Airport.PAIRS[k].z) > 70.0: continue
			for b in _acs:
				if b == a or not b.on_ground or absf(b.pos.x - a.pos.x) > 1500.0 or absf(b.pos.z - a.pos.z) > 110.0: continue
				var st = Sim.state_of(b)
				if st == null or st.on_rwy != k or (b.pos - a.pos).dot(Units.dir(a.track)) < 0.0: continue
				var key := "own%d:%d" % [mini(a.id, b.id), maxi(a.id, b.id)]
				if not _watch.has(key): _watch[key] = {"a": a.id, "b": b.id, "kind": "runway incursion", "t": Sim.time, "d": INF, "h": INF, "v": INF, "start": Sim.time, "until": Sim.time + 30.0, "fired": false, "text": "%s and %s on the same runway" % [a.callsign, b.callsign], "next": 0.0}

func _watch_pairs(now: float) -> void:
	for k in _watch.keys():
		var w: Dictionary = _watch[k]
		if now < w.next: continue
		w.next = now + 0.1
		var a: Aircraft = Sim.by_id(w.a); var b: Aircraft = Sim.by_id(w.b)
		if a == null or b == null or a.phase == P.CRASHED or b.phase == P.CRASHED: _watch.erase(k); continue
		var h := Units.dist_h(a.pos, b.pos); var v := absf(a.pos.y - b.pos.y) * Units.FT_PER_M; var d := a.pos.distance_to(b.pos)
		if d < w.d: w.d = d; w.h = h; w.v = v; w.t = now; w.fast = maxf(a.gs, b.gs); w.air = not a.on_ground and not b.on_ground; w.ground = a.on_ground and b.on_ground
		elif not w.fired and (now - w.t > 3.0 or d > w.d + 400.0): w.fired = true; _passed(w)
		if now > w.until or now - w.start > 240.0: _watch.erase(k)

## They have gone past each other: how close was it?
func _passed(w: Dictionary) -> void:
	var r := severity(w)
	if closest.is_empty() or r < closest.ratio:
		closest = {"a": w.a, "b": w.b, "t": w.t, "d": w.d, "h": w.h, "v": w.v, "kind": w.kind, "ratio": r, "text": w.text}
		if r < 1.0: keep("closest", _close_title(w), "", 50.0 * (1.0 - r) + 10.0, [w.a, w.b], w.t, false)
	if r < 0.2: very_close.emit({"a": w.a, "b": w.b, "t": w.t, "d": w.d, "h": w.h, "v": w.v, "kind": w.kind})

## 0 = touching, 1 = as close as the rules allow. Under 0.2 it was luck.
static func severity(w: Dictionary) -> float:
	if w.get("air", true): return minf(maxf(w.h / 5556.0, w.v / 1000.0), sqrt(pow(w.h / 1500.0, 2.0) + pow(w.v / 500.0, 2.0)))
	if w.get("fast", 0.0) < 40.0: return 1.0
	return clampf((w.d - 35.0) / 350.0, 0.0, 1.0)

func _close_title(w: Dictionary) -> String:
	var ta: Record.Track = rec.tracks.get(w.a); var tb: Record.Track = rec.tracks.get(w.b)
	if ta == null or tb == null: return w.text
	return "%s and %s" % [ta.callsign, tb.callsign]

## With no alert all shift the closest call is the tightest pair on final.
func _closest_on_final() -> void:
	if Sim.separation == null or not ("final_gaps" in Sim.separation): return
	for g in Sim.separation.final_gaps:
		var r: float = maxf(g.nm / maxf(g.need, 0.1), 1.0)
		if closest.is_empty() or r < closest.ratio - 0.01: closest = {"a": g.trail.id, "b": g.lead.id, "t": Sim.time, "d": g.nm * 1852.0, "h": g.nm * 1852.0, "v": absf(g.trail.pos.y - g.lead.pos.y) * Units.FT_PER_M, "kind": "final", "ratio": r, "text": "%s %.1f miles behind %s" % [g.trail.callsign, g.nm, g.lead.callsign]}

# ------------------------------------------------------------------ moments worth seeing again
## A landing or takeoff that looked good or was timed well.
func _fine_moment(ac: Aircraft, now: int) -> void:
	if not Game.is_player(&"TWR") and not Game.is_player(&"APP") or ac.phase == P.CRASHED: return
	var golden := 1.0 if absf(Almanac.sun_alt(Sim.day_no, Sim.hour) - 4.0) < 9.0 and Sim.wx.cover < 0.85 else 0.0
	var big: bool = ac.wake() == "H"
	if now == P.LANDING_ROLL:
		if ac.emergency != "": keep("best", "%s is down safely" % ac.callsign, "It landed with %s. You kept the way clear." % emergency_words(ac.emergency), 160.0, [ac.id]); return
		var pair: String = Airport.RWY[ac.approach_runway].pair if Airport.RWY.has(ac.approach_runway) else ""
		var log_: Dictionary = Sim.separation.dep_log.get(pair, {})
		if not log_.is_empty() and Sim.time - log_.time < 70.0 and rec.tracks.has(log_.id) and Game.is_player(&"TWR"):
			keep("best", "%s out, %s in" % [log_.callsign, ac.callsign], "You used a gap of %d seconds between a takeoff and a landing." % roundi(Sim.time - log_.time), 95.0 - (Sim.time - log_.time) * 0.4 + golden * 6.0, [ac.id, log_.id], -1.0, true, 26.0); return
		keep("best", "%s touches down" % ac.callsign, _landing_words(ac), 14.0 + golden * 14.0 + (10.0 if big else 0.0) + clampf(6.0 + float(ac.tags.get("touchdown_fpm", -200.0)) / 50.0, 0.0, 5.0), [ac.id])
	elif Game.is_player(&"TWR"): keep("best", "%s lifts off" % ac.callsign, "%s for %s." % [ac.perf().name, ac.dest_name] if ac.dest_name != "" else "", 11.0 + golden * 14.0 + (12.0 if big else 0.0), [ac.id])

func _landing_words(ac: Aircraft) -> String:
	var fpm := absf(float(ac.tags.get("touchdown_fpm", 0.0)))
	return "%s, %s on runway %s." % [ac.perf().name, "a soft landing" if fpm < 130.0 else ("a firm landing" if fpm > 330.0 else "a clean landing"), ac.approach_runway]

static func emergency_words(k: String) -> String:
	return {"engine": "an engine out", "medical": "a sick passenger on board", "fuel": "very little fuel", "radio": "a dead radio", "gear": "a gear problem", "bird": "bird damage", "hydraulic": "a hydraulic failure"}.get(k, "an emergency")

## Asks for a clip around a moment. It is cut when its last seconds have happened, and only kept if it is among the best.
func keep(kind: String, title: String, text: String, score: float, ids: Array, t := -1.0, good := true, before := CLIP_BEFORE) -> void:
	if t < 0.0: t = Sim.time
	for c in clips + _pending:
		if c.kind == kind and absf(c.t - t) < 12.0 and c.ids.any(func(i): return ids.has(i)):
			if score <= c.score: return
			c.score = score; c.title = title; c.text = text; c.ids = ids; return
	if clips.size() >= CLIPS and score <= _weakest(kind).get("score", INF) : return
	_pending.append({"id": _clip_id, "kind": kind, "title": title, "text": text, "good": good, "score": score, "t": t, "t0": t - before, "t1": t + CLIP_AFTER, "ids": ids.duplicate(), "focus": ids[0], "hour": Sim.hour}); _clip_id += 1

func _weakest(kind: String) -> Dictionary:
	var w := {}
	for c in clips:
		if c.kind != kind and clips.filter(func(x): return x.kind == c.kind).size() < 3: continue
		if w.is_empty() or c.score < w.score: w = c
	return w

func _bank(c: Dictionary) -> void:
	if c.kind != "crash" and Sim.crashed: return
	c.t0 = maxf(c.t0, rec.from)
	var where := Vector3.ZERO
	if rec.tracks.has(c.focus): where = rec.tracks[c.focus].pos(c.t)
	var ids := []
	for k in rec.tracks: if c.ids.has(k) or rec.tracks[k].pos(c.t).distance_to(where) < 5000.0: ids.append(k)
	c.rec = rec.cut(c.t0, c.t1, ids)
	for k in c.rec.tracks: c.rec.tracks[k].orders = []; c.rec.tracks[k].states = c.rec.tracks[k].states.slice(-3)
	c.rec.events = c.rec.events.filter(func(e): return e.kind in ["radio", "alert"] and e.ids.any(func(i): return c.ids.has(i)))
	clips.append(c)
	if clips.size() > CLIPS: clips.erase(_weakest(""))

## Everything needed after the shift has stopped: finishes the clips that were still running.
func finish() -> void:
	for c in _pending: c.t1 = minf(c.t1, Sim.time); if c.t1 - c.t0 > 6.0: _bank(c)
	_pending.clear()

func best(kind := "best") -> Dictionary:
	var b := {}
	for c in clips: if c.kind == kind and (b.is_empty() or c.score > b.score): b = c
	return b

## A frozen copy of the whole tape.
func snapshot(t0 := -1.0, t1 := -1.0) -> RefCounted:
	return rec.cut(rec.from if t0 < 0.0 else t0, rec.to if t1 < 0.0 else t1)

func bytes() -> int:
	var b := rec.bytes()
	for c in clips: b += c.rec.bytes()
	return b
