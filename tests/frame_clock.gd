extends Node
## Measures for tests/frame_cost_test.gd what every script costs per picture. See there.
class Tick extends Node:                 ## stands behind a group of nodes of one part and writes down how long they took
	var c: Node
	var part := 0
	func _process(_d: float) -> void: c.tock(part)
	func _physics_process(_d: float) -> void: c.tock(part)
class Edge extends Node:                 ## the first and the last of a picture
	var c: Node
	var first := true
	func _process(_d: float) -> void:
		if first: c.begin(false)
		else: c.over()
	func _physics_process(_d: float) -> void: c.begin(true)

var now := PackedInt64Array()            ## part -> microseconds in this picture
var last := 0
var names: Array[String] = []            ## part -> its name: "p:" _process, "f:" _physics_process, "d:" drawn again
var _ids := {}
var _nodes := {}                         ## name -> how many nodes
var _rows: Array[PackedInt64Array] = []  ## one per picture
var _ticks := {false: [], true: []}
var _gap := []                           ## microseconds per picture between the last _process and the next first call: drawing, tweens, movements handed on
var _fysics := []                        ## and between the last _physics_process and the first _process: the physics engine, everybody who waits for the next picture
var _fy := 0
var _drawn := {}                         ## name of a page -> microseconds of drawing, all pictures
var _times := {}                         ## name of a page -> how often it was drawn
var _pages := []                         ## per picture: name of a page -> microseconds of drawing
var _here := {}
var _d_last := 0
var _d_who := ""
var _end := 0
var _on := false
var _was := {}                           ## node -> [process_priority, process_physics_priority] before
var _n := {false: 0, true: 0}            ## nodes that are called
var _tower: Node = null
var _edges := []
var _hooked := {}
var _panels: Array = []

func _init() -> void: name = "FrameClock"; process_mode = Node.PROCESS_MODE_ALWAYS

## Without a picture nobody tells the screens whether they are in sight: here it is worked out from where the camera is.
func eyes(tower: Node) -> void: _tower = tower; _panels.clear(); _collect(tower); _look()
func _collect(n: Node) -> void:
	if n is PanelScreen: _panels.append(n)
	for c in n.get_children(): _collect(c)
func _look() -> void:
	if Engine.get_process_frames() - PanelScreen.lent_at < PanelScreen.LENT and not PanelScreen.stand_in.is_empty(): return      # a room shown for a security camera is not seen by the player
	if Game.tower != null and Game.tower.has_method("_look"): Game.tower._look()      # the tower hides the room one cannot see before each picture, and without a window there are none
	var cam := get_viewport().get_camera_3d(); var before := PanelScreen.stand_in; PanelScreen.stand_in = {self: true}; if cam == null: return
	for p in _panels:
		if not is_instance_valid(p) or not p.is_visible_in_tree(): continue
		var h: Vector2 = p.size_m * 0.5
		for q: Vector3 in [Vector3.ZERO, Vector3(-h.x, -h.y, 0), Vector3(h.x, -h.y, 0), Vector3(-h.x, h.y, 0), Vector3(h.x, h.y, 0)]:
			if cam.is_position_in_frustum(p.to_global(q)): PanelScreen.stand_in[p] = true; break
		if PanelScreen.stand_in.has(p) and not before.has(p): p.on_screen.screen_entered.emit()

static func part_of(n: Node) -> String:
	var s: Script = n.get_script(); if s == null: return "engine: " + n.get_class()
	return s.resource_path.trim_prefix("res://") if s.resource_path != "" else "%s (inner class)" % page_of(n.get_parent())
static func page_of(n: Node) -> String:
	var p := n
	while p != null:
		if p.get_script() != null and p.get_script().resource_path != "": return p.get_script().resource_path.trim_prefix("res://")
		p = p.get_parent()
	return "engine"
func _part(k: String) -> int:
	if not _ids.has(k): _ids[k] = names.size(); names.append(k); now.append(0)
	return _ids[k]

## Every node that is called gets its place: first by its own priority, then as the tree has them. Between two parts stands a clock.
func sort_in() -> void:
	var l := []; _walk(get_tree().root, l); _nodes.clear()
	for f: bool in [false, true]:
		var m := l.filter(func(n: Node) -> bool: return (n.is_physics_processing() or n.is_physics_processing_internal()) if f else (n.is_processing() or n.is_processing_internal())); _n[f] = m.size(); var rows := []
		for i in m.size():
			var n: Node = m[i]; if not _was.has(n): _was[n] = [n.process_priority, n.process_physics_priority]
			rows.append([_was[n][int(f)], i, n, ("f:" if f else "p:") + part_of(n)])
		rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] if x[0] != y[0] else x[1] < y[1])
		var used := 0; var place := 10; _set_tick(f, used, "f:(made since)" if f else "p:(made since)", 5); used += 1
		for i in rows.size():
			var n: Node = rows[i][2]; if f: n.process_physics_priority = place
			else: n.process_priority = place
			place += 1; _nodes[rows[i][3]] = _nodes.get(rows[i][3], 0) + 1
			if i == rows.size() - 1 or rows[i + 1][3] != rows[i][3]: _set_tick(f, used, rows[i][3], place); used += 1; place += 1
		for t: Tick in _ticks[f].slice(used): t.set_process(false); t.set_physics_process(false)
	_hook(get_tree().root)
func _set_tick(f: bool, i: int, part: String, place: int) -> void:
	if i >= _ticks[f].size(): var x := Tick.new(); x.c = self; add_child(x); _ticks[f].append(x)
	var t: Tick = _ticks[f][i]; t.part = _part(part); t.set_process(not f); t.set_physics_process(f); t.process_priority = place; t.process_physics_priority = place
func _walk(n: Node, l: Array) -> void:
	if n == self: return
	if (n.is_processing() or n.is_processing_internal() or n.is_physics_processing() or n.is_physics_processing_internal()) and n.can_process(): l.append(n)
	for c in n.get_children(): _walk(c, l)
func _hook(n: Node) -> void:
	if n is CanvasItem and not _hooked.has(n): _hooked[n] = true; n.draw.connect(_drew.bind("d:" + page_of(n)))
	for c in n.get_children(): _hook(c)
func _drew(who: String) -> void:
	if not _on: return
	var t := Time.get_ticks_usec(); if _d_who != "": _drawn[_d_who] = _drawn.get(_d_who, 0) + t - _d_last
	if _d_who != "": _here[_d_who] = _here.get(_d_who, 0) + t - _d_last
	_times[who] = _times.get(who, 0) + 1; _d_who = who; _d_last = t

func tock(part: int) -> void: var t := Time.get_ticks_usec() - last; now[part] += t if t < 200 else fair(t); last = Time.get_ticks_usec()
## Other programs on this computer do not count: the kernel knows how long this one had to wait for a processor. Only asked when something took long, because asking takes time too.
var _delay := 0
func fair(t: int) -> int:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ); if f == null: return t
	var d := int(f.get_line().get_slice(" ", 1)) / 1000; var w := d - _delay; _delay = d; return maxi(t - w, 0)

func start() -> void:
	for first: bool in [true, false]:
		var e := Edge.new(); e.c = self; e.first = first; e.process_priority = -2000000000 if first else 2000000000; e.process_physics_priority = -2000000000; add_child(e); e.set_physics_process(first); _edges.append(e)
	sort_in(); _on = true; _end = 0; last = Time.get_ticks_usec()
func begin(phys: bool) -> void:
	var t := Time.get_ticks_usec(); if _end > 0: t = _end + fair(t - _end)
	elif not phys: t = last + fair(t - last)
	if _end > 0:
		if _d_who != "": _here[_d_who] = _here.get(_d_who, 0) + t - _d_last
		_pages.append(_here); _here = {}; _gap.append(t - _end); _fysics.append(_fy); _rows.append(now.duplicate()); now.fill(0); _end = 0; _fy = 0; _d_who = ""
	elif not phys: _fy = t - last
	last = Time.get_ticks_usec()
func over() -> void:
	_look(); if _rows.size() % 60 == 59: sort_in()          # nodes that have been born meanwhile
	fair(0); _end = Time.get_ticks_usec()
func pictures() -> int: return _rows.size()
func stop() -> void:
	_on = false
	for n in _was: if is_instance_valid(n): n.process_priority = _was[n][0]; n.process_physics_priority = _was[n][1]
	for n in _hooked:
		if not is_instance_valid(n): continue
		for c in n.draw.get_connections(): if c.callable.get_object() == self: n.draw.disconnect(c.callable)
	for t in _ticks[false] + _ticks[true] + _edges: t.queue_free()

static func stats(v: Array) -> Dictionary:
	if v.is_empty(): return {"mean": 0.0, "median": 0.0, "p95": 0.0, "worst": 0.0}
	var s := v.duplicate(); s.sort(); var sum := 0.0; for x in s: sum += x
	return {"mean": sum / s.size() / 1000.0, "median": s[s.size() / 2] / 1000.0, "p95": s[int(s.size() * 0.95)] / 1000.0, "worst": s[-1] / 1000.0}
func result() -> Dictionary:
	var parts := {}; var all := []; var pro := []; var fys := []; var whole := []
	_rows = _rows.slice(3); _gap = _gap.slice(3); _pages = _pages.slice(3); _fysics = _fysics.slice(3)       # the first ones carry the start of the clocks
	for k in _rows.size():
		var p := 0; var f := 0; var r := _rows[k]
		for i in r.size():
			if names[i].begins_with("f:"): f += r[i]
			else: p += r[i]
		all.append(p + f); pro.append(p); fys.append(f); whole.append(p + f + _gap[k] + _fysics[k])
	for i in names.size():
		var s := stats(_rows.map(func(r: PackedInt64Array) -> int: return r[i] if i < r.size() else 0)); if s.worst <= 0.0005: continue
		s.nodes = _nodes.get(names[i], 0); parts[names[i]] = s
	for k in _drawn: parts[k] = {"mean": _drawn[k] / 1000.0 / maxf(_rows.size(), 1.0), "median": 0.0, "p95": 0.0, "worst": 0.0, "nodes": _times.get(k, 0)}
	var slow := range(_rows.size()); slow.sort_custom(func(x: int, y: int) -> bool: return whole[x] > whole[y]); var peaks := []
	for k: int in slow.slice(0, 8):
		var r := _rows[k]; var l := range(r.size()); l.sort_custom(func(x: int, y: int) -> bool: return r[x] > r[y]); peaks.append("picture %d: %.1f ms, drawing %.1f, engine %.1f, %s" % [k, whole[k] / 1000.0, _gap[k] / 1000.0, _fysics[k] / 1000.0, ", ".join(l.slice(0, 4).map(func(i: int) -> String: return "%s %.1f" % [names[i], r[i] / 1000.0]))])
		var w: Array = _pages[k].keys(); w.sort_custom(func(x: String, y: String) -> bool: return _pages[k][x] > _pages[k][y]); peaks[-1] += "; " + ", ".join(w.slice(0, 5).map(func(x: String) -> String: return "%s %.1f" % [x, _pages[k][x] / 1000.0]))
	return {"peaks": peaks, "pictures": _rows.size(), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "nodes_process": _n[false], "nodes_physics": _n[true], "seen": PanelScreen.stand_in.size() - 1, "parts": parts,
		"total": {"all scripts": stats(all), "_process": stats(pro), "_physics_process": stats(fys), "after them: drawing": stats(_gap), "physics engine, waiters": stats(_fysics), "whole picture": stats(whole)}}
