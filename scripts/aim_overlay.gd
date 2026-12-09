class_name AimOverlay
extends Node2D

var show_aim: bool = false
var striker_pos: Vector2 = Vector2.ZERO
var aim_dir: Vector2 = Vector2.UP
var power_ratio: float = 0.0
var is_placement_valid: bool = true
var show_ready_ring: bool = false
var striker_radius: float = 21.5

func _draw() -> void:
	if show_ready_ring and not show_aim:
		var ring_col := Color(0.20, 0.92, 0.60, 0.72) if is_placement_valid else Color(1.0, 0.22, 0.25, 0.85)
		draw_arc(striker_pos, striker_radius + 8.0, 0.0, TAU, 36, ring_col, 3.5, true)
		if is_placement_valid:
			draw_arc(striker_pos, striker_radius + 14.0, 0.0, TAU, 36, Color(0.98, 0.82, 0.25, 0.35), 2.0, true)

	if not show_aim or power_ratio < 0.04:
		return

	# Power color gradient: Green -> Gold -> Crimson
	var pcol := Color(0.18, 0.95, 0.45)
	if power_ratio > 0.72:
		pcol = Color(1.0, 0.25, 0.22)
	elif power_ratio > 0.38:
		pcol = Color(1.0, 0.78, 0.15)

	# Expanding power ring around striker
	var ring_r := striker_radius + 16.0 + power_ratio * 68.0
	draw_circle(striker_pos, ring_r, Color(pcol.r, pcol.g, pcol.b, 0.14))
	draw_arc(striker_pos, ring_r, 0.0, TAU, 48, Color(pcol.r, pcol.g, pcol.b, 0.85), 4.0, true)

	# Dotted aim line forward
	var line_len := 120.0 + power_ratio * 240.0
	var step := 18.0
	var d := striker_radius + 14.0
	while d < line_len:
		var pt := striker_pos + aim_dir * d
		var alpha := clampf(1.0 - (d / (line_len + 40.0)), 0.25, 0.95)
		draw_circle(pt, 4.0, Color(1.0, 1.0, 1.0, alpha))
		d += step

	# Ghost target reticle at tip
	var tip := striker_pos + aim_dir * line_len
	draw_arc(tip, 12.0, 0.0, TAU, 24, Color(pcol.r, pcol.g, pcol.b, 0.9), 2.5, true)
	draw_circle(tip, 3.5, pcol)

	# Pullback arrow behind striker
	var back_pt := striker_pos - aim_dir * (striker_radius + 12.0 + power_ratio * 58.0)
	draw_line(striker_pos - aim_dir * striker_radius, back_pt, pcol, 4.5, true)
	draw_circle(back_pt, 6.5, pcol)
