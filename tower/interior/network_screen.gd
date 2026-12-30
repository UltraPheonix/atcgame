extends PanelCommon
## The computers of the tower on the systems desk: every machine with its load, temperature, copy and software, what the people lose when it
## stops, and the same orders as the service console downstairs with the same honest answers. Data: Game.building. Panel "sys_net" (1280 x 800).

const Touch := preload("res://tower/interior/power_screen.gd").Touch
const S := Building.Srv
const ROWS := [["net_a", "net_b"], ["radar_a", "radar_b"], ["flight_a", "flight_b"], ["voice_a", "voice_b"], ["surface"], ["wx"], ["record"], ["flow"], ["display"], ["camera"]]
const SAYS := ["Off", "Starting", "Running", "No answer", "Too hot", "Installing"]
const X := {"name": 60.0, "role": 262.0, "load": 392.0, "temp": 530.0, "copy": 612.0, "up": 700.0, "soft": 788.0}
const W_LIST := 876.0
const ROW := 41.0

var touch := Touch.new()
var picked := "radar_a"
var reply := []                          ## the answer to the last order: [text, kind]
var _reply_t := 0.0
var _logic: TowerConsole
var _temps := PackedVector2Array()       ## (time of the building in s, temperature of the room), the last ten minutes

func _b() -> Building: return Game.building as Building
func build() -> void: rate = 0.5; mouse_exited.connect(func(): touch.leave(); queue_redraw())
func fresh() -> void: reply = []; _logic = null; _temps.clear()

func tick(dt: float) -> void:
	_reply_t -= dt; if _reply_t <= 0.0: reply = []
	queue_redraw()

## The graph follows the time of the building and also the minutes in which nobody looks at this screen.
func _process(d: float) -> void:
	var b := _b()
	if b != null:
		if not _temps.is_empty() and b._time < _temps[-1].x: _temps.clear()
		if _temps.is_empty() or b._time >= _temps[-1].x + 5.0: _temps.append(Vector2(b._time, b.rack_temp))
		while _temps.size() > 1 and _temps[1].x < b._time - 600.0: _temps.remove_at(0)
	super(d)

func _gui_input(e: InputEvent) -> void:
	if touch.input(e): queue_redraw()
	if e is InputEventMouseButton: accept_event()

## Runs a line of the service console and shows its last answer.
func order(line: String) -> void:
	var b := _b(); if b == null: return
	if _logic == null or _logic.b != b: _logic = TowerConsole.new(b, Game.field)
	var a := _logic.run(line); if not a.is_empty(): reply = [str(a[-1].text).replace("Enter the same line again", "Touch again"), a[-1].kind]; _reply_t = 12.0
	queue_redraw()
func words(id: String) -> String: return id.replace("_", " ")

static func trouble(b: Building, id: String) -> bool: return b.servers[id].state in [S.FAULT, S.HOT] or b.servers[id].state == S.OFF and b.server_switch[id]
static func state_color(b: Building, id: String) -> Color:
	match b.servers[id].state:
		S.RUN: return UiKit.GOOD
		S.OFF: return UiKit.FAINT if not b.server_switch[id] else UiKit.ALERT
		S.BOOT, S.UPDATE: return UiKit.WARN
	return UiKit.ALERT

static func headline(b: Building) -> Array:
	if b == null: return ["No connection to the computers", UiKit.DIM, "They show up here as soon as a shift begins."]
	var lost: PackedStringArray = []; var thin: PackedStringArray = []; var fine := 0; var wait := 0
	for g in ROWS:
		var job := Building.job_of(g[0]); var n := 0
		for id in g: if b.running(id): n += 1; fine += 1; if b.info[id].release < b.info[id].newest: wait += 1
		if n == 0: lost.append(str(Building.JOB_NAME.get(job, job)))
		elif n < g.size(): thin.append(str(Building.JOB_NAME.get(job, job)))
	var all := Building.SERVERS.size()
	if b.network_ms() == INF: return ["The network is down", UiKit.ALERT, "Nothing reaches the screens until Network A or B runs again."]
	if not lost.is_empty(): return ["%s %s stopped" % [", ".join(lost), "has" if lost.size() == 1 else "have"], UiKit.ALERT, ("Without it" if lost.size() == 1 else "Without them") + ": %s." % Building.loss_of(ROWS.filter(func(g): return str(Building.JOB_NAME.get(Building.job_of(g[0]), "")) == lost[0])[0][0])]
	if b.rack_temp > 34.0: return ["The equipment room is getting hot: %d °C" % roundi(b.rack_temp), UiKit.WARN, "The computers switch themselves off at 46 °C. Check the cooling."]
	if not thin.is_empty(): return ["%s without a standby" % ", ".join(thin), UiKit.WARN, "It works, but one more failure would stop it."]
	return ["All %d computers are running" % all if fine == all else "%d of %d computers are running" % [fine, all], UiKit.GOOD, "New software is waiting for %d of them." % wait if wait > 0 else "Network answers in %d ms. Equipment room %.1f °C." % [roundi(b.network_ms()), b.rack_temp]]

func paint() -> void:
	touch.begin(); var b := _b(); var h := headline(b)
	draw_rect(Rect2(0, 0, size.x, 84), Color("0a151e")); draw_line(Vector2(0, 84), Vector2(size.x, 84), UiKit.LINE, 2.0); draw_circle(Vector2(36, 32), 9.0, h[1], true, -1.0, true)
	UiKit.label(self, Rect2(58, 9, 1070, 44), h[0], 30, UiKit.TEXT if h[1] == UiKit.GOOD else h[1], UiKit.LEFT, true); UiKit.label(self, Rect2(58, 48, 1070, 28), h[2], 19, UiKit.DIM)
	UiKit.label(self, Rect2(size.x - 130, 9, 110, 44), UiKit.clock(), 27, UiKit.TEXT, UiKit.RIGHT)
	if b == null: return
	_list(b); _detail(b, Rect2(908, 100, 352, 438)); _room(b, Rect2(908, 552, 352, 230))

func _list(b: Building) -> void:
	for c in [["name", "Computer"], ["role", "Role"], ["load", "Load"], ["temp", "Temp"], ["copy", "Copy"], ["up", "Up for"], ["soft", "Software"]]: UiKit.label(self, Rect2(X[c[0]], 92, 150, 26), c[1], 16, UiKit.FAINT)
	var y := 120.0
	for g in ROWS:
		var hgt: float = ROW * g.size(); UiKit.box(self, Rect2(16, y, W_LIST, hgt - 2), CARD, 5, UiKit.LINE, 1)
		for k in g.size(): _row(b, g[k], Rect2(17, y + k * ROW, W_LIST - 2, ROW - 3), k > 0)
		if g.size() == 2: _link(b, g, Vector2(35, y + ROW * 0.5 - 1))
		y += hgt + 8.5

## The bracket that ties a pair together: solid while the standby could take over at once.
func _link(b: Building, g: Array, p: Vector2) -> void:
	var both: bool = b.running(g[0]) and b.running(g[1]); var full: bool = both and minf(b.info[g[0]].sync, b.info[g[1]].sync) > 0.99; var col := Color(UiKit.GOOD, 0.6) if full else UiKit.WARN if both else UiKit.LINE2
	if full: draw_line(p + Vector2(0, 10), p + Vector2(0, ROW - 10), col, 2.0)
	else: for i in 4: draw_line(p + Vector2(0, 10 + i * 6), p + Vector2(0, 13 + i * 6), col, 2.0)

func _row(b: Building, id: String, r: Rect2, second: bool) -> void:
	var i: Dictionary = b.info[id]; var st: int = b.servers[id].state; var on := b.running(id); var hot := touch.area(r, func(): picked = id; reply = [], id); var col := state_color(b, id); var cy := r.position.y + r.size.y * 0.5
	if picked == id: UiKit.box(self, r, Color("16323f"), 4, UiKit.ACCENT, 1)
	elif hot: UiKit.box(self, r, UiKit.RAISED2, 4)
	if second and picked != id: draw_line(Vector2(X.name, r.position.y - 1), Vector2(r.end.x - 12, r.position.y - 1), Color(UiKit.LINE, 0.7), 1.0)
	draw_circle(Vector2(35, cy), 7.0, col if not trouble(b, id) or UiKit.blink(1.0) else col.darkened(0.6), true, -1.0, true)
	var cell := func(k: String, w: float, t: String, c: Color, bold := false): UiKit.label(self, Rect2(X[k], r.position.y, w, r.size.y), t, 19, c, UiKit.LEFT, bold)
	cell.call("name", 194.0, Building.SERVERS[id][0], UiKit.TEXT if on else UiKit.DIM)
	var leads: bool = b.server_for(Building.job_of(id)) == id; var pair := Building.partner(id) != ""
	cell.call("role", 124.0, SAYS[st] if not on else "Active" if leads and pair else "Standby" if pair else "Single", col if not on else UiKit.TEXT if leads else UiKit.DIM, leads and pair and on)
	var bar := Rect2(X.load, cy - 5, 72, 10); UiKit.box(self, bar, WELL, 3); if i.load > 0.02: UiKit.box(self, Rect2(bar.position, Vector2(maxf(4.0, bar.size.x * i.load), 10)), UiKit.ACCENT if i.load < 0.75 else UiKit.WARN, 3)
	UiKit.label(self, Rect2(X.load + 78, r.position.y, 50, r.size.y), "%d %%" % roundi(i.load * 100.0), 17, UiKit.DIM)
	cell.call("temp", 74.0, "%d °C" % roundi(i.temp), UiKit.TEXT if i.temp < 66.0 else UiKit.WARN if i.temp < 78.0 else UiKit.ALERT)
	if pair: cell.call("copy", 80.0, "Full" if i.sync > 0.99 else "%d %%" % roundi(i.sync * 100.0) if on else "None", UiKit.DIM if i.sync > 0.99 else UiKit.WARN)
	else: cell.call("copy", 80.0, "No pair", UiKit.FAINT)
	cell.call("up", 80.0, span(i.up) if on else "–", UiKit.DIM)
	cell.call("soft", 100.0, "R%d" % i.release + ("" if i.release >= i.newest else ", R%d" % i.newest), UiKit.DIM if i.release >= i.newest else UiKit.WARN)

static func span(s: float) -> String: return "%d days" % int(s / 86400.0) if s >= 172800.0 else "1 day" if s >= 86400.0 else "%d h" % int(s / 3600.0) if s >= 3600.0 else "%d min" % int(s / 60.0) if s >= 60.0 else "%d s" % int(s)

func _detail(b: Building, r: Rect2) -> void:
	card(r); var id := picked; var o := Building.partner(id); var st: int = b.servers[id].state; var x := r.position.x + 18; var w := r.size.x - 36
	UiKit.label(self, Rect2(x, r.position.y + 8, w, 36), Building.SERVERS[id][0], 25, UiKit.TEXT, UiKit.LEFT, true)
	var line: String = SAYS[st]
	if st == S.BOOT: line = "Starting, %d s left" % maxi(0, ceili(Building.SERVERS[id][2] - b.servers[id].t))
	elif st == S.UPDATE: line = "Installing, %d s left" % maxi(0, ceili(Building.SERVERS[id][2] * 2.5 - b.servers[id].t))
	elif st == S.OFF and b.server_switch[id]: line = "No power: breaker \"%s\"" % Building.CIRCUITS[Building.SERVERS[id][1]][0]
	UiKit.label(self, Rect2(x, r.position.y + 42, w, 28), line, 19, state_color(b, id))
	var on := b.running(id); var leads: String = b.server_for(Building.job_of(id)); UiKit.label(self, Rect2(x, r.position.y + 76, w, 24), "If this stops" if on else "Without it", 16, UiKit.FAINT)
	var safe: bool = o != "" and b.running(o) and b.info[o].sync > 0.99; var tale := "You lose %s." % Building.loss_of(id)
	if not on: tale = "%s does the work, but has no standby." % Building.SERVERS[leads][0] if leads != "" else "Missing now: %s." % Building.loss_of(id)
	elif leads != id and leads != "": tale = "%s goes on working, but has no standby." % Building.SERVERS[leads][0]
	elif safe: tale = "%s takes over at once." % Building.SERVERS[o][0]
	para(Vector2(x, r.position.y + 100), w, tale, 19, UiKit.TEXT, 1.32, 3)
	var bw := (w - 10) * 0.5; var by := r.position.y + 192; var arm: bool = not reply.is_empty() and "Touch again" in str(reply[0]); var n := words(id); var can: bool = b.running(id) and b.info[id].release < b.info[id].newest
	touch.button(self, Rect2(x, by, bw, 58), "Restart", order.bind("restart " + n), {"fs": 20, "off": not b.live(Building.SERVERS[id][1])})
	touch.button(self, Rect2(x + bw + 10, by, bw, 58), "Change over", order.bind("switch " + n), {"fs": 20, "off": o == ""})
	touch.button(self, Rect2(x, by + 68, bw, 58), "Install R%d" % b.info[id].newest, order.bind("update " + n), {"fs": 20, "off": not can, "on": can, "accent": UiKit.WARN})
	touch.button(self, Rect2(x + bw + 10, by + 68, bw, 58), "Switch off" if b.server_switch[id] else "Switch on", order.bind(("stop " if b.server_switch[id] else "start ") + n), {"fs": 20})
	var col: Color = UiKit.DIM if reply.is_empty() else {"ok": UiKit.GOOD, "warn": UiKit.WARN, "bad": UiKit.ALERT}.get(reply[1], UiKit.DIM)
	if arm: UiKit.box(self, Rect2(r.position.x + 8, by + 136, r.size.x - 16, 102), Color("2a2110"), 5, UiKit.WARN, 1)
	para(Vector2(x, by + 142), w, str(reply[0]) if not reply.is_empty() else "Changing over loses no picture once the standby has a full copy." if o != "" else "This computer has no standby.", 17, col, 1.35, 4)

func _room(b: Building, r: Rect2) -> void:
	card(r); var x := r.position.x + 18; var w := r.size.x - 36; var t := b.rack_temp; var col := UiKit.TEXT if t < 30.0 else UiKit.WARN if t < 40.0 else UiKit.ALERT
	var cool: bool = b.live("cooling") and not b.faults.has("cooling") and b.knobs.get("cooling_on", true) != false      # power, fault, and the switch on the unit itself
	UiKit.label(self, Rect2(x, r.position.y + 6, w, 28), "Equipment room", 18, UiKit.DIM); UiKit.label(self, Rect2(x, r.position.y + 6, w, 28), "Cooling on" if cool else "Cooling off", 18, UiKit.DIM if cool else UiKit.ALERT, UiKit.RIGHT)
	UiKit.label(self, Rect2(x, r.position.y + 34, w, 44), "%.1f °C" % t, 34, col, UiKit.LEFT, true); UiKit.label(self, Rect2(x, r.position.y + 40, w, 34), "Network %s" % ("down" if b.network_ms() == INF else "%d ms" % roundi(b.network_ms())), 18, UiKit.DIM if b.network_ms() < 30.0 else UiKit.WARN, UiKit.RIGHT)
	var g := Rect2(x + 34, r.position.y + 92, w - 34, 104); var top := 50.0; var low := 15.0
	for v: float in [20.0, 30.0, 40.0]: var y: float = g.end.y - (v - low) / (top - low) * g.size.y; draw_line(Vector2(g.position.x, y), Vector2(g.end.x, y), Color(UiKit.LINE, 0.7), 1.0); UiKit.label(self, Rect2(x, y - 9, 28, 18), "%d" % v, 14, UiKit.FAINT)
	var ys: float = g.end.y - (46.0 - low) / (top - low) * g.size.y; draw_dashed_line(Vector2(g.position.x, ys), Vector2(g.end.x, ys), Color(UiKit.ALERT, 0.7), 1.5, 6.0); UiKit.label(self, Rect2(g.position.x + 4, ys - 20, 220, 18), "Computers shut down", 14, Color(UiKit.ALERT, 0.85))
	var p := PackedVector2Array(); var now := Vector2(b._time, t); var tone := col if col != UiKit.TEXT else UiKit.ACCENT
	for q in _temps + PackedVector2Array([now]): p.append(Vector2(g.end.x - minf((now.x - q.x) / 600.0, 1.0) * g.size.x, g.end.y - clampf((q.y - low) / (top - low), 0.0, 1.0) * g.size.y))
	if p[-1].x - p[0].x > 1.0: draw_polyline(p, tone, 2.5, true)
	draw_circle(p[-1], 4.0, tone, true, -1.0, true)
	UiKit.label(self, Rect2(g.position.x, g.end.y + 5, 140, 20), "10 min ago", 14, UiKit.FAINT); UiKit.label(self, Rect2(g.end.x - 100, g.end.y + 5, 100, 20), "now", 14, UiKit.FAINT, UiKit.RIGHT)
