class_name GameHUD
extends CanvasLayer

signal car_selected(index: int)
signal mode_selected(mode: String)
signal drive_pressed()
signal garage_pressed()
signal camera_pressed()
signal lights_pressed()
signal flip_pressed()
signal reset_pressed()
signal sky_pressed()
signal blinker_pressed(dir: int)
signal horn_changed(active: bool)

# Custom Circular Steering Wheel Renderer
class SteeringWheelControl extends Control:
	var wheel_angle_rad: float = 0.0
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		draw_circle(c, r + 6.0, Color(0.05, 0.09, 0.15, 0.65))
		draw_arc(c, r, 0.0, TAU, 48, Color(0.18, 0.22, 0.28, 0.96), 16.0, true)
		draw_arc(c, r, 0.0, TAU, 48, Color(0.32, 0.85, 1.0, 0.55), 2.5, true)

		# Rotated spokes + red top-center racing stripe
		var up := Vector2(sin(wheel_angle_rad), -cos(wheel_angle_rad))
		var right := Vector2(cos(wheel_angle_rad), sin(wheel_angle_rad))
		draw_line(c - right * (r - 8.0), c + right * (r - 8.0), Color(0.24, 0.30, 0.38, 0.95), 14.0, true)
		draw_line(c, c - up * (r - 8.0), Color(0.24, 0.30, 0.38, 0.95), 14.0, true)
		draw_line(c + up * (r - 9.0), c + up * (r + 7.0), Color(1.0, 0.25, 0.22, 1.0), 8.0, true)
		draw_circle(c, 22.0, Color(0.12, 0.16, 0.22, 1.0))
		draw_arc(c, 22.0, 0.0, TAU, 24, Color(0.98, 0.72, 0.16, 1.0), 3.0, true)

# Custom Analog Speedometer & RPM Arc
class SpeedometerControl extends Control:
	var speed_kmh: float = 0.0
	var rpm: float = 900.0
	var nitro: float = 100.0
	var gear_text: String = "N"
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.55)
		var r := minf(size.x, size.y) * 0.42
		draw_circle(c, r + 8.0, Color(0.05, 0.08, 0.14, 0.78))
		var start_a := deg_to_rad(145.0)
		var end_a := deg_to_rad(395.0)
		draw_arc(c, r, start_a, end_a, 36, Color(0.2, 0.26, 0.35, 0.85), 9.0, true)
		var rpm_frac := clampf((rpm - 850.0) / 6750.0, 0.0, 1.0)
		var rpm_col := Color(0.15, 0.92, 0.65) if rpm_frac < 0.78 else Color(1.0, 0.28, 0.22)
		draw_arc(c, r, start_a, lerpf(start_a, end_a, rpm_frac), 32, rpm_col, 9.0, true)
		# Inner nitro arc
		var nitro_frac := clampf(nitro / 100.0, 0.0, 1.0)
		draw_arc(c, r - 12.0, start_a, lerpf(start_a, end_a, nitro_frac), 28, Color(0.15, 0.82, 1.0, 0.9), 4.0, true)

# Live 2D City Minimap
class MinimapControl extends Control:
	var player_pos: Vector3 = Vector3.ZERO
	var player_yaw: float = 0.0
	var traffic_pts: Array[Vector3] = []
	var target_pos: Vector3 = Vector3.INF
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.09, 0.15, 0.76), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.25, 0.82, 1.0, 0.45), false, 2.0)
		var half := size * 0.5
		var scale_f := size.x / 200.0

		# Roads
		var road_c := Color(0.28, 0.34, 0.42, 0.9)
		draw_rect(Rect2(half.x - 5, 4, 10, size.y - 8), road_c, true)
		draw_rect(Rect2(4, half.y - 5, size.x - 8, 10), road_c, true)
		var pr := 70.0 * scale_f
		draw_rect(Rect2(half.x - pr, half.y - pr, pr * 2.0, pr * 2.0), road_c, false, 7.0)

		# Traffic dots
		for tp in traffic_pts:
			var p2 := half + Vector2(tp.x * scale_f, tp.z * scale_f)
			draw_circle(p2, 3.0, Color(1.0, 0.78, 0.2))

		# Mission target
		if target_pos != Vector3.INF:
			var t2 := half + Vector2(target_pos.x * scale_f, target_pos.z * scale_f)
			draw_circle(t2, 5.0, Color(0.15, 1.0, 0.55))

		# Player marker
		var pp := half + Vector2(player_pos.x * scale_f, player_pos.z * scale_f)
		draw_circle(pp, 4.5, Color(0.18, 0.88, 1.0))

var _garage_panel: Control
var _drive_panel: Control
var _win_panel: Control

var _car_buttons: Array[Button] = []
var _mode_buttons: Dictionary = {}
var _car_title_lbl: Label
var _car_stats_lbl: Label
var _coins_garage_lbl: Label
var _coins_drive_lbl: Label
var _speed_lbl: Label
var _gear_lbl: Label
var _mission_lbl: Label
var _toast_lbl: Label
var _drift_lbl: Label
var _win_title_lbl: Label

var _wheel_ctrl: SteeringWheelControl
var _speedo_ctrl: SpeedometerControl
var _minimap_ctrl: MinimapControl
var _arrow_left_pad: Control
var _arrow_right_pad: Control
var _use_wheel: bool = true
var _steer_toggle_btn: Button

var _wheel_finger: int = -1
var _touch_pads: Array[Dictionary] = []
var steer_val: float = 0.0
var gas_val: float = 0.0
var brake_val: float = 0.0
var handbrake_val: bool = false
var nitro_val: bool = false
var horn_val: bool = false
var _toast_timer: float = 0.0

func _ready() -> void:
	_build_garage_ui()
	_build_drive_ui()
	_build_win_ui()
	show_garage()

func _make_pill_style(bg: Color, border: Color, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _style_button(btn: Button, bg: Color, border: Color, radius: int = 12) -> void:
	btn.add_theme_stylebox_override("normal", _make_pill_style(bg, border, radius))
	btn.add_theme_stylebox_override("hover", _make_pill_style(bg.lightened(0.12), border.lightened(0.15), radius))
	btn.add_theme_stylebox_override("pressed", _make_pill_style(bg.darkened(0.15), Color(1, 1, 1), radius))
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

func show_garage() -> void:
	_garage_panel.visible = true
	_drive_panel.visible = false
	_win_panel.visible = false
	_reset_touch()

func show_driving() -> void:
	_garage_panel.visible = false
	_drive_panel.visible = true
	_win_panel.visible = false
	_reset_touch()

func show_win(title: String, stars: int, reward_coins: int) -> void:
	_win_title_lbl.text = "%s\n%s\n+%d COINS" % [title, "★".repeat(stars), reward_coins]
	_win_panel.visible = true
	_reset_touch()

func update_coins(total: int) -> void:
	var txt := "🪙 %d" % total
	if _coins_garage_lbl:
		_coins_garage_lbl.text = txt
	if _coins_drive_lbl:
		_coins_drive_lbl.text = txt

func update_telemetry(speed_kmh: float, rpm: float, nitro: float, gear: String, is_drifting: bool, ppos: Vector3, pyaw: float, traffic: Array[Vector3], target: Vector3) -> void:
	if _speed_lbl:
		_speed_lbl.text = "%d" % int(roundf(speed_kmh))
	if _gear_lbl:
		_gear_lbl.text = gear
	if _speedo_ctrl:
		_speedo_ctrl.speed_kmh = speed_kmh
		_speedo_ctrl.rpm = rpm
		_speedo_ctrl.nitro = nitro
		_speedo_ctrl.gear_text = gear
		_speedo_ctrl.queue_redraw()
	if _minimap_ctrl:
		_minimap_ctrl.player_pos = ppos
		_minimap_ctrl.player_yaw = pyaw
		_minimap_ctrl.traffic_pts = traffic
		_minimap_ctrl.target_pos = target
		_minimap_ctrl.queue_redraw()
	if _drift_lbl:
		_drift_lbl.visible = is_drifting

func update_mission(info: String, toast: String) -> void:
	if _mission_lbl and info != "":
		_mission_lbl.text = info
	if _toast_lbl and toast != "":
		_toast_lbl.text = toast
		_toast_lbl.visible = true
		_toast_timer = 3.2

func set_selected_car_info(name_txt: String, stats_txt: String, idx: int) -> void:
	if _car_title_lbl:
		_car_title_lbl.text = name_txt
	if _car_stats_lbl:
		_car_stats_lbl.text = stats_txt
	for i in range(_car_buttons.size()):
		var active := (i == idx)
		_style_button(
			_car_buttons[i],
			Color(0.14, 0.28, 0.42, 0.92) if active else Color(0.08, 0.12, 0.20, 0.82),
			Color(0.98, 0.75, 0.18) if active else Color(0.25, 0.35, 0.48)
		)

func set_selected_mode(mode: String) -> void:
	for k in _mode_buttons.keys():
		var active: bool = (k == mode)
		_style_button(
			_mode_buttons[k],
			Color(0.10, 0.32, 0.42, 0.94) if active else Color(0.08, 0.12, 0.20, 0.82),
			Color(0.2, 0.92, 1.0) if active else Color(0.25, 0.35, 0.48)
		)

func _build_garage_ui() -> void:
	_garage_panel = Control.new()
	_garage_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_garage_panel)

	var header := PanelContainer.new()
	header.position = Vector2(24, 20)
	header.size = Vector2(460, 62)
	header.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.09, 0.16, 0.85), Color(0.2, 0.82, 1.0, 0.5), 14))
	_garage_panel.add_child(header)

	var title := Label.new()
	title.text = "APEX DRIVE SCHOOL 3D  •  PRO"
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)

	# Coins badge
	var coin_box := PanelContainer.new()
	coin_box.position = Vector2(500, 20)
	coin_box.size = Vector2(150, 62)
	coin_box.add_theme_stylebox_override("panel", _make_pill_style(Color(0.08, 0.12, 0.18, 0.85), Color(0.98, 0.78, 0.18, 0.7), 14))
	_garage_panel.add_child(coin_box)

	_coins_garage_lbl = Label.new()
	_coins_garage_lbl.text = "🪙 500"
	_coins_garage_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_garage_lbl.add_theme_font_size_override("font_size", 22)
	coin_box.add_child(_coins_garage_lbl)

	# Car info & stats card
	var info_card := PanelContainer.new()
	info_card.position = Vector2(24, 96)
	info_card.size = Vector2(340, 148)
	info_card.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.09, 0.16, 0.78), Color(0.3, 0.42, 0.58, 0.5), 14))
	_garage_panel.add_child(info_card)

	var ivb := VBoxContainer.new()
	info_card.add_child(ivb)

	_car_title_lbl = Label.new()
	_car_title_lbl.text = "Range Rover Velar"
	_car_title_lbl.add_theme_font_size_override("font_size", 24)
	_car_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.3))
	ivb.add_child(_car_title_lbl)

	_car_stats_lbl = Label.new()
	_car_stats_lbl.text = "TOP SPEED: 170 KM/H\nPOWER: ★★★★☆\nHANDLING: ★★★★☆"
	_car_stats_lbl.add_theme_font_size_override("font_size", 15)
	ivb.add_child(_car_stats_lbl)

	# Car selector row
	var car_names := ["Range Rover Velar", "BMW i8", "Classic Taxi", "Ambulance"]
	var car_hbox := HBoxContainer.new()
	car_hbox.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	car_hbox.position = Vector2(24, -84)
	car_hbox.add_theme_constant_override("separation", 10)
	_garage_panel.add_child(car_hbox)

	for i in range(car_names.size()):
		var btn := Button.new()
		btn.text = car_names[i]
		btn.custom_minimum_size = Vector2(160, 58)
		btn.add_theme_font_size_override("font_size", 15)
		var idx := i
		btn.pressed.connect(func(): emit_signal("car_selected", idx))
		car_hbox.add_child(btn)
		_car_buttons.append(btn)

	# Mode selector
	var mode_vbox := VBoxContainer.new()
	mode_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mode_vbox.position = Vector2(-276, 20)
	mode_vbox.custom_minimum_size = Vector2(252, 260)
	mode_vbox.add_theme_constant_override("separation", 10)
	_garage_panel.add_child(mode_vbox)

	var modes := [
		{"id": "free", "label": "FREE ROAM CITY"},
		{"id": "parking", "label": "PARKING SCHOOL"},
		{"id": "checkpoints", "label": "CHECKPOINT RACE"},
		{"id": "rules", "label": "LICENSE TEST"},
	]
	for m in modes:
		var mb := Button.new()
		mb.text = m["label"]
		mb.custom_minimum_size = Vector2(248, 52)
		mb.add_theme_font_size_override("font_size", 16)
		var mid: String = m["id"]
		mb.pressed.connect(func(): emit_signal("mode_selected", mid))
		mode_vbox.add_child(mb)
		_mode_buttons[mid] = mb

	var drive_btn := Button.new()
	drive_btn.text = "DRIVE NOW ▶"
	drive_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drive_btn.position = Vector2(-276, -92)
	drive_btn.size = Vector2(252, 68)
	drive_btn.add_theme_font_size_override("font_size", 22)
	_style_button(drive_btn, Color(0.10, 0.58, 0.34, 0.96), Color(0.28, 1.0, 0.60), 16)
	drive_btn.pressed.connect(func(): emit_signal("drive_pressed"))
	_garage_panel.add_child(drive_btn)

func _build_drive_ui() -> void:
	_drive_panel = Control.new()
	_drive_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drive_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drive_panel)

	# Top-left utility row
	var top_btns := HBoxContainer.new()
	top_btns.position = Vector2(16, 14)
	top_btns.add_theme_constant_override("separation", 8)
	_drive_panel.add_child(top_btns)

	var btn_specs := [
		{"text": "GARAGE", "sig": "garage_pressed"},
		{"text": "CAM", "sig": "camera_pressed"},
		{"text": "LIGHTS", "sig": "lights_pressed"},
		{"text": "SKY", "sig": "sky_pressed"},
		{"text": "RESET", "sig": "reset_pressed"},
		{"text": "FLIP", "sig": "flip_pressed"},
	]
	for bs in btn_specs:
		var b := Button.new()
		b.text = bs["text"]
		b.custom_minimum_size = Vector2(74, 42)
		b.add_theme_font_size_override("font_size", 13)
		_style_button(b, Color(0.06, 0.10, 0.18, 0.80), Color(0.3, 0.45, 0.62, 0.65), 10)
		var sname: String = bs["sig"]
		b.pressed.connect(func(): emit_signal(sname))
		top_btns.add_child(b)

	_steer_toggle_btn = Button.new()
	_steer_toggle_btn.text = "WHEEL"
	_steer_toggle_btn.custom_minimum_size = Vector2(76, 42)
	_steer_toggle_btn.add_theme_font_size_override("font_size", 13)
	_style_button(_steer_toggle_btn, Color(0.08, 0.24, 0.36, 0.85), Color(0.25, 0.85, 1.0), 10)
	_steer_toggle_btn.pressed.connect(_toggle_steer_mode)
	top_btns.add_child(_steer_toggle_btn)

	# Minimap (top-left under buttons)
	_minimap_ctrl = MinimapControl.new()
	_minimap_ctrl.position = Vector2(16, 66)
	_minimap_ctrl.size = Vector2(132, 132)
	_minimap_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.add_child(_minimap_ctrl)

	# Top-center Mission Pill + Blinkers
	var mpill := PanelContainer.new()
	mpill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mpill.position = Vector2(-170, 14)
	mpill.size = Vector2(340, 42)
	mpill.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.09, 0.16, 0.80), Color(0.25, 0.85, 1.0, 0.45), 12))
	_drive_panel.add_child(mpill)

	_mission_lbl = Label.new()
	_mission_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_lbl.add_theme_font_size_override("font_size", 18)
	mpill.add_child(_mission_lbl)

	# Blinker buttons below mission pill
	var bl_btn := Button.new()
	bl_btn.text = "◀ IND"
	bl_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bl_btn.position = Vector2(-115, 62)
	bl_btn.size = Vector2(76, 32)
	bl_btn.add_theme_font_size_override("font_size", 12)
	_style_button(bl_btn, Color(0.08, 0.12, 0.20, 0.72), Color(0.95, 0.65, 0.1, 0.6), 8)
	bl_btn.pressed.connect(func(): emit_signal("blinker_pressed", -1))
	_drive_panel.add_child(bl_btn)

	var br_btn := Button.new()
	br_btn.text = "IND ▶"
	br_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	br_btn.position = Vector2(39, 62)
	br_btn.size = Vector2(76, 32)
	br_btn.add_theme_font_size_override("font_size", 12)
	_style_button(br_btn, Color(0.08, 0.12, 0.20, 0.72), Color(0.95, 0.65, 0.1, 0.6), 8)
	br_btn.pressed.connect(func(): emit_signal("blinker_pressed", 1))
	_drive_panel.add_child(br_btn)

	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.position = Vector2(-220, 102)
	_toast_lbl.size = Vector2(440, 34)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_color_override("font_color", Color(0.25, 0.98, 1.0))
	_toast_lbl.add_theme_font_size_override("font_size", 18)
	_drive_panel.add_child(_toast_lbl)

	_drift_lbl = Label.new()
	_drift_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_drift_lbl.position = Vector2(-100, 138)
	_drift_lbl.size = Vector2(200, 34)
	_drift_lbl.text = "🔥 DRIFTING!"
	_drift_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drift_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.12))
	_drift_lbl.add_theme_font_size_override("font_size", 22)
	_drift_lbl.visible = false
	_drive_panel.add_child(_drift_lbl)

	# Top-right Analog Speedometer + Coins
	_coins_drive_lbl = Label.new()
	_coins_drive_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_coins_drive_lbl.position = Vector2(-280, 18)
	_coins_drive_lbl.size = Vector2(120, 34)
	_coins_drive_lbl.text = "🪙 500"
	_coins_drive_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coins_drive_lbl.add_theme_font_size_override("font_size", 18)
	_drive_panel.add_child(_coins_drive_lbl)

	_speedo_ctrl = SpeedometerControl.new()
	_speedo_ctrl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speedo_ctrl.position = Vector2(-156, 12)
	_speedo_ctrl.size = Vector2(142, 132)
	_speedo_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.add_child(_speedo_ctrl)

	_speed_lbl = Label.new()
	_speed_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed_lbl.position = Vector2(-132, 48)
	_speed_lbl.size = Vector2(94, 42)
	_speed_lbl.text = "0"
	_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_lbl.add_theme_font_size_override("font_size", 32)
	_drive_panel.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gear_lbl.position = Vector2(-115, 92)
	_gear_lbl.size = Vector2(60, 28)
	_gear_lbl.text = "N"
	_gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_lbl.add_theme_color_override("font_color", Color(1.0, 0.80, 0.18))
	_gear_lbl.add_theme_font_size_override("font_size", 19)
	_drive_panel.add_child(_gear_lbl)

	# Bottom-Left Circular Steering Wheel
	_wheel_ctrl = SteeringWheelControl.new()
	_wheel_ctrl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_wheel_ctrl.position = Vector2(24, -220)
	_wheel_ctrl.size = Vector2(196, 196)
	_wheel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.add_child(_wheel_ctrl)

	# Optional Arrow Pads (toggled by WHEEL/ARROWS button)
	_arrow_left_pad = _add_touch_pad("left", "◀", Vector2(24, -150), Vector2(118, 118), Control.PRESET_BOTTOM_LEFT, Color(0.08, 0.22, 0.34, 0.78), Color(0.25, 0.85, 1.0))
	_arrow_right_pad = _add_touch_pad("right", "▶", Vector2(156, -150), Vector2(118, 118), Control.PRESET_BOTTOM_LEFT, Color(0.08, 0.22, 0.34, 0.78), Color(0.25, 0.85, 1.0))
	_arrow_left_pad.visible = false
	_arrow_right_pad.visible = false

	# Right-Side Pro Pedals
	_add_touch_pad("horn", "HORN", Vector2(-380, -238), Vector2(86, 68), Control.PRESET_BOTTOM_RIGHT, Color(0.10, 0.18, 0.32, 0.80), Color(0.4, 0.75, 1.0))
	_add_touch_pad("nitro", "NITRO", Vector2(-136, -276), Vector2(114, 72), Control.PRESET_BOTTOM_RIGHT, Color(0.06, 0.32, 0.45, 0.88), Color(0.15, 0.92, 1.0))
	_add_touch_pad("hb", "HB", Vector2(-380, -142), Vector2(86, 112), Control.PRESET_BOTTOM_RIGHT, Color(0.32, 0.22, 0.06, 0.82), Color(1.0, 0.75, 0.18))
	_add_touch_pad("brake", "BRAKE", Vector2(-274, -150), Vector2(116, 120), Control.PRESET_BOTTOM_RIGHT, Color(0.45, 0.10, 0.14, 0.86), Color(1.0, 0.32, 0.35))
	_add_touch_pad("gas", "GAS", Vector2(-136, -190), Vector2(114, 160), Control.PRESET_BOTTOM_RIGHT, Color(0.08, 0.42, 0.22, 0.88), Color(0.22, 1.0, 0.52))

func _toggle_steer_mode() -> void:
	_use_wheel = not _use_wheel
	_wheel_ctrl.visible = _use_wheel
	_arrow_left_pad.visible = not _use_wheel
	_arrow_right_pad.visible = not _use_wheel
	_steer_toggle_btn.text = "WHEEL" if _use_wheel else "ARROWS"
	_reset_touch()

func _add_touch_pad(action_id: String, label_txt: String, offset: Vector2, sz: Vector2, anchor_preset: Control.LayoutPreset, bg: Color, border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(anchor_preset)
	panel.position = offset
	panel.size = sz
	panel.add_theme_stylebox_override("panel", _make_pill_style(bg, border, 16))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.add_child(panel)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 20)
	panel.add_child(lbl)

	_touch_pads.append({"id": action_id, "node": panel, "fingers": []})
	return panel

func _build_win_ui() -> void:
	_win_panel = PanelContainer.new()
	_win_panel.set_anchors_preset(Control.PRESET_CENTER)
	_win_panel.position = Vector2(-220, -120)
	_win_panel.size = Vector2(440, 240)
	_win_panel.add_theme_stylebox_override("panel", _make_pill_style(Color(0.05, 0.09, 0.16, 0.94), Color(0.98, 0.78, 0.18), 18))
	_drive_panel.add_child(_win_panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	_win_panel.add_child(vb)

	_win_title_lbl = Label.new()
	_win_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_title_lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(_win_title_lbl)

	var ok_btn := Button.new()
	ok_btn.text = "BACK TO GARAGE"
	ok_btn.custom_minimum_size = Vector2(220, 52)
	_style_button(ok_btn, Color(0.10, 0.45, 0.30, 0.95), Color(0.25, 1.0, 0.55), 12)
	ok_btn.pressed.connect(func(): emit_signal("garage_pressed"))
	vb.add_child(ok_btn)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl:
			_toast_lbl.visible = false

	if _use_wheel:
		if _wheel_finger == -1:
			steer_val = lerpf(steer_val, 0.0, 12.0 * delta)
		if _wheel_ctrl:
			_wheel_ctrl.wheel_angle_rad = lerpf(_wheel_ctrl.wheel_angle_rad, -steer_val * 1.45, 16.0 * delta)
			_wheel_ctrl.queue_redraw()

func _input(event: InputEvent) -> void:
	if not _drive_panel.visible:
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if _use_wheel:
			var wrect := _wheel_ctrl.get_global_rect()
			if te.pressed and wrect.has_point(te.position):
				_wheel_finger = te.index
				_update_wheel_from_pos(te.position)
			elif not te.pressed and te.index == _wheel_finger:
				_wheel_finger = -1

		for pad in _touch_pads:
			var ctrl: Control = pad["node"]
			if not ctrl.visible:
				continue
			var rect := ctrl.get_global_rect()
			var fingers: Array = pad["fingers"]
			if te.pressed and rect.has_point(te.position):
				if not fingers.has(te.index):
					fingers.append(te.index)
			elif not te.pressed:
				fingers.erase(te.index)
		_recompute_touch()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if _use_wheel and de.index == _wheel_finger:
			_update_wheel_from_pos(de.position)

		for pad in _touch_pads:
			if _use_wheel and de.index == _wheel_finger:
				continue
			var ctrl: Control = pad["node"]
			if not ctrl.visible:
				continue
			var rect := ctrl.get_global_rect()
			var fingers: Array = pad["fingers"]
			if rect.has_point(de.position):
				if not fingers.has(de.index):
					fingers.append(de.index)
			else:
				fingers.erase(de.index)
		_recompute_touch()

func _update_wheel_from_pos(pos: Vector2) -> void:
	var wrect := _wheel_ctrl.get_global_rect()
	var cx := wrect.position.x + wrect.size.x * 0.5
	steer_val = clampf((cx - pos.x) / (wrect.size.x * 0.42), -1.0, 1.0)

func _reset_touch() -> void:
	_wheel_finger = -1
	for pad in _touch_pads:
		(pad["fingers"] as Array).clear()
	steer_val = 0.0
	gas_val = 0.0
	brake_val = 0.0
	handbrake_val = false
	nitro_val = false
	if horn_val:
		horn_val = false
		emit_signal("horn_changed", false)

func _recompute_touch() -> void:
	var left_on := false
	var right_on := false
	gas_val = 0.0
	brake_val = 0.0
	handbrake_val = false
	nitro_val = false
	var new_horn := false
	for pad in _touch_pads:
		var active := (pad["fingers"] as Array).size() > 0
		match pad["id"]:
			"left": left_on = active
			"right": right_on = active
			"gas": gas_val = 1.0 if active else 0.0
			"brake": brake_val = 1.0 if active else 0.0
			"hb": handbrake_val = active
			"nitro": nitro_val = active
			"horn": new_horn = active
	if not _use_wheel:
		steer_val = (1.0 if left_on else 0.0) - (1.0 if right_on else 0.0)
	if new_horn != horn_val:
		horn_val = new_horn
		emit_signal("horn_changed", horn_val)
