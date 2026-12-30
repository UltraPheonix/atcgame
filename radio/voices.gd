class_name RadioVoices
extends Node
## Turns radio text into speech clips with the system synthesiser: /usr/bin/say on macOS, espeak-ng on Linux (tests, fallback).
## Everything slow runs in child processes or threads. Text is passed as one argv entry, never through a shell.
## prepare() returns a key at once; clip(key) returns {stream, length, gain_db} when it is ready.

enum Synth { NONE, SAY, ESPEAK }

const SAY := "/usr/bin/say"
const CACHE := "user://voice"
const RATE := 22050
const MAX_JOBS := 3
const JOB_TIMEOUT := 15.0
const TOO_LATE := 25000       ## ms a line may wait for the synthesiser; after that its moment has passed
const MAX_TEXT := 2400        ## characters; the airport information with every remark is about 1000
const KEEP_FILES := 400       ## cached clips kept on disk between sessions (about 250 KB each)
const KEEP_CLIPS := 64        ## clips kept in memory
const BASE_WPM := 212.0

## Pilot voice slots. `names` are tried in order (better downloaded voices first), then any voice of the locale, then any at all.
const SLOTS := [
	{"style": 0, "loc": "en_US", "names": ["Evan", "Tom", "Reed"], "rate": 1.04, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Ava", "Zoe", "Sandy"], "rate": 1.0, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Oliver", "Daniel"], "rate": 1.0, "pitch": 1.0},
	{"style": 0, "loc": "en_US", "names": ["Aaron", "Eddy"], "rate": 1.06, "pitch": 0.98},
	{"style": 3, "loc": "en_AU", "names": ["Matilda", "Karen"], "rate": 1.0, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Allison", "Flo"], "rate": 1.0, "pitch": 1.0},
	{"style": 2, "loc": "en_IE", "names": ["Moira"], "rate": 1.02, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Rocko"], "rate": 1.0, "pitch": 1.02},
	{"style": 4, "loc": "en_IN", "names": ["Rishi"], "rate": 1.0, "pitch": 1.0},
	{"style": 0, "loc": "en_US", "names": ["Susan", "Shelley"], "rate": 1.04, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Jamie", "Reed"], "rate": 1.0, "pitch": 0.98},
	{"style": 0, "loc": "en_US", "names": ["Tom", "Reed"], "rate": 0.98, "pitch": 0.94},
	{"style": 3, "loc": "en_ZA", "names": ["Tessa"], "rate": 1.0, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Joelle", "Eddy"], "rate": 0.96, "pitch": 1.04},
	{"style": 4, "loc": "en_IN", "names": ["Isha", "Tara"], "rate": 1.0, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Serena", "Eddy"], "rate": 1.0, "pitch": 1.0},
	{"style": 0, "loc": "en_US", "names": ["Noelle", "Flo"], "rate": 1.06, "pitch": 0.97},
	{"style": 4, "loc": "en_IN", "names": ["Aman"], "rate": 1.0, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Kate", "Shelley"], "rate": 1.02, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Fred"], "rate": 1.0, "pitch": 0.98},
	{"style": 0, "loc": "en_US", "names": ["Nicky", "Sandy"], "rate": 1.05, "pitch": 0.96},
	{"style": 3, "loc": "en_AU", "names": ["Lee", "Karen"], "rate": 1.04, "pitch": 0.96},
	{"style": 2, "loc": "en_GB", "names": ["Stephanie", "Rocko"], "rate": 1.0, "pitch": 0.97},
]
const PLAYER_VOICE := {"style": 0, "loc": "en_US", "names": ["Nathan", "Alex", "Samantha"], "rate": 1.03, "pitch": 1.0}
const STAFF_VOICES := {
	&"DEL": {"style": 0, "loc": "en_US", "names": ["Shelley"], "rate": 1.05, "pitch": 0.98}, &"GND": {"style": 0, "loc": "en_US", "names": ["Eddy"], "rate": 1.1, "pitch": 0.95},
	&"TWR": {"style": 0, "loc": "en_US", "names": ["Reed"], "rate": 1.08, "pitch": 0.97}, &"APP": {"style": 0, "loc": "en_US", "names": ["Flo"], "rate": 1.1, "pitch": 0.98},
	&"ATIS": {"style": 0, "loc": "en_US", "names": ["Zoe", "Sandy"], "rate": 0.92, "pitch": 0.98},
}
## Only voices known to sound like a person are ever used; everything else `say` lists (novelty, old robots, other languages) is ignored.
const NATURAL := ["Samantha", "Daniel", "Karen", "Moira", "Rishi", "Tessa", "Aman", "Tara", "Fred", "Eddy", "Flo", "Reed", "Rocko", "Sandy", "Shelley",
	"Alex", "Ava", "Allison", "Susan", "Tom", "Evan", "Nathan", "Joelle", "Noelle", "Zoe", "Nicky", "Aaron", "Oliver", "Serena", "Kate", "Stephanie", "Jamie", "Arthur", "Martha", "Malcolm", "Lee", "Matilda", "Catherine", "Gordon", "Fiona", "Veena", "Isha", "Sangeeta", "Neel"]
const ESPEAK_VOICES := [["en-us+m3", "en_US"], ["en-us+f2", "en_US"], ["en-gb+m1", "en_GB"], ["en-us+m7", "en_US"], ["en-gb-x-rp+f3", "en_AU"], ["en-us+f4", "en_US"], ["en-gb-scotland+f1", "en_IE"], ["en-us+m1", "en_US"], ["en-029+m2", "en_IN"], ["en-gb-x-rp+m5", "en_ZA"]]

var engine := Synth.NONE
var ready_to_speak := false       ## voices have been discovered
var voices: Array = []            ## [{name, base, loc, quality}]
var enabled := true
var rendered := 0                 ## clips made this session
var failed := 0
var _exe := ""
var _thread: Thread
var _jobs: Array = []             ## [{pid, key, part, out, t}]
var _queue: Array = []            ## [{key, text, voice, wpm, prio, at}]
var _state := {}                  ## key -> "wait" | "work" | "load" | "ready" | "failed"
var _clips := {}                  ## key -> {stream, length, gain_db}
var _order: Array = []            ## clip keys, oldest first
var _loads := {}                  ## WorkerThreadPool task id -> key
var _results := {}
var _mutex := Mutex.new()

# ------------------------------------------------------------------ who speaks how
## Voice settings of a pilot voice index: {style, loc, names, rate, pitch}. The same everywhere, whatever is installed.
static func profile(idx: int) -> Dictionary:
	var n := SLOTS.size(); var i := posmod(idx, n); var lap := posmod(idx, n * 5) / n
	var d: Dictionary = SLOTS[i].duplicate()
	d.pitch = d.pitch * [1.0, 0.97, 1.03, 0.95, 1.015][lap]
	d.rate = d.rate * [1.0, 1.04, 0.98, 1.02, 1.05][lap]
	d.slot = i
	return d

## Turns a profile into something the engine can use: {voice, wpm, pitch}. `fast` = speaking-rate multiplier.
func resolve(prof: Dictionary, fast := 1.0) -> Dictionary:
	var v := pick_voice(voices, prof, _reserved(prof))
	var wpm := BASE_WPM * float(prof.rate) / float(prof.pitch) * fast
	return {"voice": v, "wpm": int(round(wpm / 5.0)) * 5, "pitch": float(prof.pitch)}

func _reserved(prof: Dictionary) -> String:
	return "" if prof == PLAYER_VOICE else pick_voice(voices, PLAYER_VOICE, "")

## Best installed voice for a profile; `avoid` keeps the player's own voice off the pilots.
static func pick_voice(list: Array, prof: Dictionary, avoid: String) -> String:
	for nm in prof.names:
		var best := {}
		for v in list:
			if v.base != nm or v.name == avoid: continue
			if v.loc != prof.loc and not (nm in ["Alex", "Samantha"]): continue
			if best.is_empty() or v.quality > best.quality: best = v
		if not best.is_empty(): return best.name
	var pool: Array = list.filter(func(v): return v.loc == prof.loc and v.name != avoid and v.base != "Fred")
	if pool.is_empty(): pool = list.filter(func(v): return v.name != avoid and v.base != "Fred")
	if pool.is_empty(): pool = list
	return "" if pool.is_empty() else pool[int(prof.get("slot", 0)) % pool.size()].name

# ------------------------------------------------------------------ discovery
func start(force := false) -> void:
	if engine != Synth.NONE or _thread != null: return
	if OS.get_name() == "macOS": _exe = SAY; engine = Synth.SAY
	elif OS.get_name() == "Linux" and (force or OS.has_feature("template")):
		for p in ["/usr/bin/espeak-ng", "/usr/local/bin/espeak-ng"]:
			if FileAccess.file_exists(p): _exe = p; engine = Synth.ESPEAK; break
	if engine == Synth.NONE: return
	DirAccess.make_dir_recursive_absolute(CACHE)
	_thread = Thread.new()
	_thread.start(_discover.bind(engine, _exe))

func _discover(eng: int, exe: String) -> Array:
	_prune()
	if eng == Synth.ESPEAK: return ESPEAK_VOICES.map(func(v): return {"name": v[0], "base": v[0], "loc": v[1], "quality": 0})
	var out := []
	OS.execute(exe, ["-v", "?"], out)
	return parse_voices(out[0] if not out.is_empty() else "")

## Reads `say -v ?`. Names can hold spaces and nested parentheses ("Eddy (English (UK))"), so the locale is found from the right.
static func parse_voices(listing: String) -> Array:
	var rx := RegEx.create_from_string("^(.+?)\\s+([a-z]{2,3}[_-][A-Za-z0-9]{2,4}\\S*)\\s+#")
	var out := []; var seen := {}
	for line in listing.split("\n", false):
		var m := rx.search(line)
		if m == null: continue
		var nm := m.get_string(1).strip_edges(); var loc := m.get_string(2).replace("-", "_").substr(0, 5)
		if not loc.begins_with("en_") or seen.has(nm): continue
		var base := nm.get_slice(" (", 0)
		if not NATURAL.has(base): continue
		seen[nm] = true
		out.append({"name": nm, "base": base, "loc": loc, "quality": 2 if nm.contains("Premium") else (1 if nm.contains("Enhanced") else 0)})
	return out

func _prune() -> void:
	var files := []
	for f in DirAccess.get_files_at(CACHE):
		var p := CACHE + "/" + f
		if f.ends_with(".part.wav"): DirAccess.remove_absolute(p)
		else: files.append([FileAccess.get_modified_time(p), p])
	files.sort()
	for i in maxi(0, files.size() - KEEP_FILES): DirAccess.remove_absolute(files[i][1])

static func clear_cache() -> void:
	for f in DirAccess.get_files_at(CACHE): DirAccess.remove_absolute(CACHE + "/" + f)

# ------------------------------------------------------------------ rendering
## The exact process to run: {exe, args}. Public so that it can be checked without a Mac.
static func build_command(eng: int, exe: String, text: String, voice: String, wpm: int, path: String) -> Dictionary:
	var t := clean(text)
	if eng == Synth.SAY:
		var a := PackedStringArray()
		if voice != "": a.append_array(["-v", voice])
		a.append_array(["-r", str(wpm), "-o", path, "--data-format=LEI16@%d" % RATE, "--", t])
		return {"exe": exe, "args": a}
	return {"exe": exe, "args": PackedStringArray(["-v", voice, "-s", str(clampi(wpm, 80, 450)), "-g", "0", "-z", "-w", path, "--", t])}

## `say` treats [[...]] as speech commands; radio text never needs brackets or control characters.
static func clean(text: String) -> String:
	var out := ""
	for c in text.left(MAX_TEXT):
		if c == "[" or c == "]" or c == "<" or c == ">" or c.unicode_at(0) < 32: out += " "
		else: out += c
	return out.strip_edges()

## Queues a line for rendering. Lower prio goes first. Returns the clip key, "" when speech is off.
func prepare(text: String, who: Dictionary, prio := 1) -> String:
	if not enabled or not ready_to_speak or text == "" or who.voice == "": return ""
	var key := ("%d|%s|%d|%s" % [engine, who.voice, who.wpm, text]).md5_text()
	var st: String = _state.get(key, "")
	if st == "wait":
		for q in _queue:
			if q.key == key: q.prio = mini(q.prio, prio); q.at = Time.get_ticks_msec()
	if st != "" and st != "failed": return key
	var path := CACHE + "/" + key + ".wav"
	if FileAccess.file_exists(path): _load_clip(key, path)
	else: _state[key] = "wait"; _queue.append({"key": key, "text": text, "voice": who.voice, "wpm": who.wpm, "prio": prio, "at": Time.get_ticks_msec()})
	return key

func clip(key: String) -> Dictionary:
	if not _clips.has(key): return {}
	_order.erase(key); _order.append(key)
	return _clips[key]

func has_failed(key: String) -> bool:
	return key == "" or _state.get(key, "failed") == "failed"

## Forgets lines that are waiting but not started.
func drop_waiting() -> void:
	for q in _queue: _state.erase(q.key)
	_queue.clear()

func pending() -> int:
	return _queue.size() + _jobs.size() + _loads.size()

func _process(delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		voices = _thread.wait_to_finish(); _thread = null
		ready_to_speak = not voices.is_empty()
	for i in range(_jobs.size() - 1, -1, -1):
		var j: Dictionary = _jobs[i]; j.t += delta
		if OS.is_process_running(j.pid):
			if j.t > JOB_TIMEOUT: OS.kill(j.pid); _jobs.remove_at(i); _fail(j)
			continue
		_jobs.remove_at(i)
		if OS.get_process_exit_code(j.pid) == 0 and FileAccess.file_exists(j.part) and DirAccess.rename_absolute(j.part, j.out) == OK:
			rendered += 1; _load_clip(j.key, j.out)
		else: _fail(j)
	for q in _queue.duplicate():      # a slow program must not fall further and further behind
		if Time.get_ticks_msec() - int(q.at) > TOO_LATE: _queue.erase(q); _state.erase(q.key)
	while _jobs.size() < MAX_JOBS and not _queue.is_empty(): _launch()
	for id in _loads.keys():
		if not WorkerThreadPool.is_task_completed(id): continue
		WorkerThreadPool.wait_for_task_completion(id)
		var key: String = _loads[id]; _loads.erase(id)
		_mutex.lock(); var r: Dictionary = _results.get(key, {}); _results.erase(key); _mutex.unlock()
		if r.is_empty(): _state[key] = "failed"; failed += 1; continue
		_clips[key] = {"stream": to_stream(r), "length": r.length, "gain_db": r.gain_db}; _order.append(key); _state[key] = "ready"
		while _order.size() > KEEP_CLIPS:
			var old: String = _order.pop_front(); _clips.erase(old); _state.erase(old)

func _launch() -> void:
	var bi := 0
	for i in _queue.size():
		if _queue[i].prio < _queue[bi].prio: bi = i
	var q: Dictionary = _queue[bi]; _queue.remove_at(bi)
	var out: String = CACHE + "/" + q.key + ".wav"; var part: String = CACHE + "/" + q.key + ".part.wav"
	var c := build_command(engine, _exe, q.text, q.voice, q.wpm, ProjectSettings.globalize_path(part))
	var pid := OS.create_process(c.exe, c.args)
	if pid <= 0: _state[q.key] = "failed"; failed += 1; return
	_state[q.key] = "work"
	_jobs.append({"pid": pid, "key": q.key, "part": part, "out": out, "t": 0.0})

func _fail(j: Dictionary) -> void:
	_state[j.key] = "failed"; failed += 1
	if FileAccess.file_exists(j.part): DirAccess.remove_absolute(j.part)

func _load_clip(key: String, path: String) -> void:
	_state[key] = "load"
	_loads[WorkerThreadPool.add_task(_load_task.bind(key, path), true, "voice clip")] = key

func _load_task(key: String, path: String) -> void:
	var r := process_wav(FileAccess.get_file_as_bytes(path))
	if r.is_empty(): DirAccess.remove_absolute(path)
	_mutex.lock(); _results[key] = r; _mutex.unlock()

# ------------------------------------------------------------------ WAV
## Walks the RIFF chunks (say writes JUNK and FLLR padding before the samples). 16-bit mono PCM only.
static func parse_wav(b: PackedByteArray) -> Dictionary:
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE": return {}
	var at := 12; var rate := 0; var bits := 0; var ch := 0
	while at + 8 <= b.size():
		var id := b.slice(at, at + 4).get_string_from_ascii(); var n := b.decode_u32(at + 4); at += 8
		if id == "fmt ": ch = b.decode_u16(at + 2); rate = b.decode_u32(at + 4); bits = b.decode_u16(at + 14)
		elif id == "data":
			if bits != 16 or ch != 1 or rate <= 0: return {}
			var e := mini(b.size(), at + n)
			return {"rate": rate, "data": b.slice(at, e - (e - at) % 2)}
		at += n + (n & 1)
	return {}

## Parsed, silence-trimmed and level-measured: {rate, data, length, gain_db}. Runs on a worker thread.
static func process_wav(b: PackedByteArray) -> Dictionary:
	var w := parse_wav(b)
	if w.is_empty(): return {}
	var d: PackedByteArray = w.data; var n := d.size() / 2; var win: int = w.rate / 100
	var first := -1; var last := -1; var sum := 0.0; var cnt := 0
	for i in range(0, n - win, win):
		var pk := 0; var e := 0.0
		for k in range(i, i + win, 5):
			var s := d.decode_s16(k * 2); e += float(s * s); pk = maxi(pk, absi(s))
		if pk > 260:
			if first < 0: first = i
			last = i + win
		if pk > 1500: sum += e; cnt += (win + 4) / 5
	if first < 0 or last - first < win * 5: return {}
	first = maxi(0, first - win); last = mini(n, last + win * 4)
	var rms := sqrt(sum / maxi(cnt, 1)) / 32768.0
	return {"rate": w.rate, "data": d.slice(first * 2, last * 2), "length": float(last - first) / w.rate, "gain_db": clampf(linear_to_db(0.14 / maxf(rms, 0.001)), -9.0, 9.0)}

static func to_stream(w: Dictionary) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = w.rate; s.stereo = false; s.data = w.data
	return s

func _exit_tree() -> void:
	for j in _jobs:
		if OS.is_process_running(j.pid): OS.kill(j.pid)
	if _thread != null: _thread.wait_to_finish(); _thread = null
	for id in _loads: WorkerThreadPool.wait_for_task_completion(id)
