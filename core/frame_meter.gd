extends RefCounted
## How long the frames take, and where: the scripts, the drawing on the processor, the graphics card. Used by core/bench.gd and by the search for the best setting (core/best.gd).
## A frame on the main thread is: scripts (physics, _process) | frame_pre_draw | drawing, then waiting for the card | frame_post_draw. All times in milliseconds.
## Metal has no clock on the card (the engine gives 0). Then "card" is the whole frame when the processor had to wait for the card, and "card_under" says that it is somewhere below that otherwise.

var vp: Viewport
var frame := PackedFloat32Array()        ## from picture to picture
var game := PackedFloat32Array()         ## everything the game does between two pictures
var draw := PackedFloat32Array()         ## putting the pictures together on the processor, all viewports
var card := PackedFloat32Array()         ## on the graphics card, all viewports; empty when the driver has no clock
var wait := PackedFloat32Array()         ## the processor had nothing to do and waited for the card (or for the screen, with V-sync)
var calls := PackedFloat32Array()
var _views: Array[RID] = []
var _old := {}
var _pre := 0
var _post := 0
var _left := 0

func _init(v: Viewport) -> void: vp = v

## Measures that many pictures, but not longer than that many seconds. Compiling graphics programs is waited for first (settle: at least that many pictures).
func run(pictures: int, settle := 20, seconds := 60.0) -> void:
	var tree := vp.get_tree(); var t0 := Time.get_ticks_msec(); var calm := 0; var seen := -1; var n := 0
	for a: PackedFloat32Array in [frame, game, draw, card, wait, calls]: a.clear()
	_views = [vp.get_viewport_rid()]; for s: SubViewport in vp.find_children("*", "SubViewport", true, false): _views.append(s.get_viewport_rid())
	for r in _views: RenderingServer.viewport_set_measure_render_time(r, true)
	while (n < settle or calm < 6) and n < settle * 8 and Time.get_ticks_msec() - t0 < seconds * 500.0:
		await tree.process_frame; n += 1; var c := compiled(); calm = calm + 1 if c == seen else 0; seen = c
	_post = 0; _left = pictures; RenderingServer.frame_pre_draw.connect(_on_pre); RenderingServer.frame_post_draw.connect(_on_post)
	while _left > 0 and Time.get_ticks_msec() - t0 < seconds * 1000.0: await tree.process_frame
	RenderingServer.frame_pre_draw.disconnect(_on_pre); RenderingServer.frame_post_draw.disconnect(_on_post); for r in _views: RenderingServer.viewport_set_measure_render_time(r, false)

func _on_pre() -> void: _pre = Time.get_ticks_usec()
func _on_post() -> void:
	var now := Time.get_ticks_usec(); var d := RenderingServer.get_frame_setup_time_cpu(); var g := 0.0
	for r in _views:       # a viewport that was not drawn this time still says what it took the last time
		var c := RenderingServer.viewport_get_measured_render_time_cpu(r); var k := RenderingServer.viewport_get_measured_render_time_gpu(r)
		if _old.get(r) != Vector2(c, k): d += c; g += k
		_old[r] = Vector2(c, k)
	if _post > 0 and _left > 0:
		_left -= 1; var all := (now - _post) / 1000.0; var s := (_pre - _post) / 1000.0; frame.append(all); game.append(s); draw.append(d); wait.append(maxf(all - s - d, 0.0)); calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		if g > 0.0: card.append(g)
	_post = now

## The graphics programs that had to be made so far
static func compiled() -> int:
	var n := 0; for k: int in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]: n += RenderingServer.get_rendering_info(k)
	return n

## The value that share of the pictures stays under: 0.5 the middle one, 0.95 the slow ones
static func at(a: PackedFloat32Array, share: float) -> float:
	if a.is_empty(): return 0.0
	var s := a.duplicate(); s.sort(); return s[clampi(ceili(share * s.size()) - 1, 0, s.size() - 1)]
## The card in ms. Without its clock: the whole frame if the processor waited for it, else "less than" (x is how sure that is: false)
func card_time(share: float) -> float: return at(card, share) if not card.is_empty() else at(frame, share)
func card_known() -> bool: return not card.is_empty() or at(wait, 0.5) > 0.6
