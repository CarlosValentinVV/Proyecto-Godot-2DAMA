extends CharacterBody3D
## Agente infiltrado ("Grulla").
## Controles: WASD/flechas mover, Shift correr, C/Ctrl agacharse, Z tumbarse,
## Q golpear una pared cercana (atrae guardias), E/Espacio neutralizar por la espalda.
##
## Posturas:
##   STAND   4 m/s (7 m/s corriendo). Pasos audibles (radio 3.5 m; 7 m corriendo).
##   CROUCH  1.9 m/s. Pasos silenciosos. Las cajas bajas te cubren.
##   PRONE   0.9 m/s arrastrándose. Silencioso, casi invisible a distancia.
##           Tumbarse o levantarse tarda PRONE_TRANSITION segundos (no puedes moverte).
##
## Cada paso real (según la distancia recorrida) suena y, si es audible, emite un
## ruido que los guardias dentro del radio oyen e investigan.

signal died
signal footstep(radius: float)

const HumanoidModel = preload("res://scripts/models/humanoid_model.gd")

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
var is_dead := false
var has_keycard := false
var input_enabled := true

var _transition_timer := 0.0
var _step_distance := 0.0
var _step_count := 0
var _since_damage := 99.0
var _visual  # humanoid_model.gd (estilo AGENT)
var _collision: CollisionShape3D


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 4  # capa 3: jugador
	collision_mask = 1 | 2 | 8  # mundo, cobertura, guardias
	_build_visual()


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
	if is_dead or not input_enabled:
		velocity = Vector3.ZERO
		is_moving = false
		is_running = false
		if not is_dead:
			_visual.update_pose(delta, 0.0, is_crouching, false, is_prone)
		return

	_handle_stance_input()
	_transition_timer = maxf(0.0, _transition_timer - delta)

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if _transition_timer > 0.0:
		dir = Vector3.ZERO  # tumbándose o levantándose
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

	_update_footsteps(delta)

	if Input.is_action_just_pressed("knock"):
		_knock()
	if Input.is_action_just_pressed("takedown"):
		if stance == Stance.PRONE:
			game.show_message("Levántate para neutralizar a un guardia", 1.5)
		else:
			game.try_takedown()

	# Regeneración lenta solo si no hay alerta y no te han herido hace poco.
	if game.alert.phase == 0 and _since_damage > REGEN_DELAY:
		health = minf(MAX_HEALTH, health + REGEN_RATE * delta)

	_update_visual(delta)


# --- Posturas --------------------------------------------------------------

func _handle_stance_input() -> void:
	if _transition_timer > 0.0:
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


func _current_speed() -> float:
	match stance:
		Stance.CROUCH:
			return CROUCH_SPEED
		Stance.PRONE:
			return PRONE_SPEED
	return RUN_SPEED if is_running else WALK_SPEED


# --- Pasos -----------------------------------------------------------------

## Radio del ruido que hace cada paso con la postura/velocidad actuales.
func get_step_noise_radius() -> float:
	match stance:
		Stance.CROUCH:
			return STEP_NOISE_CROUCH
		Stance.PRONE:
			return STEP_NOISE_PRONE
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
			else:
				game.sfx.play("step", -6.0, pitch)
		Stance.CROUCH:
			game.sfx.play("step", -20.0, pitch * 1.15)
		Stance.PRONE:
			game.sfx.play("crawl", -16.0, pitch)
	var radius := get_step_noise_radius()
	if radius > 0.0:
		game.alert.make_noise(global_position, radius)
	footstep.emit(radius)


# --- Visual y percepción ---------------------------------------------------

func _update_visual(delta: float) -> void:
	# La animación usa la velocidad real (tras chocar con paredes), no la pedida.
	var real := get_real_velocity()
	var speed := Vector2(real.x, real.z).length()
	_visual.update_pose(delta, speed, is_crouching, false, is_prone)
	_visual.set_flash(1.0 - _since_damage * 4.0)


## Punto al que apuntan los rayos de visión de los enemigos.
## Agachado (0.55 m) o tumbado (0.25 m) queda por debajo de las cajas bajas (1 m).
func get_target_point() -> Vector3:
	var h := 1.3
	if stance == Stance.CROUCH:
		h = 0.55
	elif stance == Stance.PRONE:
		h = 0.25
	return global_position + Vector3(0, h, 0)


## Multiplicador de lo rápido que te detectan (menor = más sigiloso).
func get_visibility_factor() -> float:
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
	if game.level.is_shadow(global_position):
		f *= 0.35
	return f


## Agachado o tumbado: perfil bajo (los guardias no te "notan" a su espalda).
func is_low_profile() -> bool:
	return stance != Stance.STAND


func is_near_wall() -> bool:
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.0, 0)
	for d in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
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
