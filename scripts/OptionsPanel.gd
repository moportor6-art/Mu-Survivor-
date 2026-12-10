extends Control
## Panel de opciones: sonido y gráficos. Se abre como ventana encima del menú o de la misión.
signal closed
var _opts

func _ready() -> void:
	_opts = preload("res://scripts/Opts.gd")
	theme = preload("res://scripts/MuTheme.gd").make()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var card := PanelContainer.new()
	card.position = Vector2(250, 24)
	card.custom_minimum_size = Vector2(780, 672)
	add_child(card)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	card.add_child(outer)
	var t := Label.new()
	t.text = "OPCIONES"
	t.add_theme_font_size_override("font_size", 36)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(t)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)
	_slider(v, "Volumen general", "master")
	_check(v, "Silenciar todo", "muted")
	_choice(v, "Calidad gráfica", "quality", [["baja", "Baja"], ["media", "Media"], ["alta", "Alta"]])
	_check(v, "Ajuste automático de calidad", "auto_quality")
	_choice(v, "Límite de FPS", "fps_cap", [[30, "30"], [60, "60"], [90, "90"], [120, "120"], [0, "Sin límite"]])
	_choice(v, "Resolución 3D", "render_scale", [[0.6, "60%"], [0.75, "75%"], [0.9, "90%"], [1.0, "100%"]])
	_check(v, "Niebla", "fog")
	_choice(v, "Distancia de la cámara", "zoom", [[6.0, "Cerca"], [9.0, "Normal"], [14.0, "Lejos"], [20.0, "Muy lejos"]])
	_check(v, "Mostrar FPS", "show_fps")
	_choice(v, "Tamaño del HUD", "hud_scale", [[0.8, "80%"], [1.0, "100%"], [1.25, "125%"], [1.5, "150%"]])
	_choice(v, "Tamaño del joystick", "joy_size", [[0.8, "Pequeño"], [1.0, "Normal"], [1.3, "Grande"]])
	_check(v, "Vibración", "vibration")
	var b := Button.new()
	b.text = "Cerrar"
	b.custom_minimum_size = Vector2(0, 60)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(func():
		closed.emit()
		queue_free())
	outer.add_child(b)

func _row(parent: Control, text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(300, 0)
	l.add_theme_font_size_override("font_size", 24)
	h.add_child(l)
	parent.add_child(h)
	return h

func _slider(parent: Control, text: String, key: String) -> void:
	var h := _row(parent, text)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(_opts.get_opt(key))
	s.custom_minimum_size = Vector2(320, 44)
	s.value_changed.connect(func(x):
		_opts.set_opt(key, x)
		_opts.apply())
	h.add_child(s)

func _check(parent: Control, text: String, key: String) -> void:
	var h := _row(parent, text)
	var c := CheckButton.new()
	c.button_pressed = bool(_opts.get_opt(key))
	c.toggled.connect(func(x):
		_opts.set_opt(key, x)
		_opts.apply())
	h.add_child(c)

func _choice(parent: Control, text: String, key: String, items: Array) -> void:
	var h := _row(parent, text)
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(320, 44)
	o.add_theme_font_size_override("font_size", 22)
	var cur = _opts.get_opt(key)
	for i in items.size():
		o.add_item(items[i][1], i)
		if items[i][0] == cur:
			o.select(i)
	o.item_selected.connect(func(i):
		_opts.set_opt(key, items[i][0])
		_opts.apply())
	h.add_child(o)
