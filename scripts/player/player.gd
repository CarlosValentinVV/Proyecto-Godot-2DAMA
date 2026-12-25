extends CharacterBody3D
## Agente infiltrado ("Grulla").
## Controles: WASD/flechas mover, Shift correr, C/Ctrl agacharse, Z tumbarse,
## **Espacio mientras te mueves: rodar (dash)**, Q golpear una pared cercana (atrae guardias),
## E/Espacio (quieto) neutralizar por la espalda,
## V vista en primera persona (el agente se queda quieto y se mira con ratón/WASD).
## Pistola (ver pistol.gd): clic derecho / F apuntar, clic izquierdo / Espacio disparar,
## X cambiar entre dardos tranquilizantes y munición letal.
##
## Apoyarse en la pared: seguir empujando contra un muro alto WALL_PRESS_TIME s pone al
## agente de espaldas a él (también empujando en diagonal). Entonces solo se desplaza a lo
## largo del muro (se detiene en el borde) y la cámara se sitúa en la esquina cercana.
## Alejarse del muro lo suelta. El contacto se comprueba con rayos, no con las colisiones
## de move_and_slide (que no se informan en todos los fotogramas al empujar quieto).
##
## Posturas:
##   STAND   4 m/s (7 m/s corriendo). Pasos audibles (radio 3.5 m; 7 m corriendo).
##   CROUCH  1.9 m/s. Pasos silenciosos. Las cajas bajas te cubren.
##   PRONE   0.9 m/s arrastrándose. Silencioso, casi invisible a distancia.
##           Tumbarse o levantarse tarda PRONE_TRANSITION segundos (no puedes moverte).
##
## Cada paso real (según la distancia recorrida) suena y, si es audible, emite un
## ruido que los guardias dentro del radio oyen e investigan.
##
## Rodada (dash): Espacio mientras te mueves (de pie o agachado). El agente da una
## voltereta hacia delante a ROLL_SPEED durante ROLL_TIME y recorre ~4.5 m, con
## ROLL_COOLDOWN s de recarga entre rodadas. Mientras rueda cuenta como perfil bajo
## (los guardias no lo notan por la espalda), su punto de visión baja y es más
## difícil de alcanzar por los disparos, pero el impulso hace ruido una sola vez.
## No se puede rodar tumbado, apuntando, en primera persona ni cuando ya se rueda.

signal died
signal footstep(radius: float)

const HumanoidModel = preload("res://scripts/models/humanoid_model.gd")
const Pistol = preload("res://scripts/player/pistol.gd")

enum Stance { STAND, CROUCH, PRONE }

const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const CROUCH_SPEED := 1.9
const PRONE_SPEED := 0.9
const PRONE_TRANSITION := 0.45
const TURN_SHARPNESS := 14.0
const TURN_SHARPNESS_PRONE := 5.0

# Longitud de cada paso (m) y radio del ruido que provoca (m) según la postura.
# Coinciden con la mitad de la zancada de la animación (humanoid_model.gd) para que
# el sonido vaya acompasado con los pies.
const STEP_LENGTH_WALK := 1.0
const STEP_LENGTH_RUN := 1.5
const STEP_LENGTH_CROUCH := 0.55
const STEP_LENGTH_PRONE := 0.6
const STEP_NOISE_WALK := 3.5
const STEP_NOISE_RUN := 7.0
const STEP_NOISE_CROUCH := 0.0
const STEP_NOISE_PRONE := 0.0

const KNOCK_NOISE_RADIUS := 10.0

# Rodada (dash): 9 m/s durante 0.5 s = 4.5 m, con 1 s de recarga desde el inicio.
const ROLL_SPEED := 9.0
const ROLL_TIME := 0.5
const ROLL_COOLDOWN := 1.0
const ROLL_NOISE_RADIUS := 4.0  # como un paso al correr; lo modula el entorno
const ROLL_VISIBILITY := 0.7  # multiplicador de detección mientras rueda
const ROLL_TARGET_HEIGHT := 0.6  # altura del punto de visión (0.25 tumbado, 0.55 agachado)
const ROLL_HIT_CHANCE := 0.6  # multiplicador de la puntería enemiga contra quien rueda

# Apoyarse en la pared: empujar contra un muro alto durante WALL_PRESS_TIME lo activa.
const WALL_PRESS_TIME := 0.2
const WALL_SIDESTEP_SPEED := 2.2
const WALL_SIDESTEP_SPEED_CROUCH := 1.3
const STEP_NOISE_WALL := 1.5  # desplazarse de pie pegado a la pared es más discreto
const PLAYER_RADIUS := 0.35
const WALL_CONTACT_GAP := 0.2  # holgura entre la cápsula y el muro para contar como contacto
const WALL_PUSH_MIN := 0.6  # componente mínima del input hacia el muro (0.707 en diagonal)
const WALL_RAY_SPREAD := 0.12  # separación lateral de los 3 rayos (salvan rendijas de 0.1 m)
const WALL_BEHIND_LENGTH := 0.8
# Apuntando con clic derecho el agente se desplaza despacio (con F se queda quieto).
const AIM_SPEED := 1.6
const AIM_SPEED_CROUCH := 1.1
const MAX_HEALTH := 100.0
const REGEN_DELAY := 6.0
const REGEN_RATE := 3.0

var game  # main.gd (sin tipo: se accede a propiedades propias como game.alert)
var health := MAX_HEALTH
var stance: int = Stance.STAND
# Atajos de lectura para otros scripts (guardias, HUD); se actualizan cada frame.
var is_crouching := false
var is_prone := false
var is_running := false
var is_moving := false
var is_rolling := false
var roll_cooldown := 0.0  # segundos que faltan para poder volver a rodar (lo muestra el HUD)
var roll_direction := Vector3.ZERO
var is_dead := false
var has_keycard := false
var input_enabled := true
# Apoyado en una pared (lo consultan la cámara y el HUD).
var is_wall_pressing := false
var wall_normal := Vector3.ZERO  # normal del muro (apunta hacia el jugador)
var wall_side := 0.0  # último sentido de desplazamiento lateral (+1/-1) sobre la tangente

var _press_timer := 0.0
var _roll_timer := 0.0
var _roll_progress := 0.0
var _roll_hint_timer := 0.0
var _transition_timer := 0.0
var _step_distance := 0.0
var _step_count := 0
var _since_damage := 99.0
var _visual  # humanoid_model.gd (estilo AGENT)
var _collision: CollisionShape3D
var pistol  # pistol.gd (munición, apuntado y disparos)


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 4  # capa 3: jugador
	collision_mask = 1 | 2 | 8  # mundo, cobertura, guardias
	_build_visual()
	pistol = Pistol.new()
	pistol.name = "Pistol"
	pistol.game = game
	pistol.player = self
	add_child(pistol)


func _build_visual() -> void:
	_collision = CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	_collision.shape = shape
	_collision.position.y = 0.85
	add_child(_collision)

	_visual = HumanoidModel.new(HumanoidModel.Style.AGENT)
	add_child(_visual)


func _physics_process(delta: float) -> void:
	_since_damage += delta
	roll_cooldown = maxf(0.0, roll_cooldown - delta)
	_roll_hint_timer = maxf(0.0, _roll_hint_timer - delta)
	if is_dead or not input_enabled:
		_cancel_roll()
		velocity = Vector3.ZERO
		is_moving = false
		is_running = false
		pistol.cancel()
		if not is_dead:
			_visual.update_pose(delta, 0.0, is_crouching, false, is_prone)
		return

	_handle_stance_input()
	_transition_timer = maxf(0.0, _transition_timer - delta)

	if Input.is_action_just_pressed("first_person") and not is_rolling:
		game.camera.set_first_person(not game.camera.is_first_person())
		if game.camera.is_first_person():
			_exit_wall_press()
	var first_person: bool = game.camera.is_first_person()

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if _transition_timer > 0.0 or first_person:
		dir = Vector3.ZERO  # tumbándose/levantándose, o mirando en primera persona
	if first_person:
		rotation.y = game.camera.fp_yaw  # el cuerpo gira con la mirada

	pistol.update_state(first_person)
	# Rodada: Espacio mientras te mueves (no apuntando, de pie o agachado). Quieto,
	# Espacio sigue siendo neutralizar; E neutraliza siempre.
	var roll_requested := false
	if not is_rolling and not pistol.aiming and not first_person and _transition_timer <= 0.0 \
			and dir.length() > 0.1 and Input.is_action_just_pressed("dash"):
		roll_requested = true
		_try_start_roll(dir)
	if is_rolling:
		_process_roll_move(delta)
	elif pistol.aiming:
		_exit_wall_press()  # apuntar despega al agente de la pared
		_process_aim_move(dir, delta)
	elif is_wall_pressing:
		_process_wall_press(dir, delta)
	else:
		_process_free_move(dir, delta)

	_update_footsteps(delta)
	pistol.tick(delta, first_person)

	if Input.is_action_just_pressed("knock") and not is_rolling:
		_knock()
	# Apuntando, Espacio/E disparan (lo gestiona pistol.gd) en lugar de neutralizar.
	# Si Espacio se ha usado para rodar (o intentarlo en movimiento), no neutraliza.
	if Input.is_action_just_pressed("takedown") and not pistol.aiming and not is_rolling and not roll_requested:
		if stance == Stance.PRONE:
			game.show_message("Levántate para neutralizar a un guardia", 1.5)
		else:
			_exit_wall_press()
			game.try_takedown()

	# Regeneración lenta solo si no hay alerta y no te han herido hace poco.
	if game.alert.phase == 0 and _since_damage > REGEN_DELAY:
		health = minf(MAX_HEALTH, health + REGEN_RATE * delta)

	_update_visual(delta)


# --- Posturas --------------------------------------------------------------

func _handle_stance_input() -> void:
	if _transition_timer > 0.0 or is_rolling:
		return
	if Input.is_action_just_pressed("crouch"):
		match stance:
			Stance.STAND:
				_set_stance(Stance.CROUCH)
			Stance.CROUCH:
				_set_stance(Stance.STAND)
			Stance.PRONE:
				_set_stance(Stance.CROUCH)
	elif Input.is_action_just_pressed("prone"):
		_set_stance(Stance.CROUCH if stance == Stance.PRONE else Stance.PRONE)


func _set_stance(new_stance: int) -> void:
	if new_stance == stance:
		return
	if new_stance == Stance.PRONE:
		_exit_wall_press()  # no se puede estar tumbado y apoyado en la pared
	if new_stance == Stance.PRONE or stance == Stance.PRONE:
		_transition_timer = PRONE_TRANSITION
		game.sfx.play("crawl", -8.0, 0.8)  # roce de la ropa al echarse/levantarse
	stance = new_stance
	is_crouching = stance == Stance.CROUCH
	is_prone = stance == Stance.PRONE
	_update_collision_shape()


## De pie/agachado: cápsula vertical. Tumbado: cápsula horizontal a lo largo del
## cuerpo (eje Z local, que gira con el personaje) para no atravesar paredes.
func _update_collision_shape() -> void:
	var shape := _collision.shape as CapsuleShape3D
	if is_prone:
		shape.radius = 0.3
		shape.height = 1.6
		_collision.rotation_degrees = Vector3(90, 0, 0)
		_collision.position = Vector3(0, 0.3, 0)
	else:
		shape.radius = 0.35
		shape.height = 1.7
		_collision.rotation_degrees = Vector3.ZERO
		_collision.position = Vector3(0, 0.85, 0)


func is_changing_stance() -> bool:
	return _transition_timer > 0.0


func _current_speed() -> float:
	match stance:
		Stance.CROUCH:
			return CROUCH_SPEED
		Stance.PRONE:
			return PRONE_SPEED
	return RUN_SPEED if is_running else WALK_SPEED


# --- Rodada (dash) ---------------------------------------------------------

## Radio del ruido del impulso de la rodada. La maquinaria lo enmascara y la pasarela
## metálica lo amplifica igual que los pasos (hazards.noise_factor).
func get_roll_noise_radius() -> float:
	return ROLL_NOISE_RADIUS * game.hazards.noise_factor(global_position)


## Arranca una voltereta en la dirección de movimiento `dir` si se permite ahora mismo.
## Devuelve true si ha empezado. (El HUD y los guardias consultan `is_rolling`.)
func _try_start_roll(dir: Vector3) -> bool:
	if is_rolling:
		return false
	if roll_cooldown > 0.0:
		if _roll_hint_timer <= 0.0:
			_roll_hint_timer = 1.0
			game.show_message("Recuperándote de la rodada (%.1f s)" % roll_cooldown, 1.2)
		return false
	if stance == Stance.PRONE or _transition_timer > 0.0:
		game.show_message("Levántate para rodar", 1.5)
		return false
	_exit_wall_press()
	is_rolling = true
	is_running = false
	is_moving = true
	roll_direction = Vector3(dir.x, 0.0, dir.z).normalized()
	rotation.y = atan2(-roll_direction.x, -roll_direction.z)  # de frente a la voltereta
	roll_cooldown = ROLL_COOLDOWN
	_roll_timer = ROLL_TIME
	_roll_progress = 0.0
	_step_distance = 0.0
	pistol.cancel()
	game.sfx.play("roll", -3.0)
	game.alert.make_noise(global_position, get_roll_noise_radius())
	return true


## Avanza la rodada a velocidad fija durante ROLL_TIME. Si choca contra un muro,
## move_and_slide frena el avance pero la voltereta se completa en el sitio.
func _process_roll_move(delta: float) -> void:
	_roll_timer = maxf(0.0, _roll_timer - delta)
	_roll_progress = clampf(1.0 - _roll_timer / ROLL_TIME, 0.0, 1.0)
	is_moving = true
	is_running = false
	velocity = roll_direction * ROLL_SPEED
	move_and_slide()
	global_position.y = 0.0
	if _roll_timer <= 0.0:
		is_rolling = false
		is_moving = false
		velocity = Vector3.ZERO


func _cancel_roll() -> void:
	is_rolling = false
	_roll_timer = 0.0
	_roll_progress = 0.0


# --- Movimiento libre y apoyo en la pared ----------------------------------

func _process_free_move(dir: Vector3, delta: float) -> void:
	is_moving = dir.length() > 0.1
	# Correr te pone de pie desde agachado; tumbado no se puede correr.
	is_running = Input.is_action_pressed("run") and is_moving and stance != Stance.PRONE
	if is_running and stance == Stance.CROUCH:
		_set_stance(Stance.STAND)

	velocity = dir * _current_speed()
	move_and_slide()
	global_position.y = 0.0

	if is_moving:
		var target_yaw := atan2(-dir.x, -dir.z)
		var sharp := TURN_SHARPNESS_PRONE if stance == Stance.PRONE else TURN_SHARPNESS
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-sharp * delta))
	_check_wall_contact(dir, delta)


## Si el jugador sigue empujando contra un muro alto, al cabo de WALL_PRESS_TIME
## se apoya de espaldas en él.
##
## Antes se usaban las colisiones de move_and_slide, pero al empujar quieto contra un
## muro no siempre se informan (y un solo fotograma sin colisión reiniciaba la cuenta),
## y además solo valía empujar casi en perpendicular. Ahora se lanzan rayos cortos en la
## dirección del input (por ejes, porque los muros siguen la rejilla) y el contador no se
## reinicia de golpe por un fotograma suelto.
func _check_wall_contact(dir: Vector3, delta: float) -> void:
	if stance == Stance.PRONE or not is_moving or _transition_timer > 0.0:
		_press_timer = 0.0
		return
	var n := _pushed_wall_normal(dir.normalized())
	if n != Vector3.ZERO:
		_press_timer += delta
		if _press_timer >= WALL_PRESS_TIME:
			_enter_wall_press(n)
	else:
		_press_timer = maxf(0.0, _press_timer - delta * 2.0)


## Normal del muro alto contra el que empuja el input `d` (normalizado), o ZERO.
## Se prueban los dos ejes del input (el dominante primero) para admitir diagonales.
## Hace falta que acierten al menos 2 de los 3 rayos: así no se activa con el centro
## del agente ya pasado el borde del muro (evita entrar y salir en bucle en las esquinas).
func _pushed_wall_normal(d: Vector3) -> Vector3:
	var candidates: Array[Vector3] = []
	if absf(d.x) >= WALL_PUSH_MIN:
		candidates.append(Vector3(signf(d.x), 0.0, 0.0))
	if absf(d.z) >= WALL_PUSH_MIN:
		candidates.append(Vector3(0.0, 0.0, signf(d.z)))
	if candidates.size() == 2 and absf(d.z) > absf(d.x):
		candidates.reverse()
	for into: Vector3 in candidates:
		if _wall_ray_hits(global_position + Vector3.UP, into, PLAYER_RADIUS + WALL_CONTACT_GAP) >= 2:
			return -into
	return Vector3.ZERO


## Cuenta cuántos de tres rayos paralelos (separados WALL_RAY_SPREAD a lo largo del muro)
## chocan con un muro alto (capa 1: muros, pilas altas, tuberías, máquinas, puerta
## cerrada) en la dirección `into`. Se usan tres y no uno para no colarse por las
## rendijas de 0.1-0.2 m que hay entre máquinas o pilas de cajas contiguas.
func _wall_ray_hits(origin: Vector3, into: Vector3, length: float) -> int:
	var space := get_world_3d().direct_space_state
	var side := Vector3(-into.z, 0.0, into.x)
	var hits := 0
	for k: float in [0.0, -WALL_RAY_SPREAD, WALL_RAY_SPREAD]:
		var o := origin + side * k
		var q := PhysicsRayQueryParameters3D.create(o, o + into * length, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"]
			if n.dot(-into) > 0.7:
				hits += 1
	return hits


func _enter_wall_press(n: Vector3) -> void:
	is_wall_pressing = true
	wall_normal = n
	_press_timer = 0.0
	is_running = false
	# Mira por defecto hacia la esquina más cercana (si la hay).
	var t := Vector3(-n.z, 0.0, n.x)
	wall_side = 0.0
	var best := INF
	for s: float in [1.0, -1.0]:
		var c = game.level.find_wall_corner(global_position, n, s, 6.0)
		if c != null:
			var dist := absf((c - global_position).dot(t))
			if dist < best:
				best = dist
				wall_side = s
	if wall_side == 0.0:
		wall_side = 1.0
	game.sfx.play("crawl", -14.0, 1.3)  # la espalda contra la pared


func _exit_wall_press() -> void:
	is_wall_pressing = false
	_press_timer = 0.0


## Pegado a la pared: solo se desplaza a lo largo de ella y se detiene en el borde.
## Alejarse del muro (empujar en el sentido de la normal) suelta al personaje.
func _process_wall_press(dir: Vector3, delta: float) -> void:
	var t := Vector3(-wall_normal.z, 0.0, wall_normal.x)
	is_running = false
	if dir.dot(wall_normal) > 0.5:
		_exit_wall_press()
		_process_free_move(dir, delta)
		return
	var lateral := dir.dot(t)
	velocity = Vector3.ZERO
	is_moving = false
	if absf(lateral) > 0.3:
		var s := signf(lateral)
		wall_side = s
		# Solo avanza si sigue habiendo muro detrás un poco más allá: se para en la esquina.
		if _wall_behind(global_position + t * s * 0.45 + Vector3.UP):
			var spd := WALL_SIDESTEP_SPEED_CROUCH if stance == Stance.CROUCH else WALL_SIDESTEP_SPEED
			velocity = t * s * spd
			is_moving = true
	velocity += -wall_normal * 0.6  # se mantiene pegado
	move_and_slide()
	global_position.y = 0.0
	var face := atan2(-wall_normal.x, -wall_normal.z)  # de espaldas al muro
	rotation.y = lerp_angle(rotation.y, face, 1.0 - exp(-12.0 * delta))
	if not _wall_behind(global_position + Vector3.UP):
		_exit_wall_press()


func _wall_behind(origin: Vector3) -> bool:
	return _wall_ray_hits(origin, -wall_normal, WALL_BEHIND_LENGTH) > 0


## Apuntando: con clic derecho se desplaza despacio mirando al cursor; con F se queda
## quieto y WASD solo gira al agente (como apuntar en los clásicos del género).
func _process_aim_move(dir: Vector3, delta: float) -> void:
	is_running = false
	var mouse_aim: bool = pistol.aim_mode == Pistol.AimMode.MOUSE
	if mouse_aim:
		is_moving = dir.length() > 0.1
		velocity = dir * (AIM_SPEED_CROUCH if stance == Stance.CROUCH else AIM_SPEED)
	else:
		is_moving = false
		velocity = Vector3.ZERO
	move_and_slide()
	global_position.y = 0.0
	var face_dir := dir
	if mouse_aim:
		var aim_point: Vector3 = pistol.aim_point
		face_dir = aim_point - global_position
		face_dir.y = 0.0
	if face_dir.length() > 0.1:
		var target_yaw := atan2(-face_dir.x, -face_dir.z)
		var sharp := 18.0 if mouse_aim else 7.0
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-sharp * delta))


# --- Primera persona -------------------------------------------------------

## Posición de los ojos para la cámara en primera persona, según la postura.
func get_eye_position() -> Vector3:
	var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	match stance:
		Stance.CROUCH:
			return global_position + fwd * 0.25 + Vector3.UP * 1.15
		Stance.PRONE:
			return global_position + fwd * 0.8 + Vector3.UP * 0.32
	return global_position + fwd * 0.12 + Vector3.UP * 1.62


## En primera persona se oculta el modelo propio para que no tape la vista.
func set_model_visible(value: bool) -> void:
	_visual.visible = value


## Boca del cañón de la pistola desenfundada (para el láser y las trazadoras).
func get_pistol_muzzle() -> Vector3:
	return _visual.get_muzzle_position()

# --- Pasos -----------------------------------------------------------------

## Radio del ruido que hace cada paso con la postura/velocidad actuales.
func get_step_noise_radius() -> float:
	return _base_step_noise() * game.hazards.noise_factor(global_position)


## Radio sin tener en cuenta el entorno (maquinaria que enmascara, pasarelas que resuenan).
func _base_step_noise() -> float:
	match stance:
		Stance.CROUCH:
			return STEP_NOISE_CROUCH
		Stance.PRONE:
			return STEP_NOISE_PRONE
	if is_wall_pressing or pistol.aiming:
		return STEP_NOISE_WALL  # pegado al muro o avanzando despacio con el arma en alto
	return STEP_NOISE_RUN if is_running else STEP_NOISE_WALK


func _step_length() -> float:
	match stance:
		Stance.CROUCH:
			return STEP_LENGTH_CROUCH
		Stance.PRONE:
			return STEP_LENGTH_PRONE
	return STEP_LENGTH_RUN if is_running else STEP_LENGTH_WALK


## Cuenta la distancia realmente recorrida (no la pedida: contra un muro no hay pasos).
func _update_footsteps(delta: float) -> void:
	if is_rolling:
		return  # la rodada ya emite su propio ruido al empezar (no cuenta pasos)
	var real := get_real_velocity()
	var moved := Vector2(real.x, real.z).length() * delta
	if moved < 0.0005:
		_step_distance = minf(_step_distance, _step_length() * 0.5)  # el primer paso llega antes
		return
	_step_distance += moved
	if _step_distance >= _step_length():
		_step_distance = 0.0
		_footstep()


func _footstep() -> void:
	_step_count += 1
	var pitch := 1.0 + (0.06 if _step_count % 2 == 0 else -0.06)  # alterna pie izquierdo/derecho
	match stance:
		Stance.STAND:
			if is_running:
				game.sfx.play("step_run", -2.0, pitch)
			elif is_wall_pressing or pistol.aiming:
				game.sfx.play("step", -13.0, pitch)
			else:
				game.sfx.play("step", -6.0, pitch)
		Stance.CROUCH:
			game.sfx.play("step", -20.0, pitch * 1.15)
		Stance.PRONE:
			game.sfx.play("crawl", -16.0, pitch)
	if stance != Stance.PRONE and game.level.is_catwalk(global_position):
		# Chapa metálica de la pasarela: suena más (y se oye más lejos, ver noise_factor).
		game.sfx.play("clank", -16.0 if stance == Stance.CROUCH else -8.0, pitch)
	var radius := get_step_noise_radius()
	if radius > 0.0:
		game.alert.make_noise(global_position, radius)
	footstep.emit(radius)


# --- Visual y percepción ---------------------------------------------------

func _update_visual(delta: float) -> void:
	# La animación usa la velocidad real (tras chocar con paredes), no la pedida.
	var real := get_real_velocity()
	var speed := Vector2(real.x, real.z).length()
	_visual.update_pose(delta, speed, is_crouching, pistol.aiming, is_prone, is_rolling, _roll_progress)
	# Apoyado en la pared, la cabeza mira hacia el lado de la esquina (derecha = +1).
	var look_side := 0.0
	if is_wall_pressing:
		var right := Vector3(cos(rotation.y), 0.0, -sin(rotation.y))
		var along := Vector3(-wall_normal.z, 0.0, wall_normal.x) * wall_side
		look_side = signf(along.dot(right))
	_visual.set_wall_press(is_wall_pressing, look_side)
	_visual.set_flash(1.0 - _since_damage * 4.0)


## Punto al que apuntan los rayos de visión de los enemigos.
## Agachado (0.55 m) o tumbado (0.25 m) queda por debajo de las cajas bajas (1 m).
func get_target_point() -> Vector3:
	var h := 1.3
	if is_rolling:
		h = ROLL_TARGET_HEIGHT
	elif stance == Stance.CROUCH:
		h = 0.55
	elif stance == Stance.PRONE:
		h = 0.25
	return global_position + Vector3(0, h, 0)


## Multiplicador de lo rápido que te detectan (menor = más sigiloso).
func get_visibility_factor() -> float:
	if is_rolling:
		# Rápido pero no invisible: más llamativo que agachado, menos que de pie.
		var rf := ROLL_VISIBILITY
		if game.is_in_shadow(global_position):
			rf *= 0.35
		return rf
	var f := 1.0
	match stance:
		Stance.CROUCH:
			f = 0.45
		Stance.PRONE:
			f = 0.22
		_:
			if is_running:
				f = 1.4
	if not is_moving:
		f *= 0.75
	if game.is_in_shadow(global_position):
		f *= 0.35
	return f


## Agachado, tumbado o rodando: perfil bajo (los guardias no te "notan" a su espalda).
func is_low_profile() -> bool:
	return is_rolling or stance != Stance.STAND


func is_near_wall() -> bool:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.0, 0)
	for d: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + d * 1.1, 1)
		if not space.intersect_ray(q).is_empty():
			return true
	return false


func _knock() -> void:
	if is_near_wall():
		game.alert.make_noise(global_position, KNOCK_NOISE_RADIUS)
		game.sfx.play("knock")
		game.show_message("*toc, toc* — un guardia cercano vendrá a investigar", 2.0)
	else:
		game.show_message("Necesitas estar pegado a una pared para golpearla", 1.5)


func take_damage(amount: float) -> void:
	if is_dead:
		return
	health -= amount
	_since_damage = 0.0
	game.sfx.play("hit")
	if health <= 0.0:
		health = 0.0
		is_dead = true
		_visual.set_flash(1.0)
		_visual.set_down(true)
		died.emit()
