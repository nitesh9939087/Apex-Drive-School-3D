extends Node3D

@onready var city_root: Node3D = $CityRoot
@onready var garage_root: Node3D = $GarageRoot
@onready var traffic_root: Node3D = $TrafficRoot
@onready var mission_root: Node3D = $MissionRoot
@onready var camera: Camera3D = $Camera3D

const CARS := [
	{"name": "Range Rover Velar", "path": "res://models/velar.glb", "yaw": 0.0},
	{"name": "BMW i8", "path": "res://models/bmw_i8.glb", "yaw": 0.0},
	{"name": "City Classic Taxi", "path": "res://models/taxi.glb", "yaw": 0.0},
	{"name": "Ambulance", "path": "res://models/ambulance.glb", "yaw": 0.0},
]

var _city_builder: CityBuilder
var _player_car: PlayerCar
var _hud: GameHUD
var _turntable: Node3D
var _selected_car_idx: int = 0
var _selected_mode: String = "free"
var _in_garage: bool = true
var _cam_mode: int = 0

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

	_city_builder = CityBuilder.new()
	add_child(_city_builder)
	_city_builder.mission_updated.connect(_hud.update_mission)
	_city_builder.mission_completed.connect(_hud.show_win)
	_city_builder.build_world(city_root, traffic_root, mission_root)

	_player_car = PlayerCar.new()
	add_child(_player_car)

	_setup_garage_stage()
	_on_car_selected(0)
	_on_mode_selected("free")
	_enter_garage()

func _setup_garage_stage() -> void:
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.2
	cyl.bottom_radius = 4.6
	cyl.height = 0.25
	pad.mesh = cyl
	pad.position = Vector3(0, -0.13, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.12, 0.18)
	mat.metallic = 0.65
	mat.roughness = 0.25
	pad.material_override = mat
	garage_root.add_child(pad)

	var spot := OmniLight3D.new()
	spot.position = Vector3(2.5, 4.5, 3.5)
	spot.omni_range = 18.0
	spot.light_energy = 2.4
	garage_root.add_child(spot)

	_turntable = Node3D.new()
	garage_root.add_child(_turntable)

func _on_car_selected(idx: int) -> void:
	_selected_car_idx = idx
	var car_info: Dictionary = CARS[idx]
	_hud.set_selected_car_label(car_info["name"], idx)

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
	_player_car.load_car_model(car_info["path"], car_info["yaw"])
	_player_car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0))
	_player_car.linear_velocity = Vector3.ZERO
	_player_car.angular_velocity = Vector3.ZERO
	camera.global_position = Vector3(0.0, 3.8, -8.5)
	camera.look_at(Vector3(0.0, 1.2, 4.0), Vector3.UP)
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

func _process(delta: float) -> void:
	if _in_garage:
		_turntable.rotate_y(0.45 * delta)
		var gpos := garage_root.global_position
		camera.global_position = gpos + Vector3(4.6, 2.3, 5.2)
		camera.look_at(gpos + Vector3(0.0, 0.85, 0.0), Vector3.UP)
		return

	_player_car.set_touch_controls(_hud.gas_val, _hud.brake_val, _hud.steer_val, _hud.handbrake_val)
	var spd := _player_car.get_speed_kmh()
	_hud.update_telemetry(spd, _player_car.get_gear_label())
	_city_builder.update_world(delta, _player_car.global_position, spd)

	_update_camera(delta)

func _update_camera(delta: float) -> void:
	var car_pos := _player_car.global_position
	var fwd := _player_car.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, 1)
	fwd = fwd.normalized()

	if _cam_mode == 0:
		var target_pos := car_pos - fwd * 7.6 + Vector3(0.0, 3.2, 0.0)
		target_pos.y = maxf(target_pos.y, 1.4)
		camera.global_position = camera.global_position.lerp(target_pos, 8.0 * delta)
		camera.look_at(car_pos + fwd * 3.5 + Vector3(0.0, 1.1, 0.0), Vector3.UP)
	elif _cam_mode == 1:
		camera.global_position = car_pos + fwd * 0.6 + Vector3(0.0, 1.55, 0.0)
		camera.look_at(car_pos + fwd * 12.0 + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	else:
		var top_pos := car_pos + Vector3(0.0, 26.0, -4.0)
		camera.global_position = camera.global_position.lerp(top_pos, 6.0 * delta)
		camera.look_at(car_pos, Vector3.UP)
