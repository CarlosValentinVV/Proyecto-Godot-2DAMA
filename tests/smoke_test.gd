extends SceneTree
## Test de humo sin ventana. Ejecutar desde la raíz del proyecto:
##   godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd
## Comprueba que la escena carga, que la neutralización funciona y que un
## guardia detecta al jugador si se planta delante de él. Sale con código 1 si falla.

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
			_check(main.guards.size() == 6, "hay 6 guardias")
			_check(main.cameras.size() == 2, "hay 2 cámaras de seguridad")
			_check(main.keycard_node != null, "la tarjeta está en el nivel")
			_check(main.level.is_walkable(main.level.world_to_cell(main.player.global_position)), "el jugador aparece en suelo transitable")
			_check(main.level.find_path(main.player.global_position, main.level.keycard_position).size() > 0, "hay camino hasta la tarjeta")
			print("[smoke] Modelos")
			_check(main.player._visual.style == 0 and main.player._visual.scarf_tails != null, "el jugador usa el modelo de agente")
			_check(main.guards[0]._visual.muzzle != null, "los guardias llevan fusil con boca de cañón")
			_check(main.guards[0]._visual.get_muzzle_position().y > 0.8, "el fusil está a la altura de las manos")
			print("[smoke] Posturas y pasos")
			var pl = main.player
			var g2 = main.guards[2]
			pl._set_stance(1)  # agachado
			pl.global_position = g2.global_position - g2.forward() * 2.0
			pl._footstep()
			_check(g2.state == 0, "un paso agachado no alerta a un guardia a 2 m")
			pl._set_stance(0)  # de pie
			var g3 = main.guards[3]
			pl.global_position = g3.global_position - g3.forward() * 2.5
			pl._footstep()
			_check(g3.state == 1, "un paso de pie hace que un guardia a 2.5 m investigue")
			pl._set_stance(2)  # tumbado
			_check(pl.is_prone and pl.get_target_point().y - pl.global_position.y < 0.3, "tumbado, el punto de visión baja a 0.25 m")
			_check(pl.get_step_noise_radius() == 0.0, "arrastrarse es silencioso")
			pl._set_stance(0)
			_check(not pl.is_prone and not pl.is_crouching, "se puede volver a ponerse de pie")
			print("[smoke] Esquinas")
			var corner = main.level.find_wall_corner(Vector3(27, 0, 21), Vector3(-1, 0, 0), 1.0, 3.5)
			_check(corner != null and corner.distance_to(Vector3(28, 0, 18)) < 0.01, "detecta la esquina norte del bloque central")
			_check(main.level.find_wall_corner(Vector3(27, 0, 21), Vector3(-1, 0, 0), -1.0, 3.5) == null, "no hay esquina al sur dentro del alcance")
			print("[smoke] Neutralización por la espalda")
			var g = main.guards[5]
			main.player.global_position = g.global_position - g.forward() * 1.2
			main.try_takedown()
			_check(g.state == 4, "el guardia queda inconsciente (KO)")
			print("[smoke] Detección frontal")
			var g0 = main.guards[0]
			main.player.global_position = g0.global_position + g0.forward() * 4.0
		240:
			_check(main.alert.phase == 1, "plantarse delante de un guardia provoca ALERTA")
			_check(main.alert.alert_count == 1, "se contabiliza una alerta")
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
		300:
			if failures.is_empty():
				print("[smoke] TODO CORRECTO")
				quit(0)
			else:
				print("[smoke] FALLOS: %d" % failures.size())
				quit(1)
	return false
