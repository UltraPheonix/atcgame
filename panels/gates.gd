extends PanelCommon
## Gates: every gate and stand of the airport as a small field, the one you turn to in detail, and below it who comes in and who leaves next.
## Turning the knob only looks; pushing it in chooses the plane there. The metal under it closes a gate, holds a plane, sends an arrival to another
## gate and calls the ice truck. All of it is what the ramp desk does too (tower/interior/ramp_map.gd, ramp_list.gd, field/field.gd).

const Ramp := preload("res://tower/interior/ramp_map.gd")
const Turnaround := preload("res://tower/interior/ramp_list.gd")
const Flow := preload("res://tower/interior/flow.gd")
const TILE_H := 63.0
const WHY := "closed by Ground"
const FITS := {1: "small planes", 2: "small jets", 3: "middle jets", 4: "big jets"}
const WORK := {"none": "Not yet", "coming": "Coming", "now": "Working", "done": "Done", "ready": "Ready", "no": "Not needed", "need": "Needed", "wait": "In line"}

var groups := []                 ## [{name, ids: [..], cols}]
var order: Array[String] = []    ## every stand, as the knob walks through them
var picked := ""
var show := "all"                ## "all", "out" or "in": which planes the list shows
var says := ""                   ## the answer to the last key, for some seconds
var tiles := []                  ## [[Rect2, id], ...] to touch
var rows := []                   ## [[Rect2, Aircraft], ...]
var _says_t := 0.0
var _by := {}                    ## stand -> {here, coming, leaving}
var _seen := {}           ## gate -> state(), until the next look at the airport
var _next := []
var _hot := ""
var _hand := false               ## the player has turned to a gate: it stays there

func build() -> void:
	rate = 0.25; own_clock()
	var by := {}
	for id in Airport.stands: by.get_or_add(Airport.stands[id].kind, []).append(str(id))
	for g in [["Gates", "gate", 7], ["Far stands, by bus", "remote", 8], ["Cargo", "cargo", 4], ["Small planes", "ga", 4]]:
		var l: Array = by.get(g[1], []); l.sort_custom(func(a, b): return int(a) < int(b)); groups.append({"name": g[0], "ids": l, "cols": g[2]})
		for id in l: order.append(id)
	Bus.selection_changed.connect(func(a): if a != null and Airport.stands.has(a.stand): _hand = false; tick(0.0))
	mouse_exited.connect(func(): _hot = ""; tick(0.0))

func fresh() -> void: picked = ""; says = ""; _hand = false

## The metal strip under this screen (core/control_strip.gd).
func controls() -> Array:
	return [
		{"kind": "list", "id": "gate", "text": "Turn: next gate", "say": "next gate, press: choose the plane there", "write": step, "press": choose},
		{"kind": "turn", "id": "show", "text": "Show", "names": ["All", "Out", "In"], "values": ["all", "out", "in"], "read": func(): return show, "write": func(v): show = v; tick(0.0)},
		{"kind": "keys", "cols": 2, "keys": [
			{"id": "hold", "text": "Hold 5 min", "say": "hold this plane at its gate for 5 minutes, or let it go", "press": hold, "lamp": func(): return "wait" if held() else ""},
			{"id": "other", "text": "Other gate", "say": "send the arrival to another gate", "press": other},
			{"id": "close", "text": "Close gate", "say": "close or open this gate", "press": close, "lamp": func(): return "bad" if Ramp.closed(picked) != "" else ""},
			{"id": "ice", "text": "Ice truck", "say": "send the ice truck to this plane", "press": ice, "lamp": func(): return "wait" if _icy(_here()) else ""}]},
		{"kind": "bright"}]

# ------------------------------------------------------------------ what the controls do
func tell(t: String, good := true) -> void: _hand = true; says = t; _says_t = 6.0; UiKit.click("confirm" if good else "error"); tick(0.0)      # the gate stays: the next press means the same plane
func step(by: int) -> void:
	_hand = true; picked = order[posmod(order.find(picked) + by, order.size())]; tick(0.0)
func _here() -> Aircraft: return (_by.get(picked, {}) as Dictionary).get("here")
func _coming() -> Aircraft: return (_by.get(picked, {}) as Dictionary).get("coming")
func choose() -> void:
	var a := _here(); if a == null: a = _coming()
	if a == null: tell("Nobody is at gate %s" % picked, false)
	else: PanelCommon.pick(a); Bus.ui_sound.emit("strip")
func held() -> bool: var a := _here(); return a != null and Turnaround.holds.has(a.id)
func hold() -> void:
	var a := _here()
	if a == null or a.is_arrival or a.phase != PH.PARKED: tell("Nobody is getting ready at gate %s" % picked, false); return
	if Turnaround.holds.has(a.id): Turnaround.release(a); tell("%s may leave again" % a.callsign)
	elif a.request == &"PUSH": tell("%s has asked already: answer on the radio" % a.callsign, false)
	else: Turnaround.hold(a); tell("%s waits 5 minutes more" % a.callsign)
func close() -> void:
	var f := Ramp.fld(); if f == null or picked == "": return
	if Ramp.closed(picked) != "": f.close_stand(picked, ""); tell("Gate %s is open again" % picked)
	else: f.close_stand(picked, WHY); tell("Gate %s is closed" % picked)
func other() -> void:
	var a := _coming(); var tr: Variant = Sim.modules.get("traffic")
	if a == null or tr == null: tell("Nobody is coming to gate %s" % picked, false); return
	if a.phase == PH.TAXI_IN: tell("%s is taxiing there already" % a.callsign, false); return
	var old := a.stand; tr.reassign_stand(a)
	if a.stand == old or not Ramp.usable(a.stand): a.stand = old; tell("No other gate is free for %s" % a.callsign, false); return
	picked = a.stand; tell("%s goes to gate %s, not %s" % [a.callsign, a.stand, old])
func _icy(a: Aircraft) -> bool: var f := Ramp.fld(); return a != null and f != null and f.needs_deicing() and not a.is_arrival and not f.treated.has(a.id) and not f.deicing.busy.has(a.id) and not a.id in f.deicing.queue
func ice() -> void:
	var a := _here()
	if not _icy(a): tell("No ice at gate %s" % picked if a != null else "Nobody is at gate %s" % picked, false); return
	Ramp.fld().deice(a.id); tell("The ice truck goes to %s" % a.callsign)

# ------------------------------------------------------------------ what is true now
func tick(d: float) -> void:
	_says_t -= d; if _says_t <= 0.0: says = ""
	_by.clear(); _seen.clear()
	for a: Aircraft in Sim.aircraft:
		if not Airport.stands.has(a.stand) or a.phase == PH.CRASHED: continue
		var q: Dictionary = _by.get_or_add(a.stand, {})
		if a.phase in [PH.PARKED, PH.ARRIVED]: q.here = a
		elif a.phase == PH.PUSHBACK: q.leaving = a
		elif a.is_arrival and (not q.has("coming") or gate_at(a) < gate_at(q.coming)): q.coming = a
	_next = _coming_and_going(); var s := Game.selected
	if not _hand: picked = s.stand if s != null and Airport.stands.has(s.stand) and (s.is_arrival or s.phase == PH.PARKED) else (str(_next[0].ac.stand) if not _next.is_empty() else order[0])
	again()

## Seconds until an arrival stands at its gate.
static func gate_at(a: Aircraft) -> float:
	if not a.on_ground: return Flow.landing_eta(a) + 260.0
	if Airport.stands.has(a.stand): return 30.0 + (absf(a.pos.x - float(Airport.stands[a.stand].x)) + absf(a.pos.z - float(Airport.stands[a.stand].z))) / 7.0
	return 200.0

## Who moves next, one line each: {ac, t (s from now), out}
func _coming_and_going() -> Array:
	var l := []
	for id in _by:
		var q: Dictionary = _by[id]
		if q.has("here") and not q.here.is_arrival and q.here.phase == PH.PARKED and show != "in": l.append({"ac": q.here, "t": -1000.0 - waited(q.here) if q.here.request == &"PUSH" else q.here.sched_time - Sim.time, "out": true})
		if q.has("coming") and show != "out": l.append({"ac": q.coming, "t": gate_at(q.coming), "out": false})
	l.sort_custom(func(a, b): return a.t < b.t); return l

## [kind, name, small word at the right] of one field
func state(id: String) -> Array:
	if _seen.has(id): return _seen[id]      # asked three times for one drawing
	return _state_of(id)
func _state_of(id: String) -> Array:
	var q: Dictionary = _by.get(id, {}); var shut := Ramp.closed(id) != ""
	if q.has("here"):
		var a: Aircraft = q.here
		if a.request == &"PUSH": return ["ask", a.callsign, "asks"]
		return ["shut_in" if shut else ("in" if a.is_arrival else "out"), a.callsign, "came in" if a.is_arrival else ("late" if a.sched_time < Sim.time else clock_at(a.sched_time))]
	if q.has("leaving"): return ["leaving", q.leaving.callsign, "leaves"]
	if shut: return ["shut", "Closed", ""]
	if Ramp.bridge_stuck(id): return ["shut", "Broken", ""]
	if q.has("coming"): return ["coming", q.coming.callsign, "%d min" % ceili(gate_at(q.coming) / 60.0)]
	return ["free", "free", ""]

func look() -> Variant:
	_seen.clear(); for id in order: _seen[id] = _state_of(id)
	var l := [picked, show, says, _hot, Game.selected.id if Game.selected != null else 0, _next.size()]
	for id in order: l.append(state(id))
	for n in _next.slice(0, 12): l.append(_line(n))
	l.append(_detail()); return l

# ------------------------------------------------------------------ the page
func paint() -> void:
	if _seen.is_empty(): look()
	var n := {}; for id in order: var k: String = state(id)[0]; n[k] = n.get(k, 0) + 1
	var shut: int = n.get("shut", 0) + n.get("shut_in", 0); var soon: int = n.get("coming", 0); var free: int = n.get("free", 0); var taken := order.size() - soon - free - int(n.get("shut", 0))
	if says != "": UiKit.top(self, size.x, "Gates", says, 1.0, UiKit.ON)
	else: UiKit.top(self, size.x, "Gates", "%d taken, %d coming, %d free%s" % [taken, soon, free, ", %d closed" % shut if shut > 0 else ""])
	tiles.clear(); var y := UiKit.TOP_H
	for i in 2:
		var g: Dictionary = groups[i]; UiKit.headline(self, y, size.x, g.name, "", _busy(g)); y = _tiles(g, 0.0, y + UiKit.BAY_H, size.x)
	UiKit.headline(self, y, size.x, groups[2].name); UiKit.label(self, Rect2(size.x * 0.5 + 18, y, 300, UiKit.BAY_H), groups[3].name, UiKit.S_HEAD, UiKit.TEXT, UiKit.LEFT, true); y += UiKit.BAY_H
	_tiles(groups[2], 0.0, y, size.x * 0.5); y = _tiles(groups[3], size.x * 0.5, y, size.x * 0.5)
	# the gate you turned to
	var d := _detail(); UiKit.headline(self, y, size.x, "Gate " + picked, d.word, d.state, UiKit.WAIT if d.warn else UiKit.DIM); y += UiKit.BAY_H
	UiKit.row(self, Rect2(0, y, size.x, UiKit.STRIP_H), d.a, {"fit": 760.0, "side": d.side}); y += UiKit.STRIP_H
	UiKit.row(self, Rect2(0, y, size.x, UiKit.STRIP_H), d.b, {"fit": 760.0, "side": UiKit.LINE2}); y += UiKit.STRIP_H
	# who comes and goes
	UiKit.headline(self, y, size.x, {"all": "Next at the gates", "out": "Leaving next", "in": "Coming in next"}[show], "" if not _next.is_empty() else "nobody", str(_next.size()) if _next.size() > 1 else ""); y += UiKit.BAY_H; rows.clear()
	var m := maxi(1, int((size.y - y + 2.0) / UiKit.STRIP_H)); var h := (size.y - y) / m
	for i in mini(m, _next.size()):
		var a: Aircraft = _next[i].ac; var r := Rect2(0, y, size.x, h); rows.append([r, a]); UiKit.row(self, r, _line(_next[i]), {"fit": 760.0, "side": "dep" if _next[i].out else "arr", "on": a == Game.selected, "hot": _hot == a.callsign}); y += h

func _busy(g: Dictionary) -> String:
	var n: int = g.ids.filter(func(i): return state(i)[0] == "free").size(); return "%d free" % n if n > 0 else "all taken"

func _tiles(g: Dictionary, x0: float, y: float, w: float) -> float:
	var tw: float = w / float(g.cols)
	for i in g.ids.size():
		var id: String = g.ids[i]; var r := Rect2(x0 + (i % int(g.cols)) * tw, y + (i / int(g.cols)) * TILE_H, tw, TILE_H); tiles.append([r, id]); _tile(r, id)
	var n := int(ceilf(float(g.ids.size()) / g.cols)); var last: int = g.ids.size() - (n - 1) * int(g.cols)      # the grid in one go, not a frame for every gate
	for i in n + 1: UiKit.hline(self, x0, x0 + (w if i < n or last == int(g.cols) else last * tw), y + i * TILE_H)
	for i in int(g.cols) + 1: UiKit.vline(self, x0 + i * tw, y, y + (n if i <= last else n - 1) * TILE_H)
	return y + n * TILE_H

func _tile(r: Rect2, id: String) -> void:
	var s := state(id); var on := id == picked; var kind: String = s[0]
	var bg: Color = UiKit.WAIT_BG if kind == "ask" else UiKit.BAD_BG if kind in ["shut", "shut_in"] else UiKit.UP2 if on else UiKit.UP if _hot == id else UiKit.BG
	var edge: Color = {"in": UiKit.ARR, "out": UiKit.DEP, "ask": UiKit.WAIT, "shut": UiKit.BAD, "shut_in": UiKit.BAD, "leaving": UiKit.DEP}.get(kind, UiKit.LINE)
	if bg != UiKit.BG: draw_rect(r, bg)
	var slim := r.size.x < 108.0 # eight in a row: everything one size smaller, all of them alike
	if edge != UiKit.LINE: draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(5, r.size.y - 2)), edge)
	var x := r.position.x + 12.0; var w := r.size.x - 17.0; var nw := UiKit.width(id, 19) + 5.0
	UiKit.label(self, Rect2(x, r.position.y + 5, nw, 24), id, 19, UiKit.ON if on else UiKit.DIM)
	UiKit.label(self, Rect2(x + nw, r.position.y + 5, w - nw, 24), s[2], 15 if slim else 17, UiKit.WAIT if kind == "ask" else UiKit.ARR if kind == "coming" else UiKit.FAINT if kind != "out" or s[2] != "late" else UiKit.DIM, UiKit.RIGHT)
	UiKit.label(self, Rect2(x, r.position.y + 30, w, 28), s[1], 18 if slim else 21, {"free": UiKit.FAINT, "shut": UiKit.BAD, "coming": UiKit.ARR, "ask": UiKit.WAIT}.get(kind, UiKit.TEXT), UiKit.LEFT, kind != "free")
	if on: draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)

static func _went(a: Aircraft) -> String: return PanelCommon.city(a.origin, a.origin) if a.is_arrival else PanelCommon.city(a.destination, a.dest_name)

## The four cells of a line in the list below.
func _line(n: Dictionary) -> Array:
	var a: Aircraft = n.ac; var out := [{"head": true, "w": 196, "val": a.callsign, "cap": StripLogic.type_name(a.type)}, {"w": 104, "cap": "Gate", "val": a.stand}]
	if n.out:
		out.append({"w": 150, "cap": "Late since" if a.sched_time < Sim.time else "Leaves at", "val": clock_at(a.sched_time)})
		if a.request == &"PUSH": out.append({"cap": "Asks to push back", "val": UiKit.mmss(waited(a)), "wait": true})
		elif a.phase == PH.PUSHBACK: out.append({"cap": "Now", "val": "Pushing back"})
		elif Turnaround.holds.has(a.id): out.append({"cap": "Held here", "val": "5 min more", "col": UiKit.WAIT})
		else: out.append(_todo(a))
	else:
		var full: bool = _by.get(a.stand, {}).has("here") or not Ramp.usable(a.stand); var soon: bool = n.t < 420.0
		out.append({"w": 150, "cap": "At the gate", "val": clock_at(Sim.time + n.t)})
		out.append({"cap": "Gate closed" if not Ramp.usable(a.stand) else "Gate still taken", "val": "Other gate?" if soon else "in %d min" % ceili(n.t / 60.0), "wait": soon} if full else {"cap": "Coming in", "val": _where(a)})
	return out

static func _where(a: Aircraft) -> String:
	if a.phase in [PH.TAXI_IN, PH.VACATING]: return "Taxiing"
	if a.phase == PH.LANDING_ROLL: return "Landing"
	return "%d miles out" % maxi(1, roundi(Flow.togo_nm(a)))

## What still has to be done before it can leave.
static func _todo(a: Aircraft) -> Dictionary:
	var l := []
	for k in [["fuel", "Fuel"], ["baggage", "Bags"]]: if not Turnaround.service(a, k[0]) in ["done", "no", "ready"]: l.append(k[1])
	if not l.is_empty(): return {"cap": "Still to do", "val": " and ".join(l).capitalize() if l.size() == 1 else "Fuel, bags"}
	return {"cap": "All loaded", "val": "Has its route" if a.has_clearance else "Needs route"}

## The gate that is picked: headline and two rows of cells.
func _detail() -> Dictionary:
	var q: Dictionary = _by.get(picked, {}); var s: Dictionary = Airport.stands.get(picked, {}); var why := Ramp.closed(picked); var broken := Ramp.bridge_stuck(picked)
	var out := {"word": "for " + str(FITS.get(int(s.get("size", 3)), "all planes")), "state": "", "warn": false, "side": UiKit.LINE2}
	if why != "": out.state = why.capitalize(); out.warn = true
	elif broken: out.state = "The bridge is broken"; out.warn = true
	elif q.has("here") and q.has("coming"): out.state = "%s comes here next" % q.coming.callsign
	if q.has("here") or q.has("leaving"):
		var a: Aircraft = q.here if q.has("here") else q.leaving; out.side = "arr" if a.is_arrival else "dep"
		out.a = [{"head": true, "w": 196, "val": a.callsign, "cap": StripLogic.type_name(a.type)}, {"w": 254, "cap": "Came from" if a.is_arrival else "Flies to", "val": _went(a)}, _line({"ac": a, "t": 0.0, "out": true})[3] if not a.is_arrival else {"cap": "Now", "val": "People get off"}]
		var need := Ramp.fld() != null and Ramp.fld().needs_deicing() and not a.is_arrival; out.b = []
		for k in [["fuel", "Fuel"], ["baggage", "Bags"], ["tug", "Tug"]]: var w := Turnaround.service(a, k[0]); out.b.append({"w": 150, "cap": k[1], "val": WORK[w], "col": UiKit.GO if w in ["done", "ready"] else UiKit.TEXT if w in ["now", "coming"] else UiKit.DIM})
		var i := Turnaround.ice(a); out.b.append({"w": 150, "cap": "Ice", "val": WORK[i] if need or i in ["now", "wait", "done"] else "No ice", "col": UiKit.GO if i == "done" else UiKit.WAIT if need and i == "need" else UiKit.DIM})
		out.b.append({"cap": "Route", "val": "Given" if a.has_clearance else "Not yet", "col": UiKit.GO if a.has_clearance else UiKit.DIM}); return out
	var c: Aircraft = q.get("coming")
	if c != null:
		out.side = "arr"; var t := gate_at(c)
		out.a = [{"head": true, "w": 196, "val": c.callsign, "cap": StripLogic.type_name(c.type)}, {"w": 254, "cap": "Comes from", "val": _went(c)}, {"cap": "At the gate", "val": clock_at(Sim.time + t)}]
	else: out.a = [{"head": true, "w": 196, "val": "Closed" if why != "" or broken else "Free", "cap": "nobody here"}, {"w": 254, "cap": "Next plane", "val": "Nobody planned"}, {"cap": "Fits", "val": str(FITS.get(int(s.get("size", 3)), "all planes")).capitalize()}]
	out.b = [{"w": 196, "cap": "Jet bridge" if s.get("kind", "") == "gate" else "Way in", "val": "Broken" if broken else ("Works" if s.get("kind", "") == "gate" else ("By bus" if s.get("kind", "") == "remote" else "On foot")), "bad": broken}, {"w": 254, "cap": "This gate is", "val": "Closed" if why != "" else "Open", "bad": why != ""}, {"cap": "Coming in", "val": _where(c)} if c != null else {"cap": "Tug", "val": "Not needed", "col": UiKit.DIM}]
	return out

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var h := ""
		for t in tiles: if t[0].has_point(e.position): h = t[1]
		for r in rows: if r[0].has_point(e.position): h = r[1].callsign
		if h != _hot: _hot = h; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW; tick(0.0)
	elif e is InputEventMouseButton and e.pressed:
		accept_event()
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: step(-1); return
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: step(1); return
		if e.button_index != MOUSE_BUTTON_LEFT: return
		for t in tiles: if t[0].has_point(e.position): picked = t[1]; _hand = true; Bus.ui_sound.emit("click"); tick(0.0); return
		for r in rows: if r[0].has_point(e.position): PanelCommon.pick(r[1]); Bus.ui_sound.emit("strip"); return
