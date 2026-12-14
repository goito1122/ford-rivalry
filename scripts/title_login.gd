extends Control

const COVER_PATH: String = "res://assets/ui/cover_rivalry.jpg"
const GARAGE_SCENE: String = "res://scenes/garage_menu.tscn"

var _prompt_lbl: Label
var _dim_bg: ColorRect
var _login_card: PanelContainer
var _tab_login: Button
var _tab_reg: Button
var _user_edit: LineEdit
var _pass_edit: LineEdit
var _remember_chk: CheckBox
var _msg_lbl: Label
var _submit_btn: Button

var _showing_login: bool = false
var _is_register_mode: bool = false
var _pulse_t: float = 0.0
var _fade_rect: ColorRect
var _fade_in_a: float = 1.0
var _fading_out: bool = false
var _card_anim_t: float = 0.0


func _ready() -> void:
	if not OS.has_feature("web"):
		Engine.max_fps = 40

	# Full-screen Cover Art (FORD: RIVALRY UNLEASHED)
	var cover := TextureRect.new()
	cover.texture = load(COVER_PATH)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cover)

	# Bottom subtle dark bar to cleanly hold our pulsing start prompt
	var bot_shade := ColorRect.new()
	bot_shade.color = Color(0.02, 0.03, 0.06, 0.72)
	bot_shade.anchor_top = 1.0; bot_shade.anchor_right = 1.0; bot_shade.anchor_bottom = 1.0
	bot_shade.offset_top = -64
	add_child(bot_shade)

	_prompt_lbl = Label.new()
	_prompt_lbl.text = "PRESIONA CUALQUIER BOTÓN O CLIC PARA INICIAR SESIÓN"
	_prompt_lbl.anchor_left = 0.5; _prompt_lbl.anchor_right = 0.5
	_prompt_lbl.anchor_top = 1.0; _prompt_lbl.anchor_bottom = 1.0
	_prompt_lbl.offset_left = -460; _prompt_lbl.offset_right = 460
	_prompt_lbl.offset_top = -52; _prompt_lbl.offset_bottom = -12
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 21)
	_prompt_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 1.0))
	_prompt_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.95))
	_prompt_lbl.add_theme_constant_override("outline_size", 5)
	add_child(_prompt_lbl)

	# Dimmed backdrop behind Login Modal
	_dim_bg = ColorRect.new()
	_dim_bg.color = Color(0.02, 0.04, 0.09, 0.62)
	_dim_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim_bg.visible = false
	add_child(_dim_bg)

	_build_login_modal()

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.02, 0.03, 0.06, 1.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)


func _style(bg: Color, border: Color, rad: int = 10, bw: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(rad)
	s.content_margin_left = 16; s.content_margin_right = 16
	s.content_margin_top = 12; s.content_margin_bottom = 12
	return s


func _build_login_modal() -> void:
	_login_card = PanelContainer.new()
	_login_card.anchor_left = 0.5; _login_card.anchor_right = 0.5
	_login_card.anchor_top = 0.54; _login_card.anchor_bottom = 0.54
	_login_card.offset_left = -240; _login_card.offset_right = 240
	_login_card.offset_top = -205; _login_card.offset_bottom = 205
	_login_card.add_theme_stylebox_override("panel", _style(Color(0.05, 0.07, 0.13, 0.94), Color(0.18, 0.72, 1.0, 0.95), 14, 2))
	_login_card.visible = false
	add_child(_login_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_login_card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ACCESO DE PILOTO — RIVALRY UNLEASHED"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 18)
	hdr.add_theme_color_override("font_color", Color(0.28, 0.85, 1.0, 1.0))
	vb.add_child(hdr)

	# Mode tabs: Login vs Register
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	vb.add_child(tab_row)

	_tab_login = Button.new()
	_tab_login.text = "INICIAR SESIÓN"
	_tab_login.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_login.custom_minimum_size = Vector2(0, 38)
	_tab_login.pressed.connect(func() -> void: _set_register_mode(false))
	tab_row.add_child(_tab_login)

	_tab_reg = Button.new()
	_tab_reg.text = "CREAR CUENTA"
	_tab_reg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_reg.custom_minimum_size = Vector2(0, 38)
	_tab_reg.pressed.connect(func() -> void: _set_register_mode(true))
	tab_row.add_child(_tab_reg)

	var u_lbl := Label.new()
	u_lbl.text = "NOMBRE DE PILOTO (Usuario)"
	u_lbl.add_theme_font_size_override("font_size", 12)
	u_lbl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94, 1.0))
	vb.add_child(u_lbl)

	_user_edit = LineEdit.new()
	_user_edit.placeholder_text = "Ej: RACER_FORD"
	_user_edit.text = GameState.remembered_user if GameState.remembered_user != "" else "RACER_FORD"
	_user_edit.custom_minimum_size = Vector2(0, 40)
	_user_edit.add_theme_stylebox_override("normal", _style(Color(0.08, 0.11, 0.19, 1.0), Color(0.25, 0.45, 0.72, 0.9), 6, 1))
	vb.add_child(_user_edit)

	var p_lbl := Label.new()
	p_lbl.text = "CONTRASEÑA"
	p_lbl.add_theme_font_size_override("font_size", 12)
	p_lbl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94, 1.0))
	vb.add_child(p_lbl)

	_pass_edit = LineEdit.new()
	_pass_edit.placeholder_text = "Contraseña (demo: 1234)"
	_pass_edit.text = "1234" if _user_edit.text == "RACER_FORD" else ""
	_pass_edit.secret = true
	_pass_edit.custom_minimum_size = Vector2(0, 40)
	_pass_edit.add_theme_stylebox_override("normal", _style(Color(0.08, 0.11, 0.19, 1.0), Color(0.25, 0.45, 0.72, 0.9), 6, 1))
	_pass_edit.text_submitted.connect(func(_t: String) -> void: _on_submit())
	vb.add_child(_pass_edit)

	_remember_chk = CheckBox.new()
	_remember_chk.text = "Recordar mi usuario en esta PC"
	_remember_chk.button_pressed = true
	vb.add_child(_remember_chk)

	_msg_lbl = Label.new()
	_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_msg_lbl.add_theme_font_size_override("font_size", 13)
	_msg_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.32, 1.0))
	_msg_lbl.text = "Cuenta lista para probar: RACER_FORD / 1234"
	vb.add_child(_msg_lbl)

	_submit_btn = Button.new()
	_submit_btn.text = "ENTRAR AL GARAJE  >>"
	_submit_btn.custom_minimum_size = Vector2(0, 48)
	_submit_btn.add_theme_font_size_override("font_size", 17)
	_submit_btn.add_theme_stylebox_override("normal", _style(Color(0.95, 0.56, 0.08, 1.0), Color(1.0, 0.84, 0.35, 1.0), 8, 2))
	_submit_btn.add_theme_stylebox_override("hover", _style(Color(1.0, 0.66, 0.14, 1.0), Color(1, 1, 1, 1), 8, 2))
	_submit_btn.pressed.connect(_on_submit)
	vb.add_child(_submit_btn)

	_set_register_mode(false)


func _set_register_mode(reg: bool) -> void:
	_is_register_mode = reg
	var active_st := _style(Color(0.12, 0.38, 0.72, 1.0), Color(0.32, 0.86, 1.0, 1.0), 6, 2)
	var idle_st := _style(Color(0.08, 0.10, 0.16, 0.9), Color(0.24, 0.30, 0.42, 0.8), 6, 1)
	_tab_login.add_theme_stylebox_override("normal", idle_st if reg else active_st)
	_tab_reg.add_theme_stylebox_override("normal", active_st if reg else idle_st)
	if reg:
		_submit_btn.text = "CREAR CUENTA Y ENTRAR  >>"
		_user_edit.text = ""
		_pass_edit.text = ""
		_msg_lbl.add_theme_color_override("font_color", Color(0.45, 0.92, 0.65, 1.0))
		_msg_lbl.text = "Recibirás $25,000 + Mustang Dark Horse gratis."
	else:
		_submit_btn.text = "ENTRAR AL GARAJE  >>"
		if _user_edit.text == "":
			_user_edit.text = "RACER_FORD"
			_pass_edit.text = "1234"
		_msg_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.32, 1.0))
		_msg_lbl.text = "Cuenta lista: RACER_FORD / 1234 (o tu cuenta creada)."


func _on_submit() -> void:
	var res: Dictionary
	if _is_register_mode:
		res = GameState.register(_user_edit.text, _pass_edit.text, _remember_chk.button_pressed)
	else:
		res = GameState.login(_user_edit.text, _pass_edit.text, _remember_chk.button_pressed)

	if res["ok"]:
		_msg_lbl.add_theme_color_override("font_color", Color(0.32, 0.96, 0.56, 1.0))
		_msg_lbl.text = res["msg"]
		_fading_out = true
	else:
		_msg_lbl.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28, 1.0))
		_msg_lbl.text = res["msg"]


func _input(event: InputEvent) -> void:
	if _fading_out:
		return
	if not _showing_login:
		if (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			_showing_login = true
			_prompt_lbl.visible = false
			_dim_bg.visible = true
			_dim_bg.modulate.a = 0.0
			_login_card.visible = true
			_login_card.modulate.a = 0.0
			_card_anim_t = 0.0
			_user_edit.grab_focus()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _fading_out:
		_fade_rect.color.a = minf(1.0, _fade_rect.color.a + delta * 3.0)
		if _fade_rect.color.a >= 0.99:
			get_tree().change_scene_to_file(GARAGE_SCENE)
		return
	if _fade_in_a > 0.0:
		_fade_in_a = maxf(0.0, _fade_in_a - delta * 2.2)
		_fade_rect.color.a = _fade_in_a
	if _showing_login:
		if _card_anim_t < 1.0:
			_card_anim_t = minf(1.0, _card_anim_t + delta * 4.5)
			var ease_v: float = 1.0 - pow(1.0 - _card_anim_t, 3.0)
			_dim_bg.modulate.a = ease_v
			_login_card.modulate.a = ease_v
	else:
		_pulse_t += delta
		_prompt_lbl.modulate.a = 0.45 + 0.55 * absf(sin(_pulse_t * 2.6))
