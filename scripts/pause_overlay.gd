extends CanvasLayer

const SettingsUI := preload("res://scripts/settings_panel.gd")

## In-race Pause & Persistent Settings menu (processes while SceneTree is paused).

signal toggle_requested()
signal resume_requested()
signal restart_requested()
signal garage_requested()
signal settings_changed(kind: String)

var can_open_callback: Callable = Callable()

var _backdrop: ColorRect
var _panel: PanelContainer
var _status_lbl: Label
var _confirm_box: PanelContainer
var _confirm_lbl: Label
var _confirm_yes_btn: Button
var _confirm_action: String = ""
var _settings_vbox: VBoxContainer
var _scroll: ScrollContainer


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.02, 0.03, 0.07, 0.78)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.04
	_panel.anchor_bottom = 0.96
	_panel.offset_left = -360.0
	_panel.offset_right = 360.0
	_panel.offset_top = 0.0
	_panel.offset_bottom = 0.0
	_panel.add_theme_stylebox_override(
		"panel",
		SettingsUI.make_style(Color(0.04, 0.06, 0.12, 0.97), Color(0.18, 0.76, 1.0, 0.95), 14, 2)
	)
	_backdrop.add_child(_panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	_panel.add_child(root_v)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_v.add_child(hdr)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 2)
	hdr.add_child(title_v)

	var title_l := Label.new()
	title_l.text = "MENÚ DE PAUSA"
	title_l.add_theme_font_size_override("font_size", 22)
	title_l.add_theme_color_override("font_color", Color(0.32, 0.90, 1.0, 1.0))
	title_v.add_child(title_l)

	_status_lbl = Label.new()
	_status_lbl.text = "Carrera en pausa (progreso guardado)"
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.98, 0.92))
	title_v.add_child(_status_lbl)

	var close_btn := Button.new()
	close_btn.text = " X "
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.add_theme_stylebox_override("normal", SettingsUI.make_style(Color(0.10, 0.14, 0.24, 0.95), Color(0.32, 0.78, 1.0, 0.8), 8, 1))
	close_btn.pressed.connect(func() -> void: resume_requested.emit())
	hdr.add_child(close_btn)

	# Primary Navigation Actions
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	root_v.add_child(act_row)

	var btn_resume := Button.new()
	btn_resume.text = "REANUDAR"
	btn_resume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_resume.custom_minimum_size = Vector2(0, 48)
	btn_resume.add_theme_font_size_override("font_size", 15)
	btn_resume.add_theme_color_override("font_color", Color(0.03, 0.06, 0.08, 1.0))
	btn_resume.add_theme_stylebox_override("normal", SettingsUI.make_style(Color(0.18, 0.88, 0.64, 1.0), Color(0.55, 1.0, 0.82, 1.0), 8, 2))
	btn_resume.add_theme_stylebox_override("hover", SettingsUI.make_style(Color(0.28, 0.96, 0.72, 1.0), Color(1, 1, 1, 1), 8, 2))
	btn_resume.pressed.connect(func() -> void: resume_requested.emit())
	act_row.add_child(btn_resume)

	var btn_restart := Button.new()
	btn_restart.text = "REINICIAR"
	btn_restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_restart.custom_minimum_size = Vector2(0, 48)
	btn_restart.add_theme_font_size_override("font_size", 14)
	btn_restart.add_theme_stylebox_override("normal", SettingsUI.make_style(Color(0.24, 0.16, 0.06, 0.96), Color(1.0, 0.68, 0.16, 0.95), 8, 2))
	btn_restart.add_theme_stylebox_override("hover", SettingsUI.make_style(Color(0.34, 0.22, 0.08, 1.0), Color(1.0, 0.85, 0.35, 1.0), 8, 2))
	btn_restart.pressed.connect(func() -> void: _ask_confirm("restart"))
	act_row.add_child(btn_restart)

	var btn_garage := Button.new()
	btn_garage.text = "VOLVER AL GARAJE"
	btn_garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_garage.custom_minimum_size = Vector2(0, 48)
	btn_garage.add_theme_font_size_override("font_size", 14)
	btn_garage.add_theme_stylebox_override("normal", SettingsUI.make_style(Color(0.30, 0.09, 0.11, 0.96), Color(1.0, 0.36, 0.30, 0.95), 8, 2))
	btn_garage.add_theme_stylebox_override("hover", SettingsUI.make_style(Color(0.42, 0.12, 0.15, 1.0), Color(1.0, 0.55, 0.48, 1.0), 8, 2))
	btn_garage.pressed.connect(func() -> void: _ask_confirm("garage"))
	act_row.add_child(btn_garage)

	# Inline Explicit Confirmation Box (prevents accidental loss of race progress)
	_confirm_box = PanelContainer.new()
	_confirm_box.visible = false
	_confirm_box.add_theme_stylebox_override(
		"panel",
		SettingsUI.make_style(Color(0.18, 0.08, 0.08, 0.96), Color(1.0, 0.45, 0.25, 1.0), 8, 2)
	)
	root_v.add_child(_confirm_box)

	var cv := HBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	_confirm_box.add_child(cv)

	_confirm_lbl = Label.new()
	_confirm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_confirm_lbl.add_theme_font_size_override("font_size", 13)
	_confirm_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.80, 1.0))
	cv.add_child(_confirm_lbl)

	_confirm_yes_btn = Button.new()
	_confirm_yes_btn.text = "CONFIRMAR"
	_confirm_yes_btn.custom_minimum_size = Vector2(124, 42)
	_confirm_yes_btn.add_theme_font_size_override("font_size", 13)
	_confirm_yes_btn.add_theme_stylebox_override("normal", SettingsUI.make_style(Color(0.76, 0.18, 0.16, 1.0), Color(1.0, 0.72, 0.62, 1.0), 7, 2))
	_confirm_yes_btn.pressed.connect(_on_confirm_yes)
	cv.add_child(_confirm_yes_btn)

	var confirm_no_btn := Button.new()
	confirm_no_btn.text = "CANCELAR"
	confirm_no_btn.custom_minimum_size = Vector2(110, 42)
	confirm_no_btn.add_theme_font_size_override("font_size", 13)
	confirm_no_btn.add_theme_stylebox_override("normal", SettingsUI.make_style(Color(0.10, 0.14, 0.22, 0.95), Color(0.42, 0.56, 0.74, 0.9), 7, 1))
	confirm_no_btn.pressed.connect(_clear_confirm)
	cv.add_child(confirm_no_btn)

	var sep := HSeparator.new()
	root_v.add_child(sep)

	# Scrollable Settings Area (fits cleanly on small landscape mobile screens!)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(_scroll)

	_settings_vbox = VBoxContainer.new()
	_settings_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_vbox.add_theme_constant_override("separation", 8)
	_scroll.add_child(_settings_vbox)


func open_with_status(status_text: String) -> void:
	_clear_confirm()
	if _status_lbl:
		_status_lbl.text = status_text
	_rebuild_settings()
	if _scroll:
		_scroll.scroll_vertical = 0
	visible = true


func close_menu() -> void:
	_clear_confirm()
	visible = false


func _rebuild_settings() -> void:
	if _settings_vbox == null:
		return
	for ch in _settings_vbox.get_children():
		ch.queue_free()
	var gs := get_node_or_null("/root/GameState")
	SettingsUI.populate_settings(_settings_vbox, gs, func(kind: String) -> void:
		settings_changed.emit(kind)
	)


func _ask_confirm(action_name: String) -> void:
	_confirm_action = action_name
	if action_name == "restart":
		_confirm_lbl.text = "¿Reiniciar la carrera desde la salida? Se perderá el progreso actual."
		_confirm_yes_btn.text = "SÍ, REINICIAR"
	else:
		_confirm_lbl.text = "¿Volver al garaje? Se perderá el progreso de esta carrera."
		_confirm_yes_btn.text = "SÍ, SALIR"
	_confirm_box.visible = true


func _clear_confirm() -> void:
	_confirm_action = ""
	if _confirm_box:
		_confirm_box.visible = false


func _on_confirm_yes() -> void:
	var act: String = _confirm_action
	_clear_confirm()
	if act == "restart":
		restart_requested.emit()
	elif act == "garage":
		garage_requested.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		var is_toggle: bool = (
			kev.keycode == KEY_ESCAPE
			or kev.physical_keycode == KEY_ESCAPE
			or kev.keycode == KEY_M
			or kev.physical_keycode == KEY_M
		)
		if not is_toggle:
			return
		if visible:
			get_viewport().set_input_as_handled()
			resume_requested.emit()
		elif can_open_callback.is_valid() and bool(can_open_callback.call()):
			get_viewport().set_input_as_handled()
			toggle_requested.emit()
