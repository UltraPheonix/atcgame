class_name Updates
extends Node
## Is there a newer version? Asked once per start, on the title page, and only in the finished game: one small file from the releases of this project on GitHub.
## Nothing about the player or the computer goes out with it. Settings, Game, "Look for updates" switches it off.
## latest.txt has one line for each fact: version; file, size and sha256 of the Mac app (install.sh reads them, too); windows_file, windows_size and windows_sha256 of the setup.
## The button does not change the game itself, so that nothing is swapped while it is in use:
##   Mac      it opens the Terminal with install.sh (the same script that installs the game) and quits.
##   Windows  it downloads the setup, compares its sum, starts it and quits. The setup waits for that, puts the new version in place and opens it (installer/windows.nsi).
##            A copy that was only unpacked has no setup to look after it: there the page with the downloads opens.

signal found(version: String, megabytes: int)
signal moved                              ## says() has new words
signal loaded                             ## the setup lies there, checked. press() starts it: at once on the title page, later when somebody plays
signal leave                              ## the setup is running and waits for the game to close

const FROM := "https://github.com/UltraPheonix/atcgame/releases/latest/download/latest.txt"
const PAGE := "https://github.com/UltraPheonix/atcgame/releases/latest"
const FOLDER := "user://update"
const STALLED := 60000                    ## ms without a single byte
const SCRIPT_IN := "res://install.sh"
const SCRIPT_NOW := "https://raw.githubusercontent.com/UltraPheonix/atcgame/main/install.sh"     # the one of today, so that a mistake in the one in here can be repaired; it must always know --app
static var newest := {}                   ## what was found in this run: {version, mb}, on Windows also {file, size, sum}; the title page may be built many times
static var asked := false
enum { IDLE, LOADING, CHECKING, READY, BY_HAND }
static var state := IDLE                  ## of the setup on Windows
static var words := ""                    ## how far that is, or what went wrong; "" = nothing to say
var _load: HTTPRequest
var _got := 0
var _since := 0

static func here() -> String: return str(ProjectSettings.get_setting("application/config/version", "0"))
static func possible() -> bool: return false and OS.get_name() in ["macOS", "Windows"] and OS.has_feature("template")

## "version 0.3.0\nfile ...\nsize 12\nsha256 ..." -> {version, mb}, {} when anything about it is odd or there is nothing for this system
static func read(text: String, windows := OS.get_name() == "Windows") -> Dictionary:
	var d := {}
	for l in text.left(2000).replace("\r", "").split("\n", false):
		var p := l.split(" ", false); if p.size() == 2 and not d.has(p[0]): d[p[0]] = p[1]
	var v := str(d.get("version", "")); var n := str(d.get("windows_size" if windows else "size", ""))
	if v.is_empty() or v.length() > 20 or not n.is_valid_int() or n.to_int() <= 0: return {}
	for x in v.split("."): if not x.is_valid_int() or x.begins_with("-") or x.begins_with("+"): return {}
	var o := {"version": v, "mb": ceili(n.to_int() / 1000000.0)}
	if windows:
		var f := str(d.get("windows_file", "")); var sum := str(d.get("windows_sha256", ""))
		if RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9._-]{0,80}-Setup\\.exe$").search(f) == null or RegEx.create_from_string("^[0-9a-f]{64}$").search(sum) == null: return {}
		o.merge({"file": f, "size": n.to_int(), "sum": sum})
	return o

## 0.9.1 is older than 0.10
static func older(a: String, b: String) -> bool:
	var x := a.split("."); var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var m := x[i].to_int() if i < x.size() else 0; var n := y[i].to_int() if i < y.size() else 0
		if m != n: return m < n
	return false

func ask(url := FROM) -> void:
	if asked: return
	asked = true; tidy()
	var h := HTTPRequest.new(); h.timeout = 20.0; h.body_size_limit = 4096; h.max_redirects = 6; add_child(h)
	h.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
		h.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200: take(body.get_string_from_utf8()))
	if h.request(url) != OK: h.queue_free()

func take(text: String) -> void:
	var d := read(text)
	if d.is_empty() or not older(here(), d.version): return
	newest = d; found.emit(d.version, d.mb)

# ------------------------------------------------------------------ Windows
## The second line on the button
static func says() -> String:
	if words != "": return words
	return "%d MB. The game closes and opens again by itself" % newest.mb if OS.get_name() != "Windows" or by_setup() else "%d MB. Opens the page with the download" % newest.mb

## Was this copy put here by the setup? Then the setup can also replace it.
static func by_setup(exe := OS.get_executable_path()) -> bool: return OS.get_name() == "Windows" and FileAccess.file_exists(exe.get_base_dir().path_join("Uninstall.exe"))

## A setup that has done its work, or the piece of one
static func tidy() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER): return
	for f in DirAccess.get_files_at(FOLDER): if f.ends_with(".exe") or f.ends_with(".part"): DirAccess.remove_absolute(FOLDER.path_join(f))

## The button was pressed, or the download is ready
func press(from := FROM.get_base_dir()) -> void:
	if state == BY_HAND or not by_setup() and from == FROM.get_base_dir(): OS.shell_open(PAGE)
	elif state == READY:
		if run_setup(ProjectSettings.globalize_path(_file())): leave.emit()
		else: _now(BY_HAND, "The setup can't start. Click for the download page")
	elif state == IDLE and not newest.is_empty(): _fetch(from)

func _fetch(from: String) -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER); tidy(); var d := DirAccess.open(FOLDER)
	if d == null: _now(IDLE, "The game can't write to its folder. Click to try again"); return
	if d.get_space_left() < newest.size * 3: _now(IDLE, "About %d MB of free space are needed for a moment" % (newest.mb * 3)); return
	_load = HTTPRequest.new(); _load.use_threads = true; _load.download_chunk_size = 1 << 18; _load.max_redirects = 6; _load.body_size_limit = newest.size; _load.download_file = _file() + ".part"; add_child(_load)
	_load.request_completed.connect(_done); _got = 0; _since = Time.get_ticks_msec(); _now(LOADING, "Downloading")
	if _load.request(from.path_join(newest.file)) != OK: _broken("The download broke off. Click to try again")

static func _file() -> String: return FOLDER.path_join(str(newest.file))
func _now(s: int, w: String) -> void: if s != state or w != words: state = s; words = w; moved.emit()
func _broken(why: String) -> void:
	if _load != null: _load.cancel_request(); _load.queue_free(); _load = null
	tidy(); _now(IDLE, why)

func _process(_d: float) -> void:
	if _load == null: return
	var n := _load.get_downloaded_bytes(); var now := Time.get_ticks_msec()
	if n > _got: _got = n; _since = now; _now(LOADING, "Downloading, %d of %d MB" % [n / 1000000, newest.mb])
	elif now - _since > STALLED: _broken("The download broke off. Click to try again")

func _done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if _load != null: _load.queue_free(); _load = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200: _broken("The download broke off. Click to try again"); return
	_now(CHECKING, "Checking the download"); var p := _file(); var box := []; var id := WorkerThreadPool.add_task(func(): box.append(FileAccess.get_sha256(p + ".part")), false, "sum of the update")
	while not WorkerThreadPool.is_task_completed(id): await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	if box[0] != newest.sum: _broken("The download was damaged. Click to try again"); return
	if DirAccess.rename_absolute(p + ".part", p) != OK: _broken("The game can't write to its folder. Click to try again"); return
	_now(READY, "Downloaded. The game closes and opens again by itself"); loaded.emit()

static func run_setup(exe: String) -> bool: return OS.create_process(exe, ["/UPDATE"]) > 0

# ------------------------------------------------------------------ Mac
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
	if OS.get_name() != "macOS": return false
	var p := prepare(ProjectSettings.globalize_path("user://update"), bundle()); if p == "": return false
	return OS.create_process("/usr/bin/open", [p]) > 0
