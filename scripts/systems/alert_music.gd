extends Node
## Música de tensión del juego (assets/audio/music/Danger.wav).
##
## Suena en bucle mientras la fase global es ALERT (los guardias te han descubierto)
## y se desvanece al pasar a EVASION (te han perdido de vista) o a NORMAL. Si vuelven
## a descubrirte durante la evasión, arranca de nuevo. La crea main.gd y se conecta
## sola a `alert.phase_changed`; `silence()` la apaga del todo al terminar la partida
## o al iniciar el descenso del montacargas.

const AlertManager = preload("res://scripts/systems/alert_manager.gd")

const MUSIC_PATH := "res://assets/audio/music/Danger.wav"
const VOLUME_DB := -5.0
const SILENCE_DB := -40.0
const FADE_IN_TIME := 0.25
const FADE_OUT_TIME := 0.6

var game
var player: AudioStreamPlayer
var enabled := true
var _active := false
var _fade: Tween


func setup(g) -> void:
	game = g
	player = AudioStreamPlayer.new()
	player.name = "DangerPlayer"
	var stream: AudioStream = load(MUSIC_PATH)
	if stream is AudioStreamWAV:
		# Bucle sin cortes: la pista dura ~3:20 y una alerta larga puede superarla.
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
	elif stream == null:
		push_warning("No se encontró la música de alerta: %s" % MUSIC_PATH)
	player.stream = stream
	player.volume_db = SILENCE_DB
	add_child(player)
	player.finished.connect(_on_finished)
	game.alert.phase_changed.connect(_on_phase_changed)


func _exit_tree() -> void:
	# Al volver al menú o cerrar la partida: suelta el audio antes de liberar el nodo
	# para evitar avisos de instancias filtradas.
	_kill_fade()
	if player != null:
		player.stop()
		player.stream = null


func _on_phase_changed(new_phase: int) -> void:
	if not enabled:
		return
	if new_phase == AlertManager.Phase.ALERT:
		start()
	else:
		stop()


## Empieza (o reinicia) la música de alerta con un fundido de entrada breve.
func start() -> void:
	if not enabled or player == null or player.stream == null:
		return
	_active = true
	_kill_fade()
	player.stop()
	player.volume_db = SILENCE_DB
	player.play()
	_fade = create_tween()
	_fade.tween_property(player, "volume_db", VOLUME_DB, FADE_IN_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade.tween_callback(_on_fade_in_done)


## Detiene la música con un fundido de salida (o de golpe con `fade = false`).
func stop(fade := true) -> void:
	_active = false
	_kill_fade()
	if player == null or not player.playing:
		return
	if not fade:
		player.stop()
		player.volume_db = SILENCE_DB
		return
	_fade = create_tween()
	_fade.tween_property(player, "volume_db", SILENCE_DB, FADE_OUT_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade.tween_callback(_on_fade_out_done)


## Apaga la música y ya no vuelve a sonar aunque llegue otra alerta (fin de partida,
## descenso del montacargas).
func silence() -> void:
	enabled = false
	stop(false)


func _on_fade_in_done() -> void:
	_fade = null
	if _active and player != null and player.playing:
		player.volume_db = VOLUME_DB


func _on_fade_out_done() -> void:
	_fade = null
	if _active:
		return  # ha vuelto a sonar mientras se desvanecía
	if player != null:
		player.stop()
		player.volume_db = SILENCE_DB


## Respaldo por si el formato importado no respetara el bucle del stream.
func _on_finished() -> void:
	if _active and player != null:
		player.volume_db = VOLUME_DB
		player.play()


func _kill_fade() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null
