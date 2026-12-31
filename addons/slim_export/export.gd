@tool
extends EditorExportPlugin
## 1. Godot puts every picture into a Mac app twice: ETC2, which is asked for, and S3TC, which the engine adds for every Mac. An Apple chip reads both. ETC2 stays: at the same size it is closer to the
##    original (16 pictures of the game: 43.8 dB against 39.5). That is 390 MB less. Other systems get one form anyway; if a preset asks for both, the first one its cards can read stays.
## 2. Says whether the graphics programs (shaders) are in the package. They are only when shader_baker/enabled is on in the preset AND the editor runs with a window and a graphics driver
##    (not --headless), because only then the engine knows its own programs. Without them the game works just the same, but its first start on a computer is much longer.
const PAIRS := [["etc2", "s3tc"], ["astc", "bptc"]]      ## [what a Mac keeps, what goes]; the other way round everywhere else
var _saved := 0
var _files := 0
var _bake := false

func _get_name() -> String: return "Slim export"

func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	_saved = 0; _files = 0; _bake = features.has("shader_baker"); var os := "macos" if features.has("macos") else "windows" if features.has("windows") else "linux"
	var driver := str(ProjectSettings.get_setting("rendering/rendering_device/driver." + os, "vulkan")); var able: bool = RenderingServer.get_rendering_device() != null and DisplayServer.get_name() != "headless"; var here := OS.get_name()
	var why := "shader_baker/enabled is off in the preset" if not _bake else "this editor runs without a graphics card (--headless); on Linux start it with xvfb-run, on a Mac or Windows with its window" if not able else "programs for %s can only be made on %s" % [driver, {"metal": "a Mac", "d3d12": "Windows"}[driver]] if (driver == "metal" and here != "macOS") or (driver == "d3d12" and here != "Windows") else ""
	print("Graphics programs for %s: %s" % [driver, "they go into the package" if why == "" else "NOT in the package, the first start will be long: " + why])
	if why == "" and driver == "metal" and OS.execute("/usr/bin/xcrun", ["-f", "metal"]) != 0: print("Graphics programs for metal: this Mac has no metal compiler (it comes with Xcode), so they go in as text and every Mac translates the last part itself")

## Godot remembers which files it has already looked at for an earlier export and leaves them out the next time, and with them their graphics programs: only the first package from a folder would have
## them. A new number each time makes it look at all of them again.
func _begin_customize_resources(_platform: EditorExportPlatform, features: PackedStringArray) -> bool: return features.has("shader_baker")
func _customize_resource(_r: Resource, _path: String) -> Resource: return null
func _get_customization_configuration_hash() -> int: return Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system())

func _export_file(path: String, _type: String, features: PackedStringArray) -> void:
	if not FileAccess.file_exists(path + ".import"): return
	var c := ConfigFile.new(); if c.load(path + ".import") != OK: return
	var mac := features.has("macos") and not features.has("x86_64"); var keep := ""; var gone := ""
	for p: Array in PAIRS:
		var k: String = p[0] if mac else p[1]; var g: String = p[1] if mac else p[0]
		if features.has(k) and features.has(g) and c.has_section_key("remap", "path." + k) and c.has_section_key("remap", "path." + g): keep = k; gone = g
	if keep == "": return
	var file: String = c.get_value("remap", "path." + keep); var data := FileAccess.get_file_as_bytes(file); if data.is_empty(): push_error("Slim export: %s is not there, import the project first" % file); return
	var other := FileAccess.open(c.get_value("remap", "path." + gone), FileAccess.READ); if other != null: _saved += other.get_length(); _files += 1
	for k in c.get_section_keys("remap"): if k.begins_with("path.") and k != "path." + keep: c.erase_section_key("remap", k)
	for s in ["deps", "params"]: if c.has_section(s): c.erase_section(s)      # as the engine does it
	add_file(path + ".import", c.encode_to_text().to_utf8_buffer(), false); add_file(file, data, false); skip()

func _export_end() -> void: if _files > 0: print("Pictures packed once instead of twice: %d, %d MB less" % [_files, _saved / 1000000])
