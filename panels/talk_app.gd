extends "res://panels/talk_page.gd"
## The radio glass of Approach. What a plane in the air is told are always the same few things, so they stand there all the time, one below the other: turn, height, speed, straight to a place, the
## approach, and who talks to it next. A touch on a word puts it into the sentence, a touch on "no" takes it out again.

const PARTS := [["HEADING", "Turn"], ["ALTITUDE", "Height"], ["SPEED", "Speed"], ["DIRECT", "Straight to"], ["APPROACH", "Approach"], ["CONTACT", "Then"]]
const NONE := {"HEADING": "as it flies", "ALTITUDE": "stays", "SPEED": "stays", "DIRECT": "no", "APPROACH": "not yet", "CONTACT": "stays with you"}

func _air(a: Aircraft) -> bool: return a != null and not a.on_ground and brain.descs.any(func(d): return d.t in ["HEADING", "ALTITUDE"] and d.enabled)
func _form() -> Array: return _parts() if _air(panel.ac()) and brain.stack.any(func(c): return PARTS.any(func(p): return p[0] == c.t)) else super._form()
func _all_orders(a: Aircraft) -> Array:
	if not _air(a): return super._all_orders(a)
	var out := []; for q in super._all_orders(a): if not q.cap in ["Order", "Not now", ""] or q.cap == "Or say": out.append(q)
	var more := []; for d in brain.descs: if d.enabled and not PARTS.any(func(p): return p[0] == d.t): more.append(it("say_" + d.t, _name(d.t), say.bind(d.t), {"on": not brain.cmd_of(d.t).is_empty(), "open": true}))
	return _parts() + out.filter(func(q): return q.cap != "Or say") + ([{"cap": "Or say", "one": false, "items": more}] if not more.is_empty() else [])

func _parts() -> Array:
	var out := []
	for p: Array in PARTS:
		var d: Dictionary = brain.desc(p[0]); if d.is_empty() or not d.enabled: continue
		out.append(_part_row(p[0], p[1], d)); var q := _rest_row(p[0]); if not q.is_empty(): out.append(q)
	var more := []; for t: String in ["TRAFFIC", "WIND", "ASK", "ROGER", "CANCEL_APPROACH", "GO_AROUND"]: if Answers.can(brain, t): more.append(it(("say_" if brain.cmd_of(t).is_empty() else "cmd_") + t, str(ALSO.get(t, _name(t))).to_lower(), _also_say.bind(t), {"on": not brain.cmd_of(t).is_empty()}))
	for q in brain.stack: if q.t in ["TRAFFIC", "ASK", "WIND"]: out.append_array(_with(q))
	if not more.is_empty() and out.size() < 9: out.append({"cap": "Also say", "items": more + [it("more", "\u2026", brain.close_editor, {"stay": true})]})
	return out
func _also_say(t: String) -> void:
	if brain.cmd_of(t).is_empty(): brain.pick(t)
	else: brain.remove(t)

## One part: the word for "nothing", then the likely values. The first touch puts the order into the sentence.
func _part_row(t: String, cap: String, d: Dictionary) -> Dictionary:
	var c: Dictionary = brain.cmd_of(t); var a: Aircraft = panel.ac(); var on := not c.is_empty(); var l := [it("off_" + t, NONE[t], brain.remove.bind(t), {"on": not on})]; var key: String = brain.MAIN.get(t, "kind" if t == "APPROACH" else "pos"); var opts := _choices(a, t, d, c)
	for o: Dictionary in opts: l.append(it("opt_%s_%s_%s" % [t, key, str(o.value)], o.label, _choose.bind(t, key, o.value), {"on": on and c.has(key) and PICK.same(o.value, c[key])}))
	l.append(it("say_" + t if not on else "row_%s_%s" % [t, key], "\u2026", (say.bind(t) if not on else _open_all.bind(t, key)), {"stay": true, "open": on and not c.has(key)}))
	var note := ""; if on: for s: Dictionary in brain.slots(c): if s.key != key and c.has(s.key) and str(c[s.key]) != "" and not s.key in ["freq", "way", "turn"]: note = _shown(c, s)
	return {"cap": cap, "items": l, "open": on and not brain.open_blanks(c).is_empty(), "note": note if note.length() < 16 else ""}

## What else belongs to the part that is being worked on: why, until when, from which height.
func _rest_row(t: String) -> Dictionary:
	var c: Dictionary = brain.cmd_of(t); if c.is_empty() or brain.editing != t and brain.open_blanks(c).is_empty(): return {}
	var l := []; var key: String = brain.MAIN.get(t, "kind" if t == "APPROACH" else "pos"); var open := false
	for s: Dictionary in brain.slots(c):
		if s.key == key or s.key == "turn" and brain.help() == "trainee": continue
		var has := c.has(s.key) and str(c[s.key]) != ""; open = open or not has and not s.optional; l.append(it("row_%s_%s" % [t, s.key], _shown(c, s) if has else REST.get(s.key, cap_of(s).to_lower()), _open_all.bind(t, s.key), {"on": has, "open": not has and not s.optional}))
	return {} if l.is_empty() else {"cap": "", "items": l, "open": open}
const REST := {"reason": "say why", "until": "until when", "then": "and then", "way": "which way", "nm": "miles out", "alt": "how high until then", "sight": "what it sees", "freq": "frequency", "turn": "left or right", "altimeter": "altimeter"}

## A few likely values, the chosen one among them.
func _choices(a: Aircraft, t: String, d: Dictionary, c: Dictionary) -> Array:
	var out := []; var key: String = brain.MAIN.get(t, "kind" if t == "APPROACH" else "pos"); var opts := []; for p in d.get("params", []): if p.key == key: opts = p.get("options", [])
	match t:
		"HEADING":
			for q: int in [-30, 30]: var h := posmod(roundi((a.heading + q) / 10.0) * 10, 360); h = 360 if h == 0 else h; out.append({"value": h, "label": "%s %s\u00b0" % ["left" if q < 0 else "right", Units.hdg3(h)]})
		"ALTITUDE":
			var now := roundi(a.alt() / 1000.0) * 1000; for h: int in ([now - 1000, now - 2000, now - 3000] if a.is_arrival else [now + 1000, now + 3000, 11000]): if h >= 2000 and h <= 17000 and not out.any(func(o): return o.value == h): out.append({"value": h, "label": UiKit.thousands(h)})
		"SPEED": for v: int in ([210, 180, 160] if a.is_arrival else [210, 250]): out.append({"value": v, "label": str(v)})
		"DIRECT": opts = opts.duplicate(); opts.sort_custom(func(x, y): return _to(x.value, a) < _to(y.value, a)); for o in opts.slice(0, 3): out.append({"value": o.value, "label": str(o.value)})
		"APPROACH": for o in opts.slice(0, 2): out.append({"value": o.value, "label": {"ILS": "beam " + StripLogic.landing_runway(a), "VIS": "by sight " + StripLogic.landing_runway(a)}.get(str(o.value).to_upper(), str(o.label).to_lower())})
		"CONTACT": var to: Dictionary = d.get("cmd", {}); if str(to.get("pos", "")) != "": out.append({"value": to.pos, "label": "%s %s" % [PanelCommon.desk_name(StringName(str(to.pos))), Airport.FREQ.get(StringName(str(to.pos)), "")]})
	if c.has(key) and not out.any(func(o): return PICK.same(o.value, c[key])): out.push_front({"value": c[key], "label": _shown(c, brain.slot(c, key))})
	return out
static func _to(f: Variant, a: Aircraft) -> float: return Units.dist_h(Airport.fix_pos(str(f)), a.pos) if Airport.FIXES.has(str(f)) else 1e9
func _choose(t: String, k: String, v: Variant) -> void:
	if brain.cmd_of(t).is_empty(): brain.pick(t)
	if brain.cmd_of(t).is_empty(): return
	brain.editing = t; brain.set_value(k, v)
