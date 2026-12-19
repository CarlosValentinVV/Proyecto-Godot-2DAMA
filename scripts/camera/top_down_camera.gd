extends Camera3D
## Cámara cenital que sigue al objetivo con suavizado.
## La orientación es fija (norte siempre arriba) para que el control con WASD sea
## intuitivo; una ligera inclinación da sensación de profundidad 3D.
## La rueda del ratón ajusta el zoom.

const OFFSET := Vector3(0, 21, 7.5)
const FOLLOW_SHARPNESS := 6.0

var target: Node3D
var zoom := 1.0


func _ready() -> void:
	fov = 50.0
	far = 200.0
	look_at_from_position(OFFSET, Vector3.ZERO, Vector3.UP)


func snap_to_target() -> void:
	if target:
		global_position = target.global_position + OFFSET * zoom


func _process(delta: float) -> void:
	if target == null:
		return
	var desired := target.global_position + OFFSET * zoom
	global_position = global_position.lerp(desired, 1.0 - exp(-FOLLOW_SHARPNESS * delta))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.08, 0.55, 1.6)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.08, 0.55, 1.6)
