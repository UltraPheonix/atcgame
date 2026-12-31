class_name LinkPrompt
extends CanvasLayer
## One small card over the view when somebody at the airport waits for an answer: + for yes, - for not now. Stays away while a screen shows
## the questions itself (AirportSystems.prompt_here = false).

const W := 452.0
var sys: AirportSystems
var card: Card
var _q := {}
var _in := 0.0

func _ready() -> void:
	layer = 6; card = Card.new(); card.p = self; card.set_anchors_preset(Control.PRESET_FULL_RECT); card.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(card)

func _process(d: float) -> void:
	var on := Game.state == Game.State.SHIFT and sys.prompt_here and not sys.questions.is_empty(); visible = on
	if not on: _q = {}; _in = 0.0; return
	if _q.get("id", 0) != sys.questions[0].id: _q = sys.questions[0]; _in = 0.0; Audio.play_ui("click")
	_in = minf(1.0, _in + d * 5.0); card.queue_redraw()

## Leaning in to a screen, + and - belong to the zoom.
static func leaning() -> bool: return is_instance_valid(Game.player) and str(Game.player.get("focused_panel_id")) != ""

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or _q.is_empty() or not e.pressed or e.echo or leaning(): return
	if e.physical_keycode in [KEY_EQUAL, KEY_KP_ADD]: sys.answer(_q.id, true)
	elif e.physical_keycode in [KEY_MINUS, KEY_KP_SUBTRACT]: sys.answer(_q.id, false)
	else: return
	Audio.play_ui("click"); get_viewport().set_input_as_handled()

class Card extends Control:
	var p: LinkPrompt
	## High up at the right, over the window: from the chair it must not hide a screen that is needed for the answer.
	func _draw() -> void:
		var q: Dictionary = p._q; if q.is_empty(): return
		var a := smoothstep(0.0, 1.0, p._in); var body := UiKit.wrap(q.text, W - 44.0, 18); var under := UiKit.wrap(q.note, W - 44.0, 15); var h := 72.0 + body.size() * 23.0 + under.size() * 20.0
		var r := Rect2(size.x - W - 18.0 + (1.0 - a) * 24.0, size.y * 0.13, W, h); var c: Color = UiKit.ALERT if q.urgent else UiKit.WARN
		UiKit.box(self, r, Color(UiKit.BG, 0.88 * a), 6, Color(UiKit.LINE2, a), 1); draw_rect(Rect2(r.position + Vector2(0, 6), Vector2(4, h - 12)), Color(c, a))
		var y := r.position.y + 31.0
		for s in body: UiKit.text(self, Vector2(r.position.x + 22, y), s, 18, Color(UiKit.TEXT, a), true); y += 23.0
		for s in under: UiKit.text(self, Vector2(r.position.x + 22, y), s, 15, Color(UiKit.DIM, a)); y += 20.0
		var x := r.position.x + 22.0; y = r.end.y - 40.0; var plus := Controls.sign_on(KEY_EQUAL); var minus := Controls.sign_on(KEY_MINUS)
		if LinkPrompt.leaning(): UiKit.label(self, Rect2(x, y, W - 44, 26), "Esc, then  %s %s   or   %s %s" % [plus, q.yes, minus, q.no], 16, Color(UiKit.TEXT, a)); return
		for b in [[plus, q.yes, UiKit.GOOD], [minus, q.no, UiKit.DIM]]:
			UiKit.box(self, Rect2(x, y, 26, 26), Color(UiKit.RAISED2, a), 4, Color(UiKit.LINE2, a), 1); UiKit.label(self, Rect2(x, y, 26, 26), b[0], 17, Color(b[2], a), UiKit.CENTER, true)
			UiKit.label(self, Rect2(x + 34, y, 160, 26), b[1], 16, Color(UiKit.TEXT, a)); x += 52.0 + UiKit.width(b[1], 16) + 18.0
	const W := 452.0
