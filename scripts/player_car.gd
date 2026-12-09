class_name PlayerCar
extends VehicleBody3D

@export var max_engine_force: float = 4800.0
@export var nitro_engine_force: float = 8200.0
@export var max_brake_force: float = 115.0
@export var max_steer_angle: float = 0.52
@export var top_speed_kmh: float = 165.0

var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: bool = false
var nitro_input: bool = false

var nitro_amount: float = 100.0
var current_gear: int = 1
var engine_rpm: float = 900.0
var is_drifting: bool = false
var drift_score_tick: float = 0.0

var blinker_state: int = 0 # -1 left, 0 off, 1 right
var _blink_timer: float = 0.0

var _visual_holder: Node3D
var _headlight_l: SpotLight3D
var _headlight_r: SpotLight3D
var _brake_mesh_l: MeshInstance3D
var _brake_mesh_r: MeshInstance3D
var _blink_mesh_l: MeshInstance3D
var _blink_mesh_r: MeshInstance3D
var _nitro_flame_l: MeshInstance3D
var _nitro_flame_r: MeshInstance3D
var _siren_red: OmniLight3D
var _siren_blue: OmniLight3D
var _is_ambulance: bool = false

var _lights_on: bool = false
var _current_yaw_offset: float = 0.0
var _current_model_path: String = ""

# Procedural Audio (Engine + Horn + Tire Screech)
var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback
var _engine_phase: float = 0.0
var _horn_player: AudioStreamPlayer
var _horn_playback: AudioStreamGeneratorPlayback
var _horn_phase: float = 0.0
var _horn_active: bool = false

func _ready() -> void:
	mass = 1280.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.35, 0.0)
	linear_damp = 0.035
	angular_damp = 0.52

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.88, 1.0, 4.2)
	col.shape = box
	col.position = Vector3(0.0, 0.85, 0.0)
	add_child(col)

	_visual_holder = Node3D.new()
	_visual_holder.position = Vector3(0.0, 0.05, 0.0)
	add_child(_visual_holder)

	_create_wheels()
	_create_lights_and_fx()
	_setup_audio()

func apply_car_spec(spec: Dictionary) -> void:
	max_engine_force = spec.get("power", 4800.0)
	nitro_engine_force = max_engine_force * 1.75
	top_speed_kmh = spec.get("top_speed", 165.0)
	max_brake_force = spec.get("brake", 115.0)
	mass = spec.get("mass", 1280.0)
	_is_ambulance = spec.get("is_ambulance", false)
	if _siren_red:
		_siren_red.visible = false
	if _siren_blue:
		_siren_blue.visible = false
	load_car_model(spec["path"], spec.get("yaw", 0.0))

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

func set_blinker(dir: int) -> void:
	if blinker_state == dir:
		blinker_state = 0
	else:
		blinker_state = dir

func reset_upright() -> void:
	var pos := global_position
	var yaw := rotation.y
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, 0.75, pos.z))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func set_horn(active: bool) -> void:
	_horn_active = active

func apply_boost_impulse() -> void:
	var fwd := global_transform.basis.z.normalized()
	apply_central_impulse(fwd * 6200.0)
	nitro_amount = minf(100.0, nitro_amount + 25.0)

func set_touch_controls(t: float, b: float, s: float, hb: bool, nitro: bool = false) -> void:
	throttle_input = t
	brake_input = b
	steer_input = s
	handbrake_input = hb
	nitro_input = nitro

func get_speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func get_gear_label() -> String:
	var fwd := global_transform.basis.z.dot(linear_velocity)
	if fwd < -0.6 and brake_input > 0.1:
		return "R"
	if linear_velocity.length() < 0.35:
		return "N"
	return "D%d" % current_gear

func _setup_audio() -> void:
	_engine_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.1
	_engine_player.stream = gen
	_engine_player.volume_db = -14.0
	add_child(_engine_player)
	_engine_player.play()
	_engine_playback = _engine_player.get_stream_playback()

	_horn_player = AudioStreamPlayer.new()
	var hgen := AudioStreamGenerator.new()
	hgen.mix_rate = 22050.0
	hgen.buffer_length = 0.1
	_horn_player.stream = hgen
	_horn_player.volume_db = -8.0
	add_child(_horn_player)
	_horn_player.play()
	_horn_playback = _horn_player.get_stream_playback()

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
		w.wheel_rest_length = 0.16
		w.wheel_friction_slip = 4.4 if wp["front"] else 3.7
		w.suspension_travel = 0.20
		w.suspension_stiffness = 48.0
		w.suspension_max_force = 8000.0
		w.damping_compression = 0.88
		w.damping_relaxation = 0.94
		add_child(w)

func _make_emissive_lamp(pos: Vector3, sz: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.8
	mi.material_override = mat
	mi.visible = false
	add_child(mi)
	return mi

func _create_lights_and_fx() -> void:
	_headlight_l = SpotLight3D.new()
	_headlight_l.position = Vector3(0.65, 0.78, 2.08)
	_headlight_l.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
	_headlight_l.spot_range = 48.0
	_headlight_l.spot_angle = 36.0
	_headlight_l.light_energy = 4.5
	_headlight_l.light_color = Color(1.0, 0.97, 0.88)
	_headlight_l.visible = false
	add_child(_headlight_l)

	_headlight_r = SpotLight3D.new()
	_headlight_r.position = Vector3(-0.65, 0.78, 2.08)
	_headlight_r.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
	_headlight_r.spot_range = 48.0
	_headlight_r.spot_angle = 36.0
	_headlight_r.light_energy = 4.5
	_headlight_r.light_color = Color(1.0, 0.97, 0.88)
	_headlight_r.visible = false
	add_child(_headlight_r)

	_brake_mesh_l = _make_emissive_lamp(Vector3(0.66, 0.82, -2.18), Vector3(0.32, 0.14, 0.08), Color(1.0, 0.12, 0.12))
	_brake_mesh_r = _make_emissive_lamp(Vector3(-0.66, 0.82, -2.18), Vector3(0.32, 0.14, 0.08), Color(1.0, 0.12, 0.12))
	_blink_mesh_l = _make_emissive_lamp(Vector3(0.86, 0.82, -2.16), Vector3(0.16, 0.14, 0.10), Color(1.0, 0.65, 0.05))
	_blink_mesh_r = _make_emissive_lamp(Vector3(-0.86, 0.82, -2.16), Vector3(0.16, 0.14, 0.10), Color(1.0, 0.65, 0.05))
	_nitro_flame_l = _make_emissive_lamp(Vector3(0.45, 0.36, -2.35), Vector3(0.18, 0.18, 0.65), Color(0.1, 0.85, 1.0))
	_nitro_flame_r = _make_emissive_lamp(Vector3(-0.45, 0.36, -2.35), Vector3(0.18, 0.18, 0.65), Color(0.1, 0.85, 1.0))

	_siren_red = OmniLight3D.new()
	_siren_red.position = Vector3(0.45, 2.25, 0.2)
	_siren_red.light_color = Color(1.0, 0.1, 0.1)
	_siren_red.light_energy = 3.5
	_siren_red.omni_range = 12.0
	_siren_red.visible = false
	add_child(_siren_red)

	_siren_blue = OmniLight3D.new()
	_siren_blue.position = Vector3(-0.45, 2.25, 0.2)
	_siren_blue.light_color = Color(0.1, 0.4, 1.0)
	_siren_blue.light_energy = 3.5
	_siren_blue.omni_range = 12.0
	_siren_blue.visible = false
	add_child(_siren_blue)

func _physics_process(delta: float) -> void:
	var kb_steer := Input.get_axis("ui_right", "ui_left")
	var kb_gas := 1.0 if Input.is_action_pressed("ui_up") else 0.0
	var kb_brake := 1.0 if Input.is_action_pressed("ui_down") else 0.0
	var kb_hb := Input.is_action_pressed("ui_accept")

	var final_steer := clampf(steer_input + kb_steer, -1.0, 1.0)
	var final_gas := clampf(maxf(throttle_input, kb_gas), 0.0, 1.0)
	var final_brake := clampf(maxf(brake_input, kb_brake), 0.0, 1.0)
	var final_hb := handbrake_input or kb_hb

	var use_nitro := nitro_input and nitro_amount > 2.0
	if use_nitro:
		nitro_amount = maxf(0.0, nitro_amount - 26.0 * delta)
	else:
		nitro_amount = minf(100.0, nitro_amount + 9.0 * delta)

	var speed := get_speed_kmh()
	var speed_factor := clampf(1.0 - (speed / 200.0), 0.42, 1.0)
	steering = lerpf(steering, final_steer * max_steer_angle * speed_factor, 13.0 * delta)

	var fwd_speed := global_transform.basis.z.dot(linear_velocity)
	var lat_speed := absf(global_transform.basis.x.dot(linear_velocity))
	is_drifting = speed > 28.0 and lat_speed > 3.2
	drift_score_tick = (lat_speed * 6.0 * delta) if is_drifting else 0.0

	# 6-speed automatic gearbox calculation
	var gear_thresholds := [0.0, 24.0, 48.0, 76.0, 108.0, 140.0]
	current_gear = 1
	for i in range(gear_thresholds.size()):
		if speed >= gear_thresholds[i]:
			current_gear = i + 1
	var gear_min: float = gear_thresholds[current_gear - 1]
	var gear_span := 32.0
	var gear_ratio := clampf((speed - gear_min) / gear_span, 0.0, 1.0)
	var target_rpm := 900.0 + gear_ratio * 5800.0 + (900.0 if (final_gas > 0.1 or use_nitro) else 0.0)
	engine_rpm = lerpf(engine_rpm, clampf(target_rpm, 850.0, 7600.0), 10.0 * delta)

	var power := nitro_engine_force if use_nitro else max_engine_force

	if final_hb:
		engine_force = 0.0
		brake = max_brake_force * 1.6
	elif final_gas > 0.05 or use_nitro:
		brake = 0.0
		var drive_in := 1.0 if use_nitro else final_gas
		var max_spd := (top_speed_kmh * 1.25) if use_nitro else top_speed_kmh
		if speed < max_spd:
			engine_force = drive_in * power
		else:
			engine_force = 0.0
	elif final_brake > 0.05:
		if fwd_speed > 1.0:
			engine_force = 0.0
			brake = final_brake * max_brake_force
		else:
			brake = 0.0
			engine_force = -final_brake * (max_engine_force * 0.65)
	else:
		engine_force = 0.0
		brake = 3.5

	# Update 3D rear lights, blinkers, nitro flames, and ambulance siren
	var braking_now := final_brake > 0.05 or final_hb
	_brake_mesh_l.visible = braking_now
	_brake_mesh_r.visible = braking_now
	_nitro_flame_l.visible = use_nitro
	_nitro_flame_r.visible = use_nitro

	_blink_timer += delta
	var blink_on := fmod(_blink_timer, 0.7) < 0.35
	_blink_mesh_l.visible = (blinker_state == -1 and blink_on)
	_blink_mesh_r.visible = (blinker_state == 1 and blink_on)

	if _is_ambulance and _lights_on:
		var phase := fmod(_blink_timer, 0.45) < 0.225
		_siren_red.visible = phase
		_siren_blue.visible = not phase
	else:
		_siren_red.visible = false
		_siren_blue.visible = false

	var up_dot := global_transform.basis.y.dot(Vector3.UP)
	if up_dot < 0.7:
		angular_velocity.x *= 0.8
		angular_velocity.z *= 0.8

	_fill_audio_buffers(use_nitro)

func _fill_audio_buffers(use_nitro: bool) -> void:
	if _engine_playback != null:
		var frames := _engine_playback.get_frames_available()
		var base_freq := 42.0 + (engine_rpm / 7600.0) * 145.0 + (28.0 if use_nitro else 0.0)
		var inc := base_freq / 22050.0
		for i in range(frames):
			_engine_phase = fmod(_engine_phase + inc, 1.0)
			var s := sin(_engine_phase * TAU) * 0.32 + sin(_engine_phase * TAU * 2.0) * 0.16 + sin(_engine_phase * TAU * 3.0) * 0.08
			_engine_playback.push_frame(Vector2(s, s))

	if _horn_playback != null:
		var hframes := _horn_playback.get_frames_available()
		var h_inc := 410.0 / 22050.0
		for i in range(hframes):
			_horn_phase = fmod(_horn_phase + h_inc, 1.0)
			var hs := 0.0
			if _horn_active:
				hs = sin(_horn_phase * TAU) * 0.30 + sin(_horn_phase * TAU * 1.26) * 0.24
			_horn_playback.push_frame(Vector2(hs, hs))
