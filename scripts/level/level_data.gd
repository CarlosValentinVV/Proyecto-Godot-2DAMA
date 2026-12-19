extends RefCounted
## Datos del único nivel: "Depósito Kestrel" (instalación ficticia).
##
## El mapa es una rejilla ASCII. Cada carácter es una celda de CELL x CELL metros.
## Fila 0 = norte (-Z), columna 0 = oeste (-X).
##   #  muro alto (bloquea paso y visión)
##   c  caja baja (bloquea paso; tapa la visión SOLO si el jugador está agachado)
##   C  pila de cajas alta (bloquea paso y visión)
##   D  puerta con cerradura (se abre con la tarjeta)
##   s  zona de sombra (el jugador es más difícil de detectar)
##   X  zona de extracción (objetivo final)
##   K  tarjeta de acceso (objetivo intermedio)
##   P  punto de inicio del jugador
##   .  suelo

const CELL := 2.0
const WALL_HEIGHT := 2.5

const MAP := [
	"##############################",
	"#ss......#.........#...#.....#",
	"#ss..K...#..c...c..#...#.XXX.#",
	"#........#.........#...D.XXX.#",
	"#..cc....#....C....#...#.XXX.#",
	"#........#..c...c..#...#.....#",
	"####..####...C.....#...#######",
	"#............................#",
	"#..cc.....ss.......cc.....ss.#",
	"#..cc.....ss..####.cc.....ss.#",
	"#.............####...........#",
	"#......C......####......C....#",
	"#.............####...........#",
	"#..ss.........####.....cc....#",
	"#..ss..cc....................#",
	"#........................cc..#",
	"#####.######.......#####...###",
	"#....c.....#.......#.........#",
	"#..........#..ss...#....C....#",
	"#.P..c.....c..ss.......cc....#",
	"#ss........................ss#",
	"##############################",
]

## Rutas de patrulla de los guardias (celdas de la rejilla, se recorren en bucle).
## "wait" = segundos que el guardia se queda mirando alrededor en cada punto.
const GUARDS := [
	{"name": "Patio Norte", "wait": 1.5, "route": [Vector2i(2, 7), Vector2i(12, 7), Vector2i(12, 14), Vector2i(2, 14)]},
	{"name": "Patio Este", "wait": 1.5, "route": [Vector2i(18, 10), Vector2i(27, 10), Vector2i(27, 15), Vector2i(18, 15)]},
	{"name": "Almacen", "wait": 2.0, "route": [Vector2i(11, 1), Vector2i(18, 1), Vector2i(18, 5), Vector2i(11, 5)]},
	{"name": "Oficina", "wait": 2.5, "route": [Vector2i(2, 3), Vector2i(7, 3), Vector2i(7, 5), Vector2i(2, 5)]},
	{"name": "Pasillo", "wait": 3.0, "route": [Vector2i(21, 1), Vector2i(21, 7)]},
	{"name": "Sur", "wait": 2.0, "route": [Vector2i(13, 17), Vector2i(18, 17), Vector2i(18, 20), Vector2i(13, 20)]},
]

## Cámaras de seguridad montadas en muros. "dir" = hacia dónde mira (en la rejilla),
## "sweep" = amplitud del barrido a cada lado, en grados.
const CAMERAS := [
	{"cell": Vector2i(9, 6), "dir": Vector2(0, 1), "sweep": 50.0},
	{"cell": Vector2i(21, 16), "dir": Vector2(0, -1), "sweep": 55.0},
]

## Focos de luz (decorativos, dan ambiente nocturno).
const LIGHTS := [
	Vector2i(7, 10), Vector2i(22, 12), Vector2i(15, 18), Vector2i(26, 3), Vector2i(5, 3), Vector2i(14, 3),
]
