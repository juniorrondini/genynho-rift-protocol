extends Node
## Autoload `InputSetup`: registra as ações de entrada padrão (teclado, mouse e controle).
## Em código para permitir remapeamento e persistência nas configurações (Issue #40/#41).
## Também acompanha o último dispositivo usado (#41): com o controle, a mira vai para o analógico
## direito, o cursor some e os avisos mostram os botões do controle.

## Mudou o dispositivo em uso (controle <-> teclado/mouse).
signal device_changed(joypad: bool)

const KEYS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"dash": [KEY_SPACE],
	"ability": [KEY_Q],
	"interact": [KEY_E, KEY_F, KEY_ENTER],
	"pause": [KEY_ESCAPE],
	"zoom_in": [KEY_EQUAL, KEY_KP_ADD],
	"zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT],
}
const JOY_AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_up": [JOY_AXIS_LEFT_Y, -1.0],
	"move_down": [JOY_AXIS_LEFT_Y, 1.0],
}
const JOY_BUTTONS := {
	"dash": JOY_BUTTON_A,
	"ability": JOY_BUTTON_X,
	"interact": JOY_BUTTON_Y,
	"pause": JOY_BUTTON_START,
	"zoom_in": JOY_BUTTON_DPAD_UP,
	"zoom_out": JOY_BUTTON_DPAD_DOWN,
}
## Navegação de menus pelo controle (#37): A confirma, B volta, D-pad e analógico movem o foco.
const UI_JOY := {
	"ui_accept": JOY_BUTTON_A,
	"ui_cancel": JOY_BUTTON_B,
	"ui_up": JOY_BUTTON_DPAD_UP,
	"ui_down": JOY_BUTTON_DPAD_DOWN,
	"ui_left": JOY_BUTTON_DPAD_LEFT,
	"ui_right": JOY_BUTTON_DPAD_RIGHT,
}
const UI_AXES := {
	"ui_up": [JOY_AXIS_LEFT_Y, -1.0],
	"ui_down": [JOY_AXIS_LEFT_Y, 1.0],
	"ui_left": [JOY_AXIS_LEFT_X, -1.0],
	"ui_right": [JOY_AXIS_LEFT_X, 1.0],
}
## Nomes curtos dos botões do controle para avisos e para a tela de controles.
const JOY_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_START: "START", JOY_BUTTON_BACK: "SELECT", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "↑", JOY_BUTTON_DPAD_DOWN: "↓"}
## Zona morta do analógico direito (mira) e do gatilho de troca de dispositivo.
const AIM_DEADZONE: float = 0.35
const SWITCH_THRESHOLD: float = 0.5
const WHEEL := {"zoom_in": MOUSE_BUTTON_WHEEL_UP, "zoom_out": MOUSE_BUTTON_WHEEL_DOWN}


## Ações com tecla principal remapeável (#40), na ordem da tela de controles.
const REBINDABLE := [["move_up", "Mover para cima"], ["move_down", "Mover para baixo"],
	["move_left", "Mover para a esquerda"], ["move_right", "Mover para a direita"], ["dash", "Dash"],
	["ability", "Sobrecarga"], ["interact", "Interagir"], ["pause", "Pausa"]]
## Rótulos curtos em pt_BR para teclas com nome em inglês.
const KEY_NAMES := {KEY_SPACE: "ESPAÇO", KEY_ESCAPE: "ESC", KEY_ENTER: "ENTER", KEY_SHIFT: "SHIFT",
	KEY_CTRL: "CTRL", KEY_ALT: "ALT", KEY_TAB: "TAB", KEY_BACKSPACE: "APAGAR", KEY_UP: "↑", KEY_DOWN: "↓",
	KEY_LEFT: "←", KEY_RIGHT: "→", KEY_CAPSLOCK: "CAPS"}

## Tecla principal atual de cada ação remapeável (physical keycode).
static var _primary: Dictionary = {}
## Último dispositivo usado foi o controle?
static var using_joypad: bool = false
## Estado do analógico direito, lido dos eventos (funciona com controle real e eventos injetados).
static var _right_stick: Vector2 = Vector2.ZERO


func _enter_tree() -> void:
	register_defaults()
	process_mode = Node.PROCESS_MODE_ALWAYS   # troca de dispositivo também nos menus pausados


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--joypad"):   # evidência/depuração: começa no modo controle
		set_device.call_deferred(true)


func _input(event: InputEvent) -> void:
	var jm := event as InputEventJoypadMotion
	if jm != null:
		if jm.axis == JOY_AXIS_RIGHT_X:
			_right_stick.x = jm.axis_value
		elif jm.axis == JOY_AXIS_RIGHT_Y:
			_right_stick.y = jm.axis_value
		if absf(jm.axis_value) > SWITCH_THRESHOLD:
			set_device(true)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		set_device(true)
	elif (event is InputEventKey and (event as InputEventKey).pressed) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
			or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 6.0):
		set_device(false)


## Troca o dispositivo em uso; com o controle o cursor do mouse fica escondido.
func set_device(joypad: bool) -> void:
	if joypad == using_joypad:
		return
	using_joypad = joypad
	if not joypad:
		_right_stick = Vector2.ZERO
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if joypad else Input.MOUSE_MODE_VISIBLE
	device_changed.emit(joypad)


## Analógico direito com a zona morta aplicada (intensidade preservada; ex.: pan dos talentos).
static func right_stick() -> Vector2:
	return _right_stick if _right_stick.length() > AIM_DEADZONE else Vector2.ZERO


## Direção de mira do analógico direito no plano da tela (zero dentro da zona morta).
static func aim_stick() -> Vector2:
	return _right_stick.normalized() if _right_stick.length() > AIM_DEADZONE else Vector2.ZERO


## Rótulo para avisos na tela: botão do controle se ele está em uso, senão a tecla.
static func prompt_label(action: String) -> String:
	if using_joypad:
		if action == "attack":
			return "RT"
		if JOY_BUTTONS.has(action):
			return JOY_NAMES.get(JOY_BUTTONS[action], "?")
	if action == "attack":
		return "LMB"
	return action_label(action)


## Troca a tecla principal de `action` por `keycode` (mantém as secundárias, ex.: setas). Tira a
## tecla de outras ações remapeáveis que a usem como secundária, para não disparar as duas.
static func rebind(action: String, keycode: int) -> void:
	if not InputMap.has_action(action):
		return
	var old := int(_primary.get(action, KEYS[action][0] if KEYS.has(action) else 0))
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == old:
			InputMap.action_erase_event(action, ev)
	for pair: Array in REBINDABLE:
		var other: String = pair[0]
		if other == action or int(_primary.get(other, -1)) == keycode:
			continue
		for ev in InputMap.action_get_events(other):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode == keycode:
				InputMap.action_erase_event(other, ev)
	var add := InputEventKey.new()
	add.physical_keycode = keycode as Key
	InputMap.action_add_event(action, add)
	_primary[action] = keycode


static func primary(action: String) -> int:
	return int(_primary.get(action, KEYS[action][0] if KEYS.has(action) else 0))


## Nome curto de uma tecla para a interface (HUD, avisos, tela de controles).
static func key_label(keycode: int) -> String:
	if KEY_NAMES.has(keycode):
		return KEY_NAMES[keycode]
	var s := OS.get_keycode_string(keycode as Key)
	return s.to_upper() if s != "" else "?"


## Rótulo da tecla principal de uma ação.
static func action_label(action: String) -> String:
	return key_label(primary(action))


static func register_defaults() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		_primary[action] = KEYS[action][0]
		for key: int in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	for action: String in JOY_AXES:
		var ev := InputEventJoypadMotion.new()
		ev.axis = JOY_AXES[action][0]
		ev.axis_value = JOY_AXES[action][1]
		InputMap.action_add_event(action, ev)
	for action: String in JOY_BUTTONS:
		var ev := InputEventJoypadButton.new()
		ev.button_index = JOY_BUTTONS[action]
		InputMap.action_add_event(action, ev)
	for action: String in UI_JOY:
		var jb := InputEventJoypadButton.new()
		jb.button_index = UI_JOY[action]
		if not InputMap.action_has_event(action, jb):
			InputMap.action_add_event(action, jb)
	for action: String in UI_AXES:
		var jm := InputEventJoypadMotion.new()
		jm.axis = UI_AXES[action][0]
		jm.axis_value = UI_AXES[action][1]
		if not InputMap.action_has_event(action, jm):
			InputMap.action_add_event(action, jm)
	for action: String in WHEEL:
		var wb := InputEventMouseButton.new()
		wb.button_index = WHEEL[action]
		InputMap.action_add_event(action, wb)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mb)
		var rt := InputEventJoypadMotion.new()
		rt.axis = JOY_AXIS_TRIGGER_RIGHT
		rt.axis_value = 1.0
		InputMap.action_add_event("attack", rt)
	# habilidade ativa (#25): também no botão direito do mouse
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	if InputMap.has_action("ability") and not InputMap.action_has_event("ability", rmb):
		InputMap.action_add_event("ability", rmb)
