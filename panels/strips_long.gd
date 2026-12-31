extends RefCounted
## The planes of a desk on its long glass (panels/work.gd): who calls stands on top in a large row with what it wants and how long it waits, everybody else in one line below.
## Which group a plane belongs to and in what order stays with strips_logic.gd; here is only what is different on 470 pixels.

const CALL_H := 84.0
const LINE_H := 46.0
const NEXT := 4                  ## so many of those who will come to this desk later, the others behind a line to touch
const Page := preload("res://panels/command_page.gd")

static func bays(pos: StringName) -> Array:
	var l := StripLogic.bays(pos)
	for b in l: if b.has("pair"): b.name = ("Landing and taking off, " if b.lands and b.starts else "Landing on " if b.lands else "Taking off from " if b.starts else "Runway ") + b.rwy
	l.insert(1, {"id": "calls", "name": "Waiting for you"}); return l

## Everybody who waits for an answer of this desk, and a crew in trouble that talks to it: aircraft id -> its entry in brain.due().
static func calling(pos: StringName) -> Dictionary:
	var b := UiKit.composer(); var out := {}
	if b != null: for d in b.due(pos): if d.calling or d.tone == "emergency": out[d.ac.id] = d
	return out

## The words of a headline, for a narrow glass
static func short(t: String) -> String:
	return t.replace("next slot", "free").replace("runway taken", "taken").replace("nobody ready", "").replace("nobody on final", "nobody comes").replace("spacing ", "").trim_prefix("next ") if not t.begins_with("next in") else t

const WORDS := {"Finished here, send it to": "Send it on to", "Has landed, wants to go to": "Landed, wants to go to", "Wants its route to": "Wants its route to"}
static func cells(ac: Aircraft, f: Dictionary, pos: StringName, due: Dictionary, bay: String) -> Array:
	if bay in ["calls", "sos"] and not due.is_empty():
		var w: Array = Page.wants(due); var bad: bool = due.tone == "emergency"; var last := {"cap": "Waits", "val": UiKit.mmss(Sim.time - due.since), "wait": true} if due.calling else {"cap": "", "val": ""}
		return [{"head": true, "w": 166, "val": ac.callsign, "cap": StripLogic.type_name(ac.type)}, {"w": 208, "cap": WORDS.get(w[0], w[0]), "val": w[1], "bad": bad}, last]
	if f.emergency != "": return [{"head": true, "w": 166, "val": ac.callsign, "cap": StripLogic.type_name(ac.type)}, {"cap": f.emergency, "val": f.status, "bad": true}]
	var say := StripLogic.ahead(ac, f, pos) if f.preview else StripLogic.doing(ac, f, pos); if say[0] in ["Now", ""]: say = [say[1], ""]
	return [ac.callsign, str(say[0]).replace("With Departure", "With Approach"), str(say[1]).replace(" mi", " miles"), f.preview]

static func draw(s: FlightStrip, r: Rect2, c: Array, _bay: String) -> void:
	var side := "arr" if s.ac.is_arrival else "dep"; var hot: bool = s._hot or s.dragging
	if c[0] is Dictionary: UiKit.row(s, r, c, {"fit": maxf(r.size.x, 440.0), "side": side, "on": s.selected, "hot": hot}); return
	if s.selected or hot: s.draw_rect(r, UiKit.UP2 if s.selected else UiKit.UP)
	var a := 0.62 if c[3] else 1.0; var x := r.position.x + UiKit.SIDE; var tw := UiKit.width(c[0], 24, true); var vw := UiKit.width(c[2], 22)
	UiKit.label(s, Rect2(x, 0, tw + 2.0, r.size.y), c[0], 24, UiKit.fade(UiKit.ON, a), UiKit.LEFT, true); x = maxf(x + tw + 16.0, 150.0)
	UiKit.label(s, Rect2(x, 0, r.end.x - 24.0 - vw - x, r.size.y), c[1], 20, UiKit.fade(UiKit.DIM, a)); UiKit.label(s, Rect2(r.end.x - 15.0 - vw, 0, vw + 1.0, r.size.y), c[2], 22, UiKit.fade(UiKit.TEXT, a), UiKit.RIGHT)
	s.draw_rect(Rect2(0, 0, 6, r.size.y), UiKit.fade(UiKit.side_col(side), a)); UiKit.hline(s, 0, r.end.x, r.end.y)
	if s.selected: s.draw_rect(r.grow(-1.5), UiKit.ON, false, 3.0)
