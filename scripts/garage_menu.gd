extends Control

const GARAGE_BG: String = "res://assets/ui/garage_ref.jpg"
const CANYON_THUMB: String = "res://assets/ui/thumb_canyon.jpg"
const RACE_SCENE: String = "res://scenes/main.tscn"
const LOGIN_SCENE: String = "res://scenes/title_login.tscn"

# UI Refs
var _user_lbl: Label
var _lvl_lbl: Label
var _cash_lbl: Label
var _gold_lbl: Label
var _veh_brand: Label
var _veh_name: Label
var _veh_tagline: Label
var _veh_status: Label
var _pr_lbl: Label
var _stat_bars: Dictionary = {}
var _stat_vals: Dictionary = {}
var _paint_dot: ColorRect
var _veh_cards: Dictionary = {}
var _mode_btn: Button
var _track_btn: Button
var _track_img: TextureRect
var _track_lbl: Label
var _start_btn: Button
var _toast_lbl: Label
var _toast_timer: float = 0.0

# Overlay Modal container
var _modal_backdrop: ColorRect
var _modal_box: PanelContainer
var _modal_title: Label
var _modal_content: VBoxContainer
var _loading_overlay: ColorRect
var _load_title_lbl: Label
var _load_bar: ProgressBar
var _load_spin_lbl: Label
var _is_async_loading: bool = false
var _pending_scene_swap: bool = false
var _spin_t: float = 0.0
var _load_queue: Array = []
var _load_idx: int = 0
var _load_requested: bool = false
var _load_labels: Dictionary = {
	"track_scene": "Cargando circuito 3D...",
	"chassis_scene": "Cargando carrocería del vehículo...",
	"wheel_l_scene": "Cargando neumáticos...",
	"wheel_r_scene": "Preparando suspensión...",
	"race_scene": "Iniciando escena de carrera...",
}


func _ready() -> void:
	if not OS.has_feature("web"):
		Engine.max_fps = 40
	_build_ui()
	_refresh_all()
	var fade := ColorRect.new()
	fade.color = Color(0.02, 0.03, 0.06, 1.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(fade.queue_free)


func _st(bg: Color, border: Color = Color(0, 0, 0, 0), rad: int = 8, bw: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(rad)
	s.content_margin_left = 12; s.content_margin_right = 12
	s.content_margin_top = 8; s.content_margin_bottom = 8
	return s


func _build_ui() -> void:
	# 1) Full-screen Sunset Canyon Paddock stage artwork
	var bg := TextureRect.new()
	bg.texture = load(GARAGE_BG)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# 2) TOP NAVIGATION BAR (cleanly covers top 82px)
	var top_bar := PanelContainer.new()
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 80
	top_bar.add_theme_stylebox_override("panel", _st(Color(0.05, 0.07, 0.12, 0.96), Color(0.18, 0.28, 0.42, 0.8), 0, 1))
	add_child(top_bar)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 18)
	top_bar.add_child(top_h)

	# Logo
	var logo_v := VBoxContainer.new()
	logo_v.alignment = BoxContainer.ALIGNMENT_CENTER
	var l1 := Label.new()
	l1.text = "FORD: RIVALRY"
	l1.add_theme_font_size_override("font_size", 20)
	l1.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	var l2 := Label.new()
	l2.text = "U N L E A S H E D"
	l2.add_theme_font_size_override("font_size", 11)
	l2.add_theme_color_override("font_color", Color(1.0, 0.72, 0.22, 1.0))
	logo_v.add_child(l1); logo_v.add_child(l2)
	top_h.add_child(logo_v)

	# Center Nav Tabs
	var nav_h := HBoxContainer.new()
	nav_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_h.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_h.add_theme_constant_override("separation", 8)
	top_h.add_child(nav_h)

	var tabs := [
		["CAMPAÑA", func() -> void: _open_mode_modal()],
		["MULTIJUGADOR", func() -> void: _toast("Multijugador Online llegará en futuras actualizaciones.", Color(0.45, 0.82, 1.0, 1.0))],
		["GARAJE", func() -> void: _close_modal()],
		["MEJORAS", func() -> void: _open_upgrade_modal()],
		["TIENDA", func() -> void: _open_paint_modal()],
	]
	for t in tabs:
		var tb := Button.new()
		tb.text = "  %s  " % t[0]
		tb.custom_minimum_size = Vector2(118, 46)
		tb.add_theme_font_size_override("font_size", 14)
		var is_active: bool = (t[0] == "GARAJE")
		var st_n := _st(Color(0.11, 0.16, 0.26, 0.95) if is_active else Color(0.06, 0.08, 0.14, 0.4), Color(0.98, 0.58, 0.12, 1.0) if is_active else Color(0, 0, 0, 0), 4, 0)
		if is_active:
			st_n.border_width_bottom = 3
		tb.add_theme_stylebox_override("normal", st_n)
		tb.add_theme_stylebox_override("hover", _st(Color(0.16, 0.24, 0.38, 0.95), Color(0.98, 0.58, 0.12, 0.9), 4, 1))
		tb.pressed.connect(t[1])
		nav_h.add_child(tb)

	# Player Profile Right Cluster
	var prof_v := VBoxContainer.new()
	prof_v.alignment = BoxContainer.ALIGNMENT_CENTER
	prof_v.add_theme_constant_override("separation", 2)
	top_h.add_child(prof_v)

	var prow1 := HBoxContainer.new()
	prow1.add_theme_constant_override("separation", 12)
	_user_lbl = Label.new()
	_user_lbl.add_theme_font_size_override("font_size", 14)
	_user_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	_lvl_lbl = Label.new()
	_lvl_lbl.add_theme_font_size_override("font_size", 14)
	_lvl_lbl.add_theme_color_override("font_color", Color(0.32, 0.86, 1.0, 1.0))
	prow1.add_child(_user_lbl); prow1.add_child(_lvl_lbl)
	prof_v.add_child(prow1)

	var prow2 := HBoxContainer.new()
	prow2.add_theme_constant_override("separation", 14)
	_cash_lbl = Label.new()
	_cash_lbl.add_theme_font_size_override("font_size", 14)
	_cash_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.62, 1.0))
	_gold_lbl = Label.new()
	_gold_lbl.add_theme_font_size_override("font_size", 14)
	_gold_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.22, 1.0))
	prow2.add_child(_cash_lbl); prow2.add_child(_gold_lbl)
	prof_v.add_child(prow2)

	var cfg_btn := Button.new()
	cfg_btn.text = " CFG "
	cfg_btn.custom_minimum_size = Vector2(54, 46)
	cfg_btn.add_theme_font_size_override("font_size", 14)
	cfg_btn.add_theme_stylebox_override("normal", _st(Color(0.10, 0.14, 0.22, 0.95), Color(0.32, 0.45, 0.62, 0.8), 6, 1))
	cfg_btn.pressed.connect(_open_settings_modal)
	top_h.add_child(cfg_btn)

	# 3) LEFT VEHICLE SPECS CARD (cleanly covers left card zone x=24..352, y=94..508)
	var specs := PanelContainer.new()
	specs.offset_left = 24; specs.offset_right = 354
	specs.offset_top = 92; specs.offset_bottom = 508
	var sp_st := _st(Color(0.05, 0.08, 0.14, 0.96), Color(0.20, 0.36, 0.54, 0.85), 8, 1)
	sp_st.border_width_left = 5
	sp_st.border_color = Color(0.20, 0.78, 1.0, 1.0)
	specs.add_theme_stylebox_override("panel", sp_st)
	add_child(specs)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 7)
	specs.add_child(sv)

	var name_row := HBoxContainer.new()
	var name_v := VBoxContainer.new()
	name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_veh_brand = Label.new()
	_veh_brand.add_theme_font_size_override("font_size", 14)
	_veh_brand.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0, 1.0))
	_veh_name = Label.new()
	_veh_name.add_theme_font_size_override("font_size", 23)
	_veh_name.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	name_v.add_child(_veh_brand); name_v.add_child(_veh_name)
	name_row.add_child(name_v)

	_paint_dot = ColorRect.new()
	_paint_dot.custom_minimum_size = Vector2(28, 28)
	name_row.add_child(_paint_dot)
	sv.add_child(name_row)

	_veh_tagline = Label.new()
	_veh_tagline.add_theme_font_size_override("font_size", 11)
	_veh_tagline.add_theme_color_override("font_color", Color(0.74, 0.80, 0.90, 1.0))
	sv.add_child(_veh_tagline)

	var sep1 := HSeparator.new()
	sv.add_child(sep1)

	for pair in [["speed", "VELOCIDAD"], ["accel", "ACELERACIÓN"], ["handling", "MANEJO"], ["nitro", "NITRO"]]:
		var key: String = pair[0]
		var label_txt: String = pair[1]
		var r := HBoxContainer.new()
		var kl := Label.new()
		kl.text = label_txt
		kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kl.add_theme_font_size_override("font_size", 12)
		kl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96, 1.0))
		var vl := Label.new()
		vl.add_theme_font_size_override("font_size", 13)
		vl.add_theme_color_override("font_color", Color(0.28, 0.88, 1.0, 1.0))
		r.add_child(kl); r.add_child(vl)
		sv.add_child(r)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 10)
		pb.show_percentage = false
		pb.add_theme_stylebox_override("background", _st(Color(0.10, 0.14, 0.22, 1.0), Color(0, 0, 0, 0), 3, 0))
		pb.add_theme_stylebox_override("fill", _st(Color(0.14, 0.82, 0.98, 1.0), Color(0, 0, 0, 0), 3, 0))
		sv.add_child(pb)
		_stat_bars[key] = pb
		_stat_vals[key] = vl

	var pr_row := HBoxContainer.new()
	_pr_lbl = Label.new()
	_pr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pr_lbl.add_theme_font_size_override("font_size", 20)
	_pr_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.18, 1.0))
	_veh_status = Label.new()
	_veh_status.add_theme_font_size_override("font_size", 12)
	pr_row.add_child(_pr_lbl); pr_row.add_child(_veh_status)
	sv.add_child(pr_row)

	# Action buttons: MEJORAR & PERSONALIZAR
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	sv.add_child(btn_row)

	var b_upg := Button.new()
	b_upg.text = "[ + ]\nMEJORAR"
	b_upg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_upg.custom_minimum_size = Vector2(0, 66)
	b_upg.add_theme_font_size_override("font_size", 14)
	b_upg.add_theme_stylebox_override("normal", _st(Color(0.10, 0.16, 0.26, 0.98), Color(0.28, 0.56, 0.86, 0.9), 6, 1))
	b_upg.add_theme_stylebox_override("hover", _st(Color(0.16, 0.26, 0.42, 1.0), Color(0.32, 0.88, 1.0, 1.0), 6, 2))
	b_upg.pressed.connect(_open_upgrade_modal)
	btn_row.add_child(b_upg)

	var b_paint := Button.new()
	b_paint.text = "[ * ]\nPERSONALIZAR"
	b_paint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_paint.custom_minimum_size = Vector2(0, 66)
	b_paint.add_theme_font_size_override("font_size", 14)
	b_paint.add_theme_stylebox_override("normal", _st(Color(0.10, 0.16, 0.26, 0.98), Color(0.28, 0.56, 0.86, 0.9), 6, 1))
	b_paint.add_theme_stylebox_override("hover", _st(Color(0.16, 0.26, 0.42, 1.0), Color(0.32, 0.88, 1.0, 1.0), 6, 2))
	b_paint.pressed.connect(_open_paint_modal)
	btn_row.add_child(b_paint)

	# 4) BOTTOM DOCK (cleanly covers bottom 192px — vehicle carousel + Launch Race CTA)
	var bot_dock := PanelContainer.new()
	bot_dock.anchor_top = 1.0; bot_dock.anchor_right = 1.0; bot_dock.anchor_bottom = 1.0
	bot_dock.offset_top = -190
	bot_dock.add_theme_stylebox_override("panel", _st(Color(0.04, 0.06, 0.10, 0.96), Color(0.20, 0.30, 0.44, 0.75), 0, 1))
	add_child(bot_dock)

	var bot_h := HBoxContainer.new()
	bot_h.add_theme_constant_override("separation", 18)
	bot_dock.add_child(bot_h)

	# Left: Vehicle Carousel
	var car_col := VBoxContainer.new()
	car_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	car_col.add_theme_constant_override("separation", 8)
	bot_h.add_child(car_col)

	var car_hdr := Label.new()
	car_hdr.text = "SELECCIÓN DE VEHÍCULO  (Ford Rivalry Garage)"
	car_hdr.add_theme_font_size_override("font_size", 14)
	car_hdr.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98, 1.0))
	car_col.add_child(car_hdr)

	var cards_h := HBoxContainer.new()
	cards_h.add_theme_constant_override("separation", 14)
	car_col.add_child(cards_h)

	for vid in VehiclesDB.ORDER:
		var vinfo: Dictionary = VehiclesDB.VEHICLES[vid]
		var card := Button.new()
		card.custom_minimum_size = Vector2(215, 128)
		card.clip_contents = true
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_left = 6; cv.offset_right = -6; cv.offset_top = 6; cv.offset_bottom = -6
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(cv)

		var img := TextureRect.new()
		img.texture = load(vinfo["thumb"])
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.size_flags_vertical = Control.SIZE_EXPAND_FILL
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(img)

		var clbl := Label.new()
		var badge: String = "  [LISTO]" if vinfo["playable_3d"] else "  [PROX.]"
		clbl.text = "%s%s" % [vinfo["short_name"], badge]
		clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		clbl.add_theme_font_size_override("font_size", 12)
		clbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0) if vinfo["playable_3d"] else Color(0.75, 0.72, 0.65, 1.0))
		clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(clbl)

		var captured_id: String = vid
		card.pressed.connect(func() -> void: _select_vehicle(captured_id))
		cards_h.add_child(card)
		_veh_cards[vid] = card

	# Right: Mode Switcher + Track Badge + Big Golden START RACE Button!
	var launch_col := VBoxContainer.new()
	launch_col.custom_minimum_size = Vector2(440, 0)
	launch_col.alignment = BoxContainer.ALIGNMENT_CENTER
	launch_col.add_theme_constant_override("separation", 10)
	bot_h.add_child(launch_col)

	_mode_btn = Button.new()
	_mode_btn.custom_minimum_size = Vector2(0, 40)
	_mode_btn.add_theme_font_size_override("font_size", 13)
	_mode_btn.add_theme_stylebox_override("normal", _st(Color(0.09, 0.13, 0.21, 0.98), Color(0.32, 0.54, 0.80, 0.9), 6, 1))
	_mode_btn.add_theme_stylebox_override("hover", _st(Color(0.14, 0.22, 0.34, 1.0), Color(0.45, 0.86, 1.0, 1.0), 6, 2))
	_mode_btn.pressed.connect(_open_mode_modal)
	launch_col.add_child(_mode_btn)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 12)
	launch_col.add_child(cta_row)

	# Interactive Track Selector Pill (Click to switch between Sunset Canyon & Neon Harbor!)
	_track_btn = Button.new()
	_track_btn.custom_minimum_size = Vector2(148, 92)
	_track_btn.clip_contents = true
	_track_btn.add_theme_stylebox_override("normal", _st(Color(0.06, 0.08, 0.14, 1.0), Color(0.95, 0.62, 0.16, 0.9), 10, 2))
	_track_btn.add_theme_stylebox_override("hover", _st(Color(0.10, 0.14, 0.24, 1.0), Color(0.32, 0.90, 1.0, 1.0), 10, 2))
	_track_btn.pressed.connect(_open_track_modal)
	var tr_v := VBoxContainer.new()
	tr_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr_v.offset_left = 5; tr_v.offset_right = -5; tr_v.offset_top = 5; tr_v.offset_bottom = -5
	tr_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_img = TextureRect.new()
	_track_img.texture = load(CANYON_THUMB)
	_track_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_track_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_track_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_track_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_lbl = Label.new()
	_track_lbl.text = "CAÑÓN ATARDECER < >"
	_track_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_track_lbl.add_theme_font_size_override("font_size", 10)
	_track_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.56, 1.0))
	_track_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_v.add_child(_track_img); tr_v.add_child(_track_lbl)
	_track_btn.add_child(tr_v)
	cta_row.add_child(_track_btn)

	# Big Vibrant Golden-Orange CTA
	_start_btn = Button.new()
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.custom_minimum_size = Vector2(0, 92)
	_start_btn.text = "IR A LA PISTA\nINICIAR CARRERA"
	_start_btn.add_theme_font_size_override("font_size", 22)
	_start_btn.add_theme_color_override("font_color", Color(0.06, 0.04, 0.02, 1.0))
	_start_btn.add_theme_stylebox_override("normal", _st(Color(1.0, 0.68, 0.08, 1.0), Color(1.0, 0.90, 0.45, 1.0), 8, 2))
	_start_btn.add_theme_stylebox_override("hover", _st(Color(1.0, 0.78, 0.22, 1.0), Color(1, 1, 1, 1), 8, 2))
	_start_btn.pressed.connect(_on_start_race)
	cta_row.add_child(_start_btn)

	# Toast Notification
	_toast_lbl = Label.new()
	_toast_lbl.anchor_left = 0.5; _toast_lbl.anchor_right = 0.5
	_toast_lbl.anchor_top = 0.14; _toast_lbl.anchor_bottom = 0.14
	_toast_lbl.offset_left = -360; _toast_lbl.offset_right = 360
	_toast_lbl.offset_top = -22; _toast_lbl.offset_bottom = 22
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 17)
	_toast_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_toast_lbl.add_theme_constant_override("outline_size", 5)
	_toast_lbl.visible = false
	add_child(_toast_lbl)

	# Reusable Modal Overlay (for Upgrades, Paint, Event Modes, Settings)
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.color = Color(0.02, 0.03, 0.07, 0.72)
	_modal_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.visible = false
	add_child(_modal_backdrop)

	_modal_box = PanelContainer.new()
	_modal_box.anchor_left = 0.5; _modal_box.anchor_right = 0.5
	_modal_box.anchor_top = 0.48; _modal_box.anchor_bottom = 0.48
	_modal_box.offset_left = -310; _modal_box.offset_right = 310
	_modal_box.offset_top = -210; _modal_box.offset_bottom = 210
	_modal_box.add_theme_stylebox_override("panel", _st(Color(0.05, 0.08, 0.14, 0.97), Color(0.20, 0.76, 1.0, 0.95), 12, 2))
	_modal_box.visible = false
	add_child(_modal_box)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 12)
	_modal_box.add_child(mv)

	var mhdr_row := HBoxContainer.new()
	_modal_title = Label.new()
	_modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_title.add_theme_font_size_override("font_size", 20)
	_modal_title.add_theme_color_override("font_color", Color(0.32, 0.88, 1.0, 1.0))
	var close_b := Button.new()
	close_b.text = " X "
	close_b.custom_minimum_size = Vector2(36, 36)
	close_b.pressed.connect(_close_modal)
	mhdr_row.add_child(_modal_title); mhdr_row.add_child(close_b)
	mv.add_child(mhdr_row)

	_modal_content = VBoxContainer.new()
	_modal_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_content.add_theme_constant_override("separation", 10)
	mv.add_child(_modal_content)

	# Animated loading screen with cover artwork, live progress bar & spinner (zero grey screen!)
	_loading_overlay = ColorRect.new()
	_loading_overlay.color = Color(0.02, 0.03, 0.07, 0.98)
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.visible = false
	var l_art := TextureRect.new()
	l_art.texture = load("res://assets/ui/cover_rivalry.jpg")
	l_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	l_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	l_art.modulate = Color(0.28, 0.32, 0.42, 0.55)
	l_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(l_art)

	var l_box := PanelContainer.new()
	l_box.anchor_left = 0.5; l_box.anchor_right = 0.5
	l_box.anchor_top = 0.5; l_box.anchor_bottom = 0.5
	l_box.offset_left = -330; l_box.offset_right = 330
	l_box.offset_top = -105; l_box.offset_bottom = 105
	l_box.add_theme_stylebox_override("panel", _st(Color(0.04, 0.07, 0.13, 0.94), Color(0.20, 0.78, 1.0, 0.95), 14, 2))
	_loading_overlay.add_child(l_box)

	var lv := VBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 12)
	l_box.add_child(lv)

	_load_title_lbl = Label.new()
	_load_title_lbl.text = "CARGANDO CIRCUITO 3D..."
	_load_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_title_lbl.add_theme_font_size_override("font_size", 22)
	_load_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.22, 1.0))
	lv.add_child(_load_title_lbl)

	_load_bar = ProgressBar.new()
	_load_bar.custom_minimum_size = Vector2(0, 16)
	_load_bar.show_percentage = false
	_load_bar.value = 8.0
	_load_bar.add_theme_stylebox_override("background", _st(Color(0.08, 0.12, 0.20, 1.0), Color(0.22, 0.35, 0.52, 0.8), 8, 1))
	_load_bar.add_theme_stylebox_override("fill", _st(Color(0.10, 0.82, 1.0, 1.0), Color(0, 0, 0, 0), 8, 0))
	lv.add_child(_load_bar)

	_load_spin_lbl = Label.new()
	_load_spin_lbl.text = "[ / ] Preparando mallas, ruedas y fisicas... 0%"
	_load_spin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_spin_lbl.add_theme_font_size_override("font_size", 14)
	_load_spin_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98, 1.0))
	lv.add_child(_load_spin_lbl)
	add_child(_loading_overlay)


func _refresh_all() -> void:
	var p: Dictionary = GameState.get_profile()
	_user_lbl.text = "PILOTO: %s" % str(p["username"])
	_lvl_lbl.text = "Nv. %d" % int(p["level"])
	_cash_lbl.text = "$ %s" % GameState.format_money(int(p["cash"]))
	_gold_lbl.text = "ORO %d" % int(p["gold"])

	var vid: String = GameState.selected_vehicle_id
	var vinfo: Dictionary = VehiclesDB.VEHICLES[vid]
	var stats: Dictionary = GameState.get_vehicle_stats(vid)

	_veh_brand.text = str(vinfo["brand"])
	_veh_name.text = str(vinfo["name"])
	_veh_tagline.text = str(vinfo["tagline"])
	_pr_lbl.text = "PR: %d" % int(stats["pr"])
	_paint_dot.color = GameState.get_vehicle_paint_color(vid)

	if vinfo["playable_3d"]:
		_veh_status.text = "[OK] LISTO EN PISTA 3D"
		_veh_status.add_theme_color_override("font_color", Color(0.32, 0.96, 0.58, 1.0))
	else:
		_veh_status.text = "[LOCK] MODELO 3D PROX."
		_veh_status.add_theme_color_override("font_color", Color(1.0, 0.68, 0.22, 1.0))

	for k in ["speed", "accel", "handling", "nitro"]:
		var val: int = int(stats[k])
		_stat_bars[k].value = val
		_stat_vals[k].text = "%d%%" % val

	for id_k in _veh_cards.keys():
		var is_sel: bool = (id_k == vid)
		var b: Button = _veh_cards[id_k]
		b.add_theme_stylebox_override(
			"normal",
			_st(
				Color(0.10, 0.16, 0.26, 0.98) if is_sel else Color(0.06, 0.08, 0.14, 0.92),
				Color(1.0, 0.78, 0.22, 1.0) if is_sel else Color(0.22, 0.30, 0.44, 0.7),
				8,
				3 if is_sel else 1
			)
		)

	var m_info: Dictionary = VehiclesDB.EVENT_MODES[GameState.selected_mode]
	_mode_btn.text = "MODO: %s   |   CAMBIAR EVENTO  >>" % str(m_info["short"])

	var t_info: Dictionary = VehiclesDB.TRACKS.get(GameState.selected_track_id, VehiclesDB.TRACKS["sunset_canyon"])
	if _track_img:
		_track_img.texture = load(str(t_info["thumb"]))
	if _track_lbl:
		_track_lbl.text = "%s < >" % str(t_info["short_name"])
		_track_lbl.add_theme_color_override("font_color", t_info["accent"])
	if _track_btn:
		_track_btn.add_theme_stylebox_override("normal", _st(Color(0.06, 0.08, 0.14, 1.0), t_info["accent"], 10, 2))


func _select_vehicle(vid: String) -> void:
	GameState.selected_vehicle_id = vid
	_refresh_all()
	var vinfo: Dictionary = VehiclesDB.VEHICLES[vid]
	if not vinfo["playable_3d"]:
		_toast("%s: reservado para modelado 3D en Blender (Fase 2)." % vinfo["name"], Color(1.0, 0.76, 0.26, 1.0))


func _clear_modal() -> void:
	for c in _modal_content.get_children():
		c.queue_free()


func _open_modal(title: String) -> void:
	_clear_modal()
	_modal_title.text = title
	_modal_backdrop.visible = true
	_modal_box.visible = true


func _close_modal() -> void:
	_modal_backdrop.visible = false
	_modal_box.visible = false


func _open_upgrade_modal() -> void:
	var vid: String = GameState.selected_vehicle_id
	var vinfo: Dictionary = VehiclesDB.VEHICLES[vid]
	_open_modal("TALLER DE MEJORAS — %s" % vinfo["name"])

	var upgs: Dictionary = GameState.get_vehicle_upgrades(vid)
	var rows := [
		["speed", "Motor V8 (Velocidad Punta)", "+10 km/h por nivel"],
		["accel", "Admisión & Turbo (Aceleración)", "+8% aceleración por nivel"],
		["handling", "Suspensión Deportiva (Manejo)", "+agilidad y agarre en curva"],
		["nitro", "Sistema Nitro (Capacidad y Empuje)", "+recarga y potencia Nitro"],
	]
	for r in rows:
		var key: String = r[0]
		var lvl: int = int(upgs.get(key, 0))
		var cost: int = GameState.get_upgrade_cost(vid, key)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var iv := VBoxContainer.new()
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var t1 := Label.new()
		t1.text = "%s   [Nv. %d/5]" % [r[1], lvl]
		t1.add_theme_font_size_override("font_size", 14)
		var t2 := Label.new()
		t2.text = r[2]
		t2.add_theme_font_size_override("font_size", 11)
		t2.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90, 1.0))
		iv.add_child(t1); iv.add_child(t2)
		hb.add_child(iv)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 42)
		btn.text = "MÁXIMO" if lvl >= 5 else "MEJORAR $%s" % GameState.format_money(cost)
		btn.disabled = (lvl >= 5)
		btn.add_theme_stylebox_override("normal", _st(Color(0.10, 0.42, 0.78, 1.0), Color(0.32, 0.86, 1.0, 1.0), 6, 1))
		var k_cap: String = key
		btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.buy_upgrade(vid, k_cap)
			_toast(res["msg"], Color(0.35, 0.96, 0.58, 1.0) if res["ok"] else Color(1.0, 0.36, 0.28, 1.0))
			_refresh_all()
			_open_upgrade_modal()
		)
		hb.add_child(btn)
		_modal_content.add_child(hb)


func _open_paint_modal() -> void:
	var vid: String = GameState.selected_vehicle_id
	var vinfo: Dictionary = VehiclesDB.VEHICLES[vid]
	_open_modal("PERSONALIZAR PINTURA 3D — %s" % vinfo["name"])

	var note := Label.new()
	note.text = "El color seleccionado se aplica en tiempo real al modelo 3D al entrar a la pista:"
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95, 1.0))
	_modal_content.add_child(note)

	var cur_idx: int = GameState.get_vehicle_paint_idx(vid)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	_modal_content.add_child(grid)

	for i in range(VehiclesDB.PAINTS.size()):
		var pinfo: Dictionary = VehiclesDB.PAINTS[i]
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 48)
		btn.text = ("[OK] " if i == cur_idx else "   ") + str(pinfo["name"])
		btn.add_theme_stylebox_override("normal", _st(Color(0.08, 0.11, 0.18, 1.0), pinfo["color"], 6, 4 if i == cur_idx else 2))
		var p_idx: int = i
		btn.pressed.connect(func() -> void:
			GameState.set_vehicle_paint(vid, p_idx)
			_toast("Pintura aplicada: %s" % pinfo["name"], Color(0.32, 0.92, 1.0, 1.0))
			_refresh_all()
			_open_paint_modal()
		)
		grid.add_child(btn)


func _open_mode_modal() -> void:
	_open_modal("SELECCIONAR MODO DE EVENTO")
	for m in VehiclesDB.EVENT_MODES:
		var mid: int = int(m["id"])
		var is_sel: bool = (mid == GameState.selected_mode)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 74)
		btn.text = "%s%s  (%s)\n%s" % [("[OK] " if is_sel else ""), m["name"], m["reward_hint"], m["desc"]]
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", _st(Color(0.09, 0.14, 0.24, 1.0) if is_sel else Color(0.07, 0.09, 0.15, 0.95), Color(1.0, 0.72, 0.16, 1.0) if is_sel else Color(0.28, 0.36, 0.50, 0.8), 8, 2))
		btn.pressed.connect(func() -> void:
			GameState.selected_mode = mid
			_refresh_all()
			_close_modal()
			_toast("Modo seleccionado: %s" % m["name"], Color(1.0, 0.78, 0.24, 1.0))
		)
		_modal_content.add_child(btn)


func _open_settings_modal() -> void:
	_open_modal("AJUSTES Y SESIÓN (GT 610 / WEB)")
	var perf_lbl := Label.new()
	perf_lbl.text = "Perfil de Estabilidad FPS para tu NVIDIA GT 610:"
	perf_lbl.add_theme_font_size_override("font_size", 14)
	_modal_content.add_child(perf_lbl)

	var pnames := ["ESTABLE 40 FPS (Con sombra del Mustang)", "60 FPS FIJOS (Máxima fluidez, sin sombras)", "CALIDAD 30 FPS (Mayor nitidez 3D + sombras)"]
	for i in range(3):
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 44)
		b.text = ("[OK] " if GameState.perf_preset == i else "   ") + pnames[i]
		b.add_theme_stylebox_override("normal", _st(Color(0.09, 0.15, 0.24, 1.0), Color(0.28, 0.86, 1.0, 1.0) if GameState.perf_preset == i else Color(0.24, 0.32, 0.44, 0.8), 6, 2))
		var pidx: int = i
		b.pressed.connect(func() -> void:
			GameState.perf_preset = pidx
			GameState._save_profiles()
			_toast("Perfil FPS guardado: %s" % pnames[pidx], Color(0.32, 0.94, 0.62, 1.0))
			_open_settings_modal()
		)
		_modal_content.add_child(b)

	var logout_btn := Button.new()
	logout_btn.custom_minimum_size = Vector2(0, 46)
	logout_btn.text = "CERRAR SESIÓN Y VOLVER A PORTADA"
	logout_btn.add_theme_stylebox_override("normal", _st(Color(0.45, 0.10, 0.12, 0.95), Color(1.0, 0.35, 0.30, 1.0), 8, 2))
	logout_btn.pressed.connect(func() -> void:
		GameState.logout()
		get_tree().change_scene_to_file(LOGIN_SCENE)
	)
	_modal_content.add_child(logout_btn)


func _open_track_modal() -> void:
	_open_modal("SELECCIONAR CIRCUITO (2 PISTAS 3D)")
	for tid in VehiclesDB.TRACK_ORDER:
		var tinfo: Dictionary = VehiclesDB.TRACKS[tid]
		var is_sel: bool = (tid == GameState.selected_track_id)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 118)
		btn.add_theme_stylebox_override(
			"normal",
			_st(
				Color(0.08, 0.13, 0.22, 1.0) if is_sel else Color(0.06, 0.08, 0.14, 0.96),
				tinfo["accent"] if is_sel else Color(0.28, 0.36, 0.50, 0.8),
				10,
				3 if is_sel else 1
			)
		)
		var hb := HBoxContainer.new()
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 10; hb.offset_right = -10; hb.offset_top = 8; hb.offset_bottom = -8
		hb.add_theme_constant_override("separation", 14)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hb)

		var img := TextureRect.new()
		img.texture = load(str(tinfo["thumb"]))
		img.custom_minimum_size = Vector2(165, 96)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(img)

		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l1 := Label.new()
		l1.text = ("%s%s" % [("[OK] " if is_sel else ""), str(tinfo["name"])])
		l1.add_theme_font_size_override("font_size", 16)
		l1.add_theme_color_override("font_color", tinfo["accent"])
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l2 := Label.new()
		l2.text = str(tinfo["subtitle"])
		l2.add_theme_font_size_override("font_size", 11)
		l2.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 1.0))
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l3 := Label.new()
		l3.text = str(tinfo["desc"])
		l3.autowrap_mode = TextServer.AUTOWRAP_WORD
		l3.add_theme_font_size_override("font_size", 11)
		l3.add_theme_color_override("font_color", Color(0.74, 0.80, 0.90, 1.0))
		l3.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(l1); tv.add_child(l2); tv.add_child(l3)
		hb.add_child(tv)

		var cap_tid: String = tid
		btn.pressed.connect(func() -> void:
			GameState.selected_track_id = cap_tid
			_refresh_all()
			_close_modal()
			_toast("Circuito seleccionado: %s" % str(tinfo["name"]), tinfo["accent"])
		)
		_modal_content.add_child(btn)


func _on_start_race() -> void:
	if _is_async_loading:
		return
	var vid: String = GameState.selected_vehicle_id
	var vinfo: Dictionary = VehiclesDB.VEHICLES[vid]
	if not vinfo["playable_3d"]:
		_toast("¡Primero selecciona un vehículo listo en 3D!", Color(1.0, 0.42, 0.22, 1.0))
		return
	var tinfo: Dictionary = VehiclesDB.TRACKS.get(GameState.selected_track_id, VehiclesDB.TRACKS["sunset_canyon"])
	GameState.launch_from_garage = true
	GameState.clear_preloaded_race_assets()
	if _load_title_lbl:
		_load_title_lbl.text = "CARGANDO %s\n%s %s" % [str(tinfo["name"]), vinfo["brand"], vinfo["name"]]
	if _load_bar:
		_load_bar.value = 10.0
	_loading_overlay.visible = true
	_is_async_loading = true
	_pending_scene_swap = false
	_spin_t = 0.0
	_load_queue = [
		["track_scene", str(tinfo["glb"])],
		["chassis_scene", str(vinfo["chassis_glb"])],
		["wheel_l_scene", str(vinfo["wheel_l_glb"])],
		["wheel_r_scene", str(vinfo["wheel_r_glb"])],
		["race_scene", RACE_SCENE],
	]
	_load_idx = 0
	_load_requested = false


func _toast(txt: String, col: Color) -> void:
	_toast_lbl.text = txt
	_toast_lbl.add_theme_color_override("font_color", col)
	_toast_lbl.visible = true
	_toast_timer = 2.8


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_lbl.visible = false
	if _is_async_loading:
		_spin_t += delta
		var glyphs := ["|", "/", "-", "\\"]
		var g: String = glyphs[int(_spin_t * 10.0) % 4]
		if _pending_scene_swap:
			_pending_scene_swap = false
			_is_async_loading = false
			var packed := GameState.preloaded_race_assets.get("race_scene") as PackedScene
			if packed:
				get_tree().change_scene_to_packed(packed)
			else:
				get_tree().change_scene_to_file(RACE_SCENE)
			return
		if _load_idx >= _load_queue.size():
			_pending_scene_swap = true
			if _load_bar:
				_load_bar.value = 100.0
			if _load_spin_lbl:
				_load_spin_lbl.text = "[ %s ] Abriendo pista... 100%%" % g
			return

		var entry: Array = _load_queue[_load_idx]
		var key: String = str(entry[0])
		var res_path: String = str(entry[1])
		if not _load_requested:
			_load_requested = true
			ResourceLoader.load_threaded_request(res_path)
			var base_pct: float = 10.0 + (float(_load_idx) / float(_load_queue.size())) * 85.0
			if _load_bar:
				_load_bar.value = maxf(_load_bar.value, base_pct)
			if _load_spin_lbl:
				_load_spin_lbl.text = "[ %s ] %s %d%%" % [g, str(_load_labels.get(key, "Cargando...")), int(_load_bar.value)]
			return

		var prog := []
		var st := ResourceLoader.load_threaded_get_status(res_path, prog)
		var step_span: float = 85.0 / float(_load_queue.size())
		var sub_p: float = float(prog[0]) if prog.size() > 0 else 0.5
		var pct: float = 10.0 + (float(_load_idx) + sub_p) * step_span
		if _load_bar:
			_load_bar.value = maxf(_load_bar.value, pct)
		if _load_spin_lbl:
			_load_spin_lbl.text = "[ %s ] %s %d%%" % [g, str(_load_labels.get(key, "Cargando...")), int(_load_bar.value)]
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			GameState.preloaded_race_assets[key] = ResourceLoader.load_threaded_get(res_path)
			_load_idx += 1
			_load_requested = false
			if _load_idx >= _load_queue.size() and _load_bar:
				_load_bar.value = 100.0
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_load_idx += 1
			_load_requested = false
