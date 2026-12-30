extends RefCounted
## Endless play must stay the same size and the same speed. Plays for some clock hours at time 8 and looks into every list and table of the running game:
## what keeps growing would one day slow the airport down. A plane that does not move on for 40 minutes is stuck; every hour has planes; the weather changes. Options: --hours=24 (clock hours), --speed=8, --list=30 (the biggest ones),
## --all=1 (with the tower, its machines, the airfield teams and the recorder: slower)

const MOST := 600                       ## entries that nothing may exceed, but for these, which have their own limit
const LIMIT := {"_route_cache": 901, "rec.events": 1860}
var opt := {"hours": 3.0, "speed": 8.0, "list": 0, "all": 0}
var _seen := {}
var _at := {}                           ## aircraft id -> [phase, place, since]
var _stuck := {}
var _hours := []
var _sky := []
var _h := -1
var _top := {}                          ## path -> entries, without what is inside them

func run() -> Array:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2 and opt.has(kv[0]): opt[kv[0]] = float(kv[1])
	var tree: SceneTree = Engine.get_main_loop(); var main: Node3D = null
	if opt.all > 0:
		main = load("res://core/main.gd").new(); main.args = {"mods": "tower,systems,field,menu,inquiry"}; await tree.process_frame; tree.root.add_child(main); for i in 6: await tree.process_frame
	var out := []; var fp := Game.free; var was := fp.path; fp.path = "user://endless_probe.json"; Keep.erase(fp.path)
	fp.open({"hour": 5.0, "day": 20729, "day_speed": opt.speed, "traffic": 0.6})
	var span: float = opt.hours * 3600.0 / opt.speed; var marks := []; var parts := 6
	for p in parts:
		var t0 := Time.get_ticks_msec()
		for k in int(span / parts / 0.1):
			Sim.step(0.1); if k % 100 == 0: _watch()
			if main != null and k % 200 == 0: await tree.process_frame
		var ms := float(Time.get_ticks_msec() - t0) / (span / parts); var s := _sizes(); marks.append(s)
		var bad := fp.save_now(); if bad != "": out.append("endless_probe: not saved: " + bad)
		var kb := FileAccess.get_file_as_bytes(fp.path).size() / 1024
		print("     %s, %d aircraft, %.1f ms for a second, file %d KB, %d entries in %d lists, %.0f MB" % [UiKit.clock(Sim.hour), Sim.aircraft.size(), ms, kb, s.values().reduce(func(a, b): return a + b, 0), s.size(), OS.get_static_memory_usage() / 1048576.0])
	for x in _stuck: out.append("endless_probe: %s is stuck: %s" % [x, _stuck[x]])
	for d in range(0, _hours.size(), 24): print("     planes by the hour: ", " ".join(_hours.slice(d, d + 24)))
	print("     weather: ", ", ".join(_sky)); if opt.hours >= 24.0 and _sky.size() < 3: out.append("endless_probe: the weather never changes: %s" % [_sky])
	var first: Dictionary = marks[parts / 2 - 1]; var last: Dictionary = marks[-1]; var grow := []
	for k in last: if last[k] > 150 and last[k] > first.get(k, 0) * 1.3: grow.append([last[k], k, first.get(k, 0)])
	grow.sort_custom(func(a, b): return a[0] > b[0])
	for g in grow: print("     grows: %s %d -> %d, %d entries" % [g[1], g[2], g[0], _top.get(g[1], 0)])
	var big := last.keys(); big.sort_custom(func(a, b): return last[a] > last[b])
	for k in big.slice(0, int(opt.list)): print("     %6d %s, %d entries" % [last[k], k, _top.get(k, 0)])
	for g in grow:
		var own: Array = LIMIT.keys().filter(func(k): return g[1].ends_with(k))
		if _top.get(g[1], g[0]) > (LIMIT[own[0]] if not own.is_empty() else MOST): out.append("endless_probe: %s has %d entries and keeps growing" % [g[1], _top.get(g[1], g[0])])
	Game.to_menu(); Keep.erase(fp.path); fp.path = was; if main != null: main.queue_free()
	return out

func _watch() -> void:
	var here := {}
	for ac in Sim.aircraft:
		here[ac.id] = true; var o: Array = _at.get(ac.id, [null, Vector3.INF, 0.0]); if o[0] != ac.phase or o[1].distance_to(ac.pos) > 60.0: _at[ac.id] = [ac.phase, ac.pos, Sim.time]
		elif Sim.time - o[2] > 2400.0 and ac.phase != Aircraft.Phase.PARKED: _stuck[ac.callsign] = "%s for %d min at %s, with %s" % [Aircraft.Phase.keys()[ac.phase], (Sim.time - o[2]) / 60.0, UiKit.clock(Sim.hour), ac.controller]
	for i in _at.keys(): if not here.has(i): _at.erase(i)
	var w := FreePlay.weather_words(); if _sky.is_empty() or _sky[-1] != w: _sky.append(w)
	if int(Sim.hour) != _h: var l: Array = Game.free.hours; if _h >= 0 and not l.is_empty(): _hours.append("%02d:%d+%d" % [int(l[-1].h), int(l[-1].get("landed", 0)), int(l[-1].get("departed", 0))])
	_h = int(Sim.hour)

func _sizes() -> Dictionary:
	_seen = {}; _top = {}; var o := {}
	for r: Array in [["Sim", Sim], ["Radio", Radio], ["Game", Game], ["Airport", Airport]]: _look(r[1], r[0], o, 0)
	if AirportSystems.it != null: _look(AirportSystems.it, "field", o, 0)
	if Game.main != null and "mods" in Game.main: for m in Game.main.mods: _look(Game.main.mods[m], m, o, 0)
	return o

func _look(x: Object, path: String, o: Dictionary, deep: int) -> void:
	if x == null or _seen.has(x.get_instance_id()) or deep > 5 or x is Aircraft or x is Resource: return
	_seen[x.get_instance_id()] = true
	for p in x.get_property_list():
		if not p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: continue
		var v: Variant = x.get(p.name)
		if v is Array or v is Dictionary: _top["%s.%s" % [path, p.name]] = v.size(); o["%s.%s" % [path, p.name]] = _count(v, "%s.%s" % [path, p.name], o, deep)
		elif typeof(v) >= TYPE_PACKED_BYTE_ARRAY and typeof(v) <= TYPE_PACKED_VECTOR4_ARRAY: o["%s.%s" % [path, p.name]] = v.size() / 100
		elif v is Object and is_instance_valid(v): _look(v, "%s.%s" % [path, p.name], o, deep + 1)

func _count(v: Variant, path: String, o: Dictionary, deep: int, inner := 0) -> int:
	var c: int = v.size()
	for y in (v.values() if v is Dictionary else v):
		if (y is Array or y is Dictionary) and inner < 3: c += _count(y, path, o, deep, inner + 1)
		elif typeof(y) == TYPE_OBJECT and is_instance_valid(y): _look(y, path + "[]", o, deep + 1)
	return c
