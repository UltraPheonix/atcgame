class_name WorldGraphics
extends RefCounted
## Turns the gfx/* settings into viewport, shadow and Environment quality.

static func apply(vp: Viewport, env: Environment, sun: DirectionalLight3D, moon: DirectionalLight3D) -> void:
	var q := Settings.quality()
	var scale := clampf(float(Settings.get_v("gfx/render_scale")), 0.5, 1.0)
	# ---- resolution and antialiasing: temporal upscalers bring their own AA, MSAA covers the rest
	var metal := RenderingServer.get_current_rendering_driver_name() == "metal"
	vp.scaling_3d_scale = scale
	vp.use_taa = false
	var temporal := metal and RenderingServer.get_rendering_device() != null and RenderingServer.get_rendering_device().has_feature(RenderingDevice.SUPPORTS_METALFX_TEMPORAL)
	vp.texture_mipmap_bias = -0.5 if scale >= 0.995 and steady(temporal, q) else 0.0      # the frames average out the grain, so writing may be sampled sharper (the engine does this itself only below full size). Only once: each other value throws all 3D buffers away, and with them the frames put together so far
	if scale < 0.995 or steady(temporal, q):
		if temporal: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
		else: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if q >= 1 and scale < 0.8 else Viewport.SCALING_3D_MODE_FSR; vp.fsr_sharpness = 0.2      # FSR 2 puts many pictures together: it pays only far below full size, near it the picture is soft and writing smears. The first FSR is nearly free
		vp.msaa_3d = Viewport.MSAA_2X if not temporal and q >= 1 and scale >= 0.8 else Viewport.MSAA_DISABLED
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]      # two samples and SMAA behind it look like four and cost half
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if not vp.scaling_3d_mode in [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR] else (Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_SMAA)
	vp.anisotropic_filtering_level = [Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][q]
	vp.mesh_lod_threshold = [2.0, 1.4, 1.0, 0.7][q]
	# ---- shadows
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192, 8192][q], q < 3)      # 16 bits are 5 cm of depth in the widest split, a tenth of a point of the map there; 32 bits cost 128 MB more
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])      # low is frayed at the edges, medium looks like high
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	for l in [sun, moon]:
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		l.directional_shadow_max_distance = [900.0, 1200.0, 1300.0, 1800.0][q]
		l.light_angular_distance = 0.5 if l == sun and q >= 3 and steady(temporal, q) else 0.0      # shadows that open with the distance are grainy: only where several frames are averaged
		# split 1 is the cab itself (nothing lies between the windows and the ground 50 m below), the rest share the airfield
		var m: float = l.directional_shadow_max_distance
		l.directional_shadow_split_1 = (170.0 if q == 0 else 14.0) / m; l.directional_shadow_split_2 = 230.0 / m; l.directional_shadow_split_3 = 600.0 / m
	# ---- screen-space effects
	env.ssao_enabled = q >= 1; env.ssil_enabled = q >= 2; env.ssr_enabled = q >= 2
	RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][q], q < 3, 0.5, 2, 50.0, 300.0)      # half size below ultra: 0.5 ms less, and no difference on slats, desks or cups
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	env.ssr_max_steps = 40 if q < 3 else 72
	env.glow_enabled = true
	RenderingServer.environment_glow_set_use_bicubic_upscale(q >= 2)

## Shadows of the sun and the moon without teeth: the engine keeps the soft edge beyond the first split only while neighbouring splits blend.
static func soft(l: DirectionalLight3D) -> void:
	l.shadow_enabled = true; l.shadow_bias = 0.06; l.shadow_normal_bias = 1.4; l.shadow_blur = 1.0; l.directional_shadow_blend_splits = true; l.directional_shadow_fade_start = 0.85; l.directional_shadow_pancake_size = 60.0

## The picture may be put together from several frames: only MetalFX does that well at full size, and only from "high" on.
static func steady(can: bool, q: int) -> bool: return can and q >= 2 and bool(Settings.get_v("gfx/steady"))

## Pictures a second the game may draw at most, 0 = nothing to do. V-sync holds the picture to the screen by itself, and two clocks for the same thing would stumble over each other. Godot cannot tell
## whether a computer runs on its battery, so 60 is the player's choice (settings page).
static func limit(most: String, vsync: bool, screen: float) -> int:
	if most == "none": return 0
	var hz := screen if screen > 1.0 else 60.0                # -1: the system does not say
	if most == "60" and hz > 61.0: return 60
	return 0 if vsync else roundi(hz)

static var _full := -1              ## what the switch in the settings said last: until it is touched again the window's own button may do as it likes

static func is_full() -> bool: return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
## The settings page shows what the window really does.
static func see_window() -> void:
	if DisplayServer.get_name() != "headless" and is_full() != bool(Settings.get_v("gfx/fullscreen")): _full = int(is_full()); Settings.set_v("gfx/fullscreen", is_full())

static func apply_window() -> void:
	if DisplayServer.get_name() == "headless": return
	var most: String = Settings.get_v("gfx/max_fps"); var vsync: bool = Settings.get_v("gfx/vsync") and most != "none"
	var sync := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED; if DisplayServer.window_get_vsync_mode() != sync: DisplayServer.window_set_vsync_mode(sync)      # what the window really does, because core/best.gd switches it off for a moment. Vulkan does not compare: the same mode again makes it build the chain of pictures to the screen anew
	Engine.max_fps = limit(most, vsync, DisplayServer.screen_get_refresh_rate())
	var full: bool = Settings.get_v("gfx/fullscreen"); if int(full) == _full: return
	_full = int(full)
	# Windows puts a window over the whole screen together with everything behind it, which costs time and stumbles; the exclusive one goes straight to the screen
	if full != is_full(): DisplayServer.window_set_mode((DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if OS.get_name() == "Windows" else DisplayServer.WINDOW_MODE_FULLSCREEN) if full else DisplayServer.WINDOW_MODE_WINDOWED)
