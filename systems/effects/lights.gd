class_name SysLights
extends Node3D
## Electric light inside the tower. tower/tower.gd decides how bright each layer should be (the switches keep the player's choice); this takes
## those values and holds back what has no electricity. Also the battery lights over the stairs and exits, which come on when the mains fails.

const RISE := {"cab": 0.35, "radar": 0.45, "lamps": 0.25, "roof": 0.5, "leds": 0.2, "sockets": 0.2}
const FALL := {"cab": 0.10, "radar": 0.12, "lamps": 0.18, "roof": 0.35, "leds": 0.05, "sockets": 0.05}
## [position, faces (degrees clockwise from north), fixed to]
const EMERGENCY := [
	[Vector3(-2.35, 53.522, 4.55), 180.0, "ceiling"], [Vector3(2.05, 53.522, -3.4), 0.0, "ceiling"], [Vector3(0.95, 51.35, 2.911), 180.0, "wall"],
	[Vector3(-0.62, 49.55, 4.05), 0.0, "wall"], [Vector3(-3.9, 47.95, 4.05), 0.0, "wall"], [Vector3(2.4, 47.95, 2.84), 0.0, "wall"],
]

var sys: TowerSystems
var emergency := 0.0                     ## 0..1 brightness of the battery lights now
var units: Array[SysEmergencyLight] = []
var _now := {}                           ## supply -> 0..1 now
var _goal := {}
var _taps: Array = []                    ## see _tap
var _dip := 0.0
var _dip_t := 0.0
var _settled := true
var still := false                       ## everything has its full light and nothing moves: then systems.gd looks in here only now and then
var _probe_t := 0.0
var _probe_at := ""
var _applied := ""
var _radar_glow: ShaderMaterial

func setup(s: TowerSystems) -> void:
	sys = s; name = "Lights"
	for n in RISE: _now[n] = 1.0; _goal[n] = 1.0

func _ready() -> void:
	var t: Node3D = Game.tower; if t == null: return
	for e in EMERGENCY: var u := SysEmergencyLight.new(); u.setup(e[0], e[1], e[2]); add_child(u); units.append(u); t.belongs(u, "cab" if e[0].y > Airport.CAB_FLOOR_Y else "radar")
	_split_radar_glow(t)
	_tap("room_l", "cab", func(): return t.mats.inner.values()); _tap("room_l2", "radar", func(): return t.mats.inner.values()); _tap("lamp_l", "lamps", func(): return t.mats.inner.values())
	_tap("edge_l", "cab", func(): return t.mats.inner.values())
	for g in [["downlight", "cab"], ["edge_glow", "cab"], ["spot_warm", "cab"], ["task_glow", "lamps"], ["lamp_glow", "lamps"], ["slit", "radar"], ["cove", "radar"], ["obstruction", "roof"], ["beacon_white", "roof"], ["beacon_green", "roof"], ["led_green", "leds"], ["led_red", "leds"], ["led_amber", "leds"], ["screen_small", "sockets"]]:
		_tap("glow", g[1], func(): return [t.mats.inner.get(g[0]), t.mats.outer.get(g[0])].filter(func(m): return m != null))

## The ceiling lights of both rooms share one material in tower/. The radar room gets its own, so that each breaker darkens one room.
func _split_radar_glow(t: Node3D) -> void:
	for mi in t.find_children("*downlight*", "MeshInstance3D", false, false):
		if String(mi.name).begins_with("cab") or mi.material_override == null: continue
		if _radar_glow == null: _radar_glow = mi.material_override.duplicate()
		mi.material_override = _radar_glow

func _tap(param: String, supply: String, mats: Callable) -> void:
	_taps.append({"param": param, "supply": supply, "mats": mats, "raw": Vector3.ZERO, "sent": null})

func reset() -> void:
	for n in _now: _now[n] = 1.0; _goal[n] = 1.0
	_dip_t = 0.0; emergency = 0.0; _apply(true)
	for u in units: u.shine(0.0)
	_settled = true; _probe_t = 0.0; _probe_at = ""

func shown(n: String) -> float: return _now.get(n, 0.0)

func refresh() -> void:
	var b := sys.b; var v := pow(sys.volts, 1.6); var mv := v if b.board.MAIN else 0.0
	_goal.cab = mv if b.live("cab_lights") else 0.0; _goal.radar = mv if b.live("radar_lights") else 0.0; _goal.sockets = 1.0 if b.live("sockets") else 0.0
	still = false; _goal.lamps = v if b.live("lamps") else 0.0; _goal.roof = v if b.live("beacon") else 0.0; _goal.leds = 1.0 if b.board.UPS else 0.0

## Everything on the mains gets darker for a moment. k 0..1
func dip(k: float, seconds: float) -> void:
	still = false; _dip = maxf(k, _dip if _dip_t > 0.0 else 0.0); _dip_t = maxf(_dip_t, seconds)

func tick(delta: float) -> void:
	if Game.tower == null: return
	var moving := _dip_t > 0.0; _dip_t -= delta
	if sys.trouble.sagging(): refresh()
	for n in _now:
		var g: float = _goal[n]
		if _now[n] != g: _now[n] = move_toward(_now[n], g, delta / (RISE[n] if g > _now[n] else FALL[n])); moving = true
	_apply(moving or not _settled)
	_settled = not moving
	# the reflections in the room are photographed once: take a new picture when the light has settled
	var key := "%d%d%d%d" % [roundi(_now.cab * 3.0), roundi(_now.radar * 3.0), roundi(_now.lamps * 2.0), roundi(emergency)]
	if key != _probe_at:
		if _probe_at == "": _probe_at = key
		_probe_t += delta
		if _probe_t > 0.6: _probe_at = key; _probe_t = 0.0; for p in Game.tower._probes: p.max_distance = 400.0 + randf()
	else: _probe_t = 0.0
	# battery lights
	var want := 1.0 if sys.b.emergency_lights() else 0.0
	if emergency != want: emergency = move_toward(emergency, want, delta / (0.45 if want > 0.0 else 0.8))
	for u in units: u.shine(emergency)
	still = _settled and key == _probe_at and emergency == want and not sys.trouble.sagging()
	if still: for n in _now: if _now[n] < 1.0 or _goal[n] < 1.0: still = false

func _apply(force: bool) -> void:
	var t: Node3D = Game.tower; if t == null or _taps.is_empty(): return
	var f := 1.0 - (_dip * randf_range(0.55, 1.0) if _dip_t > 0.0 else 0.0); var redo := false
	for x in _taps:
		var ms: Array = x.mats.call() if x.sent == null or force else []
		if ms.is_empty():
			if not x.has("first"): continue
			if x.first.get_shader_parameter(x.param) == x.sent: continue          # nobody has touched it since
			ms = x.mats.call()
		elif not x.has("first"): x.first = ms[0]
		var v: Vector3 = x.first.get_shader_parameter(x.param) if x.first.get_shader_parameter(x.param) != null else Vector3.ZERO
		if x.sent == null or v != x.sent: x.raw = v; redo = true
		var k: float = _now[x.supply] * (f if x.supply != "leds" else 1.0); var out: Vector3 = x.raw * k
		if x.sent == null or out != v: for m in ms: m.set_shader_parameter(x.param, out)
		x.sent = out
	if not redo and not force: return
	var room: Vector3 = _taps[0].raw; var lamp: Vector3 = _taps[2].raw; var kc: float = _now.cab * f; var kl: float = _now.lamps * f
	for c in t._clock: c.modulate = Color(t.LED * _now.leds, 1.0)
	if _radar_glow != null: _radar_glow.set_shader_parameter("glow", (Vector3(0.25, 0.22, 0.18) + _taps[1].raw * 5.0) * _now.radar * f); for p in ["sky_l", "room_l", "room_l2", "lamp_l"]: _radar_glow.set_shader_parameter(p, t.mats.inner.values()[0].get_shader_parameter(p))
	for g in t.mats.glass: g.set_shader_parameter("lamp", room * kc + lamp * 0.25 * kl)
	var sky: Variant = t.mats.inner.values()[0].get_shader_parameter("sky_l")
	const EYE := Vector3(0.2126, 0.7152, 0.0722); var read: float = clampf((sky.dot(EYE) if sky != null else 1.0) * 0.6 + (room * kc).dot(EYE) * 2.0 + (lamp * kl).dot(EYE) * 1.2, 0.03, 1.0)
	for c in t._captions: c.modulate = Color(t.PRINT * read, 1.0)      # printed words are as bright as the room
	if sky != null: for c in t.mats.clear: t.mats.clear[c].set_shader_parameter("light", sky * 0.5 + room * kc * 0.4)
	if redo or force:
		var on: bool = _now.roof > 0.05
		if not on: for m in t._beams: m.visible = false
		if _now.roof < 0.999: for o in t._obst: o.material_override.set_shader_parameter("power", clampf(t.night * 1.4, 0.08, 1.0) * _now.roof)
