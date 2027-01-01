class_name BossDay
extends RefCounted
## How the day goes: four figures with their reasons, the money, the outlook, and the two handovers. The game goes on after each of them.

const NAME := {"safety": "Safety", "on_time": "On time", "people": "People", "machines": "Machines"}
const HANDOVER := [6.0, 18.0]
const REST := {"safety": 92.0, "on_time": 88.0, "people": 86.0, "machines": 84.0}      ## where a figure comes back to when nothing happens

var b: BossBrain
var number := 1
var fig := {"safety": 90.0, "on_time": 86.0, "people": 84.0, "machines": 82.0}
var entries: Array = []                  ## [{t, figure, points, text, incident}]
var money: Array = []
var _mean := {"safety": 0.0, "on_time": 0.0, "people": 0.0, "machines": 0.0}
var _n := 0
var _hour := -1.0
var _orders := 0
var _t0 := 0.0
var _landed0 := 0
var _dep0 := 0

func _init(brain: BossBrain) -> void: b = brain
func hit(f: String, points: float, text: String, incident := 0) -> void:
	if points <= 0.0 or not fig.has(f): return
	fig[f] = clampf(fig[f] - points * (0.35 + 0.65 * fig[f] / 90.0), 0.0, 100.0); entries.append({"t": b.time, "figure": f, "points": -points, "text": text, "incident": incident}); if entries.size() > 500: entries.pop_front()
func good(f: String, points: float, text: String) -> void: fig[f] = clampf(fig[f] + points, 0.0, 100.0); entries.append({"t": b.time, "figure": f, "points": points, "text": text, "incident": 0})
func spend(k: float, what: String) -> void:
	if Firm.live() and not b.mute: Firm.it.spent(k, what)
	b.upkeep.spent += k; money.append({"t": b.time, "k": k, "text": what}); if b.upkeep.spent > b.upkeep.budget: hit("machines", k * 0.15, "Over budget: %s" % what)
func figures() -> Dictionary: var o := fig.duplicate(); o.total = (fig.safety + fig.on_time + fig.people + fig.machines) / 4.0; return o
func mean() -> Dictionary:
	var o := {}; var s := 0.0; for f in _mean: o[f] = _mean[f] / maxf(1.0, _n); s += o[f] / 4.0
	o.total = s; return o
func why(f: String) -> Array: var o := entries.filter(func(e): return e.figure == f).slice(-12); o.reverse(); return o.map(func(e): return {"t": e.t, "text": e.text, "points": e.points})
func tick(dt: float) -> void:
	for f in fig: fig[f] += (REST[f] - fig[f]) * dt / 1500.0
	for i in b.incidents.list:
		if i.stage >= 2: for f in i._k.get("hurt", {}): fig[f] = maxf(0.0, fig[f] - 0.0022 * i._k.hurt[f] * (i.stage - 1) * dt * (0.35 if i._safe and f in ["safety", "people"] else 1.0) * (0.5 if i.owner != "" else 1.0))
	var h: float = Sim.hour
	if _hour >= 0.0: for x in HANDOVER: if _hour < x and h >= x and h - _hour < 1.0: _handover()
	_hour = h
func minute() -> void:
	_n += 1; for f in fig: _mean[f] += fig[f]
	for i in b.incidents.list: for v in b.fx_of(i): if v.begins_with("late:"): _late(float(v.trim_prefix("late:")), i)
	for a in b.after.list: for v in a.fx: if v.begins_with("late:"): _late(float(v.trim_prefix("late:")), {"title": a.get("why", a.title), "id": a.incident})
	if b.runways.effective() < b.runways.rate - 4: hit("on_time", (b.runways.rate - b.runways.effective()) * 0.03, "Fewer landings than agreed")
func _late(n: float, i: Dictionary) -> void:
	hit("on_time", n * 0.022, "Flights wait: %s" % i.title, i.id); var l := b.w.parked(["gate", "remote", "cargo"]).filter(func(a): return a.sched_time < Sim.time + 900.0)
	if not l.is_empty(): var a: Aircraft = l[b.rng.randi() % l.size()]; b.w.delay(a, n * 3.0); b.gates.why[a.id] = i.title
func _handover() -> void:
	var r := report(); b.handover.emit(r); b.happened("note", "Handover. Day %d goes on" % number, "ops", "info"); number += int(Sim.hour < 12.0); b.upkeep.spent = 0.0; if not Firm.live(): b.upkeep.budget = 60.0
	entries.clear(); _t0 = b.time; _landed0 = Sim.landed; _dep0 = Sim.departed; b.save()
	b.incidents.done.clear(); for id in b.staff.p: var x: Dictionary = b.staff.p[id]; x.tired = maxf(5.0, x.tired - 45.0); if x.ill: x.ill = false
func report() -> Dictionary:
	var s := entries.duplicate(); s.sort_custom(func(l, r): return l.points > r.points); var kinds := {}; for i in b.incidents.done: kinds[i.title] = kinds.get(i.title, 0) + 1
	var next := b.upkeep.debts.map(func(d): return d.text) + b.upkeep.notes.map(func(n): return n.text); for i in b.incidents.list: next.append("Still open: %s" % i.title)
	var orders := 0; for c in b.incidents.curve(): orders += c.orders
	return {"figures": figures(), "best": {"text": s[0].text, "points": s[0].points} if not s.is_empty() else {"text": "", "points": 0}, "worst": {"text": s[-1].text, "points": s[-1].points} if not s.is_empty() else {"text": "", "points": 0}, "tomorrow": next.slice(0, 8), "landed": Sim.landed - _landed0, "departed": Sim.departed - _dep0, "late": b.after.late().size(), "diverted": b.w.air.aids.diverted.size() if b.w.air != null else 0, "incidents": b.incidents.done.size() + b.incidents.list.size(), "by_kind": kinds, "orders": orders, "story": b.incidents.last_closed(6).map(func(i): return "%s. %s" % [i.title, i.outcome])}
func briefing() -> Dictionary:
	var w := b.w.forecast(Sim.time + 5400.0); var due := b.upkeep.list(true).slice(0, 3); var tired := b.staff.p.keys().filter(func(id): return b.staff.p[id].tired > 35.0).slice(0, 3)
	return {"day": number, "title": words(w) if words(w) != words(b.w.forecast(Sim.time)) else "An evening like any other", "lines": ["%d planes want to land in the next hour." % (b.w.tr.pending.filter(func(p): return p.slot < Sim.time + 3600.0).size() if b.w.tr != null else 0), "Winds of %d knots." % int(b.w.wx().wind_kt)], "weather": forecast(3.0), "works": b.upkeep.slots.filter(func(s): return s.state == "planned").map(func(s): return "%s at %s" % [s.name, b.clock(s.t0)]), "people": tired.map(func(id): return "%s starts tired" % b.staff.p[id].short), "watch": "%s: %s" % [due[0].name, String(due[0].word).to_lower()] if not due.is_empty() else "Nothing is due today"}
static func words(s: Dictionary) -> String:
	if s.get("thunder", false): return "Thunderstorm"
	if s.vis_sm < 1.0: return "Fog"
	if s.precip_rate > 0.05: return "Snow" if s.temp_c < 0.5 else ("Heavy rain" if s.precip_rate > 0.5 else "Rain")
	if s.vis_sm < 4.0: return "Mist"
	return "Clouds" if s.cover > 0.6 else ("Some clouds" if s.cover > 0.25 else "Clear sky")
func forecast(hours := 3.0) -> Array:
	var o := []
	for k in int(hours * 4.0) + 1:
		var m := k * 15.0; var s := b.w.forecast(Sim.time + m * 60.0); var sure := clampf(1.0 - m / 260.0, 0.3, 1.0); var tail := func(rw: String) -> float: return -float(s.wind_kt) * cos(deg_to_rad(float(s.dir) - float(Airport.RWY[rw].hdg)))
		o.append({"t": b.time + m * 60.0, "clock": b.clock(b.time + m * 60.0), "wind_dir": int(round(s.dir / 10.0)) * 10, "wind_kt": s.wind_kt, "gust_kt": s.gust_kt, "vis_sm": s.vis_sm, "ceiling_ft": s.ceiling_ft, "rain": s.precip_rate if s.temp_c >= 0.5 else 0.0, "snow": s.precip_rate if s.temp_c < 0.5 else 0.0, "thunder": s.get("thunder", false), "temp_c": s.temp_c, "sure": sure, "words": words(s), "flow": "WEST" if tail.call("27R") <= 5.0 else "EAST"})
	return o
