extends Node3D
## Construye la geometría del nivel a partir de LevelData.MAP y ofrece
## utilidades de rejilla (conversión celda/mundo, pathfinding con AStarGrid2D,
## consultas de sombra / foso / pasarela / montacargas, apertura de la puerta).
## Los elementos animados (vapor, grúa, pistones, metal fundido) los gestiona
## furnace_hazards.gd a partir de las listas que deja preparadas este script.
##
## Capas de física usadas en todo el proyecto:
##   capa 1 (valor 1)  = mundo alto: muros, cajas altas, tuberías, máquinas, puerta
##   capa 2 (valor 2)  = cobertura baja: cajas bajas -> bloquea visión de objetivos bajos
##   capa 3 (valor 4)  = jugador
##   capa 4 (valor 8)  = guardias
##   capa 5 (valor 16) = bloqueadores de visión sin colisión: vapor activo, carga de la grúa

const LevelData = preload("res://scripts/level/level_data.gd")

const LAYER_WORLD := 1
const LAYER_COVER := 2
const LAYER_VISION_BLOCK := 16
const LOW_CRATE_HEIGHT := 1.0
const TALL_CRATE_HEIGHT := 2.2
const MACHINE_HEIGHT := 2.6
const FLOOR_CHUNK := 6  # celdas por lado de cada trozo de suelo
const SOLID_CHARS := "#cCTMDL"  # celdas intransitables para el A* de los guardias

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

# Listas para furnace_hazards.gd y el radar.
var vent_cells: Array[Vector2i] = []
var machine_cells: Array[Vector2i] = []
var machine_pistons: Array[Node3D] = []
var elevator_cells: Array[Vector2i] = []
var elevator_root: Node3D
var lava_material: StandardMaterial3D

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


func is_lava(p: Vector3) -> bool:
	return cell_char(world_to_cell(p)) == "L"


func is_catwalk(p: Vector3) -> bool:
	return cell_char(world_to_cell(p)) == "="


func is_elevator(p: Vector3) -> bool:
	return cell_char(world_to_cell(p)) == "E"


func elevator_center() -> Vector3:
	var sum := Vector3.ZERO
	for c in elevator_cells:
		sum += cell_to_world(c)
	return sum / maxi(1, elevator_cells.size())


func door_position() -> Vector3:
	return cell_to_world(door_cell)


## Celda que bloquea la visión y a la que te puedes pegar (muro, pila alta, puerta cerrada).
func is_tall_solid(c: Vector2i) -> bool:
	var ch := cell_char(c)
	return ch == "#" or ch == "C" or ch == "T" or ch == "M" or (ch == "D" and not door_open)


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
	var body := _add_collider(pos, size, layer)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	body.add_child(mi)
	return body


## Cuerpo estático con colisión de caja y sin malla (la parte visual se añade aparte).
func _add_collider(pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body


## Pieza visual sin colisión (caja) colgada de `parent`.
func _deco_box(parent: Node3D, size: Vector3, material: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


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


## El suelo se divide en trozos de FLOOR_CHUNK x FLOOR_CHUNK celdas: el renderizador
## GL Compatibility limita las luces por malla y el nivel tiene muchas.
func _build_floor() -> void:
	var floor_mat := _mat(Color(0.32, 0.3, 0.28))
	for cz in range(0, height, FLOOR_CHUNK):
		for cx in range(0, width, FLOOR_CHUNK):
			var w := mini(FLOOR_CHUNK, width - cx)
			var h := mini(FLOOR_CHUNK, height - cz)
			var mi := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(w * CELL, h * CELL)
			mi.mesh = plane
			mi.material_override = floor_mat
			mi.position = Vector3((cx + w * 0.5) * CELL, 0, (cz + h * 0.5) * CELL)
			add_child(mi)


## Agrupa muros contiguos de cada fila en una sola caja (menos nodos, mejor rendimiento).
func _build_walls() -> void:
	var wall_mat := _mat(Color(0.46, 0.44, 0.4))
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
	_create_lava_material()
	elevator_root = Node3D.new()
	elevator_root.name = "Elevator"
	add_child(elevator_root)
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
				"T":
					_build_pipe(w)
				"M":
					_build_machine(c, w)
				"L":
					_build_lava(w)
				"=":
					_build_catwalk(w)
				"V":
					_build_vent(c, w)
				"E":
					_build_elevator_cell(c, w)
				"s":
					_add_patch(c, Color(0.0, 0.0, 0.03, 0.6), 0.02)
				"P":
					player_spawn = w
				"K":
					keycard_position = w
				"D":
					_build_door(c)
	_build_hazard_stripes()
	_build_elevator_label()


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


func _build_elevator_label() -> void:
	if elevator_cells.is_empty():
		return
	var label := Label3D.new()
	label.text = "MONTACARGAS"
	label.font_size = 96
	label.pixel_size = 0.009
	label.modulate = Color(1.0, 0.85, 0.3, 0.9)
	label.rotation_degrees = Vector3(-90, 0, 0)
	label.position = elevator_center() + Vector3(0, 0.14, 0)
	elevator_root.add_child(label)


# --- Elementos del alto horno ----------------------------------------------

## Metal fundido: ruido animado (furnace_hazards desplaza sus UV) en coordenadas de
## mundo para que las celdas no se vean repetidas.
func _create_lava_material() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.3, 0.02, 0.0))
	grad.set_color(1, Color(1.0, 0.9, 0.45))
	grad.add_point(0.55, Color(1.0, 0.35, 0.02))
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = grad
	lava_material = StandardMaterial3D.new()
	lava_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lava_material.albedo_texture = tex
	lava_material.uv1_triplanar = true
	lava_material.uv1_world_triplanar = true
	lava_material.uv1_scale = Vector3(0.12, 0.12, 0.12)


func _build_lava(w: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(CELL, CELL)
	mi.mesh = plane
	mi.material_override = lava_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = w + Vector3(0, 0.03, 0)
	add_child(mi)


## Pasarela de rejilla metálica sobre el foso (transitable, sin barandillas).
func _build_catwalk(w: Vector3) -> void:
	var root := Node3D.new()
	root.position = w
	add_child(root)
	_deco_box(root, Vector3(CELL, 0.08, CELL), _mat(Color(0.22, 0.23, 0.25), 0.5), Vector3(0, 0.06, 0))
	var bar := _mat(Color(0.14, 0.14, 0.15), 0.5)
	for i in 4:
		_deco_box(root, Vector3(CELL, 0.03, 0.06), bar, Vector3(0, 0.11, -0.75 + i * 0.5))


## Columna de tuberías: colisión de caja y aspecto de tubos verticales con abrazaderas.
func _build_pipe(w: Vector3) -> void:
	var h := 3.4
	var body := _add_collider(w + Vector3(0, h * 0.5, 0), Vector3(1.6, h, 1.6), LAYER_WORLD)
	var pipe_mat := _mat(Color(0.45, 0.3, 0.2), 0.6)
	var band_mat := _mat(Color(0.2, 0.2, 0.2), 0.5)
	for offset: Vector3 in [Vector3(-0.35, 0, -0.3), Vector3(0.38, 0, 0.1), Vector3(-0.1, 0, 0.45)]:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.3
		cyl.bottom_radius = 0.3
		cyl.height = h
		mi.mesh = cyl
		mi.material_override = pipe_mat
		mi.position = offset
		body.add_child(mi)
		for k in 3:
			var band := MeshInstance3D.new()
			var ring := CylinderMesh.new()
			ring.top_radius = 0.34
			ring.bottom_radius = 0.34
			ring.height = 0.1
			band.mesh = ring
			band.material_override = band_mat
			band.position = offset + Vector3(0, -1.2 + k * 1.2, 0)
			body.add_child(band)


## Máquina: bloque de acero con un pistón que sube y baja (lo anima furnace_hazards)
## y una baliza de aviso.
func _build_machine(c: Vector2i, w: Vector3) -> void:
	machine_cells.append(c)
	var body := _add_box(w + Vector3(0, MACHINE_HEIGHT * 0.5, 0), Vector3(1.9, MACHINE_HEIGHT, 1.9), _mat(Color(0.25, 0.27, 0.3), 0.5), LAYER_WORLD)
	_deco_box(body, Vector3(1.95, 0.15, 1.95), _mat(Color(0.9, 0.7, 0.1), 0.6), Vector3(0, -MACHINE_HEIGHT * 0.5 + 0.3, 0))
	var piston := Node3D.new()
	piston.position = Vector3(0, MACHINE_HEIGHT * 0.5, 0)
	body.add_child(piston)
	var rod := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = 0.8
	rod.mesh = cyl
	rod.material_override = _mat(Color(0.7, 0.72, 0.75), 0.3)
	rod.position.y = 0.4
	piston.add_child(rod)
	machine_pistons.append(piston)
	var beacon := _mat(Color(1.0, 0.3, 0.05), 0.4)
	beacon.emission_enabled = true
	beacon.emission = Color(1.0, 0.3, 0.05)
	beacon.emission_energy_multiplier = 2.0
	_deco_box(body, Vector3(0.18, 0.18, 0.18), beacon, Vector3(0.7, MACHINE_HEIGHT * 0.5 + 0.1, 0.7))


## Boquilla de vapor en el suelo (el chorro lo crea furnace_hazards).
func _build_vent(c: Vector2i, w: Vector3) -> void:
	vent_cells.append(c)
	var root := Node3D.new()
	root.position = w
	add_child(root)
	_deco_box(root, Vector3(1.4, 0.06, 1.4), _mat(Color(0.12, 0.12, 0.13), 0.6), Vector3(0, 0.03, 0))
	var slit := _mat(Color(0.6, 0.6, 0.6), 0.4)
	for i in 4:
		_deco_box(root, Vector3(1.1, 0.07, 0.08), slit, Vector3(0, 0.035, -0.45 + i * 0.3))


func _build_elevator_cell(c: Vector2i, w: Vector3) -> void:
	elevator_cells.append(c)
	var plate := Node3D.new()
	plate.position = w
	elevator_root.add_child(plate)
	_deco_box(plate, Vector3(CELL, 0.12, CELL), _mat(Color(0.45, 0.45, 0.42), 0.5), Vector3(0, 0.06, 0))
	var stripe := _mat(Color(0.95, 0.75, 0.1), 0.6)
	_deco_box(plate, Vector3(CELL * 0.9, 0.13, 0.12), stripe, Vector3(0, 0.07, 0))


## Bandas amarillas en los bordes que dan al foso: dejan claro dónde está el peligro.
func _build_hazard_stripes() -> void:
	var stripe := _mat(Color(0.95, 0.75, 0.1), 0.6)
	for z in height:
		for x in width:
			var c := Vector2i(x, z)
			var ch := cell_char(c)
			if ch == "L" or ch == "#":
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if cell_char(c + d) != "L":
					continue
				var edge := cell_to_world(c) + Vector3(d.x, 0, d.y) * (CELL * 0.5 - 0.08)
				var size := Vector3(0.12, 0.04, CELL) if d.x != 0 else Vector3(CELL, 0.04, 0.12)
				_deco_box(self, size, stripe, edge + Vector3(0, 0.13 if ch == "=" else 0.03, 0))


func _build_lights() -> void:
	var bulb_mat := _mat(Color(1.0, 0.9, 0.6))
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.85, 0.5)
	bulb_mat.emission_energy_multiplier = 2.0
	for c in LevelData.LIGHTS:
		var w := cell_to_world(c)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.85, 0.6)
		light.light_energy = 3.2
		light.omni_range = 11.0
		light.shadow_enabled = true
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
			if row[x] in SOLID_CHARS:
				astar.set_point_solid(Vector2i(x, z), true)
