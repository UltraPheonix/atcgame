extends Control
## The service console's screen: a proper terminal with a blinking cursor, history and completion, plus large touch keys with the commands that
## make sense right now. Panel "console" (1100 x 760). Typing works while the player leans in; Escape steps back as everywhere.

const W := 1100.0
const H := 760.0
const PX := 20
const ROW := 27.0
const KEYS_Y := 672.0
const GREEN := Color("8fe3b0")
const COL := {"plain": Color("b9d6c6"), "head": Color("e9fff2"), "ok": Color("7df0a4"), "warn": Color("f2c46b"), "bad": Color("ff7d6b"), "dim": Color("6d8d7e"), "echo": Color("8fe3b0")}

var logic: TowerConsole
var lines: Array = []                   ## {text, kind}
var line := ""
var _at := 0.0                          ## lines shown so far: answers print fast, but not all at once
var _back := 0                          ## scrolled up by so many lines
var _hist := -1
var _chips: Array = []                  ## [Rect2, command]
var _hover := -1
var _typing := false
var _keys: Node
var _tick := 0.0
var _drawn := ""

class Keys extends Node:                ## key presses reach only the main window, not a screen in the world
	var to: Control
	func _input(e: InputEvent) -> void:
		if to != null and e is InputEventKey and to.typing() and e.physical_keycode != KEY_ESCAPE:
			if e.pressed: to.key(e)
			get_viewport().set_input_as_handled()

func setup(_ctx: Dictionary) -> void: pass

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	Bus.player_focus_changed.connect(_on_focus)
	_keys = Keys.new(); _keys.to = self; get_tree().root.add_child.call_deferred(_keys)
	_connect_tower(); _welcome()

func _exit_tree() -> void:
	if is_instance_valid(_keys): _keys.queue_free()

func typing() -> bool: return _typing and is_visible_in_tree()
func _on_focus(id: Variant) -> void: _typing = str(id) == "console"; queue_redraw()

func _connect_tower() -> void:
	if Game.building == null or logic != null and logic.b == Game.building: return
	logic = TowerConsole.new(Game.building, Game.field)

func _welcome() -> void:
	lines = [{"text": "HALDEN BAY TOWER  SERVICE CONSOLE", "kind": "head"}, {"text": "Computers, power and radios of the tower", "kind": "dim"}, {"text": "Touch a key below or type a command", "kind": "dim"}, {"text": "", "kind": "plain"}]
	for h in TowerConsole.HELP: if h[0] in ["status", "power", "breakers", "airport", "ping", "log"]: lines.append({"text": "  %s%s" % [String(h[0]).rpad(12), h[1]], "kind": "plain"})
	lines.append_array([{"text": "  %s%s" % ["help".rpad(12), "every command"], "kind": "plain"}, {"text": "", "kind": "plain"}]); _at = lines.size()

## One line of an answer. A longer one goes on below, under the same column.
func _put(l: Dictionary) -> void:
	var t: String = l.text
	if UiKit.width(t, PX, l.kind == "head", true) <= W - 48.0: lines.append(l); return
	var ind := t.find("  "); ind = maxi(ind, 0)
	while ind > 0 and ind < t.length() and t[ind] == " ": ind += 1
	if ind > 40: ind = 0
	var rows := UiKit.wrap(t.substr(ind), W - 48.0 - UiKit.width(" ".repeat(ind), PX, false, true), PX, l.kind == "head", true)
	for i in rows.size(): lines.append({"text": (t.left(ind) if i == 0 else " ".repeat(ind)) + rows[i], "kind": l.kind})

func submit(t: String) -> void:
	_connect_tower(); lines.append({"text": "> " + t, "kind": "echo"}); _back = 0; _hist = -1
	if logic == null: lines.append({"text": "No connection to the tower's systems.", "kind": "bad"})
	else:
		logic.field = Game.field
		for l in logic.run(t):
			if l.kind == "clear": lines.clear(); _at = 0.0
			else: _put(l)
	lines.append({"text": "", "kind": "plain"})
	while lines.size() > 400: lines.pop_front(); _at -= 1.0
	_at = maxf(_at, lines.size() - 60.0); queue_redraw()

func key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if line.strip_edges() != "": submit(line)
			line = ""; UiKit.click("confirm")
		KEY_BACKSPACE: line = line.left(-1)
		KEY_TAB:
			var c := logic.complete(line) if logic != null else ""
			if c != "": line = c
		KEY_UP, KEY_DOWN:
			var h: PackedStringArray = logic.history if logic != null else PackedStringArray()
			_hist = clampi(_hist + (1 if e.keycode == KEY_UP else -1), -1, h.size() - 1); line = h[h.size() - 1 - _hist] if _hist >= 0 else ""
		KEY_PAGEUP: _scroll(8)
		KEY_PAGEDOWN: _scroll(-8)
		_:
			if e.unicode >= 32 and e.unicode < 383 and line.length() < 60: line += char(e.unicode); UiKit.click("key")
	queue_redraw()

func _rows() -> int: return int((KEYS_Y - 92.0) / ROW)
func _scroll(n: int) -> void: _back = clampi(_back + n, 0, maxi(0, lines.size() - _rows())); queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var was := _hover; _hover = -1
		for i in _chips.size():
			if _chips[i][0].has_point(e.position): _hover = i
		if _hover != was: queue_redraw()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _scroll(3)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _scroll(-3)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			for c in _chips:
				if c[0].has_point(e.position): UiKit.click("confirm"); submit(c[1]); return

func _process(delta: float) -> void:
	_tick -= delta
	if _at < lines.size(): _at = minf(_at + delta * 45.0, lines.size()); queue_redraw()
	if _tick > 0.0: return
	_tick = 0.25; _connect_tower()
	var now := "%s%s%s%s" % [int(Time.get_ticks_msec() / 500) % 2 if _typing else 2, logic.suggest() if logic != null else "", _head(), UiKit.clock()]
	if now != _drawn: _drawn = now; queue_redraw()

func _head() -> String:
	if logic == null: return "offline"
	var b := logic.b; var ms := b.network_ms()
	return "%s   %s   racks %d C   %s" % ["OUTSIDE LINE" if b.mains and not b.on_gen else ("GENERATOR 2" if b.on_gen2 else "GENERATOR") if b.board.ESS else "BATTERY %d MIN" % roundi(b.ups_minutes()), "network %d ms" % roundi(ms) if ms != INF else "NETWORK DOWN", roundi(b.rack_temp), "recording" if b.recording() else "NOT RECORDING"]

func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("050b09"))
	draw_rect(Rect2(0, 0, W, 46), Color("0d1c17")); UiKit.text(self, Vector2(24, 31), _head(), 19, GREEN, false, true)
	var clock := UiKit.clock(); UiKit.text(self, Vector2(W - 24 - UiKit.width(clock, 22), 31), clock, 22, GREEN)      # not in the typewriter font: its colon leaves a hole
	var n := _rows(); var shown := int(_at); var last := mini(shown, lines.size() - _back); var first := maxi(0, last - n)
	for i in range(first, last): _type(Vector2(24, 78 + (i - first) * ROW), lines[i].text, COL.get(lines[i].kind, COL.plain), lines[i].kind == "head")
	if first > 0: UiKit.text(self, Vector2(W - 250, 78), "%d %s above" % [first, "line" if first == 1 else "lines"], 18, COL.dim, false, true)
	var y := 78.0 + (last - first) * ROW
	if _back == 0:
		UiKit.text(self, Vector2(24, y), "> " + line, PX, COL.echo, false, true)
		if not _typing or int(Time.get_ticks_msec() / 500) % 2 == 0: draw_rect(Rect2(26 + UiKit.width("> " + line, PX, false, true), y - 17, 11, 21), COL.echo if _typing else Color(COL.echo, 0.35))
	else: UiKit.text(self, Vector2(W - 250, KEYS_Y - 14), "%d %s below" % [_back, "line" if _back == 1 else "lines"], 18, COL.dim, false, true)
	_chips.clear(); draw_rect(Rect2(0, KEYS_Y, W, H - KEYS_Y), Color("0a1512")); var keys := logic.suggest() if logic != null else PackedStringArray(); var how := _fit(keys); var x := 24.0; var ky := KEYS_Y + (16.0 if how[3] == 56.0 else 7.0)
	for s in keys:
		var w: float = UiKit.width(s, how[0], true, true) + how[1]
		if x + w > W - 20.0: x = 24.0; ky += how[3] + 4.0
		var r := Rect2(x, ky, w, how[3]); var hot := s.begins_with("restart") or s.begins_with("breaker") or s.begins_with("radio")
		UiKit.box(self, r, Color("2b3a1c") if hot else Color("132a21") if _hover != _chips.size() else Color("1c3d30"), 6, COL.warn if hot else Color("2f5f4b"), 2)
		UiKit.label(self, r, s, how[0], COL.warn if hot else COL.head, UiKit.CENTER, true, true); _chips.append([r, s]); x += w + how[2]

## A line in the typewriter font. Its colon stands at the left of its cell and leaves a hole in "13:05", so between two digits it is drawn in the middle.
func _type(p: Vector2, t: String, col: Color, bold: bool) -> void:
	var from := 0
	for i in range(1, t.length() - 1):
		if t[i] != ":" or not t[i - 1].is_valid_int() or not t[i + 1].is_valid_int(): continue
		UiKit.text(self, p + Vector2(UiKit.width(t.left(from), PX, bold, true), 0), t.substr(from, i - from), PX, col, bold, true); UiKit.text(self, p + Vector2(UiKit.width(t.left(i), PX, bold, true) + 3.0, 0), ":", PX, col, bold, true); from = i + 1
	UiKit.text(self, p + Vector2(UiKit.width(t.left(from), PX, bold, true), 0), t.substr(from), PX, col, bold, true)

## Text size, padding, gap and height with which every key fits: one row, a tighter row, or two rows.
static func _fit(keys: PackedStringArray) -> Array:
	for q in [[19, 40.0, 14.0, 56.0], [18, 26.0, 10.0, 56.0]]:
		var x := 24.0
		for s in keys: x += UiKit.width(s, q[0], true, true) + q[1] + q[2]
		if x - q[2] <= W - 20.0: return q
	return [17, 24.0, 10.0, 35.0]
