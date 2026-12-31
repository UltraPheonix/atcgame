extends RefCounted
## The choices for one word of the sentence, on the lower half of the radio glass of a desk (panels/talk_page.gd): which keys stand there and in how many columns. What can stand in a blank comes from
## ui/composer.gd and core/instruction_book.gd. The value that stands in the sentence now is always among the keys, also one that the game has filled in itself (heading 275, height 2,500).
##
## of() gives a list of blocks, one below the other: {label, cols, left (words at the left of a key, not in its middle), keys: [{id, t, do, on, off, note}], more (it may be shown in pages)},
## or side by side: {beside: [{label, cols, keys, w}]}. inline: the label stands in the place of the first key, not above.

const Words := preload("res://panels/talk_words.gd")
const Route := preload("res://panels/work_route.gd")
## Parts that are chosen on one page, because they are one thought
const WITH := {"TAXI/runway": ["entry"], "TAXI/entry": ["runway"], "CONTACT/pos": ["freq"], "CONTACT/freq": ["pos"], "GIVE_WAY/to": ["side"], "GIVE_WAY/side": ["to"], "EXIT/side": ["name"], "EXIT/name": ["side"], "SPEED/kt": ["until"], "SPEED/way": ["until"], "APPROACH/kind": ["runway"], "APPROACH/runway": ["kind"],
	"TRAFFIC/clock": ["nm", "dir"], "TRAFFIC/nm": ["clock", "dir"], "TRAFFIC/dir": ["clock", "nm"], "RADAR_CONTACT/nm": ["dir"], "RADAR_CONTACT/dir": ["nm"], "RADAR_CONTACT/approach": ["runway"], "RADAR_CONTACT/runway": ["approach"], "ALTITUDE/way": ["ft"]}
## A choice in the words of the glass, where the label of the book is too short or too long: "order/part/value"
const LABEL := {"HEADING/reason/final": "Final approach", "CROSS/after/": "It goes on", "CROSS/after/short": "Hold short of the next", "CROSS/after/ground": "Contact Ground", "traffic/": "Nobody", "traffic/departing": "One takes off", "traffic/landing": "One has landed", "traffic/crossing": "One crosses", "final/0": "Nobody", "wake/": "Nobody", "turn/L": "Left", "turn/R": "Right", "turn/": "Only the heading",
	"until/advised": "Until you say so", "until/five": "Until 5 mile final", "until/ten": "Until 10,000 feet", "kind/VIS": "Visual", "kt/-1": "Normal speed", "short/": "Nothing", "reason/runway": "Runway is not free", "reason/spacing": "Too close behind", "then/arrival": "Resume the arrival", "then/vectors": "Vectors to final", "then/departure": "Resume the departure"}

static func same(a: Variant, b: Variant) -> bool: return a != null and b != null and str(a) == str(b)
static func keys_of(t: String, k: String) -> Array: return [k] + WITH.get("%s/%s" % [t, k], [])

static func of(p: Control, c: Dictionary, s: Dictionary) -> Array:
	var b: Node = p.brain; var t := str(c.t); var k := str(s.key); var a: Aircraft = b.ac
	match str(s.kind):
		"wind": return _wind(p, c, s)
		"route": return _route(p, b, c)
		"altimeter", "code": return _digits(p, b, c, s)
		"altitude" when s.options.is_empty(): return _height(p, c, s)
	if t == "TRAFFIC" and k in ["clock", "nm", "dir"]:
		return [{"beside": ["clock", "nm", "dir"].map(func(q): var z: Dictionary = b.slot(c, q); return {"label": {"clock": "O\u2019clock", "nm": "Miles", "dir": "It flies"}[q], "cols": 2 if q == "dir" else 3, "w": 0.0 if q == "dir" else 220.0, "keys": _keys(p, c, z, options(b, c, z, a, 12), q == k)})}]
	var out := []
	for q: String in keys_of(t, k):
		var z: Dictionary = b.slot(c, q); if z.is_empty(): continue
		var l := options(b, c, z, a); if l.is_empty(): continue
		out.append_array(_block(p, c, z, l, q == k))
	if out.is_empty(): out.append({"label": "Choose the %s first" % ("stand" if t == "TAXI_GATE" else "runway") if k in ["entry", "route", "exit", "at", "name"] and not c.has("runway") else "There is nothing to choose from now", "cols": 1, "keys": []})
	return out

## What can stand in a blank, the value of now among it
static func options(b: Node, c: Dictionary, s: Dictionary, a: Aircraft, most := 0) -> Array:
	var l: Array = s.options.duplicate(); var k := str(s.key)
	match str(s.kind):
		"heading": l = range(10, 361, 10).map(func(n): return {"value": n, "label": "%03d" % n}) + l.filter(func(o): return float(o.value) <= 0.0)
		"letter": l = range(26).map(func(i): return {"value": String.chr(65 + i), "label": String.chr(65 + i)})
		"miles": if l.is_empty(): l = (range(1, 13) if most > 0 else range(1, 21) + [25, 30, 35, 40]).map(func(n): return {"value": n, "label": str(n)})
		"speed": if l.is_empty(): l = range(140, 251, 10).map(func(n): return {"value": n, "label": str(n)}) + [{"value": -1, "label": "Normal speed"}]
		"traffic": l = _planes(l, a)
		"runway": l.sort_custom(func(x, y): return ["09L", "27R", "09R", "27L"].find(str(x.value)) < ["09L", "27R", "09R", "27L"].find(str(y.value))); l = l.filter(func(o): return str(o.get("note", "")) == "In use") + l.filter(func(o): return str(o.get("note", "")) != "In use")
	if k == "short": l = l.filter(func(o): return same(o.value, c.get("short")) or not Airport.RWY.has(str(o.value)) or str(o.value) == StripLogic.active_end(str(Airport.RWY[o.value].pair)))      # one name for each runway: the end in use
	if c.has(k) and not l.any(func(o): return same(o.value, c[k])): # what the game has filled in can always be chosen again
		var o := {"value": c[k], "label": InstructionBook.value_text(s, c[k])}; var at := l.size()
		if c[k] is int or c[k] is float: for i in range(l.size() - 1, -1, -1): if (l[i].value is int or l[i].value is float) and float(l[i].value) > float(c[k]): at = i
		l.insert(at, o)
	return l

## Planes: name, type and how far away, the nearest first
static func _planes(l: Array, a: Aircraft) -> Array:
	var out := []; var none := []
	for o: Dictionary in l:
		var q := Phraseology.find_aircraft(o.value) if str(o.value) != "" else null; if q == null: none.append(o); continue
		var d := Units.dist_h(q.pos, a.pos); out.append({"value": o.value, "label": q.callsign, "d": d, "note": "%s, %s" % [q.type, "%d m" % int(snappedf(d, 50.0)) if a.on_ground and q.on_ground else "%.1f mi" % (d / Units.M_PER_NM)]})
	out.sort_custom(func(x, y): return x.d < y.d); return none + out

static func label(c: Dictionary, s: Dictionary, o: Dictionary) -> String:
	var k := str(s.key); var t := str(LABEL.get("%s/%s/%s" % [c.t, k, str(o.value)], LABEL.get("%s/%s" % [k, str(o.value)], ""))); if t != "": return t
	t = str(o.label).trim_suffix(" kt").trim_prefix("Stand ").replace(" mile final", " mi"); if s.kind == "altitude" and (o.value is int or o.value is float): t = UiKit.thousands(int(o.value))
	if k == "freq": t = _desk_of(t) + full(t)
	if k == "dir": t = t.trim_suffix("bound")
	if k == "dest" and str(o.get("note", "")) != "": t = str(o.note)
	return t
static func full(f: String) -> String: return load("res://panels/talk_sentence.gd").full(f)
static func _desk_of(f: String) -> String:
	for p: StringName in Airport.FREQ: if str(Airport.FREQ[p]) == f and PanelCommon.DESK.has(p): return PanelCommon.desk_name(p) + " "
	return ""

static func _keys(p: Control, c: Dictionary, s: Dictionary, l: Array, main: bool) -> Array:
	var k := str(s.key); var pre := "opt_" if main else "opt_%s_%s_" % [c.t, k]; var has := c.has(k)
	return l.map(func(o): return {"id": pre + str(o.value), "t": label(c, s, o), "note": _note(s, o), "do": p.put.bind(str(c.t), k, o.value), "on": has and same(o.value, c[k])})
static func _note(s: Dictionary, o: Dictionary) -> String:
	var n := str(o.get("note", "")); if s.key == "entry" or s.key == "name": return n.replace(" available", "").get_slice(",", 0)
	if s.kind == "traffic" or s.key in ["sid", "fix", "signal"]: return n.replace(" nm", " miles")
	if s.kind == "runway": return "in use" if n == "In use" else ""
	if s.key == "dest": return str(o.label) if n != "" else ""
	return n.to_lower() if s.key == "stand" and n != "Gate" else ""

## The choices for one part: as many columns as its words need
static func _block(p: Control, c: Dictionary, s: Dictionary, l: Array, main: bool) -> Array:
	var keys := _keys(p, c, s, l, main); var title: String = "" if main else Words.title(str(c.t), str(s.key))
	match str(s.kind):
		"heading":
			var out := [{"label": title, "cols": 9, "keys": keys.filter(func(q): return q.t.length() == 3 and int(q.t) % 10 == 0)}]; var v := roundi(float(c.get(s.key, -1))); var mid: int = v if v > 0 else roundi(p.brain.ac.heading / 5.0) * 5; var five := []
			if v > 0 and v % 5 != 0: five.append(v)
			for i in range(0, 12): for d: int in [mid - posmod(mid, 10) + 5 + i * 10, mid - posmod(mid, 10) - 5 - i * 10]: var h := posmod(d, 360); if five.size() < 9 and not h in five: five.append(h)
			five.sort(); out.append({"label": "", "cols": 9, "keys": five.map(func(h): return {"id": "opt_%d" % h, "t": "%03d" % h, "do": p.put.bind(str(c.t), str(s.key), h), "on": h == v})})
			var words := keys.filter(func(q): return q.t.length() > 3); if not words.is_empty(): out.append({"label": "", "cols": 3, "left": true, "keys": words})
			return out
		"letter": return [{"label": title, "cols": 9, "keys": keys}]
		"miles": return [{"label": title, "cols": 8 if keys.size() <= 24 else 9, "keys": keys}]
		"runway": return [{"label": title, "cols": 4, "left": true, "keys": keys}]
		"speed":
			var n := keys.filter(func(q): return q.t.is_valid_int()); return [{"label": title, "cols": 6, "keys": n}, {"label": "", "cols": 3, "left": true, "keys": keys.filter(func(q): return not q.t.is_valid_int())}]
	var w := 0.0; for q in keys: w = maxf(w, UiKit.width(q.t, 24, true) + (UiKit.width(q.note, 24) + 18.0 if q.note != "" else 0.0))
	var short: bool = keys.all(func(q): return q.t.length() <= 6 and q.note == ""); var cols := clampi(int((796.0 + 8.0) / (w + 28.0 + 8.0)), 1, 3)
	if short: cols = clampi(int(804.0 / (maxf(w + 28.0, 76.0) + 8.0)), 3, 7)
	return [{"label": title, "cols": cols, "left": not short, "keys": keys, "more": keys.size() > cols * 3}]

# ------------------------------------------------------------------ the ones that need more than one touch
## Where it comes from and how strong it is: two touches, and then it is done. p.half keeps the first one.
static func _wind(p: Control, c: Dictionary, s: Dictionary) -> Array:
	var v: Dictionary = p.half if not p.half.is_empty() else c.wind if c.get("wind") is Dictionary else {}; var dir := int(v.get("dir", -1)); var kt := int(v.get("kt", -1)); var gust := int(v.get("gust", 0)); var put: Callable = p.put_half
	var dirs := range(10, 361, 10); var kts := range(3, 26); if kt > 25: kts.append(kt)
	var two := {"beside": [{"label": "From", "cols": 6, "w": 392.0, "keys": dirs.map(func(d): return {"id": "opt_dir_%d" % d, "t": "%03d" % d, "do": put.bind("wind", "dir", d), "on": d == dir and kt != 0})},
		{"label": "Knots", "cols": 5, "w": 0.0, "keys": [{"id": "opt_calm", "t": "Calm", "do": p.put.bind(str(c.t), "wind", {"dir": 0, "kt": 0, "gust": 0}), "on": kt == 0}] + kts.map(func(n): return {"id": "opt_kt_%d" % n, "t": str(n), "do": put.bind("wind", "kt", n), "on": n == kt})}]}
	var g := [0]; for n in [15, 20, 25, 30, 35, 40, 45] + ([gust] if gust > 0 and gust % 5 != 0 else []): if n > maxi(kt, 0) + 4 or n == gust: g.append(n)
	g.sort(); return [two, {"label": "Gusts", "inline": true, "cols": 9, "keys": g.map(func(n): return {"id": "opt_gust_%d" % n, "t": "None" if n == 0 else str(n), "do": put.bind("wind", "gust", n), "on": n == gust and kt > 0})}]

## The height of another plane: thousands and hundreds
static func _height(p: Control, c: Dictionary, s: Dictionary) -> Array:
	var k := str(s.key); var v: Dictionary = p.half; if v.is_empty() and c.has(k): v = {"th": int(c[k]) / 1000, "hu": int(c[k]) % 1000 / 100}
	return [{"label": "Thousands of feet", "cols": 9, "keys": range(0, 18).map(func(n): return {"id": "opt_th_%d" % n, "t": str(n), "do": p.put_half.bind(k, "th", n), "on": n == int(v.get("th", -1))})},
		{"label": "Hundreds", "cols": 5, "keys": range(0, 10).map(func(n): return {"id": "opt_hu_%d" % n, "t": str(n * 100) if n > 0 else "0", "do": p.put_half.bind(k, "hu", n), "on": n == int(v.get("hu", -1))})}]

## Digits to type, and the values that are at hand
static func _digits(p: Control, b: Node, c: Dictionary, s: Dictionary) -> Array:
	var k := str(s.key); var v: Variant = c.get(k); var out := []; var near := []
	if s.kind == "altimeter" and v != null: near = range(int(v) - 2, int(v) + 3).map(func(n): return {"id": "opt_%d" % n, "t": "%.2f" % (n / 100.0), "do": p.put.bind(str(c.t), k, n), "on": n == int(v)})
	if s.kind == "code":
		for o in s.options: near.append({"id": "opt_%s" % str(o.value), "t": str(o.value), "note": str(o.get("note", "")).to_lower().replace("new code", "new").replace("on the strip", "in the plan"), "do": p.put.bind(str(c.t), k, o.value), "on": same(o.value, v)})
		if v != null and not near.any(func(q): return q.on): near.append({"id": "opt_%s" % str(v), "t": str(v), "do": p.put.bind(str(c.t), k, v), "on": true})
		near = near.slice(0, 2) + [{"id": "new_code", "t": "Give a new code", "do": p.new_code}]
	if not near.is_empty(): out.append({"label": "", "cols": 5 if s.kind == "altimeter" else 3, "left": s.kind == "code", "keys": near})
	var pad := []
	for ch: String in ["1", "2", "3", "4", "5", "\u2190", "6", "7", "8", "9", "0"]:
		if ch == "\u2190": pad.append({"id": "pad_back", "t": "Undo", "do": func(): b.entry = b.entry.left(-1); b.changed(), "off": b.entry == ""}); continue
		pad.append({"id": "pad_" + ch, "t": ch, "do": b.type_char.bind(ch), "off": s.kind == "code" and ch in ["8", "9"]})
	out.append({"label": "Or type it, four digits" if not near.is_empty() else "Type it, four digits", "cols": 6, "keys": pad}); return out

## The two or three ways that make sense, then letter by letter
static func _route(p: Control, b: Node, c: Dictionary) -> Array:
	var out := []; var l: Array = b.route_options(); var now: Variant = c.get("route"); var ways := []; var i := 0
	for o: Dictionary in l:
		var via := _letters(o.get("via", []), c); ways.append({"id": "way_%d" % i, "t": ", ".join(via) if not via.is_empty() else "Straight there", "note": "%.1f km" % (Airport.route_length(o.value) / 1000.0), "do": p.put.bind(str(c.t), "route", o.value), "on": same(o.value, now)}); i += 1
	if now is Array and not now.is_empty() and not ways.any(func(w): return w.on): ways.push_front({"id": "way_now", "t": ", ".join(_letters(c.get("via", []), c)), "note": "%.1f km" % (Airport.route_length(now) / 1000.0), "do": p.put.bind(str(c.t), "route", now), "on": true})
	if ways.is_empty(): return [{"label": "Choose the %s first" % ("stand" if c.t == "TAXI_GATE" else "holding point"), "cols": 1, "keys": []}]
	var wide := 0.0; for w in ways: wide = maxf(wide, UiKit.width(w.t, 24, true) + UiKit.width(w.note, 24) + 46.0)
	out.append({"label": "", "cols": clampi(int(804.0 / (wide + 8.0)), 1, 3), "left": true, "keys": ways.slice(0, 4)})
	var drawn: Array = c.get("_drawn", []); var via := _letters(c.get("via", []), c); var names := SurfaceRoute.names().filter(func(n): return _in_field(n)); names.sort(); var keys := []
	for n: String in names: keys.append({"id": "letter_" + n, "t": n, "do": p.letter.bind(n), "off": n in via and not n in drawn, "on": n in drawn})
	keys.append({"id": "undo", "t": "Undo", "do": p.undo_letter, "off": drawn.is_empty()})
	out.append({"label": "Or by way of" if drawn.is_empty() else "Then by way of", "cols": 8, "keys": keys}); return out
static func _letters(via: Array, c: Dictionary) -> Array:
	var l := via.map(func(n): return str(n)); if not l.is_empty() and l[-1] == str(c.get("entry", "")): l.pop_back()
	return l
static var _there := {}
static func _in_field(n: String) -> bool:
	if _there.is_empty(): for k in Airport.edges: _there[str(Airport.edges[k].name)] = true
	return _there.has(n)

# ------------------------------------------------------------------ Delivery: the plan, and a free radar code
## [what is true about this part of a clearance, does it speak against what stands in the sentence?]. A plan can carry mistakes: to see them is up to the player, and the colour only helps as long as the game does.
static func fact(b: Node, k: String, c: Dictionary) -> Array:
	var a: Aircraft = b.ac; var v: Variant = c.get(k); var help: bool = b.help() != "expert"
	match k:
		"dest": return [PanelCommon.city(a.destination, a.dest_name if a.dest_name != "" else a.destination), help and v != null and str(v) != a.destination]
		"sid": return ["by " + a.fix if a.fix != "" else "", help and v != null and Airport.DEP_FIXES.has(a.fix) and str(v) != Airport.DEP_FIXES[a.fix].sid]
		"cruise": var east := fposmod(_course(a), 360.0) < 180.0; return ["%s, so %s" % ["east" if east else "west", "odd: 310, 330" if east else "even: 320, 340"], help and v != null and ((int(v) / 10) % 2 == 1) != east]
		"squawk": var l := same_code(a, str(v if v != null else a.squawk)); return ["nobody else has it" if l.is_empty() else l[0].callsign + " has it too", help and not l.is_empty()]
	return ["", false]
static func _course(a: Aircraft) -> float:
	if a.tags.has("course"): return float(a.tags.course)
	var q: Dictionary = load("res://sim/flight_plans.gd").airports().get(a.destination, {}); return float(q.bearing) if q.has("bearing") else Units.bearing(Vector3.ZERO, Airport.fix_pos(a.fix)) if Airport.FIXES.has(a.fix) else 90.0
static func same_code(a: Aircraft, code: String) -> Array: return Sim.aircraft.filter(func(o): return o != a and o.squawk == code and code != "" and o.phase != Aircraft.Phase.ARRIVED)

## A code nobody else has. One that is free stays: the computer never swaps it without a reason.
static func new_code(b: Node) -> void:
	var a: Aircraft = b.ac; var plan := str(a.tags.get("plan", {}).get("squawk", "")); var code := ""; b.editing = "CLEARANCE"
	if same_code(a, a.squawk).is_empty() and (plan == "" or plan == a.squawk): code = a.squawk; b.flash("%s is free: the computer keeps it" % code)
	elif plan != "" and plan != a.squawk: code = plan
	else: for i in 200: if code == "" or not Sim.aircraft.all(func(o): return o.squawk != code): code = "%d%d%d%d" % [randi_range(1, 6), randi_range(0, 7), randi_range(0, 7), randi_range(1, 7)]
	b.set_value("squawk", code)
