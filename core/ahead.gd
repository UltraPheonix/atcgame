extends RefCounted
## Loads the files of the start in the background, on several cores, while the scripts build the airport one part after the other: whoever needs a file finds it ready, or waits only for the rest of it.
## The list (core/start_files.gd) is written by tools/start_files.py. A file that is missing in it is simply loaded when it is needed, one that is gone is left out and named.
const FILES := preload("res://core/start_files.gd").FILES
var _asked := PackedStringArray()

func begin(more := PackedStringArray()) -> void:
	for p: String in more + PackedStringArray(FILES):
		if not ResourceLoader.exists(p): push_warning("core/start_files.gd names %s, which does not exist: run tools/start_files.py" % p); continue
		if ResourceLoader.load_threaded_request(p) == OK: _asked.append(p)
## Waits until all of them are there (tests/start_time_test.gd)
func wait() -> void: for p in _asked: while ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: OS.delay_msec(1)
## Lets go of the files. What the airport uses stays, because the airport holds it.
func end() -> void:
	for p in _asked: ResourceLoader.load_threaded_get(p)
	_asked.clear()
