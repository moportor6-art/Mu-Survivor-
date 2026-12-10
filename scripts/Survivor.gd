extends Node
## Modo survivor sobre el mapa de Lorencia: oleadas de monstruos, habilidades automáticas por clase,
## niveles con mejoras y un jefe a los 5 minutos.
const CH := "res://assets/mu_chars/mesh/"
const Opts_ = preload("res://scripts/Opts.gd")
const CLASSES := [
	{"n": "Dark Wizard", "hp": 70, "w": "bolt", "spd": 5.0},
	{"n": "Dark Knight", "hp": 130, "w": "strike", "spd": 5.0},
	{"n": "Fairy Elf", "hp": 90, "w": "arrow", "spd": 5.4},
	{"n": "Magic Gladiator", "hp": 110, "w": "strike", "spd": 5.2},
	{"n": "Dark Lord", "hp": 100, "w": "ring", "spd": 5.0},
	{"n": "Summoner", "hp": 85, "w": "aura", "spd": 5.0},
	{"n": "Rage Fighter", "hp": 120, "w": "fist", "spd": 5.6},
]
const WNAME := {"strike": "Tajo", "bolt": "Energy Ball", "arrow": "Flechas", "ring": "Fire Burst", "aura": "Aura de fuego", "fist": "Puñetazos"}
const TIERS := [[1, 2, 3, 4], [5, 6, 7, 8, 9, 10], [11, 12, 13, 14, 15, 16], [17, 18, 19, 20, 21, 22]]
const BOSS_AT := 300.0
const MAX_FOES := 55
var lor: Node3D
var active := false
var paused := false
var t := 0.0
var cls := 1
var hp := 100.0
var max_hp := 100.0
var xp := 0
var need := 8
var lvl := 1
var kills := 0
var zen_run := 0
var inv := 0.0
var spawn_t := 0.0
var boss_spawned := false
var boss: Dictionary = {}
var foes: Array = []
var shots: Array = []
var fx: Array = []
var W := {"strike": 0, "bolt": 0, "arrow": 0, "ring": 0, "aura": 0, "fist": 0}
var cd := {"strike": 0.0, "bolt": 0.0, "arrow": 0.0, "ring": 0.0, "aura": 0.0, "fist": 0.0}
var dmg_mult := 1.0
var cd_mult := 1.0
var spd_mult := 1.0
var regen := 0.0
var anim_alt := 0
var scene_cache := {}
var hud: CanvasLayer
var root: Control
var bar_hp: ProgressBar
var bar_xp: ProgressBar
var lbl: Label
var bar_boss: ProgressBar
var panel: Control
var hint: Label
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	lor = get_parent()
	rng.randomize()
	hud = CanvasLayer.new()
	add_child(hud)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = preload("res://scripts/MuTheme.gd").make()
	hud.add_child(root)
	bar_hp = _bar(Vector2(20, 64), Color(0.8, 0.12, 0.12))
	bar_xp = _bar(Vector2(20, 96), Color(0.2, 0.5, 0.95))
	bar_xp.custom_minimum_size.y = 14
	bar_xp.size.y = 14
	lbl = Label.new()
	lbl.position = Vector2(20, 116)
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 6)
	root.add_child(lbl)
	bar_boss = _bar(Vector2(340, 20), Color(0.9, 0.55, 0.1))
	bar_boss.size = Vector2(600, 22)
	bar_boss.visible = false
	var b := Button.new()
	b.text = "Cazar"
	b.position = Vector2(1160, 80)
	b.size = Vector2(100, 56)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(_show_class_select)
	root.add_child(b)
	root.get_child(root.get_child_count() - 1).name = "BtnCazar"
	hint = Label.new()
	hint.text = "Pulsa «Cazar» (arriba a la derecha) para pelear"
	hint.position = Vector2(320, 640)
	hint.size = Vector2(640, 40)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 6)
	root.add_child(hint)
	_show_hud(false)
	if OS.has_environment("MU_HUNT"):
		start(int(OS.get_environment("MU_HUNT")))
		if OS.has_environment("MU_TS"):
			Engine.time_scale = float(OS.get_environment("MU_TS"))

func _bar(p: Vector2, c: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.position = p
	pb.size = Vector2(300, 26)
	pb.show_percentage = false
	var fg := StyleBoxFlat.new()
	fg.bg_color = c
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	pb.add_theme_stylebox_override("fill", fg)
	pb.add_theme_stylebox_override("background", bg)
	root.add_child(pb)
	return pb

func _show_hud(on: bool) -> void:
	bar_hp.visible = on
	bar_xp.visible = on
	lbl.visible = on
	if hint:
		hint.visible = not on
	root.get_node("BtnCazar").visible = not on

# --- selección de clase ---
func _show_class_select() -> void:
	if active or panel:
		return
	panel = _make_panel("ELIGE TU CLASE")
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	panel.get_child(1).get_child(0).add_child(g)
	for i in CLASSES.size():
		var c: Dictionary = CLASSES[i]
		var bt := Button.new()
		bt.text = "%s  (%s)" % [c["n"], WNAME[c["w"]]]
		bt.custom_minimum_size = Vector2(300, 56)
		bt.add_theme_font_size_override("font_size", 22)
		bt.pressed.connect(func():
			panel.queue_free()
			panel = null
			start(i))
		g.add_child(bt)
	var cancel := Button.new()
	cancel.text = "Cancelar"
	cancel.custom_minimum_size = Vector2(0, 52)
	cancel.pressed.connect(func():
		panel.queue_free()
		panel = null)
	panel.get_child(1).get_child(0).add_child(cancel)

func _make_panel(title: String) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(dim)
	var card := PanelContainer.new()
	card.position = Vector2(300, 70)
	card.custom_minimum_size = Vector2(680, 0)
	c.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 36)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	root.add_child(c)
	# estructura: c -> [dim, card -> v -> ...]; get_child(1).get_child(0) = v
	return c

# --- inicio y fin ---
func start(ci: int) -> void:
	cls = ci
	var c: Dictionary = CLASSES[cls]
	lor.set_class(cls + 1)
	max_hp = float(c["hp"])
	hp = max_hp
	lor.speed = float(c["spd"])
	for k in W:
		W[k] = 0
		cd[k] = 0.0
	W[c["w"]] = 1
	dmg_mult = 1.0
	cd_mult = 1.0
	spd_mult = 1.0
	regen = 0.0
	xp = 0
	need = 8
	lvl = 1
	kills = 0
	zen_run = 0
	t = 0.0
	spawn_t = 0.0
	boss_spawned = false
	boss = {}
	_clear()
	lor.teleport(_field_spot())
	active = true
	paused = false
	_show_hud(true)
	bar_boss.visible = false

func _field_spot() -> Vector3:
	for r in range(0, 60, 3):
		for a in range(0, 360, 30):
			var x := 135.0 + r * cos(deg_to_rad(a))
			var y := 60.0 + r * sin(deg_to_rad(a))
			var ok := true
			for dx in [-4, 0, 4]:
				for dy in [-4, 0, 4]:
					if lor._blocked(x + dx, y + dy):
						ok = false
			if ok:
				return Vector3(x, 0, -y)
	return Vector3(135, 0, -60)

func _clear() -> void:
	for f in foes:
		f["node"].queue_free()
	foes.clear()
	for s in shots:
		s["node"].queue_free()
	shots.clear()

func end(win: bool) -> void:
	active = false
	var reward := zen_run + (500 if win else 0)
	Save.data["zen"] = int(Save.data.get("zen", 0)) + reward
	Save.data["level"] = maxi(int(Save.data.get("level", 1)), lvl)
	Save.save_game()
	_clear()
	_show_hud(false)
	bar_boss.visible = false
	lor.play_anim("idle")
	panel = _make_panel("¡VICTORIA!" if win else "HAS CAÍDO")
	var v: VBoxContainer = panel.get_child(1).get_child(0)
	var l := Label.new()
	l.text = "Tiempo %s   Nivel %d   Bajas %d\nZen ganado: %d   (total %d)" % [_fmt(t), lvl, kills, reward, int(Save.data["zen"])]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	v.add_child(l)
	var b := Button.new()
	b.text = "Volver a Lorencia"
	b.custom_minimum_size = Vector2(0, 60)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(func():
		panel.queue_free()
		panel = null
		lor.speed = 5.0
		lor.teleport(Vector3(133, 0, -130)))
	v.add_child(b)

func _fmt(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

# --- bucle ---
func _process(dt: float) -> void:
	if not active or paused:
		return
	t += dt
	inv = maxf(0.0, inv - dt)
	hp = minf(max_hp, hp + regen * dt)
	_spawn(dt)
	_weapons(dt)
	_foes(dt)
	_shots(dt)
	_fx(dt)
	if not boss_spawned and t >= BOSS_AT:
		_spawn_boss()
	bar_hp.max_value = max_hp
	bar_hp.value = hp
	bar_xp.max_value = need
	bar_xp.value = xp
	lbl.text = "Nv %d    %s    Bajas %d    Zen %d    HP %d/%d" % [lvl, _fmt(t), kills, zen_run, int(hp), int(max_hp)]
	if not boss.is_empty():
		bar_boss.max_value = boss["mhp"]
		bar_boss.value = maxf(0.0, boss["hp"])
	if hp <= 0.0:
		lor.play_anim("die", true)
		end(false)

func _tier() -> int:
	return clampi(int(t / 90.0), 0, TIERS.size() - 1)

func _spawn(dt: float) -> void:
	spawn_t -= dt
	if spawn_t > 0.0:
		return
	spawn_t = maxf(0.3, 1.3 - t / 260.0)
	var n := 1 + int(t / 70.0)
	for i in n:
		if foes.size() >= MAX_FOES:
			return
		var a := rng.randf() * TAU
		var r := rng.randf_range(14.0, 19.0)
		var p: Vector3 = lor.pos + Vector3(cos(a) * r, 0, sin(a) * r)
		if lor._blocked(p.x, -p.z):
			continue
		var tr := _tier()
		var file: int = TIERS[tr][rng.randi() % TIERS[tr].size()]
		_add_foe(file, p, 1.0, 14.0 + t * 0.12 + tr * 14.0, 5.0 + tr * 3.0, rng.randf_range(2.0, 3.0) + tr * 0.15, 1 + tr)

func _spawn_boss() -> void:
	boss_spawned = true
	var a := rng.randf() * TAU
	var p: Vector3 = lor.pos + Vector3(cos(a) * 14, 0, sin(a) * 14)
	if lor._blocked(p.x, -p.z):
		p = lor.pos + Vector3(8, 0, 0)
	boss = _add_foe(30, p, 2.4, 1800.0, 24.0, 2.6, 50)
	boss["boss"] = true
	bar_boss.visible = true

func _load(file: int) -> PackedScene:
	var path := CH + "monster%02d.gltf" % file
	if not scene_cache.has(path):
		scene_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return scene_cache[path]

func _add_foe(file: int, p: Vector3, size: float, hpv: float, dmg: float, spd: float, xpv: int) -> Dictionary:
	var ps := _load(file)
	if ps == null:
		ps = _load(1)
	var n: Node3D = ps.instantiate()
	var sc := 0.75 * size
	n.scale = Vector3.ONE * sc
	n.position = Vector3(p.x, lor._h(p.x, -p.z), p.z)
	lor.add_child(n)
	var ap := _find_ap(n)
	_loop_anims(ap)
	if ap:
		ap.play("walk")
	var f := {"sc": sc, "node": n, "ap": ap, "hp": hpv, "mhp": hpv, "dmg": dmg, "spd": spd, "xp": xpv, "dead": false, "dt": 0.0, "hit": 0.0, "atk": 0.0, "r": 0.9 * size, "boss": false, "size": size}
	foes.append(f)
	return f

func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r:
			return r
	return null

func _loop_anims(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	for a in ["idle", "walk"]:
		if ap.has_animation(a):
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR

func _nearest(maxd: float, skip: Array = []) -> Dictionary:
	var best := {}
	var bd := maxd
	for f in foes:
		if f["dead"] or skip.has(f):
			continue
		var d: float = (f["node"].position - lor.pos).length()
		if d < bd:
			bd = d
			best = f
	return best

func _dmg_at(f: Dictionary, amount: float) -> void:
	if f["dead"]:
		return
	f["hp"] -= amount
	f["hit"] = 0.14
	_float_text(f["node"].position + Vector3(0, 2.2 * f["size"], 0), str(int(amount)))
	if f["hp"] <= 0.0:
		f["dead"] = true
		f["dt"] = 1.1
		kills += 1
		zen_run += 3 + int(f["xp"]) * 2
		xp += int(f["xp"])
		if f["ap"] and f["ap"].has_animation("die"):
			f["ap"].play("die")
		if f["boss"]:
			end(true)
			return
		while xp >= need:
			xp -= need
			lvl += 1
			need = 8 + lvl * 6
			_level_up()

func _float_text(p: Vector3, s: String) -> void:
	var l := Label3D.new()
	l.text = s
	l.pixel_size = 0.012
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.outline_size = 8
	l.modulate = Color(1, 0.9, 0.4)
	l.position = p
	lor.add_child(l)
	fx.append({"node": l, "t": 0.7, "vy": 2.0})

func _fx(dt: float) -> void:
	for e in fx.duplicate():
		e["t"] -= dt
		e["node"].position.y += e.get("vy", 0.0) * dt
		if e.has("grow_xz"):
			e["node"].scale += Vector3(1, 0, 1) * e["grow_xz"] * dt
			var mt_: StandardMaterial3D = e["mat"]
			var k_: float = clampf(e["t"] / e["t0"], 0.0, 1.0)
			mt_.albedo_color.a = k_
		elif e.has("grow"):
			e["node"].scale += Vector3.ONE * e["grow"] * dt
		if e["t"] <= 0.0:
			e["node"].queue_free()
			fx.erase(e)

# --- habilidades ---
func _weapons(dt: float) -> void:
	for k in W:
		if W[k] <= 0:
			continue
		cd[k] -= dt
		if cd[k] > 0.0:
			continue
		var lv: int = W[k]
		match k:
			"strike", "fist":
				var rng_ := (2.6 + 0.25 * lv) if k == "strike" else (2.2 + 0.2 * lv)
				var dmg := ((22.0 + 7.0 * lv) if k == "strike" else (11.0 + 4.0 * lv)) * dmg_mult
				var near := _nearest(rng_ + 1.0)
				if near.is_empty():
					cd[k] = 0.15
					continue
				cd[k] = ((0.9 - 0.05 * lv) if k == "strike" else (0.45 - 0.02 * lv)) * cd_mult
				lor.face_to(near["node"].position)
				lor.play_anim("atk%d" % (1 + anim_alt % 2), true)
				anim_alt += 1
				var fwd: Vector3 = (near["node"].position - lor.pos).normalized()
				for f in foes:
					if f["dead"]:
						continue
					var d: Vector3 = f["node"].position - lor.pos
					d.y = 0.0
					if d.length() < rng_ + f["r"] and d.normalized().dot(Vector3(fwd.x, 0, fwd.z)) > 0.2:
						_dmg_at(f, dmg)
						f["node"].position += d.normalized() * 0.5
				_slash(Vector3(fwd.x, 0, fwd.z), rng_, Color(1.0, 0.85, 0.35) if k == "strike" else Color(1.0, 0.6, 0.3))
			"bolt", "arrow":
				var near := _nearest(16.0)
				if near.is_empty():
					cd[k] = 0.15
					continue
				cd[k] = ((1.0 - 0.06 * lv) if k == "bolt" else (0.75 - 0.04 * lv)) * cd_mult
				lor.face_to(near["node"].position)
				lor.play_anim("cast" if k == "bolt" else "atk1", true)
				var cnt := (1 + lv / 2) if k == "bolt" else (2 + lv / 2)
				var dmg := ((12.0 + 4.0 * lv) if k == "bolt" else (7.0 + 3.0 * lv)) * dmg_mult
				var skip: Array = []
				for i in cnt:
					var tg := _nearest(16.0, skip) if i > 0 else near
					if tg.is_empty():
						tg = near
					skip.append(tg)
					_shoot(tg, dmg, lv >= 3, Color(0.4, 0.6, 1.0) if k == "bolt" else Color(0.7, 1.0, 0.4), i * 0.25 - (cnt - 1) * 0.125)
			"ring":
				cd[k] = (2.2 - 0.1 * lv) * cd_mult
				var rr := 4.0 + 0.3 * lv
				lor.play_anim("cast", true)
				_flash(lor.pos, rr, Color(1.0, 0.45, 0.1, 0.55), 0.45)
				for f in foes:
					if not f["dead"] and (f["node"].position - lor.pos).length() < rr + f["r"]:
						_dmg_at(f, (20.0 + 6.0 * lv) * dmg_mult)
			"aura":
				cd[k] = 0.5 * cd_mult
				var rr := 2.6 + 0.3 * lv
				_flash(lor.pos, rr, Color(1.0, 0.3, 0.1, 0.3), 0.3)
				for f in foes:
					if not f["dead"] and (f["node"].position - lor.pos).length() < rr + f["r"]:
						_dmg_at(f, (4.0 + 2.0 * lv) * dmg_mult)

var slash_tex: ImageTexture

func _slash_texture() -> ImageTexture:
	if slash_tex:
		return slash_tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (x + 0.5) / n * 2.0 - 1.0
			var dy := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var a := atan2(dx, -dy)   # 0 = hacia adelante (arriba en la imagen)
			var arc := clampf(1.0 - absf(a) / 1.25, 0.0, 1.0)
			var ring := clampf(1.0 - absf(r - 0.78) / 0.22, 0.0, 1.0)
			var al := arc * ring
			img.set_pixel(x, y, Color(1, 1, 1, al * al * 1.4))
	slash_tex = ImageTexture.create_from_image(img)
	return slash_tex

func _slash(fwd: Vector3, rr: float, col: Color) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(rr * 2.0, rr * 2.0)
	q.orientation = PlaneMesh.FACE_Y
	m.mesh = q
	var mt := StandardMaterial3D.new()
	mt.albedo_texture = _slash_texture()
	mt.albedo_color = col
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	mt.no_depth_test = true
	m.material_override = mt
	m.position = Vector3(lor.pos.x, lor.pos.y + 1.0, lor.pos.z)
	m.rotation.y = atan2(-fwd.x, -fwd.z)
	lor.add_child(m)
	fx.append({"node": m, "t": 0.35, "grow": 1.0})

var ring_tex: ImageTexture

func _ring_texture() -> ImageTexture:
	if ring_tex:
		return ring_tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (x + 0.5) / n * 2.0 - 1.0
			var dy := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var edge := clampf(1.0 - absf(r - 0.9) / 0.1, 0.0, 1.0)
			var glow := clampf((r - 0.3) / 0.6, 0.0, 1.0) * 0.18 * (1.0 if r < 1.0 else 0.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(edge + glow, 0.0, 1.0)))
	ring_tex = ImageTexture.create_from_image(img)
	return ring_tex

func _flash(p: Vector3, r: float, c: Color, life: float) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(r * 2.0, r * 2.0)
	q.orientation = PlaneMesh.FACE_Y
	m.mesh = q
	var mt := StandardMaterial3D.new()
	mt.albedo_texture = _ring_texture()
	mt.albedo_color = Color(c.r, c.g, c.b, 1.0)
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mt
	m.position = Vector3(p.x, lor._h(p.x, -p.z) + 0.2, p.z)
	m.scale = Vector3(0.6, 1.0, 0.6)
	lor.add_child(m)
	fx.append({"node": m, "t": life, "t0": life, "grow": 0.0, "grow_xz": 0.4 / life, "mat": mt, "a": 1.0})

func _shoot(tg: Dictionary, dmg: float, pierce: bool, col: Color, spread: float) -> void:
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.22
	sp.height = 0.44
	m.mesh = sp
	var mt := StandardMaterial3D.new()
	mt.albedo_color = col
	mt.emission_enabled = true
	mt.emission = col
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mt
	var from: Vector3 = lor.pos + Vector3(0, 1.2, 0)
	m.position = from
	lor.add_child(m)
	var dir: Vector3 = (tg["node"].position + Vector3(0, 1.0, 0) - from).normalized()
	dir = dir.rotated(Vector3.UP, spread)
	shots.append({"node": m, "dir": dir, "dmg": dmg, "pierce": pierce, "life": 1.6, "hit": []})

func _shots(dt: float) -> void:
	for s in shots.duplicate():
		s["node"].position += s["dir"] * 15.0 * dt
		s["life"] -= dt
		var gone: bool = s["life"] <= 0.0
		for f in foes:
			if f["dead"] or s["hit"].has(f):
				continue
			if (f["node"].position + Vector3(0, 1.0, 0) - s["node"].position).length() < 0.8 * f["size"] + 0.3:
				_dmg_at(f, s["dmg"])
				s["hit"].append(f)
				if not s["pierce"]:
					gone = true
					break
		if gone:
			s["node"].queue_free()
			shots.erase(s)

# --- enemigos ---
func _foes(dt: float) -> void:
	var pp: Vector3 = lor.pos
	for f in foes.duplicate():
		var n: Node3D = f["node"]
		if f["dead"]:
			f["dt"] -= dt
			if f["dt"] <= 0.0:
				n.queue_free()
				foes.erase(f)
			continue
		f["hit"] = maxf(0.0, f["hit"] - dt)
		n.scale = Vector3.ONE * f["sc"] * (1.0 + (0.18 if f["hit"] > 0.0 else 0.0))
		var to := pp - n.position
		to.y = 0.0
		var d := to.length()
		f["atk"] = maxf(0.0, f["atk"] - dt)
		if d > 1.3 * f["size"]:
			var step: Vector3 = to / d * f["spd"] * dt
			var np := n.position + step
			if not lor._blocked(np.x, -np.z):
				n.position = np
			elif not lor._blocked(n.position.x + step.x, -n.position.z):
				n.position.x += step.x
			elif not lor._blocked(n.position.x, -(n.position.z + step.z)):
				n.position.z += step.z
			n.position.y = lor._h(n.position.x, -n.position.z)
			if f["ap"] and f["ap"].current_animation != "walk" and f["atk"] <= 0.0:
				f["ap"].play("walk")
		else:
			if f["atk"] <= 0.0:
				f["atk"] = 1.1
				if f["ap"]:
					f["ap"].play("atk1" if rng.randf() < 0.6 else "atk2")
				if inv <= 0.0:
					hp -= f["dmg"]
					inv = 0.35
					if bool(Opts_.get_opt("vibration")):
						Input.vibrate_handheld(30)
		n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), 0.2)
		# separación entre enemigos
		for g in foes:
			if g != f and not g["dead"]:
				var dd: Vector3 = n.position - g["node"].position
				dd.y = 0.0
				var l := dd.length()
				if l < 0.7 and l > 0.001:
					n.position += dd / l * (0.7 - l) * 0.5

# --- mejoras ---
func _level_up() -> void:
	paused = true
	var pool := [
		["Daño +20%", func(): dmg_mult += 0.2],
		["Velocidad de ataque +15%", func(): cd_mult *= 0.85],
		["Vida máxima +25", func():
			max_hp += 25.0
			hp += 25.0],
		["Velocidad de movimiento +10%", func(): lor.speed *= 1.1],
		["Regeneración de vida", func(): regen += 1.5],
		["Curación completa", func(): hp = max_hp],
	]
	for k in W:
		var title: String = ("Mejorar " if W[k] > 0 else "Nueva habilidad: ") + WNAME[k]
		if W[k] < 8:
			var key: String = k
			pool.append([title, func(): W[key] += 1])
	pool.shuffle()
	panel = _make_panel("¡NIVEL %d!" % lvl)
	var v: VBoxContainer = panel.get_child(1).get_child(0)
	for i in 3:
		var op: Array = pool[i]
		var b := Button.new()
		b.text = op[0]
		b.custom_minimum_size = Vector2(0, 62)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func():
			op[1].call()
			panel.queue_free()
			panel = null
			paused = false)
		v.add_child(b)
