extends Node
## Estado de alerta global de la base y sistema de ruido.
##
##   NORMAL  -> patrullas habituales.
##   ALERT   -> alguien ha visto al jugador: todos los guardias le persiguen.
##             Si nadie le ve durante ALERT_LOSE_TIME segundos -> EVASION.
##   EVASION -> los guardias registran la zona del último avistamiento.
##             Si le vuelven a ver -> ALERT. Si se agota el tiempo -> NORMAL.

signal phase_changed(new_phase: int)

enum Phase { NORMAL, ALERT, EVASION }

const ALERT_LOSE_TIME := 6.0
const EVASION_TIME := 18.0

var game  # main.gd
var phase: int = Phase.NORMAL
var last_known := Vector3.ZERO
var lost_timer := 0.0
var evasion_timer := 0.0
var alert_count := 0


func raise_alert(pos: Vector3) -> void:
	last_known = pos
	lost_timer = 0.0
	if phase == Phase.ALERT:
		return
	phase = Phase.ALERT
	alert_count += 1
	for g in game.guards:
		g.on_alert()
	game.sfx.play("alert")
	phase_changed.emit(phase)


## Un enemigo ve al jugador: si ya hay alerta, refresca la posición conocida.
func report_sighting(pos: Vector3) -> void:
	if phase == Phase.ALERT:
		last_known = pos
		lost_timer = 0.0
	else:
		raise_alert(pos)


## Algo sospechoso (p. ej. un compañero inconsciente) inicia un registro sin alerta total.
func start_search(pos: Vector3) -> void:
	if phase == Phase.ALERT:
		return
	last_known = pos
	_start_evasion()


func make_noise(pos: Vector3, radius: float, show_ring := true) -> void:
	if show_ring:
		game.spawn_noise_ring(pos, radius)
	for g in game.guards:
		if g.global_position.distance_to(pos) <= radius:
			g.hear_noise(pos)


func _process(delta: float) -> void:
	match phase:
		Phase.ALERT:
			if _anyone_sees_player():
				lost_timer = 0.0
				last_known = game.player.global_position
			else:
				lost_timer += delta
				if lost_timer >= ALERT_LOSE_TIME:
					_start_evasion()
		Phase.EVASION:
			evasion_timer -= delta
			if evasion_timer <= 0.0:
				_end_alert()


func _anyone_sees_player() -> bool:
	for g in game.guards:
		if g.sees_player:
			return true
	for c in game.cameras:
		if c.sees_player:
			return true
	return false


func _start_evasion() -> void:
	phase = Phase.EVASION
	evasion_timer = EVASION_TIME
	for g in game.guards:
		g.on_evasion()
	game.sfx.play("evasion")
	phase_changed.emit(phase)


func _end_alert() -> void:
	phase = Phase.NORMAL
	for g in game.guards:
		g.on_alert_end()
	game.sfx.play("clear")
	phase_changed.emit(phase)
