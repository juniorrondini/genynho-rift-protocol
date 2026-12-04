extends Node
## Autoload `Settings`: preferências do jogador em `user://settings.cfg` (ConfigFile),
## aplicadas na hora (volume por barramento, tela cheia, resolução, vsync, qualidade gráfica,
## screen shake, auto-mira e teclas remapeadas, Issue #40).

signal changed(key: String, value: Variant)

const DEFAULT_PATH: String = "user://settings.cfg"
const DEFAULTS := {
	"audio/master": 0.8,
	"audio/music": 0.7,
	"audio/sfx": 0.9,
	"audio/ambience": 0.8,
	"video/fullscreen": false,
	"video/vsync": true,
	"game/screen_shake": 1.0,
	"game/damage_numbers": true,
	"game/auto_aim": false,
	"game/telemetry": false,            ## #45: resumo das runs em user://telemetry (só local)
	"game/locale": "pt_BR",
	"video/quality": 1,                 ## 0 baixa, 1 média (padrão: luz como antes do #40), 2 alta
	"video/resolution": "1600x900",     ## tamanho da janela (modo janela)
	# teclas principais das ações remapeáveis (physical keycode; #40)
	"controls/move_up": KEY_W,
	"controls/move_down": KEY_S,
	"controls/move_left": KEY_A,
	"controls/move_right": KEY_D,
	"controls/dash": KEY_SPACE,
	"controls/ability": KEY_Q,
	"controls/interact": KEY_E,
	"controls/pause": KEY_ESCAPE,
}
## Volume -> barramento (#42). O UI não tem volume próprio: envia para o SFX.
const BUSES := {"audio/master": "Master", "audio/music": "Music", "audio/sfx": "SFX", "audio/ambience": "Ambience"}
const QUALITY_NAMES: PackedStringArray = ["Baixa", "Média", "Alta"]
## Por nível de qualidade: resolução do buffer de luz, fração das partículas de ambiente, MSAA 2D,
## brilho das luzes (força e anéis de amostras, #43) e faíscas por inimigo derrotado (#43).
const QUALITY := [
	{"light_scale": 0.25, "particles": 0.4, "msaa": Viewport.MSAA_DISABLED, "glow": 0.0, "glow_rings": 0, "burst": 0},
	{"light_scale": 0.5, "particles": 1.0, "msaa": Viewport.MSAA_DISABLED, "glow": 0.3, "glow_rings": 1, "burst": 8},
	{"light_scale": 0.75, "particles": 1.4, "msaa": Viewport.MSAA_2X, "glow": 0.45, "glow_rings": 2, "burst": 16},
]
const RESOLUTIONS: PackedStringArray = ["1280x720", "1600x900", "1920x1080", "2560x1440"]
## Grupo dos emissores de ambiente que seguem a qualidade (meta `base_amount`).
const PARTICLES_GROUP: StringName = &"quality_particles"

var path: String = DEFAULT_PATH
var _values: Dictionary = {}


func _ready() -> void:
	load_settings()
	for a in OS.get_cmdline_user_args():   # comparativos de qualidade (#43): não grava
		if a.begins_with("--quality="):
			_values["video/quality"] = clampi(int(a.get_slice("=", 1)), 0, QUALITY.size() - 1)
	apply_all()


## Perfil da qualidade atual (`QUALITY`).
func quality() -> Dictionary:
	return QUALITY[clampi(int(get_value("video/quality")), 0, QUALITY.size() - 1)]


## Troca a tecla principal de uma ação; se outra ação remapeável já usa a tecla, as duas trocam.
func bind_key(action: String, keycode: int) -> void:
	var key := "controls/" + action
	assert(DEFAULTS.has(key), "ação não remapeável: " + action)
	var old := int(get_value(key))
	if old == keycode:
		return
	for other: String in DEFAULTS:
		if other.begins_with("controls/") and other != key and int(get_value(other)) == keycode:
			_values[other] = old
			_apply(other, old)
			changed.emit(other, old)
	set_value(key, keycode)


## Volta só as teclas ao padrão.
func reset_controls() -> void:
	for key: String in DEFAULTS:
		if key.begins_with("controls/"):
			_values[key] = DEFAULTS[key]
			_apply(key, DEFAULTS[key])
			changed.emit(key, DEFAULTS[key])
	save_settings()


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
		"audio/master", "audio/music", "audio/sfx", "audio/ambience":
			var bus_name := BUSES[key] as String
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
		"video/quality":
			var q := quality()
			var tree := get_tree()
			if tree != null:
				tree.root.msaa_2d = q["msaa"]
				for lf in tree.get_nodes_in_group(LightField.GROUP):
					(lf as LightField).apply_quality(q)
				for n in tree.get_nodes_in_group(PARTICLES_GROUP):
					var cp := n as CPUParticles2D
					if cp != null:
						cp.amount = maxi(1, roundi(int(cp.get_meta(&"base_amount", cp.amount)) * float(q["particles"])))
		"video/resolution":
			var parts := str(value).split("x")
			# `--resolution` na linha de comando (capturas de evidência) tem precedência
			if parts.size() == 2 and DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--resolution") \
					and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
				var sz := Vector2i(int(parts[0]), int(parts[1]))
				var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
				sz = sz.min(screen.size)
				DisplayServer.window_set_size(sz)
				DisplayServer.window_set_position(screen.position + (screen.size - sz) / 2)
		_ when key.begins_with("controls/"):
			InputSetup.rebind(key.get_slice("/", 1), int(value))
