class_name ModelUtils
extends RefCounted

static func load_glb_normalized(path: String, target_length: float = 4.4, extra_yaw_deg: float = 0.0) -> Node3D:
	var wrapper := Node3D.new()
	if not ResourceLoader.exists(path):
		push_warning("Model not found: " + path)
		return wrapper

	var packed := ResourceLoader.load(path)
	if packed == null or not (packed is PackedScene):
		push_warning("Failed to load PackedScene: " + path)
		return wrapper

	var instance: Node3D = packed.instantiate()
	wrapper.add_child(instance)

	var aabb := _compute_aabb(wrapper)
	if aabb.size.length() < 0.001:
		return wrapper

	# Orient longest horizontal axis along +Z (Godot VehicleBody3D forward)
	if aabb.size.x > aabb.size.z * 1.15:
		instance.rotate_y(PI * 0.5)
		aabb = _compute_aabb(wrapper)

	if absf(extra_yaw_deg) > 0.01:
		instance.rotate_y(deg_to_rad(extra_yaw_deg))
		aabb = _compute_aabb(wrapper)

	var max_horiz := maxf(aabb.size.x, aabb.size.z)
	if max_horiz > 0.001:
		var s := target_length / max_horiz
		instance.scale = Vector3.ONE * s
		aabb = _compute_aabb(wrapper)

	# Now aabb is in wrapper-local (scaled & rotated) space: center X/Z and rest bottom at Y = 0
	var center := aabb.get_center()
	instance.position -= Vector3(center.x, aabb.position.y, center.z)
	return wrapper

static func load_city_block_normalized(path: String, target_span: float = 54.0, extra_yaw_deg: float = 0.0) -> Node3D:
	var wrapper := Node3D.new()
	if not ResourceLoader.exists(path):
		return wrapper
	var packed := ResourceLoader.load(path)
	if packed == null or not (packed is PackedScene):
		return wrapper

	var instance: Node3D = packed.instantiate()
	wrapper.add_child(instance)

	var aabb := _compute_aabb(wrapper)
	var max_horiz := maxf(aabb.size.x, aabb.size.z)
	if max_horiz > 0.001:
		var s := target_span / max_horiz
		instance.scale = Vector3.ONE * s
	if absf(extra_yaw_deg) > 0.01:
		instance.rotate_y(deg_to_rad(extra_yaw_deg))

	aabb = _compute_aabb(wrapper)
	var center := aabb.get_center()
	instance.position -= Vector3(center.x, aabb.position.y, center.z)
	return wrapper

static func load_pedestrian_normalized(path: String, target_height: float = 1.75) -> Node3D:
	var wrapper := Node3D.new()
	if not ResourceLoader.exists(path):
		return wrapper
	var packed := ResourceLoader.load(path)
	if packed == null or not (packed is PackedScene):
		return wrapper

	var instance: Node3D = packed.instantiate()
	wrapper.add_child(instance)

	var aabb := _compute_aabb(wrapper)
	if aabb.size.y > 0.001:
		var s := target_height / aabb.size.y
		instance.scale = Vector3.ONE * s
		aabb = _compute_aabb(wrapper)

	var center := aabb.get_center()
	instance.position -= Vector3(center.x, aabb.position.y, center.z)

	var anim_player := _find_animation_player(instance)
	if anim_player != null:
		var anims := anim_player.get_animation_list()
		if anims.size() > 0:
			var anim_name := anims[0]
			var anim := anim_player.get_animation(anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			anim_player.play(anim_name)

	return wrapper

static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

static func _compute_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var has_bounds := false
	var stack: Array[Dictionary] = [{"node": root, "xform": Transform3D.IDENTITY}]

	while stack.size() > 0:
		var item: Dictionary = stack.pop_back()
		var n: Node = item["node"]
		var xf: Transform3D = item["xform"]

		if n is Node3D and n != root:
			xf = xf * (n as Node3D).transform

		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				var local_aabb := mi.mesh.get_aabb()
				var world_aabb := xf * local_aabb
				if not has_bounds:
					result = world_aabb
					has_bounds = true
				else:
					result = result.merge(world_aabb)

		for child in n.get_children():
			stack.append({"node": child, "xform": xf})

	return result
