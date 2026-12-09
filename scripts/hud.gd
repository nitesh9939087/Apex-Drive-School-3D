class_name GameHUD
extends CanvasLayer

signal car_selected(index: int)
signal mode_selected(mode: String)
signal drive_pressed()
signal garage_pressed()
signal camera_pressed()
signal lights_pressed()
signal flip_pressed()

var _garage_panel: Control
var _drive_panel: Control
var _win_panel: Control

var _car_buttons: Array[Button] = []
var _mode_buttons: Dictionary = {}
var _car_title_lbl: Label
var _speed_lbl: Label
var _gear_lbl: Label
var _mission_lbl: Label
var _toast_lbl: Label
var _win_title_lbl: Label

# Multi-touch state tracked by touch finger index
var _touch_pads: Array[Dictionary] = []
var steer_val: float = 0.0
var gas_val: float = 0.0
var brake_val: float = 0.0
var handbrake_val: bool = false

func _ready() -> void:
	_build_garage_ui()
	_build_drive_ui()
	_build_win_ui()
	show_garage()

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

func show_win(title: String, stars: int) -> void:
	_win_title_lbl.text = "%s\n%s" % [title, "★".repeat(stars)]
	_win_panel.visible = true
	_reset_touch()

func update_telemetry(speed_kmh: float, gear: String) -> void:
	if _speed_lbl:
		_speed_lbl.text = "%d\nKM/H" % int(roundf(speed_kmh))
	if _gear_lbl:
		_gear_lbl.text = gear

func update_mission(info: String, toast: String) -> void:
	if _mission_lbl and info != "":
		_mission_lbl.text = info
	if _toast_lbl and toast != "":
		_toast_lbl.text = toast
		_toast_lbl.visible = true

func set_selected_car_label(text: String, idx: int) -> void:
	if _car_title_lbl:
		_car_title_lbl.text = text
	for i in range(_car_buttons.size()):
		_car_buttons[i].modulate = Color(1.0, 0.85, 0.2) if i == idx else Color(0.85, 0.9, 1.0)

func set_selected_mode(mode: String) -> void:
	for k in _mode_buttons.keys():
		var b: Button = _mode_buttons[k]
		b.modulate = Color(0.2, 0.95, 1.0) if k == mode else Color(0.85, 0.9, 1.0)

func _build_garage_ui() -> void:
	_garage_panel = Control.new()
	_garage_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_garage_panel)

	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(28, 22)
	top_bar.size = Vector2(560, 82)
	_garage_panel.add_child(top_bar)

	var title := Label.new()
	title.text = "  APEX DRIVE SCHOOL 3D  •  GODOT ENGINE"
	title.add_theme_font_size_override("font_size", 24)
	top_bar.add_child(title)

	_car_title_lbl = Label.new()
	_car_title_lbl.position = Vector2(36, 118)
	_car_title_lbl.text = "Range Rover Velar"
	_car_title_lbl.add_theme_font_size_override("font_size", 30)
	_garage_panel.add_child(_car_title_lbl)

	# Car selector row (bottom left)
	var car_names := ["Range Rover Velar", "BMW i8", "Classic Taxi", "Ambulance"]
	var car_hbox := HBoxContainer.new()
	car_hbox.position = Vector2(28, 560)
	car_hbox.add_theme_constant_override("separation", 12)
	_garage_panel.add_child(car_hbox)

	for i in range(car_names.size()):
		var btn := Button.new()
		btn.text = car_names[i]
		btn.custom_minimum_size = Vector2(165, 64)
		btn.add_theme_font_size_override("font_size", 16)
		var idx := i
		btn.pressed.connect(func(): emit_signal("car_selected", idx))
		car_hbox.add_child(btn)
		_car_buttons.append(btn)

	# Mode selector (right side)
	var mode_vbox := VBoxContainer.new()
	mode_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mode_vbox.position = Vector2(-290, 28)
	mode_vbox.custom_minimum_size = Vector2(260, 240)
	mode_vbox.add_theme_constant_override("separation", 10)
	_garage_panel.add_child(mode_vbox)

	var modes := [
		{"id": "free", "label": "FREE ROAM CITY"},
		{"id": "parking", "label": "PARKING SCHOOL"},
		{"id": "checkpoints", "label": "CHECKPOINT RUN"},
	]
	for m in modes:
		var mb := Button.new()
		mb.text = m["label"]
		mb.custom_minimum_size = Vector2(250, 56)
		mb.add_theme_font_size_override("font_size", 17)
		var mid: String = m["id"]
		mb.pressed.connect(func(): emit_signal("mode_selected", mid))
		mode_vbox.add_child(mb)
		_mode_buttons[mid] = mb

	# Big DRIVE NOW button (bottom right)
	var drive_btn := Button.new()
	drive_btn.text = "DRIVE NOW ▶"
	drive_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	drive_btn.position = Vector2(-280, -108)
	drive_btn.size = Vector2(250, 78)
	drive_btn.modulate = Color(0.25, 1.0, 0.55)
	drive_btn.add_theme_font_size_override("font_size", 24)
	drive_btn.pressed.connect(func(): emit_signal("drive_pressed"))
	_garage_panel.add_child(drive_btn)

func _build_drive_ui() -> void:
	_drive_panel = Control.new()
	_drive_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drive_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drive_panel)

	# Top-left utility buttons
	var top_btns := HBoxContainer.new()
	top_btns.position = Vector2(20, 18)
	top_btns.add_theme_constant_override("separation", 10)
	_drive_panel.add_child(top_btns)

	var btn_specs := [
		{"text": "GARAGE", "sig": "garage_pressed"},
		{"text": "CAM", "sig": "camera_pressed"},
		{"text": "LIGHTS", "sig": "lights_pressed"},
		{"text": "FLIP 180°", "sig": "flip_pressed"},
	]
	for bs in btn_specs:
		var b := Button.new()
		b.text = bs["text"]
		b.custom_minimum_size = Vector2(96, 48)
		b.add_theme_font_size_override("font_size", 15)
		var sname: String = bs["sig"]
		b.pressed.connect(func(): emit_signal(sname))
		top_btns.add_child(b)

	# Top-center mission label
	_mission_lbl = Label.new()
	_mission_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_mission_lbl.position = Vector2(-180, 22)
	_mission_lbl.size = Vector2(360, 44)
	_mission_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_lbl.add_theme_font_size_override("font_size", 22)
	_drive_panel.add_child(_mission_lbl)

	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.position = Vector2(-220, 72)
	_toast_lbl.size = Vector2(440, 36)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.modulate = Color(0.25, 0.95, 1.0)
	_toast_lbl.add_theme_font_size_override("font_size", 18)
	_drive_panel.add_child(_toast_lbl)

	# Top-right Speed & Gear
	_speed_lbl = Label.new()
	_speed_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed_lbl.position = Vector2(-150, 18)
	_speed_lbl.size = Vector2(125, 70)
	_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_lbl.text = "0\nKM/H"
	_speed_lbl.add_theme_font_size_override("font_size", 24)
	_drive_panel.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gear_lbl.position = Vector2(-210, 24)
	_gear_lbl.size = Vector2(52, 52)
	_gear_lbl.text = "D"
	_gear_lbl.modulate = Color(1.0, 0.8, 0.2)
	_gear_lbl.add_theme_font_size_override("font_size", 32)
	_drive_panel.add_child(_gear_lbl)

	# Touch pads (multi-touch via _input)
	_add_touch_pad("left", "◀", Vector2(28, -155), Vector2(130, 125), Control.PRESET_BOTTOM_LEFT, Color(0.2, 0.75, 1.0, 0.35))
	_add_touch_pad("right", "▶", Vector2(174, -155), Vector2(130, 125), Control.PRESET_BOTTOM_LEFT, Color(0.2, 0.75, 1.0, 0.35))
	_add_touch_pad("hb", "HB", Vector2(-385, -135), Vector2(96, 100), Control.PRESET_BOTTOM_RIGHT, Color(1.0, 0.7, 0.15, 0.35))
	_add_touch_pad("brake", "BRAKE", Vector2(-275, -145), Vector2(115, 115), Control.PRESET_BOTTOM_RIGHT, Color(1.0, 0.25, 0.3, 0.42))
	_add_touch_pad("gas", "GAS", Vector2(-145, -185), Vector2(118, 155), Control.PRESET_BOTTOM_RIGHT, Color(0.2, 0.95, 0.45, 0.45))

func _add_touch_pad(action_id: String, label_txt: String, offset: Vector2, sz: Vector2, anchor_preset: Control.LayoutPreset, bg: Color) -> void:
	var panel := ColorRect.new()
	panel.set_anchors_preset(anchor_preset)
	panel.position = offset
	panel.size = sz
	panel.color = bg
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_panel.add_child(panel)

	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.text = label_txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	panel.add_child(lbl)

	_touch_pads.append({"id": action_id, "node": panel, "fingers": []})

func _build_win_ui() -> void:
	_win_panel = PanelContainer.new()
	_win_panel.set_anchors_preset(Control.PRESET_CENTER)
	_win_panel.position = Vector2(-210, -110)
	_win_panel.size = Vector2(420, 220)
	_drive_panel.add_child(_win_panel)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_win_panel.add_child(vb)

	_win_title_lbl = Label.new()
	_win_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_title_lbl.add_theme_font_size_override("font_size", 26)
	vb.add_child(_win_title_lbl)

	var ok_btn := Button.new()
	ok_btn.text = "BACK TO GARAGE"
	ok_btn.custom_minimum_size = Vector2(220, 56)
	ok_btn.pressed.connect(func(): emit_signal("garage_pressed"))
	vb.add_child(ok_btn)

func _input(event: InputEvent) -> void:
	if not _drive_panel.visible:
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		for pad in _touch_pads:
			var rect: Rect2 = (pad["node"] as Control).get_global_rect()
			var fingers: Array = pad["fingers"]
			if te.pressed and rect.has_point(te.position):
				if not fingers.has(te.index):
					fingers.append(te.index)
			elif not te.pressed:
				fingers.erase(te.index)
		_recompute_touch()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		for pad in _touch_pads:
			var rect: Rect2 = (pad["node"] as Control).get_global_rect()
			var fingers: Array = pad["fingers"]
			if rect.has_point(de.position):
				if not fingers.has(de.index):
					fingers.append(de.index)
			else:
				fingers.erase(de.index)
		_recompute_touch()

func _reset_touch() -> void:
	for pad in _touch_pads:
		(pad["fingers"] as Array).clear()
	steer_val = 0.0
	gas_val = 0.0
	brake_val = 0.0
	handbrake_val = false

func _recompute_touch() -> void:
	var left_on := false
	var right_on := false
	gas_val = 0.0
	brake_val = 0.0
	handbrake_val = false
	for pad in _touch_pads:
		var active := (pad["fingers"] as Array).size() > 0
		match pad["id"]:
			"left": left_on = active
			"right": right_on = active
			"gas": gas_val = 1.0 if active else 0.0
			"brake": brake_val = 1.0 if active else 0.0
			"hb": handbrake_val = active
	steer_val = (1.0 if left_on else 0.0) - (1.0 if right_on else 0.0)
