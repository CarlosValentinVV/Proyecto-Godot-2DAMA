# Operación Sombra Silenciosa

Prototipo original de sigilo en 3D con vista cenital, hecho con **Godot 4.7**.
Infiltra el **Alto Horno de Kestrel**: roba la tarjeta de acceso de la sala de control,
abre la puerta de seguridad al final del pasillo de vapor y escapa en el montacargas
sin que salte la alarma.

Bajo el radar, un **retrato animado (flipbook 2D)** del agente cambia de expresión según
la partida: calma, radio (cuando hay un mensaje), apuntar, esfuerzo al disparar,
neutralizar o rodar, alerta, evasión, herido e impacto. Los 12 fotogramas están en
`assets/ui/grulla_flipbook.jpg`; el código que los recorta y anima es
`scripts/ui/portrait_flipbook.gd`.

## Menú principal
Al arrancar se muestra el **menú de inicio** (`scenes/menu.tscn`), con la música de
`assets/audio/music/Menu.wav` en bucle, el estilo CRT del juego y tres opciones:
**Iniciar misión** (funde a negro y entra en la partida), **Controles** (muestra/oculta
la lista de controles) y **Salir**. Se maneja con ratón o con W/S y Enter; Esc cierra la
ayuda. Dentro de la partida, **M** vuelve al menú principal (también desde la pausa o
la pantalla final).

## Música de alerta
Cuando los guardias o las cámaras te descubren, empieza a sonar `assets/audio/music/Danger.wav`
en bucle con un fundido breve. Si logras romper la línea de visión y la fase pasa a
**evasión**, la música se desvanece hasta detenerse; si te vuelven a descubrir durante la
evasión, arranca de nuevo. Al terminar la misión o empezar el descenso del montacargas se
apaga del todo.

## Ejecutar
1. Instala Godot 4.7 (versión estándar, no .NET).
2. Abre Godot → *Importar* → selecciona `project.godot` → pulsa **F5**.
   O desde terminal: `godot --path .`

Test automático: `godot --headless --path . --fixed-fps 60 -s res://tests/smoke_test.gd`

Test del menú: `godot --headless --path . -s res://tests/menu_test.gd`

Test de la música de alerta (sin `--fixed-fps`, usa tiempos reales y audio):
`godot --headless --path . -s res://tests/alert_music_test.gd`

Validar el mapa tras editarlo: `python tools/validate_map.py`

Galería de modelos (personajes y armas): `godot --path . res://scenes/model_gallery.tscn`
(o abre `scenes/model_gallery.tscn` en el editor y pulsa F6).

## Controles
| Tecla | Acción |
|---|---|
| WASD / flechas | Moverse |
| Shift | Correr (pasos más ruidosos) |
| C / Ctrl | Agacharse (lento y silencioso; las cajas bajas te cubren) |
| Z | Tumbarse / arrastrarse (muy lento, silencioso y casi invisible de lejos) |
| Espacio mientras te mueves | Rodar (dash): voltereta rápida de ~4.5 m con 1 s de recarga, hace ruido y te detectan algo más rápido que agachado, pero es más difícil de alcanzar por los disparos |
| V | Vista en primera persona (mira con ratón o WASD; no te desplazas) |
| Empujar contra un muro | Apoyarse de espaldas: te mueves de lado y la cámara se pone en la esquina |
| Q | Golpear una pared cercana para atraer a un guardia |
| E / Espacio (quieto) | Neutralizar a un guardia por la espalda |
| Rueda del ratón | Zoom |
| Esc / P | Pausa |
| R | Reiniciar |
| M | Volver al menú principal (en partida, pausa o pantalla final) |
| H | Mostrar/ocultar ayuda |

## Consejos
- Los conos del suelo muestran lo que ve cada enemigo: azul = tranquilo,
  amarillo = sospecha, rojo = alerta.
- Las zonas oscuras te hacen mucho más difícil de detectar.
- Tus pasos hacen ruido: de pie, los guardias cercanos los oyen (la onda en el suelo
  muestra hasta dónde llegan). Agachado o tumbado no te oyen.
- Durante la alerta el radar no funciona y el montacargas se detiene: escóndete hasta
  que termine la evasión. Si te bajas de la plataforma, la espera vuelve a empezar.

## El alto horno
- **Metal fundido**: pisarlo es mortal. Crúzalo solo por las pasarelas (las bandas
  amarillas marcan el borde). En las pasarelas tus pasos resuenan más.
- **Vapor**: las boquillas del pasillo norte sisean antes de disparar. El chorro quema y
  tapa la vista de guardias y cámaras: cronometra el paso.
- **Grúa**: su carga de lingotes tapa la visión y deja sombra debajo. Muévete con ella.
- **Maquinaria**: cerca de las máquinas su estruendo tapa tus pasos.

Documentación técnica y estado del proyecto: [AGENTS.md](AGENTS.md).
