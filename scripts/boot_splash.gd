extends Control

const VIDEO_PATH: String = "res://assets/video/intro.ogv"
const COVER_PATH: String = "res://assets/ui/cover_rivalry.jpg"
const NEXT_SCENE: String = "res://scenes/title_login.tscn"

var _video_player: VideoStreamPlayer
var _cover_art: TextureRect
var _brand_lbl: Label
var _skip_btn: Button
var _fade_rect: ColorRect
var _using_video: bool = false
var _elapsed: float = 0.0
var _transitioning: bool = false
var _fade_in_alpha: float = 1.0


func _ready() -> void:
	if not OS.has_feature("web"):
		Engine.max_fps = 35

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.06, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Cover artwork underneath video with smooth center pivot for subtle motion fallback
	_cover_art = TextureRect.new()
	_cover_art.texture = load(COVER_PATH)
	_cover_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover_art.modulate = Color(0.86, 0.88, 0.94, 1.0)
	_cover_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cover_art)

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

	# Clean, unobtrusive cinematic bottom vignette + soft floating skip pill (no clunky fake progress steps!)
	var bot_grad := ColorRect.new()
	bot_grad.color = Color(0.02, 0.03, 0.06, 0.48)
	bot_grad.anchor_top = 1.0; bot_grad.anchor_right = 1.0; bot_grad.anchor_bottom = 1.0
	bot_grad.offset_top = -66
	bot_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bot_grad)

	_brand_lbl = Label.new()
	_brand_lbl.anchor_top = 1.0; _brand_lbl.anchor_bottom = 1.0
	_brand_lbl.offset_left = 28; _brand_lbl.offset_right = 560
	_brand_lbl.offset_top = -48; _brand_lbl.offset_bottom = -16
	_brand_lbl.add_theme_font_size_override("font_size", 15)
	_brand_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 0.88))
	_brand_lbl.text = "FORD: RIVALRY UNLEASHED"
	_brand_lbl.modulate.a = 0.0
	add_child(_brand_lbl)

	_skip_btn = Button.new()
	_skip_btn.text = "  Continuar  ›  "
	_skip_btn.anchor_left = 1.0; _skip_btn.anchor_right = 1.0
	_skip_btn.anchor_top = 1.0; _skip_btn.anchor_bottom = 1.0
	_skip_btn.offset_left = -196; _skip_btn.offset_right = -24
	_skip_btn.offset_top = -54; _skip_btn.offset_bottom = -12
	_skip_btn.add_theme_font_size_override("font_size", 14)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.10, 0.18, 0.72)
	sb.border_color = Color(0.35, 0.80, 1.0, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(20)
	_skip_btn.add_theme_stylebox_override("normal", sb)
	_skip_btn.add_theme_stylebox_override("hover", sb)
	_skip_btn.modulate.a = 0.0
	_skip_btn.pressed.connect(_go_next)
	add_child(_skip_btn)

	# Start black and smoothly fade in from WebGL/boot preloader for a seamless natural entry
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.02, 0.03, 0.06, 1.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)


func _process(delta: float) -> void:
	if _transitioning:
		_fade_rect.color.a = minf(1.0, _fade_rect.color.a + delta * 2.2)
		if _fade_rect.color.a >= 0.99:
			get_tree().change_scene_to_file(NEXT_SCENE)
		return

	_elapsed += delta
	if _fade_in_alpha > 0.0:
		_fade_in_alpha = maxf(0.0, _fade_in_alpha - delta * 2.0)
		_fade_rect.color.a = _fade_in_alpha

	# Gentle fade-in of brand & soft breathing skip pill after 0.6s
	_brand_lbl.modulate.a = clampf((_elapsed - 0.25) / 0.65, 0.0, 0.90)
	if _elapsed > 0.6:
		_skip_btn.modulate.a = clampf((_elapsed - 0.6) / 0.55, 0.0, 0.70) + 0.18 * absf(sin(_elapsed * 2.0))

	if not _using_video or (_video_player and not _video_player.is_playing()):
		# Smooth Ken-Burns zoom on cover fallback when codec/video isn't active
		var sc: float = 1.0 + clampf(_elapsed / 3.0, 0.0, 1.0) * 0.045
		_cover_art.pivot_offset = _cover_art.size * 0.5
		_cover_art.scale = Vector2(sc, sc)

	if not _using_video and _elapsed >= 2.2:
		_go_next()
	elif _using_video and ((_video_player and not _video_player.is_playing() and _elapsed > 0.9) or _elapsed >= 8.2):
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
