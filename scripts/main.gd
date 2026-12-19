extends Node3D
## Nodo raíz del juego: crea el entorno, el nivel, el jugador, los sistemas y la cámara.
## Es el "game" al que el resto de scripts acceden (game.level, game.player, ...).

const InputSetup = preload("res://scripts/systems/input_setup.gd")
const LevelBuilder = preload("res://scripts/level/level_builder.gd")
const TopDownCamera = preload("res://scripts/camera/top_down_camera.gd")
const Player = preload("res://scripts/player/player.gd")
const AlertManager = preload("res://scripts/systems/alert_manager.gd")
const Sfx = preload("res://scripts/systems/sfx.gd")
const Guard = preload("res://scripts/enemies/guard.gd")
const SecurityCamera = preload("res://scripts/enemies/security_camera.gd")
const LevelData = preload("res://scripts/level/level_data.gd")

## Las variables no llevan tipo nativo a propósito: los demás scripts acceden a
## métodos propios (game.level.find_path, game.player.is_crouching...).
var level
var camera
var player
var alert
var sfx
var hud
var guards: Array = []
var cameras: Array = []
var kos := 0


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

	for data in LevelData.GUARDS:
		var g = Guard.new()
		g.name = "Guard_%s" % String(data["name"]).replace(" ", "")
		add_child(g)
		g.setup(self, data)
		guards.append(g)
	for data in LevelData.CAMERAS:
		var c = SecurityCamera.new()
		add_child(c)
		c.setup(self, data)
		cameras.append(c)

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
	for g in guards:
		if g.can_be_taken_down_by(player):
			g.knock_out()
			kos += 1
			sfx.play("takedown")
			show_message("Guardia neutralizado. Se despertará en %d s." % int(g.KO_TIME), 2.0)
			return
	show_message("Acércate a un guardia por la espalda para neutralizarlo", 1.5)


## Trazo breve de un disparo (caja fina emisiva que desaparece enseguida).
func spawn_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, length)
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.9, 0.4)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.look_at_from_position((from + to) * 0.5, to, Vector3.UP)
	get_tree().create_timer(0.07).timeout.connect(mi.queue_free)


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
