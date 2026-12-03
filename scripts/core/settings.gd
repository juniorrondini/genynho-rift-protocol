extends Node
## Autoload `Settings`: preferências do jogador em `user://settings.cfg` (ConfigFile),
## aplicadas na hora (volume por barramento, tela cheia, vsync, screen shake).

signal changed(key: String, value: Variant)

const DEFAULT_PATH: String = "user://settings.cfg"
const DEFAULTS := {
	"audio/master": 0.8,
	"audio/music": 0.7,
	"audio/sfx": 0.9,
	"video/fullscreen": false,
	"video/vsync": true,
	"game/screen_shake": 1.0,
	"game/damage_numbers": true,
	"game/auto_aim": false,
	"game/locale": "pt_BR",
}

var path: String = DEFAULT_PATH
var _values: Dictionary = {}


func _ready() -> void:
	load_settings()
	apply_all()


func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant, persist: bool = true) -> void:
	assert(DEFAULTS.has(key), "configuração desconhecida: " + key)
	_values[key] = value
	_apply(key, value)
	changed.emit(key, value)
	if persist:
		save_settings()


func load_settings() -> void:
	_values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key: String in DEFAULTS:
		var parts := key.split("/")
		if cfg.has_section_key(parts[0], parts[1]):
			var v: Variant = cfg.get_value(parts[0], parts[1])
			if typeof(v) == typeof(DEFAULTS[key]):
				_values[key] = v


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	for key: String in _values:
		var parts := key.split("/")
		cfg.set_value(parts[0], parts[1], _values[key])
	return cfg.save(path)


func reset_to_defaults() -> void:
	_values = DEFAULTS.duplicate()
	apply_all()
	save_settings()


func apply_all() -> void:
	for key: String in _values:
		_apply(key, _values[key])


func _apply(key: String, value: Variant) -> void:
	match key:
		"audio/master", "audio/music", "audio/sfx":
			var bus_name := {"audio/master": "Master", "audio/music": "Music", "audio/sfx": "SFX"}[key] as String
			var idx := AudioServer.get_bus_index(bus_name)
			if idx >= 0:
				AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.0001, float(value))))
		"video/fullscreen":
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if value else DisplayServer.WINDOW_MODE_WINDOWED)
		"video/vsync":
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		"game/locale":
			TranslationServer.set_locale(str(value))
