class_name BossWho
## Who the people of the airport are, as tables: how they decide, what they know about which kind of machine, and who gets on with whom. Data only.

## bold: acts without asking   open: says bad news   thorough: does it properly, and slowly   warm: looks after others   proud: hides a doubt. 0 to 1
const TRAITS := {
	"walter": {"bold": 0.5, "open": 0.7, "thorough": 0.7, "warm": 0.7, "proud": 0.5}, "ingrid": {"bold": 0.7, "open": 0.8, "thorough": 0.9, "warm": 0.3, "proud": 0.8}, "samuel": {"bold": 0.7, "open": 0.4, "thorough": 0.4, "warm": 0.8, "proud": 0.4}, "noor": {"bold": 0.3, "open": 0.7, "thorough": 0.95, "warm": 0.6, "proud": 0.3},
	"elif": {"bold": 0.9, "open": 0.5, "thorough": 0.5, "warm": 0.4, "proud": 0.8}, "jonas": {"bold": 0.2, "open": 0.9, "thorough": 0.7, "warm": 0.7, "proud": 0.1}, "bea": {"bold": 0.6, "open": 0.9, "thorough": 0.9, "warm": 0.5, "proud": 0.5}, "olav": {"bold": 0.8, "open": 0.8, "thorough": 0.5, "warm": 0.4, "proud": 0.7},
	"ops1": {"bold": 0.7, "open": 0.9, "thorough": 0.8, "warm": 0.6, "proud": 0.3}, "electric": {"bold": 0.4, "open": 0.6, "thorough": 0.9, "warm": 0.6, "proud": 0.3}, "guard": {"bold": 0.6, "open": 0.5, "thorough": 0.6, "warm": 0.5, "proud": 0.5}, "chief": {"bold": 0.9, "open": 0.8, "thorough": 0.8, "warm": 0.6, "proud": 0.7},
	"ramp": {"bold": 0.9, "open": 0.4, "thorough": 0.3, "warm": 0.6, "proud": 0.6}, "tug": {"bold": 0.6, "open": 0.8, "thorough": 0.6, "warm": 0.7, "proud": 0.4}, "snow": {"bold": 0.3, "open": 0.7, "thorough": 0.7, "warm": 0.3, "proud": 0.5}, "liaison": {"bold": 0.5, "open": 0.9, "thorough": 0.8, "warm": 0.9, "proud": 0.2},
}
## The kinds of things one can be good at, and what goes wrong in them (boss/kinds.gd)
const FAMILY := {
	"power": ["power_cut", "gen_stops", "line_fails", "transformer_hot", "fuel_pump", "battery_string", "breaker_trips", "brownout"], "lift": ["lift_stuck"], "cooling": ["cooling_fails", "chiller_trips"], "water": ["pump_stops", "water_leak", "water_air", "water_filter", "hose_pressure", "water_terminal"],
	"computers": ["server_hang", "radar_down", "card_fails", "fibre_cut", "phones_dead"], "radio": ["tx_stuck", "radio_down", "aerial_wet"], "radar": ["radar_motor", "radar_channel", "radar_air", "radar_ice", "radar_head"], "small": ["camera_dirty", "door_open", "cloud_dirty"],
	"lights": ["power_line", "lights", "ils", "ground_power"], "sensors": ["mast_stuck", "wind_sensor", "vis_sensor"], "vehicles": ["fire_engine", "bridge", "fuel_pump_farm", "flat_tyre", "tow_broken"], "surface": ["debris", "drain"], "animals": ["birds", "deer"], "ice": ["frost", "deice_short"],
	"security": ["fence_hole", "stranger", "bag_alone", "drone", "crowd"], "fire": ["hall_smoke", "terminal_smoke", "stand_fire"], "rescue": ["fuel_spill", "truck_crash", "ill_person", "tyre_burst", "long_landing", "skid"], "ramp": ["bags", "gate_blocked", "ramp_storm"],
	"planes": ["bird_strike", "engine_fail", "smoke_cabin", "low_fuel", "gear_stuck"], "traffic": ["holding", "wind_turned", "low_fog", "neighbour_closed", "desk_full", "close_call", "desk_ill"], "talk": ["press", "flight_crew", "quarrel"],
}
## How much somebody knows about it, 0 to 1. What is not here he knows as a stranger does (ROLE)
const KNOWS := {
	"bea": {"water": 0.95, "cooling": 0.9, "computers": 0.8, "radio": 0.75, "radar": 0.75, "power": 0.5, "lift": 0.45, "small": 0.7, "lights": 0.4, "sensors": 0.5}, "olav": {"power": 0.9, "lift": 0.9, "water": 0.7, "cooling": 0.65, "radar": 0.6, "radio": 0.5, "computers": 0.35, "small": 0.7, "vehicles": 0.6, "lights": 0.55},
	"electric": {"lights": 0.95, "sensors": 0.8, "power": 0.7, "vehicles": 0.65, "surface": 0.6, "radar": 0.6, "computers": 0.45, "water": 0.4, "radio": 0.5}, "ops1": {"surface": 0.95, "animals": 0.8, "ice": 0.65, "rescue": 0.5, "security": 0.5, "lights": 0.4, "sensors": 0.4, "planes": 0.4},
	"guard": {"security": 0.9, "small": 0.6, "animals": 0.5, "rescue": 0.35, "surface": 0.35}, "chief": {"fire": 0.95, "rescue": 0.92, "planes": 0.85, "security": 0.45, "vehicles": 0.5}, "ramp": {"ramp": 0.9, "vehicles": 0.7, "rescue": 0.45, "water": 0.35}, "tug": {"ramp": 0.8, "vehicles": 0.8}, "snow": {"ice": 0.95, "surface": 0.6, "vehicles": 0.55},
	"liaison": {"talk": 0.92, "traffic": 0.7, "security": 0.5, "ramp": 0.4}, "walter": {"traffic": 0.92, "planes": 0.7, "surface": 0.4, "talk": 0.6}, "ingrid": {"traffic": 0.9, "planes": 0.75, "radar": 0.45}, "samuel": {"traffic": 0.75, "ramp": 0.6}, "noor": {"traffic": 0.7, "talk": 0.6}, "elif": {"traffic": 0.72, "talk": 0.55}, "jonas": {"traffic": 0.55, "talk": 0.5},
}
const STRANGE := 0.3                     ## what anybody knows about a thing he has nothing to do with
## Two who have something to do with each other: how well they work side by side (0.55 to 0.72, more is better), how fast they tell each other things (1 = as always)
const PAIRS := {
	"walter+jonas": {"side": 0.72, "tell": 1.4, "what": "teacher"}, "walter+noor": {"side": 0.68, "tell": 1.4, "what": "old friends"}, "bea+olav": {"side": 0.6, "tell": 1.2, "what": "respect and noise"}, "ingrid+samuel": {"side": 0.56, "tell": 0.7, "what": "friction"}, "elif+ingrid": {"side": 0.57, "tell": 0.6, "what": "rivals"},
	"ramp+tug": {"side": 0.66, "tell": 1.5, "what": "one leaves things out, the other adds them"}, "ops1+electric": {"side": 0.7, "tell": 1.5, "what": "one car"}, "guard+liaison": {"side": 0.7, "tell": 1.3, "what": "warm"}, "chief+ramp": {"side": 0.56, "tell": 0.8, "what": "she shouts at him"},
}

## Somebody called in from home is made like the one he stands in for
static func key(id: String) -> String: return {"extra_technician": "olav", "extra_controller": "jonas", "extra_airfield": "ops1", "extra_security": "guard", "extra_ramp": "ramp", "extra_electrician": "electric"}.get(id, id)
static func trait_of(id: String, t: String) -> float: return float(TRAITS.get(key(id), {}).get(t, 0.5))
static func family(kind: String) -> String:
	for f: String in FAMILY: if FAMILY[f].has(kind): return f
	return ""
static func knows(id: String, fam: String) -> float: return float(KNOWS.get(key(id), {}).get(fam, STRANGE))
static func pair(x: String, y: String) -> Dictionary: var a := key(x); var c := key(y); return PAIRS.get(a + "+" + c, PAIRS.get(c + "+" + a, {"side": 0.62, "tell": 1.0, "what": ""}))
