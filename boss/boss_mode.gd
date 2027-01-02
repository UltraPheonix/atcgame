class_name BossMode
extends Node
## Module of core/main.gd: makes the brain of boss mode when a game starts with {"boss": true}, steps it with simulated time, and gives the older simulations their own will back afterwards.
## With boss mode off this node does nothing at all.

static var brain: BossBrain = null
static var it: BossMode = null

var _t := 0.0
var _open_s := 0.0                         ## s since the desk was opened

func _ready() -> void:
	it = self; Bus.shift_started.connect(_started); Bus.shift_ended.connect(func(_r): stop()); Bus.game_state_changed.connect(func(s): if s == Game.State.MENU: stop()); set_process(brain != null)
func _exit_tree() -> void: stop(); if it == self: it = null
func _started(cfg: Dictionary) -> void:
	stop(); if not cfg.get("boss", false): return
	_make(cfg)
func _make(cfg: Dictionary) -> void:
	brain = BossBrain.new(cfg); _t = Sim.time; _open_s = 0.0; set_process(true); BossTakeover.reset(); var old: Dictionary = Game.free.boss if Game.free != null and Game.free.active() else {}
	if not old.is_empty(): BossMemory.into(brain, old, float(old.get("away", 0.0))); Game.free.boss = {}
	if DayCurve.on(cfg): _sit.call_deferred()
	BossAround.begin(brain)
static func stop() -> void:
	BossAround.end()
	if brain != null: brain.release(); brain = null
	BossTakeover.reset()
	if is_instance_valid(it): it.set_process(false)
func _process(d: float) -> void:
	advance(); _open_s += d; if _open_s > 1.5: BossOps.read_ahead()      # when the desk stands and the picture runs
func advance() -> void:
	if brain == null or Game.state != Game.State.SHIFT: return
	var d := Sim.time - _t; _t = Sim.time; if d > 0.0: brain.step(d); BossTakeover.tick(d)

# ================================================================== the endless game: its own airport, kept by core/freeplay.gd in its own file
const PATH := "user://boss_shift.json"
const LEVELS := {"easy": ["Quiet", "Two or three things at once. Grace tells you what she would do first."], "normal": ["Normal", "Three to five at once, and a minute to breathe between the waves."], "hard": ["Hard", "Five to eight at once. You will not save everything."]}

## "Open the desk" on the page of the menu. setup as in FreePlay.open, with {level, first}
static func open(setup: Dictionary) -> void:
	var s := setup.duplicate(true); s.file = PATH; s.boss = str(setup.get("level", "normal")); s.boss_first = bool(setup.get("first", false)); s.staffing = {}; s.events = false; Game.free.boss = {}; Game.free.open(s)
## "" or why it cannot be continued
static func resume() -> String: return Game.free.resume(PATH)
static func saved() -> Dictionary: return Game.free.saved(PATH)
## Is the airport of today one with a boss desk that works?
static func mine() -> bool: return Game.free != null and (Game.free.file == PATH or Firm.live())

## Somebody sits down at the desk in an ordinary free game: from now on they report to him. What he worked on before goes to the others.
func begin_here() -> void:
	if brain != null or not Game.free.active(): return
	for p in Airport.POSITIONS: if Game.is_player(p): Game.set_staffing(p, "AI")
	var first := not bool(Settings.get_v("boss/taught")); Game.free.setup.boss = "normal" if first else str(Settings.get_v("boss/level")); Game.free.setup.boss_first = first; for c: Dictionary in [Game.config, Sim.cfg]: c.merge(Game.free.boss_config(), true)
	Game.free.boss = {}; _make(Game.config); Bus.toast.emit("This is the desk of the boss. From now on everybody reports to you." if first else "They report to you now.", "info")
## He hands the desk to Grace and is a visitor again (only in the free game that began without a boss)
func leave() -> void:
	if brain == null: return
	brain.say("liaison", "I take the desk. Go and look out of the window.", "phone"); _give_back(); stop(); Game.free.setup.boss = ""; Game.free.boss = {}
	var ev: bool = Game.free.setup.events; for c: Dictionary in [Game.config, Sim.cfg]: c.boss = false; c.events = ev
	var sys: TowerSystems = Game.main.mods.get("systems") if Game.main != null else null; var air := AirportSystems.it      # the airport has its own troubles again
	if sys != null: sys.trouble.enabled = ev
	if air != null: air.hazards = ev; air.trouble.enabled = ev
	if Sim.events != null: Sim.events.enabled = ev
	Game.free._mend_later(); Game.free.save_now()
## What is open is settled by the others, without a bill and without an ending: nothing stays closed, dark or broken because he has left
func _give_back() -> void:
	for i: Dictionary in brain.incidents.list.duplicate(): brain.incidents.real.mend(i, 0); brain.incidents.real.close(i)
	for d: Dictionary in brain.upkeep.debts.duplicate(): brain.upkeep._mend(d)
	for p: String in brain.runways.until.keys(): brain.w.open_runway(p, "boss")
	for s: String in brain.gates.closed_until.keys(): brain.w.close_stand(s, "")
	for t: Dictionary in brain.gates._tows: brain.w.close_stand(t.stand, "")

## At the start he sits at the desk already
func _sit() -> void:
	var p: Node = Game.player; if Firm.by_boat or not is_instance_valid(p) or not is_instance_valid(Game.tower) or not Game.tower.chairs.has(&"BOSS") or not mine(): return
	for k in 4: await get_tree().process_frame
	if brain == null or not is_instance_valid(p) or p.seated != null: return
	p.go_to_position(&"BOSS")
	for k in 90:
		await get_tree().process_frame
		if not is_instance_valid(p) or brain == null: return
		if not p._gliding: break
	if p.seated == null: p.sit(Game.tower.chairs[&"BOSS"])
var _sat := 0.0
## In a free game: whoever sits in this chair for a moment is the boss
func watch(dt: float) -> void:
	var p: Node = Game.player; var here: bool = brain == null and Game.state == Game.State.SHIFT and Game.free != null and Game.free.active() and is_instance_valid(p) and p.seated != null and p.seated.pos_id == &"BOSS"
	_sat = _sat + dt if here else 0.0; if _sat > 1.2: _sat = 0.0; begin_here()
func _physics_process(dt: float) -> void: if brain == null: watch(dt)

## What a shift needs to be one for the boss: nobody else plays a desk, and it does not end
static func config(cfg := {}) -> Dictionary:
	return {"boss": true, "boss_level": "normal", "hour": 16.5, "weather": "fair", "traffic": 0.7, "minutes": 0.0, "events": false, "title": "Boss mode", "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}}.merged(cfg, true)
## For pictures and tests: starts, lets some time pass without anybody watching, and returns the brain
static func demo(seconds := 1500.0, cfg := {}) -> BossBrain:
	Game.start_shift(config(cfg)); var mods: Dictionary = Game.main.get("mods") if Game.main != null else {}; var sys: TowerSystems = mods.get("systems"); var air := AirportSystems.it
	if brain == null: brain = BossBrain.new(Game.config); BossAround.begin(brain)
	for i in int(seconds * 10.0):
		Sim.step(0.1); if sys != null: sys.advance(0.1)
		if air != null: air.advance(0.1)
		brain.step(0.1)
	if is_instance_valid(it): it._t = Sim.time
	return brain
