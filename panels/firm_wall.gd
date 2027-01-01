extends Control
## Office on floor 7. The whole airport. Comes with the company (career/firm.gd).

func setup(_ctx := {}) -> void: pass
func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Color("0c0f10")); draw_string(ThemeDB.fallback_font, Vector2(60, 110), "The whole airport", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color("dfe7e8"))
