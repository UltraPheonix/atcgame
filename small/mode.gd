class_name SmallMode
extends Node
## The small airport as a place to play: puts the big tower to sleep, builds the island with its tower (small/place.gd) and hands it to the player. leave() puts everything back.
## The big simulation (Sim) stands still meanwhile; only its clock and its weather follow the small airport, because sky and light listen to them.

static var it: SmallMode
var station: SmallStation
var place: SmallPlace
var talk: SmallTalk
var _slept := []                         ## [node, was visible, how it ran]
var _tower: Node3D

## seed_no 0 = a new day every time
static func open(seed_no := 0, hour := 8.0) -> SmallMode:
	if it != null: it.leave()
	var m := SmallMode.new(); m.name = "SmallMode"; Game.main.add_child(m); m._begin(seed_no if seed_no > 0 else randi() % 9000 + 1, hour); return m

func _begin(seed_no: int, hour: float) -> void:
	it = self; Game.small = self; process_mode = Node.PROCESS_MODE_PAUSABLE
	for k: String in Game.main.mods:
		if k in ["world", "player", "menu", "hud"]: continue
		var n: Node = Game.main.mods[k]; _slept.append([n, n.visible if "visible" in n else true, n.process_mode]); n.process_mode = Node.PROCESS_MODE_DISABLED; if "visible" in n: n.visible = false
	Game.staffing = {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}; Game.active_position = &"TWR"; Game.select(null)
	Game.config = Game.DEFAULT_CONFIG.duplicate(true); Game.config.merge({"title": "The small airport", "traffic": 0.0, "minutes": 0.0, "events": false, "dynamic_weather": false, "hour": hour, "staffing": Game.staffing.duplicate()}, true)
	Sim.reset(Game.config); Sim.running = false
	for a: Aircraft in Sim.aircraft.duplicate(): Bus.aircraft_removed.emit(a)
	Sim.aircraft.clear()
	station = SmallStation.new(); add_child(station); station.begin(seed_no, hour); place = SmallPlace.new(); add_child(place); place.build(station); talk = SmallTalk.new(); talk.setup(station); add_child(talk)
	_tower = Game.tower; Game.tower = place.room; _sky(); Game.player.move_to(place.room); Game.set_state(Game.State.SHIFT); place.room.switch(0, station.field.dark())

func leave() -> void:
	if it != self: return
	it = null; Game.small = null; Game.tower = _tower; Game.player.move_to(_tower)
	for s: Array in _slept: if is_instance_valid(s[0]): s[0].process_mode = s[2]; if "visible" in s[0]: s[0].visible = s[1]
	queue_free()

func _process(_d: float) -> void: _sky()
func _sky() -> void:
	var f := station.field; Sim.hour = f.t / 3600.0; var w: WeatherState = Sim.wx; if w == null: return
	w.wind_dir = f.wx.dir; w.wind_kt = f.wx.kt; if "temp_c" in w: w.temp_c = f.wx.temp
