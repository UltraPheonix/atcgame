class_name TowerConsole
extends RefCounted
## The service console in the equipment room: a real command line over Building (and AirportField when it exists). Pure logic; the screen is
## systems/console_screen.gd. run("restart radar b") answers with lines [{text, kind "head|ok|warn|bad|dim|plain"}]. Every command can also be
## chosen by touch: suggest() offers the ones that make sense now, worst trouble first.

const STATES := ["off", "starting", "running", "HANGS", "TOO HOT", "installing"]
const HELP := [["status", "all computers at a glance"], ["server radar b", "everything about one computer"], ["restart radar b", "off and on again: clears a hang"], ["start / stop radar b", "one computer"],
	["switch radar", "let the other computer of the pair do the work"], ["update radar b", "install new software, away for a minute"], ["power", "supply, battery, generators, load"], ["generator 2 run", "or auto, off, reset; also generator 1"], ["breakers", "every circuit"],
	["breaker lift off", "one circuit on or off"], ["radio tower standby", "change a desk's radio set"], ["airport", "runways, landing aids, teams"], ["ping", "test the network"], ["machines", "the machine rooms on level 10 and in the basement"], ["help machines", "the commands for them"], ["log", "what happened, newest last"], ["clear", "empty the screen"]]
const DESKS := {"delivery": &"DEL", "ground": &"GND", "tower": &"TWR", "approach": &"APP", "del": &"DEL", "gnd": &"GND", "twr": &"TWR", "app": &"APP"}

var b: Building
var field: AirportField = null
var history: PackedStringArray = []
var works: TowerWorks = null             ## the machine rooms; found by itself when there is a tower
const MACHINES := [["transfer generator", "who feeds the essential board: generator, mains, auto"], ["line b", "town line: a, b, auto"], ["pump 2", "water pump: 1, 2, auto"], ["chiller 2", "chiller: 1, 2, auto"], ["outside air on", "cool the computers without water"], ["fuel pump 2", "1, 2, auto"], ["battery weak off", "disconnect a weak battery"],
	["link radar", "radio link: radar, radio, beams, weather, auto, off"], ["ease", "spare a computer card that works for two"], ["aerial mast", "radio aerial: roof, mast"], ["motor 2", "radar motor: 1, 2, auto"], ["channel b", "radar channel: a, b, auto"], ["dryer 2", "radar air dryer: 1, 2, auto"],
	["heat on", "radar aerial heating: on, auto, off"], ["hold gas", "stop the clock of the fire gas"], ["fire pump", "fill the fire hoses"], ["guard", "send the guard to an open door"], ["clouds", "give the cloud height yourself"], ["wind 09l", "which wind mast the desks see"]]
const SITES := {"radar": "radar", "radio": "radio", "radios": "radio", "beams": "ils", "ils": "ils", "weather": "wx", "wx": "wx", "auto": "AUTO", "off": "OFF"}

func _init(building: Building, airport: AirportField = null) -> void:
	b = building; field = airport
	if Startup.it != null and Startup.it.b == b and Startup.it.sys != null: works = Startup.it.sys.get("works")

func _l(text: String, kind := "plain") -> Dictionary: return {"text": text, "kind": kind}
static func _pad(s: String, n: int) -> String: return s.left(n).rpad(n)

# ------------------------------------------------------------------ names people type
## "radar b", "RADAR_B", "radar tracking b" and "ground radar" all work. "" when nothing fits.
func find_server(words: String) -> String:
	var w := words.strip_edges().to_lower().replace("_", " ")
	if w == "": return ""
	for id in Building.SERVERS:
		if w == id.replace("_", " ") or w == String(Building.SERVERS[id][0]).to_lower(): return id
	for id in Building.SERVERS:                       # a pair without a letter means the one that does the work
		if w == Building.job_of(id) or w == String(Building.SERVERS[id][0]).to_lower().trim_suffix(" a").trim_suffix(" b"): return b.server_for(Building.job_of(id)) if b.server_for(Building.job_of(id)) != "" else id
	return ""
func find_circuit(words: String) -> String:
	var w := words.strip_edges().to_lower()
	if w == "": return ""
	for c in Building.CIRCUITS:
		if w == c or w == c.replace("_", " ") or w == String(Building.CIRCUITS[c][0]).to_lower(): return c
	var hit := Building.CIRCUITS.keys().filter(func(c): return w in String(Building.CIRCUITS[c][0]).to_lower())
	return hit[0] if hit.size() == 1 else ""

# ------------------------------------------------------------------ running a line
func run(text: String) -> Array:
	var t := " ".join(text.strip_edges().to_lower().split(" ", false)); if t == "": return []
	history.append(t)
	var cmd := t.get_slice(" ", 0); var rest := t.substr(cmd.length()).strip_edges()
	match cmd:
		"help" when rest == "machines": return [_l("Machine rooms", "head")] + MACHINES.map(func(h): return _l(_pad(h[0], 24) + h[1]))
		"help", "?": return [_l("Commands", "head")] + HELP.map(func(h): return _l(_pad(h[0], 24) + h[1]))
		"status", "servers": return _status()
		"server", "show": return _server(rest)
		"restart", "reboot": return _change(rest, "restart")
		"start", "stop": return _change(rest, cmd)
		"switch": return _switch(rest)
		"update": return _change(rest, "update")
		"power": return _power()
		"generator", "gen": return _generator(rest)
		"breakers": return _breakers()
		"breaker": return _breaker(rest)
		"radio": return _radio(rest)
		"airport", "field": return _airport()
		"ping": return _ping()
		"log": return _log(int(rest) if rest.is_valid_int() else 14)
		"clear": return [_l("", "clear")]
		"coffee": return [_l("The coffee machine is upstairs. It is not on this network, for good reasons.", "dim")]
	var m := _machine(cmd, rest)
	return m if not m.is_empty() else [_l("\"%s\" is not a command here. Type help." % cmd, "bad")]

# ------------------------------------------------------------------ the machine rooms
func _machines() -> Array:
	var out := [_l(_pad("MACHINE", 22) + _pad("LEVEL", 7) + "SAYS", "head")]
	for l in works.status(): out.append(_l(_pad(l.name, 22) + _pad(l.level, 7) + l.text, {"ok": "plain", "warn": "warn", "fault": "bad", "off": "dim"}[l.state]))
	var x := works.worst(); if not x.is_empty(): out.append(_l("Next: " + x.todo, "warn"))
	return out
func _pick(rest: String, what: String, names := {"1": "1", "2": "2", "auto": "AUTO"}) -> String:
	return names.get(rest, "") if names.has(rest) else ("?" + what)
func _machine(cmd: String, rest: String) -> Array:
	var w := works
	if w == null or w.b != b: return []
	var line := (cmd + " " + rest).strip_edges(); var pair := {"1": "1", "2": "2", "auto": "AUTO"}; var ab := {"a": "1", "b": "2", "auto": "AUTO"}; var say := ""
	match cmd:
		"machines": return _machines()
		"transfer":
			if not rest in ["generator", "mains", "auto"]: return [_l("For example: transfer generator", "bad")]
			b.set_transfer({"generator": "GEN", "mains": "MAINS", "auto": "AUTO"}[rest]); say = "Change-over switch: %s." % rest
		"line":
			if not rest in ["a", "b", "auto"]: return [_l("For example: line b", "bad")]
			w.power.set_pick(rest.to_upper()); say = "Town line: %s." % rest.to_upper()
		"pump", "chiller", "motor", "dryer":
			if not pair.has(rest): return [_l("For example: %s 2" % cmd, "bad")]
			var p: Variant = {"pump": w.water.pumps, "chiller": w.water.chillers, "motor": w.radar.motors, "dryer": w.radar.dryers}[cmd]; p.set_pick(pair[rest]); w.noise("contactor", "water" if cmd in ["pump", "chiller"] else "radar")
			w.changed.emit("water" if cmd in ["pump", "chiller"] else "radar"); say = "%s: %s.%s" % [cmd.capitalize(), rest, "" if p.works() else " But that one has failed too."]
		"channel":
			if not ab.has(rest): return [_l("For example: channel b", "bad")]
			w.radar.pick("channel", ab[rest]); say = "Radar channel: %s." % rest.to_upper()
		"outside":
			if not rest in ["air on", "air off"]: return [_l("For example: outside air on", "bad")]
			w.water.set_fresh(rest == "air on"); say = "Outside air: %s." % rest.trim_prefix("air ")
		"fuel":
			if not pair.has(rest.trim_prefix("pump ")): return [_l("For example: fuel pump 2", "bad")]
			w.power.pumps.set_pick(pair[rest.trim_prefix("pump ")]); w.changed.emit("fuel"); say = "Fuel pump: %s." % rest.trim_prefix("pump ")
		"battery":
			if rest != "weak off": return [_l("For example: battery weak off", "bad")]
			return [_l("The weak battery is disconnected." if w.power.weak_off() else "No weak battery is connected.", "ok")]
		"link":
			if not SITES.has(rest): return [_l("For example: link radar", "bad")]
			w.fibre.set_backup(SITES[rest]); say = "Radio link: %s." % rest
		"ease": return [_l("The computers do only what is necessary." if w.cards.ease_load() else "No card is overloaded.", "ok")]
		"aerial":
			if w.st == null or not rest in ["roof", "mast"]: return [_l("For example: aerial mast", "bad")]
			w.st.set_aerial(rest.to_upper()); say = "Radio aerial: %s. %d %% of the power comes back." % [rest, roundi(w.st.returned())]
		"heat":
			if not rest in ["on", "off", "auto"]: return [_l("For example: heat on", "bad")]
			w.radar.set_heat(rest.to_upper()); say = "Aerial heating: %s." % rest
		"hold", "gas": w.fire.hold(); return [_l(w.fire.gas_words() + ".", "warn" if w.fire.gas == "count" else "dim")]
		"fire":
			if rest != "pump": return [_l("For example: fire pump", "bad")]
			w.fire.run_pump(); say = "The fire pump fills the hoses."
		"guard": w.doors.call_guard(); say = "The guard is on the way."
		"clouds": w.masts.set_estimate(true); say = "Your own cloud height is in use."
		"wind":
			var e := rest.to_upper()
			if w.st == null or not e in AirportField.ENDS: return [_l("For example: wind 09l", "bad")]
			w.st.set_wind_sel(e); say = "The desks see the wind mast at %s." % e
		_: return []
	b.note("Typed: " + line); return [_l(say, "ok")]
## What a tired person would type now against the troubles in the machine rooms.
func _cures() -> PackedStringArray:
	var out: PackedStringArray = []; var w := works
	if w == null or w.b != b or w.radio.w == null: return out      # none, or already closed because the shift is over
	if not w.power.line_ok[w.power.now]: out.append("line " + ("b" if w.power.now == "A" else "a"))
	if not w.power.fan and w.power.oil_goal() > 101.0 and b.mains: out.append("transfer generator")
	if w.fire.gas == "count": out.append("breaker rack c off"); out.append("hold gas")
	for s in w.fibre.ORDER: if not w.fibre.up(s): out.append("link " + String({"ils": "beams", "wx": "weather"}.get(s, s))); break
	if w.radio.wet() != "" and w.radio.wet() == w.radio.aerial() and not w.quiet(): out.append("aerial " + ("mast" if w.radio.aerial() == "ROOF" else "roof"))
	for q in [["pump", w.water.pumps], ["chiller", w.water.chillers], ["motor", w.radar.motors], ["dryer", w.radar.dryers], ["fuel pump", w.power.pumps]]: if not q[1].works() and q[1].well[q[1].other()]: out.append("%s %d" % [q[0], q[1].other()])
	if not w.radar.channels.works(): out.append("channel " + ("b" if w.radar.channels.now == 1 else "a"))
	if (w.water.flow < 0.6 or (w.water.leak != "" and w.water.branch[w.water.leak])) and w.water.pumps.works() and not w.water.fresh and b.live("cooling"): out.append("outside air on")
	if w.radar.ice > 0.2 and not w.radar.heating(): out.append("heat on")
	if w.cards.JOBS.keys().any(func(j): return w.cards.good(j) == 1 and not w.cards.eased.has(j)): out.append("ease")
	if w.power.weak() >= 0 and w.power.strings[w.power.weak()].on: out.append("battery weak off")
	if w.fire.bar < 5.0: out.append("fire pump")
	if not w.doors.left_open().is_empty() and w.doors.guard <= 0.0: out.append("guard")
	if not b.cloud_meter: out.append("clouds")
	return out

func _status() -> Array:
	var out := [_l(_pad("COMPUTER", 20) + _pad("STATE", 12) + _pad("LOAD", 7) + _pad("TEMP", 8) + "DOES", "head")]
	for id in Building.SERVERS:
		var i: Dictionary = b.info[id]; var st: int = b.servers[id].state; var job := Building.job_of(id); var leads: bool = b.server_for(job) == id
		var does := ("working" if leads or Building.partner(id) == "" else "standby, copy %d %%" % roundi(i.sync * 100.0)) if st == Building.Srv.RUN else ""
		var kind: String = "bad" if st in [Building.Srv.FAULT, Building.Srv.HOT] else "warn" if st != Building.Srv.RUN or i.release < i.newest else "plain"
		out.append(_l(_pad(Building.SERVERS[id][0], 20) + _pad(STATES[st], 12) + _pad("%d %%" % roundi(i.load * 100.0), 7) + _pad("%d C" % roundi(i.temp), 8) + does + (", update waiting" if i.release < i.newest and st == Building.Srv.RUN else ""), kind))
	return out
func _server(w: String) -> Array:
	var id := find_server(w)
	if id == "": return [_l("Which computer? For example: server radar b", "bad")]
	var i: Dictionary = b.info[id]; var st: int = b.servers[id].state; var o := Building.partner(id)
	var out := [_l(Building.SERVERS[id][0], "head"), _l("State        " + STATES[st], "ok" if st == Building.Srv.RUN else "bad"), _l("Runs since   %s" % _span(i.up)), _l("Load         %s %d %%" % [_bar(i.load), roundi(i.load * 100.0)]),
		_l("Temperature  %s %d C" % [_bar(inverse_lerp(20.0, 90.0, i.temp)), roundi(i.temp)], "warn" if i.temp > 70.0 else "plain"), _l("Software     release %d%s" % [i.release, "" if i.release >= i.newest else ", release %d is waiting" % i.newest], "plain" if i.release >= i.newest else "warn")]
	if o != "": out.append(_l("Partner      %s, %s, copy %d %%" % [Building.SERVERS[o][0], STATES[b.servers[o].state], roundi(b.info[o].sync * 100.0)]))
	var r := b.hang_risk(id); out.append(_l("Risk         %s" % ("low" if r < 0.15 else "raised" if r < 0.45 else "high: restart or update it when its partner is ready"), "plain" if r < 0.15 else "warn"))
	return out
func _change(w: String, what: String) -> Array:
	var id := find_server(w)
	if id == "": return [_l("Which computer? For example: %s radar b" % what, "bad")]
	var n: String = Building.SERVERS[id][0]; var o := Building.partner(id); var alone: bool = o == "" or not b.running(o); var working: bool = b.server_for(Building.job_of(id)) == id
	if what != "start" and working and alone and b.running(id) and not w.ends_with("!") and _asked != what + id:
		_asked = what + id; return [_l("%s is the only one doing this job. Its screens will go dark. Enter the same line again to do it anyway." % n, "warn")]
	_asked = ""
	match what:
		"restart":
			if not b.live(Building.SERVERS[id][1]): return [_l("%s has no power. Check the breaker \"%s\"." % [n, Building.CIRCUITS[Building.SERVERS[id][1]][0]], "bad")]
			b.restart_server(id); return [_l("%s restarts. Ready in about %d seconds." % [n, roundi(Building.SERVERS[id][2])], "ok")]
		"start": b.set_server(id, true); return [_l("%s starts." % n, "ok")]
		"stop": b.set_server(id, false); return [_l("%s is off." % n, "warn")]
	if b.info[id].release >= b.info[id].newest: return [_l("%s already has the newest software." % n, "dim")]
	if not b.update_server(id): return [_l("%s must be running first." % n, "bad")]
	return [_l("Installing release %d on %s. Back in about %d seconds." % [b.info[id].newest, n, roundi(Building.SERVERS[id][2] * 3.5)], "ok")]
var _asked := ""
func _switch(w: String) -> Array:
	var id := find_server(w)
	if id == "": return [_l("Which job? For example: switch radar", "bad")]
	var job := Building.job_of(id); var now := b.server_for(job); var o := Building.partner(id)
	if o == "": return [_l("%s has no second computer." % Building.SERVERS[id][0], "bad")]
	var to := b.switch_lead(job)
	if to != "": return [_l("%s does the work now. No picture was lost." % Building.SERVERS[to][0], "ok")]
	var other := Building.partner(now) if now != "" else o
	return [_l("%s is not running." % Building.SERVERS[other][0] if not b.running(other) else "%s is still copying: %d %%. Try again in a moment." % [Building.SERVERS[other][0], roundi(b.info[other].sync * 100.0)], "warn")]

const GEN_SAYS := ["stopped", "cranking", "warming up", "running", "cooling down", "FAILED TO START"]
func _power() -> Array:
	var from := b.source(); var src: String = {"mains": "outside line", "gen": "generator", "gen2": "generator 2", "": "nothing"}[from]
	var kw: float = b.gen2_kw() if from == "gen2" else b.gen_kw() if from == "gen" else b.mains_kw(); var top: float = {"gen": Building.GEN_LIMIT, "gen2": Building.GEN2_LIMIT}.get(from, Building.MAINS_LIMIT)
	var out := [_l("Power", "head"), _l("Supply       %s, %d V" % [src, roundi(b.supply_volts())], "ok" if from == "mains" else "bad" if from == "" else "warn"),
		_l("Load         %s %.1f of %.0f kW" % [_bar(kw / top), kw, top]),
		_l("Solar roof   %s %.1f kW" % [_bar(b.solar_kw / Building.SOLAR_KW), b.solar_kw]),
		_l("Batteries    %s %s%s%s" % [_bar(b.ups_share()), MachinePart.many(roundi(b.ups_minutes()), "minute"), ", in use" if b.on_battery() else "", "" if b.ups2_on else ", battery 2 is disconnected"], "warn" if b.on_battery() or not b.ups2_on else "plain"),
		_l("Generator 1  %s, fuel %d %%, key on %s" % [GEN_SAYS[b.gen], roundi(b.fuel / Building.TANK_L * 100.0), b.gen_mode], "bad" if b.gen == Building.Gen.FAILED else "plain"),
		_l("Generator 2  %s, fuel %d %%, key on %s" % [GEN_SAYS[b.gen2], roundi(b.fuel2 / Building.TANK2_L * 100.0), b.gen2_mode], "bad" if b.gen2 == Building.Gen.FAILED else "plain")]
	if not b.shed.is_empty(): out.append(_l("Dropped      " + ", ".join(b.shed.keys().map(func(c): return String(Building.CIRCUITS[c][0]).to_lower())), "warn"))
	out.append(_l("Racks        %.0f C" % b.rack_temp, "bad" if b.rack_temp > 36.0 else "plain"))
	return out
func _generator(w: String) -> Array:
	var second := w.begins_with("2"); var what := w.trim_prefix("1").trim_prefix("2").strip_edges(); var n := "Generator %d" % (2 if second else 1)
	if not what in ["run", "auto", "off", "reset"]: return [_l("For example: generator 2 run. You can also say auto, off or reset.", "bad")]
	var carries := b.source() == ("gen2" if second else "gen")
	if what == "off" and carries and not b.mains and _asked != n: _asked = n; return [_l("%s is carrying the tower now. Enter the same line again to switch it off anyway." % n, "warn")]
	_asked = ""
	if what == "reset":
		if (b.gen2 if second else b.gen) != Building.Gen.FAILED: return [_l("%s has no fault to clear." % n, "dim")]
		if second: b.reset_gen2()
		else: b.reset_gen()
		return [_l("%s may try again.%s" % [n, "" if (b.gen2_mode if second else b.gen_mode) == "AUTO" else " Its key is on %s." % (b.gen2_mode if second else b.gen_mode)], "ok")]
	if second: b.set_gen2_mode(what.to_upper())
	else: b.set_gen_mode(what.to_upper())
	return [_l({"run": "%s starts. Ready in about 8 seconds.", "auto": "%s starts by itself when it is needed.", "off": "%s is off and stays off."}[what] % n, "warn" if what == "off" else "ok")]
func _breakers() -> Array:
	var out := [_l("Breakers", "head")]
	for bd in [["MAIN", "Everyday"], ["ESS", "Essential, on the generator"], ["UPS", "Computers, on the battery"]]:
		out.append(_l(bd[1], "dim"))
		for c in Building.CIRCUITS:
			if Building.CIRCUITS[c][1] == bd[0]: out.append(_l("  " + _pad(Building.CIRCUITS[c][0], 28) + _pad(String(b.breakers[c]).to_upper(), 9) + ("" if b.live(c) else "dropped to spare generator 2" if b.shed.has(c) else "no power"), "plain" if b.live(c) else "bad" if b.breakers[c] == "tripped" else "warn"))
	return out
func _breaker(w: String) -> Array:
	var on := w.ends_with(" on"); var off := w.ends_with(" off")
	if not on and not off: return [_l("For example: breaker lift off", "bad")]
	var c := find_circuit(w.trim_suffix(" on").trim_suffix(" off"))
	if c == "": return [_l("I do not know that circuit. Type breakers for the list.", "bad")]
	if c in ["rack_a", "rack_b", "rack_c"] and off and _asked != c: _asked = c; return [_l("That switches off %s." % ("the flow desk, the wall screens and the cameras" if c == "rack_c" else "half of the computers") + " Enter the same line again to do it anyway.", "warn")]
	_asked = ""; b.set_breaker(c, on); return [_l("%s: %s." % [Building.CIRCUITS[c][0], "on" if on else "off"], "ok" if on else "warn")]
func _radio(w: String) -> Array:
	var p := w.split(" ", false)
	if p.size() == 2 and DESKS.has(p[0]) and p[1] in ["main", "standby"]:
		b.set_radio(DESKS[p[0]], p[1].to_upper()); var r := b.radio(DESKS[p[0]]); return [_l("%s talks on the %s radio.%s" % [Airport.POSITION_NAMES[DESKS[p[0]]], p[1], "" if r.ok else " But: " + r.why], "ok" if r.ok else "bad")]
	return [_l("Radios", "head")] + Airport.POSITIONS.map(func(x): var r: Dictionary = b.radio(x); return _l("%s %s %s" % [_pad(Airport.POSITION_NAMES[x], 20), _pad(String(b.radio_sel[x]).to_lower(), 9), "ready" if r.ok else r.why], "plain" if r.ok else "bad")) + [_l("To change one: radio tower standby", "dim")]
func _airport() -> Array:
	if field == null: return [_l("The airport's systems are not connected.", "dim")]
	return [_l("Airport", "head")] + field.overview().map(func(o): return _l(_pad(o.name, 24) + o.text, {"good": "plain", "watch": "warn", "bad": "bad"}[o.state])) + field.jobs.map(func(j): return _l("%s %s, %s" % [_pad(j.name, 24), AirportField.JOBS[j.kind][0].to_lower(), {"queued": "waiting for its turn", "driving": "on the way", "asks": "waiting for the controller", "working": "%d %% done" % roundi(j.done * 100.0), "leaving": "leaving"}[j.state]], "dim"))
func _ping() -> Array:
	var ms := b.network_ms()
	if ms == INF: return [_l("No answer. Both network computers are down: nothing reaches the screens.", "bad"), _l("Try: restart net a", "dim")]
	return [_l("Tower desk        %.0f ms" % ms, "ok" if ms < 30.0 else "warn"), _l("Radar aerial      %.0f ms" % (ms + 9.0), "plain"), _l("Runway lights     %.0f ms" % (ms + 4.0), "plain")] + ([] if ms < 30.0 else [_l("Only one network computer carries everything.", "warn")])
func _log(n: int) -> Array:
	var l: Array = b.journal.map(func(j): return {"t": j.t, "text": j.text}) + ([] if field == null else field.journal.map(func(j): return {"t": j.t, "text": j.text}))
	l.sort_custom(func(x, y): return x.t < y.t)
	if l.is_empty(): return [_l("Nothing has happened. Enjoy it.", "dim")]
	return l.slice(-n).map(func(j): return _l("%s  %s" % [_pad("%d:%02d" % [int(j.t) / 60, int(j.t) % 60], 6), j.text]))

# ------------------------------------------------------------------ help for people who do not like typing
## Up to five lines that make sense now, the most useful first.
func suggest() -> PackedStringArray:
	var out := _cures()
	for id in Building.SERVERS:
		var n: String = id.replace("_", " ")
		if b.servers[id].state == Building.Srv.FAULT: out.append("restart " + n)
	if not b.mains and not b.board.ESS:
		if b.gen == Building.Gen.FAILED: out.append("generator 1 reset")
		if b.gen2 == Building.Gen.FAILED: out.append("generator 2 reset")
		elif b.gen2 == Building.Gen.OFF: out.append("generator 2 run")
	for c in b.breakers:
		if b.breakers[c] == "tripped": out.append("breaker %s on" % String(Building.CIRCUITS[c][0]).to_lower())
	for x in Airport.POSITIONS:
		if not b.radio(x).ok and b.radio_sel[x] == "MAIN" and b.live("radio_stby"): out.append("radio %s standby" % String(DESKS.find_key(x)))
	var calm: bool = out.is_empty() and b.mains and not b.on_gen          # nobody installs software in the middle of trouble
	for id in Building.SERVERS:
		if calm and b.running(id) and b.info[id].release < b.info[id].newest and Building.partner(id) != "" and b.running(Building.partner(id)):
			out.append(("switch %s" % Building.job_of(id)) if b.server_for(Building.job_of(id)) == id else "update " + id.replace("_", " "))
	if not b.mains: out.append("power")
	for d in ["status", "power", "log", "airport", "help"]:
		if not out.has(d): out.append(d)
	return out.slice(0, 5)
func complete(start: String) -> String:
	var opts := []
	for h in HELP: opts.append(String(h[0]).get_slice(" ", 0))
	for v in ["server", "restart", "start", "stop", "update"]:
		for id in Building.SERVERS: opts.append(v + " " + id.replace("_", " "))
	for id in ["net", "radar", "flight", "voice"]: opts.append("switch " + id)
	for g in ["1", "2"]: for o in ["run", "auto", "off", "reset"]: opts.append("generator %s %s" % [g, o])
	for c in Building.CIRCUITS: for o in [" on", " off"]: opts.append("breaker " + String(Building.CIRCUITS[c][0]).to_lower() + o)
	if works != null:
		opts.append("machines"); opts.append("help machines")
		for m in MACHINES: opts.append(m[0])
	for o in opts:
		if start != "" and o.begins_with(start.to_lower()) and o != start: return o
	return ""

static func _bar(v: float) -> String: var n := clampi(roundi(v * 12.0), 0, 12); return "[" + "|".repeat(n) + ".".repeat(12 - n) + "]"
static func _span(s: float) -> String:
	if s < 120.0: return MachinePart.many(int(s), "second")
	if s < 7200.0: return "%d minutes" % int(s / 60.0)
	return "%d hours" % int(s / 3600.0) if s < 172800.0 else "%d days" % int(s / 86400.0)
