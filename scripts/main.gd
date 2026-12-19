extends Node3D
## Nodo raíz del juego: crea el entorno, el nivel y la cámara.

const InputSetup = preload("res://scripts/systems/input_setup.gd")
const LevelBuilder = preload("res://scripts/level/level_builder.gd")
const TopDownCamera = preload("res://scripts/camera/top_down_camera.gd")

var level: Node3D
var camera: Camera3D


func _ready() -> void:
	InputSetup.setup()
	_setup_environment()
	level = LevelBuilder.new()
	level.name = "Level"
	add_child(level)
	level.build()

	camera = TopDownCamera.new()
	camera.name = "Camera"
	add_child(camera)
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.global_position = level.player_spawn
	camera.target = anchor
	camera.snap_to_target()
	camera.make_current()


## Ambiente nocturno: luz de luna fría con sombras + luz ambiental azulada.
func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.42, 0.6)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.7, 0.8, 1.0)
	moon.light_energy = 0.75
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-58, -35, 0)
	add_child(moon)
