extends RefCounted
## Loads the files of the start in the background, on several cores, and compiles the scripts meanwhile: whoever needs a file finds it ready, or waits only for the rest of it.
## The lists (core/start_files.gd) are written by tools/start_files.py. What is missing in them is simply loaded when it is needed, a file that is gone is left out and named.
const FILES := preload("res://core/start_files.gd").FILES
const SCRIPTS := preload("res://core/start_files.gd").SCRIPTS
## core/shaders.tres and assets/world/world.res need these scripts. They are here before anything else begins, so that no file that loads in the background ever waits for the thread that compiles (tests/start_files_test.gd).
const NEEDED := [preload("res://core/shader_list.gd"), preload("res://world/world_data.gd")]
const PEOPLE := "res://assets/people/"
var compiled := 0                        ## how many of SCRIPTS
var _todo := PackedStringArray()         ## these three belong to two threads: only under _lock
var _asked := PackedStringArray()
var _feeding := false
var _lock := Mutex.new()
var _feeder: Thread
var _held: Array = []
var _code: Array = []
var _thread: Thread
var _stop := false

func begin(more := PackedStringArray()) -> void: ask(more + PackedStringArray(FILES))
func ask(files: PackedStringArray) -> void:
	var l := PackedStringArray()
	for p in files:
		if ResourceLoader.exists(p): l.append(p)
		else: push_warning("core/ahead.gd is asked for %s, which does not exist. In core/start_files.gd: run tools/start_files.py" % p)
	_lock.lock(); _todo.append_array(l); var on := _feeding; _feeding = true; _lock.unlock(); if on: return
	if _feeder != null: _feeder.wait_to_finish()
	_feeder = Thread.new(); if _feeder.start(_feed) != OK: _feeder = null; _feeding = false; _todo.clear()      # then everything is loaded when it is needed
## Asks the engine for as many files as it loads at the same time and for the next as soon as one is there. The others wait here and not in the queue of the engine: what waits there cannot be called back, and a
## program that ends with something in that queue can stand still for ever. The engine wakes its threads once, they find files waiting that they may not take, sleep again, and nobody counts them any more
## (WorkerThreadPool::exit_languages_threads).
func _feed() -> void:
	var way := []; var n := lanes()
	while true:
		way = way.filter(func(p: String) -> bool: return ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS)
		_lock.lock(); var over := _todo.is_empty(); var full := way.size() >= n
		if over: _feeding = false
		elif not full: var p := _todo[0]; _todo.remove_at(0); if ResourceLoader.load_threaded_request(p) == OK: _asked.append(p); way.append(p)
		_lock.unlock(); if over: return
		if full: OS.delay_usec(200)
## How many files the engine loads at the same time (WorkerThreadPool::init)
static func lanes() -> int: var n := OS.get_processor_count(); return clampi(int(n * float(ProjectSettings.get_setting("threading/worker_pool/low_priority_thread_ratio", 0.3))), 1, maxi(n - 1, 1))
## One of the files that were asked for, to keep it. Not with load(): while the file is still loading, load() waits without letting the main thread do what the file may be waiting for, and that is for ever.
func take(p: String) -> Resource:
	_lock.lock(); var i := _asked.find(p); if i >= 0: _asked.remove_at(i)
	_lock.unlock(); return load(p) if i < 0 else ResourceLoader.load_threaded_get(p)
## Compiles the scripts in a thread of their own. tell(share) is awaited again and again until they are ready, and lets at least one picture pass, so that the window stays alive. If it answers
## false, the script at hand is finished and the others are left. Until it is over nothing may be built, and no other script may be loaded (two threads that compile at the same time wait for each other for ever).
func compile(tell: Callable) -> void:
	_thread = Thread.new(); if _thread.start(_compile) != OK: _thread = null; return      # then every part compiles its own while it is built
	while _thread != null and _thread.is_alive(): if await tell.call(compiled / float(SCRIPTS.size())) == false: _stop = true
	_join()
func _compile() -> void: for p: String in SCRIPTS: if not _stop: _code.append(ResourceLoader.load(p)); compiled += 1
func _join() -> void:
	if _thread == null: return
	while _thread.is_alive(): RenderingServer.force_sync(); OS.delay_msec(2)      # that is all the main thread can do here, so a script must not need more of it (tests/start_files_test.gd)
	_thread.wait_to_finish(); _thread = null
## The program ends. Not while a script is compiled or a file loads: what the threads work on would be taken away under them, and that is a crash, or an end that never comes (see _feed). So the script at hand and the
## one to four files that are on their way are finished, the others are never asked for. The longest of them is core/shaders.tres: a second or so, and some more when the graphics are prepared for the first time.
func halt() -> void: _stop = true; _drop(); _join(); wait(); _held.clear()
func _drop() -> void:
	_lock.lock(); _todo.clear(); _lock.unlock()
	if _feeder != null: _feeder.wait_to_finish(); _feeder = null
## Waits until all files are there, also what is asked for meanwhile, and holds them: nothing is thrown away while another one still loads (closed without a window, 3 of 279 runs crashed when each was let go at once, and 0 of 294 since). Not by asking for their
## state in a loop: some files may need the main thread to finish, and only load_threaded_get lets it help.
func wait() -> void:
	while true:
		_lock.lock(); var p := "" if _asked.is_empty() else _asked[0]; var more := not _todo.is_empty()
		if p != "": _asked.remove_at(0)
		_lock.unlock()
		if p != "": _held.append(ResourceLoader.load_threaded_get(p))
		elif more: OS.delay_usec(300)
		else: return
## Lets go of the files. What the airport uses stays, because the airport holds it. What is still waiting for its turn is not needed any more.
func end() -> void: _drop(); wait(); _held.clear(); _code.clear()
## The files of these people: their figures and photographs, and the cloth of what they carry
static func people(ids: Array) -> PackedStringArray:
	var o := PackedStringArray([PEOPLE + "cloth.png"])
	for f in ResourceLoader.list_directory(PEOPLE): if ids.any(func(id: String) -> bool: return f == id + ".scn" or f.begins_with(id + "_")): o.append(PEOPLE + f)
	return o
