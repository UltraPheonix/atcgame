@tool
extends EditorExportPlugin
## Copies the natural voices into the app, before Godot signs it, so that one seal covers everything:
##   Contents/Resources/voices/voice_host.bin and the model, Contents/Frameworks/*.dylib (radio/voice_host.gd looks there).
## The helper keeps the signature it was built with. Godot would give it the "hardened runtime", and then macOS would not let it load
## libraries that are signed without a developer account.
## Without vendor/voices the export works as before and the game speaks with the voices of the Mac.

const FROM := "res://vendor/voices/"
const MAC := {"mac/voice_host.bin": "Contents/Resources/voices", "mac/libsherpa-onnx-c-api.dylib": "Contents/Frameworks", "mac/libonnxruntime.dylib": "Contents/Frameworks"}
const MODEL := ["voices.bin", "tokens.txt", "lexicon-us-en.txt", "lexicon-gb-en.txt", "LICENSE.txt"]      # a file without an ending would be taken for a program and signed

func _get_name() -> String: return "Natural voices"

func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	if not features.has("macos"): return
	for f in ["CREDITS.md", "NOTICES.txt"]: add_shared_object(ProjectSettings.globalize_path("res://" + f), PackedStringArray(), "Contents/Resources")      # who made what, with or without voices
	var root := ProjectSettings.globalize_path(FROM); var files := MAC.duplicate()
	for f in MODEL: files["model/" + f] = "Contents/Resources/voices"
	files["model/model.onnx" if FileAccess.file_exists(root + "model/model.onnx") else "model/model.int8.onnx"] = "Contents/Resources/voices"
	var missing := files.keys().filter(func(f): return not FileAccess.file_exists(root + f))
	if not missing.is_empty():
		print("Natural voices are NOT in this app (missing %s): run tools/get_voices.sh --for both and tools/build_voice_host.sh mac" % ", ".join(missing)); return
	var bytes := 0
	for f in files:
		add_shared_object(root + f, PackedStringArray(), files[f]); bytes += FileAccess.open(root + f, FileAccess.READ).get_length()
	print("Natural voices: %d files, %d MB" % [files.size(), bytes / 1000000])
