extends RefCounted
## Tema visual sencillo estilo Mu (negro y dorado). Sin class_name (apto para actualizar por paquete).
static func make() -> Theme:
	var t := Theme.new()
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = {"normal": Color(0.09, 0.08, 0.07, 0.95), "hover": Color(0.2, 0.15, 0.08, 0.98), "pressed": Color(0.35, 0.24, 0.1, 1.0), "disabled": Color(0.1, 0.1, 0.1, 0.6)}[st]
		s.set_border_width_all(2)
		s.border_color = Color(0.72, 0.56, 0.22) if st != "disabled" else Color(0.3, 0.3, 0.3)
		s.set_corner_radius_all(4)
		s.content_margin_left = 14
		s.content_margin_right = 14
		s.content_margin_top = 8
		s.content_margin_bottom = 8
		t.set_stylebox(st, "Button", s)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(0.95, 0.88, 0.66))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.5, 0.5))
	var p := StyleBoxFlat.new()
	p.bg_color = Color(0.05, 0.045, 0.04, 0.96)
	p.set_border_width_all(2)
	p.border_color = Color(0.72, 0.56, 0.22)
	p.set_corner_radius_all(6)
	p.set_content_margin_all(18)
	t.set_stylebox("panel", "PanelContainer", p)
	return t
