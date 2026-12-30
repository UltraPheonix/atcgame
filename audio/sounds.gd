class_name Sounds
extends RefCounted
## Catalogue of every sound made by tools/make_audio.py.
## name -> [extension, variants (0 = single file, n = name_1..name_n), loop, base volume dB, reach (m at which it plays at full volume), outside]
## `outside` sounds go through the cab glass (Audio.set_inside).

const T := {
	# aircraft and airfield, loops
	"jet_idle": ["ogg", 0, true, 0.0, 60.0, true], "jet_taxi": ["ogg", 0, true, 0.0, 60.0, true], "jet_takeoff": ["ogg", 0, true, 0.0, 300.0, true], "jet_flyby": ["ogg", 0, true, 0.0, 260.0, true],
	"turboprop": ["ogg", 0, true, 0.0, 150.0, true], "piston": ["ogg", 0, true, 0.0, 70.0, true], "reverse_thrust": ["ogg", 0, true, 0.0, 280.0, true], "siren": ["ogg", 0, true, -4.0, 60.0, true],
	"touchdown": ["wav", 3, false, 0.0, 200.0, true], "crash_boom": ["ogg", 0, false, 0.0, 400.0, true], "thunder": ["ogg", 3, false, 0.0, 800.0, true],
	# weather and rooms, loops
	"wind_glass": ["ogg", 0, true, -8.0, 4.0, false], "wind_outside": ["ogg", 0, true, -6.0, 4.0, true], "rain_light": ["ogg", 0, true, -10.0, 4.0, false], "rain_heavy": ["ogg", 0, true, -7.0, 4.0, false],
	"room_tower": ["ogg", 0, true, -20.0, 4.0, false], "room_radar": ["ogg", 0, true, -16.0, 4.0, false], "apron": ["ogg", 0, true, -20.0, 4.0, true],
	# things in the tower
	"printer": ["wav", 0, false, -12.0, 1.5, false], "strip": ["wav", 3, false, -9.0, 1.5, false], "button": ["wav", 3, false, -9.0, 1.2, false], "touch_tick": ["wav", 0, false, -14.0, 1.0, false],
	"key_switch": ["wav", 0, false, -8.0, 1.5, false], "phone_ring": ["ogg", 0, false, -8.0, 3.0, false], "binoculars": ["wav", 2, false, -14.0, 1.0, false], "light_gun": ["wav", 0, false, -10.0, 1.2, false],
	"coffee": ["ogg", 0, false, -10.0, 1.8, false], "door_open": ["wav", 0, false, -8.0, 2.5, false], "door_close": ["wav", 0, false, -7.0, 2.5, false], "blind": ["wav", 0, false, -12.0, 1.8, false], "chair": ["wav", 0, false, -14.0, 1.5, false],
	"footstep_carpet": ["wav", 5, false, -11.0, 1.5, false], "footstep_metal": ["wav", 5, false, -7.0, 2.0, false],
	# radio
	"squelch_in": ["wav", 0, false, 0.0, 2.0, false], "squelch_out": ["wav", 0, false, 0.0, 2.0, false], "mic_click": ["wav", 0, false, -4.0, 2.0, false], "radio_blip": ["wav", 0, false, 0.0, 2.0, false],
	"radio_noise": ["ogg", 0, true, 0.0, 2.0, false], "radio_blocked": ["wav", 0, false, -12.0, 2.0, false],
	# behind a voice (tools/make_radio_audio.py): cockpits, cabs and rooms as a microphone hears them, all equally loud; radio/speaker.gd sets how much of it
	"air_jet": ["ogg", 0, true, 0.0, 2.0, false], "air_heavy": ["ogg", 0, true, 0.0, 2.0, false], "air_biz": ["ogg", 0, true, 0.0, 2.0, false], "air_prop": ["ogg", 0, true, 0.0, 2.0, false], "air_piston": ["ogg", 0, true, 0.0, 2.0, false], "air_rotor": ["ogg", 0, true, 0.0, 2.0, false],
	"air_car": ["ogg", 0, true, 0.0, 2.0, false], "air_truck": ["ogg", 0, true, 0.0, 2.0, false], "air_siren": ["ogg", 0, true, 0.0, 2.0, false], "air_office": ["ogg", 0, true, 0.0, 2.0, false], "air_yard": ["ogg", 0, true, 0.0, 2.0, false], "air_chime": ["ogg", 0, true, 0.0, 2.0, false],
	"air_crackle": ["ogg", 0, true, 0.0, 2.0, false], "air_squeal": ["ogg", 0, true, 0.0, 2.0, false], "air_hum": ["ogg", 0, true, 0.0, 2.0, false], "air_key": ["wav", 3, false, 0.0, 2.0, false], "air_tail": ["wav", 3, false, 0.0, 2.0, false], "air_lift": ["wav", 2, false, -6.0, 2.0, false], "air_gong": ["ogg", 0, false, -6.0, 2.0, false],
	# alerts
	"conflict_alert": ["wav", 0, false, -9.0, 3.0, false], "caution_chime": ["wav", 0, false, -11.0, 3.0, false], "incursion_alarm": ["wav", 0, false, -9.0, 3.0, false],
	# interface
	"ui_click": ["wav", 0, false, -10.0, 2.0, false], "ui_hover": ["wav", 0, false, -22.0, 2.0, false], "ui_confirm": ["wav", 0, false, -12.0, 2.0, false], "ui_error": ["wav", 0, false, -12.0, 2.0, false],
	"ui_page": ["wav", 0, false, -14.0, 2.0, false], "ui_strip": ["wav", 0, false, -12.0, 2.0, false], "ui_open": ["wav", 0, false, -14.0, 2.0, false], "ui_close": ["wav", 0, false, -14.0, 2.0, false],
	"ui_notice": ["wav", 0, false, -14.0, 2.0, false], "ui_success": ["wav", 0, false, -12.0, 2.0, false],
	"menu_music": ["ogg", 0, true, -9.0, 2.0, false],
}
## Other names people may reasonably use for the same thing.
const ALIAS := {
	"click": "ui_click", "hover": "ui_hover", "confirm": "ui_confirm", "error": "ui_error", "page": "ui_page", "tick": "touch_tick", "notice": "ui_notice", "success": "ui_success", "open": "ui_open", "close": "ui_close",
	"strip_clack": "strip", "strip_printer": "printer", "footstep": "footstep_carpet", "step_carpet": "footstep_carpet", "step_metal": "footstep_metal", "door": "door_open", "phone": "phone_ring", "crash_phone": "phone_ring",
	"key": "key_switch", "switch": "button", "binocular": "binoculars", "binocular_click": "binoculars", "coffee_pour": "coffee", "coffee_machine": "coffee", "conflict": "conflict_alert", "caution": "caution_chime", "incursion": "incursion_alarm",
	"alarm": "conflict_alert", "music": "menu_music", "wind": "wind_glass", "rain": "rain_light", "touchscreen_tick": "touch_tick", "button_click": "button", "knob": "touch_tick", "dimmer": "touch_tick", "toggle": "button", "lever": "key_switch",
}
