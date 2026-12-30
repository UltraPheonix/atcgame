extends "res://tests/play_tower_test.gd"
## An hour of rain with all four desks run by the computer.

func run() -> Array:
	await open({"weather": arg("play_wx", "rain"), "hour": 15.0, "seed": int(arg("play_seed", "22")), "staffing": {&"DEL": "AI", &"GND": "AI", &"TWR": "AI", &"APP": "AI"}})
	play(minutes * 60.0); judge("rain"); return await close()
