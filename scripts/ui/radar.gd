extends Control
## Radar en la esquina superior izquierda: muestra el entorno cercano, los
## guardias, sus conos de visión y las cámaras. Durante la alerta y la evasión
## queda inutilizado por interferencias (el jugador pierde esta ayuda).

const VIEW_RADIUS := 24.0  # metros visibles desde el centro

var game


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _to_radar(world: Vector3, center_world: Vector3, s: float) -> Vector2:
	return Vector2(world.x - center_world.x, world.z - center_world.z) * s + size * 0.5


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.12, 0.08, 0.85))
	if game == null or game.player == null:
		return

	if game.alert.phase != 0:
		for i in 45:
			var y := randf() * size.y
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.4, 0.7, 0.5, randf() * 0.5), 1.0)
		var txt := "INTERFERENCIA"
		draw_string(font, Vector2(0, size.y * 0.5), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color(1, 0.3, 0.3))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 1.0, 0.6, 0.8), false, 2.0)
		return

	var lv = game.level
	var s: float = size.x / (VIEW_RADIUS * 2.0)
	var pp: Vector3 = game.player.global_position
	var cell: float = lv.CELL
	var cmin: Vector2i = lv.world_to_cell(pp - Vector3(VIEW_RADIUS, 0, VIEW_RADIUS))
	var cmax: Vector2i = lv.world_to_cell(pp + Vector3(VIEW_RADIUS, 0, VIEW_RADIUS))
	for z in range(maxi(0, cmin.y), mini(lv.height, cmax.y + 1)):
		var row: String = lv.grid[z]
		for x in range(maxi(0, cmin.x), mini(lv.width, cmax.x + 1)):
			var ch := row[x]
			var col := Color(0, 0, 0, 0)
			match ch:
				"#", "C", "T":
					col = Color(0.35, 0.85, 0.55, 0.9)
				"M":
					col = Color(0.6, 0.6, 0.95, 0.9)
				"c":
					col = Color(0.25, 0.6, 0.4, 0.6)
				"D":
					col = Color(0.3, 1.0, 0.4) if lv.door_open else Color(1.0, 0.3, 0.2)
				"L":
					col = Color(1.0, 0.4, 0.05, 0.75)
				"=":
					col = Color(0.5, 0.6, 0.65, 0.5)
				"V":
					col = Color(1, 1, 1, 0.85) if game.hazards.is_vent_active(Vector2i(x, z)) else Color(0.7, 0.75, 0.8, 0.25)
				"E":
					col = Color(1.0, 0.85, 0.2, 0.45)
			if col.a > 0.0:
				var top_left := _to_radar(Vector3(x * cell, 0, z * cell), pp, s)
				draw_rect(Rect2(top_left, Vector2(cell, cell) * s), col)

	# Conos de visión
	for e in game.guards + game.cameras:
		var pts: PackedVector3Array = e.cone.points
		var col := Color(0.9, 0.9, 0.3, 0.3) if e.detection > 0.05 else Color(0.5, 0.9, 1.0, 0.25)
		for i in range(1, pts.size() - 1):
			var tri := PackedVector2Array([_to_radar(pts[0], pp, s), _to_radar(pts[i], pp, s), _to_radar(pts[i + 1], pp, s)])
			draw_primitive(tri, PackedColorArray([col, col, col]), PackedVector2Array())

	# Tarjeta (si sigue en el suelo)
	if game.keycard_node != null:
		draw_circle(_to_radar(game.keycard_node.global_position, pp, s), 4.0, Color(1.0, 0.9, 0.2))
	# Cajas de munición
	for entry in game.ammo_pickups:
		var node: Node3D = entry["node"]
		var acol: Color = game.AMMO_COLORS[entry["type"]]
		draw_rect(Rect2(_to_radar(node.global_position, pp, s) - Vector2(2.5, 2.5), Vector2(5, 5)), acol)

	# Guardias y cámaras (gris: inconsciente o dormido; oscuro: abatido)
	for g in game.guards:
		var gp := _to_radar(g.global_position, pp, s)
		var gcol := Color(1.0, 0.25, 0.2)
		if g.is_dead():
			gcol = Color(0.25, 0.25, 0.3)
		elif g.is_down():
			gcol = Color(0.5, 0.5, 0.6)
		draw_circle(gp, 4.0, gcol)
	for c in game.cameras:
		draw_rect(Rect2(_to_radar(c.global_position, pp, s) - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.5, 0.2))
	# Carga de la grúa (cobertura móvil)
	for lp: Vector3 in game.hazards.crane_positions():
		draw_rect(Rect2(_to_radar(lp, pp, s) - Vector2(5, 5), Vector2(10, 10)), Color(1.0, 0.6, 0.2, 0.8), false, 2.0)

	# Jugador: triángulo orientado
	var yaw: float = game.player.rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(-fwd.y, fwd.x)
	var c0 := size * 0.5
	var tri_p := PackedVector2Array([c0 + fwd * 8.0, c0 - fwd * 5.0 + right * 5.0, c0 - fwd * 5.0 - right * 5.0])
	draw_colored_polygon(tri_p, Color.WHITE)

	draw_string(font, Vector2(6, 16), "RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.4, 1.0, 0.6))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 1.0, 0.6, 0.8), false, 2.0)
