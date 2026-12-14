extends RefCounted

## Shared persistent Audio, Controls & Graphics settings builder used by both
## RacePauseOverlay (in-race) and GarageMenu (_open_settings_modal).


static func make_style(bg: Color, border: Color = Color(0, 0, 0, 0), rad: int = 8, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(rad)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


static func populate_settings(parent: VBoxContainer, gs: Node, on_changed: Callable = Callable()) -> void:
	if gs == null:
		return

	var state := {"syncing": false}

	# --- SECTION 1: AUDIO ---
	var sec_aud := Label.new()
	sec_aud.text = "SONIDO Y AUDIO"
	sec_aud.add_theme_font_size_override("font_size", 13)
	sec_aud.add_theme_color_override("font_color", Color(0.32, 0.88, 1.0, 1.0))
	parent.add_child(sec_aud)

	var mute_btn := Button.new()
	mute_btn.custom_minimum_size = Vector2(0, 52)
	mute_btn.add_theme_font_size_override("font_size", 14)
	parent.add_child(mute_btn)

	var master_ctl := _add_slider_row(parent, "Volumen general", 0.0, 1.0, 0.05, func(v: float) -> String: return "%d%%" % int(round(v * 100.0)))
	var sfx_ctl := _add_slider_row(parent, "Motor y efectos", 0.0, 1.0, 0.05, func(v: float) -> String: return "%d%%" % int(round(v * 100.0)))

	# --- SECTION 2: CONTROLS ---
	var sec_ctl := Label.new()
	sec_ctl.text = "CONTROLES Y SENSIBILIDAD"
	sec_ctl.add_theme_font_size_override("font_size", 13)
	sec_ctl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.24, 1.0))
	parent.add_child(sec_ctl)

	var sens_ctl := _add_slider_row(parent, "Sensibilidad giro", 0.60, 1.50, 0.05, func(v: float) -> String: return "%.2fx" % v)
	var scale_ctl := _add_slider_row(parent, "Tamaño táctil", 0.80, 1.25, 0.05, func(v: float) -> String: return "%d%%" % int(round(v * 100.0)))

	var ctl_btns := HBoxContainer.new()
	ctl_btns.add_theme_constant_override("separation", 10)
	parent.add_child(ctl_btns)

	var touch_btn := Button.new()
	touch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_btn.custom_minimum_size = Vector2(0, 52)
	touch_btn.add_theme_font_size_override("font_size", 13)
	ctl_btns.add_child(touch_btn)

	var reset_ctl_btn := Button.new()
	reset_ctl_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_ctl_btn.custom_minimum_size = Vector2(0, 52)
	reset_ctl_btn.text = "RESTABLECER CONTROLES"
	reset_ctl_btn.add_theme_font_size_override("font_size", 13)
	reset_ctl_btn.add_theme_stylebox_override("normal", make_style(Color(0.16, 0.12, 0.22, 0.95), Color(0.85, 0.56, 0.22, 0.9), 7, 2))
	reset_ctl_btn.add_theme_stylebox_override("hover", make_style(Color(0.24, 0.16, 0.30, 1.0), Color(1.0, 0.78, 0.32, 1.0), 7, 2))
	ctl_btns.add_child(reset_ctl_btn)

	# --- SECTION 3: PERFORMANCE PRESETS ---
	var sec_perf := Label.new()
	sec_perf.text = "RENDIMIENTO GRÁFICO (FPS)"
	sec_perf.add_theme_font_size_override("font_size", 13)
	sec_perf.add_theme_color_override("font_color", Color(0.45, 0.96, 0.65, 1.0))
	parent.add_child(sec_perf)

	var perf_row := HBoxContainer.new()
	perf_row.add_theme_constant_override("separation", 8)
	parent.add_child(perf_row)
	var perf_names := ["FLUJO 60", "TURBO 60+", "CALIDAD 30"]
	var perf_btns: Array[Button] = []
	for i in range(3):
		var pb := Button.new()
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 48)
		pb.add_theme_font_size_override("font_size", 13)
		perf_row.add_child(pb)
		perf_btns.append(pb)

	var sync_ui := func() -> void:
		state["syncing"] = true
		var is_muted: bool = bool(gs.audio_muted)
		mute_btn.text = "ACTIVAR SONIDO  [SILENCIADO]" if is_muted else "SILENCIAR SONIDO  [ACTIVO]"
		mute_btn.add_theme_stylebox_override(
			"normal",
			make_style(
				Color(0.38, 0.10, 0.12, 0.95) if is_muted else Color(0.08, 0.22, 0.18, 0.95),
				Color(1.0, 0.36, 0.30, 1.0) if is_muted else Color(0.28, 0.92, 0.62, 1.0),
				7,
				2
			)
		)
		(master_ctl["slider"] as HSlider).value = float(gs.master_volume)
		(master_ctl["val"] as Label).text = "%d%%" % int(round(float(gs.master_volume) * 100.0))
		(sfx_ctl["slider"] as HSlider).value = float(gs.sfx_volume)
		(sfx_ctl["val"] as Label).text = "%d%%" % int(round(float(gs.sfx_volume) * 100.0))
		(sens_ctl["slider"] as HSlider).value = float(gs.steer_sensitivity)
		(sens_ctl["val"] as Label).text = "%.2fx" % float(gs.steer_sensitivity)
		(scale_ctl["slider"] as HSlider).value = float(gs.touch_scale)
		(scale_ctl["val"] as Label).text = "%d%%" % int(round(float(gs.touch_scale) * 100.0))

		var mob_forced: bool = bool(gs.force_mobile_hud)
		touch_btn.text = "HUD TÁCTIL: SIEMPRE ACTIVO" if mob_forced else "HUD TÁCTIL: AUTO (Móvil)"
		touch_btn.add_theme_stylebox_override(
			"normal",
			make_style(
				Color(0.09, 0.18, 0.28, 0.95) if mob_forced else Color(0.08, 0.11, 0.18, 0.95),
				Color(0.28, 0.88, 1.0, 1.0) if mob_forced else Color(0.32, 0.45, 0.62, 0.85),
				7,
				2
			)
		)
		for pi in range(3):
			var sel: bool = (int(gs.perf_preset) == pi)
			perf_btns[pi].text = ("[OK] " if sel else "") + perf_names[pi]
			perf_btns[pi].add_theme_stylebox_override(
				"normal",
				make_style(
					Color(0.09, 0.18, 0.28, 1.0) if sel else Color(0.07, 0.09, 0.15, 0.95),
					Color(0.28, 0.90, 1.0, 1.0) if sel else Color(0.26, 0.34, 0.48, 0.85),
					7,
					2
				)
			)
		state["syncing"] = false

	var commit := func(kind: String) -> void:
		gs.apply_audio_settings()
		gs._save_profiles()
		if on_changed.is_valid():
			on_changed.call(kind)

	mute_btn.pressed.connect(func() -> void:
		gs.audio_muted = not bool(gs.audio_muted)
		sync_ui.call()
		commit.call("audio")
	)

	(master_ctl["slider"] as HSlider).value_changed.connect(func(v: float) -> void:
		if bool(state["syncing"]):
			return
		gs.master_volume = clampf(v, 0.0, 1.0)
		(master_ctl["val"] as Label).text = "%d%%" % int(round(gs.master_volume * 100.0))
		commit.call("audio")
	)

	(sfx_ctl["slider"] as HSlider).value_changed.connect(func(v: float) -> void:
		if bool(state["syncing"]):
			return
		gs.sfx_volume = clampf(v, 0.0, 1.0)
		(sfx_ctl["val"] as Label).text = "%d%%" % int(round(gs.sfx_volume * 100.0))
		commit.call("audio")
	)

	(sens_ctl["slider"] as HSlider).value_changed.connect(func(v: float) -> void:
		if bool(state["syncing"]):
			return
		gs.steer_sensitivity = clampf(v, 0.60, 1.50)
		(sens_ctl["val"] as Label).text = "%.2fx" % gs.steer_sensitivity
		commit.call("controls")
	)

	(scale_ctl["slider"] as HSlider).value_changed.connect(func(v: float) -> void:
		if bool(state["syncing"]):
			return
		gs.touch_scale = clampf(v, 0.80, 1.25)
		(scale_ctl["val"] as Label).text = "%d%%" % int(round(gs.touch_scale * 100.0))
		commit.call("touch")
	)

	touch_btn.pressed.connect(func() -> void:
		gs.force_mobile_hud = not bool(gs.force_mobile_hud)
		sync_ui.call()
		commit.call("touch")
	)

	reset_ctl_btn.pressed.connect(func() -> void:
		gs.reset_control_settings()
		sync_ui.call()
		if on_changed.is_valid():
			on_changed.call("reset_controls")
	)

	for pi in range(3):
		var cap_i: int = pi
		perf_btns[pi].pressed.connect(func() -> void:
			gs.perf_preset = cap_i
			sync_ui.call()
			commit.call("perf")
		)

	sync_ui.call()


static func _add_slider_row(parent: VBoxContainer, label_txt: String, min_v: float, max_v: float, step_v: float, fmt: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(158, 0)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0, 1.0))
	row.add_child(lbl)

	var minus_b := Button.new()
	minus_b.text = " - "
	minus_b.custom_minimum_size = Vector2(54, 52)
	minus_b.add_theme_font_size_override("font_size", 18)
	minus_b.add_theme_stylebox_override("normal", make_style(Color(0.09, 0.13, 0.22, 0.95), Color(0.32, 0.45, 0.65, 0.85), 6, 1))
	row.add_child(minus_b)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(110, 50)
	row.add_child(slider)

	var plus_b := Button.new()
	plus_b.text = " + "
	plus_b.custom_minimum_size = Vector2(54, 52)
	plus_b.add_theme_font_size_override("font_size", 18)
	plus_b.add_theme_stylebox_override("normal", make_style(Color(0.09, 0.13, 0.22, 0.95), Color(0.32, 0.45, 0.65, 0.85), 6, 1))
	row.add_child(plus_b)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(56, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", Color(0.35, 0.92, 1.0, 1.0))
	val_lbl.text = fmt.call(min_v)
	row.add_child(val_lbl)

	minus_b.pressed.connect(func() -> void:
		slider.value = clampf(slider.value - step_v, min_v, max_v)
	)
	plus_b.pressed.connect(func() -> void:
		slider.value = clampf(slider.value + step_v, min_v, max_v)
	)

	return {"slider": slider, "val": val_lbl}
