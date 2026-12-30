extends RefCounted
## Endless play must stay the same size and the same speed. Plays for some clock hours at time 8 and looks into every list and table of the running game:
## what keeps growing would one day slow the airport down. Options: --hours=24 (clock hours), --speed=8, --list=30 (the biggest ones)

const MOST := 600                       ## entries that nothing may exceed
var opt := {"hours": 3.0, "speed": 8.0, "list": 0}
var _seen := {}

func run() -> Array:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2 and opt.has(kv[0]): opt[kv[0]] = float(kv[1])
	var out := []; var fp := Game.free; var was := fp.path; fp.path = "user://endless_probe.json"; Keep.erase(fp.path)
	fp.open({"hour": 5.0, "day": 20729, "day_speed": opt.speed, "traffic": 0.6})
	var span: float = opt.hours * 3600.0 / opt.speed; var marks := []; var parts := 6
	for p in parts:
		var t0 := Time.get_ticks_msec()
		for k in int(span / parts / 0.1): Sim.step(0.1)
		var ms := float(Time.get_ticks_msec() - t0) / (span / parts); var s := _sizes(); marks.append(s)
		var bad := fp.save_now(); if bad != "": out.append("endless_probe: not saved: " + bad)
		var kb := FileAccess.get_file_as_bytes(fp.path).size() / 1024
		print("     %s, %d aircraft, %.1f ms for a second, file %d KB, %d entries in %d lists, %.0f MB" % [UiKit.clock(Sim.hour), Sim.aircraft.size(), ms, kb, s.values().reduce(func(a, b): return a + b, 0), s.size(), OS.get_static_memory_usage() / 1048576.0])
	var first: Dictionary = marks[parts / 2 - 1]; var last: Dictionary = marks[-1]; var grow := []
	for k in last: if last[k] > 150 and last[k] > first.get(k, 0) * 1.3: grow.append([last[k], k, first.get(k, 0)])
	grow.sort_custom(func(a, b): return a[0] > b[0])
	for g in grow: print("     grows: %s %d -> %d" % [g[1], g[2], g[0]])
	var big := last.keys(); big.sort_custom(func(a, b): return last[a] > last[b])
	for k in big.slice(0, int(opt.list)): print("     %6d %s" % [last[k], k])
	for g in grow: if g[0] > MOST: out.append("endless_probe: %s has %d entries and keeps growing" % [g[1], g[0]])
	Game.to_menu(); Keep.erase(fp.path); fp.path = was; return out

func _sizes() -> Dictionary:
	_seen = {}; var o := {}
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
		if v is Array or v is Dictionary: o["%s.%s" % [path, p.name]] = _count(v, "%s.%s" % [path, p.name], o, deep)
		elif typeof(v) >= TYPE_PACKED_BYTE_ARRAY and typeof(v) <= TYPE_PACKED_VECTOR4_ARRAY: o["%s.%s" % [path, p.name]] = v.size() / 100
		elif v is Object and is_instance_valid(v): _look(v, "%s.%s" % [path, p.name], o, deep + 1)

func _count(v: Variant, path: String, o: Dictionary, deep: int, inner := 0) -> int:
	var c: int = v.size()
	for y in (v.values() if v is Dictionary else v):
		if (y is Array or y is Dictionary) and inner < 3: c += _count(y, path, o, deep, inner + 1)
		elif typeof(y) == TYPE_OBJECT and is_instance_valid(y): _look(y, path + "[]", o, deep + 1)
	return c
