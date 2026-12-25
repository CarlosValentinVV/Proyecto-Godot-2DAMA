extends CharacterBody3D
## Guardia enemigo con máquina de estados:
##   PATROL      recorre su ruta y mira alrededor en cada punto.
##   SUSPICIOUS  "?" — oyó un ruido o vio algo: se acerca a investigar.
##   ALERT       "!" — persigue al jugador y dispara si lo ve.
##   SEARCH      registra la zona del último avistamiento (fase de evasión).
##   KO          inconsciente durante KO_TIME segundos (o SLEEP_TIME si fue un dardo).
##   DROWSY      le ha alcanzado un dardo: se tambalea y acaba durmiéndose. Cuánto tarda
##               depende de dónde le dio (DART_SLEEP_DELAY: cabeza al instante, torso,
##               brazo y pierna lo que más). Mientras tanto no se mueve ni dispara,
##               pero aún ve (peor y más cerca) y puede dar la alarma si te descubre.
##   DEAD        abatido con munición letal (permanente).
##
## Los estados nuevos van al final del enum para no cambiar los valores que usan el
## radar y el test de humo (KO = 4).
##
## Detección: un medidor 0..1 sube mientras el jugador está dentro del cono de
## visión y con línea de visión libre. La velocidad depende de la distancia,
## la postura del jugador y si está en sombra. Al llegar a 1 se da la alarma.

const VisionCone = preload("res://scripts/enemies/vision_cone.gd")
const HumanoidModel = preload("res://scripts/models/humanoid_model.gd")

enum State { PATROL, SUSPICIOUS, ALERT, SEARCH, KO, DROWSY, DEAD }
## Resultado de recibir un disparo (lo usa pistol.gd para los mensajes).
enum Hit { NONE, DROWSY, SLEEP, KILL }
## Zona del cuerpo alcanzada por un disparo (ver body_part_at).
enum BodyPart { HEAD, TORSO, ARM, LEG }

const WALK_SPEED := 2.6
const RUN_SPEED := 5.0
const TURN_SHARPNESS := 7.0
const VIEW_DIST := 13.0
const VIEW_DIST_ALERT := 18.0
const FOV_DEG := 100.0
const EYE_HEIGHT := 1.55
const PROXIMITY_SENSE := 1.6  # a esta distancia te "nota" aunque estés a su espalda (si vas de pie)
const SHOOT_RANGE := 15.0
const SHOT_INTERVAL := 0.75
const SHOT_DAMAGE := 9.0
const KO_TIME := 25.0
const SLEEP_TIME := 40.0  # dormido por un dardo
# Segundos que tarda en dormirse un guardia según dónde le dé el dardo (orden de BodyPart).
const DART_SLEEP_DELAY := [0.0, 2.0, 3.5, 5.5]
const BODY_PART_NAMES := ["la cabeza", "el torso", "un brazo", "una pierna"]
# Zonas del cuerpo por altura sobre los pies (la cápsula mide 1.7 m; la cadera del modelo
# está a 0.92 m y los hombros a 1.44 m). Entre piernas y cabeza, lo que queda a más de
# ARM_OFFSET del eje del cuerpo (hacia los lados) cuenta como brazo.
const HEAD_HEIGHT := 1.45
const LEG_HEIGHT := 0.95
const ARM_OFFSET := 0.24
# Aturdido por un dardo: ve más corto y detecta más despacio.
const DROWSY_VIEW_FACTOR := 0.6
const DROWSY_DETECTION_FACTOR := 0.5
const BASE_DETECTION_RATE := 1.5

const COLOR_PATROL := Color(0.3, 0.8, 1.0, 0.2)
const COLOR_SUSPICIOUS := Color(1.0, 0.85, 0.2, 0.3)
const COLOR_ALERT := Color(1.0, 0.15, 0.1, 0.32)
const COLOR_SEARCH := Color(1.0, 0.55, 0.1, 0.26)
const COLOR_DROWSY := Color(0.6, 0.85, 1.0, 0.14)

var game  # main.gd (sin tipo: se accede a propiedades propias como game.level)
var guard_name := "Guardia"
var state: int = State.PATROL
var sees_player := false
var detection := 0.0
var last_hit_part: int = BodyPart.TORSO  # zona del último disparo recibido
var _drowsy_elapsed := 0.0
var cone  # vision_cone.gd (sin tipo nativo para poder llamar a update_cone)

var _route: Array[Vector3] = []
var _route_index := 0
var _wait_time := 1.5
var _path := PackedVector3Array()
var _path_index := 0
var _wait_timer := 0.0
var _look_timer := 0.0
var _react_timer := 0.0
var _repath_timer := 0.0
var _shot_timer := 0.0
var _ko_timer := 0.0
var _scan_time := 0.0
var _scan_base := 0.0
var _stuck_timer := 0.0
var _body_check_timer := 0.0
var _poi := Vector3.ZERO
var _reported_bodies: Array = []

var _visual  # humanoid_model.gd (estilo GUARD)
var _label: Label3D
var _collision: CollisionShape3D


func setup(p_game: Node, data: Dictionary) -> void:
	game = p_game
	guard_name = data.get("name", "Guardia")
	_wait_time = data.get("wait", 1.5)
	for c in data["route"]:
		_route.append(game.level.cell_to_world(c))
	global_position = _route[0]
	if _route.size() > 1:
		var d := _route[1] - _route[0]
		rotation.y = atan2(-d.x, -d.z)
	_wait_timer = _wait_time
	_scan_base = rotation.y


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 8  # capa 4: guardias
	collision_mask = 1 | 2 | 4  # mundo, cobertura, jugador
	_build_visual()
	cone = VisionCone.new()
	add_child(cone)


func _build_visual() -> void:
	_collision = CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	_collision.shape = shape
	_collision.position.y = 0.85
	add_child(_collision)

	_visual = HumanoidModel.new(HumanoidModel.Style.GUARD)
	add_child(_visual)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 128
	_label.pixel_size = 0.009
	_label.outline_size = 24
	_label.position.y = 2.5
	add_child(_label)


func forward() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


# --- Bucle principal -------------------------------------------------------

func _physics_process(delta: float) -> void:
	if game == null:
		return
	if state == State.KO:
		_process_ko(delta)
		return
	if state == State.DEAD:
		return
	if state == State.DROWSY:
		_process_drowsy(delta)
		return

	_update_vision(delta)
	_check_for_bodies(delta)

	match state:
		State.PATROL:
			_process_patrol(delta)
		State.SUSPICIOUS:
			_process_suspicious(delta)
		State.ALERT:
			_process_alert(delta)
		State.SEARCH:
			_process_search(delta)

	move_and_slide()
	global_position.y = 0.0
	_check_stuck(delta)
	_update_visuals()


# --- Percepción ------------------------------------------------------------

func _view_distance() -> float:
	if state == State.DROWSY:
		return VIEW_DIST * DROWSY_VIEW_FACTOR
	return VIEW_DIST_ALERT if state == State.ALERT or state == State.SEARCH else VIEW_DIST


func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	# Capas 1 (mundo), 2 (cobertura baja) y 5 (vapor activo, carga de la grúa).
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 16)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _update_vision(delta: float) -> void:
	sees_player = false
	var p = game.player
	if p == null or p.is_dead:
		detection = maxf(0.0, detection - delta)
		return
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	var target: Vector3 = p.get_target_point()
	var flat := Vector3(target.x - eye.x, 0.0, target.z - eye.z)
	var dist := flat.length()
	var view := _view_distance()
	var in_view := false
	if dist < view and dist > 0.01:
		var angle := rad_to_deg(forward().angle_to(flat / dist))
		if angle <= FOV_DEG * 0.5:
			in_view = true
		elif dist < PROXIMITY_SENSE and not p.is_low_profile():
			in_view = true
	if in_view and _has_line_of_sight(eye, target):
		sees_player = true

	if not sees_player:
		detection = maxf(0.0, detection - 0.25 * delta)
		return

	var dist_factor := lerpf(1.0, 0.3, clampf(dist / view, 0.0, 1.0))
	var rate: float = BASE_DETECTION_RATE * dist_factor * p.get_visibility_factor()
	if dist < 3.0:
		rate *= 3.0
	if state == State.SEARCH or state == State.SUSPICIOUS:
		rate *= 1.6  # ya están en guardia
	elif state == State.DROWSY:
		rate *= DROWSY_DETECTION_FACTOR
	detection = minf(1.0, detection + rate * delta)

	if state == State.ALERT:
		game.alert.report_sighting(p.global_position)
	elif detection >= 1.0 or (state == State.SEARCH and detection >= 0.5):
		game.alert.raise_alert(p.global_position)
	elif detection >= 0.3:
		if state == State.PATROL:
			investigate(p.global_position)
		elif state == State.SUSPICIOUS:
			_poi = p.global_position


## Si ve a un compañero inconsciente, va a comprobarlo y la base entra en registro.
func _check_for_bodies(delta: float) -> void:
	if state == State.ALERT:
		return
	_body_check_timer -= delta
	if _body_check_timer > 0.0:
		return
	_body_check_timer = 0.4
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	for g in game.guards:
		if g == self or not g.is_down() or _reported_bodies.has(g):
			continue
		var to: Vector3 = g.global_position - global_position
		to.y = 0.0
		if to.length() > VIEW_DIST * 0.8:
			continue
		if rad_to_deg(forward().angle_to(to.normalized())) > FOV_DEG * 0.5:
			continue
		if _has_line_of_sight(eye, g.global_position + Vector3(0, 0.3, 0)):
			_reported_bodies.append(g)
			if g.state == State.DEAD:
				game.show_message("¡Un guardia ha encontrado el cadáver de un compañero!", 3.0)
			else:
				game.show_message("¡Un guardia ha encontrado a un compañero inconsciente!", 3.0)
			game.alert.start_search(g.global_position)
			return


func hear_noise(pos: Vector3) -> void:
	if _is_out():
		return
	match state:
		State.ALERT:
			game.alert.last_known = pos
		State.SEARCH:
			_go_to(pos)
			_look_timer = 2.5
		_:
			investigate(pos)


# --- Estados ---------------------------------------------------------------

func investigate(pos: Vector3) -> void:
	if state == State.ALERT or _is_out():
		return
	var was_suspicious := state == State.SUSPICIOUS
	state = State.SUSPICIOUS
	_poi = pos
	_look_timer = 4.0
	_go_to(pos)
	if not was_suspicious:
		_react_timer = 0.7
		game.sfx.play("suspicious")


func on_alert() -> void:
	if _is_out():
		return
	state = State.ALERT
	_repath_timer = 0.0
	_shot_timer = 0.9  # pequeño margen antes del primer disparo
	detection = 1.0


func on_evasion() -> void:
	if _is_out():
		return
	state = State.SEARCH
	_pick_search_point()


func on_alert_end() -> void:
	if _is_out():
		return
	state = State.PATROL
	detection = 0.0
	_go_to(_route[_route_index])


## Inconsciente o abatido: en el suelo, sin colisión (las balas no le alcanzan).
func is_down() -> bool:
	return state == State.KO or state == State.DEAD


func is_dead() -> bool:
	return state == State.DEAD


## Fuera de combate: en el suelo o aturdido por un dardo (no ve, no oye, no reacciona).
func _is_out() -> bool:
	return is_down() or state == State.DROWSY


func knock_out(duration := KO_TIME) -> void:
	state = State.KO
	_ko_timer = duration
	_lie_down()
	_label.text = "Zz"
	_label.modulate = Color(0.7, 0.8, 1.0)


## Recibe un disparo de la pistola del agente en `hit_pos` (punto de impacto en el mundo).
## Devuelve un valor de Hit.
## Dardo: aturdido y dormido al cabo de DART_SLEEP_DELAY según la zona (en la cabeza, al
## instante). Un segundo dardo a un guardia aturdido se queda con la cuenta más corta de
## las dos y la reduce a la mitad. Letal: abatido. Las estadísticas (game.kos /
## game.kills) se actualizan aquí, solo al pasar de despierto a neutralizado.
func hit_by_shot(is_dart: bool, hit_pos: Vector3) -> int:
	if is_down():
		return Hit.NONE
	last_hit_part = body_part_at(hit_pos)
	if not is_dart:
		_die()
		return Hit.KILL
	var was_awake := state != State.DROWSY
	if was_awake:
		game.kos += 1
	var delay: float = DART_SLEEP_DELAY[last_hit_part]
	if not was_awake:
		delay = minf(_ko_timer, delay) * 0.5
	if delay <= 0.05:
		_fall_asleep()
		return Hit.SLEEP
	if was_awake:
		state = State.DROWSY
		_drowsy_elapsed = 0.0
		velocity = Vector3.ZERO
	game.sfx.play("grunt", -6.0, 1.1)
	_ko_timer = delay
	return Hit.DROWSY


## Zona del cuerpo en el punto `p` (mundo): cabeza, torso, brazo o pierna.
func body_part_at(p: Vector3) -> int:
	var local := p - global_position
	if local.y >= HEAD_HEIGHT:
		return BodyPart.HEAD
	if local.y < LEG_HEIGHT:
		return BodyPart.LEG
	var right := Vector3(cos(rotation.y), 0.0, -sin(rotation.y))
	if absf(local.dot(right)) > ARM_OFFSET:
		return BodyPart.ARM
	return BodyPart.TORSO


## Segundos que le quedan a un guardia aturdido para caer dormido (0 si no lo está).
func sleep_countdown() -> float:
	return _ko_timer if state == State.DROWSY else 0.0


func _fall_asleep() -> void:
	knock_out(SLEEP_TIME)
	game.sfx.play("body_fall", -4.0)


func _die() -> void:
	state = State.DEAD
	game.kills += 1
	_lie_down()
	_label.text = ""
	game.sfx.play("grunt", -4.0, 0.8)
	game.sfx.play("body_fall", -4.0)


## Común a KO, dormido y abatido: al suelo, sin colisión ni cono de visión.
func _lie_down() -> void:
	sees_player = false
	detection = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_visual.rotation.z = 0.0
	_visual.set_down(true)
	cone.clear_cone()


func can_be_taken_down_by(p: Node3D) -> bool:
	if is_down() or state == State.ALERT:
		return false
	var to := p.global_position - global_position
	to.y = 0.0
	if to.length() > 1.8:
		return false
	# Hay que estar detrás o a un lado (fuera de la mirada directa).
	return forward().dot(to.normalized()) < 0.3


func _process_ko(delta: float) -> void:
	_ko_timer -= delta
	if _ko_timer > 0.0:
		return
	state = State.PATROL
	collision_layer = 8
	collision_mask = 1 | 2 | 4
	_visual.set_down(false)
	_reported_bodies.clear()
	investigate(global_position)  # se despierta desconfiado


## Aturdido por un dardo: se queda quieto tambaleándose (cada vez más) y cae dormido.
## Sigue mirando: si ve al agente se gira hacia él y puede dar la alarma.
func _process_drowsy(delta: float) -> void:
	_ko_timer -= delta
	_drowsy_elapsed += delta
	velocity = Vector3.ZERO
	_update_vision(delta)
	if sees_player:
		var to: Vector3 = game.player.global_position - global_position
		to.y = 0.0
		_face(to, delta, 0.4)
	var t := _drowsy_elapsed
	var total := t + maxf(_ko_timer, 0.0)
	var progress := clampf(t / maxf(total, 0.01), 0.0, 1.0)
	var sway := 0.06 + 0.1 * progress
	_visual.rotation.z = sin(t * 7.0) * sway * minf(1.0, t * 2.0)
	_visual.update_pose(delta, 0.0, progress > 0.6, false)
	_label.text = "~"
	_label.modulate = Color(0.6, 0.9, 1.0)
	cone.update_cone(global_position + Vector3(0, EYE_HEIGHT, 0), rotation.y, FOV_DEG, _view_distance(), COLOR_DROWSY.lerp(COLOR_ALERT, detection * 0.6))
	if _ko_timer <= 0.0:
		_fall_asleep()


func _process_patrol(delta: float) -> void:
	if _follow_path(WALK_SPEED, delta):
		if _wait_timer == _wait_time:
			_scan_base = rotation.y
			_scan_time = 0.0
		_wait_timer -= delta
		_look_around(delta, 0.8)
		if _wait_timer <= 0.0:
			_wait_timer = _wait_time
			_route_index = (_route_index + 1) % _route.size()
			_go_to(_route[_route_index])


func _process_suspicious(delta: float) -> void:
	if _react_timer > 0.0:
		_react_timer -= delta
		velocity = Vector3.ZERO
		_face(_poi - global_position, delta)
		return
	_repath_timer -= delta
	if sees_player and _repath_timer <= 0.0:
		_repath_timer = 0.5
		_go_to(_poi)
	if _follow_path(WALK_SPEED * 1.15, delta):
		if _look_timer == 4.0:
			_scan_base = rotation.y
			_scan_time = 0.0
		_look_timer -= delta
		_look_around(delta, 1.2)
		if _look_timer <= 0.0:
			state = State.PATROL
			_wait_timer = _wait_time
			_go_to(_route[_route_index])


func _process_alert(delta: float) -> void:
	var p = game.player
	_shot_timer -= delta
	if sees_player:
		var to: Vector3 = p.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		_face(to, delta, 2.0)
		if dist > 6.0:
			_repath_timer -= delta
			if _repath_timer <= 0.0:
				_repath_timer = 0.5
				_go_to(p.global_position)
			_follow_path(RUN_SPEED, delta, false)
		else:
			velocity = Vector3.ZERO
		if dist <= SHOOT_RANGE and _shot_timer <= 0.0 and rad_to_deg(forward().angle_to(to.normalized())) < 20.0:
			_shoot(p, dist)
	else:
		_repath_timer -= delta
		if _repath_timer <= 0.0:
			_repath_timer = 0.8
			_go_to(game.alert.last_known)
		if _follow_path(RUN_SPEED, delta):
			_look_around(delta, 1.5)


func _process_search(delta: float) -> void:
	if _follow_path(WALK_SPEED * 1.25, delta):
		_look_timer -= delta
		_look_around(delta, 1.4)
		if _look_timer <= 0.0:
			_pick_search_point()


func _pick_search_point() -> void:
	_go_to(game.level.random_walkable_near(game.alert.last_known, 5))
	_look_timer = 2.5
	_scan_base = rotation.y
	_scan_time = 0.0


## Probabilidad de acertar al jugador `p` a `dist` metros: baja con la distancia y
## según su postura. Rodar esquivando disparos es más efectivo (ROLL_HIT_CHANCE).
func _hit_chance_against(p, dist: float) -> float:
	var hit_chance := clampf(0.85 - dist * 0.035, 0.3, 0.85)
	if p.is_rolling:
		hit_chance *= p.ROLL_HIT_CHANCE
	elif p.is_prone:
		hit_chance *= 0.6
	elif p.is_crouching:
		hit_chance *= 0.8
	if p.is_running:
		hit_chance *= 0.7
	return hit_chance


func _shoot(p, dist: float) -> void:
	_shot_timer = SHOT_INTERVAL
	var hit_chance := _hit_chance_against(p, dist)
	var hit := randf() < hit_chance
	var muzzle: Vector3 = _visual.get_muzzle_position()
	var end: Vector3 = p.global_position + Vector3(0, 1.0, 0)
	if not hit:
		end += Vector3(randf_range(-1.5, 1.5), randf_range(-0.3, 0.5), randf_range(-1.5, 1.5))
	game.spawn_tracer(muzzle, end)
	game.sfx.play("shot")
	if hit:
		p.take_damage(SHOT_DAMAGE)


# --- Movimiento ------------------------------------------------------------

func _go_to(target: Vector3) -> void:
	_path = game.level.find_path(global_position, target)
	_path_index = 0


## Avanza por el camino actual. Devuelve true cuando ha llegado al final.
func _follow_path(speed: float, delta: float, turn := true) -> bool:
	while _path_index < _path.size():
		var to := _path[_path_index] - global_position
		to.y = 0.0
		if to.length() > 0.3:
			velocity = to.normalized() * speed
			if turn:
				_face(to, delta)
			return false
		_path_index += 1
	velocity = Vector3.ZERO
	return true


func _face(dir: Vector3, delta: float, mult := 1.0) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-TURN_SHARPNESS * mult * delta))


func _look_around(delta: float, amplitude: float) -> void:
	_scan_time += delta
	var target_yaw := _scan_base + sin(_scan_time * 1.6) * amplitude
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-4.0 * delta))


## Si se queda atascado contra algo mientras intenta moverse, recalcula el camino.
func _check_stuck(delta: float) -> void:
	if velocity.length() > 0.5 and get_real_velocity().length() < 0.15:
		_stuck_timer += delta
		if _stuck_timer > 1.0 and _path.size() > 0:
			_stuck_timer = 0.0
			_go_to(_path[_path.size() - 1])
	else:
		_stuck_timer = 0.0


# --- Presentación ----------------------------------------------------------

func _update_visuals() -> void:
	var real := get_real_velocity()
	_visual.update_pose(get_physics_process_delta_time(), Vector2(real.x, real.z).length(), false, state == State.ALERT)
	var color := COLOR_PATROL
	match state:
		State.PATROL:
			color = COLOR_PATROL.lerp(COLOR_SUSPICIOUS, detection)
			_label.text = ""
		State.SUSPICIOUS:
			color = COLOR_SUSPICIOUS.lerp(COLOR_ALERT, detection)
			_label.text = "?"
			_label.modulate = Color(1.0, 0.9, 0.2)
		State.ALERT:
			color = COLOR_ALERT
			_label.text = "!"
			_label.modulate = Color(1.0, 0.2, 0.1)
		State.SEARCH:
			color = COLOR_SEARCH
			_label.text = "?"
			_label.modulate = Color(1.0, 0.6, 0.1)
	cone.update_cone(global_position + Vector3(0, EYE_HEIGHT, 0), rotation.y, FOV_DEG, _view_distance(), color)
