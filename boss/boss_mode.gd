class_name BossMode
extends Node
## Module of core/main.gd: makes the brain of boss mode when a game starts with {"boss": true}, steps it with simulated time, and gives the older simulations their own will back afterwards.
## With boss mode off this node does nothing at all.

static var brain: BossBrain = null
static var it: BossMode = null

var _t := 0.0

func _ready() -> void:
	it = self; Bus.shift_started.connect(_started); Bus.shift_ended.connect(func(_r): stop()); Bus.game_state_changed.connect(func(s): if s == Game.State.MENU: stop()); set_process(brain != null)
func _exit_tree() -> void: stop(); if it == self: it = null
func _started(cfg: Dictionary) -> void:
	stop(); if not cfg.get("boss", false): return
	brain = BossBrain.new(cfg); _t = Sim.time; set_process(true)
static func stop() -> void:
	if brain != null: brain.release(); brain = null
	if is_instance_valid(it): it.set_process(false)
func _process(_d: float) -> void: advance()
func advance() -> void:
	if brain == null or Game.state != Game.State.SHIFT: return
	var d := Sim.time - _t; _t = Sim.time; if d > 0.0: brain.step(d)

## What a shift needs to be one for the boss: nobody else plays a desk, and it does not end
static func config(cfg := {}) -> Dictionary:
	return {"boss": true, "boss_level": "normal", "hour": 16.5, "weather": "fair", "traffic": 0.7, "minutes": 0.0, "events": false, "title": "Boss mode", "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}.merged(cfg, true)
## For pictures and tests: starts, lets some time pass without anybody watching, and returns the brain
static func demo(seconds := 1500.0, cfg := {}) -> BossBrain:
	Game.start_shift(config(cfg)); var mods: Dictionary = Game.main.get("mods") if Game.main != null else {}; var sys: TowerSystems = mods.get("systems"); var air := AirportSystems.it
	if brain == null: brain = BossBrain.new(Game.config)
	for i in int(seconds * 10.0):
		Sim.step(0.1); if sys != null: sys.advance(0.1)
		if air != null: air.advance(0.1)
		brain.step(0.1)
	if is_instance_valid(it): it._t = Sim.time
	return brain
