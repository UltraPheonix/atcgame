extends RefCounted
## Loads the files of the start in the background, on several cores, while the scripts build the airport one part after the other: whoever needs a file finds it ready, or waits only for the rest of it.
## The list (core/start_files.gd) is written by tools/start_files.py. A file that is missing in it is simply loaded when it is needed, one that is gone is left out and named.
const FILES := preload("res://core/start_files.gd").FILES
var _asked := PackedStringArray()
var _held: Array = []

func begin(more := PackedStringArray()) -> void:
	for p: String in more + PackedStringArray(FILES):
		if not ResourceLoader.exists(p): push_warning("core/start_files.gd names %s, which does not exist: run tools/start_files.py" % p); continue
		if ResourceLoader.load_threaded_request(p) == OK: _asked.append(p)
## Waits until all of them are there and holds them (tests/start_time_test.gd). Not by asking for their state in a loop: some files need the main thread to finish, and only load_threaded_get lets it help.
func wait() -> void:
	for p in _asked: _held.append(ResourceLoader.load_threaded_get(p))
	_asked.clear()
## Lets go of the files. What the airport uses stays, because the airport holds it.
func end() -> void:
	for p in _asked: ResourceLoader.load_threaded_get(p)
	_asked.clear(); _held.clear()
