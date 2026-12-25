extends CanvasLayer
## Interfaz: radar, aviso de fase de alerta, objetivo, vida, postura, mensajes,
## ayuda de controles, pausa y pantalla final con estadísticas.
## Se procesa siempre (también en pausa) para poder reanudar o reiniciar.

const Radar = preload("res://scripts/ui/radar.gd")
const Portrait = preload("res://scripts/ui/portrait_flipbook.gd")

const CONTROLS_TEXT := """WASD / Flechas — moverse
Shift — correr (pasos más ruidosos)
C / Ctrl — agacharse · Z — tumbarse
Espacio en movimiento — rodar (dash) · Q — golpear pared
E — neutralizar por la espalda (Espacio quieto también)
Clic der. / F — apuntar · Clic izq. / Espacio — disparar
X — dardos tranquilizantes / munición letal
Rueda — zoom · V — primera persona (clic para disparar)
Empuja contra un muro — apoyarte (cámara de esquina)
Esc/P — pausa · R — reiniciar
M — menú principal · H — ocultar ayuda"""

var game

var _radar  # radar.gd
var portrait  # portrait_flipbook.gd (retrato animado del agente)
var _banner: Label
var _objective: Label
var _health_bar: ProgressBar
var _health_fill: StyleBoxFlat
var _stance: Label
var _noise: Label
var _mode_hint: Label
var _crosshair: Label
var _card: Label
var _weapon: Label
var _message: Label
var _help: Label
var _pause: Label
var _end_panel: ColorRect
var _end_title: Label
var _end_stats: Label
var _message_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_radar = Radar.new()
	_radar.game = game
	_radar.position = Vector2(16, 16)
	_radar.size = Vector2(220, 220)
	root.add_child(_radar)

	# Retrato flipbook del agente, justo debajo del radar.
	portrait = Portrait.new()
	portrait.name = "Portrait"
	portrait.game = game
	root.add_child(portrait)
	portrait.position = Vector2(16, 246)

	_banner = _label("", 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_banner.offset_top = 16
	_banner.offset_bottom = 72

	_objective = _label("", 18, Color(0.85, 0.95, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_objective)
	_objective.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_objective.offset_left = -440
	_objective.offset_right = -16
	_objective.offset_top = 16
	_objective.offset_bottom = 120

	var status := VBoxContainer.new()
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	status.offset_left = 16
	status.offset_right = 340
	status.offset_top = -180
	status.offset_bottom = -16
	status.add_child(_label("VIDA", 16, Color(0.7, 1.0, 0.8)))
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(300, 18)
	_health_bar.show_percentage = false
	_health_bar.max_value = 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.1, 0.08, 0.8)
	_health_fill = StyleBoxFlat.new()
	_health_fill.bg_color = Color(0.3, 0.9, 0.5)
	_health_bar.add_theme_stylebox_override("background", bg)
	_health_bar.add_theme_stylebox_override("fill", _health_fill)
	status.add_child(_health_bar)
	_stance = _label("", 18, Color.WHITE)
	status.add_child(_stance)
	_noise = _label("", 16, Color.WHITE)
	status.add_child(_noise)
	_card = _label("", 16, Color(1.0, 0.9, 0.4))
	status.add_child(_card)
	_weapon = _label("", 16, Color.WHITE)
	status.add_child(_weapon)

	_message = _label("", 22, Color(1.0, 1.0, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_message)
	_message.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_message.offset_top = -170
	_message.offset_bottom = -130

	_help = _label(CONTROLS_TEXT, 14, Color(0.8, 0.85, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
	root.add_child(_help)
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_help.offset_left = -440
	_help.offset_right = -16
	_help.offset_top = -260
	_help.offset_bottom = -16
	_help.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

	# Aviso del modo de cámara (primera persona / apoyado en la pared) bajo el banner.
	_mode_hint = _label("", 18, Color(0.75, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_mode_hint)
	_mode_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_mode_hint.offset_top = 76
	_mode_hint.offset_bottom = 104

	_crosshair = _label("+", 28, Color(0.6, 1.0, 0.7, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair.visible = false

	_pause = _label("PAUSA\n\nEsc / P — continuar\nR — reiniciar · M — menú principal", 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_pause.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_pause)
	_pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false

	_end_panel = ColorRect.new()
	_end_panel.color = Color(0, 0, 0, 0.78)
	_end_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_end_panel)
	_end_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_panel.add_child(vb)
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_title = _label("", 56, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_end_title)
	_end_stats = _label("", 22, Color(0.9, 0.9, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_end_stats)
	_end_panel.visible = false

	show_message("Infiltra el Alto Horno de Kestrel. Pulsa H para ver/ocultar los controles.", 5.0)


func _label(text: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func show_message(text: String, duration := 2.5) -> void:
	_message.text = text
	_message_timer = duration
	_message.modulate.a = 1.0
	# Mientras hay un mensaje en pantalla, el retrato "habla" (flipbook de boca).
	if portrait != null:
		portrait.say(duration)


func show_end(success: bool, stats_text: String) -> void:
	_end_panel.visible = true
	_pause.visible = false
	_end_title.text = "MISIÓN CUMPLIDA" if success else "MISIÓN FALLIDA"
	_end_title.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5) if success else Color(1.0, 0.3, 0.25))
	_end_stats.text = stats_text + "\n\nR — reintentar · M — menú principal"


func _process(delta: float) -> void:
	if game == null or game.player == null:
		return
	var p = game.player
	_health_bar.value = p.health
	_health_fill.bg_color = Color(0.9, 0.25, 0.2).lerp(Color(0.3, 0.9, 0.5), p.health / 100.0)

	var stance := "DE PIE"
	if p.is_rolling:
		stance = "RODANDO"
	elif p.is_prone:
		stance = "TUMBADO"
	elif p.is_crouching:
		stance = "AGACHADO"
	elif p.is_running:
		stance = "CORRIENDO"
	if game.is_in_shadow(p.global_position):
		stance += " · EN SOMBRA"
	_stance.text = stance
	# Indicador de ruido de los pasos: lo que oiría un guardia cercano.
	var noise: float = p.get_step_noise_radius()
	var factor: float = game.hazards.noise_factor(p.global_position)
	var env_note := ""
	if factor < 1.0:
		env_note = " · la maquinaria los tapa"
	elif factor > 1.0:
		env_note = " · pasarela metálica"
	if p.is_rolling:
		_noise.text = "Rodada: ruido de %.1f m" % p.get_roll_noise_radius() + env_note
		_noise.add_theme_color_override("font_color", Color(1.0, 0.75, 0.35))
	elif not p.is_moving or noise <= 0.0:
		_noise.text = "Pasos: silenciosos" + env_note
		_noise.add_theme_color_override("font_color", Color(0.6, 0.9, 0.7))
	elif noise < 5.0:
		_noise.text = "Pasos: audibles (%.1f m)" % noise + env_note
		_noise.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	else:
		_noise.text = "Pasos: RUIDOSOS (%.1f m)" % noise + env_note
		_noise.add_theme_color_override("font_color", Color(1.0, 0.45, 0.3))
	_card.text = "Tarjeta de acceso: OBTENIDA" if p.has_keycard else "Tarjeta de acceso: —"
	# Pistola: munición de cada tipo, con la seleccionada entre corchetes y en su color.
	var pistol = p.pistol
	var names: Array = pistol.NAMES
	var parts: Array[String] = []
	for i in 2:
		var txt := "%s %d" % [names[i], pistol.ammo[i]]
		parts.append("[%s]" % txt if i == pistol.ammo_type else txt.to_lower())
	_weapon.text = "PISTOLA S-9: %s · %s" % [parts[0], parts[1]]
	var wcol: Color = pistol.COLORS[pistol.ammo_type]
	if pistol.ammo[pistol.ammo_type] == 0:
		wcol = Color(0.6, 0.6, 0.6)
	_weapon.add_theme_color_override("font_color", wcol)

	_objective.text = game.objective_text()

	var cam = game.camera
	_crosshair.visible = cam.is_first_person()
	_crosshair.add_theme_color_override("font_color", wcol)
	if cam.is_first_person():
		_mode_hint.text = "PRIMERA PERSONA — ratón o WASD para mirar · clic izq. disparar · V para volver"
	elif pistol.aiming:
		var locked: String = " · OBJETIVO FIJADO" if pistol.aim_target != null else ""
		_mode_hint.text = "APUNTANDO (%s)%s — clic izq./Espacio disparar · X cambiar munición" % [String(names[pistol.ammo_type]).to_lower(), locked]
	elif p.is_wall_pressing:
		_mode_hint.text = "APOYADO EN LA PARED — %s · Q golpear · aléjate del muro para soltarte" % ("esquina a la vista" if cam.corner_active else "desplázate de lado")
	else:
		_mode_hint.text = ""

	match game.alert.phase:
		1:
			var t: float = game.alert.ALERT_LOSE_TIME - game.alert.lost_timer
			_banner.text = "¡ALERTA!  %.1f" % t if game.alert.lost_timer > 0.0 else "¡ALERTA!"
			_banner.add_theme_color_override("font_color", Color(1.0, 0.2, 0.15))
			_banner.visible = fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.45
		2:
			_banner.text = "EVASIÓN  %.1f" % game.alert.evasion_timer
			_banner.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
			_banner.visible = true
		_:
			_banner.text = ""

	if _message_timer > 0.0:
		_message_timer -= delta
		_message.modulate.a = clampf(_message_timer / 0.5, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/menu.tscn")
	elif event.is_action_pressed("restart"):
		get_tree().paused = false
		get_tree().reload_current_scene()
	elif event.is_action_pressed("pause") and not game.game_over:
		get_tree().paused = not get_tree().paused
		_pause.visible = get_tree().paused
		# En primera persona el ratón está capturado: se libera durante la pausa.
		if get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif game.camera.is_first_person():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("help"):
		_help.visible = not _help.visible
