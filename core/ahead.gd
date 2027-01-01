extends RefCounted
## Loads the files of the start in the background, on several cores, and compiles the scripts meanwhile: whoever needs a file finds it ready, or waits only for the rest of it.
## The lists (core/start_files.gd) are written by tools/start_files.py. What is missing in them is simply loaded when it is needed, a file that is gone is left out and named.
const FILES := preload("res://core/start_files.gd").FILES
const SCRIPTS := preload("res://core/start_files.gd").SCRIPTS
## core/shaders.tres and assets/world/world.res need these scripts. They are here before anything else begins, so that no file that loads in the background ever waits for the thread that compiles (tests/start_files_test.gd).
const NEEDED := [preload("res://core/shader_list.gd"), preload("res://world/world_data.gd")]
const PEOPLE := "res://assets/people/"
var compiled := 0                        ## how many of SCRIPTS
var _asked := PackedStringArray()
var _held: Array = []
var _code: Array = []
var _thread: Thread
var _stop := false

func begin(more := PackedStringArray()) -> void: ask(more + PackedStringArray(FILES))
func ask(files: PackedStringArray) -> void:
	for p in files:
		if not ResourceLoader.exists(p): push_warning("core/ahead.gd is asked for %s, which does not exist. In core/start_files.gd: run tools/start_files.py" % p); continue
		if ResourceLoader.load_threaded_request(p) == OK: _asked.append(p)
## One of the files that were asked for, to keep it. Not with load(): while the file is still loading, load() waits without letting the main thread do what the file may be waiting for, and that is for ever.
func take(p: String) -> Resource:
	var i := _asked.find(p); if i < 0: return load(p)
	_asked.remove_at(i); return ResourceLoader.load_threaded_get(p)
## Compiles the scripts in a thread of their own. tell(share) is awaited again and again until they are ready, and lets at least one picture pass, so that the window stays alive. If it answers
## false, the script at hand is finished and the others are left. Until it is over nothing may be built, and no other script may be loaded (two threads that compile at the same time wait for each other for ever).
func compile(tell: Callable) -> void:
	_thread = Thread.new(); if _thread.start(_compile) != OK: _thread = null; return      # then every part compiles its own while it is built
	while _thread != null and _thread.is_alive(): if await tell.call(compiled / float(SCRIPTS.size())) == false: _stop = true
	halt()
func _compile() -> void: for p: String in SCRIPTS: if not _stop: _code.append(ResourceLoader.load(p)); compiled += 1
## Ends the thread. The program must not end while it compiles: what it works on would be taken away under it, and that is a crash. The files that still load are left to the engine: to fetch them all first
## takes seconds (6 to 7 s instead of 0.5 s from the click to the end, software graphics).
func halt() -> void:
	_stop = true; if _thread == null: return
	while _thread.is_alive(): RenderingServer.force_sync(); OS.delay_msec(2)      # that is all the main thread can do here, so a script must not need more of it (tests/start_files_test.gd)
	_thread.wait_to_finish(); _thread = null
## Waits until all files are there and holds them (tests/start_time_test.gd). Not by asking for their state in a loop: some files need the main thread to finish, and only load_threaded_get lets it help.
func wait() -> void:
	for p in _asked: _held.append(ResourceLoader.load_threaded_get(p))
	_asked.clear()
## Lets go of the files. What the airport uses stays, because the airport holds it.
func end() -> void:
	for p in _asked: ResourceLoader.load_threaded_get(p)
	_asked.clear(); _held.clear(); _code.clear()
## The files of these people: their figures and photographs, and the cloth of what they carry
static func people(ids: Array) -> PackedStringArray:
	var o := PackedStringArray([PEOPLE + "cloth.png"])
	for f in ResourceLoader.list_directory(PEOPLE): if ids.any(func(id: String) -> bool: return f == id + ".scn" or f.begins_with(id + "_")): o.append(PEOPLE + f)
	return o
