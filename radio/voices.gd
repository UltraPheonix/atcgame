class_name RadioVoices
extends Node
## Turns text into speech clips. First choice: natural voices (Phonon and Kokoro, spoken by the helper program voice_host, see voice_host.gd).
## Without its files the system synthesiser speaks: /usr/bin/say on macOS, espeak-ng on Linux (tests). Windows has nothing that writes clips without a shell:
## there the radio is text only then, and the settings page says so (state_words).
## Everything slow runs in child processes or threads. Text is passed as one argv entry or one line on a pipe, never through a shell.
##
## WHO SPEAKS   resolve(person, fast) -> who.   person = {speaker, tempo, loudness, pitch}, every field may be left out:
##     speaker   see SPEAKERS (name, woman or man, accent, how good it is). 0-27 are American and British.
##     tempo     1.0 = ordinary radio speed, 1.2 = in a rush, 0.88 = tired
##     loudness  dB, 0 = ordinary, -4 = quiet, +3 = raised voice. All speakers are equally loud at 0.
##     pitch     1.0; 0.94 .. 1.06 makes a second person out of one speaker. Give the same number to RadioSpeaker.open().
##   The old profiles (profile(), PLAYER_VOICE, STAFF_VOICES) are accepted as well.
## WHAT         prepare(text, who, prio) -> key, at once. prio: 0 on the air now, 1 next, 2 and more = made ahead.
##     Pauses are written into the text: "Tower, {0.4}uh, {breath}Meridian two one four".  {0.4} = seconds, {breath} = a short breath in,
##     {=nˈInəɹ} = exact sounds instead of a word (natural voices only). A comma already is a small pause.
##   clip(key) -> {stream, length, gain_db, radio_db} when it is ready, else {}. radio_db: to be added where low and high tones are cut away.   has_failed(key).
## MADE AHEAD   foresee(group, [[text, who], ...]): what may be said next. The next call for the same group replaces the list:
##   lines that are no longer in it and have not been started are dropped.

enum Synth { NONE, SAY, ESPEAK, NATURAL }

const US := "us"; const GB := "gb"
## Kokoro 1.0: name, sex, accent, quality (4 = best .. 1 = rough). The number is the speaker.
const SPEAKERS := [
	["alloy", "f", US, 3], ["aoede", "f", US, 3], ["bella", "f", US, 4], ["heart", "f", US, 4], ["jessica", "f", US, 2], ["kore", "f", US, 3], ["nicole", "f", US, 2], ["nova", "f", US, 3], ["river", "f", US, 2], ["sarah", "f", US, 3], ["sky", "f", US, 2],
	["adam", "m", US, 1], ["echo", "m", US, 2], ["eric", "m", US, 2], ["fenrir", "m", US, 3], ["liam", "m", US, 2], ["michael", "m", US, 3], ["onyx", "m", US, 2], ["puck", "m", US, 3], ["santa", "m", US, 1],
	["alice", "f", GB, 2], ["emma", "f", GB, 4], ["isabella", "f", GB, 3], ["lily", "f", GB, 2], ["daniel", "m", GB, 2], ["fable", "m", GB, 3], ["george", "m", GB, 3], ["lewis", "m", GB, 2],
	["dora", "f", "es", 2], ["alex", "m", "es", 2], ["siwis", "f", "fr", 3], ["alpha", "f", "in", 3], ["beta", "f", "in", 3], ["omega", "m", "in", 3], ["psi", "m", "in", 3], ["sara", "f", "it", 3], ["nicola", "m", "it", 3],
	["jalpha", "f", "jp", 3], ["gongitsune", "f", "jp", 3], ["nezumi", "f", "jp", 2], ["tebukuro", "f", "jp", 3], ["kumo", "m", "jp", 2], ["pdora", "f", "br", 2], ["palex", "m", "br", 2], ["psanta", "m", "br", 1],
	["xiaobei", "f", "cn", 1], ["xiaoni", "f", "cn", 1], ["xiaoxiao", "f", "cn", 1], ["xiaoyi", "f", "cn", 1], ["yunjian", "m", "cn", 1], ["yunxi", "m", "cn", 1], ["yunxia", "m", "cn", 1], ["yunyang", "m", "cn", 1], ["esanta", "m", "es", 1],
	# from here on only the newer voices know them; the last number is the voice of Kokoro that speaks when their files are missing or a line goes wrong
	["arnaud", "m", "fr", 3, 24], ["henrik", "m", "de", 3, 26], ["annika", "f", "de", 3, 20], ["rutger", "m", "nl", 3, 27], ["michal", "m", "pl", 3, 25], ["marta", "f", "pl", 3, 22], ["gustav", "m", "se", 3, 24], ["hanne", "f", "se", 3, 23], ["nuno", "m", "es", 3, 29],
]

## The newer voices (Phonon 31M, files in VoiceHost.PHONON) by the number of the speaker they stand for: [voice in tables.bin, seed, how lively it is: 1 = as it comes].
## Who has none here speaks with Kokoro. The number, and with it everything RadioCast knows about people, stays the same with and without these files.
const FRESH := {
	0: [0, 1, 1.15], 1: [1, 1, 1.15], 2: [2, 1, 1.15], 3: [3, 1, 1.15], 4: [4, 1, 0.93], 5: [5, 1, 1.15], 7: [6, 1, 1.15], 8: [7, 1, 1.05], 9: [8, 1, 1.15],      # Everly, Zoey, Hadley, Bryony, Marlowe, Harper, Imogen, Brooklyn, Juniper
	10: [9, 1, 1.15], 11: [10, 1, 1.15], 12: [11, 1, 1.06], 13: [12, 1, 0.96], 14: [13, 1, 1.00], 15: [14, 1, 0.82], 16: [15, 1, 1.02], 17: [16, 1, 0.79], 18: [17, 1, 0.77],      # Pippa, Sterling, Reuben, Preston, Miles, Micah, Easton, Trevor, Russell
	20: [18, 1, 1.15], 21: [19, 1, 1.15], 22: [20, 1, 1.11], 23: [21, 1, 1.13], 24: [22, 1, 0.68], 25: [23, 1, 0.87], 26: [24, 1, 1.15], 27: [25, 1, 0.82], 28: [26, 1, 1.15],      # Tilly, Delia, Maeve, Elodie-Rose, Edwin, Toby, Spencer, Hugh, Nerea
	29: [27, 1, 1.15], 30: [28, 1, 1.15], 31: [29, 1, 0.82], 32: [30, 1, 1.02], 33: [31, 1, 1.02], 34: [32, 1, 1.03], 35: [33, 1, 1.15], 36: [34, 1, 0.92], 37: [35, 1, 0.86],      # Iker, Tiphaine, Priya, Shreya, Rahul, Aditya, Giulia, Luca, Yui
	38: [36, 1, 1.15], 39: [37, 1, 1.00], 41: [38, 1, 1.15], 45: [39, 1, 0.95], 46: [40, 1, 1.15], 47: [41, 1, 0.84], 49: [42, 1, 0.89], 50: [43, 1, 1.15], 52: [44, 1, 0.55],      # Haruka, Rina, Kenji, Yerin, Mijin, Hyesun, Hyunwoo, Jinwoo, Kyungmin
	54: [45, 1, 1.15], 55: [46, 1, 1.15], 56: [47, 1, 1.06], 57: [48, 1, 1.15], 58: [49, 1, 1.15], 59: [50, 1, 1.15], 60: [51, 1, 1.15], 61: [52, 1, 1.07], 62: [53, 1, 1.06],      # Arnaud, Henrik, Annika, Rutger, Michał, Marta, Gustav, Hanne, Nuno
}
static var fresh_there := false   ## the files are there
static var fresh_on := true       ## the player wants them (setting audio/new_voices)
static func kokoro_of(speaker: int) -> int: return SPEAKERS[speaker][4] if SPEAKERS[speaker].size() > 4 else speaker
static func is_fresh(speaker: int) -> bool: return fresh_there and fresh_on and FRESH.has(speaker)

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
const NATURAL_TEMPO := 1.2    ## what the natural voices are asked for at tempo 1.0: the speed of the radio
const NATURAL_GAIN := 6.0     ## dB: the helper writes every clip at -23 LUFS, this brings them to the level of the others
const AT_ONCE := 2            ## lines given to the helper; it always has the next one and never a pile
const AHEAD := 10             ## prio of lines that are only made ahead; what is needed for certain goes first

## Pilot voice slots. `names` are tried in order (better downloaded voices first), then any voice of the locale, then any at all.
const SLOTS := [
	{"style": 0, "loc": "en_US", "names": ["Evan", "Tom", "Reed"], "rate": 1.04, "speaker": 18, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Ava", "Zoe", "Sandy"], "rate": 1.0, "speaker": 9, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Oliver", "Daniel"], "rate": 1.0, "speaker": 25, "pitch": 1.0},
	{"style": 0, "loc": "en_US", "names": ["Aaron", "Eddy"], "rate": 1.06, "speaker": 15, "pitch": 0.98},
	{"style": 3, "loc": "en_AU", "names": ["Matilda", "Karen"], "rate": 1.0, "speaker": 22, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Allison", "Flo"], "rate": 1.0, "speaker": 5, "pitch": 1.0},
	{"style": 2, "loc": "en_IE", "names": ["Moira"], "rate": 1.02, "speaker": 23, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Rocko"], "rate": 1.0, "speaker": 13, "pitch": 1.02},
	{"style": 4, "loc": "en_IN", "names": ["Rishi"], "rate": 1.0, "speaker": 33, "pitch": 1.0},
	{"style": 0, "loc": "en_US", "names": ["Susan", "Shelley"], "rate": 1.04, "speaker": 7, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Jamie", "Reed"], "rate": 1.0, "speaker": 27, "pitch": 0.98},
	{"style": 0, "loc": "en_US", "names": ["Tom", "Reed"], "rate": 0.98, "speaker": 17, "pitch": 0.94},
	{"style": 3, "loc": "en_ZA", "names": ["Tessa"], "rate": 1.0, "speaker": 20, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Joelle", "Eddy"], "rate": 0.96, "speaker": 1, "pitch": 1.04},
	{"style": 4, "loc": "en_IN", "names": ["Isha", "Tara"], "rate": 1.0, "speaker": 31, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Serena", "Eddy"], "rate": 1.0, "speaker": 30, "pitch": 1.0},
	{"style": 0, "loc": "en_US", "names": ["Noelle", "Flo"], "rate": 1.06, "speaker": 0, "pitch": 0.97},
	{"style": 4, "loc": "en_IN", "names": ["Aman"], "rate": 1.0, "speaker": 34, "pitch": 1.0},
	{"style": 2, "loc": "en_GB", "names": ["Kate", "Shelley"], "rate": 1.02, "speaker": 35, "pitch": 1.0},
	{"style": 1, "loc": "en_US", "names": ["Fred"], "rate": 1.0, "speaker": 12, "pitch": 0.98},
	{"style": 0, "loc": "en_US", "names": ["Nicky", "Sandy"], "rate": 1.05, "speaker": 8, "pitch": 0.96},
	{"style": 3, "loc": "en_AU", "names": ["Lee", "Karen"], "rate": 1.04, "speaker": 24, "pitch": 0.96},
	{"style": 2, "loc": "en_GB", "names": ["Stephanie", "Rocko"], "rate": 1.0, "speaker": 36, "pitch": 0.97},
]
const PLAYER_VOICE := {"style": 0, "loc": "en_US", "names": ["Nathan", "Alex", "Samantha"], "speaker": 16, "rate": 1.03, "pitch": 1.0}
const STAFF_VOICES := {
	&"DEL": {"style": 0, "loc": "en_US", "names": ["Shelley"], "speaker": 2, "rate": 1.05, "pitch": 0.98}, &"GND": {"style": 0, "loc": "en_US", "names": ["Eddy"], "speaker": 14, "rate": 1.1, "pitch": 0.95},
	&"TWR": {"style": 0, "loc": "en_US", "names": ["Reed"], "speaker": 26, "rate": 1.08, "pitch": 0.97}, &"APP": {"style": 0, "loc": "en_US", "names": ["Flo"], "speaker": 21, "rate": 1.1, "pitch": 0.98},
	&"ATIS": {"style": 0, "loc": "en_US", "names": ["Zoe", "Sandy"], "speaker": 3, "rate": 0.92, "pitch": 0.98},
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
var _last := 0
var dropped := 0                  ## lines made ahead that were not needed and never started
var host: VoiceHost               ## the helper program of the natural voices, null when they are not used
var last_ms := 0                  ## how long the latest natural line took to make
var _under := Synth.NONE          ## the system synthesiser underneath, for when the helper cannot be started or ends
var _sent := {}                   ## key -> the queue entry the helper is working on
var _falls := 0
var trouble := ""                 ## why the natural voices do not speak, "" = they do
var _tidy := -1
static var natural_rev := ""      ## clips on disk from another word list or helper are not used
var _louder := {}                 ## key -> dB
var _ahead := {}                  ## group -> {key: true}
var _exe := ""
var _thread: Thread
var _jobs: Array = []             ## [{pid, key, part, out, t}]
var _queue: Array = []            ## [{key, text, voice, wpm, prio, at}]
var _state := {}                  ## key -> "wait" | "work" | "load" | "ready" | "failed"
var _clips := {}                  ## key -> {stream, length, gain_db, radio_db}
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

## Turns a person or an old profile into what the engines need: {speaker, tempo, loudness, pitch, voice, wpm}. `fast` = speaking-rate multiplier.
## voice and wpm are for the system synthesiser, so that everybody has a voice of the right sex and country there as well.
func resolve(prof: Dictionary, fast := 1.0) -> Dictionary:
	var p := person(prof); var tempo: float = p.tempo / p.pitch * fast; var old := prof if prof.has("names") else _stand_in(p.speaker)
	var fresh: Array = FRESH[p.speaker] if is_fresh(p.speaker) else []
	return {"voice": pick_voice(voices, old, _reserved(prof)), "wpm": int(round(BASE_WPM * tempo / 5.0)) * 5, "pitch": p.pitch, "speaker": p.speaker, "tempo": snappedf(tempo, 0.01), "loudness": p.loudness,
		"raise": snappedf(prof.get("raise", 1.0), 0.01), "range": snappedf(prof.get("range", 1.0) if fresh.is_empty() else prof.get("melody", 0.8) * fresh[2], 0.01), "fresh": "" if fresh.is_empty() else "/%d/%d" % [fresh[0], fresh[1]], "air": float(prof.get("air", 0.03)), "rest": prof.get("rest", [0.0, 0.0])}

## Every field filled in and kept within what still sounds human.
static func person(d: Dictionary) -> Dictionary:
	return {"speaker": clampi(int(d.get("speaker", 16)), 0, SPEAKERS.size() - 1), "tempo": clampf(float(d.get("tempo", d.get("rate", 1.0))), 0.6, 1.7), "loudness": clampf(float(d.get("loudness", 0.0)), -18.0, 8.0), "pitch": clampf(float(d.get("pitch", 1.0)), 0.85, 1.15)}

const _STAND_INS := {"usf": ["en_US", ["Ava", "Zoe", "Allison", "Susan", "Joelle", "Sandy", "Shelley", "Flo"]], "usm": ["en_US", ["Evan", "Tom", "Aaron", "Reed", "Eddy", "Rocko"]],
	"gbf": ["en_GB", ["Serena", "Kate", "Stephanie", "Shelley", "Sandy", "Flo"]], "gbm": ["en_GB", ["Oliver", "Daniel", "Jamie", "Reed", "Eddy"]], "inf": ["en_IN", ["Isha", "Tara", "Veena"]], "inm": ["en_IN", ["Rishi", "Aman"]],
	"f": ["en_ZA", ["Tessa"]], "m": ["en_GB", ["Daniel", "Rocko"]]}
static func _stand_in(speaker: int) -> Dictionary:
	var s: Array = SPEAKERS[speaker]; var r: Array = _STAND_INS.get(s[2] + s[1], _STAND_INS[s[1]]); var n: Array = r[1].duplicate()
	for i in speaker % n.size(): n.append(n.pop_front())
	return {"loc": r[0], "names": n, "slot": speaker}

func _reserved(prof: Dictionary) -> String:
	return "" if prof == PLAYER_VOICE or int(prof.get("speaker", -1)) == PLAYER_VOICE.speaker else pick_voice(voices, PLAYER_VOICE, "")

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
func start(force := false, natural := true) -> void:
	if engine != Synth.NONE or _thread != null: return
	if OS.get_name() == "macOS": _exe = SAY; engine = Synth.SAY
	elif OS.get_name() == "Linux" and (force or OS.has_feature("template")):
		for p in ["/usr/bin/espeak-ng", "/usr/local/bin/espeak-ng"]:
			if FileAccess.file_exists(p): _exe = p; engine = Synth.ESPEAK; break
	_under = engine; var found := VoiceHost.find() if natural and (force or OS.get_name() == "macOS" or OS.has_feature("template")) else {}
	if found.is_empty(): trouble = "files"
	if engine == Synth.NONE and found.is_empty(): return
	DirAccess.make_dir_recursive_absolute(CACHE)
	if not found.is_empty(): _start_host(found)
	_thread = Thread.new()
	_thread.start(_discover.bind(_under, _exe))

func _start_host(found: Dictionary) -> void:
	host = VoiceHost.new(); var words := VoiceHost.lay_out_words(CACHE)
	fresh_there = found.get("phonon", "") != ""
	natural_rev = (FileAccess.get_md5(words) + (FileAccess.get_md5(VoiceHost.SPELLING) if fresh_there else "") + str(VoiceHost.PROTOCOL) + "level2").md5_text().left(8)
	if host.start(found, CACHE, words): engine = Synth.NATURAL; trouble = ""
	else: host = null; engine = _under; trouble = "start"; push_warning("Natural voices: %s cannot be started" % found.exe)

## The helper has ended. Once it is started again; when it ends a second time, or has never got ready, the newer voices stay out of it, and after that the system
## synthesiser speaks. No line is lost: they keep their keys.
func _host_gone(why: String) -> void:
	_falls += 1; push_warning("Natural voices: %s" % why)
	for k in _sent: var q: Dictionary = _sent[k]; q.at = Time.get_ticks_msec(); _state[k] = "wait"; _queue.append(q)
	_sent.clear(); host = null; engine = _under
	var newer := fresh_there; var found := VoiceHost.find() if _falls < (3 if newer else 2) else {}
	if newer and not found.is_empty() and (_falls > 1 or not ready_to_speak): found.phonon = ""; push_warning("Natural voices: Kokoro speaks for everybody from now on")
	if not found.is_empty(): _start_host(found)
	if engine != Synth.NATURAL: trouble = "start"
	if engine == Synth.NONE: drop_waiting(); ready_to_speak = false

## "Natural voices", "Mac voices" ... for logs and tests.
func engine_name() -> String:
	return ["none", "Mac voices", "espeak-ng", "natural voices"][engine]

## One line for the settings page when not the voices speak that should, "" when all is well.
func state_words() -> String: return words_for(engine, trouble)
static func words_for(eng: int, why: String) -> String:
	if eng == Synth.NATURAL or why == "": return ""
	var a := "The natural voices are missing in this copy of the game. " if why == "files" else "The natural voices could not start. A virus scanner can be the reason. "
	return a + ("The radio is text only. Installing the game again can help." if eng == Synth.NONE else "Simpler voices speak instead.")

func _discover(eng: int, exe: String) -> Array:
	_prune()
	if eng == Synth.NONE: return []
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

func _prune(at_start := true) -> void:
	var files := []
	for f in DirAccess.get_files_at(CACHE):
		var p := CACHE + "/" + f
		if f.ends_with(".part.wav") and at_start: DirAccess.remove_absolute(p)
		elif f.ends_with(".wav") and not f.ends_with(".part.wav"): files.append([FileAccess.get_modified_time(p), p])
	files.sort()
	for i in maxi(0, files.size() - KEEP_FILES): DirAccess.remove_absolute(files[i][1])

static func clear_cache() -> void:
	for f in DirAccess.get_files_at(CACHE): DirAccess.remove_absolute(CACHE + "/" + f)

# ------------------------------------------------------------------ rendering
## The exact process to run: {exe, args}. Public so that it can be checked without a Mac.
static func build_command(eng: int, exe: String, text: String, voice: String, wpm: int, path: String) -> Dictionary:
	var t := marks(clean(text), eng)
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

static var _mark_rx: RegEx
## Pause marks {0.4} {breath} and sounds {=...} for the system synthesisers: `say` has a command for a silence, espeak-ng gets a comma.
## Runs on cleaned text, so that nothing but our own numbers ends up between the double brackets.
static func marks(text: String, eng: int) -> String:
	if not text.contains("{"): return text
	if _mark_rx == null: _mark_rx = RegEx.create_from_string("\\s*\\{\\s*([^{}]*?)\\s*\\}\\s*")
	var out := ""; var at := 0
	for m in _mark_rx.search_all(text):
		var w := m.get_string(1); var sec := clampf(w.to_float(), 0.0, 3.0) if w.is_valid_float() else (0.35 if w == "breath" else 0.0)
		out += text.substr(at, m.get_start() - at); at = m.get_end()
		if sec <= 0.0: out += " "
		elif eng == Synth.SAY: out += " [[slnc %d]] " % int(round(sec * 1000.0))
		else: out += " " if out == "" or out.right(1) in [",", ".", "?", "!", ";", ":"] else ", "
	return (out + text.substr(at)).strip_edges()

## The same line without its marks, for subtitles and for measuring how long it takes.
static func plain(text: String) -> String:
	return marks(text, Synth.NONE).replace(", ,", ",") if text.contains("{") else text

## Queues a line for rendering. Lower prio goes first. Returns the clip key, "" when speech is off.
func prepare(text: String, who: Dictionary, prio := 1) -> String:
	if not enabled or not ready_to_speak or text == "" or (who.voice == "" and engine != Synth.NATURAL): return ""
	var key := key_of(engine, text, who)
	var st: String = _state.get(key, "")
	if st == "wait":
		for q in _queue:
			if q.key == key: q.prio = mini(q.prio, prio); q.at = Time.get_ticks_msec()
	elif st == "work" and _sent.has(key) and prio < _sent[key].prio: _sent[key].prio = prio; _tell(_sent[key])      # made ahead, and now it is wanted
	if st != "" and st != "failed": return key
	var path := CACHE + "/" + key + ".wav"
	if absf(float(who.get("loudness", 0.0))) > 0.01: _louder[key] = float(who.loudness)
	if FileAccess.file_exists(path): _load_clip(key, path, engine == Synth.NATURAL)
	else: _state[key] = "wait"; _queue.append({"key": key, "text": text, "voice": who.voice, "wpm": who.wpm, "who": who, "prio": prio, "at": Time.get_ticks_msec()})
	return key

static func key_of(eng: int, text: String, who: Dictionary) -> String:
	var t := "%d|%s|%d|%s" % [eng, who.voice, who.wpm, text] if eng != Synth.NATURAL else "%d|%s|%d%s|%.2f|%s|%s" % [eng, natural_rev, who.speaker, who.get("fresh", ""), who.tempo, VoiceHost.manner(who), text]
	if absf(float(who.get("loudness", 0.0))) > 0.01: t += "|%.1f dB" % who.loudness
	return t.md5_text()

## Lines that may be said next: [[text, who], ...], the likeliest first. They are made when nothing else is waiting.
## A new list for the same group replaces the old one; what is no longer in it is dropped unless it is being made or somebody asked for it.
func foresee(group: StringName, lines: Array) -> void:
	var keys := {}
	for i in lines.size():
		var k := prepare(lines[i][0], lines[i][1], AHEAD + i)
		if k != "": keys[k] = true
	for k in _ahead.get(group, {}):
		if keys.has(k) or _ahead.keys().any(func(g): return g != group and _ahead[g].has(k)): continue
		for q in _queue.duplicate():
			if q.key == k and q.prio >= AHEAD: _queue.erase(q); _state.erase(k); dropped += 1
	if keys.is_empty(): _ahead.erase(group)
	else: _ahead[group] = keys

func clip(key: String) -> Dictionary:
	if not _clips.has(key): return {}
	_order.erase(key); _order.append(key)
	return _clips[key]

func has_failed(key: String) -> bool:
	return key == "" or _state.get(key, "failed") == "failed"

## Forgets lines that are waiting but not started.
func drop_waiting() -> void:
	for q in _queue: _state.erase(q.key)
	_queue.clear(); _ahead.clear()

func pending() -> int:
	return _queue.size() + _jobs.size() + _sent.size() + _loads.size()

func _process(_delta: float) -> void:
	var delta := minf((Time.get_ticks_msec() - _last) / 1000.0, 1.0); _last = Time.get_ticks_msec()      # other programs run in real time, whatever the game does
	if _thread != null and not _thread.is_alive():
		voices = _thread.wait_to_finish(); _thread = null
	if _thread == null and not ready_to_speak: ready_to_speak = host.is_ready if host != null else not voices.is_empty()
	if host != null: _hear()
	for i in range(_jobs.size() - 1, -1, -1):
		var j: Dictionary = _jobs[i]; j.t += delta
		if OS.is_process_running(j.pid):
			if j.t > JOB_TIMEOUT: OS.kill(j.pid); _jobs.remove_at(i); _fail(j)
			continue
		_jobs.remove_at(i)
		if OS.get_process_exit_code(j.pid) == 0 and FileAccess.file_exists(j.part) and DirAccess.rename_absolute(j.part, j.out) == OK:
			_count(); _load_clip(j.key, j.out)
		else: _fail(j)
	for q in _queue.duplicate():      # a slow program must not fall further and further behind
		if Time.get_ticks_msec() - int(q.at) > TOO_LATE: _queue.erase(q); _state.erase(q.key)
	if host != null: _feed()
	else: while _jobs.size() < MAX_JOBS and not _queue.is_empty(): _launch()
	for id in _loads.keys():
		if not WorkerThreadPool.is_task_completed(id): continue
		WorkerThreadPool.wait_for_task_completion(id)
		var key: String = _loads[id]; _loads.erase(id)
		_mutex.lock(); var r: Dictionary = _results.get(key, {}); _results.erase(key); _mutex.unlock()
		if r.is_empty(): _state[key] = "failed"; failed += 1; continue
		_clips[key] = {"stream": to_stream(r), "length": r.length, "gain_db": r.gain_db + float(_louder.get(key, 0.0)), "radio_db": r.get("radio_db", 0.0)}; _order.append(key); _state[key] = "ready"
		while _order.size() > KEEP_CLIPS:
			var old: String = _order.pop_front(); _clips.erase(old); _state.erase(old); _louder.erase(old)

## The most urgent line, the oldest of them first.
func _best() -> int:
	var bi := 0
	for i in _queue.size():
		if _queue[i].prio < _queue[bi].prio: bi = i
	return bi

func _tell(q: Dictionary) -> bool:
	return host.say(q.key, q.prio, kokoro_of(q.who.speaker), clampf(q.who.tempo * NATURAL_TEMPO, 0.5, 2.4), VoiceText.say(clean(q.text)), q.who)

func _feed() -> void:
	while not _queue.is_empty() and host.is_ready:
		var bi := _best(); var q: Dictionary = _queue[bi]
		if _sent.size() >= AT_ONCE and (_sent.size() >= AT_ONCE + 3 or _sent.values().any(func(x): return x.prio <= q.prio)): return      # an urgent one may pass
		if not _tell(q): return                      # poll() will find out why
		_queue.remove_at(bi); _sent[q.key] = q; _state[q.key] = "work"

func _hear() -> void:
	for e in host.poll():
		if e[0] == "gone": _host_gone(e[1]); return
		if e[0] == "ready" or not _sent.has(e[1]): continue
		_sent.erase(e[1])
		if e[0] == "done": _count(); last_ms = e[3]; _load_clip(e[1], CACHE + "/" + e[1] + ".wav", true)
		else: _state[e[1]] = "failed"; failed += 1

func _launch() -> void:
	var bi := _best(); var q: Dictionary = _queue[bi]; _queue.remove_at(bi)
	var file: String = key_of(engine, q.text, q.who) if q.has("who") else q.key      # a line that was meant for the natural voices must not lie under their name
	var out: String = CACHE + "/" + file + ".wav"; var part: String = CACHE + "/" + file + ".part.wav"
	var c := build_command(engine, _exe, q.text, q.voice, q.wpm, ProjectSettings.globalize_path(part))
	var pid := OS.create_process(c.exe, c.args)
	if pid <= 0: _state[q.key] = "failed"; failed += 1; return
	_state[q.key] = "work"
	_jobs.append({"pid": pid, "key": q.key, "part": part, "out": out, "t": 0.0})

## Free play goes on for hours: the folder with the clips is tidied up while the game runs, too.
func _count() -> void:
	rendered += 1
	if rendered % 100 == 0 and (_tidy < 0 or WorkerThreadPool.is_task_completed(_tidy)):
		if _tidy >= 0: WorkerThreadPool.wait_for_task_completion(_tidy)
		_tidy = WorkerThreadPool.add_task(_prune.bind(false), false, "voice clips")

func _fail(j: Dictionary) -> void:
	_state[j.key] = "failed"; failed += 1
	if FileAccess.file_exists(j.part): DirAccess.remove_absolute(j.part)

func _load_clip(key: String, path: String, natural := false) -> void:
	_state[key] = "load"
	_loads[WorkerThreadPool.add_task(_load_task.bind(key, path, natural), true, "voice clip")] = key

func _load_task(key: String, path: String, natural: bool) -> void:
	var b := FileAccess.get_file_as_bytes(path); var r := parse_wav(b) if natural else process_wav(b)
	if natural and not r.is_empty():                    # the helper has trimmed and levelled it
		r.length = r.data.size() / 2.0 / r.rate; r.gain_db = NATURAL_GAIN
		if r.length < 0.05: r = {}
	if r.is_empty(): DirAccess.remove_absolute(path)
	_mutex.lock(); _results[key] = r; _mutex.unlock()

# ------------------------------------------------------------------ WAV
## Walks the RIFF chunks (say writes JUNK and FLLR padding before the samples). 16-bit mono PCM only.
static func parse_wav(b: PackedByteArray) -> Dictionary:
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE": return {}
	var at := 12; var rate := 0; var bits := 0; var ch := 0; var more := 0.0
	while at + 8 <= b.size():
		var id := b.slice(at, at + 4).get_string_from_ascii(); var n := b.decode_u32(at + 4); at += 8
		if id == "fmt ": ch = b.decode_u16(at + 2); rate = b.decode_u32(at + 4); bits = b.decode_u16(at + 14)
		elif id == "lvl " and n == 4 and at + 4 <= b.size(): more = clampf(b.decode_s32(at) / 100.0, -8.0, 8.0)      # written by voice_host
		elif id == "data":
			if bits != 16 or ch != 1 or rate <= 0: return {}
			var e := mini(b.size(), at + n)
			return {"rate": rate, "data": b.slice(at, e - (e - at) % 2), "radio_db": more}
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
	if host != null: host.stop(); host = null
	for j in _jobs:
		if OS.is_process_running(j.pid): OS.kill(j.pid)
	if _thread != null: _thread.wait_to_finish(); _thread = null
	for id in _loads: WorkerThreadPool.wait_for_task_completion(id)
	if _tidy >= 0: WorkerThreadPool.wait_for_task_completion(_tidy); _tidy = -1
