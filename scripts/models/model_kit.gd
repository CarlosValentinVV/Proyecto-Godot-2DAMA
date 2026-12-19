extends RefCounted
## Kit de construcción de modelos low-poly a partir de primitivas.
## Todas las funciones son estáticas; los materiales se cachean por color
## para que muchos personajes compartan los mismos recursos.
##
## Convención de todos los modelos: el "delante" es -Z, el "arriba" es +Y,
## las unidades son metros y el origen está en el suelo (pies).

static var _materials := {}


## Material mate cacheado. `emission` > 0 lo hace brillar con su propio color.
static func mat(color: Color, roughness := 0.85, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f" % [color.to_html(), roughness, metallic, emission]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_materials[key] = m
	return m


static func _add(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, material: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, material, pos, rot_deg)


static func sphere(parent: Node3D, radius: float, material: Material, pos := Vector3.ZERO, scale := Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	var mi := _add(parent, m, material, pos, Vector3.ZERO)
	mi.scale = scale
	return mi


## Cápsula vertical (eje Y) de longitud total `length`.
static func capsule(parent: Node3D, radius: float, length: float, material: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(length, radius * 2.0)
	m.radial_segments = 10
	m.rings = 3
	return _add(parent, m, material, pos, rot_deg)


## Cilindro. Por defecto sobre el eje Y; `along_z = true` lo tumba sobre el eje Z
## (útil para cañones y silenciadores).
static func cylinder(parent: Node3D, radius: float, length: float, material: Material, pos := Vector3.ZERO, along_z := false, top_radius := -1.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = length
	m.radial_segments = 10
	m.rings = 1
	return _add(parent, m, material, pos, Vector3(90, 0, 0) if along_z else Vector3.ZERO)


## Nodo vacío que hace de articulación (pivote de rotación).
static func joint(parent: Node3D, joint_name: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = joint_name
	j.position = pos
	parent.add_child(j)
	return j
