class_name BossRequestKind
extends RefCounted
## One kind of request: when it can happen, who asks, what they say and leave out, what one can answer, how one of your own people sees to it, and what they do when nobody keeps it.
## Everything about one case is plain data in the dictionary r (boss/requests.gd): r.ref the real things it is about, r.x what the kind notes down. A kind itself remembers nothing.
## An answer is {label, note, terms, say}: terms as in boss/requests/promise.gd, note says what it costs or what it leaves open, never which one is good. terms.due: b.time until when it has to be done.

var b: BossBrain
var q: BossRequests
var id := ""
var small := true                        ## not while something large is going on
var weight := 1.0
var urgent := false                      ## an emergency: may ring while somebody else does
var plane := false                       ## about one plane: the next one may come sooner, it is another plane
var easy := false                        ## may be the first one of the first evening
var fig := "people"                      ## the figure it touches
var points := 0.6                        ## at most, when it is kept
var desk := false                        ## somebody of your own who comes to your desk

func _init(brain: BossBrain, all: BossRequests) -> void: b = brain; q = all
## Where this flight stands or will stand, as everybody says it: "gate 12", "stand 53". An airline always names the flight and its gate
func at(cs: String, stand := "") -> String: var a: Aircraft = Sim.find(cs); return BossPromise.spot(a.stand if a != null and a.stand != "" else stand)

## A real case now: {party, who, ref, by, x}, or {}
func find() -> Dictionary: return {}
## It is being asked: what has to be there for it (a plane that is on its way)
func begin(_r: Dictionary) -> void: pass
func about(_r: Dictionary) -> String: return ""
## The thing itself, as one says it in the middle of a sentence: "SKL204", "the south line"
func thing(r: Dictionary) -> String: return str(r.ref.get("cs", "")) if str(r.ref.get("cs", "")) != "" else about(r)
## What they say first, in several forms. The last word of a sentence is never a number the caller is sure about when he is not
func opening(_r: Dictionary) -> Array: return [""]
## [[id, what you ask, true when the answer is something they left out], ...]
func asks(_r: Dictionary) -> Array: return []
func reply(_r: Dictionary, _ask: String) -> String: return ""
func yes(_r: Dictionary) -> Dictionary: return {}
func buts(_r: Dictionary) -> Array: return []
## Who of Tomas, Grace and Bea could take it
func hands(_r: Dictionary) -> Array: return []
## Their last sentence after a no
func after_no(_r: Dictionary) -> Array: return ["All right."]
## You have said yes: somebody may have an opinion about that
func on_yes(_r: Dictionary) -> void: pass
func on_no(_r: Dictionary) -> void: pass
## You take your yes back, and the other side is in the middle of it: what they say, and they clear up behind them (soon). "" when they have not begun yet
func called_off(_r: Dictionary) -> String: return ""
## It can't be done any more, because it has gone or somebody has done it: what they say then. "" as long as a yes still means something. Asked while it rings, while you talk and when you ring back
func too_late(_r: Dictionary) -> String: return ""
## One of your people sees to it, with the same orders you would give. False: he does not see how
func act(_r: Dictionary, _who: String) -> bool: return false
## Once a second while it is agreed: what the other side does by itself
func step(_r: Dictionary, _dt: float) -> void: pass
## An evening was laid out again in the middle of it: what the other side had begun goes on
func again(_r: Dictionary) -> void: pass
## Half the time has gone and nothing has happened
func nudge(_r: Dictionary) -> Array: return ["I don't want to push. Is it coming?"]
func thanks(_r: Dictionary) -> Array: return ["Thank you."]
## It was kept, or kept late: what stays of it in the airport
func on_kept(_r: Dictionary) -> void: pass
## Something they do later by themselves (BossRequests.soon)
func happens(_r: Dictionary, _what: String) -> void: pass
func late(r: Dictionary) -> Array: return ["It took a while with %s, but thank you." % thing(r)]
## Nobody has kept it: what they do now, by themselves. Returns what they say
func alone(_r: Dictionary) -> String: return ""
## What the promise says in the book and on the page "Agreed", short
func words(r: Dictionary, t: Dictionary) -> String: return str(t.get("text", about(r)))

# ------------------------------------------------------------------ words all kinds use
func call_(v: Dictionary) -> String: return v.callsign if v.ac_id != 0 else "the %s" % v.type
func people(n: int) -> String: return "%s people" % (BossPanel.number(n) if n < 10 else str(n))
func min_(s: float) -> String: return BossBrain.span(s)
func clock(t: float) -> String: return b.clock(t)
## b.time of a moment of the simulation
func bt(t: float) -> float: return b.time + t - Sim.time
func some(l: Array) -> Variant: return l[b.rng.randi() % l.size()] if not l.is_empty() else null
## Its plane does not stand at its gate any more
func rolls(r: Dictionary) -> bool: var a: Aircraft = Sim.find(r.ref.cs); return a == null or a.phase != Aircraft.Phase.PARKED
## The plane they mean has come: where it stands now, "" = it is on its way
func stands(r: Dictionary) -> String: var v := BossPromise.visit(b, r.ref); return BossPromise.spot(v.stand) if not v.is_empty() and v.state == "here" else ""
func key_of(cs: String) -> String: var a: Aircraft = Sim.find(cs); return "ac%d" % a.id if a != null else ""
## Parked, has not called for its clearance yet, nothing wrong with it
func can_wait(v: Dictionary) -> Aircraft:
	if v.kind != "departure" or v.state != "here" or v.ac_id == 0: return null
	var a: Aircraft = Sim.by_id(v.ac_id); return a if a != null and a.phase == Aircraft.Phase.PARKED and a.request == &"" and not a.has_clearance and a.emergency == "" else null
