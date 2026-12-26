extends Node
## STUB - replaced by the flight-sim builder. Keeps the documented interface so the project boots.
var running := false
var time := 0.0
var time_scale := 1.0
var hour := 9.0
var aircraft: Array[Aircraft] = []
var wx := WeatherState.new()
var atis := {"letter": "A", "text": ""}
var rwy_config := {"flow": "WEST", "arr": ["27R"], "dep": ["27L"]}
var vehicles: Array = []
var alerts := {}
var score := {"points": 0}
func reset(cfg: Dictionary) -> void:
	aircraft.clear(); time = 0.0; hour = cfg.hour; wx = WeatherState.from_preset(cfg.weather); running = true; Bus.weather_changed.emit(wx)
func _process(delta: float) -> void:
	if running: step(delta * time_scale)
func step(dt: float) -> void:
	time += dt; hour = fposmod(hour + dt / 3600.0, 24.0)
func add_aircraft(a: Aircraft) -> void:
	aircraft.append(a); Bus.aircraft_added.emit(a)
func remove_aircraft(a: Aircraft) -> void:
	aircraft.erase(a); Bus.aircraft_removed.emit(a)
func available_commands(_ac: Aircraft, _pos: StringName) -> Array: return []
func execute(_ac: Aircraft, _cmd: Dictionary) -> Dictionary: return {"ok": true, "reason": ""}
func report() -> Dictionary: return {}
