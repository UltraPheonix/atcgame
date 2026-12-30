class_name Days
extends RefCounted
## Kinds of day. Each has one real cause that shapes the whole shift: weather, traffic, runways, calls and troubles. Known in the briefing.
## apply(config) turns cfg.day ("auto" or an id) into the settings the other modules already understand; life/life.gd carries out the `acts`.
##
## Times are parts of the shift, 0..1. story: [part, weather]; "rel" is the wind against the first landing direction: 0 = from ahead, 180 = from behind.
## beats: how busy, like ShiftShape.BEATS. mix: share of cargo, business and light aircraft, heavies. acts: [part, what, value].
## In the texts {0.4} becomes the clock time at that part of the shift.

const FILE := "user://life/days.json"
const LIST := [
	{"id": "fog", "name": "Sea fog", "hours": [6.0, 8.0], "weather": "fog", "flow": "", "mult": 1.0, "trouble": 0.8, "desks": [],
		"brief": "Cold sea air brought fog in overnight. The sun lifts it at about {0.5}.",
		"plan": "Leave bigger gaps while you cannot see the runway. Everybody who waited comes at once when the fog goes.",
		"story": [[0.0, {"rel": 20.0, "wind_kt": 3.0}], [0.3, {"vis_sm": 0.4}], [0.44, {"vis_sm": 0.9, "ceiling_ft": 400.0, "temp_c": 9.5, "dew_c": 9.0}], [0.54, {"vis_sm": 3.5, "ceiling_ft": 1300.0, "cover": 0.8, "wind_kt": 6.0, "temp_c": 11.0}], [0.66, {"vis_sm": 10.0, "ceiling_ft": 5000.0, "cover": 0.3, "wind_kt": 7.0, "temp_c": 13.0}]],
		"beats": [[0.0, "Fog", 0.75], [0.42, "Fog lifts", 0.8], [0.56, "Everybody at once", 1.5], [0.82, "Everybody at once", 1.35], [1.0, "Handover", 0.8]],
		"mix": {"cargo": 0.06, "ga": 0.02}, "events": {"fuel": 2.5, "bird": 0.2, "vip": 0.5}},
	{"id": "front", "name": "Cold front", "hours": [11.0, 17.0], "weather": "fair", "flow": "EAST", "mult": 1.0, "trouble": 0.9, "desks": ["TWR", "APP"],
		"brief": "A cold front crosses the airport at about {0.45}. The wind turns right round, with a burst of heavy rain.",
		"plan": "Aircraft must land into the wind. Turn the runways round when the wind turns, before crews start to refuse.",
		"story": [[0.0, {"rel": 25.0, "wind_kt": 11.0, "cover": 0.5}], [0.32, {"cover": 0.85, "ceiling_ft": 4000.0, "wind_kt": 9.0, "altimeter": 29.78}], [0.45, {"rel": 100.0, "wind_kt": 14.0, "gust_kt": 24.0, "precip_rate": 0.8, "vis_sm": 2.5, "ceiling_ft": 1600.0, "cover": 1.0}], [0.52, {"rel": 195.0, "wind_kt": 16.0, "gust_kt": 25.0, "temp_c": 11.0, "dew_c": 9.0}], [0.62, {"precip_rate": 0.0, "vis_sm": 9.0, "ceiling_ft": 4500.0, "cover": 0.6, "gust_kt": 0.0, "wind_kt": 14.0, "altimeter": 29.95, "temp_c": 9.0, "dew_c": 5.0}], [0.9, {"cover": 0.2, "ceiling_ft": 12000.0, "vis_sm": 10.0, "wind_kt": 11.0}]],
		"mix": {"cargo": 0.07, "ga": 0.05}, "events": {"fuel": 1.4, "bird": 0.6}},
	{"id": "snow", "name": "Snow showers", "hours": [6.5, 10.0], "weather": "overcast", "flow": "", "mult": 0.85, "trouble": 0.7, "limit": 44.0, "desks": ["TWR", "GND"],
		"brief": "Two bands of snow cross the airport, the first at about {0.18} and the second at about {0.6}.",
		"plan": "The snow team clears a runway between landings. Give it gaps early: a white runway is a slippery one.",
		"first": {"temp_c": -3.0, "dew_c": -5.0, "wetness": 0.0}, "story": [[0.0, {"rel": -15.0, "wind_kt": 9.0, "vis_sm": 7.0}], [0.16, {"ceiling_ft": 2200.0}], [0.22, {"precip_rate": 0.55, "vis_sm": 1.6, "ceiling_ft": 1300.0, "cover": 1.0, "wind_kt": 12.0}], [0.38, {"precip_rate": 0.3, "vis_sm": 2.5}], [0.45, {"precip_rate": 0.0, "vis_sm": 8.0, "ceiling_ft": 2600.0, "wind_kt": 9.0}], [0.58, {}], [0.64, {"precip_rate": 0.6, "vis_sm": 1.5, "ceiling_ft": 1200.0, "wind_kt": 13.0}], [0.8, {"precip_rate": 0.0, "vis_sm": 10.0, "ceiling_ft": 4000.0, "cover": 0.5, "wind_kt": 8.0}]],
		"mix": {"cargo": 0.08, "ga": 0.0}, "events": {"bird": 0.0, "gear": 1.6}},
	{"id": "works", "name": "Runway works", "hours": [21.0, 23.0], "weather": "clear", "flow": "", "mult": 0.9, "trouble": 0.5, "limit": 36.0, "desks": ["TWR", "APP", "GND"],
		"brief": "Workers repair runway 09L/27R tonight. It stays closed until about {0.7}. One runway takes everybody.",
		"plan": "Landings and takeoffs share runway 09R/27L. Have the next departure ready before you need it.",
		"story": [[0.0, {"rel": 10.0, "wind_kt": 6.0}], [0.6, {"cover": 0.4, "wind_kt": 8.0}]], "acts": [[0.0, "close", "09L/27R"], [0.7, "open", "09L/27R"]],
		"mix": {"cargo": 0.2, "ga": 0.0}, "events": {"debris": 0.2, "vip": 0.4}},
	{"id": "slots", "name": "Center is short of staff", "hours": [7.0, 15.0], "weather": "fair", "flow": "", "mult": 1.0, "trouble": 1.0, "desks": ["TWR", "DEL", "GND"],
		"brief": "Two controllers at Center are ill. From {0.12} to {0.68} Center takes only one departure every three minutes.",
		"plan": "Choose who goes first: a late aircraft or a full one. The rest wait at the stand, not in a queue with engines running.",
		"story": [[0.0, {"rel": -20.0}], [0.5, {"cover": 0.6}], [0.9, {"cover": 0.3}]], "acts": [[0.12, "slots", 180.0], [0.68, "slots", 0.0]],
		"mix": {"cargo": 0.06, "ga": 0.07}, "events": {}},
	{"id": "freight", "name": "Night of the heavies", "hours": [1.0, 4.0], "weather": "clear", "flow": "", "mult": 0.95, "trouble": 0.6, "limit": 48.0, "desks": ["APP", "TWR"],
		"brief": "The parcel airlines fly their big aircraft through tonight. Most land before {0.45} and leave after {0.6}.",
		"plan": "A heavy leaves rough air behind it. The next one needs 5 or 6 miles, a small one more than a big one.",
		"story": [[0.0, {"rel": 0.0, "wind_kt": 5.0, "temp_c": 12.0}], [0.7, {"wind_kt": 7.0, "vis_sm": 8.0}]], "beats": [[0.0, "First parcels", 0.9], [0.2, "Heavies landing", 1.35], [0.45, "Sorting", 0.75], [0.6, "Heavies leaving", 1.3], [0.9, "Last ones", 0.9], [1.0, "Handover", 0.7]],
		"mix": {"cargo": 0.62, "ga": 0.0, "heavy": 0.7}, "events": {"vip": 0.0, "engine": 1.5, "gear": 1.4}},
	{"id": "visit", "name": "State visit", "hours": [9.0, 15.0], "weather": "fair", "flow": "", "mult": 0.95, "trouble": 0.5, "desks": ["TWR", "APP", "GND"],
		"brief": "A president lands at about {0.5}. Many guests come before that in business jets.",
		"plan": "Keep the runway and the taxiway free in front of the president. No go-around, no waiting on the way to the stand.",
		"story": [[0.0, {"rel": 15.0, "wind_kt": 7.0}], [0.8, {"cover": 0.5}]], "acts": [[0.42, "visit", 0.0]],
		"beats": [[0.0, "Settling in", 0.8], [0.16, "Guests arrive", 1.35], [0.4, "The visit", 0.9], [0.55, "The visit", 0.95], [0.66, "Catching up", 1.35], [0.92, "Handover", 0.8]],
		"mix": {"cargo": 0.03, "ga": 0.22, "light": 0.0}, "events": {"vip": 0.0, "debris": 1.3}},
	{"id": "radar", "name": "Radar out for service", "hours": [9.0, 14.0], "weather": "fair", "flow": "", "mult": 0.95, "trouble": 0.8, "limit": 46.0, "desks": ["APP"],
		"brief": "The big radar gets a new motor from {0.14} to {0.62}. Until then the old spare radar turns more slowly.",
		"plan": "The dots jump every 12 seconds, so keep aircraft 4 miles apart. Slow them down before they get close.",
		"story": [[0.0, {"rel": -10.0}], [0.6, {"cover": 0.55, "wind_kt": 11.0}]], "acts": [[0.14, "spare_radar", 1.0], [0.62, "spare_radar", 0.0]],
		"mix": {"cargo": 0.07, "ga": 0.06}, "events": {}},
	{"id": "match", "name": "Cup final", "hours": [12.0, 15.0], "weather": "clear", "flow": "", "mult": 1.0, "trouble": 0.8, "desks": ["GND", "DEL"],
		"brief": "The cup final is in town. Fans land until about {0.4} and everybody goes home after {0.62}.",
		"plan": "Stands fill up before the match. Get departures off their stands in time, then prepare for the way home.",
		"story": [[0.0, {"rel": -25.0, "wind_kt": 9.0}], [0.7, {"cover": 0.4}]], "beats": [[0.0, "Fans arrive", 1.1], [0.2, "Fans arrive", 1.35], [0.42, "Kick-off", 0.75], [0.58, "Second half", 0.8], [0.72, "Way home", 1.45], [0.94, "Way home", 1.2], [1.0, "Handover", 0.9]],
		"mix": {"cargo": 0.02, "ga": 0.18, "light": 0.1}, "events": {"medical": 1.6, "vip": 1.3}},
	{"id": "school", "name": "Flying school Sunday", "hours": [9.0, 14.0], "weather": "clear", "flow": "", "mult": 0.85, "trouble": 0.8, "desks": ["TWR"],
		"brief": "Quiet Sunday air. The flying school sends students to practise takeoffs and landings from {0.06} on.",
		"plan": "A small aircraft flies at half the speed of a jet. Fit it into the gaps, and let it circle when there is none.",
		"story": [[0.0, {"rel": 5.0, "wind_kt": 5.0}], [0.7, {"wind_kt": 8.0, "cover": 0.3}]], "acts": [[0.06, "guest", "student"], [0.4, "guest", "student"], [0.72, "guest", "student"]],
		"mix": {"cargo": 0.02, "ga": 0.2, "light": 0.6}, "events": {"bird": 1.6, "debris": 0.8}},
	{"id": "beams", "name": "Landing beams are checked", "hours": [9.0, 14.0], "weather": "fair", "flow": "", "mult": 0.95, "trouble": 0.8, "desks": ["TWR", "APP"],
		"brief": "A measuring aircraft tests the landing beams from {0.12} on. It flies down the final again and again and never lands.",
		"plan": "It needs a place in the line like any arrival, and it goes around every time. Do not clear anybody to cross under it.",
		"story": [[0.0, {"rel": 10.0, "vis_sm": 10.0}], [0.6, {"cover": 0.5}]], "acts": [[0.12, "guest", "checker"]],
		"mix": {"cargo": 0.06, "ga": 0.05}, "events": {}},
	{"id": "storms", "name": "Summer storms", "hours": [14.0, 18.0], "weather": "fair", "flow": "", "mult": 0.95, "trouble": 1.2, "desks": [],
		"brief": "Hot, heavy air. Thunderstorms are likely at about {0.3} and again at about {0.7}.",
		"plan": "Nobody loads or fuels while lightning is close, so stands stay full. Get aircraft away before the storm.",
		"first": {"temp_c": 27.0, "dew_c": 21.0}, "story": [[0.0, {"rel": 30.0, "wind_kt": 7.0}], [0.22, {"cover": 0.8, "ceiling_ft": 4500.0}], [0.3, {"thunder": true, "rel": 55.0, "wind_kt": 18.0, "gust_kt": 30.0, "precip_rate": 0.9, "vis_sm": 2.5, "ceiling_ft": 1800.0, "cover": 1.0}], [0.41, {"thunder": false, "precip_rate": 0.1, "vis_sm": 7.0, "gust_kt": 0.0, "wind_kt": 9.0, "ceiling_ft": 4000.0, "rel": 20.0, "temp_c": 23.0}], [0.6, {"precip_rate": 0.0, "cover": 0.6, "vis_sm": 10.0}], [0.7, {"thunder": true, "rel": -50.0, "wind_kt": 20.0, "gust_kt": 33.0, "precip_rate": 1.0, "vis_sm": 2.0, "ceiling_ft": 1500.0, "cover": 1.0}], [0.82, {"thunder": false, "precip_rate": 0.0, "vis_sm": 10.0, "gust_kt": 0.0, "wind_kt": 8.0, "ceiling_ft": 6000.0, "cover": 0.45}]],
		"mix": {"cargo": 0.05, "ga": 0.04}, "events": {"bird": 0.7, "engine": 1.3, "medical": 1.2}},
]

static func by_id(id: String) -> Dictionary:
	for d in LIST: if d.id == id: return d
	return {}

## The days worked most recently, newest first.
static func recent() -> Array:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	return j if j is Array else []

static func remember(id: String) -> void:
	var l := recent(); l.push_front(id); DirAccess.make_dir_recursive_absolute("user://life")
	var f := FileAccess.open(FILE, FileAccess.WRITE); if f != null: f.store_string(JSON.stringify(l.slice(0, 12)))

## Never yesterday's day, seldom one of the last few; days that matter at the player's desks come more often.
static func pick(random_seed: int, last: Array, desks := []) -> String:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("day") + random_seed
	var w := {}; var total := 0.0; var skip := last.slice(0, 5)
	for d in LIST:
		if skip.has(d.id): continue
		var fits: bool = d.desks.is_empty() or desks.is_empty() or d.desks.any(func(x): return desks.any(func(y): return str(y) == x))
		w[d.id] = 1.0 if fits else 0.25; total += w[d.id]
	var r := rng.randf() * total
	for id in w:
		r -= w[id]
		if r <= 0.0: return id
	return w.keys()[-1]

static func desks_of(cfg: Dictionary) -> Array:
	var st: Dictionary = cfg.get("staffing", {}); return st.keys().filter(func(p): return st[p] == "PLAYER")

static func apply(cfg: Dictionary) -> void:
	var id := str(cfg.get("day", "")); if id == "": return
	if id == "auto": id = pick(int(cfg.seed), recent(), desks_of(cfg))
	var d := by_id(id); if d.is_empty(): cfg.erase("day"); return
	var rng := RandomNumberGenerator.new(); rng.seed = hash("day " + id) + int(cfg.seed); var length := maxf(float(cfg.minutes), 5.0) * 60.0
	cfg.day = id; cfg.living = true; cfg.weather = d.weather; cfg.dynamic_weather = true; cfg.shaped = true; cfg.airfield_trouble = d.trouble
	cfg.help = str(Settings.get_v("game/help")); cfg.limit = d.get("limit", 72.0); cfg.mult = float(d.mult) * lerpf(0.5, 1.5, clampf(float(cfg.traffic), 0.0, 1.0)) / 0.95      # the slider at its usual place means: as busy as it should be
	if float(cfg.hour) < d.hours[0] or float(cfg.hour) > d.hours[1]: cfg.hour = snappedf(rng.randf_range(d.hours[0], d.hours[1]), 0.25)
	cfg.flow = d.flow if d.flow != "" else ["WEST", "EAST"][rng.randi() % 2]
	var ahead := 270.0 if cfg.flow == "WEST" else 90.0; var side := -1.0 if rng.randf() < 0.5 else 1.0; var story := []
	for s in d.story:
		var o: Dictionary = s[1].duplicate(); o.t = float(s[0]) * length
		if o.has("rel"): o.dir = fposmod(ahead + float(o.rel) * side, 360.0); o.erase("rel")
		story.append(o)
	cfg.wx_first = d.get("first", {}); cfg.wx_story = story

## The words of the briefing with real clock times: {name, brief, plan}
static func words(cfg: Dictionary) -> Dictionary:
	var d := by_id(str(cfg.get("day", ""))); if d.is_empty(): return {}
	var out := {"name": d.name, "brief": d.brief, "plan": d.plan}; var re := RegEx.create_from_string("\\{([0-9.]+)\\}")
	for k in ["brief", "plan"]:
		for m in re.search_all(d[k]): out[k] = out[k].replace(m.get_string(), clock(float(cfg.hour) + float(m.get_string(1)) * float(cfg.minutes) / 60.0))
	return out

static func clock(h: float) -> String:
	var m := int(roundf(fposmod(h, 24.0) * 12.0)) * 5; return "%02d:%02d" % [(m / 60) % 24, m % 60]
