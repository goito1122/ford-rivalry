extends Node

const SAVE_PATH: String = "user://profiles.json"

var profiles: Dictionary = {}
var current_user: String = ""
var remembered_user: String = ""

# Active session race selections
var selected_vehicle_id: String = "mustang_dark_horse"
var selected_track_id: String = "sunset_canyon"
var selected_mode: int = 0
var perf_preset: int = 0  # 0 = FLUJO 60, 1 = TURBO 60+, 2 = CALIDAD 30
var launch_from_garage: bool = false
var is_mobile_device: bool = false
var force_mobile_hud: bool = false
var preloaded_race_assets: Dictionary = {}

# Persistent audio & control settings (safe defaults for backward compatibility)
var audio_muted: bool = false
var master_volume: float = 1.0
var sfx_volume: float = 1.0
var steer_sensitivity: float = 1.0
var touch_scale: float = 1.0


func clear_preloaded_race_assets() -> void:
	preloaded_race_assets.clear()


func _ready() -> void:
	_detect_mobile_environment()
	_load_profiles()
	apply_audio_settings()


func _detect_mobile_environment() -> void:
	is_mobile_device = (
		OS.has_feature("mobile")
		or OS.has_feature("web_android")
		or OS.has_feature("web_ios")
		or DisplayServer.is_touchscreen_available()
	)
	if OS.has_feature("web"):
		var res = JavaScriptBridge.eval(
			"((typeof window !== 'undefined') && (window.__FORD_IS_MOBILE === true || ('ontouchstart' in window) || (navigator.maxTouchPoints > 0) || /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent) || window.location.search.indexOf('mobile=1') !== -1)) ? 1 : 0",
			true
		)
		if int(res) == 1 or str(res) == "true":
			is_mobile_device = true


func use_mobile_hud() -> bool:
	if not is_mobile_device and OS.has_feature("web"):
		var res = JavaScriptBridge.eval("(typeof window !== 'undefined' && (window.__FORD_IS_MOBILE === true || window.location.search.indexOf('mobile=1') !== -1)) ? 1 : 0", true)
		if int(res) == 1:
			is_mobile_device = true
	return is_mobile_device or force_mobile_hud


func _hash_pw(pw: String) -> String:
	return ("FRU_SALT_2026::" + pw).sha256_text()


func _make_new_profile(username: String, pw_hash: String, starter_cash: int = 25000, starter_gold: int = 120, starter_lvl: int = 1) -> Dictionary:
	return {
		"username": username,
		"password_hash": pw_hash,
		"level": starter_lvl,
		"xp": 0,
		"cash": starter_cash,
		"gold": starter_gold,
		"best_lap": 99999.0,
		"races_won": 0,
		"unlocked": ["mustang_dark_horse", "ford_territory", "ford_raptor"],
		"paints": {"mustang_dark_horse": 0, "ford_territory": 1, "ford_raptor": 6},
		"upgrades": {
			"mustang_dark_horse": {"speed": 0, "accel": 0, "handling": 0, "nitro": 0},
			"ford_territory": {"speed": 0, "accel": 0, "handling": 0, "nitro": 0},
			"ford_raptor": {"speed": 0, "accel": 0, "handling": 0, "nitro": 0},
		},
	}


func _load_profiles() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				profiles = parsed.get("profiles", {})
				remembered_user = str(parsed.get("remembered_user", ""))
				perf_preset = clampi(int(parsed.get("perf_preset", 0)), 0, 2)
				var cfg = parsed.get("settings", {})
				if cfg is Dictionary:
					audio_muted = bool(cfg.get("audio_muted", false))
					master_volume = clampf(float(cfg.get("master_volume", 1.0)), 0.0, 1.0)
					sfx_volume = clampf(float(cfg.get("sfx_volume", 1.0)), 0.0, 1.0)
					steer_sensitivity = clampf(float(cfg.get("steer_sensitivity", 1.0)), 0.60, 1.50)
					touch_scale = clampf(float(cfg.get("touch_scale", 1.0)), 0.80, 1.25)
					force_mobile_hud = bool(cfg.get("force_mobile_hud", false))
	# Ensure default showcase pilot RACER_FORD exists & all existing profiles have the newly unlocked Ford Trio!
	if not profiles.has("RACER_FORD"):
		profiles["RACER_FORD"] = _make_new_profile("RACER_FORD", _hash_pw("1234"), 145300, 550, 24)
	for uname in profiles.keys():
		var pr: Dictionary = profiles[uname]
		pr["unlocked"] = ["mustang_dark_horse", "ford_territory", "ford_raptor"]
		var pt: Dictionary = pr.get("paints", {})
		if not pt.has("ford_territory"):
			pt["ford_territory"] = 1
		if not pt.has("ford_raptor"):
			pt["ford_raptor"] = 6
		pr["paints"] = pt
	_save_profiles()


func get_settings_dict() -> Dictionary:
	return {
		"audio_muted": audio_muted,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"steer_sensitivity": steer_sensitivity,
		"touch_scale": touch_scale,
		"force_mobile_hud": force_mobile_hud,
	}


func apply_audio_settings() -> void:
	var bus_idx: int = AudioServer.get_bus_index("Master")
	if bus_idx < 0:
		bus_idx = 0
	var muted: bool = audio_muted or master_volume <= 0.005
	AudioServer.set_bus_mute(bus_idx, muted)
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(clampf(master_volume, 0.005, 1.0)))


func get_effective_sfx_linear() -> float:
	if audio_muted or master_volume <= 0.005:
		return 0.0
	return clampf(sfx_volume, 0.0, 1.0)


func reset_control_settings() -> void:
	steer_sensitivity = 1.0
	touch_scale = 1.0
	force_mobile_hud = false
	_save_profiles()


func _save_profiles() -> void:
	var payload := {
		"profiles": profiles,
		"remembered_user": remembered_user,
		"perf_preset": perf_preset,
		"settings": get_settings_dict(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


func login(username_raw: String, password: String, remember: bool) -> Dictionary:
	var u: String = username_raw.strip_edges().to_upper()
	if u.length() < 3:
		return {"ok": false, "msg": "El usuario debe tener al menos 3 caracteres."}
	if not profiles.has(u):
		return {"ok": false, "msg": "Usuario no encontrado. Crea tu cuenta o usa RACER_FORD / 1234."}
	var prof: Dictionary = profiles[u]
	if str(prof.get("password_hash", "")) != _hash_pw(password):
		return {"ok": false, "msg": "Contraseña incorrecta. Intenta de nuevo."}
	current_user = u
	remembered_user = u if remember else ""
	_save_profiles()
	return {"ok": true, "msg": "¡Bienvenido de vuelta, %s!" % u}


func register(username_raw: String, password: String, remember: bool) -> Dictionary:
	var u: String = username_raw.strip_edges().to_upper()
	if u.length() < 3 or u.length() > 16:
		return {"ok": false, "msg": "El nombre de piloto debe tener entre 3 y 16 caracteres."}
	if password.length() < 4:
		return {"ok": false, "msg": "La contraseña debe tener al menos 4 caracteres."}
	if profiles.has(u):
		return {"ok": false, "msg": "Ese nombre de piloto ya existe. Inicia sesión."}
	profiles[u] = _make_new_profile(u, _hash_pw(password), 25000, 150, 1)
	current_user = u
	remembered_user = u if remember else ""
	_save_profiles()
	return {"ok": true, "msg": "¡Cuenta %s creada con $25,000 de bienvenida!" % u}


func logout() -> void:
	current_user = ""
	remembered_user = ""
	_save_profiles()


func get_profile() -> Dictionary:
	if profiles.is_empty():
		_load_profiles()
	if current_user == "" or not profiles.has(current_user):
		current_user = "RACER_FORD"
	return profiles.get(current_user, {})


func get_vehicle_upgrades(veh_id: String) -> Dictionary:
	var p: Dictionary = get_profile()
	var upgs: Dictionary = p.get("upgrades", {})
	if not upgs.has(veh_id):
		upgs[veh_id] = {"speed": 0, "accel": 0, "handling": 0, "nitro": 0}
		p["upgrades"] = upgs
	return upgs[veh_id]


func get_vehicle_stats(veh_id: String) -> Dictionary:
	var base: Dictionary = VehiclesDB.VEHICLES.get(veh_id, VehiclesDB.VEHICLES["mustang_dark_horse"])
	var bstats: Dictionary = base["base_stats"]
	var u: Dictionary = get_vehicle_upgrades(veh_id)
	var spd: int = mini(100, int(bstats["speed"]) + int(u.get("speed", 0)) * 4)
	var acc: int = mini(100, int(bstats["accel"]) + int(u.get("accel", 0)) * 5)
	var hnd: int = mini(100, int(bstats["handling"]) + int(u.get("handling", 0)) * 6)
	var nit: int = mini(100, int(bstats["nitro"]) + int(u.get("nitro", 0)) * 6)
	var pr: int = int(base["base_pr"]) + (int(u.get("speed", 0)) + int(u.get("accel", 0)) + int(u.get("handling", 0)) + int(u.get("nitro", 0))) * 14
	return {"speed": spd, "accel": acc, "handling": hnd, "nitro": nit, "pr": pr}


func get_upgrade_cost(veh_id: String, stat_key: String) -> int:
	var u: Dictionary = get_vehicle_upgrades(veh_id)
	var lvl: int = int(u.get(stat_key, 0))
	return 4500 + lvl * 3500


func buy_upgrade(veh_id: String, stat_key: String) -> Dictionary:
	var p: Dictionary = get_profile()
	var u: Dictionary = get_vehicle_upgrades(veh_id)
	var lvl: int = int(u.get(stat_key, 0))
	if lvl >= 5:
		return {"ok": false, "msg": "Esta pieza ya está al NIVEL MÁXIMO (5/5)."}
	var cost: int = get_upgrade_cost(veh_id, stat_key)
	if int(p["cash"]) < cost:
		return {"ok": false, "msg": "Necesitas $%d (tienes $%d). ¡Gana carreras!" % [cost, int(p["cash"])]}
	p["cash"] = int(p["cash"]) - cost
	u[stat_key] = lvl + 1
	_save_profiles()
	return {"ok": true, "msg": "¡Mejora instalada! Nivel %d/5 (-$%d)" % [lvl + 1, cost]}


func get_vehicle_paint_idx(veh_id: String) -> int:
	var p: Dictionary = get_profile()
	var paints: Dictionary = p.get("paints", {})
	var def_p: int = int(VehiclesDB.VEHICLES.get(veh_id, {}).get("default_paint", 0))
	return int(paints.get(veh_id, def_p))


func get_vehicle_paint_color(veh_id: String) -> Color:
	var idx: int = clampi(get_vehicle_paint_idx(veh_id), 0, VehiclesDB.PAINTS.size() - 1)
	return VehiclesDB.PAINTS[idx]["color"]


func set_vehicle_paint(veh_id: String, paint_idx: int) -> void:
	var p: Dictionary = get_profile()
	var paints: Dictionary = p.get("paints", {})
	paints[veh_id] = clampi(paint_idx, 0, VehiclesDB.PAINTS.size() - 1)
	p["paints"] = paints
	_save_profiles()


func record_race_result(won: bool, mode: int, total_time: float, best_lap: float, drift_score: int) -> Dictionary:
	var p: Dictionary = get_profile()
	var base_cash: int = 12000 if mode == 0 else (18000 if mode == 1 else 15000)
	var earned_cash: int = (base_cash if won else 2200) + int(drift_score * 0.6)
	if won and total_time < 95.0:
		earned_cash += 4500  # Gold medal bonus!
	var earned_xp: int = (480 if won else 140) + int(drift_score * 0.08)
	var earned_gold: int = 25 if (won and total_time < 95.0) else (10 if won else 0)

	p["cash"] = int(p["cash"]) + earned_cash
	p["gold"] = int(p["gold"]) + earned_gold
	p["xp"] = int(p["xp"]) + earned_xp
	if won:
		p["races_won"] = int(p.get("races_won", 0)) + 1
	if best_lap < float(p.get("best_lap", 99999.0)):
		p["best_lap"] = best_lap

	var leveled_up: bool = false
	while int(p["xp"]) >= 500:
		p["xp"] = int(p["xp"]) - 500
		p["level"] = int(p["level"]) + 1
		leveled_up = true

	_save_profiles()
	return {
		"cash": earned_cash,
		"gold": earned_gold,
		"xp": earned_xp,
		"leveled_up": leveled_up,
		"new_level": int(p["level"]),
	}


func format_money(amount: int) -> String:
	var s := str(amount)
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			out = "," + out
	return out
