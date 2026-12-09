class_name CityBuilder
extends Node3D

signal mission_updated(info_text: String, toast_text: String)
signal mission_completed(title: String, stars: int, reward_coins: int)
signal score_penalty(points: int, reason: String)
signal coins_collected(amount: int)

var _traffic_root: Node3D
var _mission_root: Node3D
var _traffic_cars: Array[Dictionary] = []
var _pedestrians: Array[Dictionary] = []
var _boost_pads: Array[Vector3] = []
var _coin_nodes: Array[Dictionary] = []
var _street_lamps: Array[OmniLight3D] = []
var _window_mats: Array[StandardMaterial3D] = []
var _boost_cooldown: float = 0.0

# Traffic light cycle (0=Green, 1=Yellow, 2=Red)
var traffic_light_phase: int = 0
var _tl_timer: float = 0.0
var _tl_bulbs: Array[Dictionary] = []
var _red_light_cooldown: float = 0.0
var _overspeed_cooldown: float = 0.0

var current_mode: String = "free"
var _checkpoints: Array[Vector3] = []
var _cp_index: int = 0
var _cp_marker: MeshInstance3D
var _parking_bay: MeshInstance3D
var _parking_pos: Vector3 = Vector3(11.0, 0.06, 36.0)
var _parking_hold: float = 0.0
var _mission_timer: float = 0.0
var _mission_active: bool = false
var _rules_score: int = 100

func build_world(city_root: Node3D, traffic_root: Node3D, mission_root: Node3D) -> void:
	_traffic_root = traffic_root
	_mission_root = mission_root

	_build_ground_and_roads(city_root)
	_build_city_skyline(city_root)
	_build_trees_and_lamps(city_root)
	_build_traffic_lights(city_root)
	_build_ramps_and_boosts(city_root)
	_build_collectible_coins(city_root)
	_build_perimeter_walls(city_root)
	_spawn_traffic()
	_spawn_pedestrians()

func set_night_lighting(is_night: bool) -> void:
	for lamp in _street_lamps:
		lamp.visible = is_night
	for wm in _window_mats:
		wm.emission_energy_multiplier = 1.6 if is_night else 0.18

func get_traffic_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for tc in _traffic_cars:
		pts.append((tc["node"] as Node3D).global_position)
	return pts

func get_active_target() -> Vector3:
	if current_mode == "checkpoints" and _cp_marker != null:
		return _cp_marker.global_position
	if current_mode == "parking" and _parking_bay != null:
		return _parking_bay.global_position
	if current_mode == "rules" and _cp_marker != null:
		return _cp_marker.global_position
	return Vector3.INF

func _make_window_texture(base_col: Color, lit_col: Color) -> ImageTexture:
	var img := Image.create_empty(128, 256, false, Image.FORMAT_RGBA8)
	img.fill(base_col)
	for row in range(2, 15):
		for col in range(1, 7):
			var lit := ((row * 7 + col * 13) % 5) != 0
			var c := lit_col if lit else base_col.darkened(0.45)
			var rx := col * 16 + 2
			var ry := row * 16 + 3
			for y in range(ry, min(ry + 10, 256)):
				for x in range(rx, min(rx + 10, 128)):
					img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _make_asphalt_texture() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var n := float((x * 37 + y * 91) % 17) / 255.0
			var v := 0.13 + n
			img.set_pixel(x, y, Color(v, v + 0.005, v + 0.015, 1.0))
	return ImageTexture.create_from_image(img)

func _build_ground_and_roads(parent: Node3D) -> void:
	var ground_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	ground_mesh.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.13, 0.24, 0.15)
	ground_mat.roughness = 0.96
	ground_mesh.material_override = ground_mat
	parent.add_child(ground_mesh)

	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_texture = _make_asphalt_texture()
	road_mat.uv1_scale = Vector3(16, 16, 1)
	road_mat.roughness = 0.85

	var sidewalk_mat := StandardMaterial3D.new()
	sidewalk_mat.albedo_color = Color(0.32, 0.34, 0.38)
	sidewalk_mat.roughness = 0.92

	var yellow_mat := StandardMaterial3D.new()
	yellow_mat.albedo_color = Color(0.98, 0.80, 0.18)
	yellow_mat.emission_enabled = true
	yellow_mat.emission = Color(0.35, 0.25, 0.02)

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.92, 0.94, 0.96)

	var segments := [
		{"pos": Vector3(0, 0.02, 0), "size": Vector3(16, 0.02, 180)},
		{"pos": Vector3(0, 0.025, 0), "size": Vector3(180, 0.02, 16)},
		{"pos": Vector3(70, 0.02, 0), "size": Vector3(14, 0.02, 152)},
		{"pos": Vector3(-70, 0.02, 0), "size": Vector3(14, 0.02, 152)},
		{"pos": Vector3(0, 0.02, 70), "size": Vector3(152, 0.02, 14)},
		{"pos": Vector3(0, 0.02, -70), "size": Vector3(152, 0.02, 14)},
	]

	for seg in segments:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = seg["size"]
		m.mesh = box
		m.position = seg["pos"]
		m.material_override = road_mat
		parent.add_child(m)

	# Concrete plazas with raised sidewalks
	for bc in [Vector3(36, 0.06, 36), Vector3(-36, 0.06, 36), Vector3(36, 0.06, -36), Vector3(-36, 0.06, -36)]:
		var sw := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(53, 0.12, 53)
		sw.mesh = bm
		sw.position = bc
		sw.material_override = sidewalk_mat
		parent.add_child(sw)

	# Center dashed lines & zebra crosswalks at (0,0) intersection
	for i in range(-8, 9):
		if abs(i) < 2:
			continue
		var dash_z := MeshInstance3D.new()
		var b1 := BoxMesh.new()
		b1.size = Vector3(0.32, 0.03, 4.2)
		dash_z.mesh = b1
		dash_z.position = Vector3(0, 0.035, float(i) * 9.5)
		dash_z.material_override = yellow_mat
		parent.add_child(dash_z)

		var dash_x := MeshInstance3D.new()
		var b2 := BoxMesh.new()
		b2.size = Vector3(4.2, 0.03, 0.32)
		dash_x.mesh = b2
		dash_x.position = Vector3(float(i) * 9.5, 0.035, 0)
		dash_x.material_override = yellow_mat
		parent.add_child(dash_x)

	# Zebra crosswalks around central intersection
	for s in range(-5, 6, 2):
		for zpos in [-9.5, 9.5]:
			var zm := MeshInstance3D.new()
			var zb := BoxMesh.new()
			zb.size = Vector3(0.85, 0.035, 2.8)
			zm.mesh = zb
			zm.position = Vector3(float(s) * 1.15, 0.036, zpos)
			zm.material_override = white_mat
			parent.add_child(zm)
		for xpos in [-9.5, 9.5]:
			var xm := MeshInstance3D.new()
			var xb := BoxMesh.new()
			xb.size = Vector3(2.8, 0.035, 0.85)
			xm.mesh = xb
			xm.position = Vector3(xpos, 0.036, float(s) * 1.15)
			xm.material_override = white_mat
			parent.add_child(xm)

func _build_city_skyline(parent: Node3D) -> void:
	var palettes := [
		{"base": Color(0.18, 0.22, 0.30), "lit": Color(0.75, 0.90, 1.0)},
		{"base": Color(0.24, 0.25, 0.30), "lit": Color(1.0, 0.88, 0.62)},
		{"base": Color(0.22, 0.28, 0.34), "lit": Color(0.65, 0.95, 0.92)},
		{"base": Color(0.28, 0.22, 0.22), "lit": Color(1.0, 0.82, 0.55)},
	]

	var b_mats: Array[StandardMaterial3D] = []
	for pal in palettes:
		var tex := _make_window_texture(pal["base"], pal["lit"])
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission_energy_multiplier = 0.18
		mat.roughness = 0.45
		mat.metallic = 0.25
		b_mats.append(mat)
		_window_mats.append(mat)

	var offsets := [Vector2(-12.5, -12.5), Vector2(12.5, -12.5), Vector2(-12.5, 12.5), Vector2(12.5, 12.5)]
	var quadrants := [Vector2(36, 36), Vector2(-36, 36), Vector2(36, -36), Vector2(-36, -36)]

	var idx := 0
	for q in quadrants:
		for off in offsets:
			var h := 16.0 + float((idx * 9) % 28)
			var w := 13.5 + float((idx * 3) % 4)
			var pos := Vector3(q.x + off.x, h * 0.5, q.y + off.y)

			var sb := StaticBody3D.new()
			sb.position = pos
			var col := CollisionShape3D.new()
			var shp := BoxShape3D.new()
			shp.size = Vector3(w, h, w)
			col.shape = shp
			sb.add_child(col)

			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(w, h, w)
			mi.mesh = bm
			mi.material_override = b_mats[idx % b_mats.size()]
			sb.add_child(mi)

			# Rooftop penthouse cap
			var cap := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(w * 0.6, 1.8, w * 0.6)
			cap.mesh = cm
			cap.position = Vector3(0, h * 0.5 + 0.9, 0)
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = Color(0.14, 0.16, 0.2)
			cap.material_override = cmat
			sb.add_child(cap)

			parent.add_child(sb)
			idx += 1

func _build_trees_and_lamps(parent: Node3D) -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.22, 0.24, 0.28)
	pole_mat.metallic = 0.7

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.92, 0.72)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.88, 0.6)
	bulb_mat.emission_energy_multiplier = 2.0

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.20, 0.12)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.14, 0.42, 0.20)

	var lamp_spots := [
		Vector3(9.5, 0, 22), Vector3(-9.5, 0, 22),
		Vector3(9.5, 0, -22), Vector3(-9.5, 0, -22),
		Vector3(24, 0, 9.5), Vector3(-24, 0, -9.5),
		Vector3(58, 0, 58), Vector3(-58, 0, -58),
	]
	for p in lamp_spots:
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.10
		cyl.bottom_radius = 0.14
		cyl.height = 6.2
		pole.mesh = cyl
		pole.position = p + Vector3(0, 3.1, 0)
		pole.material_override = pole_mat
		parent.add_child(pole)

		var head := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.55, 0.2, 0.55)
		head.mesh = hb
		head.position = p + Vector3(0, 6.2, 0)
		head.material_override = bulb_mat
		parent.add_child(head)

		var light := OmniLight3D.new()
		light.position = p + Vector3(0, 5.7, 0)
		light.light_color = Color(1.0, 0.9, 0.7)
		light.omni_range = 20.0
		light.light_energy = 2.4
		light.visible = false
		parent.add_child(light)
		_street_lamps.append(light)

	# Roadside stylized trees
	for z in [-48, -32, -16, 16, 32, 48]:
		for x in [-11.5, 11.5]:
			var tr := MeshInstance3D.new()
			var tc := CylinderMesh.new()
			tc.top_radius = 0.22
			tc.bottom_radius = 0.30
			tc.height = 2.4
			tr.mesh = tc
			tr.position = Vector3(x, 1.2, float(z))
			tr.material_override = trunk_mat
			parent.add_child(tr)

			var lf := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 1.65
			sp.height = 2.8
			lf.mesh = sp
			lf.position = Vector3(x, 3.4, float(z))
			lf.material_override = leaf_mat
			parent.add_child(lf)

func _build_traffic_lights(parent: Node3D) -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.15, 0.16, 0.18)

	for corner in [Vector3(9.2, 0, 9.2), Vector3(-9.2, 0, -9.2)]:
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.12
		cyl.bottom_radius = 0.15
		cyl.height = 5.4
		pole.mesh = cyl
		pole.position = corner + Vector3(0, 2.7, 0)
		pole.material_override = pole_mat
		parent.add_child(pole)

		var housing := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.6, 1.6, 0.6)
		housing.mesh = hb
		housing.position = corner + Vector3(0, 4.9, 0)
		housing.material_override = pole_mat
		parent.add_child(housing)

		var bulb_entry := {}
		var defs := [
			{"k": "red", "y": 5.35, "col": Color(1.0, 0.12, 0.12)},
			{"k": "yellow", "y": 4.90, "col": Color(1.0, 0.80, 0.1)},
			{"k": "green", "y": 4.45, "col": Color(0.1, 0.95, 0.35)},
		]
		for d in defs:
			var b := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.22
			b.mesh = sm
			b.position = corner + Vector3(0, d["y"], 0)
			var bm := StandardMaterial3D.new()
			bm.albedo_color = d["col"]
			bm.emission_enabled = true
			bm.emission = d["col"]
			bm.emission_energy_multiplier = 3.2
			b.material_override = bm
			parent.add_child(b)
			bulb_entry[d["k"]] = b
		_tl_bulbs.append(bulb_entry)

func _build_ramps_and_boosts(parent: Node3D) -> void:
	var ramp := StaticBody3D.new()
	ramp.position = Vector3(-4.0, 0.6, 24.0)
	ramp.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
	var col := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = Vector3(5.0, 0.4, 8.5)
	col.shape = shp
	ramp.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5.0, 0.4, 8.5)
	mi.mesh = bm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.95, 0.52, 0.08)
	mi.material_override = rmat
	ramp.add_child(mi)
	parent.add_child(ramp)

	var pads := [Vector3(-4.0, 0.05, 11.0), Vector3(0.0, 0.05, -28.0), Vector3(70.0, 0.05, 25.0)]
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.1, 0.9, 1.0)
	pmat.emission_enabled = true
	pmat.emission = Color(0.1, 0.9, 1.0)
	pmat.emission_energy_multiplier = 2.0
	for p in pads:
		_boost_pads.append(p)
		var pm := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(3.8, 0.06, 5.2)
		pm.mesh = pbox
		pm.position = p
		pm.material_override = pmat
		parent.add_child(pm)

func _build_collectible_coins(parent: Node3D) -> void:
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 0.82, 0.15)
	cmat.metallic = 0.85
	cmat.roughness = 0.2
	cmat.emission_enabled = true
	cmat.emission = Color(0.5, 0.35, 0.02)

	var spots := [
		Vector3(0, 1.1, 18), Vector3(0, 1.1, 45), Vector3(35, 1.1, 70),
		Vector3(70, 1.1, 35), Vector3(70, 1.1, -35), Vector3(-35, 1.1, -70),
		Vector3(-70, 1.1, 0), Vector3(0, 1.1, -45),
	]
	for sp in spots:
		var cm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.75
		cyl.bottom_radius = 0.75
		cyl.height = 0.18
		cm.mesh = cyl
		cm.position = sp
		cm.rotation_degrees = Vector3(90, 0, 0)
		cm.material_override = cmat
		parent.add_child(cm)
		_coin_nodes.append({"node": cm, "active": true, "respawn": 0.0})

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
		"res://models/velar.glb",
	]
	var offsets := [0.0, 1.0, 2.0, 3.0]
	for i in range(models.size()):
		var car := ModelUtils.load_glb_normalized(models[i], 4.3, 0.0)
		_traffic_root.add_child(car)
		_traffic_cars.append({
			"node": car,
			"t": offsets[i],
			"speed": 0.20 + float(i % 2) * 0.04,
			"radius": 68.0
		})

func _spawn_pedestrians() -> void:
	var path := "res://models/pedestrian.glb"
	if not ResourceLoader.exists(path):
		return
	var spots := [
		{"pos": Vector3(10.0, 0.12, -24), "dir": 1.0},
		{"pos": Vector3(-10.0, 0.12, 18), "dir": -1.0},
		{"pos": Vector3(10.0, 0.12, 34), "dir": 1.0},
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
	_rules_score = 100
	for c in _mission_root.get_children():
		c.queue_free()
	_cp_marker = null
	_parking_bay = null

	if mode == "checkpoints":
		_checkpoints = [
			Vector3(0, 0.1, 32), Vector3(0, 0.1, 70), Vector3(70, 0.1, 70),
			Vector3(70, 0.1, 0), Vector3(70, 0.1, -70), Vector3(0, 0.1, -70),
			Vector3(-70, 0.1, -70), Vector3(-70, 0.1, 0),
		]
		_cp_index = 0
		_mission_timer = 110.0
		_create_checkpoint_marker(_checkpoints[0])
		emit_signal("mission_updated", "CP 1/8 • 110s", "Race through all 8 cyan checkpoints!")
	elif mode == "parking":
		_parking_pos = Vector3(11.0, 0.06, 38.0)
		_create_parking_bay(_parking_pos)
		emit_signal("mission_updated", "Parking Bay • 38m", "Park smoothly inside the green bay!")
	elif mode == "rules":
		_checkpoints = [Vector3(0, 0.1, 55), Vector3(70, 0.1, 55), Vector3(70, 0.1, -55)]
		_cp_index = 0
		_create_checkpoint_marker(_checkpoints[0])
		emit_signal("mission_updated", "License Test • Score: 100", "Stay under 65 KM/H & stop on RED lights!")
	else:
		emit_signal("mission_updated", "Free Roam • Open City", "Collect gold coins, drift & hit boost pads!")

func _create_checkpoint_marker(pos: Vector3) -> void:
	_cp_marker = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.2
	cyl.bottom_radius = 4.2
	cyl.height = 0.55
	_cp_marker.mesh = cyl
	_cp_marker.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.9, 1.0, 0.72)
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

	# Corner traffic cones
	var cone_mat := StandardMaterial3D.new()
	cone_mat.albedo_color = Color(1.0, 0.4, 0.05)
	for cx in [-2.6, 2.6]:
		for cz in [-4.0, 4.0]:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.06
			cm.bottom_radius = 0.28
			cm.height = 0.75
			cone.mesh = cm
			cone.position = pos + Vector3(cx, 0.38, cz)
			cone.material_override = cone_mat
			_mission_root.add_child(cone)

func update_world(delta: float, player_car: PlayerCar) -> void:
	var player_pos := player_car.global_position
	var player_speed_kmh := player_car.get_speed_kmh()

	# Traffic Light cycle: 8s Green, 2s Yellow, 7s Red
	_tl_timer = fmod(_tl_timer + delta, 17.0)
	if _tl_timer < 8.0:
		traffic_light_phase = 0
	elif _tl_timer < 10.0:
		traffic_light_phase = 1
	else:
		traffic_light_phase = 2

	for b in _tl_bulbs:
		(b["green"] as MeshInstance3D).visible = (traffic_light_phase == 0)
		(b["yellow"] as MeshInstance3D).visible = (traffic_light_phase == 1)
		(b["red"] as MeshInstance3D).visible = (traffic_light_phase == 2)

	# Boost pads
	_boost_cooldown = maxf(0.0, _boost_cooldown - delta)
	if _boost_cooldown <= 0.0:
		for bp in _boost_pads:
			if player_pos.distance_to(bp) < 4.2:
				player_car.apply_boost_impulse()
				_boost_cooldown = 1.2
				emit_signal("mission_updated", "", "TURBO BOOST +25 NITRO!")
				break

	# Collectible coins
	for c in _coin_nodes:
		var node: MeshInstance3D = c["node"]
		if c["active"]:
			node.rotate_y(2.4 * delta)
			if player_pos.distance_to(node.global_position) < 3.4:
				c["active"] = false
				c["respawn"] = 18.0
				node.visible = false
				emit_signal("coins_collected", 50)
		else:
			c["respawn"] -= delta
			if c["respawn"] <= 0.0:
				c["active"] = true
				node.visible = true

	# AI Traffic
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

	# Pedestrians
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
				emit_signal("mission_completed", "Checkpoint Course Complete!", stars, stars * 150)
			else:
				_cp_marker.position = _checkpoints[_cp_index]
				emit_signal("mission_updated", "CP %d/%d" % [_cp_index + 1, _checkpoints.size()], "Checkpoint Cleared! +50 Coins")
				emit_signal("coins_collected", 50)
	elif current_mode == "parking" and _parking_bay != null:
		var dist := Vector2(player_pos.x - _parking_pos.x, player_pos.z - _parking_pos.z).length()
		if dist < 2.9 and player_speed_kmh < 2.2:
			_parking_hold += delta
			emit_signal("mission_updated", "Hold Still... %.1fs" % (1.4 - _parking_hold), "")
			if _parking_hold >= 1.4:
				_mission_active = false
				emit_signal("mission_completed", "Perfect Parking!", 3, 300)
		else:
			_parking_hold = 0.0
			emit_signal("mission_updated", "Parking Bay • %dm" % int(dist), "")
	elif current_mode == "rules" and _cp_marker != null:
		_overspeed_cooldown = maxf(0.0, _overspeed_cooldown - delta)
		_red_light_cooldown = maxf(0.0, _red_light_cooldown - delta)
		if player_speed_kmh > 68.0 and _overspeed_cooldown <= 0.0:
			_rules_score = max(0, _rules_score - 10)
			_overspeed_cooldown = 3.0
			emit_signal("score_penalty", 10, "OVERSPEED! Limit 65 KM/H (-10)")
		if traffic_light_phase == 2 and player_pos.length() < 8.5 and player_speed_kmh > 10.0 and _red_light_cooldown <= 0.0:
			_rules_score = max(0, _rules_score - 20)
			_red_light_cooldown = 4.0
			emit_signal("score_penalty", 20, "RED LIGHT VIOLATION! (-20)")

		var dist := player_pos.distance_to(_checkpoints[_cp_index])
		emit_signal("mission_updated", "License Test • Score %d • %dm" % [_rules_score, int(dist)], "")
		if dist < 5.5:
			_cp_index += 1
			if _cp_index >= _checkpoints.size():
				_mission_active = false
				var stars := 3 if _rules_score >= 90 else (2 if _rules_score >= 70 else 1)
				emit_signal("mission_completed", "Driving License Earned! (%d/100)" % _rules_score, stars, stars * 200)
			else:
				_cp_marker.position = _checkpoints[_cp_index]
				emit_signal("mission_updated", "", "Waypoint %d Cleared!" % _cp_index)
