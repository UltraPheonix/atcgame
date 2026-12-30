class_name Crew
extends RefCounted
## Who works in the tower at which hour of the endless airport: twelve people in three teams, three shifts a clock day, one week each.
##   Crew.on_duty(day, hour) -> {position: person id}      the roster, without any state
##   who(pos) / short(pos)      the person at a desk now; the same name at two desks when they are joined at night
##   joined {position: position}   Delivery is worked from Ground at night, Ground from Tower in the deepest night
##   signals on Bus: crew_changed({shift, out, in, desks}), desks_joined(joined), staff_said(id, text)
## STAFF is the one list of colleagues. Four of them have a face so far (people/look.gd WHO, same ids).

const SHIFTS := [["early", 6.0, "Good morning"], ["late", 14.0, "Good afternoon"], ["night", 22.0, "Good evening"]]
const STAFF := {
	"walter": ["Walter Holm", &"TWR", 0, 6], "ingrid": ["Ingrid Dahl", &"APP", 0, 21], "samuel": ["Samuel Osei", &"GND", 0, 3], "noor": ["Noor Rahman", &"DEL", 0, 14],
	"hana": ["Hana Sato", &"TWR", 1, 23], "tomas": ["Tomas Novak", &"APP", 1, 9], "grace": ["Grace Okafor", &"GND", 1, 17], "emil": ["Emil Larsen", &"DEL", 1, 5],
	"viktor": ["Viktor Moreau", &"TWR", 2, 12], "priya": ["Priya Kaur", &"APP", 2, 19], "callum": ["Callum Doyle", &"GND", 2, 8], "rosa": ["Rosa Santos", &"DEL", 2, 25],
}
const JOIN := {&"DEL": [22.0, 6.0, &"GND"], &"GND": [0.5, 4.8, &"TWR"]}
const DESK := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach"}

var desks := {}                          ## position -> person id
var joined := {}                         ## position -> the desk it is worked from
var away := {}                           ## person id -> day number until which they stay at home
var shift := -1

static func shift_at(h: float) -> int: return 2 if h >= 22.0 or h < 6.0 else (1 if h >= 14.0 else 0)
static func name_of(id: String) -> String: return STAFF[id][0] if STAFF.has(id) else "The controller"
static func first(id: String) -> String: return name_of(id).get_slice(" ", 0) if STAFF.has(id) else "The controller"

static func on_duty(day: int, h: float, away_ := {}) -> Dictionary:
	if h < 6.0: day -= 1                                 # the night began yesterday
	var s := shift_at(h); var week := floori((day + 3) / 7.0); var team := posmod(week - s, 3); var out := {}
	for i in 3:                                          # somebody is at home: the same desk of another team
		for id in STAFF:
			var p: Array = STAFF[id]
			if p[2] == (team + i) % 3 and not out.has(p[1]) and int(away_.get(id, 0)) <= day: out[p[1]] = id
	return out

func who(pos: StringName) -> String: return str(desks.get(joined.get(pos, pos), desks.get(pos, "")))
func short(pos: StringName) -> String: return first(who(pos))

## The other desks this person works at this moment.
func together(pos: StringName) -> Array:
	var root: StringName = joined.get(pos, pos); return Airport.POSITIONS.filter(func(p): return p != pos and joined.get(p, p) == root)
## They are talking on another frequency and cannot answer here.
func mouth_full(pos: StringName) -> bool:
	if joined.is_empty(): return false
	for p in together(pos): if not Game.is_player(p) and Radio.busy(p): return true
	return false

## Which desks should be joined now. A desk the player works is never touched here (core/freeplay.gd asks him).
func wanted(h: float) -> Dictionary:
	var out := {}
	for p in JOIN:
		var j: Array = JOIN[p]; var to: StringName = j[2]; var at: bool = h >= j[0] or h < j[1] if j[0] > j[1] else h >= j[0] and h < j[1]
		if at and not Game.is_player(p) and not Game.is_player(to): out[p] = to
	if out.has(&"DEL") and out.has(&"GND"): out[&"DEL"] = out[&"GND"]
	return out

# ------------------------------------------------------------------ what they say
## Two or three facts somebody going home would mention, the most important first.
static func facts(most := 2) -> Array:
	var l := []; var f: AirportField = Game.field; var wx: WeatherState = Sim.wx; var end := func(a: Array) -> String: return " and ".join(PackedStringArray(a))
	for p in Sim.closed_runways: l.append("Runway %s is closed, %s." % [p, str(Sim.closed_runways[p])])
	for a in Sim.aircraft: if a.emergency != "" and not a.on_ground: l.append("%s needs all your attention." % a.callsign)
	if f != null:
		for id in f.faults.keys().slice(0, 1): l.append("%s, and %s." % [f.fault_text(id), "somebody works on it" if f.faults[id].fixing else "nobody works on it yet"])
		for e in Sim.rwy_config.arr: if AirportField.SIDE.has(e) and f.worst(AirportField.SIDE[e]) <= 3: l.append("Braking on %s is only %s." % [e, AirportField.BRAKING[f.worst(AirportField.SIDE[e])]])
	if Game.building != null: for id in Game.building.alarms: if Game.building.alarms[id].level == "warning": l.append(str(Game.building.alarms[id].text) + "."); break
	if wx.vis_sm < 3.0: l.append("You can see %s miles, not more." % str(snappedf(wx.vis_sm, 0.1)))
	elif wx.gust_kt >= 22.0: l.append("The wind comes in gusts of %d." % roundi(wx.gust_kt))
	elif wx.precip != "none" and wx.precip != "": l.append("%s, and the runways are wet." % {"rain": "Rain", "snow": "Snow"}.get(wx.precip, "Drizzle") if wx.precip != "snow" else "It is snowing.")
	var inbound := Sim.aircraft.filter(func(a): return a.is_arrival and a.is_airborne()).size()
	l.append("%s on the way in, landing %s." % ["Nobody is" if inbound == 0 else "One plane is" if inbound == 1 else "%d planes are" % inbound, end.call(Sim.rwy_config.arr)])
	return l.slice(0, most)

func save() -> Dictionary: return {"away": away.duplicate(), "joined": joined.duplicate()}
func load(d: Dictionary) -> void:
	away.clear(); var a: Variant = d.get("away", {})
	if a is Dictionary: for id in a: if STAFF.has(str(id)): away[str(id)] = int(Keep.fit(0, a[id]))
