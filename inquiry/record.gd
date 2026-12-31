extends RefCounted
## What the flight data recorder and the tower tapes hold: where every aircraft was, what was said, what the screens warned about.
## The live recorder (recorder.gd) keeps one that forgets everything older than its window; clips and investigations are cut from it.
## Pure data with questions you can ask it. It never looks at the running simulation.

const P := Aircraft.Phase
const N := 16                     ## numbers in one sample
enum { T, X, Y, Z, HDG, TRK, PITCH, BANK, IAS, GS, VS, PHASE, GEAR, FLAPS, THRUST, BITS }
const PAIRS := ["", "09R/27L", "09L/27R"]

## Everything known about one aircraft.
class Track:
	var id := 0
	var callsign := ""; var spoken := ""; var type := "A320"; var airline := ""; var reg := ""; var wake := "M"
	var is_arrival := false; var stand := ""; var pax := 0
	var buf := PackedFloat32Array()
	var orders: Array = []        ## [{t, cmd, pos, by, before, ok}] every instruction it was given, oldest first
	var states: Array = []        ## [{t, controller, heading, alt, speed, fix, appr, land, takeoff, luaw, runway, request, emergency, pair...}] whenever one of them changed
	var due := 0.0                ## recorder only: next sample
	var due_state := 0.0
	var gone := false
	var _hint := 0

	func size() -> int:
		return buf.size() / N
	func first_t() -> float:
		return buf[T] if not buf.is_empty() else INF
	func last_t() -> float:
		return buf[buf.size() - N + T] if not buf.is_empty() else -INF

	## Index of the last sample at or before t (0 when t is earlier than all of them).
	func at(t: float) -> int:
		var n := buf.size() / N
		if n < 2: return 0
		var i := clampi(_hint, 0, n - 1)
		if buf[i * N] <= t:
			while i + 1 < n and buf[(i + 1) * N] <= t:
				i += 1
				if i - _hint > 12: break
			if i + 1 >= n or buf[(i + 1) * N] > t: _hint = i; return i
		var lo := 0; var hi := n - 1
		while lo < hi:
			var m := (lo + hi + 1) >> 1
			if buf[m * N] <= t: lo = m
			else: hi = m - 1
		_hint = lo
		return lo

	func pos(t: float) -> Vector3:
		var n := buf.size() / N
		if n == 0: return Vector3.ZERO
		var i := at(t) * N
		var a := Vector3(buf[i + X], buf[i + Y], buf[i + Z])
		if i + N >= buf.size() or t <= buf[i]: return a
		var h := buf[i + N] - buf[i]
		if h <= 0.0001: return a
		var b := Vector3(buf[i + N + X], buf[i + N + Y], buf[i + N + Z])
		var u := clampf((t - buf[i]) / h, 0.0, 1.0)
		if h > 2.5: return a.lerp(b, u)
		# through both points with both speeds, so that a turn stays round and nothing jerks
		var va := Units.dir(buf[i + TRK]) * buf[i + GS] * Units.MS_PER_KT; va.y = buf[i + VS] / 196.85
		var vb := Units.dir(buf[i + N + TRK]) * buf[i + N + GS] * Units.MS_PER_KT; vb.y = buf[i + N + VS] / 196.85
		if a.distance_squared_to(b) < 0.0004: return a
		if absf(va.length() * h - a.distance_to(b)) > 0.35 * a.distance_to(b) + 0.4: return a.lerp(b, u) # pushed back, stopped dead: the speeds do not describe the path
		var u2 := u * u; var u3 := u2 * u
		return a * (2.0 * u3 - 3.0 * u2 + 1.0) + va * h * (u3 - 2.0 * u2 + u) + b * (3.0 * u2 - 2.0 * u3) + vb * h * (u3 - u2)

	## One value of the sample at t; angles and whole numbers are taken from the sample before.
	func val(t: float, k: int) -> float:
		if buf.is_empty(): return 0.0
		var i := at(t) * N
		if i + N >= buf.size() or t <= buf[i] or k == PHASE or k == BITS: return buf[i + k]
		var u := clampf((t - buf[i]) / maxf(buf[i + N] - buf[i], 0.001), 0.0, 1.0)
		if k == HDG or k == TRK: return fposmod(buf[i + k] + Units.turn(buf[i + k], buf[i + N + k]) * u, 360.0)
		return lerpf(buf[i + k], buf[i + N + k], u)

	func phase(t: float) -> int:
		return int(val(t, PHASE))
	func on_ground(t: float) -> bool:
		return int(val(t, BITS)) & 1 == 1
	## The runway pair it stands on or rolls over, "" when none.
	func on_runway(t: float) -> String:
		return PAIRS[clampi((int(val(t, BITS)) >> 14) & 3, 0, 2)]
	func alt(t: float) -> float:
		return Units.alt_ft(pos(t).y)
	func velocity(t: float) -> Vector3:
		var v := Units.dir(val(t, TRK)) * val(t, GS) * Units.MS_PER_KT; v.y = val(t, VS) / 196.85
		return v

	func state(t: float) -> Dictionary:
		var out := {}
		for s in states:
			if s.t > t + 0.001: break
			out = s
		return out if not out.is_empty() else (states[0] if not states.is_empty() else {})

	func copy_meta() -> Track:
		var c := Track.new()
		for k in ["id", "callsign", "spoken", "type", "airline", "reg", "wake", "is_arrival", "stand", "pax", "gone"]: c.set(k, get(k))
		return c

	func perf() -> Dictionary:
		return AircraftTypes.get_type(type)

	## Puts an aircraft where this track says it was.
	func pose(ac: Aircraft, t: float) -> void:
		if buf.is_empty(): return
		var i := at(t) * N; var bits := int(buf[i + BITS])
		ac.pos = pos(t); ac.heading = val(t, HDG); ac.track = val(t, TRK); ac.pitch = val(t, PITCH); ac.bank = val(t, BANK)
		ac.ias = val(t, IAS); ac.gs = val(t, GS); ac.vs = val(t, VS); ac.gear = val(t, GEAR); ac.flaps = val(t, FLAPS); ac.thrust = val(t, THRUST)
		ac.phase = int(buf[i + PHASE]) as Aircraft.Phase
		ac.on_ground = bits & 1 == 1; ac.engines_on = bits & 2 != 0
		ac.lights.nav = bits & 4 != 0; ac.lights.beacon = bits & 8 != 0; ac.lights.strobe = bits & 16 != 0; ac.lights.landing = bits & 32 != 0; ac.lights.taxi = bits & 64 != 0
		ac.spoilers = float((bits >> 8) & 7) / 7.0; ac.reverse = float((bits >> 11) & 7) / 7.0

var tracks := {}                  ## aircraft id -> Track
var events: Array = []            ## oldest first: {t, kind, ids, ...}; kinds: order radio alert readback no_answer phase controller equipment weather runways score emergency
var weather: Array = []           ## [{t, vis, ceiling, rvr, wind_dir, wind_kt, gust, cover, precip, wet, hour, vmc}]
var from := 0.0
var to := 0.0

func track(id: int) -> Track:
	return tracks.get(id)

func find(callsign: String) -> Track:
	for k in tracks: if tracks[k].callsign == callsign: return tracks[k]
	return null

func of(kind: String) -> Array:
	return events.filter(func(e): return e.kind == kind)

func about(ids: Array, kind := "") -> Array:
	return events.filter(func(e): return (kind == "" or e.kind == kind) and e.ids.any(func(i): return ids.has(i)))

## Clock time 0..24 at a moment of the record; in endless play the clock runs faster than the aircraft.
func clock_at(t: float, else_hour := 12.0) -> float:
	var w := weather_at(t); return fposmod(w.hour + (t - w.t) * w.get("speed", 1.0) / 3600.0, 24.0) if not w.is_empty() else else_hour

func weather_at(t: float) -> Dictionary:
	var w := {}
	for x in weather:
		if x.t > t and not w.is_empty(): break
		w = x
	return w

## True distance between two aircraft at one moment.
func gap(a: int, b: int, t: float) -> float:
	return tracks[a].pos(t).distance_to(tracks[b].pos(t)) if tracks.has(a) and tracks.has(b) else INF

## When two aircraft were closest between t0 and t1: {t, d (m, true), h (m, level), v (ft)}
func closest(a: int, b: int, t0: float, t1: float, step := 0.2) -> Dictionary:
	var best := {"t": t0, "d": INF, "h": INF, "v": INF}
	if not tracks.has(a) or not tracks.has(b): return best
	var ta: Track = tracks[a]; var tb: Track = tracks[b]; var t := maxf(t0, maxf(ta.first_t(), tb.first_t())); var end := minf(t1, minf(ta.last_t(), tb.last_t()))
	while t <= end + 0.001:
		var p := ta.pos(t); var q := tb.pos(t); var d := p.distance_to(q)
		if d < best.d: best = {"t": t, "d": d, "h": Units.dist_h(p, q), "v": absf(p.y - q.y) * Units.FT_PER_M}
		t += step
	return best

## A copy of a stretch of time. ids = only these aircraft ([] = all of them).
func cut(t0: float, t1: float, ids := []) -> RefCounted:
	var r = get_script().new()
	r.from = t0; r.to = t1
	for k in tracks:
		if not ids.is_empty() and not ids.has(k): continue
		var s: Track = tracks[k]
		if s.buf.is_empty() or s.first_t() > t1 or (s.gone and s.last_t() < t0): continue
		var c := s.copy_meta()
		var i := s.at(t0); var j := mini(s.at(t1) + 2, s.size())
		c.buf = s.buf.slice(i * N, j * N); c.orders = s.orders.duplicate(); c.states = s.states.duplicate()
		r.tracks[k] = c
	r.events = events.filter(func(e): return e.t >= t0 - 0.01 and e.t <= t1 + 0.01 or e.kind == "alert" and e.t < t0 and e.end > t0 or e.kind == "emergency" and e.t < t0)
	for w in weather: if w.t <= t1: r.weather.append(w)
	return r

func bytes() -> int:
	var b := 0
	for k in tracks: b += tracks[k].buf.size() * 4 + tracks[k].orders.size() * 400 + tracks[k].states.size() * 500
	return b + events.size() * 500
