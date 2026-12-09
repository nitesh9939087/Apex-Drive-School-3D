extends Node3D

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var city_root: Node3D = $CityRoot
@onready var garage_root: Node3D = $GarageRoot
@onready var traffic_root: Node3D = $TrafficRoot
@onready var mission_root: Node3D = $MissionRoot
@onready var camera: Camera3D = $Camera3D

const CARS := [
	{
		"name": "Range Rover Velar",
		"path": "res://models/velar.glb",
		"yaw": 0.0,
		"power": 5200.0,
		"top_speed": 175.0,
		"brake": 120.0,
		"mass": 1420.0,
		"is_ambulance": false,
		"stats": "TOP SPEED: 175 KM/H\nPOWER: ★★★★☆\nHANDLING: ★★★★☆\nCLASS: Luxury SUV"
	},
	{
		"name": "BMW i8",
		"path": "res://models/bmw_i8.glb",
		"yaw": 0.0,
		"power": 6400.0,
		"top_speed": 215.0,
		"brake": 140.0,
		"mass": 1150.0,
		"is_ambulance": false,
		"stats": "TOP SPEED: 215 KM/H\nPOWER: ★★★★★\nHANDLING: ★★★★★\nCLASS: Hybrid Supercar"
	},
	{
		"name": "City Classic Taxi",
		"path": "res://models/taxi.glb",
		"yaw": 0.0,
		"power": 4400.0,
		"top_speed": 150.0,
		"brake": 110.0,
		"mass": 1260.0,
		"is_ambulance": false,
		"stats": "TOP SPEED: 150 KM/H\nPOWER: ★★★☆☆\nHANDLING: ★★★★☆\nCLASS: City Sedan"
	},
	{
		"name": "Ambulance",
		"path": "res://models/ambulance.glb",
		"yaw": 0.0,
		"power": 5000.0,
		"top_speed": 160.0,
		"brake": 125.0,
		"mass": 1650.0,
		"is_ambulance": true,
		"stats": "TOP SPEED: 160 KM/H\nPOWER: ★★★★☆\nSPECIAL: Emergency Siren\nCLASS: Rescue Van"
	},
]

var _city_builder: CityBuilder
var _player_car: PlayerCar
var _hud: GameHUD
var _turntable: Node3D
var _selected_car_idx: int = 0
var _selected_mode: String = "free"
var _in_garage: bool = true
var _cam_mode: int = 0 # 0=Chase, 1=Hood, 2=Top
var _sky_mode: int = 0 # 0=Day, 1=Sunset, 2=Night
var _coins: int = 500

func _ready() -> void:
	_hud = GameHUD.new()
	add_child(_hud)
	_hud.car_selected.connect(_on_car_selected)
	_hud.mode_selected.connect(_on_mode_selected)
	_hud.drive_pressed.connect(_on_drive_pressed)
	_hud.garage_pressed.connect(_on_garage_pressed)
	_hud.camera_pressed.connect(_on_camera_pressed)
	_hud.lights_pressed.connect(_on_lights_pressed)
	_hud.flip_pressed.connect(_on_flip_pressed)
	_hud.reset_pressed.connect(_on_reset_pressed)
	_hud.sky_pressed.connect(_on_sky_pressed)
	_hud.blinker_pressed.connect(_on_blinker_pressed)
	_hud.horn_changed.connect(_on_horn_changed)

	_city_builder = CityBuilder.new()
	add_child(_city_builder)
	_city_builder.mission_updated.connect(_hud.update_mission)
	_city_builder.mission_completed.connect(_on_mission_completed)
	_city_builder.score_penalty.connect(_on_score_penalty)
	_city_builder.coins_collected.connect(_on_coins_collected)
	_city_builder.build_world(city_root, traffic_root, mission_root)

	_player_car = PlayerCar.new()
	add_child(_player_car)

	_setup_garage_stage()
	_hud.update_coins(_coins)
	_on_car_selected(0)
	_on_mode_selected("free")
	_apply_sky_mode(0)
	_enter_garage()

func _setup_garage_stage() -> void:
	# Dark luxury showroom floor
	var floor_m := MeshInstance3D.new()
	var fplane := PlaneMesh.new()
	fplane.size = Vector2(36, 36)
	floor_m.mesh = fplane
	floor_m.position = Vector3(0, -0.25, 0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.04, 0.06, 0.10)
	fmat.metallic = 0.6
	fmat.roughness = 0.22
	floor_m.material_override = fmat
	garage_root.add_child(floor_m)

	# Turntable platform
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.0
	cyl.bottom_radius = 4.4
	cyl.height = 0.25
	pad.mesh = cyl
	pad.position = Vector3(0, -0.125, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.12, 0.18)
	mat.metallic = 0.72
	mat.roughness = 0.20
	pad.material_override = mat
	garage_root.add_child(pad)

	# Glowing cyan rim ring
	var ring := MeshInstance3D.new()
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = 4.48
	rcyl.bottom_radius = 4.52
	rcyl.height = 0.06
	ring.mesh = rcyl
	ring.position = Vector3(0, -0.21, 0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.15, 0.88, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.15, 0.88, 1.0)
	rmat.emission_energy_multiplier = 2.5
	ring.material_override = rmat
	garage_root.add_child(ring)

	# Studio lighting
	var key_l := OmniLight3D.new()
	key_l.position = Vector3(3.5, 5.2, 4.2)
	key_l.omni_range = 24.0
	key_l.light_energy = 3.2
	garage_root.add_child(key_l)

	var fill_l := OmniLight3D.new()
	fill_l.position = Vector3(-4.0, 3.6, -3.5)
	fill_l.light_color = Color(0.55, 0.82, 1.0)
	fill_l.omni_range = 20.0
	fill_l.light_energy = 2.0
	garage_root.add_child(fill_l)

	_turntable = Node3D.new()
	garage_root.add_child(_turntable)

func _on_car_selected(idx: int) -> void:
	_selected_car_idx = idx
	var car_info: Dictionary = CARS[idx]
	_hud.set_selected_car_info(car_info["name"], car_info["stats"], idx)

	for c in _turntable.get_children():
		c.queue_free()
	var preview := ModelUtils.load_glb_normalized(car_info["path"], 4.4, car_info["yaw"])
	_turntable.add_child(preview)

func _on_mode_selected(mode: String) -> void:
	_selected_mode = mode
	_hud.set_selected_mode(mode)

func _on_drive_pressed() -> void:
	_in_garage = false
	_hud.show_driving()
	var car_info: Dictionary = CARS[_selected_car_idx]
	_player_car.apply_car_spec(car_info)
	_player_car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, -18.0))
	_player_car.linear_velocity = Vector3.ZERO
	_player_car.angular_velocity = Vector3.ZERO
	camera.global_position = Vector3(0.0, 3.8, -26.5)
	camera.look_at(Vector3(0.0, 1.2, -14.0), Vector3.UP)
	_city_builder.start_mode(_selected_mode)

func _on_garage_pressed() -> void:
	_enter_garage()

func _enter_garage() -> void:
	_in_garage = true
	_hud.show_garage()

func _on_camera_pressed() -> void:
	_cam_mode = (_cam_mode + 1) % 3

func _on_lights_pressed() -> void:
	_player_car.toggle_headlights()

func _on_flip_pressed() -> void:
	_player_car.flip_model_180()

func _on_reset_pressed() -> void:
	_player_car.reset_upright()

func _on_blinker_pressed(dir: int) -> void:
	_player_car.set_blinker(dir)

func _on_sky_pressed() -> void:
	_sky_mode = (_sky_mode + 1) % 3
	_apply_sky_mode(_sky_mode)

func _apply_sky_mode(mode: int) -> void:
	var env := world_env.environment
	var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
	if mode == 0: # Day
		sky_mat.sky_top_color = Color(0.16, 0.38, 0.70)
		sky_mat.sky_horizon_color = Color(0.68, 0.80, 0.92)
		env.ambient_light_energy = 0.85
		env.fog_light_color = Color(0.64, 0.76, 0.88)
		sun_light.light_color = Color(1.0, 0.97, 0.91)
		sun_light.light_energy = 1.25
		_city_builder.set_night_lighting(false)
		_hud.update_mission("", "DAY MODE")
	elif mode == 1: # Golden Sunset
		sky_mat.sky_top_color = Color(0.18, 0.14, 0.34)
		sky_mat.sky_horizon_color = Color(0.95, 0.48, 0.24)
		env.ambient_light_energy = 0.55
		env.fog_light_color = Color(0.82, 0.46, 0.30)
		sun_light.light_color = Color(1.0, 0.62, 0.32)
		sun_light.light_energy = 1.05
		_city_builder.set_night_lighting(true)
		_hud.update_mission("", "SUNSET MODE")
	else: # Neon Night
		sky_mat.sky_top_color = Color(0.02, 0.04, 0.09)
		sky_mat.sky_horizon_color = Color(0.06, 0.10, 0.18)
		env.ambient_light_energy = 0.25
		env.fog_light_color = Color(0.04, 0.07, 0.12)
		sun_light.light_color = Color(0.45, 0.58, 0.85)
		sun_light.light_energy = 0.35
		_city_builder.set_night_lighting(true)
		_hud.update_mission("", "NIGHT MODE — Turn on LIGHTS!")

func _on_horn_changed(active: bool) -> void:
	_player_car.set_horn(active)

func _on_coins_collected(amount: int) -> void:
	_coins += amount
	_hud.update_coins(_coins)

func _on_score_penalty(_pts: int, reason: String) -> void:
	_hud.update_mission("", reason)

func _on_mission_completed(title: String, stars: int, reward: int) -> void:
	_coins += reward
	_hud.update_coins(_coins)
	_hud.show_win(title, stars, reward)

func _process(delta: float) -> void:
	if _in_garage:
		camera.fov = 58.0
		_turntable.rotate_y(0.45 * delta)
		var gpos := garage_root.global_position
		camera.global_position = gpos + Vector3(4.5, 2.0, 5.0)
		camera.look_at(gpos + Vector3(0.0, 0.85, 0.0), Vector3.UP)
		return

	_player_car.set_touch_controls(_hud.gas_val, _hud.brake_val, _hud.steer_val, _hud.handbrake_val, _hud.nitro_val)
	var spd := _player_car.get_speed_kmh()
	if _player_car.drift_score_tick > 0.0:
		if randf() < 0.05:
			_coins += 1
			_hud.update_coins(_coins)

	_hud.update_telemetry(
		spd,
		_player_car.engine_rpm,
		_player_car.nitro_amount,
		_player_car.get_gear_label(),
		_player_car.is_drifting,
		_player_car.global_position,
		_player_car.rotation.y,
		_city_builder.get_traffic_positions(),
		_city_builder.get_active_target()
	)
	_city_builder.update_world(delta, _player_car)

	_update_camera(delta, spd)

func _update_camera(delta: float, speed_kmh: float) -> void:
	var car_pos := _player_car.global_position
	var fwd := _player_car.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, 1)
	fwd = fwd.normalized()

	var target_fov := 62.0 + clampf(speed_kmh / 130.0, 0.0, 1.0) * 15.0
	camera.fov = lerpf(camera.fov, target_fov, 5.0 * delta)

	if _cam_mode == 0:
		var target_pos := car_pos - fwd * 7.6 + Vector3(0.0, 3.1, 0.0)
		target_pos.y = maxf(target_pos.y, 1.4)
		camera.global_position = camera.global_position.lerp(target_pos, 9.5 * delta)
		camera.look_at(car_pos + fwd * 3.5 + Vector3(0.0, 1.05, 0.0), Vector3.UP)
	elif _cam_mode == 1:
		camera.global_position = car_pos + fwd * 0.65 + Vector3(0.0, 1.55, 0.0)
		camera.look_at(car_pos + fwd * 12.0 + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	else:
		var top_pos := car_pos + Vector3(0.0, 28.0, -4.0)
		camera.global_position = camera.global_position.lerp(top_pos, 6.0 * delta)
		camera.look_at(car_pos, Vector3.UP)
