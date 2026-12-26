extends Node3D
## Nodo raíz del juego: crea el entorno, el nivel, el jugador, los sistemas y la cámara.
## Es el "game" al que el resto de scripts acceden (game.level, game.player, ...).

const InputSetup = preload("res://scripts/systems/input_setup.gd")
const LevelBuilder = preload("res://scripts/level/level_builder.gd")
const GameCamera = preload("res://scripts/camera/game_camera.gd")
const Player = preload("res://scripts/player/player.gd")
const AlertManager = preload("res://scripts/systems/alert_manager.gd")
const AlertMusic = preload("res://scripts/systems/alert_music.gd")
const Sfx = preload("res://scripts/systems/sfx.gd")
const Guard = preload("res://scripts/enemies/guard.gd")
const SecurityCamera = preload("res://scripts/enemies/security_camera.gd")
const LevelData = preload("res://scripts/level/level_data.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const FurnaceHazards = preload("res://scripts/level/furnace_hazards.gd")
const CrtFilter = preload("res://scripts/systems/crt_filter.gd")

const PICKUP_RADIUS := 1.3
const DOOR_RADIUS := 3.0
const AMMO_COLORS := [Color(0.35, 1.0, 0.75), Color(1.0, 0.45, 0.15)]  # dardos, letal

## Las variables no llevan tipo nativo a propósito: los demás scripts acceden a
## métodos propios (game.level.find_path, game.player.is_crouching...).
var level
var camera
var player
var alert
var alert_music
var sfx
var hud
var hazards
var crt
var guards: Array = []
var cameras: Array = []
var kos := 0  # guardias neutralizados (golpe o dardo)
var kills := 0  # guardias abatidos con munición letal
var elapsed := 0.0
var game_over := false
var keycard_node: Node3D
var ammo_pickups: Array = []  # [{node, type, amount}] cajas de munición que siguen en el suelo
var _hint_cooldown := 0.0
# Montacargas: progreso de la espera en la plataforma y estado de la salida.
var elevator_progress := 0.0
var _elevator_leaving := false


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

	alert_music = AlertMusic.new()
	alert_music.name = "AlertMusic"
	add_child(alert_music)
	alert_music.setup(self)

	crt = CrtFilter.new()
	crt.name = "CrtFilter"
	add_child(crt)

	player = Player.new()
	player.name = "Player"
	player.game = self
	add_child(player)
	player.global_position = level.player_spawn

	hazards = FurnaceHazards.new()
	hazards.name = "FurnaceHazards"
	add_child(hazards)
	hazards.build(self)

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
	_spawn_ammo_pickups()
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
		return "OBJETIVO 1/3: Roba la tarjeta de acceso de la sala de control (noreste)."
	if not level.door_open:
		return "OBJETIVO 2/3: Abre la puerta de seguridad al final del pasillo de vapor (noroeste)."
	if elevator_progress > 0.0:
		return "OBJETIVO 3/3: Aguanta en el montacargas: %.1f / %.0f s" % [elevator_progress, LevelData.ELEVATOR_TIME]
	return "OBJETIVO 3/3: Sube al montacargas y aguanta %.0f s sin que salte la alerta." % LevelData.ELEVATOR_TIME


## Sombra fija del mapa o sombra móvil bajo la carga de la grúa.
func is_in_shadow(p: Vector3) -> bool:
	return level.is_shadow(p) or hazards.is_in_crane_shadow(p)


func _update_objectives() -> void:
	if _elevator_leaving:
		return
	var pp: Vector3 = player.global_position
	if keycard_node != null:
		keycard_node.rotate_y(get_process_delta_time() * 2.0)
		if pp.distance_to(Vector3(keycard_node.global_position.x, 0, keycard_node.global_position.z)) < PICKUP_RADIUS:
			player.has_keycard = true
			keycard_node.queue_free()
			keycard_node = null
			sfx.play("pickup")
			show_message("Tarjeta de acceso obtenida. La puerta de seguridad está al final del pasillo de vapor.", 3.5)
	_update_ammo_pickups(pp)

	if not level.door_open and pp.distance_to(level.door_position()) < DOOR_RADIUS:
		if player.has_keycard:
			level.open_door()
			sfx.play("door")
			show_message("Puerta desbloqueada. El montacargas está al otro lado.", 3.0)
		elif _hint_cooldown <= 0.0:
			_hint_cooldown = 3.0
			show_message("Puerta bloqueada: necesitas la tarjeta de acceso.", 2.5)

	_update_elevator(pp)


## Montacargas: hay que permanecer en la plataforma ELEVATOR_TIME segundos.
## Con alerta activa se detiene (no avanza); si bajas de la plataforma, se cancela.
func _update_elevator(pp: Vector3) -> void:
	if not level.door_open:
		return
	if level.is_elevator(pp):
		if elevator_progress == 0.0:
			sfx.play("elevator")
			show_message("Montacargas llamado. Aguanta en la plataforma...", 3.0)
		if alert.phase == AlertManager.Phase.ALERT:
			elevator_progress = maxf(elevator_progress, 0.01)
			if _hint_cooldown <= 0.0:
				_hint_cooldown = 3.0
				show_message("¡Alerta! El montacargas se ha detenido. Escóndete hasta que pase.", 2.5)
		else:
			elevator_progress += get_process_delta_time()
			if elevator_progress >= LevelData.ELEVATOR_TIME:
				_leave_by_elevator()
	elif elevator_progress > 0.0:
		elevator_progress = 0.0
		show_message("Has bajado de la plataforma: el montacargas se ha cancelado.", 2.5)


## La plataforma desciende con el agente encima y termina la misión.
func _leave_by_elevator() -> void:
	_elevator_leaving = true
	alert_music.silence()
	player.input_enabled = false
	camera.set_first_person(false)
	sfx.play("crane")
	show_message("El montacargas desciende...", 3.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(level.elevator_root, "position:y", -6.0, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(player, "position:y", -6.0, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_end_game.bind(true))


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


## Cajas de munición definidas en LevelData.AMMO_PICKUPS (verde = dardos, naranja = letal).
func _spawn_ammo_pickups() -> void:
	for data in LevelData.AMMO_PICKUPS:
		var type: int = data["type"]
		var node := Node3D.new()
		node.name = "Ammo"
		add_child(node)
		node.global_position = level.cell_to_world(data["cell"]) + Vector3(0, 0.35, 0)
		var color: Color = AMMO_COLORS[type]
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.45, 0.22, 0.3)
		box.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.22, 0.18)
		box.material_override = m
		node.add_child(box)
		var band := MeshInstance3D.new()
		var band_mesh := BoxMesh.new()
		band_mesh.size = Vector3(0.47, 0.06, 0.32)
		band.mesh = band_mesh
		var bm := StandardMaterial3D.new()
		bm.albedo_color = color
		bm.emission_enabled = true
		bm.emission = color
		bm.emission_energy_multiplier = 1.2
		band.material_override = bm
		node.add_child(band)
		var glow := OmniLight3D.new()
		glow.light_color = color
		glow.light_energy = 0.5
		glow.omni_range = 1.8
		node.add_child(glow)
		ammo_pickups.append({"node": node, "type": type, "amount": int(data["amount"])})


func _update_ammo_pickups(pp: Vector3) -> void:
	var t := get_process_delta_time()
	for i in range(ammo_pickups.size() - 1, -1, -1):
		var entry: Dictionary = ammo_pickups[i]
		var node: Node3D = entry["node"]
		node.rotate_y(t * 1.5)
		var np := node.global_position
		if pp.distance_to(Vector3(np.x, 0, np.z)) > PICKUP_RADIUS:
			continue
		var type: int = entry["type"]
		var added: int = player.pistol.add_ammo(type, entry["amount"])
		if added <= 0:
			continue  # cargador lleno: la caja se queda para más tarde
		node.queue_free()
		ammo_pickups.remove_at(i)
		sfx.play("pickup", -4.0, 1.2)
		var label := "dardos tranquilizantes" if type == 0 else "balas"
		show_message("+%d %s" % [added, label], 2.0)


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
	alert_music.silence()
	player.input_enabled = false
	camera.set_first_person(false)
	sfx.play("clear" if success else "fail")
	var minutes := int(elapsed) / 60
	var seconds := int(elapsed) % 60
	var stats := "Tiempo: %02d:%02d\nAlertas: %d\nGuardias neutralizados: %d\nGuardias abatidos: %d\nDisparos: %d" % [minutes, seconds, alert.alert_count, kos, kills, player.pistol.shots_fired]
	if success:
		stats += "\n\nRango: %s" % _rank()
	hud.show_end(success, stats)
	# Congela el mundo; el HUD sigue activo (PROCESS_MODE_ALWAYS) para reiniciar.
	get_tree().create_timer(0.6).timeout.connect(func(): get_tree().paused = true)


## Rango final: premia no ser visto y no usar la fuerza. Las bajas letales limitan el
## rango: con alguna, como mucho LINCE; con 4 o más, como mucho SOLDADO.
func _rank() -> String:
	var ranks := ["FANTASMA (sin alertas ni bajas)", "SOMBRA (sin alertas)", "LINCE", "SOLDADO", "NOVATO"]
	var r := 4
	if alert.alert_count == 0 and kos == 0 and kills == 0:
		r = 0
	elif alert.alert_count == 0:
		r = 1
	elif alert.alert_count <= 2:
		r = 2
	elif alert.alert_count <= 5:
		r = 3
	if kills >= 4:
		r = maxi(r, 3)
	elif kills > 0:
		r = maxi(r, 2)
	return ranks[r]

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
func spawn_tracer(from: Vector3, to: Vector3, color := Color(1.0, 0.9, 0.4)) -> void:
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, length)
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.look_at_from_position((from + to) * 0.5, to, Vector3.UP)
	get_tree().create_timer(0.07).timeout.connect(mi.queue_free)


## Chispa de un impacto de bala o dardo: esfera emisiva que se encoge y desaparece.
func spawn_impact(pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	sphere.radial_segments = 8
	sphere.rings = 4
	mi.mesh = sphere
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color.lerp(Color.WHITE, 0.4)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pos.x, maxf(pos.y, 0.05), pos.z)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.2, 0.25)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(mi.queue_free)


## Interior del alto horno sin luz ambiente: solo se ve lo que alcanzan los focos, el
## resplandor del metal fundido y los objetos emisivos. Lo que queda fuera de las luces
## se ve negro.
func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
