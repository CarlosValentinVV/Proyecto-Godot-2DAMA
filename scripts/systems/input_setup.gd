extends RefCounted
## Registra las acciones de entrada desde código.
## Se hace así (y no en project.godot) para que el mapa de controles sea
## legible, versionable y fácil de modificar por otra persona o IA.

const ACTIONS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT],
	"crouch": [KEY_C, KEY_CTRL],
	"prone": [KEY_Z],
	"knock": [KEY_Q],
	"takedown": [KEY_E, KEY_SPACE],
	# Espacio con movimiento rueda (dash); quieto (o con E) neutraliza. Lo decide player.gd.
	"dash": [KEY_SPACE],
	"restart": [KEY_R],
	"menu": [KEY_M],
	"pause": [KEY_ESCAPE, KEY_P],
	"help": [KEY_H],
	"first_person": [KEY_V],
	"aim": [KEY_F],
	"switch_ammo": [KEY_X],
}

## Acciones con botones del ratón (apuntar al cursor y disparar).
const MOUSE_ACTIONS := {
	"aim_mouse": [MOUSE_BUTTON_RIGHT],
	"fire": [MOUSE_BUTTON_LEFT],
}


static func setup() -> void:
	for action_name in ACTIONS:
		if InputMap.has_action(action_name):
			continue
		InputMap.add_action(action_name)
		for keycode in ACTIONS[action_name]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action_name, ev)
	for action_name in MOUSE_ACTIONS:
		if InputMap.has_action(action_name):
			continue
		InputMap.add_action(action_name)
		for button in MOUSE_ACTIONS[action_name]:
			var mev := InputEventMouseButton.new()
			mev.button_index = button
			InputMap.action_add_event(action_name, mev)
