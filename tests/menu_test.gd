extends SceneTree
## Test headless del menú principal y del ciclo menú -> partida -> menú:
##   godot --headless --path . -s res://tests/menu_test.gd
## Comprueba que el menú es la escena principal, el filtro CRT, la música del menú
## (y su bucle), los botones y el panel de controles, el fundido a la partida y la
## vuelta con M. Usa tiempos reales (sin --fixed-fps) para el fundido y el audio.

var stage := 0
var stage_started_ms := 0
var failures: Array[String] = []
var menu


func _initialize() -> void:
	menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	stage_started_ms = Time.get_ticks_msec()


func _check(cond: bool, what: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func _next(new_stage: int) -> void:
	stage = new_stage
	stage_started_ms = Time.get_ticks_msec()


func _elapsed_ms() -> int:
	return Time.get_ticks_msec() - stage_started_ms


func _process(_delta: float) -> bool:
	match stage:
		0:
			if _elapsed_ms() < 150:
				return false
			print("[menu] Escena de inicio y música")
			_check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/menu.tscn",
				"la escena principal configurada es el menú")
			_check(menu.get_node_or_null("CrtFilter") != null, "el menú lleva el filtro CRT")
			_check(menu.music != null and menu.music.stream != null, "el reproductor de música tiene stream")
			_check(menu.music.stream is AudioStreamWAV and menu.music.stream.get_length() > 60.0,
				"la música del menú es Menu.wav (más de 60 s)")
			_check(menu.music.playing, "la música del menú suena al arrancar")
			var wav: AudioStreamWAV = menu.music.stream
			_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 0,
				"la música del menú está configurada en bucle")
			_check(menu._buttons.size() == 3, "hay 3 botones (Iniciar misión, Controles, Salir)")
			_check(menu._buttons[0].text == "INICIAR MISIÓN" and menu._buttons[1].text == "CONTROLES"
				and menu._buttons[2].text == "SALIR", "los botones son INICIAR MISIÓN / CONTROLES / SALIR")
			_check(menu._buttons[0].has_focus(), "el primer botón recibe el foco")
			print("[menu] Panel de controles")
			_check(not menu._controls_panel.visible, "el panel de controles empieza oculto")
			menu._buttons[1].pressed.emit()
			_check(menu._controls_panel.visible, "CONTROLES muestra el panel")
			var keys: Label = menu._controls_panel.find_child("ListaControles", true, false)
			_check(keys != null and keys.text == menu.Hud.CONTROLS_TEXT, "el panel reutiliza la lista de controles del HUD")
			var esc := InputEventAction.new()
			esc.action = "ui_cancel"
			esc.pressed = true
			menu._unhandled_input(esc)
			_check(not menu._controls_panel.visible, "Esc cierra el panel de controles")
			print("[menu] Iniciar misión")
			menu._buttons[0].pressed.emit()
			_check(menu._starting and menu._buttons[0].disabled, "pulsar INICIAR MISIÓN bloquea los botones y arranca el fundido")
			_next(1)
		1:
			if _elapsed_ms() < 100:
				return false
			_check(menu._fade.color.a > 0.0 and menu._fade.color.a < 1.0, "el fundido a negro avanza durante la transición")
			_next(2)
		2:
			# El fundido dura FADE_TIME (0.35 s) y luego cambia de escena.
			if _elapsed_ms() < 650:
				return false
			print("[menu] Partida en curso")
			var game = current_scene
			_check(game != null and game.scene_file_path == "res://scenes/main.tscn",
				"INICIAR MISIÓN cambia a scenes/main.tscn")
			_check(game != null and game.guards.size() == 7 and game.player != null, "la partida carga con jugador y guardias")
			_check(not paused, "la partida arranca sin el árbol en pausa")
			if game == null or game.hud == null:
				return _finish()
			_check(InputMap.has_action("menu"), "existe la acción menú (M) registrada por InputSetup")
			paused = true  # como si se pulsara M en pausa
			var ev := InputEventAction.new()
			ev.action = "menu"
			ev.pressed = true
			game.hud._unhandled_input(ev)
			_next(3)
		3:
			if _elapsed_ms() < 150:
				return false
			print("[menu] Vuelta al menú")
			_check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn",
				"la tecla M vuelve al menú principal")
			_check(not paused, "al volver al menú el árbol no queda en pausa")
			_check(current_scene != null and current_scene.music != null and current_scene.music.playing,
				"la música del menú vuelve a sonar")
			_check(current_scene != null and current_scene._buttons[0].has_focus(), "al volver, el foco está en INICIAR MISIÓN")
			# Cierre limpio: detener la música y dejar que el audio suelte la reproducción.
			if current_scene != null and current_scene.music != null:
				current_scene.music.stop()
			_next(4)
		4:
			if _elapsed_ms() < 250:
				return false
			return _finish()
	return false


func _finish() -> bool:
	print("[menu] %s (%d fallos)" % ["TODO OK" if failures.is_empty() else "HAY FALLOS", failures.size()])
	quit(0 if failures.is_empty() else 1)
	return true
