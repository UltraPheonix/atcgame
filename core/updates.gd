class_name Updates
extends Node
## Is there a newer version? Asked once per start, on the title page, and only in the finished Mac app: one small file from the releases of this project on GitHub.
## Nothing about the player or the Mac goes out with it. Settings, Game, "Look for updates" switches it off.
## The button does not change the app itself: it opens the Terminal with install.sh (the same script that installs the game) and quits, so that nothing is swapped while it is in use.

signal found(version: String, megabytes: int)

const FROM := "https://github.com/UltraPheonix/atcgame/releases/latest/download/latest.txt"
const SCRIPT_IN := "res://install.sh"
const SCRIPT_NOW := "https://raw.githubusercontent.com/UltraPheonix/atcgame/main/install.sh"     # the one of today, so that a mistake in the one in here can be repaired; it must always know --app
static var newest := {}                   ## what was found in this run: {version, mb}; the title page may be built many times
static var asked := false

static func here() -> String: return str(ProjectSettings.get_setting("application/config/version", "0"))
static func possible() -> bool: return OS.get_name() == "macOS" and OS.has_feature("template")

## "version 0.3.0\nfile ...\nsize 12\nsha256 ..." -> {version, mb}, {} when anything about it is odd
static func read(text: String) -> Dictionary:
	var d := {}
	for l in text.left(2000).replace("\r", "").split("\n", false):
		var p := l.split(" ", false); if p.size() == 2 and not d.has(p[0]): d[p[0]] = p[1]
	var v := str(d.get("version", "")); var n := str(d.get("size", ""))
	if v.is_empty() or v.length() > 20 or not n.is_valid_int() or n.to_int() <= 0: return {}
	for x in v.split("."): if not x.is_valid_int() or x.begins_with("-") or x.begins_with("+"): return {}
	return {"version": v, "mb": ceili(n.to_int() / 1000000.0)}

## 0.9.1 is older than 0.10
static func older(a: String, b: String) -> bool:
	var x := a.split("."); var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var m := x[i].to_int() if i < x.size() else 0; var n := y[i].to_int() if i < y.size() else 0
		if m != n: return m < n
	return false

func ask(url := FROM) -> void:
	if asked: return
	asked = true
	var h := HTTPRequest.new(); h.timeout = 20.0; h.body_size_limit = 4096; h.max_redirects = 6; add_child(h)
	h.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		h.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200: take(body.get_string_from_utf8()))
	if h.request(url) != OK: h.queue_free()

func take(text: String) -> void:
	var d := read(text)
	if d.is_empty() or not older(here(), d.version): return
	newest = d; found.emit(d.version, d.mb)

## The app this game runs from, "" when it is not an app or macOS runs a hidden copy of it (which cannot be replaced)
static func bundle(exe := OS.get_executable_path()) -> String:
	var i := exe.find(".app/Contents/MacOS/")
	return "" if i < 0 or exe.contains("/AppTranslocation/") else exe.left(i + 4)

static func quoted(s: String) -> String: return "'" + s.replace("'", "'\\''") + "'"

## Writes the two files into `folder` and returns the one to open
static func prepare(folder: String, app: String, now := SCRIPT_NOW) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var src := FileAccess.get_file_as_string(SCRIPT_IN); if src.is_empty(): return ""
	var a := FileAccess.open(folder.path_join("install.sh"), FileAccess.WRITE); if a == null: return ""
	a.store_string(src); a.close()
	if FileAccess.get_file_as_string(folder.path_join("install.sh")) != src: return ""      # the disk is full
	var p := folder.path_join("Update Halden Tower.command"); var b := FileAccess.open(p, FileAccess.WRITE); if b == null: return ""
	b.store_string("""#!/bin/bash
clear
echo "Update of Halden Tower. Please leave this window open."
F=%s
if curl -fsSL --max-time 20 %s -o "$F.new" </dev/null && /bin/bash -n "$F.new" && [ "$(tail -n 1 "$F.new")" = 'main "$@"' ]; then mv -f "$F.new" "$F"; fi
exec /bin/bash "$F"%s
""" % [quoted(folder.path_join("install.sh")), quoted(now), " --app " + quoted(app) if app != "" else ""]); b.close()
	return p if OS.execute("/bin/chmod", ["700", p]) == 0 else ""

static func begin() -> bool:
	var p := prepare(ProjectSettings.globalize_path("user://update"), bundle()); if p == "": return false
	return OS.create_process("/usr/bin/open", [p]) > 0
