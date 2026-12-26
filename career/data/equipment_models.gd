extends RefCounted
## What can be bought for the control rooms. For each kind the models from worst to best; model 0 is "none".
## wear: condition points lost per working day. fault: chance of a fault per shift in perfect condition. upkeep: $ per day.
## object: the thing to show in the tower. lifts_faults etc. are read by equipment.gd.

const KINDS := ["radio", "display", "surface", "lights", "ils", "weather", "phones", "generator"]
const NAMES := {"radio": "Radio", "display": "Traffic display", "surface": "Surface radar", "lights": "Airfield lights", "ils": "Instrument landing system", "weather": "Weather station", "phones": "Phones and recorder", "generator": "Emergency power"}

const M := {
	"radio": [
		{"name": "None", "price": 0},
		{"name": "Handheld radio", "price": 180, "stage": 1, "wear": 3.2, "fault": 0.05, "upkeep": 2, "service": 25, "maker": "Pell", "object": "handheld_radio", "channels": 1, "range_nm": 15.0, "crackle": 0.32, "text": "One frequency, short range, a lot of noise."},
		{"name": "Desk radio", "price": 850, "stage": 1, "wear": 1.9, "fault": 0.022, "upkeep": 6, "service": 70, "maker": "Pell", "object": "desk_radio", "channels": 2, "range_nm": 40.0, "crackle": 0.12, "text": "Two frequencies and a proper antenna. Airlines ask for it."},
		{"name": "Four-channel voice system", "price": 9800, "stage": 3, "wear": 1.5, "fault": 0.014, "upkeep": 45, "service": 520, "maker": "Corvane", "object": "voice_system", "channels": 4, "range_nm": 80.0, "crackle": 0.04, "text": "Every desk on its own frequency at the same time."},
		{"name": "Voice system with a second transmitter", "price": 42000, "stage": 4, "wear": 1.2, "fault": 0.006, "upkeep": 120, "service": 1500, "maker": "Corvane", "object": "voice_system_dual", "channels": 4, "range_nm": 100.0, "crackle": 0.02, "backup": true, "text": "If one transmitter fails the other takes over within 2 seconds."}],
	"display": [
		{"name": "None", "price": 0},
		{"name": "Laptop with a flight-tracking page", "price": 400, "stage": 1, "wear": 2.6, "fault": 0.05, "upkeep": 3, "service": 30, "maker": "Halvard", "object": "laptop", "update_s": 10.0, "delay_s": 8.0, "range_nm": 25.0, "text": "Positions come over the internet, 8 seconds old. Some light aircraft are missing."},
		{"name": "Transponder radar", "price": 5200, "stage": 2, "wear": 1.8, "fault": 0.022, "upkeep": 30, "service": 320, "maker": "Halvard", "object": "small_radar", "update_s": 5.0, "delay_s": 0.0, "range_nm": 40.0, "altitudes": true, "text": "A new position every 5 seconds, with altitude and speed."},
		{"name": "Approach radar", "price": 38000, "stage": 3, "wear": 1.4, "fault": 0.014, "upkeep": 140, "service": 1700, "maker": "Corvane", "object": "approach_radar", "update_s": 5.0, "delay_s": 0.0, "range_nm": 60.0, "altitudes": true, "weather": true, "primary": true, "text": "Also shows rain, and aircraft without a transponder."},
		{"name": "Approach radar with conflict warning", "price": 88000, "stage": 4, "wear": 1.1, "fault": 0.007, "upkeep": 260, "service": 3400, "maker": "Corvane", "object": "approach_radar_dual", "update_s": 4.0, "delay_s": 0.0, "range_nm": 80.0, "altitudes": true, "weather": true, "primary": true, "conflict_alert": true, "backup": true, "text": "Warns 90 seconds before two aircraft come too close. Two computers, so it rarely goes blank."}],
	"surface": [
		{"name": "None", "price": 0},
		{"name": "Surface radar", "price": 6800, "stage": 2, "project": "surface_radar", "wear": 1.7, "fault": 0.02, "upkeep": 35, "service": 380, "maker": "Norrby", "object": "surface_radar", "update_s": 1.0, "labels": 0.8, "text": "Aircraft and vehicles as shapes, most of them with a callsign."},
		{"name": "Surface radar with runway warning", "price": 46000, "stage": 4, "wear": 1.2, "fault": 0.008, "upkeep": 150, "service": 1800, "maker": "Norrby", "object": "surface_radar_2", "update_s": 1.0, "labels": 1.0, "runway_warning": true, "text": "Every callsign, and a warning when a runway is occupied while someone is landing."}],
	"lights": [
		{"name": "None", "price": 0},
		{"name": "Runway edge lights", "price": 1500, "stage": 1, "project": "runway_lights", "wear": 1.8, "fault": 0.02, "upkeep": 8, "service": 90, "maker": "Lumen", "object": "light_panel", "levels": 3, "text": "Three brightness steps."},
		{"name": "Approach lights and glide path lights", "price": 5600, "stage": 2, "needs_project": "runway_lights", "wear": 1.6, "fault": 0.016, "upkeep": 28, "service": 300, "maker": "Lumen", "object": "light_panel_2", "levels": 5, "papi": true, "approach": true, "text": "Pilots see the runway earlier and fly the right slope, so fewer go around."},
		{"name": "LED lights with stop bars", "price": 48000, "stage": 4, "wear": 0.9, "fault": 0.006, "upkeep": 90, "service": 1300, "maker": "Lumen", "object": "light_panel_3", "levels": 5, "papi": true, "approach": true, "stopbars": true, "text": "Red stop bars at every runway holding point, and lamps that last."}],
	"ils": [
		{"name": "None", "price": 0},
		{"name": "Category I landing system", "price": 7800, "stage": 2, "project": "ils_south", "wear": 1.5, "fault": 0.014, "upkeep": 45, "service": 460, "maker": "Norrby", "object": "ils_monitor", "min_ceiling_ft": 200.0, "min_vis_sm": 0.5, "text": "Landings down to 200 ft cloud and 1/2 mile."},
		{"name": "Category III landing system", "price": 74000, "stage": 4, "wear": 1.1, "fault": 0.006, "upkeep": 210, "service": 2600, "maker": "Norrby", "object": "ils_monitor_2", "min_ceiling_ft": 0.0, "min_vis_sm": 0.12, "text": "Landings in almost any fog."}],
	"weather": [
		{"name": "None", "price": 0},
		{"name": "Windsock and thermometer", "price": 60, "stage": 1, "wear": 0.8, "fault": 0.004, "upkeep": 0, "service": 15, "maker": "Skerry", "object": "windsock", "update_s": 0.0, "error_deg": 20.0, "error_kt": 4.0, "text": "You read the wind by eye: within about 20 degrees and 4 knots."},
		{"name": "Automatic weather station", "price": 900, "stage": 1, "wear": 1.5, "fault": 0.018, "upkeep": 6, "service": 70, "maker": "Skerry", "object": "weather_station", "update_s": 10.0, "error_deg": 5.0, "error_kt": 1.0, "altimeter": true, "text": "Wind, temperature and altimeter setting every 10 seconds."},
		{"name": "Weather station with cloud height and runway visibility", "price": 14500, "stage": 3, "wear": 1.3, "fault": 0.01, "upkeep": 40, "service": 620, "maker": "Skerry", "object": "weather_station_2", "update_s": 3.0, "error_deg": 0.0, "error_kt": 0.0, "altimeter": true, "cloud_height": true, "runway_visibility": true, "wind_shear": true, "text": "Also cloud height, visibility along the runway and wind shear warnings."}],
	"phones": [
		{"name": "None", "price": 0},
		{"name": "Mobile phone", "price": 90, "stage": 1, "wear": 1.0, "fault": 0.01, "upkeep": 2, "service": 15, "maker": "Pell", "object": "mobile_phone", "call_s": 45.0, "text": "Reaching the fire service takes about 45 seconds."},
		{"name": "Desk phones and voice recorder", "price": 1400, "stage": 2, "wear": 1.2, "fault": 0.01, "upkeep": 9, "service": 90, "maker": "Pell", "object": "desk_phones", "call_s": 20.0, "recorder": true, "text": "A recording settles who said what: fines after an incident are 25% lower."},
		{"name": "Direct lines and digital recorder", "price": 11500, "stage": 3, "wear": 1.0, "fault": 0.006, "upkeep": 40, "service": 480, "maker": "Corvane", "object": "direct_lines", "call_s": 6.0, "recorder": true, "crash_alarm": true, "text": "One button calls the fire station, ambulance and police: 6 seconds."}],
	"generator": [
		{"name": "None", "price": 0},
		{"name": "Portable generator", "price": 700, "stage": 1, "wear": 1.2, "fault": 0.03, "upkeep": 4, "service": 60, "maker": "Brandt", "object": "portable_generator", "gap_s": 75.0, "text": "Somebody has to go out and start it: 75 seconds without power."},
		{"name": "Standby generator", "price": 6200, "stage": 2, "wear": 1.0, "fault": 0.014, "upkeep": 22, "service": 260, "maker": "Brandt", "object": "standby_generator", "gap_s": 12.0, "text": "Starts by itself: 12 seconds without power."},
		{"name": "Standby generator with batteries", "price": 34000, "stage": 3, "wear": 0.8, "fault": 0.005, "upkeep": 70, "service": 900, "maker": "Brandt", "object": "battery_generator", "gap_s": 0.5, "text": "The screens do not even flicker."}],
}

## What the player starts with.
const START := {"radio": 1, "display": 1, "surface": 0, "lights": 0, "ils": 0, "weather": 1, "phones": 1, "generator": 0}

## Kinds that run software. A new release appears every `every` working days; being behind makes faults more likely and the display slower.
const SOFTWARE := {
	"radio": {"every": 19, "from_model": 3, "cost": [0, 0, 0, 260, 600]},
	"display": {"every": 9, "from_model": 1, "cost": [0, 20, 130, 600, 1100]},
	"surface": {"every": 13, "from_model": 1, "cost": [0, 150, 620]},
	"weather": {"every": 17, "from_model": 2, "cost": [0, 0, 40, 220]},
	"phones": {"every": 23, "from_model": 3, "cost": [0, 0, 0, 180]},
}

## Things that go wrong during a shift. min/max: seconds it lasts. effects: overrides of the effects dictionary while it lasts.
## weight 0 = only when caused by something else. fallback: what the player does instead.
const FAULTS := {
	"radio": [
		{"id": "crackle", "weight": 3, "min": 150, "max": 300, "title": "Radio interference", "text": "The radio crackles badly. Some words get lost.", "fallback": "Speak in short instructions and ask for a repeat when a read-back is unclear.", "effects": {"radio_crackle": 0.75, "radio_dropout": 0.18}},
		{"id": "dead", "weight": 1, "min": 60, "max": 110, "title": "Radio dead", "text": "The transmitter has stopped. Nobody hears you.", "fallback": "Use the signal lamp from the window until the radio is back.", "effects": {"radio_ok": false, "radio_dropout": 1.0}}],
	"display": [
		{"id": "blank", "weight": 3, "min": 40, "max": 40, "title": "Traffic display blank", "text": "The traffic display has gone blank and restarts. It takes 40 seconds.", "fallback": "Work from the strips and the window. Give no new headings until the picture is back.", "effects": {"display_ok": false}},
		{"id": "frozen", "weight": 2, "min": 60, "max": 120, "title": "Traffic display frozen", "text": "The picture has stopped moving. Positions on it are old.", "fallback": "Ask pilots for their position and look out of the window.", "effects": {"display_frozen": true}},
		{"id": "slow", "weight": 2, "min": 180, "max": 360, "title": "Traffic display slow", "text": "New positions come only every 15 seconds.", "fallback": "Leave more room between aircraft: 5 miles instead of 3.", "effects": {"display_update_s": 15.0}}],
	"surface": [
		{"id": "blank", "weight": 2, "min": 60, "max": 150, "title": "Surface radar off", "text": "The surface radar has stopped.", "fallback": "Look out of the window and ask aircraft to report clear of the runway.", "effects": {"surface_ok": false}},
		{"id": "labels", "weight": 3, "min": 180, "max": 400, "title": "Surface radar without callsigns", "text": "The surface radar shows shapes but no callsigns.", "fallback": "Match the shapes with the strips, and ask aircraft where they are.", "effects": {"surface_labels": 0.0}}],
	"lights": [
		{"id": "dim", "weight": 3, "min": 240, "max": 480, "title": "Runway lights dim", "text": "One circuit has failed. Every second runway light is out.", "fallback": "Set the remaining lights brighter and tell pilots before they land.", "effects": {"lights_out": 0.5, "lights_max": 3}},
		{"id": "dark", "weight": 1, "min": 90, "max": 180, "title": "Runway lights off", "text": "The runway lights are off.", "fallback": "At night: no landings until they are back. Send aircraft around or let them wait.", "effects": {"lights_ok": false, "lights_out": 1.0, "lights_max": 0}}],
	"ils": [
		{"id": "off", "weight": 2, "min": 240, "max": 420, "title": "Instrument landing system off", "text": "The landing signal has switched itself off.", "fallback": "Clear aircraft for a visual approach, or an RNAV approach in cloud.", "effects": {"ils_ok": false}},
		{"id": "slope", "weight": 2, "min": 240, "max": 480, "title": "No glide path signal", "text": "Only the left-right part of the landing signal works.", "fallback": "Give pilots their distance and altitude, or use another approach.", "effects": {"ils_glide_path": false}}],
	"weather": [
		{"id": "wind", "weight": 3, "min": 240, "max": 500, "title": "Wind display stuck", "text": "The wind display no longer changes.", "fallback": "Read the windsock from the window.", "effects": {"wind_frozen": true}},
		{"id": "altimeter", "weight": 1, "min": 240, "max": 480, "title": "No altimeter setting", "text": "The altimeter setting has disappeared from the weather screen.", "fallback": "Ask the regional centre for it by phone.", "effects": {"altimeter_ok": false}}],
	"phones": [
		{"id": "line", "weight": 1, "min": 300, "max": 600, "title": "Phone line down", "text": "The line to the fire station is down.", "fallback": "Call them by mobile phone: 45 seconds.", "effects": {"emergency_call_s": 45.0}}],
	"generator": [],
}
const POWER_CUT := {"id": "power", "title": "Power cut", "text": "The mains power has failed.", "fallback": "Battery radio, the window and the signal lamp until the generator runs.",
	"effects": {"power_ok": false, "display_ok": false, "surface_ok": false, "lights_ok": false, "lights_out": 1.0, "ils_ok": false, "wind_frozen": true, "radio_crackle": 0.5}}
