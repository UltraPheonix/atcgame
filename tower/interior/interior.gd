class_name TowerInterior
extends Node3D
## Everything in the cab and the radar room that is not a screen: dials that need no electricity, wake timers, power board 2, the light scenes on the owner's desk,
## the microphone that sends for the technician, the telescope and the museum. Places come from TowerLayout.SPOTS (tools/make_interior.py).

const SCENES := [["day", 1.0, "off"], ["evening", 0.35, "warm"], ["night", 0.06, "warm"], ["red", 0.0, "red"]]
const TIMERS := [[120, "2"], [180, "3"], [60, "1"]]          ## seconds, what is printed under the button
const TECH_S := 40.0           ## how long the technician walks
const MUSEUM := ["The first radio. It ran 18 hours on one battery and it still works.", "The first mug. Chipped in the first winter, never replaced.",
	"The first earnings of this airport: one landing fee, framed the same night.", "The hut where it all began. Look down to the runway: it is still standing there."]
const FEEDS := {"rack_c": "Rack C", "desk_ramp": "Ramp desk", "desk_ops": "Radar room desks", "big_screens": "Big screens", "deck_lights": "Deck lights"}

var controls := {}             ## name -> Hw
var lamps := {}                ## name -> HwLamp
var scene := ""
var tech := {}                 ## {t, kind, id}: the technician is on the way
var left := [0.0, 0.0, 0.0]    ## s on each wake timer
var _fact := 0
var _slow := 0.0
var _wob := 0.0
var _gust := 0.0

func _ready() -> void:
	name = "Interior"; var t := Game.tower
	if t == null: set_process(false); return
	transform = t.global_transform
	_dials(); _timers(); _board(); _boss(); _things()
	if TowerCameras.it == null: get_parent().add_child.call_deferred(TowerCameras.new())
	Bus.shift_started.connect(func(_c: Dictionary) -> void: tech = {}; left = [0.0, 0.0, 0.0])

static func at(spot: String) -> Transform3D:
	return TowerLayout.xf(TowerLayout.SPOTS[spot][0]) if TowerLayout.SPOTS.has(spot) else Transform3D.IDENTITY

func _put(n: Node3D, spot: String, off := Vector3.ZERO) -> void:
	var x := at(spot); n.transform = x * Transform3D(Basis.IDENTITY, off); add_child(n)

func _hw(id: String, kind: String, spot: String, o: Dictionary, read: Callable, write: Callable, off := Vector3.ZERO) -> Hw:
	var h := Hw.make(kind, o); h.name = id; _put(h, spot, off); h.bind(read, write); controls[id] = h; return h

func _lamp(id: String, kind: String, spot: String, o: Dictionary, read: Callable, off := Vector3.ZERO) -> HwLamp:
	var l := HwLamp.make(kind, o); l.name = id; _put(l, spot, off); l.bind(read); lamps[id] = l; return l

static func b() -> Building: return Game.building

# ------------------------------------------------------------------ dials
func _dials() -> void:
	var dir := {"min": 0, "max": 360, "unit": "deg", "marks": 5, "sub": 9, "round": true, "size": 0.138, "damping": 0.5, "label": "Wind from", "tell": func() -> String: return "The wind comes from %03d degrees" % (roundi(wind_from() / 10.0) * 10)}
	var spd := {"min": 0, "max": 60, "unit": "kt", "marks": 7, "sub": 5, "size": 0.138, "damping": 0.5, "zones": [[25, 40, "amber"], [40, 60, "red"]], "label": "Wind speed", "tell": func() -> String: return "Wind speed: %d knots" % roundi(wind_now())}
	for k in ["", "2"]:
		_lamp("wdir" + k, "gauge", "g_wdir" + k, dir.duplicate(), wind_from); _lamp("wspd" + k, "gauge", "g_wspd" + k, spd.duplicate(), wind_now)
	_lamp("qnh", "gauge", "g_qnh", {"min": 29.0, "max": 31.0, "unit": "inHg", "marks": 5, "sub": 5, "mark_digits": 1, "size": 0.138, "label": "Air pressure", "tell": func() -> String: return "Air pressure: %.2f. Pilots set this number on their altimeter" % Sim.wx.altimeter if Sim.wx else ""}, func() -> float: return Sim.wx.altimeter if Sim.wx else 29.92)
	_lamp("temp", "gauge", "g_temp", {"min": -20, "max": 40, "unit": "C", "marks": 7, "sub": 5, "size": 0.138, "zones": [[-20, 3, "blue"]], "label": "Outside air", "tell": func() -> String: return "Outside: %d degrees. Below 3 the wings can ice up" % roundi(Sim.wx.temp_c) if Sim.wx else ""}, func() -> float: return Sim.wx.temp_c if Sim.wx else 15.0)

func wind_from() -> float: return fposmod((Sim.wx.wind_dir if Sim.wx else 270.0) + _wob * 9.0, 360.0)
func wind_now() -> float:
	if Sim.wx == null: return 0.0
	return maxf(0.0, lerpf(Sim.wx.wind_kt, maxf(Sim.wx.gust_kt, Sim.wx.wind_kt), _gust) + _wob * Sim.wx.wind_kt * 0.10)

# ------------------------------------------------------------------ wake timers: how long the air behind a heavy jet stays dangerous
func _timers() -> void:
	for i in 3:
		var s: int = TIMERS[i][0]; var m: String = TIMERS[i][1]
		_lamp("clock%d" % i, "seven", "timer%d" % i, {"digits": 3, "size": 0.011, "color": "amber", "label": "", "tell": func() -> String: return "Wake timer: %s" % ("%d seconds to go" % ceili(left[i]) if left[i] > 0.0 else "not running")},
			func() -> String: return " --" if left[i] <= 0.0 else "%d%02d" % [ceili(left[i]) / 60, ceili(left[i]) % 60], Vector3(0, 0.024, 0))
		var h := _hw("timer%d" % i, "button", "timer%d" % i, {"label": "", "cap": m, "color": "white", "plate": false, "what": "Wake timer, %s minute%s" % [m, "" if m == "1" else "s"], "action": "start it, or to stop it"}, Callable(), func(v: Variant) -> void: if v: start_timer(i), Vector3(0, -0.018, 0))
		h.scale = Vector3.ONE * 0.9

func start_timer(i: int) -> void:
	left[i] = 0.0 if left[i] > 0.0 else float(TIMERS[i][0])

# ------------------------------------------------------------------ power board 2
func _board() -> void:
	for c in FEEDS:
		_hw("b2_" + c, "breaker", "b2_" + c, {"label": FEEDS[c], "what": FEEDS[c] + " breaker", "poles": 2, "amps": 20, "side": "right"}, func() -> String: return b().breakers.get(c, "on") if b() else "on", func(v: Variant) -> void: if b(): b().set_breaker(c, v is String and v == "on" or v is bool and v))
	_hw("b2_gen2", "rotary", "b2_gen2", {"label": "Generator 2", "positions": ["Off", "Auto", "Run"], "values": ["OFF", "AUTO", "RUN"], "what": "The switch of generator 2"}, func() -> String: return b().gen2_mode if b() else "OFF", func(v: Variant) -> void: if b(): b().set_gen2_mode(str(v)))
	var r := _hw("b2_reset", "button", "b2_gen2_reset", {"label": "Reset", "color": "amber", "what": "Generator 2 reset", "action": "clear a failed start"}, Callable(), func(v: Variant) -> void: if v and b(): b().reset_gen2())
	r.set_meta("lit", func() -> bool: return b() != null and b().gen2 == Building.Gen.FAILED)
	_hw("b2_ups2", "toggle_guard", "b2_ups2", {"label": "Battery 2", "positions": ["Off", "On"], "color": "red", "what": "The switch of battery 2"}, func() -> bool: return b().ups2_on if b() else true, func(v: Variant) -> void: if b(): b().set_ups2(bool(v)))
	_lamp("solar", "gauge", "b2_solar", {"min": 0, "max": 40, "unit": "kW", "marks": 5, "size": 0.12, "zones": [[10, 40, "green"]], "label": "Sun power"}, func() -> float: return b().solar_kw if b() else 0.0)
	_lamp("load", "gauge", "b2_load", {"min": 0, "max": 160, "unit": "kW", "marks": 5, "size": 0.12, "zones": [[130, 160, "red"]], "label": "Tower uses"}, func() -> float: return float(b().load_kw.MAIN) if b() else 0.0)
	_lamp("bat", "gauge", "b2_bat", {"min": 0, "max": 100, "unit": "%", "marks": 6, "size": 0.12, "zones": [[0, 25, "red"], [25, 50, "amber"]], "label": "Batteries"}, func() -> float: return b().ups_share() * 100.0 if b() else 100.0)
	_lamp("l_gen2", "pilot", "b2_lamp_gen2", {"label": "Running", "color": "green"}, func() -> Variant: return "off" if b() == null else ("green" if Building.turning(b().gen2) else ("red blink" if b().gen2 == Building.Gen.FAILED else "off")))
	_lamp("l_shed", "pilot", "b2_lamp_shed", {"label": "Dropped", "color": "amber", "tell": func() -> String: return "Amber: generator 2 is too small, so something was switched off to save it"}, func() -> bool: return b() != null and not b().shed.is_empty())
	_lamp("l_sun", "pilot", "b2_lamp_sun", {"label": "Sun", "color": "yellow"}, func() -> bool: return b() != null and b().solar_kw > 1.0)

# ------------------------------------------------------------------ the owner's desk
func _boss() -> void:
	for i in 4:
		var h := _hw("scene%d" % i, "button", "scenes", {"label": "", "color": "white", "plate": false, "what": "Room light: " + String(SCENES[i][0]), "action": "change the light in the whole cab"}, Callable(), func(v: Variant) -> void: if v: set_scene(i), Vector3(0.225 * (-0.36 + 0.24 * i), 0.004, 0))
		h.scale = Vector3.ONE * 0.62
	_hw("mic", "button", "pa_button", {"label": "", "color": "red", "plate": false, "what": "Microphone to the whole building", "action": "send for the technician"}, Callable(), func(v: Variant) -> void: if v: call_technician())

func set_scene(i: int) -> void:
	scene = SCENES[i][0]; Game.tower.set_lamps(SCENES[i][2]); Game.tower.set_room_light(SCENES[i][1], "cab")
	for k in 4: controls["scene%d" % k].set_lit(k == i)

## What is wrong that a person with a screwdriver can put right? {} = nothing
func first_fault() -> Dictionary:
	var u := b(); if u == null: return {}
	for c in u.breakers: if u.breakers[c] == "tripped": return {"kind": "breaker", "id": c, "text": "the breaker of %s" % String(Building.CIRCUITS[c][0]).to_lower()}
	if u.gen == Building.Gen.FAILED: return {"kind": "gen", "id": "", "text": "the generator"}
	if u.gen2 == Building.Gen.FAILED: return {"kind": "gen2", "id": "", "text": "generator 2"}
	for s in u.servers:
		if u.server_switch.get(s, true) and not u.running(s) and u.live(Building.SERVERS[s][1]) and not u.servers[s].state in [Building.Srv.BOOT, Building.Srv.UPDATE]: return {"kind": "server", "id": s, "text": String(Building.SERVERS[s][0])}
	return {}

func call_technician() -> void:
	Game.tower.sound("caution_chime", to_global(at("pa_button").origin), -8.0)
	if not tech.is_empty(): Bus.toast.emit("The technician is already on the way to %s." % tech.text, "info"); return
	var f := first_fault()
	if f.is_empty(): Bus.toast.emit("Technician: everything works down here.", "info"); return
	tech = f; tech.t = TECH_S; Bus.toast.emit("Technician: on my way to %s. About %d seconds." % [f.text, int(TECH_S)], "info")

func _mend() -> void:
	var u := b(); var f := tech; tech = {}; if u == null: return
	match f.kind:
		"breaker": u.set_breaker(f.id, true)
		"gen": u.reset_gen()
		"gen2": u.reset_gen2()
		"server": u.restart_server(f.id)
	Bus.toast.emit("Technician: %s should be back now." % f.text, "good")

# ------------------------------------------------------------------ things
func _things() -> void:
	_touch("telescope", "Look through the telescope", Vector3(0.20, 0.22, 0.62), Vector3(0, 0, -0.30), func(p: Node) -> void: if p.has_method("use_telescope"): p.use_telescope())
	_touch("museum", "Look at the first things of this airport", Vector3(1.2, 0.30, 0.5), Vector3(0, 0.02, 0), func(_p: Node) -> void: Bus.toast.emit(MUSEUM[_fact], "info"); _fact = (_fact + 1) % MUSEUM.size())

func _touch(spot: String, words: String, size: Vector3, off: Vector3, what: Callable) -> void:
	var i := Interactable.new(words); i.name = spot; var cs := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = size; cs.shape = x; cs.position = off; i.add_child(cs); i.transform = at(spot); add_child(i); i.used.connect(what)

func _process(dt: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	_wob = sin(now * 0.71) * 0.5 + sin(now * 1.93 + 1.0) * 0.3 + sin(now * 0.23) * 0.4; _gust = clampf(sin(now * 0.31) * 0.8 + sin(now * 0.83) * 0.5, 0.0, 1.0)
	if Game.state != Game.State.SHIFT: return
	for i in 3:
		if left[i] <= 0.0: continue
		left[i] -= dt * Sim.time_scale if "time_scale" in Sim else dt
		if left[i] <= 0.0: left[i] = 0.0; Game.tower.sound("caution_chime", to_global(at("timer%d" % i).origin), -6.0); Bus.toast.emit("Wake timer: %s minute%s over. The air is calm again." % [TIMERS[i][1], "" if TIMERS[i][1] == "1" else "s"], "good")
	if not tech.is_empty():
		tech.t -= dt
		if tech.t <= 0.0: _mend()
	_slow -= dt
	if _slow > 0.0: return
	_slow = 0.5; var u := b()
	if u and Sim.wx: u.hour = Sim.hour; u.cover = Sim.wx.cover; u.wet = Sim.wx.precip_rate
	if controls.has("b2_reset"): controls.b2_reset.set_lit(controls.b2_reset.get_meta("lit").call())
