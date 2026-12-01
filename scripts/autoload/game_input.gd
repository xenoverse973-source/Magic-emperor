extends Node
## Déclare les actions du jeu au démarrage.
## On utilise les touches PHYSIQUES : "move_forward" = la touche à l'emplacement
## du W QWERTY, donc Z sur un clavier AZERTY. Fonctionne sur les deux claviers.

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"cam_left": [KEY_Q],
	"cam_right": [KEY_E],
	"toggle_mouse": [KEY_ESCAPE],
}

func _enter_tree() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
