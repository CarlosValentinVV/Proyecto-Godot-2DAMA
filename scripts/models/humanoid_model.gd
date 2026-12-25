extends Node3D
## Modelo humanoide low-poly articulado con animación procedural.
##
## Jerarquía de articulaciones (todas Node3D, las piezas cuelgan hacia -Y;
## L/R = izquierda/derecha, el lado derecho es +X porque el personaje mira a -Z):
##   Hips ─┬─ HipL ─ Knee ─ Ankle          (piernas)
##         ├─ HipR ─ Knee ─ Ankle
##         └─ Spine ─┬─ Head
##                   ├─ ShoulderL ─ Elbow ─ Hand
##                   ├─ ShoulderR ─ Elbow ─ Hand
##                   └─ (arma del guardia)
##
## Dos estilos originales:
##   AGENT  traje de infiltración azul petróleo, pañuelo naranja con colas al viento,
##          gafas de visión nocturna, pistola en el muslo y cuchillo en el pecho.
##   GUARD  uniforme oliva, chaleco táctico, casco, pasamontañas con visor y fusil.
##          Sus brazos sujetan el fusil mediante IK de dos huesos.
##
## Uso: model.update_pose(delta, velocidad_horizontal, agachado, apuntando, tumbado,
##                        rodando, progreso_rodada)
##      model.set_down(true)  -> tumbado (inconsciente / abatido)

const Kit = preload("res://scripts/models/model_kit.gd")
const Weapons = preload("res://scripts/models/weapon_models.gd")

enum Style { AGENT, GUARD }

const HIP_HEIGHT := 0.92
const THIGH := 0.44
const SHIN := 0.42
const UPPER_ARM := 0.29
const FOREARM := 0.27
const SHOULDER_X := 0.21
const SHOULDER_Y := 0.45
const CROUCH_DROP := 0.32
# Rodada: cadera baja y cuerpo acurrucado en una bola. La bola gira sobre su centro,
# situado a esta altura y un poco por delante del origen del modelo, para no atravesar
# el suelo.
const ROLL_HIPS_HEIGHT := 0.5
const ROLL_BALL_HEIGHT := 0.58
const ROLL_BALL_FORWARD := 0.18

# Poses del fusil respecto a la columna: [posición, rotación en grados]
const RIFLE_LOW := [Vector3(0.08, 0.27, -0.2), Vector3(-30, 15, 0)]
const RIFLE_AIM := [Vector3(0.1, 0.45, -0.16), Vector3(0, 3, 0)]
# Pistola del agente desenfundada, respecto a la columna (agarre a dos manos).
const PISTOL_AIM_POS := Vector3(0.03, 0.42, -0.42)

var style: int = Style.GUARD
var hips: Node3D
var spine: Node3D
var head: Node3D
var shoulders: Array[Node3D] = []  # [izquierdo, derecho]
var elbows: Array[Node3D] = []
var hip_joints: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
var weapon: Node3D
var muzzle: Node3D
var scarf_tails: Node3D
var holstered_pistol: Node3D  # la pistola dentro de la funda (se oculta al desenfundar)

var _suit_mat: StandardMaterial3D  # único por instancia para poder hacer el destello de daño
var _suit_color := Color.WHITE
var _phase := 0.0
var _amp := 0.0
var _crouch := 0.0
var _aim := 0.0
var _prone := 0.0
var _wall := 0.0
var _wall_active := false
var _wall_look := 0.0
var _time := 0.0
var _down := false


func _init(p_style: int = Style.GUARD) -> void:
	style = p_style
	name = "Agent" if style == Style.AGENT else "GuardModel"
	_suit_color = Color(0.13, 0.27, 0.32) if style == Style.AGENT else Color(0.36, 0.4, 0.27)
	_suit_mat = StandardMaterial3D.new()
	_suit_mat.albedo_color = _suit_color
	_suit_mat.roughness = 0.8
	_build_skeleton()
	if style == Style.AGENT:
		_dress_agent()
	else:
		_dress_guard()


# --- Esqueleto y cuerpo base -----------------------------------------------

func _build_skeleton() -> void:
	var boots := Kit.mat(Color(0.07, 0.07, 0.07), 0.7)
	var gloves := Kit.mat(Color(0.08, 0.08, 0.09), 0.8)
	var pads := Kit.mat(Color(0.1, 0.11, 0.12) if style == Style.AGENT else Color(0.22, 0.22, 0.18), 0.7)

	hips = Kit.joint(self, "Hips", Vector3(0, HIP_HEIGHT, 0))
	Kit.box(hips, Vector3(0.3, 0.17, 0.2), _suit_mat)

	for side: float in [-1.0, 1.0]:
		var hip := Kit.joint(hips, "HipL" if side < 0.0 else "HipR", Vector3(0.1 * side, -0.03, 0))
		Kit.capsule(hip, 0.082, THIGH + 0.08, _suit_mat, Vector3(0, -THIGH * 0.5, 0))
		var knee := Kit.joint(hip, "Knee", Vector3(0, -THIGH, 0))
		Kit.capsule(knee, 0.068, SHIN + 0.06, _suit_mat, Vector3(0, -SHIN * 0.5, 0))
		Kit.box(knee, Vector3(0.11, 0.1, 0.05), pads, Vector3(0, -0.02, -0.065))  # rodillera
		var ankle := Kit.joint(knee, "Ankle", Vector3(0, -SHIN, 0))
		Kit.box(ankle, Vector3(0.12, 0.13, 0.13), boots, Vector3(0, 0.03, 0.0))  # caña de la bota
		Kit.box(ankle, Vector3(0.12, 0.08, 0.27), boots, Vector3(0, -0.005, -0.06))  # pie
		hip_joints.append(hip)
		knees.append(knee)
		ankles.append(ankle)

	spine = Kit.joint(hips, "Spine", Vector3(0, 0.07, 0))
	Kit.box(spine, Vector3(0.33, 0.3, 0.2), _suit_mat, Vector3(0, 0.15, 0))  # abdomen
	Kit.box(spine, Vector3(0.4, 0.22, 0.23), _suit_mat, Vector3(0, 0.38, 0))  # pecho
	Kit.cylinder(spine, 0.05, 0.1, _suit_mat, Vector3(0, 0.53, 0))  # cuello

	head = Kit.joint(spine, "Head", Vector3(0, 0.58, 0))

	for side: float in [-1.0, 1.0]:
		var shoulder := Kit.joint(spine, "ShoulderL" if side < 0.0 else "ShoulderR", Vector3(SHOULDER_X * side, SHOULDER_Y, 0))
		Kit.sphere(shoulder, 0.075, _suit_mat)
		Kit.capsule(shoulder, 0.055, UPPER_ARM + 0.06, _suit_mat, Vector3(0, -UPPER_ARM * 0.5, 0))
		var elbow := Kit.joint(shoulder, "Elbow", Vector3(0, -UPPER_ARM, 0))
		Kit.capsule(elbow, 0.05, FOREARM + 0.04, _suit_mat, Vector3(0, -FOREARM * 0.5, 0))
		var hand := Kit.joint(elbow, "Hand", Vector3(0, -FOREARM, 0))
		Kit.box(hand, Vector3(0.075, 0.095, 0.055), gloves, Vector3(0, -0.04, 0))
		shoulders.append(shoulder)
		elbows.append(elbow)


func _dress_agent() -> void:
	var skin := Kit.mat(Color(0.78, 0.6, 0.47), 0.7)
	var dark := Kit.mat(Color(0.07, 0.09, 0.1), 0.8)
	var panel := Kit.mat(Color(0.2, 0.36, 0.42), 0.7)
	var strap := Kit.mat(Color(0.12, 0.12, 0.1), 0.9)
	var orange := Kit.mat(Color(1.0, 0.48, 0.1), 0.8, 0.0, 0.35)
	var lens := Kit.mat(Color(0.3, 1.0, 0.45), 0.2, 0.0, 2.0)

	# Cabeza: rostro, pelo corto y gafas de visión nocturna levantadas sobre la frente.
	Kit.sphere(head, 0.115, skin, Vector3(0, 0.11, 0), Vector3(0.9, 1.05, 1.0))
	Kit.sphere(head, 0.12, dark, Vector3(0, 0.15, 0.015), Vector3(0.92, 0.75, 1.0))
	Kit.box(head, Vector3(0.22, 0.03, 0.2), strap, Vector3(0, 0.17, 0))
	Kit.box(head, Vector3(0.13, 0.05, 0.05), dark, Vector3(0, 0.2, -0.1))
	for sx: float in [-0.035, 0.035]:
		Kit.cylinder(head, 0.018, 0.04, lens, Vector3(sx, 0.2, -0.13), true)

	# Paneles claros del traje (lectura de la silueta desde arriba).
	Kit.box(spine, Vector3(0.12, 0.2, 0.01), panel, Vector3(0, 0.38, -0.12))
	Kit.box(spine, Vector3(0.36, 0.04, 0.24), panel, Vector3(0, 0.27, 0))

	# Pañuelo naranja al cuello con dos colas que ondean al moverse.
	Kit.box(spine, Vector3(0.2, 0.07, 0.17), orange, Vector3(0, 0.51, 0))
	scarf_tails = Kit.joint(spine, "ScarfTails", Vector3(0, 0.5, 0.09))
	Kit.box(scarf_tails, Vector3(0.05, 0.36, 0.015), orange, Vector3(-0.03, -0.17, 0), Vector3(0, 0, 6))
	Kit.box(scarf_tails, Vector3(0.05, 0.3, 0.015), orange, Vector3(0.04, -0.14, 0.01), Vector3(0, 0, -8))

	# Cinturón con bolsas, mochila plana y arneses.
	Kit.box(hips, Vector3(0.33, 0.05, 0.22), strap, Vector3(0, 0.06, 0))
	for sx: float in [-0.12, 0.0, 0.12]:
		Kit.box(hips, Vector3(0.07, 0.07, 0.05), strap, Vector3(sx, 0.04, 0.12))
	Kit.box(spine, Vector3(0.26, 0.3, 0.08), dark, Vector3(0, 0.3, 0.15))
	Kit.box(spine, Vector3(0.04, 0.42, 0.24), strap, Vector3(-0.1, 0.3, 0), Vector3(0, 0, 12))

	# Armas: cuchillo envainado en el pecho y pistola con silenciador en el muslo derecho.
	var sheath := Weapons.build_sheathed_knife()
	sheath.position = Vector3(-0.1, 0.36, -0.13)
	sheath.rotation_degrees = Vector3(-70, 0, -30)
	spine.add_child(sheath)
	var holster := Weapons.build_holstered_pistol()
	holster.position = Vector3(0.1, -0.12, 0.0)
	hip_joints[1].add_child(holster)
	holstered_pistol = holster.get_node("Pistol")

	# Pistola en la mano (oculta hasta que apunta): cuelga de la columna como el fusil
	# del guardia y los brazos la sujetan con IK.
	weapon = Weapons.build_pistol()
	weapon.position = PISTOL_AIM_POS
	weapon.visible = false
	spine.add_child(weapon)
	muzzle = weapon.get_node("Muzzle")


func _dress_guard() -> void:
	var balaclava := Kit.mat(Color(0.1, 0.1, 0.1), 0.9)
	var helmet := Kit.mat(Color(0.27, 0.3, 0.2), 0.6)
	var vest := Kit.mat(Color(0.45, 0.41, 0.3), 0.8)
	var pouch := Kit.mat(Color(0.38, 0.34, 0.24), 0.85)
	var visor := Kit.mat(Color(0.95, 0.55, 0.1), 0.2, 0.0, 1.2)
	var strap := Kit.mat(Color(0.15, 0.15, 0.12), 0.9)

	# Cabeza: pasamontañas, casco con borde y visor brillante (indica dónde mira).
	Kit.sphere(head, 0.115, balaclava, Vector3(0, 0.11, 0), Vector3(0.9, 1.05, 1.0))
	Kit.sphere(head, 0.14, helmet, Vector3(0, 0.17, 0.0), Vector3(1.0, 0.72, 1.08))
	Kit.box(head, Vector3(0.27, 0.025, 0.29), helmet, Vector3(0, 0.12, 0.0))
	Kit.box(head, Vector3(0.16, 0.035, 0.03), visor, Vector3(0, 0.12, -0.11))

	# Chaleco táctico con portacargadores y radio con antena a la espalda.
	Kit.box(spine, Vector3(0.43, 0.36, 0.27), vest, Vector3(0, 0.32, 0))
	for sx: float in [-0.11, 0.0, 0.11]:
		Kit.box(spine, Vector3(0.09, 0.12, 0.05), pouch, Vector3(sx, 0.24, -0.15))
	Kit.box(spine, Vector3(0.12, 0.16, 0.07), pouch, Vector3(0.08, 0.3, 0.16))
	Kit.cylinder(spine, 0.006, 0.4, strap, Vector3(0.12, 0.55, 0.17))
	Kit.box(hips, Vector3(0.33, 0.05, 0.22), strap, Vector3(0, 0.06, 0))

	# Fusil sujeto con ambas manos.
	weapon = Weapons.build_rifle()
	spine.add_child(weapon)
	muzzle = weapon.get_node("Muzzle")
	_apply_rifle_pose(0.0)


# --- Animación -------------------------------------------------------------

## Actualiza la pose. speed en m/s; aiming: el guardia se lleva el fusil al hombro y el
## agente desenfunda la pistola y la sujeta a dos manos;
## prone tumba al personaje boca abajo y anima el arrastre (solo lo usa el agente);
## rolling + roll_progress (0..1) hacen la voltereta de la rodada (agente).
func update_pose(delta: float, speed: float, crouching: bool, aiming := false, prone := false, rolling := false, roll_progress := 0.0) -> void:
	_time += delta
	if _down:
		return
	# Metros por ciclo de paso (dos pasos). Al correr la zancada se alarga.
	var stride := 2.0 + clampf((speed - 4.0) / 3.0, 0.0, 1.0)
	if prone:
		stride = 1.2
	elif crouching:
		stride = 1.1
	_phase = fmod(_phase + speed * delta * TAU / stride, TAU)
	var target_amp := clampf(speed / 4.0, 0.0, 1.3)
	_amp = lerpf(_amp, target_amp, 1.0 - exp(-10.0 * delta))
	_crouch = lerpf(_crouch, 1.0 if crouching else 0.0, 1.0 - exp(-12.0 * delta))
	_aim = lerpf(_aim, 1.0 if aiming else 0.0, 1.0 - exp(-10.0 * delta))
	_prone = lerpf(_prone, 1.0 if prone else 0.0, 1.0 - exp(-9.0 * delta))

	var swing := sin(_phase) * 0.55 * _amp * (1.0 - 0.45 * _crouch)
	# Piernas: balanceo opuesto, rodilla flexionada al avanzar la pierna.
	for i in 2:
		var s := swing if i == 0 else -swing
		var leg_phase := _phase if i == 0 else _phase + PI
		var hip_x := s + 1.0 * _crouch
		var knee_x := -0.9 * _amp * maxf(0.0, cos(leg_phase)) - 1.7 * _crouch - 0.05
		hip_joints[i].rotation = Vector3(hip_x, 0, 0)
		knees[i].rotation = Vector3(knee_x, 0, 0)
		ankles[i].rotation = Vector3(-(hip_x + knee_x) * 0.85, 0, 0)

	var bob := absf(sin(_phase)) * 0.035 * _amp
	hips.position.y = HIP_HEIGHT - CROUCH_DROP * _crouch + bob - 0.03 * _amp
	hips.rotation.y = swing * 0.25
	spine.rotation = Vector3(-0.38 * _crouch - 0.1 * clampf(_amp - 1.0, 0.0, 1.0) * 2.0, -swing * 0.35, 0)
	head.rotation = Vector3(0.3 * _crouch, swing * 0.2, 0)

	if style == Style.GUARD:
		_apply_rifle_pose(_aim)
		_solve_arm(shoulders[1], elbows[1], weapon.transform * Vector3(0, 0.0, 0.03), Vector3(0.7, -0.6, 0.4))
		_solve_arm(shoulders[0], elbows[0], weapon.transform * Vector3(0, 0.03, -0.27), Vector3(-0.8, -0.6, 0.1))
	else:
		# Brazos del agente: balanceo opuesto a las piernas; agachado, brazos adelantados.
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var arm_swing := -swing if i == 0 else swing
			shoulders[i].rotation = Vector3(arm_swing * 0.9 + 0.45 * _crouch, 0, 0.1 * side)
			elbows[i].rotation = Vector3(0.25 + 0.45 * _amp + 0.6 * _crouch, 0, 0)
		if scarf_tails:
			var flutter := sin(_time * 11.0) * 0.12 * minf(_amp, 1.0)
			scarf_tails.rotation = Vector3(-(0.15 + 0.6 * minf(_amp, 1.3)) + flutter, 0, flutter * 0.5)
		_apply_pistol_pose()
		_apply_wall_pose(delta)

	_apply_prone_pose()
	_apply_roll_pose(rolling, roll_progress)


## Voltereta hacia delante de la rodada (progress 0..1). El cuerpo se acurruca (cadera
## baja, rodillas al pecho, brazos abrazándolas) y todo el modelo gira una vuelta
## completa sobre su eje lateral (-X, hacia delante) alrededor del centro de la bola.
## El giro se retrasa al principio y frena al final (t - sin(TAU·t)/TAU) para que primero
## se acurruque y no bucee contra el suelo; la traslación mantiene el centro de la bola
## (0, altura, -adelante) en el sitio mientras gira. En progress 0 y 1 el giro es
## múltiplo de TAU y el acurrucamiento nulo, así que la pose enlaza con la normal.
func _apply_roll_pose(rolling: bool, progress: float) -> void:
	if not rolling:
		return
	var t := clampf(progress, 0.0, 1.0)
	var tuck := pow(sin(PI * t), 0.8)  # 0 -> 1 (a mitad) -> 0
	var turn := t - sin(TAU * t) / TAU
	var angle := -TAU * turn
	rotation.x = angle
	var c := ROLL_BALL_HEIGHT
	var zc := -ROLL_BALL_FORWARD
	position = Vector3(0.0, c - c * cos(angle) + zc * sin(angle), zc - c * sin(angle) - zc * cos(angle))
	hips.position.y = lerpf(HIP_HEIGHT, ROLL_HIPS_HEIGHT, tuck)
	hips.rotation = hips.rotation.lerp(Vector3.ZERO, tuck)
	spine.rotation = spine.rotation.lerp(Vector3(-1.25, 0.0, 0.0), tuck)
	head.rotation = head.rotation.lerp(Vector3(0.65, 0.0, 0.0), tuck)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		hip_joints[i].rotation = hip_joints[i].rotation.lerp(Vector3(1.9, 0.0, 0.08 * side), tuck)
		knees[i].rotation = knees[i].rotation.lerp(Vector3(-2.3, 0.0, 0.0), tuck)
		ankles[i].rotation = ankles[i].rotation.lerp(Vector3(0.35, 0.0, 0.0), tuck)
		shoulders[i].rotation = shoulders[i].rotation.lerp(Vector3(1.1, 0.0, 0.25 * side), tuck)
		elbows[i].rotation = elbows[i].rotation.lerp(Vector3(1.35, 0.0, 0.0), tuck)
	# Durante la voltereta la pistola desenfundada se guarda en la funda.
	if style == Style.AGENT and tuck > 0.5:
		weapon.visible = false
		if holstered_pistol:
			holstered_pistol.visible = true


## Activa la pose de espaldas a la pared. look_side: +1 mira a su derecha, -1 a su izquierda.
func set_wall_press(active: bool, look_side := 0.0) -> void:
	_wall_active = active
	if active:
		_wall_look = look_side


## Agente apuntando: torso erguido y pistola al frente sujeta con las dos manos (IK).
## Se mezcla con la pose de andar según `_aim` (0..1); a partir de 0.5 la pistola pasa
## de la funda a la mano.
func _apply_pistol_pose() -> void:
	var drawn := _aim > 0.5
	weapon.visible = drawn
	if holstered_pistol:
		holstered_pistol.visible = not drawn
	if _aim < 0.01:
		return
	spine.rotation.x = lerpf(spine.rotation.x, -0.05 - 0.12 * _crouch, _aim)
	spine.rotation.y = lerpf(spine.rotation.y, 0.0, _aim)
	head.rotation = head.rotation.lerp(Vector3(0.05, 0.0, 0.0), _aim)
	var rest_s: Array[Quaternion] = [shoulders[0].quaternion, shoulders[1].quaternion]
	var rest_e: Array[Vector3] = [elbows[0].rotation, elbows[1].rotation]
	weapon.position = PISTOL_AIM_POS
	weapon.rotation = Vector3.ZERO
	_solve_arm(shoulders[1], elbows[1], weapon.transform * Vector3(0, -0.02, 0.06), Vector3(0.7, -0.7, 0.2))
	_solve_arm(shoulders[0], elbows[0], weapon.transform * Vector3(-0.035, -0.03, 0.07), Vector3(-0.7, -0.7, 0.2))
	for i in 2:
		shoulders[i].quaternion = rest_s[i].slerp(shoulders[i].quaternion, _aim)
		elbows[i].rotation = rest_e[i].lerp(elbows[i].rotation, _aim)


## Espalda pegada al muro, brazos abiertos con las palmas contra él y la cabeza
## girada hacia la esquina por la que se va a asomar.
func _apply_wall_pose(delta: float) -> void:
	_wall = lerpf(_wall, 1.0 if _wall_active else 0.0, 1.0 - exp(-10.0 * delta))
	if _wall < 0.001:
		return
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		shoulders[i].rotation = shoulders[i].rotation.lerp(Vector3(-0.35, 0, 0.55 * side), _wall)
		elbows[i].rotation = elbows[i].rotation.lerp(Vector3(0.15, 0, 0), _wall)
	spine.rotation.x = lerpf(spine.rotation.x, 0.05 - 0.15 * _crouch, _wall)
	spine.rotation.y = lerpf(spine.rotation.y, 0.0, _wall)
	head.rotation.y = lerpf(head.rotation.y, -0.75 * _wall_look, _wall)


## Mezcla la pose actual con la de arrastrarse boca abajo según `_prone` (0..1).
## Todo el modelo gira -90° sobre X (la cara mira al suelo, la cabeza hacia delante)
## y se desplaza para que la cadera quede sobre el origen (donde está la colisión).
func _apply_prone_pose() -> void:
	var t := _prone
	if t < 0.001:
		rotation.x = 0.0
		position = Vector3.ZERO
		return
	var tilt := PI * 0.5 * t
	rotation.x = -tilt
	position = Vector3(0, 0.13 * t, HIP_HEIGHT * sin(tilt))
	# Arrastre: los brazos se adelantan por encima de la cabeza alternativamente y
	# las piernas empujan doblando la rodilla (que, tumbado, sube hacia el cielo).
	var crawl := sin(_phase) * clampf(_amp * 4.0, 0.0, 1.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var c := crawl if i == 0 else -crawl
		var shoulder_target := Vector3(PI - 0.6 + 0.45 * c, 0, 0.35 * side)
		var elbow_target := Vector3(0.9 - 0.5 * c, 0, 0)
		var hip_target := Vector3(0.12 * c, 0, 0.12 * side)
		var knee_target := Vector3(-0.25 - 0.6 * maxf(0.0, -c), 0, 0)
		var ankle_target := Vector3(0.9, 0, 0)
		shoulders[i].rotation = shoulders[i].rotation.lerp(shoulder_target, t)
		elbows[i].rotation = elbows[i].rotation.lerp(elbow_target, t)
		hip_joints[i].rotation = hip_joints[i].rotation.lerp(hip_target, t)
		knees[i].rotation = knees[i].rotation.lerp(knee_target, t)
		ankles[i].rotation = ankles[i].rotation.lerp(ankle_target, t)
	hips.position.y = lerpf(hips.position.y, HIP_HEIGHT, t)
	hips.rotation = hips.rotation.lerp(Vector3(0, 0, crawl * 0.08), t)
	spine.rotation = spine.rotation.lerp(Vector3(0, crawl * 0.12, 0), t)
	head.rotation = head.rotation.lerp(Vector3(1.0, 0, 0), t)  # levanta la vista al frente


func _apply_rifle_pose(t: float) -> void:
	if weapon == null:
		return
	weapon.position = (RIFLE_LOW[0] as Vector3).lerp(RIFLE_AIM[0], t)
	weapon.rotation_degrees = (RIFLE_LOW[1] as Vector3).lerp(RIFLE_AIM[1], t)


## IK analítica de dos huesos: orienta hombro y codo para que la muñeca llegue a
## `target` (en el espacio de la columna). `pole` indica hacia dónde apunta el codo.
func _solve_arm(shoulder: Node3D, elbow: Node3D, target: Vector3, pole: Vector3) -> void:
	var d := target - shoulder.position
	var dist := clampf(d.length(), 0.05, UPPER_ARM + FOREARM - 0.002)
	var dn := d.normalized()
	var p_perp := pole - dn * pole.dot(dn)
	if p_perp.length_squared() < 0.000001:
		p_perp = Vector3.UP.cross(dn)
	p_perp = p_perp.normalized()
	var cos_a := clampf((UPPER_ARM * UPPER_ARM + dist * dist - FOREARM * FOREARM) / (2.0 * UPPER_ARM * dist), -1.0, 1.0)
	var a := acos(cos_a)
	var upper_dir := dn * cos(a) + p_perp * sin(a)
	var x_axis := dn.cross(p_perp).normalized()
	var y_axis := -upper_dir
	shoulder.basis = Basis(x_axis, y_axis, x_axis.cross(y_axis))
	var elbow_pos := shoulder.position + upper_dir * UPPER_ARM
	var fore_dir := (shoulder.position + dn * dist - elbow_pos).normalized()
	var f_local := shoulder.basis.inverse() * fore_dir
	elbow.rotation = Vector3(atan2(-f_local.z, -f_local.y), 0, 0)


## Tumba al personaje boca arriba (inconsciente o abatido) o lo levanta.
func set_down(value: bool) -> void:
	_down = value
	if value:
		rotation.x = PI * 0.5
		position.y = 0.14
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			shoulders[i].rotation = Vector3(0.2, 0, 1.1 * side)
			elbows[i].rotation = Vector3(0.4, 0, 0)
			hip_joints[i].rotation = Vector3(0.1, 0, 0.12 * side)
			knees[i].rotation = Vector3(-0.15, 0, 0)
			ankles[i].rotation = Vector3.ZERO
		hips.position.y = HIP_HEIGHT
		spine.rotation = Vector3.ZERO
		head.rotation = Vector3(0, 0.6, 0)
		if weapon:
			weapon.position = Vector3(0.35, 0.2, -0.1)
			weapon.rotation_degrees = Vector3(-90, 40, 0)
	else:
		rotation.x = 0.0
		position.y = 0.0


## Destello rojo del traje al recibir daño (0 = normal, 1 = rojo).
func set_flash(amount: float) -> void:
	_suit_mat.albedo_color = _suit_color.lerp(Color(1.0, 0.1, 0.1), clampf(amount, 0.0, 1.0))


func get_muzzle_position() -> Vector3:
	if muzzle:
		return muzzle.global_position
	return global_position + Vector3(0, 1.2, 0)