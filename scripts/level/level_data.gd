extends RefCounted
## Datos del único nivel: "Alto Horno de Kestrel" (fundición ficticia).
## Inspirado en la ambientación de las fases de alto horno de los clásicos de
## infiltración (pasarelas sobre metal fundido, vapor, grúas, montacargas), con un
## trazado propio.
##
## El mapa es una rejilla ASCII. Cada carácter es una celda de CELL x CELL metros.
## Fila 0 = norte (-Z), columna 0 = oeste (-X).
##   #  muro alto (bloquea paso y visión)
##   c  caja baja (bloquea paso; tapa la visión SOLO si el jugador está agachado/tumbado)
##   C  pila de cajas alta (bloquea paso y visión)
##   T  tubería/columna industrial (como C, otro aspecto)
##   M  maquinaria (sólida y alta; su estruendo enmascara los pasos cercanos)
##   D  puerta de seguridad (se abre con la tarjeta)
##   L  foso de metal fundido (letal al pisarlo; los guardias lo rodean)
##   =  pasarela metálica sobre el foso (los pasos resuenan más)
##   V  boquilla de vapor en el suelo (chorros periódicos que queman y tapan la visión)
##   E  plataforma del montacargas (objetivo final: aguantar encima)
##   s  zona de sombra (el jugador es más difícil de detectar)
##   K  tarjeta de acceso (objetivo intermedio)
##   P  punto de inicio del jugador
##   .  suelo
##
## Recorrido previsto: entrada SO -> nave del horno (cruzar el foso por las pasarelas,
## aprovechando la grúa) -> maquinaria E -> sala de control NE (tarjeta) -> pasillo de
## vapor N -> puerta de seguridad -> montacargas NO.

const CELL := 2.0
const WALL_HEIGHT := 2.5

const MAP := [
	"##################################",
	"#.....C.#.TV..TV..TV..T.T#......C#",
	"#.EEE...#..V...V...V.....#.cc....#",
	"#.EEE...D..V...V...V.....#....K..#",
	"#.EEE...####..######..####.......#",
	"#ss...c.#C..............T#.....c.#",
	"#########.s............s.#.......#",
	"#.......#................#ss.....#",
	"#.cc....#..LLLLL=LLLLLL..###..####",
	"#.....ss#..LLLLL=LLLLLL..#.......#",
	"#....C.....LLLLL=LLLLLL..#.MM...s#",
	"#..........============..#.MM...s#",
	"#.c.....#..LLLLL=LLLLLL..........#",
	"#.......#..LLLLL=LLLLLL.......MM.#",
	"#....cc.#..LLLLL=LLLLLL..#....MM.#",
	"#s......#................#.MM....#",
	"#ss.....#....c......c....#.MM....#",
	"#.......#c.c.............#.......#",
	"###..#####.############.#####..###",
	"#..................ssC...........#",
	"#.....cc.......c.................#",
	"#.P........C......c.......c......#",
	"#...........ss...................#",
	"##################################",
]

## Rutas de patrulla de los guardias (celdas de la rejilla, se recorren en bucle).
## "wait" = segundos que el guardia se queda mirando alrededor en cada punto.
const GUARDS := [
	{"name": "Pasillo de vapor", "wait": 2.0, "route": [Vector2i(10, 2), Vector2i(24, 2)]},
	{"name": "Anillo del foso", "wait": 1.5, "route": [Vector2i(9, 6), Vector2i(24, 6), Vector2i(24, 16), Vector2i(9, 16)]},
	{"name": "Pasarela", "wait": 2.5, "route": [Vector2i(17, 11), Vector2i(22, 11)]},
	{"name": "Maquinaria", "wait": 1.5, "route": [Vector2i(26, 9), Vector2i(32, 9), Vector2i(32, 17), Vector2i(26, 17)]},
	{"name": "Sala de control", "wait": 2.5, "route": [Vector2i(26, 3), Vector2i(31, 3), Vector2i(31, 6), Vector2i(26, 6)]},
	{"name": "Almacen oeste", "wait": 2.0, "route": [Vector2i(1, 8), Vector2i(6, 8), Vector2i(7, 16), Vector2i(3, 16)]},
	{"name": "Franja sur", "wait": 2.0, "route": [Vector2i(13, 20), Vector2i(27, 20)]},
]

## Cámaras de seguridad montadas en muros. "dir" = hacia dónde mira (en la rejilla),
## "sweep" = amplitud del barrido a cada lado, en grados.
const CAMERAS := [
	{"cell": Vector2i(25, 2), "dir": Vector2(-1, 0), "sweep": 30.0},
	{"cell": Vector2i(16, 4), "dir": Vector2(0, 1), "sweep": 55.0},
]

## Focos de luz blanca (ambiente). Los resplandores del metal fundido los añade el
## propio constructor sobre las celdas L.
const LIGHTS := [
	Vector2i(4, 20), Vector2i(18, 20), Vector2i(29, 12), Vector2i(29, 4), Vector2i(4, 12), Vector2i(3, 3),
	Vector2i(12, 2), Vector2i(21, 2),  # pasillo de vapor (si no, queda a oscuras)
]

## Grúa puente: recorre la pasarela horizontal transportando lingotes. Su carga
## colgante tapa la visión y proyecta sombra (cobertura móvil).
const CRANES := [
	{"from": Vector2i(11, 11), "to": Vector2i(22, 11), "speed": 1.6, "pause": 2.5},
]

## Chorros de vapor: ciclo por columna. Se desfasan según la columna (x) de la boquilla.
const STEAM_OFF_TIME := 3.2
const STEAM_WARN_TIME := 0.8
const STEAM_ON_TIME := 1.8
const STEAM_DPS := 24.0

## Maquinaria: dentro de este radio (m) el ruido de tus pasos se reduce.
const MACHINE_MASK_RADIUS := 6.0
const MACHINE_NOISE_FACTOR := 0.3
## Pasarelas metálicas: los pasos se oyen más lejos.
const CATWALK_NOISE_FACTOR := 1.4

## Montacargas: segundos que hay que aguantar en la plataforma (se pausa con alerta).
const ELEVATOR_TIME := 12.0

## Cajas de munición para la pistola. "type": 0 = dardos tranquilizantes, 1 = letal.
## Deben estar en celdas transitables (lo comprueba tools/validate_map.py).
const AMMO_PICKUPS := [
	{"cell": Vector2i(1, 9), "type": 0, "amount": 4},  # almacén oeste
	{"cell": Vector2i(32, 7), "type": 0, "amount": 4},  # sala de control, rincón sur
	{"cell": Vector2i(32, 15), "type": 1, "amount": 6},  # maquinaria
]
