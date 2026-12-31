extends RefCounted
## The update button (core/updates.gd): reads the small file, compares versions, prepares the installer, and the start page has room for it.
var fails := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	var good := "version 9.1\nfile HaldenTower-9.1.zip\nsize 700000001\nsha256 " + "a".repeat(64)
	ok(Updates.read(good) == {"version": "9.1", "mb": 701}, "read %s" % Updates.read(good)); ok(Updates.read(good.replace("\n", "\r\n")).get("version") == "9.1", "windows line ends")
	for bad in ["", "<html>", "version\nsize 5", "version 9.x\nsize 5", "version 9..1\nsize 5", "version -9\nsize 5", "version 9.1\nsize x", "version 9.1\nsize 0", "version $(x)\nsize 5"]: ok(Updates.read(bad).is_empty(), "took %s" % bad.c_escape())
	for p in [["0.9.1", "0.10", true], ["0.10", "0.9.9", false], ["1.0", "1.0.0", false], ["0.2.0", "0.2.0", false], ["0.2", "0.2.1", true], ["1.0", "0.9", false]]: ok(Updates.older(p[0], p[1]) == p[2], "older %s" % [p])
	ok(Updates.here().split(".").size() == 3, "the game has a version: %s" % Updates.here()); ok(not Updates.possible(), "asks although this is not the finished app")
	ok(Updates.bundle("/Applications/Halden Tower.app/Contents/MacOS/Halden Tower") == "/Applications/Halden Tower.app", "bundle"); ok(Updates.bundle("/private/var/folders/x/AppTranslocation/y/d/Halden Tower.app/Contents/MacOS/Halden Tower") == "", "hidden copy"); ok(Updates.bundle("/usr/bin/godot") == "", "no app")
	# the two files, and the shell gets the odd folder name back as it was
	var f := ProjectSettings.globalize_path("user://up date's"); var app := "/tmp/it's $HOME `x`/Halden Tower.app"; var p := Updates.prepare(f, app); ok(p.ends_with(".command") and FileAccess.file_exists(p), "no file to open")
	ok(FileAccess.get_file_as_string(f.path_join("install.sh")) == FileAccess.get_file_as_string("res://install.sh") and FileAccess.get_file_as_string("res://install.sh").begins_with("#!/bin/bash"), "the installer in the game is not the one of the project")
	var q := FileAccess.open(f.path_join("q.sh"), FileAccess.WRITE); q.store_string("set -- %s\nprintf '%%s' \"$1\"\n" % Updates.quoted(app)); q.close(); var out := []      # from a file: Godot itself puts the words of a command into double quotes
	OS.execute("/bin/bash", [f.path_join("q.sh")], out); ok(out[0] == app, "quoted: %s" % out[0])
	OS.execute("/bin/bash", ["-n", p], out); ok(OS.execute("/bin/bash", ["-n", p]) == 0, "syntax"); ok(FileAccess.get_unix_permissions(p) & FileAccess.UNIX_EXECUTE_OWNER != 0, "cannot be started")
	# the button takes the installer of today when there is one, and the one in the game when what comes is broken, cut off or not there
	# not on a Mac: there it would really fetch the newest version and install it
	if OS.get_name() != "macOS": for q2 in [["main() { printf 'today %s' \"$2\"; }\nmain \"$@\"\n", "today " + app], ["main() { echo half", ""], ["echo no end\n", ""], [null, ""]]:
		var today := f.path_join("today.sh"); DirAccess.remove_absolute(today)
		if q2[0] != null: var h := FileAccess.open(today, FileAccess.WRITE); h.store_string(q2[0]); h.close()
		var cmd := Updates.prepare(f, app, "file://" + today.replace(" ", "%20").replace("'", "%27")); out = []; OS.execute("/bin/bash", [cmd], out, true); var said: String = out[0]
		ok(said.ends_with(q2[1]) if q2[1] != "" else "only for Macs" in said, "installer of today %s: it says %s" % [str(q2[0]).left(20).c_escape(), said.right(80).c_escape()])
	var app_version := ConfigFile.new(); app_version.load("res://export_presets.cfg"); ok(app_version.get_value("preset.1.options", "application/file_version") == "", "the Windows version is written twice: leave it empty, then it is the one of the project"); ok(app_version.get_value("preset.0.options", "application/short_version") == Updates.here(), "the app says %s, the game %s" % [app_version.get_value("preset.0.options", "application/short_version"), Updates.here()])
	# a newer version brings the button, an old one does not
	var u := Updates.new(); tree.root.add_child(u); var got := []; u.found.connect(func(v, mb): got.append([v, mb]))
	u.take("version 0.0.1\nsize 5"); ok(got.is_empty() and Updates.newest.is_empty(), "offers an old version"); u.take(good); ok(got == [["9.1", 701]] and Updates.newest.version == "9.1", "does not offer a new one"); u.queue_free()
	Updates.newest = {}
	return fails
