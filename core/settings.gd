extends Node
## Player settings, saved to user://settings.cfg. Read with Settings.get_v("gfx/preset").

const DEFAULTS := {
	"gfx/preset": "high",          # low | medium | high | ultra
	"gfx/render_scale": 1.0,       # 0.5 .. 1.0 (MetalFX / FSR upscaling below 1)
	"gfx/fullscreen": false,
	"gfx/vsync": true,
	"gfx/fov": 72.0,
	"gfx/show_fps": false,
	"audio/master": 0.9,
	"audio/radio": 1.0,
	"audio/ambience": 0.7,
	"audio/effects": 0.8,
	"audio/voices": true,          # spoken radio
	"audio/controller_voice": true,# speak the player's own transmissions
	"control/mouse_sens": 1.0,
	"control/invert_y": false,
	"control/head_bob": true,
	"game/help": "trainee",        # command screens: trainee (filled in and explained) | controller (only what a computer knows) | expert (empty, more points)
	"game/tags": false,            # callsign tags on every aircraft out of the window (off: only the one you aim at or selected)
	"game/helpers": false,         # flat status strip and callers list over the view (off: use the screens in the tower)
	"game/hints": true,
	"game/readback_errors": true,
	"game/subtitles": true,
	"game/tutorial_done": false,
	"game/best_scores": {},
}
var data := {}
const PATH := "user://settings.cfg"

func _ready() -> void:
	data = DEFAULTS.duplicate(true)
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in DEFAULTS:
			var p: PackedStringArray = k.split("/")
			data[k] = cf.get_value(p[0], p[1], DEFAULTS[k])

func get_v(key: String) -> Variant:
	return data.get(key, DEFAULTS.get(key))

func set_v(key: String, value: Variant, save := true) -> void:
	if data.get(key) == value: return
	data[key] = value
	if save: save_file()
	Bus.settings_changed.emit()

func save_file() -> void:
	var cf := ConfigFile.new()
	for k in data:
		var p: PackedStringArray = k.split("/")
		cf.set_value(p[0], p[1], data[k])
	cf.save(PATH)

## 0 low, 1 medium, 2 high, 3 ultra
func quality() -> int:
	return ["low", "medium", "high", "ultra"].find(get_v("gfx/preset"))
