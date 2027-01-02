extends RefCounted
## The tower guidebook: its text, its numbers and how to find a page. No nodes, no drawing (that is guide_view.gd).
##   const Book := preload("res://guide/book.gd")
##   Book.pages()               id -> {id, title, chapter, blocks}, in reading order
##   Book.now()                 what is wrong in the tower at this moment: [{id, why, level}], worst first
##   Book.search("radio")       page ids, best first
##   Book.page_for("t_power_cut")
##
## The text lives in guide/pages/*.txt, one file per chapter, first line "# Chapter title":
##   === id | Title              a new page                 ## Heading       1. step       - point
##   > tip      ! warning        " Who | radio words        = left | right   a row; "= left > page_id | right" makes it a link
##   -> page_id                  link to another page       @picture args    drawn by guide_view.gd
##   ~ step_id | more words      what to add to a step of Startup.STEPS      @@ group  a page made from Startup.STEPS     @@now  the live page
## Inside a line: *Label* = printed exactly like that on a switch or screen (tests/guide_test.gd looks it up in the code), [E] = a key, [[name]] = a number from facts().
## A new page needs only text here. A new trouble in SystemTrouble or FieldTrouble needs a page "t_<kind>" or "f_<kind>":
## the test tells you. @@machines makes one by itself for every trouble of SystemTrouble that has no text here but stands in systems/machines/book.gd.

const CHAPTERS := [["start", "Start here", Color("2f6f9f")], ["company", "Your company", Color("3f6b3a")], ["stations", "Stations", Color("2e7d5b")], ["boss", "Boss table", Color("8a4b2a")], ["machines", "Machines", Color("b0651d")], ["dark", "Start-up", Color("6a4c93")],
	["trouble", "Trouble", Color("b8352f")], ["radio", "Radio talk", Color("1d7f87")], ["words", "Words", Color("6b6f3a")]]
const GROUP := {"power": "Electricity", "computers": "Computers", "radios": "Radios", "weather": "Weather", "radar": "Radar", "lights": "Runway lights", "beams": "Landing beams", "checks": "Last checks"}
const LEARN := {"power": ["power", "batteries"], "computers": ["computers", "cooling"], "radios": ["radios"], "weather": ["weather"], "radar": ["radar"], "lights": ["lights"], "beams": ["beams"], "checks": ["alarms"]}
## alarm of the building -> page
const ALARM := {"mains": "t_power_cut", "gen_fail": "t_power_cut_gen_fails", "gen2_fail": "batteries", "battery_low": "batteries", "battery": "batteries", "network": "computers", "radio": "t_radio_down",
	"runway_lights": "lights", "server": "t_server_hang", "rack_hot": "t_cooling_fails", "breaker": "t_breaker_trips", "fuel": "batteries", "fuel2": "batteries", "shed": "batteries", "display": "computers",
	"recorder": "computers", "cameras": "computers", "gen_on": "batteries", "gen2_on": "batteries"}
## alarm of the airport -> page, by the first word of its id; faults by the first word after "fault_"
const FIELD_ALARM := {"grip": "f_frost", "old": "airfield", "birds": "f_birds", "debris": "f_debris", "shear": "f_microburst", "fire_cover": "f_fire_engine", "low_vis": "beams", "drone": "f_drone", "fuel": "f_fuel_spill"}
const FAULT := {"loc": "f_ils", "gp": "f_ils", "reg": "f_lights", "wind": "f_wind_sensor", "rvr": "f_vis_sensor", "pump": "f_fuel_pump", "feed": "f_power_line", "truck": "f_fire_engine", "belt": "f_bags", "bridge": "f_bridge",
	"drain": "f_drain", "bar": "f_lights", "radar": "f_radar_head", "smr": "radar"}
## part of the machine rooms (systems/machines/) -> page that explains how it normally works
const PART := {"power": "batteries", "water": "cooling", "fibre": "computers", "cards": "computers", "radio": "radios", "radar": "radar", "fire": "alarms", "doors": "alarms", "masts": "weather", "house": "sys"}
const NOTES := "res://systems/machines/book.gd"        ## INFO: kind -> {level, room, notice, cost, around, repair, alone}: the makers' own words for each trouble
const RANK := {"warning": 0, "caution": 1, "info": 2}

static var _pages := {}
static var _facts := {}

## Every number the text quotes, straight from the code that uses it.
static func facts() -> Dictionary:
	if not _facts.is_empty(): return _facts
	var c := Building.CIRCUITS; var w: Dictionary = preload("res://sim/separation.gd").WAKE_NM
	_facts = {"timers": "%s, %s and %s" % TowerInterior.TIMERS.map(func(t): return t[1]), "wake_hh": w.HH, "wake_hm": w.HM, "wake_hl": w.HL, "wake_ml": w.ML,
		"freq_DEL": Airport.FREQ[&"DEL"], "freq_GND": Airport.FREQ[&"GND"], "freq_TWR": Airport.FREQ[&"TWR"], "freq_APP": Airport.FREQ[&"APP"], "freq_ATIS": Airport.FREQ[&"ATIS"], "emergency": Startup.EMERGENCY,
		"mains_kw": Building.MAINS_LIMIT, "gen_kw": Building.GEN_LIMIT, "gen2_kw": Building.GEN2_LIMIT, "solar_kw": Building.SOLAR_KW, "gen_tank": Building.TANK_L, "gen_lph": Building.FUEL_LPH, "gen_back": 10,
		"kw_glass_heat": c.glass_heat[2], "kw_lift": c.lift[2], "kw_hvac_cab": c.hvac_cab[2], "hot_stop": 46, "hot_back": 34, "cat3": 600,
		"boot_net": Building.SERVERS.net_a[2], "boot_radar": Building.SERVERS.radar_a[2], "radio_warm": Startup.RADIO_WARM, "radar_warm": Startup.RADAR_WARM, "rpm": Startup.RPM,
		"big_price": Places.Ledger.money(Places.Projects.NEXT.cash).trim_prefix("$"), "quick": Places.QUICK * 100.0, "late": Places.LATE * 100.0, "held": Places.HELD_S / 60.0, "bonus": Places.BONUS_PLANE, "region": Places.REGION_PLANE,
		"grace": minf(SystemTrouble.GRACE, FieldTrouble.GRACE) / 60.0}
	return _facts

static func _num(v: Variant) -> String: return str(int(v)) if v is float and is_equal_approx(v, roundf(v)) else str(v)

static func fill(s: String) -> String:
	s = Controls.here(s); var a := s.find("[[")
	while a >= 0:
		var b := s.find("]]", a); if b < 0: break
		var k := s.substr(a + 2, b - a - 2); s = s.substr(0, a) + (_num(facts()[k]) if facts().has(k) else "?" + k) + s.substr(b + 2); a = s.find("[[")
	return s

static func pages() -> Dictionary:
	if _pages.is_empty(): _read()
	return _pages

static func page(id: String) -> Dictionary: return pages().get(id, {})
static func order() -> Array: return pages().keys()
static func title(id: String) -> String: return str(page(id).get("title", id))
static func colour(id: String) -> Color:
	for c in CHAPTERS: if c[0] == page(id).get("chapter", "start"): return c[2]
	return CHAPTERS[0][2]
static func chapter_pages(ch: String) -> Array: return order().filter(func(k): return _pages[k].chapter == ch and k != "c_" + ch)

static func _add(id: String, t: String, ch: String) -> Dictionary:
	if _pages.has(id): push_error("guidebook: two pages are called " + id)
	_pages[id] = {"id": id, "title": t, "chapter": ch, "blocks": []}; return _pages[id]

static func _read() -> void:
	for ch in CHAPTERS:
		var more := {}; var groups := []; var cur := {}; var name: String = ch[0]
		var txt := FileAccess.get_file_as_string("res://guide/pages/%s.txt" % name)
		if txt == "": push_error("guidebook: no text for chapter " + name); continue
		for raw in txt.split("\n"):
			var l := fill(raw.strip_edges()); if l == "": continue
			if l.begins_with("# "): cur = _add("c_" + name, l.substr(2), name); cur.blocks.append({"k": "contents"})
			elif l.begins_with("=== "): var h := l.substr(4).split(" | "); cur = _add(h[0].strip_edges(), h[1].strip_edges(), name)
			elif l == "@@now": _add("now", "What is wrong now?", name).blocks.append({"k": "now"})
			elif l == "@@machines": _machine_pages(txt)
			elif l.begins_with("@@"): groups.append(l.substr(2).strip_edges())
			elif l.begins_with("~ "): var m := _two(l.substr(2)); more[m[0]] = m[1]
			else: cur.blocks.append(_block(l))
		for g in groups: _start_page(g, more, groups)
	for id in _pages: _strip(id)

static func _machine_pages(txt: String) -> void:
	if not ResourceLoader.exists(NOTES): return
	var info: Dictionary = load(NOTES).INFO; var level: Callable = load(NOTES).level_name
	for k in SystemTrouble.KINDS:
		if ("=== t_%s " % k) in txt or not info.has(k): continue
		var i: Dictionary = info[k]; var t: Dictionary = SystemTrouble.KINDS[k]; var b: Array = _add("t_" + k, t.title, "trouble").blocks
		b.append({"k": "place", "t": "%s, %s" % [i.room, level.call(i.level)]})
		for x in [["What you notice", i.notice], ["What it costs", i.cost]]: b.append({"k": "h", "t": x[0]}); b.append({"k": "p", "t": _labels(x[1])})
		b.append({"k": "h", "t": "What to do"}); b.append({"k": "n", "n": 1, "t": "The quick way: " + _labels(i.around)}); b.append({"k": "n", "n": 2, "t": "The real repair, in the %s: %s" % [str(i.room).to_lower(), _labels(i.repair)]})
		b.append({"k": "tip", "t": "If you do nothing: " + _low(_labels(i.alone))}); b.append({"k": "h", "t": "How to prevent it"})
		b.append({"k": "p", "t": ("This one warns you, and then you have time: " + _labels(t.warn)) if t.warn != "" else "It comes without a warning. Look at the machine rooms once in a while: a needle that moves slowly tells you first."})
		b.append({"k": "link", "to": PART.get(t.get("part", ""), "sys")})

static func _low(s: String) -> String: return s.left(1).to_lower() + s.substr(1)
## "Town line" in quotes is a label on a switch; "restart ..." in small letters is something to type
static func _labels(s: String) -> String: return RegEx.create_from_string("\"([A-Z][^\"]*)\"").sub(s, "*$1*", true)

## Heading above a page in the list of its chapter, "" for none
static func section(id: String) -> String:
	if id.begins_with("f_"): return "At the airport"
	if id.begins_with("t_"): return "In the machine rooms" if kind_of(id).has("part") else "In the tower"
	return ""

static func _two(s: String) -> Array:
	var i := s.find(" | "); return [s.strip_edges(), ""] if i < 0 else [s.substr(0, i).strip_edges(), s.substr(i + 3).strip_edges()]

static func _block(l: String) -> Dictionary:
	if l.begins_with("## "): return {"k": "h", "t": l.substr(3)}
	if l.begins_with("-> "): return {"k": "link", "to": l.substr(3).strip_edges()}
	if l.begins_with("- "): return {"k": "li", "t": l.substr(2)}
	if l.begins_with("> "): return {"k": "tip", "t": l.substr(2)}
	if l.begins_with("! "): return {"k": "warn", "t": l.substr(2)}
	if l.begins_with("\" "): var s := _two(l.substr(2)); return {"k": "say", "who": s[0], "t": s[1]}
	if l.begins_with("= "):
		var r := _two(l.substr(2)); var to := ""; var i := str(r[0]).find(" > ")
		if i >= 0 and " " not in str(r[0]).substr(i + 3): to = str(r[0]).substr(i + 3); r[0] = str(r[0]).substr(0, i)
		return {"k": "row", "a": r[0], "b": r[1], "to": to}
	if l.begins_with("@"): var i := l.find(" "); return {"k": "pic", "what": l.substr(1) if i < 0 else l.substr(1, i - 1), "args": "" if i < 0 else l.substr(i + 1)}
	var d := l.find(". "); if d > 0 and l.substr(0, d).is_valid_int(): return {"k": "n", "n": int(l.substr(0, d)), "t": l.substr(d + 2)}
	return {"k": "p", "t": l}

## One group of the start-up as a page: the words come from Startup.STEPS, so they can never differ from the checklist on the wall.
static func _start_page(g: String, more: Dictionary, groups: Array) -> void:
	var p := _add("s_" + g, "%d. %s" % [groups.find(g) + 1, GROUP.get(g, g.capitalize())], "dark"); var n := 0
	for s in Startup.STEPS:
		if s[1] != g and not (s[1] == "open" and g == groups[-1]): continue
		if n == 0: p.blocks.append({"k": "place", "t": str(s[3]).left(1).to_upper() + str(s[3]).substr(1)})
		n += 1; p.blocks.append({"k": "step", "n": n, "id": s[0], "t": s[2], "more": more.get(s[0], "")})
	for l in LEARN.get(g, []): p.blocks.append({"k": "link", "to": l})
	var i := groups.find(g); if i >= 0 and i + 1 < groups.size(): p.blocks.append({"k": "link", "to": "s_" + groups[i + 1]})

## Troubles that never pay, whatever their KINDS row says. There is none now; the test watches this.
const UNPAID := []

## Every trouble page starts with what the code knows about it.
static func _strip(id: String) -> void:
	var k := kind_of(id); if k.is_empty(): return
	_pages[id].blocks.push_front({"k": "facts", "points": 0 if id in UNPAID else int(k.points), "par": float(k.par), "large": k.large})

static func kind_of(id: String) -> Dictionary:
	if id.begins_with("t_"): return SystemTrouble.KINDS.get(id.substr(2), {})
	if id.begins_with("f_"): return FieldTrouble.KINDS.get(id.substr(2), {})
	return {}

# ------------------------------------------------------------------ finding
static func plain(b: Dictionary) -> String:
	return (" ".join([b.get("a", ""), b.get("b", ""), b.get("t", ""), b.get("more", ""), b.get("args", "") if b.k == "pic" else ""]) as String).replace("*", "").strip_edges()

static func search(q: String) -> Array:
	var words := q.to_lower().split(" ", false); if words.is_empty(): return []
	var hits := []
	for id in order():
		if id.begins_with("c_"): continue
		var t: String = title(id).to_lower(); var body := ""; var heads := ""
		for b in page(id).blocks: if b.k == "h" or b.k == "row": heads += " " + plain(b).to_lower()
		for b in page(id).blocks: body += " " + plain(b).to_lower()
		var sum := 0
		for w in words:
			var s := 0
			if (" " + t).contains(" " + w): s += 30
			elif t.contains(w): s += 12
			if (heads).contains(" " + w): s += 6
			if body.contains(w): s += 1 + mini(body.count(" " + w), 6)
			if s == 0: sum = -1; break
			sum += s
		if sum > 0: hits.append([sum, id])
	hits.sort_custom(func(a, b): return a[0] > b[0])
	return hits.map(func(h): return h[1])

## Line of a page where the word stands, for the list of results
static func snippet(id: String, q: String) -> String:
	var words := q.to_lower().split(" ", false)
	for b in page(id).blocks:
		var t := plain(b); if t == "" or b.k == "pic": continue
		for w in words: if t.to_lower().contains(w): return t
	for b in page(id).blocks: if b.k in ["p", "n", "li"]: return plain(b)
	return ""

static func page_for(id: String) -> String: return id if pages().has(id) else "welcome"

## What is wrong at this moment. `from` replaces the running game in tests: {startup, tower: [running], field: [running], building, airport}
static func now(from := {}) -> Array:
	var out := []; var seen := {}
	var put := func(id: String, why: String, level: int) -> void:
		if seen.has(id): return
		seen[id] = true; out.append({"id": id, "why": why, "level": level})
	var u: Startup = from.get("startup", Startup.it); var m: Dictionary = Game.main.mods if Game.main != null and is_instance_valid(Game.main) and Game.main.get("mods") is Dictionary else {}
	if u != null and u.quiet():
		var n: Dictionary = u.status().next
		if not n.is_empty(): put.call("s_" + ("checks" if n.group == "open" else str(n.group)), "Next step: %s" % n.text, 0)
	var run: Array = from.get("tower", _running(m.get("systems"))); var fld: Array = from.get("field", _running(AirportSystems.it if is_instance_valid(AirportSystems.it) else null))
	for pair in [["t_", run], ["f_", fld]]:
		for large in [true, false]:
			for x in pair[1]: if x.large == large and x.phase != "warning": put.call(pair[0] + x.kind, x.title, 0 if large else 1)
	for pair in [["t_", run], ["f_", fld]]:
		for x in pair[1]: if x.phase == "warning": put.call(pair[0] + x.kind, "This may happen soon: %s" % x.title.to_lower(), 2)
	var b: Building = from.get("building", Game.building); var alarms := []
	if b != null and not (u != null and u.quiet()): for a in b.alarms: alarms.append([RANK.get(b.alarms[a].level, 1), ALARM[a] if ALARM.has(a) else _machine_page(a, m.get("systems")), b.alarms[a].text])
	var f: AirportField = from.get("airport", Game.field)
	if f != null and not (u != null and u.quiet()): for a in f.alarms: alarms.append([RANK.get(f.alarms[a].level, 1), field_page(a), f.alarms[a].text])
	alarms = alarms.filter(func(p): return p[1] != ""); alarms.sort_custom(func(p, q): return p[0] < q[0])
	for a in alarms: put.call(a[1], a[2], a[0])
	return out

## The machine rooms raise an alarm under the name of a line in TowerWorks.status().
static func _machine_page(alarm: String, sys: Variant) -> String:
	var w: Variant = sys.get("works") if sys != null and is_instance_valid(sys) else null; if w == null: return ""
	var l: Dictionary = w.find(alarm); if l.is_empty(): return ""
	return "t_" + l.kind if l.get("kind", "") != "" and pages().has("t_" + l.kind) else PART.get(l.get("part", ""), "sys")

static func field_page(alarm: String) -> String:
	if alarm.begins_with("fault_"): return FAULT.get(alarm.get_slice("_", 1), "airfield")
	return FIELD_ALARM.get(alarm, FIELD_ALARM.get(alarm.get_slice("_", 0), "airfield"))

static func _running(mod: Variant) -> Array:
	if mod == null or not is_instance_valid(mod) or mod.get("trouble") == null: return []
	return mod.trouble.running.filter(func(x): return not x.get("solved", false))
