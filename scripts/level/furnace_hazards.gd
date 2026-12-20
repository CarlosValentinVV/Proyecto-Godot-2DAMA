extends Node3D
## Peligros y elementos vivos del alto horno:
##   - Chorros de vapor (celdas V): ciclo apagado -> aviso -> chorro. El chorro quema al
##     jugador (STEAM_DPS) y bloquea la visión (cuerpo en la capa 5, valor 16, que usan
##     los rayos de visión de guardias y cámaras). Se desfasan por columna.
##   - Grúa puente: recorre su trayecto con pausas; la carga de lingotes tapa la visión y
##     proyecta una sombra móvil donde el jugador cuenta como "en sombra".
##   - Maquinaria (celdas M): pistones animados y zumbido que enmascara los pasos cercanos.
##   - Metal fundido (celdas L): animado; pisarlo es letal.
##
## main.gd consulta: is_in_crane_shadow(), noise_factor(), is_vent_active().

const LevelData = preload("res://scripts/level/level_data.gd")
const LevelBuilder = preload("res://scripts/level/level_builder.gd")
const Kit = preload("res://scripts/models/model_kit.gd")

const LAYER_VISION_BLOCK := 16
const STEAM_TICK := 0.25  # el daño del vapor se aplica a golpes cada STEAM_TICK s

var game  # main.gd
var level  # level_builder.gd

var _time := 0.0
var _vents: Array = []  # [{cell, column_phase, body, particles, state}]
var _cranes: Array = []  # [{from, to, t, dir, pause_timer, root, load, blocker, shadow, speed, pause}]
var _lava_lights: Array[OmniLight3D] = []
var _hum: AudioStreamPlayer
var _steam_tick := 0.0
var _lava_dead := false


func build(p_game) -> void:
	game = p_game
	level = game.level
	for c in level.vent_cells:
		_create_vent(c)
	for data in LevelData.CRANES:
		_create_crane(data)
	_create_lava_lights()
	if not level.machine_cells.is_empty():
		_hum = game.sfx.play_loop("hum")


# --- Consultas ---------------------------------------------------------------

## El punto está bajo la carga de una grúa (sombra móvil).
func is_in_crane_shadow(p: Vector3) -> bool:
	for cr in _cranes:
		var lp: Vector3 = cr["load"].global_position
		if Vector2(p.x - lp.x, p.z - lp.z).length() < 1.4:
			return true
	return false


## Multiplicador del radio de ruido de los pasos en esta posición:
## pasarela metálica x1.4, cerca de maquinaria x0.3 (se combinan).
func noise_factor(p: Vector3) -> float:
	var f := 1.0
	if level.is_catwalk(p):
		f *= LevelData.CATWALK_NOISE_FACTOR
	if distance_to_machine(p) < LevelData.MACHINE_MASK_RADIUS:
		f *= LevelData.MACHINE_NOISE_FACTOR
	return f


func distance_to_machine(p: Vector3) -> float:
	var best := INF
	for c in level.machine_cells:
		var w: Vector3 = level.cell_to_world(c)
		best = minf(best, Vector2(p.x - w.x, p.z - w.z).length())
	return best


func is_vent_active(c: Vector2i) -> bool:
	for v in _vents:
		if v["cell"] == c:
			return v["state"] == 2
	return false


## Posiciones actuales de las cargas de las grúas (para el radar).
func crane_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for cr in _cranes:
		result.append((cr["load"] as Node3D).global_position)
	return result


## Estado de una columna de vapor según el reloj: 0 apagado, 1 aviso, 2 chorro.
func _vent_state(column_phase: float) -> int:
	var cycle: float = LevelData.STEAM_OFF_TIME + LevelData.STEAM_WARN_TIME + LevelData.STEAM_ON_TIME
	var t := fmod(_time + column_phase, cycle)
	if t < LevelData.STEAM_OFF_TIME:
		return 0
	if t < LevelData.STEAM_OFF_TIME + LevelData.STEAM_WARN_TIME:
		return 1
	return 2


# --- Construcción --------------------------------------------------------------

func _create_vent(c: Vector2i) -> void:
	var w: Vector3 = level.cell_to_world(c)
	# Bloqueador de visión (activo solo durante el chorro).
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.position = w + Vector3(0, 1.6, 0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(level.CELL, 3.2, level.CELL)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)

	var particles := CPUParticles3D.new()
	particles.position = w + Vector3(0, 0.1, 0)
	particles.emitting = false
	particles.amount = 40
	particles.lifetime = 0.9
	particles.explosiveness = 0.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(0.6, 0.05, 0.6)
	particles.direction = Vector3.UP
	particles.spread = 12.0
	particles.gravity = Vector3(0, 0.5, 0)
	particles.initial_velocity_min = 3.5
	particles.initial_velocity_max = 5.0
	particles.scale_amount_min = 0.8
	particles.scale_amount_max = 1.6
	var puff := SphereMesh.new()
	puff.radius = 0.35
	puff.height = 0.7
	puff.radial_segments = 8
	puff.rings = 4
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.albedo_color = Color(0.92, 0.94, 0.96, 0.35)
	puff.material = puff_mat
	particles.mesh = puff
	add_child(particles)

	# Columnas desfasadas: cada x tiene su propio momento de disparo.
	var column_phase := fmod(float(c.x) * 1.7, 6.0)
	_vents.append({"cell": c, "phase": column_phase, "body": body, "particles": particles, "state": 0})


func _create_crane(data: Dictionary) -> void:
	var from: Vector3 = level.cell_to_world(data["from"])
	var to: Vector3 = level.cell_to_world(data["to"])
	var axis := (to - from).normalized()
	var side := Vector3(-axis.z, 0, axis.x)  # perpendicular al trayecto
	var root := Node3D.new()
	root.name = "Crane"
	add_child(root)
	var steel := Kit.mat(Color(0.75, 0.55, 0.12), 0.6)
	var dark := Kit.mat(Color(0.15, 0.15, 0.16), 0.5)
	var rail_y := 5.6
	var span := 7.0

	# Raíles fijos a ambos lados del trayecto.
	for s: float in [-1.0, 1.0]:
		var rail := Kit.box(root, Vector3(0.3, 0.3, 0.3), dark, (from + to) * 0.5 + side * s * span * 0.5 + Vector3.UP * rail_y)
		var rail_len := from.distance_to(to) + 4.0
		(rail.mesh as BoxMesh).size = Vector3(absf(axis.x) * rail_len + 0.3, 0.3, absf(axis.z) * rail_len + 0.3)

	# Puente móvil + carro + cable + carga de lingotes al rojo.
	var bridge := Node3D.new()
	root.add_child(bridge)
	var beam := Kit.box(bridge, Vector3(0.5, 0.45, 0.5), steel, Vector3.UP * (rail_y + 0.35))
	(beam.mesh as BoxMesh).size = Vector3(absf(side.x) * span + 0.5, 0.45, absf(side.z) * span + 0.5)
	Kit.box(bridge, Vector3(0.9, 0.5, 0.9), dark, Vector3.UP * (rail_y - 0.05))
	Kit.cylinder(bridge, 0.03, rail_y - 2.7, dark, Vector3.UP * ((rail_y + 2.7) * 0.5))
	var load := Node3D.new()
	load.position = Vector3.UP * 2.25
	bridge.add_child(load)
	Kit.box(load, Vector3(0.3, 0.2, 0.3), dark, Vector3.UP * 0.4)  # gancho
	var hot := Kit.mat(Color(1.0, 0.45, 0.1), 0.5, 0.0, 1.6)
	for i in 3:
		Kit.box(load, Vector3(1.4, 0.22, 0.42), hot, Vector3(0, -0.25 + i * 0.23, -0.45 + i * 0.45 - (0.45 if i == 2 else 0.0)))
	for part in bridge.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Bloqueador de visión que acompaña a la carga (no tiene colisión física con nadie).
	var blocker := StaticBody3D.new()
	blocker.collision_layer = LAYER_VISION_BLOCK
	blocker.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.6, 1.5, 1.6)
	cs.shape = shape
	blocker.add_child(cs)
	add_child(blocker)

	# Sombra en el suelo bajo la carga.
	var shadow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.35
	disc.bottom_radius = 1.35
	disc.height = 0.01
	shadow.mesh = disc
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.albedo_color = Color(0, 0, 0, 0.55)
	shadow.material_override = shadow_mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)

	_cranes.append({
		"from": from, "to": to, "t": 0.0, "dir": 1.0, "pause_timer": float(data.get("pause", 2.0)),
		"speed": float(data.get("speed", 1.5)), "pause": float(data.get("pause", 2.0)),
		"bridge": bridge, "load": load, "blocker": blocker, "shadow": shadow,
	})


func _create_lava_lights() -> void:
	# Un resplandor naranja cada pocas celdas de metal fundido.
	for z in level.height:
		for x in level.width:
			if level.cell_char(Vector2i(x, z)) != "L" or x % 4 != 0 or z % 3 != 0:
				continue
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.45, 0.1)
			light.light_energy = 2.0
			light.omni_range = 7.0
			light.position = level.cell_to_world(Vector2i(x, z)) + Vector3(0, 1.2, 0)
			add_child(light)
			_lava_lights.append(light)


# --- Actualización -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if game == null:
		return
	_time += delta
	_update_vents()
	_update_cranes(delta)
	_update_machines()
	_update_lava(delta)
	_check_player(delta)


func _update_vents() -> void:
	var pp: Vector3 = game.player.global_position
	for v in _vents:
		var state := _vent_state(v["phase"])
		if state == v["state"]:
			continue
		var prev: int = v["state"]
		v["state"] = state
		var particles: CPUParticles3D = v["particles"]
		var body: StaticBody3D = v["body"]
		particles.emitting = state != 0
		particles.initial_velocity_max = 1.5 if state == 1 else 5.0
		particles.initial_velocity_min = 0.8 if state == 1 else 3.5
		particles.scale_amount_max = 0.6 if state == 1 else 1.6
		body.collision_layer = LAYER_VISION_BLOCK if state == 2 else 0
		# Sonido solo para la primera celda de cada columna y si el jugador está cerca.
		var cell: Vector2i = v["cell"]
		var w: Vector3 = level.cell_to_world(cell)
		var dist := Vector2(pp.x - w.x, pp.z - w.z).length()
		if dist < 18.0 and level.cell_char(cell + Vector2i(0, -1)) != "V":
			if state == 2 and prev != 2:
				game.sfx.play("steam", -4.0 - dist * 1.2)
			elif state == 1:
				game.sfx.play("steam_warn", -6.0 - dist * 1.2)


func _update_cranes(delta: float) -> void:
	for cr in _cranes:
		var from: Vector3 = cr["from"]
		var to: Vector3 = cr["to"]
		var length := maxf(0.1, from.distance_to(to))
		if cr["pause_timer"] > 0.0:
			cr["pause_timer"] -= delta
		else:
			cr["t"] += cr["dir"] * cr["speed"] * delta / length
			if cr["t"] >= 1.0 or cr["t"] <= 0.0:
				cr["t"] = clampf(cr["t"], 0.0, 1.0)
				cr["dir"] = -cr["dir"]
				cr["pause_timer"] = cr["pause"]
				var lp: Vector3 = cr["load"].global_position
				var pp: Vector3 = game.player.global_position
				game.sfx.play("crane", -6.0 - pp.distance_to(lp) * 0.8)
		var pos := from.lerp(to, cr["t"])
		var bridge: Node3D = cr["bridge"]
		bridge.position = Vector3(pos.x, 0, pos.z)
		var load: Node3D = cr["load"]
		load.rotation.z = sin(_time * 1.3) * 0.05  # ligero balanceo
		var blocker: StaticBody3D = cr["blocker"]
		blocker.global_position = Vector3(pos.x, 1.85, pos.z)
		var shadow: MeshInstance3D = cr["shadow"]
		shadow.global_position = Vector3(pos.x, 0.07, pos.z)


func _update_machines() -> void:
	for i in level.machine_pistons.size():
		var piston: Node3D = level.machine_pistons[i]
		piston.position.y = LevelBuilder.MACHINE_HEIGHT * 0.5 + absf(sin(_time * 3.1 + i * 1.3)) * 0.5
	if _hum:
		var d := distance_to_machine(game.player.global_position)
		_hum.volume_db = clampf(-4.0 - d * 1.6, -60.0, -4.0)


func _update_lava(delta: float) -> void:
	var m: StandardMaterial3D = level.lava_material
	if m:
		m.uv1_offset += Vector3(0.012, 0.0, 0.007) * delta
	for i in _lava_lights.size():
		_lava_lights[i].light_energy = 1.8 + sin(_time * 4.0 + i * 2.1) * 0.25 + sin(_time * 9.7 + i) * 0.1


func _check_player(delta: float) -> void:
	var p = game.player
	if p == null or p.is_dead or game.game_over:
		return
	var pp: Vector3 = p.global_position
	# Metal fundido: letal.
	if level.is_lava(pp):
		if not _lava_dead:
			_lava_dead = true
			game.show_message("¡Has caído al metal fundido!", 4.0)
			p.take_damage(1000.0)
		return
	# Vapor: daño a golpes mientras estés dentro de un chorro activo.
	if is_vent_active(level.world_to_cell(pp)):
		_steam_tick -= delta
		if _steam_tick <= 0.0:
			_steam_tick = STEAM_TICK
			p.take_damage(LevelData.STEAM_DPS * STEAM_TICK)
			game.show_message("¡El vapor quema! Espera a que pare el chorro.", 1.2)
	else:
		_steam_tick = 0.0
