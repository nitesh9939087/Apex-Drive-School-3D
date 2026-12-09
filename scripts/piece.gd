class_name CarromPiece
extends RigidBody2D

signal hit_sound(is_wall: bool, impact_speed: float)

enum PieceType { WHITE, BLACK, QUEEN, STRIKER }

var piece_type: PieceType = PieceType.WHITE
var radius: float = 16.5
var is_pocketed: bool = false
var _sprite: Sprite2D
var _col: CollisionShape2D
var _sound_cd: float = 0.0

func setup(ptype: PieceType, tex: Texture2D, rad: float) -> void:
	piece_type = ptype
	radius = rad

	gravity_scale = 0.0
	linear_damp = 1.42 if ptype != PieceType.STRIKER else 1.28
	angular_damp = 2.5
	mass = 1.0 if ptype != PieceType.STRIKER else 2.2
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = false

	var pm := PhysicsMaterial.new()
	pm.bounce = 0.86 if ptype != PieceType.STRIKER else 0.88
	pm.friction = 0.04
	physics_material_override = pm

	_col = CollisionShape2D.new()
	var shp := CircleShape2D.new()
	shp.radius = radius
	_col.shape = shp
	add_child(_col)

	_sprite = Sprite2D.new()
	_sprite.texture = tex
	var visual_d := radius * 2.18
	var tex_sz := float(tex.get_width()) if tex != null else 256.0
	_sprite.scale = Vector2.ONE * (visual_d / tex_sz)
	add_child(_sprite)

	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	_sound_cd = maxf(0.0, _sound_cd - delta)
	if not is_pocketed and linear_velocity.length() < 9.0 and linear_velocity.length() > 0.0:
		linear_velocity = Vector2.ZERO
		angular_velocity = 0.0

func _on_body_entered(body: Node) -> void:
	if is_pocketed or _sound_cd > 0.0:
		return
	var spd := linear_velocity.length()
	if body is RigidBody2D:
		spd = maxf(spd, (body as RigidBody2D).linear_velocity.length())
	if spd > 42.0:
		_sound_cd = 0.05
		emit_signal("hit_sound", body is StaticBody2D, spd)

func animate_pocket(pocket_pos: Vector2) -> void:
	is_pocketed = true
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	set_deferred("freeze", true)
	_col.set_deferred("disabled", true)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "position", pocket_pos, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector2(0.25, 0.25), 0.22)
	tw.tween_property(self, "modulate:a", 0.0, 0.22)
	tw.chain().tween_callback(func(): visible = false)

func restore_to_board(pos: Vector2) -> void:
	is_pocketed = false
	visible = true
	scale = Vector2.ONE
	modulate.a = 1.0
	position = pos
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	freeze = false
	_col.disabled = false
