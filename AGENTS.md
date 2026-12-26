# AGENTS.md — Nota de traspaso para la siguiente IA

Última actualización: 2026-12-25 (sesión 14: música de alerta `Danger.wav`; se conserva lo de las sesiones 11 y 12: rodada / dash con Espacio en movimiento y menú principal con música, controles y vuelta con M).

## 1. Descripción general y objetivos
**"Operación Sombra Silenciosa"** es un prototipo **original** de sigilo en 3D con cámara
cenital (top-down), inspirado en la *jugabilidad* de los clásicos de infiltración:
conos de visión, detección gradual, fases de alerta/evasión, agacharse tras coberturas,
ruido y distracciones. No usa nombres, personajes, música ni recursos de terceros.

- Protagonista: agente "Grulla" (traje de infiltración azul petróleo, pañuelo naranja
  con colas al viento, gafas de visión nocturna, pistola S-9 silenciada en el muslo —que
  ahora se puede usar, con dardos o munición letal— y cuchillo al pecho).
- Nivel único: **Alto Horno de Kestrel**, una fundición ficticia inspirada en la
  ambientación de las fases de alto horno de los clásicos (pasarelas sobre metal fundido,
  vapor, grúas, montacargas) con trazado propio. Sustituyó al antiguo "Depósito Kestrel"
  en la sesión 6 (está en el historial de Git si se quiere recuperar).
- Misión: (1) robar la tarjeta de acceso de la sala de control NE → (2) abrir la puerta de
  seguridad al final del pasillo de vapor (NO) → (3) subir al montacargas y aguantar 12 s
  encima (se detiene con alerta activa y se cancela si te bajas).
- Al terminar se muestra tiempo, nº de alertas, guardias neutralizados y abatidos, disparos
  y un rango (FANTASMA > SOMBRA > LINCE > SOLDADO > NOVATO; las bajas letales lo limitan).

## 2. Tecnología y motivo
- **Godot 4.7 + GDScript**, renderizador **GL Compatibility**, física **Jolt**.
- Motivo: la carpeta ya contenía un proyecto Godot 4.7 recién creado por el usuario
  (por eso se descartó el plan inicial con Three.js). Godot es gratuito, ligero, trae
  física, raycasts, `AStarGrid2D`, UI y audio integrados, y exporta a escritorio y web.
  GL Compatibility maximiza la compatibilidad con GPUs modestas y con la exportación web.
- **Todo se construye por código** (sin escenas complejas). Los assets externos, todos
  aportados por el usuario, son la hoja del retrato del HUD `assets/ui/grulla_flipbook.jpg`
  (sesión 10, textura), la música del menú `assets/audio/music/Menu.wav` (sesión 12) y la
  música de alerta `assets/audio/music/Danger.wav` (sesión 14), ambas `AudioStreamWAV`
  importados y en bucle por código. Hay dos escenas con un nodo
  raíz: `scenes/menu.tscn` (escena principal, el menú) y `scenes/main.tscn` (la partida).
  Motivos: los `.tscn` escritos a mano son frágiles, los diffs de GDScript son legibles en
  Git y otra IA puede entender el juego leyendo scripts. Los sonidos se sintetizan en `sfx.gd`.

## 3. Estructura de carpetas
```
project.godot                 Configuración (escena principal = menú, 1280x720, Jolt, GL Compat.)
scenes/menu.tscn              Único nodo raíz (Control) -> scripts/ui/main_menu.gd; escena de inicio
scenes/main.tscn              Único nodo raíz -> scripts/main.gd (la partida)
scenes/model_gallery.tscn     Galería para revisar modelos -> scripts/tools/model_gallery.gd
assets/ui/grulla_flipbook.jpg Hoja 4x3 del retrato del agente para el HUD (flipbook)
assets/ui/grulla_flipbook.jpg.import  Import: 1152x864 con mipmaps (recorte 4x3 más ligero)
assets/audio/music/Menu.wav   Música del menú (48 kHz estéreo, ~67 s); en bucle solo en el menú
assets/audio/music/Menu.wav.import    Import WAV (QOA, sin bucle en el import: el bucle se activa por código)
assets/audio/music/Danger.wav Música de alerta (48 kHz estéreo, ~3:22); en bucle solo mientras hay ALERTA
assets/audio/music/Danger.wav.import  Import WAV (QOA, sin bucle en el import: el bucle se activa por código)
scripts/
  main.gd                     "game": crea todo, objetivos, victoria/derrota, rango, trazadoras
  level/level_data.gd         MAPA ASCII, guardias, cámaras, focos, grúa, cajas de munición y peligros <- editar aquí el nivel
  level/level_builder.gd      Genera geometría + utilidades de rejilla + A* + puerta + esquinas
  level/furnace_hazards.gd    Vapor, grúa, maquinaria, metal fundido (animación, daño, ruido, sombra)
  player/player.gd            Posturas (de pie/agachado/tumbado), rodada (dash), pasos con ruido, apoyo en pared, apuntado, vida
  player/pistol.gd            Pistola S-9: munición (dardos/letal), apuntado ratón/teclado, disparos, láser
  enemies/guard.gd            IA del guardia (máquina de estados + detección)
  enemies/vision_cone.gd      Cono de visión en el suelo recortado por muros (lo usa el radar)
  enemies/security_camera.gd  Cámara de barrido que da la alarma
  systems/alert_manager.gd    Fases globales NORMAL/ALERTA/EVASIÓN + propagación de ruido
  systems/alert_music.gd      Música de alerta Danger.wav: arranque en ALERTA, fundidos y silence()
  systems/crt_filter.gd       Filtro de post-proceso CRT a pantalla completa (oscurece, viñetea,
                              líneas de escaneo, aberración cromática, ruido y parpadeo)
  systems/input_setup.gd      Mapa de controles registrado por código
  systems/sfx.gd              Sonidos sintetizados (AudioStreamWAV generados)
  shaders/crt_filter.gdshader Shader de lienzo que lee SCREEN_TEXTURE y aplica el efecto CRT
  camera/game_camera.gd       Cámara: cenital (seguimiento + zoom), primera persona (con pistola en mano) y esquina de pared
  ui/hud.gd                   HUD completo (radar, retrato, vida, objetivos, mensajes), pausa, pantalla final y vuelta al menú (M)
  ui/main_menu.gd             Menú principal: música en bucle, fondo animado, botones, panel de controles, fundido a la partida y CRT
  ui/radar.gd                 Radar/minimapa (se bloquea durante alerta y evasión)
  ui/portrait_flipbook.gd     Retrato 2D del agente: recorta la hoja 4x3, flipbook por estados y marco animado
  models/model_kit.gd         Primitivas (caja, esfera, cápsula, cilindro, articulación) + caché de materiales
  models/weapon_models.gd     Fusil K-7, pistola S-9 silenciada, cuchillo, funda y vaina
  models/humanoid_model.gd    Humanoide articulado (AGENT/GUARD), animación procedural, IK de brazos (fusil y pistola)
  tools/model_gallery.gd      Escena de galería con cámara orbital
tests/smoke_test.gd           Test headless (carga, alto horno, posturas, detección, pared, 1.ª persona, pistola, rodada, retrato flipbook)
tests/menu_test.gd            Test headless del menú (música/bucle, botones, controles, inicio de partida y vuelta con M)
tests/alert_music_test.gd     Test headless de la música de alerta (en bucle, fundidos, re-alerta, silence()); sin --fixed-fps
tools/validate_map.py         Validador del mapa y de las cajas de munición (python tools/validate_map.py)
```

## 4. Estado actual
**Terminado**
- **Música de alerta (sesión 14)** — `scripts/systems/alert_music.gd`,
  `assets/audio/music/Danger.wav` (+`.import`), `scripts/main.gd`, `tests/alert_music_test.gd`:
  - `AlertMusic` (nodo hijo de `main.gd`, variable `game.alert_music`) crea un
    `AudioStreamPlayer` con `Danger.wav` (48 kHz estéreo, ~3:22, importado en QOA como
    `Menu.wav`). Fuerza `LOOP_FORWARD` con `loop_end = duración * mix_rate` porque la
    pista es más larga que una alerta típica; `finished` es respaldo por si el formato
    importado no respetara el bucle.
  - Se conecta a `alert.phase_changed`: en `Phase.ALERT` llama a `start()` (si ya sonaba
    lo reinicia), en `EVASION` y `NORMAL` a `stop()` con un fundido de salida de 0.6 s
    y parada total. El fundido de entrada dura 0.25 s hasta `VOLUME_DB = -5.0`
    (silencio `-40.0`). Si te vuelven a descubrir durante la evasión, arranca de nuevo.
  - `silence()` (usado en `_end_game` y al iniciar el descenso del montacargas
    `_leave_by_elevator`) detiene la música sin fundido y pone `enabled = false` para que
    no vuelva a sonar con otra alerta en esa partida. `_exit_tree()` mata el tween y
    suelta el stream del reproductor al volver al menú (M) o cerrar, evitando avisos de
    audio filtrado. No hay música de fondo continua en la partida: solo suena Danger en
    alerta; el menú sigue usando `Menu.wav` en su propia escena.
  - Probado con `tests/alert_music_test.gd` (16 comprobaciones OK: carga y bucle,
    silencio en NORMAL, arranque en ALERTA, fundido de entrada, volumen final, fundido y
    parada en EVASIÓN, rearranque al volver a ALERTA, `silence()` y bloqueo posterior),
    con `tests/smoke_test.gd`, `tests/menu_test.gd` y `python tools/validate_map.py`.
  - Pendiente de oír en partida real: volumen (`VOLUME_DB = -5.0`), tiempos de fundido
    (0.25 s / 0.6 s) y si el reinicio desde el principio en cada alerta resulta
    adecuado o convendría reanudar donde se quedó.
- **Rodada / dash (sesión 11)** — `scripts/player/player.gd`, `input_setup.gd`, `humanoid_model.gd`, `pistol.gd`, `guard.gd`, `sfx.gd`, `hud.gd`, `portrait_flipbook.gd`:
  - **Espacio mientras te mueves** (de pie o agachado, con dirección de movimiento) inicia
    una voltereta hacia delante: `ROLL_SPEED` 9 m/s durante `ROLL_TIME` 0.5 s (≈4.5 m, la
    misma distancia con y sin Shift), en la dirección en que te movías aunque sueltes las
    teclas. Quieto, Espacio sigue siendo neutralizar; **E neutraliza siempre** (también en
    movimiento si no estás rodando). Apuntando, Espacio/E sigue disparando (lo gestiona
    `pistol.gd`). No se rueda tumbado, apuntando, en primera persona, en transición de
    postura ni en recarga; el intento fallido muestra mensaje y ese Espacio no neutraliza.
  - **Recarga** `ROLL_COOLDOWN` 1.0 s contada desde el inicio: no se encadenan rodadas
    (0.5 s rodando + 0.5 s de margen). `roll_cooldown` es visible para el HUD.
  - **Sigilo**: mientras rueda `is_low_profile()` es true (no te notan por la espalda),
    `get_visibility_factor()` = `ROLL_VISIBILITY` 0.7 (x0.35 en sombra; más llamativo que
    agachado 0.45, menos que de pie 1.0), `get_target_point()` baja a `ROLL_TARGET_HEIGHT`
    0.6 m, los disparos enemigos aciertan con `ROLL_HIT_CHANCE` 0.6
    (`guard._hit_chance_against`), y el impulso emite **un solo ruido** de radio
    `ROLL_NOISE_RADIUS` 4.0 m modulado por `hazards.noise_factor` (maquinaria/pasarela) con
    sonido sintetizado `"roll"`; durante la rodada no se cuentan pasos.
  - La rodada cancela el apuntado (`pistol.cancel()`), bloquea apuntar/disparar/cambiar
    munición, salir de la pared y cambiar de postura; conserva la postura (agachado sigue
    agachado). Al morir o desactivarse el input se cancela (`_cancel_roll`).
  - **Animación** (`humanoid_model._apply_roll_pose`): el modelo se acurruca en una bola
    (cadera a 0.5 m, rodillas al pecho, brazos abrazándolas, cabeza metida) y gira una
    vuelta completa hacia delante (-X) alrededor del centro de la bola (0.58 m de alto,
    0.18 m por delante), con el giro retardado al principio (`t - sin(TAU·t)/TAU`) para que
    primero se acurruque sin atravesar el suelo; la pistola desenfundada se guarda en la
    funda mientras `tuck > 0.5`. En progreso 0 y 1 el giro es múltiplo de 2π y la pose
    enlaza con la normal. Comprobado con capturas reales (hoja de poses laterales y
    fotogramas del juego): la altura mínima de las mallas no baja de ~-0.1 m.
  - **HUD**: la postura muestra "RODANDO" y la línea de ruido "Rodada: ruido de X m"; la
    ayuda menciona "Espacio en movimiento — rodar (dash)". En el retrato, arrancar una
    rodada dispara el gesto `effort` (¡ACCIÓN!) 0.3 s (`EFFORT_ROLL_TIME`) mediante el
    flanco de subida de `player.is_rolling` en `_watch_game` (sin estado nuevo).
  - Probado con el test de humo (24 comprobaciones nuevas de la rodada, todas OK) y
    `python tools/validate_map.py` (mapa correcto). En el test se usa la zona despejada
    `Vector3(5, 0, 43)` (celda (2,21) de la franja sur).
- **Menú principal (sesión 12)** — `scripts/ui/main_menu.gd`, `scenes/menu.tscn`,
  `assets/audio/music/Menu.wav` (+`.import`), `project.godot`, `scripts/ui/hud.gd`,
  `scripts/systems/input_setup.gd`, `tests/menu_test.gd`:
  - `project.godot` usa `run/main_scene="res://scenes/menu.tscn"`. El menú es un `Control`
    a pantalla completa que lo construye todo en `_ready()`: fondo dibujado en `_draw()`
    (degradado oscuro, resplandor naranja del metal fundido abajo a la derecha con pulso,
    rejilla técnica que baja, 26 chispas ascendentes y banda de peligro inferior), columna
    izquierda con antetítulo, "OPERACIÓN / SOMBRA SILENCIOSA", sinopsis y 3 botones:
    **INICIAR MISIÓN**, **CONTROLES**, **SALIR**; y el filtro CRT (`CrtFilter`) por encima.
  - **Música**: `AudioStreamPlayer` con `Menu.wav`, `volume_db = -6.0`, en bucle
    (`AudioStreamWAV.LOOP_FORWARD`, `loop_begin = 0`, `loop_end = duración * mix_rate`) y
    `finished` como respaldo. Se detiene al entrar en la partida y al salir.
  - **Botones**: con foco por defecto en INICIAR MISIÓN, flechas/W-S en bucle (vecinos de
    foco explícitos), Enter/Espacio activan, el ratón agarra el foco al pasar por encima;
    estilo oscuro con borde naranja y naranja sólido con texto negro en hover/focus.
    INICIAR MISIÓN bloquea los botones, funde a negro 0.35 s (y baja el volumen de la
    música) y hace `change_scene_to_file("res://scenes/main.tscn")`. SALIR detiene la
    música, espera 0.15 s (para que el servidor de audio suelte la reproducción; si no,
    Godot avisa de instancias filtradas al cerrar) y llama a `quit()`.
  - **CONTROLES** muestra/oculta a la derecha un panel con `Hud.CONTROLS_TEXT` (se reutiliza
    la lista del HUD; `Esc` lo cierra). La ayuda sale de la pausa/final del HUD. Tras la
    fusión con la sesión 11, esa lista incluye también la rodada (Espacio en movimiento).
  - **Vuelta al menú desde la partida**: acción `menu` (M) en `InputSetup.ACTIONS`; el HUD
    la atiende en `_unhandled_input` (también en pausa o con la pantalla final, porque el
    HUD es `PROCESS_MODE_ALWAYS`): quita la pausa, libera el ratón y cambia a
    `res://scenes/menu.tscn`. El menú tiene `PROCESS_MODE_ALWAYS` y en `_process` limpia
    cualquier pausa residual (p. ej. el temporizador de 0.6 s de `_end_game`).
  - Textos actualizados en el HUD: `CONTROLS_TEXT` ("M — menú principal"), la pausa
    ("Esc / P — continuar · R — reiniciar · M — menú principal") y el final de partida
    ("R — reintentar · M — menú principal").
  - Probado con `tests/menu_test.gd` (24 comprobaciones OK, sin fugas al salir), con el
    test de humo y con capturas reales 1280x720 del menú y del panel de controles. Queda
    por probar en partida real: el volumen de la música (-6 dB), el fundido con audio real
    y el aspecto en otras resoluciones.
  - **Fusión con la rodada (sesión 11)**: los conflictos de `AGENTS.md`, `README.md`,
    `scripts/ui/hud.gd` y `tests/smoke_test.gd` se resolvieron conservando ambos trabajos;
    la lista de controles del HUD y el panel del menú muestran las dos teclas nuevas
    (Espacio en movimiento = rodar, M = menú principal).
- **Retrato flipbook del HUD (sesión 10)** — `scripts/ui/portrait_flipbook.gd` + `assets/ui/grulla_flipbook.jpg`:
  - Hoja aportada por el usuario, 4 columnas x 3 filas = 12 fotogramas (2304x1728 de origen,
    paso 576 px). Cada fotograma útil mide 538x538 y empieza en (18, 18) de su celda: así se
    recorta el marco oscuro que trae la hoja. El `.import` la reduce a 1152x864 con mipmaps
    (`process/size_limit=1152`, `mipmaps/generate=true`); `_frame_region()` escala el recorte
    según el tamaño real de la textura, así que cambiar el límite no rompe nada.
  - Índices: 0 boca cerrada · 1 entornada · 2 abierta · 3 "o" · 4 grito · 5 entreabierta ·
    6 ojos cerrados · 7 dientes · 8 mueca · 9 "o" tensa · 10 y 11 neutro.
  - Panel de 220x256 px colocado en (16, 246), justo debajo del radar (que acaba en y=236) y
    encima del bloque de vida (que empieza en y=540). Cabecera "GRULLA / COM // 01", marco
    con esquinas y pie con indicador, etiqueta de estado y barras de señal. Se dibuja en
    `_draw()` (queda por debajo del filtro CRT, como el resto del HUD). `size`, `PANEL_SIZE`.
  - Estados y prioridad (`_pick_state`, de mayor a menor): `hurt` (¡IMPACTO!, 0.85 s tras
    bajar la vida) > `alert` (fase 1) > `effort` (¡ACCIÓN!, 0.34 s al disparar / 0.45 s al
    neutralizar / 0.3 s al iniciar una rodada) > `evasion` (fase 2) > `aim` (pistola apuntando) > `talk` (RADIO) >
    `wounded` (HERIDO, vida < 35) > `calm` (EN CALMA). Cada estado tiene su secuencia
    `SEQUENCES[estado] = [[fotograma, segundos], ...]` en bucle y su color de acento
    (`STATE_INFO`) y tinte (`STATE_TINT`); en alerta/impacto tiembla y parpadea en rojo.
  - `say(duration)` lo pone a hablar; `hud.show_message()` lo llama con la duración del
    mensaje. `shout()` es el gesto de esfuerzo. `_watch_game()` detecta solo los eventos sin
    tocar `player.gd`/`main.gd`: bajadas de `player.health`, incrementos de
    `player.pistol.shots_fired`, de `game.kos + game.kills`, cambios de `alert.phase` y el
    flanco de subida de `player.is_rolling` (rodada).
  - `preview_state` (vacío por defecto) fuerza un estado para pruebas y capturas. El test de
    humo usa una segunda instancia con un `game` simulado (diccionarios) para comprobar la
    máquina de estados sin depender de los guardias. Verificado en ejecución con capturas
    reales (radio, impacto, apuntado, esfuerzo, alerta) y con el test de humo.
- **Nivel Alto Horno (sesión 6)**, 34x24 celdas de 2 m:
  ```
  NO: montacargas (E) tras la puerta D | N: pasillo de vapor (columnas V en x=11,15,19) | NE: sala de control (K)
  O: almacén            | Centro: nave con foso L y pasarelas "=" en cruz, grúa | E: maquinaria (M)
  SO: entrada (P)       | S: franja sur que conecta entrada y maquinaria
  ```
  Leyenda completa al principio de `level_data.gd`. Elementos:
  - **Foso de metal fundido (L)**: pisarlo mata (`furnace_hazards._check_player`). Es
    sólido para el A* (los guardias lo rodean) pero no tiene colisión: la visión lo cruza.
    Bandas amarillas marcan sus bordes; luces naranjas parpadean encima.
  - **Pasarelas (=)**: transitables; los pasos resuenan (ruido x1.4 + sonido metálico).
  - **Vapor (V)**: ciclo 3.2 s apagado, 0.8 s aviso (silbido y vaho), 1.8 s chorro. El
    chorro quema (24 de vida/s, a golpes cada 0.25 s) y activa un bloqueador de visión
    en la capa 5. Las columnas se desfasan según su x.
  - **Grúa puente**: va y viene por la pasarela horizontal (1.6 m/s, pausa 2.5 s). La
    carga de lingotes tapa la visión (capa 5) y proyecta una sombra móvil: debajo cuentas
    como "en sombra" (`main.is_in_shadow`).
  - **Maquinaria (M)**: pistones animados y zumbido en bucle cuyo volumen depende de la
    distancia; a menos de 6 m tus pasos hacen x0.3 de ruido (`hazards.noise_factor`).
  - **Montacargas (E)**: con la puerta abierta, pisar la plataforma lo llama; hay que
    aguantar `ELEVATOR_TIME` (12 s). Con ALERTA se detiene; al bajarse se reinicia. Al
    completarse, la plataforma desciende con el agente y termina la misión.
  - 7 guardias (pasillo de vapor, anillo del foso, pasarela, maquinaria, sala de control,
    almacén, franja sur) y 2 cámaras (pasillo de vapor y nave).
- El antiguo Depósito Kestrel (30x22, sesiones 1-5) tuvo muros, cajas, sombras, puerta y
  zona de extracción; todo eso sigue funcionando en el nuevo mapa salvo la extracción.
- **Iluminación por focos (sesión 9)**: el usuario pidió que las luces iluminen el
  entorno y que donde no haya luz no se vea nada. `_setup_environment` ya no tiene luz
  ambiente (energía 0, color negro), fondo negro ni luz direccional (se eliminó `moon`).
  Los focos (`LevelData.LIGHTS`, ahora 8: se añadieron (12,2) y (21,2) en el pasillo de
  vapor) tienen energía 3.2, alcance 11 m y sombras activadas; las luces del foso
  (`furnace_hazards._create_lava_lights`) suben a 2.8 / 9.5 m (parpadeo 2.6 ± 0.4). Se
  aclararon ligeramente los materiales base (suelo 0.32/0.3/0.28, muros 0.46/0.44/0.4)
  para que se lean bajo los focos. Solo quedan visibles en la oscuridad los objetos
  emisivos (metal fundido, tarjeta, cajas de munición, balizas, letreros) y los
  elementos unshaded del juego (conos, láser, ondas de ruido).
- **Filtro CRT (sesión 8, suavizado en la 9)**: `scripts/systems/crt_filter.gd` +
  `shaders/crt_filter.gdshader` aplican un post-proceso a pantalla completa sobre la
  escena 3D y el HUD (CanvasLayer capa 200): viñeteado 0.35, líneas de escaneo 0.22,
  aberración cromática, ruido de estática y parpadeo. En la sesión 9 se bajó `darken` de
  0.45 a 0.0 porque apagaba la iluminación de los focos. Se puede desactivar con
  `game.crt.enabled = false` o ajustar
  `darken`, `vignette`, `scanlines`, etc. Nota de shader: en `fragment()` de Godot 4 no se
  puede usar `return` (error de compilación); para el modo desactivado se usa un `if/else`.
  El filtro se aplica con `ColorRect.material` (CanvasItem), no con `material_override`
  (que es de GeometryInstance3D y falla en ColorRect).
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
- **Apoyarse en la pared (sesión 4, arreglado en la sesión 7)**: si el jugador sigue
  empujando contra un muro alto (capa 1: muros, pilas altas, tuberías, máquinas, puerta
  cerrada) durante 0.2 s, el agente se pone de espaldas a él (`player._check_wall_contact`
  / `_enter_wall_press`). Vale también empujando en diagonal (componente hacia el muro
  ≥ 0.6). **Fallo corregido en la sesión 7** (el usuario reportó que muchas veces no se
  apoyaba aunque empujara contra la pared): la detección usaba las colisiones de
  `move_and_slide`, que no siempre se informan al empujar quieto contra un muro, y un solo
  fotograma sin colisión reiniciaba el contador; además exigía empujar casi en
  perpendicular. Ahora `_pushed_wall_normal` lanza 3 rayos paralelos por eje del input
  (hacen falta 2 aciertos, para no activarse con el centro ya pasado el borde), el
  contador decae en vez de reiniciarse y `_wall_behind` también usa 3 rayos (antes uno
  solo se colaba por las rendijas de 0.1 m entre máquinas contiguas y soltaba al agente).
  Pegado al muro solo
  se mueve de lado (2.2 m/s, 1.3 agachado; pasos de radio 1.5 m de pie) y se detiene en
  el borde (`_wall_behind`). Alejarse, tumbarse, neutralizar, apuntar o pasar a primera
  persona lo sueltan. La cámara (`game_camera._wall_view`) busca con `level.find_wall_corner` una
  esquina exterior a menos de 3.5 m (primero hacia el último lado al que te moviste) y se
  coloca en ella, elevada y por delante del muro, mirando entre el agente y la zona de
  detrás de la esquina. Sin esquina cerca, encuadra al agente de frente.
- **Pistola S-9 (sesión 7, `player/pistol.gd`)** con dos municiones, X para cambiar:
  | Munición | Inicial / máx. | Efecto | Ruido disparo / impacto | Cadencia |
  |---|---|---|---|---|
  | Dardos | 6 / 12 | aturdido (`DROWSY`) y dormido 40 s; tarda según la zona (ver abajo) | 2.5 m / 2 m | 0.9 s |
  | Letal | 6 / 15 | abatido para siempre (`DEAD`), cuenta en `game.kills` | 4 m / 6 m | 0.35 s |
  - Apuntar: **clic derecho** mantenido apunta al cursor (proyectado a 1.1 m) y deja
    avanzar a 1.6 m/s (1.1 agachado); si el cursor está a menos de 1.1 m de un guardia, lo
    fija. **F** mantenido: el agente se queda quieto, WASD lo gira y hay autoapuntado al
    guardia visible más alineado (≤ 14°). Disparar: **clic izquierdo** o Espacio/E
    mientras se apunta (apuntando, Espacio no neutraliza). Tumbado no se puede apuntar.
  - En **primera persona** el clic izquierdo dispara al punto de mira (se ve la pistola en
    la mano con retroceso, `game_camera._viewmodel`); es la forma de elegir la zona del
    cuerpo (desde la vista cenital se apunta siempre al pecho).
  - **Zonas del cuerpo** (`guard.body_part_at`, por altura del impacto sobre los pies):
    cabeza ≥ 1.45 m, piernas < 0.95 m, y entre medias brazo si el impacto está a más de
    0.24 m del eje del cuerpo hacia los lados (si no, torso). Un dardo tarda en dormir al
    guardia `Guard.DART_SLEEP_DELAY`: cabeza 0 s (al instante), torso 2 s, brazo 3.5 s,
    pierna 5.5 s. Un segundo dardo a un aturdido se queda con la cuenta más corta y la
    divide entre 2. Aturdido no se mueve ni dispara ni oye, pero **sigue viendo** (alcance
    x0.6, detección x0.5, cono azulado) y puede dar la alarma: por eso importa dónde
    aciertas. El mensaje del disparo indica la zona y los segundos que faltan.
  - Rayo de disparo desde el pecho del agente (1.4 m de pie, 1.05 agachado), capas
    1|2|8: las cajas bajas paran las balas; el vapor y la carga de la grúa, no. Sin
    objetivo fijado se dispara en horizontal (no hay colisión de suelo). Dispersión 0.6°
    quieto, 3° moviéndose (la mitad con objetivo fijado).
  - Los impactos en paredes/suelo hacen ruido: sirven de distracción (como golpear la pared).
  - Láser de mira en vista cenital (verde dardos / rojo letal, más opaco con objetivo).
  - El modelo del agente desenfunda: la pistola de la funda se oculta y aparece otra en la
    mano, sujeta a dos manos con la IK (`humanoid_model._apply_pistol_pose`).
  - Cajas de munición en `LevelData.AMMO_PICKUPS` (dardos en el almacén oeste y en la sala
    de control, balas en la maquinaria); salen en el radar. Con el cargador lleno no se cogen.
  - Guardias: `hit_by_shot(is_dart, hit_pos)` devuelve `Guard.Hit` y guarda la zona en
    `last_hit_part`. Los nuevos estados
    `DROWSY` (5) y `DEAD` (6) van al final del enum. Los compañeros que ven un cuerpo
    (inconsciente o cadáver) inician un registro. `game.kos` cuenta golpes y dardos.
  - Rango: con alguna baja letal, como mucho LINCE; con 4 o más, como mucho SOLDADO.
- 7 guardias con patrulla A*, cono 100°/13 m (18 m en alerta), medidor de detección,
  estados PATRULLA/SOSPECHA(?)/ALERTA(!)/BÚSQUEDA/KO/ATURDIDO(~)/ABATIDO, disparos,
  descubren cuerpos.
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
- El mapa se valida con `tools/validate_map.py` (dimensiones, tarjeta alcanzable con la
  puerta cerrada, montacargas solo con la puerta abierta, waypoints y cámaras bien puestos).
- El nivel Alto Horno (sesión 6) tampoco se ha visto en ejecución: revisar con el usuario
  la salida de la consola. Puntos más frágiles: `CPUParticles3D` del vapor,
  `NoiseTexture2D` del metal fundido (triplanar en mundo) y el reproductor en bucle del zumbido.
- Sesión 7: tampoco había Godot en el entorno (no está en el PATH ni en el perfil del
  usuario). El arreglo de la pared y la pistola se revisaron a mano; pedir al usuario la
  salida de la consola y del test de humo. Puntos a vigilar: `Basis.from_scale` en el
  láser, la mezcla de cuaterniones de los hombros al apuntar y el modelo de vista en
  primera persona (puede atravesar muros muy cercanos).
- Sesión 10: el retrato sí se ejecutó (test de humo + capturas a 1280x720 con el binario de
  siempre). Lo que no se ha probado es renderizar la hoja en web/móvil ni con otra relación
  de aspecto; el panel está anclado arriba a la izquierda con offsets fijos, igual que el radar.
- Sesión 11: la rodada se probó con el test de humo, `validate_map.py` y capturas reales
  (1280x720) de la voltereta en el juego y en una hoja de poses. Queda por probar en
  partida real: sensación del impulso/recarga, si la voltereta se lee bien bajo el filtro
  CRT, el choque contra esquinas (la voltereta se completa en el sitio), el sonido `"roll"`
  sintetizado y el gesto del retrato durante la rodada.
- Sesión 12: el menú se probó con `tests/menu_test.gd` (headless, sin fugas al salir), el
  test de humo y capturas reales 1280x720 del menú y del panel de controles. Queda por
  comprobar en partida real: el volumen de la música (`volume_db = -6.0` en `main_menu.gd`),
  que el fundido de 0.35 s y el cierre con audio real suenen limpios, y el aspecto en otras
  relaciones de aspecto (el menú usa márgenes fijos de 72 px y una columna de 540 px).
- Sesión 13 (fusión de la rodada con el menú): conflictos resueltos a mano en `AGENTS.md`
  y `scripts/ui/hud.gd`; el auto-merge combinó `README.md`, `scripts/systems/input_setup.gd`
  y `tests/smoke_test.gd`. Verificado en `main` con el test de humo, `tests/menu_test.gd`
  y `validate_map.py` tras la fusión.
- Sesión 14: música de alerta `Danger.wav` integrada y probada con
  `tests/alert_music_test.gd` (16 comprobaciones OK), test de humo, test del menú y
  `validate_map.py`. Queda por comprobar con altavoces en partida real: volumen y fundidos
  de `Danger.wav`, y que al volver al menú con M durante una alerta la música se corte
  limpiamente (el `_exit_tree` suelta el stream).

**Pendiente / ideas**
- Rodada: afinar `ROLL_SPEED`, `ROLL_TIME`, `ROLL_COOLDOWN`, `ROLL_NOISE_RADIUS`,
  `ROLL_VISIBILITY` y `ROLL_HIT_CHANCE` (constantes al principio de `player.gd`) tras
  probarla en partida; si se cambia la tecla, tocar `InputSetup.ACTIONS` (`dash` y
  `takedown`) y la ayuda del HUD. La colisión sigue siendo la cápsula de pie durante la
  voltereta (solo cambia la pose visual): se puede pasar por huecos de 1 celda como de pie.
- Menú: opciones de volumen y pantalla completa, récords/mejores tiempos y música de fondo
  continua durante la partida (de momento solo suena `Menu.wav` en el menú y `Danger.wav`
  durante la ALERTA; NORMAL/EVASIÓN están en silencio musical). Se pueden añadir más
  botones o estados al fondo dibujado en `main_menu.gd` (`_draw`).
- Música de alerta: afinar `VOLUME_DB` (-5.0) y los fundidos, y decidir si al repetir una
  alerta conviene reanudar `Danger.wav` en vez de reiniciarlo desde el principio
  (`AlertMusic.start()` reinicia `player.stop()` + `play()`).
- Retrato: si se quiere más expresividad, añadir estados nuevos (p. ej. oculto agachado,
  primera persona, victoria/derrota) o fotogramas a la hoja y a `SEQUENCES`; también se
  puede ocultar o atenuar en primera persona si molesta junto al punto de mira.
- Ajuste fino de dificultad (velocidades de detección, alcance, puntería, ciclo del vapor,
  velocidad de la grúa, tiempo del montacargas) tras probar.
- Animaciones (ahora son primitivas), música original.
- Arrastrar/esconder cuerpos (¡o tirarlos al foso!), objetos (cajas para esconderse, señuelos).
- Pistola: recarga con cargador, disparar a las cámaras de seguridad o a los focos para
  apagarlos, que un guardia alcanzado por un dardo avise por radio si te ve.
- Exportación (plantillas de exportación de Godot para Windows / Web).

## 5. Decisiones de diseño
- **Rejilla ASCII como fuente única del nivel**: fácil de editar y de razonar; el
  pathfinding (AStarGrid2D) sale de la misma rejilla. Los muros contiguos de una fila se
  fusionan en una sola caja para reducir nodos.
- **Capas de física**: 1 = mundo alto (muros, cajas altas, tuberías, máquinas, puerta),
  2 = cobertura baja, 3 (valor 4) = jugador, 4 (valor 8) = guardias, 5 (valor 16) =
  bloqueadores de visión sin colisión (vapor activo, carga de la grúa). La visión de
  guardias y cámaras usa 1|2|16; los conos se recortan con 1|16; nadie colisiona con la 5.
- **Peligros en un script aparte** (`furnace_hazards.gd`): el constructor deja listas
  (`vent_cells`, `machine_cells`, `machine_pistons`, `elevator_cells`, `lava_material`) y
  el script de peligros anima y aplica las reglas. Así el nivel sigue siendo datos + reglas.
- **El foso no tiene colisión**: caer es un error del jugador (letal) y la visión lo cruza,
  así que cruzar por las pasarelas es tenso: se te ve de lejos y los pasos resuenan.
- **Montacargas con espera** en lugar de salida instantánea: obliga a llegar sin ser
  visto o a esconderse cerca hasta que pase la alerta.
- **Suelo troceado**: GL Compatibility limita las luces por malla (8 por defecto); con un
  único plano gigante muchas luces no lo iluminarían.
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
- **Rodada con Espacio + movimiento en vez de una tecla propia**: reutiliza el lenguaje de
  los clásicos (moverse + acción) y deja Espacio como neutralizar cuando estás quieto; E
  sigue siendo neutralizar siempre. Es una herramienta de reposicionamiento arriesgada
  (hace ruido y te detectan algo más rápido que agachado) y no una huida gratis: la recarga
  de 1 s y el perfil bajo mientras ruedas invitan a cruzarse con la espalda de un guardia o
  esquivar un disparo, no a encadenar volteretas. La voltereta es procedural (sin assets)
  y se resuelve en el modelo con una función aparte para no tocar la animación de paso.
- **Alerta global** (`alert_manager.gd`): todos los guardias persiguen la última posición
  conocida; si nadie te ve durante 6 s -> evasión (18 s de búsqueda) -> normal.
- **No se puede salir con alerta activa** (el montacargas se detiene): obliga a esconderse.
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
- **Retrato flipbook dirigido por datos**: la hoja y las secuencias viven en constantes
  (`SEQUENCES`, `STATE_INFO`, `STATE_TINT`), y el estado se deduce de la partida sin que
  `player.gd`, `pistol.gd` ni `main.gd` emitan señales nuevas. El HUD solo llama a
  `portrait.say()` al mostrar mensajes. Los estados puntuales son temporizadores (no
  fotogramas sueltos), así el gesto se completa aunque el jugador cambie de postura.
- **Menú como escena aparte y partida recargable**: la escena principal es el menú;
  INICIAR MISIÓN y la tecla M (desde el HUD) usan `change_scene_to_file` entre
  `scenes/menu.tscn` y `scenes/main.tscn`. El menú reutiliza `Hud.CONTROLS_TEXT` y el
  `CrtFilter` para no duplicar ayuda y estilo, y detiene la música antes de cambiar de
  escena o cerrar para no dejar reproducciones colgadas. La música se activa en bucle por
  código (el `.import` del WAV se deja tal cual lo genera Godot).
- **Música de alerta ligada a la fase global**: `AlertMusic` vive en la partida (no en el
  menú) y se limita a escuchar `alert.phase_changed`; sólo suena en ALERTA para que la
  tensión acompañe la persecución y desaparezca en cuanto los guardias te pierden
  (EVASIÓN/NORMAL). Los fundidos suavizan la entrada/salida; `silence()` la desactiva
  para siempre en esa partida cuando acaba la misión o arranca el montacargas, para que
  una alerta tardía no pise la pantalla final. El bucle se activa por código sobre el
  `AudioStreamWAV` importado (el `.wav.import` no lleva bucle), igual que en el menú.

## 6. Cómo ejecutar, compilar y probar
- **Godot en este equipo (sesión 8)**: el ejecutable real está dentro de la carpeta
  `C:\Users\Carlos\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe`
  (el acceso directo de 1 byte del escritorio es solo un marcador). El test de humo y la
  escena principal se ejecutan con ese binario.
- **Editor**: abrir Godot 4.7, *Importar* `project.godot`, pulsar F5 (o ▶).
- **Línea de comandos** (desde la raíz del proyecto):
  ```
  godot --path .                                   # jugar (empieza en el menú principal)
  godot --path . res://scenes/main.tscn            # ir directo a la partida, sin menú
  godot --headless --path . --import               # reimportar/crear caché .godot
  godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd   # test de humo
  godot --headless --path . -s res://tests/menu_test.gd                   # test del menú y del ciclo menú -> partida -> menú
  godot --headless --path . -s res://tests/alert_music_test.gd            # test de la música de alerta (tiempos reales y audio)
  godot --path . res://scenes/model_gallery.tscn   # galería de modelos (flechas giran, rueda zoom)
  ```
  El test imprime `OK`/`FAIL` por comprobación y sale con código 0/1. `menu_test.gd` y
  `alert_music_test.gd` usan tiempos reales para los fundidos y el audio: no les pases
  `--fixed-fps`.
- **Validar el mapa** tras editarlo: `python tools/validate_map.py` (sale con código 1 si
  hay errores). Si se cambian posiciones, revisar también las coordenadas fijas de
  `tests/smoke_test.gd` (guardias usados, esquina de prueba, muro de la prueba de pared).
- Controles: WASD/flechas, Shift correr, C/Ctrl agacharse, Z tumbarse, V primera persona,
  empujar contra un muro para apoyarse, Q golpear pared,
  **Espacio en movimiento rodar (dash)**, E/Espacio quieto neutralizar, clic derecho/F
  apuntar, clic izquierdo (o Espacio apuntando) disparar, X cambiar munición, rueda zoom,
  Esc/P pausa, R reiniciar, M volver al menú principal, H ayuda. En el menú:
  W/S/flechas o ratón para elegir, Enter/Espacio para confirmar, Esc cierra el panel de
  controles.
  Las acciones de ratón se registran en `InputSetup.MOUSE_ACTIONS`.

## 7. Problemas conocidos y próximos pasos
1. **Ejecutar por primera vez** y corregir errores de script (ver sección 4). Verificar que
   el filtro CRT se aplica sin errores de shader y que el juego se ve más oscuro.
2. Pedir al usuario la salida de la consola y del test de humo tras cualquier cambio.
2. Verificar que el test de humo pasa; ajustar el frame de comprobación si la detección
   tarda más de lo previsto.
3. Revisar legibilidad de los `Label3D` (?, !) y del texto "MONTACARGAS" con la cámara real.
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
14. Alto horno: los guardias atraviesan el vapor sin daño (lo "conocen"); si queda raro,
    hacer que esperen a que pare el chorro antes de cruzar una celda V.
15. La grúa y sus raíles están a 5.6 m de altura: comprobar que no tapan demasiado la vista
    cenital y, si molesta, bajar su opacidad o subirlos.
16. El ruido del vapor/zumbido se atenúa por distancia al jugador de forma simple (volumen
    en dB); se podría pasar a `AudioStreamPlayer3D` si se cambia el oyente.
17. Pistola: ajustar munición inicial, radios de ruido y tiempos (`pistol.gd`,
    `Guard.DART_SLEEP_DELAY` / `SLEEP_TIME`) tras probar. Revisar en la galería que las manos
    encajan con la pistola (`PISTOL_AIM_POS` y los polos en `_apply_pistol_pose`).
18. Apoyo en pared: si aún cuesta activarlo, bajar `WALL_PRESS_TIME` o subir
    `WALL_CONTACT_GAP`; si se activa sin querer al rozar muros, subir `WALL_PUSH_MIN`.
19. Menú: ajustar el volumen de la música (`volume_db = -6.0` en `main_menu.gd`) tras oírlo
    en partida real; probar el fundido de 0.35 s y el cierre (espera 0.15 s para que el
    servidor de audio suelte la reproducción) con altavoces. Con `--fixed-fps` el audio y
    el fundido no son fiables en los tests.

## 8. Flujo de trabajo con Git y GitHub (OBLIGATORIO para todo agente)
Remoto `origin`: `https://github.com/CarlosValentinVV/Proyecto-Godot-2DAMA.git` (rama principal `main`).
**Todo agente que participe en el proyecto debe** crear rama, hacer commits, subir los cambios
a GitHub y abrir un Pull Request. No se trabaja directamente sobre `main` ni se deja el trabajo
solo en local.

1. **Sincronizar `main`** antes de empezar:
   ```
   git checkout main
   git pull --ff-only origin main
   ```
2. **Crear una rama** por tarea/funcionalidad desde `main` actualizado:
   - `feature/<nombre>` para funcionalidades, `fix/<nombre>` para errores,
     `docs/<nombre>` para documentación, `chore/<nombre>` para tareas internas.
   ```
   git checkout -b feature/<nombre>
   ```
3. **Commits pequeños y atómicos** en la rama, en español y con prefijo tipo
   *Conventional Commits* (`feat`, `fix`, `docs`, `chore`, `merge`). Cerrar cada commit con
   una descripción breve de qué cambia y por qué. Ejemplo:
   ```
   git add <archivos>
   git commit -m "feat(guardia): el dardo tarda en dormir segun la zona del cuerpo"
   ```
4. **Subir la rama** a GitHub:
   ```
   git push -u origin <rama>
   ```
5. **Abrir el Pull Request** hacia `main` con GitHub CLI (`gh`, ya instalado y autenticado)
   o desde la web de GitHub:
   ```
   gh pr create --base main --head <rama> \
     --title "<título>" --body "<resumen de cambios, pruebas y riesgos>"
   ```
   El PR debe describir qué se ha cambiado, cómo se ha probado (p. ej. test de humo,
   `python tools/validate_map.py`) y cualquier punto pendiente de verificar.
6. **Fusionar el PR** cuando el trabajo esté verificado (preferible `--no-ff` para conservar
   el historial de la rama) y actualizar `main` en local:
   ```
   gh pr merge <número> --merge --delete-branch
   git checkout main
   git pull --ff-only origin main
   ```
   Si el agente no puede cerrar el PR (faltan permisos, revisión del usuario o el trabajo
   no está probado), lo deja abierto, indica la URL del PR en su respuesta y pide al usuario
   que lo revise.
7. **Nunca** forzar push (`--force`) sobre `main` ni reescribir historial ya publicado.
   Si `git push` falla por autenticación o permisos, pedir al usuario que inicie sesión
   (`gh auth login` o credenciales de Git) y no saltarse el paso.

- Nota histórica: en las sesiones 6 y 7 el sandbox no permitía escribir en `.git` (ni crear
  ramas con `/`); esos comandos se ejecutaron fuera del sandbox con aprobación del usuario.
  Si vuelve a ocurrir, pedir al usuario que ejecute los comandos de Git indicados.
