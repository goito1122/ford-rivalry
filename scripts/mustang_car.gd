extends VehicleBody3D

signal impact_occurred(severity: String, damage: float, impact_kmh: float)
signal wrecked()
signal stunt_landed(air_time: float, bonus_pts: int, nitro_gain: float)

@export var max_engine_force: float = 3800.0
@export var max_reverse_force: float = 2600.0
@export var max_brake_force: float = 82.0
@export var base_max_speed_kmh: float = 205.0
@export var nitro_max_speed_kmh: float = 260.0
@export var max_steer_low_speed: float = 0.38
@export var max_steer_high_speed: float = 0.135
@export var steer_speed: float = 4.2
@export var steer_return_speed: float = 7.8

@onready var wheel_fl: VehicleWheel3D = $Wheel_FL
@onready var wheel_fr: VehicleWheel3D = $Wheel_FR
@onready var wheel_rl: VehicleWheel3D = $Wheel_RL
@onready var wheel_rr: VehicleWheel3D = $Wheel_RR
@onready var cam_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera3D

var _wheels: Array[VehicleWheel3D] = []
var _wheel_names: Array[String] = ["FL", "FR", "RL", "RR"]
var _wheel_particles: Array[CPUParticles3D] = []
var _nitro_flames: Array[MeshInstance3D] = []
var _spark_particles: CPUParticles3D
var _damage_smoke: CPUParticles3D

var _spawn_transform: Transform3D
var _cam_mode: int = 0  # 0 = 3ra Persona Dinámica, 1 = 3ra Persona Lejana, 2 = Capó
var _cam_base_dist: float = 6.15
var _cam_base_height: float = 2.30
var _offroad_drag_mult: float = 1.0
var _smooth_cam_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
var _smooth_cam_pos: Vector3 = Vector3(0.0, 2.5, -6.2)
var _c_was_pressed: bool = false
var _r_was_pressed: bool = false
var _current_steer: float = 0.0
var _shake_time: float = 0.0
var _impact_shake: float = 0.0
var _prev_velocity: Vector3 = Vector3.ZERO
var _impact_cooldown: float = 0.0
var _upside_down_timer: float = 0.0

# Public live telemetry read by HUD (world_loader.gd)
var controls_enabled: bool = false
var rev_on_grid: float = 0.0
var speed_kmh: float = 0.0
var max_speed_reached: float = 0.0
var rpm_ratio: float = 0.12
var gear_text: String = "N"
var nitro: float = 100.0
var nitro_active: bool = false
var health: float = 100.0
var is_wrecked: bool = false
var crash_count: int = 0
var drift_angle_deg: float = 0.0
var is_drifting: bool = false
var current_drift_pts: float = 0.0
var total_drift_score: int = 0
var dominant_surface: String = "ASPHALT"
var tire_telemetry: Dictionary = {}

# Mobile touch input overrides (merged cleanly with keyboard in _physics_process)
var touch_throttle: float = 0.0
var touch_steer: float = 0.0
var touch_handbrake: bool = false
var touch_nitro: bool = false

# Lightweight procedural V8, tire, crash & countdown audio
var _audio_player: AudioStreamPlayer
var _audio_playback: AudioStreamGeneratorPlayback
var _audio_phase: float = 0.0
var _audio_phase2: float = 0.0
var _audio_noise_state: int = 1234567
var _beep_freq: float = 0.0
var _beep_timer: float = 0.0
var _beep_phase: float = 0.0
var _crash_timer: float = 0.0
var _crash_gain: float = 0.0
var _launch_boost_timer: float = 0.0
var _wheel_p_state: Array[int] = [-1, -1, -1, -1]
var _air_time: float = 0.0
var _ramp_launch_grace: float = 0.0
var _launched_off_ramp: bool = false
var _boost_pad_timer: float = 0.0
var _smooth_cam_y: float = 2.30


func _ready() -> void:
	_spawn_transform = global_transform
	contact_monitor = true
	max_contacts_reported = 6
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.46, 0.14)
	cam_rig.top_level = true
	camera.top_level = true
	_snap_camera_behind_car()
	_wheels = [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
	for wname in _wheel_names:
		tire_telemetry[wname] = {
			"surface": "ASPHALT",
			"grip": 1.0,
			"contact": true,
			"skidding": false,
		}
	_setup_wheel_particles()
	_setup_crash_effects()
	_setup_nitro_flames()
	_setup_procedural_audio()
	_apply_garage_upgrades_and_paint()
	_apply_camera_offset()


func _apply_garage_upgrades_and_paint() -> void:
	if not has_node("/root/GameState"):
		return
	var gs := get_node("/root/GameState")
	var vid: String = gs.selected_vehicle_id
	var vinfo: Dictionary = VehiclesDB.VEHICLES.get(vid, VehiclesDB.VEHICLES["mustang_dark_horse"])
	var phys: Dictionary = vinfo["phys"]
	var u: Dictionary = gs.get_vehicle_upgrades(vid)
	var spd_lv: int = int(u.get("speed", 0))
	var acc_lv: int = int(u.get("accel", 0))
	var hnd_lv: int = int(u.get("handling", 0))
	var nit_lv: int = int(u.get("nitro", 0))

	# Always instantiate selected vehicle chassis & 4 wheels (preloaded from Garage or fallback load)
	var pre: Dictionary = gs.preloaded_race_assets if gs and "preloaded_race_assets" in gs else {}
	var old_ch := get_node_or_null("ChassisMesh")
	if old_ch:
		old_ch.name = "OldChassis"
		old_ch.queue_free()
	var new_ch_scene := (pre.get("chassis_scene") as PackedScene) if pre.has("chassis_scene") else (load(str(vinfo["chassis_glb"])) as PackedScene)
	if new_ch_scene:
		var new_ch := new_ch_scene.instantiate()
		new_ch.name = "ChassisMesh"
		add_child(new_ch)

	var wl_scene := (pre.get("wheel_l_scene") as PackedScene) if pre.has("wheel_l_scene") else (load(str(vinfo["wheel_l_glb"])) as PackedScene)
	var wr_scene := (pre.get("wheel_r_scene") as PackedScene) if pre.has("wheel_r_scene") else (load(str(vinfo["wheel_r_glb"])) as PackedScene)
	for i in range(4):
		var w: VehicleWheel3D = _wheels[i]
		var old_wm := w.get_node_or_null("WheelMesh")
		if old_wm:
			old_wm.name = "OldWM"
			old_wm.queue_free()
		var wsc: PackedScene = wl_scene if (i == 0 or i == 2) else wr_scene
		if wsc:
			var wm := wsc.instantiate()
			wm.name = "WheelMesh"
			w.add_child(wm)

	# Apply exact per-vehicle wheel geometry, suspension, collision box & Nitro exhaust positions
	mass = float(phys["mass"])
	_offroad_drag_mult = float(phys["offroad_drag_mult"])
	_cam_base_dist = float(phys["cam_dist"])
	_cam_base_height = float(phys["cam_height"])

	var wxf: float = float(phys["wheel_x_f"])
	var wxr: float = float(phys["wheel_x_r"])
	var wy: float = float(phys["wheel_y"])
	var wzf: float = float(phys["wheel_z_f"])
	var wzr: float = float(phys["wheel_z_r"])
	var w_positions: Array[Vector3] = [
		Vector3(-wxf, wy, wzf), Vector3(wxf, wy, wzf),
		Vector3(-wxr, wy, wzr), Vector3(wxr, wy, wzr),
	]
	for i in range(4):
		var w: VehicleWheel3D = _wheels[i]
		w.position = w_positions[i]
		w.wheel_radius = float(phys["wheel_radius"])
		w.wheel_rest_length = float(phys["rest_length"])
		w.suspension_travel = float(phys["travel"])
		w.suspension_stiffness = 62.0 if vid == "ford_raptor" else 58.0
		w.suspension_max_force = 26000.0 if vid == "ford_raptor" else 21000.0
		w.damping_compression = 5.6
		w.damping_relaxation = 7.6

	var col_node := get_node_or_null("ChassisCollision") as CollisionShape3D
	if col_node and col_node.shape is BoxShape3D:
		var bs := col_node.shape.duplicate() as BoxShape3D
		bs.size = phys["col_size"]
		col_node.shape = bs
		col_node.position.y = float(phys["col_y"])

	if _nitro_flames.size() == 2:
		var fx: float = float(phys["flame_x"])
		var fy: float = float(phys["flame_y"])
		var fz: float = float(phys["flame_z"])
		_nitro_flames[0].position = Vector3(-fx, fy, fz)
		_nitro_flames[1].position = Vector3(fx, fy, fz)

	# Apply garage upgrades on top of vehicle base specs!
	base_max_speed_kmh = float(phys["base_speed"]) + spd_lv * 10.0
	nitro_max_speed_kmh = float(phys["nitro_speed"]) + spd_lv * 10.0 + nit_lv * 6.0
	max_engine_force = float(phys["engine_force"]) * (1.0 + acc_lv * 0.08)
	steer_speed = 5.4 + hnd_lv * 0.35
	steer_return_speed = 10.5 + hnd_lv * 0.45

	# Apply chosen custom paint color to the active 3D vehicle chassis!
	var paint_col: Color = gs.get_vehicle_paint_color(vid)
	var chassis := get_node_or_null("ChassisMesh")
	if chassis:
		_recolor_body_paint(chassis, paint_col)
	_snap_camera_behind_car()


func _recolor_body_paint(node: Node, col: Color) -> void:
	if node is MeshInstance3D and node.mesh:
		for s in range(node.mesh.get_surface_count()):
			var mat: Material = node.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and mat.resource_name.find("Pintura_Azul") != -1:
				var mdup := mat.duplicate() as StandardMaterial3D
				if mdup.albedo_texture != null:
					# Preserve full-body textured UV details (grille/lights/logo) with clean tint
					var is_white: bool = col.r > 0.80 and col.g > 0.80 and col.b > 0.80
					mdup.albedo_color = Color(1.0, 1.0, 1.0, 1.0) if is_white else Color(1.0, 1.0, 1.0, 1.0).lerp(col, 0.55)
				else:
					mdup.albedo_color = col
				node.set_surface_override_material(s, mdup)
	for child in node.get_children():
		_recolor_body_paint(child, col)


func _setup_wheel_particles() -> void:
	for i in range(4):
		var p := CPUParticles3D.new()
		p.amount = 8
		p.lifetime = 0.45
		p.emitting = false
		p.local_coords = false
		p.direction = Vector3(0.0, 0.85, -0.5)
		p.spread = 32.0
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 3.2
		p.gravity = Vector3(0.0, 0.4, 0.0)
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.9
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_color = Color(0.86, 0.86, 0.88, 0.42)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.42, 0.42)
		qm.material = mat
		p.mesh = qm
		p.position = Vector3(0.0, -0.26, 0.0)
		_wheels[i].add_child(p)
		_wheel_particles.append(p)


func _setup_crash_effects() -> void:
	# Bright orange metallic collision sparks (GT 610 lightweight count)
	_spark_particles = CPUParticles3D.new()
	_spark_particles.amount = 16
	_spark_particles.lifetime = 0.42
	_spark_particles.one_shot = true
	_spark_particles.explosiveness = 0.88
	_spark_particles.emitting = false
	_spark_particles.local_coords = false
	_spark_particles.direction = Vector3(0.0, 0.7, -0.3)
	_spark_particles.spread = 75.0
	_spark_particles.initial_velocity_min = 6.0
	_spark_particles.initial_velocity_max = 15.0
	_spark_particles.gravity = Vector3(0.0, -14.0, 0.0)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp_mat.albedo_color = Color(1.0, 0.72, 0.16, 1.0)
	sp_mat.emission_enabled = true
	sp_mat.emission = Color(1.0, 0.58, 0.08, 1.0)
	sp_mat.emission_energy_multiplier = 3.2
	var sp_q := QuadMesh.new()
	sp_q.size = Vector2(0.18, 0.18)
	sp_q.material = sp_mat
	_spark_particles.mesh = sp_q
	_spark_particles.position = Vector3(0.0, 0.65, 1.8)
	add_child(_spark_particles)

	# Dark hood engine smoke when heavily damaged (< 35% HP) or wrecked
	_damage_smoke = CPUParticles3D.new()
	_damage_smoke.amount = 18
	_damage_smoke.lifetime = 0.95
	_damage_smoke.emitting = false
	_damage_smoke.local_coords = false
	_damage_smoke.direction = Vector3(0.0, 1.0, -0.2)
	_damage_smoke.spread = 28.0
	_damage_smoke.initial_velocity_min = 1.4
	_damage_smoke.initial_velocity_max = 3.0
	_damage_smoke.gravity = Vector3(0.0, 1.6, 0.0)
	_damage_smoke.scale_amount_min = 0.7
	_damage_smoke.scale_amount_max = 2.2
	var sm_mat := StandardMaterial3D.new()
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm_mat.albedo_color = Color(0.12, 0.12, 0.14, 0.62)
	var sm_q := QuadMesh.new()
	sm_q.size = Vector2(0.55, 0.55)
	sm_q.material = sm_mat
	_damage_smoke.mesh = sm_q
	_damage_smoke.position = Vector3(0.0, 1.05, 1.45)
	add_child(_damage_smoke)


func _setup_nitro_flames() -> void:
	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.01
	flame_mesh.bottom_radius = 0.11
	flame_mesh.height = 0.85
	flame_mesh.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.15, 0.82, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(0.05, 0.72, 1.0, 1.0)
	mat.emission_energy_multiplier = 3.5
	flame_mesh.material = mat
	for x_off in [-0.58, 0.58]:
		var mi := MeshInstance3D.new()
		mi.mesh = flame_mesh
		mi.position = Vector3(x_off, 0.36, -2.62)
		mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		mi.visible = false
		add_child(mi)
		_nitro_flames.append(mi)


func _setup_procedural_audio() -> void:
	_audio_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 11025.0
	gen.buffer_length = 0.10
	_audio_player.stream = gen
	_audio_player.volume_db = -15.0
	# Force STREAM playback type on WebGL2 so AudioStreamGenerator never tries Sample mode!
	_audio_player.set("playback_type", AudioServer.PLAYBACK_TYPE_STREAM)
	add_child(_audio_player)
	_audio_player.play()
	_audio_playback = _audio_player.get_stream_playback() as AudioStreamGeneratorPlayback


func play_countdown_beep(freq_hz: float, duration: float = 0.18) -> void:
	_beep_freq = freq_hz
	_beep_timer = duration
	_beep_phase = 0.0


func reset_for_new_race() -> void:
	health = 100.0
	nitro = 100.0
	is_wrecked = false
	crash_count = 0
	max_speed_reached = 0.0
	total_drift_score = 0
	current_drift_pts = 0.0
	_impact_cooldown = 0.5
	_upside_down_timer = 0.0
	_damage_smoke.emitting = false
	_respawn_to_transform(_spawn_transform)


func respawn_at_checkpoint(cp_pos: Vector3, look_target: Vector3, full_repair: bool = true) -> void:
	if full_repair:
		health = 100.0
		_damage_smoke.emitting = false
	is_wrecked = false
	_upside_down_timer = 0.0
	_impact_cooldown = 0.8
	var flat_dir := Vector3(look_target.x - cp_pos.x, 0.0, look_target.z - cp_pos.z)
	if flat_dir.length() < 0.1:
		flat_dir = Vector3(0.0, 0.0, 1.0)
	flat_dir = flat_dir.normalized()
	# VehicleBody3D faces +Z, so Basis.looking_at(-flat_dir) aligns +Z with flat_dir!
	var b := Basis.looking_at(-flat_dir, Vector3.UP)
	var xf := Transform3D(b, cp_pos + Vector3(0.0, 0.85, 0.0))
	_respawn_to_transform(xf)


func trigger_race_launch() -> void:
	# Clean normal standing start from 0 km/h (no automatic Nitro or sudden impulse!)
	controls_enabled = true
	is_wrecked = false
	_launch_boost_timer = 0.0
	_boost_pad_timer = 0.0
	_ramp_launch_grace = 0.0
	_launched_off_ramp = false
	_air_time = 0.0
	nitro_active = false
	brake = 0.0


func apply_boost_pad(impulse_kmh: float = 34.0, nitro_gain: float = 25.0, duration: float = 1.35) -> void:
	nitro = minf(100.0, nitro + nitro_gain)
	_boost_pad_timer = maxf(_boost_pad_timer, duration)
	var fwd: Vector3 = global_transform.basis.z.normalized()
	var add_ms: float = impulse_kmh / 3.6
	linear_velocity += Vector3(fwd.x, 0.0, fwd.z).normalized() * add_ms
	_impact_shake = maxf(_impact_shake, 0.16)


func add_nitro_pickup(amount: float = 30.0) -> void:
	nitro = minf(100.0, nitro + amount)


func _physics_process(delta: float) -> void:
	if _beep_timer > 0.0:
		_beep_timer = maxf(0.0, _beep_timer - delta)
	if _crash_timer > 0.0:
		_crash_timer = maxf(0.0, _crash_timer - delta)
	if _launch_boost_timer > 0.0:
		_launch_boost_timer = maxf(0.0, _launch_boost_timer - delta)
	if _ramp_launch_grace > 0.0:
		_ramp_launch_grace = maxf(0.0, _ramp_launch_grace - delta)
	if _boost_pad_timer > 0.0:
		_boost_pad_timer = maxf(0.0, _boost_pad_timer - delta)
	if _impact_cooldown > 0.0:
		_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	if _impact_shake > 0.0:
		_impact_shake = maxf(0.0, _impact_shake - delta * 2.4)

	# Locked on starting grid or post-race / wrecked state
	if not controls_enabled or is_wrecked:
		var rev_in: float = 0.0
		if not is_wrecked and (Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) or touch_throttle > 0.1):
			rev_in = 1.0
		rev_on_grid = move_toward(rev_on_grid, rev_in, delta * 3.5)
		engine_force = 0.0
		brake = 140.0 if not is_wrecked else 55.0
		steering = 0.0
		speed_kmh = linear_velocity.length() * 3.6
		gear_text = "1" if not is_wrecked else "X"
		rpm_ratio = clampf(0.18 + rev_on_grid * 0.72 + sin(_shake_time * 18.0) * 0.04, 0.14, 0.96) if not is_wrecked else 0.08
		_shake_time += delta
		for fl in _nitro_flames:
			fl.visible = (not is_wrecked) and (rev_on_grid > 0.65)
			if fl.visible:
				fl.scale = Vector3(0.75, 0.45 + 0.25 * sin(_shake_time * 60.0), 0.75)
		_prev_velocity = linear_velocity
		_update_camera(delta, 0.0)
		_fill_engine_audio()
		return

	var throttle_in: float = touch_throttle
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		throttle_in += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		throttle_in -= 1.0
	throttle_in = clampf(throttle_in, -1.0, 1.0)

	var steer_in: float = touch_steer
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		steer_in += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		steer_in -= 1.0
	steer_in = clampf(steer_in, -1.0, 1.0)

	var handbrake: bool = Input.is_physical_key_pressed(KEY_SPACE) or touch_handbrake
	var nitro_key: bool = Input.is_physical_key_pressed(KEY_SHIFT) or touch_nitro
	if nitro_key and throttle_in >= 0.0 and nitro > 1.5:
		throttle_in = maxf(throttle_in, 1.0)
	var wants_nitro: bool = nitro_key and throttle_in > 0.0

	var r_pressed: bool = Input.is_physical_key_pressed(KEY_R)
	if r_pressed and not _r_was_pressed:
		# Soft manual reset triggers signal so world_loader puts us on last checkpoint
		_r_was_pressed = true
		impact_occurred.emit("MANUAL_RESET", 0.0, 0.0)
		return
	_r_was_pressed = r_pressed

	var c_pressed: bool = Input.is_physical_key_pressed(KEY_C)
	if c_pressed and not _c_was_pressed:
		_cam_mode = (_cam_mode + 1) % 3
		_apply_camera_offset()
	_c_was_pressed = c_pressed

	# Collision / Impact Physics Detection!
	_check_collisions(delta)

	# Velocity & drift angle calculation
	var forward_dir: Vector3 = global_transform.basis.z.normalized()
	var right_dir: Vector3 = global_transform.basis.x.normalized()
	var forward_speed: float = linear_velocity.dot(forward_dir)
	var lateral_speed: float = linear_velocity.dot(right_dir)
	speed_kmh = absf(forward_speed) * 3.6
	if speed_kmh > max_speed_reached:
		max_speed_reached = speed_kmh

	if speed_kmh > 25.0:
		drift_angle_deg = rad_to_deg(atan2(absf(lateral_speed), maxf(absf(forward_speed), 0.1)))
	else:
		drift_angle_deg = 0.0

	var drift_engaged: bool = handbrake and speed_kmh > 26.0 and (absf(steer_in) > 0.05 or drift_angle_deg > 7.0)
	is_drifting = speed_kmh > 30.0 and (drift_angle_deg > 9.0 or drift_engaged) and _any_wheel_in_contact()

	# Surface-reactive 4-wheel dynamics + telemetry update!
	var surface_counts := {"ASPHALT": 0, "GRAVEL": 0, "DIRT": 0}
	var offroad_drag: float = 0.0
	var roughness_shake: float = 0.0
	var on_ramp: bool = false

	for i in range(4):
		var w: VehicleWheel3D = _wheels[i]
		var wname: String = _wheel_names[i]
		var in_contact: bool = w.is_in_contact()
		var surf: String = "ASPHALT"
		if in_contact:
			var body: Node3D = w.get_contact_body()
			if body and body.has_meta("surface"):
				surf = str(body.get_meta("surface"))
				if surf == "RAMP":
					on_ramp = true
					surf = "ASPHALT"
		if surface_counts.has(surf):
			surface_counts[surf] += 1

		var is_rear: bool = (i >= 2)
		var base_grip: float = 3.35 if not is_rear else 3.75
		if surf == "GRAVEL":
			base_grip = 2.30 if not is_rear else 2.50
			offroad_drag += 0.20
			roughness_shake += 0.28
		elif surf == "DIRT":
			base_grip = 1.78 if not is_rear else 1.92
			offroad_drag += 0.45
			roughness_shake += 0.58

		# Asphalt Nitro arcade drift: gentle rear slip (never extreme front>rear delta that causes violent spin-out!)
		if is_rear and drift_engaged:
			var over_angle: float = clampf((drift_angle_deg - 18.0) / 8.0, 0.0, 1.0)
			w.wheel_friction_slip = lerpf(2.55, base_grip * 1.05, over_angle)
			w.brake = 0.0 if throttle_in > 0.0 else max_brake_force * 0.16
		elif not is_rear and drift_engaged:
			w.wheel_friction_slip = base_grip * 0.90
			w.brake = 0.0
		elif handbrake and speed_kmh <= 26.0:
			w.wheel_friction_slip = base_grip * 0.75
			w.brake = max_brake_force * 0.85
		else:
			w.wheel_friction_slip = base_grip
			w.brake = 0.0

		var skid: float = clampf(w.get_skidinfo(), 0.0, 1.0) if in_contact else 0.0
		var skidding: bool = in_contact and (skid < 0.72 or (is_drifting and is_rear) or (handbrake and speed_kmh > 15.0))
		tire_telemetry[wname] = {
			"surface": surf,
			"grip": skid,
			"contact": in_contact,
			"skidding": skidding,
		}

		var p: CPUParticles3D = _wheel_particles[i]
		var p_state: int = 0
		if in_contact and speed_kmh > 18.0 and (surf == "GRAVEL" or surf == "DIRT"):
			p_state = 1 if surf == "GRAVEL" else 2
		elif skidding and speed_kmh > 25.0:
			p_state = 3
		if p_state != _wheel_p_state[i]:
			_wheel_p_state[i] = p_state
			if p_state > 0:
				var qm := p.mesh as QuadMesh
				var mat := qm.material as StandardMaterial3D
				if p_state == 1:
					mat.albedo_color = Color(0.72, 0.52, 0.34, 0.45)
				elif p_state == 2:
					mat.albedo_color = Color(0.56, 0.36, 0.22, 0.52)
				else:
					mat.albedo_color = Color(0.88, 0.89, 0.92, 0.42)
				p.emitting = true
			else:
				p.emitting = false

	if surface_counts["DIRT"] >= 2:
		dominant_surface = "DIRT"
	elif surface_counts["GRAVEL"] >= 2:
		dominant_surface = "GRAVEL"
	else:
		dominant_surface = "ASPHALT"

	# Drift score & Nitro recharge/consumption
	if is_drifting:
		var pts_rate: float = (speed_kmh * 1.4 + drift_angle_deg * 5.0) * delta
		current_drift_pts += pts_rate
		nitro = minf(100.0, nitro + 22.0 * delta)
	else:
		if current_drift_pts >= 25.0:
			total_drift_score += int(round(current_drift_pts))
		current_drift_pts = 0.0
		if dominant_surface == "GRAVEL" and speed_kmh > 70.0:
			nitro = minf(100.0, nitro + 12.0 * delta)
		elif speed_kmh > 130.0 and not wants_nitro:
			nitro = minf(100.0, nitro + 4.5 * delta)

	if wants_nitro and nitro > 1.5:
		nitro_active = true
		nitro = maxf(0.0, nitro - 24.0 * delta)
	elif _boost_pad_timer > 0.0:
		nitro_active = true
	else:
		nitro_active = false

	if on_ramp:
		_ramp_launch_grace = 1.65
		_launched_off_ramp = true

	var speed_t: float = clampf(speed_kmh / 210.0, 0.0, 1.0)
	var max_steer: float = lerpf(max_steer_low_speed, max_steer_high_speed, pow(speed_t, 0.72))
	if drift_engaged:
		max_steer = maxf(max_steer, lerpf(0.36, 0.145, pow(speed_t, 0.72)))
	var is_counter_steer: bool = (steer_in * _current_steer) < -0.01
	var s_rate: float = (steer_speed * 1.45 if is_counter_steer else steer_speed) if absf(steer_in) > 0.01 else steer_return_speed
	_current_steer = move_toward(_current_steer, steer_in * max_steer, s_rate * delta)
	steering = _current_steer

	var top_spd: float = nitro_max_speed_kmh if nitro_active else base_max_speed_kmh
	if _boost_pad_timer > 0.0:
		top_spd += 28.0
	if dominant_surface == "DIRT":
		top_spd *= lerpf(1.0, 0.74, _offroad_drag_mult)
	elif dominant_surface == "GRAVEL":
		top_spd *= lerpf(1.0, 0.90, _offroad_drag_mult)

	var power_mult: float = 1.65 if nitro_active else 1.0
	var grounded: bool = _any_wheel_in_contact()

	if _boost_pad_timer > 0.0 and speed_kmh < top_spd:
		apply_central_force(forward_dir * (mass * 18.0))

	if on_ramp and throttle_in > 0.0 and speed_kmh > 55.0:
		# Smooth Asphalt Nitro ramp kick (~3.5-4.5m arc, controlled without orbit launches)
		apply_central_force(forward_dir * (mass * 4.0))
		if linear_velocity.y < forward_speed * 0.16:
			linear_velocity.y = lerpf(linear_velocity.y, forward_speed * 0.18, clampf(delta * 8.0, 0.0, 1.0))

	if throttle_in > 0.0:
		if forward_speed < -1.5:
			engine_force = 0.0
			brake = max_brake_force * 1.35
			if grounded:
				apply_central_force(forward_dir * mass * 16.0)
		elif speed_kmh < top_spd:
			engine_force = throttle_in * max_engine_force * power_mult
			brake = 0.0
			# Punchy Asphalt Nitro arcade launch & acceleration (~2.1s 0-100 km/h) + Nitro surge
			if grounded:
				var speed_falloff: float = clampf(1.0 - (speed_kmh / (top_spd * 1.08)), 0.22, 1.0)
				var low_end_boost: float = 1.25 if speed_kmh < 85.0 else 1.0
				var thrust_acc: float = (9.2 if not nitro_active else 20.5) * speed_falloff * low_end_boost
				if drift_engaged:
					thrust_acc *= 0.88
				apply_central_force(forward_dir * (mass * thrust_acc))
		else:
			engine_force = 0.0
			brake = 0.0
	elif throttle_in < 0.0:
		if forward_speed > 1.5:
			engine_force = 0.0
			brake = max_brake_force * 1.35
			if grounded:
				apply_central_force(-forward_dir * mass * 17.0)
		elif speed_kmh < 64.0:
			engine_force = throttle_in * max_reverse_force
			brake = 0.0
			if grounded:
				apply_central_force(-forward_dir * mass * 8.5)
		else:
			engine_force = 0.0
			brake = 0.0
	else:
		engine_force = 0.0
		brake = 2.5 if speed_kmh > 1.5 else 14.0

	# Smooth Velocity-Coupled Arcade Steering + Planted Downforce (zero twitchy snap, zero unintended floating!)
	if grounded and speed_kmh > 2.5:
		var dir_sign: float = 1.0 if forward_speed >= -0.5 else -1.0
		var spd_turn_scale: float = clampf(speed_kmh / 30.0, 0.25, 1.0)
		var target_yaw: float = 0.0
		if absf(steer_in) > 0.01:
			var base_yaw_rate: float = lerpf(1.75, 1.02, speed_t) if drift_engaged else lerpf(1.38, 0.76, speed_t)
			target_yaw = steer_in * dir_sign * base_yaw_rate * spd_turn_scale
			if drift_engaged and drift_angle_deg > 26.0:
				var excess: float = clampf((drift_angle_deg - 26.0) / 10.0, 0.0, 1.0)
				target_yaw = lerpf(target_yaw, 0.0, excess)

		var yaw_err: float = target_yaw - angular_velocity.y
		var yaw_gain: float = 4.6 if absf(steer_in) > 0.01 else 5.2
		if drift_engaged and drift_angle_deg > 26.0:
			yaw_gain = 7.5
		apply_torque(global_transform.basis.y * (yaw_err * mass * yaw_gain))

		# Continuous lateral grip & smooth velocity alignment toward nose (eliminates jerky snap on key release)
		var lat_damp: float = 2.15 if drift_engaged else (1.80 if dominant_surface == "DIRT" else (2.75 if dominant_surface == "GRAVEL" else 4.9))
		apply_central_force(-right_dir * (lateral_speed * mass * lat_damp * 0.45))
		if forward_speed > 3.0 and throttle_in >= 0.0 and absf(lateral_speed) > 0.5:
			var carve_mult: float = 0.62 if drift_engaged else 0.48
			apply_central_force(forward_dir * (minf(absf(lateral_speed), 14.0) * mass * carve_mult))

	if offroad_drag > 0.0 and speed_kmh > 16.0:
		apply_central_force(-linear_velocity.normalized() * (offroad_drag * _offroad_drag_mult * speed_kmh * 12.0))

	if grounded:
		if _air_time > 0.35 and (_launched_off_ramp or _ramp_launch_grace > 0.0):
			var stunt_pts: int = int(round(_air_time * 320.0 + speed_kmh * 0.8))
			var stunt_nitro: float = clampf(_air_time * 24.0, 14.0, 35.0)
			total_drift_score += stunt_pts
			nitro = minf(100.0, nitro + stunt_nitro)
			stunt_landed.emit(_air_time, stunt_pts, stunt_nitro)
		_air_time = 0.0
		if not on_ramp:
			_launched_off_ramp = false
		if speed_kmh > 25.0 and not on_ramp:
			apply_central_force(-Vector3.UP * (mass * (5.5 + speed_t * 15.0)))
	else:
		_air_time += delta
		if _launched_off_ramp or _ramp_launch_grace > 0.0:
			# Intentional ramp jump: controlled arcade flight + firm self-righting pitch/roll stabilization!
			apply_central_force(-Vector3.UP * (mass * 3.8))
			var pitch_err: float = clampf(-global_transform.basis.z.y + 0.04, -0.6, 0.6)
			var roll_err: float = clampf(global_transform.basis.x.y, -0.6, 0.6)
			apply_torque(right_dir * (pitch_err * mass * 5.5) - forward_dir * (roll_err * mass * 4.5))
		else:
			# Accidental bump/crest off regular road: pull firmly back onto asphalt immediately
			apply_central_force(-Vector3.UP * (mass * 14.5))

	_shake_time += delta
	for fl in _nitro_flames:
		fl.visible = nitro_active
		if nitro_active:
			var pulse: float = 0.85 + 0.35 * sin(_shake_time * 55.0)
			fl.scale = Vector3(1.0, pulse, 1.0)

	# Engine smoke when health is critically low
	_damage_smoke.emitting = (health < 38.0) or is_wrecked

	# Check valley lake drop or upside-down flip!
	if global_position.y < -9.5:
		_trigger_wreck(110.0)
	elif global_transform.basis.y.y < -0.25:
		_upside_down_timer += delta
		if _upside_down_timer > 1.2:
			_trigger_wreck(85.0)
	else:
		_upside_down_timer = 0.0

	# Gear & RPM ratio
	var gear_min: float = 0.0
	var gear_max: float = 48.0
	if forward_speed < -0.8:
		gear_text = "R"; gear_max = 60.0
	elif speed_kmh < 1.5:
		gear_text = "N"
	elif speed_kmh < 48.0:
		gear_text = "1"; gear_min = 0.0; gear_max = 48.0
	elif speed_kmh < 92.0:
		gear_text = "2"; gear_min = 42.0; gear_max = 92.0
	elif speed_kmh < 138.0:
		gear_text = "3"; gear_min = 84.0; gear_max = 138.0
	elif speed_kmh < 185.0:
		gear_text = "4"; gear_min = 128.0; gear_max = 185.0
	elif speed_kmh < 232.0:
		gear_text = "5"; gear_min = 175.0; gear_max = 232.0
	else:
		gear_text = "6"; gear_min = 220.0; gear_max = 295.0
	rpm_ratio = clampf((speed_kmh - gear_min) / maxf(gear_max - gear_min, 1.0), 0.14, 1.0)
	if nitro_active:
		rpm_ratio = clampf(rpm_ratio + 0.18, 0.25, 1.0)

	_prev_velocity = linear_velocity
	_update_camera(delta, roughness_shake)
	_fill_engine_audio()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	# 1) REAL CONTACT-NORMAL CRASH PHYSICS (smooth wall-slide, controlled rebound, ZERO underground tunneling!)
	var c_count: int = state.get_contact_count()
	if c_count > 0:
		var best_wall_normal := Vector3.ZERO
		var hit_wall_surf := false
		for i in range(c_count):
			var n: Vector3 = state.get_contact_local_normal(i)
			var obj := state.get_contact_collider_object(i)
			var is_wall_meta: bool = (obj is Node and obj.has_meta("surface") and str(obj.get_meta("surface")) == "WALL")
			# Treat any tagged WALL or steep vertical face (abs(n.y) < 0.45) as a side/frontal crash barrier!
			if is_wall_meta or absf(n.y) < 0.45:
				var nf := Vector3(n.x, 0.0, n.z)
				if nf.length() > 0.05:
					best_wall_normal += nf.normalized()
					hit_wall_surf = true

		if hit_wall_surf and best_wall_normal.length() > 0.05:
			var n_flat: Vector3 = best_wall_normal.normalized()
			var v_in: Vector3 = _prev_velocity
			var v_in_flat := Vector3(v_in.x, 0.0, v_in.z)
			# Perpendicular closing speed into the wall (km/h)
			var into_wall_ms: float = maxf(0.0, -v_in_flat.dot(n_flat))
			var into_wall_kmh: float = into_wall_ms * 3.6
			var total_kmh: float = v_in_flat.length() * 3.6

			# Decompose velocity into wall-tangent (forgiving arcade wall-slide) + controlled inward bounce
			var tangent_vel: Vector3 = v_in_flat - n_flat * v_in_flat.dot(n_flat)
			var keep_tangent: float = 0.95 if into_wall_kmh < 25.0 else (0.82 if into_wall_kmh < 65.0 else 0.48)
			var bounce_ms: float = clampf(into_wall_ms * 0.22, 0.9, 5.2)

			state.linear_velocity = Vector3(
				tangent_vel.x * keep_tangent + n_flat.x * bounce_ms,
				clampf(state.linear_velocity.y, -2.5, 2.2),
				tangent_vel.z * keep_tangent + n_flat.z * bounce_ms
			)
			# Gently nudge chassis out of wall contact so it can NEVER penetrate through thin guardrails!
			state.transform.origin += n_flat * 0.08
			# Clamp violent collision spin so the car stays planted and controllable on all 4 wheels!
			state.angular_velocity = Vector3(
				clampf(state.angular_velocity.x, -0.8, 0.8),
				clampf(state.angular_velocity.y, -1.8, 1.8),
				clampf(state.angular_velocity.z, -0.8, 0.8)
			)

			# Apply fair, realistic racing damage based on perpendicular wall impact speed
			if not is_wrecked and controls_enabled and _impact_cooldown <= 0.0 and (into_wall_kmh >= 20.0 or total_kmh >= 45.0):
				var eff_kmh: float = maxf(into_wall_kmh, total_kmh * 0.30)
				if eff_kmh >= 22.0:
					_apply_crash_damage(eff_kmh)

	# 2) GLOBAL VELOCITY & ARCADE YAW STABILITY CLAMPS (prevents unintended flying, spin-out snaps & physics explosions!)
	if state.linear_velocity.length() > 96.0:
		state.linear_velocity = state.linear_velocity.normalized() * 96.0
	var max_up_y: float = 8.4 if (_launched_off_ramp or _ramp_launch_grace > 0.0) else 1.8
	state.linear_velocity.y = clampf(state.linear_velocity.y, -22.0, max_up_y)
	var spd_t_yaw: float = clampf(speed_kmh / 210.0, 0.0, 1.0)
	var max_yaw: float = lerpf(1.90, 1.05, spd_t_yaw) if is_drifting else lerpf(1.48, 0.85, spd_t_yaw)
	state.angular_velocity.y = clampf(state.angular_velocity.y, -max_yaw, max_yaw)
	if is_drifting and drift_angle_deg > 26.0:
		state.angular_velocity.y *= 0.86
	if not _launched_off_ramp and _ramp_launch_grace <= 0.0:
		state.angular_velocity.x = clampf(state.angular_velocity.x * 0.90, -1.2, 1.2)
		state.angular_velocity.z = clampf(state.angular_velocity.z * 0.90, -1.2, 1.2)
	else:
		state.angular_velocity.x = clampf(state.angular_velocity.x * 0.92, -1.1, 1.1)
		state.angular_velocity.z = clampf(state.angular_velocity.z * 0.92, -1.1, 1.1)

	# 3) PER-FRAME ANTI-FLOOR-TUNNEL RAYCAST GUARD (only triggers on deep penetration, never bounces suspension!)
	var space := get_world_3d().direct_space_state
	if space:
		var pos: Vector3 = state.transform.origin
		# Start at +2.2m (inside tunnel clearance!) so it always hits road/terrain right beneath the car
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 2.2, 0.0), pos - Vector3(0.0, 4.5, 0.0))
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var ground_y: float = (hit["position"] as Vector3).y
			var hit_col = hit.get("collider")
			# Only snap upward against actual ground/track surfaces (never tunnel roof overhead!)
			var is_ground: bool = true
			if hit_col is Node and hit_col.has_meta("surface") and str(hit_col.get_meta("surface")) == "WALL":
				is_ground = false
			if is_ground and pos.y < ground_y - 0.36:
				state.transform.origin.y = ground_y + 0.04
				if state.linear_velocity.y < 0.0:
					state.linear_velocity.y = 0.0


func _check_collisions(_delta: float) -> void:
	# Handled cleanly with exact contact normals inside _integrate_forces()!
	pass


func _apply_crash_damage(impact_kmh: float) -> void:
	_impact_cooldown = 0.55
	crash_count += 1
	_spark_particles.restart()
	_spark_particles.emitting = true

	if impact_kmh >= 112.0:
		_trigger_wreck(impact_kmh)
	elif impact_kmh >= 48.0:
		var dmg: float = clampf((impact_kmh - 24.0) * 0.45, 16.0, 34.0)
		health = maxf(0.0, health - dmg)
		nitro = maxf(0.0, nitro - 14.0)
		_impact_shake = 0.72
		_crash_timer = 0.30
		_crash_gain = 0.58
		if health <= 0.0:
			_trigger_wreck(impact_kmh)
		else:
			impact_occurred.emit("HEAVY", dmg, impact_kmh)
	else:
		var dmg: float = clampf(impact_kmh * 0.24, 4.0, 12.0)
		health = maxf(0.0, health - dmg)
		_impact_shake = 0.32
		_crash_timer = 0.16
		_crash_gain = 0.32
		if health <= 0.0:
			_trigger_wreck(impact_kmh)
		else:
			impact_occurred.emit("LIGHT", dmg, impact_kmh)


func _trigger_wreck(impact_kmh: float) -> void:
	if is_wrecked:
		return
	is_wrecked = true
	health = 0.0
	nitro_active = false
	_impact_shake = 1.25
	_crash_timer = 0.55
	_crash_gain = 0.85
	_spark_particles.restart()
	_spark_particles.emitting = true
	_damage_smoke.emitting = true
	impact_occurred.emit("WRECKED", 100.0, impact_kmh)
	wrecked.emit()


func _any_wheel_in_contact() -> bool:
	for w in _wheels:
		if w.is_in_contact():
			return true
	return false


func _apply_camera_offset() -> void:
	# Handled dynamically by _update_camera() using true 3rd-person look_at()
	pass


func _snap_camera_behind_car() -> void:
	var fwd := Vector3(global_transform.basis.z.x, 0.0, global_transform.basis.z.z)
	if fwd.length() < 0.01:
		fwd = Vector3(0.0, 0.0, 1.0)
	_smooth_cam_dir = fwd.normalized()
	_smooth_cam_y = global_position.y
	_smooth_cam_pos = global_position - _smooth_cam_dir * 6.2 + Vector3(0.0, 2.35, 0.0)
	camera.global_position = _smooth_cam_pos
	camera.look_at(global_position + _smooth_cam_dir * 5.0 + Vector3(0.0, 1.1, 0.0), Vector3.UP)


func _update_camera(delta: float, roughness_shake: float) -> void:
	var base_fov: float = 65.0 + clampf(speed_kmh / 210.0, 0.0, 1.0) * 11.0
	var target_fov: float = base_fov + (7.5 if nitro_active else 0.0)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 6.5, 0.0, 1.0))

	var shake_amp: float = _impact_shake * 0.18
	if speed_kmh > 22.0:
		shake_amp += roughness_shake * clampf(speed_kmh / 130.0, 0.0, 1.0) * 0.025
	if nitro_active:
		shake_amp += 0.014
	var shake_vec := Vector3(
		sin(_shake_time * 52.0) * shake_amp,
		cos(_shake_time * 66.0) * shake_amp * 0.75,
		0.0
	)

	var fwd_flat := Vector3(global_transform.basis.z.x, 0.0, global_transform.basis.z.z)
	if fwd_flat.length() < 0.01:
		fwd_flat = _smooth_cam_dir
	else:
		fwd_flat = fwd_flat.normalized()

	# Mode 2: Hood first-person camera looking straight forward down the track
	if _cam_mode == 2 and not is_wrecked:
		var hood_pos: Vector3 = global_position + global_transform.basis.y * 1.42 + global_transform.basis.z * 0.52 + shake_vec * 0.35
		camera.global_position = hood_pos
		camera.look_at(hood_pos + global_transform.basis.z * 20.0 - Vector3(0.0, 0.6, 0.0), Vector3.UP)
		return

	# Modes 0 & 1: Smooth Asphalt Nitro 3rd-Person Chase Camera (velocity-coupled, zero jitter!)
	var desired_dir: Vector3 = fwd_flat
	var vel_flat := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var vel_blend: float = 0.34 if is_drifting else 0.42
	if vel_flat.length() > 6.0 and vel_flat.dot(fwd_flat) > 0.0:
		desired_dir = fwd_flat.lerp(vel_flat.normalized(), vel_blend).normalized()

	_smooth_cam_dir = _smooth_cam_dir.slerp(desired_dir, clampf(delta * 9.5, 0.0, 1.0)).normalized()

	var speed_pull: float = clampf(speed_kmh / 240.0, 0.0, 1.0) * 0.95 + (0.75 if nitro_active else 0.0)
	var dist: float = (_cam_base_dist if _cam_mode == 0 else (_cam_base_dist + 2.05)) + speed_pull
	var height: float = _cam_base_height if _cam_mode == 0 else (_cam_base_height + 0.85)

	_smooth_cam_y = lerpf(_smooth_cam_y, global_position.y, clampf(delta * 10.5, 0.0, 1.0))
	var target_cam_pos: Vector3 = Vector3(global_position.x, _smooth_cam_y, global_position.z) - _smooth_cam_dir * dist + Vector3(0.0, height, 0.0)
	_smooth_cam_pos = _smooth_cam_pos.lerp(target_cam_pos, clampf(delta * 17.5, 0.0, 1.0))
	camera.global_position = _smooth_cam_pos + shake_vec

	var look_target: Vector3 = Vector3(global_position.x, _smooth_cam_y + 1.08, global_position.z) + _smooth_cam_dir * 4.8
	camera.look_at(look_target, Vector3.UP)


func _fill_engine_audio() -> void:
	if _audio_playback == null:
		return
	var frames_avail: int = mini(_audio_playback.get_frames_available(), 320)
	if frames_avail <= 0:
		return
	var sr: float = 11025.0
	var base_freq: float = 46.0 + rpm_ratio * 140.0 + (26.0 if nitro_active else 0.0)
	var skid_gain: float = 0.13 if is_drifting else (0.045 if (dominant_surface != "ASPHALT" and speed_kmh > 25.0) else 0.0)
	var noise_mix: float = skid_gain + (_crash_gain if _crash_timer > 0.0 else 0.0)
	var v8_amp: float = 0.28 + rpm_ratio * 0.26
	var step1: float = base_freq / sr
	var step2: float = (base_freq * 1.505) / sr
	var beep_step: float = _beep_freq / sr if _beep_timer > 0.0 else 0.0
	var ph1: float = _audio_phase
	var ph2: float = _audio_phase2
	var bph: float = _beep_phase
	var ns: int = _audio_noise_state
	for _i in range(frames_avail):
		ph1 += step1
		if ph1 >= 1.0:
			ph1 -= 1.0
		ph2 += step2
		if ph2 >= 1.0:
			ph2 -= 1.0
		# Ultra-fast branchless triangle V8 waveform (zero sin() calls -> ~70% less CPU!)
		var t1: float = 1.0 - absf(ph1 * 4.0 - 2.0)
		var t2: float = 1.0 - absf(ph2 * 4.0 - 2.0)
		var s_val: float = (t1 * 0.65 + t2 * 0.35) * v8_amp
		if noise_mix > 0.001:
			ns = (ns * 1103515245 + 12345) & 0x7fffffff
			s_val += ((float(ns) * 9.313226e-10) - 1.0) * noise_mix
		if beep_step > 0.0:
			bph += beep_step
			if bph >= 1.0:
				bph -= 1.0
			s_val += (1.0 - absf(bph * 4.0 - 2.0)) * 0.34
		if s_val > 0.95:
			s_val = 0.95
		elif s_val < -0.95:
			s_val = -0.95
		_audio_playback.push_frame(Vector2(s_val, s_val))
	_audio_phase = ph1
	_audio_phase2 = ph2
	_beep_phase = bph
	_audio_noise_state = ns


func _respawn_to_transform(xf: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = xf
	_prev_velocity = Vector3.ZERO
	_snap_camera_behind_car()
