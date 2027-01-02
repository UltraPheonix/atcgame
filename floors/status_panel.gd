extends PanelCommon
## What is wrong in the building, what that costs, in which room, and what to do about it. One line for every machine comes from the works
## (systems/machines); without them the page says so and stays calm. ctx.area: all | computers | power | cameras | field. ctx.wide: the big one on the video
## wall, with a cut through the tower. "Send somebody" really sends the technician.

const Touch := preload("res://tower/interior/power_screen.gd").Touch
const AREAS := {"computers": ["computers", "cards", "fibre", "cooling_unit", "strings", "radio_sets"], "power": ["supply", "gen1", "gen2", "ups", "breakers", "strings", "transformer", "lines", "fuel_store", "chillers", "water"],
	"cameras": ["cams", "doors", "smoke", "fire_pump"], "field": ["masts", "cloud", "radar_station", "radar_drive", "radar_tx", "aerials", "transmitters", "radio_sets"]}
const TITLES := {"all": "Tower status", "computers": "Computer status", "power": "Power status", "cameras": "Building status", "field": "Radio, radar and weather"}
const LEVELS := ["12", "11", "10", "9", "8", "7", "B"]
const LEVEL_NAMES := {"12": "Cab", "11": "Radar room", "10": "Server hall", "9": "Monitoring", "8": "Break room", "7": "Office", "B": "Plant hall"}
const RANK := {"fault": 0, "warn": 1, "off": 2, "ok": 3}

var area := "all"
var wide := false
var touch := Touch.new()
var page := 0

func setup(ctx: Dictionary) -> void: super(ctx); area = ctx.get("area", "all"); wide = ctx.get("wide", false)
func build() -> void: rate = 0.5; mouse_exited.connect(func() -> void: touch.leave(); queue_redraw())
func fresh() -> void: page = 0
func _gui_input(e: InputEvent) -> void:
	if touch.input(e): queue_redraw()
	if e is InputEventMouseButton: accept_event()

# ------------------------------------------------------------------ the data
static func systems() -> Node: return Game.main.mods.get("systems") if Game.main != null and "mods" in Game.main else null
## Every line of this area, the worst first. Empty while nothing is known.
static func lines(of := "all") -> Array:
	var s := systems(); var src: Object = null
	if TowerFloors.it != null and TowerFloors.it.machines != null and TowerFloors.it.machines.has_method("status"): src = TowerFloors.it.machines
	elif s != null and s.get("works") != null: src = s.works
	if src == null: return []
	var o: Array = src.status().filter(func(l: Dictionary) -> bool: return of == "all" or l.id in AREAS[of])
	var k := 0; var keyed := []
	for l in o: keyed.append([RANK.get(l.state, 3) * 1000 + k, l]); k += 1
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return keyed.map(func(q: Array) -> Dictionary: return q[1])
static func bad(l: Dictionary) -> bool: return l.state in ["warn", "fault"]
static func color(state: String) -> Color: return {"fault": UiKit.ALERT, "warn": UiKit.WARN, "off": UiKit.FAINT}.get(state, UiKit.GOOD)
static func kind_of(l: Dictionary) -> String: return l.kind if l.get("kind", "") != "" else l.id
static func who(l: Dictionary) -> Dictionary:
	if BossBoard.on(): return BossBoard.who(l)
	var t: Variant = l.get("tech", {}); return t if t is Dictionary else {}
static func can_send(l: Dictionary) -> bool:
	if BossBoard.on(): return BossBoard.can_send(l)
	var s := systems(); return s != null and s.get("trouble") != null and s.trouble.has_method("technician_can") and s.trouble.technician_can(kind_of(l))
static func send(l: Dictionary) -> float:
	if BossBoard.on(): return BossBoard.send(l)
	return systems().trouble.send_technician(kind_of(l), "The technician", 0.6) if can_send(l) else -1.0
static func place(l: Dictionary) -> String: return "%s, %s" % ["Basement" if l.level == "B" else "Level " + str(l.level), str(l.room).to_lower()]

func _send(l: Dictionary) -> void:
	var s := send(l); Bus.toast.emit("The technician is on the way. About %d minutes." % maxi(1, ceili(s / 60.0)) if s > 0.0 else "Nobody can go there just now.", "info"); queue_redraw()

# ------------------------------------------------------------------ the page
func paint() -> void:
	touch.begin()
	if wide: _wide()
	else: _list()

func _headline(l: Array) -> Array:
	if l.is_empty(): return ["No reports yet", UiKit.DIM]
	var f := l.filter(func(q: Dictionary) -> bool: return q.state == "fault").size(); var w := l.filter(func(q: Dictionary) -> bool: return q.state == "warn").size()
	if f + w == 0: return ["Everything works", UiKit.GOOD]
	return ["%d %s" % [f + w, "thing needs a hand" if f + w == 1 else "things need a hand"], UiKit.ALERT if f > 0 else UiKit.WARN]

func _list() -> void:
	var l := lines(area); var h := _headline(l); var y := title_bar(TITLES[area], h[0], h[1]) + 16.0; var wrong := l.filter(bad); var fine := l.filter(func(q: Dictionary) -> bool: return not bad(q))
	if l.is_empty(): UiKit.label(self, Rect2(40, y, size.x - 80, size.y - y - 40), "The machines report here as soon as a shift begins.", 26, UiKit.DIM, UiKit.CENTER); return
	var room := int((size.y - y - 60.0 - 44.0 * ceili(minf(fine.size(), 6) / 2.0)) / 158.0); var pages := maxi(1, ceili(wrong.size() / float(maxi(1, room)))); page = clampi(page, 0, pages - 1)
	for q in wrong.slice(page * room, page * room + room): _problem(Rect2(20, y, size.x - 40, 148), q); y += 158.0
	if pages > 1: touch.button(self, Rect2(size.x - 220, y, 200, 44), "Next page  %d/%d" % [page + 1, pages], func() -> void: page = (page + 1) % pages; queue_redraw()); y += 54.0
	if fine.is_empty(): return
	UiKit.label(self, Rect2(24, y, 500, 30), "In order", 20, UiKit.DIM); y += 34.0
	var w := (size.x - 52.0) * 0.5; var roomy := wrong.is_empty(); var rh := 92.0 if roomy and fine.size() <= 12 else 40.0; var n := 0
	for q in fine:
		var r := Rect2(20 + (n % 2) * (w + 12), y + (n / 2) * (rh + 8), w, rh); n += 1
		if r.end.y > size.y - 8: break
		UiKit.box(self, r, CARD, 5, UiKit.LINE, 1); lamp(self, r.position + Vector2(24, 20), 7, color(q.state), q.state == "ok"); UiKit.label(self, Rect2(r.position + Vector2(44, 0), Vector2(w - 60, 40)), q.name, 21, UiKit.TEXT, UiKit.LEFT, roomy)
		if rh > 60.0: para(r.position + Vector2(44, 38), w - 60, q.text, 17, UiKit.DIM, 1.3, 2)
		else: UiKit.label(self, Rect2(r.position + Vector2(60 + UiKit.width(q.name, 21), 0), Vector2(w - 72 - UiKit.width(q.name, 21), 40)), q.text, 16, UiKit.FAINT, UiKit.RIGHT)

func _problem(r: Rect2, q: Dictionary, fs := 1.0) -> void:
	var c := color(q.state); UiKit.box(self, r, CARD.lerp(c, 0.07), 6, Color(c, 0.6), 1); draw_rect(Rect2(r.position, Vector2(6, r.size.y)), c)
	var x := r.position.x + 24.0; var y := r.position.y; var right := 210.0 * fs; var w := r.size.x - 48.0 - right
	UiKit.label(self, Rect2(x, y + 6 * fs, w, 34 * fs), q.name, int(26 * fs), UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(r.end.x - 420 * fs, y + 6 * fs, 404 * fs, 34 * fs), place(q), int(19 * fs), UiKit.ACCENT, UiKit.RIGHT)
	var t := para(Vector2(x, y + 40 * fs), w, "%s %s" % [q.text, q.cost], int(20 * fs), UiKit.TEXT, 1.3, 2)
	para(Vector2(x, maxf(t + 6 * fs, y + 98 * fs)), w, "Do: " + str(q.todo) if q.todo != "" else "It helps itself. Wait.", int(20 * fs), UiKit.WARN if q.todo != "" else UiKit.DIM, 1.2, 2)
	var b := Rect2(r.end.x - right - 4 * fs, r.end.y - 62 * fs, right - 12 * fs, 48 * fs); var t2 := who(q)
	if not t2.is_empty(): UiKit.label(self, b, ("%s works on it" % t2.who if t2.get("there", false) else "%s there in %s" % [t2.get("who", "Somebody") + " is", UiKit.mmss(maxf(0.0, float(t2.get("left", 0.0))))]), int(17 * fs), UiKit.GOOD, UiKit.RIGHT)
	elif can_send(q): touch.button(self, b, "Send somebody", _send.bind(q), {"fs": int(20 * fs)})

## Video wall: the whole tower as a cut, and the worst things beside it.
func _wide() -> void:
	var l := lines("all"); var h := _headline(l); draw_rect(Rect2(0, 0, size.x, 84), Color("0a151e")); draw_line(Vector2(0, 84), Vector2(size.x, 84), UiKit.LINE, 2.0)
	UiKit.label(self, Rect2(32, 0, 700, 84), "Tower status", 42, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(380, 0, 900, 84), h[0], 38, h[1], UiKit.LEFT, true); UiKit.label(self, Rect2(size.x - 232, 0, 200, 84), UiKit.clock(), 42, UiKit.TEXT, UiKit.RIGHT)
	var y := 100.0; var rh := (size.y - y - 16.0) / LEVELS.size(); var x1 := 1330.0
	for i in LEVELS.size():
		var lv: String = LEVELS[i]; var mine := l.filter(func(q: Dictionary) -> bool: return str(q.level) == lv); var r := Rect2(24, y + i * rh, x1 - 24, rh - 8); var c := UiKit.LINE
		for q in mine: if bad(q): c = color(q.state); break
		UiKit.box(self, r, CARD, 5, c, 2 if c != UiKit.LINE else 1); UiKit.label(self, Rect2(r.position + Vector2(14, 0), Vector2(86, r.size.y)), lv, 38, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(r.position + Vector2(86, 0), Vector2(220, r.size.y)), LEVEL_NAMES[lv], 25, UiKit.DIM)
		if mine.is_empty(): UiKit.label(self, Rect2(r.position + Vector2(310, 0), Vector2(600, r.size.y)), "No machines here" if not l.is_empty() else "Waiting for the shift", 21, UiKit.FAINT)
		mine.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name < b.name)
		var per := 4 if mine.size() <= 8 else ceili(mine.size() / 2.0); var cw := (r.size.x - 316.0) / per
		for k in mine.size():
			var q: Dictionary = mine[k]; var two := mine.size() > per; var p := r.position + Vector2(316 + (k % per) * cw, (r.size.y * (0.29 if k < per else 0.71)) if two else r.size.y * 0.5); var fs := 22 if per <= 5 else 18
			lamp(self, p + Vector2(6, 0), 8, color(q.state), q.state != "off"); UiKit.label(self, Rect2(p + Vector2(24, -20), Vector2(cw - 30, 40)), q.name, fs, UiKit.TEXT if not bad(q) else color(q.state), UiKit.LEFT, bad(q))
		if BossBoard.on(): BossBoard.on_floor(self, lv, r)
	var wrong := l.filter(bad); var x := x1 + 24.0; var w := size.x - x - 24.0
	if wrong.is_empty():
		var c := Vector2(x + w * 0.5, y + 210); draw_arc(c, 84, 0, TAU, 64, Color(h[1], 0.8), 8.0, true); if not l.is_empty(): UiKit.tick(self, c, 44, UiKit.GOOD, 12.0)
		UiKit.label(self, Rect2(x, y + 330, w, 50), "Nothing to repair" if not l.is_empty() else "The machines report here as soon as a shift begins", 32, UiKit.TEXT, UiKit.CENTER, true)
		if not l.is_empty(): UiKit.label(self, Rect2(x, y + 380, w, 40), "%d machines report every second" % l.size(), 24, UiKit.DIM, UiKit.CENTER)
		return
	for i in mini(3, wrong.size()): _problem(Rect2(x, y + i * 200.0, w, 190), wrong[i], 1.26)
	if wrong.size() > 3: UiKit.label(self, Rect2(x, size.y - 34, w, 30), "and %d more: see the lists at the desks" % (wrong.size() - 3), 21, UiKit.DIM, UiKit.CENTER)
