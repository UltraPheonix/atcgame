class_name AircraftTypes
extends RefCounted
## Dimensions (metres) and performance. `pos` of an aircraft is the point on the ground midway between the main gear.
## nose/tail: distance from pos to nose tip / tail tip. nose_gear: distance pos -> nose wheel.
## v*: knots IAS. climb/descent: ft/min. acc/dec: m/s^2 on the runway. size: stand size class (1 GA,2 regional,3 narrow,4 wide).

const T := {
	"A320": {"name": "Airbus A320", "len": 37.6, "span": 35.8, "height": 11.8, "fus_d": 4.0, "nose": 16.3, "nose_gear": 12.6, "track": 7.6, "engines": 2, "eng": "jet", "wake": "M", "size": 3, "vr": 140, "v2": 147, "vref": 136, "climb": 2600, "climb_ias": 250, "acc": 2.0, "dec": 2.1, "spoken": "Airbus three twenty"},
	"A321": {"name": "Airbus A321neo", "len": 44.5, "span": 35.8, "height": 11.8, "fus_d": 4.0, "nose": 20.3, "nose_gear": 16.9, "track": 7.6, "engines": 2, "eng": "jet", "wake": "M", "size": 3, "vr": 148, "v2": 155, "vref": 142, "climb": 2300, "climb_ias": 250, "acc": 1.9, "dec": 2.0, "spoken": "Airbus three twenty one"},
	"B738": {"name": "Boeing 737-800", "len": 39.5, "span": 35.8, "height": 12.5, "fus_d": 3.8, "nose": 18.2, "nose_gear": 15.6, "track": 5.7, "engines": 2, "eng": "jet", "wake": "M", "size": 3, "vr": 143, "v2": 150, "vref": 141, "climb": 2500, "climb_ias": 250, "acc": 2.0, "dec": 2.0, "spoken": "Boeing seven thirty seven"},
	"E190": {"name": "Embraer E190", "len": 36.2, "span": 28.7, "height": 10.6, "fus_d": 3.2, "nose": 16.6, "nose_gear": 13.8, "track": 5.9, "engines": 2, "eng": "jet", "wake": "M", "size": 2, "vr": 134, "v2": 140, "vref": 128, "climb": 2700, "climb_ias": 250, "acc": 2.1, "dec": 2.1, "spoken": "Embraer one ninety"},
	"CRJ9": {"name": "Bombardier CRJ-900", "len": 36.2, "span": 24.9, "height": 7.5, "fus_d": 2.7, "nose": 19.0, "nose_gear": 17.3, "track": 4.1, "engines": 2, "eng": "jet_tail", "wake": "M", "size": 2, "vr": 138, "v2": 144, "vref": 134, "climb": 2500, "climb_ias": 250, "acc": 2.0, "dec": 2.0, "spoken": "C R J nine hundred"},
	"AT76": {"name": "ATR 72-600", "len": 27.2, "span": 27.1, "height": 7.7, "fus_d": 2.9, "nose": 11.9, "nose_gear": 10.8, "track": 4.1, "engines": 2, "eng": "prop", "wake": "M", "size": 2, "vr": 108, "v2": 114, "vref": 108, "climb": 1500, "climb_ias": 170, "acc": 1.8, "dec": 2.0, "spoken": "A T R seventy two"},
	"A333": {"name": "Airbus A330-300", "len": 63.7, "span": 60.3, "height": 16.8, "fus_d": 5.6, "nose": 30.0, "nose_gear": 25.4, "track": 10.7, "engines": 2, "eng": "jet", "wake": "H", "size": 4, "vr": 148, "v2": 156, "vref": 140, "climb": 2000, "climb_ias": 250, "acc": 1.7, "dec": 1.8, "spoken": "Airbus three thirty"},
	"B789": {"name": "Boeing 787-9", "len": 62.8, "span": 60.1, "height": 17.0, "fus_d": 5.8, "nose": 29.5, "nose_gear": 25.8, "track": 9.8, "engines": 2, "eng": "jet", "wake": "H", "size": 4, "vr": 152, "v2": 160, "vref": 144, "climb": 2200, "climb_ias": 250, "acc": 1.8, "dec": 1.8, "spoken": "Boeing seven eighty seven"},
	"B77W": {"name": "Boeing 777-300ER", "len": 73.9, "span": 64.8, "height": 18.5, "fus_d": 6.2, "nose": 37.1, "nose_gear": 31.2, "track": 11.0, "engines": 2, "eng": "jet", "wake": "H", "size": 4, "vr": 160, "v2": 168, "vref": 149, "climb": 2000, "climb_ias": 250, "acc": 1.7, "dec": 1.8, "spoken": "Boeing triple seven"},
	"B748": {"name": "Boeing 747-8", "len": 76.3, "span": 68.4, "height": 19.4, "fus_d": 6.5, "nose": 33.5, "nose_gear": 29.7, "track": 11.0, "engines": 4, "eng": "jet", "wake": "H", "size": 4, "vr": 162, "v2": 172, "vref": 152, "climb": 1800, "climb_ias": 250, "acc": 1.6, "dec": 1.7, "spoken": "Boeing seven forty seven"},
	"B763": {"name": "Boeing 767-300F", "len": 54.9, "span": 47.6, "height": 15.9, "fus_d": 5.0, "nose": 25.5, "nose_gear": 22.8, "track": 9.3, "engines": 2, "eng": "jet", "wake": "H", "size": 4, "vr": 148, "v2": 156, "vref": 140, "climb": 2200, "climb_ias": 250, "acc": 1.8, "dec": 1.9, "spoken": "Boeing seven sixty seven"},
	"C56X": {"name": "Cessna Citation Excel", "len": 15.8, "span": 17.2, "height": 5.2, "fus_d": 1.9, "nose": 8.2, "nose_gear": 6.6, "track": 4.5, "engines": 2, "eng": "jet_tail", "wake": "L", "size": 1, "vr": 108, "v2": 115, "vref": 110, "climb": 3200, "climb_ias": 240, "acc": 2.3, "dec": 2.2, "spoken": "Citation"},
	"C172": {"name": "Cessna 172 Skyhawk", "len": 8.3, "span": 11.0, "height": 2.7, "fus_d": 1.2, "nose": 2.6, "nose_gear": 1.6, "track": 2.5, "engines": 1, "eng": "piston", "wake": "L", "size": 1, "vr": 55, "v2": 62, "vref": 62, "climb": 700, "climb_ias": 75, "acc": 1.5, "dec": 1.8, "spoken": "Skyhawk"},
}

static func get_type(id: String) -> Dictionary:
	return T.get(id, T["A320"])
