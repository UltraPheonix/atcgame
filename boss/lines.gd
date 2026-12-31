class_name BossLines
extends RefCounted
## The one place that decides which words somebody uses. The words are in boss/minds/phrases.gd, what has happened is told by whoever asks.
##   b.lines.by("olav", "go", {"t": "Four minutes"})     his own way to say it, else what anybody can say
##   b.lines.pick(["…", ["rain", "…"]], {"n": "seven"})    one of these; an entry with a condition only while that is true
##   b.lines.through("olav", text)                         every sentence of BossBrain.say comes past here: "" = it is not said
##
## The rules. A sentence of five words or more is not said twice in an evening while there is another one. One order has one answer: who has just said how it ended does not say "Done." after it.
## An answer names what has happened. What somebody else has reported is not reported again word for word by the one who gets there. Nobody jokes while something serious is going on.
## Small routine work is quiet: it is written down, and the answer to an order stands on the screen. Aloud is what the boss has to decide, what has clearly got worse, how something serious ended, and the answer to somebody he has spoken to.
## For one small job at most one sentence is heard that nobody asked for; the answer to an order of the boss is always heard. No two people say the same three words or more in one evening while there are others.
## It has its own row of dice and draws once for each choice, however many sentences there are: a new sentence changes no evening.

const LONG := 5                          ## words: from here on people notice that they have heard it before
const SOON := 1500.0                     ## s: a short one ("On it.") may come back after that
const KEEP := 1600                       ## that many sentences are remembered
## answers that say nothing: something that names the matter is said instead, or nothing when it has just been said how it ended
const EMPTY := ["Done.", "That's done.", "All right, done.", "It is done.", "It's done."]
## the answers of boss/real.gd that are always the same, and the order they belong to
const FIXED := {"Changed over.": "switch:quick", "Good. I keep them eight miles apart.": "tell:spacing", "All pumps have stopped.": "switch:fuel_stop", "Everybody is coming in.": "tell:indoors", "They're number one. Everybody else waits.": "tell:first", "We're clearing it now.": "tell:clear", "They're on their way.": "call:police", "Center keeps them. Fifteen minutes.": "tell:center"}
## the same few words from everybody, wherever in the project they come from: which act they are
const PLAIN := {"That didn't work.": "failed", "I'll go and look.": "goes", "I'm already on it.": "already", "I can't help with that one.": "cannot"}
## what the channels may not talk about while something serious goes on (boss/chatter.gd)
const LIGHT := ["idle", "stopped", "drill", "bench", "lost", "gate", "police", "patrol", "wrong", "calm", "alder", "metsame", "agentb", "airf"]
const DEADLY := ["fire", "rescue", "planes"]
## answers to an order that somebody has just been given
const ANSWERS := ["go", "next", "have", "wait", "started", "now", "failed", "patch", "tired", "trade", "already", "cannot"]
## the small change of the ramp (boss/ramp.gd): trucks that stop and run again, a bag that has to come off. It is written down, nobody calls about it
const ASIDE := ["won't start. We're looking at it.", "That leaves us one short for a while.", "is leaking oil. I'm taking it out.", " is running again.", " is here.", "so his bag has to come off again.", "a container that belongs on another flight", "the pilots want more fuel than planned", "somebody was sick in there"]

var b: BossBrain
var rng := RandomNumberGenerator.new()
var said := {}                           ## sentence -> when it was said last
var count := {"said": 0, "again": 0, "kept_back": 0, "quiet": 0}
var _used := {}                          ## the entry of a table -> when it was taken last
var _told := {}                          ## incident + stage -> somebody has said it
var _there := {}                         ## incident + person -> he has said that he is there
var _now: Array = []                     ## the last seconds: [{t, who, raw, text}]
var _mine := {}                          ## chosen here and not said yet: text -> t
var _voiced := {}                        ## small incident -> its one sentence has been heard
var _mouth := {}                         ## sentence of three words or more -> who has said it aloud first
var _acts := {}                          ## chosen in this moment: text -> what kind of sentence it is
var _calls := {}                         ## incident -> how many services it had a moment ago
var talking := false                     ## boss/talk.gd: he has been spoken to, or needs a decision
var _over := {}                          ## the incident that has just ended
var _over_t := -9.0
var _order := {}                         ## the order the boss has just given: {i, id, t}
var _ways := {}                          ## incident -> how many orders it had a moment ago
var _tail := {}                          ## person -> when he last added something
var _grave := false
var _grave_t := -9.0
var _bad := -9e9                         ## when something serious ended last

func _init(brain: BossBrain) -> void: b = brain; rng.seed = hash("lines") + int(b.cfg.get("seed", 1)); b.closed.connect(_closed)
func release() -> void:
	if b != null and b.closed.is_connected(_closed): b.closed.disconnect(_closed)
	_over = {}; _order = {}; _now.clear(); b = null

# ------------------------------------------------------------------ choosing
func pick(all: Array, o := {}, act := "") -> String:
	var t := _choose([all], o); if act != "": _acts[t] = act
	return t
func by(who: String, act: String, o := {}) -> String:
	var c := {"who": who}; c.merge(o, true); var t := _choose([BossPhrases.P.get(BossWho.key(who), {}).get(act, []), BossPhrases.ALL.get(act, [])], c); _acts[t] = act; return t
## The first group first: his own words, then what anybody says. In a group one that nobody has said yet, else the one that has been away the longest
func _choose(groups: Array, o: Dictionary) -> String:
	var r := rng.randi(); var words := _words(o); var best := ""; var tpl := ""; var age := INF; var me := str(o.get("who", ""))
	for g: Array in groups:
		var new := []
		for e: Variant in g:
			var s: String = e[1] if e is Array else e; if e is Array and not holds(e[0], o): continue
			var t := s.format(words); if "{" in t: continue                                 # it names something that is not known here
			var u: float = _used.get(key(s), -INF); var a := _age(t); var not_mine := _others(t, me); if a == -INF and b.time - u > SOON and not not_mine: new.append([t, s]); continue
			a = maxf(u, a + 1e6 if a > -INF else -INF); if not_mine: a = maxf(a, 0.0) + 1e7
			if a < age: age = a; best = t; tpl = s           # a long one comes back only when there is no short one
		if not new.is_empty(): var n: Array = new[r % new.size()]; best = n[0]; tpl = n[1]; break
	if best == "": return ""
	_used[key(tpl)] = b.time; _mine[best] = b.time; return best
## Has somebody else said a part of it aloud tonight?
func _others(t: String, me: String) -> bool: return split(t).any(func(s: String) -> bool: return s.split(" ", false).size() >= 3 and _mouth.has(key(s)) and _mouth[key(s)] != me)
## When was the longest part of it said last? -INF: never, or it is so short that nobody minds
func _age(t: String) -> float:
	var a := -INF; for s: String in split(t): if s.split(" ", false).size() >= LONG: a = maxf(a, said.get(key(s), -INF))
	return a
static func split(t: String) -> Array:
	var o := []; var s := ""
	for k in t.length():
		s += t[k]
		if t[k] in ".!?" and (k + 1 >= t.length() or t[k + 1] == " "): o.append(s.strip_edges()); s = ""
	if s.strip_edges() != "": o.append(s.strip_edges())
	return o
static func key(t: String) -> String: return str(t.to_lower().hash())
## {t} "Four minutes" -> also {_t} "four minutes"; {teller} "the guard" -> also {Teller} "The guard"
static func _words(o: Dictionary) -> Dictionary:
	var w := {}
	for k: String in o:
		if not o[k] is String or o[k] == "" and k != "with": continue
		if k == "t": w.t = BossBrain.up(o.t); w._t = BossBrain.low(o.t)
		else: w[k] = o[k]; w[BossBrain.up(k)] = BossBrain.up(o[k])
	return w
## Is all of this so? "rain !lift free:bea"
func holds(cond: String, o := {}) -> bool:
	for c: String in cond.split(" ", false): if _is(c.trim_prefix("!"), o) == c.begins_with("!"): return false
	return true
func _is(c: String, o: Dictionary) -> bool:
	var arg := c.get_slice(":", 1); var i: Dictionary = o.get("inc", {}); var wx: WeatherState = Sim.wx
	match c.get_slice(":", 0):
		"light": return not grave()
		"dark": return Almanac.dark(Sim.day_no, Sim.hour) > 0.5
		"cold": return wx.temp_c < 6.0
		"rain": return wx.precip == "rain"
		"snowing": return wx.precip == "snow"
		"windy": return wx.wind_kt > 11.0
		"lift": return b.fx_on("lift")
		"tower": return BossWorld.level(str(o.get("place", "out"))) != 99                   # where he goes one can take the elevator
		"free": return b.staff.p.has(arg) and arg != o.get("who", "") and b.staff.p[arg].state == "free" and not b.staff.busy(arg)
		"fresh": return b.staff.p.has(arg) and arg != o.get("who", "") and b.staff.p[arg].tired < 40.0 and b.staff.p[arg].state in ["free", "break"] and not b.staff.busy(arg)
		"else": return o.get("teller", "") != "" and o.get("from", "") != o.get("who", "")
		"own": return o.get("from", "") == o.get("who", "-")
		"desk": return b.staff.p.has(o.get("who", "")) and b.staff.p[o.who].desk != ""
		"many": return bool(o.get("many", false))
		"fam": return BossWho.family(str(i.get("kind", ""))) == arg
		"burned": return i.get("kind", "") in ["stand_fire", "truck_crash"] or i.get("kind", "") in ["hall_smoke", "terminal_smoke", "fuel_spill"] and int(i.get("_worst", 0)) >= 3
	push_warning("BossLines: nobody knows the condition " + c); return false

## Is something serious going on, or has it just ended badly? Then nobody makes conversation
func grave() -> bool:
	if absf(b.time - _grave_t) < 1.0: return _grave
	_grave_t = b.time; _grave = b.time - _bad < 240.0 or b.incidents != null and b.incidents.list.any(func(i: Dictionary) -> bool: return i.large or i.level == "danger" or BossWho.family(i.kind) in DEADLY and (i.stage >= 1 or i._k.src == "plane"))
	return _grave

# ------------------------------------------------------------------ everything that is said comes past here
## {text, on}: on = false when it is not said (somebody has just said it, or how it ended)
func through(who: String, text: String, how := "") -> Dictionary:
	_face = how in ["phone", "desk"]; _at_spot = false
	if who == "boss": return {"text": text, "on": true}
	if text.strip_edges() == "": return {"text": "", "on": false}
	_now = _now.filter(func(r: Dictionary) -> bool: return b.time - r.t < 3.0)
	for r: Dictionary in _now: if r.who == who and (r.raw == text or r.text == text): return {"text": r.text, "on": false}
	var t := text if _mine.has(text) else _better(who, text); _mine.erase(t)
	if t == "": count.kept_back += 1; return {"text": _now[-1].text if not _now.is_empty() and _now[-1].t == b.time and text in EMPTY else "", "on": false}      # what has just been said is the answer on the screen
	if t != text and not _at_spot: _swap(text, t)
	t = placed(who, text, t); _now.append({"t": b.time, "who": who, "raw": text, "text": t}); if aloud(who, text, t): note(t, who); _loud.append(b.time); return {"text": t, "on": true}
	count.quiet += 1; if b.staff.p.has(who): b.talk._note(who, false, t)
	if ASIDE.slice(3).any(func(s: String) -> bool: return s in text): b.happened("ramp", t, "terminal", "info")
	return {"text": t, "on": false, "written": true}
func note(t: String, who := "") -> void:
	for s: String in split(t): if who != "" and s.split(" ", false).size() >= 3 and not _mouth.has(key(s)): _mouth[key(s)] = who
	if _mouth.size() > KEEP: for k: String in _mouth.keys().slice(0, KEEP / 4): _mouth.erase(k)
	for s: String in split(t): if s.split(" ", false).size() >= LONG: count.said += 1; count.again += int(said.has(key(s))); said[key(s)] = b.time
	if said.size() > KEEP: _forget(said); _forget(_used)
static func _forget(d: Dictionary) -> void: var l := d.keys(); l.sort_custom(func(x: String, y: String) -> bool: return d[x] < d[y]); for k: String in l.slice(0, l.size() / 4): d.erase(k)
## Has somebody spoken in this very moment?
func _spoke(who := "") -> bool: return _now.any(func(r: Dictionary) -> bool: return r.t >= b.time - 0.01 and (who == "" or r.who == who))

# ------------------------------------------------------------------ what is worth a voice
## A job like many others: nobody is in danger, it has not got out of hand, and it is no story of its own
func small(i: Dictionary) -> bool: return not i.large and i.stage <= 1 and i._worst <= 1 and i.level != "danger" and i._k.src != "plane" and not BossWho.family(i.kind) in DEADLY and b.ops.of(i) == null
## Somebody sees to these without being told (boss/trust.gd): then there is nothing to decide
func _entrusted(i: Dictionary) -> bool: var r: String = b.trust.of_kind.get(i.kind, ""); return i._handed != "" or r != "" and b.trust.on[r]
## Many voices at once are no help: when so many lines were said within a minute, a plain "The gate's open." of a large emergency is only written down.
## Questions to the boss, his answers and the people beside the plane always come through.
const CROWD := 4
const FIRST := ["chief", "ambulance", "hospital", "press"]
var _loud: Array[float] = []
var _face := false                       ## on the telephone or beside the desk: whoever stands there and talks is always heard
func _room(who: String, raw: String) -> bool:
	if _face or "?" in raw or who in FIRST or b.phones != null and str(b.phones._talk.get("who", "")) == who or not crowded(): return true      # who is on the telephone with him is always heard
	note(raw, who); return false                                               # it stands on the screen: nobody else says it with the same words
func crowded() -> bool:
	while not _loud.is_empty() and (_loud[0] < b.time - 60.0 or _loud[0] > b.time): _loud.pop_front()
	return _loud.size() >= CROWD
func aloud(who: String, raw: String, t: String) -> bool:
	if talking: return true
	if _again(who, t) and not (not _order.is_empty() and _order.t == b.time): return false      # the same person, the same words, a moment later
	if _face: return true                                                      # he stands at the desk or is on the telephone: that one hears
	var q := _about(who, raw, t); if q.is_empty(): return not ASIDE.any(func(s: String) -> bool: return s in raw) and _room(who, raw)
	var i: Dictionary = q.i; if i.get("_came", -9.0) == b.time and q.what in ["new", "worse"]: return true      # it was done without him until now, and now it is his
	if i.large or b.ops.of(i) != null: return q.what == "answer" and _mine_order(i) or _room(who, raw)
	if not small(i): return not q.what in ["there", "self"]
	var k := _id(i, 0); if q.what in ["answer", "end"] and _mine_order(i): _voiced[k] = b.time; return true      # he has spoken to them a moment ago
	if _voiced.has(k) or not q.what in ["answer", "new"] or _entrusted(i): return false
	_voiced[k] = b.time; return true
func _again(who: String, t: String) -> bool: return t.split(" ", false).size() >= LONG and b.time - _age(t) < 120.0 and split(t).all(func(s: String) -> bool: return s.split(" ", false).size() < 3 or _mouth.get(key(s), "") == who)
func _mine_order(i: Dictionary) -> bool: return not _order.is_empty() and _order.i.id == i.id and b.time - _order.t < 3.0
## Which incident is it about, and what about it: "new" "worse" "there" "answer" (to an order) "self" (he goes by himself) "snag" "nothing" "end". {}: about none
func _about(who: String, raw: String, t: String) -> Dictionary:
	for i: Dictionary in b.incidents.list:
		if (i.t0 >= b.time - 0.01 or i.get("_came", -9.0) == b.time) and i.told.get("text", "") == raw and not raw in i._k.say: return {"i": i, "what": "new"}      # a first word that is not quite right (boss/minds/hearsay.gd)
		var st: int = i._k.say.find(raw); if st < 0: continue
		var at: float = _told.get(_id(i, st), -9.0); return {"i": i, "what": "there" if at != b.time else ("new" if i.t0 >= b.time - 0.01 else "worse")}
	var act := ""; for k: String in _acts: if k != "" and t.ends_with(k): act = _acts[k]
	if act == "end": return {"i": _over, "what": "end"} if not _over.is_empty() else {}
	var on := b.incidents.get_one(int(b.staff.p.get(who, {}).get("task", {}).get("incident", 0))); var what := "snag" if act == "snag" else ("self" if act == "goes" else ("nothing" if BossIncidents.NOTHING.values().any(func(l: Array) -> bool: return raw in l) else ""))
	if what != "": return {"i": on, "what": what} if not on.is_empty() else {}
	if not _order.is_empty() and _order.t == b.time and (act in ANSWERS or _order.i._used.has(_order.id)): return {"i": _order.i, "what": "answer"}
	if act == "have": for i: Dictionary in b.incidents.list: if i._handed == who: return {"i": i, "what": "answer"}
	if act in ["go", "next"] and not on.is_empty(): return {"i": on, "what": "answer"}
	if act == "failed": for i: Dictionary in b.incidents.list: if i.told.get("who", "") == who and i._used.values().has("failed"): return {"i": i, "what": "answer"}
	if act == "now" or raw in BossPhrases.SAME[0]: for i: Dictionary in b.incidents.list: if i.services.size() > int(_calls.get(i.id, 0)) or i._used.size() > int(_ways.get(i.id, 0)): return {"i": i, "what": "answer"}
	return {}

func _better(who: String, text: String) -> String:
	if text in EMPTY or FIXED.has(text):
		var w := _just(who, FIXED.get(text, "")); if _spoke() and (_over_t == b.time or w.is_empty() or w.i._used.get(w.id, "") == "failed"): return ""      # how it ended has been said already
		return text if w.is_empty() else now(w.i, w.id, who)
	if PLAIN.has(text): return by(who, PLAIN[text])
	if text in BossIncidents.SNAG: return by(who, "snag")
	for i: Dictionary in b.incidents.list: if i.t0 >= b.time - 0.01 and i.told.get("text", "") == text and not text in i._k.say and b.ops.of(i) == null: _told[_id(i, 0)] = b.time; return text      # a first word of boss/minds/: from now on this one has been told
	for k: String in BossIncidents.NOTHING: if text in BossIncidents.NOTHING[k]: return pick(BossIncidents.NOTHING[k])
	for s: String in BossIncidents.SERVICE: if text.begins_with(BossIncidents.SERVICE[s][0] + " is on the way."): return _coming(s, text.substr(text.find(" way.") + 5).strip_edges())
	for g: Array in BossPhrases.SAME:
		if not text in g: continue
		if _age(text) == -INF and not _others(text, who) and b.time - float(_used.get(key(text), -INF)) > SOON: _used[key(text)] = b.time; return text      # the first time as it is written on the screens
		return pick(g, {"who": who})
	if _others(text, who): var w := _just(who, ""); if not w.is_empty() and w.i._used.get(w.id, "") != "failed": return now(w.i, w.id, who)      # a colleague has ended the same trouble with the same words tonight
	return _report(who, text)
## "The police are coming. Five minutes."
func _coming(s: String, rest: String) -> String:
	var n: String = {"buses": "The buses", "police": "The police"}.get(s, BossIncidents.SERVICE[s][0]); var many := s in ["buses", "police"]
	return pick(BossPhrases.COMING.map(func(c: String) -> String: return "%s %s. %s" % [n, c.replace("is ", "are ").replace("has ", "have ") if many else c, rest]), {}, "now")
## What is wrong, in the words of the kind (boss/kinds.gd): told once for each stage. Who gets there and sees the same says so in his own words, and the second leaking pipe of the evening is told differently
func _report(who: String, text: String) -> String:
	var i := {}; for x: Dictionary in b.incidents.list: if x._k.say.has(text) and (i.is_empty() or x.told.get("who", "") == who): i = x
	if i.is_empty() or b.ops.of(i) != null: return text
	var st: int = i._k.say.find(text); var k := _id(i, st); var plane: bool = i._k.src == "plane"
	if _told.has(k):
		var me := "%s|%s" % [_id(i, 0), who]; if _there.has(me) or not i.tasks.any(func(t: Dictionary) -> bool: return t.who == who and t.state == "working"): return ""
		_there[me] = b.time; _at_spot = true; return there(i, who, plane)
	_told[k] = b.time; if plane or b.incidents.hidden(i): return text                                                        # the crew's own words, passed on
	var other: Array = BossPhrases.AGAIN.get(i.kind, {}).get(st, []); if not _told.keys().any(func(x: String) -> bool: return x.begins_with(i.kind + "|") and not x.begins_with(_id(i, 0).trim_suffix("0"))): other = other.filter(func(t: String) -> bool: return not _twice(t))      # "again" only when it has happened before
	var l := [text] + other; if _others(text, who): l = l.filter(func(e: Variant) -> bool: return not _others(e[1] if e is Array else e, who)) if other.any(func(e: Variant) -> bool: return not _others(e[1] if e is Array else e, who)) else l
	return pick(l, {"who": who, "inc": i, "cs": str(i.ref.callsign), "next": _waits(i)})
## The plane that has landed and cannot get to its gate, "" when none is down yet
static func _waits(i: Dictionary) -> String: var a: Aircraft = Sim.by_id(int(i.ref.get("waiting", 0))); return a.callsign if a != null and a.on_ground else ""
static func _twice(t: String) -> bool: return [" again", "nother ", " back in ", " back to "].any(func(w: String) -> bool: return w in t)
static func _id(i: Dictionary, st: int) -> String: return "%s|%d|%d" % [i.kind, roundi(i.t0 * 2.0), st]
func there(i: Dictionary, who: String, plane := false) -> String:
	var from: String = i.told.get("who", ""); return by(who, "there_plane" if plane and not i._landed else ("there_fast" if i.large or BossWho.family(i.kind) in DEADLY else "there"), {"at": b.w.spot(i.place), "from": from, "teller": b.staff.the(from) if b.staff.p.has(from) else "", "inc": i, "place": i.place})
## Whoever calls names the plane or the place, once: "Gate 14. The bridge won't move." The screens show it beside the sentence anyway, so there it stays as it is.
## Things there is only one of (the generator, the landing beam, the lift) need no place while the sentence names them
const ONLY := ["level 1", "generator", "line a", "city", "town", "transformer", "day tank", "batter", "cooling", "chiller", "server hall", "cabinet c", "fire panel", "hoses", "radar", "scope", "frequency", "radio", "headset", "microphone", "phone", "dial tone", "lines", "cloud", "wind", "needle", "sensor", "camera", "elevator", "beam", "engine", "fog", "visibility", "fence", "taxiway", "bay", "fuel farm", "belt", "bags", "de-icing", "counter", "check-in", "hall 1", "hall 2", "hall 3", "baggage hall", "port alder", "workshop", "kitchen", "gates", "door", "field", "outside", "paper", "reporter", "lightning", "planes", "lights are", "lights just", "lights jumped", "screens", "tower"]
func placed(who: String, raw: String, t: String) -> String:
	var q := _about(who, raw, t); if q.is_empty() or not q.what in ["new", "worse"]: return t
	var i: Dictionary = q.i; if b.ops.of(i) != null or str(i.place).begins_with("desk"): return t
	var cs: String = str(i.ref.callsign); var at: String = str(i.where).get_slice(",", 0); var low := t.to_lower()
	if cs != "" and i._k.src == "plane": return t if cs in t else "%s: %s" % [cs, t]
	if at.begins_with("Runway ") and at.length() > 7:
		var rw := at.trim_prefix("Runway "); if Array(rw.split("/")).any(func(x: String) -> bool: return x in t): return t
		for x: Array in [["The runway's", "Runway %s is"], [" the runway.", " runway %s."], [" the runway,", " runway %s,"], [" the runway ", " runway %s "]]: if x[0] in t: return t.replace(x[0], x[1] % rw)
		return "%s. %s" % [at, t]
	if str(i.ref.stand) != "" and at.ends_with(" " + str(i.ref.stand)):
		if str(i.ref.stand) in t or cs != "" and cs in t: return t
		return t.replace("the gate ", BossBrain.low(at) + " ") if " the gate " in t else "%s. %s" % [at, t]
	return t if at.to_lower() in low or ONLY.any(func(x: String) -> bool: return x in low) or at in ["Airfield", "Apron", "Over the bay", "Both runways", "Approach", "Telephone"] else "%s. %s" % [at, t]
var _at_spot := false                    ## he says what he finds there: what was reported stays as it was
## The incident, the question and the open telephone call know the sentence the way it was really said
func _swap(old: String, new: String) -> void:
	for i: Dictionary in b.incidents.list:
		if i.told.get("text", "") == old: i.told.text = new
		for s: Dictionary in i.story.slice(-3): if s.text == old and s.t >= b.time - 0.01: s.text = new
		for q: Dictionary in i.get("asks", []): if q.text == old: q.text = new
		if b.book != null: for f: Dictionary in b.book.facts(BossClerk.key(i)): if f.text == old: f.text = new
	for id: String in b.talk.waiting: if b.talk.waiting[id].text == old: b.talk.waiting[id].text = new
	if b.phones != null and b.phones._talk.get("text", "") == old: b.phones._talk.text = new; if not b.phones.log.is_empty() and b.phones.log[-1].text == old: b.phones.log[-1].text = new

# ------------------------------------------------------------------ orders and endings
## The boss has just ordered this (boss/voice.gd is asked first whether somebody minds)
func ordered(i: Dictionary, id: String) -> void: _order = {"i": i, "id": id, "t": b.time}
## Which order is it that he answers now?
func _just(who: String, id: String) -> Dictionary:
	if not _order.is_empty() and _order.t == b.time and _order.i._used.has(_order.id) and (id == "" or id == _order.id): return _order
	for i: Dictionary in b.incidents.list + ([_over] if _over_t == b.time else []):
		if i._used.size() > int(_ways.get(i.id, 0)) and (id == "" and who in [i.told.get("who", ""), i._handed, i.owner] or i._used.keys()[-1] == id): return {"i": i, "id": i._used.keys()[-1]}
	return {}
## The answer to an order that does not end it: what is so now
func now(i: Dictionary, id: String, who: String) -> String:
	if i._used.get(id, "") == "going" and id.begins_with("switch:"): return by(who, "started")
	var n := BossPhrases.NOW; return pick(n.get(id + ":" + i.kind, n.get(id, _named(i) if i.state == "closed" else n[""])), {"who": who, "inc": i, "thing": BossWho.THING.get(i.kind, "")}, "now")
## When there are no words for this end: at least the name of what is done
static func _named(i: Dictionary) -> Array: return BossPhrases.ALL.named if BossWho.THING.has(i.kind) and not i.kind in ["ill_person", "close_call", "desk_ill", "desk_full", "flight_crew"] else BossPhrases.ALL.done
func _closed(i: Dictionary) -> void:
	_over = i; _over_t = b.time; if (i.large or i.ending == "bad") and BossWho.family(i.kind) in DEADLY + ["traffic"]: _bad = b.time
## How it ended, from the one who has seen to it. how: "done" "slow" "bad"
func over(who: String, how: String) -> String:
	var i := _over if _over_t == b.time else {}; if i.is_empty(): return by(who, how)
	if i.bogus or i.status == "Another gate" or i.kind == "wind_turned" and b.runways.turning > 0.0: return ""      # he has just said what it was, or the answer to the order says it
	var by_way := settled_by(i); var set: Dictionary = BossPhrases.OVER.get(i.kind, {}); var o := {"who": who, "inc": i, "from": str(i.ref.person), "teller": b.staff.the(i.ref.person) if b.staff.p.has(i.ref.person) else ""}
	if _spoke(who) or by_way != "hands" and _spoke(): return ""                                   # whoever does it has answered
	var did: bool = i.tasks.any(func(t: Dictionary) -> bool: return t.who == who and t.left <= 0.0 and t.state == "done"); var l: Array = set.get(by_way, [])
	if l.is_empty(): l = BossPhrases.NOW.get(by_way + ":" + i.kind, BossPhrases.NOW.get(by_way, [])) if by_way != "hands" else []
	if by_way == "hands" and not did: l = l.filter(func(e: Variant) -> bool: return not _me(e[1] if e is Array else e))      # somebody else has done it
	if i.status == "Settled by others": l = BossPhrases.ALL.others
	o.thing = BossWho.THING.get(i.kind, ""); var named := _named(i); if not did: named = named.filter(func(e: String) -> bool: return not _me(e))
	var t := _choose([l, named, BossPhrases.ALL.done], o); var extra := ""; var roll := rng.randf()
	if how != "done": extra = by(who, how, o)
	elif did and roll < 0.34 and not grave() and b.time - float(_tail.get(who, -9e9)) > 420.0: _tail[who] = b.time; extra = _choose([BossPhrases.P.get(BossWho.key(who), {}).get("tail", [])], o)
	if extra != "": var s := split(t); if s.size() + split(extra).size() > 3: t = s[0]
	t = (t + " " + extra).strip_edges(); _mine[t] = b.time; _acts[t] = "end"; return t
## One part of it is done, the rest is not
func half(i: Dictionary, n: int) -> String:
	var l: Array = BossPhrases.HALF.get(i.kind, []); return _choose([l[n] if n < l.size() else [], _named(i)], {"inc": i, "thing": BossWho.THING.get(i.kind, "")})
static func _me(t: String) -> bool:
	for w: String in t.replace("'", " ").replace(".", " ").replace(",", " ").split(" ", false): if w in ["I", "me", "my", "My", "We", "we", "us"]: return true
	return false
## "hands", or the order from the desk that ended it
static func settled_by(i: Dictionary) -> String:
	for w: Dictionary in i._ways: if i.status == w.label and i._used.get(w.id, "") == "yes": return w.id
	for s: Dictionary in i.services: if s.need >= 0 and i.status == i._needs[s.need].text and BossPhrases.OVER.get(i.kind, {}).has("call:" + s.id): return "call:" + s.id
	return "hands"

# ------------------------------------------------------------------ time, and what stays
func tick() -> void:
	_mine.clear(); _acts.clear(); _ways.clear(); _calls.clear(); for i: Dictionary in b.incidents.list: _ways[i.id] = i._used.size(); _calls[i.id] = i.services.size()
func save() -> Dictionary:
	var o := {"dice": str(rng.state), "said": {}, "used": {}, "told": {}, "there": {}, "tail": {}, "bad": maxf(-1e6, _bad), "voiced": {}, "mouth": _mouth.duplicate()}
	for n: String in ["said", "used", "told", "there", "tail", "voiced"]: var d: Dictionary = {"said": said, "used": _used, "told": _told, "there": _there, "tail": _tail, "voiced": _voiced}[n]; for k: String in d: if n in ["said", "used"] or b.time - d[k] < 7200.0: o[n][k] = int(d[k])
	return o
func lay(d: Variant) -> void:
	if not d is Dictionary: return
	if d.has("dice"): rng.state = str(d.dice).to_int()
	for n: String in ["said", "used", "told", "there", "tail", "voiced"]: var t: Dictionary = {"said": said, "used": _used, "told": _told, "there": _there, "tail": _tail, "voiced": _voiced}[n]; t.clear(); var v: Variant = d.get(n); if v is Dictionary: for k: Variant in v: if v[k] is float or v[k] is int: t[str(k)] = float(v[k])
	_mouth.clear(); var m: Variant = d.get("mouth"); if m is Dictionary: for k: Variant in m: if m[k] is String: _mouth[str(k)] = m[k]
	_bad = float(Keep.fit(-9e9, d.get("bad"))); _grave_t = -9.0
