extends VehicleBody3D

@export var max_engine_force: float = 3600.0
@export var max_brake_force: float = 85.0
@export var max_steer_angle: float = 0.46
@export var max_speed_kmh: float = 225.0

@onready var wheel_fl: VehicleWheel3D = $Wheel_FL
@onready var wheel_fr: VehicleWheel3D = $Wheel_FR
@onready var wheel_rl: VehicleWheel3D = $Wheel_RL
@onready var wheel_rr: VehicleWheel3D = $Wheel_RR

@onready var cam_pivot: Node3D = $CameraPivot
@onready var chase_cam: Camera3D = $CameraPivot/ChaseCamera
@onready var hood_cam: Camera3D = $HoodCamera
@onready var side_cam: Camera3D = $SideCamera

@onready var headlight_l: SpotLight3D = $Headlight_L
@onready var headlight_r: SpotLight3D = $Headlight_R

var _spawn_transform: Transform3D
var _cam_mode: int = 0
var _lights_on: bool = true
var _current_steer: float = 0.0

func _ready() -> void:
	_spawn_transform = global_transform
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.28, 0.15)
	side_cam.look_at_from_position(Vector3(4.2, 1.30, 4.0), Vector3(0.0, 0.78, 0.2), Vector3.UP)
	_apply_camera_mode()
	_apply_lights()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				_reset_car()
			KEY_C:
				_cam_mode = (_cam_mode + 1) % 3
				_apply_camera_mode()
			KEY_L:
				_lights_on = not _lights_on
				_apply_lights()
			KEY_ESCAPE:
				get_tree().quit()

func _reset_car() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _spawn_transform

func _apply_camera_mode() -> void:
	chase_cam.current = (_cam_mode == 0)
	hood_cam.current = (_cam_mode == 1)
	side_cam.current = (_cam_mode == 2)

func _apply_lights() -> void:
	headlight_l.visible = _lights_on
	headlight_r.visible = _lights_on

func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func get_gear_text() -> String:
	var forward_speed: float = linear_velocity.dot(global_transform.basis.z)
	if forward_speed < -1.0:
		return "R"
	var kmh: float = absf(forward_speed) * 3.6
	if kmh < 3.0:
		return "N"
	if kmh < 42.0:
		return "1"
	if kmh < 78.0:
		return "2"
	if kmh < 118.0:
		return "3"
	if kmh < 158.0:
		return "4"
	if kmh < 195.0:
		return "5"
	return "6"

func _physics_process(delta: float) -> void:
	var throttle: float = 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 1.0

	var steer_input: float = 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer_input += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer_input -= 1.0

	var handbrake: bool = Input.is_key_pressed(KEY_SPACE)
	var forward_speed: float = linear_velocity.dot(global_transform.basis.z)
	var speed_kmh: float = linear_velocity.length() * 3.6

	# Speed-sensitive steering for crisp high-speed control
	var speed_factor: float = clampf(1.0 - (speed_kmh / 260.0), 0.28, 1.0)
	var target_steer: float = steer_input * max_steer_angle * speed_factor
	_current_steer = move_toward(_current_steer, target_steer, delta * 3.2)
	steering = _current_steer

	# Engine & braking logic
	if handbrake:
		engine_force = 0.0
		brake = max_brake_force * 1.15
		wheel_rl.wheel_friction_slip = 1.05
		wheel_rr.wheel_friction_slip = 1.05
	else:
		wheel_rl.wheel_friction_slip = 2.6
		wheel_rr.wheel_friction_slip = 2.6
		if throttle > 0.0:
			if forward_speed < -1.5:
				engine_force = 0.0
				brake = max_brake_force
			else:
				brake = 0.0
				var power_curve: float = clampf(1.0 - (speed_kmh / max_speed_kmh), 0.0, 1.0)
				engine_force = throttle * max_engine_force * (0.45 + 0.55 * power_curve)
		elif throttle < 0.0:
			if forward_speed > 1.5:
				engine_force = 0.0
				brake = max_brake_force
			else:
				brake = 0.0
				engine_force = throttle * (max_engine_force * 0.55)
		else:
			engine_force = 0.0
			brake = 4.0

	# Auto-reset if car somehow falls below the canyon lake
	if global_position.y < -25.0:
		_reset_car()

	# Smoothly swing chase camera pivot behind car velocity
	if _cam_mode == 0:
		var target_fov: float = clampf(62.0 + speed_kmh * 0.11, 62.0, 84.0)
		chase_cam.fov = lerpf(chase_cam.fov, target_fov, delta * 4.0)
