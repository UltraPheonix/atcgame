class_name LoadingScreen
extends CanvasLayer
## What one sees from the first second while the airport is built (core/main.gd): a picture of the tower, what is being done, and how far it is.
## The first start on a computer takes longer, because its graphics card has to translate the programs of the game once. That is said, so that nobody thinks it hangs.

const PICTURE := preload("res://assets/ui/loading.jpg")
var share := 0.0                         ## 0..1 what is done
var word := ""
var first := false                       ## never started on this computer before
var _shown := 0.0
var _view: Control

class View extends Control:
	var s: LoadingScreen
	func _draw() -> void:
		# in the middle, as the engine places assets/ui/boot.png, the same picture that stands here before the game runs: nothing may jump when this one takes over
		var k := maxf(size.x / PICTURE.get_width(), size.y / PICTURE.get_height()); var w := PICTURE.get_size() * k; draw_texture_rect(PICTURE, Rect2((size - w) * 0.5, w), false)
		var u := size.y / 900.0; var n := 10; var top := size.y * 0.52
		for i in n:                   # one soft shade downwards; every strip begins with the colour the one above ends with
			var y0 := top + i * (size.y - top) / n; var y1 := top + (i + 1) * (size.y - top) / n; var c0 := Color(0.02, 0.025, 0.03, 0.94 * smoothstep(0.0, 1.0, i / float(n))); var c1 := Color(0.02, 0.025, 0.03, 0.94 * smoothstep(0.0, 1.0, (i + 1.0) / n))
			draw_primitive(PackedVector2Array([Vector2(0, y0), Vector2(size.x, y0), Vector2(size.x, y1), Vector2(0, y1)]), PackedColorArray([c0, c0, c1, c1]), PackedVector2Array())
		var x := 84.0 * u; UiKit.label(self, Rect2(x, size.y - 236 * u, size.x, 70 * u), "Halden Tower", int(54 * u), Color.WHITE, UiKit.LEFT, true)
		UiKit.label(self, Rect2(x, size.y - 160 * u, size.x - x, 34 * u), s.word, int(23 * u), Color(0.86, 0.88, 0.90))
		var b := Rect2(x, size.y - 112 * u, size.x - 2.0 * x, 4 * u); draw_rect(b, Color(1, 1, 1, 0.20)); draw_rect(Rect2(b.position, Vector2(b.size.x * s._shown, b.size.y)), Color(0.98, 0.72, 0.36))
		if s.first: UiKit.label(self, Rect2(x, size.y - 92 * u, size.x - x, 34 * u), "The first start takes a minute or two, because your Mac prepares the graphics. After that it's much faster." if OS.get_name() == "macOS" else "The first start takes longer, because your computer prepares the graphics. After that it's much faster.", int(19 * u), Color(0.70, 0.73, 0.76))

func _ready() -> void:
	layer = 120; process_mode = Node.PROCESS_MODE_ALWAYS; _view = View.new(); _view.s = self; _view.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(_view)
## Says what comes next and lets the picture catch up before the work begins: waits until one has been drawn. That is the very next one, unless the step begins outside of the pictures (_ready, a press).
## A window that cannot draw (made small) does not hold up the start.
func step(to: float, what: String) -> void:
	share = to; if what != "": word = what
	_shown = maxf(_shown, to); _view.queue_redraw(); var n := Engine.get_frames_drawn()
	for i in 2: if Engine.get_frames_drawn() == n: await get_tree().process_frame
func fade() -> void:
	var t := create_tween(); t.tween_property(_view, "modulate:a", 0.0, 0.7); await t.finished; queue_free()
