class_name Updater
extends Node
## Actualizador: compara el manifiesto publicado en GitHub (Releases -> "ultima") con lo instalado,
## descarga SOLO los paquetes que cambiaron (codigo.pck, lorencia.pck, chars.pck) y avisa si hace falta una APK nueva.
## Regla: en las actualizaciones NO se añaden class_name nuevos (usar preload()).
signal status(text: String, progress: float)
signal available(info: Dictionary)
signal finished(ok: bool, text: String)
const REPO := "moportor6-art/Mu-Survivor-"
const BASE_DEFAULT := "https://github.com/%s/releases/download/ultima/" % REPO
const RELEASES := "https://github.com/%s/releases/tag/ultima" % REPO
const DIR := "user://updates"
var remote: Dictionary = {}
var busy := false
var last_error := ""
var base := BASE_DEFAULT   # pruebas: variable de entorno MU_UPDATE_BASE

func _init() -> void:
	if OS.has_environment("MU_UPDATE_BASE"):
		base = OS.get_environment("MU_UPDATE_BASE")

static func local_info() -> Dictionary:
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
	return j if typeof(j) == TYPE_DICTIONARY else {"build": 0, "version": "0.0.0"}

func _state() -> Dictionary:
	var p := DIR + "/state.json"
	if FileAccess.file_exists(p):
		var j = JSON.parse_string(FileAccess.get_file_as_string(p))
		if typeof(j) == TYPE_DICTIONARY:
			return j
	return {"packs": [], "hashes": {}}

func _fetch(url: String) -> PackedByteArray:
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	last_error = ""
	var err := req.request(url, ["Cache-Control: no-cache"])
	if err != OK:
		last_error = "no se pudo iniciar la conexión (error %d)" % err
		req.queue_free()
		return PackedByteArray()
	var res: Array = await req.request_completed
	req.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		last_error = "sin conexión o respuesta inválida (resultado %d, código %d)" % [res[0], res[1]]
		return PackedByteArray()
	return res[3]

func check() -> Dictionary:
	if busy:
		return {}
	var body := await _fetch(base + "manifest.json")
	if body.is_empty():
		return {}
	var m = JSON.parse_string(body.get_string_from_utf8())
	if typeof(m) != TYPE_DICTIONARY:
		return {}
	remote = m
	var loc := local_info()
	var newer := int(m.get("build", 0)) > int(loc.get("build", 0))
	var info := {"version": m.get("version", "?"), "notes": m.get("notes", []), "needs_apk": int(m.get("native", 1)) > int(Engine.get_meta("native", 1)), "size": 0, "packs": []}
	var st := _state()
	for p in m.get("packs", []):
		var installed: bool = (st["packs"] as Array).has(p["name"])
		if newer and (st["hashes"].get(p["name"], "") != p["sha256"] or not installed):
			info["packs"].append(p)
			info["size"] += int(p["size"])
	if info["packs"].is_empty():
		return {}
	available.emit(info)
	return info

func open_releases() -> void:
	OS.shell_open(RELEASES)

func apply(info: Dictionary) -> void:
	if busy:
		return
	busy = true
	DirAccess.make_dir_recursive_absolute(DIR)
	var st := _state()
	var done := 0
	var total := maxi(1, info["packs"].size())
	for p in info["packs"]:
		var name: String = p["name"]
		var tmp := DIR + "/" + name + ".tmp"
		status.emit("Descargando %s (%.1f MB)…" % [name, float(p["size"]) / 1048576.0], float(done) / total)
		var req := HTTPRequest.new()
		req.download_file = ProjectSettings.globalize_path(tmp)
		req.timeout = 120.0
		add_child(req)
		req.request(base + String(p["file"]))
		var t := Timer.new()
		t.wait_time = 0.2
		add_child(t)
		t.timeout.connect(func():
			var sz := float(req.get_body_size())
			if sz > 0:
				status.emit("Descargando %s…  %d %%" % [name, int(100.0 * req.get_downloaded_bytes() / sz)], (float(done) + float(req.get_downloaded_bytes()) / sz) / total))
		t.start()
		var res: Array = await req.request_completed
		t.queue_free()
		req.queue_free()
		if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
			busy = false
			finished.emit(false, "No se pudo descargar %s (código %d)." % [name, res[1]])
			return
		if FileAccess.get_sha256(tmp) != String(p["sha256"]):
			DirAccess.remove_absolute(tmp)
			busy = false
			finished.emit(false, "El archivo %s llegó dañado. Inténtalo de nuevo." % name)
			return
		DirAccess.rename_absolute(tmp, DIR + "/" + name)
		if not (st["packs"] as Array).has(name):
			(st["packs"] as Array).append(name)
		st["hashes"][name] = p["sha256"]
		done += 1
	st["version"] = remote.get("version", "")
	st["build"] = maxi(int(remote.get("build", 0)), int(Engine.get_meta("apk_build", 0)) + 1)
	st["native"] = int(remote.get("native", 1))
	var f := FileAccess.open(DIR + "/state.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(st))
	f.close()
	busy = false
	status.emit("Listo", 1.0)
	finished.emit(true, "Versión %s instalada. Cierra el juego y ábrelo de nuevo para aplicarla." % st["version"])
