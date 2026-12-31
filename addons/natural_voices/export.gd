@tool
extends EditorExportPlugin
## Copies the natural voices into the finished game, and CREDITS.md and NOTICES.txt with it (radio/voice_host.gd looks there):
##   Mac      before Godot signs the app, so that one seal covers everything: Contents/Resources/voices/voice_host.bin and the model, Contents/Frameworks/*.dylib
##   Windows  the folder "voices" beside the game: voice_host.exe, its two libraries and the model
## On the Mac the helper keeps the signature it was built with. Godot would give it the "hardened runtime", and then macOS would not let it load
## libraries that are signed without a developer account.
## Without vendor/voices the export works as well: then the voices of the Mac speak, and on Windows nobody does (the settings page of the game says so).

const FROM := "res://vendor/voices/"
const MAC := {"mac/voice_host.bin": "Contents/Resources/voices", "mac/libsherpa-onnx-c-api.dylib": "Contents/Frameworks", "mac/libonnxruntime.dylib": "Contents/Frameworks"}
const WINDOWS := {"windows/voice_host.exe": "voices", "windows/sherpa-onnx-c-api.dll": "voices", "windows/onnxruntime.dll": "voices"}
const MODEL := ["voices.bin", "tokens.txt", "lexicon-us-en.txt", "lexicon-gb-en.txt", "LICENSE.txt"]      # a file without an ending would be taken for a program and signed

const NEWER := ["text.onnx", "sound.onnx", "tables.bin", "LICENSE.txt"]                                  # Phonon, in a folder of its own; without it Kokoro speaks for everybody

func _get_name() -> String: return "Natural voices"

func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	var mac := features.has("macos"); if not mac and not features.has("windows"): return
	for f in ["CREDITS.md", "NOTICES.txt"]: add_shared_object(ProjectSettings.globalize_path("res://" + f), PackedStringArray(), "Contents/Resources" if mac else "")      # who made what, with or without voices
	var root := ProjectSettings.globalize_path(FROM); var files := MAC.duplicate() if mac else WINDOWS.duplicate(); var to := "Contents/Resources/voices" if mac else "voices"
	for f in MODEL: files["model/" + f] = to
	files["model/model.onnx" if FileAccess.file_exists(root + "model/model.onnx") else "model/model.int8.onnx"] = to
	for f in NEWER: files["phonon/" + f] = to + "/phonon"
	if not NEWER.all(func(f): return FileAccess.file_exists(root + "phonon/" + f)):
		print("Natural voices: the newer ones (Phonon) are NOT in this app: run tools/get_voices.sh"); for f in NEWER: files.erase("phonon/" + f)
	var missing := files.keys().filter(func(f): return not FileAccess.file_exists(root + f))
	if not missing.is_empty():
		print("Natural voices are NOT in this app (missing %s): run tools/get_voices.sh --for %s and tools/build_voice_host.sh %s" % [", ".join(missing), "mac" if mac else "windows", "mac" if mac else "windows"]); return
	var bytes := 0
	for f in files:
		add_shared_object(root + f, PackedStringArray(), files[f]); bytes += FileAccess.open(root + f, FileAccess.READ).get_length()
	print("Natural voices: %d files, %d MB" % [files.size(), bytes / 1000000])
