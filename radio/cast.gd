class_name RadioCast
extends RefCounted
## Who speaks with which voice, and what his radio or telephone sounds like. The words are made by Phraseology, this never changes them.
##
## A PERSON is a dictionary that RadioVoices.resolve() understands ({speaker, tempo, pitch, loudness}) with some manners of his own:
##   uh 0..1 how often he looks for a word, breath 0..1 how often one hears him breathe in, load / mood set by RadioSpoken.
##   pilot(ac)      the crew of an aircraft, a rescue helicopter or a vehicle on the frequency. The same voice all day, on every frequency and in a
##                  saved game (it is written into ac.tags.mouth); two aircraft on one frequency never have voices that can be mixed up.
##   player()       the player's own voice; nobody else has it
##   desk(pos)      whoever works that desk now, the recorded airport information for &"ATIS"
##   staff(id)      a co-worker or a caller by id ("walter"), name ("Walter Holm"), first name, or place ("fire", "terminal", "police")
##   of_message(m)  who said a message of the radio log, also when the aircraft has left
##   scene(ac, clean) what stands behind the voice and how far away it is: for RadioSpeaker.open()
##
## How the 54 speakers were chosen: every one read three lines; measured were pitch, pace, spectrum, how many words a speech recogniser got wrong,
## and how alike two of them are to a program that recognises people. Natural ones come first, rough ones are never used.

const PLAYER := 16
const HERE := [16, 3, 17, 21, 14, 2]            ## the player, the recorded information and the four regular controllers: never on an aircraft

## speaker -> [how gladly it is used 0..1, pace: 1.1 = by nature a tenth slower than the others and asked to hurry by that much]
const ABOUT := [
	[0.8, 0.99], [0.73, 1.08], [1, 1.06], [1, 1.02], [0.55, 0.95], [0.8, 1.14], [0, 1.20], [0.8, 0.98], [0.55, 0.96], [0.8, 1.01], [0.55, 0.99],      # 0.. American women
	[0.35, 1.02], [0.55, 0.98], [0.46, 0.94], [0.8, 1.14], [0.53, 0.96], [0.8, 1.11], [0.55, 1.00], [0.8, 1.10], [0, 1.10],      # 11.. American men
	[0.55, 1.07], [1, 0.97], [0.8, 0.99], [0.55, 1.03], [0.55, 0.98], [0.8, 1.02], [0.8, 1.07], [0.55, 1.06],      # 20.. British
	[0.55, 0.93], [0.55, 0.93], [0.71, 1.07], [0.8, 1.06], [0.8, 1.00], [0.8, 1.06], [0.8, 1.04], [0.8, 0.95], [0.8, 0.96],      # 28.. Spanish, French, Indian, Italian
	[0.35, 1.07], [0.8, 1.11], [0.25, 1.12], [0, 1.09], [0.55, 1.10], [0, 0.93], [0, 0.95], [0, 1.00],      # 37.. Japanese, Brazilian
	[0.28, 1.10], [0.3, 0.97], [0.15, 1.00], [0, 0.96], [0.3, 0.97], [0.3, 0.93], [0, 0.96], [0.28, 0.92], [0, 0.98],      # 45.. Chinese, Spanish
	[0.8, 1.0], [0.8, 1.0], [0.8, 1.0], [0.8, 1.0], [0.8, 1.0], [0.8, 1.0], [0.8, 1.0], [0.8, 1.0], [0.8, 1.0],      # 54.. French, German, Dutch, Polish, Scandinavian, Spanish
]
## Speakers that can be mixed up on a radio.
const ALIKE := {2: [3], 3: [2, 7], 7: [3], 24: [26], 26: [24], 38: [39], 39: [38]}

## Where crews come from: airline -> share of accents. us and gb speak their own English, the others the light accent of somebody who flies in English every day.
const HOME := {
	"MBA": {"us": 80, "gb": 6, "es": 9, "in": 5}, "NTC": {"us": 86, "gb": 6, "fr": 8}, "ALB": {"gb": 28, "fr": 14, "it": 11, "es": 12, "de": 12, "nl": 7, "pl": 6, "se": 6, "us": 4},
	"SKL": {"us": 84, "es": 10, "gb": 6}, "VTX": {"us": 60, "gb": 10, "in": 10, "es": 8, "pl": 6, "de": 6}, "RDG": {"us": 92, "fr": 8}, "HBL": {"us": 78, "gb": 10, "fr": 6, "se": 6}, "SNT": {"us": 54, "es": 40, "gb": 6},
	"PCR": {"jp": 42, "cn": 38, "gb": 14, "us": 6}, "AUR": {"it": 42, "es": 36, "fr": 22}, "NVC": {"us": 76, "es": 14, "gb": 10}, "BLW": {"us": 90, "gb": 10}, "": {"us": 78, "gb": 10, "es": 6, "de": 3, "se": 3}}
## The wording of a crew (Phraseology.style_of) pulls the accent the same way: 2 and 3 say "cheers" and "g'day", 4 is careful and polite.
const LEAN := {2: {"gb": 5.0}, 3: {"gb": 8.0}, 4: {"in": 14.0, "jp": 1.5, "cn": 1.5}}

## Who flies in a foreign language takes a little more time for it, and is easier to understand.
const CAREFUL := {"jp": 0.93, "cn": 0.91, "in": 0.97, "it": 0.96, "es": 0.97, "fr": 0.96, "de": 0.98, "pl": 0.96}

## Crews one gets to know by name (ac.tags.pilot), and the teams of the airport on the Tower frequency: speaker, tempo, pitch.
const KNOWN := {
	"Ellen Marsh": [9, 1.0, 1.0], "Tom Okafor": [18, 1.03, 0.97], "Rita Valdez": [28, 1.02, 1.0], "Hugo Brandt": [55, 0.96, 0.98], "Priya Nair": [31, 1.0, 1.0], "Walt Jennings": [13, 0.92, 0.95], "Dana Fox": [1, 1.0, 1.0],
	"Gus Lindqvist": [60, 0.93, 0.96], "Marcy Doyle": [22, 1.0, 1.03], "Sam Whitfield": [27, 0.97, 1.0], "Ines Caldera": [28, 0.93, 1.05], "Oskar Lund": [24, 0.98, 1.03], "Beth Carrow": [0, 1.04, 1.02], "Marco Tessari": [36, 0.97, 1.0],
	"Joanna Pike": [8, 1.05, 1.0], "Theo Grant": [15, 1.05, 1.0], "Lola Quist": [4, 1.04, 1.0], "Frank Dorsey": [12, 0.97, 0.97], "Nadia Ruzic": [59, 0.94, 0.97], "Abel Stone": [26, 0.92, 0.97], "Kim Harlan": [10, 1.02, 1.0],
	"Pete Novak": [13, 1.0, 1.0], "Lucy Amari": [7, 1.0, 1.02], "Dex Rowland": [15, 1.08, 0.97], "Ruth Calder": [5, 0.95, 0.98], "Milo Senn": [12, 1.0, 1.03], "Agnes Holt": [20, 0.96, 0.97], "Jory Pell": [18, 1.05, 1.03],
	"Carla Benes": [28, 0.94, 0.97], "Rolf Easton": [27, 0.95, 0.96], "Tina Marlow": [1, 1.05, 1.03], "Kenji Arata": [41, 0.94, 1.0], "Mele Tuiasau": [38, 0.97, 0.97], "Stefan Vrba": [58, 0.90, 0.97], "Irina Solano": [35, 0.90, 1.03],
	"Bruno Keller": [55, 0.92, 0.98], "Paula Winters": [7, 0.97, 0.97], "Yusuf Demir": [33, 0.93, 1.0], "Harriet Voss": [23, 1.0, 1.0], "Leo Marchetti": [36, 1.0, 1.04], "Old Benny Crane": [27, 0.86, 0.94], "Vera Stokes": [20, 0.93, 0.95], "Dr Paul Emmett": [13, 0.95, 0.96],
	"Rescue 2": [18, 1.04, 0.98], "Coastguard 7": [9, 1.0, 0.97], "CHECK1": [27, 0.96, 0.98], "Ops 1": [28, 1.0, 1.0], "Snow team": [13, 0.96, 0.95], "Electrician": [36, 0.98, 0.97]}

## Everybody who works here or rings up. One voice on the radio, on the telephone and beside you.
##   speaker, tempo, pitch, uh, breath, sex
const PEOPLE := {
	# the regular controllers and the other two teams of the endless airport
	"walter": [17, 0.94, 0.99, 0.10, 0.35, "m"], "ingrid": [21, 0.96, 0.99, 0.0, 0.1, "f"], "samuel": [14, 1.02, 0.97, 0.12, 0.2, "m"], "noor": [2, 1.04, 1.03, 0.08, 0.15, "f"],
	"hana": [38, 1.0, 1.0, 0.03, 0.1, "f"], "tomas": [29, 0.96, 0.98, 0.10, 0.25, "m"], "grace": [7, 0.98, 0.99, 0.05, 0.2, "f"], "emil": [25, 1.02, 1.0, 0.10, 0.15, "m"],
	"viktor": [12, 0.95, 0.96, 0.05, 0.2, "m"], "priya": [31, 1.02, 1.0, 0.03, 0.1, "f"], "callum": [24, 1.03, 1.0, 0.12, 0.2, "m"], "rosa": [30, 1.0, 1.0, 0.06, 0.2, "f"],
	"elif": [35, 1.0, 1.0, 0.05, 0.15, "f"], "jonas": [15, 1.04, 1.0, 0.18, 0.2, "m"],
	# technicians, teams, the duty officer
	"june": [4, 1.07, 1.03, 0.10, 0.2, "f"], "bea": [9, 1.0, 1.0, 0.08, 0.2, "f"], "olav": [27, 0.92, 0.96, 0.10, 0.3, "m"], "helena": [20, 0.92, 0.94, 0.0, 0.1, "f"],
	"ops1": [28, 1.0, 1.0, 0.08, 0.25, "f"], "electric": [36, 0.98, 0.97, 0.12, 0.25, "m"], "guard": [33, 0.95, 0.96, 0.05, 0.2, "m"], "chief": [5, 0.98, 0.96, 0.0, 0.3, "f"],
	"ramp": [12, 1.05, 0.98, 0.12, 0.3, "m"], "tug": [23, 1.0, 0.98, 0.08, 0.2, "f"], "snow": [13, 0.96, 0.95, 0.10, 0.35, "m"], "liaison": [22, 1.0, 1.0, 0.0, 0.1, "f"],
	# at the other end of a line
	"fuel": [26, 0.94, 0.97, 0.15, 0.25, "m"], "terminal": [8, 1.02, 1.0, 0.06, 0.1, "f"], "met": [34, 0.95, 1.0, 0.05, 0.1, "m"], "center": [18, 1.02, 0.97, 0.0, 0.1, "m"], "airline": [0, 1.0, 1.0, 0.06, 0.1, "f"],
	"police": [11, 0.95, 0.96, 0.0, 0.2, "m"], "hospital": [10, 1.0, 1.0, 0.04, 0.2, "f"], "firm": [25, 0.95, 0.96, 0.15, 0.2, "m"], "press": [1, 1.05, 1.0, 0.05, 0.2, "f"], "town": [24, 0.92, 1.03, 0.10, 0.2, "m"], "fence": [50, 1.0, 1.04, 0.10, 0.3, "m"]}
const ALSO := {"ops": "ops1", "winter": "snow", "fire": "chief", "security": "guard", "electrician": "electric", "ops 1": "ops1", "fire chief": "chief", "ramp chief": "ramp", "tow team": "tug", "snow team": "snow", "duty officer": "helena",
	"marta reyes": "ops1", "pavel novak": "electric", "karim aziz": "guard", "rosa lund": "chief", "tomas vega": "ramp", "una kelly": "tug", "gustav moen": "snow", "grace tan": "liaison", "bay center": "center", "ctr": "center",
	"extra_controller": "emil", "extra_technician": "lena hoff", "extra_electrician": "joana reis"}      # people/look.gd
const REGULARS := {&"DEL": "noor", &"GND": "samuel", &"TWR": "walter", &"APP": "ingrid", &"CTR": "center"}
const WOMEN := ["amara", "carla", "elif", "grace", "ingrid", "keiko", "maya", "olivia", "quinn", "rosa", "tessa", "vera", "ximena", "zoe", "bea", "dina", "fiona", "hana", "joana", "lena", "noor", "priya", "sofia", "una", "willa", "marta", "helena", "june"]
const ATIS := {"speaker": 3, "tempo": 0.86, "pitch": 0.98, "loudness": 0.0, "uh": 0.0, "breath": 0.0}

static var _by_callsign := {}                    ## callsign -> mouth, so that a replay finds the voice of an aircraft that has left

# ------------------------------------------------------------------ people of the airport
static func player() -> Dictionary:
	return {"speaker": PLAYER, "tempo": 0.98, "pitch": 1.0, "loudness": 0.0, "uh": 0.0, "breath": 0.12, "me": true}

static func desk(pos: StringName) -> Dictionary:
	if pos == &"ATIS": return ATIS.duplicate()
	return staff(who_at(pos))

## Id of the person at a desk: the endless airport has three teams, elsewhere it is always the same four.
static func who_at(pos: StringName) -> String:
	var free: Variant = Game.get("free")
	if free is Node or free is RefCounted:
		var crew: Variant = free.get("crew")
		if crew is Object and crew.has_method("who") and PEOPLE.has(str(crew.who(pos))): return str(crew.who(pos))
	return REGULARS.get(pos, "walter")

static func staff(who: String) -> Dictionary:
	var k := who.to_lower().strip_edges(); k = ALSO.get(k, k)
	if not PEOPLE.has(k) and PEOPLE.has(k.get_slice(" ", 0)): k = k.get_slice(" ", 0)
	if PEOPLE.has(k): var p: Array = PEOPLE[k]; return {"id": k, "speaker": p[0], "tempo": p[1], "pitch": p[2], "loudness": 0.0, "uh": p[3], "breath": p[4]}
	# somebody new (a person the player has hired): man or woman by the first name, the rest by the whole name
	var sex := "f" if k.get_slice(" ", 0) in WOMEN else "m"; var best := -1.0; var s := 15
	for i in ABOUT.size():
		if i in HERE or ABOUT[i][0] <= 0.0 or RadioVoices.SPEAKERS[i][1] != sex: continue
		var v := pow(_dice(k, i), 1.0 / ABOUT[i][0])
		if v > best: best = v; s = i
	return {"id": k, "speaker": s, "tempo": 0.94 + 0.12 * _dice(k, 901), "pitch": 0.97 + 0.06 * _dice(k, 902), "loudness": 0.0, "uh": 0.12 * _dice(k, 903), "breath": 0.3 * _dice(k, 904)}

# ------------------------------------------------------------------ crews
static func pilot(ac: Aircraft) -> Dictionary:
	if ac == null: return staff("center")
	var m: Variant = ac.tags.get("mouth"); var name_ := str(ac.tags.get("pilot", ac.callsign))
	if not m is Array or m.size() != 4 or str(m[3]) != name_:
		m = _choose(ac, name_); ac.tags.mouth = m
		if _by_callsign.size() > 600: _by_callsign.clear()
	_by_callsign[ac.callsign] = m
	return _person(m)

static func _person(m: Array) -> Dictionary:
	var k := str(m[3])
	return {"speaker": int(m[0]), "tempo": float(m[1]) * float(CAREFUL.get(RadioVoices.SPEAKERS[int(m[0])][2], 1.0)), "pitch": float(m[2]), "loudness": 0.0, "uh": 0.22 * _dice(k, 903), "breath": 0.15 + 0.45 * _dice(k, 904), "crew": true}

## [speaker, tempo, pitch, name]
static func _choose(ac: Aircraft, name_: String) -> Array:
	var near := {}; var here := {}                 # speakers in use: on this frequency, and anywhere
	for a: Aircraft in _others(ac):
		var m: Array = a.tags.mouth; here[int(m[0])] = float(m[2])
		if a.controller == ac.controller or (ac.controller == &"" and a.controller == &"DEL"): near[int(m[0])] = float(m[2])
	for p in [&"DEL", &"GND", &"TWR", &"APP"]: var s: int = PEOPLE[who_at(p)][0]; near[s] = 1.0; here[s] = 1.0
	if KNOWN.has(name_):
		var k: Array = KNOWN[name_]; var pitch: float = k[2]
		if near.has(k[0]): pitch = near[k[0]] - 0.06 if near[k[0]] >= pitch else near[k[0]] + 0.06      # his double is already talking here
		return [k[0], k[1], pitch, name_]
	var list := candidates(ac, name_); var pitch := 0.965 + 0.07 * _dice(name_, 902); var tempo := 0.95 + 0.11 * _dice(name_, 901)
	for s: int in list: if not here.has(s) and not _like_any(s, near): return [s, tempo, pitch, name_]
	for s: int in list: if not near.has(s) and not _like_any(s, near): return [s, tempo, pitch, name_]
	for s: int in list: if not near.has(s): return [s, tempo, pitch, name_]
	var s: int = list[0]; return [s, tempo, near[s] - 0.06 if near[s] >= 1.0 else near[s] + 0.06, name_]

static func _others(ac: Aircraft) -> Array:
	return Sim.aircraft.filter(func(a): return a != ac and a.tags.get("mouth") is Array and a.phase != Aircraft.Phase.CRASHED)

static func _like_any(s: int, used: Dictionary) -> bool:
	for a in ALIKE.get(s, []): if used.has(a): return true
	return false

## Every speaker this crew could have, the most fitting first. Always the same order for the same airline, name and way of talking.
static func candidates(ac: Aircraft, name_: String) -> Array:
	var home: Dictionary = HOME.get(ac.airline, HOME[""]); var lean: Dictionary = LEAN.get(Phraseology.style_of(ac), {}); var many := {}; var l := []
	for i in ABOUT.size():
		if ABOUT[i][0] > 0.0 and not i in HERE: many[RadioVoices.SPEAKERS[i][2]] = many.get(RadioVoices.SPEAKERS[i][2], 0.0) + ABOUT[i][0]
	for i in ABOUT.size():
		if ABOUT[i][0] <= 0.0 or i in HERE: continue
		var r: String = RadioVoices.SPEAKERS[i][2]; var share: float = (float(home.get(r, 0.6)) + (12.0 if lean.has(r) else 0.0)) * float(lean.get(r, 1.0)) * ABOUT[i][0] / many[r] * (0.72 if RadioVoices.SPEAKERS[i][1] == "f" else 1.0)
		l.append([pow(_dice(name_ + ac.airline, i), 100.0 / share), i])          # a lottery in which every speaker has as many tickets as his share
	l.sort_custom(func(a, b): return a[0] > b[0]); return l.map(func(x): return x[1])

## 0..1, the same for ever for one name and number.
static func _dice(k: String, n: int) -> float:
	return clampf(Phraseology.roll("%s#%d" % [k, n], 9973) / 9973.0, 0.0001, 0.9999)

static func of_message(m: Dictionary) -> Dictionary:
	if m.get("from", "") != "PILOT": return player() if m.get("player", false) else desk(m.get("pos", &"TWR"))
	for a in Sim.aircraft: if a.id == m.get("ac_id", -1): return pilot(a)
	return of_callsign(str(m.get("callsign", m.get("cs", ""))))

static func of_callsign(cs: String) -> Dictionary:
	if _by_callsign.has(cs): return _person(_by_callsign[cs])
	var a := Aircraft.new(); a.callsign = cs; a.airline = cs.left(3) if HOME.has(cs.left(3)) else ""; return _person(_choose(a, cs))

# ------------------------------------------------------------------ what a microphone hears besides the voice
const NEAR_M := 14000.0                          ## up to here a signal is perfect
const EDGE_M := 82000.0                          ## and here it can just be understood
const TRUCKS := ["Snow team", "Fire"]
const CARS := ["Ops 1", "Snow team", "Electrician"]

static func scene(ac: Aircraft, clean := false) -> Dictionary:
	if clean: return {"kind": &"clean", "behind": "", "far": 0.0, "set": {"lo": 230.0, "hi": 3500.0, "presence": 3.0, "box": -1.0, "drive": 0.24}, "level": -1.0}
	if ac == null: return {"kind": &"radio", "far": 0.15, "behind": "air_jet", "behind_db": -33.5, "set": {}}         # on a tape, long gone
	var k := ac.callsign; var d := Vector2(ac.pos.x, ac.pos.z).length(); var far := clampf((d - NEAR_M) / (EDGE_M - NEAR_M), 0.0, 1.0)
	far = clampf(0.85 * pow(far, 1.3) + 0.06 * _dice(k, 911), 0.0, 0.9)
	# every set is another one: a little lower or brighter, more or less overdriven, and some crews always come in softer than others
	var s := {"lo": 230.0 + 60.0 * _dice(k, 912), "hi": lerpf(2800.0, 3300.0, _dice(k, 913)) - 250.0 * far, "presence": 1.5 + 2.0 * _dice(k, 914), "box": -1.0 + 2.0 * _dice(k, 915), "drive": 0.38 + 0.06 * _dice(k, 916)}
	var out := {"kind": &"radio", "far": far, "behind": "air_jet", "behind_db": -33.5, "set": s, "level": clampf(-5.0 + 4.0 * (_dice(k, 917) + _dice(k, 918)), -5.0, 2.0)}
	if ac.callsign in CARS or ac.id < 0 and ac.id > -200:
		out.behind = "air_truck" if ac.callsign in TRUCKS else "air_car"; out.behind_db = -27.0 if ac.callsign in TRUCKS else -30.0; out.far = 0.05 * _dice(k, 911); out.level = maxf(out.level, -2.0); s.lo = 290.0; s.box = 2.0; return out
	var t := ac.perf(); var eng: String = t.eng
	if k.to_upper().begins_with("RESCUE") or k.to_upper().begins_with("COAST") or eng == "rotor": out.behind = "air_rotor"; out.behind_db = -26.0; out.shake = 0.8; out.level = maxf(out.level, -3.0); s.drive = 0.44; return out
	match eng:
		"piston": out.behind = "air_piston"; out.behind_db = -24.0; out.far = minf(far + 0.10, 1.0); s.box = 2.0; s.drive = 0.44
		"prop": out.behind = "air_prop"; out.behind_db = -28.0
		_: out.behind = "air_heavy" if int(t.size) >= 4 or t.wake == "H" else ("air_biz" if ac.airline == "" else "air_jet"); out.behind_db = -33.0 if out.behind == "air_biz" else -33.5
	# quiet at the gate, loud in the climb
	if not ac.engines_on: out.behind_db -= 6.0
	elif ac.on_ground: out.behind_db -= 1.0
	else: out.behind_db += minf(clampf((ac.ias - 160.0) / 60.0, 0.0, 1.0) + ac.thrust, 2.0)
	if ac.emergency != "" or ac.on_fire: out.level = maxf(out.level, -3.0)
	if ac.emergency in ["engine", "hydraulic", "bird"] and not ac.on_ground or ac.on_fire: out.alarm = true
	return out
