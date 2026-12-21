extends Camera3D
## Cámara del juego con tres modos y transiciones suaves entre ellos:
##   TOP_DOWN      cenital con orientación fija (norte arriba) que sigue al jugador.
##                 La rueda del ratón ajusta el zoom.
##   FIRST_PERSON  a la altura de los ojos del agente según su postura. Se mira con el
##                 ratón (capturado) o con WASD/flechas; el agente no se desplaza.
##   WALL          el agente está apoyado en una pared: si hay una esquina cerca, la
##                 cámara se coloca en ella y muestra lo que hay al otro lado; si no,
##                 enfoca al agente de frente desde una posición más baja.
## En primera persona se ve la pistola en la mano (modelo de vista) con retroceso al disparar.

const Weapons = preload("res://scripts/models/weapon_models.gd")

enum Mode { TOP_DOWN, FIRST_PERSON, WALL }

const OFFSET := Vector3(0, 21, 7.5)
const FOLLOW_SHARPNESS := 6.0
const WALL_SHARPNESS := 4.5
const FP_SHARPNESS := 25.0
const TOP_FOV := 50.0
const WALL_FOV := 58.0
const FP_FOV := 72.0
const MOUSE_SENSITIVITY := 0.0025
const KEY_LOOK_SPEED := 1.8
const MAX_PITCH := 1.25
const CORNER_RANGE := 3.5  # distancia máxima a la esquina para usar la cámara de esquina
const VIEWMODEL_POS := Vector3(0.17, -0.17, -0.42)
const KICK_RECOVERY := 9.0

var game  # main.gd
var target  # player.gd
var zoom := 1.0
var mode: int = Mode.TOP_DOWN
var fp_yaw := 0.0
var fp_pitch := 0.0
var corner_active := false  # el HUD lo usa para el aviso
var corner_side := 0.0
var _viewmodel: Node3D
var _kick := 0.0


func _ready() -> void:
	fov = TOP_FOV
	far = 200.0
	look_at_from_position(OFFSET, Vector3.ZERO, Vector3.UP)
	_viewmodel = Weapons.build_pistol()
	_viewmodel.name = "ViewmodelPistol"
	_viewmodel.position = VIEWMODEL_POS
	_viewmodel.visible = false
	add_child(_viewmodel)


## Retroceso del arma en primera persona (lo llama pistol.gd al disparar).
func kick() -> void:
	_kick = 1.0


## Boca del cañón del modelo de vista (origen visual de la trazadora en primera persona).
func get_viewmodel_muzzle() -> Vector3:
	return _viewmodel.get_node("Muzzle").global_position


func snap_to_target() -> void:
	if target:
		global_position = target.global_position + OFFSET * zoom
		basis = _top_basis()


func is_first_person() -> bool:
	return mode == Mode.FIRST_PERSON


func set_first_person(enabled: bool) -> void:
	if enabled == is_first_person() or target == null:
		return
	if enabled:
		mode = Mode.FIRST_PERSON
		fp_yaw = target.rotation.y
		fp_pitch = 0.0
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		mode = Mode.TOP_DOWN
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	target.set_model_visible(not enabled)
	_viewmodel.visible = enabled


func _top_basis() -> Basis:
	return Basis.looking_at(-OFFSET, Vector3.UP)


func _process(delta: float) -> void:
	if target == null:
		return
	if mode != Mode.FIRST_PERSON:
		mode = Mode.WALL if target.is_wall_pressing else Mode.TOP_DOWN
	corner_active = false

	var desired_pos: Vector3
	var desired_basis: Basis
	var sharp := FOLLOW_SHARPNESS
	var desired_fov := TOP_FOV
	match mode:
		Mode.FIRST_PERSON:
			_update_key_look(delta)
			desired_pos = target.get_eye_position()
			desired_basis = Basis.from_euler(Vector3(fp_pitch, fp_yaw, 0.0))
			sharp = FP_SHARPNESS
			desired_fov = FP_FOV
		Mode.WALL:
			var view := _wall_view()
			desired_pos = view[0]
			desired_basis = Basis.looking_at(view[1] - view[0], Vector3.UP)
			sharp = WALL_SHARPNESS
			desired_fov = WALL_FOV
		_:
			desired_pos = target.global_position + OFFSET * zoom
			desired_basis = _top_basis()

	var k := 1.0 - exp(-sharp * delta)
	global_position = global_position.lerp(desired_pos, k)
	var q := basis.get_rotation_quaternion().slerp(desired_basis.get_rotation_quaternion(), k)
	basis = Basis(q)
	fov = lerpf(fov, desired_fov, k)
	near = 0.05 if mode == Mode.FIRST_PERSON else 0.1
	# Modelo de vista: retroceso (sube y retrocede) que se recupera enseguida.
	_kick = maxf(0.0, _kick - KICK_RECOVERY * delta * maxf(_kick, 0.2))
	_viewmodel.position = VIEWMODEL_POS + Vector3(0.0, 0.02, 0.07) * _kick
	_viewmodel.rotation = Vector3(0.25 * _kick, 0.0, 0.0)


## Devuelve [posición de cámara, punto al que mira] para el modo pared.
func _wall_view() -> Array:
	var p: Vector3 = target.global_position
	var n: Vector3 = target.wall_normal
	var t := Vector3(-n.z, 0.0, n.x)
	var preferred: float = target.wall_side if target.wall_side != 0.0 else 1.0
	for s: float in [preferred, -preferred]:
		var c = game.level.find_wall_corner(p, n, s, CORNER_RANGE)
		if c != null:
			corner_active = true
			corner_side = s
			var corner: Vector3 = c
			# Justo pasada la esquina, por delante del muro y elevada: se ve al agente
			# y, a la vez, la zona que hay detrás de la esquina.
			var cam := corner + t * s * 0.6 + n * 2.2 + Vector3.UP * 3.0
			var beyond := corner + t * s * 2.5 - n * 2.5
			var look := (p + Vector3.UP * 1.0).lerp(beyond, 0.45)
			return [cam, look]
	return [p + n * 3.0 + Vector3.UP * 3.4, p + Vector3.UP * 0.9]


func _update_key_look(delta: float) -> void:
	var look := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	fp_yaw -= look.x * KEY_LOOK_SPEED * delta
	fp_pitch = clampf(fp_pitch - look.y * KEY_LOOK_SPEED * delta, -MAX_PITCH, MAX_PITCH)


func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.FIRST_PERSON:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			fp_yaw -= event.relative.x * MOUSE_SENSITIVITY
			fp_pitch = clampf(fp_pitch - event.relative.y * MOUSE_SENSITIVITY, -MAX_PITCH, MAX_PITCH)
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.08, 0.55, 1.6)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.08, 0.55, 1.6)
