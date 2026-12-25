extends Control
## Retrato animado del agente ("flipbook") para el HUD.
##
## La hoja `grulla_flipbook.jpg` es una rejilla de 4x3 fotogramas (2304x1728 px de
## origen, paso 576 px). Cada fotograma útil mide 538x538 px y empieza en (18, 18)
## dentro de su celda: se recorta el marco oscuro que trae la propia hoja.
## Índices (fila * 4 + columna):
##   0 boca cerrada   1 boca entornada  2 boca abierta   3 boca "o"
##   4 boca muy abierta (grito)         5 boca entreabierta  6 ojos cerrados
##   7 dientes (gesto tenso)            8 dientes (mueca)    9 boca "o" tensa
##  10 neutro         11 neutro
##
## El estado se elige solo según la partida (alerta, evasión, daño, apuntado,
## mensajes de radio, disparos/neutralizaciones/rodadas, vida baja) y cada estado tiene su
## propia secuencia de fotogramas y tiempos. `say()` lo pone a "hablar" cuando el
## HUD muestra un mensaje; `preview_state` fuerza un estado para pruebas/capturas.

const SHEET_PATH := "res://assets/ui/grulla_flipbook.jpg"
const COLS := 4
const ROWS := 3
const FRAME_COUNT := COLS * ROWS
# Geometría de la hoja original (px). El recorte se escala si el import la reduce.
const SHEET_WIDTH := 2304.0
const SHEET_HEIGHT := 1728.0
const CELL_PITCH := 576.0
const FRAME_MARGIN := 18.0
const FRAME_SIZE := 538.0

const WOUNDED_HEALTH := 35.0
const HURT_TIME := 0.85
const EFFORT_SHOT_TIME := 0.34
const EFFORT_TAKEDOWN_TIME := 0.45
const EFFORT_ROLL_TIME := 0.3

# Secuencias [fotograma, segundos que permanece]. Se recorren en bucle.
const SEQUENCES := {
	"calm": [[10, 1.9], [11, 1.5], [10, 1.2], [0, 1.5], [11, 1.8], [6, 0.12], [10, 0.2],
		[11, 1.4], [10, 1.0], [0, 1.1], [6, 0.12], [10, 0.55]],
	"talk": [[2, 0.1], [0, 0.07], [1, 0.08], [8, 0.1], [2, 0.16], [3, 0.11], [1, 0.07],
		[5, 0.1], [2, 0.1], [8, 0.09], [1, 0.07], [9, 0.12], [2, 0.2], [0, 0.08],
		[7, 0.09], [1, 0.08]],
	"aim": [[10, 0.42], [2, 0.24], [11, 0.42], [2, 0.24], [10, 0.3], [5, 0.26]],
	"wounded": [[5, 0.36], [10, 0.3], [1, 0.24], [11, 0.34], [9, 0.26], [10, 0.5],
		[5, 0.28], [6, 0.14]],
	"evasion": [[10, 0.34], [5, 0.22], [9, 0.24], [10, 0.3], [1, 0.2], [11, 0.32],
		[5, 0.22], [10, 0.26], [7, 0.16], [10, 0.3]],
	"alert": [[4, 0.12], [2, 0.09], [7, 0.11], [8, 0.1], [4, 0.13], [5, 0.09],
		[7, 0.11], [9, 0.1], [4, 0.11], [2, 0.08], [8, 0.12], [7, 0.1]],
	"hurt": [[8, 0.09], [6, 0.1], [7, 0.09], [4, 0.1], [8, 0.09], [6, 0.1], [7, 0.09], [5, 0.1]],
	"effort": [[8, 0.07], [4, 0.08], [7, 0.07], [2, 0.09], [8, 0.07], [4, 0.08], [10, 0.09]],
}

# Etiqueta del pie del retrato y color de acento de cada estado.
const STATE_INFO := {
	"calm": ["EN CALMA", Color(0.42, 1.0, 0.66)],
	"talk": ["RADIO", Color(0.56, 0.95, 0.8)],
	"aim": ["APUNTANDO", Color(0.5, 0.95, 0.72)],
	"wounded": ["HERIDO", Color(1.0, 0.78, 0.32)],
	"evasion": ["EVASIÓN", Color(1.0, 0.78, 0.3)],
	"effort": ["¡ACCIÓN!", Color(1.0, 0.8, 0.45)],
	"alert": ["¡ALERTA!", Color(1.0, 0.34, 0.27)],
	"hurt": ["¡IMPACTO!", Color(1.0, 0.3, 0.22)],
}

# Tinte que se multiplica sobre la imagen (además de las capas de color).
const STATE_TINT := {
	"calm": Color(1.0, 1.0, 1.0),
	"talk": Color(0.97, 1.0, 0.98),
	"aim": Color(1.0, 0.98, 0.94),
	"wounded": Color(1.0, 0.9, 0.86),
	"evasion": Color(1.0, 0.95, 0.82),
	"effort": Color(1.0, 0.93, 0.88),
	"alert": Color(1.0, 0.87, 0.83),
	"hurt": Color(1.0, 0.72, 0.68),
}

const PANEL_SIZE := Vector2(220, 256)
const IMAGE_RECT := Rect2(10, 28, 200, 200)

var game  # main.gd (sin tipo: se accede a game.alert, game.player...)
var sheet: Texture2D
var state := "calm"
var current_frame := 0
## Solo para pruebas y capturas: si no está vacío, fuerza este estado.
var preview_state := ""

# Temporizadores de los estados puntuales (los consume _pick_state).
var talk_timer := 0.0
var effort_timer := 0.0
var hurt_timer := 0.0

var _seq_index := 0
var _seq_timer := 0.0
var _t := 0.0
var _accent: Color = Color(0.42, 1.0, 0.66)
var _flash := 0.0
var _prev_health := -1.0
var _prev_shots := -1
var _prev_kos := -1
var _prev_phase := 0
var _prev_rolling := false


func _ready() -> void:
	size = PANEL_SIZE
	custom_minimum_size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sheet = load(SHEET_PATH) as Texture2D
	if sheet == null:
		push_warning("Retrato: no se ha podido cargar %s" % SHEET_PATH)
	_enter_state("calm")


## Pone al agente a "hablar" durante `duration` segundos (lo llama el HUD al mostrar
## un mensaje). Si ya estaba hablando, alarga la locución.
func say(duration := 2.0) -> void:
	talk_timer = maxf(talk_timer, duration)


## Gesto breve de esfuerzo (disparo, neutralización).
func shout(duration := EFFORT_SHOT_TIME) -> void:
	effort_timer = maxf(effort_timer, duration)


func _process(delta: float) -> void:
	_t += delta
	talk_timer = maxf(0.0, talk_timer - delta)
	effort_timer = maxf(0.0, effort_timer - delta)
	hurt_timer = maxf(0.0, hurt_timer - delta)
	_flash = maxf(0.0, _flash - delta * 3.5)
	_watch_game()

	var wanted: String = _pick_state()
	if wanted != state:
		_enter_state(wanted)
	else:
		_seq_timer -= delta
		var seq: Array = SEQUENCES[state]
		while _seq_timer <= 0.0:
			_seq_index = (_seq_index + 1) % seq.size()
			current_frame = int(seq[_seq_index][0])
			_seq_timer += float(seq[_seq_index][1])

	var target_accent: Color = STATE_INFO[state][1]
	if state == "alert":
		target_accent = target_accent.lerp(Color(1.0, 0.55, 0.4), 0.25 + 0.25 * sin(_t * 7.5))
	_accent = _accent.lerp(target_accent, clampf(delta * 9.0, 0.0, 1.0))
	queue_redraw()


## Lee los eventos de la partida que no llegan por método: salud (golpes), disparos,
## neutralizaciones y cambios de fase de alerta.
func _watch_game() -> void:
	if game == null or game.player == null:
		return
	var p = game.player
	var health: float = p.health
	if _prev_health >= 0.0 and health < _prev_health - 0.5 and not p.is_dead:
		hurt_timer = HURT_TIME
		_flash = 1.0
	_prev_health = health
	if p.pistol != null:
		var shots: int = p.pistol.shots_fired
		if _prev_shots >= 0 and shots > _prev_shots:
			shout(EFFORT_SHOT_TIME)
		_prev_shots = shots
	var kos: int = game.kos + game.kills
	if _prev_kos >= 0 and kos > _prev_kos:
		shout(EFFORT_TAKEDOWN_TIME)
	_prev_kos = kos
	var phase: int = game.alert.phase
	if phase != _prev_phase:
		if phase == 1:
			_flash = 1.0
		_prev_phase = phase
	# Rodada: gesto breve de esfuerzo al arrancar la voltereta (el probe de pruebas usa
	# un diccionario sin esta clave, así que se compara con true en vez de convertir).
	var rolling: bool = p.get("is_rolling") == true
	if rolling and not _prev_rolling:
		shout(EFFORT_ROLL_TIME)
	_prev_rolling = rolling


## Estado que corresponde ahora mismo, de mayor a menor prioridad.
func _pick_state() -> String:
	if preview_state != "":
		return preview_state
	if game == null or game.player == null:
		return "calm"
	if hurt_timer > 0.0:
		return "hurt"
	var phase: int = game.alert.phase
	if phase == 1:
		return "alert"
	if effort_timer > 0.0:
		return "effort"
	if phase == 2:
		return "evasion"
	var pistol = game.player.pistol
	if pistol != null and pistol.aiming:
		return "aim"
	if talk_timer > 0.0:
		return "talk"
	if game.player.health < WOUNDED_HEALTH:
		return "wounded"
	return "calm"


func _enter_state(state_name: String) -> void:
	state = state_name
	_seq_index = 0
	var seq: Array = SEQUENCES[state_name]
	current_frame = int(seq[0][0])
	_seq_timer = float(seq[0][1])


# --- Dibujo ----------------------------------------------------------------

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var accent: Color = _accent

	# Temblor del panel: sacudida fuerte al recibir un golpe, temblor intermitente en alerta.
	var shake := Vector2.ZERO
	if state == "hurt":
		shake = Vector2(sin(_t * 91.0), cos(_t * 73.0)) * 2.2 * clampf(hurt_timer / HURT_TIME, 0.0, 1.0)
	elif state == "alert" and fmod(_t, 0.5) < 0.22:
		shake = Vector2(sin(_t * 83.0), cos(_t * 67.0)) * 0.9
	draw_set_transform(shake, 0.0, Vector2.ONE)

	# Panel, borde y esquinas.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.045, 0.035, 0.88))
	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), Color(accent, 0.5), false, 1.0)
	_draw_corner(Vector2(0.5, 0.5), 1.0, 1.0, accent)
	_draw_corner(Vector2(size.x - 0.5, 0.5), -1.0, 1.0, accent)
	_draw_corner(Vector2(0.5, size.y - 0.5), 1.0, -1.0, accent)
	_draw_corner(Vector2(size.x - 0.5, size.y - 0.5), -1.0, -1.0, accent)

	# Cabecera.
	draw_string(font, Vector2(12, 18), "GRULLA", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.86, 0.97, 0.9))
	draw_string(font, Vector2(116, 17), "COM // 01", HORIZONTAL_ALIGNMENT_RIGHT, 92, 10, Color(accent, 0.9))
	draw_line(Vector2(10, 25), Vector2(size.x - 10, 25), Color(accent, 0.35), 1.0)

	# Fotograma actual de la hoja.
	draw_rect(IMAGE_RECT.grow(1.0), Color(accent, 0.55), false, 1.0)
	if sheet != null:
		var tint: Color = STATE_TINT[state]
		if state == "alert":
			tint = tint.lerp(Color(1.0, 1.0, 0.95), 0.1 + 0.1 * sin(_t * 7.5))
		draw_texture_rect_region(sheet, IMAGE_RECT, _frame_region(current_frame), tint)
	else:
		draw_rect(IMAGE_RECT, Color(0.05, 0.1, 0.08))
		draw_string(font, Vector2(IMAGE_RECT.position.x, 134), "SIN SEÑAL", HORIZONTAL_ALIGNMENT_CENTER, IMAGE_RECT.size.x, 16, Color(1.0, 0.5, 0.4))

	# Capas de color por estado (sobre la imagen, dentro del marco).
	if state == "alert":
		var pulse: float = 0.5 + 0.5 * sin(_t * 7.5)
		draw_rect(IMAGE_RECT, Color(1.0, 0.14, 0.08, 0.06 + 0.12 * pulse))
	elif state == "hurt":
		draw_rect(IMAGE_RECT, Color(1.0, 0.12, 0.06, 0.08 + 0.28 * clampf(hurt_timer / HURT_TIME, 0.0, 1.0)))
	elif state == "evasion":
		draw_rect(IMAGE_RECT, Color(1.0, 0.75, 0.2, 0.09))
	elif state == "effort":
		draw_rect(IMAGE_RECT, Color(1.0, 0.85, 0.5, 0.07))
	if _flash > 0.001:
		draw_rect(IMAGE_RECT, Color(1.0, 0.32, 0.22, 0.42 * _flash))

	# Línea de barrido tenue (el filtro CRT global ya añade líneas de escaneo).
	var scan_y: float = IMAGE_RECT.position.y + fposmod(_t * 52.0, IMAGE_RECT.size.y)
	draw_line(Vector2(IMAGE_RECT.position.x, scan_y), Vector2(IMAGE_RECT.end.x, scan_y), Color(0.75, 1.0, 0.85, 0.08), 1.0)

	# Pie: indicador, etiqueta del estado y barras de señal.
	var info: Array = STATE_INFO[state]
	var blink: float = 0.55 + 0.45 * sin(_t * 7.5) if state == "alert" or state == "hurt" else 0.95
	draw_rect(Rect2(11, 238, 6, 6), Color(accent, blink))
	draw_string(font, Vector2(23, 246), String(info[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, accent.lightened(0.28))
	var lit: int = int(_t * 5.0) % 4
	for i in 4:
		var bar_h: float = 4.0 + i * 2.4
		var bar_a: float = 0.95 if state == "calm" or state == "talk" or i <= lit else 0.3
		draw_rect(Rect2(180 + i * 7, 247 - bar_h, 4, bar_h), Color(accent, bar_a))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_corner(p: Vector2, dx: float, dy: float, col: Color) -> void:
	draw_line(p, p + Vector2(12.0 * dx, 0), col, 2.5)
	draw_line(p, p + Vector2(0, 12.0 * dy), col, 2.5)


## Región de la hoja (en píxeles de la textura importada) para un fotograma.
func _frame_region(frame: int) -> Rect2:
	@warning_ignore("integer_division")
	var row: int = frame / COLS
	var col: int = frame % COLS
	var sx: float = float(sheet.get_width()) / SHEET_WIDTH
	var sy: float = float(sheet.get_height()) / SHEET_HEIGHT
	return Rect2(
		(FRAME_MARGIN + col * CELL_PITCH) * sx,
		(FRAME_MARGIN + row * CELL_PITCH) * sy,
		FRAME_SIZE * sx,
		FRAME_SIZE * sy)
