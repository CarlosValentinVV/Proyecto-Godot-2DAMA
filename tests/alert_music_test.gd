extends SceneTree
## Test headless de la música de alerta (Danger.wav):
##   godot --headless --path . -s res://tests/alert_music_test.gd
## Carga la partida, provoca ALERTA y comprueba que Danger.wav suena con fundido de
## entrada; al pasar a EVASIÓN se desvanece y se detiene; una nueva ALERTA la reinicia;
## silence() (fin de partida / montacargas) la apaga y ya no vuelve a sonar.
## Usa tiempos reales (sin --fixed-fps) para los fundidos y el audio.

var stage := 0
var stage_ms := 0
var failures: Array[String] = []
var main
var music


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	_stage_start()


func _stage_start() -> void:
	stage_ms = Time.get_ticks_msec()


func _elapsed() -> int:
	return Time.get_ticks_msec() - stage_ms


func _check(cond: bool, what: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func _process(_delta: float) -> bool:
	if is_instance_valid(main):
		music = main.alert_music
	match stage:
		0:
			if _elapsed() < 200:
				return false
			print("[alerta] Estado inicial")
			# Congela la IA para que la prueba en tiempo real sea determinista: si un guardia
			# vuelve a ver al agente durante la evasión, la alerta se reavivaría sola.
			for g in main.guards:
				g.set_physics_process(false)
			for cam in main.cameras:
				cam.set_physics_process(false)
			_check(music != null and music.player != null, "la partida crea el reproductor de música de alerta")
			_check(music.player.stream is AudioStreamWAV, "carga Danger.wav como AudioStreamWAV")
			_check(music.player.stream.get_length() > 180.0, "Danger.wav dura más de 3 minutos")
			var wav: AudioStreamWAV = music.player.stream
			_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 0,
				"la música de alerta está configurada en bucle")
			_check(main.alert.phase == 0 and not music.player.playing,
				"sin alerta la música de tensión no suena")
			main.alert.raise_alert(main.player.global_position)
			_check(main.alert.phase == 1, "raise_alert pasa la fase a ALERTA")
			_check(music.player.playing, "al descubrirte (ALERTA) arranca Danger.wav")
			_stage_start()
			stage = 1
		1:
			if _elapsed() < 120:
				return false
			print("[alerta] Fundido de entrada")
			_check(music.player.playing and music.player.volume_db > music.SILENCE_DB
				and music.player.volume_db <= music.VOLUME_DB + 0.01, "la música entra con un fundido breve")
			_stage_start()
			stage = 2
		2:
			if _elapsed() < 400:
				return false
			_check(music.player.playing and absf(music.player.volume_db - music.VOLUME_DB) < 0.05,
				"a los ~0.5 s suena al volumen de alerta")
			print("[alerta] Pasar a EVASIÓN")
			main.alert._start_evasion()
			_check(main.alert.phase == 2, "sin avistamiento la fase pasa a EVASIÓN")
			_stage_start()
			stage = 3
		3:
			if _elapsed() < 300:
				return false
			_check(music.player.playing and music.player.volume_db < music.VOLUME_DB - 0.2,
				"en EVASIÓN la música empieza a desvanecerse")
			_stage_start()
			stage = 4
		4:
			if _elapsed() < 500:
				return false
			# El fundido de salida dura 0.6 s contado desde EVASIÓN; se espera con margen.
			if music.player.playing and _elapsed() < 1800:
				return false
			_check(not music.player.playing and absf(music.player.volume_db - music.SILENCE_DB) < 0.05,
				"al terminar el fundido la música de alerta se detiene")
			print("[alerta] Volver a ser descubierto")
			main.alert.raise_alert(main.player.global_position)
			_check(main.alert.phase == 1 and music.player.playing,
				"si te vuelven a descubrir durante la evasión, Danger.wav arranca de nuevo")
			_stage_start()
			stage = 5
		5:
			if _elapsed() < 450:
				return false
			_check(absf(music.player.volume_db - music.VOLUME_DB) < 0.05,
				"la segunda alerta vuelve al volumen de alerta")
			print("[alerta] Fin de partida")
			music.silence()
			_check(not music.player.playing and not music.enabled,
				"silence() apaga la música (fin de partida / montacargas)")
			# Volver a ALERTA desde EVASIÓN: no debe encender la música tras silence().
			main.alert._start_evasion()
			main.alert.raise_alert(main.player.global_position)
			_check(main.alert.phase == 1 and not music.player.playing,
				"tras silence() una nueva alerta ya no enciende la música")
			_stage_start()
			stage = 6
		6:
			if _elapsed() < 250:
				return false
			if is_instance_valid(main):
				main.queue_free()
			_stage_start()
			stage = 7
		7:
			# Deja que el servidor de audio suelte las reproducciones antes de salir.
			if _elapsed() < 200:
				return false
			print("[alerta] %s (%d fallos)" % ["TODO OK" if failures.is_empty() else "HAY FALLOS", failures.size()])
			quit(0 if failures.is_empty() else 1)
			return true
	return false
