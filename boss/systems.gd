class_name BossSystems
extends RefCounted
## Every system of the tower and the airport: how it is, where it is heading, what hangs on it, and its real switches.

const S := {    ## id: [name, side, group, place, feeds, who looks after it]
	"mains": ["City power", "tower", "Electricity", "level:B", ["transformer", "gen1", "lifts"], "tech"], "lines": ["City lines", "tower", "Electricity", "level:B", ["transformer"], "tech"], "transformer": ["Transformer", "tower", "Electricity", "level:B", ["board_main"], "tech"],
	"gen1": ["Generator 1", "tower", "Electricity", "level:11", ["board_ess"], "tech"], "gen2": ["Generator 2", "tower", "Electricity", "level:B", ["board_ess"], "tech"], "fuel_store": ["Generator fuel", "tower", "Electricity", "level:B", ["gen1", "gen2"], "tech"], "batteries": ["Batteries", "tower", "Electricity", "level:10", ["board_ups"], "tech"],
	"board_main": ["Main board", "tower", "Electricity", "level:11", ["board_ess", "lifts", "lights", "heating"], "tech"], "board_ess": ["Essential board", "tower", "Electricity", "level:11", ["board_ups", "chillers", "water", "cooling_unit", "radio_main", "radio_standby", "runway_lights"], "tech"], "board_ups": ["Safe board", "tower", "Electricity", "level:11", ["computers", "network", "desks", "cameras"], "tech"],
	"chillers": ["Chillers", "tower", "Cooling", "level:B", ["water"], "tech"], "water": ["Cooling water", "tower", "Cooling", "level:B", ["cooling_unit"], "tech"], "cooling_unit": ["Server hall cooling", "tower", "Cooling", "level:11", ["computers", "network", "radar_computers"], "tech"],
	"computers": ["Computers", "tower", "Computers", "level:10", ["flight_data", "recorder", "desks"], "tech"], "network": ["Network", "tower", "Computers", "level:10", ["desks", "radar_computers", "cameras", "phones"], "tech"], "radar_computers": ["Radar computers", "tower", "Computers", "level:10", ["desks"], "tech"], "flight_data": ["Flight data", "tower", "Computers", "level:10", ["desks"], "tech"], "recorder": ["Recorder", "tower", "Computers", "level:10", [], "tech"], "clocks": ["Clocks", "tower", "Computers", "level:10", [], "tech"],
	"radio_main": ["Main radios", "tower", "Radio", "level:11", ["desks"], "tech"], "radio_standby": ["Spare radios", "tower", "Radio", "level:11", ["desks"], "tech"], "aerials": ["Radio aerials", "tower", "Radio", "level:10", ["radio_main", "radio_standby"], "tech"], "phones": ["Telephones", "tower", "Radio", "level:10", [], "tech"],
	"fire_alarm": ["Fire alarm and gas", "tower", "Building", "level:10", [], "tech"], "hoses": ["Fire hoses", "tower", "Building", "level:B", [], "tech"], "doors": ["Doors", "tower", "Building", "level:G", [], "guard"], "lifts": ["Lift", "tower", "Building", "level:8", [], "tech"], "cameras": ["Cameras", "tower", "Building", "level:10", [], "tech"], "desks": ["Desks and screens", "tower", "Building", "level:12", [], "tech"], "lights": ["Lights in the tower", "tower", "Building", "level:11", [], "tech"], "heating": ["Window heating", "tower", "Building", "level:12", [], "tech"],
	"grid": ["Airport power", "airport", "Electricity", "field", ["runway_lights", "approach_lights", "taxi_lights", "ils_27R", "ils_27L", "ils_09L", "ils_09R", "fuel_farm", "ground_power", "baggage", "mains"], "electric"], "runway_lights": ["Runway lights", "airport", "Lights", "field", ["runway_n", "runway_s"], "electric"], "approach_lights": ["Approach lights", "airport", "Lights", "field", ["runway_n", "runway_s"], "electric"], "taxi_lights": ["Taxiway lights", "airport", "Lights", "field", [], "electric"], "stop_bars": ["Stop bars", "airport", "Lights", "field", [], "electric"],
	"ils_27R": ["Landing beam 27R", "airport", "Landing aids", "runway:09L/27R", ["runway_n"], "electric"], "ils_27L": ["Landing beam 27L", "airport", "Landing aids", "runway:09R/27L", ["runway_s"], "electric"], "ils_09L": ["Landing beam 09L", "airport", "Landing aids", "runway:09L/27R", ["runway_n"], "electric"], "ils_09R": ["Landing beam 09R", "airport", "Landing aids", "runway:09R/27L", ["runway_s"], "electric"],
	"radar_head": ["Approach radar", "airport", "Landing aids", "field", ["radar_computers"], "electric"], "surface_radar": ["Ground radar", "airport", "Landing aids", "field", ["desks"], "electric"], "wind": ["Wind masts", "airport", "Weather", "field", ["desks"], "electric"], "visibility": ["Visibility sensors", "airport", "Weather", "field", ["desks"], "electric"], "cloud": ["Cloud meter", "airport", "Weather", "field", ["desks"], "tech"], "links": ["Cables to the airport", "airport", "Electricity", "level:10", ["radar_head", "radio_main", "ils_27R", "ils_27L", "wind"], "tech"],
	"runway_n": ["Runway 09L/27R", "airport", "Runways", "runway:09L/27R", [], "airfield"], "runway_s": ["Runway 09R/27L", "airport", "Runways", "runway:09R/27L", [], "airfield"], "drains": ["Drains", "airport", "Runways", "field", ["runway_n", "runway_s"], "electric"], "birds": ["Birds", "airport", "Runways", "field", ["runway_n", "runway_s"], "airfield"],
	"fuel_farm": ["Fuel farm", "airport", "Apron", "farm", ["bridges"], "electric"], "deice_store": ["De-icing store", "airport", "Apron", "station", [], "snow"], "bridges": ["Gate bridges", "airport", "Apron", "terminal", [], "electric"], "ground_power": ["Power at the gates", "airport", "Apron", "terminal", ["bridges"], "electric"], "baggage": ["Baggage hall", "airport", "Apron", "bags", [], "ramp"],
	"fire_station": ["Fire engines", "airport", "Safety", "station", [], "electric"], "vehicles": ["Cars and tugs", "airport", "Safety", "station", [], "ramp"], "fence": ["Fence", "airport", "Safety", "gate:west", [], "guard"],
}
const LINE := {"lines": "lines", "transformer": "transformer", "fuel_store": "fuel_store", "batteries": "strings", "chillers": "chillers", "water": "water", "cooling_unit": "cooling_unit", "computers": "cards", "radio_main": "transmitters", "aerials": "aerials", "links": "fibre", "fire_alarm": "smoke", "hoses": "fire_pump", "doors": "doors", "cameras": "cams", "cloud": "cloud"}
const RACKS := {"rack_a": "A", "rack_b": "B", "rack_c": "C"}
## What the airport has to do without when it is down: a sentence for people, not a list of other machines
const WITHOUT := {
	"mains": "Without it: the generators carry the tower, as long as their fuel lasts.", "lines": "Without them: the generators carry the tower, as long as their fuel lasts.", "transformer": "Without it: the generators carry the tower, as long as their fuel lasts.",
	"gen1": "Without it: only Generator 2 is left when the city power goes.", "gen2": "Without it: only Generator 1 is left when the city power goes.", "fuel_store": "Without it: the generators run dry.", "batteries": "Without them: every screen is dark until a generator runs.",
	"board_main": "Without it: no lift, no heating and no light in the tower.", "board_ess": "Without it: no cooling and no radios, and the desks live on the batteries.", "board_ups": "Without it: every desk and every server stops at once.",
	"chillers": "Without them: the cooling water is warm in 4 min.", "water": "Without it: the server hall gets hot in 3 min.", "cooling_unit": "Without it: the server hall gets hot, and the servers switch themselves off.",
	"computers": "Without them: no strips on the desks, no radar picture, no recording.", "network": "Without it: every screen stands still.", "radar_computers": "Without them: Approach sees no planes on its screen.", "flight_data": "Without it: no strips on the desks and no gate list.", "recorder": "Without it: nothing that is said is kept.", "clocks": "Without them: every desk goes by its own watch.",
	"radio_main": "Without them: the desks talk over the spare radios.", "radio_standby": "Without them: nothing is left when the main radios go.", "aerials": "Without them: no plane hears the tower.", "phones": "Without them: nobody outside can reach us.",
	"fire_alarm": "Without it: a fire is noticed when somebody smells it.", "hoses": "Without them: a fire in the tower waits for the engines.", "doors": "When they stay open, anybody can walk in.", "lifts": "Without it: everybody takes the stairs, with everything they carry.", "cameras": "Without them: somebody has to walk there and look.", "desks": "Without them: the controllers have only the window.", "lights": "Without them: the cab is dark.", "heating": "Without it: the windows fog up.",
	"grid": "Without it: no runway lights, no landing beams, no fuel pumps.", "runway_lights": "Without them: nobody lands in the dark or in fog.", "approach_lights": "Without them: nobody lands in fog.", "taxi_lights": "Without them: planes creep to their gates in the dark.", "stop_bars": "Without them: in fog only a voice keeps a plane off the runway.",
	"ils_27R": "Without it: nobody lands on 27R in fog or low cloud.", "ils_27L": "Without it: nobody lands on 27L in fog or low cloud.", "ils_09L": "Without it: nobody lands on 09L in fog or low cloud.", "ils_09R": "Without it: nobody lands on 09R in fog or low cloud.",
	"radar_head": "Without it: Approach works with the small spare radar.", "surface_radar": "Without it: Ground sees only what the windows show.", "wind": "Without them: the pilots get an old wind.", "visibility": "Without them: nobody knows how far one sees on the runways.", "cloud": "Without it: somebody has to guess how low the clouds are.", "links": "Without them: no radar, no wind and no landing beams from the field.",
	"runway_n": "Without it: 09R/27L has to take everybody.", "runway_s": "Without it: 09L/27R has to take everybody.", "drains": "Without them: water stands on both runways as soon as it rains.", "birds": "One bird in an engine can end a flight.",
	"fuel_farm": "Without it: the fuel trucks have nothing to fill up with.", "deice_store": "Without it: nobody leaves when there is ice.", "bridges": "Without them: the passengers take the stairs.", "ground_power": "Without it: every plane runs its own engine at the gate.", "baggage": "Without it: the bags pile up, and the planes wait for them.",
	"fire_station": "Without them: nobody can put out a plane.", "vehicles": "Without them: the teams walk, and everything takes longer.", "fence": "Without it: anybody can walk onto the field.",
}

var b: BossBrain
var fed_by := {}
var _rows := {}
var _hist := {}
var _at := -1.0
var _h := 0.0

func _init(brain: BossBrain) -> void:
	b = brain
	for s in S: fed_by[s] = []; _hist[s] = []
	for s in S: for q in S[s][4]: fed_by[q].append(s)
func bld() -> Building: return b.w.bld
func f() -> AirportField: return b.w.f

# ------------------------------------------------------------------ how it is: [state, text, level 0..1]
func _state(id: String) -> Array:
	var d := bld(); var a := f(); var works := b.w.works
	if id == "cooling_unit" and d != null and d.rack_temp > 40.0: return ["bad", "The racks have %d degrees. At 46 the servers switch themselves off." % roundi(d.rack_temp), _level(id, "fault")]
	if LINE.has(id) and works != null:
		var l: Dictionary = works.find(LINE[id]); if not l.is_empty(): if id != "computers" or l.state != "off": return [{"ok": "good", "warn": "watch", "fault": "bad", "off": "bad"}[l.state], l.text, _level(id, l.state)]      # "off" is a machine that has no electricity: that is down, and not at rest
	if d != null:
		match id:
			"mains": return ["good", "%d volts from the town" % int(d.mains_volts), clampf(d.mains_volts / 400.0, 0.0, 1.0)] if d.mains and d.mains_volts > 370.0 else (["watch", "Only %d volts" % int(d.mains_volts), d.mains_volts / 400.0] if d.mains else ["bad", "Dark" if d.outages.has("town") else "Cut off", 0.0])
			"gen1": return {Building.Gen.OFF: ["good" if d.gen_mode == "AUTO" and not d.faults.has("gen_start") else "watch", "Ready" if d.gen_mode == "AUTO" else "Its key is on %s" % d.gen_mode.capitalize(), d.fuel / Building.TANK_L], Building.Gen.FAILED: ["bad", "It does not start", 0.0]}.get(d.gen, ["watch", "Runs, %d litres left, %d degrees" % [int(d.fuel), int(d.gen_temp)], d.fuel / Building.TANK_L])
			"gen2": return ["good", "Ready", 1.0] if d.gen2 == Building.Gen.OFF else (["bad", "It does not start", 0.0] if d.gen2 == Building.Gen.FAILED else ["watch", "Runs", d.fuel2 / Building.TANK2_L])
			"board_main", "board_ess", "board_ups":
				var k: String = {"board_main": "MAIN", "board_ess": "ESS", "board_ups": "UPS"}[id]; var out := d.breakers.keys().filter(func(c): return Building.CIRCUITS[c][1] == k and d.breakers[c] == "tripped").size(); if not d.board[k]: return ["bad", "No electricity", 0.0]
				return ["watch" if out > 0 else "good", "%d %s out" % [out, "breaker" if out == 1 else "breakers"] if out > 0 else "%d kilowatts" % int(d.load_kw[k]), clampf(d.load_kw[k] / 100.0, 0.0, 1.0)]
			"computers":      # a rack is off: three of the servers with C, half of all pairs with A or B
				var dark := RACKS.keys().filter(func(k: String) -> bool: return not d.live(k)).map(func(k: String) -> String: return RACKS[k]); return ["watch" if dark.size() == 1 else "bad", "Rack %s has no electricity" % " and ".join(PackedStringArray(dark)), 1.0 - dark.size() / 3.0]
			"network": return _job("net")
			"radar_computers": return _job("radar")
			"flight_data": return _job("flight")
			"recorder": return _job("record")
			"clocks": return ["good", "All show the same time", 1.0] if d.board.UPS else ["bad", "Stopped", 0.0]
			"radio_standby": return ["good", "Ready", 1.0] if d.live("radio_stby") else ["bad", "No electricity", 0.0]
			"phones": return ["bad", "No dial tone", 0.0] if b.incidents.running("phones_dead") or not d.board.UPS else ["good", "All lines work", 1.0]
			"lifts": return ["good", "Runs", 1.0] if d.live("lift") and not b.incidents.running("lift_stuck") else ["bad", "Stands still", 0.0]
			"desks": var n := ["desk_del", "desk_gnd", "desk_twr", "desk_app"].filter(func(c): return d.live(c)).size(); return ["good" if n == 4 else "bad", "%d of 4 desks work" % n, n / 4.0]
			"lights": return ["good", "On", 1.0] if d.live("cab_lights") else ["watch", "Dark in the cab", 0.0]
			"heating": return ["good", "Clear windows" if d.fog_glass < 0.3 else "The windows fog up", 1.0 - d.fog_glass] if d.fog_glass < 0.5 else ["watch", "The windows are fogged", 1.0 - d.fog_glass]
	if a != null:
		match id:
			"grid": return ["bad", "The %s line is down" % a.grid, 0.0] if not a.has_power() else (["watch", "%s line, no spare" % a.grid.capitalize(), 0.6] if a.faults.has("feed_north") or a.faults.has("feed_south") else ["good", "%s line, the other one waits" % a.grid.capitalize(), 1.0])
			"runway_lights": return _lit([a.light("09L/27R"), a.light("09R/27L")])
			"approach_lights": return _lit(AirportField.ENDS.map(func(e): return a.light("als_" + e)))
			"taxi_lights": return _lit([a.light("taxi")])
			"stop_bars": return _lit([a.light("stopbars")])
			"radar_head":
				if a.faults.has("radar"): return ["bad", "The big one stands still, the spare one works", 0.3]
				if works != null: for q in ["radar_drive", "radar_tx"]: var l: Dictionary = works.find(q); if not l.is_empty() and l.state != "ok": return ["bad" if l.state == "fault" else "watch", l.text, 0.4]
				return ["good", "Turns", 1.0]
			"surface_radar": return ["good", "Works", 1.0] if not a.faults.has("smr") and (d == null or d.running("surface")) else ["bad", "Dark", 0.0]
			"wind": var n := a.faults.keys().filter(func(q): return q.begins_with("wind_")).size(); return ["good", "%d degrees, %d knots" % [int(a.wind_dir), int(a.wind_kt)], 1.0] if n == 0 else ["watch", "One is stuck", 0.7]
			"visibility": return ["good", "Clear windows", 1.0] if not a.faults.keys().any(func(q): return q.begins_with("rvr_")) else ["watch", "One is dirty", 0.6]
			"runway_n", "runway_s": return _runway(AirportField.PAIRS[0] if id == "runway_n" else AirportField.PAIRS[1])
			"drains": return ["good", "Free", 1.0] if not a.faults.keys().any(func(q): return q.begins_with("drain_")) else ["bad", "One is blocked", 0.4]
			"birds": var r := maxf(a.strike_risk(AirportField.PAIRS[0]), a.strike_risk(AirportField.PAIRS[1])); return ["good" if r < 0.05 else ("watch" if r < 0.2 else "bad"), "Quiet" if r < 0.05 else "%d flocks near the runways" % a.flocks.filter(func(o): return not o.away).size(), 1.0 - minf(1.0, r * 3.0)]
			"fire_station": var c := a.trucks_ready(); return ["good" if c == 3 else ("watch" if c == 2 else "bad"), "%d of 3 engines are ready" % c, c / 3.0]
		if id.begins_with("ils_"): var e := id.trim_prefix("ils_"); return ["off", "Waits, the other end is in use", 0.0] if not a.ils[e].on else (["good", "Transmitter %d, ready" % a.ils[e].tx, 1.0] if a.ils_ok(e) else ["bad", "Off the air", 0.0])
	if id == "vehicles": var n := b.incidents.of_system("vehicles").size(); return ["good", "All cars drive", 1.0] if n == 0 else ["watch", "One is out of action", 0.7]
	return b.plants.state(id)
func _level(id: String, st: String) -> float:
	var wk := b.w.works
	match id:
		"water": return clampf(wk.water.bar / 2.0, 0.0, 1.0)
		"transformer": return clampf(1.0 - (wk.power.oil - 40.0) / 70.0, 0.0, 1.0)
		"fuel_store": return clampf(bld().fuel / Building.TANK_L, 0.0, 1.0)
		"batteries": return bld().ups_share()
		"cooling_unit": return clampf(1.0 - (bld().rack_temp - 20.0) / 25.0, 0.0, 1.0)
	return {"ok": 1.0, "warn": 0.55, "fault": 0.15, "off": 0.0}[st]
func _job(j: String) -> Array:
	var d := bld(); var all := Building.SERVERS.keys().filter(func(s): return Building.job_of(s) == j); var run := all.filter(func(s): return d.running(s)).size()
	return ["bad", "Stopped", 0.0] if run == 0 else (["watch", "One works for two", 0.5] if run < all.size() else ["good", "Runs, %d degrees" % int(d.rack_temp), 1.0])
func _lit(v: Array) -> Array: var m: float = v.min(); return ["good" if m > 0.9 else ("watch" if m > 0.35 else "bad"), "All lamps work" if m > 0.97 else ("Dark" if m <= 0.01 else "%d of 100 lamps work" % roundi(m * 100.0)), m]
func _runway(q: String) -> Array:
	var a := f(); var c := a.worst(q); if Sim.closed_runways.has(q): return ["bad", "Closed: %s" % Sim.closed_runways[q], 0.0]
	return ["good" if c >= 5 else ("watch" if c >= 3 else "bad"), "Dry" if c >= 6 else "%s, braking %s" % [a.surface_text(q, 1).capitalize(), AirportField.BRAKING[c]], c / 6.0]

# ------------------------------------------------------------------ questions
func _fresh() -> void:
	if b.time - _at < 1.0 and not _rows.is_empty(): return
	_at = b.time; for id in S: _rows[id] = _make(id)
func remote_block(id: String) -> String:
	if id in ["mains", "lines", "gen1", "gen2", "board_main", "board_ess", "board_ups", "transformer", "network", "computers", "phones", ""] or not S.has(id): return "" if not id in ["phones"] else b.w.remote_ok()
	return b.w.remote_ok()
func _make(id: String) -> Dictionary:
	var s: Array = S[id]; var v := _state(id); var inc := 0; var who := ""
	for i in b.incidents.list: if i.system == id: inc = i.id; who = i.owner; if i.stage >= 2 and v[0] == "good": v[0] = "watch"
	if b.incidents.found != null and v[0] in ["watch", "bad"] and b.incidents.found.covers(id): v = ["watch", "Not as it should be", v[2]]
	var h: Array = _hist[id]; var was: float = h[-4] if h.size() >= 4 else v[2]; var why := remote_block(id)
	return {"id": id, "name": s[0] if not id in ["runway_n", "runway_s"] else b.w.place_name(s[3]), "side": s[1], "group": s[2], "state": v[0], "text": v[1], "trend": "worse" if v[2] < was - 0.03 else ("better" if v[2] > was + 0.03 else "steady"), "level": v[2], "history": h, "feeds": s[4], "fed_by": fed_by[id], "feeds_text": ", ".join(PackedStringArray(s[4].map(func(q): return String(S[q][0]).to_lower()))), "incident": inc, "who": who, "place": s[3], "remote": why == "", "remote_why": why, "worn": 100.0 - b.upkeep.condition(id)}
func list(side := "", only_bad := false) -> Array: _fresh(); return _rows.values().filter(func(r): return (side == "" or r.side == side) and (not only_bad or r.state in ["watch", "bad"]))
func worst(n := 5) -> Array:
	var l := list("", true); l.sort_custom(func(x, y): return (x.state == "bad" and y.state != "bad") or (x.state == y.state and x.feeds.size() > y.feeds.size())); return l.slice(0, n)
func one(id: String) -> Dictionary:
	if not S.has(id): return {}
	_fresh(); var r: Dictionary = _rows[id].duplicate(); r.needles = b.incidents.found.needles(id) if b.incidents.found != null else ""      # who opens it reads them
	r.controls = controls(id); r.parts = parts(id); return r
## What one has to do without
func without(id: String) -> String: return WITHOUT.get(id, "")
## Racks that have electricity, of three
func racks() -> int: return RACKS.keys().filter(func(k: String) -> bool: return bld() != null and bld().live(k)).size()
func sample() -> void:
	_fresh(); for id in S: _hist[id].append(_rows[id].level); if _hist[id].size() > 60: _hist[id].pop_front()

# ------------------------------------------------------------------ its real switches
func _c(id: String, label: String, kind: String, value: Variant, note := "", options := [], ok := true, why := "", danger := false) -> Dictionary: return {"id": id, "label": label, "kind": kind, "value": value, "options": options, "note": note, "ok": ok, "why": why, "danger": danger}
static func _o(l: Array) -> Array: return l.map(func(x): return {"value": x[0], "label": x[1]} if x is Array else {"value": x, "label": String(x).capitalize()})
func controls(id: String) -> Array:
	var d := bld(); var a := f(); var wk := b.w.works; var o := []
	if d != null:
		match id:
			"mains", "transformer": o = [_c("transfer", "Change-over", "choice", d.transfer, "Which source carries the tower", _o([["AUTO", "Auto"], ["MAINS", "City"], ["GEN", "Generator"]]))]; if id == "mains": o.append(_c("save", "Save electricity", "switch", d.breakers.glass_heat == "off", "Window heating, sockets and air conditioning off"))
			"gen1": o = [_c("mode", "Key", "choice", d.gen_mode, "On Auto it starts by itself", _o([["OFF", "Off"], ["AUTO", "Auto"], ["RUN", "Run"]])), _c("reset", "Reset", "press", false, "After a failed start", [], d.gen == Building.Gen.FAILED, "It has not failed")]
			"gen2": o = [_c("mode", "Key", "choice", d.gen2_mode, "The small one carries only the most important part", _o([["OFF", "Off"], ["AUTO", "Auto"], ["RUN", "Run"]])), _c("reset", "Reset", "press", false, "After a failed start", [], d.gen2 == Building.Gen.FAILED, "It has not failed")]
			"batteries": o = [_c("ups", "Batteries", "switch", d.ups_on, "Off: a power cut kills every computer at once", [], true, "", true), _c("weak", "Weak string off", "press", false, "The other three carry on", [], wk != null and wk.power.weak() >= 0, "All strings are healthy")]
			"radio_main": for q in ["DEL", "GND", "TWR", "APP"]: o.append(_c("sel_" + q, "%s desk" % Airport.POSITION_NAMES[StringName(q)], "choice", d.radio_sel[StringName(q)], "", _o([["MAIN", "Main"], ["STANDBY", "Spare"]])))
			"radio_standby": o = [_c("all", "All desks to the spare radios", "press", false, "Weaker, but at once")]
			"lights": o = [_c("cab", "Cab lights", "switch", d.breakers.cab_lights == "on")]
			"heating": o = [_c("glass", "Window heating", "switch", d.knobs.glass_heat, "Against fogged windows, needs a lot of electricity")]
			"lifts": o = [_c("lift", "Lift", "switch", d.breakers.lift == "on", "", [], not b.incidents.running("lift_stuck"), "Somebody is inside")]
			"cooling_unit": o = [_c("on", "Cooling", "switch", d.knobs.get("cooling_on", true) != false, "Off and on again helps sometimes")]; if wk != null: o.append(_c("fresh", "Outside air through the hall", "switch", wk.water.fresh, "Dusty, but it works without water"))
			"computers": if wk != null: o = [_c("ease", "Ease the load", "press", false, "Broken card: the other one lives longer")]
	if id in ["board_main", "board_ess", "board_ups", "network", "computers", "radar_computers", "flight_data", "recorder"] and d != null: for q in parts(id): o.append(_c(q.control, q.name, "switch", q.state == "on", q.text, [], true, "", q.id in ["rack_a", "rack_b", "ups_in", "sensors"] or Building.SERVERS.has(q.id)))
	if wk != null:
		match id:
			"lines": o = [_c("line", "City line", "choice", wk.power.pick, "", _o(["A", ["AUTO", "Auto"], "B"]))]
			"fuel_store": o = [_c("pump", "Fuel pump", "choice", wk.power.pumps.pick, "", _o(["1", ["AUTO", "Auto"], "2"]))]
			"chillers": o = [_c("chiller", "Chiller", "choice", wk.water.chillers.pick, "", _o(["1", ["AUTO", "Auto"], "2"]))]
			"water": o = [_c("pump", "Pump", "choice", wk.water.pumps.pick, "", _o(["1", ["AUTO", "Auto"], "2"])), _c("branch_A", "Pipe A", "switch", wk.water.branch.A, "Close it when it leaks"), _c("branch_B", "Pipe B", "switch", wk.water.branch.B, "Close it when it leaks"), _c("fill", "Fill up", "switch", wk.water.filling), _c("bypass", "Round the filter", "switch", wk.water.bypass, "The dirt goes into the pump")]
			"aerials": o = [_c("other", "Use the other aerial", "press", false)]
			"links": o = [_c("backup", "Radio link carries", "choice", wk.fibre.backup, "Only one at a time", _o([["AUTO", "Auto"], ["radar", "Radar"], ["radio", "Radios"], ["ils", "Landing beams"], ["wx", "Weather"], ["OFF", "Nothing"]]))]
			"fire_alarm": o = [_c("silence", "Silence the bells", "press", false), _c("hold", "Hold the gas back", "press", false, "While somebody is inside", [], wk.fire.gas == "count", "The gas is not coming"), _c("gas", "Let the gas in", "press", false, "Puts out any fire. Nobody may be inside", [], wk.fire.gas == "ready", "The bottles are empty", true), _c("reset", "Reset the alarm", "press", false, "", [], wk.fire.alarm != "", "There is no alarm")]
			"hoses": o = [_c("pump", "Run the big pump", "press", false, "Fills the hoses")]
			"doors": o = [_c("lock", "Shut what stands open", "press", false), _c("guard", "Call the guard", "press", false)]
			"cameras": for q in wk.doors.cams: o.append(_c("wash_" + q, "Wash camera %s" % String(DoorWatch.CAMS[q]).to_lower(), "press", false, "", [], wk.doors.cams[q] != "ok", "Its window is clean"))
			"cloud": o = [_c("wash", "Wash its window", "press", false), _c("estimate", "Use what a person sees", "switch", wk.masts.estimate)]
			"radar_head": o = [_c("motor", "Motor", "choice", wk.radar.motors.pick, "", _o(["1", ["AUTO", "Auto"], "2"])), _c("channel", "Transmitter", "choice", wk.radar.channels.pick, "", _o(["1", ["AUTO", "Auto"], "2"])), _c("dryer", "Air dryer", "choice", wk.radar.dryers.pick, "", _o(["1", ["AUTO", "Auto"], "2"])), _c("heat", "Heating", "choice", wk.radar.heat, "Against ice", _o([["OFF", "Off"], ["AUTO", "Auto"], ["ON", "On"]]))]
	if a != null:
		match id:
			"grid": o = [_c("line", "Line", "choice", a.grid, "The other one is the spare", _o(["north", "south"]))]
			"runway_lights": o = [_c("level", "Brightness", "choice", int(Game.lighting.rwy["09L/27R"]), "", _o([[0, "Off"], [1, "1"], [2, "2"], [3, "3"], [4, "4"], [5, "5"]]))]
			"wind": if wk != null: for e in AirportField.ENDS: o.append(_c("free_" + e, "Free the mast at %s" % e, "press", false, "Heat and shake it", [], wk.masts.stuck(e), "It moves"))
			"runway_n", "runway_s": var q := AirportField.PAIRS[0] if id == "runway_n" else AirportField.PAIRS[1]; o = [_c("open", "Open", "switch", not Sim.closed_runways.has(q), "", [], true, "", true), _c("inspect", "Send the airfield car to look", "press", false), _c("deice", "Send the snow team with de-icer", "press", false), _c("sweep", "Send the snow team to sweep", "press", false)]
			"birds": o = [_c("cannon", "Sound the bird cannon", "press", false, "They come back after a while"), _c("patrol", "Send the airfield car", "press", false)]
			"fuel_farm": o = [_c("stop", "Fuel stop", "switch", a.fuel_stop, "Every plane stops taking fuel", [], true, "", true)]
			"fire_station": o = [_c("alarm", "Engines", "choice", b.desk.alarm_level, "", _o([[0, "Stand down"], [1, "Stand ready"], [2, "All out"]]), true, "", true)]
			"visibility": o = [_c("lowvis", "Fog rules", "switch", a.low_vis, "Slower, but landings go on")]
			"deice_store": o = [_c("order", "Order a tanker", "press", false, "Costs %s, needs a while" % Firm.price(3.0), [], a.deicing.fluid_l < 15000.0, "The store is full")]
	if id.begins_with("ils_") and a != null: var e := id.trim_prefix("ils_"); o = [_c("tx", "Transmitter", "choice", a.ils[e].tx, "", _o([[1, "1"], [2, "2"]])), _c("on", "On the air", "switch", a.ils[e].on, "Only one end of a runway can send")]
	if id == "fence": o = [_c("camera", "Point the west camera at it", "press", false), _c("guard", "Send the guard", "press", false)]
	var no := remote_block(id); if no != "": for c in o: c.ok = false; c.why = no
	return o
func parts(id: String) -> Array:
	var d := bld(); if d == null: return []
	if id.begins_with("board_"):
		var k: String = {"board_main": "MAIN", "board_ess": "ESS", "board_ups": "UPS"}[id]
		return Building.CIRCUITS.keys().filter(func(c): return Building.CIRCUITS[c][1] == k).map(func(c): return {"id": c, "name": Building.CIRCUITS[c][0], "state": d.breakers[c], "text": "%.1f kilowatts" % Building.CIRCUITS[c][2], "control": "br_" + c})
	var jobs: Array = {"network": ["net"], "radar_computers": ["radar"], "flight_data": ["flight"], "recorder": ["record"], "computers": ["surface", "voice", "wx", "flow", "display", "camera"]}.get(id, [])
	return Building.SERVERS.keys().filter(func(s): return Building.job_of(s) in jobs).map(func(s): return {"id": s, "name": Building.SERVERS[s][0], "state": "on" if d.running(s) else ("tripped" if d.servers[s].state in [Building.Srv.FAULT, Building.Srv.HOT] else "off"), "text": {Building.Srv.OFF: "Off", Building.Srv.BOOT: "Starting", Building.Srv.RUN: "Runs", Building.Srv.FAULT: "Hangs", Building.Srv.HOT: "Too hot", Building.Srv.UPDATE: "Update"}[d.servers[s].state], "control": "srv_" + s})
func control(id: String, c: String, v: Variant = null, sure := false) -> Dictionary:
	var l: Array = controls(id).filter(func(x): return x.id == c); if l.is_empty(): return b.no("There is no such switch.")
	if not l[0].ok: return b.no(l[0].why + ".")
	if l[0].danger and not sure: return b.ask_sure("%s? %s" % [l[0].label, l[0].note if l[0].note != "" else "That stops something that runs now."])
	var d := bld(); var a := f(); var wk := b.w.works; var t := "Done."
	if c.begins_with("br_"): d.set_breaker(c.substr(3), bool(v))
	elif c.begins_with("srv_") and v: d.restart_server(c.substr(4)); t = "It starts. About half a minute."
	elif c.begins_with("sel_"): d.set_radio(StringName(c.substr(4)), String(v))
	elif c.begins_with("wash_"): wk.doors.wash(c.substr(5))
	elif c.begins_with("free_"): wk.masts.free_mast(c.substr(5)); t = "Heating it. Give it a minute."
	elif c.begins_with("branch_"): wk.water.set_branch(c.substr(7), bool(v))
	if c.begins_with("srv_") and not v: d.set_server(c.substr(4), false)
	match id + "." + c:
		"mains.transfer", "transformer.transfer": d.set_transfer(String(v))
		"mains.save": b.w.save_power(bool(v))
		"gen1.mode": d.set_gen_mode(String(v))
		"gen1.reset": d.reset_gen()
		"gen2.mode": d.set_gen2_mode(String(v))
		"gen2.reset": d.reset_gen2()
		"batteries.ups": d.set_ups(bool(v))
		"batteries.weak": wk.power.weak_off()
		"radio_standby.all": for q in d.radio_sel: d.set_radio(q, "STANDBY")
		"lights.cab": d.set_breaker("cab_lights", bool(v))
		"heating.glass": d.set_knob("glass_heat", bool(v))
		"lifts.lift": d.set_breaker("lift", bool(v))
		"cooling_unit.on": d.set_knob("cooling_on", bool(v)); if v and d.faults.has("cooling") and b.rng.randf() < 0.5: d.fix_part("cooling"); t = "It runs again."
		"cooling_unit.fresh": wk.water.set_fresh(bool(v))
		"computers.ease": wk.cards.ease_load()
		"lines.line": wk.power.set_pick(String(v))
		"fuel_store.pump": wk.power.set_pump(String(v))
		"chillers.chiller": wk.water.set_pick("chiller", String(v))
		"water.pump": wk.water.set_pick("pump", String(v))
		"water.fill": wk.water.set_filling(bool(v))
		"water.bypass": wk.water.set_bypass(bool(v))
		"aerials.other": wk.radio.other_aerial()
		"links.backup": wk.fibre.set_backup(String(v))
		"fire_alarm.silence": wk.fire.silence()
		"fire_alarm.hold": wk.fire.hold()
		"fire_alarm.gas": wk.fire.release()
		"fire_alarm.reset": wk.fire.reset()
		"hoses.pump": wk.fire.run_pump()
		"doors.lock": for q in wk.doors.left_open(): wk.doors.set_door(q, false)
		"doors.guard": return send(id, "guard")
		"cloud.wash": wk.masts.wash()
		"cloud.estimate": wk.masts.set_estimate(bool(v))
		"radar_head.motor", "radar_head.channel", "radar_head.dryer": wk.radar.pick(c, String(v))
		"radar_head.heat": wk.radar.set_heat(String(v))
		"grid.line": a.set_grid(String(v))
		"runway_lights.level": return b.desk.use("lights", v)
		"runway_n.open", "runway_s.open": var q := AirportField.PAIRS[0] if id == "runway_n" else AirportField.PAIRS[1]; return b.runways.open(q) if v else b.runways.close(q, 0, "The boss closed it", true)
		"runway_n.inspect", "runway_s.inspect": return b.runways.inspect(AirportField.PAIRS[0] if id == "runway_n" else AirportField.PAIRS[1])
		"runway_n.deice", "runway_s.deice", "runway_n.sweep", "runway_s.sweep": return b.runways.clean(AirportField.PAIRS[0] if id == "runway_n" else AirportField.PAIRS[1], c)
		"birds.patrol": return b.runways.birds(b.w.pair_of(b.w.landing()))
		"birds.cannon": a.bird_level = maxf(0.05, a.bird_level - 0.15)
		"fuel_farm.stop": a.set_fuel_stop(bool(v))
		"fire_station.alarm": return b.desk.alarm(int(v))
		"visibility.lowvis": return b.runways.low_vis(bool(v))
		"deice_store.order": b.day.spend(3.0, "De-icing fluid"); b.later_do(b.rng.randf_range(420.0, 600.0), func(): if b.w.f != null: b.w.f.deicing.fluid_l = 18000.0; b.happened("part", "The tanker with de-icing fluid is here", "station", "good")); t = "A tanker is on its way. Eight minutes or so."
		"fence.camera": if is_instance_valid(BossDeskTop.it) and BossDeskTop.it.hand != null: BossDeskTop.it.hand.camera.follow = false; BossDeskTop.it.hand.take("camera", 5); t = "The west end is on your camera now. %s." % b.plants.state("fence")[1]
		"fence.guard": return send(id, "guard")
	if id.begins_with("ils_"):
		var e := id.trim_prefix("ils_"); if c == "tx" and a.ils[e].tx != int(v): a.swap_transmitter(e)
		if c == "on": a.set_ils(e, bool(v))
	_at = -1.0; b.touch("systems"); return b.yes(t)
## Somebody goes there and puts it right
func send(id: String, who := "", sure := false) -> Dictionary:
	for i in b.incidents.of_system(id):
		if who != "": return b.incidents.order(i.id, "send:" + who, sure)
		for o in b.incidents.orders(i.id): if o.group == "send" and o.ok: return b.incidents.order(i.id, o.id, sure)
	return b.upkeep.now(id, who, sure)
func service(id: String, t0 := -1.0, sure := false) -> Dictionary: return b.upkeep.plan(id, t0 if t0 >= 0.0 else b.time, "", sure)
