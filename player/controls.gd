extends RefCounted
## Every action in the slice, pad first. The first entry per device is the one to show on screen.
## Face buttons run clockwise from the left: attack, jump, dodge, kick.

const PAD := {
	"attack": JOY_BUTTON_X,
	"jump": JOY_BUTTON_Y,
	"dodge": JOY_BUTTON_B,
	"kick": JOY_BUTTON_A,
	"run": JOY_BUTTON_LEFT_STICK,
	"interact": JOY_BUTTON_RIGHT_SHOULDER,
	"map": JOY_BUTTON_BACK,
	"pause": JOY_BUTTON_START,
}
const AXES := {
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"gaze": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}
const MOUSE := {
	"attack": MOUSE_BUTTON_LEFT,
	"gaze": MOUSE_BUTTON_RIGHT,
}
const KEYS := {
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"move_forward": [KEY_W],
	"move_back": [KEY_S],
	"look_left": [KEY_LEFT],
	"look_right": [KEY_RIGHT],
	"look_up": [KEY_UP],
	"look_down": [KEY_DOWN],
	"attack": [KEY_J],
	"jump": [KEY_SPACE],
	"dodge": [KEY_C],
	"kick": [KEY_F],
	"run": [KEY_SHIFT],
	"gaze": [KEY_V],
	"interact": [KEY_E],
	"map": [KEY_M, KEY_TAB],
	"pause": [KEY_ESCAPE, KEY_P],
}
## Pad buttons for the engine's own menu actions, which can come with keys alone. Kept out of KEYS
## so register() never erases them: they gain a button and keep every binding they had.
const MENU := {
	"ui_accept": JOY_BUTTON_A,
	"ui_cancel": JOY_BUTTON_B,
}


## Safe to call again: each action ends with exactly these bindings.
static func register() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, 0.35 if action == "gaze" else 0.18)
		if PAD.has(action):
			var button := InputEventJoypadButton.new()
			button.button_index = PAD[action]
			_bind(action, button)
		if AXES.has(action):
			var pair: Array = AXES[action]
			var stick := InputEventJoypadMotion.new()
			stick.axis = pair[0]
			stick.axis_value = pair[1]
			_bind(action, stick)
		if MOUSE.has(action):
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE[action]
			_bind(action, click)
		var codes: Array = KEYS[action]
		for code: int in codes:
			var key := InputEventKey.new()
			key.physical_keycode = code as Key  # keeps WASD in place under a Hangul layout
			_bind(action, key)
	for action: String in MENU:
		var button := InputEventJoypadButton.new()
		button.button_index = MENU[action]
		if not InputMap.event_is_action(button, action):
			_bind(action, button)


static func _bind(action: String, event: InputEvent) -> void:
	event.device = -1
	InputMap.action_add_event(action, event)
