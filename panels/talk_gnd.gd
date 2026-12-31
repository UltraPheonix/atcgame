extends "res://panels/talk_page.gd"
## The radio glass of Ground: a taxi order has the rows To (runway and holding point together), By (the letters of the way, as it is drawn on the map), Give way to and Stop before.
## A plane at a gate has one row more: what can be done with the gate (panels/work_gate.gd).

const Route := preload("res://panels/work_route.gd")
const Gate := preload("res://panels/work_gate.gd")

func also() -> String: return "%s|%s|%s|%s" % [super.also(), Gate.picked, Gate.said(), Gate.state(Gate.picked) if Gate.picked != "" else ""]

func _slot_rows(c: Dictionary) -> Array:
	if not c.t in Route.ORDERS: return super._slot_rows(c)
	var out := []; var by := {}; for r in super._slot_rows(c): for q in r.items: for k in ["runway", "entry", "stand", "route", "short"]: if ("_%s_%s" % [c.t, k]) in q.id: by[k] = r
	if c.t == "TAXI": out.append(_goal_row(c))
	elif by.has("stand"): out.append(by.stand)
	out.append(_way_row(c)); out.append(_give_way_row())
	if by.has("short"): out.append(by.short)
	return out

## "27L at A1", "27L at A2", "27R at B1": the runway and where it stops before it are one thought.
func _goal_row(c: Dictionary) -> Dictionary:
	var l := []; var rw := str(c.get("runway", "")); var e := str(c.get("entry", "")); var ends := []; for r: String in [rw] + Sim.rwy_config.dep: if Airport.RWY.has(r) and not r in ends: ends.append(r)
	for r: String in ends:
		var n := 0
		for q in Airport.entries(r): if n < (2 if r == rw else 1) or r == rw and q.name == e: n += 1; l.append(it("opt_TAXI_entry_%s_%s" % [r, q.name], "%s at %s" % [r, q.name], _goal.bind(r, q.name), {"on": r == rw and q.name == e}))
	l.append(it("row_TAXI_entry", "\u2026", _open_all.bind("TAXI", "entry"), {"stay": true})); l.append(it("row_TAXI_runway", "runway" if rw == "" else "other runway", _open_all.bind("TAXI", "runway"), {"open": rw == ""}))
	return {"cap": "To", "items": l, "open": rw == "" or e == ""}
func _goal(rw: String, e: String) -> void:
	var c: Dictionary = brain.cmd_of("TAXI"); brain.editing = "TAXI"; if str(c.get("runway", "")) != rw: brain.set_value("runway", rw)
	brain.editing = "TAXI"; brain.set_value("entry", e)

## The letters of the way. A touch on one leaves it out; more of them come from the map.
func _way_row(c: Dictionary) -> Dictionary:
	var l := []; var via := Answers.way(c); var known: bool = c.has("route")
	for i in via.size(): l.append(it("via_%s_%d" % [via[i], i], str(via[i]), Callable(), {"on": true}))
	if known and via.is_empty(): l.append(it("via_none", "straight there", Callable(), {"on": true}))
	if not c.get("_drawn", []).is_empty(): l.append(it("undo", "undo", Route.undo.bind(brain)))
	elif known and Route.others(brain).size() > 1: l.append(it("another", "another way", Route.another.bind(brain)))
	l.append(it("row_%s_route" % c.t, "\u2026" if known else "choose", _open_all.bind(c.t, "route"), {"stay": true, "open": not known}))
	return {"cap": "By", "items": l, "open": not known, "note": "or touch it on the map" if via.size() < 5 else ""}

func _give_way_row() -> Dictionary:
	var c: Dictionary = brain.cmd_of("GIVE_WAY"); var l := [it("free_GIVE_WAY", "nobody", brain.remove.bind("GIVE_WAY"), {"on": c.is_empty()})]; var a: Aircraft = panel.ac(); var near := []
	for p in brain.desc("GIVE_WAY").get("params", []): if p.key == "to": near = p.get("options", []).duplicate()
	near.sort_custom(func(p, q): return _dist(p, a) < _dist(q, a)); if near.is_empty() and c.is_empty(): return {"cap": "Give way to", "items": l + [it("no_GIVE_WAY", "nobody is near", Callable(), {"off": true})]}
	for o in near.slice(0, 3): var x := Phraseology.find_aircraft(o.value); if x != null: l.append(it("opt_GIVE_WAY_to_%s" % o.value, x.callsign, _give_way.bind(o.value), {"on": str(c.get("to", "")) == str(o.value)}))
	return {"cap": "Give way to", "items": l}
func _give_way(v: Variant) -> void:
	var m := Answers.main_of(brain.stack); if brain.cmd_of("GIVE_WAY").is_empty(): brain.pick("GIVE_WAY")
	brain.editing = "GIVE_WAY"; brain.set_value("to", v); if not brain.cmd_of(m).is_empty(): brain.editing = m; brain.blank = ""; brain.editing_changed.emit(true)
## It has its own row here already.
func _with(c: Dictionary) -> Array: return [] if c.t == "GIVE_WAY" and not Route.order(brain).is_empty() and brain.editing != "GIVE_WAY" else super._with(c)

# ------------------------------------------------------------------ the gate
func _all_orders(a: Aircraft) -> Array:
	var out := super._all_orders(a); var g := gate_row(a); if not g.is_empty(): out.insert(mini(out.size(), 2), g)
	return out
func gate_row(a: Aircraft) -> Dictionary:
	if a == null or not Airport.stands.has(a.stand) or a.phase in [P.TAXI_OUT, P.HOLD_SHORT, P.PUSHBACK, P.CLIMB, P.LINED_UP, P.TAKEOFF_ROLL]: return {}
	var l := [it("gate_is", a.stand, Callable(), {"known": true})]
	if Gate.can_hold(a): l.append(it("gate_hold", "let it go" if Gate.held(a) else "hold 5 min", Gate.hold.bind(a), {"on": Gate.held(a)}))
	if Gate.can_move(a): l.append(it("gate_other", "another gate", Gate.other.bind(a)))
	if Gate.icy(a): l.append(it("gate_ice", "ice truck", Gate.ice.bind(a)))
	l.append(it("gate_close", "open it" if Gate.shut(a.stand) else "close it", Gate.close.bind(a.stand), {"on": Gate.shut(a.stand)}))
	return {"cap": "Gate", "items": l, "note": Gate.said() if l.size() < 4 else ""}

## A gate that was touched on the map while no plane is chosen: who is there, and close it or open it.
func _nobody_there() -> void:
	super._nobody_there(); if Gate.picked == "" or not Game.is_player(panel.position_id): return
	var r := Rect2(PAD, HEADLINE + 8.0, size.x - PAD * 2.0, 64); draw_rect(Rect2(0, HEADLINE, size.x, 80), UiKit.UP); UiKit.label(self, r, "Gate " + Gate.picked, Style.S_KNOWN, UiKit.ON, UiKit.LEFT, true); UiKit.label(self, Rect2(r.position.x + COL, r.position.y, r.size.x - COL - 200, 64), Gate.state(Gate.picked), Style.S_ROW, UiKit.TEXT)
	_small("gate_close", Rect2(r.end.x - 180, r.position.y + 8, 180, 48), "Open it" if Gate.shut(Gate.picked) else "Close it", Gate.close.bind(Gate.picked))
