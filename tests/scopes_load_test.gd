extends RefCounted
## Every script of the scopes builder must compile.
func run() -> Array:
	var f := []
	for p in ["res://ui/kit.gd", "res://panels/surface_route.gd", "res://ui/composer_fake.gd", "res://ui/composer_widgets.gd", "res://ui/composer_window.gd", "res://ui/composer_desk.gd", "res://ui/composer.gd", "res://panels/radar.gd", "res://panels/surface.gd", "res://panels/weather.gd"]:
		if not ResourceLoader.exists(p): f.append("missing " + p); continue
		var s: GDScript = load(p)
		if s == null or not s.can_instantiate(): f.append("does not compile: " + p)
	return f
