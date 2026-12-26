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
	if scale < 0.995:
		if metal and RenderingServer.get_rendering_device() and RenderingServer.get_rendering_device().has_feature(RenderingDevice.SUPPORTS_METALFX_TEMPORAL): vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
		else: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.msaa_3d = Viewport.MSAA_DISABLED
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 and scale >= 0.995 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.anisotropic_filtering_level = [Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][q]
	vp.mesh_lod_threshold = [2.0, 1.4, 1.0, 0.7][q]
	# ---- shadows
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192, 8192][q], q < 2)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	for l in [sun, moon]:
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		l.directional_shadow_max_distance = [900.0, 1300.0, 1700.0, 2000.0][q]
		# split 1 is the cab itself (nothing lies between the windows and the ground 50 m below), the rest share the airfield
		var m: float = l.directional_shadow_max_distance
		l.directional_shadow_split_1 = (170.0 if q == 0 else 14.0) / m; l.directional_shadow_split_2 = 230.0 / m; l.directional_shadow_split_3 = 620.0 / m
	# ---- screen-space effects
	env.ssao_enabled = q >= 1; env.ssil_enabled = q >= 3; env.ssr_enabled = q >= 2
	RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][q], q < 3, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	env.ssr_max_steps = 40 if q < 3 else 72
	env.glow_enabled = true
	RenderingServer.environment_glow_set_use_bicubic_upscale(q >= 2)

static func apply_window() -> void:
	if DisplayServer.get_name() == "headless": return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Settings.get_v("gfx/vsync") else DisplayServer.VSYNC_DISABLED)
	var full: bool = Settings.get_v("gfx/fullscreen"); var mode := DisplayServer.window_get_mode(); var is_full := mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if full != is_full: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
