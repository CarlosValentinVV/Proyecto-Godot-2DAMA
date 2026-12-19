extends Node3D
## Galería de modelos: muestra los personajes en varias poses y las armas
## ampliadas, con una cámara que orbita. Sirve para revisar los modelos sin jugar.
## Ejecutar: godot --path . res://scenes/model_gallery.tscn
## Controles: flechas izquierda/derecha giran la cámara, rueda = zoom, Esc = salir.

const HumanoidModel = preload("res://scripts/models/humanoid_model.gd")
const Weapons = preload("res://scripts/models/weapon_models.gd")
const Kit = preload("res://scripts/models/model_kit.gd")

var _camera: Camera3D
var _yaw := 0.4
var _distance := 7.5
var _models: Array = []  # [modelo, velocidad, agachado, apuntando, tumbado]


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.1, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	floor_mi.mesh = plane
	floor_mi.material_override = Kit.mat(Color(0.25, 0.27, 0.27))
	add_child(floor_mi)

	# Personajes: agente quieto, agente andando agachado, guardia patrullando, guardia apuntando.
	_add_character(HumanoidModel.Style.AGENT, Vector3(-2.4, 0, 0), 0.0, false, false, "Agente — reposo")
	_add_character(HumanoidModel.Style.AGENT, Vector3(-0.8, 0, 0), 1.9, true, false, "Agente — agachado")
	_add_character(HumanoidModel.Style.GUARD, Vector3(0.8, 0, 0), 2.6, false, false, "Guardia — patrulla")
	_add_character(HumanoidModel.Style.GUARD, Vector3(2.4, 0, 0), 0.0, false, true, "Guardia — apuntando")
	_add_character(HumanoidModel.Style.AGENT, Vector3(-4.0, 0, 0), 0.9, false, false, "Agente — arrastrándose", true)

	# Armas ampliadas x3 sobre peanas.
	var weapons := [
		[Weapons.build_rifle(), "Fusil compacto K-7"],
		[Weapons.build_pistol(), "Pistola S-9 (silenciada)"],
		[Weapons.build_knife(), "Cuchillo de combate"],
	]
	for i in weapons.size():
		var x := -2.0 + i * 2.0
		Kit.box(self, Vector3(1.2, 0.8, 0.6), Kit.mat(Color(0.18, 0.19, 0.2)), Vector3(x, 0.4, 2.4))
		var w: Node3D = weapons[i][0]
		w.scale = Vector3.ONE * 3.0
		w.position = Vector3(x, 1.2, 2.4)
		w.rotation_degrees = Vector3(0, 90, 0)
		add_child(w)
		_add_label(weapons[i][1], Vector3(x, 0.15, 2.75))

	_camera = Camera3D.new()
	add_child(_camera)
	_camera.make_current()


func _add_character(style: int, pos: Vector3, speed: float, crouch: bool, aim: bool, label: String, prone := false) -> void:
	var m = HumanoidModel.new(style)
	var holder := Node3D.new()  # el modelo mueve su propia posición al tumbarse
	holder.position = pos
	add_child(holder)
	holder.add_child(m)
	_models.append([m, speed, crouch, aim, prone])
	_add_label(label, pos + Vector3(0, 0.02, 0.7))


func _add_label(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = 0.006
	l.outline_size = 10
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	add_child(l)


func _process(delta: float) -> void:
	for entry in _models:
		entry[0].update_pose(delta, entry[1], entry[2], entry[3], entry[4])
	if Input.is_key_pressed(KEY_LEFT):
		_yaw -= delta * 1.5
	if Input.is_key_pressed(KEY_RIGHT):
		_yaw += delta * 1.5
	_yaw += delta * 0.15
	var target := Vector3(0, 1.0, 1.0)
	_camera.position = target + Vector3(sin(_yaw), 0.45, cos(_yaw)) * _distance
	_camera.look_at(target, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(2.5, _distance - 0.4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(14.0, _distance + 0.4)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().quit()
