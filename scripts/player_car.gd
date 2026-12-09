class_name PlayerCar
extends VehicleBody3D

@export var max_engine_force: float = 2400.0
@export var max_brake_force: float = 75.0
@export var max_steer_angle: float = 0.48

var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: bool = false

var _visual_holder: Node3D
var _headlight_l: SpotLight3D
var _headlight_r: SpotLight3D
var _lights_on: bool = false
var _current_yaw_offset: float = 0.0
var _current_model_path: String = ""

func _ready() -> void:
	mass = 1350.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.25, 0.0)
	linear_damp = 0.08
	angular_damp = 0.45

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.85, 1.05, 4.15)
	col.shape = box
	col.position = Vector3(0.0, 0.85, 0.0)
	add_child(col)

	_visual_holder = Node3D.new()
	_visual_holder.position = Vector3(0.0, 0.05, 0.0)
	add_child(_visual_holder)

	_create_wheels()
	_create_headlights()

func load_car_model(model_path: String, yaw_deg: float = 0.0) -> void:
	_current_model_path = model_path
	_current_yaw_offset = yaw_deg
	for child in _visual_holder.get_children():
		child.queue_free()
	var model := ModelUtils.load_glb_normalized(model_path, 4.4, yaw_deg)
	_visual_holder.add_child(model)

func flip_model_180() -> void:
	_current_yaw_offset = fmod(_current_yaw_offset + 180.0, 360.0)
	if _current_model_path != "":
		load_car_model(_current_model_path, _current_yaw_offset)

func toggle_headlights() -> bool:
	_lights_on = not _lights_on
	if _headlight_l:
		_headlight_l.visible = _lights_on
	if _headlight_r:
		_headlight_r.visible = _lights_on
	return _lights_on

func set_touch_controls(t: float, b: float, s: float, hb: bool) -> void:
	throttle_input = t
	brake_input = b
	steer_input = s
	handbrake_input = hb

func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func get_gear_label() -> String:
	var fwd := global_transform.basis.z.dot(linear_velocity)
	if fwd < -0.6 and brake_input > 0.1:
		return "R"
	if linear_velocity.length() < 0.4:
		return "N"
	return "D"

func _create_wheels() -> void:
	var wheel_positions := [
		{"name": "WheelFL", "pos": Vector3(0.84, 0.38, 1.38), "front": true},
		{"name": "WheelFR", "pos": Vector3(-0.84, 0.38, 1.38), "front": true},
		{"name": "WheelRL", "pos": Vector3(0.84, 0.38, -1.35), "front": false},
		{"name": "WheelRR", "pos": Vector3(-0.84, 0.38, -1.35), "front": false},
	]
	for wp in wheel_positions:
		var w := VehicleWheel3D.new()
		w.name = wp["name"]
		w.position = wp["pos"]
		w.use_as_steering = wp["front"]
		w.use_as_traction = true
		w.wheel_radius = 0.38
		w.wheel_rest_length = 0.18
		w.wheel_friction_slip = 3.2 if wp["front"] else 2.9
		w.suspension_travel = 0.22
		w.suspension_stiffness = 38.0
		w.suspension_max_force = 6000.0
		w.damping_compression = 0.85
		w.damping_relaxation = 0.92
		add_child(w)

func _create_headlights() -> void:
	_headlight_l = SpotLight3D.new()
	_headlight_l.position = Vector3(0.65, 0.78, 2.05)
	_headlight_l.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
	_headlight_l.spot_range = 36.0
	_headlight_l.spot_angle = 32.0
	_headlight_l.light_energy = 3.5
	_headlight_l.light_color = Color(1.0, 0.97, 0.88)
	_headlight_l.visible = false
	add_child(_headlight_l)

	_headlight_r = SpotLight3D.new()
	_headlight_r.position = Vector3(-0.65, 0.78, 2.05)
	_headlight_r.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
	_headlight_r.spot_range = 36.0
	_headlight_r.spot_angle = 32.0
	_headlight_r.light_energy = 3.5
	_headlight_r.light_color = Color(1.0, 0.97, 0.88)
	_headlight_r.visible = false
	add_child(_headlight_r)

func _physics_process(delta: float) -> void:
	var kb_steer := Input.get_axis("ui_right", "ui_left")
	var kb_gas := 1.0 if Input.is_action_pressed("ui_up") else 0.0
	var kb_brake := 1.0 if Input.is_action_pressed("ui_down") else 0.0
	var kb_hb := Input.is_action_pressed("ui_accept")

	var final_steer := clampf(steer_input + kb_steer, -1.0, 1.0)
	var final_gas := clampf(maxf(throttle_input, kb_gas), 0.0, 1.0)
	var final_brake := clampf(maxf(brake_input, kb_brake), 0.0, 1.0)
	var final_hb := handbrake_input or kb_hb

	var speed := get_speed_kmh()
	var speed_factor := clampf(1.0 - (speed / 160.0), 0.35, 1.0)
	steering = lerpf(steering, final_steer * max_steer_angle * speed_factor, 8.0 * delta)

	var fwd_speed := global_transform.basis.z.dot(linear_velocity)

	if final_hb:
		engine_force = 0.0
		brake = max_brake_force * 1.4
	elif final_gas > 0.05:
		brake = 0.0
		if speed < 140.0:
			engine_force = final_gas * max_engine_force
		else:
			engine_force = 0.0
	elif final_brake > 0.05:
		if fwd_speed > 1.2:
			engine_force = 0.0
			brake = final_brake * max_brake_force
		else:
			brake = 0.0
			engine_force = -final_brake * (max_engine_force * 0.58)
	else:
		engine_force = 0.0
		brake = 4.0

	# Keep car upright (anti-flip assist)
	var up_dot := global_transform.basis.y.dot(Vector3.UP)
	if up_dot < 0.7:
		angular_velocity.x *= 0.8
		angular_velocity.z *= 0.8
