class_name RadioSite
extends MachinePart
## The transmitters of the main radios, one module for each desk, in the telecom room, and the cable up to the aerials. The standby set is another
## box on another frequency: it always helps.

const NAMES := {"DEL": "Delivery", "GND": "Ground", "TWR": "Tower", "APP": "Approach"}
const DRY_S := 14.0
const START_S := 6.0

var stuck := {"DEL": false, "GND": false, "TWR": false, "APP": false}      ## the module sends all the time
var starting := {}                       ## desk -> s until the module is back
var drying := 0.0                        ## s the blower still runs
var _idle := 0.0
var _deaf := 0.0

func st() -> Startup: return w.st
func returned() -> float: return st().returned() if st() != null else 6.0
func wet() -> String: return st().bad_aerial if st() != null else ""
func aerial() -> String: return st().aerial if st() != null else "ROOF"

func step(dt: float) -> void:
	for p in NAMES:
		var off: bool = stuck[p] or starting.has(p)
		if starting.has(p):
			starting[p] -= dt
			if starting[p] <= 0.0: starting.erase(p); say("The %s transmitter is back." % NAMES[p].to_lower(), "good"); off = false
		if off != b.blocked.has(StringName(p)):
			if off: b.blocked[StringName(p)] = true
			else: b.blocked.erase(StringName(p))
			b.changed.emit("radio")
	if drying > 0.0:
		drying -= dt
		if drying <= 0.0: _dry(); say("The aerial plug is dry. %d %% of the power comes back, that is normal." % roundi(returned()), "good")
	elif wet() != "" and wet() != aerial() and not w.quiet():          # a plug nobody uses dries in the wind
		_idle += dt
		if _idle > 420.0:
			for x in w.active.values(): if x.kind == "aerial_wet": x.auto_over = true
			_dry()
	else: _idle = 0.0
	_deaf = _deaf + dt if wet() != "" and wet() == aerial() and not w.quiet() else 0.0
	if _deaf > 80.0: _deaf = 0.0; by_itself(); other_aerial(); say("A colleague has turned the aerial switch in the radar room.", "info")

func _dry() -> void: st().bad_aerial = ""; _idle = 0.0; w.changed.emit("radio"); st().changed.emit("radio")
func blow() -> void:
	if wet() == "": say("Both aerial plugs are dry.", "info"); return
	if drying <= 0.0: drying = DRY_S; w.noise("fan_up", "radios")
## Hold the red key: the module stops sending and starts again.
func stop_sending(p: String) -> void:
	if not stuck[p]: say("The %s transmitter is quiet, as it should be." % NAMES[p].to_lower(), "info"); return
	stuck[p] = false; starting[p] = START_S; w.noise("relay", "radios"); say("The %s transmitter has let go. It is ready in a few seconds." % NAMES[p].to_lower(), "good"); w.changed.emit("radio")
func other_aerial() -> void: if st() != null: st().set_aerial("MAST" if aerial() == "ROOF" else "ROOF")

func lamp(p: String) -> String: return "off" if not b.live("radio_main") else ("red" if stuck[p] else ("amber blink" if starting.has(p) else "green"))
func words(p: String) -> String:
	if not b.live("radio_main"): return "%s transmitter: no electricity" % NAMES[p]
	return "%s transmitter: %s" % [NAMES[p], "sends without stopping and blocks its frequency. Hold its red key" if stuck[p] else ("starting" if starting.has(p) else "ready")]
func watts(p: String) -> float: return 50.0 + sin(w.time * 5.0) if stuck[p] and b.live("radio_main") else 0.0

func well() -> void:
	for p in stuck: stuck[p] = false
	starting.clear(); drying = 0.0; if wet() != "": _dry()

func status() -> Array:
	var o := []; var bad := stuck.keys().filter(func(p): return stuck[p])
	if not b.live("radio_main"): return [line("transmitters", "Transmitters", "10", "Telecom room", "off", "No electricity: the breaker \"Main radios\" is off.")]
	if not bad.is_empty(): o.append(line("transmitters", "Transmitters", "10", "Telecom room", "fault", "The %s transmitter is stuck: it sends without stopping." % NAMES[bad[0]].to_lower(), "Nobody hears anybody on that frequency.", "Switch the %s desk to the standby radio. Then hold the red key of its module, telecom room, level 10." % NAMES[bad[0]].to_lower()))
	else: o.append(line("transmitters", "Transmitters", "10", "Telecom room", "ok", "Four modules, all ready."))
	if wet() == "" or w.quiet(): o.append(line("aerials", "Radio aerials", "10", "Telecom room", "ok", "%d %% of the power comes back. Below 20 is good." % roundi(returned())))
	elif wet() == aerial(): o.append(line("aerials", "Radio aerials", "10", "Telecom room", "fault", "Water in the plug of the %s aerial: %d %% of the radio power comes back." % [wet().to_lower(), roundi(returned())], "Pilots hear no desk at all.", "Turn \"Aerial\" to the other one, station console in the radar room. Then press \"Dry the plug\", telecom room, level 10."))
	else: o.append(line("aerials", "Radio aerials", "10", "Telecom room", "warn", "The plug of the %s aerial is wet. The other one is in use." % wet().to_lower(), "No reserve.", "Press \"Dry the plug\", telecom room, level 10.", false))
	return o

func can(kind: String) -> bool:
	if not b.live("radio_main") or not b.links.radio: return false
	return stuck.values().all(func(v): return not v) if kind == "tx_stuck" else (st() != null and wet() == "")
func likely(kind: String) -> float: return (0.3 + 5.0 * b.wet) if kind == "aerial_wet" else 1.0
func begin(x: Dictionary) -> void:
	if x.kind == "tx_stuck":
		var mine := NAMES.keys().filter(func(p): return Game.is_player(StringName(p)))
		x.pos = x.opts.get("pos", mine[w.rng.randi() % mine.size()] if not mine.is_empty() else "TWR"); stuck[x.pos] = true; w.noise("static", "radios")
	else: st().bad_aerial = aerial(); x.aerial = aerial(); st().changed.emit("radio")
	w.changed.emit("radio")
func ok(x: Dictionary) -> bool:
	if x.kind == "tx_stuck": return b.radio(StringName(x.pos)).ok
	return returned() < 45.0
func over(x: Dictionary) -> bool:
	if x.kind == "tx_stuck": return not stuck[x.pos] and not starting.has(x.pos)
	return wet() == ""
func repair(x: Dictionary) -> void:
	if x.kind == "tx_stuck": stuck[x.pos] = false; starting.erase(x.pos)
	else: _dry()
	w.changed.emit("radio")
func quick(kind: String) -> bool:
	if kind == "tx_stuck":
		for p in stuck: if stuck[p]: b.set_radio(StringName(p), "STANDBY")
	elif wet() == aerial(): other_aerial()
	return true
