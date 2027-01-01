extends RefCounted
## Every page of every screen: after something has changed (also while the screen slept and nobody saw it) there must stand on it what a picture drawn anew would say, and what can be touched must lie where it is drawn.
## All pages at once in viewports of their own, with the real systems and the real boss mode behind them.   --ids=a,b --steps=a,b: only these; --part=desks|boss --rounds=seen|asleep: a part of it
class Holder extends Node3D:             ## stands for core/panel_screen.gd
	var on_screen := true; var focused := false; var hovered := false; var id := ""; var sight := true
	var far := false                     ## across the room: its turn comes only in one picture of FAR
	func seen() -> bool: return sight and (not far or Engine.get_process_frames() % FAR == 0)
	func in_sight() -> bool: return sight
	func hidden() -> bool: return not sight
const FAR := 42                           ## pictures in core/panel_screen.gd FAR_EVERY
const TOUCH := ["hits", "_hits", "_hits_c", "_hits_l", "hits_dock", "hits_still", "rows", "_rows", "_lines", "_targets", "targets", "_keys", "keys"]
var fails: Array = []
var tree: SceneTree
var main: Node
var a := {}
var live := {}                            ## id -> Holder
var heard := {}                           ## canvas item -> [[text, place], ..] of its last picture

func ok(c: bool, w: String) -> void: if not c and not fails.has(w): fails.append(w)
func wait(n: int) -> void: for i in n: await tree.process_frame
func want(s: String) -> bool: return not a.has("steps") or s in a.steps.split(",")
func _hear(ci: CanvasItem, p: Vector2, _w: float, _size: int, text: String, _full: Variant) -> void: if heard.has(ci): heard[ci].append([text, p])
func _begins(ci: CanvasItem) -> void: heard[ci] = []      # an item says so before it draws itself
func make(id: String) -> Holder:
	var h := Holder.new(); h.id = id; var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tree.root.add_child(h); h.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); h.set_meta("c", c); return h
func all(n: Node, out := []) -> Array:
	if n is CanvasItem: out.append(n)
	for c in n.get_children(true): all(c, out)
	return out
func _new(n: Node) -> void: if n is CanvasItem and not n.draw.is_connected(_begins): n.draw.connect(_begins.bind(n))
## What stands on a page now, and where it can be touched
func stands(h: Holder) -> Array:
	var out := []
	for c: CanvasItem in all(h): if heard.has(c) and c.is_visible_in_tree() and not (h.id == "table" and c.get_index() in _glide(h)): for q: Array in heard[c]: out.append([q[0], q[1] + c.get_global_transform().origin if not h.id in ["big_air", "vid_air"] else Vector2.ZERO])      # there, too, labels glide
	return out
## The planes and their labels on the table are drawn again in every picture and glide to their place
func _glide(h: Holder) -> Array: var t: Control = h.get_meta("c"); return [t._live.get_index(), t._names.get_index()]
func touch(h: Holder) -> Array:
	var out := []
	for c: CanvasItem in all(h): for n: String in TOUCH: if n in c: _rects(c.get(n), out)
	return out
func _rects(v: Variant, out: Array) -> void:
	if v is Rect2: out.append(Rect2i(v))
	elif v is Array: for x in v: _rects(x, out)
	elif v is Dictionary: for k in v: _rects(v[k], out)
func force(h: Holder) -> void: for c: CanvasItem in all(h): c.queue_redraw()
## The same words, where a number may have counted on by two and a plane have moved on by a few points
func near(x: Array, y: Array) -> bool:
	if x[1].distance_to(y[1]) > 6.0: return false
	if x[0] == y[0]: return true
	var i := num.search_all(x[0]); var k := num.search_all(y[0]); if i.size() != k.size() or num.sub(x[0], "#", true) != num.sub(y[0], "#", true): return false
	for n in i.size(): var d := absi(int(i[n].get_string()) - int(k[n].get_string())); if d > 2 and d < 58: return false
	return true
var num := RegEx.create_from_string("[0-9]+")
func only(x: Array, y: Array) -> Array:
	var z := y.duplicate(); var out := []
	for t: Array in x:
		var i := z.find_custom(near.bind(t))
		if i < 0: out.append(t[0])
		else: z.remove_at(i)
	return out
func same(x: Array, y: Array) -> bool: return x.size() == y.size() and range(x.size()).all(func(i: int) -> bool: return Rect2(x[i]).grow(6).encloses(y[i]) and Rect2(y[i]).grow(6).encloses(x[i]))

## turns: pictures it may take until one looks. still: after that the world stands, and every clock has run out once more before one looks: what is wrong now stays wrong
func look(step: String, turns: int, still := false) -> void:
	await wait(turns); Sim.running = false
	if still: await wait(30); OS.delay_msec(210); await wait(45)      # the hand of the boss keeps its answers for a fifth of a real second
	Engine.time_scale = 0.0; await wait(1)
	var was := {}; var at := {}; for id in live: was[id] = stands(live[id]); at[id] = touch(live[id])
	for id in live: force(live[id])
	await wait(2)
	for id in live:
		var now := stands(live[id]); var l := only(was[id], now); var m := only(now, was[id])
		ok(l.is_empty() and m.is_empty(), "%s, %s: stands there %s, should be %s" % [step, id, str(l.slice(0, 4)).left(180), str(m.slice(0, 4)).left(180)])
		ok(same(at[id], touch(live[id])), "%s, %s: is touched at other places than it is drawn" % [step, id])
	Engine.time_scale = 1.0; Sim.running = Game.state == Game.State.SHIFT; await wait(2)
## Changes something while all screens are seen, and looks a good second later; or while all of them sleep, and looks at their first picture.
var asleep := false
func change(step: String, f: Callable, runs := 20) -> void:
	if not want(step): return
	if not asleep: f.call(); await look(step + ", seen", runs, true); return
	for h: Holder in live.values(): h.sight = false
	await wait(70); f.call(); await wait(runs); OS.delay_msec(210); for h: Holder in live.values(): h.sight = true      # the console and the hand of the boss keep a clock of their own
	await look(step + ", asleep", 2)

## Screens across the room: they get a turn every FAR pictures, and what one sees then must be of now, also right after something has changed
func _across(f := Callable()) -> void:
	for h: Holder in live.values(): h.far = true
	await wait(FAR * 9); while Engine.get_process_frames() % FAR != 0: await wait(1)
	if f.is_valid(): await wait(5); f.call(); await wait(1); while Engine.get_process_frames() % FAR != 0: await wait(1)
	await look("far away", 1); for h: Holder in live.values(): h.far = false

func plane(q: Callable) -> Aircraft:
	for x: Aircraft in Sim.aircraft: if q.call(x): return x
	return null

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop(); await tree.process_frame; seed(5); var had: Dictionary = Settings.data.duplicate(true); var path: String = Game.free.path; var took: bool = Turns.on; var was: Variant = Game.main; Turns.on = false; Game.free.path = "user://joined_airport.json"; Settings.data["game/hints"] = false; Settings.data["audio/voices"] = false
	main = load("res://core/main.gd").new(); main.args = {"mods": "systems,field,composer,boss"}; tree.root.add_child(main); await wait(5); UiKit.spy = _hear; tree.node_added.connect(_new)
	for part: String in a.get("part", "desks,boss").split(","): for s: String in a.get("rounds", "seen,asleep").split(","): asleep = s == "asleep"; await call("_" + part)
	UiKit.spy = Callable(); tree.node_added.disconnect(_new); Game.to_menu(); Keep.erase(Game.free.path); Keep.erase(BossMode.PATH)
	for h: Holder in live.values(): h.queue_free()
	Settings.data = had; Game.free.path = path; Turns.on = took; Game.main = was; main.queue_free(); await wait(2); return fails      # the next suite in the same run finds everything as it was
const Turns := preload("res://core/turns.gd")

func _open(ids: Array) -> void:
	for h: Holder in live.values(): h.queue_free()
	live.clear(); if a.has("ids"): ids = Array(a.ids.split(","))
	for id: String in ids: live[id] = make(id)
	await wait(60); for h: Holder in live.values(): force(h)
	await wait(2)

func _desks() -> void:
	Game.free.open({"day": 20000, "hour": 9.0, "weather": "rain", "traffic": 0.9, "events": false, "day_speed": 4.0, "flow": "WEST", "staffing": {&"TWR": "PLAYER"}}); await wait(5); Sim.cfg.seed = 21; Engine.time_scale = 20.0; await wait(900); Engine.time_scale = 1.0
	await _open(PanelRegistry.standing().filter(func(id: String) -> bool: return not id.begins_with("boss") and not id.contains("cctv")))
	if want("nothing"): await look("nothing", 60, true)
	if want("far") and asleep: await _across(func() -> void: Sim.raise_alert("warning", "WIND_SHEAR", "Wind shear alert, runway 27L", [], "probe_far", 400.0)); Sim.alerts.erase("probe_far")
	await change("another plane", func() -> void: Game.select(plane(func(x: Aircraft) -> bool: return x.is_arrival and not x.on_ground)))
	await change("another desk", func() -> void: Game.set_staffing(&"GND", "PLAYER"); Game.set_staffing(&"TWR", "AI"); Game.set_active_position(&"GND"))
	await change("trouble", func() -> void: var x := plane(func(q: Aircraft) -> bool: return q.is_arrival and not q.on_ground and q.emergency == ""); x.emergency = "engine"; Bus.emergency_started.emit(x, "engine"))
	await change("runway shut", func() -> void: PanelCommon.set_closed("09L/27R", true); PanelCommon.set_marker("09R/27L", true))
	await change("wind shear", func() -> void: Sim.raise_alert("warning", "WIND_SHEAR", "Wind shear alert, runway 27R", [], "probe_shear", 400.0))
	await change("wind shear over", func() -> void: Sim.alerts.erase("probe_shear"))
	await change("lights", func() -> void: Game.set_lighting("auto", false); Game.set_lighting("rwy", 5, "09R/27L"); Game.set_lighting("twy", 5))
	await change("no power", func() -> void: Game.building.fail_mains(); main.mods.systems.advance(3.0))
	await change("power again", func() -> void: Game.building.restore_mains(); main.mods.systems.advance(40.0))
	await change("other help", func() -> void: Settings.set_v("game/help", "expert" if not asleep else "trainee", false))
	await change("trouble over", func() -> void: for x: Aircraft in Sim.aircraft: x.emergency = "")
	await change("plane let go", func() -> void: Game.select(null))
	await change("second shift", func() -> void: Game.free.open({"day": 20100, "hour": 22.0, "weather": "snow", "traffic": 0.5, "events": false, "day_speed": 1.0, "flow": "EAST", "staffing": {&"APP": "PLAYER"}}))
	await change("continue", func() -> void: Game.free.save_now(); Game.to_menu(); ok(Game.free.resume() == "", "the saved game does not open"), 150)      # what the other desks do is looked up every two seconds
func _boss() -> void:
	BossMode.open({"level": "hard", "day": 20000, "hour": 16.5, "weather": "storm", "traffic": 0.9}); await wait(5); Engine.time_scale = 20.0; await wait(900); Engine.time_scale = 1.0
	await _open(PanelRegistry.standing().filter(func(id: String) -> bool: return id.begins_with("boss")))
	var b: BossBrain = BossMode.brain; var hand: BossHand = live.values()[0].get_meta("c").hand
	if want("nothing"): await look("nothing", 60, true)
	if want("far") and asleep: await _across()
	await change("another incident", func() -> void: var l: Array = b.incidents.open(); if l.size() > 1: hand.take("incident", l[1].id))
	await change("a person", func() -> void: hand.take("person", b.staff.p.keys()[2]))
	await change("a plane", func() -> void: var l: Array = hand.planes(); if not l.is_empty(): hand.take("plane", l[-1] if l[-1] is String else l[-1].id))
	await change("a channel", func() -> void: b.channels.take("GND"); b.channels.listen("TWR", true))
	await change("no power", func() -> void: Game.building.fail_mains(); main.mods.systems.advance(3.0))
	await change("power again", func() -> void: Game.building.restore_mains(); main.mods.systems.advance(40.0))
	await change("trouble", func() -> void: for k: String in ["engine", "medical", "fuel"]: if Sim.events.trigger(k, {}): break)
	await change("second evening", func() -> void: BossMode.open({"level": "easy", "day": 20100, "hour": 8.0, "weather": "fair", "traffic": 0.5}))
