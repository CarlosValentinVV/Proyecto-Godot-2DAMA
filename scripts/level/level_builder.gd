extends Node3D
## Construye la geometría del nivel a partir de LevelData.MAP y ofrece
## utilidades de rejilla (conversión celda/mundo, pathfinding con AStarGrid2D,
## consultas de sombra / extracción, apertura de la puerta).
##
## Capas de física usadas en todo el proyecto:
##   capa 1 (valor 1) = mundo alto: muros, cajas altas, puerta -> bloquea visión siempre
##   capa 2 (valor 2) = cobertura baja: cajas bajas -> bloquea visión de objetivos bajos
##   capa 3 (valor 4) = jugador
##   capa 4 (valor 8) = guardias

const LevelData = preload("res://scripts/level/level_data.gd")

const LAYER_WORLD := 1
const LAYER_COVER := 2
const LOW_CRATE_HEIGHT := 1.0
const TALL_CRATE_HEIGHT := 2.2

var CELL: float = LevelData.CELL
var grid: Array = []
var width := 0
var height := 0
var astar := AStarGrid2D.new()

var player_spawn := Vector3.ZERO
var keycard_position := Vector3.ZERO
var door_cell := Vector2i(-1, -1)
var door_body: StaticBody3D
var door_material: StandardMaterial3D
var door_open := false

var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.randomize()
	grid = LevelData.MAP.duplicate()
	height = grid.size()
	width = String(grid[0]).length()
	_build_floor()
	_build_walls()
	_build_cells()
	_build_lights()
	_setup_astar()


# --- Utilidades de rejilla -------------------------------------------------

func cell_char(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return "#"
	return String(grid[c.y])[c.x]


func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL + CELL * 0.5, 0.0, c.y * CELL + CELL * 0.5)


func is_walkable(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return false
	return not astar.is_point_solid(c)


func is_shadow(p: Vector3) -> bool:
	return cell_char(world_to_cell(p)) == "s"


func is_exit(p: Vector3) -> bool:
	return cell_char(world_to_cell(p)) == "X"


func door_position() -> Vector3:
	return cell_to_world(door_cell)


## Celda que bloquea la visión y a la que te puedes pegar (muro, pila alta, puerta cerrada).
func is_tall_solid(c: Vector2i) -> bool:
	var ch := cell_char(c)
	return ch == "#" or ch == "C" or (ch == "D" and not door_open)


## Busca la esquina exterior del muro al que está pegado el jugador.
##   pos: posición del jugador; normal: normal del muro (eje X o Z, apunta hacia el jugador);
##   side: +1 / -1 = sentido a lo largo del muro (tangente = normal girada 90°).
## Devuelve la posición de la esquina (y = 0) si está a menos de max_dist metros,
## o null si el muro sigue, gira hacia el jugador (esquina interior) o algo bloquea el paso.
func find_wall_corner(pos: Vector3, normal: Vector3, side: float, max_dist: float) -> Variant:
	var pc := world_to_cell(pos)
	var nc := Vector2i(roundi(normal.x), roundi(normal.z))
	var tc := Vector2i(-nc.y, nc.x) * (1 if side >= 0.0 else -1)
	var wall := pc - nc
	if not is_tall_solid(wall):
		return null
	var max_k := int(ceil(max_dist / CELL)) + 1
	for k in max_k:
		if not is_tall_solid(wall + tc * (k + 1)):
			var wc := cell_to_world(wall + tc * k)
			var corner := wc + Vector3(nc.x, 0, nc.y) * CELL * 0.5 + Vector3(tc.x, 0, tc.y) * CELL * 0.5
			var along := (corner - pos).dot(Vector3(tc.x, 0, tc.y))
			return corner if along <= max_dist else null
		if not is_walkable(pc + tc * (k + 1)):
			return null  # el camino junto al muro se corta antes de la esquina
	return null


## Devuelve la celda transitable más cercana a `c` (búsqueda en anillos).
func nearest_walkable(c: Vector2i) -> Vector2i:
	if is_walkable(c):
		return c
	for r in range(1, 6):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dz)
				if is_walkable(n):
					return n
	return c


## Camino en coordenadas de mundo desde `from` hasta `to` usando A* sobre la rejilla.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	var a := nearest_walkable(world_to_cell(from))
	var b := nearest_walkable(world_to_cell(to))
	var ids: Array[Vector2i] = astar.get_id_path(a, b, true)
	for i in ids.size():
		if i == 0 and ids.size() > 1:
			continue  # la primera celda es donde ya estamos
		result.append(cell_to_world(ids[i]))
	# Si el destino exacto está en una celda libre, terminamos justo en él.
	if result.size() > 0 and world_to_cell(to) == b:
		result[result.size() - 1] = Vector3(to.x, 0.0, to.z)
	return result


## Punto aleatorio transitable cerca de `center` (para búsquedas de los guardias).
func random_walkable_near(center: Vector3, radius_cells: int) -> Vector3:
	var base := world_to_cell(center)
	for i in 20:
		var c := base + Vector2i(_rng.randi_range(-radius_cells, radius_cells), _rng.randi_range(-radius_cells, radius_cells))
		if is_walkable(c):
			return cell_to_world(c)
	return cell_to_world(nearest_walkable(base))


func open_door() -> void:
	if door_open or door_body == null:
		return
	door_open = true
	door_body.collision_layer = 0
	astar.set_point_solid(door_cell, false)
	door_material.albedo_color = Color(0.2, 0.7, 0.3)
	door_material.emission = Color(0.1, 0.8, 0.2)
	var tw := create_tween()
	tw.tween_property(door_body, "position:y", -LevelData.WALL_HEIGHT + 0.05, 1.2).set_trans(Tween.TRANS_SINE)


# --- Construcción ----------------------------------------------------------

func _mat(color: Color, roughness := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


func _add_box(pos: Vector3, size: Vector3, material: Material, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body


func _add_patch(c: Vector2i, color: Color, y: float) -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(CELL, CELL)
	mi.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = cell_to_world(c) + Vector3(0, y, 0)
	add_child(mi)


func _build_floor() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width * CELL, height * CELL)
	plane.subdivide_width = width
	plane.subdivide_depth = height
	mi.mesh = plane
	mi.material_override = _mat(Color(0.28, 0.3, 0.29))
	mi.position = Vector3(width * CELL * 0.5, 0, height * CELL * 0.5)
	add_child(mi)
	# Líneas de rejilla tenues para dar lectura de escala al suelo.
	for x in range(0, width + 1, 2):
		_add_line_strip(Vector3(x * CELL, 0.005, 0), Vector3(0.04, 0.0, height * CELL))
	for z in range(0, height + 1, 2):
		_add_line_strip(Vector3(0, 0.005, z * CELL), Vector3(width * CELL, 0.0, 0.04))


func _add_line_strip(origin: Vector3, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(max(size.x, 0.04), max(size.z, 0.04))
	mi.mesh = plane
	mi.material_override = _mat(Color(0.24, 0.26, 0.25))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = origin + Vector3(size.x * 0.5, 0, size.z * 0.5)
	add_child(mi)


## Agrupa muros contiguos de cada fila en una sola caja (menos nodos, mejor rendimiento).
func _build_walls() -> void:
	var wall_mat := _mat(Color(0.42, 0.45, 0.5))
	var h: float = LevelData.WALL_HEIGHT
	for z in height:
		var row: String = grid[z]
		var x := 0
		while x < width:
			if row[x] != "#":
				x += 1
				continue
			var start := x
			while x < width and row[x] == "#":
				x += 1
			var length := x - start
			var pos := Vector3((start + length * 0.5) * CELL, h * 0.5, z * CELL + CELL * 0.5)
			_add_box(pos, Vector3(length * CELL, h, CELL), wall_mat, LAYER_WORLD)


func _build_cells() -> void:
	var low_mat := _mat(Color(0.55, 0.42, 0.25))
	var tall_mat := _mat(Color(0.36, 0.3, 0.2))
	for z in height:
		var row: String = grid[z]
		for x in width:
			var c := Vector2i(x, z)
			var w := cell_to_world(c)
			match row[x]:
				"c":
					_add_box(w + Vector3(0, LOW_CRATE_HEIGHT * 0.5, 0), Vector3(1.7, LOW_CRATE_HEIGHT, 1.7), low_mat, LAYER_COVER)
				"C":
					_add_box(w + Vector3(0, TALL_CRATE_HEIGHT * 0.5, 0), Vector3(1.8, TALL_CRATE_HEIGHT, 1.8), tall_mat, LAYER_WORLD)
				"s":
					_add_patch(c, Color(0.0, 0.0, 0.03, 0.6), 0.02)
				"X":
					_add_patch(c, Color(0.1, 0.9, 0.3, 0.25), 0.02)
				"P":
					player_spawn = w
				"K":
					keycard_position = w
				"D":
					_build_door(c)
	_build_exit_label()


func _build_door(c: Vector2i) -> void:
	door_cell = c
	var h: float = LevelData.WALL_HEIGHT
	var passage_along_x := cell_char(c + Vector2i(-1, 0)) != "#"
	var size := Vector3(0.4, h, CELL) if passage_along_x else Vector3(CELL, h, 0.4)
	door_material = _mat(Color(0.7, 0.15, 0.1), 0.5)
	door_material.emission_enabled = true
	door_material.emission = Color(0.6, 0.05, 0.0)
	door_material.emission_energy_multiplier = 0.6
	door_body = _add_box(cell_to_world(c) + Vector3(0, h * 0.5, 0), size, door_material, LAYER_WORLD)


func _build_exit_label() -> void:
	var sum := Vector3.ZERO
	var n := 0
	for z in height:
		for x in width:
			if String(grid[z])[x] == "X":
				sum += cell_to_world(Vector2i(x, z))
				n += 1
	if n == 0:
		return
	var label := Label3D.new()
	label.text = "EXTRACCIÓN"
	label.font_size = 96
	label.pixel_size = 0.012
	label.modulate = Color(0.4, 1.0, 0.5, 0.9)
	label.rotation_degrees = Vector3(-90, 0, 0)
	label.position = sum / n + Vector3(0, 0.05, 0)
	add_child(label)


func _build_lights() -> void:
	var bulb_mat := _mat(Color(1.0, 0.9, 0.6))
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.85, 0.5)
	bulb_mat.emission_energy_multiplier = 2.0
	for c in LevelData.LIGHTS:
		var w := cell_to_world(c)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.85, 0.6)
		light.light_energy = 1.4
		light.omni_range = 9.0
		light.position = w + Vector3(0, 3.2, 0)
		add_child(light)
		var bulb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.18
		sphere.height = 0.36
		bulb.mesh = sphere
		bulb.material_override = bulb_mat
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bulb.position = light.position
		add_child(bulb)


func _setup_astar() -> void:
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2(CELL, CELL)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for z in height:
		var row: String = grid[z]
		for x in width:
			if row[x] in "#cCD":
				astar.set_point_solid(Vector2i(x, z), true)
