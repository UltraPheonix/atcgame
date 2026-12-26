class_name PanelRegistry
extends RefCounted
## Every screen in the tower: which script draws it, its pixel size, its physical size (m) and context handed to setup(ctx).

const P := {
	# position consoles
	"delivery": {"script": "res://panels/delivery.gd", "res": Vector2i(1280, 900), "size": Vector2(0.68, 0.478), "ctx": {"position": &"DEL"}, "title": "Flight data"},
	"strips_del": {"script": "res://panels/strips.gd", "res": Vector2i(900, 1200), "size": Vector2(0.42, 0.56), "ctx": {"position": &"DEL"}, "title": "Delivery strips"},
	"asde_gnd": {"script": "res://panels/surface.gd", "res": Vector2i(1600, 900), "size": Vector2(0.92, 0.5175), "ctx": {"position": &"GND"}, "title": "Surface radar"},
	"strips_gnd": {"script": "res://panels/strips.gd", "res": Vector2i(900, 1200), "size": Vector2(0.42, 0.56), "ctx": {"position": &"GND"}, "title": "Ground strips"},
	"asde_twr": {"script": "res://panels/surface.gd", "res": Vector2i(1600, 900), "size": Vector2(0.78, 0.43875), "ctx": {"position": &"TWR"}, "title": "Surface radar"},
	"radar_twr": {"script": "res://panels/radar.gd", "res": Vector2i(1100, 1100), "size": Vector2(0.5, 0.5), "ctx": {"position": &"TWR"}, "title": "Tower radar"},
	"strips_twr": {"script": "res://panels/strips.gd", "res": Vector2i(900, 1200), "size": Vector2(0.42, 0.56), "ctx": {"position": &"TWR"}, "title": "Tower strips"},
	"radar_app": {"script": "res://panels/radar.gd", "res": Vector2i(1800, 1800), "size": Vector2(0.86, 0.86), "ctx": {"position": &"APP"}, "title": "Approach radar"},
	"strips_app": {"script": "res://panels/strips.gd", "res": Vector2i(900, 1200), "size": Vector2(0.42, 0.56), "ctx": {"position": &"APP"}, "title": "Approach strips"},
	"voice_del": {"script": "res://panels/voice.gd", "res": Vector2i(720, 900), "size": Vector2(0.26, 0.325), "ctx": {"position": &"DEL"}, "title": "Voice panel"},
	"voice_gnd": {"script": "res://panels/voice.gd", "res": Vector2i(720, 900), "size": Vector2(0.26, 0.325), "ctx": {"position": &"GND"}, "title": "Voice panel"},
	"voice_twr": {"script": "res://panels/voice.gd", "res": Vector2i(720, 900), "size": Vector2(0.26, 0.325), "ctx": {"position": &"TWR"}, "title": "Voice panel"},
	"voice_app": {"script": "res://panels/voice.gd", "res": Vector2i(720, 900), "size": Vector2(0.26, 0.325), "ctx": {"position": &"APP"}, "title": "Voice panel"},
	# command touchscreens: where the player builds and sends every instruction. One per desk. There is no handheld version: away from the desk you have to run back.
	"command_del": {"script": "res://panels/command.gd", "res": Vector2i(1000, 1300), "size": Vector2(0.36, 0.468), "ctx": {"position": &"DEL"}, "title": "Command screen"},
	"command_gnd": {"script": "res://panels/command.gd", "res": Vector2i(1000, 1300), "size": Vector2(0.36, 0.468), "ctx": {"position": &"GND"}, "title": "Command screen"},
	"command_twr": {"script": "res://panels/command.gd", "res": Vector2i(1000, 1300), "size": Vector2(0.36, 0.468), "ctx": {"position": &"TWR"}, "title": "Command screen"},
	"command_app": {"script": "res://panels/command.gd", "res": Vector2i(1000, 1300), "size": Vector2(0.36, 0.468), "ctx": {"position": &"APP"}, "title": "Command screen"},
	# shared equipment
	"weather": {"script": "res://panels/weather.gd", "res": Vector2i(1024, 768), "size": Vector2(0.44, 0.33), "ctx": {}, "title": "Weather"},
	"weather_app": {"script": "res://panels/weather.gd", "res": Vector2i(1024, 768), "size": Vector2(0.44, 0.33), "ctx": {}, "title": "Weather"},
	"atis": {"script": "res://panels/atis.gd", "res": Vector2i(1000, 760), "size": Vector2(0.44, 0.3344), "ctx": {}, "title": "ATIS"},
	"lighting": {"script": "res://panels/lighting.gd", "res": Vector2i(1280, 860), "size": Vector2(0.56, 0.37625), "ctx": {}, "title": "Airfield lighting"},
	"runway_config": {"script": "res://panels/runway_config.gd", "res": Vector2i(1000, 760), "size": Vector2(0.44, 0.3344), "ctx": {}, "title": "Runways in use"},
	"emergency": {"script": "res://panels/emergency.gd", "res": Vector2i(800, 600), "size": Vector2(0.34, 0.255), "ctx": {}, "title": "Crash alarm"},
	"console": {"script": "res://systems/console_screen.gd", "res": Vector2i(1100, 760), "size": Vector2(0.42, 0.29), "ctx": {}, "title": "Service console"},
	"staffing": {"script": "res://panels/staffing.gd", "res": Vector2i(1100, 760), "size": Vector2(0.62, 0.4284), "ctx": {}, "title": "Position board"},
	# the owner's deck and the screens on the ceiling rail (tools/make_interior.py)
	"table": {"script": "res://tower/interior/live_table.gd", "res": Vector2i(2048, 1152), "size": Vector2(2.0, 1.125), "ctx": {}, "title": "Live airport table"},
	"wall_wind": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "wind"}, "title": "Wind"},
	"wall_rwy": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "runways"}, "title": "Runways"},
	"wall_arr": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "arrivals"}, "title": "Arrivals"},
	"wall_dep": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "departures"}, "title": "Departures"},
	"wall_field": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "field"}, "title": "Airfield"},
	"wall_sys": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "systems"}, "title": "Tower systems"},
	"wall_cctv": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1120, 630), "size": Vector2(0.62, 0.34875), "ctx": {"mode": "cctv"}, "title": "Cameras"},
	"boss_sys": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1280, 800), "size": Vector2(0.56, 0.35), "ctx": {"mode": "systems"}, "title": "Tower systems"},
	"boss_cctv": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1280, 800), "size": Vector2(0.56, 0.35), "ctx": {"mode": "cctv"}, "title": "Cameras"},
	"boss_staff": {"script": "res://panels/staffing.gd", "res": Vector2i(1100, 760), "size": Vector2(0.56, 0.387), "ctx": {}, "title": "Position board"},
	# ramp desk at the west window: who stands where, and what happens at the gates
	"ramp_map": {"script": "res://tower/interior/ramp_map.gd", "res": Vector2i(1600, 900), "size": Vector2(0.92, 0.5175), "ctx": {}, "title": "Gates"},
	"ramp_list": {"script": "res://tower/interior/ramp_list.gd", "res": Vector2i(900, 1200), "size": Vector2(0.42, 0.56), "ctx": {}, "title": "Turnarounds"},
	"ramp_cctv": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1280, 800), "size": Vector2(0.56, 0.35), "ctx": {"mode": "cctv", "camera": "gates"}, "title": "Gate cameras"},
	# operations centre in the radar room: flow desk, systems desk and the big display
	"flow": {"script": "res://tower/interior/flow.gd", "res": Vector2i(1600, 900), "size": Vector2(0.92, 0.5175), "ctx": {}, "title": "Traffic flow"},
	"flow_wx": {"script": "res://panels/weather.gd", "res": Vector2i(1024, 768), "size": Vector2(0.44, 0.33), "ctx": {}, "title": "Weather"},
	"flow_field": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1280, 800), "size": Vector2(0.56, 0.35), "ctx": {"mode": "field"}, "title": "Airfield"},
	"sys_power": {"script": "res://tower/interior/power_screen.gd", "res": Vector2i(1600, 900), "size": Vector2(0.92, 0.5175), "ctx": {}, "title": "Electricity"},
	"sys_net": {"script": "res://tower/interior/network_screen.gd", "res": Vector2i(1280, 800), "size": Vector2(0.56, 0.35), "ctx": {}, "title": "Computers"},
	"sys_log": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(1280, 800), "size": Vector2(0.56, 0.35), "ctx": {"mode": "journal"}, "title": "Logbook"},
	"big_air": {"script": "res://tower/interior/wall_screen.gd", "res": Vector2i(2560, 720), "size": Vector2(3.2, 0.9), "ctx": {"mode": "airspace"}, "title": "The big picture"},
	# airfield desk (field/desk/desk.gd)
	"airport": {"script": "res://panels/airport_desk.gd", "res": Vector2i(1600, 1000), "size": Vector2(0.80, 0.50), "ctx": {}, "title": "Airfield"},
	"airport_line": {"script": "res://panels/airport_line.gd", "res": Vector2i(800, 600), "size": Vector2(0.24, 0.18), "ctx": {}, "title": "Hotline"},
}
