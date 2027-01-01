class_name Keep
extends RefCounted
## Writing things down and reading them again without trusting the file. Used by every save() / load() of the endless airport (core/freeplay.gd).
##   Keep.of(object, skip)          the plain variables of a simulation object as a Dictionary (no objects, no callables, nothing that starts with _)
##   Keep.into(object, data, skip)  puts them back: only variables that still exist, only values of the right kind
##   Keep.fit(default, value)       `value` in the shape of `default`; what is missing or of the wrong kind comes from `default`
##   Keep.write(path, head, state)  one file, written beside the old one first; the old one is kept as .bak. "" when it worked, else a sentence
##   Keep.write_behind(path, head, state)   the same in a thread, while the game goes on. behind() says whether it is still at it, settle() waits for it and gives back what write() would have said.
##                                  write, read and erase wait by themselves, so nobody meets a half written file. head and state must be copies: nobody may change them any more
##   Keep.read(path) -> {ok, head, state, text}     a damaged file gives the one before it, or ok = false. Never an error

const MOST := 1e12                       ## no number in a tower comes near this
const DEEP := 8

static func _plain(v: Variant, depth := 0) -> bool:
	match typeof(v):
		TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_STRING_NAME, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_COLOR: return true
		TYPE_FLOAT: return is_finite(v) and absf(v) < MOST
		TYPE_ARRAY: return depth < DEEP and (v as Array).all(func(x): return _plain(x, depth + 1))
		TYPE_DICTIONARY: return depth < DEEP and (v as Dictionary).keys().all(func(k): return _plain(k, depth + 1) and _plain(v[k], depth + 1))
	return false

static func _names(o: Object, skip: Array) -> Array:
	return o.get_property_list().filter(func(p): return p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p.name).begins_with("_") and not skip.has(String(p.name))).map(func(p): return String(p.name))

static func of(o: Object, skip := []) -> Dictionary:
	var d := {}
	for n in _names(o, skip):
		var v: Variant = o.get(n)
		if _plain(v): d[n] = v.duplicate(true) if v is Dictionary or v is Array else v
	return d

static func into(o: Object, d: Variant, skip := []) -> void:
	if not d is Dictionary: return
	for n in _names(o, skip):
		if not d.has(n) or not _plain(d[n]): continue
		var was: Variant = o.get(n)
		if was is Array:                                   # the array object stays the same one, others may hold it
			var v: Array = fit(was, d[n])
			if not was.is_read_only() and (not was.is_typed() or v.all(func(x): return typeof(x) == was.get_typed_builtin())): was.assign(v)
		elif was == null or _same(was, d[n]): o.set(n, fit(was, d[n]) if was != null else d[n])

static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b): return true
	var num := [TYPE_INT, TYPE_FLOAT]; var word := [TYPE_STRING, TYPE_STRING_NAME]
	return typeof(a) in num and typeof(b) in num or typeof(a) in word and typeof(b) in word

## Keys that `d` does not know are kept: lists of faults and alarms start empty. An array that has entries by default keeps at least as many, each in the same shape.
static func fit(d: Variant, v: Variant) -> Variant:
	match typeof(d):
		TYPE_NIL: return v
		TYPE_DICTIONARY:
			if not v is Dictionary: return d.duplicate(true)
			var out: Dictionary = v.duplicate(true)
			for k in d: out[k] = fit(d[k], v[k]) if v.has(k) else (d[k].duplicate(true) if d[k] is Dictionary or d[k] is Array else d[k])
			return out
		TYPE_ARRAY:
			if not v is Array or v.size() < d.size(): return d.duplicate(true)
			if d.is_empty(): return v.duplicate(true)
			var l := []
			for i in v.size(): l.append(fit(d[mini(i, d.size() - 1)], v[i]))
			return l
		TYPE_INT: return int(v) if _same(d, v) and is_finite(v) and absf(v) < MOST else d
		TYPE_FLOAT: return float(v) if _same(d, v) and is_finite(v) and absf(v) < MOST else d
		TYPE_STRING: return String(v) if _same(d, v) else d
		TYPE_STRING_NAME: return StringName(v) if _same(d, v) else d
	return v if typeof(v) == typeof(d) else d

## Forgets entries the game does not know any more.
static func only(d: Dictionary, known: Array) -> void: for k in d.keys(): if not k in known: d.erase(k)

# ------------------------------------------------------------------ files
static var _job := -1                    ## the save that is being written in a thread
static var _said := [""]                 ## what it had to say
static func write_behind(path: String, head: Dictionary, state: Dictionary) -> void:
	settle(); var out := [""]; _said = out; _job = WorkerThreadPool.add_task(func() -> void: out[0] = _write(path, head, state), false, "save")
static func behind() -> bool: return _job >= 0 and not WorkerThreadPool.is_task_completed(_job)
static func settle() -> String:
	if _job >= 0: WorkerThreadPool.wait_for_task_completion(_job); _job = -1
	return _said[0]
static func write(path: String, head: Dictionary, state: Dictionary) -> String: settle(); return _write(path, head, state)
static func _write(path: String, head: Dictionary, state: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var body := JSON.stringify(JSON.from_native(state)); var text := JSON.stringify({"head": head, "sum": body.md5_text(), "state": body}, "", false)
	var tmp := path + ".tmp"; var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return "The airport could not be saved: %s." % error_string(FileAccess.get_open_error())
	var ok := f.store_string(text); f.flush(); f.close()
	if not ok or not _whole(tmp): DirAccess.remove_absolute(tmp); return "The airport could not be saved: the disk may be full."
	if _whole(path): DirAccess.remove_absolute(path + ".bak"); DirAccess.rename_absolute(path, path + ".bak")      # a damaged file must not push out the good one from before
	elif FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(tmp, path) != OK: return "The airport could not be saved: the file could not be replaced."
	return ""

static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_bytes(path).get_string_from_utf8()) != OK or not j.data is Dictionary: return {}
	var d: Dictionary = j.data
	return d if d.get("head") is Dictionary and d.get("state") is String and (d.state as String).md5_text() == str(d.get("sum", "")) else {}

static func _whole(path: String) -> bool: return not _parse(path).is_empty()

static func read(path: String) -> Dictionary:
	settle(); var there := false
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p): continue
		there = true; var d := _parse(p); if d.is_empty(): continue
		var j := JSON.new(); if j.parse(d.state) != OK or not j.data is Dictionary or not j.data.has("type"): continue
		var s: Variant = JSON.to_native(j.data)
		if s is Dictionary: return {"ok": true, "head": d.head, "state": s, "text": "" if p == path else "The last save was damaged. The one before it was opened instead."}
	return {"ok": false, "head": {}, "state": {}, "text": "The saved airport is damaged and cannot be opened." if there else ""}

static func erase(path: String) -> void:
	settle()
	for x in ["", ".bak", ".tmp"]: if FileAccess.file_exists(path + x): DirAccess.remove_absolute(path + x)
