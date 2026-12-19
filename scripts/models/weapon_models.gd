extends RefCounted
## Modelos de armas (diseños originales, low-poly, construidos por código).
## Todas apuntan hacia -Z y su origen está en la empuñadura, de modo que se
## pueden colgar directamente de la mano o del torso de un personaje.
## Cada arma incluye un nodo "Muzzle" en la boca del cañón (para efectos de disparo).

const Kit = preload("res://scripts/models/model_kit.gd")

const METAL := Color(0.13, 0.14, 0.15)
const METAL_LIGHT := Color(0.32, 0.33, 0.35)
const POLYMER := Color(0.2, 0.2, 0.18)
const POLYMER_TAN := Color(0.45, 0.4, 0.3)


## "Fusil compacto K-7": fusil de los guardias. Longitud total ≈ 0.85 m.
static func build_rifle() -> Node3D:
	var root := Node3D.new()
	root.name = "Rifle"
	var metal := Kit.mat(METAL, 0.45, 0.6)
	var metal_l := Kit.mat(METAL_LIGHT, 0.4, 0.7)
	var poly := Kit.mat(POLYMER, 0.8)
	var tan_poly := Kit.mat(POLYMER_TAN, 0.8)

	# Cajón de mecanismos (receiver) justo por delante de la empuñadura.
	Kit.box(root, Vector3(0.06, 0.085, 0.34), metal, Vector3(0, 0.06, -0.1))
	# Guardamanos con ranuras.
	Kit.box(root, Vector3(0.062, 0.07, 0.22), tan_poly, Vector3(0, 0.055, -0.37))
	for i in 3:
		Kit.box(root, Vector3(0.066, 0.012, 0.03), poly, Vector3(0, 0.055, -0.3 - i * 0.06))
	# Cañón y bocacha.
	Kit.cylinder(root, 0.012, 0.2, metal_l, Vector3(0, 0.06, -0.57), true)
	Kit.cylinder(root, 0.02, 0.06, metal, Vector3(0, 0.06, -0.69), true)
	# Raíl y mira óptica compacta.
	Kit.box(root, Vector3(0.025, 0.012, 0.3), metal, Vector3(0, 0.108, -0.18))
	Kit.box(root, Vector3(0.045, 0.05, 0.1), metal, Vector3(0, 0.14, -0.15))
	Kit.box(root, Vector3(0.035, 0.03, 0.005), Kit.mat(Color(0.9, 0.2, 0.1), 0.2, 0.0, 1.5), Vector3(0, 0.145, -0.1))
	# Cargador curvado (dos tramos inclinados).
	Kit.box(root, Vector3(0.035, 0.1, 0.065), poly, Vector3(0, -0.02, -0.2), Vector3(-8, 0, 0))
	Kit.box(root, Vector3(0.035, 0.08, 0.065), poly, Vector3(0, -0.1, -0.23), Vector3(-22, 0, 0))
	# Empuñadura de pistola y guardamonte.
	Kit.box(root, Vector3(0.035, 0.11, 0.045), poly, Vector3(0, -0.03, 0.0), Vector3(18, 0, 0))
	Kit.box(root, Vector3(0.01, 0.01, 0.08), metal, Vector3(0, 0.0, -0.06))
	# Culata plegable de esqueleto.
	Kit.box(root, Vector3(0.03, 0.02, 0.22), metal, Vector3(0, 0.085, 0.17))
	Kit.box(root, Vector3(0.03, 0.02, 0.2), metal, Vector3(0, 0.02, 0.17), Vector3(-12, 0, 0))
	Kit.box(root, Vector3(0.04, 0.1, 0.03), poly, Vector3(0, 0.05, 0.28))

	Kit.joint(root, "Muzzle", Vector3(0, 0.06, -0.73))
	return root


## "Pistola S-9" con silenciador: arma del agente. Longitud ≈ 0.33 m con silenciador.
static func build_pistol() -> Node3D:
	var root := Node3D.new()
	root.name = "Pistol"
	var metal := Kit.mat(METAL, 0.4, 0.6)
	var poly := Kit.mat(POLYMER, 0.8)
	# Corredera y armazón.
	Kit.box(root, Vector3(0.03, 0.034, 0.17), metal, Vector3(0, 0.07, -0.06))
	Kit.box(root, Vector3(0.028, 0.02, 0.13), poly, Vector3(0, 0.045, -0.04))
	# Empuñadura inclinada.
	Kit.box(root, Vector3(0.03, 0.1, 0.045), poly, Vector3(0, 0.0, 0.0), Vector3(15, 0, 0))
	# Silenciador.
	Kit.cylinder(root, 0.018, 0.14, Kit.mat(Color(0.08, 0.08, 0.09), 0.6, 0.3), Vector3(0, 0.07, -0.215), true)
	Kit.joint(root, "Muzzle", Vector3(0, 0.07, -0.29))
	return root


## Cuchillo de combate (hoja + guarda + mango).
static func build_knife() -> Node3D:
	var root := Node3D.new()
	root.name = "Knife"
	Kit.box(root, Vector3(0.006, 0.03, 0.15), Kit.mat(Color(0.75, 0.77, 0.8), 0.25, 0.9), Vector3(0, 0, -0.09))
	Kit.box(root, Vector3(0.014, 0.05, 0.012), Kit.mat(METAL, 0.4, 0.6), Vector3(0, 0, -0.01))
	Kit.box(root, Vector3(0.022, 0.028, 0.1), Kit.mat(Color(0.12, 0.1, 0.08), 0.9), Vector3(0, 0, 0.05))
	return root


## Funda de muslo con la pistola enfundada (cañón hacia abajo).
static func build_holstered_pistol() -> Node3D:
	var root := Node3D.new()
	root.name = "Holster"
	Kit.box(root, Vector3(0.05, 0.22, 0.1), Kit.mat(Color(0.1, 0.11, 0.1), 0.9), Vector3(0, -0.06, 0))
	var pistol := build_pistol()
	pistol.rotation_degrees = Vector3(-90, 0, 0)  # el cañón apunta al suelo
	pistol.position = Vector3(0, 0.06, 0.0)
	root.add_child(pistol)
	return root


## Cuchillo en su vaina (para llevar en el pecho).
static func build_sheathed_knife() -> Node3D:
	var root := Node3D.new()
	root.name = "Sheath"
	Kit.box(root, Vector3(0.02, 0.04, 0.17), Kit.mat(Color(0.12, 0.12, 0.1), 0.9), Vector3(0, 0, -0.07))
	var knife := build_knife()
	knife.position = Vector3(0, 0, 0.02)
	root.add_child(knife)
	return root
