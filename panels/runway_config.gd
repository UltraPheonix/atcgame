extends PanelCommon
## Runways in use: pick a direction and what each runway does, see what it means for wind and traffic, then confirm. Afterwards the
## panel follows the change until the last aircraft on the old runways is gone.

const PAIR_ORDER := ["09L/27R", "09R/27L"]
const TAIL_MAX := 10.0            ## kt, no runway may be used with more tailwind than this
const TAIL_WARN := 5.0
const PLANS := [["Land north", ["land", "dep"]], ["Land south", ["dep", "land"]], ["Mixed", ["both", "both"]], ["North only", ["both", "off"]], ["South only", ["off", "both"]]]

var flow := "WEST"
var use := {"09L/27R": "land", "09R/27L": "dep"}
var review := false
var changing := {}               ## {old, t0}: the previous runways, while aircraft still use them
var _flow_btn := {}
var _seg := {}
var _plan: Array = []
var _next: UiKit.Btn; var _back: UiKit.Btn

func build() -> void:
	for i in 2:
		var f: String = ["WEST", "EAST"][i]; var b := UiKit.Btn.new(["West", "East"][i], UiKit.Btn.NORMAL, 26, Vector2(320, 62)); b.position = Vector2(318 + i * 334, 74); b.note = " and ".join(["27R", "27L"] if i == 0 else ["09L", "09R"]); b.pressed.connect(func(): flow = f; _edited()); add_child(b); _flow_btn[f] = b
	for i in 2:
		var p: String = PAIR_ORDER[i]; var s := UiKit.Seg.new([{"value": "land", "label": "Land"}, {"value": "dep", "label": "Depart"}, {"value": "both", "label": "Both"}, {"value": "off", "label": "Off"}], "land", 23, 52.0)
		s.position = Vector2(240, 346 + i * 62); s.size = Vector2(430, 52); s.picked.connect(func(v): use[p] = v; _edited()); add_child(s); _seg[p] = s
		PanelCommon.even(s, 430.0, 52.0)
	var x := 30.0
	for q in PLANS:
		var b := UiKit.Btn.new(q[0], UiKit.Btn.NORMAL, 21, Vector2(180, 42)); b.position = Vector2(x, 472); x += 190.0
		b.pressed.connect(func(): use = {PAIR_ORDER[0]: q[1][0], PAIR_ORDER[1]: q[1][1]}; _edited()); add_child(b); _plan.append(b)
	_back = UiKit.Btn.new("Undo", UiKit.Btn.NORMAL, 24, Vector2(150, 58)); _back.position = Vector2(size.x - 30 - 270 - 162, size.y - 28 - 58); _back.pressed.connect(_undo); add_child(_back)
	_next = UiKit.Btn.new("Review change", UiKit.Btn.PRIMARY, 24, Vector2(270, 58)); _next.position = Vector2(size.x - 30 - 270, size.y - 28 - 58); _next.pressed.connect(advance); add_child(_next)
	Bus.runway_config_changed.connect(func(_c): if not review: _load())
	_load()

func fresh() -> void: changing = {}; review = false; _load()

func _load() -> void:
	var c := Sim.rwy_config; flow = str(c.get("flow", "WEST")); use = uses(c); tick(0.0)

static func uses(c: Dictionary) -> Dictionary:
	var out := {}
	for p in PAIR_ORDER:
		var a: bool = Array(p.split("/")).any(func(r): return r in c.arr); var d: bool = Array(p.split("/")).any(func(r): return r in c.dep)
		out[p] = "both" if a and d else ("land" if a else ("dep" if d else "off"))
	return out

static func end_of(pair: String, f: String) -> String:
	for r in pair.split("/"): if r.begins_with("27" if f == "WEST" else "09"): return r
	return ""

## The draft as Sim.set_runway_config wants it.
func config() -> Dictionary:
	var arr := []; var dep := []
	for p in PAIR_ORDER:
		if use[p] in ["land", "both"]: arr.append(end_of(p, flow))
		if use[p] in ["dep", "both"]: dep.append(end_of(p, flow))
	return {"flow": flow, "arr": arr, "dep": dep}

func changed() -> bool:
	return flow != str(Sim.rwy_config.get("flow", "WEST")) or use != uses(Sim.rwy_config)

func _edited() -> void: review = false; tick(0.0)
func _undo() -> void:
	if review: review = false; tick(0.0)
	else: _load()

func advance() -> void:
	if not changed() or problem() != "": return
	if not review: review = true; tick(0.0); return
	var old := Sim.rwy_config.duplicate(true); review = false
	Sim.set_runway_config(config()); changing = {"old": old, "t0": Sim.time, "n0": maxi(1, still_old(old).size())}; Bus.ui_sound.emit("confirm")
	Bus.toast.emit("Runways changed. Publish a new ATIS", "info"); tick(0.0)

# ------------------------------------------------------------------ wind
static func wind() -> Array:
	var w = Sim.get("weather")
	if w != null and "mean_dir" in w: return [w.mean_dir, w.mean_kt, w.mean_gust]
	return [Sim.wx.wind_dir, Sim.wx.wind_kt, Sim.wx.gust_kt]

## (tailwind, crosswind) in knots for a direction; a negative tailwind is a headwind.
static func parts(f: String) -> Vector2:
	var w := wind(); var a := deg_to_rad(float(w[0]) - (270.0 if f == "WEST" else 90.0)); var kt := maxf(w[1], w[2])
	return Vector2(-cos(a), absf(sin(a))) * Vector2(w[1], kt)

static func cross_limit() -> float: return 15.0 if Sim.wx.wetness > 0.5 else 25.0

## A reason why the draft cannot be used at all, or "".
func problem() -> String:
	if parts(flow).x > TAIL_MAX: return "%d knots of tailwind. The limit is %d" % [roundi(parts(flow).x), int(TAIL_MAX)]
	for p in PAIR_ORDER: if use[p] != "off" and PanelCommon.closed_reason(p) != "": return "Runway %s is closed, %s" % [p, PanelCommon.closed_reason(p)]
	return ""

# ------------------------------------------------------------------ effects
static func still_old(old: Dictionary) -> Array:
	return Sim.aircraft.filter(func(a):
		if a.is_arrival: return a.approach_runway != "" and a.phase in [PH.ARRIVAL, PH.FINAL] and a.approach_runway in old.arr and not a.approach_runway in Sim.rwy_config.arr
		return a.phase in [PH.TAXI_OUT, PH.HOLD_SHORT, PH.LINED_UP] and a.assigned_runway in old.dep and not a.assigned_runway in Sim.rwy_config.dep)

## Movements an hour the draft can take, landing and departing.
func capacity() -> Vector2:
	return HourPlan.room(use).round()

func effects() -> Array: # [text, colour level 0 plain 1 caution]
	var c := config(); var out := []; var cur := Sim.rwy_config
	var fin := Sim.aircraft.filter(func(a): return a.is_arrival and a.approach_runway != "" and a.phase in [PH.ARRIVAL, PH.FINAL] and not a.approach_runway in c.arr)
	var tx := Sim.aircraft.filter(func(a): return not a.is_arrival and a.phase in [PH.TAXI_OUT, PH.HOLD_SHORT, PH.LINED_UP] and not a.assigned_runway in c.dep)
	var cap := capacity(); out.append(["Room for about %d landings and %d departures an hour" % [cap.x, cap.y], 1 if cap.x + cap.y < 50 else 0])
	if not fin.is_empty(): out.append(["%s on approach to the old runway: let them land or break them off" % ("%d aircraft are" % fin.size() if fin.size() > 1 else fin[0].callsign + " is"), 1])
	if not tx.is_empty(): out.append(["%d departures already taxi to the old runway and need a new route" % tx.size() if tx.size() > 1 else "%s already taxis to the old runway and needs a new route" % tx[0].callsign, 1])
	if c.arr.is_empty(): out.append(["Nobody can land", 1])
	if c.dep.is_empty(): out.append(["Nobody can depart", 1])
	if flow != str(cur.flow) and QuietNight.words(flow) != "": out.append(["Landings come in %s" % QuietNight.words(flow), 1 if QuietNight.wakes(flow) and QuietNight.promised() else 0])
	if use.values().has("both"): out.append(["Leave gaps on final for the departures", 0])
	if c.arr != cur.arr or c.dep != cur.dep: out.append(["The ATIS has to be recorded again", 0])
	return out

func tick(_d: float) -> void:
	if not changing.is_empty() and still_old(changing.old).is_empty() and Sim.time - changing.t0 > 6.0: changing = {}
	for f in _flow_btn: _flow_btn[f].on = f == flow
	for p in _seg: _seg[p].value = use[p]
	for i in PLANS.size(): _plan[i].on = use == {PAIR_ORDER[0]: PLANS[i][1][0], PAIR_ORDER[1]: PLANS[i][1][1]}
	var ch := changed(); _next.set_disabled_soft(not ch or problem() != ""); _next.text = "Confirm" if review else ("Review change" if ch else "In use"); _back.visible = ch; _back.text = "Back" if review else "Undo"
	queue_redraw()

# ------------------------------------------------------------------ painting
func paint() -> void:
	var c := Sim.rwy_config; var now := "Landing %s, departing %s" % [PanelCommon.ends_text(c.arr, " and "), PanelCommon.ends_text(c.dep, " and ")]
	title_bar("Runways in use", now, UiKit.DIM)
	_rose(Rect2(14, 68, 290, 256))
	for i in 2: _wind_card(["WEST", "EAST"][i], Rect2(318 + i * 334, 144, 320, 180))
	var r := Rect2(14, 336, size.x - 28, 188); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.LINE, 1)
	for i in 2:
		var p: String = PAIR_ORDER[i]; var y := 346.0 + i * 62.0; var shut := PanelCommon.closed_reason(p); var e := end_of(p, flow)
		UiKit.label(self, Rect2(30, y, 70, 52), e, 30, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(104, y, 130, 52), "north" if i == 0 else "south", 21, UiKit.DIM)
		_strip_view(Rect2(690, y + 10, 280, 32), p, shut != "")
	_effects(Rect2(14, 536, size.x - 28, size.y - 550))

## The runway from above with arrows for what it is used for.
func _strip_view(r: Rect2, p: String, shut: bool) -> void:
	UiKit.box(self, r, Color("27333c"), 2, UiKit.ALERT if shut else UiKit.LINE2, 1); var west := flow == "WEST"
	var x := r.position.x + 56
	while x < r.end.x - 62: draw_rect(Rect2(x, r.position.y + r.size.y * 0.5 - 1, 12, 2), Color(1, 1, 1, 0.22)); x += 24
	UiKit.label(self, Rect2(r.position.x + 6, r.position.y, 40, r.size.y), p.split("/")[0], 20, UiKit.DIM); UiKit.label(self, Rect2(r.end.x - 46, r.position.y, 40, r.size.y), p.split("/")[1], 20, UiKit.DIM, UiKit.RIGHT)
	if shut: UiKit.cross(self, r.get_center(), 9.0, UiKit.ALERT, 4.0); return
	var y := r.position.y + r.size.y * 0.5; var s := -1.0 if west else 1.0; var in0 := r.end.x - 56 if west else r.position.x + 56
	if use[p] in ["land", "both"]: PanelCommon.arrow(self, Vector2(in0, y), Vector2(in0 + s * 66, y), UiKit.ARR, 5.0, 14.0)
	if use[p] in ["dep", "both"]: PanelCommon.arrow(self, Vector2(in0 + s * 96, y), Vector2(in0 + s * 166, y), UiKit.DEP, 5.0, 14.0)

func _rose(r: Rect2) -> void:
	UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.LINE, 1); var c := r.position + Vector2(r.size.x * 0.5, 112); var rad := 80.0; var w := wind()
	draw_circle(c, rad, PanelCommon.WELL, true, -1.0, true); draw_arc(c, rad, 0, TAU, 64, UiKit.LINE2, 2.0, true)
	for a in range(0, 360, 30): var v := Vector2(0, -1).rotated(deg_to_rad(a)); draw_line(c + v * rad, c + v * (rad - (12 if a % 90 == 0 else 6)), UiKit.LINE2, 2.0, true)
	for q in [["N", 0], ["E", 90], ["S", 180], ["W", 270]]: UiKit.label(self, Rect2(c + Vector2(0, -1).rotated(deg_to_rad(q[1])) * (rad + 14) - Vector2(14, 13), Vector2(28, 26)), q[0], 20, UiKit.DIM, UiKit.CENTER)
	for y in [-14.0, 14.0]: draw_line(c + Vector2(-52, y), c + Vector2(52, y), Color("41515d"), 9.0)
	var s := -1.0 if flow == "WEST" else 1.0; PanelCommon.arrow(self, c + Vector2(-s * 26, 0), c + Vector2(s * 26, 0), UiKit.TEXT, 3.0, 10.0)
	if w[1] >= 2.5:
		var v := Vector2(0, -1).rotated(deg_to_rad(w[0])); PanelCommon.arrow(self, c + v * (rad + 2), c + v * 34, UiKit.ACCENT, 5.0, 16.0)
	UiKit.label(self, Rect2(r.position + Vector2(8, 218), Vector2(r.size.x - 16, 32)), "Calm" if w[1] < 2.5 else "%s at %d%s" % [Units.hdg3(snappedf(w[0], 10.0)), roundi(w[1]), ", gusts %d" % roundi(w[2]) if w[2] > 0.0 else ""], 23, UiKit.TEXT, UiKit.CENTER, true)

func _wind_card(f: String, r: Rect2) -> void:
	var p := parts(f); var on := f == flow; var bad := p.x > TAIL_MAX or p.y > cross_limit(); var meh := p.x > TAIL_WARN
	UiKit.box(self, r, Color("112735") if on else PanelCommon.CARD, 6, UiKit.ALERT if bad else (UiKit.WARN if meh else (UiKit.ACCENT.darkened(0.2) if on else UiKit.LINE)), 2 if on else 1); var x := r.position.x + 14; var w := r.size.x - 28
	for q in [["Headwind" if p.x <= 0.0 else "Tailwind", absf(p.x), 0.0 if p.x <= 0.0 else TAIL_MAX, 0], ["Crosswind", p.y, cross_limit(), 1]]:
		var y: float = r.position.y + 10 + q[3] * 66; var over: bool = q[2] > 0.0 and q[1] > q[2]; var near: bool = q[2] > 0.0 and q[1] > q[2] * 0.5; var col := UiKit.ALERT if over else (UiKit.WARN if near else UiKit.GOOD)
		UiKit.label(self, Rect2(x, y, 150, 32), q[0], 22, UiKit.DIM); UiKit.label(self, Rect2(x + 130, y, w - 130, 32), "%d kt" % roundi(q[1]), 25, UiKit.TEXT if not near else col, UiKit.RIGHT, true)
		PanelCommon.meter(self, Rect2(x, y + 38, w, 10), (q[1] if roundi(q[1]) > 0 else 0.0) / (q[2] if q[2] > 0.0 else 30.0), col)
	UiKit.label(self, Rect2(x, r.end.y - 38, w, 32), "Over the limit" if bad else ((("Favoured by the wind" if p.x < -2.5 else ("Allowed, landings get longer" if meh else "Allowed")) if QuietNight.words(f) == "" else ("Favoured, " if p.x < -2.5 else "Allowed, ") + QuietNight.words(f))), 21, UiKit.ALERT if bad else (UiKit.WARN if meh else UiKit.DIM))

func _effects(r: Rect2) -> void:
	var ch := changed(); var why := problem(); UiKit.box(self, r, PanelCommon.CARD, 6, UiKit.ALERT if why != "" and ch else (UiKit.ACCENT if review else UiKit.LINE), 2 if review else 1); var x := r.position.x + 16; var y := r.position.y + 8
	if not ch:
		var l: Array = still_old(changing.old) if not changing.is_empty() else []
		if changing.is_empty():
			var cap := capacity(); var shut := PAIR_ORDER.filter(func(p): return use[p] != "off" and PanelCommon.closed_reason(p) != "")
			UiKit.label(self, Rect2(x, y, 900, 34), "This is what runs now" if shut.is_empty() else ("Runway %s is closed: %s" % [shut[0], AirportCommon.closed_words(shut[0])] if shut.size() == 1 else "Both runways are closed"), 24, UiKit.TEXT if shut.is_empty() else UiKit.ALERT, UiKit.LEFT, true)
			var can := "Room for about %d landings and %d departures an hour." % [cap.x, cap.y] if cap.x > 0.0 and cap.y > 0.0 else ("Nobody can land or depart now." if cap == Vector2.ZERO else ("Nobody can land now. Room for about %d departures an hour." % cap.y if cap.x <= 0.0 else "Nobody can depart now. Room for about %d landings an hour." % cap.x))
			var other: String = PAIR_ORDER[1 - PAIR_ORDER.find(shut[0])] if shut.size() == 1 else ""; var way := "Change the direction or a runway above to see what it would do."
			if QuietNight.promise() != "": way = QuietNight.promise()
			if other != "" and use[other] != "both": way = "\"%s only\" above moves everybody to runway %s." % ["South" if other == PAIR_ORDER[1] else "North", end_of(other, flow)]
			y = para(Vector2(x, y + 40), 920, can, 21, UiKit.TEXT); y = para(Vector2(x, y), 920, way, 21, UiKit.DIM)
			var inb := Sim.aircraft.filter(func(a): return a.is_arrival and not a.on_ground).size(); var outb := Sim.aircraft.filter(func(a): return not a.is_arrival and a.phase in [PH.PUSHBACK, PH.TAXI_OUT, PH.HOLD_SHORT, PH.LINED_UP]).size()
			var next := HourPlan.words(); para(Vector2(x, y + 8), 620, next if next != "" else "On the way now: %d to land, %d to depart." % [inb, outb], 21, UiKit.DIM)
			return
		UiKit.label(self, Rect2(x, y, 700, 34), "Changing over since %s" % PanelCommon.clock_at(changing.t0), 24, UiKit.ACCENT, UiKit.LEFT, true)
		PanelCommon.meter(self, Rect2(x, y + 44, 620, 12), 1.0 - l.size() / float(changing.n0), UiKit.ACCENT)
		para(Vector2(x, y + 64), 620, "%d still on the old runways: %s" % [l.size(), ", ".join(l.slice(0, 5).map(func(a): return a.callsign))] if not l.is_empty() else "The last one has cleared the old runways", 21, UiKit.TEXT)
		if Sim.atis.get("stale", false): UiKit.label(self, Rect2(x, r.end.y - 44, 620, 32), "ATIS not recorded yet", 21, UiKit.WARN)
		return
	UiKit.label(self, Rect2(x, y, 900, 34), why if why != "" else ("Really change to this?" if review else "What would change"), 24, UiKit.ALERT if why != "" else UiKit.TEXT, UiKit.LEFT, true); y += 38
	var e := effects()
	for i in mini(e.size(), 5):
		var w := r.size.x - 48 if y <= r.end.y - 100 else 480.0 # the buttons start below the third line
		draw_circle(Vector2(x + 6, y + 16), 4.0, UiKit.WARN if e[i][1] == 1 else UiKit.DIM, true, -1.0, true); UiKit.label(self, Rect2(x + 22, y, w, 32), e[i][0], 21, UiKit.WARN if e[i][1] == 1 else UiKit.TEXT); y += 32
