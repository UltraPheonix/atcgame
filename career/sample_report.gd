extends RefCounted
## Makes up the report of a shift without flying it: for previews of the report page, and for tests that play whole careers.
## The numbers follow the same formula as sim/score.gd. who: "weak" "average" "strong", or a Dictionary like those below.

const Settle := preload("res://career/settle.gd")
const Ledger := preload("res://career/ledger.gd")
const Calendar := preload("res://career/calendar.gd")

## Chances are per movement. comfort: movements per hour this player can follow at one desk. wait: seconds pilots wait longer than is fair.
## "watcher" leaves everything to the staff, "idle" does nothing at desks that need them.
const PLAYERS := {
	"watcher": {"comfort": 60.0, "done": 0.93, "loss": 0.02, "wake": 0.01, "incursion": 0.004, "low": 0.0, "go_around": 0.03, "wrong": 0.0, "missed": 0.0, "unanswered": 0.0, "wait": 10.0, "on_time": 0.82, "points": 0.0, "emergency": 0.5, "crash": 0.0, "watch": true},
	"strong": {"comfort": 36.0, "done": 0.98, "loss": 0.006, "wake": 0.004, "incursion": 0.0015, "low": 0.002, "go_around": 0.015, "wrong": 0.03, "missed": 0.02, "unanswered": 0.04, "wait": 5.0, "on_time": 0.94, "points": 46.0, "emergency": 0.93, "crash": 0.0},
	"average": {"comfort": 25.0, "done": 0.94, "loss": 0.026, "wake": 0.012, "incursion": 0.006, "low": 0.008, "go_around": 0.055, "wrong": 0.09, "missed": 0.07, "unanswered": 0.12, "wait": 22.0, "on_time": 0.83, "points": 33.0, "emergency": 0.75, "crash": 0.0002},
	"weak": {"comfort": 16.0, "done": 0.84, "loss": 0.075, "wake": 0.03, "incursion": 0.022, "low": 0.03, "go_around": 0.12, "wrong": 0.19, "missed": 0.16, "unanswered": 0.3, "wait": 55.0, "on_time": 0.66, "points": 18.0, "emergency": 0.5, "crash": 0.0007},
	"idle": {"comfort": 1.0, "done": 0.25, "loss": 0.1, "wake": 0.0, "incursion": 0.0, "low": 0.0, "go_around": 0.9, "wrong": 0.0, "missed": 0.0, "unanswered": 3.0, "wait": 600.0, "on_time": 0.02, "points": -20.0, "emergency": 0.0, "crash": 0.0}}

## experience: shifts already worked; mistakes fall by a third over the first 40 or so. Below 0 = never learns.
static func make(cfg: Dictionary, who: Variant, rng: RandomNumberGenerator, experience := 0) -> Dictionary:
	var p: Dictionary = who if who is Dictionary else PLAYERS[who]
	var solo: int = 0
	for pos in cfg.staffing: solo += int(cfg.staffing[pos] == "PLAYER")
	var empty := 0
	for pos in cfg.staffing: empty += int(cfg.staffing[pos] == "NONE")
	var load: float = cfg.rate * ([0.0, 1.0, 1.35, 1.8, 2.3][clampi(solo, 1, 4)] + 0.45 * empty) * (0.75 if cfg.desks.size() == 4 else 1.0) / p.comfort
	var stress: float = maxf(0.0, load - 1.0)
	var bad: float = (1.0 + 1.3 * stress) * (1.25 if cfg.weather in ["storm", "fog", "snow", "rain"] else 1.0) * (1.0 + 0.12 * cfg.faults.size()) * (1.0 if experience < 0 else 0.66 + 0.34 * exp(-experience / 18.0))
	var n := {"clearances": 0, "wrong_clearances": 0, "early_handoffs": 0, "losses": 0, "wake": 0, "incursions": 0, "low_altitude": 0, "go_arounds": 0, "readbacks_missed": 0, "unanswered": 0, "crashes": 0, "emergencies": 0, "emergencies_ok": 0}
	var moves := []; var minutes: float = cfg.minutes; var count := maxi(1, roundi(cfg.rate * minutes / 60.0 * rng.randf_range(0.88, 1.12)))
	var closed := 0.0
	for c in cfg.closures: closed += (c.to_s - c.from_s) / 60.0
	count = maxi(1, roundi(count * (1.0 - 0.7 * closed / minutes) * p.done / (1.0 + 0.35 * stress)))
	var planned: Array = cfg.contract_flights.duplicate(); var pts := 0.0
	for i in count:
		var f: Dictionary = planned.pop_front() if not planned.is_empty() and rng.randf() < 0.8 else Settle.pick_flight(cfg, rng)
		var land: bool = f.get("arrival", rng.randf() < cfg.arrival_share); var t := (i + 0.5) / count * minutes * 60.0
		var late := rng.randf_range(-60.0, 120.0) if rng.randf() < clampf(p.on_time - 0.12 * stress - 0.1 * float(closed > 5.0) - 0.05 * empty, 0.02, 1.0) else 1500.0
		moves.append(Settle.movement("%s%d" % [f.airline if f.airline != "" else "N", rng.randi_range(100, 989)], f.airline, f.type, land, late, Ledger.SEATS.get(f.type, 0), t, Calendar.clock(cfg.hour + t / 3600.0)))
		n.losses += int(rng.randf() < p.loss * bad); n.wake += int(rng.randf() < p.wake * bad * float(cfg.mix.ga < 0.9)); n.incursions += int(rng.randf() < p.incursion * bad); n.low_altitude += int(rng.randf() < p.low * bad)
		n.go_arounds += int(land and rng.randf() < p.go_around * bad); n.readbacks_missed += int(rng.randf() < p.missed * bad)
		for k in int(p.unanswered * bad + rng.randf()): n.unanswered += 1
		if not land: n.clearances += 1; n.wrong_clearances += int(rng.randf() < p.wrong * bad)
		if n.crashes == 0 and rng.randf() < p.crash * bad: n.crashes = 1; break
		pts += p.points * rng.randf_range(0.8, 1.2)
	for e in cfg.scheduled_events.size() + int(cfg.events and rng.randf() < 0.55 / cfg.event_gap): n.emergencies += 1; n.emergencies_ok += int(rng.randf() < p.emergency + (0.15 if cfg.trucks_ready else 0.0))
	var land_n: int = moves.filter(func(m): return m.landing).size(); var work: int = moves.size() * (3 if p.done > 0.3 and not p.get("watch", false) else 0)
	var safety := clampf(100.0 - n.losses * 16.0 - n.wake * 9.0 - n.incursions * 28.0 - n.low_altitude * 6.0 - n.crashes * 100.0, 0.0, 100.0)
	var service := clampf(100.0 - p.wait * (1.0 + stress) * 0.55 - float(n.unanswered) / maxf(work, 6.0) * 110.0 - n.go_arounds * 7.0, 0.0, 100.0)
	var accuracy := clampf(100.0 - float(n.wrong_clearances) / maxi(n.clearances, 1) * 120.0 - n.readbacks_missed * 9.0, 0.0, 100.0)
	var pct := 0.0 if n.crashes > 0 else safety * 0.5 + service * 0.3 + accuracy * 0.2
	pts += n.emergencies_ok * 130.0 - n.losses * 100.0 - n.incursions * 150.0 - n.wake * 50.0 - n.go_arounds * 40.0 - n.unanswered * 5.0
	var g := "F"
	for x in [[97.0, "A+"], [92.0, "A"], [87.0, "A-"], [82.0, "B+"], [76.0, "B"], [70.0, "C+"], [62.0, "C"], [50.0, "D"]]:
		if pct >= x[0]: g = x[1]; break
	if p.get("watch", false):
		for k in n: n[k] = 0
		pct = 75.0; pts = 0.0; g = "C+"
	return {"grade": g, "percent": snappedf(pct, 0.1), "points": roundi(pts), "minutes": minutes if n.crashes == 0 else moves.size() / float(count) * minutes, "safety": safety, "service": service, "accuracy": accuracy, "movements": moves.size(), "landed": land_n, "departed": moves.size() - land_n, "handled": work,
		"counts": n, "traffic": {"losses": n.losses, "incursions": n.incursions}, "moments": [], "summary": "Made-up report", "crashed": n.crashes > 0, "movement_log": moves}
