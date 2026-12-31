extends RefCounted
## What the screens of the stations cost with a full board: one drawing of each (all of its layers), and how often it is drawn while nothing happens and while planes move.
##   --limit=2.0 (ms for one drawing)
var tree: SceneTree
const IDS := ["bar_twr_l", "bar_twr", "bar_twr_r", "voice_twr", "strips_twr", "asde_twr", "radar_twr", "command_twr", "strips_gnd", "asde_gnd", "gates_gnd", "command_gnd", "strips_app", "radar_app", "order_app", "command_app", "strips_del", "delivery", "departures_del", "command_del"]
var _n := 0; var _t0 := 0
## what: "still" = only the map under the planes (made once, and when a runway changes), "" = everything else
func _again(n: Node, what: String) -> void:
	if n is CanvasItem and (n.name == "Still") == (what == "still"): n.queue_redraw()
	for c in n.get_children(): _again(c, what)
func _cost(c: Control, what: String) -> float:
	var rest := []; var full := []
	for i in 40:
		if i % 2 == 0: _again(c, what)
		var t := Time.get_ticks_usec(); await tree.process_frame; (full if i % 2 == 0 else rest).append((Time.get_ticks_usec() - t) / 1000.0)
	rest.sort(); full.sort(); return full[5] - rest[5]      # the quiet quarter: other programs on this computer do not count
func _hook(n: Node, c: Array) -> void:
	if n is CanvasItem: n.draw.connect(func(): c[0] += 1)
	for k in n.get_children(): _hook(k, c)
func _step(s: float) -> void: for i in int(s * 10.0): Sim.step(0.1); Radio._process(0.1)

## --play[=id+id,id]  how many ms of a second of play each group of screens takes together, thinking and drawing, with a plane chosen while the traffic moves
const GROUPS := "strips_twr+asde_twr+radar_twr+command_twr+bar_twr_l+bar_twr+bar_twr_r,work_twr,radar_twr,strips_twr,asde_twr,command_twr"
func _play(what: String) -> void:
	var sums := {}; var seconds := 4; Game.set_active_position(&"TWR")
	for x: Aircraft in Sim.aircraft: if x.controller == &"TWR" and x.request != &"": Game.select(x)
	for turn in 3: # in turns, so that a busy minute on this computer meets all of them
		for g: String in ["-"] + Array((what if what != "" else GROUPS).split(",")):
			var l := []
			if g != "-": for id in g.split("+"): var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); v.add_child(PanelScreen.make_content(id)); l.append(v)
			for i in 20: await tree.process_frame
			var us := 0
			for i in seconds * 60: Sim.step(1.0 / 60.0); var t := Time.get_ticks_usec(); await tree.process_frame; us += Time.get_ticks_usec() - t
			sums[g] = minf(sums.get(g, INF), us / 1000.0 / seconds)
			for v in l: v.queue_free()
			await tree.process_frame
	for g in sums: if g != "-": print("%6.1f ms of a second: %s" % [sums[g] - sums["-"], g])

func run() -> Array:
	tree = Engine.get_main_loop(); await tree.process_frame; var fails := []; var limit := 2.0
	for s in OS.get_cmdline_user_args(): if s.begins_with("--limit="): limit = float(s.trim_prefix("--limit="))
	var brain = load("res://ui/composer.gd").new(); tree.root.add_child(brain); Game.building = Building.new()
	Game.start_shift({"seed": 21, "hour": 17.0, "weather": "rain", "traffic": 1.0, "minutes": 60.0, "events": false, "dynamic_weather": false, "cold_start": false, "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	_step(1850.0); Game.staffing = {&"DEL": "PLAYER", &"GND": "PLAYER", &"TWR": "PLAYER", &"APP": "PLAYER"}; Bus.staffing_changed.emit(); _step(60.0); Sim.running = false
	for i in 10: await tree.process_frame
	var idle := INF
	for i in 30: var t := Time.get_ticks_usec(); await tree.process_frame; idle = minf(idle, (Time.get_ticks_usec() - t) / 1000.0)
	print("an empty frame: %.2f ms, %d planes" % [idle, Sim.aircraft.size()])
	for q in OS.get_cmdline_user_args(): if q.begins_with("--play"): await _play(q.get_slice("=", 1) if "=" in q else ""); brain.queue_free(); await tree.process_frame; return fails
	for id: String in IDS:
		var v := SubViewport.new(); v.size = PanelRegistry.P[id].res; v.disable_3d = true; tree.root.add_child(v); var c := PanelScreen.make_content(id); v.add_child(c); Game.set_active_position(StringName(id.get_slice("_", id.get_slice_count("_") - 1).to_upper()) if not id.begins_with("bar") else &"TWR")
		for i in 30: await tree.process_frame
		var ms: float = await _cost(c, ""); var map: float = await _cost(c, "still") if c.find_child("Still", true, false) != null else 0.0
		var count := [0]; _hook(c, count); for i in 180: await tree.process_frame      # three seconds in which nothing moves
		var still: int = count[0]
		print("%-15s %.2f ms to draw it%s, %d drawings in 3 quiet seconds" % [id, ms, ", its map %.2f ms" % map if map > 0.0 else "", still])
		if ms > limit: fails.append("%s takes %.2f ms to draw" % [id, ms])
		if still > 20: fails.append("%s is drawn %d times in 3 s although nothing changes" % [id, still])
		v.queue_free(); await tree.process_frame
	brain.queue_free(); await tree.process_frame; return fails
