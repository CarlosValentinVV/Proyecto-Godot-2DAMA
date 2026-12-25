extends Node
## Pistola S-9 silenciada del agente, con dos tipos de munición (X para cambiar):
##   DARDOS  tranquilizantes: el guardia se tambalea y acaba durmiéndose Guard.SLEEP_TIME s.
##           Lo que tarda depende de la zona alcanzada (Guard.DART_SLEEP_DELAY): en la
##           cabeza, al instante; en el torso, 2 s; en un brazo, 3.5 s; en una pierna, 5.5 s.
##           Desde la vista cenital se apunta al pecho; para elegir zona, primera persona.
##   LETAL   abate al guardia: no vuelve a levantarse y penaliza el rango final.
##
## Apuntar:
##   clic derecho (mantener)  apunta al cursor (proyectado a la altura del pecho) y deja
##                            avanzar despacio; si el cursor está sobre un guardia, lo fija.
##   F (mantener)             el agente se queda quieto, WASD lo gira y la mira se ajusta
##                            sola al guardia visible más alineado (autoapuntado).
##   primera persona (V)      se dispara hacia el punto de mira (permite tiros a la cabeza).
## Disparar: clic izquierdo, o Espacio/E mientras se apunta.
##
## Cada disparo hace un ruido corto alrededor del agente y, si da en una pared o en el
## suelo, otro en el punto de impacto: los guardias cercanos irán a investigar (sirve
## como distracción). Los rayos usan las capas 1 (mundo), 2 (cobertura baja) y 4
## (guardias): el vapor y la carga de la grúa (capa 5) no paran las balas; las cajas sí.
##
## Es un Node (no Node3D): el láser y el punto que cuelgan de él usan coordenadas de mundo.

const Guard = preload("res://scripts/enemies/guard.gd")

enum Ammo { DART, LETHAL }
enum AimMode { NONE, MOUSE, KEYS }

const MAX_RANGE := 40.0
const SHOT_MASK := 1 | 2 | 8
# Valores por tipo de munición: [DARDOS, LETAL].
const COOLDOWN := [0.9, 0.35]  # segundos entre disparos
const SHOT_NOISE := [2.5, 4.0]  # radio del ruido del disparo alrededor del agente (silenciada)
const IMPACT_NOISE := [2.0, 6.0]  # radio del ruido del impacto en paredes/suelo
const START_AMMO := [6, 6]
const MAX_AMMO := [12, 15]
const COLORS := [Color(0.35, 1.0, 0.75), Color(1.0, 0.3, 0.15)]
const NAMES := ["DARDOS", "LETAL"]

const SPREAD_STILL_DEG := 0.6
const SPREAD_MOVING_DEG := 3.0
const AUTO_AIM_DEG := 14.0  # apuntando con F: ángulo máximo para fijar un guardia
const MOUSE_SNAP := 1.1  # apuntando con el ratón: distancia del cursor para fijar un guardia
const CHEST_HEIGHT := 1.15
const AIM_PLANE_HEIGHT := 1.1
const GUN_HEIGHT_STAND := 1.4
const GUN_HEIGHT_CROUCH := 1.05

var game  # main.gd
var player  # player.gd
var ammo_type: int = Ammo.DART
var ammo: Array[int] = [0, 0]
var aiming := false
var aim_mode: int = AimMode.NONE
var aim_point := Vector3.ZERO  # punto (a la altura del pecho) al que apunta el cursor
var aim_target = null  # guardia fijado como objetivo, o null
var shots_fired := 0

var _cooldown := 0.0
var _hint_cooldown := 0.0
var _aim_origin := Vector3.ZERO
var _aim_dir := Vector3.FORWARD
var _laser: MeshInstance3D
var _dot: MeshInstance3D
var _laser_mat: StandardMaterial3D


func _ready() -> void:
	ammo = [int(START_AMMO[0]), int(START_AMMO[1])]
	_build_laser()


## Mira láser: una caja fina de 1 m que se escala a lo largo y un punto en el impacto.
func _build_laser() -> void:
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.albedo_color = COLORS[0]
	_laser = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, 1.0)
	_laser.mesh = box
	_laser.material_override = _laser_mat
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser.visible = false
	add_child(_laser)
	_dot = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.07
	sphere.height = 0.14
	_dot.mesh = sphere
	_dot.material_override = _laser_mat
	_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dot.visible = false
	add_child(_dot)


# --- Estado (lo llama player.gd cada fotograma de física) ------------------

## Decide si se está apuntando y hacia dónde. Se llama ANTES de mover al agente.
func update_state(first_person: bool) -> void:
	var mode: int = AimMode.NONE
	if not first_person:
		if Input.is_action_pressed("aim_mouse"):
			mode = AimMode.MOUSE
		elif Input.is_action_pressed("aim"):
			mode = AimMode.KEYS
	if mode != AimMode.NONE and (player.is_prone or player.is_changing_stance() or player.is_rolling):
		if player.is_prone and not player.is_rolling and (Input.is_action_just_pressed("aim") or Input.is_action_just_pressed("aim_mouse")):
			game.show_message("Tumbado no puedes apuntar: agáchate (C) o usa la primera persona (V)", 2.0)
		mode = AimMode.NONE
	if mode != AimMode.NONE and not aiming:
		game.sfx.play("switch", -14.0, 0.8)  # desenfunda
	aiming = mode != AimMode.NONE
	aim_mode = mode
	if aiming:
		_update_aim()
	else:
		aim_target = null


## Dispara si se pulsa, cambia de munición y coloca el láser. Se llama DESPUÉS de mover.
func tick(delta: float, first_person: bool) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_hint_cooldown -= delta
	if player.is_rolling:
		return  # rodando no se apunta, no se dispara ni se cambia de munición
	if Input.is_action_just_pressed("switch_ammo"):
		switch_ammo()
	var click := Input.is_action_just_pressed("fire")
	if first_person:
		if click and not player.is_changing_stance():
			var cam: Camera3D = game.camera
			fire(cam.global_position, -cam.global_transform.basis.z, null, true)
	elif aiming:
		if click or Input.is_action_just_pressed("takedown"):
			_update_aim()  # el agente ya se ha movido este fotograma
			fire(_aim_origin, _aim_dir, aim_target)
	elif click and _hint_cooldown <= 0.0:
		_hint_cooldown = 3.0
		game.show_message("Mantén clic derecho (o F) para apuntar con la pistola", 2.0)
	_update_laser()


## Deja de apuntar (muerte, fin de partida, montacargas).
func cancel() -> void:
	aiming = false
	aim_mode = AimMode.NONE
	aim_target = null
	if _laser:
		_laser.visible = false
		_dot.visible = false


func switch_ammo() -> void:
	ammo_type = Ammo.LETHAL if ammo_type == Ammo.DART else Ammo.DART
	game.sfx.play("switch", -6.0)
	var label: String = "dardos tranquilizantes" if ammo_type == Ammo.DART else "munición letal (penaliza el rango)"
	game.show_message("Pistola: %s (%d)" % [label, ammo[ammo_type]], 1.8)


## Suma munición sin pasar del máximo. Devuelve cuánta se ha añadido realmente.
func add_ammo(type: int, amount: int) -> int:
	var max_amount: int = MAX_AMMO[type]
	var added := clampi(amount, 0, max_amount - ammo[type])
	ammo[type] += added
	return added


# --- Apuntado --------------------------------------------------------------

func _gun_origin() -> Vector3:
	var h: float = GUN_HEIGHT_CROUCH if player.is_crouching else GUN_HEIGHT_STAND
	var p: Vector3 = player.global_position
	return p + Vector3.UP * h


func _player_forward() -> Vector3:
	var yaw: float = player.rotation.y
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _update_aim() -> void:
	_aim_origin = _gun_origin()
	var fwd := _player_forward()
	aim_target = null
	if aim_mode == AimMode.MOUSE:
		var p = _cursor_point()
		if p != null:
			aim_point = p
		aim_target = _guard_near(aim_point, MOUSE_SNAP)
	else:
		aim_target = _auto_aim(fwd)
		aim_point = _aim_origin + fwd * MAX_RANGE
	if aim_target != null:
		var tp: Vector3 = aim_target.global_position
		_aim_dir = (tp + Vector3.UP * CHEST_HEIGHT - _aim_origin).normalized()
		aim_point = tp + Vector3.UP * CHEST_HEIGHT
	else:
		# Sin objetivo fijado se dispara en horizontal (no hay colisión de suelo que pare
		# un tiro ligeramente inclinado).
		var flat := aim_point - _aim_origin
		flat.y = 0.0
		_aim_dir = flat.normalized() if flat.length() > 0.3 else fwd


## Punto bajo el cursor del ratón a la altura del pecho, o null.
func _cursor_point():
	var cam: Camera3D = game.camera
	var mp := cam.get_viewport().get_mouse_position()
	var ro := cam.project_ray_origin(mp)
	var rd := cam.project_ray_normal(mp)
	if absf(rd.y) < 0.001:
		return null
	var t := (AIM_PLANE_HEIGHT - ro.y) / rd.y
	if t <= 0.0:
		return null
	return ro + rd * t


func _guard_near(point: Vector3, radius: float):
	var best = null
	var best_d := radius
	for g in game.guards:
		if g.is_down():
			continue
		var gp: Vector3 = g.global_position
		var d := Vector2(gp.x - point.x, gp.z - point.z).length()
		if d < best_d:
			best_d = d
			best = g
	return best


## Guardia visible más alineado con la mirada del agente (dentro de AUTO_AIM_DEG).
func _auto_aim(fwd: Vector3):
	var best = null
	var best_angle := AUTO_AIM_DEG
	var space := _space()
	for g in game.guards:
		if g.is_down():
			continue
		var gp: Vector3 = g.global_position
		var to := gp - _aim_origin
		to.y = 0.0
		var d := to.length()
		if d < 0.3 or d > MAX_RANGE:
			continue
		var angle := rad_to_deg(fwd.angle_to(to / d))
		if angle > best_angle:
			continue
		var q := PhysicsRayQueryParameters3D.create(_aim_origin, gp + Vector3.UP * CHEST_HEIGHT, 1 | 2)
		if not space.intersect_ray(q).is_empty():
			continue
		best_angle = angle
		best = g
	return best


func _space() -> PhysicsDirectSpaceState3D:
	var world: World3D = player.get_world_3d()
	return world.direct_space_state


## Final del recorrido de un disparo: MAX_RANGE o el punto en que cruza el suelo.
func _shot_end(origin: Vector3, dir: Vector3) -> Vector3:
	var end := origin + dir * MAX_RANGE
	if end.y < 0.0 and origin.y > 0.0:
		end = origin.lerp(end, origin.y / (origin.y - end.y))
	return end


# --- Disparo ---------------------------------------------------------------

## Dispara desde `origin` en la dirección `dir`. Devuelve un valor de Guard.Hit
## (NONE si no ha alcanzado a ningún guardia) o -1 si no se ha podido disparar.
func fire(origin: Vector3, dir: Vector3, target = null, precise := false) -> int:
	if _cooldown > 0.0:
		return -1
	if ammo[ammo_type] <= 0:
		_cooldown = 0.3
		game.sfx.play("empty", -4.0)
		if _hint_cooldown <= 0.0:
			_hint_cooldown = 2.0
			game.show_message("Sin munición de este tipo. Pulsa X para cambiar.", 2.0)
		return -1
	ammo[ammo_type] -= 1
	shots_fired += 1
	_cooldown = COOLDOWN[ammo_type]

	var spread: float = SPREAD_MOVING_DEG if player.is_moving else SPREAD_STILL_DEG
	if precise:
		spread *= 0.4
	if target != null:
		spread *= 0.5
	dir = _apply_spread(dir.normalized(), spread)
	var end := _shot_end(origin, dir)
	var q := PhysicsRayQueryParameters3D.create(origin, end, SHOT_MASK)
	var hit := _space().intersect_ray(q)

	var result: int = Guard.Hit.NONE
	var hit_guard = null
	var hit_pos := end
	if not hit.is_empty():
		hit_pos = hit["position"]
		var col = hit["collider"]
		if col != null and col.has_method("hit_by_shot"):
			hit_guard = col
			result = col.hit_by_shot(ammo_type == Ammo.DART, hit_pos)
		else:
			_impact(hit_pos)
	elif end.y < 0.05:
		_impact(end)  # tiro hacia el suelo (primera persona)

	var first_person: bool = game.camera.is_first_person()
	var muzzle: Vector3 = game.camera.get_viewmodel_muzzle() if first_person else player.get_pistol_muzzle()
	game.spawn_tracer(muzzle, hit_pos, COLORS[ammo_type])
	game.sfx.play("dart" if ammo_type == Ammo.DART else "pistol", -2.0, randf_range(0.95, 1.05))
	game.alert.make_noise(player.global_position, SHOT_NOISE[ammo_type])
	if first_person:
		game.camera.kick()
	_report(result, hit_guard)
	return result


func _apply_spread(dir: Vector3, deg: float) -> Vector3:
	if deg <= 0.0:
		return dir
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(dir).normalized()
	var a := deg_to_rad(deg)
	return (dir + side * randf_range(-a, a) + up * randf_range(-a, a) * 0.5).normalized()


## Impacto en pared, caja o suelo: chispa y ruido que atrae a los guardias cercanos.
func _impact(pos: Vector3) -> void:
	game.spawn_impact(pos, COLORS[ammo_type])
	game.sfx.play("impact", -14.0 if ammo_type == Ammo.DART else -5.0, randf_range(0.9, 1.15))
	game.alert.make_noise(pos, IMPACT_NOISE[ammo_type])


func _report(result: int, guard) -> void:
	if guard == null:
		return
	var part_name: String = Guard.BODY_PART_NAMES[guard.last_hit_part]
	if result == Guard.Hit.DROWSY:
		game.show_message("Dardo en %s: caerá dormido en %.1f s." % [part_name, guard.sleep_countdown()], 2.2)
	elif result == Guard.Hit.SLEEP:
		if guard.last_hit_part == Guard.BodyPart.HEAD:
			game.show_message("¡Dardo en la cabeza! El guardia cae dormido al instante.", 2.2)
		else:
			game.show_message("Otro dardo: el guardia cae dormido.", 2.2)
	elif result == Guard.Hit.KILL:
		game.show_message("Guardia abatido. Las bajas letales penalizan el rango.", 2.2)


# --- Láser -----------------------------------------------------------------

func _update_laser() -> void:
	var show_laser: bool = aiming and not game.camera.is_first_person()
	_laser.visible = show_laser
	_dot.visible = show_laser
	if not show_laser:
		return
	var from: Vector3 = player.get_pistol_muzzle()
	var end := _shot_end(_aim_origin, _aim_dir)
	var hit := _space().intersect_ray(PhysicsRayQueryParameters3D.create(_aim_origin, end, SHOT_MASK))
	if not hit.is_empty():
		end = hit["position"]
	var seg := end - from
	var length := seg.length()
	if length < 0.05 or absf(seg.y / length) > 0.98:
		_laser.visible = false
		_dot.visible = false
		return
	var b := Basis.looking_at(seg / length, Vector3.UP)
	_laser.global_transform = Transform3D(b * Basis.from_scale(Vector3(1.0, 1.0, length)), from + seg * 0.5)
	_dot.global_position = end
	var c: Color = COLORS[ammo_type]
	c.a = 0.85 if aim_target != null else 0.4
	_laser_mat.albedo_color = c
