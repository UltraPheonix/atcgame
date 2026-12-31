class_name BossMinds
extends RefCounted
## What goes on in the heads of the people of the airport: what somebody can know from where he stands, how good his work is on this machine, what he remembers of the evening, and what he has against an order.
## Plain data and no effect of its own: it reads the evening, and leaves what somebody would say in `out`. Not switched on in the game yet (BOSS_MANAGER.md, slices 3 and 6); tests/boss_minds_test.gd plays with it.
##
##   learned(id, i, how, depth)      he has seen it, has it on a panel, heard it, was told.     knows(id, i)  {t, how, by, depth, sure, from}
##   teller(i)                       who can notice it first, and how     first_word(i, id)  is his first word right?     report(id, i)  what he says with what he knows
##   first(i, who, text)  there(i, task)      what boss/incidents.gd asks for, once somebody sets incidents.minds
##   finish(id, kind, ctx, r1, r2)   how good the work is, and whether he admits it. ctx: {hurried, helper}
##   remember(id, ep)  recall(id, about)      promise(id, what, s)  keep(id, what)      turned_out(i, good)  who was right
##   objection(i, order, id, r1, r2)          {reason, text, instead, cost_s, other} or {}      ask_other(ob, r)      answered(ob, "do" "his" "other")
##
## depth: 0 something is wrong there, 1 what it is, 2 why, 3 how long it takes.      how, as in the book (boss/book.gd): "seen" "gauge" "heard" "told"

const LOOK := 24.0                       ## s on the spot until he knows why (a stranger to it never does), and twice that until he can say how long
const EPISODES := 12
const RECALL_S := 600.0                  ## s: nobody lives in the past
const OBJECT_S := 75.0                   ## s between two objections, whoever has them
const WRONG_FIRST := {"easy": 0.10}      ## share of first words that may be wrong; 0.25 where nothing is said here
const SLIPS := {"seen": 0.10, "gauge": 0.10, "heard": 0.35, "told": 0.25, "stranger": 0.5}

var b: BossBrain
var rng := RandomNumberGenerator.new()
var know := {}                           ## person -> {incident key -> what he knows}
var mem := {}                            ## person -> [{t, what, kind, place, with, end}], oldest first
var given: Array = []                    ## promises to somebody: [{who, what, t, due, state "open" "kept" "broken"}]
var words0 := {}                         ## incident key -> the first word: {who, how, wrong "" "where" "more" "less" "long", place, t, fixed}
var out: Array = []                      ## what somebody would say now: [{t, who, act, text, inc, bond}]
var tally := {"first": 0, "wrong": 0}
var practice := {}                       ## "bea|water" -> what this evening has taught him, up to 0.1
var _at := {}                            ## "person|key" -> since when he stands there
var _met := {}                           ## "one|other" -> since when they are in the same place
var _back := {}                          ## person -> when he looked back last
var _open := {}                          ## incident key -> an objection that has been answered, until one knows who was right
var _asked := {}                         ## "key|person|order" -> he has said what he thinks of it
var _last := -9e9
var _step := 0.0

func _init(brain: BossBrain) -> void: b = brain; rng.seed = hash("minds") + int(b.cfg.get("seed", 1))
func release() -> void: out.clear(); b = null
## The same incident after a pause has another number, but it is the same kind and began at the same moment
static func key(i: Dictionary) -> String: return "%s|%d" % [i.kind, roundi(float(i.t0) * 2.0)]

# ------------------------------------------------------------------ what one can know
## What he can notice of it from where he is now, without anybody telling him: {how, by, depth} or {}
func senses(id: String, i: Dictionary) -> Dictionary:
	var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or x.state in ["away", "aside", "way"]: return {}
	var here: String = x.place; var at: String = i.place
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
## Is the first word right? At most one in four is not, and never about people in danger once somebody is with them
func first_word(i: Dictionary, id: String, how := "") -> Dictionary:
	var k := key(i); if words0.has(k): return words0[k]
	var h: String = how if how != "" else knows(id, i).get("how", "stranger"); var x: Dictionary = b.staff.p.get(id, {}); var r1 := rng.randf(); var r2 := rng.randf()
	var p: float = SLIPS[h] * lerpf(1.25, 0.7, float(x.get("skill", 0.5))) * (1.3 if float(x.get("tired", 0.0)) > 75.0 else 1.0); var may: bool = tally.wrong + 1 <= float(WRONG_FIRST.get(b.level, 0.25)) * (tally.first + 1)
	var deadly: bool = BossWho.family(i.kind) in BossLines.DEADLY or i.large; var other := _beside(i.place); var w := ""
	if may and r1 < p and not (deadly and h == "seen") and not b.lesson.on:
		w = "where" if other != "" and (deadly or r2 < 0.4) else ("" if deadly else ("more" if r2 < 0.62 else ("less" if r2 < 0.84 else "long")))
	tally.first += 1; tally.wrong += int(w != ""); words0[k] = {"who": id, "how": h, "wrong": w, "place": other if w == "where" else i.place, "t": b.time, "fixed": w == ""}; return words0[k]
## The two openings of boss/incidents.gd (_first, _there), for the day this is switched on: what the one who reports it says, and that somebody has arrived. A story of boss/ops/ and a false alarm keep their own words
func first(i: Dictionary, who: String, text: String) -> String:
	var n := senses(who, i); if i.bogus or i.large or i._k.src == "plane" or not b.staff.p.has(who): return text
	if n.is_empty(): learned(who, i, "told", 1)
	else: learned(who, i, n.how, n.depth, n.by)
	first_word(i, who); if knows(who, i).how == "told" or knows(who, i).by == "seen" and words0[key(i)].fixed: return text
	var t: String = report(who, i).text; return t if t != "" else text
func there(i: Dictionary, t: Dictionary) -> bool:
	if b.staff.p.has(t.who): learned(t.who, i, "seen", 1)
	return false                                                                           # what was wrong he puts right a moment later (_correct, in `out`)
## A place one can mix it up with: the next stand, the other end of the runway, a floor up or down
func _beside(place: String) -> String:
	var n := place.get_slice(":", 1)
	if place.begins_with("stand:"): var l: Array = b.w.neighbours(n).filter(func(s: String) -> bool: return s != n); return "stand:" + str(l[0]) if not l.is_empty() else ""
	if place.begins_with("level:") and n.is_valid_int(): return "level:%d" % (int(n) + 1 if int(n) < 11 else int(n) - 1)
	return ""
## What he says about it with what he knows. {text, how, depth, sure}. Who knows nothing says so, and who might know
func report(id: String, i: Dictionary) -> Dictionary:
	var n := knows(id, i); if n.is_empty(): return {"text": say(id, "unknown", i, {"other": best_known(i, id)}), "how": "", "depth": -1, "sure": false}
	var act: String = {"seen": "why" if n.depth >= 2 and str(i.get("cause", "")) != "" else "seen"}.get(n.by, n.by); var f: Dictionary = words0.get(key(i), {}); var place: String = f.place if not f.is_empty() and not f.fixed and n.how != "seen" else i.place
	return {"text": say(id, act, i, {"other": n.from, "why": str(i.cause) if n.depth >= 2 else "", "place": place}), "how": n.how, "depth": n.depth, "sure": n.sure}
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
	if fam in BossWho.MENDED:
		var bad := more_work(f); var q := clampf(f / 0.8, 0.0, 1.0); var holds := lerpf(0.60, 0.74, q); var broke := lerpf(0.06, 0.0, q)
		if r1 < bad: var s := r1 / bad; res = "holds" if s < holds else ("broke" if s > 1.0 - broke else "wrong")
		practice[id + "|" + fam] = minf(0.1, float(practice.get(id + "|" + fam, 0.0)) + 0.008)
	var honest := clampf(0.35 + 0.85 * BossWho.trait_of(id, "open") - 0.5 * BossWho.trait_of(id, "proud"), 0.05, 0.97); var admits: bool = res in ["clean", "wrong", "broke"] or r2 < honest
	var act := res if admits else "hides"; if res == "clean" and BossWho.trait_of(id, "proud") < 0.2 and f < 0.55: act = "unsure"
	remember(id, {"what": "did", "kind": kind, "end": res, "hurried": ctx.get("hurried", false)}); return {"result": res, "admits": admits, "text": say(id, act, {}, {"other": _expert(fam, id)}), "fit": f}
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
	if b.time - float(_back.get(id, -9e9)) < RECALL_S: return ""
	var kind: String = about.get("kind", ""); var act: String = about.get("act", ""); var t := ""; var same := episodes(id, "did").filter(func(e: Dictionary) -> bool: return e.kind == kind and kind != "")
	var hurt := episodes(id).filter(func(e: Dictionary) -> bool: return e.what == "did" and e.get("hurried", false) and e.end != "clean"); var no := episodes(id, "refused"); var room := episodes(id, "room").filter(func(e: Dictionary) -> bool: return e.end == "good")
	if act == "hurry" and not hurt.is_empty(): t = say(id, "r_hurried", {})
	elif act == "break" and not no.is_empty(): t = say(id, "r_refused", {}, {"ago": BossBrain.span(b.time - no[-1].t)})
	elif act == "ordered" and not same.is_empty(): t = say(id, "r_same", {"kind": kind}, {"n": BossTalk._n(same.size() + 1), "ago": BossBrain.span(b.time - same[-1].t)})
	elif act == "ordered" and not room.is_empty(): t = say(id, "r_room", {})
	elif act == "thanks" and not episodes(id, "praised").is_empty(): t = say(id, "r_praised", {})
	if t != "": _back[id] = b.time
	return t
## You have said that you would. From now on it has a time
func promise(id: String, what: String, s: float) -> void: given.append({"who": id, "what": what, "t": b.time, "due": b.time + s, "state": "open"}); if given.size() > 40: given.pop_front()
func keep(id: String, what: String) -> bool:
	for g: Dictionary in given: if g.who == id and g.what == what and g.state == "open": g.state = "kept"; remember(id, {"what": "promised", "kind": what, "end": "kept"}); _out(id, "p_kept", {}, {}, 3.0); return true
	return false
## Three things each, always with how they ended, for the next evening
func carry() -> Dictionary:
	var o := {}; for id: String in mem: o[id] = mem[id].filter(func(e: Dictionary) -> bool: return e.end != "").slice(-3)
	return o

# ------------------------------------------------------------------ he sees it differently
## What he has against this order and what he would do instead, or {}. It is his opinion: he is wrong as often as he does not know his way around in it, and nobody says which it is.
## `right` is for whoever plays the evening, never for a screen
func objection(i: Dictionary, order: String, id: String, r1: float, r2: float) -> Dictionary:
	var k := "%s|%s|%s" % [key(i), id, order]; var x: Dictionary = b.staff.p.get(id, {}); if x.is_empty() or i.large or _asked.has(k) or b.time - _last < OBJECT_S: return {}
	_asked[k] = b.time; var sees: bool = r1 < skill(id, BossWho.family(i.kind)); if r2 > 0.35 + 0.6 * BossWho.trait_of(id, "open"): return {}
	var l := _reasons(i, order, id).filter(func(o: Dictionary) -> bool: return o.so == sees); if l.is_empty(): return {}
	var o: Dictionary = l[0]; _last = b.time; o.merge({"who": id, "inc": key(i), "order": order, "right": sees, "kind": i.kind}); o.text = say(id, "o_" + o.reason, i, {"other": o.other, "way": str(o.instead.label), "cost": BossBrain.span(o.cost_s) if o.cost_s > 0.0 else ""}); return o if o.text != "" else {}
## Everything somebody like him could bring forward. so: that is how it is; else it only looks like that to him
func _reasons(i: Dictionary, order: String, id: String) -> Array:
	var o := []; var x: Dictionary = b.staff.p[id]; var way := {}; for w: Dictionary in i._ways: if w.id == order: way = w
	var fam := BossWho.family(i.kind); var nd: Dictionary = i._needs[0] if not i._needs.is_empty() else {}; var add := func(reason: String, so: bool, to: String, label: String, cost: float, other := "") -> void: o.append({"reason": reason, "so": so, "instead": {"order": to, "label": label}, "cost_s": cost, "other": other})
	if way.get("debt", "") != "" and not nd.is_empty() and BossWho.trait_of(id, "thorough") >= 0.5: add.call("patch", b.upkeep.condition(str(way.debt)) < 45.0, "send:" + id, str(nd.text), float(nd.left) / maxf(0.3, b.staff.speed(id)))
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
	_open[ob.inc] = {"who": ob.who, "what": what, "right": ob.right, "kind": ob.kind, "t": b.time}; if what == "his": remember(ob.who, {"what": "room", "kind": ob.kind})
## It has ended, well or not. Then the one who was right may say so, once
func turned_out(i: Dictionary, good: bool) -> Dictionary:
	var v: Dictionary = _open.get(key(i), {}); if v.is_empty(): return {}
	_open.erase(key(i)); var who: String = v.who
	if v.what == "do" and good: remember(who, {"what": "boss", "kind": v.kind, "end": "good"}); return _out(who, "r_boss", i, {}, 2.0)
	if v.what == "do": remember(who, {"what": "right", "kind": v.kind, "end": "bad"}); return _out(who, "r_right", i, {}, -1.0)
	for e: Dictionary in mem.get(who, []): if e.what == "room" and e.kind == v.kind and e.end == "": e.end = "good" if good else "bad"
	return {}

# ------------------------------------------------------------------ words and time
## His own words for it (boss/minds/phrases.gd, MIND), chosen by boss/lines.gd
func say(id: String, act: String, i: Dictionary, o := {}) -> String:
	var d := {"who": id, "inc": i, "thing": BossWho.thing(str(i.get("kind", "")))}; if b.staff.p.has(id): d.here = b.w.spot(b.staff.p[id].place)
	if i.has("place"): d.at = b.w.spot(str(o.get("place", i.place)))
	for k: String in o: if o[k] is String and k != "place" and o[k] != "": d[k] = b.staff.the(o[k]) if k == "other" else o[k]
	var l: Dictionary = BossPhrases.MIND.get(act, {}); return b.lines._choose([l.get(BossWho.key(id), []), l.get("", [])], d)
func _out(id: String, act: String, i: Dictionary, o: Dictionary, bond: float) -> Dictionary:
	var e := {"t": b.time, "who": id, "act": act, "text": say(id, act, i, o), "inc": key(i) if i.has("t0") else "", "bond": bond}; out.append(e); if out.size() > 40: out.pop_front()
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
			if t > LOOK: _correct(i, id)
	# who stands beside somebody for a while hears the news
	for id: String in b.staff.p: var x: Dictionary = b.staff.p[id]; if x.state != "way" and not x.state in ["away", "aside"]: there.get_or_add(str(x.place).replace("beside:", "desk:"), []).append(id)
	for p: String in there:
		for n: String in there[p]: for m: String in there[p]:
			if n >= m: continue
			var w := n + "|" + m; if b.time - float(_met.get_or_add(w, b.time)) < 30.0 / float(BossWho.pair(n, m).tell): continue
			for i: Dictionary in b.incidents.list: for q: Array in [[n, m], [m, n]]: if b.time - float(knows(q[0], i).get("t", b.time)) > 12.0: tell(q[0], q[1], i)      # one has to get round to it
	for w: String in _met.keys(): if b.staff.p.has(w.get_slice("|", 0)) and b.staff.p.has(w.get_slice("|", 1)) and str(b.staff.p[w.get_slice("|", 0)].place).trim_prefix("beside:").trim_prefix("desk:") != str(b.staff.p[w.get_slice("|", 1)].place).trim_prefix("beside:").trim_prefix("desk:"): _met.erase(w)
	for g: Dictionary in given: if g.state == "open" and b.time > g.due: g.state = "broken"; remember(g.who, {"what": "promised", "kind": g.what, "end": "broken"}); _out(g.who, "p_broken", {}, {"ago": BossBrain.span(b.time - g.t)}, -4.0)
	for id: String in know: for k: String in know[id].keys(): if b.time - know[id][k].t > 3600.0: know[id].erase(k)
## Whoever stands there puts the first word right
func _correct(i: Dictionary, id: String) -> void:
	var f: Dictionary = words0.get(key(i), {}); if f.is_empty() or f.fixed: return
	f.fixed = true; f.t_fixed = b.time; f.by = id; _out(id, {"where": "fix_where", "more": "fix_less", "less": "fix_bad", "long": "fix_long"}[f.wrong], i, {"cost": BossBrain.span(float(i._needs[0].left) if not i._needs.is_empty() else 300.0)}, 0.0)

# ------------------------------------------------------------------ on paper
const SAVED := ["know", "mem", "given", "words0", "tally", "practice", "_at", "_met", "_back", "_open", "_asked"]
func save() -> Dictionary:
	var d := {"dice": str(rng.state)}; for n: String in SAVED: d[n] = get(n).duplicate(true)
	return d
## shift: hours nobody was there, in s. The same people, but nobody stands anywhere any more
func lay(d: Variant, _shift := 0.0) -> void:
	if not d is Dictionary: return
	if d.has("dice"): rng.state = str(d.dice).to_int()
	for n: String in SAVED: set(n, Keep.fit(get(n), d.get(n)))
	for id: String in know: for k: String in know[id]: know[id][k].depth = int(know[id][k].depth)
	tally = {"first": int(tally.get("first", 0)), "wrong": int(tally.get("wrong", 0))}; if _shift > 0.0: _at.clear(); _met.clear()
