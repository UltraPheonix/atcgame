extends RefCounted
## Career save files: JSON, one per slot, with a version number. Written to a temporary file first and then renamed, and the
## previous save is kept as .bak, so a crash or a full disk can never destroy a career.

const VERSION := 3
const SLOTS := 3
const MOST := 1e12                       ## no number in a career comes near this; larger ones are damage and would overflow

static func path(dir: String, slot: int) -> String:
	return dir.path_join("career.json" if slot == 1 else "career_%d.json" % slot)

## Returns "" when it worked, else a sentence for the player.
static func write(dir: String, slot: int, state: Dictionary) -> String:
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK: return "The save folder cannot be created."
	var p := path(dir, slot); var tmp := p + ".tmp"; var bak := p + ".bak"
	var text := JSON.stringify({"game": "halden-career", "version": VERSION, "saved": Time.get_datetime_string_from_system(), "summary": summary_of(state), "state": state}, "", false)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return "The career could not be saved: %s." % error_string(FileAccess.get_open_error())
	var ok := f.store_string(text); f.flush(); f.close()
	# read it back before the old one is touched: whole, and something that can be opened again
	if not ok or FileAccess.get_file_as_string(tmp).length() != text.length(): DirAccess.remove_absolute(tmp); return "The career could not be saved: the disk may be full."
	if _parse(tmp).is_empty(): DirAccess.remove_absolute(tmp); return "The career could not be saved: something in it cannot be written down. The last save is still there."
	if not _parse(p).is_empty():             # a damaged file must not push out the good copy from before
		if FileAccess.file_exists(bak): DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(p, bak)
	elif FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	if DirAccess.rename_absolute(tmp, p) != OK:
		if FileAccess.file_exists(bak): DirAccess.rename_absolute(bak, p)
		return "The career could not be saved: the file could not be replaced."
	return ""

static func _parse(p: String) -> Dictionary:
	if not FileAccess.file_exists(p): return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or not j.data is Dictionary: return {}
	var d: Dictionary = j.data
	if not d.get("state") is Dictionary: return {}
	return d

static func _num(v: Variant, or_else := 0.0) -> float:
	return clampf(v, -MOST, MOST) if v is float or v is int else or_else

static func _version(d: Dictionary) -> int:
	return int(_num(d.get("version", 1), 1.0))

## {ok, state, text, from_backup}. `text` explains to the player what happened when something was wrong.
static func read(dir: String, slot: int) -> Dictionary:
	var p := path(dir, slot)
	if not FileAccess.file_exists(p) and not FileAccess.file_exists(p + ".bak"): return {"ok": false, "text": "There is no career in this slot."}
	var d := _parse(p)
	if not d.is_empty():
		if _version(d) > VERSION: return {"ok": false, "text": "This career was saved by a newer version of the game."}
		return {"ok": true, "state": migrate(d.state, _version(d)), "text": "", "from_backup": false}
	d = _parse(p + ".bak")
	if not d.is_empty() and _version(d) <= VERSION:
		return {"ok": true, "state": migrate(d.state, _version(d)), "text": "The last save was damaged. The one before it was opened instead.", "from_backup": true}
	return {"ok": false, "text": "This save file is damaged and cannot be opened."}

static func summary_of(s: Dictionary) -> Dictionary:
	var st: Variant = s.get("stats")
	return {"name": str(s.get("name", "")), "day": int(_num(s.get("day"), 1.0)), "stage": clampi(int(_num(s.get("stage"), 1.0)), 1, 4), "cash": int(_num(s.get("cash"))), "reputation": _num(s.get("reputation")), "hours": _num(st.get("minutes") if st is Dictionary else 0.0) / 60.0}

## For the load screen: one entry per slot, {slot, used, damaged, name, day, stage, cash, reputation, hours, saved}.
static func slots(dir: String) -> Array:
	var out := []
	for i in range(1, SLOTS + 1):
		var p := path(dir, i); var d := _parse(p)
		if d.is_empty(): d = _parse(p + ".bak")
		var e := {"slot": i, "used": not d.is_empty(), "damaged": d.is_empty() and FileAccess.file_exists(p)}
		if not d.is_empty(): e.merge(summary_of(d.state)); e.saved = str(d.get("saved", ""))
		out.append(e)
	return out

static func erase(dir: String, slot: int) -> void:
	for x in ["", ".bak", ".tmp"]:
		var p := path(dir, slot) + str(x)
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)

## Brings an older state up to the present shape. Missing keys are filled in afterwards by fit().
static func migrate(s: Dictionary, from: int) -> Dictionary:
	s = s.duplicate(true)
	if from < 2: # version 1 kept the projects in one list and the equipment as plain model numbers
		if s.get("projects") is Array: s.projects_done = s.projects; s.erase("projects")
		if s.get("equipment") is Dictionary:
			for k in s.equipment:
				if not s.equipment[k] is Dictionary: s.equipment[k] = {"model": int(_num(s.equipment[k])), "condition": 80.0}
	if from < 3: # version 2 had one loan instead of a list
		if s.get("loan") is Dictionary and not s.loan.is_empty(): s.loans = [s.loan]
		s.erase("loan")
	return s

## Copies `v` into the shape of `d`: missing keys get their defaults, JSON's floats become ints again where the default is an int,
## and values of the wrong kind are replaced. `items` maps a key holding a list or map of dictionaries to the template of one entry.
static func fit(d: Variant, v: Variant, items := {}) -> Variant:
	match typeof(d):
		TYPE_DICTIONARY:
			if not v is Dictionary: return d.duplicate(true)
			var out := {}
			for k in d:
				if not v.has(k): out[k] = d[k].duplicate(true) if d[k] is Dictionary or d[k] is Array else d[k]
				elif items.has(k) and d[k] is Array: out[k] = (v[k] as Array).filter(func(x): return x is Dictionary).map(func(x): return fit(items[k], x, items)) if v[k] is Array else []
				elif items.has(k) and d[k] is Dictionary:
					out[k] = {}
					if v[k] is Dictionary:
						for q in v[k]: out[k][q] = fit(items[k], v[k][q], items)
					for q in d[k]:
						if not out[k].has(q): out[k][q] = d[k][q].duplicate(true)
				else: out[k] = fit(d[k], v[k], items)
			for k in v: # keys a newer or older version knows about are kept, not dropped
				if not out.has(k): out[k] = v[k]
			return out
		TYPE_INT: return int(_num(v, d))
		TYPE_FLOAT: return _num(v, d)
		TYPE_STRING: return v if v is String else d
		TYPE_BOOL: return v if v is bool else d
		TYPE_ARRAY: return v if v is Array else d.duplicate(true)
	return v
