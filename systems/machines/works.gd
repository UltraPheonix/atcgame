class_name TowerWorks
extends RefCounted
## The machines below the radar room and what they do to the tower: power feed, cooling water, lines to the airport, computer cards, transmitters,
## radar drive, fire protection, doors and cameras, weather masts. Pure simulation, new every shift, stepped by TowerSystems. The rooms with their
## boards (systems/machines/machines.gd) and the console only turn its switches.
##
##   status()                    every machine: {id, name, level, room, state "ok"|"warn"|"fault"|"off", text, cost, todo, kind, tech}
##   worst()                     the status line that matters most now, {} when all is well
##   quick(kind)                 the way round, as if somebody turned the right switch upstairs
##   hand                        what the player carries: "" | "card" | "battery"
## The troubles themselves start, pay and end in systems/effects/trouble.gd; each belongs to one part here (KINDS[kind].part).

signal changed(what)                     ## "power" | "fuel" | "battery" | "water" | "links" | "cards" | "radio" | "radar" | "fire" | "door" | "camera" | "weather" | "hand"
signal sound(name, where)

const RANK := {"fault": 3, "warn": 2, "off": 1, "ok": 0}

var b: Building
var st: Startup
var sys: TowerSystems                    ## null in tests of the bare simulation
var rng := RandomNumberGenerator.new()
var time := 0.0
var hand := ""
var no_generator := false
var active := {}                         ## kind -> running trouble
var power: PowerFeed
var water: ColdWater
var fibre: FibreLinks
var cards: CardRacks
var radio: RadioSite
var radar: RadarSite
var fire: FireSite
var doors: DoorWatch
var masts: WeatherMasts
var house: HouseMachines
var parts := {}
var errands := {}                        ## status id -> {who, left}: somebody was sent to put a switch right
var _sec := 0.0
var _raised := {}
var _lines: Array = []

func _init(building: Building, startup: Startup = null, systems: TowerSystems = null, seed_ := 1) -> void:
	b = building; st = startup; sys = systems; rng.seed = hash("works") + seed_
	power = PowerFeed.new(self); water = ColdWater.new(self); fibre = FibreLinks.new(self); cards = CardRacks.new(self); radio = RadioSite.new(self)
	radar = RadarSite.new(self); fire = FireSite.new(self); doors = DoorWatch.new(self); masts = WeatherMasts.new(self); house = HouseMachines.new(self)
	parts = {"power": power, "water": water, "fibre": fibre, "cards": cards, "radio": radio, "radar": radar, "fire": fire, "doors": doors, "masts": masts, "house": house}
	fibre.port.radar = 1 + rng.randi() % 2; fibre.port.ils = 3 - fibre.port.radar      # not the same plugs every day
	_lines = _all()

## Parts point back to this object: let go of them, or none of it is ever freed.
func release() -> void:
	for p in parts.values(): p.w = null; p.b = null
	parts.clear(); active.clear(); b = null

func quiet() -> bool: return st != null and st.quiet()
func trouble_on(kind: String) -> bool: return active.has(kind)
func noise(n: String, where: String) -> void: sound.emit(n, where)
func say(text: String, kind := "info") -> void:
	if sys != null and not quiet(): sys.say(text, kind)
	elif sys != null and kind == "warn": sys.say(text, kind)
func gust() -> float: return Sim.wx.gust_kt if Sim.wx != null else 0.0
func take(what: String) -> void: hand = what; changed.emit("hand")
func spend(_where := "") -> void: hand = ""; changed.emit("hand")

func step(dt: float) -> void:
	time += dt
	for p in parts.values(): p.step(dt)
	for id in errands.keys():
		errands[id].left -= dt
		if errands[id].left <= 0.0: _tidy(id, errands[id].who); errands.erase(id)
	_sec += dt
	if _sec >= 1.0: _sec = 0.0; _lines = _all(); _alarms()

# ------------------------------------------------------------------ the list
func _all() -> Array:
	var o := []
	for k in parts:
		for l in parts[k].status():
			l.part = k; l.kind = ""; l.tech = {}
			for t in active: if active[t].get("part", "house") == k and l.state in ["warn", "fault"] and _about(t, l.id): l.kind = t; l.tech = active[t].get("tech", {})
			if errands.has(l.id): l.tech = errands[l.id]
			o.append(l)
	return o
## Which line of a part speaks about which trouble.
const SPEAKS := {"line_fails": "lines", "transformer_hot": "transformer", "fuel_pump": "fuel_store", "battery_string": "strings", "pump_stops": "water", "chiller_trips": "chillers", "water_leak": "water", "water_air": "water", "water_filter": "water", "fibre_cut": "fibre",
	"card_fails": "cards", "tx_stuck": "transmitters", "aerial_wet": "aerials", "radar_motor": "radar_drive", "radar_ice": "radar_drive", "radar_channel": "radar_tx", "radar_air": "radar_tx", "hall_smoke": "smoke", "hose_pressure": "fire_pump", "door_open": "doors",
	"camera_dirty": "cams", "mast_stuck": "masts", "cloud_dirty": "cloud", "power_cut": "supply", "power_cut_gen_fails": "gen1", "server_hang": "computers", "radar_down": "computers", "radio_down": "radio_sets", "cooling_fails": "cooling_unit", "breaker_trips": "breakers", "brownout": "supply"}
static func _about(kind: String, id: String) -> bool: return SPEAKS.get(kind, "") == id
func status() -> Array: return _lines
func find(id: String) -> Dictionary:
	for l in _lines: if l.id == id: return l
	return {}
func worst() -> Dictionary:
	var best := {}
	for l in _lines: if l.state in ["warn", "fault"] and l.todo != "" and (best.is_empty() or RANK[l.state] > RANK[best.state]): best = l
	return best
# ------------------------------------------------------------------ small words for the boards
static func pick(c: Variant, yes: Variant, no: Variant) -> Variant: return yes if c else no
## One lamp for several machines: "chillers water"
func light(ids: String) -> String:
	if not b.board.UPS: return "off"
	var r := 0
	for id in ids.split(" "): r = maxi(r, RANK.get(find(id).get("state", "ok"), 0))
	return "red blink" if r == 3 else ("amber" if r == 2 else "green")
func light_words(title: String, ids: String) -> String:
	for want in ["fault", "warn"]:
		for id in ids.split(" "): if find(id).get("state", "") == want: return words(id)
	return "%s: all is well" % title

## For the alarm windows and the messages.
func words(id: String) -> String: var l := find(id); return "" if l.is_empty() else ("%s %s" % [l.text, l.todo]).strip_edges()

func _alarms() -> void:
	var now := {}
	if not quiet(): for l in _lines: if l.alarm: now[l.id] = l
	for id in _raised.keys(): if not now.has(id): b._alarm(id, false, ""); _raised.erase(id)
	for id in now:
		b._alarm(id, true, now[id].text, "warning" if now[id].state == "fault" else "caution"); _raised[id] = true
		if b.alarms.has(id): b.alarms[id].text = now[id].text

# ------------------------------------------------------------------ troubles, called by SystemTrouble
func can(kind: String, part: String) -> bool: return parts.has(part) and parts[part].can(kind)
func hint(x: Dictionary) -> void: parts[x.part].hint(x)
func begin(x: Dictionary) -> void: active[x.kind] = x; parts[x.part].begin(x)
func saved(x: Dictionary) -> bool: return parts[x.part].saved(x)
func ok(x: Dictionary) -> bool: return parts[x.part].ok(x)
func over(x: Dictionary) -> bool: return parts[x.part].over(x)
func repair(x: Dictionary) -> void: parts[x.part].repair(x)
func finish(x: Dictionary) -> void: active.erase(x.kind)
func quick(kind: String) -> bool:
	var x: Dictionary = active.get(kind, {})
	return not x.is_empty() and x.get("part", "") in parts and x.part != "house" and parts[x.part].quick(kind)

## A colleague puts right what no trouble explains: a valve somebody left closed, a switch that stands wrong.
func _tidy(id: String, who: String) -> void:
	var l := find(id); if l.is_empty() or l.part == "house": return
	for t in active.values(): if t.get("part", "") == l.part: t.auto = true; t.auto_over = true      # whatever else this repairs, the player did not do it
	parts[l.part].well(); say("%s has put it right: %s." % [who, String(l.name).to_lower()], "good"); changed.emit(l.part)

# ------------------------------------------------------------------ the endless airport remembers (core/freeplay.gd)
func save() -> Dictionary:
	var d := {"hand": hand}; for k in parts: d[k] = parts[k].save()
	return d
func load(d: Dictionary) -> void:
	hand = Keep.fit("", d.get("hand")); for k in parts: if d.get(k) is Dictionary: parts[k].load(d[k])
	_lines = _all(); changed.emit("power")
