extends RefCounted
## Names, traits and levels for the people the player can hire.

const FIRST := ["Amara", "Bjorn", "Carla", "Daniel", "Elif", "Farid", "Grace", "Hugo", "Ingrid", "Jonas", "Keiko", "Leon", "Maya", "Nils", "Olivia", "Pavel", "Quinn", "Rosa", "Samir", "Tessa",
	"Umar", "Vera", "Wesley", "Ximena", "Yusuf", "Zoe", "Anton", "Bea", "Callum", "Dina", "Emil", "Fiona", "Gustav", "Hana", "Ivan", "Joana", "Karim", "Lena", "Marcus", "Noor", "Oskar", "Priya", "Rafael", "Sofia", "Tomas", "Una", "Viktor", "Willa"]
const LAST := ["Abbott", "Berg", "Castell", "Dahl", "Eriksen", "Ferreira", "Grant", "Haddad", "Ivers", "Jansen", "Kaur", "Lindqvist", "Moreau", "Novak", "Okafor", "Petrov", "Quist", "Rahman", "Santos", "Tanaka",
	"Ueda", "Vance", "Weber", "Yilmaz", "Zeller", "Archer", "Boateng", "Conti", "Doyle", "Engel", "Fischer", "Gallo", "Holm", "Ibarra", "Joshi", "Keller", "Larsen", "Mbeki", "Nyberg", "Osei", "Price", "Reyes", "Sato", "Thorne", "Varga", "Walsh"]

## add: changes to skill values when the person is created. The other keys are read by people.gd.
const TRAITS := {
	"calm": {"name": "Calm", "text": "Stays clear-headed in an emergency.", "add": {"nerves": 22}},
	"quick": {"name": "Quick", "text": "Answers fast, sometimes too fast.", "add": {"speed": 18, "accuracy": -7}},
	"careful": {"name": "Careful", "text": "Few mistakes, a little slower.", "add": {"accuracy": 17, "speed": -8}},
	"early": {"name": "Early riser", "text": "Shifts before 08:00 are no trouble.", "add": {}, "tired_early": 0.5},
	"late": {"name": "Night person", "text": "Shifts after 20:00 are no trouble.", "add": {}, "tired_late": 0.5},
	"fit": {"name": "Never tired", "text": "Tires 30% more slowly.", "add": {}, "tired": 0.7},
	"friendly": {"name": "Good company", "text": "Lifts the mood of everyone on the shift.", "add": {}, "team_morale": 1.5},
	"learner": {"name": "Fast learner", "text": "Training takes a third less time.", "add": {}, "learns": 1.5},
	"ambitious": {"name": "Ambitious", "text": "Improves quickly, and expects promotion.", "add": {}, "learns": 1.25, "wants_promotion": true},
	"loyal": {"name": "Loyal", "text": "Hard to lure away.", "add": {}, "loyal": true},
	"nervous": {"name": "Easily startled", "text": "Good on a normal day, slow in an emergency.", "add": {"nerves": -25, "accuracy": 6}},
	"veteran": {"name": "Thirty years at the desk", "text": "Knows everything already. Costs more.", "add": {"skill": 14, "nerves": 8}, "wage": 1.2, "learns": 0.5},
}

## wage: factor on the desk wage. error: factor on mistakes. needs: shifts worked and best skill before promotion.
const LEVELS := [
	{"name": "Trainee", "wage": 0.75, "error": 1.15, "needs": {}},
	{"name": "Controller", "wage": 1.0, "error": 1.0, "needs": {"shifts": 6, "skill": 45.0}},
	{"name": "Senior controller", "wage": 1.22, "error": 0.88, "needs": {"shifts": 16, "skill": 62.0}},
	{"name": "Supervisor", "wage": 1.45, "error": 0.8, "needs": {"shifts": 30, "skill": 74.0}, "helps_others": 0.82},
]
const DESK_WAGE := {"DEL": 95, "GND": 130, "TWR": 180, "APP": 215}      ## $ per working day for a controller
const DESK_NAMES := {"DEL": "Delivery", "GND": "Ground", "TWR": "Tower", "APP": "Approach"}
const RATING_SKILL := 45.0      ## skill needed to be rated for a desk
