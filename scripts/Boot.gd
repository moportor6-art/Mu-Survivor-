extends Node
## Arranque. Vive solo en la APK (nunca va en los paquetes de actualización).
## Carga los paquetes .pck descargados por el actualizador y pasa a la escena principal.

const NATIVE := 1   # versión de la parte nativa (APK). Se sube cuando cambia el motor o los permisos.

func _ready() -> void:
	Engine.set_meta("native", NATIVE)
	var apk_build := 0
	var vj = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
	if typeof(vj) == TYPE_DICTIONARY:
		apk_build = int(vj.get("build", 0))
	Engine.set_meta("apk_build", apk_build)
	Engine.set_meta("packs_loaded", 0)
	var dir := "user://updates"
	var sp := dir + "/state.json"
	if FileAccess.file_exists(sp):
		var st = JSON.parse_string(FileAccess.get_file_as_string(sp))
		if typeof(st) == TYPE_DICTIONARY and int(st.get("native", 0)) == NATIVE and int(st.get("build", 0)) > apk_build:
			var packs: Array = st.get("packs", [])
			packs.sort_custom(func(a, b): return String(a) != "codigo.pck" and String(b) == "codigo.pck")   # el código va el último
			for p in packs:
				var f: String = dir + "/" + String(p)
				if FileAccess.file_exists(f):
					var ok := ProjectSettings.load_resource_pack(f, true)
					print("[boot] paquete ", f, " -> ", ok)
					if ok:
						Engine.set_meta("packs_loaded", int(Engine.get_meta("packs_loaded")) + 1)
	get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")
