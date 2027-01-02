extends RefCounted
## Building projects. Each one has a price, a building time in working days, things it needs first, and something the player sees.
## opens: what becomes usable when it is finished (read by growth.gd). installs: equipment that comes with it. rate: extra movements per hour.
## key: counts towards the next stage. Ids of stands, taxiways and runways are those of core/airport.gd.

const P := {
	# ---------------------------------------------------------------- airstrip
	"stands_ga": {"name": "Two more light-aircraft stands", "stage": 1, "cost": 600, "days": 1, "needs": [], "upkeep": 5, "rate": 2.0,
		"text": "Stands 43 and 44. More light aircraft can stay, so more of them come.", "visible": "Two new painted stands beside the first two.",
		"opens": {"stands": ["43", "44"]}},
	"waiting_room": {"name": "Waiting room", "stage": 1, "cost": 450, "days": 1, "needs": [], "upkeep": 8, "rate": 0.5, "reputation": 2.0,
		"text": "A heated room with a counter. A cafe can rent it.", "visible": "A small wooden building behind the light-aircraft stands.", "opens": {"buildings": ["waiting_room"]}},
	"runway_lights": {"name": "Runway edge lights", "stage": 1, "cost": 1800, "days": 2, "needs": [], "upkeep": 18, "rate": 1.0, "key": true,
		"text": "The airfield can stay open until 21:00 and in poor light.", "visible": "White lights along both edges of the runway, green and red lights at its ends.",
		"installs": {"lights": 1}, "opens": {"hours": [7.0, 21.0]}},
	"apron_regional": {"name": "Regional apron", "stage": 1, "cost": 2800, "days": 2, "needs": [], "upkeep": 20, "rate": 1.0, "key": true,
		"text": "Stands 31, 32 and 33 take 70-seat turboprops.", "visible": "A new apron with three large stands west of the light aircraft.",
		"opens": {"stands": ["31", "32", "33"], "types": ["AT76"]}},
	"small_tower": {"name": "Small control tower", "stage": 1, "cost": 7400, "days": 1, "needs": ["runway_lights"], "upkeep": 35, "rate": 1.0, "key": true,
		"text": "A 20 m tower with a proper desk and room for one colleague at a Delivery desk.", "visible": "The hut is gone. A small tower stands in its place.",
		"opens": {"tower": "small", "desks": ["DEL"]}},
	# ---------------------------------------------------------------- local airport
	"stands_remote": {"name": "Five more regional stands", "stage": 2, "cost": 4200, "days": 2, "needs": ["apron_regional"], "upkeep": 40, "rate": 1.5,
		"text": "Stands 34 to 38.", "visible": "The regional apron reaches twice as far.", "opens": {"stands": ["34", "35", "36", "37", "38"]}},
	"fuel_farm": {"name": "Fuel store", "stage": 2, "cost": 4600, "days": 2, "needs": [], "upkeep": 35, "rate": 0.5,
		"text": "Aircraft can refuel here. You earn on every departure, and a fuel company can supply you.", "visible": "White tanks and fuel trucks near the aprons.", "opens": {"buildings": ["fuel_farm"]}},
	"ground_desk": {"name": "Separate Ground desk", "stage": 2, "cost": 3400, "days": 1, "needs": ["small_tower"], "upkeep": 30, "rate": 1.0, "key": true,
		"text": "Ground gets its own desk and frequency, 121.700. Someone else can move the taxiing aircraft.", "visible": "A second desk in the tower with its own radio and strips.", "opens": {"desks": ["GND"]}},
	"runway_long": {"name": "Runway at its full 3,400 m", "stage": 2, "cost": 13500, "days": 4, "needs": ["runway_lights"], "upkeep": 90, "rate": 1.0, "key": true,
		"text": "1,560 m more to the west. Jets can land and take off, and the runway can be used in both directions.", "visible": "The runway is almost twice as long, with new lights and taxiways at its western end.",
		"opens": {"full_runway": true, "types": ["E190", "CRJ9"]}},
	"surface_radar": {"name": "Surface radar", "stage": 2, "cost": 9200, "days": 3, "needs": ["ground_desk"], "upkeep": 0, "rate": 1.0, "key": true,
		"text": "Shows every aircraft and vehicle on the ground, also at night, in fog and behind the terminal.", "visible": "A turning antenna on a mast and a new screen at the Ground and Tower desks.", "installs": {"surface": 1}},
	"ils_south": {"name": "Instrument landing system, runway 09R/27L", "stage": 2, "cost": 10500, "days": 3, "needs": ["runway_long"], "upkeep": 0, "rate": 0.5, "key": true,
		"text": "Aircraft can land with cloud at 200 ft and 1/2 mile visibility.", "visible": "Orange antennas beyond both runway ends and a white hut beside each touchdown zone.", "installs": {"ils": 1}, "opens": {"ils": ["09R/27L"]}},
	"terminal": {"name": "Terminal with four gates", "stage": 2, "cost": 18500, "days": 5, "needs": ["runway_long"], "upkeep": 170, "rate": 2.0, "key": true, "reputation": 3.0,
		"text": "Gates 14 to 17 take 180-seat jets. Shops and airlines can rent space.", "visible": "The eastern part of the terminal with four gates and jet bridges.",
		"opens": {"stands": ["14", "15", "16", "17"], "types": ["A320", "B738", "A321"], "hours": [6.0, 23.0], "buildings": ["terminal_east"]}},
	# ---------------------------------------------------------------- regional airport
	"gates_east": {"name": "Gates 18 to 21", "stage": 3, "cost": 26000, "days": 3, "needs": ["terminal"], "upkeep": 130, "rate": 2.0,
		"text": "Four more gates for 180-seat jets.", "visible": "The terminal grows to the east.", "opens": {"stands": ["18", "19", "20", "21"]}},
	"gates_west": {"name": "Gates 1 to 6", "stage": 3, "cost": 38000, "days": 4, "needs": ["terminal"], "upkeep": 190, "rate": 2.5,
		"text": "Six more gates for 180-seat jets on the west side.", "visible": "A west wing with six gates.", "opens": {"stands": ["1", "2", "3", "4", "5", "6"], "buildings": ["terminal_west"]}},
	"fire_station": {"name": "Large fire station", "stage": 3, "cost": 21000, "days": 3, "needs": [], "upkeep": 160, "rate": 0.0, "reputation": 1.5,
		"text": "Fire engines reach any point of the airfield in 2 minutes. Wide-body jets need it.", "visible": "A fire station with four engines beside the apron.", "opens": {"buildings": ["fire_station"]}},
	"main_tower": {"name": "50 m control tower", "stage": 3, "cost": 62000, "days": 6, "needs": ["terminal"], "upkeep": 260, "rate": 1.0, "key": true, "reputation": 2.0,
		"text": "The whole airfield in view, a walkway around the cab and room for a radar room below it.", "visible": "The tall tower rises through the terminal.", "opens": {"tower": "main"}},
	"radar_room": {"name": "Radar room with an Approach desk", "stage": 3, "cost": 52000, "days": 4, "needs": ["main_tower"], "upkeep": 220, "rate": 2.0, "key": true,
		"text": "You guide aircraft within 40 miles yourself instead of the regional centre.", "visible": "A dark room below the tower cab with the large radar display.", "opens": {"desks": ["APP"]}},
	"gates_wide": {"name": "Wide-body gates 7 to 13", "stage": 3, "cost": 68000, "days": 5, "needs": ["gates_west", "fire_station"], "upkeep": 320, "rate": 2.0, "key": true,
		"text": "Seven gates for long-haul jets.", "visible": "The middle of the terminal with double jet bridges.", "opens": {"stands": ["7", "8", "9", "10", "11", "12", "13"], "types": ["A333", "B789", "B77W"], "buildings": ["terminal_mid"]}},
	"cargo_apron": {"name": "Cargo apron, open day and night", "stage": 3, "cost": 44000, "days": 4, "needs": ["runway_long"], "upkeep": 210, "rate": 1.5, "key": true,
		"text": "Four freighter stands, 51 to 54, and opening hours around the clock.", "visible": "A cargo building and four large stands at the west end.", "opens": {"stands": ["51", "52", "53", "54"], "types": ["B763", "B748"], "hours": [0.0, 24.0], "buildings": ["cargo_building"]}},
	"second_runway": {"name": "Second runway, 09L/27R", "stage": 3, "cost": 145000, "days": 8, "needs": ["surface_radar", "gates_west"], "upkeep": 480, "rate": 8.0, "key": true, "reputation": 3.0,
		"text": "3,000 m, 400 m north of the first. Arrivals and departures no longer share a runway, but arrivals have to cross the first one.", "visible": "A new runway and taxiway C to the north.", "opens": {"north": true}},
	# ---------------------------------------------------------------- international airport
	"ils_north": {"name": "Instrument landing system, runway 09L/27R", "stage": 4, "cost": 70000, "days": 3, "needs": ["second_runway"], "upkeep": 60, "rate": 1.5,
		"text": "Two streams of arrivals in cloud.", "visible": "Antennas beyond the north runway.", "opens": {"ils": ["09L/27R"]}},
	"rail_link": {"name": "Rail link and car park", "stage": 4, "cost": 130000, "days": 6, "needs": ["terminal"], "upkeep": 240, "rate": 2.5, "reputation": 2.0,
		"text": "More passengers, so more flights.", "visible": "A station and a multi-storey car park in front of the terminal.", "opens": {"buildings": ["rail_station", "car_park"]}},
	"lounge": {"name": "International lounge", "stage": 4, "cost": 65000, "days": 3, "needs": ["gates_wide"], "upkeep": 150, "rate": 0.5, "reputation": 2.0,
		"text": "Long-haul airlines ask for one before they sign.", "visible": "A glass lounge above the middle gates.", "opens": {"buildings": ["lounge"]}},
	"tower_systems": {"name": "New consoles in the tower and radar room", "stage": 4, "cost": 95000, "days": 4, "needs": ["radar_room"], "upkeep": 90, "rate": 1.5,
		"text": "Staff tire 25% more slowly and make fewer mistakes.", "visible": "New desks, chairs and quieter lighting on both floors.", "opens": {"buildings": ["new_consoles"]}},
}

## Open at the start of a career.
const START := {"stands": ["41", "42"], "desks": ["TWR"], "types": ["C172"], "hours": [8.0, 18.0], "tower": "hut", "buildings": ["hut", "hangar"]}
const TOWER := {"hut": {"name": "Hut", "floor_m": 0.4}, "small": {"name": "Small tower", "floor_m": 20.0}, "main": {"name": "Control tower", "floor_m": 50.0}}

## The small airport on the island has a list of its own (the company of the small tower, co.s.place == "small"). Where an id is also in P, the contracts that need it work in both places.
const ISLE := {
	"runway_lights": P.runway_lights, "apron_regional": P.apron_regional, "small_tower": P.small_tower,
	"stands_ga": {"name": "Two more small stands", "stage": 1, "cost": 700, "days": 1, "needs": [], "upkeep": 5,
		"text": "Stands 6 and 7, at the east end of the apron. More small planes can stay, so more of them come.", "visible": "The apron is longer, with two new stands."},
	"waiting_room": {"name": "A cafe beside the hall", "stage": 1, "cost": 1100, "days": 1, "needs": [], "upkeep": 8, "reputation": 2.0,
		"text": "People who wait buy coffee, and so do pilots. It earns a little with everybody who lands.", "visible": "A glass room with tables beside the hall."},
	"fuel_farm": {"name": "Fuel tank and pump", "stage": 1, "cost": 2300, "days": 2, "needs": [], "upkeep": 12,
		"text": "Nobody can buy fuel here today. With a tank, everybody who leaves buys some from you.", "visible": "A white tank and a pump at the edge of the apron."},
	"isl_approach": {"name": "Approach lamps, runway 27", "stage": 1, "cost": 1900, "days": 1, "needs": [], "upkeep": 9,
		"text": "A row of lamps leads to the runway. In mist most pilots then see where they are going.", "visible": "A row of lamps in front of the east end of the runway."},
	"isl_hangar": {"name": "Hangar for the flying club", "stage": 1, "cost": 3400, "days": 2, "needs": ["stands_ga"], "upkeep": 14, "reputation": 1.0,
		"text": "The club pays you rent for it, and its members fly here before noon.", "visible": "A green hangar east of the apron."},
	"isl_radar": {"name": "A radar of your own", "stage": 1, "cost": 5200, "days": 2, "needs": [], "upkeep": 22, "reputation": 2.0,
		"text": "A small antenna on a mast. The Planes page then shows everybody, and where they are now.", "visible": "A mast with a turning antenna south of the tower."}}
## The big airport of the company (co.s.place == "bay"). It stands there complete, and most of it is closed on the day he buys it. area: what the map on the wall of the office shows, rate: more planes an hour,
## pax / dep: $ for every passenger / departure, closed: stands that open, runway: the pair that opens. Ids that are also in P open the contracts that need them.
const BAY := {
	"stands_remote": {"name": "Regional stands 34 to 38", "stage": 1, "cost": 5000, "days": 1, "needs": [], "upkeep": 90, "rate": 3.0, "closed": ["34", "35", "36", "37", "38"],
		"text": "Five more stands for turboprops and small jets. More regional flights come.", "visible": "The barriers are gone from the regional apron."},
	"shops_hall": {"name": "Shops in the terminal", "stage": 1, "cost": 5500, "days": 1, "needs": [], "upkeep": 60, "rate": 0.0, "pax": 1.1,
		"text": "Coffee, newspapers, sandwiches. They pay you for every passenger who comes or leaves.", "visible": "The shops in the terminal are open."},
	"fuel_farm": {"name": "Buy the fuel tanks", "stage": 1, "cost": 7000, "days": 1, "needs": [], "upkeep": 80, "rate": 0.0, "tonne": 4.5,
		"text": "The tanks belong to somebody else today. Afterwards everybody who leaves buys the fuel from you.", "visible": "The fuel in the tanks is yours now."},
	"crew_rooms": {"name": "Rest rooms for your people", "stage": 1, "cost": 6000, "days": 1, "needs": [], "upkeep": 50, "rate": 0.0,
		"text": "Good beds, a kitchen, quiet. Your people tire a quarter more slowly.", "visible": "Your people rest better from tonight on."},
	"gates_west": {"name": "West pier, gates 1 to 6", "stage": 1, "cost": 12000, "days": 1, "needs": [], "upkeep": 260, "rate": 7.0, "closed": ["1", "2", "3", "4", "5", "6"],
		"text": "Six more gates for jets with 180 seats. Airlines that wait for a gate can come.", "visible": "The barriers are gone from the west pier."},
	"workshop": {"name": "A second team in the workshop", "stage": 1, "cost": 7500, "days": 1, "needs": [], "upkeep": 240, "rate": 0.0,
		"text": "Machines are looked after before they break. A third less goes wrong.", "visible": "More vans stand in front of the workshop."},
	"cargo_apron": {"name": "Cargo apron, open at night", "stage": 1, "cost": 15000, "days": 1, "needs": [], "upkeep": 300, "rate": 4.0, "closed": ["51", "52", "53", "54"],
		"text": "Four stands for freighters. The airport stays open around the clock, and heavy planes come before sunrise.", "visible": "The barriers are gone at the west end, and freighters come at night."},
	"second_runway": {"name": "Second runway, 09L/27R", "stage": 1, "cost": 27000, "days": 2, "needs": ["gates_west"], "upkeep": 420, "rate": 14.0, "runway": "09L/27R", "reputation": 3.0,
		"text": "It was closed years ago. A new surface and new lamps, and two planes can land and leave at the same time.", "visible": "The crosses are gone from the north runway, and its lamps are on."},
	"gates_wide": {"name": "Middle gates 7 to 13", "stage": 1, "cost": 25000, "days": 2, "needs": ["gates_west"], "upkeep": 380, "rate": 5.0, "closed": ["7", "8", "9", "10", "11", "12", "13"],
		"text": "Seven gates for wide jets that cross the ocean. One landing of them pays as much as three others.", "visible": "The barriers are gone from the middle gates."},
	"car_park": {"name": "Car park and buses", "stage": 1, "cost": 9000, "days": 1, "needs": ["shops_hall"], "upkeep": 110, "rate": 1.0, "pax": 1.6,
		"text": "People who can park come more often, and they pay for it.", "visible": "The car parks in front of the terminal are full."},
	"lounge": {"name": "Lounge for long-haul guests", "stage": 1, "cost": 11000, "days": 1, "needs": ["gates_wide"], "upkeep": 150, "rate": 1.0, "reputation": 2.0,
		"text": "The best airlines ask for one before they sign.", "visible": "Guests of the big airlines wait in a quiet room with big chairs."},
	"tower_systems": {"name": "New consoles in the tower", "stage": 1, "cost": 13000, "days": 1, "needs": ["crew_rooms"], "upkeep": 90, "rate": 2.0,
		"text": "Your people make fewer mistakes, and can take a few more planes.", "visible": "Your people work with better computers."}}
## What works there on the first day
const BAY_START := ["runway_lights", "apron_regional", "small_tower", "stands_ga", "runway_long", "terminal", "ground_desk", "surface_radar", "ils_south", "main_tower", "radar_room", "gates_east", "fire_station"]
## What the company works towards: from the island the big tower, from there the massive one, which a later version of the game brings (until then nobody has to pay for it).
const NEXT := {"name": "The big tower across the bay", "cash": 12000, "reputation": 45.0, "planes": 90, "built": 5}      # built: who has only saved has not shown that he can run anything
const NEXT_BAY := {"name": "The massive tower", "cash": 150000, "reputation": 65.0, "planes": 200}
static func of(id: String, place := "") -> Dictionary:
	if place == "bay" and BAY.has(id): return BAY[id]
	if place == "bay" and BAY_START.has(id): return P[id].merged({"upkeep": 0, "rate": 0.0, "installs": {}}, true)      # it stands there, and nobody pays twice for it
	return ISLE[id] if place == "small" and ISLE.has(id) else P.get(id, ISLE.get(id, BAY.get(id, {})))
static func known(id: String) -> bool: return P.has(id) or ISLE.has(id) or BAY.has(id)
static func ids(place := "") -> Array: return {"small": ISLE, "bay": BAY}.get(place, P).keys()
