extends Node3D
## Nodo raíz del juego. En esta primera versión solo prepara la entrada.

const InputSetup = preload("res://scripts/systems/input_setup.gd")


func _ready() -> void:
	InputSetup.setup()
