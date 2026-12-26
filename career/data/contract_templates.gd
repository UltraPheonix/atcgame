extends RefCounted
## Contracts the airport can be offered.
## kind: airline | tenant | fuel | cargo | supplier. needs: projects. rep: reputation. days: term in working days.
## airline/cargo: pay_day = $ per served day, pay_flight = extra $ per flight on time, on_time = promised share, flights = in one shift, types, hours = when they fly ([] = any time),
##   rate = extra movements per hour, penalty = $ for a day below the promise.
## tenant/fuel: pay_day (needs a worked shift), per_pax = $ per passenger or per_dep = $ per departure, all from the traffic the player handled.
## supplier: cost_day and what it does (effect, read by equipment.gd, calendar.gd).
## notice: what the player notices while controlling.

const T := {
	# ---------------------------------------------------------------- airstrip
	"flying_club": {"kind": "airline", "party": "Halden Flying Club", "airline": "", "types": {"C172": 1.0}, "stage": 1, "until": 2, "needs": ["stands_ga"], "rep": 20, "days": 14, "pay_day": 45, "pay_flight": 14, "on_time": 0.70, "flights": 2, "hours": [], "rate": 2.0, "penalty": 40,
		"notice": "Two more Skyhawks in every shift, often close behind each other.", "they": "2 training flights in every shift", "you": "7 of 10 flights on time"},
	"survey": {"kind": "airline", "party": "Bay Survey", "airline": "", "types": {"C172": 0.4, "C56X": 0.6}, "stage": 1, "until": 3, "needs": ["runway_lights"], "rep": 27, "days": 10, "pay_day": 60, "pay_flight": 35, "on_time": 0.75, "flights": 1, "hours": [6.0, 11.0], "rate": 1.0, "penalty": 60,
		"notice": "A survey aircraft wants to leave early in the morning while the air is calm.", "they": "1 survey flight every morning", "you": "8 of 10 flights on time, open in the morning"},
	"cafe": {"kind": "tenant", "party": "Kestrel Cafe", "stage": 1, "until": 4, "needs": ["waiting_room"], "rep": 18, "days": 24, "pay_day": 22, "per_pax": 1.6, "penalty": 0,
		"notice": "Visitors come to watch. The rent rises with every passenger you handle.", "they": "Rent, and $1.60 for each passenger", "you": "The waiting room"},
	# ---------------------------------------------------------------- local airport
	"harborlink": {"kind": "airline", "party": "Harborlink", "airline": "HBL", "types": {"AT76": 1.0}, "stage": 1, "until": 4, "needs": ["apron_regional", "small_tower"], "rep": 30, "days": 20, "pay_day": 160, "pay_flight": 70, "on_time": 0.75, "flights": 3, "hours": [], "rate": 2.0, "penalty": 220,
		"notice": "ATR 72 turboprops between the light aircraft: faster on final, and heavier behind them.", "they": "3 scheduled turboprops in every shift", "you": "8 of 10 on time, one regional stand free"},
	"ridgeline": {"kind": "airline", "party": "Ridgeline Connect", "airline": "RDG", "types": {"AT76": 0.6, "CRJ9": 0.4}, "stage": 2, "until": 4, "needs": ["stands_remote"], "rep": 38, "days": 20, "pay_day": 230, "pay_flight": 95, "on_time": 0.78, "flights": 3, "hours": [], "rate": 1.5, "penalty": 300,
		"notice": "Quick turnrounds: they ask for pushback 25 minutes after landing.", "they": "3 regional flights in every shift", "you": "8 of 10 on time"},
	"air_taxi": {"kind": "airline", "party": "Silverline Charter", "airline": "", "types": {"C56X": 1.0}, "stage": 2, "until": 4, "needs": ["stands_ga"], "rep": 34, "days": 16, "pay_day": 110, "pay_flight": 80, "on_time": 0.80, "flights": 2, "hours": [], "rate": 1.0, "penalty": 160,
		"notice": "Business jets: light, but as fast as an airliner on final.", "they": "2 charter flights in every shift", "you": "8 of 10 on time"},
	"fuel_supply": {"kind": "fuel", "party": "Borealis Fuel", "stage": 2, "until": 4, "needs": ["fuel_farm"], "rep": 30, "days": 30, "pay_day": 60, "per_dep": 34.0, "penalty": 0,
		"notice": "Fuel trucks cross the apron, and aircraft stay on the stand a few minutes longer.", "they": "$34 for every departure you handle", "you": "The fuel store in working order"},
	# ---------------------------------------------------------------- regional airport
	"bellwether": {"kind": "airline", "party": "Bellwether", "airline": "BLW", "types": {"E190": 0.6, "A320": 0.4}, "stage": 3, "until": 4, "needs": ["terminal"], "rep": 50, "days": 24, "pay_day": 520, "pay_flight": 190, "on_time": 0.78, "flights": 3, "hours": [], "rate": 1.5, "penalty": 700,
		"notice": "The first jets that come every day.", "they": "3 jets in every shift", "you": "8 of 10 on time, one gate"},
	"skylark": {"kind": "airline", "party": "Skylark", "airline": "SKL", "types": {"B738": 0.7, "A320": 0.3}, "stage": 3, "until": 4, "needs": ["gates_east"], "rep": 55, "days": 24, "pay_day": 480, "pay_flight": 230, "on_time": 0.84, "flights": 4, "hours": [], "rate": 2.0, "penalty": 1200,
		"notice": "A low-cost airline in a hurry: many flights, short turnrounds, no patience for a queue.", "they": "4 jets in every shift", "you": "More than 8 of 10 on time"},
	"northcoast": {"kind": "airline", "party": "Northcoast Airlines", "airline": "NTC", "types": {"B738": 0.6, "E190": 0.4}, "stage": 3, "until": 4, "needs": ["gates_west"], "rep": 60, "days": 28, "pay_day": 900, "pay_flight": 240, "on_time": 0.80, "flights": 4, "hours": [], "rate": 2.0, "penalty": 1300,
		"notice": "Flights arrive in groups so that passengers can change. Expect four landings within 10 minutes.", "they": "4 jets in every shift, in groups", "you": "8 of 10 on time"},
	"sunterra": {"kind": "airline", "party": "Sunterra Vacations", "airline": "SNT", "types": {"A321": 0.6, "B738": 0.4}, "stage": 3, "until": 4, "needs": ["terminal"], "rep": 54, "days": 14, "pay_day": 380, "pay_flight": 300, "on_time": 0.72, "flights": 2, "hours": [6.0, 14.0], "rate": 1.0, "penalty": 600,
		"notice": "Full holiday jets in the morning.", "they": "2 holiday flights every morning", "you": "7 of 10 on time"},
	"shops": {"kind": "tenant", "party": "Harbour Retail", "stage": 3, "until": 4, "needs": ["terminal"], "rep": 48, "days": 30, "pay_day": 120, "per_pax": 0.75, "penalty": 0,
		"notice": "Shops in the terminal. The rent follows the number of passengers you handle.", "they": "Rent, and $0.75 for each passenger", "you": "Terminal space"},
	"handling": {"kind": "tenant", "party": "Quay Ground Services", "stage": 3, "until": 4, "needs": ["terminal"], "rep": 48, "days": 30, "pay_day": 150, "per_dep": 45.0, "penalty": 0, "effect": "fast_turnround",
		"notice": "More baggage carts and tugs on the apron. Aircraft are ready to leave 5 minutes sooner.", "they": "$45 for every departure, faster turnrounds", "you": "Two parking areas on the apron"},
	"car_hire": {"kind": "tenant", "party": "Anchor Car Hire", "stage": 3, "until": 4, "needs": ["terminal"], "rep": 44, "days": 30, "pay_day": 90, "per_pax": 0.25, "penalty": 0,
		"notice": "A desk in the arrivals hall.", "they": "Rent, and $0.25 for each passenger", "you": "A desk and 20 parking spaces"},
	# ---------------------------------------------------------------- international airport
	"meridian": {"kind": "airline", "party": "Meridian Air", "airline": "MBA", "types": {"A320": 0.45, "A321": 0.35, "B789": 0.2}, "stage": 3, "until": 4, "needs": ["gates_west", "gates_east"], "rep": 68, "days": 36, "pay_day": 1700, "pay_flight": 420, "on_time": 0.85, "flights": 5, "hours": [], "rate": 2.5, "penalty": 3000,
		"notice": "Halden becomes a base: Meridian flights at every hour, with connections that must not be missed.", "they": "5 flights in every shift", "you": "More than 8 of 10 on time, two gates"},
	"albatross": {"kind": "airline", "party": "Albatross International", "airline": "ALB", "types": {"A333": 0.6, "B789": 0.4}, "stage": 3, "until": 4, "needs": ["gates_wide"], "rep": 72, "days": 30, "pay_day": 1500, "pay_flight": 900, "on_time": 0.80, "flights": 2, "hours": [14.0, 22.0], "rate": 1.0, "penalty": 2800,
		"notice": "Wide-body jets in the afternoon and evening. Leave 5 to 6 miles behind them.", "they": "2 long-haul flights every evening", "you": "8 of 10 on time, a wide-body gate"},
	"pacific_crown": {"kind": "airline", "party": "Pacific Crown", "airline": "PCR", "types": {"B77W": 0.55, "B789": 0.45}, "stage": 4, "until": 4, "needs": ["gates_wide", "lounge"], "rep": 80, "days": 36, "pay_day": 2400, "pay_flight": 1300, "on_time": 0.84, "flights": 2, "hours": [9.0, 16.0], "rate": 1.0, "penalty": 4200,
		"notice": "The heaviest passenger jets, around midday.", "they": "2 long-haul flights every day around noon", "you": "More than 8 of 10 on time, the lounge"},
	"aurelia": {"kind": "airline", "party": "Aurelia", "airline": "AUR", "types": {"A333": 0.5, "B789": 0.3, "A321": 0.2}, "stage": 4, "until": 4, "needs": ["gates_wide"], "rep": 76, "days": 30, "pay_day": 1500, "pay_flight": 950, "on_time": 0.82, "flights": 2, "hours": [16.0, 24.0], "rate": 1.0, "penalty": 3000,
		"notice": "Evening flights to Europe. They all want to leave at the same time.", "they": "2 long-haul flights every evening", "you": "More than 8 of 10 on time"},
	"vertex": {"kind": "cargo", "party": "Vertex Cargo", "airline": "VTX", "types": {"B748": 0.45, "B763": 0.55}, "stage": 3, "until": 4, "needs": ["cargo_apron"], "rep": 64, "days": 24, "pay_day": 1300, "pay_flight": 800, "on_time": 0.78, "flights": 3, "hours": [4.0, 7.0], "rate": 2.0, "penalty": 2400,
		"notice": "Heavy freighters before sunrise. The wake behind a 747 needs 6 miles for a light aircraft.", "they": "3 heavy freighters every morning, 04:00 to 07:00", "you": "8 of 10 on time"},
	"novus": {"kind": "cargo", "party": "Novus Air Freight", "airline": "NVC", "types": {"B763": 1.0}, "stage": 3, "until": 4, "needs": ["cargo_apron"], "rep": 58, "days": 24, "pay_day": 900, "pay_flight": 520, "on_time": 0.75, "flights": 2, "hours": [20.0, 24.0], "rate": 1.5, "penalty": 1500,
		"notice": "Two freighters late in the evening.", "they": "2 freighters every evening, 20:00 to 24:00", "you": "8 of 10 on time"},
	"long_haul_shops": {"kind": "tenant", "party": "Duty Free Halden", "stage": 4, "until": 4, "needs": ["gates_wide", "lounge"], "rep": 74, "days": 36, "pay_day": 400, "per_pax": 0.9, "penalty": 0,
		"notice": "Passengers spend more, so every landing earns more.", "they": "Rent, and $0.90 for each passenger", "you": "Space beside the lounge"},
	# ---------------------------------------------------------------- suppliers
	"maintenance": {"kind": "supplier", "party": "Bright & Moss Technical", "stage": 1, "until": 4, "needs": ["small_tower"], "rep": 0, "days": 20, "cost_day": [0, 28, 70, 380, 1150], "effect": "maintenance",
		"notice": "Equipment wears 45% more slowly, and a fault is repaired in half the time.", "they": "A technician every working day", "you": "A daily fee"},
	"forecast": {"kind": "supplier", "party": "Skerry Weather Data", "stage": 1, "until": 4, "needs": [], "rep": 0, "days": 20, "cost_day": [0, 9, 25, 90, 240], "effect": "forecast",
		"notice": "The outlook for the next 3 days is right 95 times in 100 instead of 75.", "they": "A forecast for Halden every morning", "you": "A daily fee"},
	"software_care": {"kind": "supplier", "party": "Halvard Support", "stage": 2, "until": 4, "needs": [], "rep": 0, "days": 24, "cost_day": [0, 12, 34, 150, 380], "effect": "software",
		"notice": "Software is updated overnight, without you having to think of it.", "they": "Every update installed within a day", "you": "A daily fee"},
	"winter_service": {"kind": "supplier", "party": "Dunn Road and Runway", "stage": 1, "until": 4, "needs": [], "rep": 0, "days": 16, "cost_day": [0, 12, 40, 160, 420], "effect": "snow",
		"notice": "In snow the runway is cleared in 3 minutes instead of 9.", "they": "Snow ploughs ready on the airfield", "you": "A daily fee", "months": [11, 12, 1, 2, 3]},
}
