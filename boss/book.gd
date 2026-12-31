class_name BossBook extends RefCounted
## The one memory of the desk: what people said is so, and what somebody said will happen. People, incidents, requests and every screen use the same one.
## It only holds what the boss was told. What is really so is never written here (that is known by the machines and boss/real.gd).
## key: what it is about: "inc:12", "sys:pump1", "rwy:09L", "gate:12", "cs:SKL12", "who:bea", "caller:police", "wx"
## A fact:  {id, t, key, text, who, how, sure, fixes, was}      how: seen gauge heard told      sure: reported confirmed wrong      fixes: id of the fact it corrects or 0      was: what that one said
## A word:  {id, t, key, text, who, to, due, state, note}       state: open kept late broken back      who gave it, to whom ("boss" is the player), due: b.time or -1
## Words stay as they were first said: a correction is a new fact, and the old one is only marked "wrong". A word that is late can still be kept or broken.
## The dictionaries that facts(), words() and latest() hand out are the entries themselves: read them, do not write into them.

signal written(e: Dictionary)            ## a new fact, a new word, or a word that has another state now (a word has "state", a fact has not)

const HOW := ["seen", "gauge", "heard", "told"]
const SURE := ["reported", "confirmed", "wrong"]
const STATE := ["open", "kept", "late", "broken", "back"]
const MOST := 1500                       ## of each kind. The oldest go first, but never a word that is still open

var quiet := false                       ## an evening is being laid out again: nothing is written, nobody hears anything
var now := 0.0                           ## b.time, from the last tick
var _facts: Array = []
var _words: Array = []
var _of := {}                            ## key -> [facts, words] about it
var _id := {}                            ## id -> entry
var _due: Array = []                     ## the open words that have a time
var _next := 1

## Somebody says that something is so. Returns its id, 0 while an evening is being laid out
func fact(key: String, text: String, who: String, how := "told", sure := "reported", fixes := 0) -> int:
	if quiet: return 0
	var e := {"id": _next, "t": now, "key": key, "text": text, "who": who, "how": how if how in HOW else "told", "sure": sure if sure in SURE else "reported", "fixes": 0, "was": ""}
	var old: Dictionary = _id.get(fixes, {}); if old.has("sure"): old.sure = "wrong"; e.fixes = fixes; e.was = old.text
	_put(e); written.emit(e); return e.id
## Somebody says that something will happen, or promises it
func word(key: String, text: String, who: String, to: String, due := -1.0) -> int:
	if quiet: return 0
	var e := {"id": _next, "t": now, "key": key, "text": text, "who": who, "to": to, "due": due, "state": "open", "note": ""}
	_put(e); written.emit(e); return e.id
## What became of a word
func settle(id: int, state: String, note := "") -> void:
	var e: Dictionary = _id.get(id, {}); if quiet or not e.has("state") or not state in STATE or e.state == state and (note == "" or note == e.note): return
	e.state = state; if note != "": e.note = note
	written.emit(e)
## Oldest first, all when key is ""
func facts(key := "") -> Array: return _facts.duplicate() if key == "" else (_of[key][0] as Array).duplicate() if _of.has(key) else []
func words(key := "", state := "") -> Array:
	var l: Array = _words if key == "" else (_of[key][1] if _of.has(key) else []); return l.duplicate() if state == "" else l.filter(func(e: Dictionary) -> bool: return e.state == state)
## The newest fact that is not wrong, or {}
func latest(key: String) -> Dictionary:
	var l: Array = _of[key][0] if _of.has(key) else []
	for n in range(l.size() - 1, -1, -1): if l[n].sure != "wrong": return l[n]
	return {}
## Any entry by its number, or {}
func one(id: int) -> Dictionary: return _id.get(id, {})
## Open words whose time has passed become late
func tick(t: float) -> void:
	now = t; if quiet: return
	for e: Dictionary in _due.duplicate():
		if e.state == "open" and e.due >= now: continue
		_due.erase(e); if e.state == "open": e.state = "late"; written.emit(e)

func _put(e: Dictionary) -> void:
	_next = maxi(_next, e.id + 1); _id[e.id] = e; if not _of.has(e.key): _of[e.key] = [[], []]
	var word_: bool = e.has("state"); (_words if word_ else _facts).append(e); (_of[e.key][1 if word_ else 0] as Array).append(e); if word_ and e.state == "open" and e.due >= 0.0: _due.append(e)
	var l: Array = _words if word_ else _facts; if l.size() <= MOST: return
	for x: Dictionary in l: if not x.get("state", "") in ["open", "late"]: l.erase(x); _id.erase(x.id); (_of[x.key][1 if word_ else 0] as Array).erase(x); return

# ------------------------------------------------------------------ from evening to evening
func save() -> Dictionary: return {"v": 1, "now": now, "next": _next, "facts": _facts.duplicate(true), "words": _words.duplicate(true)}
## Lays it out again. shift: added to every time, when the clock of the airport is another one than on paper. Writes nothing and sends no signal
func lay(d: Dictionary, shift := 0.0) -> void:
	_facts.clear(); _words.clear(); _of.clear(); _id.clear(); _due.clear(); _next = maxi(1, int(Keep.fit(1, d.get("next")))); now = float(Keep.fit(0.0, d.get("now"))) + shift
	for e: Variant in Keep.fit([], d.get("facts")) + Keep.fit([], d.get("words")):
		if not e is Dictionary or not e.has_all(["id", "t", "key", "text", "who"]): continue
		var n: Dictionary = Keep.fit({"id": 0, "t": 0.0, "key": "", "text": "", "who": "", "to": "", "due": -1.0, "state": "open", "note": ""} if e.has("state") else {"id": 0, "t": 0.0, "key": "", "text": "", "who": "", "how": "told", "sure": "reported", "fixes": 0, "was": ""}, e)
		if n.id <= 0 or _id.has(n.id): continue
		n.t += shift; if n.get("due", -1.0) >= 0.0: n.due += shift
		_put(n)
## Nobody was at the desk for hours: the team has seen to what was still open (about this key). Silent, like lay()
func away(note: String, key := "") -> void: for e: Dictionary in _words: if e.state in ["open", "late"] and (key == "" or e.key == key): e.state = "kept"; e.note = note
