extends CharacterBody3D
## Agente infiltrado ("Grulla").
## Controles: WASD/flechas mover, Shift correr (hace ruido), C/Ctrl agacharse,
## Q golpear una pared cercana (atrae guardias), E/Espacio neutralizar por la espalda.

signal died

const WALK_SPEED := 4.0
const RUN_SPEED := 7.0
const CROUCH_SPEED := 1.9
const TURN_SHARPNESS := 14.0
const RUN_NOISE_RADIUS := 7.0
const KNOCK_NOISE_RADIUS := 10.0
const MAX_HEALTH := 100.0
const REGEN_DELAY := 6.0
const REGEN_RATE := 3.0

var game  # main.gd (sin tipo: se accede a propiedades propias como game.alert)
var health := MAX_HEALTH
var is_crouching := false
var is_running := false
var is_moving := false
var is_dead := false
var has_keycard := false
var input_enabled := true

var _noise_timer := 0.0
var _since_damage := 99.0
var _visual: Node3D
var _body_mat: StandardMaterial3D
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

	_visual = Node3D.new()
	add_child(_visual)
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.16, 0.3, 0.36)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.33
	cap.height = 1.5
	body.mesh = cap
	body.material_override = _body_mat
	body.position.y = 0.75
	_visual.add_child(body)

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	head.mesh = sphere
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.12, 0.14, 0.16)
	head.material_override = head_mat
	head.position.y = 1.62
	_visual.add_child(head)

	# Pañuelo naranja: rasgo distintivo y además indica hacia dónde mira el jugador.
	var scarf := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.12, 0.25)
	scarf.mesh = box
	var scarf_mat := StandardMaterial3D.new()
	scarf_mat.albedo_color = Color(1.0, 0.5, 0.1)
	scarf_mat.emission_enabled = true
	scarf_mat.emission = Color(0.8, 0.3, 0.0)
	scarf_mat.emission_energy_multiplier = 0.4
	scarf.material_override = scarf_mat
	scarf.position = Vector3(0, 1.35, -0.2)
	_visual.add_child(scarf)


func _physics_process(delta: float) -> void:
	_since_damage += delta
	if is_dead or not input_enabled:
		velocity = Vector3.ZERO
		is_moving = false
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	is_moving = dir.length() > 0.1

	if Input.is_action_just_pressed("crouch"):
		is_crouching = not is_crouching
	is_running = Input.is_action_pressed("run") and is_moving
	if is_running:
		is_crouching = false  # correr te pone de pie

	var speed := WALK_SPEED
	if is_crouching:
		speed = CROUCH_SPEED
	elif is_running:
		speed = RUN_SPEED
	velocity = dir * speed
	move_and_slide()
	global_position.y = 0.0

	if is_moving:
		var target_yaw := atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-TURN_SHARPNESS * delta))

	# Correr genera ruido que los guardias cercanos pueden oír.
	if is_running:
		_noise_timer -= delta
		if _noise_timer <= 0.0:
			_noise_timer = 0.35
			game.alert.make_noise(global_position, RUN_NOISE_RADIUS)
	else:
		_noise_timer = 0.0

	if Input.is_action_just_pressed("knock"):
		_knock()
	if Input.is_action_just_pressed("takedown"):
		game.try_takedown()

	# Regeneración lenta solo si no hay alerta y no te han herido hace poco.
	if game.alert.phase == 0 and _since_damage > REGEN_DELAY:
		health = minf(MAX_HEALTH, health + REGEN_RATE * delta)

	_update_visual(delta)


func _update_visual(delta: float) -> void:
	var target_scale := 0.6 if is_crouching else 1.0
	_visual.scale.y = lerpf(_visual.scale.y, target_scale, 1.0 - exp(-12.0 * delta))
	var flash := clampf(1.0 - _since_damage * 4.0, 0.0, 1.0)
	_body_mat.albedo_color = Color(0.16, 0.3, 0.36).lerp(Color(1, 0.1, 0.1), flash)


## Punto al que apuntan los rayos de visión de los enemigos.
## Agachado queda por debajo de las cajas bajas (1 m), así que estas te cubren.
func get_target_point() -> Vector3:
	return global_position + Vector3(0, 0.55 if is_crouching else 1.3, 0)


## Multiplicador de lo rápido que te detectan (menor = más sigiloso).
func get_visibility_factor() -> float:
	var f := 1.0
	if is_crouching:
		f = 0.45
	elif is_running:
		f = 1.4
	if not is_moving:
		f *= 0.75
	if game.level.is_shadow(global_position):
		f *= 0.35
	return f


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
		_visual.rotation_degrees.x = -90.0
		_visual.position.y = 0.3
		died.emit()
