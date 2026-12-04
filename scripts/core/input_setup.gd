extends Node
## Autoload `InputSetup`: registra as ações de entrada padrão (teclado, mouse e controle).
## Em código para permitir remapeamento e persistência nas configurações (Issue #40/#41).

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
const WHEEL := {"zoom_in": MOUSE_BUTTON_WHEEL_UP, "zoom_out": MOUSE_BUTTON_WHEEL_DOWN}


func _enter_tree() -> void:
	register_defaults()


static func register_defaults() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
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
