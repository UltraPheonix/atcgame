extends Node
## Player settings, saved to user://settings.cfg. Read with Settings.get_v("gfx/preset").

const DEFAULTS := {
	"gfx/preset": "high",          # low | medium | high | ultra
	"gfx/render_scale": 1.0,       # 0.5 .. 1.0 (MetalFX / FSR upscaling below 1)
	"gfx/fullscreen": false,
	"gfx/vsync": true,
	"gfx/max_fps": "screen",       # the highest frame rate: 60 | screen (as often as the screen shows a new picture) | none
	"gfx/auto": true,              # the game picks level and resolution (core/best.gd); false as soon as the player picks one himself
	"gfx/steps": 0,                # of which version of the search (core/best.gd) that is
	"gfx/found": "",               # the graphics card and the size of the window they were picked for
	"gfx/known": {},               # such a card and window -> [level, resolution] that was found for it, the last few (core/best.gd): each size is looked for once
	"gfx/fov": 60.0,               # upright, degrees, standing up; seated the eyes narrow to the runway (tower/player.gd)
	"gfx/steady": true,            # picture put together from several frames (MetalFX): thin lines, clouds and shadows hold still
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
	"game/learnt": {},             # hint -> how often the player has done it: after a few times it is not shown any more (tower/player.gd hint_for)
	"game/prepared": "",           # version and graphics card the game has been shown with to the end: after that a start is quick (core/main.gd)
	"game/updates": true,          # the finished game asks GitHub once per start whether there is a newer version (core/updates.gd)
	"game/readback_errors": true,
	"game/subtitles": true,
	"game/tutorial_done": false,
	"boss/taught": false, "boss/level": "normal",
	"game/best_scores": {},
	"game/clean_calls": {},        # kind of call -> how often it went out without a mistake; the help at "controller" fades with it
}
const CHOICES := {"gfx/preset": ["low", "medium", "high", "ultra"], "gfx/max_fps": ["60", "screen", "none"], "game/help": ["trainee", "controller", "expert"]}
const LIMITS := {"gfx/render_scale": [0.5, 1.0], "gfx/fov": [45.0, 95.0], "control/mouse_sens": [0.2, 3.0], "audio/master": [0.0, 1.0], "audio/radio": [0.0, 1.0], "audio/ambience": [0.0, 1.0], "audio/effects": [0.0, 1.0]}
var data := {}
const PATH := "user://settings.cfg"
const VERSION := 2                 ## of the file, for values that later turned out to be wrong

func _ready() -> void: read(PATH)
func read(path: String) -> Dictionary:
	data = DEFAULTS.duplicate(true)
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		cf.set_value("gfx", "auto", cf.get_value("gfx", "auto", false))      # a file from before the game picked by itself: what is in it was chosen, it stays
		for k in DEFAULTS:
			var p: PackedStringArray = k.split("/")
			_take(k, cf.get_value(p[0], p[1], DEFAULTS[k]))
		if int(cf.get_value("file", "version", 1)) < VERSION and data["gfx/fov"] == 72.0: data["gfx/fov"] = DEFAULTS["gfx/fov"]      # the old lens was too wide for the runway; a choice of one's own stays
	return data

## A damaged file must not reach the game: what is not of the right kind stays as it is by default.
func _take(k: String, v: Variant) -> void:
	if v is int and DEFAULTS[k] is float: v = float(v)
	if typeof(v) != typeof(DEFAULTS[k]) or CHOICES.has(k) and not v in CHOICES[k]: return
	data[k] = clampf(v, LIMITS[k][0], LIMITS[k][1]) if LIMITS.has(k) else v

func get_v(key: String) -> Variant:
	return data.get(key, DEFAULTS.get(key))

func set_v(key: String, value: Variant, save := true) -> void:
	if value is float: value = float("%.4f" % value)      # 0.95000000000000007 from a slider is not what comes back from the file
	var own: bool = key in ["gfx/preset", "gfx/render_scale"] and data["gfx/auto"]      # the player picks, even if it is what the game had picked: from now on it stays
	if data.get(key) == value and not own: return
	data[key] = value; if own: data["gfx/auto"] = false
	if save: save_file()
	Bus.settings_changed.emit()

func save_file() -> void:
	var cf := ConfigFile.new()
	for k in data:
		var p: PackedStringArray = k.split("/")
		cf.set_value(p[0], p[1], data[k])
	cf.set_value("file", "version", VERSION); cf.save(PATH)

## 0 low, 1 medium, 2 high, 3 ultra
func quality() -> int:
	return CHOICES["gfx/preset"].find(get_v("gfx/preset"))
