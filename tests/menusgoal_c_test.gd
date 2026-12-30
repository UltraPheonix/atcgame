extends "res://tests/menusgoalbase.gd"
func run() -> Array: return await go([[1.0, 8, [&"APP"]], [0.45, 5, [&"APP"]], [0.45, 5, [&"DEL"]]])
