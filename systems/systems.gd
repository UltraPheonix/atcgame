class_name TowerSystems
extends Node3D
## Makes the tower react: runs the simulation in systems/building.gd and turns its state into dark rooms, dead screens, silent radios,
## unlit runways, fogged windows and sound. Loaded by core/main.gd after the tower. Children use the tower's own coordinates.
##
##   Game.building            the simulation: a new one every shift, stepped with simulated time (10 steps a second)
##   trouble.trigger(kind)    "power_cut" | "power_cut_gen_fails" | "server_hang" | "radar_down" | "radio_down" | "cooling_fails" | "breaker_trips" | "brownout", and
##                            everything that can happen in the machine rooms (systems/machines/book.gd says what each means and what to do)
##   advice(alarm_id)         one plain sentence: what is wrong and where to go. For the alarm windows and the messages.
##   advance(seconds)         simulated time by hand (tests, scripts); frame(delta) does the visible part
##   place(name)              where a machine stands, tower coordinates. A room scene may move them: set_place(name, position)
##   move_shades(0..1)        all sun shades together, needs the "Sun shades" breaker. False when there is no power
##   room                     the equipment room and all panels (systems/room/room.gd), added by itself
##   cooling_runs()
##   startup                  switching everything on by hand: cfg.cold_start, station console, isolator (systems/startup/startup.gd)
##   power(name)              0..1 brightness of a supply right now: "cab" | "radar" | "lamps" | "roof" | "leds" | "sockets"

signal rebuilt(building)                ## a new Building has taken the place of the old one

const STEP := 0.1                       ## simulated s
const STAFF_REACTS := 6.0               ## s until a colleague switches to the standby radio
const STAFF_RETURNS := 30.0
const PLACES := {        ## where sounds come from; the middle of each machine. The room corrects them (set_place)
	"main": Vector3(-0.8, 46.7, 4.6), "transfer": Vector3(-0.2, 46.6, 4.6), "board": Vector3(1.27, 47.0, 4.5), "ups": Vector3(2.25, 46.1, 4.6), "rack_a": Vector3(-0.72, 46.6, 6.5), "rack_b": Vector3(-0.1, 46.6, 6.5),
	"radio": Vector3(0.52, 46.6, 6.5), "cooling": Vector3(1.42, 46.6, 6.5), "gen_panel": Vector3(-2.0, 46.9, 4.6), "gen": Vector3(-4.2, 46.2, 5.4), "alarm": Vector3(5.09, 50.85, -4.35), "vent": Vector3(0.0, 53.5, 0.6), "lights": Vector3(0.0, 53.4, -1.0),
}
const ADVICE := {
	"mains": "The electricity has failed. The batteries keep the computers running while the generator starts.",
	"gen_fail": "The generator did not start. Press Reset on its panel in the equipment room downstairs.",
	"gen_on": "The generator is carrying the airfield lights and the radios. Nothing to do.",
	"battery": "The computers are running on battery. Bring back the power before it is empty.",
	"battery_low": "The battery is almost empty. Start the generator, or switch off rack B to save power.",
	"fuel": "The generator is running out of fuel.",
	"rack_hot": "The equipment room is too hot. Press Reset on the cooling unit downstairs, or switch it off and on again.",
	"breaker": "A breaker has tripped. Find the one with the orange flag downstairs, push it off, then on.",
	"server": "A computer has stopped. Find the red light on the racks downstairs and hold its button to restart it.",
	"radio": "The main radio is down. Switch your desk to the standby radio.",
	"runway_lights": "Runway lights are off. Pilots on approach may go around.",
	"network": "The network is down, so no screen gets its data. Restart Network A or B in the racks downstairs.",
	"fire": "Smoke has been detected. Look for the fire, then call the fire crew.", "door": "The catwalk door is open.",
}

var b: Building
var screens: SysScreens
var lights: SysLights
var field: SysAirfield
var windows: SysWindows
var sounds: SysSounds
var trouble: SystemTrouble
var works: TowerWorks                   ## the machine rooms on level 10 and in the basement, new every shift (systems/machines/works.gd)
var machines: Node3D                    ## their boards and models (systems/machines/machines.gd), null until the lower floors exist
var startup: Startup                    ## the station console, new every shift
var boards: Node3D                      ## its switches and lamps (systems/startup/boards.gd)
var room: Node3D                        ## the equipment room with all its switches, null when it is missing
var volts := 1.0                        ## 1 = normal mains or generator voltage, lower while it sags
var cost_ms := 0.0                      ## smoothed cost of one frame
var _places := PLACES.duplicate()
var _left := 0.0
var _sim_t := 0.0
var _poll := 0.0
var _dirty := true
var _told := {}                         ## alarm id -> simulated time of the last message
var _staff := {}                        ## position -> {t, back}: colleagues who changed radios
var _lost := {}                         ## runway pair -> s without edge lights
var _slow := 0.0
var _fogged := 0.0
var _no_batteries := false

func _ready() -> void:
	name = "Systems"
	if Game.tower != null: transform = Game.tower.global_transform
	screens = SysScreens.new(self); field = SysAirfield.new(self); trouble = SystemTrouble.new(self)
	lights = SysLights.new(); lights.setup(self); add_child(lights)
	windows = SysWindows.new(); windows.setup(self); add_child(windows)
	if Game.tower != null and Game.tower.has_method("belongs"): Game.tower.belongs(windows, "cab")
	sounds = SysSounds.new(); sounds.setup(self); add_child(sounds)
	Bus.shift_started.connect(rebuild)
	Bus.thunder.connect(func(p): if Game.state == Game.State.SHIFT: trouble.on_thunder(p))
	Bus.game_state_changed.connect(func(s): if s == Game.State.MENU: rebuild({}))
	rebuild(Game.config)
	_room.call_deferred()

## The equipment room and every switch panel (systems/room/). The tower still works without it, only by console and screens.
func _room() -> void:
	if Game.tower == null or not ResourceLoader.exists("res://systems/room/room.gd") or (Game.main != null and Game.main.get("args") is Dictionary and Game.main.args.has("noroom")): return
	var k: GDScript = load("res://systems/room/room.gd")
	if k == null or not k.can_instantiate(): push_warning("The equipment room could not be loaded"); return
	room = k.new().setup(b, Game.tower, self); add_child(room)
	for pos in Airport.POSITIONS: _radio_box("volume_" + String(pos).to_lower(), null); _radio_box("speaker_" + String(pos).to_lower(), null)
	room.state_changed.connect(_radio_box)
	if ResourceLoader.exists("res://systems/startup/places.gd"): boards = load("res://systems/startup/boards.gd").new().setup(self, room); add_child(boards)

## The volume knob and the headset or loudspeaker switch of a desk.
func _radio_box(key: String, _v: Variant) -> void:
	var pos := StringName(key.get_slice("_", 1).to_upper()); if not pos in Airport.POSITIONS or not room.state.has(key): return
	if key.begins_with("volume_"): Radio.set_volume(pos, float(room.state[key]))
	elif key.begins_with("speaker_"): Radio.set_loudspeaker(pos, bool(room.state[key]), room.panels["radio_" + String(pos).to_lower()].global_position)

func _exit_tree() -> void:
	field.release()
	if Game.building == b: Game.building = null
	if Startup.it == startup: Startup.it = null
	Radio.console = Callable()
	if works != null: works.release(); works = null

# ------------------------------------------------------------------ a fresh tower for every shift
func rebuild(cfg := {}) -> void:
	if b != null: b.changed.disconnect(_on_changed); b.sound.disconnect(_on_sound)
	b = Building.new(); Game.building = b
	var wx: WeatherState = Sim.wx
	if wx != null:
		_weather(); b.solar_kw = b.sun_kw(); var damp: bool = b.damp > 0.70 or not wx.precip in ["", "none"]
		b.set_knob("glass_heat", damp)              # the crew before you left things in order
	_equip(cfg.get("machine", {}))
	b.step(0.01); b.mains_volts = 400.0 if b.mains else 0.0; b.alarms.clear(); b.silenced = false
	if works != null: works.changed.disconnect(_on_works); works.sound.disconnect(_works_sound); works.release()
	startup = Startup.new(b, cfg, self); Radio.console = startup.radio_fault; startup.changed.connect(_on_startup)
	works = TowerWorks.new(b, startup, self, int(cfg.get("seed", 1))); works.no_generator = cfg.get("machine", {}).get("generator", "auto") == "none"
	works.changed.connect(_on_works); works.sound.connect(_works_sound)
	b.changed.connect(_on_changed); b.sound.connect(_on_sound)
	_left = 0.0; _sim_t = Sim.time; _told.clear(); _speak.clear(); _staff.clear(); _lost.clear(); _slow = 0.0; _fogged = 0.0; volts = 1.0
	trouble.reset(cfg)
	for part in [screens, lights, field, windows, sounds]: part.reset()
	_dirty = true; refresh(); rebuilt.emit(b)
	if startup.quiet(): screens.all_now()
	if Game.main != null and Game.main.get("args") is Dictionary and Game.main.args.has("trouble") and Game.state == Game.State.SHIFT: _from_args.call_deferred(Game.main.args)

## Pictures and trials: --trouble=power_cut (or "none") --trouble_s=3 (seconds later) --knobs=wipers:2,glass_heat:0 --off=lamps,desk_gnd --fog=1
func _from_args(a: Dictionary) -> void:
	for k in str(a.get("knobs", "")).split(",", false): b.set_knob(k.get_slice(":", 0), k.get_slice(":", 1) if k.begins_with("emer") else float(k.get_slice(":", 1)))
	for c in str(a.get("off", "")).split(",", false): b.set_breaker(c, false)
	if a.trouble != "none": trouble.trigger(a.trouble)
	advance(float(a.get("trouble_s", 3.0))); if a.has("fog"): b.fog_glass = float(a.fog); windows.step(0.0); windows._drip = 400.0
	for i in 40: frame(0.5)

## Career: what this airport can afford (career/equipment.gd machine()).
func _equip(m: Dictionary) -> void:
	_no_batteries = false
	if m.is_empty(): return
	if m.get("generator", "auto") != "auto": b.gen_mode = "OFF"
	if m.get("generator", "auto") == "none": b.fuel = 0.0
	_no_batteries = not m.get("batteries", true); if _no_batteries: b.ups_kwh = 0.0      # the clean board hangs straight on the essential one
	if not m.get("standby_radio", true): b.faults["radio_stby"] = true
	if not m.get("spare_servers", true):
		for id in ["net_b", "radar_b", "flight_b", "voice_b"]: b.server_switch[id] = false; b.servers[id] = {"state": Building.Srv.OFF, "t": 0.0}

func _weather() -> void:
	var wx: WeatherState = Sim.wx
	if wx == null: return
	b.outside_temp = wx.temp_c; b.hour = Sim.hour; b.cover = wx.cover; b.wet = wx.wetness
	if Sim.cfg.get("endless", false): b.sunrise = Almanac.sunrise(Sim.day_no); b.sunset = Almanac.sunset(Sim.day_no); b.sun_high = clampf(sin(deg_to_rad(Almanac.sun_alt(Sim.day_no, Almanac.SOLAR_NOON))) / 0.62, 0.4, 1.4)
	b.damp = clampf(exp(17.27 * wx.dew_c / (237.7 + wx.dew_c) - 17.27 * wx.temp_c / (237.7 + wx.temp_c)), 0.0, 1.0)

# ------------------------------------------------------------------ time
func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec(); var d := Sim.time - _sim_t; _sim_t = Sim.time
	if d > 0.0 and Game.state == Game.State.SHIFT: advance(d)
	frame(delta)
	cost_ms = lerpf(cost_ms, (Time.get_ticks_usec() - t0) / 1000.0, 0.02)

func advance(seconds: float) -> void:
	_left += seconds
	while _left >= STEP - 0.0001:
		var s := STEP if _left < 5.0 else 0.25
		_left -= s; _step(s)
		for k in _speak.keys(): _messages(k)                             # only now it is certain which alarms are over
		_speak.clear()
		trouble.step(s)
		var v := b.supply_volts()
		volts = clampf(inverse_lerp(235.0, 384.0, v), 0.0, 1.0)
		windows.step(s); _slow += s
		if _slow >= 1.0: _once_a_second(_slow); _slow = 0.0

## One step of the simulation, with the two things it does not know: an airport without batteries and the switch on the cooling unit.
func _step(s: float) -> void:
	var off: bool = b.knobs.get("cooling_on", true) == false and not b.faults.has("cooling")
	if off: b.faults["cooling"] = true
	works.step(s); b.step(s); startup.step(s)
	if off: b.faults.erase("cooling")
	if _no_batteries: b.ups_kwh = 0.0

func cooling_runs() -> bool: return b.live("cooling") and not b.faults.has("cooling") and b.knobs.get("cooling_on", true) != false

## Everything that can be seen or heard, in real time.
var _late := 0.0                         ## s since the lamps were looked at
var _n := 0
func frame(delta: float) -> void:
	_poll -= delta
	if _dirty or _poll <= 0.0: refresh()
	_late += delta; _n += 1
	if not lights.still or _n % 6 == 0: lights.tick(_late if lights.still else delta); _late = 0.0
	screens.tick(delta); field.tick(delta); windows.tick(delta); sounds.tick(delta)

func refresh() -> void:
	if _dirty: screens.refresh()
	_dirty = false; _poll = 0.5
	lights.refresh(); field.refresh(); sounds.refresh()

var _speak := {}                         ## alarms that changed: "" = any of them, or the one to look at

func _on_changed(what: String) -> void:
	_dirty = true
	if what == "alarm": _speak[""] = true
	elif what in ["breaker", "server"]: _speak[what] = true      # a second one, while the alarm for the first is still up

func _on_works(_what: String) -> void: _dirty = true

## The boards changed something: screens, scopes and lights look again.
func _on_startup(what: String) -> void:
	if not what.begins_with("sound:"): _dirty = true

## The machine rooms make their own noise (systems/machines/fx.gd). Without them the old catalogue does what it can.
func _works_sound(n: String, where: String) -> void: if not is_instance_valid(machines): _on_sound(n, where)

func _on_sound(n: String, where: String) -> void:
	sounds.event(n, where)
	if n == "relay_big": screens.flicker(0.55, 0.28); lights.dip(0.35, 0.25)
	elif n == "power_down": lights.dip(0.8, 0.12)

func _once_a_second(dt: float) -> void:
	_weather(); _desks(dt); _pilots(dt); _glass(dt)

# ------------------------------------------------------------------ words
static func advice(alarm_id: String) -> String: return ADVICE.get(alarm_id, "")

func _messages(only := "") -> void:
	if Game.state != Game.State.SHIFT or startup.quiet(): return
	for id in b.alarms:
		if only != "" and id != only: continue
		var news := _failed(id).filter(func(x): return Sim.time - float(_told.get("%s %s" % [id, x], -999.0)) >= 240.0)
		if _told.has(id) and Sim.time - _told[id] < 240.0 and news.is_empty(): continue
		_told[id] = Sim.time; for x in news: _told["%s %s" % [id, x]] = Sim.time
		if b.alarms[id].level == "info" or id == "battery": continue
		if id == "radio" and not b.board.ESS: continue          # part of the power cut, already announced
		if id == "runway_lights" and not b.board.ESS: continue
		if id == "rack_hot" and _told.has("hot") and cooling_runs(): continue      # it has been put right and only has to cool down
		if id == "rack_hot": _told.hot = Sim.time
		say(_words(id, news), "warn")

## The breakers or computers behind one of the two alarms that can stand for several.
func _failed(id: String) -> Array:
	if id == "breaker": return b.breakers.keys().filter(func(c): return b.breakers[c] == "tripped")
	return Building.SERVERS.keys().filter(func(s): return b.servers[s].state == Building.Srv.FAULT) if id == "server" else []

func _words(id: String, news := []) -> String:
	if id == "mains":
		if b.gen_mode == "OFF" and works != null and works.no_generator: return "The electricity has failed. This airport has no large generator: turn generator 2 to Run, on power board 2 in the radar room."
		if b.gen_mode == "OFF": return "The electricity has failed and the generator is switched off. Turn its key to RUN, in the equipment room downstairs."
		if b.transfer == "MAINS": return "The electricity has failed, and the change-over switch stands on Mains: no generator can help. Turn it to Auto, in the equipment room downstairs."
		return ADVICE.mains
	if id == "gen_fail":
		var t: String = ADVICE.gen_fail if b.fuel > 0.0 else "The generator did not start: its tank is empty. Turn generator 2 to Run, on power board 2 in the radar room."
		return t + (" The standby radio at your desk lives on the batteries." if not b.board.ESS and b.live("radio_stby") else "")
	if id == "server":
		for s in (news if not news.is_empty() else Building.SERVERS.keys()):
			var c: String = Building.SERVERS[s][1]; var rack: String = "r" + String(Building.CIRCUITS[c][0]).substr(1)
			if b.servers[s].state == Building.Srv.FAULT and c == "rack_c": return "%s has stopped. Type \"restart %s\" on the Systems desk, or hold its button on %s in the server hall, level 10." % [Building.SERVERS[s][0], s.replace("_", " "), rack]
			if b.servers[s].state == Building.Srv.FAULT: return "%s has stopped. Hold its button on %s downstairs to restart it." % [Building.SERVERS[s][0], rack]
			if b.servers[s].state == Building.Srv.HOT: return "The computers switched themselves off because they are too hot. Get the cooling going again, downstairs."
	if id == "breaker":
		for c in (news if not news.is_empty() else b.breakers.keys()):
			if b.breakers[c] == "tripped": return "The breaker \"%s\" has tripped. Push it off, then on, in the equipment room downstairs." % Building.CIRCUITS[c][0]
	if id == "radio" and b.faults.has("radio_main") and b.radio_sel.values().all(func(v): return v == "STANDBY"): return "The main radio has failed. Every desk is already on standby."
	if works != null and works.words(id) != "" and works.find(id).alarm: return works.words(id)
	return ADVICE.get(id, b.alarms[id].text)

func say(text: String, kind := "info") -> void:
	if Game.state == Game.State.SHIFT: Bus.toast.emit(text, kind)

# ------------------------------------------------------------------ people
## Colleagues look after their own desk: they change to the standby radio by themselves and back when the main one is well again.
func _desks(dt: float) -> void:
	for pos in Airport.POSITIONS:
		if Game.is_player(pos): _staff.erase(pos); continue
		var now: String = b.radio_sel[pos]; var other := "STANDBY" if now == "MAIN" else "MAIN"
		var st: Dictionary = _staff.get(pos, {"t": 0.0, "back": false}); _staff[pos] = st
		if radio_works(now, pos) and not (now == "STANDBY" and st.back and radio_works("MAIN", pos)): st.t = 0.0; continue
		if not radio_works(other, pos): st.t = 0.0; continue
		st.t += dt
		if st.t >= (STAFF_RETURNS if radio_works(now, pos) else STAFF_REACTS): st.back = other == "STANDBY"; st.t = 0.0; b.set_radio(pos, other)

func radio_works(which: String, pos := &"") -> bool:
	var c := "radio_main" if which == "MAIN" else "radio_stby"
	return b.live(c) and not b.faults.has(c) and (which == "STANDBY" or b.server_for("voice") != "" and b.links.radio and not b.blocked.has(pos))

## Close to the ground at night a pilot who loses the runway lights does not wait. Nobody is blamed for it (tag event_go_around).
func _pilots(dt: float) -> void:
	for pair in ["09L/27R", "09R/27L"]:
		if b.airfield_light(pair): _lost.erase(pair); continue
		_lost[pair] = _lost.get(pair, 0.0) + dt
		if _lost[pair] < 5.0 or not (field.night() > 0.5 or Sim.wx.vis_sm < 2.0): continue
		for ac in Sim.aircraft:
			if ac.phase != Aircraft.Phase.FINAL or ac.tags.has("event_go_around") or ac.pos.y > 230.0 or ac.pos.y < 12.0: continue
			if Airport.RWY.get(ac.approach_runway, {}).get("pair", "") != pair or Sim.state_of(ac) == null: continue
			ac.tags.event_go_around = true; Sim.flight.go_around(ac, Sim.state_of(ac), "the runway lights went out")

## Fogged windows come with one hint; if nobody does anything, a colleague finds the switch.
func _glass(dt: float) -> void:
	if b.fog_glass < 0.3 or b.knobs.glass_heat: _fogged = 0.0; return
	if _fogged == 0.0: say("The windows are fogging up. The window heating clears them." if b.live("glass_heat") else "The windows are fogging up, and the window heating has no electricity.", "info")
	_fogged += dt
	if _fogged > 240.0 and b.live("glass_heat"): b.set_knob("glass_heat", true); say("A colleague has switched on the window heating.", "info")

# ------------------------------------------------------------------ for the room and its switches
func place(n: String) -> Vector3: return _places.get(n, PLACES.main)
func set_place(n: String, at: Vector3) -> void: _places[n] = at; sounds.moved(n)
func power(n: String) -> float: return lights.shown(n)

func move_shades(amount: float) -> bool:
	if not b.live("blinds") or Game.tower == null: return false
	for i in 8: Game.tower.set_blind(i, amount)
	return true
