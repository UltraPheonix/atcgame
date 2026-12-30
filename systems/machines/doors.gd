class_name DoorWatch
extends MachinePart
## The door and camera cabinet in the telecom room: which door stands open, which camera is blind. floors/ may report its real doors with
## set_door(); without that the cabinet still knows its own.

const DOORS := {"entrance": ["Entrance", "G"], "roof": ["Roof door", "Roof"], "hall": ["Server hall", "10"], "telecom": ["Telecom room", "10"], "battery": ["Battery room", "10"], "plant": ["Plant hall", "B"], "workshop": ["Workshop", "B"]}
const WATCHED := ["entrance", "roof", "plant"]       ## these must stay shut; an open door between two offices is nobody's business
const CAMS := {"gates": "Gates", "terminal": "Terminal", "runway_n": "North runway", "runway_s": "South runway", "west_end": "West end", "east_end": "East end", "roof": "Tower roof"}
const GUARD_S := 55.0

var open := {}                           ## door -> s it has been open
var guard := 0.0                         ## s until the guard has arrived
var cams := {}                           ## camera -> "ok" | "dirty" | "frozen"
var washing := {}                        ## camera -> s

func _init(works: TowerWorks) -> void: super(works); for c in CAMS: cams[c] = "ok"

func step(dt: float) -> void:
	for d in open: open[d] += dt
	if guard > 0.0:
		guard -= dt
		if guard <= 0.0:
			for d in open.keys(): if d in WATCHED: set_door(d, false)
			say("Guard: \"The door is shut. Nobody there, it was the wind.\"", "good")
	for c in washing.keys():
		washing[c] -= dt
		if washing[c] <= 0.0: washing.erase(c); cams[c] = "ok"; w.changed.emit("camera")

func set_door(d: String, is_open: bool) -> void:
	if is_open and not open.has(d): open[d] = 0.0
	elif not is_open: open.erase(d)
	w.changed.emit("door")
func lock(d: String) -> void:
	if not open.has(d): say("%s: shut and locked." % DOORS[d][0], "info"); return
	set_door(d, false); w.noise("door", "doors"); say("%s: the motor has pulled it shut and locked it." % DOORS[d][0], "good")
func call_guard() -> void:
	if guard > 0.0: say("The guard is on the way.", "info"); return
	guard = GUARD_S; say("You: \"Please check the doors.\"  Guard: \"I am on my way.\"", "info"); w.noise("relay", "doors")
func left_open() -> Array: return open.keys().filter(func(d): return d in WATCHED and open[d] > 12.0)
func door_lamp(d: String) -> String: return "off" if not b.live("shared") else (("red blink" if d in left_open() else "amber") if open.has(d) else "green")
func door_words(d: String) -> String: return "%s: %s" % [DOORS[d][0], "open for " + many(int(open[d]), "second") if open.has(d) else "shut"]

## For whoever draws the camera pictures: "ok" | "dirty" | "frozen"
func camera(c: String) -> String: return cams.get(c, "ok")
func wash(c: String) -> void:
	if cams[c] == "ok": say("Camera %s: a clean picture." % CAMS[c].to_lower(), "info"); return
	if washing.has(c): return
	washing[c] = 6.0 if cams[c] == "dirty" else 9.0; w.noise("hiss" if cams[c] == "dirty" else "relay", "doors"); w.changed.emit("camera")
	say("Camera %s: %s" % [CAMS[c].to_lower(), "a jet of water, then the wiper." if cams[c] == "dirty" else "switched off and on again."], "info")
func cam_lamp(c: String) -> String: return "off" if not b.live("shared") else ("amber blink" if washing.has(c) else ("green" if cams[c] == "ok" else "red blink"))
func cam_words(c: String) -> String: return "Camera %s: %s" % [CAMS[c].to_lower(), {"ok": "clean picture", "dirty": "its window is dirty. Press to wash it", "frozen": "the picture stands still. Press to restart it"}[cams[c]]]

func well() -> void: open.clear(); for c in cams: cams[c] = "ok"

func status() -> Array:
	var o := []; var l := left_open()
	if not l.is_empty(): o.append(line("doors", "Doors", DOORS[l[0]][1], DOORS[l[0]][0], "warn", "%s stands open." % DOORS[l[0]][0], "Anybody can walk in, and the alarm lamp stays on.", "Press \"Send the guard\" on the remote board, or lock it at the door cabinet, telecom room, level 10."))
	else: o.append(line("doors", "Doors", "10", "Telecom room", "ok", "All outer doors are shut."))
	var bad := cams.keys().filter(func(c): return cams[c] != "ok")
	if not bad.is_empty(): o.append(line("cams", "Cameras", "10", "Telecom room", "warn", "Camera %s: %s." % [CAMS[bad[0]].to_lower(), "its window is dirty" if cams[bad[0]] == "dirty" else "the picture stands still"], "You see nothing there.", "Use another camera. Press its button at the camera cabinet, telecom room, level 10."))
	else: o.append(line("cams", "Cameras", "10", "Telecom room", "ok", "Seven clean pictures."))
	return o

func can(kind: String) -> bool: return left_open().is_empty() and guard <= 0.0 if kind == "door_open" else (cams.values().all(func(v): return v == "ok") and b.running("camera"))
func likely(kind: String) -> float: return 1.0 + 3.0 * smoothstep(18.0, 35.0, w.gust()) if kind == "door_open" else 1.0 + 2.0 * b.wet
func begin(x: Dictionary) -> void:
	if x.kind == "door_open": x.door = x.opts.get("door", WATCHED[w.rng.randi() % WATCHED.size()]); open[x.door] = 13.0; w.noise("door", "doors"); w.changed.emit("door")
	else: x.cam = x.opts.get("cam", CAMS.keys()[w.rng.randi() % CAMS.size()]); cams[x.cam] = "dirty" if w.rng.randf() < 0.6 else "frozen"; w.changed.emit("camera")
func ok(x: Dictionary) -> bool: return over(x) or (x.kind == "door_open" and guard > 0.0)
func over(x: Dictionary) -> bool: return not open.has(x.door) if x.kind == "door_open" else cams[x.cam] == "ok"
func repair(x: Dictionary) -> void:
	if x.kind == "door_open": set_door(x.door, false)
	else: cams[x.cam] = "ok"; washing.erase(x.cam); w.changed.emit("camera")
func quick(kind: String) -> bool:
	if kind == "door_open": call_guard()
	else: for c in cams: if cams[c] != "ok": wash(c)
	return true
