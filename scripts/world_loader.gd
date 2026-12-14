extends Node3D

const PauseOverlayScript := preload("res://scripts/pause_overlay.gd")

@onready var circuit_root: Node3D = $SunsetCircuit
@onready var car: VehicleBody3D = $MustangCar
@onready var sun_light: DirectionalLight3D = $SunsetSun
@onready var world_env: WorldEnvironment = $WorldEnvironment

var _track_info: Dictionary = {}

# Base HUD References from main.tscn
@onready var hud_layer: CanvasLayer = $HUD
@onready var fps_label: Label = $HUD/FpsLabel
@onready var top_bar: Control = $HUD/TopBar
@onready var analytics_panel: Control = $HUD/AnalyticsPanel
@onready var cluster_panel: Control = $HUD/ClusterPanel
@onready var controls_panel: Control = $HUD/ControlsPanel
@onready var controls_label: Label = $HUD/ControlsPanel/ControlsLabel

@onready var lap_label: Label = $HUD/TopBar/HBox/LapLabel
@onready var time_label: Label = $HUD/TopBar/HBox/TimeLabel
@onready var best_label: Label = $HUD/TopBar/HBox/BestLabel
@onready var drift_total_label: Label = $HUD/TopBar/HBox/DriftLabel
@onready var drift_popup: Label = $HUD/DriftPopup

@onready var speed_label: Label = $HUD/ClusterPanel/VBox/SpeedRow/SpeedValue
@onready var gear_label: Label = $HUD/ClusterPanel/VBox/SpeedRow/GearBadge
@onready var nitro_bar: ProgressBar = $HUD/ClusterPanel/VBox/NitroBar
@onready var turbo_label: Label = $HUD/ClusterPanel/VBox/TurboLabel

@onready var surf_badge: Label = $HUD/AnalyticsPanel/VBox/SurfaceBadge
@onready var drift_angle_lbl: Label = $HUD/AnalyticsPanel/VBox/DriftMetrics
@onready var wheel_boxes: Dictionary = {
	"FL": $HUD/AnalyticsPanel/VBox/WheelGrid/FL,
	"FR": $HUD/AnalyticsPanel/VBox/WheelGrid/FR,
	"RL": $HUD/AnalyticsPanel/VBox/WheelGrid/RL,
	"RR": $HUD/AnalyticsPanel/VBox/WheelGrid/RR,
}

# Modes & Race Phases
enum GameMode { CLASSIC, SURVIVAL, TIME_ATTACK }
enum RacePhase { MENU, INTRO, COUNTDOWN, RACING, WRECKED_SLOWMO, FINISHED_WIN, FINISHED_LOSE }

var _mode: int = GameMode.CLASSIC
var _phase: int = RacePhase.MENU
var _checkpoints: Array[Vector3] = []
var _next_cp: int = 1
var _last_cp_idx: int = 0
var _current_lap: int = 1
var _total_laps: int = 3
var _lap_time: float = 0.0
var _total_race_time: float = 0.0
var _best_lap: float = 99999.0
var _time_remaining: float = 45.0

# Timers & Input debounce
var _intro_time: float = 0.0
const INTRO_DURATION: float = 7.6
var _countdown_time: float = 3.05
var _last_countdown_num: int = 4
var _go_banner_timer: float = 0.0
var _wreck_real_timer: float = 0.0
var _menu_orbit_time: float = 0.0
var _banner_timer: float = 0.0
var _flash_alpha: float = 0.0
var _wrong_way_timer: float = 0.0
var _skip_was_pressed: bool = false
var _t_was_pressed: bool = false
var _enter_was_pressed: bool = false
var _f1_was_pressed: bool = false
var _f2_was_pressed: bool = false
var _pre_pause_time_scale: float = 1.0
var _resume_guard_until_ms: int = 0
var _perf_preset: int = 0  # 0 = FLUJO 60, 1 = TURBO 60+, 2 = CALIDAD 30
var _perf_names: Array[String] = ["FLUJO 60", "TURBO 60+", "CALIDAD 30"]
var _perf_caps: Array[int] = [60, 60, 30]
var _smooth_ms: float = 25.0

# Radar Minimap + Mobile Touch Controls (shown ONLY on mobile/touchscreen!)
var _radar_map: RaceRadarMap
var _touch_controls: MobileTouchControls
var _mobile_speed_bar: PanelContainer
var _mob_lap_lbl: Label
var _mob_gear_lbl: Label
var _mob_spd_lbl: Label
var _mob_nitro_bar: ProgressBar
var _mob_cp_lbl: Label
var _mob_time_lbl: Label
var _track_pts: Array = []
var _warmup_layer: CanvasLayer
var _warmup_bar: ProgressBar
var _warmup_lbl: Label
var _warmup_timer: float = 0.0
var _warmup_done: bool = false
var _booting_async: bool = false
var _hud_last_hp_bucket: int = -1
var _hud_last_surf: String = ""
var _hud_last_wheel_cols: Dictionary = {}
var _hud_last_time_red: int = -1
var _boost_pads: Array[Dictionary] = []
var _nitro_pickups: Array[Dictionary] = []
var _nitro_mesh: Mesh

# Dynamic Cameras & UI overlays
var _cinematic_cam: Camera3D
var _letterbox_top: ColorRect
var _letterbox_bot: ColorRect
var _damage_flash: ColorRect
var _intro_title: Label
var _intro_subtitle: Label
var _intro_skip: Label
var _countdown_label: Label
var _rev_hint_label: Label
var _event_banner: Label
var _wrong_way_label: Label
var _health_panel: PanelContainer
var _health_bar: ProgressBar
var _health_text: Label
var _mode_badge: Label
var _menu_panel: PanelContainer
var _pause_overlay: CanvasLayer
var _desktop_menu_btn: Button
var _result_panel: PanelContainer
var _result_title: Label
var _result_medal: Label
var _result_stats: Label


func _ready() -> void:
	Engine.time_scale = 1.0
	var gs := get_node_or_null("/root/GameState")
	var tid: String = str(gs.selected_track_id) if gs else "sunset_canyon"
	_track_info = VehiclesDB.TRACKS.get(tid, VehiclesDB.TRACKS["sunset_canyon"])

	if car:
		car.impact_occurred.connect(_on_car_impact)
		car.wrecked.connect(_on_car_wrecked)
		if car.has_signal("stunt_landed"):
			car.stunt_landed.connect(_on_car_stunt_landed)

	controls_label.text = "  W/S: Acelerar  |  A/D: Girar  |  Espacio: Derrapar  |  Shift: NITRO  |  C: Cámara  |  R: Checkpoint  |  Esc/M: Menú  |  F1: FPS  "
	_track_pts = _track_info.get("radar_pts", [])
	_build_cinematic_and_rule_ui()
	_build_shader_warmup_curtain()

	if DisplayServer.get_name() == "headless":
		_finish_track_init_sync(gs)
		return

	# Non-blocking staggered boot so WebGL2 never stalls >5s ("Page Unresponsive") compiling 26 shaders at once!
	_booting_async = true
	if car:
		car.visible = false
		car.freeze = true
		car.controls_enabled = false
	_boot_race_async(gs)


func _collect_meshes(node: Node, out_meshes: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh != null:
			out_meshes.append(child)
		_collect_meshes(child, out_meshes)


func _finish_track_init_sync(gs: Node) -> void:
	var pre: Dictionary = gs.preloaded_race_assets if gs and "preloaded_race_assets" in gs else {}
	var new_tr_scene := (pre.get("track_scene") as PackedScene) if pre.has("track_scene") else (load(str(_track_info["glb"])) as PackedScene)
	if new_tr_scene:
		if circuit_root:
			circuit_root.name = "OldCircuit"
			circuit_root.queue_free()
		var new_tr := new_tr_scene.instantiate() as Node3D
		new_tr.name = "ActiveCircuit"
		add_child(new_tr)
		circuit_root = new_tr
	if gs and gs.has_method("clear_preloaded_race_assets"):
		gs.clear_preloaded_race_assets()

	_apply_track_atmosphere(_track_info)
	if not circuit_root.has_meta("baked_colliders"):
		_setup_circuit_colliders_and_checkpoints(circuit_root)
	_build_safety_floor_net()
	var cp_nodes: Array[Node3D] = []
	_collect_checkpoints(circuit_root, cp_nodes)
	cp_nodes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return str(a.name) < str(b.name))
	for n in cp_nodes:
		_checkpoints.append(n.global_position)
	_collect_arcade_dynamics(circuit_root)
	_enter_initial_race_state(gs)


func _boot_race_async(gs: Node) -> void:
	if _warmup_bar:
		_warmup_bar.value = 18.0
	if _warmup_lbl:
		_warmup_lbl.text = "PREPARANDO CIRCUITO..."
	await get_tree().process_frame

	var pre: Dictionary = gs.preloaded_race_assets if gs and "preloaded_race_assets" in gs else {}
	var new_tr_scene := (pre.get("track_scene") as PackedScene) if pre.has("track_scene") else (load(str(_track_info["glb"])) as PackedScene)
	var track_meshes: Array[MeshInstance3D] = []
	if new_tr_scene:
		if circuit_root:
			circuit_root.name = "OldCircuit"
			circuit_root.queue_free()
		var new_tr := new_tr_scene.instantiate() as Node3D
		new_tr.name = "ActiveCircuit"
		_collect_meshes(new_tr, track_meshes)
		for tm in track_meshes:
			tm.visible = false
		add_child(new_tr)
		circuit_root = new_tr
	if gs and gs.has_method("clear_preloaded_race_assets"):
		gs.clear_preloaded_race_assets()

	if _warmup_bar:
		_warmup_bar.value = 42.0
	await get_tree().process_frame

	_apply_track_atmosphere(_track_info)
	if not circuit_root.has_meta("baked_colliders"):
		_setup_circuit_colliders_and_checkpoints(circuit_root)
	_build_safety_floor_net()
	var cp_nodes: Array[Node3D] = []
	_collect_checkpoints(circuit_root, cp_nodes)
	cp_nodes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return str(a.name) < str(b.name))
	for n in cp_nodes:
		_checkpoints.append(n.global_position)
	_collect_arcade_dynamics(circuit_root)

	if _warmup_bar:
		_warmup_bar.value = 56.0
	if _warmup_lbl:
		_warmup_lbl.text = "COMPILANDO SHADERS DEL CIRCUITO..."
	if _cinematic_cam:
		_cinematic_cam.current = true
		var ctr: Vector3 = _track_info.get("menu_center", Vector3(200.0, 20.0, -55.0))
		_cinematic_cam.global_position = _track_info.get("intro_p0", Vector3(-200.0, 210.0, 360.0))
		_cinematic_cam.look_at(ctr, Vector3.UP)
	await get_tree().process_frame

	# Reveal circuit meshes incrementally behind the opaque curtain so ANGLE/WebGL2 compiles shaders with minimal per-frame stalls!
	var total_m: int = maxi(track_meshes.size(), 1)
	var batch_step: int = maxi(1, int(ceil(float(total_m) / 14.0)))
	var idx_m: int = 0
	while idx_m < track_meshes.size():
		var end_m: int = mini(idx_m + batch_step, track_meshes.size())
		for j in range(idx_m, end_m):
			track_meshes[j].visible = true
		if _warmup_bar:
			_warmup_bar.value = 58.0 + (float(end_m) / float(total_m)) * 34.0
		idx_m = end_m
		await get_tree().process_frame

	if _warmup_lbl:
		_warmup_lbl.text = "PREPARANDO VEHÍCULO..."
	if car:
		car.visible = true
		car.freeze = false
	if _warmup_bar:
		_warmup_bar.value = 96.0
	await get_tree().process_frame

	if _warmup_bar:
		_warmup_bar.value = 100.0
	_booting_async = false
	_warmup_done = true
	if _warmup_layer:
		_warmup_layer.visible = false
		_warmup_layer.queue_free()
		_warmup_layer = null
	_enter_initial_race_state(gs)


func _enter_initial_race_state(gs: Node) -> void:
	if gs:
		var vinfo: Dictionary = VehiclesDB.VEHICLES.get(gs.selected_vehicle_id, VehiclesDB.VEHICLES["mustang_dark_horse"])
		var cl_title := get_node_or_null("HUD/ClusterPanel/VBox/Title") as Label
		if cl_title:
			cl_title.text = "%s %s" % [vinfo["brand"], vinfo["name"]]
		_apply_perf_preset(int(gs.perf_preset))
		if bool(gs.launch_from_garage):
			_mode = int(gs.selected_mode)
			_start_intro_cinematic()
			return
	else:
		_apply_perf_preset(0)
	_open_mode_menu()


func _apply_track_atmosphere(tinfo: Dictionary) -> void:
	if str(tinfo.get("theme", "sunset")) != "neon_night":
		# Disable dynamic SpotLight3D in daytime tracks so WebGL2 skips SpotLight shader variants!
		if car:
			var hl_day := car.get_node_or_null("Headlight_L") as SpotLight3D
			if hl_day:
				hl_day.visible = false
		return
	# Midnight Electric-Blue & Neon-Magenta Atmosphere for Neon Harbor Speedway!
	if world_env and world_env.environment:
		var env := world_env.environment.duplicate() as Environment
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			var sm := env.sky.sky_material.duplicate() as ProceduralSkyMaterial
			sm.sky_top_color = Color(0.012, 0.020, 0.075, 1.0)
			sm.sky_horizon_color = Color(0.14, 0.06, 0.24, 1.0)
			sm.ground_bottom_color = Color(0.015, 0.025, 0.06, 1.0)
			sm.ground_horizon_color = Color(0.06, 0.08, 0.18, 1.0)
			var sk := Sky.new()
			sk.sky_material = sm
			env.sky = sk
		env.ambient_light_color = Color(0.36, 0.48, 0.78, 1.0)
		env.ambient_light_energy = 0.56
		env.tonemap_exposure = 1.08
		env.fog_light_color = Color(0.05, 0.07, 0.16, 1.0)
		env.fog_light_energy = 0.65
		env.fog_density = 0.0026
		world_env.environment = env
	if sun_light:
		sun_light.light_color = Color(0.60, 0.78, 1.0, 1.0)
		sun_light.light_energy = 1.45
	# Boost car headlight beam for thrilling night racing visibility!
	if car:
		var hl := car.get_node_or_null("Headlight_L") as SpotLight3D
		if hl:
			hl.light_energy = 12.0
			hl.spot_range = 48.0
			hl.spot_angle = 48.0


func _apply_perf_preset(idx: int) -> void:
	_perf_preset = idx % 3
	var vp := get_viewport()
	var is_web: bool = OS.has_feature("web")
	var env := world_env.environment if world_env else null
	if _perf_preset == 0:
		# FLUJO RÁPIDO (WebGL2/PC 60 FPS): tonemap lineal sin pass HDR pesado + escala 3D optimizada
		var mobile_flag: bool = false
		var gs_m := get_node_or_null("/root/GameState")
		if gs_m and gs_m.has_method("use_mobile_hud"):
			mobile_flag = gs_m.use_mobile_hud()
		Engine.max_fps = 0 if is_web else 60
		if vp:
			vp.scaling_3d_scale = (0.56 if mobile_flag else 0.66) if is_web else 0.68
		if env:
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			env.tonemap_exposure = 0.96
			env.fog_enabled = false
		if sun_light:
			sun_light.shadow_enabled = false
			sun_light.directional_shadow_max_distance = 50.0
		if car and car.camera:
			car.camera.far = 260.0
		if _cinematic_cam:
			_cinematic_cam.far = 420.0
	elif _perf_preset == 1:
		# TURBO 60+ FPS (máxima fluidez en GPUs integradas/móviles)
		Engine.max_fps = 0 if is_web else 60
		if vp:
			vp.scaling_3d_scale = 0.54 if is_web else 0.56
		if env:
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			env.tonemap_exposure = 0.96
			env.fog_enabled = false
		if sun_light:
			sun_light.shadow_enabled = false
		if car and car.camera:
			car.camera.far = 220.0
		if _cinematic_cam:
			_cinematic_cam.far = 360.0
	else:
		# CALIDAD — resolución 3D alta + filmic tonemap + niebla + sombras
		Engine.max_fps = 0 if is_web else 30
		if vp:
			vp.scaling_3d_scale = 0.90 if is_web else 0.90
		if env:
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.tonemap_exposure = 1.05
			env.fog_enabled = true
		if sun_light:
			sun_light.shadow_enabled = true
			sun_light.directional_shadow_max_distance = 65.0
		if car and car.camera:
			car.camera.far = 480.0
		if _cinematic_cam:
			_cinematic_cam.far = 750.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = false


func _make_box_style(bg: Color, border: Color, radius: int = 10, bw: int = 2) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.border_width_left = bw
	st.border_width_right = bw
	st.border_width_top = bw
	st.border_width_bottom = bw
	st.corner_radius_top_left = radius
	st.corner_radius_top_right = radius
	st.corner_radius_bottom_left = radius
	st.corner_radius_bottom_right = radius
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	return st


func _build_cinematic_and_rule_ui() -> void:
	_cinematic_cam = Camera3D.new()
	_cinematic_cam.fov = 58.0
	_cinematic_cam.far = 1100.0
	add_child(_cinematic_cam)

	# Damage red screen vignette flash
	_damage_flash = ColorRect.new()
	_damage_flash.color = Color(1.0, 0.12, 0.08, 0.0)
	_damage_flash.anchor_right = 1.0
	_damage_flash.anchor_bottom = 1.0
	_damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(_damage_flash)

	# Cinema letterbox bars
	_letterbox_top = ColorRect.new()
	_letterbox_top.color = Color(0.02, 0.02, 0.04, 0.94)
	_letterbox_top.anchor_right = 1.0
	_letterbox_top.offset_bottom = 66.0
	hud_layer.add_child(_letterbox_top)

	_letterbox_bot = ColorRect.new()
	_letterbox_bot.color = Color(0.02, 0.02, 0.04, 0.94)
	_letterbox_bot.anchor_top = 1.0
	_letterbox_bot.anchor_right = 1.0
	_letterbox_bot.anchor_bottom = 1.0
	_letterbox_bot.offset_top = -66.0
	hud_layer.add_child(_letterbox_bot)

	# Intro Titles
	_intro_title = Label.new()
	_intro_title.anchor_left = 0.5; _intro_title.anchor_right = 0.5
	_intro_title.anchor_top = 1.0; _intro_title.anchor_bottom = 1.0
	_intro_title.offset_left = -460; _intro_title.offset_right = 460
	_intro_title.offset_top = -150; _intro_title.offset_bottom = -94
	_intro_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_title.add_theme_font_size_override("font_size", 38)
	_intro_title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85, 1.0))
	_intro_title.add_theme_color_override("font_outline_color", Color(0.04, 0.08, 0.18, 0.95))
	_intro_title.add_theme_constant_override("outline_size", 6)
	hud_layer.add_child(_intro_title)

	_intro_subtitle = Label.new()
	_intro_subtitle.anchor_left = 0.5; _intro_subtitle.anchor_right = 0.5
	_intro_subtitle.anchor_top = 1.0; _intro_subtitle.anchor_bottom = 1.0
	_intro_subtitle.offset_left = -420; _intro_subtitle.offset_right = 420
	_intro_subtitle.offset_top = -98; _intro_subtitle.offset_bottom = -68
	_intro_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_subtitle.add_theme_font_size_override("font_size", 18)
	_intro_subtitle.add_theme_color_override("font_color", Color(0.22, 0.86, 1.0, 1.0))
	hud_layer.add_child(_intro_subtitle)

	_intro_skip = Label.new()
	_intro_skip.anchor_left = 0.5; _intro_skip.anchor_right = 0.5
	_intro_skip.anchor_top = 1.0; _intro_skip.anchor_bottom = 1.0
	_intro_skip.offset_left = -280; _intro_skip.offset_right = 280
	_intro_skip.offset_top = -44; _intro_skip.offset_bottom = -14
	_intro_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_skip.add_theme_font_size_override("font_size", 15)
	_intro_skip.add_theme_color_override("font_color", Color(0.9, 0.92, 0.96, 0.95))
	_intro_skip.text = "Presiona ENTER o ESPACIO para saltar a la salida"
	hud_layer.add_child(_intro_skip)

	# Health / Integrity Bar & Mode Badge (Top Right)
	_health_panel = PanelContainer.new()
	_health_panel.anchor_left = 1.0; _health_panel.anchor_right = 1.0
	_health_panel.offset_left = -270; _health_panel.offset_right = -16
	_health_panel.offset_top = 12; _health_panel.offset_bottom = 76
	_health_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.04, 0.06, 0.11, 0.82), Color(0.24, 0.88, 0.55, 0.85), 8, 2))
	var hvbox := VBoxContainer.new()
	hvbox.add_theme_constant_override("separation", 4)
	_health_panel.add_child(hvbox)

	_mode_badge = Label.new()
	_mode_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_badge.add_theme_font_size_override("font_size", 12)
	_mode_badge.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0, 1.0))
	_mode_badge.text = "MODO: CARRERA CLÁSICA"
	hvbox.add_child(_mode_badge)

	_health_text = Label.new()
	_health_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_text.add_theme_font_size_override("font_size", 12)
	_health_text.text = "INTEGRIDAD: 100%"
	hvbox.add_child(_health_text)

	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(0, 12)
	_health_bar.show_percentage = false
	_health_bar.value = 100.0
	_health_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.12, 0.13, 0.18, 0.95), Color(0, 0, 0, 0), 4, 0))
	_health_bar.add_theme_stylebox_override("fill", _make_box_style(Color(0.22, 0.90, 0.48, 1.0), Color(0, 0, 0, 0), 4, 0))
	hvbox.add_child(_health_bar)
	hud_layer.add_child(_health_panel)

	# Desktop Pause/Menu Button cleanly tucked below the health bar
	_desktop_menu_btn = Button.new()
	_desktop_menu_btn.text = "  MENÚ [ESC]  "
	_desktop_menu_btn.anchor_left = 1.0; _desktop_menu_btn.anchor_right = 1.0
	_desktop_menu_btn.offset_left = -164; _desktop_menu_btn.offset_right = -16
	_desktop_menu_btn.offset_top = 82; _desktop_menu_btn.offset_bottom = 118
	_desktop_menu_btn.focus_mode = Control.FOCUS_NONE
	_desktop_menu_btn.add_theme_font_size_override("font_size", 13)
	_desktop_menu_btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.06, 0.09, 0.16, 0.90), Color(0.24, 0.80, 1.0, 0.88), 8, 2))
	_desktop_menu_btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.12, 0.20, 0.34, 0.96), Color(0.45, 0.92, 1.0, 1.0), 8, 2))
	_desktop_menu_btn.pressed.connect(_open_pause_menu)
	_desktop_menu_btn.visible = false
	hud_layer.add_child(_desktop_menu_btn)

	# Event Banner (Impacts, Last Lap, Checkpoint Bonus, Wrecked!)
	_event_banner = Label.new()
	_event_banner.anchor_left = 0.5; _event_banner.anchor_right = 0.5
	_event_banner.anchor_top = 0.24; _event_banner.anchor_bottom = 0.24
	_event_banner.offset_left = -380; _event_banner.offset_right = 380
	_event_banner.offset_top = -32; _event_banner.offset_bottom = 32
	_event_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_banner.add_theme_font_size_override("font_size", 34)
	_event_banner.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
	_event_banner.add_theme_constant_override("outline_size", 7)
	_event_banner.visible = false
	hud_layer.add_child(_event_banner)

	# Wrong Way Flashing Alert
	_wrong_way_label = Label.new()
	_wrong_way_label.anchor_left = 0.5; _wrong_way_label.anchor_right = 0.5
	_wrong_way_label.anchor_top = 0.34; _wrong_way_label.anchor_bottom = 0.34
	_wrong_way_label.offset_left = -280; _wrong_way_label.offset_right = 280
	_wrong_way_label.offset_top = -24; _wrong_way_label.offset_bottom = 24
	_wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wrong_way_label.add_theme_font_size_override("font_size", 32)
	_wrong_way_label.add_theme_color_override("font_color", Color(1.0, 0.20, 0.16, 1.0))
	_wrong_way_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_wrong_way_label.add_theme_constant_override("outline_size", 6)
	_wrong_way_label.text = "⚠ ¡SENTIDO CONTRARIO! ⚠"
	_wrong_way_label.visible = false
	hud_layer.add_child(_wrong_way_label)

	# Giant Center Countdown ("3", "2", "1", "¡GO!")
	_countdown_label = Label.new()
	_countdown_label.anchor_left = 0.5; _countdown_label.anchor_right = 0.5
	_countdown_label.anchor_top = 0.42; _countdown_label.anchor_bottom = 0.42
	_countdown_label.offset_left = -280; _countdown_label.offset_right = 280
	_countdown_label.offset_top = -80; _countdown_label.offset_bottom = 80
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 118)
	_countdown_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.95))
	_countdown_label.add_theme_constant_override("outline_size", 10)
	_countdown_label.visible = false
	hud_layer.add_child(_countdown_label)

	_rev_hint_label = Label.new()
	_rev_hint_label.anchor_left = 0.5; _rev_hint_label.anchor_right = 0.5
	_rev_hint_label.anchor_top = 0.58; _rev_hint_label.anchor_bottom = 0.58
	_rev_hint_label.offset_left = -300; _rev_hint_label.offset_right = 300
	_rev_hint_label.offset_top = -18; _rev_hint_label.offset_bottom = 24
	_rev_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rev_hint_label.add_theme_font_size_override("font_size", 18)
	_rev_hint_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.42, 1.0))
	_rev_hint_label.text = "¡Mantén W para acelerar el motor V8 en la salida!"
	_rev_hint_label.visible = false
	hud_layer.add_child(_rev_hint_label)

	# Mode Selection Menu Panel
	_menu_panel = PanelContainer.new()
	_menu_panel.anchor_left = 0.5; _menu_panel.anchor_right = 0.5
	_menu_panel.anchor_top = 0.5; _menu_panel.anchor_bottom = 0.5
	_menu_panel.offset_left = -320; _menu_panel.offset_right = 320
	_menu_panel.offset_top = -205; _menu_panel.offset_bottom = 205
	_menu_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.04, 0.06, 0.11, 0.90), Color(0.14, 0.72, 1.0, 0.95), 14, 3))
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 12)
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_panel.add_child(mv)

	var mtitle := Label.new()
	mtitle.text = "MUSTANG DARK HORSE — SUNSET CANYON"
	mtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mtitle.add_theme_font_size_override("font_size", 24)
	mtitle.add_theme_color_override("font_color", Color(0.25, 0.86, 1.0, 1.0))
	mv.add_child(mtitle)

	var msub := Label.new()
	msub.text = "ELIGE EL MODO DE CARRERA (Clic o teclas 1 / 2 / 3)"
	msub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msub.add_theme_font_size_override("font_size", 14)
	msub.add_theme_color_override("font_color", Color(0.92, 0.85, 0.72, 1.0))
	mv.add_child(msub)

	var modes_info := [
		["[1]  CARRERA CLÁSICA — 3 VUELTAS", "Gana Oro/Plata/Bronce. Choque fuerte = Respawn (+3s)", GameMode.CLASSIC, Color(0.10, 0.45, 0.88, 0.95)],
		["[2]  MODO SUPERVIVENCIA — DAÑO FATAL", "3 vueltas sin reparaciones. ¡Si la integridad llega a 0% pierdes!", GameMode.SURVIVAL, Color(0.78, 0.16, 0.16, 0.95)],
		["[3]  CONTRARRELOJ — CONTRA EL RELOJ", "45s iniciales + 8s por checkpoint (+14s en el Atajo de Tierra)", GameMode.TIME_ATTACK, Color(0.84, 0.48, 0.08, 0.95)],
	]
	for item in modes_info:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 66)
		btn.text = "%s\n%s" % [item[0], item[1]]
		btn.add_theme_font_size_override("font_size", 15)
		btn.add_theme_stylebox_override("normal", _make_box_style(Color(0.08, 0.11, 0.18, 0.95), item[3], 8, 2))
		btn.add_theme_stylebox_override("hover", _make_box_style(Color(0.14, 0.22, 0.34, 1.0), Color(1, 1, 1, 1), 8, 2))
		var gm: int = item[2]
		btn.pressed.connect(func() -> void: _select_mode_and_start(gm))
		mv.add_child(btn)

	var mfoot := Label.new()
	mfoot.text = "Consejo: Usa ESPACIO para derrapar y recargar SHIFT (Nitro)"
	mfoot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mfoot.add_theme_font_size_override("font_size", 12)
	mfoot.add_theme_color_override("font_color", Color(0.70, 0.78, 0.88, 1.0))
	mv.add_child(mfoot)
	hud_layer.add_child(_menu_panel)

	# Victory / Game Over Result Panel
	_result_panel = PanelContainer.new()
	_result_panel.anchor_left = 0.5; _result_panel.anchor_right = 0.5
	_result_panel.anchor_top = 0.5; _result_panel.anchor_bottom = 0.5
	_result_panel.offset_left = -310; _result_panel.offset_right = 310
	_result_panel.offset_top = -195; _result_panel.offset_bottom = 195
	_result_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.04, 0.06, 0.12, 0.92), Color(1.0, 0.78, 0.22, 0.95), 14, 3))
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_panel.add_child(rv)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 32)
	rv.add_child(_result_title)

	_result_medal = Label.new()
	_result_medal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_medal.add_theme_font_size_override("font_size", 22)
	rv.add_child(_result_medal)

	_result_stats = Label.new()
	_result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_stats.add_theme_font_size_override("font_size", 16)
	_result_stats.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 1.0))
	rv.add_child(_result_stats)

	var rhbox := HBoxContainer.new()
	rhbox.alignment = BoxContainer.ALIGNMENT_CENTER
	rhbox.add_theme_constant_override("separation", 18)
	rv.add_child(rhbox)

	var btn_retry := Button.new()
	btn_retry.text = "  [ENTER] CORRER DE NUEVO  "
	btn_retry.custom_minimum_size = Vector2(220, 44)
	btn_retry.add_theme_font_size_override("font_size", 15)
	btn_retry.add_theme_stylebox_override("normal", _make_box_style(Color(0.08, 0.45, 0.85, 0.95), Color(0.3, 0.88, 1.0, 1.0), 8, 2))
	btn_retry.pressed.connect(func() -> void: _select_mode_and_start(_mode))
	rhbox.add_child(btn_retry)

	var btn_menu := Button.new()
	btn_menu.text = "  [M] VOLVER AL GARAJE  "
	btn_menu.custom_minimum_size = Vector2(220, 44)
	btn_menu.add_theme_font_size_override("font_size", 15)
	btn_menu.add_theme_stylebox_override("normal", _make_box_style(Color(0.18, 0.14, 0.24, 0.95), Color(1.0, 0.65, 0.20, 1.0), 8, 2))
	btn_menu.pressed.connect(_return_to_garage)
	rhbox.add_child(btn_menu)

	_result_panel.visible = false
	hud_layer.add_child(_result_panel)

	# Circular Live Radar Minimap (Top-Left, NFS Mobile layout)
	_radar_map = RaceRadarMap.new()
	_radar_map.position = Vector2(20.0, 44.0)
	_radar_map.size = Vector2(168.0, 168.0)
	_radar_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_map.configure_track(
		_track_info.get("radar_pts", []),
		_track_info.get("shortcut_pts", []),
		_track_info.get("accent", Color(0.0, 0.88, 1.0, 1.0))
	)
	hud_layer.add_child(_radar_map)

	# Mobile-only Top-Center Compact Telemetry Bar (matches NFS Mobile screenshot!)
	_mobile_speed_bar = PanelContainer.new()
	_mobile_speed_bar.anchor_left = 0.5; _mobile_speed_bar.anchor_right = 0.5
	_mobile_speed_bar.offset_left = -210; _mobile_speed_bar.offset_right = 210
	_mobile_speed_bar.offset_top = 12; _mobile_speed_bar.offset_bottom = 86
	_mobile_speed_bar.add_theme_stylebox_override("panel", _make_box_style(Color(0.03, 0.05, 0.10, 0.52), Color(0.32, 0.72, 1.0, 0.35), 12, 1))
	var mvbox := VBoxContainer.new()
	mvbox.add_theme_constant_override("separation", 2)
	_mobile_speed_bar.add_child(mvbox)
	var mrow := HBoxContainer.new()
	mrow.alignment = BoxContainer.ALIGNMENT_CENTER
	mrow.add_theme_constant_override("separation", 18)
	mvbox.add_child(mrow)
	_mob_lap_lbl = Label.new()
	_mob_lap_lbl.text = "1/3"
	_mob_lap_lbl.add_theme_font_size_override("font_size", 16)
	_mob_lap_lbl.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0, 0.95))
	_mob_gear_lbl = Label.new()
	_mob_gear_lbl.text = "M1"
	_mob_gear_lbl.add_theme_font_size_override("font_size", 22)
	_mob_gear_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25, 1.0))
	_mob_spd_lbl = Label.new()
	_mob_spd_lbl.text = "000"
	_mob_spd_lbl.add_theme_font_size_override("font_size", 32)
	_mob_spd_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	var unit_l := Label.new()
	unit_l.text = "km/h"
	unit_l.add_theme_font_size_override("font_size", 11)
	unit_l.add_theme_color_override("font_color", Color(0.70, 0.78, 0.90, 0.9))
	_mob_cp_lbl = Label.new()
	_mob_cp_lbl.text = "CP 1/8"
	_mob_cp_lbl.add_theme_font_size_override("font_size", 15)
	_mob_cp_lbl.add_theme_color_override("font_color", Color(0.32, 0.90, 1.0, 1.0))
	_mob_time_lbl = Label.new()
	_mob_time_lbl.text = "00:00.00"
	_mob_time_lbl.add_theme_font_size_override("font_size", 14)
	_mob_time_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45, 1.0))
	mrow.add_child(_mob_lap_lbl); mrow.add_child(_mob_gear_lbl); mrow.add_child(_mob_spd_lbl)
	mrow.add_child(unit_l); mrow.add_child(_mob_cp_lbl); mrow.add_child(_mob_time_lbl)
	_mob_nitro_bar = ProgressBar.new()
	_mob_nitro_bar.custom_minimum_size = Vector2(0, 7)
	_mob_nitro_bar.show_percentage = false
	_mob_nitro_bar.value = 100.0
	_mob_nitro_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.10, 0.14, 0.22, 0.90), Color(0, 0, 0, 0), 3, 0))
	_mob_nitro_bar.add_theme_stylebox_override("fill", _make_box_style(Color(0.08, 0.86, 1.0, 1.0), Color(0, 0, 0, 0), 3, 0))
	mvbox.add_child(_mob_nitro_bar)
	_mobile_speed_bar.visible = false
	hud_layer.add_child(_mobile_speed_bar)

	# Mobile-only Multi-Touch Controls Overlay (<<, >>, Gas Pedal, Drift, Nitro, Camera, Reset, Menu)
	_touch_controls = MobileTouchControls.new()
	_touch_controls.cam_pressed.connect(func() -> void:
		if car:
			car._cam_mode = (car._cam_mode + 1) % 3
	)
	_touch_controls.reset_pressed.connect(func() -> void:
		if car and _phase == RacePhase.RACING:
			car.impact_occurred.emit("MANUAL_RESET", 0.0, 0.0)
	)
	_touch_controls.menu_pressed.connect(_open_pause_menu)
	_touch_controls.visible = false
	hud_layer.add_child(_touch_controls)

	# In-Race Pause & Persistent Settings Menu Overlay
	_pause_overlay = PauseOverlayScript.new()
	_pause_overlay.can_open_callback = _can_open_pause
	_pause_overlay.toggle_requested.connect(_open_pause_menu)
	_pause_overlay.resume_requested.connect(_close_pause_menu)
	_pause_overlay.restart_requested.connect(_restart_race_from_pause)
	_pause_overlay.garage_requested.connect(_exit_to_garage_from_pause)
	_pause_overlay.settings_changed.connect(_on_pause_settings_changed)
	add_child(_pause_overlay)

	# Ensure Intro Hint mentions touch tap too if mobile
	var gs_ui := get_node_or_null("/root/GameState")
	if gs_ui and gs_ui.use_mobile_hud():
		_intro_skip.text = "Toca la pantalla para saltar a la salida"
		_rev_hint_label.text = "¡Mantén el pedal derecho para acelerar el motor en la salida!"


func _can_open_pause() -> bool:
	return (
		not _booting_async
		and (_phase in [RacePhase.INTRO, RacePhase.COUNTDOWN, RacePhase.RACING, RacePhase.WRECKED_SLOWMO])
		and (_pause_overlay != null and not _pause_overlay.visible)
	)


func _clear_touch_and_car_inputs() -> void:
	if _touch_controls:
		_touch_controls.clear_all_touches()
	if car:
		car.touch_throttle = 0.0
		car.touch_steer = 0.0
		car.touch_handbrake = false
		car.touch_nitro = false


func _open_pause_menu() -> void:
	if not _can_open_pause():
		return
	_pre_pause_time_scale = Engine.time_scale
	_clear_touch_and_car_inputs()
	if _touch_controls:
		_touch_controls.visible = false
	if _desktop_menu_btn:
		_desktop_menu_btn.visible = false
	var mode_str: String = "Clásica" if _mode == GameMode.CLASSIC else ("Supervivencia" if _mode == GameMode.SURVIVAL else "Contrarreloj")
	var hp_pct: int = int(round(car.health)) if car else 100
	var time_s: String = _fmt_time(_time_remaining if _mode == GameMode.TIME_ATTACK else _total_race_time)
	var status_line: String = "%s  •  Vuelta %d/%d  •  Tiempo %s  •  Integridad %d%%" % [mode_str, _current_lap, _total_laps, time_s, hp_pct]
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = true
	_pause_overlay.open_with_status(status_line)


func _close_pause_menu() -> void:
	if _pause_overlay:
		_pause_overlay.close_menu()
	_clear_touch_and_car_inputs()
	if _touch_controls:
		_touch_controls.set_resume_guard(180)
	_resume_guard_until_ms = Time.get_ticks_msec() + 180
	Engine.time_scale = _pre_pause_time_scale
	_pre_pause_time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = false
	if _phase in [RacePhase.COUNTDOWN, RacePhase.RACING, RacePhase.WRECKED_SLOWMO]:
		_set_gameplay_hud_visible(true)


func _restart_race_from_pause() -> void:
	if _pause_overlay:
		_pause_overlay.close_menu()
	_clear_touch_and_car_inputs()
	if _touch_controls:
		_touch_controls.set_resume_guard(180)
	_resume_guard_until_ms = Time.get_ticks_msec() + 180
	Engine.time_scale = 1.0
	_pre_pause_time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = false
	_select_mode_and_start(_mode)


func _exit_to_garage_from_pause() -> void:
	if _pause_overlay:
		_pause_overlay.close_menu()
	_clear_touch_and_car_inputs()
	Engine.time_scale = 1.0
	_pre_pause_time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = false
	_return_to_garage()


func _on_pause_settings_changed(kind: String) -> void:
	if kind == "audio":
		if car and car.has_method("apply_audio_volume"):
			car.apply_audio_volume()
	elif kind == "touch" or kind == "reset_controls":
		if _touch_controls:
			_touch_controls.queue_redraw()
	elif kind == "perf":
		var gs := get_node_or_null("/root/GameState")
		if gs:
			_apply_perf_preset(int(gs.perf_preset))


func _return_to_garage() -> void:
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = false
	_clear_touch_and_car_inputs()
	var gs := get_node_or_null("/root/GameState")
	if gs:
		gs.perf_preset = _perf_preset
		gs._save_profiles()
	if ResourceLoader.exists("res://scenes/garage_menu.tscn"):
		get_tree().change_scene_to_file("res://scenes/garage_menu.tscn")
	else:
		_open_mode_menu()


func _open_mode_menu() -> void:
	Engine.time_scale = 1.0
	_phase = RacePhase.MENU
	_menu_orbit_time = 0.0
	if car:
		car.controls_enabled = false
		car.reset_for_new_race()
	_cinematic_cam.current = true
	_set_gameplay_hud_visible(false)
	_letterbox_top.visible = false
	_letterbox_bot.visible = false
	_intro_title.visible = false
	_intro_subtitle.visible = false
	_intro_skip.visible = false
	_countdown_label.visible = false
	_rev_hint_label.visible = false
	_event_banner.visible = false
	_wrong_way_label.visible = false
	_result_panel.visible = false
	_menu_panel.visible = true


func _select_mode_and_start(gm: int) -> void:
	_mode = gm
	_menu_panel.visible = false
	_result_panel.visible = false
	_start_intro_cinematic()


func _start_intro_cinematic() -> void:
	Engine.time_scale = 1.0
	_pre_pause_time_scale = 1.0
	if is_inside_tree() and get_tree():
		get_tree().paused = false
	if _pause_overlay:
		_pause_overlay.close_menu()
	_clear_touch_and_car_inputs()
	_phase = RacePhase.INTRO
	_menu_panel.visible = false
	_result_panel.visible = false
	_intro_time = 0.0
	_countdown_time = 3.05
	_last_countdown_num = 4
	_go_banner_timer = 0.0
	_lap_time = 0.0
	_total_race_time = 0.0
	_best_lap = 99999.0
	_time_remaining = 45.0
	_next_cp = 1
	_last_cp_idx = 0
	_current_lap = 1
	_wrong_way_timer = 0.0
	_respawn_nitro_pickups()
	if car:
		car.controls_enabled = false
		car.reset_for_new_race()
	_cinematic_cam.current = true
	_set_gameplay_hud_visible(false)
	_letterbox_top.visible = true
	_letterbox_bot.visible = true
	_intro_title.visible = true
	_intro_subtitle.visible = true
	_intro_skip.visible = true
	_countdown_label.visible = false
	_rev_hint_label.visible = false
	_event_banner.visible = false
	_wrong_way_label.visible = false

	if _mode == GameMode.CLASSIC:
		_mode_badge.text = "MODO: CLÁSICO (3 VUELTAS)"
	elif _mode == GameMode.SURVIVAL:
		_mode_badge.text = "MODO: SUPERVIVENCIA (DAÑO FATAL)"
	else:
		_mode_badge.text = "MODO: CONTRARRELOJ"


func _begin_countdown() -> void:
	_phase = RacePhase.COUNTDOWN
	_countdown_time = 3.05
	_last_countdown_num = 4
	_cinematic_cam.current = false
	if car and car.camera:
		car._snap_camera_behind_car()
		car.camera.current = true
	_letterbox_top.visible = false
	_letterbox_bot.visible = false
	_intro_title.visible = false
	_intro_subtitle.visible = false
	_intro_skip.visible = false
	_set_gameplay_hud_visible(true)
	_countdown_label.visible = true
	_countdown_label.modulate.a = 1.0
	_rev_hint_label.visible = true


func _set_gameplay_hud_visible(vis: bool) -> void:
	var gs := get_node_or_null("/root/GameState")
	var mob: bool = gs != null and gs.use_mobile_hud()
	if _radar_map:
		_radar_map.visible = vis
	if _touch_controls:
		var show_touch: bool = vis and mob and not (_pause_overlay and _pause_overlay.visible)
		_touch_controls.visible = show_touch
		if not show_touch:
			_touch_controls.clear_all_touches()
	if _mobile_speed_bar:
		_mobile_speed_bar.visible = vis and mob
	# On Mobile, use clean NFS-Mobile HUD without bulky desktop keyboard panels!
	top_bar.visible = vis and (not mob)
	analytics_panel.visible = vis and (not mob)
	cluster_panel.visible = vis and (not mob)
	controls_panel.visible = vis and (not mob)
	_health_panel.visible = vis
	if _desktop_menu_btn:
		_desktop_menu_btn.visible = vis and (not mob) and not (_pause_overlay and _pause_overlay.visible)
	if fps_label:
		fps_label.position.x = 74.0 if mob else 16.0
		fps_label.visible = vis and (not mob)


func _show_banner(txt: String, col: Color, duration: float = 2.0) -> void:
	_event_banner.text = txt
	_event_banner.add_theme_color_override("font_color", col)
	_event_banner.visible = true
	_event_banner.modulate.a = 1.0
	_banner_timer = duration


func _on_car_impact(severity: String, damage: float, _impact_kmh: float) -> void:
	if _phase != RacePhase.RACING:
		return
	if severity == "MANUAL_RESET":
		_respawn_car_at_last_checkpoint(_mode != GameMode.SURVIVAL)
		_show_banner("REUBICADO EN CHECKPOINT", Color(0.35, 0.85, 1.0, 1.0), 1.4)
		return
	if severity == "SCRAPE":
		_flash_alpha = maxf(_flash_alpha, 0.08)
		if damage >= 1.0:
			_show_banner("ROCE LEVE -%d%%" % int(round(damage)), Color(0.95, 0.82, 0.35, 1.0), 0.75)
		elif damage > 0.05:
			_show_banner("ROCE LEVE -%.1f%%" % damage, Color(0.95, 0.82, 0.35, 1.0), 0.75)
		return
	if severity == "LIGHT":
		_flash_alpha = maxf(_flash_alpha, 0.22)
		_show_banner("ROCE -%d%%" % int(round(damage)), Color(1.0, 0.78, 0.22, 1.0), 1.1)
	elif severity == "HEAVY":
		_flash_alpha = maxf(_flash_alpha, 0.55)
		_show_banner("¡IMPACTO FUERTE! -%d%%" % int(round(damage)), Color(1.0, 0.34, 0.16, 1.0), 1.6)


func _on_car_wrecked() -> void:
	if _phase != RacePhase.RACING:
		return
	_phase = RacePhase.WRECKED_SLOWMO
	_wreck_real_timer = 1.85
	_flash_alpha = 0.72
	Engine.time_scale = 0.35
	_wrong_way_label.visible = false
	_show_banner("💥 ¡DESTROZADO! (WRECKED) 💥", Color(1.0, 0.16, 0.14, 1.0), 2.0)
	car.play_countdown_beep(190.0, 0.45)


func _on_car_stunt_landed(air_time: float, bonus_pts: int, nitro_gain: float) -> void:
	if _phase != RacePhase.RACING:
		return
	_show_banner("✈ SALTO ÉPICO (%.1fs)  +%d PTS  •  +%d%% NITRO" % [air_time, bonus_pts, int(round(nitro_gain))], Color(1.0, 0.78, 0.18, 1.0), 1.8)
	car.play_countdown_beep(860.0, 0.14)


func _build_shader_warmup_curtain() -> void:
	_warmup_layer = CanvasLayer.new()
	_warmup_layer.layer = 50
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.07, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_warmup_layer.add_child(bg)

	var box := PanelContainer.new()
	box.anchor_left = 0.5; box.anchor_right = 0.5
	box.anchor_top = 0.5; box.anchor_bottom = 0.5
	box.offset_left = -260; box.offset_right = 260
	box.offset_top = -65; box.offset_bottom = 65
	box.add_theme_stylebox_override("panel", _make_box_style(Color(0.05, 0.08, 0.15, 0.96), Color(0.20, 0.78, 1.0, 0.9), 12, 2))
	_warmup_layer.add_child(box)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)

	_warmup_lbl = Label.new()
	_warmup_lbl.text = "PREPARANDO CIRCUITO Y SHADERS..."
	_warmup_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warmup_lbl.add_theme_font_size_override("font_size", 18)
	_warmup_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.24, 1.0))
	vb.add_child(_warmup_lbl)

	_warmup_bar = ProgressBar.new()
	_warmup_bar.custom_minimum_size = Vector2(0, 12)
	_warmup_bar.show_percentage = false
	_warmup_bar.value = 65.0
	_warmup_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.09, 0.13, 0.22, 1.0), Color(0, 0, 0, 0), 6, 0))
	_warmup_bar.add_theme_stylebox_override("fill", _make_box_style(Color(0.12, 0.86, 1.0, 1.0), Color(0, 0, 0, 0), 6, 0))
	vb.add_child(_warmup_bar)

	add_child(_warmup_layer)
	_warmup_timer = 0.45
	_warmup_done = false


func _respawn_car_at_last_checkpoint(full_repair: bool) -> void:
	if _checkpoints.size() < 2:
		car.reset_for_new_race()
		return
	var cp_pos: Vector3 = _checkpoints[_last_cp_idx]
	var next_pos: Vector3 = _checkpoints[(_last_cp_idx + 1) % _checkpoints.size()]
	# Start ray strictly INSIDE tunnel clearance (+2.2m, NEVER +18m above roof!) and exclude WALLs!
	var space := get_world_3d().direct_space_state
	var exact_pos: Vector3 = cp_pos
	var exclude_rids: Array[RID] = [car.get_rid()]
	for _try in range(4):
		var q := PhysicsRayQueryParameters3D.create(cp_pos + Vector3(0.0, 2.2, 0.0), cp_pos - Vector3(0.0, 4.5, 0.0))
		q.exclude = exclude_rids
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var hcol = hit.get("collider")
		var is_wall: bool = (hcol is Node and hcol.has_meta("surface") and str(hcol.get_meta("surface")) == "WALL")
		if is_wall and hcol is CollisionObject3D:
			exclude_rids.append((hcol as CollisionObject3D).get_rid())
			continue
		exact_pos.y = (hit["position"] as Vector3).y
		break
	car.respawn_at_checkpoint(exact_pos, next_pos, full_repair)


func _finish_race(won: bool, lose_reason: String = "") -> void:
	Engine.time_scale = 1.0
	_phase = RacePhase.FINISHED_WIN if won else RacePhase.FINISHED_LOSE
	car.controls_enabled = false
	_wrong_way_label.visible = false
	_countdown_label.visible = false
	_event_banner.visible = false
	if _desktop_menu_btn:
		_desktop_menu_btn.visible = false
	_cinematic_cam.current = true
	_menu_orbit_time = 0.0

	if won:
		car.play_countdown_beep(1040.0, 0.45)
		_result_title.text = "🏆 ¡VICTORIA EN %s! 🏆" % str(_track_info.get("name", "SUNSET CANYON"))
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.22, 1.0))
		var medal_txt: String = "🥉 MEDALLA DE BRONCE"
		var medal_col := Color(0.90, 0.58, 0.32, 1.0)
		if _total_race_time < 95.0:
			medal_txt = "🥇 MEDALLA DE ORO — ¡LEYENDA ASPHALT!"
			medal_col = Color(1.0, 0.88, 0.20, 1.0)
		elif _total_race_time < 125.0:
			medal_txt = "🥈 MEDALLA DE PLATA — ¡GRAN PILOTO!"
			medal_col = Color(0.82, 0.88, 0.96, 1.0)
		_result_medal.text = medal_txt
		_result_medal.add_theme_color_override("font_color", medal_col)
	else:
		car.play_countdown_beep(220.0, 0.50)
		_result_title.text = "💀 CARRERA TERMINADA 💀"
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.24, 0.20, 1.0))
		_result_medal.text = lose_reason
		_result_medal.add_theme_color_override("font_color", Color(1.0, 0.65, 0.28, 1.0))

	var best_s: String = "--:--.--" if _best_lap > 9000.0 else _fmt_time(_best_lap)
	var reward_line: String = ""
	var gs := get_node_or_null("/root/GameState")
	if gs:
		var rw: Dictionary = gs.record_race_result(won, _mode, _total_race_time, _best_lap, car.total_drift_score)
		reward_line = "\nRecompensa: +$%s   |   +%d XP   |   +%d ◆ Oro" % [gs.format_money(int(rw["cash"])), int(rw["xp"]), int(rw["gold"])]
		if bool(rw["leveled_up"]):
			reward_line += "   ★ ¡SUBISTE A NV. %d!" % int(rw["new_level"])

	_result_stats.text = (
		"Tiempo Total: %s   |   Mejor Vuelta: %s\n"
		+ "Velocidad Máxima: %d km/h   |   Drift Score: %d PTS\n"
		+ "Impactos: %d (Roces: %d)  |  Peor: %d km/h  |  Daño Acum.: %d%%  |  Integridad: %d%%%s"
	) % [
		_fmt_time(_total_race_time),
		best_s,
		int(round(car.max_speed_reached)),
		car.total_drift_score,
		int(car.get("impact_count")),
		int(car.get("scrape_count")),
		int(round(float(car.get("worst_impact_kmh")))),
		int(round(float(car.get("total_damage_taken")))),
		int(round(car.health)),
		reward_line,
	]
	_result_panel.visible = true


func _build_safety_floor_net() -> void:
	# Solid invisible safety floor underneath the entire world so no car can EVER fall into void!
	var sb := StaticBody3D.new()
	sb.name = "SafetyFloorNet"
	sb.set_meta("surface", "DIRT")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3200.0, 6.0, 3200.0)
	cs.shape = box
	sb.position = _track_info.get("safety_center", Vector3(200.0, -18.0, -55.0))
	sb.add_child(cs)
	add_child(sb)


func _setup_circuit_colliders_and_checkpoints(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var n: String = child.name
			# Huge static terrain/road/forest meshes don't need dynamic shadow casting on GT 610 (~75% GPU savings!)
			if not n.begins_with("Track_Gantry") and not n.begins_with("Track_Rock_Tunnel"):
				child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var surf_tag: String = ""
			if n.begins_with("Track_Asphalt"):
				surf_tag = "ASPHALT"
			elif n.begins_with("Track_Ramps"):
				surf_tag = "RAMP"
			elif n.begins_with("Track_Gravel"):
				surf_tag = "GRAVEL"
			elif n.begins_with("Terrain_Dirt"):
				surf_tag = "DIRT"
			elif (
				n.begins_with("Track_Guardrails")
				or n.begins_with("Track_Rock_Tunnel")
				or n.begins_with("Track_Gantry")
				or n.begins_with("Roadside_Boulders")
			):
				surf_tag = "WALL"

			if surf_tag != "":
				var before_count: int = child.get_child_count()
				if n.begins_with("Track_Guardrails") and child.mesh:
					# Build a tall 3.2m solid collision barrier from the guardrail faces so NO car (even lifted Raptor) can jump over or clip through!
					var raw_faces: PackedVector3Array = child.mesh.get_faces()
					var tall_faces := PackedVector3Array()
					tall_faces.append_array(raw_faces)
					for f_i in range(0, raw_faces.size(), 3):
						var a: Vector3 = raw_faces[f_i]
						var b: Vector3 = raw_faces[f_i + 1]
						var c: Vector3 = raw_faces[f_i + 2]
						# Stack two raised tiers (+0.9m and +1.8m) for an impenetrable 2.7m racing barrier wall
						tall_faces.append(a + Vector3(0.0, 0.9, 0.0))
						tall_faces.append(b + Vector3(0.0, 0.9, 0.0))
						tall_faces.append(c + Vector3(0.0, 0.9, 0.0))
						tall_faces.append(a + Vector3(0.0, 1.8, 0.0))
						tall_faces.append(b + Vector3(0.0, 1.8, 0.0))
						tall_faces.append(c + Vector3(0.0, 1.8, 0.0))
					var sb_g := StaticBody3D.new()
					sb_g.name = "GuardrailSolidWall"
					sb_g.set_meta("surface", "WALL")
					var wall_pm := PhysicsMaterial.new()
					wall_pm.friction = 0.02
					wall_pm.bounce = 0.22
					sb_g.physics_material_override = wall_pm
					var cs_g := CollisionShape3D.new()
					var shape_g := ConcavePolygonShape3D.new()
					shape_g.set_faces(tall_faces)
					shape_g.backface_collision = true
					cs_g.shape = shape_g
					sb_g.add_child(cs_g)
					child.add_child(sb_g)
				else:
					child.create_trimesh_collision()
					if child.get_child_count() > before_count:
						var sb := child.get_child(child.get_child_count() - 1)
						sb.set_meta("surface", surf_tag)
						for sc in sb.get_children():
							if sc is CollisionShape3D and sc.shape is ConcavePolygonShape3D:
								(sc.shape as ConcavePolygonShape3D).backface_collision = true
						if surf_tag == "WALL" and sb is StaticBody3D:
							var wall_pm := PhysicsMaterial.new()
							wall_pm.friction = 0.02
							wall_pm.bounce = 0.22
							sb.physics_material_override = wall_pm

			if n.begins_with("Terrain_Dirt") and child.mesh:
				for s in range(child.mesh.get_surface_count()):
					var mat: Material = child.mesh.surface_get_material(s)
					if mat is StandardMaterial3D:
						mat.vertex_color_use_as_albedo = true
		_setup_circuit_colliders_and_checkpoints(child)


func _collect_checkpoints(node: Node, out_list: Array[Node3D]) -> void:
	for child in node.get_children():
		if child is Node3D and child.name.begins_with("CP_"):
			out_list.append(child)
		_collect_checkpoints(child, out_list)


func _collect_arcade_dynamics(root_node: Node) -> void:
	_boost_pads.clear()
	_nitro_pickups.clear()
	if not root_node:
		return
	if _nitro_mesh == null:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.42
		cyl.bottom_radius = 0.42
		cyl.height = 1.45
		cyl.radial_segments = 8
		cyl.rings = 1
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.08, 0.92, 1.0, 1.0)
		cyl.material = mat
		_nitro_mesh = cyl
	_scan_arcade_empties(root_node)


func _scan_arcade_empties(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D:
			var nm: String = child.name
			if nm.begins_with("BOOST_"):
				_boost_pads.append({"pos": child.global_position, "cooldown": 0.0})
			elif nm.begins_with("NITRO_"):
				var mi := MeshInstance3D.new()
				mi.mesh = _nitro_mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.position = Vector3(0.0, 0.65, 0.0)
				mi.rotation_degrees = Vector3(0.0, 0.0, 22.0)
				child.add_child(mi)
				_nitro_pickups.append({"node": mi, "pos": child.global_position, "active": true})
		_scan_arcade_empties(child)


func _respawn_nitro_pickups() -> void:
	for pk in _nitro_pickups:
		pk["active"] = true
		var mi := pk["node"] as Node3D
		if mi:
			mi.visible = true


func _update_arcade_dynamics(delta: float) -> void:
	if not car or _phase != RacePhase.RACING:
		return
	var cpos: Vector3 = car.global_position
	for pad in _boost_pads:
		var cd: float = float(pad["cooldown"])
		if cd > 0.0:
			pad["cooldown"] = maxf(0.0, cd - delta)
			continue
		var ppos: Vector3 = pad["pos"]
		if absf(cpos.y - ppos.y) < 3.8 and Vector2(cpos.x - ppos.x, cpos.z - ppos.z).length_squared() < 56.0:
			pad["cooldown"] = 2.2
			if car.has_method("apply_boost_pad"):
				car.apply_boost_pad(36.0, 25.0, 1.35)
			_show_banner("⚡ TURBO PAD! +25% NITRO", Color(0.12, 0.94, 1.0, 1.0), 1.2)
			car.play_countdown_beep(920.0, 0.12)

	for pk in _nitro_pickups:
		if not bool(pk["active"]):
			continue
		var mi := pk["node"] as Node3D
		if mi:
			mi.rotate_y(delta * 2.6)
		var npos: Vector3 = pk["pos"]
		if cpos.distance_squared_to(npos) < 22.0:
			pk["active"] = false
			if mi:
				mi.visible = false
			if car.has_method("add_nitro_pickup"):
				car.add_nitro_pickup(30.0)
			_show_banner("⚡ CÁPSULA NITRO +30%", Color(0.25, 0.96, 1.0, 1.0), 1.0)
			car.play_countdown_beep(820.0, 0.10)


func _process(delta: float) -> void:
	if not car or _booting_async:
		return

	var real_delta: float = delta / maxf(Engine.time_scale, 0.05)
	_smooth_ms = lerpf(_smooth_ms, real_delta * 1000.0, 0.12)
	var cur_fps: int = Engine.get_frames_per_second()
	var cap_fps: int = _perf_caps[_perf_preset]
	var gpu_tag: String = "WebGL 2" if OS.has_feature("web") else "GT 610"
	fps_label.text = "FPS: %d/%d (%.1f ms)  |  Perfil: %s [F1]  |  %s" % [cur_fps, cap_fps, _smooth_ms, _perf_names[_perf_preset], gpu_tag]

	if not _warmup_done and _warmup_layer:
		_warmup_timer -= real_delta
		if _warmup_bar:
			_warmup_bar.value = clampf((1.0 - (_warmup_timer / 0.45)) * 35.0 + 65.0, 65.0, 100.0)
		if _warmup_timer <= 0.0:
			_warmup_done = true
			_warmup_layer.visible = false
			_warmup_layer.queue_free()
			_warmup_layer = null

	# F2 toggles Mobile Touch HUD preview cleanly on PC too!
	var f2_now: bool = Input.is_physical_key_pressed(KEY_F2)
	if f2_now and not _f2_was_pressed:
		_f2_was_pressed = true
		var gs_t := get_node_or_null("/root/GameState")
		if gs_t:
			gs_t.force_mobile_hud = not gs_t.force_mobile_hud
			if _phase in [RacePhase.COUNTDOWN, RacePhase.RACING]:
				_set_gameplay_hud_visible(true)
			_show_banner("MODO TÁCTIL MÓVIL: %s [F2]" % ("ACTIVO" if gs_t.use_mobile_hud() else "DESACTIVADO"), Color(0.28, 0.92, 1.0, 1.0), 1.6)
	elif not f2_now:
		_f2_was_pressed = false

	# Pipe active multi-touch controls directly into the car!
	if _touch_controls and _touch_controls.visible:
		car.touch_throttle = _touch_controls.touch_throttle
		car.touch_steer = _touch_controls.touch_steer
		car.touch_handbrake = _touch_controls.touch_handbrake
		car.touch_nitro = _touch_controls.touch_nitro
	else:
		car.touch_throttle = 0.0
		car.touch_steer = 0.0
		car.touch_handbrake = false
		car.touch_nitro = false

	# F1 cycles FPS stability presets live!
	var f1_now: bool = Input.is_physical_key_pressed(KEY_F1)
	if f1_now and not _f1_was_pressed:
		_f1_was_pressed = true
		_apply_perf_preset(_perf_preset + 1)
		_show_banner("PERFIL FPS: %s (Cap %d FPS)" % [_perf_names[_perf_preset], _perf_caps[_perf_preset]], Color(0.28, 0.92, 1.0, 1.0), 1.6)
	elif not f1_now:
		_f1_was_pressed = false

	# Decay damage red screen flash
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - real_delta * 1.45)
		_damage_flash.color = Color(1.0, 0.12, 0.08, _flash_alpha)

	# Decay center event banner
	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - real_delta)
		if _banner_timer < 0.45:
			_event_banner.modulate.a = clampf(_banner_timer / 0.45, 0.0, 1.0)
		if _banner_timer <= 0.0:
			_event_banner.visible = false

	# Global T key -> replay intro cinematic during race (M/Esc pause toggle is handled in RacePauseOverlay._input)
	var t_now: bool = Input.is_physical_key_pressed(KEY_T)
	if t_now and not _t_was_pressed and _phase == RacePhase.RACING:
		_t_was_pressed = true
		_start_intro_cinematic()
		return
	_t_was_pressed = t_now

	if _phase == RacePhase.MENU:
		_update_menu_state(real_delta)
		return
	elif _phase == RacePhase.INTRO:
		_update_intro_flyover(delta)
		return
	elif _phase == RacePhase.COUNTDOWN:
		_update_countdown(delta)
	elif _phase == RacePhase.RACING:
		_lap_time += delta
		_total_race_time += delta
		if _mode == GameMode.TIME_ATTACK:
			_time_remaining -= delta
			if _time_remaining <= 0.0:
				_time_remaining = 0.0
				_finish_race(false, "⏱ ¡SE ACABÓ EL TIEMPO!")
				return
		_update_checkpoints()
		_update_arcade_dynamics(delta)
		_update_wrong_way(delta)
		if _go_banner_timer > 0.0:
			_go_banner_timer = maxf(0.0, _go_banner_timer - delta)
			_countdown_label.modulate.a = clampf(_go_banner_timer / 0.8, 0.0, 1.0)
			if _go_banner_timer <= 0.0:
				_countdown_label.visible = false
				_countdown_label.modulate.a = 1.0
	elif _phase == RacePhase.WRECKED_SLOWMO:
		_wreck_real_timer -= real_delta
		if _wreck_real_timer <= 0.0:
			Engine.time_scale = 1.0
			if _mode == GameMode.SURVIVAL:
				_finish_race(false, "💥 AUTO DESTRUIDO EN MODO SUPERVIVENCIA")
				return
			else:
				_phase = RacePhase.RACING
				if _mode == GameMode.CLASSIC:
					_total_race_time += 3.0
					_lap_time += 3.0
					_show_banner("RESPAWN EN PISTA (+3.0 s)", Color(1.0, 0.72, 0.20, 1.0), 1.8)
				else:
					_time_remaining = maxf(0.0, _time_remaining - 3.0)
					if _time_remaining <= 0.0:
						_time_remaining = 0.0
						_finish_race(false, "⏱ ¡TIEMPO AGOTADO TRAS CHOQUE!")
						return
					_show_banner("RESPAWN (-3.0 s)", Color(1.0, 0.55, 0.20, 1.0), 1.8)
				_respawn_car_at_last_checkpoint(true)
	elif _phase == RacePhase.FINISHED_WIN or _phase == RacePhase.FINISHED_LOSE:
		_update_result_orbit(real_delta)
		return

	_update_gameplay_hud()


func _update_menu_state(dt: float) -> void:
	_menu_orbit_time += dt
	var ang: float = _menu_orbit_time * 0.12
	var center: Vector3 = _track_info.get("menu_center", Vector3(115.0, 12.0, -30.0))
	_cinematic_cam.global_position = center + Vector3(cos(ang) * 265.0, 128.0, sin(ang) * 265.0)
	_cinematic_cam.look_at(center, Vector3.UP)

	if Input.is_physical_key_pressed(KEY_1) or Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER):
		if not _enter_was_pressed:
			_enter_was_pressed = true
			_select_mode_and_start(GameMode.CLASSIC)
	elif Input.is_physical_key_pressed(KEY_2):
		_select_mode_and_start(GameMode.SURVIVAL)
	elif Input.is_physical_key_pressed(KEY_3):
		_select_mode_and_start(GameMode.TIME_ATTACK)
	else:
		_enter_was_pressed = false


func _update_result_orbit(dt: float) -> void:
	_menu_orbit_time += dt
	var ang: float = _menu_orbit_time * 0.55
	var p: Vector3 = car.global_position
	_cinematic_cam.global_position = p + Vector3(cos(ang) * 7.2, 2.6, sin(ang) * 7.2)
	_cinematic_cam.look_at(p + Vector3(0.0, 0.9, 0.0), Vector3.UP)

	var ent: bool = Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER)
	if ent and not _enter_was_pressed:
		_enter_was_pressed = true
		_select_mode_and_start(_mode)
	elif Input.is_physical_key_pressed(KEY_M):
		_return_to_garage()
	elif not ent:
		_enter_was_pressed = false


func _input(event: InputEvent) -> void:
	if (is_inside_tree() and get_tree().paused) or Time.get_ticks_msec() < _resume_guard_until_ms:
		return
	if _phase == RacePhase.INTRO and _intro_time > 0.30:
		if (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed):
			_begin_countdown()
			get_viewport().set_input_as_handled()


func _update_intro_flyover(delta: float) -> void:
	_intro_time += delta
	var skip_now: bool = (
		Input.is_physical_key_pressed(KEY_ENTER)
		or Input.is_physical_key_pressed(KEY_KP_ENTER)
		or Input.is_physical_key_pressed(KEY_SPACE)
	)
	if skip_now and not _skip_was_pressed and _intro_time > 0.28:
		_skip_was_pressed = true
		_begin_countdown()
		return
	_skip_was_pressed = skip_now

	if _intro_time >= INTRO_DURATION:
		_begin_countdown()
		return

	if _intro_time < 2.55:
		var u: float = smoothstep(0.0, 2.55, _intro_time)
		var p0: Vector3 = _track_info.get("intro_p0", Vector3(-125.0, 142.0, 225.0))
		var p1: Vector3 = _track_info.get("intro_p1", Vector3(45.0, 102.0, 255.0))
		var l0: Vector3 = _track_info.get("intro_l0", Vector3(115.0, 8.0, -35.0))
		var l1: Vector3 = _track_info.get("intro_l1", Vector3(145.0, 10.0, -45.0))
		_cinematic_cam.global_position = p0.lerp(p1, u)
		_cinematic_cam.look_at(l0.lerp(l1, u), Vector3.UP)
		_intro_title.text = str(_track_info.get("name", "SUNSET CANYON CIRCUIT"))
		_intro_subtitle.text = str(_track_info.get("subtitle", "CIRCUITO DE MONTAÑA  •  1.34 KM  •  3 VUELTAS"))
	elif _intro_time < 5.05:
		var u: float = smoothstep(2.55, 5.05, _intro_time)
		var sp0: Vector3 = _track_info.get("sec_p0", Vector3(248.0, 28.0, -108.0))
		var sp1: Vector3 = _track_info.get("sec_p1", Vector3(260.0, 20.5, 82.0))
		var sl0: Vector3 = _track_info.get("sec_l0", Vector3(258.0, 15.0, 20.0))
		var sl1: Vector3 = _track_info.get("sec_l1", Vector3(235.0, 13.0, 145.0))
		_cinematic_cam.global_position = sp0.lerp(sp1, u)
		_cinematic_cam.look_at(sl0.lerp(sl1, u), Vector3.UP)
		_intro_title.text = str(_track_info.get("sector_title", "TÚNEL DEL CAÑÓN & ATAJO"))
		_intro_subtitle.text = str(_track_info.get("sector_sub", "CURVAS PERALTADAS  •  TERRENO DINÁMICO ASFALTO / GRAVA"))
	else:
		var u: float = smoothstep(5.05, INTRO_DURATION, _intro_time)
		var ang: float = lerpf(0.45, PI, u)
		var rad: float = lerpf(11.5, 5.6, u)
		var h: float = lerpf(3.9, 2.45, u)
		var car_p: Vector3 = car.global_position
		var pos := car_p + Vector3(sin(ang) * rad, h, cos(ang) * rad)
		var look := car_p + Vector3(0.0, 0.95, lerpf(0.2, 2.2, u))
		_cinematic_cam.global_position = pos
		_cinematic_cam.look_at(look, Vector3.UP)
		var gs := get_node_or_null("/root/GameState")
		var vinfo: Dictionary = VehiclesDB.VEHICLES.get(gs.selected_vehicle_id if gs else "mustang_dark_horse", VehiclesDB.VEHICLES["mustang_dark_horse"])
		_intro_title.text = "%s %s" % [vinfo["brand"], vinfo["name"]]
		_intro_subtitle.text = "%s  •  ¡PREPÁRATE!" % str(vinfo["tagline"])


func _update_countdown(delta: float) -> void:
	_countdown_time -= delta
	var cur_num: int = int(ceil(_countdown_time))
	if cur_num >= 1 and cur_num != _last_countdown_num:
		_last_countdown_num = cur_num
		_countdown_label.text = str(cur_num)
		if cur_num == 3:
			_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.24, 0.18, 1.0))
		elif cur_num == 2:
			_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.12, 1.0))
		else:
			_countdown_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.20, 1.0))
		car.play_countdown_beep(520.0, 0.16)
	elif _countdown_time <= 0.0:
		_phase = RacePhase.RACING
		_go_banner_timer = 1.15
		_countdown_label.text = "¡GO!"
		_countdown_label.add_theme_color_override("font_color", Color(0.12, 0.92, 1.0, 1.0))
		_rev_hint_label.visible = false
		car.play_countdown_beep(960.0, 0.34)
		car.trigger_race_launch()


func _update_wrong_way(delta: float) -> void:
	if car.speed_kmh < 25.0:
		_wrong_way_timer = 0.0
		_wrong_way_label.visible = false
		return
	var vel_xz := Vector2(car.linear_velocity.x, car.linear_velocity.z)
	if vel_xz.length() < 4.5:
		_wrong_way_timer = 0.0
		_wrong_way_label.visible = false
		return

	# Check car velocity directly against nearest track spline tangent (never misfires near checkpoints!)
	var dir_dot: float = 1.0
	if _track_pts.size() >= 4:
		var p_xz := Vector2(car.global_position.x, car.global_position.z)
		var best_d2: float = 1e12
		var best_tan := Vector2(0.0, 1.0)
		var n: int = _track_pts.size()
		for i in range(n):
			var a: Vector2 = _track_pts[i]
			var b: Vector2 = _track_pts[(i + 1) % n]
			var d2: float = p_xz.distance_squared_to((a + b) * 0.5)
			if d2 < best_d2:
				best_d2 = d2
				var seg: Vector2 = b - a
				if seg.length_squared() > 0.01:
					best_tan = seg.normalized()
		dir_dot = vel_xz.normalized().dot(best_tan)
	elif _checkpoints.size() >= 2:
		var fwd_cp: Vector3 = _checkpoints[_next_cp] - _checkpoints[_last_cp_idx]
		var tan2 := Vector2(fwd_cp.x, fwd_cp.z)
		if tan2.length_squared() > 0.01:
			dir_dot = vel_xz.normalized().dot(tan2.normalized())

	if dir_dot < -0.58:
		_wrong_way_timer += delta
	else:
		_wrong_way_timer = 0.0

	_wrong_way_label.visible = _wrong_way_timer > 1.4
	if _wrong_way_label.visible:
		_wrong_way_label.modulate.a = 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.008))


func _update_gameplay_hud() -> void:
	speed_label.text = "%03d" % int(round(car.speed_kmh))
	gear_label.text = "M%s" % car.gear_text
	nitro_bar.value = car.nitro
	turbo_label.visible = car.nitro_active

	# Health bar visual & color feedback
	var hp_i: int = int(round(car.health))
	_health_bar.value = car.health
	_health_text.text = "INTEGRIDAD: %d%%" % hp_i
	var hp_bucket: int = 2 if hp_i > 60 else (1 if hp_i > 30 else 0)
	if hp_bucket != _hud_last_hp_bucket:
		_hud_last_hp_bucket = hp_bucket
		var fill_st := _health_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill_st:
			if hp_bucket == 2:
				fill_st.bg_color = Color(0.22, 0.90, 0.48, 1.0)
			elif hp_bucket == 1:
				fill_st.bg_color = Color(1.0, 0.68, 0.16, 1.0)
			else:
				fill_st.bg_color = Color(1.0, 0.22, 0.18, 1.0)

	# Live Circular Radar Minimap update
	if _radar_map and _radar_map.visible and car:
		var cp_pos: Vector3 = _checkpoints[_next_cp] if _next_cp < _checkpoints.size() else Vector3.ZERO
		_radar_map.update_car_state(car.global_position, car.global_transform.basis.z, cp_pos, _next_cp < _checkpoints.size())

	# Mobile Top-Center Telemetry update
	if _mobile_speed_bar and _mobile_speed_bar.visible:
		_mob_lap_lbl.text = "%d/%d" % [_current_lap, _total_laps]
		_mob_gear_lbl.text = "M%s" % car.gear_text
		_mob_spd_lbl.text = "%03d" % int(round(car.speed_kmh))
		_mob_nitro_bar.value = car.nitro
		_mob_cp_lbl.text = "CP %d/%d" % [_next_cp, max(_checkpoints.size(), 1)]
		_mob_time_lbl.text = _fmt_time(_time_remaining if _mode == GameMode.TIME_ATTACK else _total_race_time)

	# Top Race Bar
	lap_label.text = "VUELTA %d/%d  (CP %d/%d)" % [_current_lap, _total_laps, _next_cp, max(_checkpoints.size(), 1)]
	if _mode == GameMode.TIME_ATTACK:
		time_label.text = "⏱ RESTANTE %s" % _fmt_time(_time_remaining)
		var red_flag: int = 1 if _time_remaining < 10.0 else 0
		if _hud_last_time_red != red_flag:
			_hud_last_time_red = red_flag
			time_label.add_theme_color_override("font_color", Color(1.0, 0.28, 0.20, 1.0) if red_flag == 1 else Color(0.35, 1.0, 0.62, 1.0))
	else:
		time_label.text = "TIEMPO %s" % _fmt_time(_total_race_time)
		if _hud_last_time_red != 2:
			_hud_last_time_red = 2
			time_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	best_label.text = "MEJOR %s" % ("--:--.--" if _best_lap > 9000.0 else _fmt_time(_best_lap))
	drift_total_label.text = "DRIFT %d PTS" % car.total_drift_score

	if car.current_drift_pts >= 20.0:
		drift_popup.visible = true
		drift_popup.text = "DRIFT  +%d  (%.0f°)" % [int(car.current_drift_pts), car.drift_angle_deg]
	else:
		drift_popup.visible = false

	# Live 4-wheel surface & grip analytics
	if car.dominant_surface != _hud_last_surf:
		_hud_last_surf = car.dominant_surface
		var surf_es: String = "ASFALTO (AGARRE ALTO)"
		var surf_col := Color(0.28, 0.82, 1.0, 1.0)
		if car.dominant_surface == "GRAVEL":
			surf_es = "GRAVA / ATAJO (POLVO)"
			surf_col = Color(1.0, 0.72, 0.22, 1.0)
		elif car.dominant_surface == "DIRT":
			surf_es = "TIERRA OFF-ROAD (BAJO AGARRE)"
			surf_col = Color(1.0, 0.35, 0.25, 1.0)
		surf_badge.text = "TERRENO: %s" % surf_es
		surf_badge.add_theme_color_override("font_color", surf_col)
	drift_angle_lbl.text = "Derrape: %.1f° | Nitro: %d%% | Imp:%d Roc:%d (%d%%)" % [
		car.drift_angle_deg,
		int(car.nitro),
		int(car.get("impact_count")),
		int(car.get("scrape_count")),
		int(round(float(car.get("total_damage_taken")))),
	]

	for wname in ["FL", "FR", "RL", "RR"]:
		var lbl: Label = wheel_boxes[wname]
		var info: Dictionary = car.tire_telemetry.get(wname, {})
		var s: String = str(info.get("surface", "ASPHALT"))
		var grip_pct: int = int(round(float(info.get("grip", 1.0)) * 100.0))
		var skidding: bool = bool(info.get("skidding", false))
		var short_s: String = "ASF" if s == "ASPHALT" else ("GRV" if s == "GRAVEL" else "TIE")
		lbl.text = "%s: %s\n%d%%" % [wname, short_s, grip_pct]
		var col_bucket: int = 2 if (s == "DIRT" or grip_pct < 45) else (1 if (s == "GRAVEL" or skidding) else 0)
		if int(_hud_last_wheel_cols.get(wname, -1)) != col_bucket:
			_hud_last_wheel_cols[wname] = col_bucket
			if col_bucket == 2:
				lbl.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28, 1.0))
			elif col_bucket == 1:
				lbl.add_theme_color_override("font_color", Color(1.0, 0.76, 0.24, 1.0))
			else:
				lbl.add_theme_color_override("font_color", Color(0.32, 0.94, 0.65, 1.0))


func _update_checkpoints() -> void:
	if _checkpoints.size() < 4:
		return
	var pos: Vector3 = car.global_position
	var pos_xz := Vector2(pos.x, pos.z)
	var cp_pos: Vector3 = _checkpoints[_next_cp]
	var cp_xz := Vector2(cp_pos.x, cp_pos.z)
	# Wide 44m horizontal gate matches our 20m wide track + gravel shoulders + off-road curves cleanly!
	var hit_next: bool = pos_xz.distance_to(cp_xz) < 44.0
	var after_idx: int = (_next_cp + 1) % _checkpoints.size()
	var after_xz := Vector2(_checkpoints[after_idx].x, _checkpoints[after_idx].z)
	var hit_after: bool = (_next_cp != 0) and (pos_xz.distance_to(after_xz) < 40.0)

	# Handle shortcut bypasses across 1..3 skipped checkpoints cleanly on any circuit!
	var sc_entry_cp: int = int(_track_info.get("shortcut_entry_cp", 5))
	var sc_exit_cp: int = int(_track_info.get("shortcut_exit_cp", 6))
	var hit_shortcut_skip: bool = false
	if sc_exit_cp < _checkpoints.size() and _next_cp >= sc_entry_cp and _next_cp < sc_exit_cp:
		if pos_xz.distance_to(Vector2(_checkpoints[sc_exit_cp].x, _checkpoints[sc_exit_cp].z)) < 46.0:
			hit_shortcut_skip = true

	if hit_next or hit_shortcut_skip or hit_after:
		if hit_shortcut_skip:
			_last_cp_idx = sc_exit_cp
			_next_cp = (sc_exit_cp + 1) % _checkpoints.size()
			if _mode == GameMode.TIME_ATTACK:
				_time_remaining += 14.0
				_show_banner("⚡ ¡ATAJO DE TIERRA! +14.0 s", Color(0.18, 0.95, 1.0, 1.0), 1.8)
			else:
				_show_banner("⚡ ¡ATAJO SUPERADO!", Color(0.18, 0.95, 1.0, 1.0), 1.5)
			car.play_countdown_beep(780.0, 0.14)
		elif hit_after:
			_last_cp_idx = after_idx
			_next_cp = (after_idx + 1) % _checkpoints.size()
		elif _next_cp == 0:
			# Crossed Start/Finish line after full valid lap!
			_last_cp_idx = 0
			if _lap_time > 12.0:
				_best_lap = minf(_best_lap, _lap_time)
				_lap_time = 0.0
				_respawn_nitro_pickups()
				if _current_lap >= _total_laps:
					_finish_race(true)
					return
				_current_lap += 1
				if _mode == GameMode.TIME_ATTACK:
					_time_remaining += 12.0
				if _current_lap == _total_laps:
					_show_banner("🔥 ¡ÚLTIMA VUELTA! (3/3) 🔥", Color(1.0, 0.42, 0.12, 1.0), 2.5)
					car.play_countdown_beep(880.0, 0.25)
				else:
					_show_banner("VUELTA %d / %d" % [_current_lap, _total_laps], Color(0.28, 0.88, 1.0, 1.0), 2.0)
					car.play_countdown_beep(700.0, 0.18)
			_next_cp = 1
		else:
			_last_cp_idx = _next_cp
			_next_cp = (_next_cp + 1) % _checkpoints.size()
			if _mode == GameMode.TIME_ATTACK:
				_time_remaining += 8.0
				_show_banner("+8.0 s CHECKPOINT", Color(0.32, 0.95, 0.58, 1.0), 1.1)
				car.play_countdown_beep(660.0, 0.10)


func _fmt_time(sec: float) -> String:
	var mins: int = int(sec / 60.0)
	var rem: float = fmod(sec, 60.0)
	return "%02d:%05.2f" % [mins, rem]
