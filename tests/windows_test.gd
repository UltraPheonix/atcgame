extends RefCounted
## What is different on a PC, as far as it can be tried on any computer: names of keys, the lines of latest.txt, the download of the setup, and the short pipe to the voices.
var fails := []
func ok(c: bool, t: String) -> void: if not c: fails.append(t)
func run() -> Array:
	var tree := Engine.get_main_loop() as SceneTree; await tree.process_frame
	_words(); _latest(); await _pipe(tree); await _download(tree)
	return fails

func _words() -> void:
	# every sentence that is changed for a PC still stands somewhere in the game, or the change would silently do nothing
	var all := FileAccess.get_file_as_string("res://guide/pages/start.txt") + FileAccess.get_file_as_string("res://ui/main_menu.gd") + FileAccess.get_file_as_string("res://tower/player.gd")
	for w in Controls.ON_A_PC: ok(all.contains(w[0]), "nowhere in the game: %s" % w[0])
	for w in ["[Option]", "Hold Option to", "Pinch, + -"]: ok(Controls.here(w, false) == w and Controls.here(w, true) != w, "here %s" % w)
	var pc := "\n".join(Array(Controls.here(all, true).split("\n")).map(func(l): return l if l.begins_with("#") == false and not l.strip_edges().begins_with("##") else "").map(func(l): return l.split("      # ")[0])); for w in ["Option", "Pinch", "wo fingers"]: ok(not pc.replace("Options", "").contains(w), "a PC hears of '%s': %s" % [w, pc.substr(maxi(0, pc.find(w) - 40), 90).c_escape()])
	ok(RadioVoices.words_for(RadioVoices.Synth.NATURAL, "") == "" and RadioVoices.words_for(RadioVoices.Synth.NATURAL, "start") == "", "says something although all is well")
	for w in ["files", "start"]: ok("text only" in RadioVoices.words_for(RadioVoices.Synth.NONE, w) and not "text only" in RadioVoices.words_for(RadioVoices.Synth.SAY, w), "words for %s" % w)
	ok(VoiceHost.program("Windows") == ["windows", "voice_host.exe"] and VoiceHost.program("macOS") == ["mac", "voice_host.bin"] and VoiceHost.program("Linux")[0] == "linux", "names of the helper")
	ok(VoiceHost.build_args("m", "o", "", "l", 8, true, true).has("--receipts") and not VoiceHost.build_args("m", "o", "", "l", 8, true).has("--receipts"), "receipts")

func _latest() -> void:
	var sum := "b".repeat(64); var mac := "version 9.1\nfile HaldenTower-9.1.zip\nsize 700000001\nsha256 %s\n" % "a".repeat(64); var both := mac + "windows_file HaldenTower-9.1-Setup.exe\nwindows_size 600000001\nwindows_sha256 %s\n" % sum
	ok(Updates.read(both, false) == {"version": "9.1", "mb": 701}, "a Mac reads %s" % Updates.read(both, false)); ok(Updates.read(both, true) == {"version": "9.1", "mb": 601, "file": "HaldenTower-9.1-Setup.exe", "size": 600000001, "sum": sum}, "Windows reads %s" % Updates.read(both, true))
	ok(both.length() < 1500, "too long for the versions 0.2.0 and 0.2.1, which read 2000 letters"); ok(Updates.read(mac, true).is_empty(), "a release without a setup is offered on Windows")
	for bad in [["-Setup.exe", ".exe"], ["HaldenTower-9.1-S", "../S"], ["HaldenTower-9.1-S", "https://x/S"], [sum, "b".repeat(63)], [sum, "B".repeat(64)], ["600000001", "x"]]: ok(Updates.read(both.replace(bad[0], bad[1]), true).is_empty(), "takes %s" % bad[1])

## Long lines, one after the other, through a pipe that may hold 2048 bytes at a time. Speaker 99 does not exist: the answer comes at once and nothing is spoken.
func _pipe(tree: SceneTree) -> void:
	var found := VoiceHost.find()
	if found.is_empty(): print("  no natural voices here (tools/get_voices.sh, tools/build_voice_host.sh): the short pipe is not tested"); return
	DirAccess.make_dir_recursive_absolute("user://pipe"); var h := VoiceHost.new(); ok(h.start(found, "user://pipe", "", true), "does not start"); var t0 := Time.get_ticks_msec(); var most := 0
	var all := []; var got := {}; for i in 40: all.append("line%d" % i)
	while got.size() < 40 and Time.get_ticks_msec() - t0 < 60000:
		for e in h.poll():
			if e[0] == "ready": for k in all: ok(h.say(k, 1, 99, 1.0, ("%s é " % k).repeat(220)), "say %s" % k)
			elif e[0] == "fail": got[e[1]] = e[2]
			elif e[0] == "gone": ok(false, "the helper is gone: %s" % e[1]); return
		most = maxi(most, h._lying); await tree.process_frame
	ok(got.size() == 40 and all.all(func(k): return "speaker" in str(got.get(k, ""))), "%d of 40 answers, %s" % [got.size(), got.keys().filter(func(k): return not k in all)]); ok(most <= VoiceHost.PIPE and h._lying == 0 and h._out.is_empty(), "%d bytes lay in the pipe, %d still" % [most, h._lying]); h.stop()

func _download(tree: SceneTree) -> void:
	if OS.get_name() == "macOS": print("  a Mac never loads the setup for Windows: tried where that is packed"); return
	var web := ProjectSettings.globalize_path("user://web"); DirAccess.make_dir_recursive_absolute(web); var f := FileAccess.open(web.path_join("HaldenTower-9.1-Setup.exe"), FileAccess.WRITE); var b := PackedByteArray(); b.resize(3000000); b.fill(77); f.store_buffer(b); f.close()
	var port := 18000 + randi() % 9000; var pid := OS.create_process("python3", ["-I", "-m", "http.server", str(port), "--bind", "127.0.0.1", "--directory", web]); var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 15000:      # the clock on the wall: the one of the tests runs much faster
		var c := StreamPeerTCP.new(); c.connect_to_host("127.0.0.1", port); var t := Time.get_ticks_msec()
		while c.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - t < 1000: c.poll(); await tree.process_frame
		if c.get_status() == StreamPeerTCP.STATUS_CONNECTED: break
		await tree.process_frame
	var sum := FileAccess.get_sha256(web.path_join("HaldenTower-9.1-Setup.exe")); var u := Updates.new(); tree.root.add_child(u); var said := []; var there := []; u.moved.connect(func(): said.append(Updates.words)); u.loaded.connect(func(): there.append(1))
	for x in [["good", sum, b.size(), "Downloaded"], ["another file", "c".repeat(64), b.size(), "damaged"], ["longer than announced", sum, 1000, "broke off"], ["not there", sum, b.size(), "broke off"]]:
		Updates.newest = {"version": "9.1", "mb": 3, "file": "HaldenTower-9.1-Setup.exe" if x[0] != "not there" else "HaldenTower-9.9-Setup.exe", "size": x[2], "sum": x[1]}; Updates.state = Updates.IDLE; Updates.words = ""; there.clear()
		u.press("http://127.0.0.1:%d" % port); var t0 := Time.get_ticks_msec()
		while Updates.state in [Updates.LOADING, Updates.CHECKING] and Time.get_ticks_msec() - t0 < 20000: await tree.process_frame
		ok(x[3] in Updates.words, "%s: %s" % [x[0], Updates.words]); ok((there.size() == 1) == (x[0] == "good"), "%s: loaded %s" % [x[0], there]); var files := Array(DirAccess.get_files_at(Updates.FOLDER)).filter(func(n): return n.ends_with(".exe") or n.ends_with(".part"))
		ok(files == (["HaldenTower-9.1-Setup.exe"] if x[0] == "good" else []), "%s: left behind %s" % [x[0], files])
	ok(said.any(func(w): return w.begins_with("Downloading, ")), "no word on the way: %s" % [said]); OS.kill(pid); Updates.tidy(); u.queue_free(); Updates.newest = {}; Updates.state = Updates.IDLE; Updates.words = ""
