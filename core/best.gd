extends RefCounted
## Finds the level and the resolution that give 60 pictures a second in this window, by trying: the first guess comes from the kind of graphics card, then one to four short measurements from the Tower chair.
## It runs at the first start on a computer, again when the graphics card or the size of the window is another one, and when the player asks for it on the settings page. What it finds is remembered for each
## size: a window that is made large every day is looked at once (settle; ui/main_menu.gd watches the window). As soon as the player picks a level or a resolution himself it never runs by itself again
## (Settings: gfx/auto).

const Meter := preload("res://core/frame_meter.gd")
## [level, resolution, how much it costs next to "high" at full size (an estimate, only used to choose what is tried next)], from the lightest to the best. "ultra" is for people who ask for it.
const NORMAL := [["low", 0.6, 0.18], ["low", 0.8, 0.26], ["low", 1.0, 0.35], ["medium", 0.85, 0.50], ["medium", 1.0, 0.62], ["high", 0.9, 0.85], ["high", 1.0, 1.0]]      ## on a usual monitor one sees every point that is missing: the light and the shadows are given away before the sharpness
## Screens with very small points (Retina, 4K): the points are given away before the light and the shadows
const DENSE := [["low", 0.6, 0.18], ["medium", 0.5, 0.27], ["medium", 0.65, 0.35], ["high", 0.5, 0.47], ["high", 0.65, 0.60], ["high", 0.8, 0.75], ["high", 1.0, 1.0]]
const MANY := 3.2e6                ## points in the window from which on it is a dense one, on a screen with small points (Retina)
const HUGE := 6.0e6                ## and on any other: 4K. 2560 x 1440 and the wide ones are usual monitors (it was the other way round, and the game was blurred there)
const MOST := 14.0                 ## ms for one picture: 60 a second are 16.7, and a busy hour needs more than an empty airport
const TRIES := 4
const OTHER := 1.25                ## a window with so many times more or fewer points is another one. 1600 x 900 made as large as a usual screen has 1.35 times the points, and the picture takes nearly so much longer
const KEPT := 8                    ## so many windows are remembered
const STEPS := 3                   ## goes up when the steps above mean something else: what an older version had found is looked for again. 3: with 0.4.5 the game needs so much less that a sharper picture fits

static func ladder(px: Vector2i, small := small_points()) -> Array: return DENSE if float(px.x) * px.y > (MANY if small else HUGE) else NORMAL
static func small_points() -> bool: return DisplayServer.screen_get_scale() >= 1.5
## Where to begin: the best step whose cost a card of that kind usually bears
static func guess(px: Vector2i, name := RenderingServer.get_video_adapter_name(), kind := RenderingServer.get_video_adapter_type(), small := small_points()) -> int:
	var n := name.to_lower(); var l := ladder(px, small); var dense := l == DENSE; var most := 0.35 if dense else 0.26                      # built into the processor
	if kind == RenderingDevice.DEVICE_TYPE_CPU: most = 0.0
	elif n.contains("apple"): most = (0.75 if dense else 1.0) if n.contains("max") or n.contains("ultra") else (0.60 if dense else 0.75) if n.contains("pro") else (0.35 if dense else 0.62)
	elif kind == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: most = 0.60 if dense else 1.0
	var at := 0; for i in l.size(): if l[i][2] <= most: at = i
	return at

## What to try next when these steps took that many ms ({step: ms}), or -1 when the answer is clear
static func next(l: Array, took: Dictionary) -> int:
	if took.size() >= TRIES: return -1
	var good := found(took); var slow := l.size()
	for i: int in took: if took[i] > MOST: slow = mini(slow, i)
	if good >= 0:                  # climb as long as the estimate says that it fits, but not to where it was too slow already
		for i in range(slow - 1, good, -1): if took[good] * l[i][2] / l[good][2] <= MOST: return i
		return -1
	for i in range(slow - 1, -1, -1): if took[slow] * l[i][2] / l[slow][2] <= MOST: return i
	return 0 if slow > 0 else -1
## The best step that was fast enough, or -1
static func found(took: Dictionary) -> int:
	var best := -1; for i: int in took: if took[i] <= MOST: best = maxi(best, i)
	return best

static func take(step: Array) -> void: Settings.data["gfx/preset"] = step[0]; Settings.data["gfx/render_scale"] = step[1]; Settings.data["gfx/auto"] = true; Bus.settings_changed.emit()

## The size the picture will have: the settings are read before the window becomes a full screen
static func size() -> Vector2i: return DisplayServer.screen_get_size() if Settings.get_v("gfx/fullscreen") else (Engine.get_main_loop() as SceneTree).root.size
static func _here(px: Vector2i) -> String: return "%s, %d x %d" % [RenderingServer.get_video_adapter_name(), px.x, px.y]
## Whether the game has to look for the best setting by itself: never after the player chose, else when the card is another one or the window much larger or smaller than the last time
static func needed(px := size()) -> bool: return Settings.get_v("gfx/auto") and like(px) == ""

## What is set now: [level, resolution]
static func now() -> Array: return [Settings.get_v("gfx/preset"), Settings.get_v("gfx/render_scale")]
static func _known() -> Dictionary: return Settings.get_v("gfx/known").duplicate() if int(Settings.get_v("gfx/steps")) >= STEPS else {}
## All windows it has looked for, with what it found. An older version kept only the last one: while the game picks by itself, what is set belongs to that.
static func _all() -> Dictionary:
	var o := _known(); var last: String = Settings.get_v("gfx/found"); if last != "" and int(Settings.get_v("gfx/steps")) >= STEPS and not o.has(last): o[last] = now()
	return o
## The window nearest to this one for which it has looked with this card, "" = none. What was found must be a step for this window too: a large window on a screen with small points is no measure for one on a usual screen.
static func like(px: Vector2i) -> String:
	var o := ""; var off := OTHER; var l := ladder(px); var all := _all()
	for k: Variant in all:
		var was := str(k).rsplit(", ", true, 1); var d := was[-1].split(" x "); if was.size() < 2 or d.size() < 2 or was[0] != RenderingServer.get_video_adapter_name() or not all[k] is Array: continue
		var r := maxf(float(px.x) * px.y, 1.0) / maxf(float(d[0]) * float(d[1]), 1.0); r = maxf(r, 1.0 / r)
		if r <= off and l.any(func(s: Array) -> bool: return s.slice(0, 2) == all[k]): off = r; o = k
	return o
## Remembers what is set now as found for this window
static func keep(px: Vector2i) -> void:
	var all := _known(); var k := _here(px); all.erase(k); all[k] = now(); for old: Variant in all.keys().slice(0, maxi(all.size() - KEPT, 0)): all.erase(old)      # the oldest stand first
	Settings.data["gfx/known"] = all; Settings.data["gfx/found"] = k; Settings.data["gfx/steps"] = STEPS
## Takes at once what was found for a window like this one, without a search. False: it has never looked there and has to (search).
static func settle(px := size()) -> bool:
	if not Settings.get_v("gfx/auto"): return true
	var all := _all(); var k := like(px); Settings.data["gfx/known"] = all; if k == "": return false
	Settings.data["gfx/found"] = k; if all[k] != now(): take(all[k])
	return true

## Whether one can look out of the windows now: while the player is on one of the lower floors the top room is not drawn, and what a server hall takes is no measure for the airport
static func up_there() -> bool: return Game.tower == null or TowerFloors.it == null or TowerFloors.it.level in [&"12", &"11", &"Roof"]
## The window is minimized or lies behind another one: nothing is drawn, which looks the same as a computer that cannot draw at all
static var away := func() -> bool: return DisplayServer.get_name() != "headless" and RenderingServer.render_loop_enabled and not DisplayServer.window_can_draw()

## Measures and keeps the best. Gives back {level, scale, ms}. tell(share, words) is awaited before each measurement.
static func search(main: Node3D, tell: Callable) -> Dictionary:
	var vp := main.get_viewport(); var had := vp.get_camera_3d(); var cam: Camera3D = null; var took := {}; var px: Vector2i = main.get_window().size; var l := ladder(px); var i := guess(px)
	var menu: Node = main.mods.get("menu"); if menu != null: menu.set_process(false)      # it would take its camera back
	if Game.tower != null and up_there(): cam = Camera3D.new(); cam.near = 0.05; cam.far = 90000.0; cam.fov = 50.0; main.add_child(cam); cam.global_transform = Game.tower.window_transform(&"TWR"); cam.make_current()
	while i >= 0:
		await tell.call(took.size() / float(TRIES), "Finding the best picture for your computer"); take(l[i]); Engine.max_fps = 0; DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); var m := Meter.new(vp); await m.run(60, 12, 3.0)
		# what is found stays for good: only what this window has really shown may count
		if main.get_window().size != px: px = main.get_window().size; l = ladder(px); i = guess(px); took = {}; continue      # made large meanwhile: from the beginning
		if away.call(): continue                                                                                            # the player looks at something else: the same step again, until he is back
		var ms := m.card_time(0.5); if not m.card_known() or _held(m, ms): ms = minf(ms, MOST)      # the processor or the screen is what takes the time: a lower level would not help
		took[i] = ms if not m.frame.is_empty() else INF; print("Best setting: %s at %d %%: %s" % [l[i][0], roundi(l[i][1] * 100.0), "no picture in 3 s" if m.frame.is_empty() else "%.1f ms" % ms]); i = next(l, took)
	i = maxi(found(took), 0); take(l[i]); keep(px); Settings.save_file(); WorldGraphics.apply_window()
	if menu != null: menu.set_process(true)
	if cam != null: cam.queue_free()
	if is_instance_valid(had): had.make_current()
	return {"level": l[i][0], "scale": l[i][1], "ms": took.get(i, INF)}
## Some systems hold the picture to the screen even without V-sync
static func _held(m: Meter, ms: float) -> bool:
	var hz := DisplayServer.screen_get_refresh_rate(); return m.card.is_empty() and hz > 1.0 and absf(ms - 1000.0 / hz) < 0.03 * ms
