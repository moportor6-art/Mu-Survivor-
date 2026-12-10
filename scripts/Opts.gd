extends RefCounted
## Ajustes de gráficos y control (mismo esquema que L2 Lazona Survivor). Se guardan en el save.
## Sin class_name a propósito: así se puede actualizar por paquete.
const DEFAULTS := {
	"quality": "alta", "auto_quality": true, "show_fps": true, "fps_cap": 60, "render_scale": 1.0,
	"hud_scale": 1.0, "joy_size": 1.0, "vibration": true, "fog": true,
	"zoom": 9.0, "master": 0.8, "muted": false,
}
const PRESETS := {
	"baja":  {"far": 90.0,  "vis": 50.0,  "fog_density": 0.014, "fps_cap": 30},
	"media": {"far": 150.0, "vis": 85.0,  "fog_density": 0.009, "fps_cap": 60},
	"alta":  {"far": 240.0, "vis": 130.0, "fog_density": 0.006, "fps_cap": 60},
}
const ORDER := ["baja", "media", "alta"]

static func get_opt(k: String):
	var s: Dictionary = Save.data.get("settings", {})
	return s.get(k, DEFAULTS[k])

static func set_opt(k: String, v) -> void:
	if not Save.data.has("settings"):
		Save.data["settings"] = {}
	Save.data["settings"][k] = v
	Save.save_game()

static func preset() -> Dictionary:
	return PRESETS[get_opt("quality")]

static func step_quality(delta: int) -> bool:
	var i: int = ORDER.find(get_opt("quality")) + delta
	if i < 0 or i >= ORDER.size():
		return false
	set_opt("quality", ORDER[i])
	apply()
	return true

static func apply() -> void:
	var cap: int = int(get_opt("fps_cap"))
	if get_opt("quality") == "baja":
		cap = 30 if cap == 0 else mini(cap, 30)
	Engine.max_fps = cap
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if (cap == 0 or cap > 60) else DisplayServer.VSYNC_ENABLED)
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.root.scaling_3d_scale = float(get_opt("render_scale"))
		tree.call_group("quality", "on_quality")
		AudioServer.set_bus_mute(0, bool(get_opt("muted")))
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, float(get_opt("master")))))
