class_name RoomLog
extends Node3D
## The logbook on the workbench: what happened to power and computers, written by hand while it happens (Building.journal). Using it turns the page back.
## x runs to the right, y away from the reader, z up from the bench.

const LINES := 17
const STEP := 0.0158
const TOP := 0.128
const WIDE := 0.186
const BLUE := Color(0.05, 0.10, 0.40)
const RED := Color(0.55, 0.05, 0.04)
## the days before
const OLD := [["2.12", "Battery 2 a little warm. Watching it."], ["3.12", "Monthly generator test, 20 min, ok."], ["5.12", "Radar tracking B: new module. Old one to the workshop."], ["6.12", "Cooling: filter changed."], ["9.12", "Thunderstorm. Mains gone 40 s, generator took over in 9 s."],
	["9.12", "Breaker Outside lights tripped. Water in the lamp at the gate."], ["11.12", "Diesel filled up, 180 l."], ["12.12", "Tower asked for more heat. Knob is upstairs!"], ["15.12", "Standby radio tested with every desk."], ["17.12", "Network A: new software, 3 min away. B did the work."], ["18.12", "Torch: new batteries. Please hang it back."]]
var room: SystemRoom
var page := 0                        ## 0 = today, 1 = before that ...
var _ink: MeshInstance3D
var _seen := ""
var _t := 0.0

func setup(r: SystemRoom) -> RoomLog: room = r; name = "Logbook"; _ink = HwKit.show_mesh(null, HwKit.printing(), false); add_child(_ink); return self
func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0: return
	_t = 0.7; var b := room.b; var now: Array = [page, b.journal.size(), b.journal[-1].t if not b.journal.is_empty() else -1.0] if b != null else []
	if now == _written: return                 # nothing new has happened
	var c := get_viewport().get_camera_3d(); if c != null and c.global_position.distance_to(global_position) > 25.0: return      # written down when somebody comes who can read it
	_written = now; refresh()
var _written := [0]

## All entries as [time, text], oldest first.
func entries() -> Array:
	var out := OLD.duplicate(); var b := room.b; if b == null: return out
	out.append(["", "Today"])
	for j in b.journal: var h: float = Sim.clock_at(Sim.time - (b._time - float(j.t))); out.append(["%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)], j.text])
	if b.journal.is_empty(): out.append(["", "All quiet so far."])
	return out

func turn() -> void:
	var n := ceili(_lines().size() / float(LINES * 2)); page = (page + 1) % maxi(1, n); _seen = ""; refresh(); room.fx.once("page", global_position)

func _lines() -> Array:
	var out := []
	for e in entries():
		if e[1] == "Today": out.append(["", "", 0]); out.append(["", "Today", 2]); continue
		var bits := _wrap(e[1]); for i in bits.size(): out.append([e[0] if i == 0 else "", bits[i], 1 if "trip" in e[1].to_lower() or "gone" in e[1] or "stopped" in e[1] else 0])
	return out

static func _wrap(t: String) -> PackedStringArray:
	var out := PackedStringArray(); var l := ""
	for w in t.split(" "):
		if l != "" and HwKit.width(l + " " + w, 0.0056, true) > WIDE - 0.036: out.append(l); l = w
		else: l = w if l == "" else l + " " + w
	out.append(l); return out

func refresh() -> void:
	var all := _lines(); var n := ceili(all.size() / float(LINES * 2)); var from := maxi(0, (n - 1 - page)) * LINES * 2; var key := "%d %d %d" % [page, all.size(), hash(all[-1])]
	if key == _seen: return
	_seen = key; var pr := HwKit.Print.new(); pr.z = 0.0
	for side in 2:
		var x0 := -0.206 if side == 0 else 0.018
		for i in LINES + 1: var y := TOP - i * STEP - 0.0045; for q in 8: pr.line(Vector2(x0 + WIDE * q / 8.0, y), Vector2(x0 + WIDE * (q + 1) / 8.0, y), 0.00035, Color(0.55, 0.66, 0.78))
		pr.line(Vector2(x0 + 0.030, TOP + 0.008), Vector2(x0 + 0.030, -0.140), 0.00035, Color(0.80, 0.45, 0.42))
		for i in LINES:
			var k: int = from + side * LINES + i; if k >= all.size(): break
			var e: Array = all[k]; var y := TOP - i * STEP
			if e[0] != "": pr.text(e[0], Vector2(x0 + 0.002, y), 0.0050, BLUE, -1.0, false, 0.0, true)
			if e[1] != "": pr.text(e[1], Vector2(x0 + 0.034, y), 0.0072 if e[2] == 2 else 0.0056, RED if e[2] > 0 else BLUE, -1.0, false, 0.008, true)
	for i in pr.V.size(): pr.V[i].z += height(pr.V[i].x)
	_ink.mesh = pr.commit()

## The paper is not flat: it rises from the fold and falls to the edge, as modelled in tools/make_plant_gear.py.
static func height(x: float) -> float: var u := clampf(absf(x) / 0.215, 0.0, 1.0); return 0.0074 + 0.014 * pow(maxf(sin(minf(1.0, u * 1.15) * PI), 0.0), 0.8) * (1.0 - u * 0.35)
