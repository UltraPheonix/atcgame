class_name SmallMode
extends Node
## The small airport as a place to play: puts the big tower to sleep, builds the island with its tower (small/place.gd) and hands it to the player. leave() puts everything back.
## The big simulation (Sim) stands still meanwhile; only its clock and its weather follow the small airport, because sky and light listen to them.

static var it: SmallMode
var station: SmallStation
var place: SmallPlace
var talk: SmallTalk
var night: SmallNight
var guide: SmallFirstDay                 ## Vera on the phone, on the first day
var _sure := -99.0                        ## when he was told that planes are still to come
var _slept := []                         ## [node, was visible, how it ran]
var _tower: Node3D

## seed_no 0 = a new day every time
static func open(seed_no := 0, hour := 8.0) -> SmallMode:
	if it != null: it.leave()
	var m := SmallMode.new(); m.name = "SmallMode"; Game.main.add_child(m); m._begin(seed_no if seed_no > 0 else randi() % 9000 + 1, hour); return m

## The company: go on where the file says, or start it. Returns null when there is a file that cannot be read.
static func company(fresh: bool, seed_no := 0, dir := SmallStation.DIR) -> SmallMode:
	if it != null: it.leave()
	var m := SmallMode.new(); m.name = "SmallMode"; Game.main.add_child(m); m._dir = dir; m._begin(seed_no, 7.0, 1 if fresh else 2); return m if it == m else null
var _dir := SmallStation.DIR
## Free play: the island without money, with a file of its own. company(false, 0, SmallStation.FREE) goes on with it.
static func play(o := {}, seed_no := 0, dir := SmallStation.FREE) -> SmallMode:
	if it != null: it.leave()
	var m := SmallMode.new(); m.name = "SmallMode"; Game.main.add_child(m); m._dir = dir; m._wish = o; m._begin(seed_no, 7.0, 3); return m
var _wish := {}

## what: 0 one shift, 1 a new company, 2 the company (or the free play) in the file, 3 free play from the start
func _begin(seed_no: int, hour: float, what := 0) -> void:
	station = SmallStation.new(); add_child(station)
	if what == 0: station.begin(seed_no, hour)
	elif what == 1: station.found(seed_no, _dir)
	elif what == 3: station.open_free(_wish, seed_no, _dir)
	elif not station.go_on(_dir): station.queue_free(); queue_free(); return
	it = self; Game.small = self; process_mode = Node.PROCESS_MODE_PAUSABLE; hour = station.field.t / 3600.0
	for k: String in Game.main.mods:
		if k in ["world", "player", "menu", "hud"]: continue
		var n: Node = Game.main.mods[k]; _slept.append([n, n.visible if "visible" in n else true, n.process_mode]); n.process_mode = Node.PROCESS_MODE_DISABLED; if "visible" in n: n.visible = false
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}; Game.active_position = &"TWR"; Game.select(null)
	Game.config = Game.DEFAULT_CONFIG.duplicate(true); Game.config.merge({"title": "The small airport", "traffic": 0.0, "minutes": 0.0, "events": false, "dynamic_weather": false, "hour": hour, "weather": station.sky, "staffing": Game.staffing.duplicate()}, true)
	Sim.reset(Game.config); Sim.running = false
	for a: Aircraft in Sim.aircraft.duplicate(): Bus.aircraft_removed.emit(a)
	Sim.aircraft.clear()
	place = SmallPlace.new(); add_child(place); place.build(station); talk = SmallTalk.new(); talk.setup(station); add_child(talk)
	_tower = Game.tower; Game.tower = place.room; _sky(); Game.player.move_to(place.room); Game.set_state(Game.State.SHIFT); place.room.switch(0, station.field.lamps or (what == 0 or what == 3) and station.field.dark())
	station.new_day.connect(func(_n: int) -> void: _morning())
	if station.days and not station.carefree and station.co.s.day == 1: guide = SmallFirstDay.new(); guide.setup(self); add_child(guide)

func leave() -> void:
	if it != self: return
	station.store(); it = null; Game.small = null; Game.tower = _tower; Game.player.move_to(_tower)
	for s: Array in _slept: if is_instance_valid(s[0]): s[0].process_mode = s[2]; if "visible" in s[0]: s[0].visible = s[1]
	queue_free()

func _process(_d: float) -> void: if it == self: _sky()      # not once more when the big airport has begun already
func _notification(w: int) -> void: if w == NOTIFICATION_WM_CLOSE_REQUEST and station != null: station.store()

# ------------------------------------------------------------------ the bed
func bed_words() -> String: return "Sit on the bed" if not station.days else "Sleep until tomorrow"
func lie_down() -> void:
	if night != null and is_instance_valid(night): return
	if not station.days: Bus.toast.emit("This is a single shift. There is no tomorrow.", "info"); return
	var why := station.why_awake(); if why != "": Bus.toast.emit(why, "info"); return
	var n := station.still_to_come(); var now := Time.get_ticks_msec() / 1000.0
	if n > 0 and now - _sure > 12.0: _sure = now; Bus.toast.emit("%d plane%s still want%s to come today. Lie down again if they shall go somewhere else." % [n, "" if n == 1 else "s", "s" if n == 1 else ""], "info"); return
	_sure = -99.0; Audio.play_ui("click"); night = SmallNight.new().begin(station); Game.main.add_child(night); night.woke.connect(_woke)
## He has chosen to work at the big airport tomorrow: the evening boat takes him over while he sleeps (career/firm.gd does the same the other way round)
func _sail() -> void:
	var co: Node = station.co; var dir: String = co.save_dir; leave(); Places.swap(co, "bay"); co.s["tomorrow"] = ""; co.save(); Firm.by_boat = true; var r := Firm.go_on(dir, Firm.FILE if dir == Firm.DIR else Firm.bay_file(dir))
	if r != "": Bus.toast.emit(r, "warn"); Game.to_menu()
	elif Firm.live(): Firm.it.wake()
	else: Firm.by_boat = false
func _woke() -> void:
	if station.days and station.co.s.tomorrow == "bay": _sail(); return
	Audio.play_at("sys_alarm", place.room.node.clock_h.global_position)
## A new sky, and what was built overnight stands there.
func _morning() -> void:
	Sim.wx.preset = station.sky; for k: String in WeatherState.PRESETS[station.sky]: Sim.wx.set(k, WeatherState.PRESETS[station.sky][k])
	if Sim.wx.precip == "none" or station.sky != "rain": Sim.wx.precip = "none"; Sim.wx.precip_rate = 0.0; Sim.wx.wetness = 0.0; Sim.wx.gust_kt = 0.0
	if guide != null and is_instance_valid(guide): guide.queue_free(); guide = null
	place.room.switch(0, false); place.grown(); _sky()
func _sky() -> void:
	var f := station.field; Sim.hour = f.t / 3600.0; var w: WeatherState = Sim.wx; if w == null: return
	w.wind_dir = f.wx.dir; w.wind_kt = f.wx.kt; if "temp_c" in w: w.temp_c = f.wx.temp
	if station.days: w.vis_sm = f.wx.vis
