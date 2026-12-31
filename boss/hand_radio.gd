class_name BossHandRadio
extends CanvasLayer
## The hand radio of the tower and the telephones on its floors: the same channels as on the Talk screen of the boss, small, for when he is not at his desk. Y takes the radio out and puts it away.
## U goes to the next channel, I to the next one to speak to, 1 to 6 say something. He can walk around with it. It belongs to boss mode; nothing of it is there without a boss.
##   BossHandRadio.it.show_radio()        BossHandRadio.phone("Telephone, break room", at)   a telephone: put down again by walking away

static var it: BossHandRadio
const SIZE := Vector2(560, 306)

var c: BossChannels
var up := false
var title := "Hand radio"
var at := Vector3.INF                    ## where the telephone stands, INF = the radio, which comes along
var view := View.new()
var says: Array = []
var _slow := 0.0

func _ready() -> void: it = self; layer = 6; name = "HandRadio"; view.r = self; view.mouse_filter = Control.MOUSE_FILTER_IGNORE; view.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(view); visible = false
func _exit_tree() -> void: if it == self: it = null

func show_radio() -> void: _open("Hand radio", Vector3.INF)
static func phone(what: String, where: Vector3) -> bool:
	if not is_instance_valid(it) or it.c == null or it.c.b == null: return false
	it._open(what, where); return true
func _open(what: String, where: Vector3) -> void: title = what; at = where; up = true; visible = true; c.far = true; c.hear(); UiKit.click(); refresh()
func put_away() -> void:
	if not up: return
	up = false; visible = false; if c != null and c.b != null: c.shut(); c.far = false; c.hear()
	UiKit.click()

# ------------------------------------------------------------------ what he does with it
## Everybody he can speak to on this channel, one after another: [[way, key, name], ...]
func partners() -> Array:
	var o := []; var id := c.front
	for w: Dictionary in c.air.ways(id):
		var l := c.air.targets(id, w.id); if l.is_empty(): o.append([w.id, "", w.label])
		for q: Dictionary in l.slice(0, 8): o.append([w.id, q.key, "Only to %s" % q.name if w.id == "whisper" and q.key == "" else (q.name if w.id != "whisper" or id == "desks" else "%s, about %s" % [c.air._short(c.air._seat(id)), q.name])])
	return o
func partner() -> Array:
	var l := partners(); var w := c.way_of(c.front); var k := c.key_of(c.front); for q: Array in l: if q[0] == w and q[1] == k: return q
	return l[0] if not l.is_empty() else ["", "", ""]
func next_partner() -> void:
	var l := partners(); if l.is_empty(): return
	var q: Array = l[(l.find(partner()) + 1) % l.size()]; c.way[c.front] = q[0]; c.who[c.front] = q[1]; refresh()
func next_channel(way := 1) -> void: c.step(way); refresh()
func say(n: int) -> void:
	if n < 1 or n > says.size(): return
	var q: Dictionary = says[n - 1]; var p := partner(); var id := c.front; var k := BossChannelPage._key(id, p[0], p[1], q.id); var h: BossHand = BossDeskTop.it.hand if is_instance_valid(BossDeskTop.it) else null
	if h != null: h.give(k, func(sure: bool) -> Dictionary: return c.air.say(id, p[0], p[1], q.id, sure))
	else: c.air.say(id, p[0], p[1], q.id, true)
	refresh()
func refresh() -> void:
	if c == null or c.b == null: put_away(); return
	var p := partner(); says = c.air.says(c.front, p[0], p[1]).filter(func(q: Dictionary) -> bool: return not q.get("dead", false)).slice(0, 6); view.queue_redraw()

func _input(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo or e.meta_pressed or e.ctrl_pressed or c == null or c.b == null or Game.state != Game.State.SHIFT: return
	if get_viewport().gui_get_focus_owner() is LineEdit: return
	if e.is_action("hand_radio"):
		var k: Object = UiKit.composer(); if not up and k != null and k.has_method("is_open") and k.is_open() and k.at_desk(): return      # there the letter belongs to the order he is writing
		if up: put_away()
		else: show_radio()
	elif not up: return
	elif e.physical_keycode == KEY_U: next_channel()
	elif e.physical_keycode == KEY_I: next_partner()
	elif e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_6: say(e.physical_keycode - KEY_0)
	elif e.is_action("leave"): put_away()
	else: return
	get_viewport().set_input_as_handled()
func _process(dt: float) -> void:
	if not up: return
	_slow -= dt; if _slow > 0.0: return
	_slow = 0.2; if at != Vector3.INF and Audio.listener.distance_to(at) > 2.8: put_away(); return
	refresh()

# ------------------------------------------------------------------ how it looks: one quiet card at the lower right
class View extends Control:
	var r: BossHandRadio
	func _put(x: float, y: float, w: float, t: String, sz: int, col: Color, bold := false, al := UiKit.LEFT) -> void: UiKit.label(self, Rect2(x, y, w, sz + 8), t, sz, col, al, bold)
	func _draw() -> void:
		if r == null or r.c == null or r.c.b == null: return
		var c := r.c; var id := c.front; var says := r.says; var h: float = SIZE.y + 30.0 * maxi(0, says.size() - 2); var o := Vector2(size.x - SIZE.x - 26.0, size.y - h - 26.0); var x := o.x + 18.0; var w := SIZE.x - 36.0
		UiKit.box(self, Rect2(o, Vector2(SIZE.x, h)), Color(UiKit.BG, 0.94), 4, UiKit.LINE2, 1); var y := o.y + 10.0
		var lamp := c.lamp(id); draw_rect(Rect2(x, y + 9, 12, 12), {"talk": UiKit.GO, "serious": UiKit.BAD, "wants": UiKit.WAIT}.get(lamp, UiKit.LINE2)); _put(x + 22, y, 230, BossChannels.name_of(id), 24, UiKit.ON, true); _put(x + 240, y + 3, w - 240, r.title, 18, UiKit.DIM, false, UiKit.RIGHT)
		y += 32.0; var who := c.speaks(id); _put(x + 22, y, w - 22, ("%s is speaking" % who if who != "" and who != "You" else BossChannels.under(id)), 18, UiKit.FAINT); y += 28.0; UiKit.hline(self, o.x, o.x + SIZE.x, y); y += 6.0
		var ls := []; var l := c.lines(id)
		for k in range(l.size() - 1, maxi(-1, l.size() - 5), -1):
			var t := UiKit.wrap("%s: %s" % [l[k].name, l[k].text], w, 19); if ls.size() + t.size() > 5: break
			for n in range(t.size() - 1, -1, -1): ls.push_front([t[n], l[k]])
		if ls.is_empty(): _put(x, y, w, "Nothing has been said here yet.", 19, UiKit.FAINT)
		for q: Array in ls: _put(x, y, w, q[0], 19, UiKit.ON if q[1].me else (UiKit.WAIT if q[1].lvl >= 2 else UiKit.TEXT)); y += 25.0
		y = o.y + 76.0 + 5 * 25.0; UiKit.hline(self, o.x, o.x + SIZE.x, y); y += 6.0; _put(x, y, w, "To: " + str(r.partner()[2]), 20, UiKit.ON, true); y += 30.0
		for n in says.size(): var key := BossChannelPage._key(id, r.partner()[0], r.partner()[1], says[n].id); var ask: bool = is_instance_valid(BossDeskTop.it) and BossDeskTop.it.hand.asks(key); _put(x, y, 24, str(n + 1), 19, UiKit.FAINT); _put(x + 26, y, w - 26, "Yes, do it" if ask else says[n].label, 19, UiKit.WAIT if ask or says[n].get("hot", false) else UiKit.TEXT); y += 28.0
		_put(x, o.y + h - 30, w, "%s next channel   %s next person   1-6 say it   %s put away" % ["U", "I", Controls.label("hand_radio")], 17, UiKit.FAINT)
