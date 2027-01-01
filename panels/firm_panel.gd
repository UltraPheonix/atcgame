class_name FirmPanel
extends BossPanel
## Base of the three screens in the office on floor 7: the company behind them, the answer to the last button, and what stands there when there is no company (free play and boss mode have no money).

const Ledger_ := preload("res://career/ledger.gd")
const People_ := preload("res://career/data/people_names.gd")
const EDGE := 28.0
var co: Node:
	get: return Firm.it.co if Firm.live() else null
var note := ""                           ## the answer to the last button
var _bad := false
var _note_t := 0.0
var _sure := ""                          ## a button that asks twice: its key
var _sure_t := 0.0

static func m(v: float) -> String: return Ledger_.money(v)
func answer(r: Dictionary) -> void: note = str(r.get("text", "")); _bad = not r.get("ok", true); _note_t = 7.0; queue_redraw()
func tick(dt: float) -> void:
	_note_t -= dt; _sure_t -= dt; if _note_t <= 0.0: note = ""
	if _sure_t <= 0.0: _sure = ""
	super(dt)
## A button for something that cannot be taken back: the second press counts
func twice(r: Rect2, t: String, ask: String, f: Callable, o := {}) -> void:
	var key := t + str(r.position); var on := _sure == key
	button(r, ask if on else t, func() -> void:
		if on: _sure = ""; f.call()
		else: _sure = key; _sure_t = 5.0, o.merged({"tint": UiKit.WAIT} if on else {}))
## The heading of a part of the page
func head(x: float, y: float, w: float, t: String, fact := "") -> float:
	put(x, y, w, 40, t, 29, UiKit.TEXT, true); if fact != "": put(x, y, w, 40, fact, C, UiKit.DIM, false, UiKit.RIGHT)
	UiKit.hline(self, x, x + w, y + 46, UiKit.LINE2); return y + 58.0
func paint() -> void:
	if co == null: top(_title(), "no company"); fit(0, size.y * 0.5 - 60, size.x, 50, "Nobody earns anything here today", 40, UiKit.TEXT, true, UiKit.CENTER); fit(0, size.y * 0.5, size.x, 40, "This office opens when you run your own company.", 28, UiKit.DIM, false, UiKit.CENTER); return
	page()
	if note == "": return
	var l := UiKit.wrap(note, 900.0, 28); var h := 44.0 + l.size() * 36.0; var r := Rect2((size.x - 980.0) * 0.5, size.y - h - 34.0, 980, h); UiKit.box(self, r, UiKit.UP3, 6, UiKit.WAIT if _bad else UiKit.GO, 2)
	for i in l.size(): put(r.position.x, r.position.y + 22 + i * 36.0, r.size.x, 36, l[i], 28, UiKit.ON, false, UiKit.CENTER)
func _title() -> String: return ""
func page() -> void: pass
