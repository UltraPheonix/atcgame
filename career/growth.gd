extends RefCounted
## The airfield itself: building projects, what is open because of them, and the way to the next stage.

const Projects := preload("res://career/data/projects.gd")
const Stages := preload("res://career/data/stages.gd")
const Ledger := preload("res://career/ledger.gd")
const Models := preload("res://career/data/equipment_models.gd")

## The first runway is the eastern 1,840 m of the final 09R/27L, so the 27L threshold never moves. It is used to the west only (runway 27L):
## in at A1 or A2, out at A5, back along a small loop (D, B, E). There is no taxiway to its western end until it is built out.
const SHORT_X := [-140.0, 1700.0]
const SHORT_EXITS := ["A1", "A2", "A5"]
const ENTRIES := {"27L": ["A1", "A2"], "09R": ["A8", "A7"], "27R": ["C1"], "09L": ["C8"]}

var co
var _closed_key := 0
var _closed := []

func setup(c) -> void:
	co = c

## A building project as it is meant at this airport.
func of(id: String) -> Dictionary: return Projects.of(id, co.s.get("place", ""))

func has(id: String) -> bool:
	return id == "" or co.s.projects_done.has(id)

func has_all(ids: Array) -> bool:
	return ids.all(func(i): return has(i))

func active(id: String) -> Dictionary:
	for p in co.s.projects_active:
		if p.id == id: return p
	return {}

func price(id: String) -> int:
	return co.ledger.price(of(id).cost * (1.0 - fund(id)))

## Public funds pay more of the key projects when a stage takes much longer than usual, so that a slow player keeps moving.
## Only hours worked at the desk count. Returns the extra share, 0..FUND_MOST.
const FUND_AFTER := [0.0, 4.5, 10.0, 18.0, 999.0]       ## hours in the stage; most players are through by then
const FUND_STEP := 0.12                                  ## per hour beyond that, at stage 1; slower at the larger airports
const FUND_MOST := 0.4

func fund(id: String) -> float:
	var n: int = co.s.stage
	if not of(id).get("key", false) or of(id).stage != n: return 0.0
	var hours: float = (co.s.stats.minutes - co.s.stats.stage_minutes.get(str(n), 0.0)) / 60.0
	return snappedf(clampf((hours - FUND_AFTER[n]) * FUND_STEP / n, 0.0, FUND_MOST), 0.01)

## Every project with its state for the building page: {id, name, text, visible, price, days, status: done|building|open|locked, days_left, reasons, key, upkeep, fund (0..1, extra public money), note}
func list() -> Array:
	var out := []
	for id in Projects.ids(co.s.get("place", "")):
		var p: Dictionary = of(id)
		var e := {"id": id, "name": p.name, "stage": p.stage, "text": p.text, "visible": p.visible, "price": price(id), "days": p.days, "key": p.get("key", false), "upkeep": p.upkeep, "days_left": 0, "reasons": [], "fund": fund(id), "note": ""}
		if e.fund > 0.0 and not has(id): e.note = "Public funds pay %d%% of your share, because the airfield is needed." % roundi(e.fund * 100.0)
		if has(id): e.status = "done"
		elif not active(id).is_empty(): e.status = "building"; e.days_left = active(id).days_left
		else: e.reasons = blockers(id); e.status = "open" if e.reasons.is_empty() else "locked"
		e.affordable = co.ledger.can_pay(e.price)
		out.append(e)
	return out

## Why a project cannot start today, in plain sentences. The price is not part of it.
func blockers(id: String) -> Array:
	var p: Dictionary = of(id); var r := []
	if p.stage > co.s.stage: r.append("Possible from stage %d, %s." % [p.stage, String(Stages.S[p.stage].name).to_lower()])
	for n in p.needs:
		if not has(n): r.append("First: %s." % of(n).name)
	if co.s.projects_active.size() >= co.stage_data().crews: r.append("The builders are busy" if co.s.get("place", "") == "small" else "The builders are busy. They can work on %s at a time." % ("one project" if co.stage_data().crews == 1 else "%d projects" % co.stage_data().crews))
	var b: String = co.bank.blocks_buying()
	if b != "": r.append(b)
	return r

func start(id: String) -> Dictionary:
	if of(id).is_empty() or not Projects.ids(co.s.get("place", "")).has(id): return {"ok": false, "text": "There is no such project."}
	if has(id): return {"ok": false, "text": "This is already built."}
	if not active(id).is_empty(): return {"ok": false, "text": "The builders are already working on it."}
	var b := blockers(id)
	if not b.is_empty(): return {"ok": false, "text": b[0]}
	var c := price(id); var p: Dictionary = of(id)
	if not co.ledger.pay(c, "project", p.name): return {"ok": false, "text": co.ledger.lack("This costs", c), "need": c, "loan": co.bank.offers(c)}
	co.s.projects_active.append({"id": id, "days_left": int(p.days), "days": int(p.days), "paid": c})
	co.count("project"); co.project_started.emit(id); co.touch("projects")
	return {"ok": true, "text": "%s: work begins. It is ready in %s." % [p.name, Ledger.count(p.days, "working day")]}

## One working day passes. Returns the ids that were finished.
func advance() -> Array:
	var done := []
	for p in co.s.projects_active.duplicate():
		p.days_left = int(p.days_left) - 1
		if p.days_left <= 0: co.s.projects_active.erase(p); finish(p.id); done.append(p.id)
	return done

func finish(id: String) -> void:
	if has(id): return
	co.s.projects_done.append(id)
	var p: Dictionary = of(id)
	for k in p.get("installs", {}): co.equipment.install(k, p.installs[k])
	co.add_reputation(p.get("reputation", 0.0))
	co.news("%s: finished. %s" % [p.name, p.visible], "project")
	co.project_finished.emit(id); co.touch("projects")

# ------------------------------------------------------------------ what is open
func _collect(key: String) -> Array:
	var out: Array = Projects.START.get(key, []).duplicate()
	for id in co.s.projects_done:
		for x in of(id).get("opens", {}).get(key, []):
			if not out.has(x): out.append(x)
	return out

func stands() -> Array: return _collect("stands")
func types() -> Array:
	var t := _collect("types")
	if co.s.stage >= 2 or co.s.reputation >= 26.0: t.append("C56X")
	return t
func desks() -> Array: ## in the order DEL GND TWR APP
	var d := _collect("desks")
	return ["DEL", "GND", "TWR", "APP"].filter(func(x): return d.has(x))
func buildings() -> Array:
	var b := _collect("buildings")
	if tower() != "hut": b.erase("hut")
	return b
func tower() -> String:
	return "main" if has("main_tower") else ("small" if has("small_tower") else "hut")

func hours() -> Array:
	var h: Array = Projects.START.hours.duplicate()
	for id in co.s.projects_done:
		var o: Array = of(id).get("opens", {}).get("hours", [])
		if not o.is_empty(): h = [minf(h[0], o[0]), maxf(h[1], o[1])]
	return h

## Which positions a desk looks after: {"TWR": ["GND", "TWR"], ...}. Approach belongs to the regional centre until there is a radar room.
func covers() -> Dictionary:
	var d := desks(); var out := {}
	for x in d: out[x] = [x]
	if not d.has("GND"): out.TWR.push_front("GND")
	if not d.has("DEL"): out.TWR.push_front("DEL")
	return out

func upkeep() -> int:
	var t: float = co.stage_data().upkeep
	for id in co.s.projects_done: t += of(id).get("upkeep", 0)
	return roundi(t)

func rate() -> float:
	var t: float = co.stage_data().base_rate
	for id in co.s.projects_done: t += of(id).get("rate", 0.0)
	return t

## Everything the simulation, the airfield and the tower need to know about the present shape of the airport.
func layout() -> Dictionary:
	var long := has("runway_long"); var north := has("second_runway")
	var span := {"09R/27L": [-1700.0, 1700.0] if long else SHORT_X.duplicate()}
	var ent := {"27L": ENTRIES["27L"].duplicate()}; var ex := ["A1", "A2", "A3", "A4", "A5", "A6", "A7", "A8"] if long else SHORT_EXITS.duplicate()
	var conf := {"WEST": {"flow": "WEST", "arr": ["27R" if north else "27L"], "dep": ["27L"]}}
	if long: ent["09R"] = ENTRIES["09R"].duplicate(); conf["EAST"] = {"flow": "EAST", "arr": ["09L" if north else "09R"], "dep": ["09R"]}
	if north:
		span["09L/27R"] = [-1400.0, 1600.0]; ex += ["C1", "C3", "C4", "C5", "C6", "C8"]
		for r in ["27R", "09L"]: ent[r] = ENTRIES[r].duplicate()
	var ils := []
	for id in co.s.projects_done: ils += of(id).get("opens", {}).get("ils", [])
	return {"stage": co.s.stage, "runways": span.keys(), "runway_span": span, "entries": ent, "exits": ex, "ils": ils, "stands": stands(), "types": types(), "buildings": buildings(), "runway_config": conf,
		"tower": Projects.TOWER[tower()].merged({"id": tower()}), "desks": desks(), "covers": covers(), "hours": hours(), "closed_nodes": closed_nodes(), "building_now": co.s.projects_active.map(func(p): return {"id": p.id, "progress": 1.0 - float(p.days_left) / maxf(p.days, 1.0)})}

## Taxiway nodes of core/airport.gd that are not built yet, for Airport.route(.., {"avoid": closed_nodes}).
func closed_nodes() -> Array:
	var key: int = hash([co.s.projects_done, stands()])
	if key != _closed_key: _closed_key = key; _closed = _find_closed()      # some 300 nodes, and asked for many times a day
	return _closed.duplicate()

func _find_closed() -> Array:
	var long := has("runway_long"); var north := has("second_runway"); var open_stands := stands(); var x0 := 1200.0
	for q in open_stands: x0 = minf(x0, Airport.stands[q].x)                       # how far west the aprons reach
	var conn := Airport.CONNECTORS.keys().filter(func(c): return Airport.CONNECTORS[c] >= x0 - 130.0)
	var k0 := -1350.0 if x0 < -1200.0 else x0
	for c in conn: k0 = minf(k0, Airport.CONNECTORS[c])
	var ex: Array = (["A1", "A2", "A3", "A4", "A5", "A6", "A7", "A8"] if long else SHORT_EXITS)
	var out := []
	for id in Airport.nodes:
		var n: Dictionary = Airport.nodes[id]; var x: float = n.p.x; var ok := true
		var par: String = id.get_slice("_", 0); var tag: String = id.get_slice("_", 1)
		if n.kind == "stand": ok = open_stands.has(id.substr(1))
		elif par in ["R", "H", "HN", "HS"]: ok = north if tag.begins_with("C") or Airport.CROSSINGS.has(tag) else ex.has(tag)
		elif par == "C": ok = north
		elif par == "A": ok = long or x >= Airport.CONNECTORS.D
		elif par == "B": ok = long or conn.has(tag) or tag in ["D", "E"]
		elif par == "K": ok = x >= k0 - 1.0 and (not tag.begins_with("S") or x >= x0 - 1.0)
		if not ok: out.append(id)
	return out

# ------------------------------------------------------------------ the next stage
## {next, name, items: [{id, kind, text, done, now, need}], ready, share (0..1)}; next = 0 at the last stage.
func stage_progress() -> Dictionary:
	var n: int = co.s.stage + 1
	if n > 4:
		var left: Array = Projects.P.keys().filter(func(i): return not has(i))
		return {"next": 0, "name": "", "items": left.map(func(i): return {"id": i, "kind": "project", "text": of(i).name, "done": false}), "ready": false, "share": 1.0 - float(left.size()) / Projects.P.size()}
	var g: Dictionary = Stages.GOALS[n]; var items := []
	for p in g.projects: items.append({"id": p, "kind": "project", "text": of(p).name, "done": has(p)})
	for k in g.equipment: items.append({"id": k, "kind": "equipment", "text": "%s: %s or better" % [Models.NAMES[k], Ledger.inside(Models.M[k][g.equipment[k]].name)], "done": co.s.equipment[k].model >= g.equipment[k], "now": co.s.equipment[k].model, "need": g.equipment[k]})
	items.append({"id": "reputation", "kind": "reputation", "text": "Reputation %d" % int(g.reputation), "done": co.s.reputation >= g.reputation, "now": snappedf(co.s.reputation, 0.1), "need": g.reputation})
	items.append({"id": "shifts", "kind": "shifts", "text": "%d shifts worked" % g.shifts, "done": co.s.stats.shifts >= g.shifts, "now": co.s.stats.shifts, "need": g.shifts})
	var done: int = items.filter(func(i): return i.done).size()
	return {"next": n, "name": Stages.S[n].name, "items": items, "ready": done == items.size(), "share": float(done) / items.size()}

## Moves on when everything is in place. Returns the new stage or 0.
func check_stage() -> int:
	if co.s.get("place", "") != "": return 0                  # the company moves when he buys the next tower
	if co.s.stage >= 4 or not stage_progress().ready: return 0
	co.s.stage += 1; co.s.stats.stage_days[str(co.s.stage)] = co.s.day; co.s.stats.stage_minutes[str(co.s.stage)] = co.s.stats.minutes
	co.news("%s. %s" % [Stages.S[co.s.stage].title, Stages.S[co.s.stage].text], "stage")
	co.stage_reached.emit(co.s.stage); co.touch("stage")
	return co.s.stage
