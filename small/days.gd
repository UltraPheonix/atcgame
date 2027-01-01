class_name SmallDays
extends RefCounted
## What a day at the small airport brings: who comes and when, the weather, what goes wrong, and the letters. The same day of the same company is always the same day.

const TROUBLE := ["engine", "mute", "ill", "tyre", "birds"]
const OPENS := 7.0

## The plan for SmallField.day().
static func plan(co: Node) -> Dictionary:
	var day: int = co.s.day; var r: RandomNumberGenerator = co.rng("small", day); var has := func(id: String) -> bool: return co.growth.has(id)
	if day == 1: return {"waves": [[7.10, 1, true], [7.62, 2], [11.0, 2], [15.2, 2], [18.9, 2, true]], "large": [], "trouble": [], "closes": 21.0}
	var n := 2 + int(day >= 4) + int(has.call("stands_ga")); var j := func() -> float: return r.randf_range(-0.3, 0.3)
	var w := [[7.5 + j.call(), n], [10.9 + j.call(), 2 + int(day >= 6)], [14.6 + j.call(), n], [18.8, 2 + int(has.call("isl_approach")), true]]
	if has.call("isl_hangar"): w.append([12.8 + j.call(), 2])
	if not co.contracts.active("flying_club").is_empty(): w[1][1] += 2
	var large := []; if not co.contracts.active("harborlink").is_empty(): large = [8.7 + j.call(), 16.4 + j.call()]
	var bad := []; var k := seen_last(co); var pool := TROUBLE.filter(func(q: String) -> bool: return not q in k and (q != "ill" or day > 2)); if pool.is_empty(): pool = TROUBLE.duplicate()
	if day >= 2 and r.randf() < (1.0 if day in [2, 3] else 0.72): bad.append(pool.pop_at(r.randi() % pool.size()))
	if day >= 6 and r.randf() < 0.3 and not pool.is_empty(): bad.append(pool[r.randi() % pool.size()])
	w.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); return {"waves": w, "large": large, "trouble": bad, "closes": 21.0}
static func seen_last(co: Node) -> Array: return co.s.small.get("had", [])

## The sky and the wind of the day. Returns the name of the weather for the big picture (WeatherState.PRESETS).
static func weather(co: Node, f: SmallField) -> String:
	var r: RandomNumberGenerator = co.rng("sky", co.s.day); var w: String = co.calendar.weather() if co.s.day > 1 else "fair"; if not WeatherState.PRESETS.has(w): w = "fair"
	var west: bool = r.randf() < 0.62 or co.s.day == 1; f.wx.dir = r.randf_range(235.0, 300.0) if west else r.randf_range(65.0, 125.0); f.wx.kt = {"clear": r.randf_range(2.0, 9.0), "fair": r.randf_range(5.0, 13.0), "overcast": r.randf_range(7.0, 16.0), "rain": r.randf_range(10.0, 19.0)}.get(w, 8.0)
	f.wx.vis = {"overcast": 7.0, "rain": 4.0}.get(w, 10.0); f.wx.clouds = {"clear": "none", "fair": "few, at 4,000 feet", "overcast": "closed, at 3,000 feet", "rain": "closed, at 1,600 feet"}.get(w, "few"); f.wx.temp = float(co.calendar.temperature()) - 1.0; f.wx.qnh = {"clear": 30.14, "fair": 30.02, "overcast": 29.81, "rain": 29.62}.get(w, 30.0)
	f.rwy = "27" if west else "09"; f.mist_until = 0.0; if co.s.day > 2 and w in ["clear", "fair"] and r.randf() < 0.3: f.mist_until = r.randf_range(8.6, 10.2) * 3600.0; f.wx.vis = 2.0; f.wx.kt = 2.0
	return w

## Letters that come by themselves, newest first: {id, from, about, when, text}.
static func letters(co: Node) -> Array:
	var d: int = co.s.day; var o := []; var add := func(id: String, from: String, about: String, text: String) -> void: o.append({"id": id, "from": from, "about": about, "when": "", "text": text})
	var goal: Dictionary = preload("res://career/data/projects.gd").NEXT; var far: float = co.s.reputation
	if co.s.bought > 0: add.call("goal", "Vera", "Two airports", "You run two airports now. Your Build page asks where you work tomorrow, and the boat takes you there while you sleep.\n\nWhere you are not, I keep things going as well as I can. More comes in where you are.")
	elif far >= goal.reputation and co.s.stats.movements >= goal.planes and co.s.cash >= goal.cash: add.call("goal", "Halden County", "The big airport is for sale", "You have done what nobody here believed. The big airport across the bay can be yours, for %s. You can buy it on your Build page.\n\nMost of it is closed: one runway and the eastern gates are open, and you open the rest as you earn. The island stays yours. The boat goes over every evening, and Vera looks after the tower you are not in." % preload("res://career/ledger.gd").money(goal.cash))
	elif d >= 3: add.call("goal", "Halden County", "The big airport", "The big airport across the bay needs somebody new to run it. Show us that you can: a good name, %d planes, and %s in the bank.\n\nYou have handled %d planes so far." % [goal.planes, preload("res://career/ledger.gd").money(goal.cash), co.s.stats.movements])
	if d >= 2: add.call("rescue", "Fire and rescue", "The red phone", "Lift the red phone as soon as somebody is in trouble, not after the landing. Our engine needs a while to get to you, and the doctor comes from the village.\n\nIf somebody's engine stops, give them the nearer end of the runway.")
	if d >= 2: add.call("lamp", "Bay Center", "A plane without a radio", "Sooner or later somebody comes whose radio is dead. He flies his round and looks at your window.\n\nTake the signal lamp from its hook and hold it on him: green means he may land, red sends him around again.")
	add.call("center", "Bay Center", "Who sends whom", "Planes that fly by instruments come from us. We ring you before we send one.\n\nYou may keep us waiting, but not for long. And nobody of them leaves without a release: ring us, we give you ten minutes.")
	add.call("hello", "Halden County", "Your airport", "The island airport is yours now. We pay a little for every day on which somebody sits in the tower. The rest you earn: everybody who lands pays, and half of it again when they leave.\n\nThe field is open from 7 until 9 in the evening. Your bed is behind the desk."); return o
