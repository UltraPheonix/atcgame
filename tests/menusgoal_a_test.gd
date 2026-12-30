extends "res://tests/menusgoalbase.gd"
func run() -> Array: return await go([[0.45, 3, [&"TWR"]], [0.75, 4, [&"TWR"]], [0.1, 5, [&"TWR"]]])
