extends Node3D
## Lorencia (Mu 0.99b) en 3D: terreno, ~2.900 objetos, jugador y monstruos de muestra.
const DIR := "res://assets/lorencia/"
const CH := "res://assets/mu_chars/"
const N := 256
const BLOCK := 4 | 8
const Opts_ = preload("res://scripts/Opts.gd")
var heights := PackedFloat32Array()
var attr := PackedByteArray()
var cam: Camera3D
var player: Node3D
var pos := Vector3(133, 0, -130)   # puerta de Lorencia (aprox.)
var yaw := 0.0
var speed := 5.0
var zoom := 9.0
var joy_id := -1
var joy_base := Vector2.ZERO
var joy_vec := Vector2.ZERO
var lbl: Label
var mesh_cache := {}
var monsters: Array = []
var frames := 0
var vis_nodes: Array = []
var env: Environment
var hud_root: Control
var joy_vis: Control
var slow_t := 0.0
var roofs: Array = []   # {node, inv, box}

func _ready() -> void:
	add_to_group("quality")
	zoom = float(Opts_.get_opt("zoom"))
	if OS.has_environment("L2_POS"):
		var p := OS.get_environment("L2_POS").split(",")
		pos = Vector3(float(p[0]), 0, float(p[1]))
	if OS.has_environment("L2_ZOOM"):
		zoom = float(OS.get_environment("L2_ZOOM"))
	_env()
	_terrain()
	_objects()
	_player()
	_monsters()
	_hud()
	surv = preload("res://scripts/Survivor.gd").new()
	add_child(surv)
	pos.y = _h(pos.x, -pos.z)

func _env() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	env = e
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.42, 0.55, 0.75)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.85, 0.9)
	e.ambient_light_energy = 1.0
	e.fog_enabled = true
	e.fog_light_color = Color(0.5, 0.62, 0.8)
	e.fog_density = 0.006
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 0.6
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 220.0
	add_child(cam)
	cam.make_current()

func _h(x: float, y: float) -> float:
	var ix := clampi(int(x), 0, N - 2)
	var iy := clampi(int(y), 0, N - 2)
	var fx := clampf(x - ix, 0.0, 1.0)
	var fy := clampf(y - iy, 0.0, 1.0)
	var a := heights[iy * N + ix]
	var b := heights[iy * N + ix + 1]
	var c := heights[(iy + 1) * N + ix]
	var d := heights[(iy + 1) * N + ix + 1]
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)

var blk_grid := {}   # celda 4 m -> lista de colisiones [cx, cz, hx, hz, axx, axz, azx, azz]

func _build_blockers(list: Array) -> void:
	for b in list:
		var r := maxf(float(b[2]), float(b[3])) * 1.5 + 0.5
		var x0 := int(floor((float(b[0]) - r) / 4.0))
		var x1 := int(floor((float(b[0]) + r) / 4.0))
		var z0 := int(floor((float(b[1]) - r) / 4.0))
		var z1 := int(floor((float(b[1]) + r) / 4.0))
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var key := gx * 4096 + gz
				if not blk_grid.has(key):
					blk_grid[key] = []
				blk_grid[key].append(b)

func _blocked(x: float, y: float) -> bool:
	var ix := int(x)
	var iy := int(y)
	if ix < 0 or iy < 0 or ix >= N or iy >= N:
		return true
	if (attr[iy * N + ix] & BLOCK) != 0:
		return true
	var wz := -y
	var key := int(floor(x / 4.0)) * 4096 + int(floor(wz / 4.0))
	if blk_grid.has(key):
		for b in blk_grid[key]:
			var dx: float = x - float(b[0])
			var dz: float = wz - float(b[1])
			var lx: float = dx * float(b[4]) + dz * float(b[5])
			var lz: float = dx * float(b[6]) + dz * float(b[7])
			if absf(lx) < float(b[2]) + 0.25 and absf(lz) < float(b[3]) + 0.25:
				return true
	return false

func _terrain() -> void:
	heights = FileAccess.get_file_as_bytes(DIR + "height.f32").to_float32_array()
	attr = FileAccess.get_file_as_bytes(DIR + "attr.u8")
	var tex: Texture2D = load(DIR + "ground.jpg")
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_back;\nuniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;\nuniform sampler2D detail : filter_linear_mipmap, repeat_enable;\nvoid fragment() {\n\tvec3 g = texture(ground, UV).rgb;\n\tfloat d = texture(detail, UV * 128.0).r;\n\tALBEDO = g * (1.0 + (d - 0.5) * 1.1);\n}\n"
	mat.shader = sh
	mat.set_shader_parameter("ground", tex)
	mat.set_shader_parameter("detail", load(DIR + "detail.png"))
	var C := 32
	for cy in range(0, N, C):
		for cx in range(0, N, C):
			var verts := PackedVector3Array()
			var uvs := PackedVector2Array()
			var idx := PackedInt32Array()
			var w := mini(C, N - 1 - cx) + 1
			var hh := mini(C, N - 1 - cy) + 1
			for y in range(hh):
				for x in range(w):
					var gx := cx + x
					var gy := cy + y
					verts.append(Vector3(gx, heights[gy * N + gx], -gy))
					uvs.append(Vector2(gx / float(N), 1.0 - gy / float(N)))
			for y in range(hh - 1):
				for x in range(w - 1):
					var i := y * w + x
					idx.append_array([i, i + w, i + 1, i + 1, i + w, i + w + 1])
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_TEX_UV] = uvs
			arr[Mesh.ARRAY_INDEX] = idx
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

func _get_mesh(path: String) -> Mesh:
	if mesh_cache.has(path):
		return mesh_cache[path]
	var m: Mesh = null
	if ResourceLoader.exists(path):
		var inst: Node = load(path).instantiate()
		var mi := _find_mesh(inst)
		if mi:
			m = mi.mesh
			var nm := path.get_file()
			if nm.begins_with("Light") or nm.begins_with("FireLight") or nm.begins_with("Bonfire"):
				for i in range(m.get_surface_count()):
					var mt = m.surface_get_material(i)
					if mt is BaseMaterial3D:
						mt = mt.duplicate()
						mt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
						mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
						mt.cull_mode = BaseMaterial3D.CULL_DISABLED
						m.surface_set_material(i, mt)
		inst.free()
	mesh_cache[path] = m
	return m

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r:
			return r
	return null

func _objects() -> void:
	var lay = JSON.parse_string(FileAccess.get_file_as_string(DIR + "layout.json"))
	var groups := {}
	var roofset: Array = lay.get("roofs", [])
	_build_blockers(lay.get("blockers", []))
	for o in lay["objects"]:
		if o[0] == "PoseBox01":
			continue   # caja auxiliar de poses, no se dibuja
		if roofset.has(o[0]):
			_add_house(o)
			continue
		var k := "%s|%d|%d" % [o[0], int(o[1] / 32.0), int(o[3] / 32.0)]
		if not groups.has(k):
			groups[k] = []
		groups[k].append(o)
	for k in groups:
		var items: Array = groups[k]
		var m := _get_mesh(DIR + "mesh/" + String(items[0][0]) + ".gltf")
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = items.size()
		for i in range(items.size()):
			var o: Array = items[i]
			var r: Array = o[4]
			var b := Basis(Vector3(r[0], r[3], r[6]), Vector3(r[1], r[4], r[7]), Vector3(r[2], r[5], r[8])).scaled(Vector3.ONE * float(o[5]))
			mm.set_instance_transform(i, Transform3D(b, Vector3(o[1], o[2], o[3])))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.visibility_range_end = 110.0
		vis_nodes.append(inst)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)

var cls_n := 2
var pl_ap: AnimationPlayer
var w_hand: Node3D
var w_back: Node3D
var w_back2: Node3D
var anim_lock := 0.0
var cur_anim := ""
var surv: Node

func _player() -> void:
	player = Node3D.new()
	add_child(player)
	cls_n = int(Save.data.get("class", 2))
	if OS.has_environment("MU_CLASS"):
		cls_n = int(OS.get_environment("MU_CLASS"))
	if OS.has_environment("MU_YAW"):
		yaw = deg_to_rad(float(OS.get_environment("MU_YAW")))
	set_class(cls_n)

func set_class(n: int) -> void:
	cls_n = clampi(n, 1, 7)
	Save.data["class"] = cls_n
	for c in player.get_children():
		c.queue_free()
	var path := CH + "mesh/class%02d.gltf" % cls_n
	if not ResourceLoader.exists(path):
		return
	var inst: Node3D = load(path).instantiate()
	player.add_child(inst)
	pl_ap = _find_ap(inst)
	if pl_ap:
		for a in ["idle", "walk"]:
			if pl_ap.has_animation(a):
				pl_ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	cur_anim = ""
	w_hand = inst.find_child("weapon0", true, false)
	w_back = inst.find_child("weapon1", true, false)
	w_back2 = inst.find_child("weapon2", true, false)

func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r:
			return r
	return null

func play_anim(name: String, once := false) -> void:
	if pl_ap == null or not pl_ap.has_animation(name):
		return
	if once:
		anim_lock = minf(0.45, pl_ap.get_animation(name).length)
		pl_ap.play(name, 0.08)
		cur_anim = name
	elif cur_anim != name and anim_lock <= 0.0:
		pl_ap.play(name, 0.15)
		cur_anim = name

func face_to(p: Vector3) -> void:
	var d := p - pos
	yaw = atan2(-d.x, -d.z)

func teleport(p: Vector3) -> void:
	pos = Vector3(p.x, _h(p.x, -p.z), p.z)

func _monsters() -> void:
	pass

func _hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.theme = preload("res://scripts/MuTheme.gd").make()
	cl.add_child(hud_root)
	lbl = Label.new()
	lbl.position = Vector2(20, 12)
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 6)
	hud_root.add_child(lbl)
	var mb := Button.new()
	mb.text = "Menú"
	mb.position = Vector2(1160, 12)
	mb.size = Vector2(100, 56)
	mb.add_theme_font_size_override("font_size", 24)
	mb.pressed.connect(func():
		var mp := preload("res://scripts/MenuPanel.gd").new()
		hud_root.add_child(mp))
	hud_root.add_child(mb)
	joy_vis = Control.new()
	joy_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_vis.draw.connect(func():
		if joy_id != -1:
			var sz: float = 90.0 * float(Opts_.get_opt("joy_size"))
			var base_l: Vector2 = joy_base * Vector2(1280.0, 720.0) / get_viewport().get_visible_rect().size
			joy_vis.draw_arc(base_l, sz, 0, TAU, 48, Color(1, 1, 1, 0.45), 4.0)
			joy_vis.draw_circle(base_l + joy_vec * sz, sz * 0.38, Color(1, 0.85, 0.4, 0.6)))
	hud_root.add_child(joy_vis)
	on_quality()
	if OS.has_environment("MU_MENU"):
		var mp := preload("res://scripts/MenuPanel.gd").new()
		hud_root.add_child(mp)
		if OS.get_environment("MU_MENU") == "opts":
			mp.add_child(preload("res://scripts/OptionsPanel.gd").new())

## Lo llama Opts.apply() cuando cambian los ajustes de gráficos o del HUD.
func on_quality() -> void:
	var p: Dictionary = Opts_.preset()
	if cam:
		cam.far = float(p["far"])
	for n in vis_nodes:
		n.visibility_range_end = float(p["vis"])
	if env:
		env.fog_enabled = bool(Opts_.get_opt("fog"))
		env.fog_density = float(p["fog_density"])
	zoom = float(Opts_.get_opt("zoom"))
	if hud_root:
		var hs: float = float(Opts_.get_opt("hud_scale"))
		lbl.scale = Vector2(hs, hs)
		lbl.visible = bool(Opts_.get_opt("show_fps"))

func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed and joy_id == -1 and ev.position.x < get_viewport().get_visible_rect().size.x * 0.5:
			joy_id = ev.index
			joy_base = ev.position
			joy_vec = Vector2.ZERO
		elif not ev.pressed and ev.index == joy_id:
			joy_id = -1
			joy_vec = Vector2.ZERO
	elif ev is InputEventScreenDrag and ev.index == joy_id:
		joy_vec = ((ev.position - joy_base) / (90.0 * float(Opts_.get_opt("joy_size")))).limit_length(1.0)

func _process(dt: float) -> void:
	var v := joy_vec
	if surv and surv.paused:
		v = Vector2.ZERO
	var k := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if k != Vector2.ZERO and not (surv and surv.paused):
		v = k
	if v.length() > 0.15:
		var step := Vector3(v.x, 0, v.y).normalized() * speed * dt
		for s in [step, Vector3(step.x, 0, 0), Vector3(0, 0, step.z)]:
			var np: Vector3 = pos + s
			if not _blocked(np.x, -np.z):
				pos = np
				break
		yaw = lerp_angle(yaw, atan2(-v.x, -v.y), 0.25)
		play_anim("walk")
	else:
		play_anim("idle")
	anim_lock = maxf(0.0, anim_lock - dt)
	pos.y = _h(pos.x, -pos.z)
	_update_roofs()
	var armed: bool = surv != null and surv.active
	if w_hand:
		w_hand.visible = armed
	if w_back:
		w_back.visible = not armed
	if w_back2:
		w_back2.visible = not armed
	player.position = pos
	player.rotation.y = yaw + PI
	cam.position = pos + Vector3(0, zoom * 0.9, zoom * 0.65)
	cam.look_at(pos + Vector3(0, 1.0, 0))
	joy_vis.queue_redraw()
	_auto_quality(dt)
	lbl.text = "Lorencia   FPS %d   dibujos %d" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]

	frames += 1
	if OS.has_environment("MU_SHOT") and frames == (int(OS.get_environment("MU_FRAMES")) if OS.has_environment("MU_FRAMES") else 40):
		get_viewport().get_texture().get_image().save_png(OS.get_environment("MU_SHOT") + "/shot.png")
		get_tree().quit()

func _add_house(o: Array) -> void:
	var r: Array = o[4]
	var b := Basis(Vector3(r[0], r[3], r[6]), Vector3(r[1], r[4], r[7]), Vector3(r[2], r[5], r[8])).scaled(Vector3.ONE * float(o[5]))
	var t := Transform3D(b, Vector3(o[1], o[2], o[3]))
	var m := _get_mesh(DIR + "mesh/" + String(o[0]) + ".gltf")
	var mr := _get_mesh(DIR + "mesh/" + String(o[0]) + "_roof.gltf")
	if m == null:
		return
	var body := MeshInstance3D.new()
	body.mesh = m
	body.transform = t
	body.visibility_range_end = 110.0
	vis_nodes.append(body)
	add_child(body)
	if mr:
		var roof := MeshInstance3D.new()
		roof.mesh = mr
		roof.transform = t
		roof.visibility_range_end = 110.0
		vis_nodes.append(roof)
		add_child(roof)
		var bb := m.get_aabb().merge(mr.get_aabb())
		roofs.append({"node": roof, "inv": t.affine_inverse(), "box": bb.grow(-0.25)})

func _update_roofs() -> void:
	for h in roofs:
		var lp: Vector3 = h["inv"] * (pos + Vector3(0, 0.9, 0))
		var bx: AABB = h["box"]
		h["node"].visible = not (lp.x > bx.position.x and lp.x < bx.end.x and lp.z > bx.position.z and lp.z < bx.end.z)

func _auto_quality(dt: float) -> void:
	if not bool(Opts_.get_opt("auto_quality")):
		return
	var target := float(Engine.max_fps) if Engine.max_fps > 0 else float(DisplayServer.screen_get_refresh_rate())
	if target <= 0.0 or target > 120.0:
		target = 60.0
	if Engine.get_frames_per_second() < target * 0.6 and frames > 180:
		slow_t += dt
		if slow_t > 4.0:
			slow_t = 0.0
			Opts_.step_quality(-1)
	else:
		slow_t = maxf(0.0, slow_t - dt)
