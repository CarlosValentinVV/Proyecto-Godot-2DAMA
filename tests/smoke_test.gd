extends SceneTree
## Test de humo sin ventana. Ejecutar desde la raíz del proyecto:
##   godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd
## Comprueba que la escena carga, que la neutralización funciona, que un guardia detecta
## al jugador si se planta delante de él, el apoyo en la pared (también en diagonal) y la
## pistola (dardo -> aturdido -> dormido, bala letal, munición). Sale con código 1 si falla.

var main
var frame := 0
var failures: Array[String] = []


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _check(cond: bool, what: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func _process(_delta: float) -> bool:
	frame += 1
	match frame:
		5:
			print("[smoke] Carga de la escena")
			_check(main.guards.size() == 7, "hay 7 guardias")
			_check(main.cameras.size() == 2, "hay 2 cámaras de seguridad")
			_check(main.keycard_node != null, "la tarjeta está en el nivel")
			_check(main.level.is_walkable(main.level.world_to_cell(main.player.global_position)), "el jugador aparece en suelo transitable")
			_check(main.level.find_path(main.player.global_position, main.level.keycard_position).size() > 0, "hay camino hasta la tarjeta")
			print("[smoke] Alto horno")
			var lv = main.level
			_check(lv.is_lava(lv.cell_to_world(Vector2i(12, 9))) and not lv.is_walkable(Vector2i(12, 9)), "el foso es metal fundido e intransitable para los guardias")
			_check(lv.is_catwalk(lv.cell_to_world(Vector2i(16, 11))) and lv.is_walkable(Vector2i(16, 11)), "las pasarelas cruzan el foso")
			_check(lv.elevator_cells.size() == 9 and lv.vent_cells.size() == 9 and lv.machine_cells.size() == 12, "montacargas, boquillas de vapor y máquinas construidos")
			_check(main.hazards.crane_positions().size() == 1, "hay una grúa")
			_check(main.hazards.noise_factor(lv.cell_to_world(Vector2i(16, 11))) > 1.0, "la pasarela hace los pasos más audibles")
			_check(main.hazards.noise_factor(lv.cell_to_world(Vector2i(29, 12))) < 1.0, "la maquinaria enmascara los pasos")
			print("[smoke] Modelos")
			_check(main.player._visual.style == 0 and main.player._visual.scarf_tails != null, "el jugador usa el modelo de agente")
			_check(main.guards[0]._visual.muzzle != null, "los guardias llevan fusil con boca de cañón")
			_check(main.guards[0]._visual.get_muzzle_position().y > 0.8, "el fusil está a la altura de las manos")
			print("[smoke] Posturas y pasos")
			var pl = main.player
			var g2 = main.guards[0]  # pasillo de vapor
			pl._set_stance(1)  # agachado
			pl.global_position = g2.global_position - g2.forward() * 2.0
			pl._footstep()
			_check(g2.state == 0, "un paso agachado no alerta a un guardia a 2 m")
			pl._set_stance(0)  # de pie
			var g3 = main.guards[2]  # pasarela
			pl.global_position = g3.global_position - g3.forward() * 2.5
			pl._footstep()
			_check(g3.state == 1, "un paso de pie hace que un guardia a 2.5 m investigue")
			pl._set_stance(2)  # tumbado
			_check(pl.is_prone and pl.get_target_point().y - pl.global_position.y < 0.3, "tumbado, el punto de visión baja a 0.25 m")
			_check(pl.get_step_noise_radius() == 0.0, "arrastrarse es silencioso")
			pl._set_stance(0)
			_check(not pl.is_prone and not pl.is_crouching, "se puede volver a ponerse de pie")
			print("[smoke] Esquinas")
			# Muro oeste de la nave (columna 8) visto desde la celda (9, 13): la abertura
			# de las filas 10-11 forma una esquina al norte; al sur hay una caja que corta el paso.
			var corner = main.level.find_wall_corner(Vector3(19, 0, 27), Vector3(1, 0, 0), -1.0, 3.5)
			_check(corner != null and corner.distance_to(Vector3(18, 0, 24)) < 0.01, "detecta la esquina norte del muro oeste de la nave")
			_check(main.level.find_wall_corner(Vector3(19, 0, 27), Vector3(1, 0, 0), 1.0, 3.5) == null, "no hay esquina al sur dentro del alcance")
			print("[smoke] Neutralización por la espalda")
			var g = main.guards[6]  # franja sur
			main.player.global_position = g.global_position - g.forward() * 1.2
			main.try_takedown()
			_check(g.state == 4, "el guardia queda inconsciente (KO)")
			print("[smoke] Detección frontal")
			var g0 = main.guards[4]  # sala de control
			main.player.global_position = g0.global_position + g0.forward() * 4.0
		240:
			_check(main.alert.phase == 1, "plantarse delante de un guardia provoca ALERTA")
			_check(main.alert.alert_count == 1, "se contabiliza una alerta")
			# A partir de aquí los guardias en alerta disparan: que el agente aguante el test.
			main.player.health = 99999.0
			print("[smoke] Apoyarse en la pared")
			main.player.global_position = Vector3(3, 0, 39)  # junto al muro oeste, zona de inicio
			Input.action_press("move_left")
		290:
			_check(main.player.is_wall_pressing, "empujar contra el muro apoya al agente en él")
			_check(main.player.wall_normal.is_equal_approx(Vector3(1, 0, 0)), "la normal del muro apunta hacia el agente")
			_check(main.camera.mode == 2, "la cámara pasa al modo pared")
			Input.action_release("move_left")
			print("[smoke] Primera persona")
			main.camera.set_first_person(true)
			_check(main.camera.is_first_person() and not main.player._visual.visible, "primera persona activa y modelo oculto")
			_check(main.player.get_eye_position().y > 1.5, "la cámara va a la altura de los ojos")
			main.camera.set_first_person(false)
			_check(not main.camera.is_first_person() and main.player._visual.visible, "se vuelve a la vista cenital")
			print("[smoke] Apoyarse en la pared empujando en diagonal")
			main.player._exit_wall_press()
			main.player.global_position = Vector3(3, 0, 35)  # muro oeste, celda (1, 17)
			Input.action_press("move_left")
			Input.action_press("move_up")
		350:
			_check(main.player.is_wall_pressing, "empujar en diagonal contra el muro también apoya al agente")
			_check(main.player.wall_normal.is_equal_approx(Vector3(1, 0, 0)), "en diagonal se elige el muro correcto")
			Input.action_release("move_left")
			Input.action_release("move_up")
			main.player._exit_wall_press()
			print("[smoke] Pistola: dardo tranquilizante")
			main.guards[3].global_position = Vector3(49, 0, 43)  # franja sur, celda (24, 21)
			main.player.global_position = Vector3(41, 0, 43)  # celda (20, 21), 8 m al oeste
		352:
			var pl = main.player
			var ga = main.guards[3]
			ga.rotation.y = PI * 0.5  # mira al oeste, hacia el agente (su derecha es -Z)
			print("[smoke] Zonas del cuerpo")
			var gp: Vector3 = ga.global_position
			_check(ga.body_part_at(gp + Vector3(-0.3, 1.6, 0)) == 0, "un impacto a 1.6 m es en la cabeza")
			_check(ga.body_part_at(gp + Vector3(-0.3, 1.2, 0)) == 1, "un impacto de frente a 1.2 m es en el torso")
			_check(ga.body_part_at(gp + Vector3(0, 1.2, -0.33)) == 2, "un impacto lateral a 1.2 m es en un brazo")
			_check(ga.body_part_at(gp + Vector3(-0.3, 0.5, 0)) == 3, "un impacto a 0.5 m es en una pierna")
			var delays: Array = ga.DART_SLEEP_DELAY
			_check(delays[0] < delays[1] and delays[1] < delays[2] and delays[2] < delays[3], "la cabeza duerme antes que el torso, el brazo y la pierna")
			var kos_before: int = main.kos
			var origin: Vector3 = pl.pistol._gun_origin()
			var chest: Vector3 = ga.global_position + Vector3(0, 1.15, 0)
			var result: int = pl.pistol.fire(origin, (chest - origin).normalized(), ga)
			_check(result == 1 and ga.state == 5, "un dardo en el torso deja al guardia aturdido (DROWSY)")
			_check(ga.last_hit_part == 1 and absf(ga.sleep_countdown() - 2.0) < 0.05, "en el torso tarda 2 s en dormirse")
			_check(main.kos == kos_before + 1, "el dardo cuenta como guardia neutralizado")
			_check(pl.pistol.ammo[0] == 5 and pl.pistol.shots_fired == 1, "se gasta un dardo")
		460:
			_check(main.guards[3].state == 5, "a los 1.8 s sigue aturdido")
		490:
			_check(main.guards[3].state == 4, "el guardia aturdido cae dormido (KO)")
			print("[smoke] Pistola: munición letal")
			main.guards[4].global_position = Vector3(49, 0, 43)
		492:
			var pl = main.player
			var gb = main.guards[4]
			pl.pistol.ammo_type = 1
			var origin: Vector3 = pl.pistol._gun_origin()
			var chest: Vector3 = gb.global_position + Vector3(0, 1.15, 0)
			var result: int = pl.pistol.fire(origin, (chest - origin).normalized(), gb)
			_check(result == 3 and gb.state == 6 and gb.is_down(), "una bala letal abate al guardia (DEAD)")
			_check(main.kills == 1 and pl.pistol.ammo[1] == 5, "se cuenta la baja y se gasta una bala")
			_check(gb.hit_by_shot(true, gb.global_position + Vector3(0, 1.2, 0)) == 0, "un guardia abatido no reacciona a más disparos")
			print("[smoke] Pistola: apuntar y recoger munición")
			pl.global_position = Vector3(3, 0, 19)  # caja de dardos del almacén, celda (1, 9)
			Input.action_press("aim")
		496:
			var pl = main.player
			_check(pl.pistol.aiming and pl.pistol.aim_mode == 2, "mantener F apunta con la pistola")
			_check(pl.pistol.ammo[0] == 9 and main.ammo_pickups.size() == 2, "recoger la caja suma 4 dardos")
			Input.action_release("aim")
		500:
			if failures.is_empty():
				print("[smoke] TODO CORRECTO")
				quit(0)
			else:
				print("[smoke] FALLOS: %d" % failures.size())
				quit(1)
	return false
