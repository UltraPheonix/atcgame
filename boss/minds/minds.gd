class_name BossMinds
extends RefCounted
## What goes on in the heads of the people of the airport: what somebody can know from where he stands, how good his work is on this machine, what he remembers of the evening, and what he has against an order.
## boss/brain.gd makes one for every evening (cfg "boss_minds": false plays without). Who asks it, and for what:
##   boss/incidents.gd   who reports it (teller) and in which words (first), that somebody has got there (there), how good the work was (finish), what comes of an order he was against (closed, back)
##   boss/voice.gd       has he a real reason against this order (objection), does he remember something that fits (recall)      boss/talk.gd   a promised break (promise, keep, owed)      boss/clerk.gd   the time he gives (guess)
## It speaks only through them: a sentence from here stands in the place of the usual one. What was said and what is so goes into the book (boss/book.gd), which the Incidents screen shows.
##
##   learned(id, i, how, depth)      he has seen it, has it on a panel, heard it, was told.     knows(id, i)  {t, how, by, depth, sure, from}
##   teller(i)                       who can notice it first, and how     first_word(i, id)  is his first word right?     report(id, i)  what he says with what he knows
##   first(i, who, text)  there(i, task)      what he says when he reports it, and that somebody has arrived: then a wrong first word (boss/minds/hearsay.gd) is put right
##   finish(id, kind, ctx, r1, r2)   how good the work is, and whether he admits it. ctx: {hurried, helper}
##   remember(id, ep)  recall(id, about)      promise(id, what, s)  keep(id, what)      turned_out(i, good)  who was right
##   objection(i, order, id, r1, r2)          {reason, text, instead, cost_s, other} or {}      ask_other(ob, r)      answered(ob, "do" "his" "other")
##
## depth: 0 something is wrong there, 1 what it is, 2 why, 3 how long it takes.      how, as in the book (boss/book.gd): "seen" "gauge" "heard" "told"

const LOOK := 24.0                       ## s on the spot until he knows why (a stranger to it never does), and twice that until he can say how long
const EPISODES := 12
const RECALL_S := 600.0                  ## s: nobody lives in the past
const OBJECT_S := 900.0                  ## s between two objections, whoever has them: about one or two in an evening
const BACK_S := 400.0                    ## s between two who remember something, whoever they are
const WRONG_FIRST := {"easy": 0.10}      ## share of first words that may be wrong; 0.25 where nothing is said here
const SLIPS := {"seen": 0.10, "gauge": 0.10, "window": 0.4, "heard": 0.45, "told": 0.4, "stranger": 0.5}

var b: BossBrain
var rng := RandomNumberGenerator.new()
var know := {}                           ## person -> {incident key -> what he knows}
var mem := {}                            ## person -> [{t, what, kind, place, with, end}], oldest first
var given: Array = []                    ## promises to somebody: [{who, what, t, due, state "open" "kept" "broken"}]
var words0 := {}                         ## incident key -> the first word: {who, how, wrong "" "where" "more" "less" "what", say, fix, where, place, t, fixed}
var used := {}                           ## "kind|say" -> this one has been said tonight
var gossip := false                      ## do news travel between two who stand together? Only tests/boss_minds_test.gd: nothing in the game asks yet who has heard of it from whom
var out: Array = []                      ## what somebody would say now: [{t, who, act, text, inc, bond}]
var tally := {"first": 0, "wrong": 0}
var practice := {}                       ## "bea|water" -> what this evening has taught him, up to 0.1
var _at := {}                            ## "person|key" -> since when he stands there
var _met := {}                           ## "one|other" -> since when they are in the same place
var _back := {}                          ## person -> when he looked back last
var _open := {}                          ## incident key -> an objection that has been answered, until one knows who was right
var _asked := {}                         ## "key|person|order" -> he has said what he thinks of it
var _last := -9e9
var _back_t := -9e9                      ## when anybody has looked back last
var _step := 0.0

func _init(brain: BossBrain) -> void: b = brain; rng.seed = hash("minds") + int(b.cfg.get("seed", 1)); b.line.connect(_heard)
func release() -> void: out.clear(); b.line.disconnect(_heard); b = null
## The same incident after a pause has another number, but it is the same kind and began at the same moment
static func key(i: Dictionary) -> String: return "%s|%d" % [i.kind, roundi(float(i.t0) * 2.0)]

# ------------------------------------------------------------------ what one can know
## What he can notice of it from where he is now, without anybody telling him: {how, by, depth} or {}
func senses(id: String, i: Dictionary) -> Dictionary:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or x.state in ["away", "aside", "way"]: return {}
	var here: String = x.place; var at: String = i.get("_real", i).place
	if here == at or at.begins_with("desk:") and here == at.replace("desk:", "beside:"): return {"how": "seen", "by": "seen", "depth": 1}
	if BossWho.GAUGE.get(here, []).has(i.kind): return {"how": "gauge", "by": "gauge", "depth": 1}
	var l := BossWorld.level(here); var m := BossWorld.level(at)
	if l == m and l != 99 and i.kind in BossWho.NOISY: return {"how": "heard", "by": "noise", "depth": 0}
	if here == "desk:TWR" and m == 99 and at != "out" and BossWho.WINDOW.has(i.kind) and Sim.wx.vis_sm >= 3.0 and (BossWho.WINDOW[i.kind] or Almanac.dark(Sim.day_no, Sim.hour) < 0.5): return {"how": "seen", "by": "window", "depth": 0}
	return {}
func knows(id: String, i: Dictionary) -> Dictionary: return know.get(id, {}).get(key(i), {})
func depth(id: String, i: Dictionary) -> int: return int(knows(id, i).get("depth", -1))
func learned(id: String, i: Dictionary, how: String, deep: int, by := "", from := "") -> void:
	var k: Dictionary = know.get_or_add(id, {}); var old: Dictionary = k.get(key(i), {}); var better: bool = old.is_empty() or deep > old.depth or how == "seen" and old.how != "seen" and by != "window"
	if better: k[key(i)] = {"t": b.time, "how": how, "by": by if by != "" else how, "depth": maxi(deep, int(old.get("depth", -1))), "sure": how == "seen" and by != "window" or bool(old.get("sure", false)), "from": from}
## News on the way from one to the other loses a step. He cannot tell what he does not know himself
func tell(from: String, to: String, i: Dictionary) -> bool:
	var d := depth(from, i); if d < 0 or depth(to, i) >= maxi(0, d - 1) or from == to: return false
	learned(to, i, "told", maxi(0, d - 1), "told", from); return true
## Said on a channel that he has on. Who is drowning or worn out does not hear it
func hears(id: String, i: Dictionary) -> bool:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or x.tired > 85.0 or x.desk != "" and b.staff.load_of(x.desk) > 0.85: return false
	if depth(id, i) < 0: learned(id, i, "heard", 0)
	return true
## Who can have noticed it first: {id, how, by}. id "": nobody of ours, a stranger rings up
func teller(i: Dictionary) -> Dictionary:
	var best := {"id": "", "how": "stranger", "by": "stranger"}; var top := 0.0
	for id: String in b.staff.p:
		var s := senses(id, i); if s.is_empty(): continue
		var v: float = {"seen": 4.0, "gauge": 3.0, "noise": 2.0, "window": 2.5}[s.by] + 0.5 * BossWho.trait_of(id, "open") + 0.4 * BossWho.knows(id, BossWho.family(i.kind)); if v > top: top = v; best = {"id": id, "how": s.how, "by": s.by}
	return best
## Is the first word right? At most one in four is not, and never about people in danger, except about the place. Which wrong words there are stands in boss/minds/hearsay.gd
func first_word(i: Dictionary, id: String, how := "") -> Dictionary:
	var k := key(i); if words0.has(k): return words0[k]
	var h: String = how if how != "" else knows(id, i).get("how", "stranger"); var x: Dictionary = b.staff.p.get(id, {}); var r1 := rng.randf(); var r2 := rng.randf()
	var p: float = SLIPS[h] * lerpf(1.25, 0.7, float(x.get("skill", 0.5))) * (1.3 if float(x.get("tired", 0.0)) > 75.0 else 1.0); var may: bool = tally.wrong + 1 <= float(WRONG_FIRST.get(b.level, 0.25)) * (tally.first + 1)
	var l := hearsay(i); var e := ["", "", ""]; if may and r1 < p and h != "seen" and not b.lesson.on and not l.is_empty(): e = l[int(r2 * l.size()) % l.size()]
	tally.first += 1; tally.wrong += int(e[0] != ""); if e[0] != "": used["%s|%s" % [i.kind, e[1]]] = true
	words0[k] = {"who": id, "how": h, "wrong": e[0], "say": e[1], "fix": e[2], "where": e[3] if e.size() > 3 else "", "place": e[4] if e.size() > 4 else "", "t": b.time, "fixed": e[0] == ""}; return words0[k]
## The wrong first words that fit this one and that nobody has used tonight, with the names of this evening in them
func hearsay(i: Dictionary) -> Array:
	var r: Dictionary = i.get("ref", {}); var deadly: bool = BossWho.family(i.kind) in BossLines.DEADLY or i.get("large", false); var o := []
	var w := {"rw": str(r.get("end", "")) if str(r.get("end", "")) != "" else BossWorld.rw(str(r.get("pair", ""))), "stand": str(r.get("stand", "")), "cs": str(r.get("callsign", ""))}
	for e: Array in BossHearsay.W.get(i.kind, []):
		if deadly and e[0] != "where": continue
		if w.keys().any(func(q: String) -> bool: return w[q] == "" and ("{%s}" % q) in str(e[1]) + str(e[2])): continue
		var q := e.duplicate(); q[1] = BossBrain.up(str(e[1]).format(w)); q[2] = str(e[2]).format(w); if not used.has("%s|%s" % [i.kind, q[1]]): o.append(q)
	return o
## The two openings of boss/incidents.gd (_first, _there). What the one who reports it says: the plain truth if he stands there, else now and then a word that is not quite right. A story of boss/ops/ and a false alarm keep their own words
func first(i: Dictionary, who: String, text: String) -> String:
	if b.mute or i.bogus or i.large or i._k.src == "plane" or not b.staff.p.has(who): return text
	var n := senses(who, i); if n.is_empty(): learned(who, i, "told", 1)
	else: learned(who, i, n.how, n.depth, n.by)
	if knows(who, i).by == "seen": return text
	var f := first_word(i, who, "window" if knows(who, i).by == "window" else ""); if f.fixed: return _from_afar(i, text)
	_astray(i, f); return f.say
## "Down here", "I can smell it" says only who is there. Who has it from a panel or by phone says that (BossHearsay.AFAR), each of them once
func _from_afar(i: Dictionary, text: String) -> String:
	for t: String in BossHearsay.AFAR.get(i.kind, []): if not used.has("%s|%s" % [i.kind, t]): used["%s|%s" % [i.kind, t]] = true; return t
	return text
## It has got worse, and whoever says so has it right now. Gives the wrong first word that this puts right, "" when there is none. That it is more work than they thought he still finds out when he gets there
func grown(i: Dictionary) -> String:
	var f: Dictionary = words0.get(key(i), {"fixed": true}); if f.fixed or f.wrong == "where" and i.stage < 2: return ""
	_home(i); f.fixed = true; f.t_fixed = b.time; f.by = "grown"; f.owes = BossHearsay.WORK[f.wrong] > 1.0; return f.say
## Somebody has got there. true: it was not what had been said, and he has said so
func there(i: Dictionary, t: Dictionary) -> bool:
	if not b.staff.p.has(t.who): return false
	learned(t.who, i, "seen", 1); var f: Dictionary = words0.get(key(i), {"fixed": true})
	if f.fixed:
		if f.get("owes", false): f.owes = false; t.left *= BossHearsay.WORK[f.wrong]; t.work = maxf(t.work, t.left); i.snagged = true
		return false
	_put_right(i, t.who, t); return true
## It is looked for where it was said to be. The true place waits in _real, and nobody but this file knows it
func _astray(i: Dictionary, f: Dictionary) -> void:
	if f.where == "": return
	i._real = {"place": i.place, "where": i.where}; i.where = f.where; if f.place != "": i.place = f.place
	i.pos = b.place_pos(i.place)
## Was the wrong word really spoken? Only then the right one is worth a voice, too
func _heard(_who: String, text: String, _how: String) -> void: for f: Dictionary in words0.values(): if f.say == text: f.heard = true
## Beside the usual words (boss/lines.gd) there is one more sentence for a small job, and no second one
func may_say(i: Dictionary) -> bool:
	if not b.lines.small(i): return true
	if i._x.has("extra"): return false
	i._x.extra = true; return true
## What was ordered from the desk shows what it really is: he only writes it down. Whoever goes there finds out about the work
func shown(i: Dictionary) -> void:
	var f: Dictionary = words0.get(key(i), {"fixed": true}); if f.fixed: return
	_home(i); f.fixed = true; f.t_fixed = b.time; f.by = "order"; f.owes = BossHearsay.WORK[f.wrong] > 1.0; i.told.text = f.fix; b.book.fact(BossClerk.key(i), f.fix, i.told.who, "told", "reported", _fact(i, f.say)); b.touch("incidents")
func _fact(i: Dictionary, text: String) -> int:
	var o := 0; for q: Dictionary in b.book.facts(BossClerk.key(i)): if q.text == text and q.sure != "wrong": o = q.id
	return o
## It is over and nobody has been there: at least the place is written down right
func ended(i: Dictionary) -> void: if i.has("_real"): shown(i); _home(i)
## From now on it is where it really is
func _home(i: Dictionary) -> void: if i.has("_real"): i.place = i._real.place; i.where = i._real.where; i.pos = b.place_pos(i.place); i.erase("_real")
func _put_right(i: Dictionary, id: String, t := {}) -> void:
	var f: Dictionary = words0[key(i)]; f.fixed = true; f.t_fixed = b.time; f.by = id; var x: float = BossHearsay.WORK[f.wrong]; var same := false
	if i.has("_real"): same = i.place == i._real.place; _home(i)
	if not t.is_empty(): t.left = maxf(15.0, t.left * x + (40.0 if same else 0.0)); t.work = maxf(t.work, t.left); if x > 1.0: i.snagged = true      # once is enough
	i.told.text = f.fix; i.sure = true; b.book.fact(BossClerk.key(i), f.fix, id, "seen", "confirmed", _fact(i, f.say)); b.incidents._tell(i, id, f.fix); b.touch("incidents")
	if f.wrong in BossHearsay.LOUD and f.get("heard", false) and not i.quiet and may_say(i): b.say(id, f.fix, "radio")
## After a pause: what was said wrong and not put right yet is still what everybody believes
func again(i: Dictionary) -> void:
	var f: Dictionary = words0.get(key(i), {}); if f.is_empty() or f.fixed or i.stage > 0: return
	i.told.text = f.say; i.sure = false; _astray(i, f)
## What he says about it with what he knows. {text, how, depth, sure}. Who knows nothing says so, and who might know
func report(id: String, i: Dictionary) -> Dictionary:
	var n := knows(id, i); if not n.is_empty() and b.incidents.hidden(i): return {"text": b.incidents.found.says(i.id, i.stage), "how": n.how, "depth": n.depth, "sure": n.sure}
	if n.is_empty(): return {"text": say(id, "unknown", i, {"other": best_known(i, id)}), "how": "", "depth": -1, "sure": false}
	var act: String = {"seen": "why" if n.depth >= 2 and str(i.get("cause", "")) != "" else "seen"}.get(n.by, n.by); return {"text": say(id, act, i, {"other": n.from, "why": str(i.cause) if n.depth >= 2 else ""}), "how": n.how, "depth": n.depth, "sure": n.sure}
func best_known(i: Dictionary, but := "") -> String:
	var best := ""; for id: String in know: if id != but and b.staff.p.has(id) and depth(id, i) > (depth(best, i) if best != "" else -1): best = id
	return best

# ------------------------------------------------------------------ how good the work is
## How much he is at home in it: 0 to 1
func skill(id: String, fam: String) -> float: return clampf(BossWho.knows(id, fam) + float(practice.get(id + "|" + fam, 0.0)), 0.0, 0.98)
## How well he does it tonight: what he knows, less for tired eyes, a bad evening and somebody who hurries him, more with the right one beside him
func fit(id: String, kind: String, ctx := {}) -> float:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty(): return 0.0
	var v := 0.75 * skill(id, BossWho.family(kind)) + 0.25 * float(x.skill) - 0.35 * clampf((float(x.tired) - 30.0) / 70.0, 0.0, 1.0) - 0.12 * clampf((45.0 - float(x.mood)) / 45.0, 0.0, 1.0)
	if ctx.get("hurried", false): v -= 0.18
	if ctx.get("helper", "") != "": v += 0.10 + 0.6 * (float(BossWho.pair(id, ctx.helper).side) - 0.62)
	return clampf(v, 0.0, 1.0)
## The chance that there is more work than he thought. On average it is what boss/brain.gd calls "snag"; it only falls on other people than before
func more_work(f: float) -> float: return clampf(float(b.lv.snag) * lerpf(3.0, 0.5, clampf(f / 0.8, 0.0, 1.0)), 0.0, 0.6)
## The end of a repair: {result "clean" "holds" "wrong" "broke", admits, text, fit}. r1 and r2 are the dice, 0 to 1, from whoever asks
##   holds: it comes back later, as after a quick order     wrong: it was something else, he starts again     broke: one small new matter in the same system
func finish(id: String, kind: String, ctx: Dictionary, r1: float, r2: float) -> Dictionary:
	var fam := BossWho.family(kind); var f := fit(id, kind, ctx); var res := "clean"
	if fam in BossWho.MENDED and not b.lesson.on:
		var bad := more_work(f); var q := clampf(f / 0.8, 0.0, 1.0); var holds := lerpf(0.60, 0.74, q); var broke := lerpf(0.06, 0.0, q)
		if r1 < bad: var s := r1 / bad; res = "holds" if s < holds else ("broke" if s > 1.0 - broke else "wrong")
		practice[id + "|" + fam] = minf(0.1, float(practice.get(id + "|" + fam, 0.0)) + 0.008)
	var honest := clampf(0.35 + 0.85 * BossWho.trait_of(id, "open") - 0.5 * BossWho.trait_of(id, "proud"), 0.05, 0.97); var admits: bool = res in ["clean", "wrong", "broke"] or r2 < honest
	var act := res if admits else "hides"; if res == "clean" and BossWho.trait_of(id, "proud") < 0.2 and f < 0.55: act = "unsure"
	remember(id, {"what": "did", "kind": kind, "end": res, "hurried": ctx.get("hurried", false)}); return {"result": res, "admits": admits, "text": say(id, act, {"kind": kind}, {"other": _expert(fam, id)}), "fit": f}
## s he says for a job of `s` s. Who is bold and does not know it well promises too much, who is thorough says a little more than it takes. The same person says the same about the same job
func guess(id: String, i: Dictionary) -> float:
	var r := float(hash(id + key(i)) % 1000) / 1000.0; return clampf(1.0 - 0.5 * (BossWho.trait_of(id, "bold") - 0.55) + 0.35 * (BossWho.trait_of(id, "thorough") - 0.6) - 0.35 * (0.75 - skill(id, BossWho.family(i.kind))) + 0.3 * (r - 0.5), 0.7, 1.3)
## How fast he is at this kind of work, beside what boss/staff.gd says about him in general: 1.06 for somebody who does it every day, 1.0 in the middle of those who usually go
func pace(id: String, kind: String) -> float: return lerpf(0.83, 1.06, skill(id, BossWho.family(kind)))
func _expert(fam: String, but: String) -> String:
	var best := ""; for id: String in BossWho.KNOWS: if id != but and b.staff.p.has(id) and not b.staff.p[id].state in ["away", "aside"] and skill(id, fam) > maxf(0.6, skill(best, fam) if best != "" else 0.0): best = id
	return best

# ------------------------------------------------------------------ what he remembers
## what: "did" "hurried" "refused" (a break) "praised" "room" (you listened) "right" (he was) "boss" (you were) "waiting" "promised"
func remember(id: String, ep: Dictionary) -> void:
	var l: Array = mem.get_or_add(id, []); var e := {"t": b.time, "what": "", "kind": "", "place": "", "with": "", "end": ""}; e.merge(ep, true); l.append(e); if l.size() > EPISODES: l.pop_front()
func episodes(id: String, what := "") -> Array: return mem.get(id, []).filter(func(e: Dictionary) -> bool: return what == "" or e.what == what)
## Something that fits what is going on now, instead of the usual sentence, or "". about: {kind, act}: act "ordered" "hurry" "break" "thanks"
func recall(id: String, about: Dictionary) -> String:
	if b.time - float(_back.get(id, -9e9)) < RECALL_S or b.time - _back_t < BACK_S: return ""
	var kind: String = about.get("kind", ""); var act: String = about.get("act", ""); var t := ""; var same := episodes(id, "did").filter(func(e: Dictionary) -> bool: return e.kind == kind and kind != "")
	var hurt := episodes(id).filter(func(e: Dictionary) -> bool: return e.what == "did" and e.get("hurried", false) and e.end != "clean"); var no := episodes(id, "refused"); var room := episodes(id, "room").filter(func(e: Dictionary) -> bool: return e.end == "good")
	if act == "hurry" and not hurt.is_empty(): t = say(id, "r_hurried", {})
	elif act == "break" and not no.is_empty(): t = say(id, "r_refused", {}, {"ago": BossBrain.span(b.time - no[-1].t)})
	elif act == "ordered" and not same.is_empty() and b.time - same[-1].t > 90.0: t = say(id, "r_same", {"kind": kind}, {"n": BossTalk._n(same.size() + 1), "ago": BossBrain.span(b.time - same[-1].t)})
	elif act == "ordered" and not room.is_empty(): t = say(id, "r_room", {})
	elif act == "thanks" and not episodes(id, "praised").is_empty(): t = say(id, "r_praised", {})
	if t != "": _back[id] = b.time; _back_t = b.time
	return t
## You have said that you would. From now on it has a time
func promise(id: String, what: String, s: float) -> void: given.append({"who": id, "what": what, "t": b.time, "due": b.time + s, "state": "open"}); if given.size() > 40: given.pop_front()
func keep(id: String, what: String) -> bool:
	for g: Dictionary in given: if g.who == id and g.what == what and g.state == "open": g.state = "kept"; remember(id, {"what": "promised", "kind": what, "end": "kept"}); _out(id, "p_kept", {}, {}, 3.0); return true
	return false
## Is there something you have promised him, and is there still time?
func waits(id: String, what: String) -> bool: return given.any(func(g: Dictionary) -> bool: return g.who == id and g.what == what and g.state == "open")
## What he says about a promise that has not been kept, once: instead of asking as if nothing had been. "" when there is none
func owed(id: String, what: String) -> String:
	for g: Dictionary in given: if g.who == id and g.what == what and g.state == "broken" and not g.get("told", false): g.told = true; return say(id, "p_broken", {}, {"ago": BossBrain.span(b.time - g.t)})
	return ""
## Three things each, always with how they ended, for the next evening
func carry() -> Dictionary:
	var o := {}; for id: String in mem: o[id] = mem[id].filter(func(e: Dictionary) -> bool: return e.end != "").slice(-3)
	return o

# ------------------------------------------------------------------ he sees it differently
## What he has against this order and what he would do instead, or {}. It is his opinion: he is wrong as often as he does not know his way around in it, and nobody says which it is.
## `right` is for whoever plays the evening, never for a screen
func objection(i: Dictionary, order: String, id: String, r1: float, r2: float) -> Dictionary:
	var k := "%s|%s|%s" % [key(i), id, order]; var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or i.large or b.lesson.on or _asked.has(k) or b.time - _last < OBJECT_S: return {}
	_asked[k] = b.time; var sees: bool = r1 < skill(id, BossWho.family(i.kind)); if r2 > 0.35 + 0.6 * BossWho.trait_of(id, "open"): return {}
	var l := _reasons(i, order, id).filter(func(o: Dictionary) -> bool: return o.so == sees); if l.is_empty(): return {}
	var o: Dictionary = l[0]; _last = b.time; o.merge({"who": id, "inc": key(i), "order": order, "right": sees, "kind": i.kind}); o.text = say(id, "o_" + o.reason, i, {"other": o.other, "way": str(o.instead.label), "cost": BossBrain.span(o.cost_s) if o.cost_s > 0.0 else ""}); return o if o.text != "" else {}
## Everything somebody like him could bring forward. so: that is how it is; else it only looks like that to him
func _reasons(i: Dictionary, order: String, id: String) -> Array:
	var o := []; var x: Dictionary = b.staff.p[id]; var way := {}; for w: Dictionary in i._ways: if w.id == order: way = w
	var fam := BossWho.family(i.kind); var nd: Dictionary = i._needs[0] if not i._needs.is_empty() else {}; var add := func(reason: String, so: bool, to: String, label: String, cost: float, other := "") -> void: o.append({"reason": reason, "so": so, "instead": {"order": to, "label": label}, "cost_s": cost, "other": other})
	if way.get("debt", "") != "" and not nd.is_empty() and BossWho.trait_of(id, "thorough") >= 0.5 and b.staff.able(nd.role).has(id) and not b.staff.busy(id): add.call("patch", b.upkeep.condition(str(way.debt)) < 45.0, "send:" + id, str(nd.text), b.staff.eta(id, i.place) + float(nd.left) / maxf(0.3, b.staff.speed(id)))
	if way.is_empty() and order == "send:" + id:
		var better := ""; for q: String in b.staff.p: if q != id and not b.staff.busy(q) and not nd.is_empty() and b.staff.able(nd.role).has(q) and skill(q, fam) > (skill(better, fam) if better != "" else 0.0): better = q
		if better != "" and x.tired > 78.0 and b.staff.p[better].tired < 55.0: add.call("tired", true, "send:" + better, "", b.staff.eta(better, i.place), better)
		if better != "" and skill(better, fam) > skill(id, fam) + 0.2: add.call("foreign", true, "send:" + better, "", b.staff.eta(better, i.place), better)
		elif better != "" and BossWho.trait_of(id, "proud") < 0.35: add.call("foreign", false, "send:" + better, "", b.staff.eta(better, i.place), better)
		if BossWorld.level(i.place) == 99 and b.ramp.stopped() != "": add.call("storm", true, "", "Wait until it has passed", 300.0)
		if str(i.place).begins_with("runway:") and i.ref.pair != "" and not Sim.closed_runways.has(i.ref.pair) and i._ways.any(func(w: Dictionary) -> bool: return w.id == "close:rwy"): add.call("open", Sim.wx.vis_sm < 3.0 or i.stage >= 2, "close:rwy", "Close the runway", 0.0)
		if BossWho.trait_of(id, "thorough") <= 0.5: for w: Dictionary in i._ways: if w.get("debt", "") != "" and not i._used.has(w.id): add.call("slow", b.upkeep.condition(str(w.debt)) >= 45.0, w.id, str(w.label), 0.0); break
	return o
## "Ask the other one": he thinks about it for a moment, and he can be wrong as well. {who, agrees, text, s} or {}
func ask_other(ob: Dictionary, r: float) -> Dictionary:
	var fam := BossWho.family(ob.kind); var q := _expert(fam, ob.who); if q == "": return {}
	var agrees: bool = (r < skill(q, fam)) == ob.right; return {"who": q, "agrees": agrees, "text": say(q, "o_agree" if agrees else "o_against", {"kind": ob.kind}, {"other": ob.who}), "s": lerpf(15.0, 30.0, r)}
func answered(ob: Dictionary, what: String) -> void:
	_open[ob.inc] = {"who": ob.who, "what": what, "right": ob.right, "kind": ob.kind, "reason": ob.get("reason", ""), "t": b.time}; if what == "his": remember(ob.who, {"what": "room", "kind": ob.kind})
## It has ended, well or not. Then the one who was right may say so, once
func closed(i: Dictionary, good: bool) -> Dictionary:
	var v: Dictionary = _open.get(key(i), {}); return {} if v.is_empty() or v.get("reason", "") == "patch" else turned_out(i, good)      # whether a patch was good enough is known when it comes back, or does not
## The same thing is back, and he had said that it would be: {who, text} or {}
func back(old: Dictionary) -> Dictionary: return turned_out(old, false, "r_back")
func turned_out(i: Dictionary, good: bool, bad := "r_right") -> Dictionary:
	var v: Dictionary = _open.get(key(i), {}); if v.is_empty(): return {}
	_open.erase(key(i)); var who: String = v.who
	if v.what == "do" and good: remember(who, {"what": "boss", "kind": v.kind, "end": "good"}); return _out(who, "r_boss", i, {}, 2.0)
	if v.what == "do": remember(who, {"what": "right", "kind": v.kind, "end": "bad"}); return _out(who, bad, i, {}, -1.0)
	for e: Dictionary in mem.get(who, []): if e.what == "room" and e.kind == v.kind and e.end == "": e.end = "good" if good else "bad"
	return {}

# ------------------------------------------------------------------ words and time
## His own words for it (boss/minds/phrases.gd, MIND), chosen by boss/lines.gd
func say(id: String, act: String, i: Dictionary, o := {}) -> String:
	var d := {"who": id, "inc": i, "thing": BossWho.thing(str(i.get("kind", "")))}; if b.staff.p.has(id): d.here = b.w.spot(b.staff.p[id].place)
	if i.has("id") and b.incidents.hidden(i): d.thing = b.incidents.found.thing(i.id)
	if i.has("place"): d.at = b.w.spot(str(o.get("place", i.place)))
	for k: String in o: if o[k] is String and k != "place" and o[k] != "": d[k] = b.staff.the(o[k]) if k == "other" else o[k]
	var l: Dictionary = BossPhrases.MIND.get(act, {}); return b.lines._choose([l.get(BossWho.key(id), []), l.get("", [])], d)
func _out(id: String, act: String, i: Dictionary, o: Dictionary, bond: float) -> Dictionary:
	var e := {"t": b.time, "who": id, "act": act, "text": say(id, act, i, o), "inc": key(i) if i.has("t0") else "", "bond": bond}; if b.staff.p.has(id): b.staff.p[id].bond = clampf(b.staff.p[id].bond + bond, 0.0, 100.0)
	out.append(e); if out.size() > 40: out.pop_front()
	return e
func tick(dt: float) -> void:
	_step += dt; if _step < 2.0: return
	_step = 0.0; var there := {}
	for i: Dictionary in b.incidents.list:
		var fam := BossWho.family(i.kind); var k := key(i)
		for id: String in b.staff.p:
			var s := senses(id, i); var a := id + "|" + k; if s.is_empty(): _at.erase(a); continue
			if s.by != "seen": learned(id, i, s.how, s.depth, s.by); continue
			var t: float = b.time - float(_at.get_or_add(a, b.time)); var q := skill(id, fam); learned(id, i, "seen", 3 if t > 2.0 * LOOK and q >= 0.6 else (2 if t > LOOK and q >= 0.4 else 1), "seen")
			if t > LOOK and not words0.get(key(i), {"fixed": true}).fixed: _put_right(i, id)      # he has come for something else and sees it
			if t > LOOK and q >= 0.4: _why(i, id)
	# who stands beside somebody for a while hears the news
	if gossip: for id: String in b.staff.p: var x: Dictionary = b.staff.p[id]; if x.state != "way" and not x.state in ["away", "aside"]: there.get_or_add(str(x.place).replace("beside:", "desk:"), []).append(id)
	for p: String in there:
		for n: String in there[p]: for m: String in there[p]:
			if n >= m: continue
			var w := n + "|" + m; if b.time - float(_met.get_or_add(w, b.time)) < 30.0 / float(BossWho.pair(n, m).tell): continue
			for i: Dictionary in b.incidents.list: for q: Array in [[n, m], [m, n]]: if b.time - float(knows(q[0], i).get("t", b.time)) > 12.0: tell(q[0], q[1], i)      # one has to get round to it
	for w: String in _met.keys(): if b.staff.p.has(w.get_slice("|", 0)) and b.staff.p.has(w.get_slice("|", 1)) and str(b.staff.p[w.get_slice("|", 0)].place).trim_prefix("beside:").trim_prefix("desk:") != str(b.staff.p[w.get_slice("|", 1)].place).trim_prefix("beside:").trim_prefix("desk:"): _met.erase(w)
	for g: Dictionary in given: if g.state == "open" and b.time > g.due: g.state = "broken"; remember(g.who, {"what": "promised", "kind": g.what, "end": "broken"}); if b.staff.p.has(g.who): b.staff.p[g.who].bond = maxf(0.0, b.staff.p[g.who].bond - 4.0)      # he says it when he comes to you (owed)
	for k: String in _open.keys(): if b.time - _open[k].t > 1800.0: _open.erase(k)
	for id: String in know: for k: String in know[id].keys(): if b.time - know[id][k].t > 3600.0: know[id].erase(k)
## Whoever works on it and knows his way around finds out why. It is written down as what he has seen, and nobody calls about it
func _why(i: Dictionary, id: String) -> void:
	if i.bogus or i.large or i._k.src == "plane" or i.cause == "" or i._x.has("why") or i._k.has("op") or not i.tasks.any(func(t: Dictionary) -> bool: return t.who == id and t.state == "working"): return
	i._x.why = true; b.book.fact(BossClerk.key(i), "The cause: %s." % BossBrain.low(str(i.cause)).trim_suffix("."), id, "seen", "confirmed")

# ------------------------------------------------------------------ on paper
const SAVED := ["know", "mem", "given", "words0", "tally", "practice", "_at", "_met", "_back", "_open", "_asked", "used", "_last", "_back_t"]
func save() -> Dictionary:
	var d := {"dice": str(rng.state)}; for n: String in SAVED: var v: Variant = get(n); d[n] = v.duplicate(true) if v is Dictionary or v is Array else v
	return d
## shift: hours nobody was there, in s. The same people, but nobody stands anywhere any more
func lay(d: Variant, _shift := 0.0) -> void:
	if not d is Dictionary: return
	if d.has("dice"): rng.state = str(d.dice).to_int()
	for n: String in SAVED: set(n, Keep.fit(get(n), d.get(n)))
	for id: String in know: for k: String in know[id]: know[id][k].depth = int(know[id][k].depth)
	tally = {"first": int(tally.get("first", 0)), "wrong": int(tally.get("wrong", 0))}; if _shift > 0.0: _at.clear(); _met.clear(); given = given.filter(func(g: Dictionary) -> bool: return g.state != "open")
