extends Control
## Menú del juego: opciones, actualizaciones, créditos. Se abre desde el botón "Menú".
signal closed
var _updater: Updater
var _upd_label: Label
var _upd_btn: Button
var _upd_info := {}
var _applied := false

func _ready() -> void:
	theme = preload("res://scripts/MuTheme.gd").make()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var card := PanelContainer.new()
	card.position = Vector2(340, 60)
	card.custom_minimum_size = Vector2(600, 0)
	add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)
	var t := Label.new()
	t.text = "MU SURVIVOR"
	t.add_theme_font_size_override("font_size", 42)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	_btn(box, "Continuar", func(): closed.emit(); queue_free())
	_btn(box, "Opciones", func(): add_child(preload("res://scripts/OptionsPanel.gd").new()))
	_btn(box, "Créditos", _credits)
	_upd_label = Label.new()
	_upd_label.add_theme_font_size_override("font_size", 20)
	_upd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_upd_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_upd_label)
	_upd_btn = _btn(box, "Buscar actualizaciones", _on_upd)
	_updater = Updater.new()
	add_child(_updater)
	_updater.status.connect(func(x, _p): _upd_label.text = x)
	_updater.finished.connect(func(ok, x):
		_upd_label.text = x
		_upd_btn.disabled = false
		_upd_info = {}
		_upd_btn.text = "Cerrar el juego para aplicar" if ok else "Buscar actualizaciones"
		_applied = ok)
	var ver := Label.new()
	var li := Updater.local_info()
	ver.text = "build %s (%s) - proyecto de fans, gratuito y sin fines de lucro - paquetes %d" % [li.get("build", 0), li.get("version", "?"), int(Engine.get_meta("packs_loaded", 0))]
	ver.add_theme_font_size_override("font_size", 16)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(ver)
	_check(true)

func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 58)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _check(silent: bool) -> void:
	_upd_btn.disabled = true
	_upd_label.text = "Buscando actualizaciones..."
	_upd_info = await _updater.check()
	_upd_btn.disabled = false
	if _upd_info.is_empty():
		if _updater.last_error != "":
			_upd_label.text = "No se pudo buscar actualizaciones: %s." % _updater.last_error
		else:
			_upd_label.text = "" if silent else "Estás al día (servidor: build %s, tu juego: build %s)." % [_updater.remote.get("build", "?"), Updater.local_info().get("build", 0)]
		_upd_btn.text = "Buscar actualizaciones"
		return
	var notes := ""
	for n in _upd_info["notes"]:
		notes += "\n- " + String(n)
	if _upd_info["needs_apk"]:
		_upd_label.text = "Nueva versión %s: hay que descargar la APK nueva.%s" % [_upd_info["version"], notes]
		_upd_btn.text = "Descargar APK"
	else:
		_upd_label.text = "Nueva versión %s (%.1f MB).%s" % [_upd_info["version"], float(_upd_info["size"]) / 1048576.0, notes]
		_upd_btn.text = "Actualizar ahora"

func _on_upd() -> void:
	if _applied:
		get_tree().quit()
	elif _upd_info.is_empty():
		_check(false)
	elif _upd_info["needs_apk"]:
		_updater.open_releases()
	else:
		_upd_btn.disabled = true
		_updater.apply(_upd_info)

func _credits() -> void:
	var ov := ColorRect.new()
	ov.color = Color(0, 0, 0, 0.9)
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ov)
	var l := Label.new()
	l.text = "MU SURVIVOR\n\nProyecto de aficionados, gratuito, sin donaciones ni fines de lucro.\nMU Online es propiedad de Webzen; recursos usados con autorización de Webzen y del equipo de MU Leyenda.\nHecho con Godot 4.3.\n\nToca para cerrar."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 140
	l.offset_right = -140
	ov.add_child(l)
	ov.gui_input.connect(func(ev):
		if ev is InputEventMouseButton or ev is InputEventScreenTouch:
			ov.queue_free())
