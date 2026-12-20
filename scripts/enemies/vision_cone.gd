extends MeshInstance3D
## Cono de visión dibujado en el suelo. Se recorta con rayos contra los muros
## (capa 1) y los bloqueadores de visión (capa 5) para que el jugador vea exactamente qué zona cubre cada enemigo.
## `points` guarda el abanico en coordenadas de mundo; el radar lo reutiliza.

const RAY_HEIGHT := 1.2
const FLOOR_OFFSET := 0.05

var points := PackedVector3Array()
var _im := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.disable_receive_shadows = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## yaw: rotación Y del observador (mira hacia -Z local). fov en grados.
func update_cone(eye: Vector3, yaw: float, fov_deg: float, dist: float, color: Color, segments := 18) -> void:
	global_transform = Transform3D.IDENTITY
	_mat.albedo_color = color
	var space := get_world_3d().direct_space_state
	var origin := Vector3(eye.x, FLOOR_OFFSET, eye.z)
	var ray_origin := Vector3(eye.x, RAY_HEIGHT, eye.z)
	var half := deg_to_rad(fov_deg * 0.5)
	points.clear()
	points.append(origin)
	for i in segments + 1:
		var a := yaw - half + 2.0 * half * float(i) / segments
		var d3 := Vector3(-sin(a), 0.0, -cos(a))
		# Muros (capa 1) y bloqueadores de visión (capa 5: vapor, carga de la grúa).
		var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + d3 * dist, 1 | 16)
		var hit := space.intersect_ray(q)
		var d := dist
		if not hit.is_empty():
			var hp: Vector3 = hit.position
			d = Vector2(hp.x - eye.x, hp.z - eye.z).length()
		points.append(origin + d3 * d)
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for i in range(1, points.size() - 1):
		_im.surface_add_vertex(points[0])
		_im.surface_add_vertex(points[i])
		_im.surface_add_vertex(points[i + 1])
	_im.surface_end()


func clear_cone() -> void:
	points.clear()
	_im.clear_surfaces()
