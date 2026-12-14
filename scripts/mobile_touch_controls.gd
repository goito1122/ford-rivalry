class_name MobileTouchControls
extends Control

## Multi-touch NFS-Mobile style steering, gas pedal, handbrake/drift, nitro & action icons.
## Shown ONLY when mobile/touchscreen is detected (or ?mobile=1 / F2 test mode).

signal cam_pressed()
signal reset_pressed()
signal menu_pressed()

var touch_throttle: float = 0.0
var touch_steer: float = 0.0
var touch_handbrake: bool = false
var touch_nitro: bool = false

var _active_touches: Dictionary = {}  # finger_id -> button_id
var _pressed_counts: Dictionary = {
	"left": 0, "right": 0, "gas": 0, "brake": 0, "drift": 0, "nitro": 0,
	"cam": 0, "reset": 0, "menu": 0,
}
var _resume_ignore_until_msec: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		queue_redraw()


func _get_touch_scale() -> float:
	var gs := get_node_or_null("/root/GameState")
	if gs and "touch_scale" in gs:
		return clampf(float(gs.touch_scale), 0.80, 1.25)
	return 1.0


func _button_defs() -> Array:
	var vp_sz: Vector2 = get_viewport_rect().size
	var w: float = vp_sz.x if vp_sz.x > 100.0 else (size.x if size.x > 100.0 else 1280.0)
	var h: float = vp_sz.y if vp_sz.y > 100.0 else (size.y if size.y > 100.0 else 720.0)
	var s: float = _get_touch_scale()
	var d_steer: float = 146.0 * s
	var gap_steer: float = 24.0 * s
	var y_steer: float = h - 34.0 - d_steer
	var w_gas: float = 116.0 * s
	var h_gas: float = 190.0 * s
	var d_nitro: float = 128.0 * s
	var d_drift: float = 124.0 * s
	var w_brk: float = 108.0 * s
	var h_brk: float = 106.0 * s
	var x_gas: float = w - 34.0 - w_gas
	var y_gas: float = h - 30.0 - h_gas
	var x_nitro: float = x_gas + (w_gas - d_nitro) * 0.5
	var y_nitro: float = y_gas - 24.0 * s - d_nitro
	var x_drift: float = x_gas - 20.0 * s - d_drift
	var y_drift: float = h - 34.0 - d_drift
	var x_brk: float = x_drift - 20.0 * s - w_brk
	var y_brk: float = h - 34.0 - h_brk
	var d_menu: float = 56.0 * clampf(s, 0.85, 1.18)
	var d_util: float = 54.0 * clampf(s, 0.85, 1.18)
	return [
		# Bottom-Left large circular steering buttons (<< and >>) anchored safely
		{"id": "left",  "shape": "circle", "rect": Rect2(34.0, y_steer, d_steer, d_steer)},
		{"id": "right", "shape": "circle", "rect": Rect2(34.0 + d_steer + gap_steer, y_steer, d_steer, d_steer)},
		# Bottom-Right: wide Gas pedal, BIG circular Nitro ball above it, Drift ball & Brake pad
		{"id": "gas",   "shape": "rrect",  "rect": Rect2(x_gas, y_gas, w_gas, h_gas)},
		{"id": "nitro", "shape": "circle", "rect": Rect2(x_nitro, y_nitro, d_nitro, d_nitro)},
		{"id": "drift", "shape": "circle", "rect": Rect2(x_drift, y_drift, d_drift, d_drift)},
		{"id": "brake", "shape": "rrect",  "rect": Rect2(x_brk, y_brk, w_brk, h_brk)},
		# Top-Left utility icons (Menu / Camera / Reset) avoiding radar overlap
		{"id": "menu",  "shape": "circle", "rect": Rect2(18.0, 12.0, d_menu, d_menu)},
		{"id": "cam",   "shape": "circle", "rect": Rect2(200.0, 82.0, d_util, d_util)},
		{"id": "reset", "shape": "circle", "rect": Rect2(200.0, 82.0 + d_util + 12.0, d_util, d_util)},
	]


func _hit_test(pos: Vector2) -> String:
	for b in _button_defs():
		var r: Rect2 = b["rect"]
		if str(b["shape"]) == "circle":
			var c: Vector2 = r.get_center()
			if pos.distance_to(c) <= r.size.x * 0.58:
				return str(b["id"])
		else:
			if r.grow(12.0).has_point(pos):
				return str(b["id"])
	return ""


func _recompute_outputs() -> void:
	for k in _pressed_counts.keys():
		_pressed_counts[k] = 0
	for fid in _active_touches.keys():
		var bid: String = str(_active_touches[fid])
		if _pressed_counts.has(bid):
			_pressed_counts[bid] += 1

	var l_on: bool = _pressed_counts["left"] > 0
	var r_on: bool = _pressed_counts["right"] > 0
	touch_steer = (1.0 if l_on else 0.0) - (1.0 if r_on else 0.0)

	var gas_on: bool = _pressed_counts["gas"] > 0 or _pressed_counts["nitro"] > 0
	var brk_on: bool = _pressed_counts["brake"] > 0
	touch_throttle = (1.0 if gas_on else 0.0) - (1.0 if brk_on else 0.0)
	touch_handbrake = _pressed_counts["drift"] > 0
	touch_nitro = _pressed_counts["nitro"] > 0
	queue_redraw()


func _trigger_tap_action(bid: String) -> void:
	if bid == "cam":
		cam_pressed.emit()
	elif bid == "reset":
		reset_pressed.emit()
	elif bid == "menu":
		menu_pressed.emit()
		clear_all_touches()


func set_resume_guard(delay_ms: int = 180) -> void:
	_resume_ignore_until_msec = Time.get_ticks_msec() + maxi(delay_ms, 0)


func _input(event: InputEvent) -> void:
	if not visible or (is_inside_tree() and get_tree().paused):
		return
	var guarded: bool = Time.get_ticks_msec() < _resume_ignore_until_msec
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		var bid: String = _hit_test(ev.position)
		if ev.pressed:
			if guarded:
				if bid != "":
					get_viewport().set_input_as_handled()
				return
			if bid != "":
				_active_touches[ev.index] = bid
				_trigger_tap_action(bid)
				_recompute_outputs()
				get_viewport().set_input_as_handled()
		else:
			if _active_touches.has(ev.index):
				_active_touches.erase(ev.index)
				_recompute_outputs()
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if guarded:
			return
		var evd := event as InputEventScreenDrag
		if _active_touches.has(evd.index):
			var bid: String = _hit_test(evd.position)
			if bid in ["left", "right", "gas", "nitro", "drift", "brake"]:
				_active_touches[evd.index] = bid
			elif bid == "":
				_active_touches.erase(evd.index)
			_recompute_outputs()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Allows desktop preview/testing when ?mobile=1 or F2 is active
		var evm := event as InputEventMouseButton
		var bid: String = _hit_test(evm.position)
		if evm.pressed:
			if guarded:
				if bid != "":
					get_viewport().set_input_as_handled()
				return
			if bid != "":
				_active_touches[999] = bid
				_trigger_tap_action(bid)
				_recompute_outputs()
				get_viewport().set_input_as_handled()
		elif not evm.pressed and _active_touches.has(999):
			_active_touches.erase(999)
			_recompute_outputs()


func clear_all_touches() -> void:
	_active_touches.clear()
	_recompute_outputs()


func _draw_rrect(rect: Rect2, col: Color, border: Color, rad: float = 16.0) -> void:
	var pts := PackedVector2Array()
	var corners := [
		Vector2(rect.position.x + rad, rect.position.y + rad),
		Vector2(rect.end.x - rad, rect.position.y + rad),
		Vector2(rect.end.x - rad, rect.end.y - rad),
		Vector2(rect.position.x + rad, rect.end.y - rad),
	]
	var angles := [[PI, PI * 1.5], [PI * 1.5, TAU], [0.0, PI * 0.5], [PI * 0.5, PI]]
	for ci in range(4):
		var c: Vector2 = corners[ci]
		var a0: float = angles[ci][0]
		var a1: float = angles[ci][1]
		for s in range(6):
			var ang: float = lerpf(a0, a1, s / 5.0)
			pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, border, 2.0, true)


func _draw_chevron(center: Vector2, dir: float, sz: float, col: Color) -> void:
	# dir = -1 left, +1 right
	var thick: float = 5.5
	var p_top := center + Vector2(-dir * sz * 0.35, -sz * 0.65)
	var p_mid := center + Vector2(dir * sz * 0.45, 0.0)
	var p_bot := center + Vector2(-dir * sz * 0.35, sz * 0.65)
	draw_line(p_top, p_mid, col, thick, true)
	draw_line(p_mid, p_bot, col, thick, true)


func _draw() -> void:
	for b in _button_defs():
		var bid: String = str(b["id"])
		var r: Rect2 = b["rect"]
		var active: bool = _pressed_counts.get(bid, 0) > 0
		var fill := Color(0.14, 0.68, 1.0, 0.48) if active else Color(0.06, 0.09, 0.16, 0.46)
		var rim := Color(0.32, 0.92, 1.0, 0.96) if active else Color(0.88, 0.94, 1.0, 0.56)
		if bid == "nitro":
			fill = Color(1.0, 0.52, 0.08, 0.68) if active else Color(0.06, 0.20, 0.36, 0.66)
			rim = Color(1.0, 0.88, 0.32, 1.0) if active else Color(0.14, 0.90, 1.0, 0.96)
		elif bid == "drift":
			fill = Color(0.95, 0.56, 0.12, 0.50) if active else Color(0.08, 0.10, 0.16, 0.46)
			rim = Color(1.0, 0.76, 0.22, 0.98) if active else Color(0.95, 0.72, 0.36, 0.64)
		elif bid == "gas":
			fill = Color(0.12, 0.76, 0.48, 0.50) if active else Color(0.06, 0.12, 0.16, 0.48)
			rim = Color(0.36, 1.0, 0.68, 0.98) if active else Color(0.45, 0.92, 0.72, 0.65)
		elif bid == "brake":
			fill = Color(0.95, 0.26, 0.22, 0.50) if active else Color(0.12, 0.08, 0.12, 0.46)
			rim = Color(1.0, 0.45, 0.38, 0.98) if active else Color(0.95, 0.48, 0.44, 0.60)

		var c: Vector2 = r.get_center()
		if str(b["shape"]) == "circle":
			var rad_c: float = r.size.x * 0.5
			if bid == "nitro":
				# Outer halo + glossy inner nitro ball!
				draw_circle(c, rad_c + 5.0, Color(0.10, 0.85, 1.0, 0.22) if not active else Color(1.0, 0.60, 0.12, 0.32))
				draw_circle(c, rad_c, fill)
				draw_circle(c + Vector2(-rad_c * 0.22, -rad_c * 0.24), rad_c * 0.38, Color(1.0, 1.0, 1.0, 0.14))
				draw_arc(c, rad_c, 0.0, TAU, 40, rim, 3.6, true)
			else:
				draw_circle(c, rad_c, fill)
				draw_arc(c, rad_c, 0.0, TAU, 40, rim, 2.6, true)
		else:
			_draw_rrect(r, fill, rim, 22.0)

		var ic := Color(1.0, 1.0, 1.0, 0.98) if active else Color(0.94, 0.96, 1.0, 0.90)
		if bid == "left":
			_draw_chevron(c + Vector2(-10, 0), -1.0, 26.0, ic)
			_draw_chevron(c + Vector2(12, 0), -1.0, 26.0, ic)
		elif bid == "right":
			_draw_chevron(c + Vector2(-12, 0), 1.0, 26.0, ic)
			_draw_chevron(c + Vector2(10, 0), 1.0, 26.0, ic)
		elif bid == "gas":
			for off_y in [-34.0, 0.0, 34.0]:
				draw_line(c + Vector2(-24, off_y + 12), c + Vector2(0, off_y - 12), ic, 6.5, true)
				draw_line(c + Vector2(0, off_y - 12), c + Vector2(24, off_y + 12), ic, 6.5, true)
		elif bid == "nitro":
			# Lightning / Nitro bolt + NITRO label inside the big glowing ball!
			var bolt_col := Color(1.0, 0.96, 0.60, 1.0) if active else Color(0.32, 0.96, 1.0, 1.0)
			var bolt := PackedVector2Array([
				c + Vector2(6, -34),
				c + Vector2(-16, -2),
				c + Vector2(0, -2),
				c + Vector2(-8, 22),
				c + Vector2(18, -12),
				c + Vector2(2, -12),
			])
			draw_colored_polygon(bolt, bolt_col)
			if ThemeDB.fallback_font:
				draw_string(ThemeDB.fallback_font, c + Vector2(-26, 42), "NITRO", HORIZONTAL_ALIGNMENT_CENTER, 52, 16, Color(1.0, 1.0, 1.0, 0.96))
		elif bid == "drift":
			# Big handbrake / drift icon
			draw_line(c + Vector2(-22, 22), c + Vector2(20, -20), ic, 7.5, true)
			draw_circle(c + Vector2(-22, 22), 8.0, ic)
			draw_arc(c + Vector2(-16, 16), 28.0, -PI * 0.5, 0.0, 18, ic, 3.2, true)
		elif bid == "brake":
			draw_arc(c, 22.0, 0.0, TAU, 28, Color(1.0, 0.45, 0.38, 0.96), 4.2, true)
			draw_line(c + Vector2(-14, 0), c + Vector2(14, 0), Color(1.0, 0.45, 0.38, 0.96), 4.8, true)
		elif bid == "cam":
			draw_rect(Rect2(c.x - 13, c.y - 8, 18, 16), ic, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(5, 0), c + Vector2(15, -7), c + Vector2(15, 7)]), ic)
		elif bid == "reset":
			draw_arc(c, 13.0, 0.4, TAU - 0.6, 20, ic, 3.0, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(14, -4), c + Vector2(6, -10), c + Vector2(5, 1)]), ic)
		elif bid == "menu":
			for oy in [-8.0, 0.0, 8.0]:
				draw_line(c + Vector2(-12, oy), c + Vector2(12, oy), ic, 3.2, true)
