extends RefCounted
## Three optional goals for a shift, picked by its number so that everybody who works the same shift gets the same ones.
## If something else puts its own `goals` into Sim.report(), the debrief shows those instead.
##   start(cfg) ; tick() ; list() -> [{id, text, done, now, near}]   near = 0..1, how close it came
const P := Aircraft.Phase
const WINDOW := 1200.0

var goals: Array = []
var _landings: Array = []          ## times
var _best_run := 0                 ## most landings inside WINDOW
var _alarms := 0
var _best_streak := 0
var _next := 0.0

func start(cfg: Dictionary) -> void:
	goals.clear(); _landings.clear(); _best_run = 0; _alarms = 0; _best_streak = 0; _next = 0.0
	var rng := RandomNumberGenerator.new(); rng.seed = hash("goals%d" % int(cfg.get("seed", 1)))
	var minutes := float(cfg.get("minutes", 30.0)); var busy := clampf(float(cfg.get("traffic", 0.5)), 0.1, 1.0)
	var runways := Game.is_player(&"TWR"); var radar := Game.is_player(&"APP")
	if minutes <= 0.0 or minutes > 600.0: minutes = 60.0
	if runways or radar:
		var n := clampi(roundi(lerpf(3.0, 13.0, busy)), 3, 14)
		if minutes < 21.0: n = maxi(2, roundi(n * minutes / 20.0 * 0.8))
		if rng.randf() < 0.55 or not runways: goals.append({"id": "landings", "want": n, "text": "%d landings %s" % [n, "in 20 minutes" if minutes >= 21.0 else "this shift"]})
		else:
			var m := maxi(4, roundi(minutes / 60.0 * lerpf(10.0, 44.0, busy) * 0.8)); goals.append({"id": "movements", "want": m, "text": "%d landings and takeoffs" % m})
		goals.append({"id": "calm", "want": 0, "text": "No go-arounds"} if rng.randf() < 0.5 else {"id": "quiet", "want": 0, "text": "No conflict or runway alarm"})
	else:
		var m := maxi(4, roundi(minutes / 60.0 * lerpf(10.0, 44.0, busy) * 0.8)); goals.append({"id": "movements", "want": m, "text": "%d landings and takeoffs" % m})
		goals.append({"id": "wait", "want": 60, "text": "Nobody waits longer than a minute"})
	if rng.randf() < 0.6 or goals.any(func(g): return g.id == "wait"):
		var s: int = [8, 12, 15, 20][rng.randi() % 4 if minutes > 24.0 else 0]; goals.append({"id": "streak", "want": s, "text": "%d clean calls in a row" % s})
	else: goals.append({"id": "wait", "want": 60, "text": "Nobody waits longer than a minute"})

func words() -> String:
	return "Goals today: " + ", ".join(goals.map(func(g): return (g.text as String).left(1).to_lower() + (g.text as String).substr(1))) + "."

func on_phase(_ac: Aircraft, _old: int, now: int) -> void:
	if now != P.LANDING_ROLL: return
	_landings.append(Sim.time)
	while not _landings.is_empty() and _landings[0] < Sim.time - WINDOW: _landings.pop_front()
	_best_run = maxi(_best_run, _landings.size())

func on_alert(al: Dictionary) -> void:
	if str(al.get("kind", "")) in ["conflict", "separation loss", "runway incursion"] and al.get("level", "") == "alert": _alarms += 1

func tick() -> void:
	if Sim.time < _next: return
	_next = Sim.time + 1.0; _best_streak = maxi(_best_streak, int(Sim.score.get("streak", 0)))

func _longest() -> float:
	var x := 0.0
	if Sim.scoring != null and "waits" in Sim.scoring:
		for k in Sim.scoring.waits: x = maxf(x, Sim.scoring.waits[k][2])
	return x

## How it stands now. Things that must not happen only count as done when the shift is over or `ended`.
func list(ended := true) -> Array:
	var out := []
	for g in goals:
		var d := false; var now := ""; var near := 0.0; var w: float = g.want
		match g.id:
			"landings": d = _best_run >= g.want; now = "%d of %d" % [mini(_best_run, g.want), g.want]; near = _best_run / w
			"movements": var n: int = Sim.departed + Sim.landed; d = n >= g.want; now = "%d of %d" % [mini(n, g.want), g.want]; near = n / w
			"calm": d = ended and Sim.go_arounds == 0; now = "None" if Sim.go_arounds == 0 else str(Sim.go_arounds); near = 1.0 if d else 1.0 / (1.0 + Sim.go_arounds)
			"quiet": d = ended and _alarms == 0; now = "None" if _alarms == 0 else str(_alarms); near = 1.0 if d else 1.0 / (1.0 + _alarms)
			"streak": d = _best_streak >= g.want; now = "%d of %d" % [mini(_best_streak, g.want), g.want]; near = _best_streak / w
			"wait": var x := _longest(); d = ended and x <= w; now = "%d s" % roundi(x); near = 1.0 if x <= w else w / x
		if Sim.crashed: d = false
		out.append({"id": g.id, "text": g.text, "done": d, "now": now, "near": clampf(near, 0.0, 1.0)})
	return out
