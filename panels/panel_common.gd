class_name PanelCommon
extends Control
## Base of the console panels (strips, delivery, voice, ATIS, lighting, runways, crash alarm, position board): background, a calm
## refresh clock that sleeps while nobody can see the screen, the title bar, shared words about flights, and the bigger widgets.
## A panel overrides build() (once, size is known), tick(dt) (about ten times a second while visible) and paint() (draws the page).

const PH := Aircraft.Phase
const Turns := preload("res://core/turns.gd")
const CARD := UiKit.UP
const WELL := UiKit.UP
const INK := UiKit.WAIT_INK
const HELP := ["trainee", "controller", "expert"]
const FLOW_ENDS := {"WEST": ["27R", "27L"], "EAST": ["09L", "09R"]}

## Runway pair -> sim time at which the player put a "runway blocked" reminder on it. A reminder only: it stops nobody by itself.
static var blocked := {}

var position_id: StringName = &""
var rate := 0.1
var _acc := -1.0                 ## seconds since its last turn, below 0 = has not had one
var _since := 0.0
var _nr := 0                      ## the how manieth page this is
static var _turns := 0
var _screen: Node = null
var _cost := 300.0               ## µs one turn of this page takes, thinking and drawing
var _think := 0.0
var _put_off := 0.0                ## s it has been turned away because the picture was full
var _built := false

func setup(ctx: Dictionary) -> void:
	position_id = StringName(ctx.get("position", &""))

func _ready() -> void:
	clip_contents = true; theme = UiKit.theme(); mouse_filter = Control.MOUSE_FILTER_STOP
	var v := get_viewport()
	if v and v.get_parent() and "on_screen" in v.get_parent(): _screen = v.get_parent()
	Bus.shift_started.connect(func(_c): blocked.clear(); if _built: fresh(); tick(0.0); queue_redraw())
	build(); _built = true; _turns += 1; _nr = _turns
	tick(0.0)

## Seconds until the next turn of something that works every `every` seconds: what is over is taken off, and the first turn gets a length of its own,
## so that screens do not all work in the same picture.
static func next_turn(was: float, left: float, every: float) -> float:
	if was <= 0.0: _turns += 1; return every * (0.15 + 0.85 * fposmod(_turns * 0.618, 1.0))
	return every - fmod(maxf(-left, 0.0), every)

## Every page keeps its own turn, so that they do not all work in the same picture.
func _process(d: float) -> void:
	if _acc < 0.0: _acc = rate * fposmod(_nr * 0.618, 1.0)
	_acc += d; _since += d
	if _acc < rate or not visible_now(): return
	if not Turns.may(_cost, INF if _screen != null and (_screen.focused or _screen.hovered) else _put_off): _put_off += d; return
	_put_off = 0.0
	var step := _since; _since = 0.0; _acc = 0.0; var t0 := Time.get_ticks_usec()      # from here on its own rhythm: who came together once does not meet every time
	tick(step); _think = Time.get_ticks_usec() - t0; _cost = lerpf(_cost, _think, 0.2)

func _draw() -> void:
	var t0 := Time.get_ticks_usec(); draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)
	_found_in = -1      # asked anew for the drawing: between the turn of the page and its drawing, in the same picture, a plane may have been chosen (tests/radio_bugs_test.gd)
	var l: Variant = look(); if l != null: _looked = hash(l)      # what stands there now, and not what stood there when it last asked: something may have changed in between, and changed back later
	paint(); _cost = maxf(_cost, _think + Time.get_ticks_usec() - t0)

func build() -> void: pass
func tick(_dt: float) -> void: again()
func paint() -> void: pass
## Everything the page shows, as one value: the page is drawn again only when this has changed. null = draw every time.
func look() -> Variant: return null
## For a page that first puts together everything it shows and then draws only from that: find() puts it together, look() compares found() and paint() draws found(). Both ask in the same picture, and it is found once.
func find() -> Variant: return null
var _found: Variant = null
var _found_in := -1
func found() -> Variant:
	var n := Engine.get_process_frames(); if n != _found_in: _found_in = n; _found = find()
	return _found
var _looked := 0
func again() -> void:
	if _out_of_sight(): _looked = 0; return       # nobody can see it: it is drawn when it comes into sight
	if clock_face: clock_face.look()
	_found_in = -1; var l: Variant = look()      # asked anew: a key may have been pressed since this picture began
	if l != null:
		var h := hash(l)
		if h == _looked: return
		_looked = h
	queue_redraw()
func _out_of_sight() -> bool: return _screen != null and is_instance_valid(_screen) and _screen.hidden()
## Something was said on the radio: look at it at once, but not all pages in the same picture.
func soon() -> void:
	if visible_now(): _acc = maxf(_acc, rate - (_nr % 4) * 0.0166)
	elif not _out_of_sight() and not _screen.in_sight(): tick(0.0)      # a run without a picture
## The clock of the title line gets a canvas of its own, for a page whose look() names everything else it shows. Call it in build().
var clock_face: UiKit.Clock
func own_clock() -> void: clock_face = UiKit.Clock.new(); add_child(clock_face); clock_face.size = size; clock_face.set_anchors_preset(Control.PRESET_FULL_RECT)
## A new shift has begun: forget everything about the old one.
func fresh() -> void: pass

## False while the screen is out of sight, so that hidden panels cost nothing.
func visible_now() -> bool:
	return _screen == null or not is_instance_valid(_screen) or _screen.seen()

# ------------------------------------------------------------------ drawing
## Title bar: name left, extra words in grey, clock right. Returns the y below it.
func title_bar(title: String, extra := "", extra_col := UiKit.DIM, h := 56.0, clock_right := 20.0) -> float:
	UiKit.label(self, Rect2(20, 0, 420, h), title, 28, UiKit.TEXT, UiKit.LEFT, true)
	var x := 20.0 + UiKit.width(title, 28, true) + 18.0
	if extra != "": UiKit.label(self, Rect2(x, 0, size.x - x - 110.0 - clock_right, h), extra, 22, extra_col)
	if clock_right >= 0.0: UiKit.label(self, Rect2(size.x - 110 - clock_right, 0, 110, h), UiKit.clock(), 26, UiKit.TEXT, UiKit.RIGHT)
	return h

func card(r: Rect2, title := "", bg := CARD, border := Color.TRANSPARENT) -> void:
	UiKit.box(self, r, bg, 12, border, 0 if border.a == 0.0 else 2)
	if title != "": UiKit.label(self, Rect2(r.position + Vector2(16, 8), Vector2(r.size.x - 32, 28)), title, 22, UiKit.DIM)

# ------------------------------------------------------------------ planes in trouble: every screen of every desk shows the same ones
const DESK := {&"DEL": "Delivery", &"GND": "Ground", &"TWR": "Tower", &"APP": "Approach", &"CTR": "Center"}
static func desk_name(pos: StringName) -> String: return DESK.get(pos, "nobody")

## Has it called for help? Only then is it an emergency on the glass. A crew that says "stand by" is a plane like all others, and a silent one too until it sends the code 7600.
static func sos(a: Aircraft) -> bool: return a.emergency != "" and (a.emergency != "radio" or a.squawk == "7600")

## What a crew in trouble has told until now: [{key (what to ask), cap, val ("" = nobody has asked)}]. Empty for everybody else, also for a crew that only said "stand by" and was not asked.
static func crew(a: Aircraft) -> Array:
	var c: Dictionary = Sim.events.stories._story_of(a) if Sim.events != null and a != null else {}
	if c.is_empty() or c.kind == "radio" or (c.get("said", {}).is_empty() and not sos(a)): return []
	var out := []; var said: Dictionary = c.get("said", {})
	for q in [["nature", "Trouble"], ["souls", "On board"], ["plan", "Wants"], ["help", "Needs"]]:
		var t := str(said.get(q[0], "")).replace(" people on board", " people").trim_prefix("we want to ").trim_prefix("we would like to ").trim_prefix("we need to ").trim_prefix("we need ").trim_suffix(", please"); out.append({"key": q[0], "cap": q[1], "val": t.left(1).to_upper() + t.substr(1)})
	return out
## The same in one line: "158 people, 24 minutes of fuel"
static func crew_line(a: Aircraft) -> String:
	for q in crew(a): if q.key == "souls": return q.val
	return ""
## People and fuel for two small cells: ["158", "24 min"], [] before somebody has asked
static func crew_facts(a: Aircraft) -> Array:
	var t := crew_line(a); if not ", " in t: return []
	var f := t.get_slice(", ", 1); return [t.get_slice(" ", 0), f.get_slice(" ", 0) + " min" if f.left(1).is_valid_int() else "Over 1 h"]

## Everybody with an emergency, whoever talks to them: the ones of this desk first, then the longest ones.
static func emergencies(pos := &"") -> Array:
	var out := Sim.aircraft.filter(func(a): return PanelCommon.sos(a) and a.phase != Aircraft.Phase.ARRIVED)
	out.sort_custom(func(a, b): return a.id < b.id if (a.controller == pos) == (b.controller == pos) else a.controller == pos); return out

## "SKL2705 engine failure, with Tower": the red line on top of both radars. "" when nobody is in trouble; whole words that fit into `w`.
static func sos_line(pos: StringName, w := INF, fs := 23) -> String:
	var l := emergencies(pos); if l.is_empty(): return ""
	var a: Aircraft = l[0]; var t := "%s %s" % [a.callsign, trouble(a).to_lower()]; var who := t + ", with " + ("you" if a.controller == pos else desk_name(a.controller)); var all := who + (", and %d more" % (l.size() - 1) if l.size() > 1 else "")
	for q: String in [all, who, t]: if UiKit.width(q, fs, true) <= w: return q
	return a.callsign + ": emergency"

## What a desk is busy with, in one short line for the others.
static func desk_news(pos: StringName, all := true) -> String:
	var c := callers(pos).size() if all or pos == &"DEL" else 0; var wait := ", %d waiting" % c if c > 0 else ""
	match pos:
		&"DEL": return "%d want their route" % c if c > 1 else ("1 wants its route" if c == 1 else "Nobody waits")
		&"GND": return "%d moving%s" % [Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.controller == pos and a.phase in [PH.PUSHBACK, PH.TAXI_OUT, PH.TAXI_IN]).size(), wait]
		&"APP": return "%d coming in%s" % [Sim.aircraft.filter(func(a: Aircraft) -> bool: return a.controller == pos and a.is_arrival).size(), wait]
	var best: Aircraft = null; var eta := 1e9
	for a: Aircraft in Sim.aircraft: # the next one that lands, also while Approach still talks to it
		if not a.is_arrival or a.on_ground: continue
		var t := StripLogic.Flow.landing_eta(a); if t >= 0.0 and t < eta: eta = t; best = a
	return ("%s lands %s" % [best.callsign, "in " + UiKit.mmss(eta) if eta >= 3.0 else "now"] if best != null and eta < 600.0 else "Nobody lands soon") + wait

## The volume knob ("volume", 0..10) and the headset or loudspeaker ("speaker", true) of a desk. The radio box in the room shows the same, so it is asked first.
static func radio_box(what: String, pos: StringName, v: Variant) -> void:
	var s: Node = Game.main.get_node_or_null("Systems") if Game.get("main") is Node and is_instance_valid(Game.main) else null; var room: Variant = s.get("room") if s != null else null; var key := "%s_%s" % [what, String(pos).to_lower()]
	if room != null and is_instance_valid(room) and room.state.has(key): room.put(key, v)
	if what == "volume": Radio.set_volume(pos, float(v))
	elif Radio.channels.has(pos) and Radio.channels[pos].loud != bool(v): Radio.set_loudspeaker(pos, bool(v), Radio.channels[pos].desk)

## "Engine failure", "Engine on fire"
static func trouble(a: Aircraft) -> String:
	var t: String = StripLogic.EMERG.get(a.emergency, a.emergency.capitalize()); return "Engine on fire" if a.on_fire and a.emergency == "engine" else ("On fire, " + t.to_lower() if a.on_fire else t)

# ------------------------------------------------------------------ how the positions are doing
static func handled(pos: StringName) -> Array:
	return Sim.aircraft.filter(func(a): return a.controller == pos)

## 0..1: aircraft on the frequency, people waiting and talk on the radio together.
static func workload(pos: StringName) -> float:
	var n := 0.0
	for a in handled(pos): n += 0.35 if a.phase == PH.PARKED and a.request == &"" else 1.0
	return clampf(n / 11.0 + callers(pos).size() * 0.09 + Radio.load_of(pos) * 0.35, 0.0, 1.0)

static func load_word(v: float) -> String:
	return "quiet" if v < 0.2 else ("steady" if v < 0.45 else ("busy" if v < 0.75 else "overloaded"))

## What a colleague would tell you when you ask how it is going: short sentences, most urgent first.
static func briefing(pos: StringName) -> PackedStringArray:
	var out: PackedStringArray = []; var l := handled(pos); var c := callers(pos)
	for a in l: if PanelCommon.sos(a): out.append("%s has declared an emergency, %s." % [a.callsign, str(StripLogic.EMERG.get(a.emergency, a.emergency)).to_lower()])
	if l.is_empty(): out.append("Nobody on the frequency.")
	else: out.append("%d aircraft on the frequency%s." % [l.size(), "" if c.is_empty() else ", %d waiting for an answer" % c.size()])
	if not c.is_empty(): out.append("%s has waited longest, %s, for %s." % [c[0].callsign, UiKit.mmss(waited(c[0])), str(StripLogic.REQ.get(c[0].request, "an answer")).to_lower()])
	match pos:
		&"DEL": out.append("Information %s is %s." % [Sim.atis.get("letter", "A"), "out of date" if Sim.atis.get("stale", false) else "current"])
		&"GND":
			var push := l.filter(func(a): return a.phase == PH.PUSHBACK).size(); var tx := l.filter(func(a): return a.phase in [PH.TAXI_OUT, PH.TAXI_IN]).size()
			if push + tx > 0: out.append("%d pushing back, %d taxiing." % [push, tx])
		&"TWR":
			for p in Airport.PAIRS: out.append("%s: %s." % [StripLogic.active_end(p), StripLogic.runway_state(p).text.to_lower() if StripLogic.runway_state(p).level == 0 else StripLogic.runway_state(p).text])
		&"APP":
			var fin := l.filter(func(a): return a.approach_runway != "" and a.is_arrival); fin.sort_custom(func(a, b): return final_nm(a) < final_nm(b))
			var vec := l.filter(func(a): return a.is_arrival and a.approach_runway == ""); vec.sort_custom(func(a, b): return Units.dist_h(a.pos, Vector3.ZERO) < Units.dist_h(b.pos, Vector3.ZERO))
			if not fin.is_empty(): out.append("%d on final, %s leads at %d miles." % [fin.size(), fin[0].callsign, roundi(final_nm(fin[0]))])
			if not vec.is_empty(): out.append("%d being vectored. Nearest is %s, %d miles out at %s feet." % [vec.size(), vec[0].callsign, roundi(Units.dist_h(vec[0].pos, Vector3.ZERO) / Units.M_PER_NM), thousands(int(snappedf(vec[0].alt(), 100.0)))])
	for p in Airport.PAIRS:
		if closed_reason(p) != "" and pos in [&"TWR", &"APP", &"GND"]: out.append("Runway %s is closed, %s." % [p, closed_reason(p)])
	for i in range(Radio.log.size() - 1, maxi(-1, Radio.log.size() - 80), -1):
		if Radio.log[i].pos == pos and Radio.log[i].from == "ATC": out.append("Last said: \"%s\"" % Radio.log[i].text); break
	return out

## Gives the buttons of a row equal widths that always fit into `w`.
static func even(row: HBoxContainer, w: float, h: float) -> void:
	for c in row.get_children(): c.custom_minimum_size.x = 0.0; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size = Vector2(w, h)

## Like even(), but each button is as wide as its own word needs, the rest shared out.
static func snug(row: HBoxContainer, fs: int, w: float, h: float) -> void:
	for c in row.get_children(): c.custom_minimum_size.x = UiKit.width(c.text, fs) + 18.0; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size = Vector2(w, h)

## A round indicator light: its colour when lit, grey when not.
static func lamp(ci: CanvasItem, c: Vector2, r: float, col: Color, on: bool) -> void:
	ci.draw_circle(c, r, col if on else UiKit.LINE2, true, -1.0, true)

## Horizontal meter, 0..1, coloured by how full it is.
static func meter(ci: CanvasItem, r: Rect2, v: float, col := Color.TRANSPARENT) -> void:
	v = clampf(v, 0.0, 1.0)
	if col.a == 0.0: col = load_color(v)
	UiKit.bar(ci, r, v, col)

static func load_color(v: float) -> Color:
	return UiKit.DIM if v < 0.45 else (UiKit.WARN if v < 0.75 else UiKit.ALERT)

## The workload as a bar of four parts, one for each word: quiet 1, steady 2, busy 3, overloaded all 4. So word, colour and length always say the same.
static func load_bar(ci: CanvasItem, r: Rect2, v: float) -> void:
	var n: int = ["quiet", "steady", "busy", "overloaded"].find(load_word(v)) + 1; var w := (r.size.x - 9.0) / 4.0
	for i in 4: UiKit.box(ci, Rect2(r.position.x + i * (w + 3.0), r.position.y, w, r.size.y), load_color(v) if i < n else UiKit.UP2, 3)

## Lines of wrapped text. Returns the y below the last line.
func para(p: Vector2, w: float, s: String, fs := 20, col := UiKit.TEXT, lh := 1.35, max_lines := 99) -> float:
	var y := p.y; var n := 0
	for l in UiKit.wrap(s, w, fs):
		if n >= max_lines: break
		UiKit.text(self, Vector2(p.x, y + fs), l, fs, col); y += fs * lh; n += 1
	return y

## An arrow from a to b with a filled head.
static func arrow(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w := 4.0, head := 14.0) -> void:
	var d := (b - a).normalized()
	ci.draw_line(a, b - d * head * 0.8, col, w, true)
	ci.draw_colored_polygon(PackedVector2Array([b, b - d * head * 1.3 + d.orthogonal() * head * 0.62, b - d * head * 1.3 - d.orthogonal() * head * 0.62]), col)

# ------------------------------------------------------------------ words and numbers
static func help() -> String:
	var h = Settings.get_v("game/help")
	return h if h is String and h in HELP else "trainee"

## How much the game shows of the right answer for this kind of call: 2 = it lights the right choice and marks mistakes, 1 = only a hint in words, 0 = nothing.
## Easy: always 2. Normal: 2 for the first five clean calls of a kind, 1 up to the tenth, then 0. Expert: always 0.
static func guide(kind: String) -> int:
	match help():
		"trainee": return 2
		"expert": return 0
	var b := UiKit.composer(); var n: int = b.clean_calls(kind) if b != null and b.has_method("clean_calls") else 0
	return 2 if n < 5 else (1 if n < 10 else 0)

## Runway ends with a word behind the ones that are closed: "27R (closed), 27L", "nowhere"
static func ends_text(l: Array, between := ", ") -> String:
	return "nowhere" if l.is_empty() else between.join(l.map(func(e): return str(e) + (" (closed)" if Airport.RWY.has(e) and closed_reason(Airport.RWY[e].pair) != "" else "")))

## "270 at 14, gusts 21": the two-minute mean that the ATIS and the runway screen use, not the wind of this second.
static func mean_wind() -> String:
	var w = Sim.get("weather"); if w == null or not "mean_dir" in w: return Sim.wx.wind_text()
	return "calm" if w.mean_kt < 2.5 else "%s at %d%s" % [Units.hdg3(snappedf(w.mean_dir, 10.0)), roundi(w.mean_kt), ", gusts %d" % roundi(w.mean_gust) if w.mean_gust > 0.0 else ""]

## Visibility as people say it: "10 miles or more", "3 miles", "1 1/2 miles", "1 mile", "1/4 mile"
static func miles(v: float) -> String:
	if v >= 9.5: return "10 miles or more"
	if v >= 2.75: return "%d miles" % roundi(v)
	var q := maxi(1, roundi(v * 4.0)); return " ".join([str(q / 4) if q >= 4 else "", ["", "1/4", "1/2", "3/4"][q % 4]].filter(func(x): return x != "")) + (" miles" if q > 4 else " mile")

static var _freq: RegEx
## Every frequency in a sentence with three decimals, as the radios show it: "118.3" becomes "118.300".
static func full_freqs(s: String) -> String:
	if _freq == null: _freq = RegEx.create_from_string("\\b1[1-3]\\d\\.\\d{1,2}(?!\\d)")
	var out := ""; var at := 0
	for m in _freq.search_all(s): out += s.substr(at, m.get_start() - at) + m.get_string().rpad(7, "0"); at = m.get_end()
	return out + s.substr(at)

## Clock time (hh:mm) at a moment of the shift.
static func clock_at(t: float) -> String:
	return UiKit.clock(Sim.clock_at(t + 0.05))

static func waited(ac: Aircraft) -> float:
	return maxf(0.0, Sim.time - ac.request_time) if ac.request != &"" else 0.0

## Colour of a request by its age: white, amber after a minute, red after two.
static func wait_color(t: float) -> Color:
	return UiKit.ACCENT if t < 60.0 else (UiKit.WARN if t < 120.0 else UiKit.ALERT)

static func thousands(n: int) -> String:
	return "%d,%03d" % [n / 1000, n % 1000] if n >= 1000 else str(n)

static func alt_text(ft: float) -> String:
	if ft >= 18000.0: return "FL%03d" % roundi(ft / 100.0)
	return thousands(int(snappedf(ft, 100.0)))

## Callers waiting for an answer at a position, longest wait first.
static func callers(pos: StringName) -> Array:
	var out := Sim.aircraft.filter(func(a): return a.controller == pos and a.request != &"")
	out.sort_custom(func(a, b): return a.request_time < b.request_time)
	return out

static func staff_name(pos: StringName) -> String:
	return "You" if Game.is_player(pos) else (Game.free.crew.short(pos) if DayCurve.on(Sim.cfg) else "AI controller")      # endless play: the colleague on duty, by first name

## Aircraft objects an alert talks about, whatever form it names them in.
static func alert_aircraft(al: Dictionary) -> Array:
	var out := []
	for q in al.get("ac", []):
		if q is Aircraft: out.append(q); continue
		for a in Sim.aircraft:
			if (q is int and a.id == q) or str(q) == a.callsign: out.append(a)
	return out

static func is_urgent(al: Dictionary) -> bool:
	return str(al.get("level", "")).to_lower() in ["alert", "warning"]

static func night() -> float:
	if is_instance_valid(Game.world) and "night" in Game.world: return Game.world.night
	return Almanac.dark(Sim.day_no, Sim.hour)

static func city(icao: String, fallback := "") -> String:
	if ResourceLoader.exists("res://sim/flight_plans.gd"):
		var c := str(load("res://sim/flight_plans.gd").city(icao))
		if c != "" and c != icao: return c
	return fallback if fallback != "" else icao

## Wakes the composer and every other listener up on this aircraft and plugs the player in where it is worked.
static func pick(ac: Aircraft) -> void:
	if ac == null: return
	if Game.is_player(ac.controller): Game.set_active_position(ac.controller)
	Game.select(ac)

## Distance to go to the landing threshold in miles, INF when there is no runway yet.
static func final_nm(ac: Aircraft) -> float:
	var rw := ac.approach_runway if ac.approach_runway != "" else ac.assigned_runway
	return -Airport.rwy_local(rw, ac.pos).x / Units.M_PER_NM if Airport.RWY.has(rw) else INF

# ------------------------------------------------------------------ closing a runway
static func closed_reason(pair: String) -> String:
	return str(Sim.closed_runways.get(pair, "")) if "closed_runways" in Sim else ""

## Closes or opens a runway for everybody: rules, AI controllers and the ATIS. Uses the simulation's own function when there is one.
static func set_closed(pair: String, on: bool, why := "closed by the tower") -> void:
	var ev = Sim.get("events")
	if ev != null and ev.has_method("set_runway_closed"): ev.set_runway_closed(pair, on, why); return
	if on == (closed_reason(pair) != ""): return
	if "closed_runways" in Sim:
		if on: Sim.closed_runways[pair] = why
		else: Sim.closed_runways.erase(pair)
	var ai = Sim.get("ai")
	if ai != null and "closed" in ai:
		if on: ai.closed[pair] = why
		else: ai.closed.erase(pair)
	var at = Sim.get("atis_mod")
	if at != null and at.has_method("add_notice"):
		if on: at.add_notice("closed_" + pair, "Runway %s closed" % pair, "Runway %s is closed" % Airport.RWY[pair.split("/")[1]].name)
		else: at.remove_notice("closed_" + pair)
	Sim.atis.stale = true
	Bus.toast.emit("Runway %s %s" % [pair, "closed" if on else "open again"], "warn" if on else "good")

static func set_marker(pair: String, on: bool) -> void:
	if on: blocked[pair] = Sim.time
	else: blocked.erase(pair)

## Does this airfield light circuit have electricity? key: runway pair, "twy", "als" or "beacon". Without a simulated building: yes.
static func powered(key: String) -> bool:
	var b = Game.get("building")
	return b == null or not b.has_method("airfield_light") or b.airfield_light(key)

## Why this position cannot transmit, "" when its radio works.
static func radio_fault(pos: StringName) -> String:
	var b = Game.get("building")
	return "" if b == null or not b.has_method("radio") else str(b.radio(pos).get("why", ""))

# ================================================================== widgets
## Rotary selector with detents 0..n. Click a number, turn the wheel, drag up and down, or click the left/right half of the knob.
class Knob extends Control:
	signal changed(v: int)
	var value := 0:
		set(v):
			if value != v: value = v; queue_redraw()
	var steps := 5
	var caption := ""
	var enabled := true:
		set(v):
			if enabled != v: enabled = v; queue_redraw()
	var suggest := -1:       ## a small mark at the step that suits the conditions
		set(v):
			if suggest != v: suggest = v; queue_redraw()
	var accent := UiKit.ACCENT
	var words: Array = []    ## a word for each step, written below the knob
	var _ang := 0.0; var _drag_y := 0.0; var _drag_v := 0; var _down := false; var _moved := false; var _hot := false
	func _init(c := "", size_px := Vector2(150, 176)) -> void:
		caption = c; custom_minimum_size = size_px; size = size_px; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _ready() -> void:
		_ang = _a(value); mouse_entered.connect(func(): _hot = true; queue_redraw()); mouse_exited.connect(func(): _hot = false; queue_redraw())
	func _a(v: float) -> float: # degrees, 0 = up
		return lerpf(-130.0, 130.0, v / steps)
	func _c() -> Vector2: return Vector2(size.x * 0.5, 40.0 + _r() * 1.62)
	func _r() -> float: return minf(size.x * 0.27, (size.y - 40.0) * 0.36)
	func _process(d: float) -> void:
		var t := _a(value)
		if absf(_ang - t) > 0.2: _ang = lerpf(_ang, t, 1.0 - exp(-d * 18.0)); queue_redraw()
	func turn_to(v: int) -> void:
		v = clampi(v, 0, steps)
		if v == value: return
		value = v; Bus.ui_sound.emit("knob"); changed.emit(v)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			accept_event()
			if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed: turn_to(value + 1)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed: turn_to(value - 1)
			elif e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed: _down = true; _moved = false; _drag_y = e.position.y; _drag_v = value
				elif _down:
					_down = false
					if not _moved: _click(e.position)
		elif e is InputEventMouseMotion and _down:
			var dv := roundi((_drag_y - e.position.y) / 22.0)
			if dv != 0 or _moved: _moved = true; turn_to(_drag_v + dv)
			accept_event()
	func _click(p: Vector2) -> void:
		var v := p - _c()
		if v.length() > _r() * 1.12: # on the scale: go straight to the nearest number
			var a := rad_to_deg(atan2(v.x, -v.y)); turn_to(roundi((clampf(a, -130.0, 130.0) + 130.0) / 260.0 * steps))
		else: turn_to(value + (1 if v.x >= 0.0 else -1))
	func _draw() -> void:
		var c := _c(); var r := _r(); var dimmed := 1.0 if enabled else 0.55
		UiKit.label(self, Rect2(2, 0, size.x - 4, 28), caption, 20, UiKit.TEXT if enabled else UiKit.DIM, UiKit.CENTER)
		for i in steps + 1:
			var d := Vector2(0, -1).rotated(deg_to_rad(_a(i))); var lit := i <= value and value > 0
			draw_line(c + d * r * 1.14, c + d * r * 1.3, accent if lit else UiKit.LINE2, 3.0, true)
			UiKit.label(self, Rect2(c + d * r * 1.62 - Vector2(16, 14), Vector2(32, 28)), str(i), 20, (UiKit.TEXT if i == value else UiKit.DIM) if enabled else UiKit.FAINT, UiKit.CENTER, i == value, true)
			if i == suggest and i != value: draw_circle(c + d * r * 1.22, 5.0, UiKit.WARN, true, -1.0, true)
		draw_circle(c + Vector2(0, 4), r * 1.04, Color(0, 0, 0, 0.45), true, -1.0, true)
		draw_circle(c, r, UiKit.UP2, true, -1.0, true)
		draw_arc(c, r, 0, TAU, 48, UiKit.LINE2 if not _hot else UiKit.ACCENT, 1.5, true)
		draw_circle(c, r * 0.78, UiKit.UP3, true, -1.0, true)
		draw_arc(c, r * 0.78, PI * 1.1, PI * 1.9, 24, Color(1, 1, 1, 0.10), 2.0, true)
		for k in 18: # knurled edge
			var d := Vector2(0, -1).rotated(deg_to_rad(k * 20.0 + _ang)); draw_line(c + d * r * 0.84, c + d * r * 0.97, Color(0, 0, 0, 0.35), 2.0, true)
		var p := Vector2(0, -1).rotated(deg_to_rad(_ang))
		draw_line(c + p * r * 0.2, c + p * r * 0.92, accent if value > 0 and enabled else UiKit.DIM, 5.0, true)
		if value < words.size(): UiKit.label(self, Rect2(0, size.y - 30, size.x, 28), words[value], 20, UiKit.TEXT if enabled and value > 0 else UiKit.DIM, UiKit.CENTER)

## A labelled rocker switch with a lamp.
class Rocker extends BaseButton:
	var text := ""
	var on := false:
		set(v):
			if on != v: on = v; queue_redraw()
	var col := UiKit.GOOD
	var note := "":
		set(v):
			if note != v: note = v; queue_redraw()
	var lit := -1:                   ## the lamp by itself: 0 dark, 1 on, -1 like the switch
		set(v):
			if lit != v: lit = v; queue_redraw()
	var _k := 0.0
	func _init(t := "", c := UiKit.GOOD, size_px := Vector2(210, 56)) -> void:
		text = t; col = c; custom_minimum_size = size_px; size = size_px; focus_mode = Control.FOCUS_NONE; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	func _ready() -> void:
		_k = 1.0 if on else 0.0
		pressed.connect(func(): Bus.ui_sound.emit("switch")); mouse_entered.connect(queue_redraw); mouse_exited.connect(queue_redraw)
	func _process(d: float) -> void:
		var w := 1.0 if on else 0.0
		if _k != w: _k = move_toward(_k, w, d * 8.0); queue_redraw()
	func _draw() -> void:
		var hot := is_hovered() and not disabled; var sw := Rect2(size.x - 78, size.y * 0.5 - 17, 66, 34)
		UiKit.box(self, Rect2(Vector2.ZERO, size), UiKit.UP2 if not hot else UiKit.UP3, 12)
		UiKit.box(self, sw, UiKit.mix(UiKit.LINE2, col, _k), 17)
		UiKit.box(self, Rect2(sw.position + Vector2(4 + _k * 28.0, 4), Vector2(30, 26)), UiKit.mix(UiKit.DIM, UiKit.TEXT, _k), 13)
		PanelCommon.lamp(self, Vector2(22, size.y * 0.5), 7.0, col, on if lit < 0 else lit > 0)
		var w := size.x - 78 - 44
		if note == "": UiKit.label(self, Rect2(40, 0, w, size.y), text, 20, UiKit.TEXT if not disabled else UiKit.FAINT)
		else: UiKit.label(self, Rect2(40, size.y * 0.5 - 27, w, 28), text, 20, UiKit.TEXT); UiKit.label(self, Rect2(40, size.y * 0.5, w, 26), note, 20, UiKit.DIM)

## A clipped area whose content scrolls with the wheel or a drag on the background. Put children into `content` and set content_h.
class Scroller extends Control:
	var content := Control.new()
	var content_h := 0.0:
		set(v): content_h = v; _clamp()
	var offset := 0.0                ## where it is
	var goal := 0.0                  ## where it is going
	var drag_scroll := true
	var stick_bottom := false        ## stays at the newest line until the user scrolls up
	var bar_x := 6.0                 ## width of the bar
	var _down := false
	func _init() -> void:
		clip_contents = true; mouse_filter = Control.MOUSE_FILTER_STOP; content.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(content)
	func room() -> float: return maxf(0.0, content_h - size.y)
	func _clamp() -> void:
		if stick_bottom and goal >= room() - 60.0 - 1.0 or goal > room(): goal = room()
		goal = clampf(goal, 0.0, room())
	func to_end() -> void: goal = room(); offset = goal; content.position.y = -offset
	func scroll_by(d: float) -> void: goal = clampf(goal + d, 0.0, room())
	func _process(d: float) -> void:
		if absf(offset - goal) > 0.3: offset = lerpf(offset, goal, 1.0 - exp(-d * 16.0)); content.position.y = -roundf(offset); queue_redraw()
		elif offset != goal: offset = goal; content.position.y = -roundf(offset); queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: scroll_by(-84.0); accept_event()
			elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: scroll_by(84.0); accept_event()
			elif e.button_index == MOUSE_BUTTON_LEFT: _down = e.pressed and drag_scroll
		elif e is InputEventMouseMotion and _down: scroll_by(-e.relative.y); offset = goal; content.position.y = -roundf(offset); queue_redraw(); accept_event()
	func _draw() -> void:
		if room() < 1.0: return
		var h := maxf(36.0, size.y * size.y / content_h); var y := (size.y - h) * (offset / room())
		UiKit.box(self, Rect2(size.x - bar_x, 0, bar_x, size.y), Color(1, 1, 1, 0.04), 3); UiKit.box(self, Rect2(size.x - bar_x, y, bar_x, h), UiKit.LINE2, 3)
