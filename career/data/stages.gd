extends RefCounted
## The four stages of the airport. A stage is reached when its key projects are finished and the reputation is high enough;
## nothing here is bought directly. Index = stage number.

## Prices in the game are the owner's share. Public airport funds pay the rest of large building work.
const PRICE_NOTE := "Prices are your share. Public airport funds pay the rest of large building work."

## rep_cap: how well known a place of this size can be. service: the region's daily payment for a controlled airfield, paid only for a
## shift that was worked. scale: size of fines and rewards. limits: overdraft and largest total debt. people: most employees.
const S := [
	{},
	{"id": 1, "name": "Airstrip", "title": "Halden Airstrip", "service": 290, "scale": 1.0, "rep_cap": 48.0, "overdraft": 1200, "max_debt": 3000, "upkeep": 55, "people": 0, "crews": 2, "base_rate": 10.5,
		"text": "A hut beside a 1,840 m runway, a laptop and a handheld radio. Light aircraft by day. You do every job yourself."},
	{"id": 2, "name": "Local airport", "title": "Halden Local Airport", "service": 620, "scale": 2.4, "rep_cap": 68.0, "overdraft": 5000, "max_debt": 26000, "upkeep": 190, "people": 3, "crews": 2, "base_rate": 10.5,
		"text": "A small tower with a real desk, runway lights, the first scheduled turboprops and your first employee."},
	{"id": 3, "name": "Regional airport", "title": "Halden Regional Airport", "service": 1300, "scale": 6.5, "rep_cap": 86.0, "overdraft": 24000, "max_debt": 170000, "upkeep": 800, "people": 7, "crews": 3, "base_rate": 11.0,
		"text": "A terminal with gates, surface radar and an instrument landing system. Jets come, and Ground and Tower are separate desks."},
	{"id": 4, "name": "International airport", "title": "Halden Bay International", "service": 2600, "scale": 13.0, "rep_cap": 100.0, "overdraft": 50000, "max_debt": 480000, "upkeep": 2600, "people": 12, "crews": 3, "base_rate": 13.0,
		"text": "The full Halden Bay: two runways, cargo, wide-body jets, the radar room and four desks."},
]

## What has to be true to reach stage n.
const GOALS := {
	2: {"projects": ["runway_lights", "apron_regional", "small_tower"], "reputation": 36.0, "shifts": 6, "equipment": {"radio": 2}},
	3: {"projects": ["runway_long", "terminal", "ground_desk", "surface_radar", "ils_south"], "reputation": 52.0, "shifts": 12, "equipment": {"display": 2}},
	4: {"projects": ["main_tower", "radar_room", "second_runway", "cargo_apron", "gates_wide"], "reputation": 72.0, "shifts": 26, "equipment": {"display": 3, "radio": 3}},
}

## The big airport of the company: everybody who belongs to it (technicians, firemen, the ramp) is in its upkeep.
const BAY := {"id": 3, "name": "Halden Bay", "title": "Halden Bay Airport", "service": 1300, "scale": 6.5, "rep_cap": 92.0, "overdraft": 15000, "max_debt": 90000, "upkeep": 3100, "people": 6, "crews": 2, "base_rate": 20.0, "text": ""}
static func get_stage(n: int, place := "") -> Dictionary:
	return BAY if place == "bay" else S[clampi(n, 1, 4)]
