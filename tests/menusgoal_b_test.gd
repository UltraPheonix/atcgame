extends "res://tests/menusgoalbase.gd"
func run() -> Array: return await go([[1.0, 3, [&"TWR"]], [0.25, 4, [&"TWR"]], [0.45, 7, [&"GND"]]])
