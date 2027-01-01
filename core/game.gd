extends Node
## Session state: what screen we are on, who staffs each position, what is selected, airfield lighting.

enum State { MENU, SHIFT, PAUSED, REPORT }
var state: State = State.MENU
var config := {}
var asked := {}                  ## what the shift was started with; config may change while it runs (a start by hand gives its minutes back)
var staffing := {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"}
var active_position: StringName = &"TWR"   ## the position the player is plugged in to right now
var selected: Aircraft = null
var hovered: Aircraft = null
var main: Node = null            ## core/main.gd
var player: Node = null          ## tower/player.gd
var tower: Node = null
var world: Node = null
var lighting := {}
var free: FreePlay = null        ## the endless airport: saving, going home, days and people (core/freeplay.gd); asleep in ordinary shifts
var building: Building                 ## the tower's own power, computers and radios (systems/building.gd); a new one every shift
var small: Node = null               ## the small airport while one plays there (small/mode.gd)
var field: AirportField = null       ## the airport as a machine (field/field.gd), made by the field module

const DEFAULT_CONFIG := {
	"seed": 0, "hour": 9.0, "weather": "fair", "traffic": 0.5, "minutes": 30.0, "flow": "WEST",
	"staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "PLAYER", &"APP": "AI"},
	"events": true, "dynamic_weather": true, "tutorial": "", "title": "Free play",
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reset_lighting(); free = FreePlay.new(); add_child(free)

func reset_lighting() -> void:
	# intensities 0..5 as on a real control panel; "auto" follows daylight and visibility
	lighting = {"auto": true, "rwy": {"09R/27L": 3, "09L/27R": 3}, "als": {"09R/27L": 3, "09L/27R": 3}, "papi": {"09R/27L": 4, "09L/27R": 4}, "twy": 2, "apron": true, "beacon": true, "stopbars": true, "rabbit": true}

func set_lighting(key: String, value: Variant, sub := "") -> void:
	if sub != "": lighting[key][sub] = value
	else: lighting[key] = value
	Bus.lighting_changed.emit(lighting)

func start_shift(cfg := {}) -> void:
	config = DEFAULT_CONFIG.duplicate(true); config.merge(cfg, true)
	if config.seed == 0: config.seed = randi() % 1000000 + 1
	asked = config.duplicate(true); Days.apply(config); staffing = config.staffing.duplicate()      # a kind of day fills in weather and traffic
	for p in Airport.POSITIONS:
		if not staffing.has(p): staffing[p] = "AI"
	active_position = &"TWR"
	for p in [&"TWR", &"GND", &"DEL", &"APP"]:
		if staffing[p] == "PLAYER": active_position = p; break
	select(null); hovered = null; reset_lighting()
	Sim.reset(config)
	set_state(State.SHIFT)
	Bus.staffing_changed.emit(); Bus.active_position_changed.emit(active_position); Bus.lighting_changed.emit(lighting)
	Bus.shift_started.emit(config)
	if config.get("cold_start", false) and Startup.it != null and Startup.it.quiet(): # the shift does not run out while the tower is still dark
		Sim.cfg.minutes = 0.0; Startup.it.opened.connect(func(): Sim.cfg.minutes = config.minutes)

func end_shift() -> void:
	if state != State.SHIFT and state != State.PAUSED: return
	if small != null: to_menu(); return
	if DayCurve.on(config) and not Sim.crashed: set_paused(true); free.going_home.emit(); return       # endless play has no end: every "End shift" button is the way to the coat hook
	Sim.running = false
	set_state(State.REPORT)
	Bus.shift_ended.emit(Sim.report())

func to_menu() -> void:
	if small != null: small.leave()
	else: free.save_now()
	select(null); hovered = null; Sim.running = false; Radio.stop_all(); set_state(State.MENU)

func set_paused(p: bool) -> void:
	if p and state == State.SHIFT: Sim.running = false; set_state(State.PAUSED)
	elif not p and state == State.PAUSED: Sim.running = small == null; set_state(State.SHIFT)

func set_state(s: State) -> void:
	state = s; Bus.game_state_changed.emit(s)

func select(ac: Aircraft) -> void:
	if ac == selected: return
	selected = ac; Bus.selection_changed.emit(ac)

func is_player(pos: StringName) -> bool:
	return staffing.get(pos, "AI") == "PLAYER"

## Take over a position from the AI, or hand it back. At least the active position stays with the player.
func set_staffing(pos: StringName, who: String) -> void:
	if staffing.get(pos) == who: return
	staffing[pos] = who; Bus.staffing_changed.emit()

func set_active_position(pos: StringName) -> void:
	if active_position == pos: return
	active_position = pos; Bus.active_position_changed.emit(pos)
