extends Node2D

const BOARD_CENTER := Vector2(360.0, 615.0)
const BOARD_SIZE := 660.0
const HALF_WELL := 274.0
const POCKET_OFF := 251.0
const POCKET_CAPTURE_R := 27.5
const BASELINE_Y := 180.5
const BASELINE_X_LIMIT := 170.0
const COIN_R := 16.5
const STRIKER_R := 21.5
const MAX_PULL := 155.0
const MAX_SHOT_IMPULSE := 2350.0

enum State { MENU, AIMING, AI_THINKING, MOVING, GAME_OVER }

var state: State = State.MENU
var vs_ai: bool = true
var freestyle_mode: bool = true # true=Freestyle (120pts), false=Classic (White vs Black)
var sound_enabled: bool = true

var current_player: int = 0 # 0 = Bottom (P1), 1 = Top (P2 / AI)
var scores: Array[int] = [0, 0]
var queen_owner: int = -1 # -1 on board, 0/1 pocketed & covered
var queen_pending_cover_by: int = -1
var queen_pocketed_this_turn: bool = false
var striker_foul_this_turn: bool = false
var own_coin_pocketed_this_turn: bool = false
var pocketed_this_turn: Array[CarromPiece] = []

var board_root: Node2D
var aim_overlay: AimOverlay
var striker: CarromPiece
var coins: Array[CarromPiece] = []
var pockets: Array[Vector2] = [
	Vector2(-POCKET_OFF, -POCKET_OFF),
	Vector2(POCKET_OFF, -POCKET_OFF),
	Vector2(-POCKET_OFF, POCKET_OFF),
	Vector2(POCKET_OFF, POCKET_OFF),
]

var tex_table: Texture2D
var tex_board: Texture2D
var tex_white: Texture2D
var tex_black: Texture2D
var tex_queen: Texture2D
var tex_striker: Texture2D

var sfx_clack: AudioStreamPlayer
var sfx_wall: AudioStreamPlayer
var sfx_shoot: AudioStreamPlayer
var sfx_pocket: AudioStreamPlayer
var sfx_win: AudioStreamPlayer

# Aiming touch tracking
var is_dragging_aim: bool = false
var aim_finger: int = -1
var drag_current_local: Vector2 = Vector2.ZERO
var settle_timer: float = 0.0

# AI state
var ai_timer: float = 0.0
var ai_stage: int = 0
var ai_target_x: float = 0.0
var ai_shot_dir: Vector2 = Vector2.DOWN
var ai_shot_power: float = 0.7

# UI Nodes
var ui_layer: CanvasLayer
var menu_panel: Control
var hud_panel: Control
var win_panel: Control
var slider_p1: HSlider
var slider_p2: HSlider
var p1_card: PanelContainer
var p2_card: PanelContainer
var p1_score_lbl: Label
var p2_score_lbl: Label
var p1_name_lbl: Label
var p2_name_lbl: Label
var turn_lbl: Label
var toast_lbl: Label
var mode_btn_free: Button
var mode_btn_classic: Button
var sound_btn: Button
var win_title_lbl: Label
var win_sub_lbl: Label
var _toast_timer: float = 0.0

func _ready() -> void:
	_load_assets()
	_setup_audio()
	_build_table_and_board()
	_build_ui()
	_show_menu()

func _load_assets() -> void:
	tex_table = load("res://assets/textures/table_bg.png")
	tex_board = load("res://assets/textures/board_bg.png")
	tex_white = load("res://assets/textures/coin_white.png")
	tex_black = load("res://assets/textures/coin_black.png")
	tex_queen = load("res://assets/textures/coin_queen.png")
	tex_striker = load("res://assets/textures/striker.png")

func _setup_audio() -> void:
	sfx_clack = _make_sfx("res://assets/audio/clack.wav", -4.0)
	sfx_wall = _make_sfx("res://assets/audio/wall.wav", -5.0)
	sfx_shoot = _make_sfx("res://assets/audio/shoot.wav", -3.0)
	sfx_pocket = _make_sfx("res://assets/audio/pocket.wav", -2.0)
	sfx_win = _make_sfx("res://assets/audio/win.wav", -2.0)

func _make_sfx(path: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = vol_db
	add_child(p)
	return p

func _play_sfx(p: AudioStreamPlayer, pitch: float = 1.0) -> void:
	if sound_enabled and p != null and p.stream != null:
		p.pitch_scale = pitch
		p.play()

func _build_table_and_board() -> void:
	var bg := Sprite2D.new()
	bg.texture = tex_table
	bg.position = Vector2(360, 640)
	add_child(bg)

	board_root = Node2D.new()
	board_root.position = BOARD_CENTER
	add_child(board_root)

	var board_sp := Sprite2D.new()
	board_sp.texture = tex_board
	var sc := BOARD_SIZE / float(tex_board.get_width())
	board_sp.scale = Vector2(sc, sc)
	board_root.add_child(board_sp)

	# 4 Physics Cushion Walls around the inner well
	var wall_pm := PhysicsMaterial.new()
	wall_pm.bounce = 0.84
	wall_pm.friction = 0.05

	var wall_t := 48.0
	var wall_len := HALF_WELL * 2.0 + wall_t * 2.0
	var defs := [
		{"pos": Vector2(0, -HALF_WELL - wall_t * 0.5), "sz": Vector2(wall_len, wall_t)},
		{"pos": Vector2(0, HALF_WELL + wall_t * 0.5), "sz": Vector2(wall_len, wall_t)},
		{"pos": Vector2(-HALF_WELL - wall_t * 0.5, 0), "sz": Vector2(wall_t, wall_len)},
		{"pos": Vector2(HALF_WELL + wall_t * 0.5, 0), "sz": Vector2(wall_t, wall_len)},
	]
	for d in defs:
		var wb := StaticBody2D.new()
		wb.position = d["pos"]
		wb.physics_material_override = wall_pm
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = d["sz"]
		cs.shape = rs
		wb.add_child(cs)
		board_root.add_child(wb)

	aim_overlay = AimOverlay.new()
	aim_overlay.z_index = 20
	board_root.add_child(aim_overlay)

	striker = CarromPiece.new()
	striker.setup(CarromPiece.PieceType.STRIKER, tex_striker, STRIKER_R)
	striker.z_index = 10
	striker.hit_sound.connect(_on_piece_hit)
	board_root.add_child(striker)
	striker.visible = false

func _spawn_rack() -> void:
	for c in coins:
		c.queue_free()
	coins.clear()

	# Center Queen
	_add_coin(CarromPiece.PieceType.QUEEN, tex_queen, Vector2.ZERO)

	# Inner ring of 6 coins (alternating White / Black)
	var d1 := COIN_R * 2.04
	for i in range(6):
		var ang := i * PI / 3.0
		var pos := Vector2(cos(ang), sin(ang)) * d1
		var is_w := (i % 2 == 0)
		_add_coin(CarromPiece.PieceType.WHITE if is_w else CarromPiece.PieceType.BLACK, tex_white if is_w else tex_black, pos)

	# Outer ring of 12 coins (authentic Carrom hex pattern)
	var d2 := d1 * 2.0
	var d_mid := d1 * 1.732
	for i in range(6):
		var ang_c := i * PI / 3.0
		var pos_c := Vector2(cos(ang_c), sin(ang_c)) * d2
		_add_coin(CarromPiece.PieceType.WHITE, tex_white, pos_c)

		var ang_m := ang_c + PI / 6.0
		var pos_m := Vector2(cos(ang_m), sin(ang_m)) * d_mid
		_add_coin(CarromPiece.PieceType.BLACK, tex_black, pos_m)

func _add_coin(ptype: CarromPiece.PieceType, tex: Texture2D, pos: Vector2) -> void:
	var piece := CarromPiece.new()
	piece.setup(ptype, tex, COIN_R)
	piece.position = pos
	piece.z_index = 5
	piece.hit_sound.connect(_on_piece_hit)
	board_root.add_child(piece)
	coins.append(piece)

func _on_piece_hit(is_wall: bool, impact_speed: float) -> void:
	var pitch := clampf(0.88 + (impact_speed / 1200.0) * 0.25, 0.85, 1.18)
	if is_wall:
		_play_sfx(sfx_wall, pitch)
	else:
		_play_sfx(sfx_clack, pitch)

func _start_match(play_vs_ai: bool) -> void:
	vs_ai = play_vs_ai
	scores = [0, 0]
	current_player = 0
	queen_owner = -1
	queen_pending_cover_by = -1
	_spawn_rack()

	menu_panel.visible = false
	win_panel.visible = false
	hud_panel.visible = true
	p1_name_lbl.text = "YOU (WHITE)" if not freestyle_mode else "YOU"
	p2_name_lbl.text = ("PRO AI (BLACK)" if not freestyle_mode else "PRO AI") if vs_ai else ("PLAYER 2 (BLACK)" if not freestyle_mode else "PLAYER 2")
	_update_hud_scores()
	_begin_turn(0)

func _begin_turn(player_idx: int) -> void:
	current_player = player_idx
	is_dragging_aim = false
	aim_finger = -1
	pocketed_this_turn.clear()
	queen_pocketed_this_turn = false
	striker_foul_this_turn = false
	own_coin_pocketed_this_turn = false

	var base_y := BASELINE_Y if current_player == 0 else -BASELINE_Y
	var start_x := _find_clear_baseline_x(0.0, base_y)
	striker.restore_to_board(Vector2(start_x, base_y))
	striker.freeze = true

	slider_p1.visible = (current_player == 0)
	slider_p2.visible = (current_player == 1 and not vs_ai)
	slider_p1.set_value_no_signal(start_x)
	slider_p2.set_value_no_signal(start_x)

	_highlight_active_player()

	if current_player == 1 and vs_ai:
		state = State.AI_THINKING
		ai_stage = 0
		ai_timer = 0.55
		turn_lbl.text = "PRO AI IS THINKING..."
		aim_overlay.show_aim = false
		aim_overlay.show_ready_ring = false
		aim_overlay.queue_redraw()
		_plan_ai_shot()
	else:
		state = State.AIMING
		turn_lbl.text = "YOUR TURN — DRAG STRIKER TO SHOOT" if current_player == 0 else "PLAYER 2 TURN — DRAG STRIKER"
		_update_aim_overlay()

func _find_clear_baseline_x(preferred_x: float, base_y: float) -> float:
	if _is_striker_pos_clear(Vector2(preferred_x, base_y)):
		return preferred_x
	for step in range(1, 22):
		var dx := float(step) * 14.0
		if preferred_x + dx <= BASELINE_X_LIMIT and _is_striker_pos_clear(Vector2(preferred_x + dx, base_y)):
			return preferred_x + dx
		if preferred_x - dx >= -BASELINE_X_LIMIT and _is_striker_pos_clear(Vector2(preferred_x - dx, base_y)):
			return preferred_x - dx
	return clampf(preferred_x, -BASELINE_X_LIMIT, BASELINE_X_LIMIT)

func _is_striker_pos_clear(pos: Vector2) -> bool:
	var min_d := STRIKER_R + COIN_R + 2.0
	for c in coins:
		if not c.is_pocketed and c.position.distance_to(pos) < min_d:
			return false
	return true

func _fire_striker(dir: Vector2, power_ratio: float) -> void:
	striker.freeze = false
	striker.linear_velocity = Vector2.ZERO
	striker.apply_central_impulse(dir.normalized() * (MAX_SHOT_IMPULSE * clampf(power_ratio, 0.12, 1.0)))
	state = State.MOVING
	settle_timer = 0.35
	is_dragging_aim = false
	aim_overlay.show_aim = false
	aim_overlay.show_ready_ring = false
	aim_overlay.queue_redraw()
	slider_p1.visible = false
	slider_p2.visible = false
	_play_sfx(sfx_shoot, 0.95 + power_ratio * 0.2)

func _plan_ai_shot() -> void:
	var base_y := -BASELINE_Y
	var best_score := -9999.0
	var best_x := 0.0
	var best_dir := Vector2.DOWN
	var best_pwr := 0.72

	for c in coins:
		if c.is_pocketed:
			continue
		if not freestyle_mode and c.piece_type == CarromPiece.PieceType.WHITE:
			continue
		# Prefer bottom pockets when shooting from top
		for pk in pockets:
			var to_pk := pk - c.position
			var dist_pk := to_pk.length()
			if dist_pk < 10.0:
				continue
			var pk_dir := to_pk / dist_pk
			var ghost := c.position - pk_dir * (COIN_R + STRIKER_R - 1.5)
			if ghost.y <= base_y + 18.0:
				continue

			# Ideal striker X along top baseline aligned with shot line
			var t := (base_y - ghost.y) / ( -pk_dir.y if absf(pk_dir.y) > 0.15 else -0.5 )
			var ideal_x := clampf(ghost.x + (-pk_dir.x) * t, -BASELINE_X_LIMIT, BASELINE_X_LIMIT)
			var sx := _find_clear_baseline_x(ideal_x, base_y)
			var s_pos := Vector2(sx, base_y)
			var shot_v := ghost - s_pos
			var shot_dist := shot_v.length()
			if shot_dist < 15.0:
				continue
			var s_dir := shot_v / shot_dist
			var align := s_dir.dot(pk_dir)
			if align < 0.38:
				continue

			var val := align * 120.0 - dist_pk * 0.18 - shot_dist * 0.08
			if c.piece_type == CarromPiece.PieceType.QUEEN:
				val += 35.0
			if val > best_score:
				best_score = val
				best_x = sx
				best_dir = s_dir
				best_pwr = clampf(0.45 + (shot_dist + dist_pk) / 980.0, 0.48, 0.92)

	# Fallback break shot toward center cluster
	if best_score < -100.0:
		best_x = _find_clear_baseline_x(randf_range(-50.0, 50.0), base_y)
		best_dir = (Vector2(randf_range(-18, 18), 0) - Vector2(best_x, base_y)).normalized()
		best_pwr = 0.85

	# Tiny realistic human error so AI feels fair and beatable
	var err_ang := randf_range(-0.032, 0.032)
	ai_target_x = best_x
	ai_shot_dir = best_dir.rotated(err_ang)
	ai_shot_power = best_pwr

func _physics_process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_lbl.visible = false

	if state == State.AI_THINKING:
		ai_timer -= delta
		if ai_stage == 0:
			striker.position.x = lerpf(striker.position.x, ai_target_x, 8.0 * delta)
			if ai_timer <= 0.0:
				ai_stage = 1
				ai_timer = 0.55
				aim_overlay.striker_pos = striker.position
				aim_overlay.aim_dir = ai_shot_dir
				aim_overlay.power_ratio = ai_shot_power
				aim_overlay.show_aim = true
				aim_overlay.queue_redraw()
		elif ai_stage == 1:
			if ai_timer <= 0.0:
				_fire_striker(ai_shot_dir, ai_shot_power)
		return

	if state != State.MOVING:
		return

	# Check pockets for coins
	for c in coins:
		if c.is_pocketed:
			continue
		for pk in pockets:
			if c.position.distance_to(pk) < POCKET_CAPTURE_R:
				c.animate_pocket(pk)
				pocketed_this_turn.append(c)
				_play_sfx(sfx_pocket, 1.0)
				_handle_coin_pocketed(c)
				break

	# Check pockets for striker (Foul)
	if not striker.is_pocketed:
		for pk in pockets:
			if striker.position.distance_to(pk) < POCKET_CAPTURE_R:
				striker.animate_pocket(pk)
				striker_foul_this_turn = true
				_play_sfx(sfx_wall, 0.7)
				_show_toast("STRIKER FOUL! -10 PTS", Color(1.0, 0.3, 0.3))
				break

	# Wait for all pieces to stop
	settle_timer = maxf(0.0, settle_timer - delta)
	if settle_timer <= 0.0 and _all_pieces_stopped():
		_resolve_turn()

func _all_pieces_stopped() -> bool:
	if not striker.is_pocketed and striker.linear_velocity.length() > 10.0:
		return false
	for c in coins:
		if not c.is_pocketed and c.linear_velocity.length() > 10.0:
			return false
	return true

func _handle_coin_pocketed(c: CarromPiece) -> void:
	if c.piece_type == CarromPiece.PieceType.QUEEN:
		queen_pocketed_this_turn = true
		queen_pending_cover_by = current_player
		own_coin_pocketed_this_turn = true
		_show_toast("QUEEN POCKETED! COVER IT NEXT!", Color(1.0, 0.35, 0.55))
		return

	if freestyle_mode:
		var pts := 10 if c.piece_type == CarromPiece.PieceType.WHITE else 20
		scores[current_player] += pts
		own_coin_pocketed_this_turn = true
		_show_toast("+%d POINTS!" % pts, Color(0.25, 1.0, 0.55))
	else:
		var is_p1_coin := (c.piece_type == CarromPiece.PieceType.WHITE)
		if (current_player == 0 and is_p1_coin) or (current_player == 1 and not is_p1_coin):
			scores[current_player] += 10
			own_coin_pocketed_this_turn = true
			_show_toast("NICE SHOT! +10", Color(0.25, 1.0, 0.55))
		else:
			scores[1 - current_player] += 10
			_show_toast("OPPONENT COIN POCKETED!", Color(1.0, 0.72, 0.2))
	_update_hud_scores()

func _resolve_turn() -> void:
	# Handle Queen Cover logic
	if queen_pending_cover_by == current_player:
		var covered := false
		for c in pocketed_this_turn:
			if c.piece_type != CarromPiece.PieceType.QUEEN:
				if freestyle_mode:
					covered = true
				elif (current_player == 0 and c.piece_type == CarromPiece.PieceType.WHITE) or (current_player == 1 and c.piece_type == CarromPiece.PieceType.BLACK):
					covered = true
		if covered and not striker_foul_this_turn:
			queen_owner = current_player
			queen_pending_cover_by = -1
			scores[current_player] += 50
			_show_toast("QUEEN COVERED! +50 BONUS!", Color(1.0, 0.85, 0.2))
		elif not queen_pocketed_this_turn or striker_foul_this_turn:
			# Failed to cover Queen -> return Queen to center
			_return_queen_to_center()
			queen_pending_cover_by = -1
			_show_toast("QUEEN RETURNED TO CENTER", Color(1.0, 0.55, 0.35))

	# Handle Striker Foul
	if striker_foul_this_turn:
		scores[current_player] = max(0, scores[current_player] - 10)
		own_coin_pocketed_this_turn = false

	_update_hud_scores()

	# Check Win Condition
	if _check_win():
		return

	var next_player := current_player if (own_coin_pocketed_this_turn and not striker_foul_this_turn) else (1 - current_player)
	_begin_turn(next_player)

func _return_queen_to_center() -> void:
	for c in coins:
		if c.piece_type == CarromPiece.PieceType.QUEEN:
			c.restore_to_board(Vector2(randf_range(-4, 4), randf_range(-4, 4)))
			break

func _check_win() -> bool:
	var white_left := 0
	var black_left := 0
	var queen_left := 0
	for c in coins:
		if not c.is_pocketed:
			match c.piece_type:
				CarromPiece.PieceType.WHITE: white_left += 1
				CarromPiece.PieceType.BLACK: black_left += 1
				CarromPiece.PieceType.QUEEN: queen_left += 1

	var winner := -1
	if freestyle_mode:
		if scores[0] >= 120:
			winner = 0
		elif scores[1] >= 120:
			winner = 1
		elif white_left + black_left + queen_left == 0:
			winner = 0 if scores[0] >= scores[1] else 1
	else:
		if white_left == 0 and queen_pending_cover_by != 0:
			winner = 0
		elif black_left == 0 and queen_pending_cover_by != 1:
			winner = 1

	if winner != -1:
		state = State.GAME_OVER
		_play_sfx(sfx_win, 1.0)
		var wname := "YOU WIN!" if winner == 0 else ("PRO AI WINS!" if vs_ai else "PLAYER 2 WINS!")
		win_title_lbl.text = "🏆 " + wname
		win_sub_lbl.text = "FINAL SCORE: %d  —  %d" % [scores[0], scores[1]]
		win_panel.visible = true
		return true
	return false

func _input(event: InputEvent) -> void:
	if state != State.AIMING:
		return

	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		var local_pt := board_root.to_local(te.position)
		if te.pressed:
			if local_pt.distance_to(striker.position) < 92.0 and _is_striker_pos_clear(striker.position):
				is_dragging_aim = true
				aim_finger = te.index
				drag_current_local = local_pt
				_update_aim_overlay()
		elif te.index == aim_finger and is_dragging_aim:
			var pull := striker.position - drag_current_local
			var pwr := clampf(pull.length() / MAX_PULL, 0.0, 1.0)
			if pwr > 0.09:
				_fire_striker(pull.normalized(), pwr)
			else:
				is_dragging_aim = false
				aim_finger = -1
				_update_aim_overlay()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if is_dragging_aim and de.index == aim_finger:
			drag_current_local = board_root.to_local(de.position)
			_update_aim_overlay()

func _update_aim_overlay() -> void:
	aim_overlay.striker_pos = striker.position
	aim_overlay.is_placement_valid = _is_striker_pos_clear(striker.position)
	aim_overlay.show_ready_ring = (state == State.AIMING)
	if is_dragging_aim:
		var pull := striker.position - drag_current_local
		var pwr := clampf(pull.length() / MAX_PULL, 0.0, 1.0)
		aim_overlay.show_aim = pwr > 0.08
		aim_overlay.power_ratio = pwr
		if pull.length() > 2.0:
			aim_overlay.aim_dir = pull.normalized()
	else:
		aim_overlay.show_aim = false
	aim_overlay.queue_redraw()

func _on_slider_changed(val: float) -> void:
	if state != State.AIMING:
		return
	var base_y := BASELINE_Y if current_player == 0 else -BASELINE_Y
	striker.position = Vector2(val, base_y)
	_update_aim_overlay()

func _show_toast(msg: String, col: Color) -> void:
	toast_lbl.text = msg
	toast_lbl.add_theme_color_override("font_color", col)
	toast_lbl.visible = true
	_toast_timer = 2.2

func _update_hud_scores() -> void:
	var target_txt := " / 120" if freestyle_mode else " PTS"
	p1_score_lbl.text = "%d%s" % [scores[0], target_txt]
	p2_score_lbl.text = "%d%s" % [scores[1], target_txt]

func _highlight_active_player() -> void:
	p1_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.22, 0.18, 0.94), Color(0.98, 0.78, 0.22) if current_player == 0 else Color(0.25, 0.35, 0.35, 0.6)))
	p2_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.22, 0.18, 0.94), Color(0.98, 0.78, 0.22) if current_player == 1 else Color(0.25, 0.35, 0.35, 0.6)))

func _make_card_style(bg: Color, border: Color, rad: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _style_btn(btn: Button, bg: Color, border: Color, rad: int = 14) -> void:
	btn.add_theme_stylebox_override("normal", _make_card_style(bg, border, rad))
	btn.add_theme_stylebox_override("hover", _make_card_style(bg.lightened(0.1), border.lightened(0.15), rad))
	btn.add_theme_stylebox_override("pressed", _make_card_style(bg.darkened(0.15), Color(1, 1, 1), rad))
	btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))

func _show_menu() -> void:
	state = State.MENU
	menu_panel.visible = true
	hud_panel.visible = false
	win_panel.visible = false
	striker.visible = false
	aim_overlay.show_aim = false
	aim_overlay.show_ready_ring = false
	aim_overlay.queue_redraw()
	_spawn_rack()

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# --- HUD PANEL ---
	hud_panel = Control.new()
	hud_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(hud_panel)

	# Top utility bar
	var top_bar := HBoxContainer.new()
	top_bar.position = Vector2(24, 24)
	top_bar.size = Vector2(672, 54)
	top_bar.add_theme_constant_override("separation", 12)
	hud_panel.add_child(top_bar)

	var menu_btn := Button.new()
	menu_btn.text = "◀ MENU"
	menu_btn.custom_minimum_size = Vector2(120, 48)
	menu_btn.add_theme_font_size_override("font_size", 18)
	_style_btn(menu_btn, Color(0.10, 0.18, 0.18, 0.9), Color(0.85, 0.68, 0.28), 12)
	menu_btn.pressed.connect(_show_menu)
	top_bar.add_child(menu_btn)

	var restart_btn := Button.new()
	restart_btn.text = "↻ RESTART"
	restart_btn.custom_minimum_size = Vector2(138, 48)
	restart_btn.add_theme_font_size_override("font_size", 18)
	_style_btn(restart_btn, Color(0.10, 0.18, 0.18, 0.9), Color(0.35, 0.72, 0.65), 12)
	restart_btn.pressed.connect(func(): _start_match(vs_ai))
	top_bar.add_child(restart_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(sp)

	sound_btn = Button.new()
	sound_btn.text = "🔊 SFX"
	sound_btn.custom_minimum_size = Vector2(115, 48)
	sound_btn.add_theme_font_size_override("font_size", 18)
	_style_btn(sound_btn, Color(0.10, 0.18, 0.18, 0.9), Color(0.85, 0.68, 0.28), 12)
	sound_btn.pressed.connect(func():
		sound_enabled = not sound_enabled
		sound_btn.text = "🔊 SFX" if sound_enabled else "🔇 MUTE"
	)
	top_bar.add_child(sound_btn)

	# Player 2 / AI Card (Top)
	p2_card = PanelContainer.new()
	p2_card.position = Vector2(32, 96)
	p2_card.size = Vector2(656, 86)
	hud_panel.add_child(p2_card)
	var p2h := HBoxContainer.new()
	p2_card.add_child(p2h)
	p2_name_lbl = Label.new()
	p2_name_lbl.text = "PRO AI"
	p2_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p2_name_lbl.add_theme_font_size_override("font_size", 24)
	p2h.add_child(p2_name_lbl)
	p2_score_lbl = Label.new()
	p2_score_lbl.text = "0 / 120"
	p2_score_lbl.add_theme_font_size_override("font_size", 28)
	p2_score_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
	p2h.add_child(p2_score_lbl)

	# Top Striker Slider (for 2P Pass & Play)
	slider_p2 = HSlider.new()
	slider_p2.position = Vector2(110, 212)
	slider_p2.size = Vector2(500, 46)
	slider_p2.min_value = -BASELINE_X_LIMIT
	slider_p2.max_value = BASELINE_X_LIMIT
	slider_p2.step = 1.0
	slider_p2.value_changed.connect(_on_slider_changed)
	hud_panel.add_child(slider_p2)

	# Bottom Striker Slider (for P1)
	var slider_bg := PanelContainer.new()
	slider_bg.position = Vector2(88, 972)
	slider_bg.size = Vector2(544, 62)
	slider_bg.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.14, 0.14, 0.85), Color(0.85, 0.68, 0.26, 0.7), 24))
	slider_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(slider_bg)

	slider_p1 = HSlider.new()
	slider_p1.position = Vector2(112, 980)
	slider_p1.size = Vector2(496, 46)
	slider_p1.min_value = -BASELINE_X_LIMIT
	slider_p1.max_value = BASELINE_X_LIMIT
	slider_p1.step = 1.0
	slider_p1.value_changed.connect(_on_slider_changed)
	hud_panel.add_child(slider_p1)

	# Turn & Toast Banner
	turn_lbl = Label.new()
	turn_lbl.position = Vector2(32, 1052)
	turn_lbl.size = Vector2(656, 36)
	turn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_lbl.add_theme_font_size_override("font_size", 20)
	turn_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.92))
	hud_panel.add_child(turn_lbl)

	toast_lbl = Label.new()
	toast_lbl.position = Vector2(32, 240)
	toast_lbl.size = Vector2(656, 44)
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_lbl.add_theme_font_size_override("font_size", 26)
	toast_lbl.visible = false
	hud_panel.add_child(toast_lbl)

	# Player 1 Card (Bottom)
	p1_card = PanelContainer.new()
	p1_card.position = Vector2(32, 1110)
	p1_card.size = Vector2(656, 86)
	hud_panel.add_child(p1_card)
	var p1h := HBoxContainer.new()
	p1_card.add_child(p1h)
	p1_name_lbl = Label.new()
	p1_name_lbl.text = "YOU"
	p1_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p1_name_lbl.add_theme_font_size_override("font_size", 24)
	p1h.add_child(p1_name_lbl)
	p1_score_lbl = Label.new()
	p1_score_lbl.text = "0 / 120"
	p1_score_lbl.add_theme_font_size_override("font_size", 28)
	p1_score_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
	p1h.add_child(p1_score_lbl)

	# --- MAIN MENU OVERLAY ---
	menu_panel = Control.new()
	menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(menu_panel)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.08, 0.08, 0.72)
	menu_panel.add_child(dim)

	var card := PanelContainer.new()
	card.position = Vector2(66, 260)
	card.size = Vector2(588, 720)
	card.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.14, 0.13, 0.96), Color(0.92, 0.74, 0.28), 24))
	menu_panel.add_child(card)

	var mvb := VBoxContainer.new()
	mvb.alignment = BoxContainer.ALIGNMENT_CENTER
	mvb.add_theme_constant_override("separation", 22)
	card.add_child(mvb)

	var logo := Label.new()
	logo.text = "👑 CARROM ROYAL PRO"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 38)
	logo.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	mvb.add_child(logo)

	var sub := Label.new()
	sub.text = "TOURNAMENT DISC POOL • REAL 2D PHYSICS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color(0.75, 0.90, 0.86))
	mvb.add_child(sub)

	# Mode Toggle Row
	var mrow := HBoxContainer.new()
	mrow.alignment = BoxContainer.ALIGNMENT_CENTER
	mrow.add_theme_constant_override("separation", 14)
	mvb.add_child(mrow)

	mode_btn_free = Button.new()
	mode_btn_free.text = "FREESTYLE (120)"
	mode_btn_free.custom_minimum_size = Vector2(236, 56)
	mode_btn_free.add_theme_font_size_override("font_size", 18)
	mode_btn_free.pressed.connect(func():
		freestyle_mode = true
		_refresh_menu_mode_btns()
	)
	mrow.add_child(mode_btn_free)

	mode_btn_classic = Button.new()
	mode_btn_classic.text = "CLASSIC (W vs B)"
	mode_btn_classic.custom_minimum_size = Vector2(236, 56)
	mode_btn_classic.add_theme_font_size_override("font_size", 18)
	mode_btn_classic.pressed.connect(func():
		freestyle_mode = false
		_refresh_menu_mode_btns()
	)
	mrow.add_child(mode_btn_classic)
	_refresh_menu_mode_btns()

	var play_ai_btn := Button.new()
	play_ai_btn.text = "▶  PLAY VS SMART AI"
	play_ai_btn.custom_minimum_size = Vector2(460, 84)
	play_ai_btn.add_theme_font_size_override("font_size", 26)
	_style_btn(play_ai_btn, Color(0.10, 0.50, 0.30, 0.96), Color(0.32, 0.98, 0.60), 18)
	play_ai_btn.pressed.connect(func(): _start_match(true))
	mvb.add_child(play_ai_btn)

	var play_2p_btn := Button.new()
	play_2p_btn.text = "👥  2-PLAYER PASS & PLAY"
	play_2p_btn.custom_minimum_size = Vector2(460, 80)
	play_2p_btn.add_theme_font_size_override("font_size", 24)
	_style_btn(play_2p_btn, Color(0.14, 0.28, 0.44, 0.96), Color(0.32, 0.80, 1.0), 18)
	play_2p_btn.pressed.connect(func(): _start_match(false))
	mvb.add_child(play_2p_btn)

	var tip := Label.new()
	tip.text = "Slide bottom rail to position striker • Pull back & release to shoot!"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 15)
	tip.add_theme_color_override("font_color", Color(0.70, 0.80, 0.78))
	mvb.add_child(tip)

	# --- VICTORY OVERLAY ---
	win_panel = Control.new()
	win_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	win_panel.visible = false
	ui_layer.add_child(win_panel)

	var wdim := ColorRect.new()
	wdim.set_anchors_preset(Control.PRESET_FULL_RECT)
	wdim.color = Color(0.02, 0.05, 0.06, 0.78)
	win_panel.add_child(wdim)

	var wcard := PanelContainer.new()
	wcard.position = Vector2(96, 420)
	wcard.size = Vector2(528, 380)
	wcard.add_theme_stylebox_override("panel", _make_card_style(Color(0.07, 0.15, 0.14, 0.98), Color(1.0, 0.82, 0.25), 24))
	win_panel.add_child(wcard)

	var wvb := VBoxContainer.new()
	wvb.alignment = BoxContainer.ALIGNMENT_CENTER
	wvb.add_theme_constant_override("separation", 22)
	wcard.add_child(wvb)

	win_title_lbl = Label.new()
	win_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_title_lbl.add_theme_font_size_override("font_size", 34)
	win_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	wvb.add_child(win_title_lbl)

	win_sub_lbl = Label.new()
	win_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_sub_lbl.add_theme_font_size_override("font_size", 22)
	wvb.add_child(win_sub_lbl)

	var rematch_btn := Button.new()
	rematch_btn.text = "PLAY AGAIN"
	rematch_btn.custom_minimum_size = Vector2(320, 64)
	rematch_btn.add_theme_font_size_override("font_size", 22)
	_style_btn(rematch_btn, Color(0.10, 0.50, 0.30, 0.96), Color(0.32, 0.98, 0.60), 16)
	rematch_btn.pressed.connect(func(): _start_match(vs_ai))
	wvb.add_child(rematch_btn)

	var back_btn := Button.new()
	back_btn.text = "MAIN MENU"
	back_btn.custom_minimum_size = Vector2(320, 56)
	back_btn.add_theme_font_size_override("font_size", 20)
	_style_btn(back_btn, Color(0.14, 0.22, 0.28, 0.95), Color(0.55, 0.68, 0.72), 14)
	back_btn.pressed.connect(_show_menu)
	wvb.add_child(back_btn)

func _refresh_menu_mode_btns() -> void:
	_style_btn(mode_btn_free, Color(0.16, 0.38, 0.28, 0.96) if freestyle_mode else Color(0.08, 0.14, 0.15, 0.85), Color(1.0, 0.84, 0.28) if freestyle_mode else Color(0.3, 0.4, 0.4), 12)
	_style_btn(mode_btn_classic, Color(0.16, 0.38, 0.28, 0.96) if not freestyle_mode else Color(0.08, 0.14, 0.15, 0.85), Color(1.0, 0.84, 0.28) if not freestyle_mode else Color(0.3, 0.4, 0.4), 12)
