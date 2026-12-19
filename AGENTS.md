# AGENTS.md — Nota de traspaso para la siguiente IA

Última actualización: 2026-12-19 (sesión 4: vista en primera persona y apoyo en la pared con cámara de esquina).

## 1. Descripción general y objetivos
**"Operación Sombra Silenciosa"** es un prototipo **original** de sigilo en 3D con cámara
cenital (top-down), inspirado en la *jugabilidad* de los clásicos de infiltración:
conos de visión, detección gradual, fases de alerta/evasión, agacharse tras coberturas,
ruido y distracciones. No usa nombres, personajes, música ni recursos de terceros.

- Protagonista: agente "Grulla" (traje de infiltración azul petróleo, pañuelo naranja
  con colas al viento, gafas de visión nocturna, pistola en el muslo y cuchillo al pecho).
- Nivel único: **Depósito Kestrel**, una base nocturna ficticia.
- Misión: (1) robar la tarjeta de acceso de la oficina NO → (2) abrir la puerta de
  seguridad del pasillo E → (3) llegar a la zona de extracción sin alerta activa.
- Al terminar se muestra tiempo, nº de alertas, guardias neutralizados y un rango
  (FANTASMA > SOMBRA > LINCE > SOLDADO > NOVATO).

## 2. Tecnología y motivo
- **Godot 4.7 + GDScript**, renderizador **GL Compatibility**, física **Jolt**.
- Motivo: la carpeta ya contenía un proyecto Godot 4.7 recién creado por el usuario
  (por eso se descartó el plan inicial con Three.js). Godot es gratuito, ligero, trae
  física, raycasts, `AStarGrid2D`, UI y audio integrados, y exporta a escritorio y web.
  GL Compatibility maximiza la compatibilidad con GPUs modestas y con la exportación web.
- **Todo se construye por código** (sin escenas complejas ni assets): solo existe
  `scenes/main.tscn` con un nodo raíz. Motivos: los `.tscn` escritos a mano son frágiles,
  los diffs de GDScript son legibles en Git y otra IA puede entender el juego leyendo
  scripts. Los sonidos se sintetizan en `sfx.gd`.

## 3. Estructura de carpetas
```
project.godot                 Configuración (escena principal, 1280x720, Jolt, GL Compat.)
scenes/main.tscn              Único nodo raíz -> scripts/main.gd
scenes/model_gallery.tscn     Galería para revisar modelos -> scripts/tools/model_gallery.gd
scripts/
  main.gd                     "game": crea todo, objetivos, victoria/derrota, rango, trazadoras
  level/level_data.gd         MAPA ASCII, rutas de guardias, cámaras y focos  <- editar aquí el nivel
  level/level_builder.gd      Genera geometría + utilidades de rejilla + A* + puerta
  player/player.gd            Posturas (de pie/agachado/tumbado), pasos con ruido, golpe en pared, vida
  enemies/guard.gd            IA del guardia (máquina de estados + detección)
  enemies/vision_cone.gd      Cono de visión en el suelo recortado por muros (lo usa el radar)
  enemies/security_camera.gd  Cámara de barrido que da la alarma
  systems/alert_manager.gd    Fases globales NORMAL/ALERTA/EVASIÓN + propagación de ruido
  systems/input_setup.gd      Mapa de controles registrado por código
  systems/sfx.gd              Sonidos sintetizados (AudioStreamWAV generados)
  camera/game_camera.gd       Cámara: cenital (seguimiento + zoom), primera persona y esquina de pared
  ui/hud.gd                   HUD completo, pausa, pantalla final
  ui/radar.gd                 Radar/minimapa (se bloquea durante alerta y evasión)
  models/model_kit.gd         Primitivas (caja, esfera, cápsula, cilindro, articulación) + caché de materiales
  models/weapon_models.gd     Fusil K-7, pistola S-9 silenciada, cuchillo, funda y vaina
  models/humanoid_model.gd    Humanoide articulado (AGENT/GUARD), animación procedural, IK de brazos
  tools/model_gallery.gd      Escena de galería con cámara orbital
tests/smoke_test.gd           Test headless (carga, neutralización, detección)
```

## 4. Estado actual
**Terminado**
- Nivel 30x22 celdas (2 m/celda): muros, cajas bajas (cobertura), cajas altas, sombras,
  puerta con cerradura, zona de extracción, focos de luz, ambiente nocturno con sombras.
- Jugador con tres posturas (sesión 3):
  | Postura | Velocidad | Punto de visión | Visibilidad | Ruido por paso |
  |---|---|---|---|---|
  | De pie andando | 4 m/s | 1.3 m | x1.0 | radio 3.5 m |
  | De pie corriendo (Shift) | 7 m/s | 1.3 m | x1.4 | radio 7 m |
  | Agachado (C/Ctrl) | 1.9 m/s | 0.55 m | x0.45 | silencioso |
  | Tumbado (Z) | 0.9 m/s | 0.25 m | x0.22 | silencioso |
  Tumbarse/levantarse tarda 0.45 s (inmóvil). Desde tumbado, C o Z incorporan a agachado.
  Correr levanta desde agachado; tumbado no se puede correr ni neutralizar.
  Quieto: visibilidad x0.75; en sombra: x0.35.
- Pasos: se cuentan por distancia **real** recorrida (contra un muro no hay pasos). Cada
  paso suena (`step`, `step_run`, `crawl` en `sfx.gd`) y, si su radio > 0, llama a
  `alert.make_noise`, que hace investigar a los guardias dentro del radio y dibuja una
  onda en el suelo (`main.spawn_noise_ring`). El HUD indica si tus pasos son silenciosos,
  audibles o ruidosos.
- Q golpea pared (ruido radio 10 m); E neutraliza por la espalda (KO 25 s); regeneración
  lenta sin alerta.
- **Primera persona (sesión 4)**: V alterna. El agente no se desplaza (como en los
  clásicos del género); se mira con el ratón capturado o con WASD/flechas y el cuerpo gira
  con la mirada. Ojos a 1.62 / 1.15 / 0.32 m según postura; el modelo propio se oculta; el
  HUD muestra punto de mira. El ratón se libera al pausar, al terminar y al reiniciar.
- **Apoyarse en la pared (sesión 4)**: si el jugador sigue empujando contra un muro alto
  (capa 1: muros, pilas altas, puerta cerrada) durante 0.25 s, el agente se pone de
  espaldas a él (`player._check_wall_contact` / `_enter_wall_press`). Pegado al muro solo
  se mueve de lado (2.2 m/s, 1.3 agachado; pasos de radio 1.5 m de pie) y se detiene en
  el borde (`_wall_behind`). Alejarse, tumbarse, neutralizar o pasar a primera persona lo
  sueltan. La cámara (`game_camera._wall_view`) busca con `level.find_wall_corner` una
  esquina exterior a menos de 3.5 m (primero hacia el último lado al que te moviste) y se
  coloca en ella, elevada y por delante del muro, mirando entre el agente y la zona de
  detrás de la esquina. Sin esquina cerca, encuadra al agente de frente.
- 6 guardias con patrulla A*, cono 100°/13 m (18 m en alerta), medidor de detección,
  estados PATRULLA/SOSPECHA(?)/ALERTA(!)/BÚSQUEDA/KO, disparos, descubren cuerpos.
- 2 cámaras de seguridad con barrido.
- Fases globales con temporizadores, HUD, radar, mensajes, pausa, reinicio, estadísticas.
- **Modelos (sesión 2)**: personajes humanoides low-poly hechos con primitivas (~35 piezas
  cada uno) sobre un esqueleto de articulaciones `Node3D`:
  - Animación procedural: ciclo de paso según la velocidad real, pose agachada con los pies
    en el suelo, inclinación al correr, colas del pañuelo que ondean, arrastre boca abajo
    (`_apply_prone_pose`, el modelo gira -90° con la cadera sobre el origen). La zancada
    coincide con la longitud de paso del jugador para que el sonido vaya con los pies.
  - Tumbado, la colisión del jugador pasa a ser una cápsula horizontal a lo largo del cuerpo.
  - El guardia sujeta el fusil con IK analítica de dos huesos (`_solve_arm`); en ALERTA
    pasa de la pose baja a fusil al hombro. KO / muerte = pose tumbada (`set_down`).
  - Armas con diseño original y nodo `Muzzle`; las trazadoras salen de la boca del cañón.
  - Las colisiones y la lógica de visión NO cambian: siguen usando las cápsulas y los
    puntos objetivo de `player.get_target_point()`; los modelos son solo visuales.

**Sin verificar en ejecución (IMPORTANTE)**
- En las sesiones 1 a 4 **no se pudo ejecutar Godot**: el archivo
  `C:\Users\Carlos\Desktop\Godot_v4.7.2-stable_win64.exe` pesaba 1 byte (marcador de
  posición) y Windows denegaba su ejecución. El código se revisó a mano con cuidado
  (sintaxis de Godot 4, tipado), pero **lo primero que debe hacer la siguiente sesión es
  ejecutar el proyecto y el test de humo** y corregir cualquier error que aparezca.
- El usuario sí ejecuta el proyecto en su equipo: en la sesión 5 reportó un error de
  análisis en `game_camera.gd` (inferencia de tipo con una variable de bucle sin tipo),
  ya corregido. Pedirle la salida de la consola tras cada cambio.
- El mapa sí se validó con un script Python (dimensiones, accesibilidad de la tarjeta,
  la extracción solo es accesible con la puerta abierta, waypoints en suelo libre).

**Pendiente / ideas**
- Ajuste fino de dificultad (velocidades de detección, alcance, puntería) tras probar.
- Animaciones (ahora son primitivas), sonido ambiental, música original.
- Pegarse a la pared (cobertura en muro) con cámara que se asoma.
- Arrastrar/esconder cuerpos, objetos (cajas para esconderse, señuelos).
- Exportación (plantillas de exportación de Godot para Windows / Web).

## 5. Decisiones de diseño
- **Rejilla ASCII como fuente única del nivel**: fácil de editar y de razonar; el
  pathfinding (AStarGrid2D) sale de la misma rejilla. Los muros contiguos de una fila se
  fusionan en una sola caja para reducir nodos.
- **Capas de física**: 1 = mundo alto (muros, cajas altas, puerta), 2 = cobertura baja,
  3 (valor 4) = jugador, 4 (valor 8) = guardias. La visión usa máscara 1|2.
- **Cobertura por altura real**: el rayo de visión va del ojo del guardia (1.55 m) al
  pecho del jugador (1.3 m de pie, 0.55 m agachado, 0.25 m tumbado). Las cajas bajas miden 1 m, así que
  agachado detrás de ellas no te ven… salvo que el guardia esté muy cerca (el rayo pasa
  por encima). Es emergente y creíble.
- **Ruido de pasos por distancia y no por tiempo**: así el ritmo de pasos coincide con la
  animación y no se hace ruido empujando un muro. Agachado y tumbado son silenciosos para
  la IA (pero suenan bajito para el jugador) y andar de pie ya es arriesgado cerca de un
  guardia: obliga a elegir postura. Las ondas visibles comunican el radio sin adivinar.
- **Agachado y tumbado son "perfil bajo"**: un guardia no nota tu presencia a su espalda
  (`player.is_low_profile()`), lo que permite acercarse para neutralizar agachado.
- **Detección gradual** (0..1) en lugar de instantánea: da margen para reaccionar.
  Velocidad = base × distancia × postura × movimiento × sombra (ver `guard.gd`,
  `player.get_visibility_factor()`). A 0.3 el guardia sospecha e investiga; a 1.0, alerta.
- **Alerta global** (`alert_manager.gd`): todos los guardias persiguen la última posición
  conocida; si nadie te ve durante 6 s -> evasión (18 s de búsqueda) -> normal.
- **No se puede extraer con alerta activa** (sí en evasión): obliga a esconderse.
- **Radar bloqueado en alerta/evasión**: castiga ser descubierto sin hacer injugable.
- **Cámara con orientación fija** (norte arriba) y leve inclinación: WASD siempre coincide
  con la pantalla. Los modos especiales (primera persona, pared) interpolan posición,
  orientación (slerp de cuaterniones) y FOV para que los cambios no sean bruscos.
- **Esquinas desde la rejilla y no con rayos**: los muros siguen la rejilla, así que la
  normal se redondea al eje dominante y la esquina se encuentra recorriendo celdas a lo
  largo del muro. Es exacto, barato y fácil de probar. Las esquinas interiores (el muro
  gira hacia el jugador) se ignoran porque no hay nada que ver detrás.
- **Primera persona sin desplazamiento**: mantiene el sigilo basado en la vista cenital
  (los conos y el radar) y convierte la primera persona en una herramienta para observar.
- **Variables `game` sin tipo**: los scripts acceden a miembros propios de otros scripts
  (`game.level.find_path`). Tipar como `Node` provocaría errores de compilación en GDScript.
  Ojo: como contrapartida, NO se puede usar `:=` con valores que vengan de variables sin
  tipo (error "Cannot infer the type"). Usar tipo explícito (`var x: Vector3 = ...`) y
  tipar las variables de bucle sobre listas literales (`for s: float in [1.0, -1.0]:`).
  Se evitan `class_name` para no depender de la caché global de clases del editor; las
  dependencias usan `preload`.
- **Modelos por código y no importados (.glb)**: no hay herramientas de modelado ni red en
  el entorno, y así los modelos son editables como texto y coherentes con el resto del
  proyecto. Convención: delante = -Z, derecha = +X, origen en los pies, metros.
  Para sustituirlos por modelos reales basta con que el nuevo nodo ofrezca la misma API:
  `update_pose(delta, speed, crouching, aiming)`, `set_down(bool)`, `set_flash(float)`,
  `get_muzzle_position()`.
- **Materiales cacheados** en `model_kit.gd` (compartidos entre personajes), salvo el del
  traje, que es único por instancia para poder hacer el destello rojo de daño.

## 6. Cómo ejecutar, compilar y probar
- **Editor**: abrir Godot 4.7, *Importar* `project.godot`, pulsar F5 (o ▶).
- **Línea de comandos** (desde la raíz del proyecto):
  ```
  godot --path .                                   # jugar
  godot --headless --path . --import               # reimportar/crear caché .godot
  godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd   # test de humo
  godot --path . res://scenes/model_gallery.tscn   # galería de modelos (flechas giran, rueda zoom)
  ```
  El test imprime `OK`/`FAIL` por comprobación y sale con código 0/1.
- **Validar el mapa** tras editarlo: comprobar que todas las filas de `MAP` tienen la
  misma longitud, que `P`, `K`, `D` y al menos una `X` existen y que los waypoints caen en
  celdas `.`/`s`.
- Controles: WASD/flechas, Shift correr, C/Ctrl agacharse, Z tumbarse, V primera persona,
  empujar contra un muro para apoyarse, Q golpear pared,
  E/Espacio neutralizar, rueda zoom, Esc/P pausa, R reiniciar, H ayuda.

## 7. Problemas conocidos y próximos pasos
1. **Ejecutar por primera vez** y corregir errores de script (ver sección 4).
2. Verificar que el test de humo pasa; ajustar el frame de comprobación si la detección
   tarda más de lo previsto.
3. Revisar legibilidad de los `Label3D` (?, !) y del texto "EXTRACCIÓN" con la cámara real.
4. Los guardias pueden quedarse brevemente atascados en esquinas: hay un recálculo de
   camino tras 1 s atascados (`_check_stuck`).
5. Los conos se recalculan cada frame con ~19 rayos por enemigo; si se añaden muchos
   enemigos, actualizar cada 2-3 frames.
6. Revisar en la galería que las manos del guardia encajan con el fusil (constantes
   `RIFLE_LOW` / `RIFLE_AIM` y los polos de `_solve_arm` en `humanoid_model.gd`) y que la
   funda y la vaina del agente quedan bien colocadas.
7. Cada personaje tiene ~35 `MeshInstance3D`; si el rendimiento sufre, fusionar piezas
   estáticas con `SurfaceTool` o usar `MultiMesh`.
8. Ajustar el radio de ruido al andar (3.5 m) si resulta demasiado castigador; los
   radios y longitudes de paso son constantes al principio de `player.gd`.
9. El ruido atraviesa muros (solo mira la distancia). Mejora posible: atenuarlo con un
   rayo o con la distancia de camino A*.
10. Revisar la transición de pie -> tumbado (rotación alrededor de la cadera) y que la
    cápsula horizontal no se encaje al girar junto a una pared.
11. Cámara de esquina: revisar con el juego en marcha los desplazamientos de
    `_wall_view` (0.6 / 2.2 / 3.0 m) y que no quede tapada por muros cercanos; si hace falta,
    añadir un rayo desde el punto mirado hacia la cámara y acercarla al impacto.
12. En primera persona, los iconos ?/! (`Label3D` con `no_depth_test`) se ven a través de
    las paredes; decidir si se mantienen como ayuda o se activa la prueba de profundidad.
13. Opcional: permitir "asomarse" en primera persona desde la pared o moverse despacio en
    primera persona si se prefiere ese estilo.

## 8. Flujo de trabajo con Git
- Rama `main` estable; cada funcionalidad en `feature/<nombre>` fusionada con
  `git merge --no-ff` (historial con commits de merge explicativos).
- Mensajes en español con prefijo tipo *Conventional Commits* (`feat`, `fix`, `docs`, `chore`).
- **Prohibido** `git push` o añadir remotos: el trabajo es solo local.
