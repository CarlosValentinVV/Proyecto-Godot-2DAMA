extends Node3D
## Nodo raíz del juego: crea el entorno, el nivel, el jugador, los sistemas y la cámara.
## Es el "game" al que el resto de scripts acceden (game.level, game.player, ...).

const InputSetup = preload("res://scripts/systems/input_setup.gd")
const LevelBuilder = preload("res://scripts/level/level_builder.gd")
const GameCamera = preload("res://scripts/camera/game_camera.gd")
const Player = preload("res://scripts/player/player.gd")
const AlertManager = preload("res://scripts/systems/alert_manager.gd")
const Sfx = preload("res://scripts/systems/sfx.gd")
const Guard = preload("res://scripts/enemies/guard.gd")
const SecurityCamera = preload("res://scripts/enemies/security_camera.gd")
const LevelData = preload("res://scripts/level/level_data.gd")
const Hud = preload("res://scripts/ui/hud.gd")

const PICKUP_RADIUS := 1.3
const DOOR_RADIUS := 3.0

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
var elapsed := 0.0
var game_over := false
var keycard_node: Node3D
var _hint_cooldown := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # por si se reinicia desde primera persona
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

	camera = GameCamera.new()
	camera.name = "Camera"
	camera.game = self
	add_child(camera)
	camera.target = player
	camera.snap_to_target()
	camera.make_current()

	_spawn_keycard()
	player.died.connect(_on_player_died)
	alert.phase_changed.connect(_on_phase_changed)

	hud = Hud.new()
	hud.name = "HUD"
	hud.game = self
	add_child(hud)


func _process(delta: float) -> void:
	if game_over:
		return
	elapsed += delta
	_hint_cooldown -= delta
	_update_objectives()


# --- Objetivos -------------------------------------------------------------

func objective_text() -> String:
	if not player.has_keycard:
		return "OBJETIVO 1/3: Roba la tarjeta de acceso de la oficina (noroeste)."
	if not level.door_open:
		return "OBJETIVO 2/3: Abre la puerta de seguridad del pasillo este."
	return "OBJETIVO 3/3: Llega a la zona de extracción sin que haya una alerta activa."


func _update_objectives() -> void:
	var pp: Vector3 = player.global_position
	if keycard_node != null:
		keycard_node.rotate_y(get_process_delta_time() * 2.0)
		if pp.distance_to(Vector3(keycard_node.global_position.x, 0, keycard_node.global_position.z)) < PICKUP_RADIUS:
			player.has_keycard = true
			keycard_node.queue_free()
			keycard_node = null
			sfx.play("pickup")
			show_message("Tarjeta de acceso obtenida. La puerta de seguridad está en el pasillo este.", 3.5)

	if not level.door_open and pp.distance_to(level.door_position()) < DOOR_RADIUS:
		if player.has_keycard:
			level.open_door()
			sfx.play("door")
			show_message("Puerta desbloqueada. ¡La extracción está al otro lado!", 3.0)
		elif _hint_cooldown <= 0.0:
			_hint_cooldown = 3.0
			show_message("Puerta bloqueada: necesitas la tarjeta de acceso.", 2.5)

	if level.is_exit(pp) and player.has_keycard:
		if alert.phase == AlertManager.Phase.ALERT:
			if _hint_cooldown <= 0.0:
				_hint_cooldown = 3.0
				show_message("¡No puedes extraerte con la alerta activa! Despista a los guardias.", 2.5)
		else:
			_end_game(true)


func _spawn_keycard() -> void:
	keycard_node = Node3D.new()
	keycard_node.name = "Keycard"
	add_child(keycard_node)
	keycard_node.global_position = level.keycard_position + Vector3(0, 0.9, 0)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.55, 0.06, 0.38)
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.75, 0.1)
	m.emission_energy_multiplier = 1.5
	mi.material_override = m
	mi.rotation_degrees.x = 25.0
	keycard_node.add_child(mi)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.3)
	glow.light_energy = 0.8
	glow.omni_range = 2.5
	keycard_node.add_child(glow)


# --- Fin de partida --------------------------------------------------------

func _on_player_died() -> void:
	_end_game(false)


func _on_phase_changed(new_phase: int) -> void:
	if new_phase == AlertManager.Phase.ALERT:
		show_message("¡Te han descubierto! Rompe la línea de visión y escóndete.", 3.0)
	elif new_phase == AlertManager.Phase.EVASION:
		show_message("Te han perdido de vista. Mantente oculto hasta que dejen de buscar.", 3.0)
	else:
		show_message("Los guardias vuelven a sus puestos.", 2.5)


func _end_game(success: bool) -> void:
	if game_over:
		return
	game_over = true
	player.input_enabled = false
	camera.set_first_person(false)
	sfx.play("clear" if success else "fail")
	var minutes := int(elapsed) / 60
	var seconds := int(elapsed) % 60
	var stats := "Tiempo: %02d:%02d\nAlertas: %d\nGuardias neutralizados: %d" % [minutes, seconds, alert.alert_count, kos]
	if success:
		stats += "\n\nRango: %s" % _rank()
	hud.show_end(success, stats)
	# Congela el mundo; el HUD sigue activo (PROCESS_MODE_ALWAYS) para reiniciar.
	get_tree().create_timer(0.6).timeout.connect(func(): get_tree().paused = true)


## Rango final: premia no ser visto y no usar la fuerza.
func _rank() -> String:
	if alert.alert_count == 0 and kos == 0:
		return "FANTASMA (sin alertas ni bajas)"
	if alert.alert_count == 0:
		return "SOMBRA (sin alertas)"
	if alert.alert_count <= 2:
		return "LINCE"
	if alert.alert_count <= 5:
		return "SOLDADO"
	return "NOVATO"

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


## Onda de ruido: un anillo en el suelo que se expande hasta `radius` y se desvanece.
## Muestra al jugador exactamente hasta dónde se ha oído un sonido.
func spawn_noise_ring(pos: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.94
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 4
	mi.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 1.0, 1.0, 0.35 if radius < 5.0 else 0.55)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pos.x, 0.08, pos.z)
	mi.scale = Vector3(0.2, 0.02, 0.2)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.02, radius), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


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
