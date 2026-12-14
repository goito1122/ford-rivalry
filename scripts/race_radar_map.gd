class_name RaceRadarMap
extends Control

## Live NFS-Mobile style circular rotating radar minimap.
## Car stays near bottom-center heading UP so upcoming corners are crystal clear.

var track_pts: PackedVector2Array = PackedVector2Array()
var shortcut_pts: PackedVector2Array = PackedVector2Array()
var car_pos_xz: Vector2 = Vector2.ZERO
var car_heading_rad: float = 0.0
var next_cp_xz: Vector2 = Vector2.ZERO
var has_cp: bool = false
var accent_color: Color = Color(0.0, 0.88, 1.0, 1.0)
var _last_redraw_ms: int = 0

const RADAR_SCALE: float = 0.28  # pixels per meter (~265m look-ahead on enlarged 2.35km track)


func configure_track(main_loop: Array, shortcut: Array, p_accent: Color) -> void:
	track_pts.clear()
	var step: int = maxi(1, int(floor(float(main_loop.size()) / 72.0)))
	for i in range(0, main_loop.size(), step):
		track_pts.append(main_loop[i])
	shortcut_pts.clear()
	for spt in shortcut:
		shortcut_pts.append(spt)
	accent_color = p_accent
	_last_redraw_ms = 0
	queue_redraw()


func update_car_state(pos3: Vector3, forward3: Vector3, cp3: Vector3, cp_valid: bool) -> void:
	car_pos_xz = Vector2(pos3.x, pos3.z)
	var fwd := Vector2(forward3.x, forward3.z)
	if fwd.length_squared() > 0.0001:
		car_heading_rad = atan2(fwd.x, fwd.y)
	next_cp_xz = Vector2(cp3.x, cp3.z)
	has_cp = cp_valid
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_redraw_ms >= 50:
		_last_redraw_ms = now_ms
		queue_redraw()


func _world_to_radar(wxz: Vector2, center: Vector2, c: float, s: float) -> Vector2:
	# Rotate world offset around player so car forward points strictly UP (-Y on 2D Control)
	var d: Vector2 = (wxz - car_pos_xz) * RADAR_SCALE
	var rx: float = -(d.x * c - d.y * s)
	var ry: float = -(d.x * s + d.y * c)
	return center + Vector2(rx, ry)


func _clip_segment_to_circle(p0: Vector2, p1: Vector2, center: Vector2, max_r: float) -> Array:
	var a: Vector2 = p0 - center
	var b: Vector2 = p1 - center
	var r2: float = max_r * max_r
	var in0: bool = a.length_squared() <= r2
	var in1: bool = b.length_squared() <= r2
	if in0 and in1:
		return [p0, p1]
	var d: Vector2 = b - a
	var aa: float = d.length_squared()
	if aa < 0.0001:
		return []
	var bb: float = 2.0 * a.dot(d)
	var cc: float = a.length_squared() - r2
	var disc: float = bb * bb - 4.0 * aa * cc
	if disc <= 0.0:
		return []
	var sq: float = sqrt(disc)
	var t0: float = clampf((-bb - sq) / (2.0 * aa), 0.0, 1.0)
	var t1: float = clampf((-bb + sq) / (2.0 * aa), 0.0, 1.0)
	if t1 <= t0 + 0.001:
		return []
	return [p0.lerp(p1, t0), p0.lerp(p1, t1)]


func _draw() -> void:
	var rad: float = minf(size.x, size.y) * 0.5 - 3.0
	if rad <= 10.0:
		return
	var circle_center: Vector2 = size * 0.5
	var car_anchor: Vector2 = circle_center + Vector2(0.0, rad * 0.24)

	# 1) Dark translucent radar disc + outer glow border
	draw_circle(circle_center, rad, Color(0.03, 0.05, 0.09, 0.72))
	draw_arc(circle_center, rad, 0.0, TAU, 48, Color(0.65, 0.76, 0.90, 0.42), 1.6, true)
	draw_arc(circle_center, rad * 0.56, 0.0, TAU, 36, Color(0.35, 0.48, 0.65, 0.14), 1.0, true)

	var c: float = cos(car_heading_rad)
	var s: float = sin(car_heading_rad)
	var clip_r: float = rad - 5.0

	# 2) Dirt/Sand Off-Road Shortcut branch
	if shortcut_pts.size() >= 2:
		var sc_strip := PackedVector2Array()
		for i in range(shortcut_pts.size() - 1):
			var a := _world_to_radar(shortcut_pts[i], car_anchor, c, s)
			var b := _world_to_radar(shortcut_pts[i + 1], car_anchor, c, s)
			var seg := _clip_segment_to_circle(a, b, circle_center, clip_r)
			if seg.size() == 2:
				if sc_strip.size() == 0 or sc_strip[sc_strip.size() - 1].distance_squared_to(seg[0]) > 1.0:
					if sc_strip.size() >= 2:
						draw_polyline(sc_strip, Color(1.0, 0.64, 0.18, 0.72), 6.5, false)
					sc_strip = PackedVector2Array([seg[0], seg[1]])
				else:
					sc_strip.append(seg[1])
		if sc_strip.size() >= 2:
			draw_polyline(sc_strip, Color(1.0, 0.64, 0.18, 0.72), 6.5, false)

	# 3) Main Asphalt Closed Loop Ribbon (batched polyline strips instead of per-segment draw_line!)
	var n: int = track_pts.size()
	if n >= 3:
		var strips: Array[PackedVector2Array] = []
		var cur_strip := PackedVector2Array()
		for i in range(n):
			var a := _world_to_radar(track_pts[i], car_anchor, c, s)
			var b := _world_to_radar(track_pts[(i + 1) % n], car_anchor, c, s)
			var seg := _clip_segment_to_circle(a, b, circle_center, clip_r)
			if seg.size() == 2:
				if cur_strip.size() == 0:
					cur_strip.append(seg[0])
					cur_strip.append(seg[1])
				elif cur_strip[cur_strip.size() - 1].distance_squared_to(seg[0]) <= 1.0:
					cur_strip.append(seg[1])
				else:
					strips.append(cur_strip)
					cur_strip = PackedVector2Array([seg[0], seg[1]])
			elif cur_strip.size() >= 2:
				strips.append(cur_strip)
				cur_strip = PackedVector2Array()
			else:
				cur_strip.clear()
		if cur_strip.size() >= 2:
			strips.append(cur_strip)
		for st in strips:
			draw_polyline(st, Color(0.08, 0.10, 0.14, 0.90), 12.0, false)
		for st in strips:
			draw_polyline(st, Color(0.76, 0.80, 0.86, 0.94), 8.0, false)

	# 4) Next Checkpoint Pin (clamped to radar edge if outside!)
	if has_cp:
		var cp_p := _world_to_radar(next_cp_xz, car_anchor, c, s)
		var off := cp_p - circle_center
		if off.length() > clip_r - 2.0:
			cp_p = circle_center + off.normalized() * (clip_r - 2.0)
		draw_circle(cp_p, 6.0, Color(accent_color.r, accent_color.g, accent_color.b, 0.35))
		draw_circle(cp_p, 3.6, accent_color)

	# 5) Player Directional Arrow Triangle at Car Anchor
	var tri := PackedVector2Array([
		car_anchor + Vector2(0.0, -9.0),
		car_anchor + Vector2(-6.5, 6.0),
		car_anchor + Vector2(0.0, 3.0),
		car_anchor + Vector2(6.5, 6.0),
	])
	draw_colored_polygon(tri, Color(1.0, 0.24, 0.28, 1.0))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), Color(1.0, 0.92, 0.92, 0.95), 1.4, true)
