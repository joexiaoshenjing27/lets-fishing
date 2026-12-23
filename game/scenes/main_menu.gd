extends Node3D

var _cam: Camera3D
var _boat: Node3D
var _wb: WorldBuilder
var _t: float = 0.0
var _name_edit: LineEdit
var _room_edit: LineEdit
var _status_lbl: Label
var _hat_idx: int = 0
var _outfit_idx: int = 1
var _hat_btn: Button
var _outfit_btn: Button

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_3d_backdrop()
	_build_ui()
	Net.status_changed.connect(func(msg: String):
		if _status_lbl != null:
			_status_lbl.text = msg
	)

func _build_3d_backdrop() -> void:
	_wb = WorldBuilder.new()
	add_child(_wb)
	_wb.build_world()

	_boat = _wb.load_model("boat.glb")
	_boat.position = Vector3(0, 0.3, 44)
	add_child(_boat)

	_cam = Camera3D.new()
	_cam.fov = 65.0
	_cam.position = Vector3(16, 10, 58)
	add_child(_cam)
	_cam.look_at(Vector3(0, 4, 15))

func _process(delta: float) -> void:
	_t += delta
	if _wb != null and _wb.water_mat != null:
		_wb.water_mat.set_shader_parameter("u_time", _t)
	if _boat != null:
		_boat.position.y = _wb.get_wave_height(_boat.position.x, _boat.position.z, _t) + 0.2
		_boat.rotation.z = sin(_t * 1.5) * 0.05
	if _cam != null:
		_cam.position = Vector3(sin(_t * 0.14) * 24.0, 9.5 + sin(_t * 0.3) * 1.0, 56.0 + cos(_t * 0.14) * 10.0)
		_cam.look_at(Vector3(0, 3.5, 18))

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.14, 0.22, 0.88)
	sb.border_color = Color("#FFEF4D")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(520, 0)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "HOW TO FISH · 渔力全开"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color("#FFEF4D"))
	vb.add_child(title)

	var sub := Label.new()
	sub.text = I18n.t("Godot 4.8 网页复刻 · 49种生物 · 5主岛+5迷你岛 · Cloudflare TURN 联机", "Godot 4.8 Web Edition · 49 Creatures · 5 Islands · Cloudflare TURN Co-op")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color("#9AD8FF"))
	vb.add_child(sub)

	# Player name
	_name_edit = LineEdit.new()
	_name_edit.text = GameState.player_name
	_name_edit.placeholder_text = I18n.t("输入玩家昵称", "Player Name")
	vb.add_child(_name_edit)

	# Colors row
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	vb.add_child(crow)
	_hat_btn = Button.new()
	_hat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hat_btn.pressed.connect(func():
		_hat_idx = (_hat_idx + 1) % Config.PLAYER_COLORS.size()
		_refresh_color_btns()
	)
	crow.add_child(_hat_btn)

	_outfit_btn = Button.new()
	_outfit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outfit_btn.pressed.connect(func():
		_outfit_idx = (_outfit_idx + 1) % Config.PLAYER_COLORS.size()
		_refresh_color_btns()
	)
	crow.add_child(_outfit_btn)
	_refresh_color_btns()

	# Solo / Host buttons
	var btn_solo := _make_btn(I18n.t("单人游玩 (Singleplayer)", "Singleplayer"), Color("#F5B81A"), Color("#1A1200"))
	btn_solo.pressed.connect(func():
		_save_profile()
		GameState.network_role = "solo"
		GameState.reset_new_game()
		get_tree().change_scene_to_file("res://scenes/world.tscn")
	)
	vb.add_child(btn_solo)

	var btn_host := _make_btn(I18n.t("创建联机房间 (Host · Cloudflare TURN)", "Host Co-op Room (Cloudflare TURN)"), Color("#2ECC71"), Color("#FFFFFF"))
	btn_host.pressed.connect(func():
		_save_profile()
		GameState.reset_new_game()
		Net.host_room()
	)
	vb.add_child(btn_host)

	# Join row
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 8)
	vb.add_child(jrow)
	_room_edit = LineEdit.new()
	_room_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_edit.placeholder_text = I18n.t("输入 6 位房间码加入", "Enter 6-char Room Code")
	jrow.add_child(_room_edit)
	var btn_join := _make_btn(I18n.t("加入房间", "Join"), Color("#3498DB"), Color("#FFFFFF"))
	btn_join.pressed.connect(func():
		_save_profile()
		Net.join_room(_room_edit.text)
	)
	jrow.add_child(btn_join)

	var btn_lang := Button.new()
	btn_lang.text = "Language / 语言: 简体中文 ↔ English"
	btn_lang.pressed.connect(func():
		I18n.toggle_lang()
		get_tree().reload_current_scene()
	)
	vb.add_child(btn_lang)

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color("#FFEF4D"))
	_status_lbl.text = I18n.t("操作：WASD移动 · 左键蓄力甩竿/开火 · 右键收线/瞄准/吃鱼 · E交互/开船 · B换饵 · Tab图鉴 · T聊天", "WASD Move · LMB Cast/Fire · RMB Reel/ADS/Eat · E Interact/Boat · B Bait · Tab Journal")
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_status_lbl)

func _make_btn(label: String, bg: Color, fg: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(0, 44)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_color_override("font_color", fg)
	return b

func _refresh_color_btns() -> void:
	var hc: Dictionary = Config.PLAYER_COLORS[_hat_idx]
	var oc: Dictionary = Config.PLAYER_COLORS[_outfit_idx]
	GameState.hat_color = str(hc["hex"])
	GameState.outfit_color = str(oc["hex"])
	_hat_btn.text = "%s: %s" % [I18n.t("帽子", "Hat"), I18n.t(str(hc["zh"]), str(hc["en"]))]
	_outfit_btn.text = "%s: %s" % [I18n.t("服装", "Outfit"), I18n.t(str(oc["zh"]), str(oc["en"]))]

func _save_profile() -> void:
	var n := _name_edit.text.strip_edges()
	GameState.player_name = n if not n.is_empty() else "BeanFisher"
