extends Control
## Menú principal estilo terminal industrial: título, chispas del metal fundido de
## fondo, música en bucle (assets/audio/music/Menu.wav), filtro CRT, panel de
## controles y botones Jugar / Controles / Salir.
##
## Es la escena de inicio (project.godot -> scenes/menu.tscn). "Iniciar misión"
## funde a negro y cambia a scenes/main.tscn. El HUD permite volver con la tecla M.

const CrtFilter = preload("res://scripts/systems/crt_filter.gd")
const Hud = preload("res://scripts/ui/hud.gd")

const GAME_SCENE := "res://scenes/main.tscn"
const MENU_MUSIC := "res://assets/audio/music/Menu.wav"
const FADE_TIME := 0.35

const COL_BG_TOP := Color(0.035, 0.045, 0.062)
const COL_BG_BOTTOM := Color(0.010, 0.012, 0.016)
const COL_ACCENT := Color(1.0, 0.52, 0.14)
const COL_TEXT := Color(0.92, 0.95, 0.98)
const COL_DIM := Color(0.58, 0.65, 0.73)
const COL_DARK_TEXT := Color(0.05, 0.04, 0.03)

var music: AudioStreamPlayer
var _buttons: Array[Button] = []
var _controls_panel: PanelContainer
var _fade: ColorRect
var _time := 0.0
var _starting := false
var _quitting := false


func _ready() -> void:
	# Siempre activo: si venimos de una partida con el árbol en pausa, el menú
	# debe responder igualmente y quitar la pausa.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_music()
	_build_ui()
	_build_fade()

	var crt: Node = CrtFilter.new()
	crt.name = "CrtFilter"
	add_child(crt)

	_buttons[0].grab_focus.call_deferred()
	queue_redraw()


func _process(delta: float) -> void:
	if get_tree().paused:
		get_tree().paused = false
	_time += delta
	queue_redraw()


# --- Construcción -----------------------------------------------------------

func _build_music() -> void:
	music = AudioStreamPlayer.new()
	music.name = "Music"
	var stream: AudioStream = load(MENU_MUSIC)
	if stream is AudioStreamWAV:
		# La música del menú suena en bucle sin cortes.
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * float(wav.mix_rate)))
	elif stream == null:
		push_warning("No se encontró la música del menú: %s" % MENU_MUSIC)
	music.stream = stream
	music.volume_db = -6.0
	add_child(music)
	music.finished.connect(_on_music_finished)
	if music.stream != null:
		music.play()


## Respaldo por si el formato importado no respetara el bucle del stream.
func _on_music_finished() -> void:
	if not _starting and music != null and music.stream != null:
		music.play()


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "Layout"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_right", 72)
	margin.add_theme_constant_override("margin_bottom", 56)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 28)
	margin.add_child(row)

	var col := VBoxContainer.new()
	col.name = "Columna"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.custom_minimum_size = Vector2(540, 0)
	col.size_flags_horizontal = Control.SIZE_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)

	col.add_child(_label("CLASIFICADO // EXPEDIENTE 07 — ALTO HORNO DE KESTREL", 15, COL_ACCENT))
	col.add_child(_spacer(8))
	col.add_child(_label("OPERACIÓN", 30, COL_ACCENT))

	var title := _label("SOMBRA\nSILENCIOSA", 70, COL_TEXT)
	title.name = "Titulo"
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_constant_override("line_spacing", -12)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	title.add_theme_constant_override("shadow_offset_x", 4)
	title.add_theme_constant_override("shadow_offset_y", 5)
	col.add_child(title)

	col.add_child(_spacer(14))
	var bar := ColorRect.new()
	bar.color = COL_ACCENT
	bar.custom_minimum_size = Vector2(96, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bar)
	col.add_child(_spacer(16))

	var pitch := _label(
		"Infiltra el Alto Horno de Kestrel, roba la tarjeta de acceso de la sala de control y escapa en el montacargas sin que salte la alarma.",
		18, COL_DIM)
	pitch.name = "Sinopsis"
	pitch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pitch.custom_minimum_size = Vector2(520, 0)
	col.add_child(pitch)

	col.add_child(_spacer(30))

	var buttons_box := VBoxContainer.new()
	buttons_box.name = "Botones"
	buttons_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons_box.add_theme_constant_override("separation", 12)
	col.add_child(buttons_box)

	_add_button(buttons_box, "INICIAR MISIÓN", _on_start_pressed)
	_add_button(buttons_box, "CONTROLES", _on_controls_pressed)
	_add_button(buttons_box, "SALIR", _on_quit_pressed)

	col.add_child(_spacer(20))
	col.add_child(_label("W / S o ratón — elegir  ·  Enter — confirmar", 14, Color(0.47, 0.54, 0.62)))

	# Panel de controles a la derecha (oculto hasta pulsar CONTROLES).
	_controls_panel = PanelContainer.new()
	_controls_panel.name = "PanelControles"
	_controls_panel.custom_minimum_size = Vector2(520, 0)
	_controls_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.045, 0.055, 0.072, 0.94)
	panel_style.border_color = Color(COL_ACCENT, 0.55)
	panel_style.border_width_left = 1
	panel_style.border_width_right = 1
	panel_style.border_width_top = 1
	panel_style.border_width_bottom = 1
	panel_style.set_corner_radius_all(2)
	panel_style.content_margin_left = 26
	panel_style.content_margin_right = 26
	panel_style.content_margin_top = 22
	panel_style.content_margin_bottom = 22
	_controls_panel.add_theme_stylebox_override("panel", panel_style)
	row.add_child(_controls_panel)

	var pv := VBoxContainer.new()
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_theme_constant_override("separation", 12)
	_controls_panel.add_child(pv)
	pv.add_child(_label("CONTROLES", 22, COL_ACCENT))
	var sep := ColorRect.new()
	sep.color = Color(COL_ACCENT, 0.35)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(sep)
	# Se reutiliza la lista de controles del HUD para no duplicarla.
	var keys := _label(Hud.CONTROLS_TEXT, 16, COL_TEXT)
	keys.name = "ListaControles"
	pv.add_child(keys)
	pv.add_child(_label("Esc o CONTROLES para cerrar esta ayuda.", 14, COL_DIM))
	_controls_panel.visible = false

	var version := _label("PROTOTIPO 0.1 · GODOT 4.7", 13, Color(0.5, 0.58, 0.66, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(version)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -360
	version.offset_top = -42
	version.offset_right = -24
	version.offset_bottom = -16

	# Vecinos de foco explícitos para que las flechas recorran los botones en bucle.
	var n := _buttons.size()
	for i in n:
		var b: Button = _buttons[i]
		b.focus_neighbor_top = b.get_path_to(_buttons[(i - 1 + n) % n])
		b.focus_neighbor_bottom = b.get_path_to(_buttons[(i + 1) % n])
		b.focus_previous = b.focus_neighbor_top
		b.focus_next = b.focus_neighbor_bottom


func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _add_button(parent: Control, text: String, callback: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(340, 56)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_stylebox_override("normal", _button_style(Color(0.065, 0.08, 0.1, 0.9), Color(COL_ACCENT, 0.8)))
	b.add_theme_stylebox_override("hover", _button_style(COL_ACCENT, Color(1.0, 0.86, 0.6, 0.95)))
	b.add_theme_stylebox_override("focus", _button_style(COL_ACCENT, Color(1.0, 0.86, 0.6, 0.95)))
	b.add_theme_stylebox_override("pressed", _button_style(Color(0.8, 0.37, 0.08), Color(1.0, 0.86, 0.6, 0.95)))
	b.add_theme_stylebox_override("disabled", _button_style(Color(0.05, 0.055, 0.065, 0.8), Color(0.35, 0.38, 0.42, 0.6)))
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_DARK_TEXT)
	b.add_theme_color_override("font_focus_color", COL_DARK_TEXT)
	b.add_theme_color_override("font_pressed_color", COL_DARK_TEXT)
	b.add_theme_color_override("font_hover_pressed_color", COL_DARK_TEXT)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.52))
	b.pressed.connect(callback)
	b.mouse_entered.connect(_on_button_hover.bind(b))
	parent.add_child(b)
	_buttons.append(b)


func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 4
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 22
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _label(text: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l


func _spacer(height: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, height)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


# --- Interacción ------------------------------------------------------------

func _on_button_hover(button: Button) -> void:
	if not button.disabled:
		button.grab_focus()


func _set_controls_visible(show_panel: bool) -> void:
	_controls_panel.visible = show_panel


func _on_controls_pressed() -> void:
	_set_controls_visible(not _controls_panel.visible)


func _on_start_pressed() -> void:
	if _starting:
		return
	_starting = true
	for b in _buttons:
		b.disabled = true
	_set_controls_visible(false)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_fade, "color:a", 1.0, FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if music != null and music.stream != null:
		tw.tween_property(music, "volume_db", -40.0, FADE_TIME)
	tw.chain().tween_callback(_enter_game)


func _enter_game() -> void:
	if music != null:
		music.stop()
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:
	if _quitting:
		return
	_quitting = true
	for b in _buttons:
		b.disabled = true
	_set_controls_visible(false)
	if music != null:
		music.stop()
	# Pequeña espera para que el servidor de audio suelte la reproducción antes de cerrar.
	get_tree().create_timer(0.15, true, false, true).timeout.connect(_finish_quit)


func _finish_quit() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if _controls_panel != null and _controls_panel.visible and event.is_action_pressed("ui_cancel"):
		_set_controls_visible(false)
		get_viewport().set_input_as_handled()


# --- Fondo dibujado ---------------------------------------------------------

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	# Degradado vertical oscuro.
	draw_polygon(
		PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([COL_BG_TOP, COL_BG_TOP, COL_BG_BOTTOM, COL_BG_BOTTOM]))

	# Resplandor del metal fundido abajo a la derecha, con pulso lento.
	var pulse: float = 0.5 + 0.5 * sin(_time * 1.3)
	var glow_center := Vector2(w * 0.80, h * 1.04)
	for i in range(10, 0, -1):
		var k: float = float(i) / 10.0
		var radius: float = h * 1.05 * k
		var alpha: float = (0.030 + 0.012 * pulse) * (1.0 - k * 0.75)
		draw_circle(glow_center, radius, Color(1.0, 0.42, 0.10, alpha))

	# Rejilla técnica que desciende despacio.
	var step := 64.0
	var drift: float = fmod(_time * 7.0, step)
	var grid_col := Color(0.55, 0.7, 0.85, 0.045)
	var gx: float = -step + drift
	while gx < w:
		draw_line(Vector2(gx, 0.0), Vector2(gx, h), grid_col, 1.0)
		gx += step
	var gy: float = drift
	while gy < h:
		draw_line(Vector2(0.0, gy), Vector2(w, gy), grid_col, 1.0)
		gy += step

	# Chispas que ascienden desde el resplandor.
	for i in 26:
		var fx: float = fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var fs: float = fposmod(sin(float(i) * 78.233) * 12543.123, 1.0)
		var speed: float = 16.0 + fs * 34.0
		var y: float = h - fposmod(_time * speed + float(i) * 97.0, h * 0.92)
		var travel: float = clampf(y / (h * 0.92), 0.0, 1.0)
		var x: float = w * (0.52 + 0.46 * fx) + sin(_time * (0.6 + fs) + float(i)) * 14.0
		var alpha: float = (0.15 + 0.55 * fs) * travel * travel
		draw_circle(Vector2(x, y), 1.2 + 1.6 * fs, Color(1.0, 0.55 + 0.25 * fs, 0.2, alpha))

	# Banda de peligro en el borde inferior.
	draw_rect(Rect2(0.0, h - 22.0, w, 22.0), Color(0.015, 0.015, 0.018, 0.95))
	var stripe_col := Color(0.95, 0.46, 0.10, 0.8)
	var sx: float = -40.0
	while sx < w + 40.0:
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(sx, h), Vector2(sx + 12.0, h),
				Vector2(sx + 34.0, h - 22.0), Vector2(sx + 22.0, h - 22.0),
			]),
			stripe_col)
		sx += 38.0
