class_name FibreLinks
extends MachinePart
## The telecom room: glass fibres to the radar head, the radio site, the landing beams and the weather masts. Each of them has two ways through the
## ground, north and south, and one plug that sits in the socket of one way. A digger can only cut one way: move the plug to the other. The small
## radio link upstairs carries one site at a time, slowly, until somebody has walked down.

const SITES := {"radar": "Radar head", "radio": "Radio site", "ils": "Landing beams", "wx": "Weather masts"}
const LOSS := {"radar": "Approach has no radar picture.", "radio": "The main radios are silent. The standby radios still work.", "ils": "The landing beams switch themselves off: pilots must see the runway.", "wx": "No wind and no weather numbers."}
const WAYS := {1: "north", 2: "south"}
const REPAIR_S := 600.0

var port := {"radar": 1, "radio": 1, "ils": 2, "wx": 2}
var good := {1: true, 2: true}           ## the two ways through the ground
var backup := "AUTO"                     ## the radio link: OFF, AUTO or a site
var carries := ""                        ## the site it carries now
var _mend := {1: 0.0, 2: 0.0}
var _dark_t := 0.0
const ORDER := ["radar", "ils", "radio", "wx"]
const PATIENCE := 130.0

func plugged(s: String) -> bool: return good[port[s]]
func up(s: String) -> bool: return plugged(s) or (carries == s and b.board.UPS)
func set_port(s: String, n: int) -> void:
	port[s] = n; w.noise("plug", "patch"); w.changed.emit("links")
	say("%s: the plug is in the %s way.%s" % [SITES[s], WAYS[n], "" if good[n] else " That way is cut."], "good" if good[n] else "warn")
func move_plug(s: String) -> void: set_port(s, 3 - port[s])
func set_backup(s: String) -> void:
	backup = s; _dark_t = 0.0; w.noise("relay", "patch"); _carry(); w.changed.emit("links")
	if SITES.has(s): say("The radio link carries: %s. Slow, but it works." % String(SITES[s]).to_lower(), "good")

func carrying() -> String: return String(SITES[carries]).to_lower() if carries != "" else "nothing"
func _carry() -> void:
	if backup != "AUTO": carries = backup if SITES.has(backup) else ""; return
	var dark := ORDER.filter(func(s): return not plugged(s))
	if dark.is_empty(): carries = ""
	elif carries == "" and _dark_t > PATIENCE: carries = dark[0]; by_itself(); say("The radio link has taken over by itself: %s." % String(SITES[carries]).to_lower(), "info"); w.changed.emit("links")
	elif carries != "" and plugged(carries): carries = dark[0]

func step(dt: float) -> void:
	_dark_t = _dark_t + dt if SITES.keys().any(func(s): return not plugged(s)) else 0.0
	_carry()
	for n in good:
		if good[n]: continue
		_mend[n] -= dt
		if _mend[n] <= 0.0: good[n] = true; say("The cable crew has mended the %s way." % WAYS[n], "good"); w.changed.emit("links")
	for s in SITES: if b.links[s] != up(s): b.links[s] = up(s); b.changed.emit("server")
	var f: AirportField = Game.field
	if not b.links.ils and f != null: for e in AirportField.ENDS: if f.ils[e].on: f.ils[e].check = maxf(f.ils[e].check, 2.0)      # nobody watches the beam any more, so it stays silent

func lamp(s: String, n: int) -> String: return "off" if not b.board.UPS else ("red blink" if port[s] == n and not good[n] else ("green" if port[s] == n else ("white" if good[n] else "red")))
func words(s: String) -> String: return "%s: plug in the %s way, %s" % [SITES[s], WAYS[port[s]], "light arrives" if plugged(s) else "no light. Move it to the other socket"]

func well() -> void:
	backup = "AUTO"; carries = ""
	for s in SITES: if not plugged(s): port[s] = 3 - port[s]

func status() -> Array:
	if not b.board.UPS: return [line("fibre", "Lines to the airport", "10", "Telecom room", "off", "No electricity.")]
	var dark := SITES.keys().filter(func(s): return not up(s)); var limps := SITES.keys().filter(func(s): return not plugged(s) and up(s)); var bad := 0
	for n in good: if not good[n]: bad = n
	if not dark.is_empty(): return [line("fibre", "Lines to the airport", "10", "Telecom room", "fault", "The %s cable is cut. No line to: %s." % [WAYS[bad] if bad > 0 else "", ", ".join(dark.map(func(s): return String(SITES[s]).to_lower()))], " ".join(dark.map(func(s): return LOSS[s])),
		"Turn \"Radio link\" to the most important one on the remote board. Then move the plugs to the other socket, telecom room, level 10.")]
	if not limps.is_empty(): return [line("fibre", "Lines to the airport", "10", "Telecom room", "warn", "%s hangs on the slow radio link." % SITES[limps[0]], "It can carry only one.", "Move its plug to the other socket, telecom room, level 10.")]
	if bad > 0: return [line("fibre", "Lines to the airport", "10", "Telecom room", "warn", "The %s cable is cut. Everything runs through the other one." % WAYS[bad], "No reserve.", "Nothing to do. The cable crew is digging.", false)]
	return [line("fibre", "Lines to the airport", "10", "Telecom room", "ok", "Light arrives from all four sites.")]

func can(_kind: String) -> bool: return good[1] and good[2] and b.board.UPS and SITES.keys().any(func(s): return port[s] == 1)
func begin(x: Dictionary) -> void:
	var users := [0, 0, 0]
	for s in SITES: users[port[s]] += 1
	x.way = 1 if users[1] >= users[2] and w.rng.randf() < 0.75 or users[2] == 0 else 2
	good[x.way] = false; _mend[x.way] = REPAIR_S; x.sites = SITES.keys().filter(func(s): return port[s] == x.way); w.changed.emit("links")
func ok(x: Dictionary) -> bool: return x.sites.has(carries) and (carries != "" and (x.sites.find("radar") < 0 or carries == "radar" or plugged("radar"))) or over(x)
func over(x: Dictionary) -> bool: return x.sites.all(func(s): return plugged(s))
func repair(x: Dictionary) -> void:
	for s in x.sites: if not plugged(s): port[s] = 3 - port[s]
	backup = "AUTO"; carries = ""
	w.changed.emit("links")
func quick(_kind: String) -> bool:
	for s in ORDER: if not plugged(s): set_backup(s); return true
	return false
