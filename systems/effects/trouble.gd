class_name SystemTrouble
extends RefCounted
## Things that go wrong in the tower, and why. Nothing comes out of the blue: lightning makes the lights flicker before it takes the mains,
## a tired fan whines before its computer stops, the cooling rattles, the voltage sags when too much is switched on. During that warning the
## player can often prevent the failure. One large trouble at a time; a technician sorts out whatever is left alone too long, without points.
##
##   trigger(kind, opts)     starts one now, for scripts. False when it cannot (unknown, already running, another large one running)
##   warn(kind, seconds)     starts with its warning, the way it happens by itself
##   running                 the troubles going on: [{kind, title, large, t, solved, phase "warning" | "on"}]
##   rattle, whine           0..1 for the sound of the cooling and of a server fan

signal started(kind)
signal solved(kind, seconds, points)
signal ended(kind, how)                  ## "solved" | "prevented" | "passed" | "technician"

## large, first career stage, points for a quick recovery, s that count as quick, s until the technician comes, failures an hour (stage 4, normal), warning in words
const KINDS := {
	"power_cut": {"title": "Power cut", "large": true, "stage": 2, "points": 15, "par": 20.0, "help": 420.0, "rate": 0.12, "warn": "The lights flicker: the mains is not steady. The generator key should be on AUTO."},
	"power_cut_gen_fails": {"title": "Power cut, no generator", "large": true, "stage": 3, "points": 60, "par": 75.0, "help": 600.0, "rate": 0.05, "warn": "The lights flicker: the mains is not steady. The generator key should be on AUTO."},
	"server_hang": {"title": "Computer stopped", "large": false, "stage": 1, "points": 25, "par": 90.0, "help": 420.0, "rate": 0.45, "warn": "One of the computers downstairs sounds strained."},
	"radar_down": {"title": "Radar tracking down", "large": true, "stage": 3, "points": 50, "par": 90.0, "help": 420.0, "rate": 0.10, "warn": "The radar computers downstairs sound strained."},
	"radio_down": {"title": "Main radio down", "large": true, "stage": 2, "points": 30, "par": 15.0, "help": 360.0, "rate": 0.20, "warn": "The main radio crackles. The standby switch is at your desk."},
	"cooling_fails": {"title": "Cooling failed", "large": true, "stage": 2, "points": 40, "par": 120.0, "help": 480.0, "rate": 0.20, "warn": "The cooling downstairs rattles. Press Reset on it, or switch it off and on, before it stops."},
	"breaker_trips": {"title": "Breaker tripped", "large": false, "stage": 1, "points": 15, "par": 60.0, "help": 420.0, "rate": 0.35, "warn": "Too much is switched on at once. Turn off the window heating if you do not need it."},
	"brownout": {"title": "Low voltage", "large": false, "stage": 1, "points": 10, "par": 40.0, "help": 90.0, "rate": 0.25, "warn": ""},
}
const HOW := {
	"power_cut": "", "power_cut_gen_fails": "", "server_hang": "", "breaker_trips": "",          # their alarm already says it
	"radar_down": "Both radar computers have stopped. Restart one in each rack downstairs. Until then, use the windows and the last position reports.",
	"radio_down": "The main radio has failed. Switch your desk to the standby radio.",
	"cooling_fails": "The cooling has stopped. The computers have about five minutes. Press Reset on the cooling unit downstairs.",
	"brownout": "The mains voltage is low, so the lights are dim. The generator can carry the important part: turn the transfer switch to GENERATOR.",
}
const GRACE := 240.0                     ## no trouble in the first minutes of a shift
const PAUSE := 600.0                     ## s between two large ones
const NEAR := 7000.0                     ## m: thunder closer than this is felt in the tower
const TRIPS := ["sockets", "lights_twy", "cab_lights", "lamps", "radar_lights", "hvac_cab"]

var sys: TowerSystems
var rng := RandomNumberGenerator.new()
var enabled := false
var difficulty := 1.0                    ## 0 = never, 1 = normal, 2 = a bad day. cfg.trouble overrules
var stage := 4
var career := false                      ## the career plans wear and tear itself, only the weather acts here
var worn := 0.15                         ## chance that the generator refuses
var running: Array = []
var history: Array = []                  ## [{kind, t, how, seconds}]
var rattle := 0.0
var whine := 0.0
var _t := 0.0
var _calm := 0.0                         ## s until the next large one is allowed
var _strikes := 0
var _next := 0.0
var _late: Array = []                    ## [[s left, Callable]]
var _planned: Array = []                 ## career faults still to come: {f, on}

func _init(s: TowerSystems) -> void: sys = s

func reset(cfg := {}) -> void:
	running.clear(); history.clear(); _late.clear(); rattle = 0.0; whine = 0.0; _t = 0.0; _calm = GRACE; _strikes = 0; _next = 0.0
	rng.seed = hash("trouble") + int(cfg.get("seed", 1)); stage = clampi(int(cfg.get("stage", 4)), 1, 4); career = cfg.has("machine")
	worn = float(cfg.get("machine", {}).get("worn", 0.15)); difficulty = float(cfg.get("trouble", 0.6 + 0.8 * float(cfg.get("traffic", 0.5))))
	enabled = cfg.get("events", false) and str(cfg.get("tutorial", "")) == "" and not cfg.get("empty", false) and not cfg.get("attract", false) and difficulty > 0.0
	_planned = (cfg.get("faults", []) as Array).filter(func(f): return f is Dictionary and (not f.get("parts", []).is_empty() or f.get("mains_off_s", 0.0) > 0.0)).map(func(f): return {"f": f, "on": false})

# ------------------------------------------------------------------ starting
func large_running() -> bool: return running.any(func(x): return x.large)
func get_running(kind: String) -> Dictionary:
	for x in running: if x.kind == kind: return x
	return {}

func _can(kind: String) -> bool:
	return KINDS.has(kind) and get_running(kind).is_empty() and not (KINDS[kind].large and large_running())

func trigger(kind: String, opts := {}) -> bool:
	var w := get_running(kind)
	if not w.is_empty() and w.phase == "warning": _begin(w); return true
	if not _can(kind): return false
	var x := _new(kind, opts); running.append(x); _begin(x); return true

func warn(kind: String, seconds := 45.0, opts := {}) -> bool:
	if not _can(kind): return false
	var x := _new(kind, opts); x.phase = "warning"; x.left = seconds; running.append(x)
	if KINDS[kind].warn != "" and not opts.get("quiet", false): sys.say(KINDS[kind].warn, "info")
	match kind:
		"power_cut", "power_cut_gen_fails": shake(0.7)
		"radio_down": _crackle()
		"cooling_fails": sys.b.break_part("filter")          # lights the filter lamp on the cooling unit; Reset there cures it too
	return true

func _new(kind: String, opts: Dictionary) -> Dictionary:
	var k: Dictionary = KINDS[kind]; var x := {"kind": kind, "title": k.title, "large": k.large, "t": 0.0, "solved": false, "phase": "on", "left": 0.0, "opts": opts, "seen_failed": false}
	if kind == "server_hang": x.id = opts.get("id", _tired() if opts.has("auto") else "surface")
	if kind == "breaker_trips": x.id = opts.get("id", _heaviest() if _load() > 0.9 else TRIPS[rng.randi() % TRIPS.size()])
	return x

func _begin(x: Dictionary) -> void:
	var b := sys.b; x.phase = "on"; x.t = 0.0
	if x.large: _calm = PAUSE / maxf(difficulty, 0.3)
	match x.kind:
		"power_cut": b.fail_mains(x.opts.get("seconds", rng.randf_range(150.0, 330.0)))
		"power_cut_gen_fails": b.break_part("gen_start"); b.fail_mains(x.opts.get("seconds", rng.randf_range(420.0, 600.0)))
		"server_hang": b.break_part(x.id)
		"radar_down": b.break_part("radar_a"); b.break_part("radar_b")
		"radio_down": b.break_part("radio_main"); sys.sounds.play("breaker_trip", "radio", -8.0)
		"cooling_fails": b.break_part("cooling"); sys.sounds.play("contactor", "cooling", -4.0)
		"breaker_trips": b.trip(x.id)
		"brownout": x.sag = x.opts.get("volts", rng.randf_range(300.0, 330.0)); x.left = x.opts.get("seconds", rng.randf_range(60.0, 100.0)); shake(0.5)
	if HOW[x.kind] != "": sys.say(HOW[x.kind], "warn")
	started.emit(x.kind)

# ------------------------------------------------------------------ simulated time
func step(dt: float) -> void:
	_t += dt; _calm = maxf(0.0, _calm - dt)
	for l in _late.duplicate():
		l[0] -= dt
		if l[0] <= 0.0: _late.erase(l); l[1].call()
	for x in running.duplicate():
		if x.phase == "warning": _warning(x, dt)
		else: _run(x, dt)
	_plan(); _next -= dt
	if _next <= 0.0: _next = 1.0; _causes(1.0)
	var r := 0.0; var w := 0.0
	for x in running:
		if x.phase == "warning": if x.kind == "cooling_fails": r = 1.0
		if x.kind in ["server_hang", "radar_down"] and x.phase == "warning": w = 1.0
	rattle = r; whine = w

func _warning(x: Dictionary, dt: float) -> void:
	x.left -= dt; x.t += dt; var b := sys.b
	var saved := false
	match x.kind:                               # what a careful controller can do in time
		"server_hang": saved = b.servers[x.id].state != Building.Srv.RUN
		"radar_down": saved = b.servers.radar_a.state != Building.Srv.RUN or b.servers.radar_b.state != Building.Srv.RUN
		"cooling_fails": saved = _cooling_off() or not b.faults.has("filter")
		"breaker_trips": saved = _load() < 0.86 and x.opts.get("cause", "") == "load"
	if saved: _pay(x, 0.6, "%s prevented" % x.title); _end(x, "prevented"); return
	if x.kind.begins_with("power_cut") and rng.randf() < dt * 0.10: shake(rng.randf_range(0.4, 0.9))
	if x.kind == "radio_down" and rng.randf() < dt * 0.12: _crackle()
	if x.left <= 0.0: _begin(x)

## Switched off by hand, at the unit or at its breaker.
func _cooling_off() -> bool: return not sys.b.live("cooling") or sys.b.knobs.get("cooling_on", true) == false

func _run(x: Dictionary, dt: float) -> void:
	x.t += dt; var b := sys.b; var k: Dictionary = KINDS[x.kind]; var ok := false; var over := false
	match x.kind:
		"power_cut": ok = b.board.ESS; over = b.mains
		"power_cut_gen_fails":
			if b.gen == Building.Gen.FAILED: x.seen_failed = true
			elif x.seen_failed and b.faults.has("gen_start"): b.fix_part("gen_start")          # Reset, or the key turned to RUN: this time it catches
			ok = b.board.ESS; over = b.mains
		"server_hang":
			if b.servers[x.id].state == Building.Srv.OFF and b.faults.has(x.id): b.faults.erase(x.id)      # off and on again is enough
			ok = b.running(x.id); over = ok
		"radar_down":
			for s in ["radar_a", "radar_b"]: if b.servers[s].state == Building.Srv.OFF and b.faults.has(s): b.faults.erase(s)
			ok = b.server_for("radar") != ""; over = b.running("radar_a") and b.running("radar_b") or ok and x.t > k.help
		"radio_down":
			if not b.live("radio_main") and b.board.ESS and b.faults.has("radio_main"): b.fix_part("radio_main")
			ok = Airport.POSITIONS.all(func(p): return not Game.is_player(p) or b.radio(p).ok); over = not b.faults.has("radio_main")
		"cooling_fails":
			if _cooling_off() and b.board.ESS and b.faults.has("cooling"): b.fix_part("cooling")
			ok = sys.cooling_runs(); over = ok
		"breaker_trips": ok = b.breakers[x.id] == "on"; over = ok
		"brownout":
			x.left -= dt; over = x.left <= 0.0; ok = b.on_gen and b.board.ESS
			if not over and b.mains: b.mains_volts = minf(b.mains_volts, x.sag + 6.0 * sin(_t * 2.3) + 4.0 * sin(_t * 7.1))
			if rng.randf() < dt * 0.12: shake(rng.randf_range(0.2, 0.5))
	if ok and not x.solved:
		x.solved = true; var pts := _pay(x, 1.0, "%s: working again after %s" % [x.title, _span(x.t)]) if x.t > 1.5 else 0; solved.emit(x.kind, x.t, pts)
	if over: _end(x, "solved" if x.solved else "passed"); return
	if x.t > k.help: _technician(x)

## Nobody is ever stuck: after a while somebody else puts it right.
func _technician(x: Dictionary) -> void:
	var b := sys.b; var text := ""
	match x.kind:
		"power_cut", "power_cut_gen_fails":
			b.faults.erase("gen_start"); b.reset_gen(); b.restore_mains(); text = "The electricity company has restored the mains."
		"server_hang": b.set_breaker(Building.SERVERS[x.id][1], true); b.restart_server(x.id); text = "The technician has restarted: %s." % Building.SERVERS[x.id][0].to_lower()
		"radar_down": for s in ["radar_a", "radar_b"]: if not b.running(s): b.restart_server(s)
		"radio_down": b.fix_part("radio_main"); text = "The technician has repaired the main radio. You can switch back."
		"cooling_fails": b.set_breaker("cooling", true); b.set_knob("cooling_on", true); b.fix_part("cooling"); text = "The technician has got the cooling going again."
		"breaker_trips": b.set_breaker(x.id, true); text = "The technician has reset the breaker."
	if x.kind == "radar_down": text = "The technician is restarting the radar computers."
	if text != "": sys.say(text, "good")
	_end(x, "technician")

func _end(x: Dictionary, how: String) -> void:
	if x.kind == "cooling_fails": sys.b.faults.erase("filter")
	running.erase(x); history.append({"kind": x.kind, "t": _t, "how": how, "seconds": x.t})
	if x.kind == "power_cut_gen_fails" and how != "technician" and sys.b.gen == Building.Gen.FAILED:      # the mains came back first: tidy up a little later
		sys.b.faults.erase("gen_start"); _late.append([120.0, func(): sys.b.reset_gen()])
	ended.emit(x.kind, how)

func _span(s: float) -> String: return "%d s" % roundi(s) if s < 100.0 else "%d min" % roundi(s / 60.0)

func _pay(x: Dictionary, share: float, text: String) -> int:
	var k: Dictionary = KINDS[x.kind]; var pts := 0
	if x.t <= k.par * 5.0 or share < 1.0: pts = maxi(5, roundi(k.points * share * clampf(1.0 - (x.t - k.par) / (k.par * 4.0), 0.0, 1.0) / 5.0) * 5) if share >= 1.0 else roundi(k.points * share / 5.0) * 5
	var sc: Variant = Sim.get("scoring")
	if pts > 0 and sc != null and sc.has_method("add") and Game.state == Game.State.SHIFT: sc.add(pts, text, "systems", null, x.large)
	return pts

# ------------------------------------------------------------------ causes
func sagging() -> bool: return not get_running("brownout").is_empty() or sys.volts < 0.999

## The building against what the connection can carry, 0..1
func _load() -> float: return sys.b.load_kw.MAIN / Building.MAINS_LIMIT

## Which computer gives up next. Old software, heat and months without a restart make it likely; looking after them (console, racks) prevents it.
func _tired() -> String:
	var ids := Building.SERVERS.keys().filter(func(s): return sys.b.servers[s].state == Building.Srv.RUN and not sys.b.faults.has(s)); var sum := 0.0; var at := []
	if ids.is_empty(): return "surface"
	for s in ids: sum += (1.0 if Building.partner(s) == "" else 0.4) * (0.15 + 3.0 * sys.b.hang_risk(s)); at.append(sum)
	var pick := rng.randf() * sum
	for i in ids.size(): if pick <= at[i]: return ids[i]
	return ids.back()

func _worst_risk() -> float:
	var r := 0.0
	for s in Building.SERVERS: if sys.b.servers[s].state == Building.Srv.RUN: r = maxf(r, sys.b.hang_risk(s))
	return r

func _heaviest() -> String:
	var best := "sockets"
	for c in ["glass_heat", "hvac_cab", "lift", "sockets"]: if sys.b.live(c) and sys.b._draw(c) > sys.b._draw(best): best = c
	return best

## The lights dip, the screens jump, something ticks in the ceiling. k 0..1
func shake(k: float) -> void:
	sys.lights.dip(0.25 + 0.6 * k, 0.12 + 0.25 * k); sys.screens.flicker(0.5 * k, 0.15 + 0.15 * k); sys.sounds.event("flicker", "lights")

func _crackle() -> void: sys.sounds.play("radio_static", "alarm", -10.0)

func on_thunder(pos: Vector3) -> void:
	var d := Vector2(pos.x - Airport.TOWER_POS.x, pos.z - Airport.TOWER_POS.z).length(); if d > NEAR: return
	var k := smoothstep(NEAR, 1500.0, d); _strikes += 1
	if sys.b.board.MAIN and rng.randf() < 0.35 + 0.65 * k: shake(k)
	if not enabled or stage < 2 or _calm > 0.0 or large_running() or _busy(): return
	if _strikes < 2: return
	if _strikes == 2: sys.say("Lightning is close and the lights flicker. The generator key should be on AUTO.", "info"); return
	if rng.randf() < 0.07 * difficulty * (0.4 + k): _late.append([0.25, func(): trigger("power_cut_gen_fails" if stage >= 3 and rng.randf() < worn else "power_cut")])

func _busy() -> bool:           ## the sky or the airfield (field/trouble.gd) already has its own emergency
	if stage >= 4: return false
	var ev: Variant = Sim.get("events"); if ev != null and not (ev.get("current") as Dictionary).is_empty(): return true
	var m: Variant = Game.main.get("mods") if Game.main != null else null; var fd: Variant = m.get("field") if m is Dictionary else null
	return is_instance_valid(fd) and fd.get("trouble") != null and fd.trouble.has_method("large_running") and fd.trouble.large_running()

func _causes(dt: float) -> void:
	if not enabled or _t < GRACE: return
	var b := sys.b; var hot := smoothstep(24.0, 34.0, b.outside_temp); var gust: float = Sim.wx.gust_kt if Sim.wx != null else 0.0
	for kind in KINDS:
		var k: Dictionary = KINDS[kind]; var rate: float = k.rate * difficulty * (0.4 + 0.2 * stage)
		if stage < k.stage or (k.large and (_calm > 0.0 or large_running() or _busy())): continue
		var opts := {}
		match kind:
			"power_cut", "power_cut_gen_fails": rate *= 1.0 + 4.0 * smoothstep(28.0, 45.0, gust)          # wind in the overhead lines
			"cooling_fails": rate *= 1.0 + 4.0 * hot
			"brownout": rate *= 1.0 + 3.0 * hot
			"server_hang": rate *= 0.6 + 3.0 * _worst_risk()
			"breaker_trips": if _load() > 0.94: rate = 6.0; opts = {"cause": "load"}
			_: pass
		if career and opts.is_empty() and not (kind.begins_with("power_cut") and gust > 28.0): continue
		if rng.randf() < rate * dt / 3600.0 and _can(kind): warn(kind, rng.randf_range(35.0, 80.0) if kind != "brownout" else 0.1, opts if kind == "breaker_trips" else {"auto": true}); return

## Failures planned by the career: [{at_s, lasts_s, parts, mains_off_s}]. It writes its own messages.
func _plan() -> void:
	for p in _planned.duplicate():
		var f: Dictionary = p.f
		if not p.on and _t >= float(f.at_s):
			p.on = true
			if f.get("mains_off_s", 0.0) > 0.0:
				if rng.randf() < worn: sys.b.break_part("gen_start")
				sys.b.fail_mains(float(f.mains_off_s))
			for part in f.get("parts", []): sys.b.break_part(part)
		elif p.on and _t >= float(f.at_s) + maxf(float(f.get("lasts_s", 0.0)), float(f.get("mains_off_s", 0.0))):
			sys.b.faults.erase("gen_start")
			if sys.b.gen == Building.Gen.FAILED: sys.b.reset_gen()
			for part in f.get("parts", []): if sys.b.faults.has(part): sys.b.fix_part(part)
			_planned.erase(p)
