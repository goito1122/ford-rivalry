class_name MobileTouchControls
extends Control

## Multi-touch NFS-Mobile style steering, gas pedal, handbrake/drift, nitro & action icons.
## Shown ONLY when mobile/touchscreen is detected (or ?mobile=1 / F2 test mode).

signal cam_pressed()
signal reset_pressed()
signal garage_pressed()

var touch_throttle: float = 0.0
var touch_steer: float = 0.0
var touch_handbrake: bool = false
var touch_nitro: bool = false

var _active_touches: Dictionary = {}  # finger_id -> button_id
var _pressed_counts: Dictionary = {
	"left": 0, "right": 0, "gas": 0, "brake": 0, "drift": 0, "nitro": 0,
	"cam": 0, "reset": 0, "garage": 0,
}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		queue_redraw()


func _button_defs() -> Array:
	var vp_sz: Vector2 = get_viewport_rect().size
	var w: float = vp_sz.x if vp_sz.x > 100.0 else (size.x if size.x > 100.0 else 1280.0)
	var h: float = vp_sz.y if vp_sz.y > 100.0 else (size.y if size.y > 100.0 else 720.0)
	return [
		# Bottom-Left circular steering buttons (<< and >>)
		{"id": "left",  "shape": "circle", "rect": Rect2(32.0, h - 144.0, 114.0, 114.0)},
		{"id": "right", "shape": "circle", "rect": Rect2(166.0, h - 144.0, 114.0, 114.0)},
		# Bottom-Right gas pedal (tall right), handbrake/drift (center-right), nitro (above), brake/rev (left)
		{"id": "gas",   "shape": "rrect",  "rect": Rect2(w - 118.0, h - 206.0, 88.0, 176.0)},
		{"id": "nitro", "shape": "rrect",  "rect": Rect2(w - 118.0, h - 278.0, 88.0, 56.0)},
		{"id": "drift", "shape": "rrect",  "rect": Rect2(w - 234.0, h - 126.0, 96.0, 96.0)},
		{"id": "brake", "shape": "rrect",  "rect": Rect2(w - 332.0, h - 106.0, 80.0, 76.0)},
		# Top-Left radar side utility icons (Camera, Reset/Respawn, Menu/Garage)
		{"id": "garage", "shape": "circle", "rect": Rect2(18.0, 14.0, 42.0, 42.0)},
		{"id": "cam",    "shape": "circle", "rect": Rect2(198.0, 84.0, 40.0, 40.0)},
		{"id": "reset",  "shape": "circle", "rect": Rect2(198.0, 134.0, 40.0, 40.0)},
	]


func _hit_test(pos: Vector2) -> String:
	for b in _button_defs():
		var r: Rect2 = b["rect"]
		if str(b["shape"]) == "circle":
			var c: Vector2 = r.get_center()
			if pos.distance_to(c) <= r.size.x * 0.56:
				return str(b["id"])
		else:
			if r.grow(8.0).has_point(pos):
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
	elif bid == "garage":
		garage_pressed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		var bid: String = _hit_test(ev.position)
		if ev.pressed:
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
		if evm.pressed and bid != "":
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
		var fill := Color(0.14, 0.68, 1.0, 0.46) if active else Color(0.06, 0.09, 0.16, 0.44)
		var rim := Color(0.32, 0.92, 1.0, 0.95) if active else Color(0.88, 0.94, 1.0, 0.52)
		if bid == "nitro":
			fill = Color(1.0, 0.52, 0.08, 0.58) if active else Color(0.12, 0.14, 0.22, 0.56)
			rim = Color(1.0, 0.84, 0.28, 0.98) if active else Color(0.18, 0.86, 1.0, 0.85)
		elif bid == "drift":
			rim = Color(1.0, 0.68, 0.18, 0.95) if active else Color(0.88, 0.94, 1.0, 0.52)

		var c: Vector2 = r.get_center()
		if str(b["shape"]) == "circle":
			draw_circle(c, r.size.x * 0.5, fill)
			draw_arc(c, r.size.x * 0.5, 0.0, TAU, 36, rim, 2.2, true)
		else:
			_draw_rrect(r, fill, rim, 16.0)

		var ic := Color(1.0, 1.0, 1.0, 0.96) if active else Color(0.92, 0.95, 1.0, 0.86)
		if bid == "left":
			_draw_chevron(c + Vector2(-7, 0), -1.0, 20.0, ic)
			_draw_chevron(c + Vector2(10, 0), -1.0, 20.0, ic)
		elif bid == "right":
			_draw_chevron(c + Vector2(-10, 0), 1.0, 20.0, ic)
			_draw_chevron(c + Vector2(7, 0), 1.0, 20.0, ic)
		elif bid == "gas":
			for off_y in [-28.0, 0.0, 28.0]:
				draw_line(c + Vector2(-18, off_y + 10), c + Vector2(0, off_y - 10), ic, 5.5, true)
				draw_line(c + Vector2(0, off_y - 10), c + Vector2(18, off_y + 10), ic, 5.5, true)
		elif bid == "nitro":
			# Stacked Nitro bars ///
			for off_x in [-20.0, -7.0, 6.0, 19.0]:
				draw_line(c + Vector2(off_x - 4, 12), c + Vector2(off_x + 4, -12), Color(0.18, 0.92, 1.0, 0.96) if not active else Color(1.0, 0.94, 0.5, 1.0), 5.0, true)
		elif bid == "drift":
			# Handbrake lever icon!
			draw_line(c + Vector2(-16, 16), c + Vector2(14, -14), ic, 6.5, true)
			draw_circle(c + Vector2(-16, 16), 6.0, ic)
			draw_arc(c + Vector2(-12, 12), 20.0, -PI * 0.5, 0.0, 16, ic, 2.6, true)
		elif bid == "brake":
			draw_arc(c, 16.0, 0.0, TAU, 24, Color(1.0, 0.42, 0.36, 0.92), 3.4, true)
			draw_line(c + Vector2(-10, 0), c + Vector2(10, 0), Color(1.0, 0.42, 0.36, 0.92), 4.0, true)
		elif bid == "cam":
			# Video camera vector icon
			draw_rect(Rect2(c.x - 10, c.y - 6, 14, 12), ic, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(4, 0), c + Vector2(11, -5), c + Vector2(11, 5)]), ic)
		elif bid == "reset":
			# Circular respawn arrow
			draw_arc(c, 10.0, 0.4, TAU - 0.6, 20, ic, 2.4, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(11, -3), c + Vector2(5, -8), c + Vector2(4, 0)]), ic)
		elif bid == "garage":
			# Menu bars icon (≡)
			for oy in [-6.0, 0.0, 6.0]:
				draw_line(c + Vector2(-9, oy), c + Vector2(9, oy), ic, 2.6, true)
