class_name CityBuilder
extends Node3D

signal mission_updated(info_text: String, toast_text: String)
signal mission_completed(title: String, stars: int)

var _traffic_root: Node3D
var _mission_root: Node3D
var _traffic_cars: Array[Dictionary] = []
var _pedestrians: Array[Dictionary] = []

var current_mode: String = "free"
var _checkpoints: Array[Vector3] = []
var _cp_index: int = 0
var _cp_marker: MeshInstance3D
var _parking_bay: MeshInstance3D
var _parking_pos: Vector3 = Vector3(12.0, 0.06, 42.0)
var _parking_hold: float = 0.0
var _mission_timer: float = 0.0
var _mission_active: bool = false

func build_world(city_root: Node3D, traffic_root: Node3D, mission_root: Node3D) -> void:
	_traffic_root = traffic_root
	_mission_root = mission_root

	_build_ground_and_roads(city_root)
	_place_city_pack(city_root)
	_build_perimeter_walls(city_root)
	_spawn_traffic()
	_spawn_pedestrians()

func _build_ground_and_roads(parent: Node3D) -> void:
	var ground_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	ground_mesh.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.15, 0.28, 0.17)
	ground_mat.roughness = 0.95
	ground_mesh.material_override = ground_mat
	parent.add_child(ground_mesh)

	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.14, 0.15, 0.18)
	road_mat.roughness = 0.88

	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.95, 0.78, 0.2)
	line_mat.emission_enabled = true
	line_mat.emission = Color(0.45, 0.35, 0.05)

	var segments := [
		{"pos": Vector3(0, 0.02, 0), "size": Vector3(14, 0.02, 180)},
		{"pos": Vector3(0, 0.025, 0), "size": Vector3(180, 0.02, 14)},
		{"pos": Vector3(70, 0.02, 0), "size": Vector3(12, 0.02, 152)},
		{"pos": Vector3(-70, 0.02, 0), "size": Vector3(12, 0.02, 152)},
		{"pos": Vector3(0, 0.02, 70), "size": Vector3(152, 0.02, 12)},
		{"pos": Vector3(0, 0.02, -70), "size": Vector3(152, 0.02, 12)},
	]

	for seg in segments:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = seg["size"]
		m.mesh = box
		m.position = seg["pos"]
		m.material_override = road_mat
		parent.add_child(m)

	for i in range(-8, 9):
		if abs(i) < 1:
			continue
		var dash_z := MeshInstance3D.new()
		var b1 := BoxMesh.new()
		b1.size = Vector3(0.35, 0.03, 4.2)
		dash_z.mesh = b1
		dash_z.position = Vector3(0, 0.035, float(i) * 9.5)
		dash_z.material_override = line_mat
		parent.add_child(dash_z)

		var dash_x := MeshInstance3D.new()
		var b2 := BoxMesh.new()
		b2.size = Vector3(4.2, 0.03, 0.35)
		dash_x.mesh = b2
		dash_x.position = Vector3(float(i) * 9.5, 0.035, 0)
		dash_x.material_override = line_mat
		parent.add_child(dash_x)

func _place_city_pack(parent: Node3D) -> void:
	# Normalized 48m city blocks placed inside the 4 quadrants so roads stay 100% clear
	var quadrants := [
		{"pos": Vector3(36, 0, 36), "yaw": 0.0},
		{"pos": Vector3(-36, 0, -36), "yaw": 180.0},
	]
	for q in quadrants:
		var block := ModelUtils.load_city_block_normalized("res://models/city_pack.glb", 48.0, q["yaw"])
		block.position = q["pos"]
		parent.add_child(block)

func _build_perimeter_walls(parent: Node3D) -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.85, 0.35, 0.15)
	var bounds := [
		{"pos": Vector3(0, 0.7, 92), "size": Vector3(186, 1.4, 2)},
		{"pos": Vector3(0, 0.7, -92), "size": Vector3(186, 1.4, 2)},
		{"pos": Vector3(92, 0.7, 0), "size": Vector3(2, 1.4, 186)},
		{"pos": Vector3(-92, 0.7, 0), "size": Vector3(2, 1.4, 186)},
	]
	for b in bounds:
		var sb := StaticBody3D.new()
		sb.position = b["pos"]
		var col := CollisionShape3D.new()
		var shp := BoxShape3D.new()
		shp.size = b["size"]
		col.shape = shp
		sb.add_child(col)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b["size"]
		mi.mesh = bm
		mi.material_override = wall_mat
		sb.add_child(mi)
		parent.add_child(sb)

func _spawn_traffic() -> void:
	var models := [
		"res://models/taxi.glb",
		"res://models/ambulance.glb",
		"res://models/bmw_i8.glb",
	]
	var offsets := [0.0, 1.4, 2.8]
	for i in range(models.size()):
		var car := ModelUtils.load_glb_normalized(models[i], 4.3, 0.0)
		_traffic_root.add_child(car)
		_traffic_cars.append({
			"node": car,
			"t": offsets[i],
			"speed": 0.20 + float(i) * 0.03,
			"radius": 68.0
		})

func _spawn_pedestrians() -> void:
	var path := "res://models/pedestrian.glb"
	if not ResourceLoader.exists(path):
		return
	var spots := [
		{"pos": Vector3(9.5, 0, -24), "dir": 1.0},
		{"pos": Vector3(-9.5, 0, 18), "dir": -1.0},
		{"pos": Vector3(9.5, 0, 34), "dir": 1.0},
	]
	for s in spots:
		var ped := ModelUtils.load_pedestrian_normalized(path, 1.75)
		ped.position = s["pos"]
		if s["dir"] < 0.0:
			ped.rotation.y = PI
		_traffic_root.add_child(ped)
		_pedestrians.append({
			"node": ped,
			"origin_z": s["pos"].z,
			"dir": s["dir"],
		})

func start_mode(mode: String) -> void:
	current_mode = mode
	_mission_active = true
	_parking_hold = 0.0
	for c in _mission_root.get_children():
		c.queue_free()
	_cp_marker = null
	_parking_bay = null

	if mode == "checkpoints":
		_checkpoints = [
			Vector3(0, 0.1, 32),
			Vector3(0, 0.1, 70),
			Vector3(70, 0.1, 70),
			Vector3(70, 0.1, 0),
			Vector3(70, 0.1, -70),
			Vector3(0, 0.1, -70),
			Vector3(-70, 0.1, -70),
			Vector3(-70, 0.1, 0),
		]
		_cp_index = 0
		_mission_timer = 110.0
		_create_checkpoint_marker(_checkpoints[0])
		emit_signal("mission_updated", "Checkpoint 1 / 8", "Drive through the glowing cyan ring!")
	elif mode == "parking":
		_parking_pos = Vector3(11.0, 0.06, 36.0)
		_create_parking_bay(_parking_pos)
		emit_signal("mission_updated", "Parking Bay: 38m", "Park smoothly inside the green bay!")
	else:
		emit_signal("mission_updated", "Free Roam — City Open", "Cruise freely & watch for traffic!")

func _create_checkpoint_marker(pos: Vector3) -> void:
	_cp_marker = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.2
	cyl.bottom_radius = 4.2
	cyl.height = 0.5
	_cp_marker.mesh = cyl
	_cp_marker.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.9, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.85, 1.0)
	_cp_marker.material_override = mat
	_mission_root.add_child(_cp_marker)

func _create_parking_bay(pos: Vector3) -> void:
	_parking_bay = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4.4, 0.12, 7.2)
	_parking_bay.mesh = box
	_parking_bay.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.95, 0.45, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.85, 0.35)
	_parking_bay.material_override = mat
	_mission_root.add_child(_parking_bay)

func update_world(delta: float, player_pos: Vector3, player_speed_kmh: float) -> void:
	for tc in _traffic_cars:
		tc["t"] = fmod(tc["t"] + tc["speed"] * delta, 4.0)
		var t: float = tc["t"]
		var r: float = tc["radius"]
		var pos := Vector3.ZERO
		var yaw := 0.0
		if t < 1.0:
			pos = Vector3(lerpf(-r, r, t), 0.0, r)
			yaw = PI * 0.5
		elif t < 2.0:
			pos = Vector3(r, 0.0, lerpf(r, -r, t - 1.0))
			yaw = PI
		elif t < 3.0:
			pos = Vector3(lerpf(r, -r, t - 2.0), 0.0, -r)
			yaw = -PI * 0.5
		else:
			pos = Vector3(-r, 0.0, lerpf(-r, r, t - 3.0))
			yaw = 0.0
		var node: Node3D = tc["node"]
		node.position = pos
		node.rotation.y = yaw

	for p in _pedestrians:
		var node: Node3D = p["node"]
		node.position.z += p["dir"] * 1.35 * delta
		if absf(node.position.z - p["origin_z"]) > 18.0:
			p["dir"] *= -1.0
			node.rotation.y = 0.0 if p["dir"] > 0.0 else PI

	if not _mission_active:
		return

	if current_mode == "checkpoints" and _cp_marker != null:
		_mission_timer = maxf(0.0, _mission_timer - delta)
		var dist := player_pos.distance_to(_checkpoints[_cp_index])
		emit_signal("mission_updated", "CP %d/%d • %dm • %.0fs" % [_cp_index + 1, _checkpoints.size(), int(dist), _mission_timer], "")
		if dist < 5.5:
			_cp_index += 1
			if _cp_index >= _checkpoints.size():
				_mission_active = false
				var stars := 3 if _mission_timer > 35.0 else (2 if _mission_timer > 10.0 else 1)
				emit_signal("mission_completed", "Checkpoint Course Complete!", stars)
			else:
				_cp_marker.position = _checkpoints[_cp_index]
				emit_signal("mission_updated", "CP %d/%d" % [_cp_index + 1, _checkpoints.size()], "Checkpoint Cleared!")
	elif current_mode == "parking" and _parking_bay != null:
		var dist := Vector2(player_pos.x - _parking_pos.x, player_pos.z - _parking_pos.z).length()
		if dist < 2.9 and player_speed_kmh < 2.2:
			_parking_hold += delta
			emit_signal("mission_updated", "Hold Still... %.1fs" % (1.4 - _parking_hold), "")
			if _parking_hold >= 1.4:
				_mission_active = false
				emit_signal("mission_completed", "Perfect Parking!", 3)
		else:
			_parking_hold = 0.0
			emit_signal("mission_updated", "Parking Bay: %dm" % int(dist), "")
