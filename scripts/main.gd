extends Node3D
## Nodo raíz del juego: crea el entorno, el nivel, el jugador, los sistemas y la cámara.
## Es el "game" al que el resto de scripts acceden (game.level, game.player, ...).

const InputSetup = preload("res://scripts/systems/input_setup.gd")
const LevelBuilder = preload("res://scripts/level/level_builder.gd")
const TopDownCamera = preload("res://scripts/camera/top_down_camera.gd")
const Player = preload("res://scripts/player/player.gd")
const AlertManager = preload("res://scripts/systems/alert_manager.gd")
const Sfx = preload("res://scripts/systems/sfx.gd")

var level: Node3D
var camera: Camera3D
var player: CharacterBody3D
var alert: Node
var sfx: Node
var hud: CanvasLayer
var guards: Array = []
var cameras: Array = []


func _ready() -> void:
	InputSetup.setup()
	_setup_environment()

	level = LevelBuilder.new()
	level.name = "Level"
	add_child(level)
	level.build()

	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)

	alert = AlertManager.new()
	alert.name = "AlertManager"
	alert.game = self
	add_child(alert)

	player = Player.new()
	player.name = "Player"
	player.game = self
	add_child(player)
	player.global_position = level.player_spawn

	camera = TopDownCamera.new()
	camera.name = "Camera"
	add_child(camera)
	camera.target = player
	camera.snap_to_target()
	camera.make_current()


func show_message(text: String, duration := 2.5) -> void:
	if hud:
		hud.show_message(text, duration)
	else:
		print(text)


func try_takedown() -> void:
	pass  # Se implementa cuando existan guardias.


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
