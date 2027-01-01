extends RefCounted
## What the graphics card has to draw, from every place where a player looks out of or into the tower, counted without a graphics card (tests/card_work.gd), with an upper limit for each, so that
## nothing grows back unseen. Shadows count once for every split of the sun's map they are drawn in.
##   --tri_top=30         who brings the most, per view          --tri_views=twr,boss,room,catwalk,l9          --q=medium (preset)
## With a display it takes the engine's own numbers, too, and says how far they are from the count:
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --audio-driver Dummy --rendering-method forward_plus --resolution 1600x900 res://tests/runner.tscn -- --suite=triangles
const Work := preload("res://tests/card_work.gd")
const WIDTH := 1600.0
## view: [triangles seen, draw calls seen, triangles in all shadow maps, draw calls there]
const LIMITS := {      # a twentieth above what it was when 0.4.5 was made, at medium
	"twr": [1020000, 240, 1130000, 275],
	"boss": [1410000, 390, 1070000, 260],
	"room": [1870000, 595, 1030000, 260],
	"walk": [1850000, 645, 2200000, 540],
	"south": [1540000, 190, 490000, 70],
	"catwalk": [880000, 180, 550000, 150],
	"l9": [930000, 150, 450000, 95],
	"cam_gates": [960000, 280, 550000, 195],
	"cam_terminal": [890000, 250, 550000, 165],
	"cam_runway_n": [280000, 40, 170000, 75],
	"cam_runway_s": [330000, 70, 310000, 130],
	"cam_west_end": [260000, 40, 10000, 10],
	"cam_east_end": [820000, 250, 210000, 105],
	"cam_roof": [410000, 115, 680000, 210],
	"cam_follow": [250000, 40, 10000, 5],
	"cam_equipment": [1130000, 245, 620000, 180],
	"cam_boss1": [350000, 55, 20000, 15],
	"cam_boss2": [970000, 265, 30000, 55],
}
const CAMS := "cam_gates,cam_terminal,cam_runway_n,cam_runway_s,cam_west_end,cam_east_end,cam_roof,cam_follow,cam_equipment,cam_boss1,cam_boss2"
var tree: SceneTree
var main: Node3D
var a := {}
var bad := []

func run() -> Array:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	tree = Engine.get_main_loop(); await tree.process_frame; var was: Dictionary = Settings.data.duplicate(); Settings.data["gfx/preset"] = a.get("q", "medium"); seed(5); var shows := DisplayServer.get_name() != "headless"
	if shows: RenderingServer.render_loop_enabled = false
	main = load("res://core/main.gd").new(); main.args = {"mods": a.get("tri_mods", ",".join(main.MODULES.keys()))}; tree.root.add_child(main); for i in 5: await tree.process_frame
	var staff := {}; for p in Airport.POSITIONS: staff[p] = "AI"
	Game.start_shift({"seed": 7, "hour": 16.8, "weather": "fair", "dynamic_weather": false, "events": false, "traffic": 0.8, "minutes": 600.0, "staffing": staff}); for i in 6000: Sim.step(0.1)
	Sim.running = false; if shows: await PictureLite.apply(tree, "1"); _cheap()
	for v: String in a.get("tri_views", "twr,boss,room,walk,south,catwalk,l9," + CAMS).split(","):
		if v.begins_with("cam_"): await _film(v, shows)
		else: await _view(v, shows)
	RenderingServer.render_loop_enabled = true; Settings.data = was; main.queue_free(); await tree.process_frame; Work._tris.clear(); return bad

## Changes no count, only saves waiting: small maps and few pixels.
func _cheap() -> void:
	RenderingServer.directional_shadow_atlas_set_size(256, true); var e: Environment = Game.world.env; e.ssao_enabled = false; e.glow_enabled = false; RenderingServer.viewport_set_scaling_3d_scale(tree.root.get_viewport_rid(), 0.12)

func _view(v: String, shows: bool) -> void:
	var p: Node3D = Game.player
	if p.seated != null: p.stand_up(); for i in 90: await tree.process_frame      # until he stands: then he can be put somewhere else
	match v:
		"twr": p.sit(Game.tower.chairs[&"TWR"])
		"boss": p.sit(Game.tower.chairs[&"BOSS"])
		"room": _stand(Vector3(3.72, 51.68, 2.38), Vector3(-3.0, 50.8, -7.5))
		"walk": _stand(Vector3(-3.9, 51.68, 2.0), Vector3(2.6, 50.7, -6.0))
		"south": _stand(Vector3(0.5, 51.68, 5.0), Vector3(12.0, 36.0, 60.0))      # over the car parks
		"catwalk": _stand(Vector3(-4.2, 50.75, -8.2), Vector3(-60.0, 40.0, -40.0))
		"l9", "l8", "l10", "lB": main.mods.floors.go(StringName(v.substr(1)))
	for i in 150: await tree.process_frame
	var cam: Camera3D = p.camera; cam.make_current(); await tree.process_frame; await _count(v, cam, tree.root, WIDTH, 16.0 / 9.0, shows)

## What a security camera films: the fixed ones, and two that the boss turns himself, one on a plane in the air and one on the end of a runway.
func _film(v: String, shows: bool) -> void:
	var c := TowerCameras.it; var n := v.substr(4); if n == "boss1": c.custom[n] = {"from": TowerCameras.SPOTS.follow[0], "at": Vector3(-1500, 300, -900), "fov": 30.0}
	if n == "boss2": c.custom[n] = {"from": TowerCameras.SPOTS.west_end[0], "at": Vector3(-900, 2, -400), "fov": 55.0}
	c.set_process(false); c._t = 50.0; c._aim.erase(n); var i := c._next;      # some of them turn with the clock
	c._film(n, 1.0); await _count(v, c._cams[i], c._vps[i], TowerCameras.RES.x, TowerCameras.RES.x / float(TowerCameras.RES.y), shows); c._peek(false); c._pending = []

func _count(v: String, cam: Camera3D, port: Viewport, width: float, aspect: float, shows: bool) -> void:
	var eye := cam.global_transform; var r := Work.look(tree.root, eye, cam.fov, cam.cull_mask, width, port.mesh_lod_threshold, cam.far, aspect); var sh: int = r.shadow.reduce(func(x: int, y: int) -> int: return x + y, 0); var sd: int = r.shadow_drawn.reduce(func(x: int, y: int) -> int: return x + y, 0)
	print("LOOK %-12s seen %7d in %4d draws, shadow %7d in %4d draws (%s), together %7d" % [v, r.seen, r.drawn, sh, sd, " + ".join(r.shadow.map(func(x: int) -> String: return str(x))), r.seen + sh])
	if a.has("tri_top"):
		print("  eye %s, looking along %s, %.1f degrees" % [eye.origin - Airport.TOWER_POS, -eye.basis.z, cam.fov]); var of := {}
		for q: Dictionary in r.rows:
			var k := "other"
			for m: String in main.mods: if main.mods[m] is Node and (main.mods[m] as Node).is_ancestor_of(q.who): k = m
			of[k] = of.get(k, 0) + Work.sum(q); q.mod = k
		var l := of.keys(); l.sort_custom(func(x: String, y: String) -> bool: return of[x] > of[y]); print("  " + ", ".join(l.map(func(k: String) -> String: return "%s %d" % [k, of[k]])))
		for q: Dictionary in r.rows.slice(0, int(a.tri_top)): print("  %8d  seen %7d shadow %-34s x%-5d level %d of %d, full %7d, %5.0f m  %s: %s" % [Work.sum(q), q.seen, q.shadow, q.many, q.level, q.levels, q.full, q.far, q.mod, str(tree.root.get_path_to(q.who)).right(60)])
	if shows:
		for i in 3: RenderingServer.render_loop_enabled = true; await tree.process_frame; await RenderingServer.frame_post_draw
		RenderingServer.render_loop_enabled = false; var id := port.get_viewport_rid(); var c := []
		for t in 2: for k in [RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME]: c.append(RenderingServer.viewport_get_render_info(id, t, k))
		print("CARD %-8s seen %7d in %4d draws, shadow %7d in %4d draws, together %7d; the count as the engine makes it: %7d (%+.1f %%)" % ([v] + c + [c[0] + c[2], r.engine_says, 100.0 * (r.engine_says - c[0] - c[2]) / maxf(c[0] + c[2], 1.0)]))
	if LIMITS.has(v) and a.get("q", "medium") == "medium": for i in 4: if [r.seen, r.drawn, sh, sd][i] > LIMITS[v][i]: bad.append("%s: %d %s, the limit is %d" % [v, [r.seen, r.drawn, sh, sd][i], ["triangles to see", "draw calls to see", "triangles in shadow maps", "draw calls in shadow maps"][i], LIMITS[v][i]])

func _stand(eye: Vector3, at: Vector3) -> void: Game.player._place(Transform3D(Basis(), Airport.TOWER_POS + eye).looking_at(Airport.TOWER_POS + at))
