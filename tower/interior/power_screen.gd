extends PanelCommon
## The electricity of the tower on the systems desk: where the power comes from, which way it flows and what hangs on it. Everything on the
## diagram can be touched: sources, the main breaker, the transfer switch, the batteries and every circuit. What would take away a radio, a
## desk or the runway lights asks a second time. Data: Game.building (systems/building.gd).

const COL := {"mains": Color("58c7e8"), "gen": Color("ff9d4d"), "gen2": Color("c79bff"), "solar": Color("ffd257"), "battery": Color("6fdc8c"), "": Color("35536a")}
const SHORT := {
	"cab_lights": "Cab lights", "radar_lights": "Radar room", "sockets": "Sockets", "hvac_cab": "Cab air", "glass_heat": "Window heat", "lift": "Lift", "outside": "Outside", "blinds": "Sun shades", "big_screens": "Wall screens", "deck_lights": "Deck lights",
	"lights_n": "Rwy 09L/27R", "lights_s": "Rwy 09R/27L", "lights_twy": "Taxiways", "lights_als": "Approach", "beacon": "Beacon", "radio_main": "Main radios", "radio_stby": "Standby radio", "cooling": "Cooling", "lamps": "Desk lamps", "ups_in": "Charger",
	"rack_a": "Rack A", "rack_b": "Rack B", "rack_c": "Rack C", "desk_del": "Delivery", "desk_gnd": "Ground", "desk_twr": "Tower", "desk_app": "Approach", "desk_ramp": "Ramp", "desk_ops": "Flow desk", "desk_boss": "Boss desk", "shared": "Weather", "alarms": "Alarms", "sensors": "Sensors",
}
const RISK := {
	"rack_a": "Half of the computers stop. The others must do all the work.", "rack_b": "Half of the computers stop. The others must do all the work.", "rack_c": "The flow desk, the wall screens and the cameras stop.",
	"desk_del": "The Delivery desk goes dark.", "desk_gnd": "The Ground desk goes dark.", "desk_twr": "The Tower desk goes dark.", "desk_app": "The Approach desk goes dark.", "desk_ramp": "The Ramp desk goes dark.",
	"desk_ops": "The flow desk and this very screen go dark.", "desk_boss": "The screens of the boss desk go dark. Its phones and alarm keys still work.", "shared": "The weather and lighting screens go dark.", "alarms": "The alarm panel goes dark.", "lights_n": "Runway 09L/27R loses its lights.", "lights_s": "Runway 09R/27L loses its lights.",
	"cooling": "The computers get too hot in about six minutes.", "ups_in": "The computers then live on the batteries.",
}
const BOARDS := [["MAIN", "Everyday", "off in a power cut", 5], ["ESS", "Essential", "the generators carry this", 5], ["UPS", "Computers", "no break: the batteries bridge every gap", 6]]
const ROW_Y := [108.0, 312.0, 516.0]
const ROW_H := 190.0
const BX := 600.0                       ## left edge of the boards
const GEN_SAYS := ["Stopped", "Cranking", "Warming up", "Running", "Cooling down", "Did not start"]
const ARM_S := 5.0

## Touch areas made while painting: button() draws and registers, input() finds the one under the finger. Shared by the screens in this folder.
class Touch extends RefCounted:
	var hits: Array = []                 ## [Rect2, Callable, name]: the name lets a test find its button
	var at := Vector2(-1, -1)
	var down := -1
	func begin() -> void: hits.clear()
	func area(r: Rect2, act: Callable, name_ := "") -> bool: hits.append([r, act, name_]); return r.has_point(at)
	func find(name_: String) -> Vector2:
		for h in hits: if h[2] == name_: return (h[0] as Rect2).get_center()
		return Vector2(-1, -1)
	func button(ci: CanvasItem, r: Rect2, text: String, act: Callable, o := {}) -> void:
		var off: bool = o.get("off", false); var on: bool = o.get("on", false); var accent: Color = o.get("accent", UiKit.ACCENT); var hot := false
		if not off: hot = area(r, act, text)
		var bg := accent.darkened(0.72 if not hot else 0.62) if on else UiKit.RAISED2 if hot else UiKit.RAISED
		if off: bg = Color(UiKit.RAISED, 0.4)
		UiKit.box(ci, r, bg, 6, accent if on else Color(UiKit.LINE, 0.7) if off else UiKit.LINE2, 2 if on else 1)
		UiKit.label(ci, r.grow_individual(-6, 0, -6, 0), text, o.get("fs", 19), UiKit.FAINT if off else Color("f2fbff") if on else UiKit.TEXT, UiKit.CENTER, on)
	## True when the picture must be drawn again.
	func input(e: InputEvent) -> bool:
		if not e is InputEventMouse: return false
		var was := _under(); at = e.position; var now := _under()
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: down = now
			else:
				var hit := down; down = -1
				if hit >= 0 and hit == now: UiKit.click(); (hits[hit][1] as Callable).call()
			return true
		return was != now
	func leave() -> bool: at = Vector2(-1, -1); down = -1; return true
	func _under() -> int:
		for i in range(hits.size() - 1, -1, -1): if (hits[i][0] as Rect2).has_point(at): return i
		return -1

var touch := Touch.new()
var armed := ""                         ## what waits for the second touch
var info := ""                          ## circuit id or name whose story stands bottom right
var _arm_t := 0.0
var _wires: Control
var _slow := 0.0
var _seen := ""                          ## what the page showed last: a change is drawn at once, numbers once a second

func _b() -> Building: return Game.building as Building

func build() -> void:
	_wires = Control.new(); _wires.size = size; _wires.mouse_filter = Control.MOUSE_FILTER_IGNORE; _wires.draw.connect(_draw_wires); add_child(_wires)
	mouse_exited.connect(func(): touch.leave(); queue_redraw())

func fresh() -> void: armed = ""; info = ""

func tick(dt: float) -> void:
	if armed != "":
		_arm_t -= dt
		if _arm_t <= 0.0: armed = ""; _slow = 0.0
	_wires.queue_redraw(); _slow -= dt; var b := _b()
	var now := "" if b == null else "%s%s%d%d%s%s" % [b.source(), b.mains, b.gen, b.gen2, b.shed, b.breakers.values()]
	if _slow <= 0.0 or now != _seen: _seen = now; _slow = 0.5 if b != null and Building.Gen.FAILED in [b.gen, b.gen2] else 1.0; queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if touch.input(e): queue_redraw()
	if e is InputEventMouseButton: accept_event()

# ------------------------------------------------------------------ what a touch does
## Runs act at once, or after a second touch when risk says what it would cost.
func ask(id: String, risk: String, act: Callable) -> void:
	info = id
	if risk != "" and armed != id: armed = id; _arm_t = ARM_S; UiKit.click("error"); return
	armed = ""; act.call()

static func risk_of(b: Building, c: String) -> String:
	if not b.live(c): return ""
	if c == "radio_main" or c == "radio_stby":
		var which := "MAIN" if c == "radio_main" else "STANDBY"; var who := Airport.POSITIONS.filter(func(p): return b.radio_sel[p] == which)
		return "" if who.is_empty() else "%s can no longer talk to pilots." % ("Every desk" if who.size() == Airport.POSITIONS.size() else ", ".join(who.map(func(p): return str(Airport.POSITION_NAMES[p]))))
	return RISK.get(c, "")

func touch_circuit(c: String) -> void:
	var b := _b(); if b == null: return
	if b.breakers[c] == "on": ask(c, risk_of(b, c), func(): b.set_breaker(c, false))
	else: info = c; armed = ""; b.set_breaker(c, true)

func touch_gen(second: bool, mode: String) -> void:
	var b := _b(); if b == null: return
	var carries := b.source() == ("gen2" if second else "gen"); var id := "gen2" if second else "gen"
	ask(id + mode, "It is carrying the tower now." if mode == "OFF" and carries and not b.mains else "", func(): b.set_gen2_mode(mode) if second else b.set_gen_mode(mode))
func touch_reset(second: bool) -> void:
	var b := _b(); if b == null: return
	if second: b.reset_gen2()
	else: b.reset_gen()

func touch_transfer() -> void:
	var b := _b(); if b == null: return
	var to: String = {"AUTO": "MAINS", "MAINS": "GEN", "GEN": "AUTO"}[b.transfer]
	var dead := to == "MAINS" and not b.mains or to == "GEN" and not Building.turning(b.gen) and not Building.turning(b.gen2)
	ask("transfer", "There is no power on that side." if dead else "", func(): b.set_transfer(to))

# ------------------------------------------------------------------ words
## How long the batteries last, the same words on every screen
static func minutes(b: Building) -> String: var m := roundi(minf(b.ups_minutes(), 999.0)); return "1 minute" if m == 1 else "%d minutes" % m
## [headline, colour, the line below]
static func headline(b: Building) -> Array:
	if b == null: return ["No connection to the tower", UiKit.DIM, "The electricity shows up here as soon as a shift begins."]
	var src := b.source(); var left := minutes(b); var more: PackedStringArray = []
	var rest := func(): return "  ".join(more)
	if src == "":
		var start := b.gen in [Building.Gen.CRANK, Building.Gen.WARM]; var start2 := b.gen2 in [Building.Gen.CRANK, Building.Gen.WARM]
		if start or start2: return ["The electricity is gone. Generator %d is starting." % (1 if start else 2), UiKit.WARN, "The computers run on the batteries for up to %s." % left]
		if b.gen == Building.Gen.FAILED and b.gen2 == Building.Gen.FAILED: more.append("Neither generator started: press Reset on one of them.")
		elif b.mains and not b.main_breaker: more.append("The main breaker is off: switch it on again.")
		elif b.mains and b.transfer != "AUTO": more.append("The transfer switch lies on the wrong side.")
		elif b.gen == Building.Gen.FAILED: more.append("Generator 1 did not start.")
		return ["No supply. The batteries last %s." % left, UiKit.ALERT, rest.call() if not more.is_empty() else "Start a generator."]
	if src != "mains":
		var gone: PackedStringArray = []
		if not b.board.MAIN: gone.append("air conditioning, lift and wall screens")
		for c in b.shed: gone.append(String(Building.CIRCUITS[c][0]).to_lower())
		var t := "Generator %d is carrying the tower." % (2 if src == "gen2" else 1)
		if b.mains: return [t, UiKit.WARN, "The outside line is there. Put the transfer switch on AUTO to go back."]
		return [t, UiKit.WARN, "Off for now: %s." % ", ".join(gone) if not gone.is_empty() else "Everything important works."]
	more.append("If the outside line fails, the batteries last %s." % left)
	for c in b.breakers:
		if b.breakers[c] == "tripped": return ["A breaker has tripped: %s." % Building.CIRCUITS[c][0], UiKit.WARN, "Touch it to switch it on again."]
	if b.mains_volts < 370.0: return ["On mains, but the voltage is low: %d volts." % roundi(b.mains_volts), UiKit.WARN, "Lamps get dim. A generator on RUN and the transfer switch on GEN keep the computers safe."]
	if b.gen == Building.Gen.FAILED or b.gen2 == Building.Gen.FAILED: return ["On mains. Generator %d needs a reset." % (1 if b.gen == Building.Gen.FAILED else 2), UiKit.WARN, "It did not start the last time."]
	if b.transfer != "AUTO" or b.gen_mode == "OFF": return ["On mains, but the backup is not on AUTO.", UiKit.WARN, "In a power cut nobody would start it for you."]
	var out: Array = b.breakers.keys().filter(func(c): return b.breakers[c] == "off")
	if not out.is_empty(): return ["On mains. %s switched off." % ("One circuit is" if out.size() == 1 else "%d circuits are" % out.size()), UiKit.TEXT, rest.call()]
	if b.gen2_mode == "OFF": more.append("Generator 2 starts by hand.")
	return ["On mains. Everything normal.", UiKit.GOOD, rest.call()]

func _story() -> Array:                 # [title, text, colour] for the card bottom right
	var b := _b()
	if armed != "":
		var what: String = Building.CIRCUITS[armed][0] if Building.CIRCUITS.has(armed) else {"main": "Main breaker", "transfer": "Transfer switch", "ups": "Battery switch", "genOFF": "Generator 1", "gen2OFF": "Generator 2"}.get(armed, "")
		var why: String = risk_of(b, armed) if Building.CIRCUITS.has(armed) else {"main": "The everyday board goes dark, and a generator will not start by itself.", "transfer": "There is no power on that side.", "ups": "All computers and desks go dark, this one too."}.get(armed, "It is carrying the tower now.")
		return [what, why + " Touch it again to do it.", UiKit.WARN]
	if Building.CIRCUITS.has(info):
		var c: Array = Building.CIRCUITS[info]; var t := ""
		if b.shed.has(info): t = "Dropped by itself: generator 2 is too small for everything. It comes back when there is room."
		elif b.breakers[info] == "off": t = "Switched off by hand. Touch it to switch it on."
		elif b.breakers[info] == "tripped": t = "The breaker jumped out. Touch it to switch it on again."
		elif not b.live(info): t = "Its breaker is on, but this board has no power now."
		else: t = "Working, %.1f kW." % b._draw(info)
		return [c[0], t, UiKit.TEXT]
	return ["Good to know", "Touch a breaker to switch it. Those that would silence a radio or darken a desk ask you twice.", UiKit.TEXT]

# ------------------------------------------------------------------ the page
func paint() -> void:
	touch.begin(); var b := _b(); var h := headline(b)
	draw_rect(Rect2(0, 0, size.x, 94), Color("0a151e")); draw_line(Vector2(0, 94), Vector2(size.x, 94), UiKit.LINE, 2.0)
	draw_circle(Vector2(42, 34), 10.0, h[1], true, -1.0, true)
	UiKit.label(self, Rect2(68, 10, 1340, 48), h[0], 34, UiKit.TEXT if h[1] == UiKit.GOOD else h[1], UiKit.LEFT, true); UiKit.label(self, Rect2(68, 54, 1340, 32), h[2], 21, UiKit.DIM)
	UiKit.label(self, Rect2(size.x - 144, 10, 120, 48), UiKit.clock(), 30, UiKit.TEXT, UiKit.RIGHT)
	if b == null: return
	_sources(b)
	for i in 3: _board(b, i)
	_graph(b, Rect2(24, 724, 976, 160)); _footer(b, Rect2(1016, 724, 560, 160))

func _source_card(r: Rect2, name_: String, says: String, col: Color, active: bool, says_col := UiKit.DIM) -> void:
	UiKit.box(self, r, CARD if active else Color("09131b"), 8, UiKit.mix(UiKit.LINE, col, 0.5) if active else UiKit.LINE, 1)
	UiKit.box(self, Rect2(r.position + Vector2(8, 10), Vector2(6, r.size.y - 20)), col if active else Color(col, 0.28), 3)
	UiKit.label(self, Rect2(r.position + Vector2(26, 5), Vector2(150, 36)), name_, 22, UiKit.TEXT, UiKit.LEFT, true)
	UiKit.label(self, Rect2(r.position + Vector2(156, 5), Vector2(r.size.x - 170, 36)), says, 19, says_col, UiKit.RIGHT)

func _bar(r: Rect2, v: float, col: Color) -> void:
	UiKit.box(self, r, WELL, 5); if v > 0.01: UiKit.box(self, Rect2(r.position, Vector2(maxf(10.0, r.size.x * clampf(v, 0.0, 1.0)), r.size.y)), col, 5)

func _sources(b: Building) -> void:
	var src := b.source(); var w := 320.0; var m: Color = COL.mains
	var r := Rect2(24, ROW_Y[0], w, 90); var kw := b.mains_kw()
	_source_card(r, "Outside line", "%d V" % roundi(b.mains_volts) if b.mains else "No power", m, b.mains, UiKit.ALERT if not b.mains else UiKit.WARN if b.mains_volts < 370.0 else UiKit.DIM)
	_bar(Rect2(50, r.position.y + 54, 168, 14), kw / Building.MAINS_LIMIT, m if kw < Building.MAINS_LIMIT * 0.93 else UiKit.WARN); UiKit.label(self, Rect2(228, r.position.y + 44, 106, 34), "%d kW" % roundi(kw), 20, UiKit.TEXT, UiKit.RIGHT)
	r = Rect2(24, ROW_Y[0] + 100, w, 90)
	_source_card(r, "Solar roof", "Sun is down" if b.sun_kw() < 0.05 else "Bright" if b.solar_kw > 10.0 else "Cloudy" if b.cover > 0.6 else "Low sun", COL.solar, b.solar_kw > 0.05)
	_bar(Rect2(50, r.position.y + 54, 168, 14), b.solar_kw / Building.SOLAR_KW, COL.solar); UiKit.label(self, Rect2(228, r.position.y + 44, 106, 34), "%.1f kW" % b.solar_kw, 20, UiKit.TEXT, UiKit.RIGHT)
	for i in 2:
		var two := i == 1; var st: Building.Gen = b.gen2 if two else b.gen; var mode: String = b.gen2_mode if two else b.gen_mode; var id := "gen2" if two else "gen"; var top := Building.GEN2_LIMIT if two else Building.GEN_LIMIT
		var fuel := (b.fuel2 / Building.TANK2_L if two else b.fuel / Building.TANK_L); var on: bool = src == id; r = Rect2(24, ROW_Y[1] + i * 100, w, 90)
		var says: String = "%d of %d kW" % [roundi(b.gen2_kw() if two else b.gen_kw()), roundi(top)] if on else GEN_SAYS[st]
		if st == Building.Gen.OFF: says = "Fuel %d %%" % roundi(fuel * 100.0)
		_source_card(r, "Generator %d" % (i + 1), says, COL[id], st in [Building.Gen.CRANK, Building.Gen.WARM, Building.Gen.RUN, Building.Gen.COOL], UiKit.ALERT if st == Building.Gen.FAILED else UiKit.WARN if fuel < 0.2 else UiKit.DIM)
		var modes := ["OFF", "AUTO", "RUN"]; var n := 4 if st == Building.Gen.FAILED else 3; var bw := (w - 26.0 - 12.0 - (n - 1) * 6.0) / n
		for k in 3:
			var bid := id + str(modes[k])
			touch.button(self, Rect2(50 + k * (bw + 6), r.position.y + 42, bw, 40), "Sure?" if armed == bid else modes[k], touch_gen.bind(two, modes[k]), {"on": mode == modes[k], "accent": UiKit.WARN if armed == bid else COL[id], "fs": 18})
		if n == 4: touch.button(self, Rect2(50 + 3 * (bw + 6), r.position.y + 42, bw, 40), "Reset", touch_reset.bind(two), {"on": UiKit.blink(1.0), "accent": UiKit.ALERT, "fs": 18})
	# batteries: two cabinets that are always equally full while they are connected
	r = Rect2(24, ROW_Y[2], w, ROW_H); var use := b.on_battery(); var low := b.ups_minutes() < 8.0; var bc: Color = COL.battery if not low else UiKit.ALERT
	_source_card(r, "Batteries", "In use" if use else "Charging" if b._draw("ups_in") > 0.5 and b.live("ups_in") else "Full" if b.ups_share() > 0.98 else "Waiting", bc, true, UiKit.WARN if use else UiKit.DIM)
	UiKit.text(self, Vector2(50, r.position.y + 92), "%d" % roundi(minf(b.ups_minutes(), 999.0)), 50, UiKit.TEXT if not low else UiKit.ALERT, true); var tw := UiKit.width("%d" % roundi(minf(b.ups_minutes(), 999.0)), 50, true)
	UiKit.text(self, Vector2(58 + tw, r.position.y + 92), minutes(b).get_slice(" ", 1), 21, UiKit.DIM)
	for k in 2:
		var on2: bool = b.ups_on if k == 0 else b.ups2_on; var share := b.ups_share() if k == 0 or b.ups2_on else b.ups2_charge; var cab := Rect2(232 + k * 50, r.position.y + 48, 40, 74)
		UiKit.box(self, cab, WELL, 5, UiKit.LINE2 if on2 else UiKit.LINE, 2); draw_rect(Rect2(cab.position + Vector2(13, -5), Vector2(14, 5)), UiKit.LINE2 if on2 else UiKit.LINE)
		var seg := 6; for q in seg: if share * seg > q + 0.05: UiKit.box(self, Rect2(cab.position.x + 6, cab.end.y - 6 - (q + 1) * 10.6, 28, 8.4), bc if on2 else Color(bc, 0.3), 2)
	touch.button(self, Rect2(50, r.end.y - 52, 136, 42), "Sure?" if armed == "ups" else "Battery 1", ask.bind("ups", "x" if b.ups_on else "", func(): b.set_ups(not b.ups_on)), {"on": b.ups_on, "accent": UiKit.WARN if armed == "ups" else COL.battery, "fs": 18})
	touch.button(self, Rect2(194, r.end.y - 52, 138, 42), "Battery 2", func(): info = ""; b.set_ups2(not b.ups2_on), {"on": b.ups2_on, "accent": COL.battery, "fs": 18})
	# the two switches in the middle
	_middle(b)

func _middle(b: Building) -> void:
	var r := Rect2(396, ROW_Y[0] + 17, 84, 56); var on := b.main_breaker; var hot := touch.area(r.grow(8), ask.bind("main", "x" if on else "", func(): b.set_main_breaker(not on)))
	UiKit.box(self, r, UiKit.RAISED2 if hot else UiKit.RAISED, 8, UiKit.WARN if armed == "main" else COL.mains if on and b.mains else UiKit.LINE2, 2)
	UiKit.label(self, r, "Sure?" if armed == "main" else "Main" if on else "Main off", 18, UiKit.TEXT if on else UiKit.WARN, UiKit.CENTER, true)
	r = Rect2(410, ROW_Y[1] + 26, 118, 138); var by_hand := b.transfer != "AUTO"; hot = touch.area(r, touch_transfer)
	UiKit.box(self, r, UiKit.RAISED2 if hot else UiKit.RAISED, 8, UiKit.WARN if by_hand or armed == "transfer" else UiKit.LINE2, 2)
	UiKit.label(self, Rect2(r.position + Vector2(0, 104), Vector2(r.size.x, 30)), "Sure?" if armed == "transfer" else {"AUTO": "Auto", "MAINS": "Mains", "GEN": "Generator"}[b.transfer], 18, UiKit.WARN if by_hand else UiKit.TEXT, UiKit.CENTER, true)

## The contacts of the transfer switch: mains on top, the generators on the left.
const T_OUT := Vector2(514, 391)
const T_IN := {"mains": Vector2(470, 352), "gen": Vector2(424, 368), "gen2": Vector2(424, 412)}

func _board(b: Building, i: int) -> void:
	var d: Array = BOARDS[i]; var r := Rect2(BX, ROW_Y[i], size.x - 24 - BX, ROW_H); var on: bool = b.board[d[0]]; var src := _feeds(b, d[0]); var col: Color = COL[src]
	UiKit.box(self, r, CARD, 8, UiKit.LINE, 1); UiKit.box(self, Rect2(r.position + Vector2(8, 10), Vector2(6, r.size.y - 20)), col if on else Color(UiKit.ALERT, 0.8), 3)
	UiKit.label(self, Rect2(r.position + Vector2(28, 6), Vector2(150, 34)), d[1], 23, UiKit.TEXT, UiKit.LEFT, true); UiKit.label(self, Rect2(r.position + Vector2(28 + UiKit.width(d[1], 23, true) + 16, 6), Vector2(480, 34)), d[2], 18, UiKit.FAINT)
	var kw := 0.0
	for c in Building.CIRCUITS: if Building.CIRCUITS[c][1] == d[0] and b.live(c): kw += b._draw(c)
	UiKit.label(self, Rect2(r.end.x - 260, r.position.y + 6, 244, 34), "%.1f kW" % kw if on else "No power", 21, UiKit.TEXT if on else UiKit.ALERT, UiKit.RIGHT, true)
	var ids: Array = Building.CIRCUITS.keys().filter(func(c): return Building.CIRCUITS[c][1] == d[0]); var n: int = maxi(d[3], ceili(ids.size() / 2.0)); var w := (r.size.x - 28.0 - 12.0 - (n - 1) * 8.0) / n      # never a third row: under it stands the graph
	for k in ids.size(): _tile(b, ids[k], Rect2(r.position.x + 28 + (k % n) * (w + 8), r.position.y + 44 + (k / n) * 70, w, 62), col)

## The source whose colour a board wears
func _feeds(b: Building, board: String) -> String:
	if not b.board[board]: return ""
	if board == "MAIN": return "mains"
	if board == "UPS" and b.on_battery(): return "battery"
	return b.source()

func _tile(b: Building, c: String, r: Rect2, col: Color) -> void:
	var st: String = b.breakers[c]; var live := b.live(c); var dropped := b.shed.has(c); var arm := armed == c; var hot := touch.area(r, touch_circuit.bind(c), c)
	var edge := UiKit.WARN if arm or st == "tripped" and UiKit.blink(1.0) else COL.gen2 if dropped else UiKit.LINE2 if hot else UiKit.LINE
	UiKit.box(self, r, Color("3a2c10") if arm else UiKit.RAISED2 if hot else UiKit.RAISED if live else Color("0a141c"), 6, edge, 2 if arm or dropped or st == "tripped" else 1)
	# the little lever: up is on
	var l := Rect2(r.position + Vector2(9, 13), Vector2(17, 36)); UiKit.box(self, l, WELL, 5, Color(UiKit.LINE, 0.8), 1); var up := st == "on"
	UiKit.box(self, Rect2(l.position + Vector2(3, 3 if up else (17 if st == "off" else 10)), Vector2(11, 16)), (col if live else Color(UiKit.DIM, 0.6)) if up else UiKit.WARN if st == "tripped" else UiKit.FAINT, 3)
	var tx := r.position.x + 36; var tw := r.size.x - 42
	UiKit.label(self, Rect2(tx, r.position.y + 6, tw, 28), SHORT[c], 19, UiKit.TEXT if live else UiKit.DIM)
	var word := "Touch again" if arm else "Tripped" if st == "tripped" else "Off" if st == "off" else "Dropped" if dropped else "No power" if not live else "Idle" if b._draw(c) < 0.05 else "%.1f kW" % b._draw(c)
	UiKit.label(self, Rect2(tx, r.position.y + 32, tw, 24), word, 17, UiKit.WARN if arm or st in ["tripped", "off"] else COL.gen2 if dropped else UiKit.DIM if live else UiKit.FAINT)

# ------------------------------------------------------------------ the last ten minutes
func _graph(b: Building, r: Rect2) -> void:
	UiKit.box(self, r, CARD, 8, UiKit.LINE, 1); UiKit.label(self, Rect2(r.position + Vector2(18, 6), Vector2(420, 28)), "Last ten minutes", 19, UiKit.DIM)
	var g := Rect2(r.position + Vector2(70, 40), Vector2(r.size.x - 96, 72)); var bat := Rect2(g.position.x, g.end.y + 13, g.size.x, 8); var top := 100.0
	for v: float in [0.0, 50.0, 100.0]: var y: float = g.end.y - g.size.y * v / top; draw_line(Vector2(g.position.x, y), Vector2(g.end.x, y), Color(UiKit.LINE, 0.7), 1.0); UiKit.label(self, Rect2(r.position.x + 8, y - 10, 52, 20), "%d" % v if v < 100.0 else "100 kW", 14, UiKit.FAINT, UiKit.RIGHT)
	UiKit.label(self, Rect2(r.position.x + 8, bat.position.y - 7, 52, 22), "Battery", 14, UiKit.FAINT, UiKit.RIGHT)
	for t in [[0.0, "10 min ago", UiKit.LEFT], [0.5, "5", UiKit.CENTER], [1.0, "now", UiKit.RIGHT]]: UiKit.label(self, Rect2(g.position.x + g.size.x * t[0] - (0.0 if t[0] == 0.0 else 60.0 if t[0] == 0.5 else 120.0), r.end.y - 25, 120, 20), t[1], 14, UiKit.FAINT, t[2])
	var hist := b.history; var n := hist.size(); if n < 1: return
	var step: float = g.size.x / (Building.HISTORY_N - 1); var x0 := g.end.x - (n - 1) * step; var base := PackedFloat32Array(); base.resize(n)
	for k in ["mains", "gen", "gen2", "solar"]:
		var i := 0
		while i < n:                     # one polygon for every stretch in which this source gives something
			if hist[i][k] <= 0.05: i += 1; continue
			var j := i; var up := PackedVector2Array(); var low := PackedVector2Array()
			while j < n and hist[j][k] > 0.05:
				var x := x0 + j * step; var y1 := g.end.y - g.size.y * minf(1.0, (base[j] + hist[j][k]) / top)
				low.append(Vector2(x, g.end.y - g.size.y * minf(1.0, base[j] / top))); up.append(Vector2(x, y1)); j += 1
			if up.size() == 1: up.append(up[0] + Vector2(maxf(2.0, step), 0)); low.append(low[0] + Vector2(maxf(2.0, step), 0))
			low.reverse(); draw_colored_polygon(up + low, Color(COL[k], 0.42)); draw_polyline(up, COL[k], 2.0, true); i = j
		for q in n: base[q] += hist[q][k]
	for q in n: var x := x0 + q * step; draw_rect(Rect2(x, bat.position.y, minf(step + 0.6, g.end.x - x), bat.size.y), Color(COL.battery if hist[q].battery > 0.25 else UiKit.ALERT, 0.25 + 0.65 * hist[q].battery))
	var lx := r.end.x - 18.0
	for e in [["solar", "Solar"], ["gen2", "Generator 2"], ["gen", "Generator 1"], ["mains", "Outside line"]]:
		var w := UiKit.width(e[1], 16); lx -= w; UiKit.text(self, Vector2(lx, r.position.y + 26), e[1], 16, UiKit.DIM); lx -= 18; draw_circle(Vector2(lx + 6, r.position.y + 20), 5.0, COL[e[0]], true, -1.0, true); lx -= 18

func _footer(_building: Building, r: Rect2) -> void:
	var s := _story(); UiKit.box(self, r, CARD if s[2] == UiKit.TEXT else Color("2a2110"), 8, UiKit.LINE if s[2] == UiKit.TEXT else UiKit.WARN, 1)
	UiKit.label(self, Rect2(r.position + Vector2(20, 10), Vector2(r.size.x - 40, 36)), s[0], 24, s[2], UiKit.LEFT, true); para(r.position + Vector2(20, 72), r.size.x - 40, s[1], 21, UiKit.TEXT if s[2] != UiKit.TEXT else UiKit.DIM, 1.4, 3)

# ------------------------------------------------------------------ moving electricity
func _draw_wires() -> void:
	var b := _b(); if b == null: return
	var src := b.source(); var y0: float = ROW_Y[0] + 45; var y1 := T_OUT.y; var sun := b.solar_used()
	_wire([Vector2(344, y0), Vector2(396, y0)], "mains" if b.mains else "", b.mains_kw())
	_wire([Vector2(480, y0), Vector2(BX, y0)], "mains" if b.board.MAIN else "", b.mains_kw() if b.board.MAIN else 0.0)
	var tap: Vector2 = T_IN.mains
	_wire([Vector2(504, y0), Vector2(504, 326), Vector2(tap.x, 326), Vector2(tap.x, ROW_Y[1] + 26)], "mains" if b.mains and b.main_breaker else "", maxf(0.0, b.load_kw.ESS - b.solar_kw) if src == "mains" else 0.0)
	_wire([Vector2(344, T_IN.gen.y), Vector2(410, T_IN.gen.y)], "gen" if Building.turning(b.gen) else "", b.gen_kw())
	_wire([Vector2(344, T_IN.gen2.y), Vector2(410, T_IN.gen2.y)], "gen2" if Building.turning(b.gen2) else "", b.gen2_kw())
	_wire([Vector2(528, y1), Vector2(BX, y1)], src, b.load_kw.ESS if src != "" else 0.0)
	# the roof: over the mains line, then into the supply of the essential board
	var ys: float = ROW_Y[0] + 145; var lit := "solar" if b.solar_kw > 0.05 and sun > 0.05 else ""; var at := 556.0; var to := y1 if src != "" else 611.0
	_wire([Vector2(344, ys), Vector2(492, ys), Vector2(496, ys - 9), Vector2(504, ys - 13), Vector2(512, ys - 9), Vector2(516, ys), Vector2(at, ys), Vector2(at, to)], lit, sun)
	if lit != "": _wires.draw_circle(Vector2(at, to), 5.0, COL.solar, true, -1.0, true)
	# essential board -> charger -> clean board, batteries alongside
	var charge := b.live("ups_in"); var y2: float = ROW_Y[2] + 95; var feed := src if charge else ""; var node := Vector2(576, y2)
	_wire([Vector2(BX, ROW_Y[1] + 160), Vector2(576, ROW_Y[1] + 160), node], feed, b.load_kw.UPS if charge else 0.0)
	_wire([node, Vector2(BX, y2)], feed if charge else "battery" if b.on_battery() else "", b.load_kw.UPS)
	if b.on_battery(): _wire([Vector2(344, y2), node], "battery", b.load_kw.UPS)
	elif charge and b._draw("ups_in") > 0.5: _wire([node, Vector2(344, y2)], feed, b._draw("ups_in") * 3.0)
	else: _wire([Vector2(344, y2), node], "battery" if b.ups_on else "", 0.0)
	_wires.draw_circle(node, 5.0, COL[feed if feed != "" else "battery" if b.on_battery() else ""], true, -1.0, true)
	# transfer switch: contacts and the blade
	for k in T_IN: _wires.draw_circle(T_IN[k], 6.0, COL[k] if (b.mains and b.main_breaker if k == "mains" else Building.turning(b.gen if k == "gen" else b.gen2)) else COL[""], true, -1.0, true)
	var side: String = ("gen2" if b.on_gen2 else "gen") if b.on_gen else "mains"
	_wires.draw_line(T_OUT, T_IN[side], COL[src] if src != "" else UiKit.DIM, 6.0, true); _wires.draw_circle(T_OUT, 7.0, COL[src], true, -1.0, true); _wires.draw_line(T_OUT, Vector2(528, y1), COL[src], 5.0)
	_wires.draw_line(T_IN.mains, Vector2(tap.x, ROW_Y[1] + 28), COL["mains" if b.mains and b.main_breaker else ""], 5.0)
	for k in ["gen", "gen2"]: _wires.draw_line(Vector2(410, T_IN[k].y), T_IN[k], COL[k] if Building.turning(b.gen if k == "gen" else b.gen2) else COL[""], 5.0)

## A cable; with load on it, light runs along in the direction of the current, faster with more kilowatts.
func _wire(pts: Array, src: String, kw: float) -> void:
	var p := PackedVector2Array(pts); var col: Color = COL[src]; _wires.draw_polyline(p, Color(col, 0.42) if src != "" else UiKit.LINE, 5.0, true)
	if src == "" or kw <= 0.05: return
	var gap := 26.0; var s := fposmod(Time.get_ticks_msec() * 0.001 * (26.0 + minf(kw, 80.0) * 0.9), gap); var seg := 0; var gone := 0.0; var left := 0.0
	for i in p.size() - 1: left += p[i].distance_to(p[i + 1])
	while s < left:
		while seg < p.size() - 2 and s - gone > p[seg].distance_to(p[seg + 1]): gone += p[seg].distance_to(p[seg + 1]); seg += 1
		var d := (p[seg + 1] - p[seg]).normalized(); var q := p[seg] + d * (s - gone); _wires.draw_line(q - d * 4.5, q + d * 4.5, col.lightened(0.25), 5.0, true); s += gap
