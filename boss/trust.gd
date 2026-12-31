class_name BossTrust
extends RefCounted
## "What they may decide alone." With a right somebody starts at the first sign and does not ask. It costs mistakes: few when he is good and rested, more when he is tired or has been given too much.

const RIGHTS := {     ## id -> [who, what it means, kinds]
	"tech_power": ["olav", "Goes to every electrical fault at once", ["power_cut", "gen_stops", "line_fails", "transformer_hot", "fuel_pump", "battery_string", "breaker_trips", "brownout", "lift_stuck"]],
	"tech_water": ["bea", "Looks after cooling and water without asking", ["cooling_fails", "pump_stops", "chiller_trips", "water_leak", "water_air", "water_filter", "hose_pressure"]],
	"tech_net": ["bea", "Restarts computers and changes over radios and radar", ["server_hang", "radar_down", "card_fails", "fibre_cut", "tx_stuck", "radio_down", "aerial_wet", "radar_motor", "radar_channel", "radar_air", "radar_ice", "phones_dead", "hall_smoke"]],
	"tech_small": ["olav", "Does the small jobs in the tower when there is time", ["camera_dirty", "door_open", "cloud_dirty", "water_terminal"]],
	"ops_runway": ["ops1", "Clears the runways of birds, deer and things that lie there", ["debris", "birds", "deer", "low_fog"]],
	"elec_power": ["electric", "Changes over lines and landing beams, and mends them", ["power_line", "ils", "lights", "radar_head", "drain"]],
	"elec_small": ["electric", "Repairs sensors, bridges and pumps without a word from you", ["wind_sensor", "vis_sensor", "mast_stuck", "bridge", "fuel_pump_farm", "ground_power", "fire_engine"]],
	"guard_go": ["guard", "Looks after strangers, fences and lost bags", ["fence_hole", "stranger", "bag_alone", "drone", "crowd"]],
	"chief_go": ["chief", "Sends the engines at the first word", ["fuel_spill", "stand_fire", "truck_crash", "terminal_smoke", "ill_person", "tyre_burst", "long_landing"]],
	"chief_air": ["chief", "Stands ready at the runway when a crew asks for help", ["bird_strike", "engine_fail", "smoke_cabin", "low_fuel", "gear_stuck"]],
	"gates_5": ["ramp", "Moves planes to another gate if nobody waits longer than 5 minutes", ["gate_blocked", "neighbour_closed"]],
	"ramp_go": ["ramp", "Solves trouble on the apron with his own people", ["bags", "flat_tyre", "tow_broken", "ramp_storm"]],
	"snow_go": ["snow", "Treats a runway as soon as it freezes, and orders fluid", ["frost", "deice_short"]],
	"turn": ["walter", "Turns the runways when the wind turns", ["wind_turned"]],
	"swap": ["walter", "Swaps people at the desks when somebody needs it", ["desk_ill", "desk_full", "close_call", "quarrel"]],
	"center": ["liaison", "Agrees numbers with Center and the airlines", ["holding", "flight_crew", "press"]],
}
const MANY := 2                          ## more rights than this for one person: he has to do too much at once

var b: BossBrain
var on := {}
var used := {}
var wrong := {}
var last := {}
var book: Array = []
var of_kind := {}
var _told := {}                          ## who -> times of the last orders about things that he could decide alone
var _said := {}

func _init(brain: BossBrain) -> void:
	b = brain
	for r in RIGHTS: on[r] = false; used[r] = 0; wrong[r] = 0; last[r] = ""; for k in RIGHTS[r][2]: of_kind[k] = r

func count(who: String) -> int: return RIGHTS.keys().filter(func(r): return on[r] and RIGHTS[r][0] == who).size()
func _row(r: String) -> Dictionary: return {"id": r, "who": RIGHTS[r][0], "text": RIGHTS[r][1], "on": on[r], "used": used[r], "mistakes": wrong[r], "last": last[r], "kinds": RIGHTS[r][2]}
func rights(who: String) -> Array: return RIGHTS.keys().filter(func(r): return RIGHTS[r][0] == who).map(_row)
func all() -> Array: return RIGHTS.keys().map(_row)
func given() -> Array: return RIGHTS.keys().filter(func(r): return on[r]).map(_row)
func give(r: String, yes := true, _sure := false) -> Dictionary:
	if not RIGHTS.has(r): return b.no("What do you mean?")
	var who: String = RIGHTS[r][0]; if on[r] == yes: return b.yes("That's how we do it already.", who)
	on[r] = yes; b.staff.p[who].bond = clampf(b.staff.p[who].bond + (4.0 if yes else -3.0), 0.0, 100.0); b.touch("trust")
	if yes: for i in b.incidents.list: if i.waits == "you" and i.owner == "": consider(i)
	return b.yes(["Good. I'll do that from now on, and tell you afterwards.", "OK. I'll take care of those, and you'll hear about it afterwards.", "Fine by me. You'll get a word when it's done."][(int(b.time) + who.unicode_at(0) + who.length()) % 3] if yes else "All right. I'll ask you first.", who)
func give_all(who: String, yes := true, _sure := false) -> Dictionary:
	var a := b.yes("There is nothing to give.", who); for r in RIGHTS: if RIGHTS[r][0] == who: a = give(r, yes)
	return a

## A new incident: does somebody have the right to deal with it?
func consider(i: Dictionary) -> void:
	var r: String = of_kind.get(i.kind, ""); if r == "" or not on[r] or i._handed != "": return
	var who: String = RIGHTS[r][0]; var x: Dictionary = b.staff.p[who]; if x.state in ["away", "aside"]: return
	i._handed = who; i._trust = r; i._lit = b.time + b.rng.randf_range(5.0, 13.0); used[r] += 1; last[r] = "%s %s" % [b.clock(b.time), i.title]
	var good: bool = i.large or b.rng.randf() > mistake(who); book.append({"t": b.time, "clock": b.clock(b.time), "who": who, "text": "%s: started without asking" % i.title if good else "%s: took it for something harmless at first" % i.title, "good": good, "incident": i.id}); if book.size() > 60: book.pop_front()
	if not good: wrong[r] += 1; i._lit += 70.0; i.heat = minf(0.99, i.heat + 0.10); b.incidents._tell(i, who, "I thought it was nothing."); b.day.hit("safety", 0.5, "%s misjudged something: %s" % [x.short, String(i.title).to_lower()], i.id)
	b.touch("trust")
## The boss has said himself what is to be done. Three times in twenty minutes, to somebody who knows his job: then it is not help any more. He says so once
const OFTEN := 3
func told(i: Dictionary) -> void:
	var r: String = of_kind.get(i.kind, ""); if r == "" or on[r]: return
	var who: String = RIGHTS[r][0]; var l: Array = _told.get(who, []).filter(func(t: float) -> bool: return b.time - t < 1200.0); l.append(b.time); _told[who] = l; if l.size() < OFTEN: return
	var x: Dictionary = b.staff.p[who]; x.mood = maxf(0.0, x.mood - 4.0); x.bond = maxf(0.0, x.bond - 1.5)
	if not _said.has(who) and not x.state in ["away", "aside"]: _said[who] = true; b.say(who, b.voice.of(who, "let_me", "You know, you don't have to ask me about these every time. I can just take care of them."), "radio")
func mistake(who: String) -> float:
	var x: Dictionary = b.staff.p[who]; return clampf(0.27 - 0.22 * x.skill + 0.0016 * maxf(0.0, x.tired - 30.0) + 0.05 * maxi(0, count(who) - MANY), 0.03, 0.4)
