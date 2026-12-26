extends RefCounted
## Career files: round trip, damaged file, half-written file, old versions, missing and odd values, three slots.

const Company := preload("res://career/company.gd")
const Save := preload("res://career/save_file.gd")
const Sample := preload("res://career/sample_report.gd")
const DIR := "user://career_save_test"
var f := []
var parts := 0

func run() -> Array:
	DirAccess.make_dir_recursive_absolute(DIR); _clean()
	for t in [_round_trip, _damaged, _old, _odd, _slots]: t.call()
	_clean(); DirAccess.remove_absolute(DIR)
	if parts != 5: f.append("only %d of 5 parts ran to the end (script error above)" % parts)
	return f

func ok(c: bool, text: String) -> void:
	if not c: f.append(text)

func _clean() -> void:
	for x in DirAccess.get_files_at(DIR): DirAccess.remove_absolute(DIR + "/" + x)

func co() -> Node:
	var c: Node = Company.new(); c.save_dir = DIR; c.autosave = false; return c

## A lively state: people, contracts, loans, projects, challenges, history.
func lively(slot := 1) -> Node:
	var c := co(); c.new_game(slot, {"seed": 5, "guide": false, "name": "Halden \"Bay\" ø", "owner": "Zoë"})
	for id in c.growth.Projects.P:
		if c.growth.Projects.P[id].stage < 3: c.growth.finish(id)
	c.s.stage = 3; c.s.cash = 90000; c.s.reputation = 63.5; c.people.refresh_pool(true); c.people.hire(c.s.pool[0].id); c.people.hire(c.s.pool[0].id); c.bank.borrow(20000, 20)
	c.contracts.answer(c.contracts.add_offer("bellwether").id, "accept"); c.contracts.add_offer("shops"); c.growth.start("gates_east"); c.calendar.announce("storm", c.s.day + 2); c.calendar.set_option("minutes", 20)
	for i in 6: c.apply_report(Sample.make(c.begin_shift(), "average", c.rng("p", c.s.day)))
	return c

func _round_trip() -> void:
	var a := lively(); var r: Dictionary = a.save(); ok(r.ok, "save: %s" % r.text)
	var b := co(); r = b.load_game(1); ok(r.ok and r.text == "", "load: %s" % r.text)
	var diff := _diff(a.s, b.s, "s"); ok(diff == "", "not the same after loading: " + diff)
	diff = _diff(a.shift_config(), b.shift_config(), "cfg"); ok(diff == "", "the next shift is different after loading: " + diff)
	# both go on in the same way
	for i in 5:
		for c in [a, b]: c.apply_report(Sample.make(c.begin_shift(), "average", c.rng("p", c.s.day)))
	diff = _diff(a.s, b.s, "s"); ok(diff == "", "a loaded career goes on differently: " + diff)
	# closed in the middle of a shift: the same day again
	a.begin_shift(); a.save(); var c := co(); r = c.load_game(1); ok(r.ok and c.s.phase == "office" and c.s.day == a.s.day and r.text != "", "file from the middle of a shift")
	ok(not FileAccess.file_exists(Save.path(DIR, 1) + ".tmp"), "a temporary file stays behind"); ok(FileAccess.get_file_as_bytes(Save.path(DIR, 1)).size() < 400000, "the file is large")
	a.free(); b.free(); c.free(); parts += 1

## The first difference between two states, types included.
func _diff(a: Variant, b: Variant, where: String) -> String:
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k): return "%s.%s is missing" % [where, k]
			var d := _diff(a[k], b[k], "%s.%s" % [where, k]); if d != "": return d
		for k in b: if not a.has(k): return "%s.%s is new" % [where, k]
		return ""
	if a is Array and b is Array:
		if a.size() != b.size(): return "%s has %d items, not %d" % [where, b.size(), a.size()]
		for i in a.size():
			var d := _diff(a[i], b[i], "%s[%d]" % [where, i]); if d != "": return d
		return ""
	if (a is int or a is float) and (b is int or b is float): return "" if absf(float(a) - float(b)) < 0.0001 * maxf(1.0, absf(float(a))) else "%s: %s, %s" % [where, a, b]
	return "" if str(a) == str(b) else "%s: %s, %s" % [where, a, b]

func _write(slot: int, text: String) -> void:
	var h := FileAccess.open(Save.path(DIR, slot), FileAccess.WRITE); h.store_string(text); h.close()

func _damaged() -> void:
	_clean(); var a := lively(); a.save(); var day: int = a.s.day; a.apply_report(Sample.make(a.begin_shift(), "average", a.rng("p", day))); a.save()
	var whole := FileAccess.get_file_as_string(Save.path(DIR, 1))
	for bad in [whole.left(whole.length() / 2), "", "{\"version\": 3}", "[1, 2]", "not json at all"]:
		_write(1, bad); var b := co(); var r: Dictionary = b.load_game(1)
		ok(r.ok and b.s.day == day and r.text != "", "damaged file '%s': the copy from before is not used (%s)" % [bad.left(12), r.text]); b.free()
	DirAccess.remove_absolute(Save.path(DIR, 1)); var m := co(); ok(m.load_game(1).ok, "the file itself is gone, the copy is there"); m.free()
	_clean(); _write(1, whole.left(500)); var c := co(); var q: Dictionary = c.load_game(1); ok(not q.ok and q.text != "" and not c.active, "a damaged file without a copy must say so"); ok(c.new_game(1, {"seed": 2}).ok, "a new game over a damaged file")
	c.save_dir = "/proc/nowhere"; ok(not c.save().ok, "a write that fails must say so"); c.free(); a.free(); parts += 1

func _old() -> void:
	_clean()
	_write(1, JSON.stringify({"version": 1, "state": {"name": "Old One", "day": 14, "stage": 2, "cash": 5200, "reputation": 41, "projects": ["runway_lights", "apron_regional", "small_tower"], "equipment": {"radio": 2, "display": 1, "lights": 1}}}))
	var a := co(); var r: Dictionary = a.load_game(1); ok(r.ok, "version 1: %s" % r.text)
	ok(a.s.day == 14 and a.s.stage == 2 and a.s.cash == 5200 and a.growth.has("small_tower") and a.s.equipment.radio.model == 2 and a.s.equipment.radio.condition > 0.0, "version 1 loses things")
	ok(a.begin_shift().rate > 5.0 and a.apply_report(Sample.make(a.shift, "average", a.rng("p", 1))).ok, "version 1 cannot be played")
	_write(2, JSON.stringify({"version": 2, "state": {"name": "Old Two", "day": 9, "stage": 1, "cash": -100, "loan": {"left": 1500.0, "daily": 100, "days_left": 15, "amount": 2000}}}))
	r = a.load_game(2); ok(r.ok and a.s.loans.size() == 1 and a.bank.debt() == 1500 and a.s.loans[0].id > 0, "version 2: the loan %s" % str(a.s.loans)); ok(a.bank.repay(a.s.loans[0].id, 0).ok == (a.s.cash >= 1500), "version 2: repay")
	_write(3, JSON.stringify({"version": 99, "state": {"day": 3}})); r = a.load_game(3); ok(not r.ok and r.text != "", "a file from a newer version must be refused with a reason"); ok(FileAccess.file_exists(Save.path(DIR, 3)), "and must not be deleted")
	a.free(); parts += 1

## Every key taken away once, and values of the wrong kind: always playable.
func _odd() -> void:
	var a := lively(); var whole: Dictionary = JSON.parse_string(JSON.stringify(a.s))
	for k in whole:
		for v in [null, 7, "x", [], {}, [3, "y", {}]]:
			var d := whole.duplicate(true)
			if v == null: d.erase(k)
			else: d[k] = v
			var c := co(); c.use_state(d); var r: Dictionary = {}
			c.s.phase = "office"; c.advice(); c.plan(); r = c.apply_report(Sample.make(c.begin_shift(), "weak", c.rng("p", 1)))
			ok(r.get("ok", false) and r.has("next"), "%s = %s: cannot be played" % [k, v]); c.free()
	a.free(); parts += 1

func _slots() -> void:
	_clean(); var a := co(); var l: Array = a.slots(); ok(l.size() == 3 and l.all(func(x): return not x.used), "three empty slots")
	a.new_game(2, {"seed": 3, "name": "Second"}); a.save(); l = a.slots(); ok(l[1].used and l[1].name == "Second" and not l[0].used, "slot 2"); a.erase(2); ok(not a.slots()[1].used and DirAccess.get_files_at(DIR).is_empty(), "erase")
	a.free(); parts += 1
