class_name Logbook
extends RefCounted
## What stays between shifts.

static func read(path: String, empty: Variant) -> Variant:
	if not FileAccess.file_exists(path): return empty
	var j := JSON.new(); if j.parse(FileAccess.get_file_as_string(path)) != OK: return empty                      # a broken file: start a new one
	return j.data if typeof(j.data) == typeof(empty) else empty

static func write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".new", FileAccess.WRITE); if f == null: return
	f.store_string(JSON.stringify(data)); f.close(); DirAccess.rename_absolute(path + ".new", path)      # never half a file

# ================================================================== the player's own logbook
const FILE := "user://life/logbook.json"
const LEVELS := ["In training", "Rated", "Senior", "Expert", "Instructor"]
const HOURS := [1.0, 3.0, 8.0, 20.0]     ## at the desk before the next check shift
const NEED := [70.0, 76.0, 82.0, 87.0]   ## percent, in the last three shifts there and in the check shift itself
const DESK := {"DEL": "Delivery", "GND": "Ground", "TWR": "Tower", "APP": "Approach"}
const SHORT := 5.0                       ## minutes; less than this is not a shift

static func book() -> Dictionary: return read(FILE, {"shifts": 0, "hours": 0.0, "movements": 0, "desks": {}, "bests": {}, "last": []})
static func desk(b: Dictionary, d: String) -> Dictionary: return b.desks.get(d, {"shifts": 0, "hours": 0.0, "movements": 0, "rating": 0, "check": false})

## Desks where today's shift is the check shift.
static func checks(desks: Array) -> Array: var b := book(); return desks.filter(func(d): return desk(b, str(d)).check)

## Writes the shift down. Returns what the last page shows: {rows: [[left, right]], news: [text], hint}.
static func add(rep: Dictionary, desks: Array, day := "") -> Dictionary:
	var b := book(); var min_: float = rep.get("minutes", 0.0); var pct: float = rep.get("percent", 0.0); var news := []; var c: Dictionary = rep.get("counts", {})
	if min_ < SHORT or int(rep.get("handled", 0)) < 3 or desks.is_empty(): return {"rows": rows(b, desks), "news": [], "hint": ""}
	var mv: int = int(rep.get("landed", 0)) + int(rep.get("departed", 0)); b.shifts += 1; b.hours += min_ / 60.0; b.movements += mv
	var clean: bool = c.get("losses", 0) == 0 and c.get("incursions", 0) == 0 and c.get("crashes", 0) == 0
	b.last.append({"desks": desks, "day": day, "percent": pct, "safety": rep.get("safety", 0.0), "service": rep.get("service", 0.0), "accuracy": rep.get("accuracy", 0.0), "wait": rep.get("average_wait", 0.0), "clean": clean}); b.last = b.last.slice(-30)
	for d in desks:
		var x := desk(b, d); var was_check: bool = x.check; x.shifts += 1; x.hours += min_ / 60.0; x.movements += mv; var lv := int(x.rating); x.check = false
		if lv < NEED.size():
			if was_check and min_ >= 15.0:
				if pct >= NEED[lv] and clean: x.rating = lv + 1; news.append("Check shift passed: %s at %s." % [LEVELS[lv + 1], DESK[d]]); lv += 1
				else: news.append("Check shift at %s not passed yet: %s. Work one more good shift and try again." % [DESK[d], "%d points are needed" % NEED[lv] if pct < NEED[lv] else "nobody may come too close"])
			elif was_check: x.check = true
			elif lv < NEED.size() and x.hours >= HOURS[lv]:
				var l: Array = b.last.filter(func(s): return s.desks.has(d)).slice(-3)
				if l.size() == 3 and l.all(func(s): return s.percent >= NEED[lv]) and l[-1].clean: x.check = true; news.append("Your next shift at %s is a check shift for %s." % [DESK[d], LEVELS[lv + 1]])
		b.desks[d] = x
	for k in [["points", float(rep.get("points", 0)), "points in one shift"], ["movements", float(mv), "landings and takeoffs in one shift"], ["streak", float(rep.get("best_streak", 0)), "clean calls in a row"]]:
		if k[1] > float(b.bests.get(k[0], 0.0)):
			if b.shifts > 1 and b.bests.has(k[0]): news.append("Personal best: %d %s." % [int(k[1]), k[2]])
			b.bests[k[0]] = k[1]
	write(FILE, b); return {"rows": rows(b, desks), "news": news, "hint": str(rep.get("chain_hint", "")) if str(rep.get("chain_hint", "")) != "" else hint(b, desks)}

static func time_text(h: float) -> String: return "%d h %02d min" % [int(h), int(fposmod(h, 1.0) * 60.0)] if h >= 1.0 else "%d min" % int(h * 60.0)

static func rows(b: Dictionary, desks: Array) -> Array:
	var out := [["Shifts and hours", "%d, %s" % [int(b.shifts), time_text(b.hours)]], ["Landings and takeoffs", str(int(b.movements))]]
	for d in desks: var x := desk(b, d); out.append([DESK.get(d, d), LEVELS[int(x.rating)] + (", check shift next" if x.check else "")])
	return out

## The weakest part of the last five shifts at these desks, with its number. Nothing is said before there are three.
static func hint(b: Dictionary, desks: Array) -> String:
	var l: Array = b.last.filter(func(s): return desks.any(func(d): return s.desks.has(d))).slice(-5); if l.size() < 3: return ""
	var avg := func(k: String) -> float: return l.reduce(func(sum, s): return sum + float(s[k]), 0.0) / l.size()
	var weak := {"safety": avg.call("safety") - 4.0, "service": avg.call("service"), "accuracy": avg.call("accuracy")}; var w: String = weak.keys()[0]
	for k in weak: if weak[k] < weak[w]: w = k
	if weak[w] >= 93.0: return "Your last %d shifts were even and good. A second desk would teach you more now." % l.size()
	match w:
		"safety": return "In your last %d shifts the distance between planes cost you the most. Look at the pair that will be closest in two minutes, not at the one that calls." % l.size()
		"service": return "In your last %d shifts pilots waited %d seconds on average. Answer first, even with \"stand by\", then sort it out." % [l.size(), int(avg.call("wait"))]
	return "In your last %d shifts wrong words cost you the most. Read along when the pilot repeats an order, above all runway and height." % l.size()
