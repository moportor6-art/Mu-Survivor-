extends Node
## Flujo principal: carga el guardado, aplica ajustes y abre Lorencia.
func _ready() -> void:
	Save.load_game()
	preload("res://scripts/Opts.gd").apply()
	add_child(preload("res://scripts/Lorencia.gd").new())
