class_name RadarView
extends Control

var player_pos: Vector3 = Vector3.ZERO
var player_yaw: float = 0.0
var boat_pos: Vector3 = Vector3.ZERO
var remote_positions: Array[Vector3] = []

func _ready() -> void:
	custom_minimum_size = Vector2(156, 156)

func _draw() -> void:
	var c := size * 0.5
	var rad := minf(size.x, size.y) * 0.48
	draw_circle(c, rad, Color(0.03, 0.11, 0.14, 0.85))
	draw_arc(c, rad, 0.0, TAU, 36, Color("#2ED573"), 2.0)
	for r in [rad * 0.33, rad * 0.66]:
		draw_arc(c, r, 0.0, TAU, 24, Color(0.18, 0.84, 0.45, 0.25), 1.0)

	var scale := 0.14
	var to_radar = func(wx: float, wz: float) -> Vector2:
		var dx := wx - player_pos.x
		var dz := wz - player_pos.z
		var cs := cos(player_yaw)
		var sn := sin(player_yaw)
		var rx := dx * cs - dz * sn
		var rz := dx * sn + dz * cs
		var p := c + Vector2(rx, rz) * scale
		var diff := p - c
		if diff.length() > rad - 6.0:
			p = c + diff.normalized() * (rad - 6.0)
		return p

	# Mini islands
	for mi in Config.MINI_ISLANDS:
		var mp: Vector3 = mi["pos"]
		draw_circle(to_radar.call(mp.x, mp.z), 3.0, Color(0.6, 0.9, 0.7, 0.55))

	# 5 Main Islands
	for isl in Config.ISLANDS:
		var ip: Vector3 = isl["pos"]
		var id: int = int(isl["id"])
		var unlocked := GameState.unlocked_islands.has(id)
		var pt: Vector2 = to_radar.call(ip.x, ip.z)
		var ir := maxf(5.0, float(isl["radius"]) * scale)
		draw_circle(pt, ir, Color("#FFEF4D") if unlocked else Color(0.8, 0.8, 0.8, 0.35))
		if I18n.ui_font != null:
			draw_string(I18n.ui_font, pt + Vector2(-4, 4), str(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.BLACK)

	# Boat
	var bp: Vector2 = to_radar.call(boat_pos.x, boat_pos.z)
	draw_rect(Rect2(bp - Vector2(3, 3), Vector2(6, 6)), Color("#00D2FF"))

	# Remote players
	for rp in remote_positions:
		var pt: Vector2 = to_radar.call(rp.x, rp.z)
		draw_circle(pt, 3.5, Color("#2ED573"))

	# Center player arrow
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(-4, 4), c + Vector2(4, 4)]), Color.WHITE)
