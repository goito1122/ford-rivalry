extends Control

const VIDEO_PATH: String = "res://assets/video/intro.ogv"
const COVER_PATH: String = "res://assets/ui/cover_rivalry.jpg"
const NEXT_SCENE: String = "res://scenes/title_login.tscn"

var _video_player: VideoStreamPlayer
var _loading_bar: ProgressBar
var _status_lbl: Label
var _fade_rect: ColorRect
var _using_video: bool = false
var _elapsed: float = 0.0
var _transitioning: bool = false


func _ready() -> void:
	if not OS.has_feature("web"):
		Engine.max_fps = 35

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.06, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Always display cover artwork underneath video so mobile/slow WebGL decoders NEVER flash solid grey!
	var art := TextureRect.new()
	art.texture = load(COVER_PATH)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color(0.75, 0.78, 0.86, 1.0)
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(art)

	# Load Ogg Theora intro video cleanly
	var stream: VideoStream = null
	if ResourceLoader.exists(VIDEO_PATH):
		var loaded = load(VIDEO_PATH)
		if loaded is VideoStream:
			stream = loaded
	if stream == null and FileAccess.file_exists(VIDEO_PATH):
		var theora := VideoStreamTheora.new()
		theora.file = VIDEO_PATH
		stream = theora

	if stream != null:
		_using_video = true
		_video_player = VideoStreamPlayer.new()
		_video_player.stream = stream
		_video_player.expand = true
		_video_player.set_anchors_preset(Control.PRESET_FULL_RECT)
		_video_player.finished.connect(_go_next)
		add_child(_video_player)
		_video_player.play()

	# Sleek minimal bottom loading strip so 92% of the intro video stays completely clean!
	var strip := ColorRect.new()
	strip.color = Color(0.02, 0.03, 0.06, 0.62)
	strip.anchor_top = 1.0; strip.anchor_right = 1.0; strip.anchor_bottom = 1.0
	strip.offset_top = -54
	add_child(strip)

	var hbox := HBoxContainer.new()
	hbox.anchor_top = 1.0; hbox.anchor_right = 1.0; hbox.anchor_bottom = 1.0
	hbox.offset_left = 24; hbox.offset_right = -24
	hbox.offset_top = -44; hbox.offset_bottom = -10
	hbox.add_theme_constant_override("separation", 18)
	add_child(hbox)

	_status_lbl = Label.new()
	_status_lbl.custom_minimum_size = Vector2(360, 0)
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99, 0.95))
	_status_lbl.text = "CARGANDO FORD: RIVALRY UNLEASHED... 0%"
	hbox.add_child(_status_lbl)

	_loading_bar = ProgressBar.new()
	_loading_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loading_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_loading_bar.custom_minimum_size = Vector2(0, 10)
	_loading_bar.show_percentage = false
	_loading_bar.value = 0.0
	var bg_st := StyleBoxFlat.new()
	bg_st.bg_color = Color(0.10, 0.13, 0.20, 0.90)
	bg_st.set_corner_radius_all(5)
	var fl_st := StyleBoxFlat.new()
	fl_st.bg_color = Color(0.98, 0.62, 0.12, 1.0)
	fl_st.set_corner_radius_all(5)
	_loading_bar.add_theme_stylebox_override("background", bg_st)
	_loading_bar.add_theme_stylebox_override("fill", fl_st)
	hbox.add_child(_loading_bar)

	var skip_btn := Button.new()
	skip_btn.text = "  SALTAR INTRO [ENTER]  "
	skip_btn.add_theme_font_size_override("font_size", 13)
	skip_btn.pressed.connect(_go_next)
	hbox.add_child(skip_btn)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)


func _process(delta: float) -> void:
	if _transitioning:
		_fade_rect.color.a = minf(1.0, _fade_rect.color.a + delta * 3.0)
		if _fade_rect.color.a >= 0.99:
			get_tree().change_scene_to_file(NEXT_SCENE)
		return

	_elapsed += delta
	var target_dur: float = 7.5 if _using_video else 2.6
	var pct: float = clampf((_elapsed / target_dur) * 100.0, 0.0, 100.0)
	_loading_bar.value = pct
	if pct < 45.0:
		_status_lbl.text = "CARGANDO MOTOR 3D & PERFILES... %d%%" % int(pct)
	elif pct < 90.0:
		_status_lbl.text = "PREPARANDO CAÑÓN DEL ATARDECER... %d%%" % int(pct)
	else:
		_status_lbl.text = "¡LISTO PARA INICIAR SESIÓN! 100%"

	if not _using_video and _elapsed >= 2.8:
		_go_next()
	elif _using_video and ((_video_player and not _video_player.is_playing() and _elapsed > 0.6) or _elapsed >= 8.2):
		_go_next()

	if _elapsed > 0.45 and (
		Input.is_physical_key_pressed(KEY_ENTER)
		or Input.is_physical_key_pressed(KEY_KP_ENTER)
		or Input.is_physical_key_pressed(KEY_ESCAPE)
		or Input.is_physical_key_pressed(KEY_SPACE)
	):
		_go_next()


func _input(event: InputEvent) -> void:
	if _elapsed > 0.35 and not _transitioning:
		if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed):
			_go_next()


func _go_next() -> void:
	if _transitioning:
		return
	_transitioning = true
	if _video_player:
		_video_player.stop()
