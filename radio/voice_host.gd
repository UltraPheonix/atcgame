class_name VoiceHost
extends RefCounted
## The helper program that keeps the natural voices loaded (tools/voice_host/voice_host.c), seen from the game: start it, give it lines, read its answers.
## It is a program of its own: a crash in there can never stop the game, and it never costs the picture any time.
## Files: Contents/Resources/voices inside the Mac app, the folder "voices" beside the game on Windows (both put there by addons/natural_voices), vendor/voices beside
## the project (tools/get_voices.sh, tools/build_voice_host.sh).

const PROTOCOL := 2
const START_LIMIT := 40000        ## ms until it must have said "ready"
const ANSWER_LIMIT := 90000       ## ms without any answer although lines are waiting
const WORDS := ["res://radio/sounds.txt", "res://radio/words.txt"]      ## how words are spoken that the model's own lists do not know; the first entry counts
const SPELLING := "res://radio/spelling.txt"                            ## words the newer voices have to be given in another spelling
const PHONON := ["text.onnx", "sound.onnx", "tables.bin"]               ## the newer voices (Phonon 31M), in a folder "phonon" beside the model; without them Kokoro speaks for everybody
const PIPE := 2048                ## bytes that may lie in the pipe of a careful() game
const MODEL := ["voices.bin", "tokens.txt", "lexicon-us-en.txt", "lexicon-gb-en.txt"]

var is_ready := false
var load_ms := 0
var memory := 0                         ## MB, see ask_memory
var pid := 0
var waiting := {}                 ## key -> true, lines it has been given
var _io: FileAccess
var _err: FileAccess              ## kept so that the pipe stays open; the program writes its log to a file
var _rest := PackedByteArray()
var _started := 0
var _heard := 0
var _receipts := false            ## it says how much it has read, see _pour()
var _out := PackedByteArray()     ## what does not fit into the pipe yet
var _lying := 0                   ## bytes in the pipe that it has not read
var _over := false                ## it has ended; asking the system twice about a program that is gone is an error

## What the program is called and in which folder of vendor/voices it lies
static func program(system: String) -> Array: return {"macOS": ["mac", "voice_host.bin"], "Windows": ["windows", "voice_host.exe"]}.get(system, ["linux", "voice_host"])

## A pipe of Windows holds 4096 bytes, and what does not fit is cut off without a word: there the game waits for the receipts of the helper.
static func careful() -> bool: return OS.get_name() == "Windows"

## {exe, model, phonon ("" = only Kokoro)} or {} when the natural voices are not there. HALDEN_VOICES names another folder (tests).
static func find() -> Dictionary:
	var mine := program(OS.get_name()); var tries := []
	var env := OS.get_environment("HALDEN_VOICES")
	if env == "off": return {}
	var here := OS.get_executable_path().get_base_dir()
	if env != "": tries.append([env.path_join(mine[0]), env.path_join("model")])
	else:
		match OS.get_name():
			"macOS": tries.append([here.path_join("../Resources/voices").simplify_path(), here.path_join("../Resources/voices").simplify_path()])
			"Windows": tries.append([here.path_join("voices"), here.path_join("voices")])
			_: tries.append([here.path_join("voices/linux"), here.path_join("voices/model")])
		var v := ProjectSettings.globalize_path("res://vendor/voices")
		if v.is_absolute_path(): tries.append([v.path_join(mine[0]), v.path_join("model")])
	for t in tries:
		var exe: String = t[0].path_join(mine[1]); var model: String = t[1]
		if not FileAccess.file_exists(exe) or not MODEL.all(func(f): return FileAccess.file_exists(model.path_join(f))): continue
		var newer := ""; for d in [model.path_join("phonon"), model.path_join("../phonon").simplify_path()]: if newer == "" and PHONON.all(func(f): return FileAccess.file_exists(d.path_join(f))): newer = d
		if FileAccess.file_exists(model.path_join("model.onnx")) or FileAccess.file_exists(model.path_join("model.int8.onnx")): return {"exe": exe, "model": model, "phonon": newer}
	return {}

## How many cores may speak: enough for a line in a fraction of a second, never all of them.
static func threads(cores: int) -> int:
	return clampi(cores / 2 - 1, 1, 6)

static func build_args(model: String, out: String, words: String, log: String, cores: int, easy: bool, receipts := false, phonon := "", spelling := "") -> PackedStringArray:
	var a := PackedStringArray(["--model", model, "--out", out, "--threads", str(threads(cores)), "--log", log])
	if words != "": a.append_array(["--words", words])
	if phonon != "": a.append_array(["--phonon", phonon, "--spelling", spelling])
	if easy: a.append_array(["--nice", "4"])                  # the picture goes first
	if receipts: a.append("--receipts")
	return a

## Our lists of pronunciations lie inside the game's own file, where another program cannot read it: a copy is put beside the clips.
static func lay_out_words(folder: String, name_ := "words.lst", from: Array = WORDS) -> String:
	var b := PackedByteArray(); var p := folder.path_join(name_)
	for w in from: b.append_array(FileAccess.get_file_as_bytes(w)); b.append(10)
	if FileAccess.get_file_as_bytes(p) != b:
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f == null: return ""
		f.store_buffer(b); f.close()
	return ProjectSettings.globalize_path(p)

func start(found: Dictionary, folder: String, words: String, receipts := careful()) -> bool:
	var out := ProjectSettings.globalize_path(folder); _receipts = receipts
	var p := OS.execute_with_pipe(found.exe, build_args(found.model, out, words, out.path_join("voice_host.log"), OS.get_processor_count(), OS.get_name() in ["macOS", "Windows"], _receipts, found.get("phonon", ""), lay_out_words(folder, "spelling.lst", [SPELLING]) if found.get("phonon", "") != "" else ""), false)
	if p.is_empty() or int(p.get("pid", 0)) <= 0: return false
	_io = p.stdio; _err = p.stderr; pid = p.pid; _over = false; _started = Time.get_ticks_msec(); _heard = _started
	return true

func alive() -> bool:
	if pid > 0 and not _over: _over = not OS.is_process_running(pid)
	return pid > 0 and not _over

## One line to speak. how: raise and range (pitch and melody, 1 = as the voice is), air (how loud a breath is), rest [shortest, longest pause in s, 0 0 = as they come],
## fresh "/3/7" = voice 3 of the newer ones with the seed 7; `speaker` says the line when that goes wrong.
## False when the program is gone.
func say(key: String, prio: int, speaker: int, tempo: float, text: String, how := {}) -> bool:
	if waiting.is_empty(): _heard = Time.get_ticks_msec()
	if not _send("say\t%s\t%d\t%d%s\t%.2f\t%s\t%s" % [key, prio, speaker, how.get("fresh", ""), tempo, manner(how), text.replace("\t", " ").replace("\n", " ")]): return false
	waiting[key] = true
	return true

static func manner(how: Dictionary) -> String:
	var rest: Array = how.get("rest", [0.0, 0.0]); return "%.2f\t%.2f\t%.2f\t%.2f:%.2f" % [how.get("raise", 1.0), how.get("range", 1.0), how.get("air", 0.03), rest[0], rest[1]]

## Asks how much memory it uses; the answer, in MB, is in `memory` a moment later.
func ask_memory() -> void: _send("mem")

func drop(key: String) -> void:
	if waiting.has(key): _send("drop\t" + key)

func _send(line: String) -> bool:
	if _io == null or not alive(): return false        # writing to a program that has ended would end the game as well
	if not _receipts: return _io.store_buffer((line + "\n").to_utf8_buffer())
	_out.append_array((line + "\n").to_utf8_buffer()); return _pour()

## Writes as much as fits for certain. The rest follows when the helper has read (it answers "got BYTES").
func _pour() -> bool:
	var n := mini(PIPE - _lying, _out.size())
	if n <= 0: return true
	if not _io.store_buffer(_out.slice(0, n)): return false
	_lying += n; _out = _out.slice(n); return true

## Everything it has said since the last call: ["done", key, seconds, work_ms, wait_ms], ["fail", key, reason], ["gone", reason] at the end.
func poll() -> Array:
	var out := []
	if pid <= 0: return out
	while _io != null:
		var b := _io.get_buffer(4096)
		if b.is_empty(): break
		_rest.append_array(b)
	var at := _rest.find(10)
	while at >= 0:
		var f := _rest.slice(0, at).get_string_from_utf8().split("\t"); _rest = _rest.slice(at + 1); at = _rest.find(10)
		_heard = Time.get_ticks_msec()
		if f[0] == "ready" and f.size() >= 5:
			if int(f[1]) != PROTOCOL: stop(); out.append(["gone", "it speaks another protocol"]); return out
			is_ready = true; load_ms = int(f[4]); out.append(["ready"])
		elif f[0] == "mem" and f.size() >= 2: memory = int(f[1])
		elif f[0] == "got" and f.size() >= 2: _lying = maxi(0, _lying - int(f[1])); _pour()
		elif f[0] == "done" and f.size() >= 5: waiting.erase(f[1]); out.append(["done", f[1], float(f[2]), int(f[3]), int(f[4])])
		elif f[0] == "fail" and f.size() >= 3: waiting.erase(f[1]); out.append(["fail", f[1], f[2]])
	var now := Time.get_ticks_msec(); var why := ""
	if not alive(): why = "it has ended"
	elif not is_ready and now - _started > START_LIMIT: why = "it never became ready"
	elif not waiting.is_empty() and now - _heard > ANSWER_LIMIT: why = "it does not answer"
	if why != "": stop(); out.append(["gone", why])
	return out

func stop() -> void:
	if pid > 0:
		if alive(): _io.store_buffer("\nquit\n".to_utf8_buffer())      # past everything that still waits
		_io = null; _err = null                         # closed pipes end it, too
		for i in 20:
			if not alive(): break
			OS.delay_msec(5)
		if alive(): OS.kill(pid)
	pid = 0; is_ready = false; waiting.clear(); _rest.clear(); _out.clear(); _lying = 0
