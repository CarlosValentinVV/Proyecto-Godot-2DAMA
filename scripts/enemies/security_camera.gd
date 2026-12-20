extends Node3D
## Cámara de seguridad fija en un muro. Barre de lado a lado; si el jugador
## permanece en su cono el tiempo suficiente, da la alarma general.
## No se puede neutralizar: hay que esquivar su barrido.

const VisionCone = preload("res://scripts/enemies/vision_cone.gd")
const LevelData = preload("res://scripts/level/level_data.gd")

const RANGE := 11.0
const FOV_DEG := 55.0
const HEIGHT := 2.3
const SWEEP_SPEED := 0.55
const DETECTION_RATE := 1.2

var game  # main.gd
var sees_player := false
var detection := 0.0
var cone  # vision_cone.gd

var _base_yaw := 0.0
var _sweep := 0.0
var _time := 0.0
var _lens_mat: StandardMaterial3D


func setup(p_game, data: Dictionary) -> void:
	game = p_game
	var dir: Vector2 = data["dir"]
	_base_yaw = atan2(-dir.x, -dir.y)
	_sweep = deg_to_rad(data.get("sweep", 45.0))
	var cell_center: Vector3 = game.level.cell_to_world(data["cell"])
	global_position = cell_center + Vector3(dir.x, 0, dir.y) * (LevelData.CELL * 0.5 + 0.2)
	rotation.y = _base_yaw


func _ready() -> void:
	var head := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.3, 0.55)
	head.mesh = box
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.75, 0.75, 0.7)
	head.material_override = body_mat
	head.position = Vector3(0, HEIGHT, -0.1)
	add_child(head)
	var lens := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	lens.mesh = sphere
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.albedo_color = Color(1, 0.1, 0.1)
	_lens_mat.emission_enabled = true
	_lens_mat.emission = Color(1, 0.1, 0.1)
	_lens_mat.emission_energy_multiplier = 2.0
	lens.material_override = _lens_mat
	lens.position = Vector3(0, HEIGHT, -0.4)
	add_child(lens)
	cone = VisionCone.new()
	add_child(cone)


func _physics_process(delta: float) -> void:
	if game == null:
		return
	_time += delta
	rotation.y = _base_yaw + sin(_time * SWEEP_SPEED) * _sweep
	_update_vision(delta)
	var color := Color(0.3, 0.8, 1.0, 0.18).lerp(Color(1.0, 0.15, 0.1, 0.32), detection)
	if game.alert.phase == 1:
		color = Color(1.0, 0.15, 0.1, 0.32)
	_lens_mat.emission_energy_multiplier = 2.0 + detection * 4.0
	cone.update_cone(global_position + Vector3(0, HEIGHT, 0), rotation.y, FOV_DEG, RANGE, color, 12)


func _update_vision(delta: float) -> void:
	sees_player = false
	var p = game.player
	if p == null or p.is_dead:
		return
	var eye := global_position + Vector3(0, HEIGHT, 0)
	var target: Vector3 = p.get_target_point()
	var flat := Vector3(target.x - eye.x, 0.0, target.z - eye.z)
	var dist := flat.length()
	var fwd := Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))
	if dist < RANGE and dist > 0.01 and rad_to_deg(fwd.angle_to(flat / dist)) <= FOV_DEG * 0.5:
		var q := PhysicsRayQueryParameters3D.create(eye, target, 1 | 2 | 16)
		sees_player = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if sees_player:
		detection = minf(1.0, detection + DETECTION_RATE * p.get_visibility_factor() * delta)
		if game.alert.phase == 1 or detection >= 1.0:
			game.alert.report_sighting(p.global_position)
	else:
		detection = maxf(0.0, detection - 0.4 * delta)
